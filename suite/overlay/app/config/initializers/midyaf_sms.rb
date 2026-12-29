# frozen_string_literal: true

# Text messages (SMS) of a hotel through the company it has a contract with: Taqnyat, Corbit or 4jawaly, the hotel chooses (owner, 28 and 29 Dec 2026).
#   1. Service messages to one guest, sent from here: booking confirmation, arrival reminder, "our WhatsApp reply did not reach you". Each one shows
#      whether it arrived. Nothing is sent before an administrator connects the company and switches the message on.
#   2. Advertising: Saudi rules (CST, "Curbing SPAM", 4.6.5) do not let a program hand an advertising campaign to the SMS company. So this file only
#      prepares one: guests who agreed, minus those who asked to stop, the cost and the allowed hours. The hotel downloads the list and sends it on
#      the company's own website. There is no way in here to send an advertisement, and there must not be one.
# From 1 Jan 2027 every text is registered with the SMS company first. Therefore staff never write a free text: they fill in the values of a saved one
# (TEXTS), and a saved text can carry the number or name it was registered under ("ref").
# Kept for each hotel in MIDYAF_SMS: { provider, key (sealed), sender, ad, name, price, limit, on, tested, hook, phrase, remind: { on, days, hour },
# backup, thanks, texts: { "confirm.ar": { body, ref } } }. In midyaf_log: 'sms' = one message, 'smsok' = agreed or stopped (the newest line of a number
# counts, the older ones are the proof), 'smsad' = an advertising campaign.
module MidyafSms
  CONFIG = 'MIDYAF_SMS'
  ZONE = 'Asia/Riyadh'
  COMPANIES = { 'taqnyat' => ENV.fetch('MIDYAF_TAQNYAT_URL', 'https://api.taqnyat.sa'), 'corbit' => ENV.fetch('MIDYAF_CORBIT_URL', 'https://api.corbit.sa'),
                'jawaly' => ENV.fetch('MIDYAF_JAWALY_URL', 'https://api-sms.4jawaly.com') }.freeze
  # riyals for one message part; only an estimate until the administrator writes the price of the own contract
  PRICE = { 'taqnyat' => 0.106, 'corbit' => 0.11, 'jawaly' => 0.14 }.freeze
  LANGS = %w[ar en].freeze
  # what a message may contain. 70 letters are one Arabic message, 160 one English message
  TEXTS = {
    'confirm' => { vars: %w[booking arrival], ar: '%s: تم تأكيد حجزك رقم {booking} والوصول {arrival}. أهلاً بك.', en: '%s: your booking {booking} is confirmed, arrival {arrival}. See you soon.' },
    'remind' => { vars: %w[booking arrival], ar: '%s: ننتظرك يوم {arrival}، ورقم حجزك {booking}. أهلاً بك.', en: '%s: we look forward to welcoming you on {arrival}. Your booking number is {booking}. See you soon.' },
    'backup' => { vars: [], ar: '%s: أرسلنا لك رداً على واتساب ولم يصلك. راسلنا لنساعدك.', en: '%s: we answered you on WhatsApp but it did not reach you. Please write to us again.' },
    'stopped' => { vars: [], ar: '%s: أوقفنا الرسائل الدعائية إلى رقمك حسب طلبك.', en: '%s: as you asked, you will not get advertising messages from us any more.' }
  }.freeze
  HOW = %w[form whatsapp site phone reception list].freeze
  STOP = /\A\s*(إيقاف|ايقاف|أوقف الرسائل|اوقف الرسائل|إلغاء الاشتراك|الغاء الاشتراك|stop|unsubscribe)\s*[.!]?\s*\z/i
  ASK_AGAIN = [1, 4, 15, 60, 240, 720].freeze # minutes until Corbit is asked again whether a message arrived
  # Ramadan (Umm al-Qura): advertising is allowed at other hours
  RAMADAN = [%w[2027-02-08 2027-03-08], %w[2028-01-28 2028-02-25], %w[2029-01-16 2029-02-13], %w[2030-01-05 2030-02-03], %w[2030-12-26 2031-01-23], %w[2031-12-16 2032-01-13]].freeze
  # WhatsApp held an advertisement back, or the guest asked for none: that must not come back as a text message
  NOT_BACKUP = [130_472, 131_049, 131_050].freeze
  MONTHS = %w[يناير فبراير مارس أبريل مايو يونيو يوليو أغسطس سبتمبر أكتوبر نوفمبر ديسمبر].freeze

  class Failed < StandardError; end

  module_function

  # ---- settings
  def settings(account = nil)
    (MidyafAccount.row(CONFIG, account)&.value || {}).to_h.deep_stringify_keys.except('account')
  end

  def change(account = nil)
    row = MidyafAccount.row!(CONFIG, account)
    row.with_lock { MidyafAccount.put(row, yield((row.value || {}).to_h.deep_stringify_keys.except('account'))) }
  end

  def crypt
    MidyafSignin.crypt('midyaf text messages')
  end

  def ready?(set)
    set['key'].present? && set['on'] == true
  end

  # the company and its key. The key is tried before it is kept, so a wrong one never replaces a good one.
  def connect(wish)
    provider = wish[:provider].to_s
    raise Failed, 'provider' unless COMPANIES.key?(provider)

    was = settings
    key = wish[:key].to_s.strip
    # 4jawaly gives two: a key and a secret. Kept as one, the way Basic sign-in wants them
    key = [key, wish[:secret].to_s.strip].then { |two| two.any?(&:present?) ? two.each { |x| raise Failed, 'key' unless x.match?(/\A[!-9;-~]{4,140}\z/) }.join(':') : '' } if provider == 'jawaly'
    raise Failed, 'key' unless key.empty? ? was['provider'] == provider && was['key'] : key.match?(/\A[\x21-\x7E]{10,300}\z/)

    sealed = key.empty? ? was['key'] : crypt.encrypt_and_sign(key)
    look = company({ 'provider' => provider, 'key' => sealed })
    change do |now|
      same = now['provider'] == provider
      now = now.merge('provider' => provider, 'key' => sealed, 'hook' => now['hook'] || SecureRandom.urlsafe_base64(32), 'phrase' => now['phrase'] || SecureRandom.alphanumeric(24))
      same ? now : now.except('sender', 'ad', 'price', 'on', 'tested').merge('texts' => (now['texts'] || {}).transform_values { |t| t.except('ref') }) # names, prices and registered texts belong to the other company
    end
    Rails.cache.write(cache_key, look, expires_in: 5.minutes)
  end

  def save(wish)
    set = {}
    { sender: /\A[A-Za-z0-9 ._-]{2,11}\z/, ad: /\A[A-Za-z0-9 ._-]{1,8}-AD\z/i }.each do |k, good|
      next unless wish.key?(k)

      text = wish[k].to_s.strip
      raise Failed, k.to_s unless text.empty? || text.match?(good)

      set[k.to_s] = text.sub(/-ad\z/i, '-AD')
    end
    raise Failed, 'sender' if set['sender'].to_s.end_with?('-AD')

    if wish.key?(:name)
      set['name'] = wish[:name].to_s.squish
      raise Failed, 'name' unless set['name'].match?(/\A[^{}<>]{2,30}\z/)
    end
    set['price'] = wish[:price].to_f.clamp(0.0, 5.0).round(4) if wish.key?(:price)
    set['limit'] = wish[:limit].to_i.clamp(1, 5000) if wish.key?(:limit)
    %i[backup thanks].each { |k| set[k.to_s] = flag(wish[k]) if wish.key?(k) }
    if (r = wish[:remind])
      set['remind'] = { 'on' => flag(r[:on]), 'days' => r[:days].to_i.clamp(0, 7), 'hour' => r[:hour].to_i.clamp(9, 21) }
    end
    change { |was| was.merge(set) }
  end

  def flag(value)
    ActiveModel::Type::Boolean.new.cast(value) || false
  end

  def switch(value)
    change do |was|
      raise Failed, 'key' unless was['key']
      raise Failed, 'sender' if value && was['sender'].blank?
      raise Failed, 'name' if value && was['name'].blank?

      was.merge('on' => value)
    end
  end

  def forget
    change { |was| was.except('provider', 'key', 'sender', 'ad', 'on', 'tested', 'price') }
    Rails.cache.delete(cache_key)
  end

  # ---- the saved texts
  def text_of(set, what, lang)
    set.dig('texts', "#{what}.#{lang}", 'body').presence || format(TEXTS.fetch(what)[lang.to_sym], set['name'].presence || '—')
  end

  # the rules for registered texts that matter here: known values, each once, none first or last, words between two of them
  def write_text(what, lang, body, ref)
    raise Failed, 'what' unless TEXTS.key?(what) && LANGS.include?(lang)

    body = body.to_s.strip.gsub(/[ \t]+/, ' ')
    ref = ref.to_s.strip
    raise Failed, 'body' unless body.length.between?(10, 500)
    raise Failed, 'ref' unless ref.empty? || ref.match?(/\A[\p{L}\p{N} ._-]{1,100}\z/)

    vars = body.scan(/\{([^{}]*)\}/).flatten
    rest = body.split(/\{[^{}]*\}/, -1)
    raise Failed, 'vars' if (vars - TEXTS[what][:vars]).any? || vars.uniq.size < vars.size || rest.join.match?(/[{}]/)
    raise Failed, 'edges' if vars.any? && !(rest.all? { |x| x.scan(/[\p{L}\p{N}]/).size >= 2 })

    change { |was| was.merge('texts' => (was['texts'] || {}).merge("#{what}.#{lang}" => { 'body' => body, 'ref' => ref }.compact_blank)) }
  end

  def fill(text, vars)
    text.gsub(/\{(\w+)\}/) { vars[Regexp.last_match(1)].to_s }
  end

  # how many messages the company counts for a text
  def parts(text)
    plain = text.match?(/\A[ -~\n£¥èéùìòÇØøÅåΔΦΓΛΩΠΨΣΘΞÆæßÉÄÖÑÜ§¿äöñüà¡¤]*\z/) && !text.match?(/[`]/)
    size = plain ? text.length + text.count('^{}\\[~]|€') : text.encode('UTF-16LE').bytesize / 2
    one, more = plain ? [160, 153] : [70, 67]
    size <= one ? 1 : (size.to_f / more).ceil
  end

  def day(date, lang)
    lang == 'en' ? date.strftime('%-d %B %Y') : "#{date.day} #{MONTHS[date.month - 1]} #{date.year}"
  end

  def values(what, lang, wish)
    given = {}
    if TEXTS[what][:vars].include?('booking')
      given['booking'] = wish[:booking].to_s.strip
      raise Failed, 'booking' unless given['booking'].match?(/\A[A-Za-z0-9][A-Za-z0-9\-]{0,19}\z/)
    end
    if TEXTS[what][:vars].include?('arrival')
      date = Date.iso8601(wish[:arrival].to_s) rescue raise(Failed, 'arrival') # rubocop:disable Style/RescueModifier
      raise Failed, 'arrival' unless date.between?(today, today + 730)

      given['arrival'] = day(date, lang)
      given['date'] = date.iso8601
    end
    given
  end

  def today
    Time.current.in_time_zone(ZONE).to_date
  end

  # a Saudi mobile, or nothing: an SMS abroad has another price and other rules
  def mobile(text)
    MidyafCodes.clean(text)&.then { |to| to if to.match?(/\A9665\d{8}\z/) }
  end

  # ---- one service message to one guest. at = send it later
  def order(account, what:, to:, lang:, vars: {}, user: nil, chat: nil, contact: nil, at: nil)
    set = settings(account)
    raise Failed, 'off' unless ready?(set)

    number = mobile(to) or raise Failed, 'mobile'
    lang = LANGS.include?(lang) ? lang : 'ar'
    text = fill(text_of(set, what, lang), vars)
    raise Failed, 'twice' if at.nil? && !Redis::Alfred.set(same_key(account.id, number, text), 1, nx: true, ex: 10.minutes.to_i)

    data = { to: number, what: what, lang: lang, vars: vars, text: text, parts: parts(text), price: set['price'] || PRICE[set['provider']], state: at ? 'waiting' : 'ready', at: at&.to_i, contact: contact&.id, name: contact&.name.to_s.first(80).presence }.compact
    MidyafLog.add('sms', account: account.id, user: user, chat: chat, data: data)
  end

  def same_key(account_id, number, text)
    "midyaf_sms_same::#{account_id}::#{number}::#{Digest::SHA256.hexdigest(text)[0, 16]}"
  end

  # takes a message that is ready or due and hands it to the company. Only one process gets it, and one that was taken is never sent again.
  def deliver(id)
    row = MidyafLog.run("UPDATE midyaf_log SET data = data || '{\"state\": \"sending\"}' WHERE id = ? AND kind = 'sms' AND data->>'state' IN ('ready', 'waiting', 'due') RETURNING *", id).first or return
    account = Account.find(row['account_id'])
    MidyafAccount.with(account) do
      data = row['data']
      now = begin
        set = settings(account)
        raise Failed, 'off' unless ready?(set)
        raise Failed, 'limit' if count("day::#{account.id}::#{today}", 2.days.to_i) > (set['limit'] || 200).to_i
        raise Failed, 'often' if count("one::#{account.id}::#{data['to']}::#{today}", 2.days.to_i) > 6

        hand_over(set, data)
      rescue Failed => e
        { 'state' => 'failed', 'why' => e.message }
      rescue StandardError => e
        Rails.logger.error("[sms] #{e.class}")
        lost?(e) ? { 'state' => 'unknown' } : { 'state' => 'failed', 'why' => 'network' }
      end
      Redis::Alfred.delete(same_key(account.id, data['to'], data['text'])) if now['state'] == 'failed' # so it can be tried again at once
      done = data.merge('provider' => settings(account)['provider'], 'sent' => Time.now.to_i).merge(now)
      MidyafLog.run('UPDATE midyaf_log SET data = ?, ref = ? WHERE id = ? RETURNING id, data', done.except('ref').to_json, now['ref'], row['id'])
      done
    end
  end

  # the line was cut after the request had gone out: nobody knows whether the message was sent, so it is not sent again
  def lost?(error)
    error.is_a?(Net::ReadTimeout) || error.is_a?(EOFError) || error.is_a?(Errno::ECONNRESET)
  end

  def count(name, seconds)
    n = Redis::Alfred.incr("midyaf_sms::#{name}").to_i
    Redis::Alfred.expire("midyaf_sms::#{name}", seconds) if n == 1
    n
  end

  # ---- the companies
  def call(set, verb, path, body = nil)
    secret = crypt.decrypt_and_verify(set['key'])
    head = { 'Authorization' => set['provider'] == 'jawaly' ? "Basic #{Base64.strict_encode64(secret)}" : "Bearer #{secret}", 'Accept' => 'application/json', 'Accept-Language' => 'en' }
    head['Content-Type'] = 'application/json' if body
    head['X-Allow-Duplicate'] = 'true' if body && set['provider'] == 'corbit' # the same text twice is stopped here, by order()
    got = HTTParty.public_send(verb, "#{COMPANIES.fetch(set['provider'])}#{path}", headers: head, body: body&.to_json, open_timeout: 6, read_timeout: 14, follow_redirects: false)
    said = got.parsed_response
    said = (JSON.parse(said) rescue {}) if said.is_a?(String) # rubocop:disable Style/RescueModifier
    [got.code, said.is_a?(Hash) ? said : {}]
  end

  # their many error numbers in the few words an administrator can do something about
  def refused(set, code, said)
    number = (said['errorCode'] || said['code'] || said['statusCode']).to_s
    Rails.logger.error("[sms] #{set['provider']} answered #{code} #{number[0, 24]}")
    raise Failed, 'busy' if code == 429 || code >= 500
    raise Failed, 'key' if code == 401 || said['is_token_expired'] == true # 4jawaly says it with 400

    raise Failed, case set['provider']
                  when 'corbit'
                    case number
                    when 'INSUFFICIENT_BALANCE', 'C-07001' then 'balance'
                    when 'C-04001' then 'sender'
                    when /\AC-150/ then 'text'
                    else { 402 => 'balance', 403 => 'rights' }[code] || 'refused'
                    end
                  when 'jawaly' then jawaly_why(said)
                  else
                    case number.to_i
                    when 2, 3 then 'balance'
                    when 13, 14, 16, 24 then 'sender'
                    when 15, 103 then 'number'
                    when 101, 102 then 'rights'
                    when 130..139 then 'text'
                    else { 402 => 'balance', 403 => 'rights' }[code] || 'refused'
                    end
                  end
  end

  # 4jawaly explains in words, not in numbers. The words go to the log without any number in them, so that new ones can be added here
  def jawaly_why(said)
    first = Array(said['messages']).grep(Hash).first || {}
    return 'number' if first['err_text'].blank? && Array(first['error_numbers']).any?

    text = (first['err_text'].presence || said['message']).to_s
    Rails.logger.error("[sms] jawaly: #{text.gsub(/\d{4,}/, '#')[0, 160]}")
    case text
    when /رصيد|باقة|balance|credit|package/i then 'balance'
    when /مرسل|sender/i then 'sender'
    when /قالب|نص|template|text/i then 'text'
    when /رقم|أرقام|number|mobile/i then 'number'
    else 'refused'
    end
  end

  # { ref, state } of a message the company took
  def hand_over(set, data)
    ref = set.dig('texts', "#{data['what']}.#{data['lang']}", 'ref')
    vars = data['vars'].to_h.slice(*TEXTS[data['what']][:vars])
    if set['provider'] == 'corbit'
      body = ref ? { templateId: ref, vars: corbit_vars(set, ref, data, vars) } : { senderName: set['sender'], messageBody: data['text'] }
      code, said = call(set, :post, '/api/v1/send', body.merge(number: data['to'], sendAtOption: 'Now'))
      id = said.dig('data', 'message', 'id') if said['data'].is_a?(Hash)
      refused(set, code, said) unless code.between?(200, 299) && id
      { 'ref' => id, 'state' => 'sent', 'next' => Time.now.to_i + 60, 'asked' => 0 }
    elsif set['provider'] == 'jawaly'
      # always the whole text, a registered one too. Its public guide has no way to ask whether a message arrived, so it stays "sent"
      code, said = call(set, :post, '/api/v1/account/area/sms/send', { messages: [{ text: data['text'], numbers: [data['to']], sender: set['sender'] }] })
      first = Array(said['messages']).grep(Hash).first
      took = code.between?(200, 299) && [nil, 200].include?(said['code']) && (first ? first['err_text'].blank? && Array(first['error_numbers']).empty? : said['job_id'].present?)
      refused(set, code, said) unless took
      { 'ref' => said['job_id'].presence&.to_s || "j#{SecureRandom.hex(8)}", 'state' => 'sent' }
    else
      body = ref ? { templateName: ref, campaignName: "midyaf-#{data['what']}", variables: vars } : { body: data['text'] }
      code, said = call(set, :post, '/v1/messages', body.merge(recipients: [data['to']], sender: set['sender']))
      raise Failed, 'number' if said['statusCode'].to_i == 201 && said['accepted'].to_s.exclude?(data['to'])

      refused(set, code, said) unless said['statusCode'].to_i == 201
      { 'ref' => said['messageId'].to_s, 'state' => 'sent' }.merge(said['cost'].to_f.positive? ? { 'cost' => said['cost'].to_f } : {})
    end
  end

  # Corbit has its own list of names for the values: ours are given in the order in which they stand in the text
  def corbit_vars(set, ref, data, vars)
    names = Rails.cache.fetch("midyaf_sms_vars::#{MidyafAccount.id}::#{ref}", expires_in: 1.hour) do
      code, said = call(set, :get, "/api/v1/registered-templates/#{ERB::Util.url_encode(ref)}")
      refused(set, code, said) unless code == 200 && said['data'].is_a?(Hash)
      Array(said['data']['variables']).sort_by { |v| v['position'].to_i }.pluck('key')
    end
    mine = text_of(set, data['what'], data['lang']).scan(/\{(\w+)\}/).flatten
    raise Failed, 'text' unless names.size == mine.size

    names.zip(mine).to_h { |theirs, ours| [theirs, vars[ours].to_s] }
  end

  def cache_key
    "midyaf_sms_company::#{MidyafAccount.id}"
  end

  # balance and sender names: { balance, currency, ends, senders: [{ name, ok }], at }
  def company(set)
    if set['provider'] == 'corbit'
      code, said = call(set, :post, '/api/v1/get-balance')
      refused(set, code, said) unless code == 200 && said['data'].is_a?(Hash)
      _, names = call(set, :get, '/api/v1/sendernames')
      { balance: said['data']['balance'].to_f, senders: Array(names['data']).grep(Hash).map { |s| { name: s['name'].to_s, ok: s['status'].to_s == 'approved' } }, at: Time.now.to_i }
    elsif set['provider'] == 'jawaly'
      code, said = call(set, :get, '/api/v1/account/area/me/packages?is_active=1&page=1&page_size=10&order_by=id&order_by_type=desc&return_collection=0')
      refused(set, code, said) unless code == 200 && said.key?('total_balance')
      _, names = call(set, :get, '/api/v1/account/area/senders?status=1&page=1&page_size=100&return_collection=1')
      list = names['items'].is_a?(Hash) ? names['items']['data'] : names['items']
      { balance: said['total_balance'].to_s.delete(',').to_f, senders: Array(list).grep(Hash).map { |s| { name: s['sender_name'].to_s, ok: s['status'].nil? || s['status'].to_s.match?(/\A(1|true|active|approved)\z/i) } }, at: Time.now.to_i }
    else
      code, said = call(set, :get, '/account/balance')
      refused(set, code, said) unless code == 200 && said.key?('balance')
      _, names = call(set, :get, '/v1/messages/senders')
      { balance: said['balance'].to_s.delete(',').to_f, currency: said['currency'].to_s, ends: said['accountExpiryDate'].to_s.first(30).presence, at: Time.now.to_i,
        senders: Array(names['senders']).grep(Hash).map { |s| { name: s['senderName'].to_s, ok: s['status'].to_s.match?(/\A(active|approved|1|true)\z/i) } } }
    end
  end

  def look(fresh: false)
    set = settings
    return unless set['key']

    Rails.cache.delete(cache_key) if fresh
    Rails.cache.fetch(cache_key, expires_in: 5.minutes) { company(set) }
  rescue Failed => e
    { error: e.message }
  rescue StandardError => e
    Rails.logger.error("[sms] #{e.class}")
    { error: 'network' }
  end

  # ---- did it arrive?
  WORDS = { 'delivrd' => 'delivered', 'delivered' => 'delivered', 'dlvrd' => 'delivered', 'undeliv' => 'failed', 'undelivered' => 'failed', 'undeliverable' => 'failed', 'rejectd' => 'failed', 'rejected' => 'failed', 'expired' => 'failed', 'failed' => 'failed', 'deleted' => 'failed' }.freeze

  def arrived(row, state)
    return if row.nil? || %w[delivered cancelled].include?(row['data']['state'])

    MidyafLog.change(row['id'], row['data'].except('next', 'asked').merge('state' => state, 'done' => Time.now.to_i).merge(state == 'failed' ? { 'why' => 'phone' } : {}))
  end

  # Taqnyat tells us by itself, at the address of this hotel. Its fields are not described, so several names are accepted; anything else is left alone.
  # The answer must be the hotel's own pass phrase.
  def told(token, said)
    row = token.to_s.match?(/\A[\w-]{43}\z/) && InstallationConfig.where("name LIKE '#{CONFIG}\\_A%'").find { |r| ActiveSupport::SecurityUtils.secure_compare(r.value.to_h.with_indifferent_access[:hook].to_s, token) }
    return unless row

    account = row.name[/\d+\z/].to_i
    Array.wrap(said.is_a?(Hash) && said['data'].is_a?(Array) ? said['data'] : said).grep(Hash).first(200).each do |one|
      flat = one.values.grep(Hash).reduce(one) { |all, h| h.merge(all) }.transform_keys { |k| k.to_s.downcase.delete('_-') }
      id = flat.values_at('messageid', 'msgid', 'id', 'requestid').compact.first
      state = WORDS[flat.values_at('status', 'deliverystatus', 'messagestatus', 'state', 'dlr').compact.first.to_s.downcase]
      arrived(MidyafLog.find('sms', id, account), state) if id && state
    end
    row.value.to_h.with_indifferent_access[:phrase].to_s
  end

  # Corbit is asked
  def ask_corbit(account, set)
    rows = MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND data->>'state' = 'sent' AND data->>'provider' = 'corbit' AND (data->>'next')::bigint <= ? ORDER BY id LIMIT 60", account.id, Time.now.to_i)
    rows.each do |row|
      code, said = call(set, :post, "/api/v1/message-report/#{ERB::Util.url_encode(row['ref'])}")
      raise Failed, 'busy' if code == 429 || code >= 500 || code == 401

      one = Array(said.is_a?(Hash) && (said['msgs'] || (said['data'].is_a?(Hash) ? said['data']['msgs'] : said['data']))).grep(Hash).first || {}
      state = WORDS[one['status'].to_s.downcase] || (one['accepted'] == false ? 'failed' : nil)
      next arrived(row, state) if state

      asked = row['data']['asked'].to_i
      wait = ASK_AGAIN[asked]
      MidyafLog.change(row['id'], wait ? row['data'].merge('asked' => asked + 1, 'next' => Time.now.to_i + (wait * 60)) : row['data'].except('next', 'asked'))
    end
  end

  # ---- booking confirmation, and its reminder before the arrival
  def confirm(account, wish, user:, chat: nil, contact: nil)
    what = wish[:what].to_s == 'remind' ? 'remind' : 'confirm'
    lang = LANGS.include?(wish[:lang].to_s) ? wish[:lang].to_s : 'ar'
    vars = values(what, lang, wish)
    id = order(account, what: what, to: wish[:to].presence || contact&.phone_number, lang: lang, vars: vars, user: user, chat: chat, contact: contact)
    sent = deliver(id)
    remind(account, wish, lang, user, chat, contact) if what == 'confirm' && sent['state'] != 'failed'
    sent
  end

  def reminder_time(set, date)
    rule = set['remind'].to_h
    return unless rule['on']

    at = ActiveSupport::TimeZone[ZONE].local(date.year, date.month, date.day, rule['hour'] || 11) - (rule['days'] || 1).to_i.days
    at if at > 30.minutes.from_now
  end

  def remind(account, wish, lang, user, chat, contact)
    at = reminder_time(settings(account), Date.iso8601(wish[:arrival].to_s)) or return
    vars = values('remind', lang, wish)
    # a booking has one reminder: a new confirmation with another date replaces it
    MidyafLog.run("UPDATE midyaf_log SET data = data || '{\"state\": \"cancelled\"}' WHERE account_id = ? AND kind = 'sms' AND data->>'state' = 'waiting' AND data->'vars'->>'booking' = ? RETURNING id, data", account.id, vars['booking'])
    order(account, what: 'remind', to: wish[:to].presence || contact&.phone_number, lang: lang, vars: vars, user: user, chat: chat, contact: contact, at: at)
  end

  def cancel(id)
    MidyafLog.run("UPDATE midyaf_log SET data = data || '{\"state\": \"cancelled\"}' WHERE account_id = ? AND id = ? AND kind = 'sms' AND data->>'state' = 'waiting' RETURNING id, data", MidyafAccount.id, id.to_i).any? or raise Failed, 'gone'
  end

  # ---- a reply on WhatsApp that did not arrive: the guest is told by text message, at most once a day
  def backup(message, number)
    account = message.account
    set = settings(account)
    return unless ready?(set) && set['backup'] && NOT_BACKUP.exclude?(number.to_i)
    return unless message.outgoing? && !message.private? && message.created_at > 1.day.ago && MidyafLog.find('campaign', message.source_id, account.id).nil?
    return if message.additional_attributes.to_h.dig('template_params', 'category').to_s.casecmp?('marketing')

    guest = message.conversation.contact
    to = mobile(guest&.phone_number) or return
    return unless Redis::Alfred.set("midyaf_sms_backup::#{account.id}::#{to}", 1, nx: true, ex: 1.day.to_i)

    last = message.conversation.messages.incoming.reorder(id: :desc).pick(:content).to_s
    id = order(account, what: 'backup', to: to, lang: last.match?(/[a-z]{2}/i) && !last.match?(/\p{Arabic}/) ? 'en' : 'ar', chat: message.conversation, contact: guest)
    sent = deliver(id)
    tell(message.conversation, 'لم تصل رسالة واتساب إلى الضيف، فأرسلنا له رسالة نصية.') if sent && sent['state'] != 'failed'
  end

  # a line in the chat for the staff, never for the guest
  def tell(chat, text, user = nil)
    chat.messages.create!(account_id: chat.account_id, inbox_id: chat.inbox_id, message_type: :outgoing, private: true, sender: user, content: text)
  end

  # ---- who agreed to advertising, and who asked to stop
  def agree(account, to, yes, how: nil, said: nil, name: nil, user: nil, contact: nil, chat: nil, day: nil)
    number = mobile(to) or raise Failed, 'mobile'
    raise Failed, 'how' if yes && HOW.exclude?(how.to_s)

    was = MidyafLog.find('smsok', number, account.id)
    return was['id'] if !yes && was && !was['data']['yes'] # asked before: nothing new to write, and no second answer

    id = MidyafLog.add('smsok', account: account.id, user: user, ref: number, chat: chat, data: { yes: yes, how: how, said: said.to_s.squish.first(200).presence, name: (name.presence || contact&.name).to_s.squish.first(80).presence, contact: contact&.id, day: day }.compact)
    set = settings(account)
    if !yes && was && ready?(set) && set['thanks'] != false
      MidyafSmsJob.perform_later(order(account, what: 'stopped', to: number, lang: 'ar', user: user, chat: chat, contact: contact))
    end
    id
  rescue Failed => e
    raise unless e.message == 'twice' # the answer to an earlier "stop" went out a moment ago

    id
  end

  # one line for each number: the newest
  def agreed(account_id, yes: nil, find: nil, limit: 200_000)
    rows = "SELECT DISTINCT ON (ref) * FROM midyaf_log WHERE account_id = ? AND kind = 'smsok' ORDER BY ref, id DESC"
    values = [account_id]
    more = []
    more << "data->>'yes' = '#{yes ? 'true' : 'false'}'" unless yes.nil?
    if find.present?
      digits = find.gsub(/\D/, '').sub(/\A0+/, '')
      more << "(data->>'name' ILIKE ?#{' OR ref LIKE ?' if digits.length > 2})"
      values << "%#{ActiveRecord::Base.sanitize_sql_like(find)}%"
      values << "%#{digits}%" if digits.length > 2
    end
    MidyafLog.run("SELECT * FROM (#{rows}) x #{"WHERE #{more.join(' AND ')}" if more.any?} ORDER BY id DESC LIMIT #{limit.to_i}", *values)
  end

  # a list from outside: lines with a number and perhaps a name. A number that asked to stop stays stopped.
  def import(account, text, yes:, said:, user:)
    raise Failed, 'said' if yes && said.to_s.squish.length < 5

    now = agreed(account.id).to_h { |r| [r['ref'], r['data']['yes']] }
    done = { added: 0, had: 0, stopped: 0, wrong: 0 }
    lines = text.to_s.lines.map(&:strip).reject(&:empty?)
    raise Failed, 'many' if lines.size > 20_000

    contacts = nil
    fresh = lines.filter_map do |line|
      cells = line.split(/[,;\t]/).map { |c| c.strip.delete_prefix('"').delete_suffix('"') }
      number = cells.lazy.filter_map { |c| mobile(c) }.first
      next (done[:wrong] += 1) && nil unless number
      next (done[now[number] ? :had : :stopped] += 1) && nil if yes && now.key?(number)
      next (done[:had] += 1) && nil if !yes && now[number] == false

      now[number] = yes
      done[:added] += 1
      [number, cells.find { |c| c.match?(/\p{L}/) }.to_s.first(80).presence]
    end
    fresh.each_slice(500) do |slice|
      contacts = Contact.where(account_id: account.id, phone_number: slice.map { |n, _| "+#{n}" }).pluck(:phone_number, :id, :name).to_h { |n, id, name| [n, [id, name]] }
      rows = slice.map do |number, name|
        id, known = contacts["+#{number}"]
        ActiveRecord::Base.sanitize_sql(['(?, ?, ?, ?, ?)', account.id, 'smsok', user&.id, number, { yes: yes, how: 'list', said: said.to_s.squish.first(200).presence, name: name || known, contact: id }.compact.to_json])
      end
      MidyafLog.ready!
      MidyafLog.db.execute("INSERT INTO midyaf_log (account_id, kind, user_id, ref, data) VALUES #{rows.join(', ')}")
    end
    done
  end

  # a guest writes only «إيقاف» in any chat
  def heard(message)
    return unless message.incoming? && message.content.to_s.length < 40 && message.content.to_s.match?(STOP)

    guest = message.conversation.contact
    to = mobile(guest&.phone_number) or return
    was = MidyafLog.find('smsok', to, message.account_id)
    return unless was && was['data']['yes']

    MidyafAccount.with(message.account) do
      agree(message.account, to, false, how: 'whatsapp', said: message.content, contact: guest, chat: message.conversation)
      tell(message.conversation, 'طلب الضيف إيقاف الرسائل الدعائية. أوقفناها، ولن يظهر رقمه في أي حملة.')
    end
  end

  # ---- advertising: prepared here, sent by the hotel on the website of the SMS company
  def ramadan?(date)
    RAMADAN.any? { |from, to| date.iso8601.between?(from, to) }
  end

  # 9:00 to 22:00; in Ramadan 12:00 to 1:00 in the night
  def allowed?(time)
    t = time.in_time_zone(ZONE)
    return t.hour >= 12 || t.hour < 1 if ramadan?((t - 1.hour).to_date)

    t.hour.between?(9, 21)
  end

  def audience(account, tags, list = agreed(account.id, yes: true))
    return list if tags.blank?

    chats = account.conversations.tagged_with(tags, any: true).reorder(nil).distinct.pluck(:contact_id).to_set
    list.select { |r| chats.include?(r['data']['contact']) }
  end

  def ad(account, id)
    MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'smsad' AND id = ?", account.id, id.to_i).first or raise Failed, 'gone'
  end

  def ad_save(account, wish, user)
    title, text = wish.values_at(:title, :text).map { |x| x.to_s.strip }
    raise Failed, 'title' unless title.length.between?(2, 80)
    raise Failed, 'body' unless text.length.between?(10, 500) && !text.match?(/[{}]/)

    at = Time.zone.at(wish[:at].to_i)
    raise Failed, 'past' if at < Time.current
    raise Failed, 'hours' unless allowed?(at)

    data = { 'title' => title, 'text' => text, 'at' => at.to_i, 'tags' => Array(wish[:tags]).map(&:to_s).first(20) & account.labels.pluck(:title), 'parts' => parts(text) }
    return MidyafLog.add('smsad', account: account.id, user: user, data: data) if wish[:id].blank?

    row = ad(account, wish[:id])
    raise Failed, 'sent' if row['data']['result']

    MidyafLog.change(row['id'], data) && row['id'] # a changed campaign needs a new list
  end

  def ad_view(account, set, row, list)
    d = row['data']
    people = d['result'] ? d['people'].to_i : audience(account, d['tags'], list).size
    { id: row['id'], made: row['at'].to_i, who: row['user_id'], people: people, cost: (people * d['parts'].to_i * (set['price'] || PRICE[set['provider']] || PRICE['taqnyat']).to_f).round(2), fine: allowed?(Time.zone.at(d['at'].to_i)) }.merge(d.symbolize_keys.except(:people))
  end

  # the list is always made new, so whoever stopped a minute ago is not in it
  def ad_list(account, id)
    row = ad(account, id)
    list = audience(account, row['data']['tags'])
    raise Failed, 'nobody' if list.empty?

    MidyafLog.change(row['id'], row['data'].merge('people' => list.size, 'listed' => Time.now.to_i))
    MidyafLog.act('SmsList', 'export', name: row['data']['title'], more: { count: list.size })
    safe = ->(x) { x.to_s.match?(/\A[=+\-@]/) ? "'#{x}" : x.to_s }
    CSV.generate { |csv| csv << %w[Mobile Name] && list.each { |r| csv << [r['ref'], safe.call(r['data']['name'])] } }
  end

  def ad_result(account, wish)
    row = ad(account, wish[:id])
    raise Failed, 'list' unless row['data']['listed']

    sent, got, cost = wish[:sent].to_i, wish[:delivered].to_i, wish[:cost].to_f
    raise Failed, 'result' unless sent.between?(1, 1_000_000) && got.between?(0, sent) && cost.between?(0, 1_000_000)

    MidyafLog.change(row['id'], row['data'].merge('result' => { 'sent' => sent, 'delivered' => got, 'cost' => cost.round(2), 'at' => Time.now.to_i }))
  end

  def ad_delete(account, id)
    row = ad(account, id)
    MidyafLog.run('DELETE FROM midyaf_log WHERE id = ? RETURNING id, data', row['id'])
    MidyafLog.act('SmsAd', 'destroy', name: row['data']['title'])
  end

  # ---- every minute: reminders that are due, and Corbit's answers
  def tick
    return unless Redis::Alfred.set('midyaf_sms_tick', 1, nx: true, ex: 50)

    Account.active.find_each do |account|
      MidyafAccount.with(account) { round(account) }
    rescue StandardError => e
      Rails.logger.error("[sms] hotel #{account.id}: #{e.is_a?(Failed) ? e.message : e.class}")
    end
  end

  def round(account)
    set = settings(account)
    return unless set['key']

    now = Time.now.to_i
    # a process that died between "sending" and the answer: say that nobody knows
    MidyafLog.run("UPDATE midyaf_log SET data = data || '{\"state\": \"unknown\"}' WHERE account_id = ? AND kind = 'sms' AND data->>'state' = 'sending' AND at < now() - interval '15 minutes' AND COALESCE((data->>'at')::bigint, 0) < ? RETURNING id, data", account.id, now - 900)
    # more than six hours late (the system or the switch was off): too late to be of use
    MidyafLog.run("UPDATE midyaf_log SET data = data || '{\"state\": \"failed\", \"why\": \"late\"}' WHERE account_id = ? AND kind = 'sms' AND data->>'state' = 'waiting' AND (data->>'at')::bigint < ? RETURNING id, data", account.id, now - 21_600)
    return unless ready?(set)

    due = MidyafLog.run("UPDATE midyaf_log SET data = data || '{\"state\": \"due\"}' WHERE id IN (SELECT id FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND data->>'state' = 'waiting' AND (data->>'at')::bigint <= ? ORDER BY id LIMIT 100) RETURNING id, data", account.id, now)
    due.each { |row| MidyafSmsJob.perform_later(row['id']) }
    ask_corbit(account, set) if set['provider'] == 'corbit'
  end

  # ---- where WhatsApp says that a message failed
  module Status
    def process_statuses
      status = @processed_params[:statuses].first
      super
      MidyafSmsBackupJob.set(wait: 5.seconds).perform_later(inbox.account_id, status[:id].to_s, (status[:errors]&.first || {})[:code].to_i) if status[:status].to_s == 'failed'
    end
  end

  module Heard
    def self.prepended(base)
      base.after_create_commit { MidyafSmsStopJob.perform_later(id) if incoming? && content.to_s.length < 40 && content.to_s.match?(MidyafSms::STOP) }
    end
  end
end

class MidyafSmsBase < ActiveJob::Base # rubocop:disable Rails/ApplicationJob
  self.log_arguments = false
  discard_on(StandardError) { |_, e| Rails.logger.error("[sms] job #{e.is_a?(MidyafSms::Failed) ? e.message : e.class}") }
end

class MidyafSmsJob < MidyafSmsBase
  queue_as :high

  # without a number: the minute job
  def perform(id = nil)
    id ? MidyafSms.deliver(id) : MidyafSms.tick
  end
end

class MidyafSmsBackupJob < MidyafSmsBase
  queue_as :default

  def perform(account_id, source, number)
    message = Message.find_by(account_id: account_id, source_id: source) or return
    MidyafAccount.with(message.account) { MidyafSms.backup(message, number) }
  end
end

class MidyafSmsStopJob < MidyafSmsBase
  queue_as :default

  def perform(id)
    Message.find_by(id: id)&.then { |message| MidyafSms.heard(message) }
  end
end

Rails.application.config.to_prepare do
  Whatsapp::IncomingMessageBaseService.prepend(MidyafSms::Status) unless Whatsapp::IncomingMessageBaseService < MidyafSms::Status
  Message.prepend(MidyafSms::Heard) unless Message < MidyafSms::Heard
  Sidekiq::Cron::Job.create(name: 'midyaf_sms', cron: '* * * * *', class: 'MidyafSmsJob', queue: 'default', active_job: true) if Sidekiq.server?
end

Rails.application.routes.prepend do
  post '/midyaf/sms/:token', to: 'midyaf_sms#create', format: false
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_sms', to: 'api/v1/accounts/midyaf_sms#show'
    post 'midyaf_sms', to: 'api/v1/accounts/midyaf_sms#create'
  end
end
