# frozen_string_literal: true

# Midyaf: «بريدي» / "My mail": everybody's own company mailbox inside the chat system (owner, 24 Dec 2026). Our own code.
# Page: brand-assets/midyaf/sb-mailbox.js on /dashboard?mail=1. Mail provider: Zoho Mail, through its official service (REST), with the company
# connection that the sign-in already uses (MIDYAF_SIGNIN, midyaf_signin.rb), so nothing about a client is written here.
#   1. The person presses "Connect my mail" and says yes at Zoho. The way back is the same address as the sign-in (door controller).
#   2. The key Zoho gives waits sealed for five minutes. Only the same signed-in person, from the page itself, can pick it up (finish), so nobody can
#      send a colleague a link that ties the colleague's mailbox to somebody else.
#   3. The mailbox must be the person's own: a company address, and the same as their address in the chat system when that is a company address.
# Mail is never stored on this server: every list, message and file is fetched when it is opened and passed on. Kept here: the sealed key and the address.
# Nobody else can open it: no list of mailboxes exists, and a system administrator who "enters as" a person, or an access key, is refused (controller).
module MidyafMailbox
  CONFIG = 'MIDYAF_MAILBOX'
  SCOPE = 'ZohoMail.messages.ALL,ZohoMail.folders.READ,ZohoMail.accounts.READ'
  ID = /\A\d{1,25}\z/
  PAGE = 40
  # a folder that exists only here: the mails of this system itself (midyaf_mails.rb), taken out of the inbox and the sent mails (owner, 25 Dec 2026).
  # Nothing is moved at the mail provider, so it works for everybody at once and nothing can get lost.
  PORTAL = 'portal'
  FILE = 20.megabytes
  CID = /\A[\w.@+$-]{1,300}\z/
  MODES = { 'read' => 'markAsRead', 'unread' => 'markAsUnread', 'archive' => 'archiveMails', 'unarchive' => 'unArchiveMails', 'spam' => 'moveToSpam', 'notspam' => 'markNotSpam', 'move' => 'moveMessage', 'flag' => 'setFlag', 'unflag' => 'setFlag' }.freeze

  class Failed < StandardError; end

  module_function

  # ---- what is kept: one row for each person and account, { address, name, box, client, key (sealed) }
  def name_of(account_id, user_id)
    "#{CONFIG}_#{account_id.to_i}_#{user_id.to_i}"
  end

  def row(account_id, user_id)
    InstallationConfig.find_by(name: name_of(account_id, user_id))
  end

  def settings(account_id, user_id)
    (row(account_id, user_id)&.value || {}).to_h.with_indifferent_access
  end

  def write(account_id, user_id, value)
    config = row(account_id, user_id) || InstallationConfig.new(name: name_of(account_id, user_id), locked: true)
    config.value = value
    config.save!
  end

  def crypt
    MidyafSignin.crypt('midyaf mailbox key')
  end

  def company(account_id)
    set = MidyafSignin.settings(account_id)
    set['secret'].present? && set['provider'] == 'zoho' ? set : nil
  end

  def host(set)
    "https://#{URI(MidyafSignin.places(set)[:auth]).host.sub('accounts.', 'mail.')}"
  end

  def state(account_id, user_id)
    mine = settings(account_id, user_id)
    set = company(account_id)
    { ready: set.present?, connected: mine[:key].present?, ended: mine[:ended].present? || (mine[:key].present? && set.present? && mine[:client] != set['client']), address: mine[:address], name: mine[:name], from: mine[:from] || [], login: set && own_address(set, user_id) }
  end

  # the address the person signs in here with is their mailbox (whose below accepts no other); nil for somebody with an address outside the company
  def own_address(set, user_id)
    mail = User.where(id: user_id).pick(:email).to_s.downcase
    mail if set['domains'].to_a.include?(mail.split('@').last)
  end

  # ---- connecting
  def leave(account_id, user_id, from: nil)
    set = company(account_id) or raise Failed, 'off'
    state = SecureRandom.urlsafe_base64(32)
    ask = { response_type: 'code', client_id: set['client'], redirect_uri: MidyafSignin.back, scope: SCOPE, access_type: 'offline', prompt: 'consent', state: state }
    way = "#{MidyafSignin.places(set)[:auth]}?#{ask.to_query}"
    # Zoho's sign-in page with the address filled in; somebody signed in to Zoho already goes straight on. Not in Zoho's papers (tried 24 Dec 2026): should they drop it, the field is only empty
    mail = own_address(set, user_id)
    way = "https://#{URI(way).host}/signin?#{{ servicename: 'AaaServer', serviceurl: way, LOGIN_ID: mail }.to_query}" if mail
    [ way,
      MidyafSignin.crypt('midyaf sign-in cookie').encrypt_and_sign({ 'state' => state, 'account' => account_id.to_s, 'mail' => user_id, 'from' => from }.compact.to_json, expires_in: 10.minutes) ]
  end

  def ticket(account_id, user_id)
    crypt.encrypt_and_sign({ 'account' => account_id.to_s, 'user' => user_id }.to_json, expires_in: 5.minutes)
  end

  def ticket_of(text)
    JSON.parse(crypt.decrypt_and_verify(text.to_s))
  rescue StandardError
    raise Failed, 'old'
  end

  # back from Zoho: the key waits for the page
  def arrived(note, code)
    set = company(note['account']) or raise Failed, 'off'
    said = token(set, grant_type: 'authorization_code', redirect_uri: MidyafSignin.back, code: code.to_s)
    raise Failed, 'nokey' if said['refresh_token'].blank?

    spot = SecureRandom.urlsafe_base64(32)
    Redis::Alfred.setex("SB_MAILBOX_NEW::#{spot}", crypt.encrypt_and_sign(said.slice('refresh_token', 'access_token').merge('account' => note['account'], 'user' => note['mail'], 'client' => set['client']).to_json), 300)
    spot
  end

  def finish(account_id, user, spot)
    key = "SB_MAILBOX_NEW::#{spot.to_s[/\A[\w-]{20,60}\z/]}"
    kept = Redis::Alfred.get(key) or raise Failed, 'old'
    Redis::Alfred.delete(key)
    new = JSON.parse(crypt.decrypt_and_verify(kept))
    set = company(account_id)
    raise Failed, 'old' unless set && new['account'] == account_id.to_s && new['user'] == user.id && new['client'] == set['client']

    begin
      mine = whose(set, account_id, user, new['access_token'])
    rescue Failed
      revoke(set, new['refresh_token'])
      raise
    end
    forget(account_id, user.id)
    write(account_id, user.id, mine.merge('client' => set['client'], 'key' => crypt.encrypt_and_sign(new['refresh_token']), 'since' => Time.now.to_i))
    hold(account_id, user.id, new['access_token'])
  end

  # the person's own mailbox, never a colleague's
  def whose(set, account_id, user, access)
    answer = HTTParty.get("#{host(set)}/api/accounts", timeout: 15, follow_redirects: false, headers: { 'Authorization' => "Zoho-oauthtoken #{access}", 'Accept' => 'application/json' })
    boxes = answer.code == 200 && answer.parsed_response.is_a?(Hash) ? Array.wrap(answer.parsed_response['data']) : []
    raise Failed, 'nobox' if boxes.empty?

    login = user.email.to_s.downcase
    boxes = boxes.map { |b| [b, ([b['primaryEmailAddress'], b['mailboxAddress']] + Array.wrap(b['emailAddress']).map { |x| x['mailId'] }).compact.map { |x| x.to_s.downcase }.uniq] }
    box, all = boxes.find { |_, a| a.include?(login) } || boxes.find { |b, _| b['type'] == 'ZOHO_ACCOUNT' } || boxes.first
    ours = all.select { |a| set['domains'].to_a.include?(a.split('@').last) }
    raise Failed, 'domain' if ours.empty?

    if set['domains'].to_a.include?(login.split('@').last) then raise Failed, 'other' unless all.include?(login)
    elsif Account.find(account_id).users.where.not(id: user.id).exists?(['LOWER(email) IN (?)', all]) then raise Failed, 'other'
    end
    from = Array.wrap(box['sendMailDetails']).select { |x| x['status'] != false && x['fromAddress'].present? }.map { |x| { 'address' => x['fromAddress'].to_s, 'name' => text(x['displayName']) } }.uniq { |x| x['address'].downcase }.first(20)
    main = box['primaryEmailAddress'].presence || ours.first
    { 'address' => main, 'name' => text(box['displayName']), 'box' => box['accountId'].to_s[ID] || raise(Failed, 'nobox'), 'zone' => box['timeZone'].to_s[%r{\A[\w/+-]{1,60}\z}], 'from' => from.presence || [{ 'address' => main, 'name' => text(box['displayName']) }] }
  end

  def token(set, body)
    answer = HTTParty.post(MidyafSignin.places(set)[:token], timeout: 12, follow_redirects: false, headers: { 'Accept' => 'application/json' },
                                                                 body: body.merge(client_id: set['client'], client_secret: MidyafSignin.crypt.decrypt_and_verify(set['secret'])))
    said = answer.parsed_response.is_a?(Hash) ? answer.parsed_response : {}
    return said if said['access_token'].present?

    why = said['error'].to_s[/\A[\w -]{1,60}\z/]
    Rails.logger.error("[mailbox] key: #{answer.code} #{why}")
    raise Failed, why.to_s.match?(/invalid_code|invalid_grant/) ? 'ended' : (why.to_s.match?(/denied/i) ? 'slow' : 'provider')
  end

  def hold(account_id, user_id, access)
    Redis::Alfred.setex("SB_MAILBOX_KEY::#{account_id}:#{user_id}", crypt.encrypt_and_sign(access), 50 * 60)
  end

  # the key for the next hour; one request at a time asks for a new one
  def access(account_id, user_id, mine, set, fresh: false)
    spot = "SB_MAILBOX_KEY::#{account_id}:#{user_id}"
    lock = "SB_MAILBOX_LOCK::#{account_id}:#{user_id}"
    old = Redis::Alfred.get(spot)
    return crypt.decrypt_and_verify(old) if old && !fresh

    held = false
    20.times do
      break if (held = Redis::Alfred.set(lock, 1, nx: true, ex: 15))

      sleep 0.3
      now = Redis::Alfred.get(spot)
      return crypt.decrypt_and_verify(now) if now && now != old
    end
    said = token(set, grant_type: 'refresh_token', refresh_token: crypt.decrypt_and_verify(mine[:key]))
    hold(account_id, user_id, said['access_token'])
    said['access_token']
  rescue Failed => e
    write(account_id, user_id, mine.to_h.except('key').merge('ended' => true)) if e.message == 'ended'
    raise
  ensure
    Redis::Alfred.delete(lock) if held
  end

  def revoke(set, key)
    HTTParty.post("#{MidyafSignin.places(set)[:token]}/revoke", timeout: 8, follow_redirects: false, body: { token: key })
  rescue StandardError => e
    Rails.logger.warn("[mailbox] revoke: #{e.class}")
  end

  # the person disconnects, or leaves the account: the key is taken back at Zoho too
  def forget(account_id, user_id)
    mine = settings(account_id, user_id)
    set = company(account_id)
    revoke(set, crypt.decrypt_and_verify(mine[:key])) if set && mine[:key].present?
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  ensure
    row(account_id, user_id)&.destroy!
    Redis::Alfred.delete("SB_MAILBOX_KEY::#{account_id}:#{user_id}")
  end

  # ---- one person's open mailbox
  def open(account_id, user_id)
    Box.new(account_id, user_id)
  end

  # Zoho sends names, subjects and addresses ready for a web page (&quot;…&lt;); the page expects plain text
  def text(value)
    x = CGI.unescapeHTML(value.to_s).delete("\u0000").strip
    x == 'Not Provided' ? '' : x
  end

  class Box # rubocop:disable Metrics/ClassLength
    M = MidyafMailbox

    def initialize(account_id, user_id)
      @account = account_id
      @user = user_id
      @mine = M.settings(account_id, user_id)
      @set = M.company(account_id) or raise Failed, 'off'
      raise Failed, @mine[:ended] ? 'ended' : 'none' if @mine[:key].blank?
      raise Failed, 'ended' if @mine[:client] != @set['client']
    end

    def folders
      [{ id: PORTAL, name: 'Portal', kind: 'Portal', path: '/Portal' }] + ask(:get, '/folders').filter_map do |f|
        next unless f['folderId'].to_s.match?(ID)

        { id: f['folderId'].to_s, name: M.text(f['folderName']), kind: f['folderType'].to_s, path: M.text(f['path']) }
      end
    end

    # Zoho's list of folders has no numbers. One question without a folder gives the unread mails of all of them (measured 25 Dec 2026), because the person's own rules sort new mails into own folders
    def unread(folder = nil)
      ours, rest = fresh.partition { |m| m[:portal] }
      here = rest.map { |m| m[:folder] }.tally
      { unread: folder.present? ? here[id(folder)].to_i : rest.size, portal: ours.size, folders: here }
    end

    # clean: without the mails of the system (inbox and sent). They are left out here, so a page can need more than one question to be full; "next" is where the following page starts
    def list(folder:, start: 1, only: nil, words: nil, clean: false)
      start = start.to_i.clamp(1, 20_000)
      return sieve(start, 200) { |at, most| system_mails(at, most, only) } if folder == PORTAL && words.blank?
      return sieve(start, 100) { |at, most| view(folder, only, at, most).map { |m| short(m) }.map { |m| m[:portal] ? nil : m } } if clean && words.blank?

      if words.present?
        rows = ask(:get, '/messages/search', query: { searchKey: key_of(words, only), start: start, limit: PAGE, includeto: true, receivedTime: (Time.now.to_i + 60) * 1000 })
      else
        rows = view(folder, only, start, PAGE)
      end
      { mails: rows.map { |m| short(m) }, more: rows.size >= PAGE, next: start + rows.size }
    end

    def thread(number)
      ask(:get, '/messages/view', query: { threadId: id(number), limit: 50, includeto: true, includesent: true, includearchive: true }).map { |m| short(m) }.sort_by { |m| m[:at] }
    end

    def read(folder, message, files: false)
      spot = "/folders/#{id(folder)}/messages/#{id(message)}"
      # three small questions at once: the text, who it went to, and the files if there are any
      jobs = [-> { ask(:get, "#{spot}/content", query: { includeBlockContent: true }) }, -> { ask(:get, "#{spot}/details") }]
      jobs << -> { ask(:get, "#{spot}/attachmentinfo", query: { includeInline: true }) } if files
      access # one new key for all of them
      body, about, more = jobs.map { |j| Thread.new { Thread.current.report_on_exception = false; j.call } }.map(&:value)
      { id: message.to_s, folder: folder.to_s, html: body['content'].to_s, to: M.text(about['toAddress']), cc: M.text(about['ccAddress']), bcc: M.text(about['bccAddress']), reply: M.text(about['replyTo']),
        files: listed(more, 'attachments'), inline: listed(more, 'inline') }
    end

    def file(folder, message, attachment)
      raw(:get, "/folders/#{id(folder)}/messages/#{id(message)}/attachments/#{id(attachment)}")
    end

    def inline(folder, message, cid)
      raise Failed, 'bad' unless cid.to_s.match?(CID)

      raw(:get, "/folders/#{id(folder)}/messages/#{id(message)}/inline", query: { contentId: cid })
    end

    def act(what, messages, folder: nil, to: nil)
      ids = Array.wrap(messages).map { |x| id(x) }.first(100)
      raise Failed, 'bad' if ids.empty?

      if what == 'delete' # to the bin; from the bin for good
        ids.first(25).each { |x| ask(:delete, "/folders/#{id(folder)}/messages/#{x}") }
        return
      end
      mode = MODES[what] or raise Failed, 'bad'
      body = { mode: mode, messageId: ids }
      body[:destfolderId] = id(to) if what == 'move'
      body[:flagid] = what == 'flag' ? 'important' : 'flag_not_set' if mode == 'setFlag'
      ask(:put, '/updatemessage', body: body)
    end

    def signature
      answer = ask(:get, '/signature', about_me: true)
      answer = Array.wrap(answer)
      (answer.first || {})['content'].to_s
    rescue Failed => e
      raise if %w[slow ended].include?(e.message)

      ''
    end

    def upload(name, data)
      raise Failed, 'big' if data.bytesize > FILE

      name = name.to_s.tr("\\/\u0000\r\n", '-').strip.last(150)
      got = Array.wrap(ask(:post, '/messages/attachments', query: { fileName: name.presence || 'file', isInline: false }, raw: data)).first || {}
      raise Failed, 'provider' if got['storeName'].blank?

      { storeName: got['storeName'].to_s, attachmentPath: got['attachmentPath'].to_s, attachmentName: got['attachmentName'].to_s, name: name, size: data.bytesize }
    end

    # forwarding: the files of the old message are given to the new one, without a way through the person's computer
    def carry(folder, message, files)
      Array.wrap(files).first(10).map { |f| upload(f['name'], file(folder, message, f['id'])) }
    end

    def send_mail(wish, draft: false)
      from = (@mine[:from] || []).map { |f| f['address'] }
      sender = from.find { |a| a.casecmp?(wish['from'].to_s) } || from.first || @mine[:address]
      to, cc, bcc = %w[to cc bcc].map { |k| people(wish[k], strict: !draft) }
      raise Failed, 'nobody' if !draft && (to + cc + bcc).empty?

      body = { fromAddress: sender, toAddress: to.join(','), ccAddress: cc.join(','), bccAddress: bcc.join(','), subject: wish['subject'].to_s.tr("\r\n", ' ').first(900), content: wish['html'].to_s.first(4_000_000), mailFormat: 'html', encoding: 'UTF-8' }.compact_blank
      files = Array.wrap(wish['files']).first(30).map { |f| f.slice('storeName', 'attachmentPath', 'attachmentName').transform_values(&:to_s) }
      body[:attachments] = files if files.any?
      body[:askReceipt] = 'yes' if wish['receipt'].to_s == 'true'
      if draft
        body[:mode] = 'draft'
        body[:inReplyTo] = old_number(wish['answerFolder'], wish['answer']) if wish['answer'].present?
      elsif wish['at'].present? then body.merge!(later(wish['at'].to_i))
      end
      answer = draft ? nil : wish['answer'].presence
      body[:action] = 'reply' if answer
      ask(:post, answer ? "/messages/#{id(answer)}" : '/messages', body: body.compact)
      # a draft that became a message is not needed any more
      if wish['draft'].to_s.match?(ID) && wish['draftFolder'].to_s.match?(ID)
        begin
          ask(:delete, "/folders/#{wish['draftFolder']}/messages/#{wish['draft']}")
        rescue Failed => e
          Rails.logger.warn("[mailbox] old draft: #{e.message}")
        end
      end
      true
    end

    private

    def view(folder, only, start, most)
      ask(:get, '/messages/view', query: { folderId: id(folder), start: start, limit: most, includeto: true }.merge({ 'unread' => { status: 'unread' }, 'flag' => { flaggedMails: true }, 'files' => { attachedMails: true } }[only] || {}))
    end

    # unread mails of all folders where mails arrive, newest first, up to 600
    def fresh
      away = Rails.cache.fetch("SB_MAILBOX_AWAY::#{@account}:#{@user}", expires_in: 1.day) { folders.select { |f| f[:kind] != 'Inbox' && f[:kind] != 'Portal' }.map { |f| f[:id] } }
      all = []
      3.times do |i|
        rows = ask(:get, '/messages/view', query: { start: (i * 200) + 1, limit: 200, status: 'unread', includeto: true })
        all.concat(rows)
        break if rows.size < 200
      end
      all.map { |m| short(m) }.reject { |m| away.include?(m[:folder]) }
    end

    # all mails from the system's address, wherever they are; nil = not one of the system's own (people write from that address too)
    def system_mails(start, most, only)
      # the search knows no "unread"
      return fresh.drop(start - 1).first(most).map { |m| m if m[:portal] } if only == 'unread'

      key = ["sender:#{MidyafMails.address}", { 'files' => 'has:attachment', 'flag' => 'has:flags' }[only]].compact.join('::')
      ask(:get, '/messages/search', query: { searchKey: key, start: start, limit: most, includeto: true, receivedTime: (Time.now.to_i + 60) * 1000 }).map { |m| short(m) }.map { |m| m if m[:portal] }
    end

    # a full page out of a list with holes: at most four questions
    def sieve(start, most)
      kept = []
      more = true
      4.times do
        rows = yield(start, most)
        rows.each do |m|
          start += 1
          kept << m if m
          return { mails: kept, more: true, next: start } if kept.size >= PAGE
        end
        break unless (more = rows.size >= most)
      end
      { mails: kept, more: more, next: start }
    end

    def id(value)
      value.to_s.match?(ID) ? value.to_s : raise(Failed, 'bad')
    end

    # the number the mail itself carries, so a saved reply stays in its conversation
    def old_number(folder, message)
      ask(:get, "/folders/#{id(folder)}/messages/#{id(message)}/header")['headerContent'].to_s[/^message-id:\s*(<[^<>\s]{3,900}>)/i, 1]
    rescue Failed => e
      raise if e.message == 'slow'
    end

    def later(at)
      raise Failed, 'time' unless at > Time.now.to_i + 120 && at < 1.year.from_now.to_i

      zone = ActiveSupport::TimeZone[@mine[:zone].presence || 'Asia/Riyadh'] || ActiveSupport::TimeZone['Asia/Riyadh']
      time = Time.at(at).in_time_zone(zone)
      { isSchedule: true, scheduleType: 6, timeZone: "GMT #{time.formatted_offset.sub(/\A\+0?/, '').sub(/\A-0/, '-')} (#{zone.tzinfo.name})", scheduleTime: time.strftime('%m/%d/%Y %H:%M:%S') }
    end

    def people(value, strict: true)
      all = Array.wrap(value).map { |x| x.to_s.strip }.reject(&:empty?).uniq { |x| x.downcase }.first(100)
      bad = all.grep_v(/\A[^\s@,;<>"]+@[^\s@,;<>"]+\.[^\s@,;<>"]{2,}\z/)
      raise Failed, 'address' if strict && bad.any?

      all - bad
    end

    # every word must be in the mail; from: to: subject: look in one place. "::" , and " are Zoho's own signs and never pass through from the box
    def key_of(words, only)
      parts = words.to_s.gsub(/::|[,"\r\n]/, ' ').squish.first(200).gsub(/\b(from|to|subject):\s+/i, '\1:').split.first(8).map do |w|
        kind, rest = w.match(/\A(from|to|subject):(.+)\z/i)&.captures
        kind ? "#{{ 'from' => 'sender', 'to' => 'to', 'subject' => 'subject' }[kind.downcase]}:#{rest.delete(':')}" : "entire:#{w.delete(':')}"
      end.reject { |x| x.end_with?(':') }
      raise Failed, 'bad' if parts.empty?

      parts << { 'files' => 'has:attachment', 'flag' => 'has:flags' }[only]
      parts.compact.join('::')
    end

    def listed(more, kind)
      Array.wrap(more.is_a?(Hash) ? more[kind] : nil).map { |f| { id: f['attachmentId'].to_s, name: M.text(f['attachmentName']), size: f['attachmentSize'].to_i, cid: f['cid'] || f['contentId'] }.compact }
    end

    def short(m)
      { id: m['messageId'].to_s, folder: m['folderId'].to_s, thread: m['threadId'].to_s[/\A[1-9]\d*\z/], count: m['threadCount'].to_i, from: M.text(m['fromAddress']), name: M.text(m['sender']), to: M.text(m['toAddress']), cc: M.text(m['ccAddress']),
        subject: M.text(m['subject']), words: M.text(m['summary']).squish.first(220), at: (m['receivedTime'] || m['receivedtime'] || m['sentDateInGMT']).to_i / 1000, unread: %w[0 unread].include?(m['status'].to_s), flag: !['', '0', 'flag_not_set'].include?(m['flagid'].to_s),
        files: m['hasAttachment'].to_s.match?(/\A(1|true)\z/), inline: m['hasInline'].to_s == 'true', answered: m['status2'].to_s.match?(/reply|\A1\z/),
        portal: MidyafMails.ours?(M.text(m['fromAddress']), M.text(m['sender']), M.text(m['subject'])) || nil }.compact
    end

    def access(fresh: false)
      M.access(@account, @user, @mine, @set, fresh: fresh)
    end

    def go(method, path, query, body, raw, about_me, fresh)
      head = { 'Authorization' => "Zoho-oauthtoken #{access(fresh: fresh)}", 'Accept' => 'application/json' }
      head['Content-Type'] = raw ? 'application/octet-stream' : 'application/json' if raw || body
      count
      HTTParty.public_send(method, "#{M.host(@set)}/api/accounts#{"/#{@mine[:box]}" unless about_me}#{path}", { headers: head, query: query, body: raw || body&.to_json, timeout: raw ? 60 : 20, follow_redirects: false }.compact)
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, SystemCallError, OpenSSL::SSL::SSLError => e
      Rails.logger.error("[mailbox] #{e.class}")
      raise Failed, 'provider'
    end

    def answer(method, path, query: nil, body: nil, raw: nil, about_me: false)
      got = go(method, path, query, body, raw, about_me, false)
      got = go(method, path, query, body, raw, about_me, true) if got.code == 401
      return got if got.code.between?(200, 299)

      why = got.parsed_response.is_a?(Hash) ? got.parsed_response.dig('data', 'errorCode').to_s[/\A[\w -]{1,60}\z/] : nil
      # never the message itself, only where it went wrong
      Rails.logger.error("[mailbox] #{method} #{path.gsub(/\d{4,}/, 'N')} #{got.code} #{why}")
      raise Failed, 'slow' if got.code == 429 || why.to_s.match?(/THROTTL|LIMIT|TOO_MANY/i)
      raise Failed, 'gone' if got.code == 404
      raise Failed, 'refused' if [401, 403].include?(got.code)

      raise Failed, 'provider'
    end

    def ask(method, path, **more)
      got = answer(method, path, **more).parsed_response
      got = JSON.parse(got) if got.is_a?(String) && got.start_with?('{')
      data = got.is_a?(Hash) ? got['data'] : nil
      data.nil? ? [] : data
    end

    def raw(method, path, query: nil)
      answer(method, path, query: query).body.to_s
    end

    # how busy the connection is, for the question whether Zoho's limit counts for each person or for the company (no names, one hour)
    def count
      minute = Time.now.to_i / 60
      ["SB_MAILBOX_N::#{@account}:#{minute}", "SB_MAILBOX_N::#{@account}:#{@user}:#{minute}"].each { |k| Redis::Alfred.incr(k); Redis::Alfred.expire(k, 3600) }
    end
  end
end

# what people write and look for never reaches a log
Rails.application.config.filter_parameters += [/\Asb_mail/]

Rails.application.config.to_prepare do
  AccountUser.after_destroy_commit { MidyafMailbox.forget(account_id, user_id) if MidyafMailbox.row(account_id, user_id) }
end

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id/midyaf_mailbox', format: false, defaults: { format: 'json' } do
    get '', to: 'api/v1/accounts/midyaf_mailbox#show'
    delete '', to: 'api/v1/accounts/midyaf_mailbox#destroy'
    %w[folders unread thread read file inline signature].each { |x| get x, to: "api/v1/accounts/midyaf_mailbox##{x}" }
    %w[connect finish list act upload carry write].each { |x| post x, to: "api/v1/accounts/midyaf_mailbox##{x}" }
  end
end
