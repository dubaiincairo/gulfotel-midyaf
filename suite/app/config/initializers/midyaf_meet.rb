# frozen_string_literal: true

# Midyaf: video meetings on LiveKit Cloud (owner, 23 Dec 2026: "use a ready tool … instead of building from scratch").
# Page: deploy/site/meet/index.html (/meet/). Every meeting button opens it since the owner's yes (23 Dec 2026); /call/ + bot/src/calls.ts only
# answer old links. This file keeps the LiveKit key, makes the meeting links, and lets people in:
#   GET    /api/v1/accounts/:account_id/midyaf_meet          -> { configured, can_edit, … }
#   POST   … { do: 'key', url, key, secret }  administrators of the hotel: checked with LiveKit first, then stored encrypted for that hotel only      DELETE … -> removes it
# Second version (owner, 24 Dec 2026: "very poor compared to google meet screens … add features"). Any signed-in staff member:
#   GET    …/midyaf_meet/list              -> the meetings this person made or is invited to, with how many people are inside now (?quick=1: without)
#   POST   … { do: 'room', title, at, minutes, people, ask }   a meeting now, a link for later or a planned meeting; colleagues get a message
#   POST   … { do: 'change' | 'cancel', room, … }              only the person who made it, or an administrator
#   POST   … { do: 'join', room }             -> { url, token } as a member of staff (identity s<user id>-…), never waits at the door
#   POST   … { do: 'host', room, what, who, track }   mute, mute_all, remove, admit, deny, ask, open, end
# Anyone who has the link (guests):
#   GET    /midyaf/meet/info?room=         -> title, time, name of the person who invites
#   POST   /midyaf/meet/join { room, name } -> { url, token }: a pass for that one meeting, valid 10 minutes
# Meetings are kept in one settings row (MIDYAF_MEETINGS) under a code like abc-defg-hij and leave it a day after their end. Links of the first
# version (id.end.signature) still work until they end. "Ask to join": the guest's pass allows nothing until a member of staff lets them in, LiveKit
# itself enforces it. The key and secret never go to a browser or a log.
module MidyafMeet
  CONFIG = 'MIDYAF_MEET'
  HOURS = 24
  BOOK = 'MIDYAF_MEETINGS'
  LETTERS = ('a'..'z').to_a - %w[i l o]
  CODE = /\A[a-z]{3}-[a-z]{4}-[a-z]{3}\z/
  FULL = { canPublish: true, canSubscribe: true, canPublishData: true, canUpdateOwnMetadata: true }.freeze
  DOOR = { canPublish: false, canSubscribe: false, canPublishData: false, canUpdateOwnMetadata: false }.freeze
  MOST = 12 # people in one meeting: LiveKit counts minutes per person
  HOST = %r{\Awss://[a-z0-9-]+(\.[a-z0-9-]+)*\.livekit\.cloud\z}

  class Failed < StandardError; end

  module_function

  # every hotel connects its own LiveKit account (owner, 27 Dec 2026: "the client should make this by himself for his accounts")
  def row(account = nil)
    MidyafAccount.row(CONFIG, account)
  end

  def settings(account = nil)
    (row(account)&.value || {}).to_h.with_indifferent_access
  end

  def crypt
    ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key('midyaf meet key', 32), cipher: 'aes-256-gcm')
  end

  # { url, key, secret } of one hotel, or nil
  def access(account = nil)
    s = settings(account)
    return if s[:secret].blank?

    { url: s[:url], key: s[:key], secret: crypt.decrypt_and_verify(s[:secret]) }
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  def save(url, key, secret)
    config = MidyafAccount.row!(CONFIG)
    config.with_lock { MidyafAccount.put(config, { 'url' => url, 'key' => key, 'secret' => crypt.encrypt_and_sign(secret) }) }
  end

  def pass(access, grants, extra = {}, minutes: 10)
    now = Time.now.to_i
    JWT.encode({ iss: access[:key], nbf: now - 30, exp: now + (minutes * 60), video: grants }.merge(extra), access[:secret], 'HS256')
  end

  # one question to LiveKit's own server API
  def ask(access, what, grants, body, timeout: 10)
    HTTParty.post("#{access[:url].sub('wss:', 'https:')}/twirp/livekit.RoomService/#{what}", body: body.to_json, timeout: timeout, follow_redirects: false,
                                                                                             headers: { 'Authorization' => "Bearer #{pass(access, grants, minutes: 1)}", 'Content-Type' => 'application/json' })
  end

  # LiveKit itself keeps the limit; asking first only gives the visitor a clear message
  def full?(access, room)
    answer = ask(access, 'ListParticipants', { roomAdmin: true, room: room }, { room: room }, timeout: 4)
    answer.code == 200 && Array(answer.parsed_response['participants']).size >= MOST
  rescue StandardError
    false
  end

  def check(url, key, secret)
    raise Failed, 'url' unless url.match?(HOST)

    answer = ask({ url: url, key: key, secret: secret }, 'ListRooms', { roomList: true }, {})
    return if answer.code == 200

    raise Failed, [401, 403].include?(answer.code) ? 'bad_key' : 'unreachable'
  rescue Failed
    raise
  rescue StandardError => e
    Rails.logger.error("[midyaf meet] #{e.class}")
    raise Failed, 'unreachable'
  end

  def sign(body)
    secret = Rails.application.key_generator.generate_key('midyaf meet room', 32)
    Base64.urlsafe_encode64(OpenSSL::HMAC.digest('SHA256', secret, body), padding: false)[0, 22]
  end

  # ---- the meetings: { code => { title, at, minutes, by, by_name, people, ask, made } }, times in seconds
  def book
    (InstallationConfig.find_by(name: BOOK)&.value || {}).to_h
  end

  # one change at a time; meetings that ended more than a day ago go
  def write
    InstallationConfig.find_or_create_by!(name: BOOK) { |c| c.value = {} and c.locked = true }.with_lock do
      row = InstallationConfig.find_by(name: BOOK)
      all = (row.value || {}).to_h.reject { |_, m| ends(m) <= Time.now.to_i }
      result = yield all
      row.value = all
      row.save!
      result
    end
  end

  def ends(meeting)
    start = meeting['at'] || meeting['made']
    start.to_i + (meeting['minutes'].to_i * 60) + ((meeting['later'] ? 30 : 1) * HOURS * 3600)
  end

  def clean(text, most)
    text.to_s.gsub(/\p{C}/, '').strip[0, most]
  end

  def details(account, user, wish)
    at = wish[:at].presence && wish[:at].to_i
    raise Failed, 'time' if at && !at.between?(Time.now.to_i - 3600, Time.now.to_i + (60 * 24 * 3600))

    { 'title' => clean(wish[:title], 80), 'at' => at, 'minutes' => at ? wish[:minutes].to_i.clamp(15, 480) : 0, 'later' => wish[:later].present? && !at,
      'people' => account.users.where(id: Array(wish[:people]).first(30).map(&:to_i)).where.not(id: user.id).pluck(:id),
      'ask' => ActiveModel::Type::Boolean.new.cast(wish[:ask]) || false }
  end

  def new_room(account, user, wish)
    meeting = details(account, user, wish).merge('by' => user.id, 'account' => account.id, 'made' => Time.now.to_i)
    code = write do |all|
      raise Failed, 'many' if all.count { |_, m| m['by'] == user.id } >= 100

      fresh = nil
      fresh = [3, 4, 3].map { |n| Array.new(n) { LETTERS[SecureRandom.random_number(LETTERS.size)] }.join }.join('-') while fresh.nil? || all.key?(fresh)
      all[fresh] = meeting
      fresh
    end
    [code, meeting]
  end

  def change(code, account, user, wish)
    write do |all|
      own!(all[code], account, user)
      before = all[code].dup
      all[code] = all[code].merge(details(account, User.find(all[code]['by']), wish))
      [before, all[code]]
    end
  end

  def cancel(code, account, user)
    write do |all|
      own!(all[code], account, user)
      all.delete(code)
    end
  end

  def own!(meeting, account, user)
    raise Failed, 'ended' unless meeting && meeting['account'] == account.id
    return if meeting['by'] == user.id || account.account_users.find_by(user_id: user.id)&.administrator?

    raise Failed, 'not_yours'
  end

  def mine(account, user, quick: false)
    all = book.select { |_, m| m['account'] == account.id && (m['by'] == user.id || Array(m['people']).include?(user.id)) && ends(m) > Time.now.to_i }
    names = account.users.where(id: all.values.pluck('by')).to_h { |u| [u.id, u.name] }
    inside = all.any? && !quick ? counts(all.keys, account.id) : {}
    all.map do |code, m|
      m.slice('title', 'at', 'minutes', 'people', 'ask', 'later', 'made').merge(room: code, by: { id: m['by'], name: names[m['by']] }, mine: m['by'] == user.id, now: inside["sb-#{code}"].to_i)
    end
  end

  # colleagues called in while the meeting runs, or later from the list
  def invite(code, account, user, people)
    ids = account.users.where(id: Array(people).first(30).map(&:to_i)).where.not(id: user.id).pluck(:id)
    ours!(find(code)[2], account)
    meeting = write { |all| all[code] && all[code] = all[code].merge('people' => (Array(all[code]['people']) | ids) - [all[code]['by']]) }
    tell(account, user, code, meeting || {}, ids, 'new')
  end

  # people inside each meeting at this moment
  def counts(codes, account)
    a = access(account) or return {}
    answer = ask(a, 'ListRooms', { roomList: true }, { names: codes.first(200).map { |c| "sb-#{c}" } }, timeout: 4)
    answer.code == 200 ? Array(answer.parsed_response['rooms']).to_h { |r| [r['name'], r['num_participants'] || r['numParticipants']] } : {}
  rescue StandardError
    {}
  end

  # A private message from the person who invites, each colleague in their own language.
  def tell(account, user, code, meeting, people, what)
    account.users.where(id: people).find_each do |other|
      ar = other.ui_settings.to_h['locale'] != 'en'
      chat = MidyafColleagues.open_chat(account, user, other)
      Messages::MessageBuilder.new(user, chat, { content: words(account, code, meeting, what, ar), message_type: 'outgoing' }).perform
    rescue StandardError => e
      Rails.logger.error("[midyaf meet] invitation #{e.class}")
    end
  end

  def words(account, code, meeting, what, arabic)
    title = meeting['title'].presence || (arabic ? 'اجتماع فيديو' : 'Video meeting')
    time = meeting['at'] && Time.at(meeting['at']).in_time_zone('Asia/Riyadh')
    days = arabic ? %w[الأحد الاثنين الثلاثاء الأربعاء الخميس الجمعة السبت] : Date::DAYNAMES
    hour = time && "#{time.strftime('%-I:%M')} #{arabic ? (time.hour < 12 ? 'ص' : 'م') : time.strftime('%p')}"
    at = time && "#{days[time.wday]} #{time.strftime('%-d/%-m')} #{arabic ? 'الساعة' : 'at'} #{hour} #{arabic ? 'بتوقيت الرياض' : '(Riyadh time)'}"
    first = { 'new' => arabic ? 'دعوة إلى اجتماع' : 'Invitation to a meeting', 'moved' => arabic ? 'تغيّر موعد الاجتماع' : 'The meeting has a new time', 'cancelled' => arabic ? 'أُلغي الاجتماع' : 'The meeting is cancelled' }[what]
    ["#{first}: #{title}", at, what == 'cancelled' ? nil : "#{MidyafLook.address(account.id)}/meet/##{code}"].compact.join("\n")
  end

  # ---- in through the door
  # { name of the LiveKit room, end, meeting or nil }
  def find(room)
    room = room.to_s
    if room.match?(CODE)
      meeting = book[room] or raise Failed, 'bad'
      raise Failed, 'ended' if ends(meeting) <= Time.now.to_i

      return ["sb-#{room}", ends(meeting), meeting]
    end
    id, last, mark, *rest = room.split('.')
    ok = id.present? && last.to_s.match?(/\A[a-z0-9]{5,9}\z/) && mark && rest.empty? && ActiveSupport::SecurityUtils.secure_compare(mark, sign("#{id}.#{last}"))
    raise Failed, 'bad' unless ok
    raise Failed, 'ended' if last.to_i(36) <= Time.now.to_i

    ["sb-#{id}", last.to_i(36), nil]
  end

  def info(room)
    name, last, meeting = find(room)
    base = { ends: last, now: meeting ? counts([name.delete_prefix('sb-')], meeting['account'])[name].to_i : 0 }
    return base unless meeting # a link of the first version has nothing more to tell

    by = User.find_by(id: meeting['by'])
    names = by && defined?(MidyafUserNames) ? MidyafUserNames.all(by).to_h.with_indifferent_access : {}
    base.merge(title: meeting['title'], at: meeting['at'], minutes: meeting['minutes'], ask: meeting['ask'], by: by && { ar: names[:ar].presence || by.name, en: names[:en].presence || by.name })
  end

  def ours!(meeting, account)
    raise Failed, 'not_yours' unless meeting && meeting['account'] == account.id
  end

  # user and account: signed in. Somebody who works in another hotel comes in like every guest who has the link.
  def join(room, name, user = nil, account = nil)
    where, last, meeting = find(room)
    name = name.presence || user&.name
    user = nil unless meeting && meeting['account'] == account&.id
    a = (access(meeting['account']) if meeting) or raise Failed, 'off'
    raise Failed, 'full' if full?(a, where)

    waits = user.nil? && meeting && meeting['ask'] ? true : false
    { url: a[:url], ends: last, wait: waits, staff: user.present?, title: meeting && meeting['title'],
      token: pass(a, { room: where, roomJoin: true }.merge(waits ? DOOR : FULL),
                  { sub: "#{user ? "s#{user.id}" : 'g'}-#{SecureRandom.hex(8)}", name: clean(name, 40), metadata: waits ? 'wait' : '',
                    roomConfig: { maxParticipants: MOST, emptyTimeout: 120, departureTimeout: 30 } }) }
  end

  # ---- what staff can do inside
  def host(account, room, what, who, track)
    where, _last, meeting = find(room)
    ours!(meeting, account)
    a = access(account) or raise Failed, 'off'
    admin = { roomAdmin: true, room: where }
    case what
    when 'mute' then said ask(a, 'MutePublishedTrack', admin, { room: where, identity: who.to_s, track_sid: track.to_s, muted: true })
    when 'mute_all' then mute_all(a, admin, where, who.to_s)
    when 'admit' then said ask(a, 'UpdateParticipant', admin, { room: where, identity: who.to_s, metadata: 'in', permission: { can_publish: true, can_subscribe: true, can_publish_data: true, can_update_metadata: true } })
    when 'deny' then said ask(a, 'RemoveParticipant', admin, { room: where, identity: who.to_s })
    when 'remove'
      door(room, true) if meeting # whoever was removed has to ask before coming back
      said ask(a, 'RemoveParticipant', admin, { room: where, identity: who.to_s })
    when 'ask', 'open'
      raise Failed, 'old' unless meeting

      door(room, what == 'ask')
    when 'end' then said ask(a, 'DeleteRoom', { roomCreate: true }, { room: where })
    else raise Failed, 'what'
    end
    { ok: true, ask: find(room)[2]&.dig('ask') || false }
  end

  def door(room, closed)
    write { |all| all[room] = all[room].merge('ask' => closed) if all[room] }
  end

  def mute_all(access, admin, where, but)
    people = ask(access, 'ListParticipants', admin, { room: where })
    said people
    Array(people.parsed_response['participants']).each do |p|
      next if p['identity'] == but

      Array(p['tracks']).each do |t|
        ask(access, 'MutePublishedTrack', admin, { room: where, identity: p['identity'], track_sid: t['sid'], muted: true }) if t['source'] == 'MICROPHONE' && !t['muted']
      end
    end
  end

  def said(answer)
    raise Failed, answer.code == 404 ? 'gone' : 'unreachable' unless answer.code == 200
  end
end

Rails.application.routes.prepend do
  get '/midyaf/meet/info', to: 'midyaf_meet_join#show', format: false, defaults: { format: 'json' }
  post '/midyaf/meet/join', to: 'midyaf_meet_join#create', format: false, defaults: { format: 'json' }
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_meet', to: 'api/v1/accounts/midyaf_meet#show'
    get 'midyaf_meet/list', to: 'api/v1/accounts/midyaf_meet#list'
    post 'midyaf_meet', to: 'api/v1/accounts/midyaf_meet#create'
    delete 'midyaf_meet', to: 'api/v1/accounts/midyaf_meet#destroy'
  end
end
