# frozen_string_literal: true

# Midyaf: sign in with a code on the mobile, by WhatsApp or by SMS (owner, 24 Dec 2026). Our own code; passwords and the company account keep working.
#   1. The person types the number on the sign-in page. Everybody gets the same answer, so nobody can find out which numbers belong to staff.
#   2. A number saved for a member gets a code of six digits: five minutes, five tries, tied to this browser by a cookie, one use.
#   3. The right code ends in Chatwoot's own one-time sign-in link, like the company account. Nobody is ever added here.
# Codes go out from a background job, so the answer takes the same time for every number. They never enter a chat, a log or the record.
# Kept for each account (the system will be sold as a service): MIDYAF_CODES = { accounts: { "1": { wa: { inbox, template, langs, on, tested },
# sms: { provider, sender, id, text, key (sealed), on, tested }, numbers: { "<user id>": "9665…" } } } }
module MidyafCodes
  CONFIG = 'MIDYAF_CODES'
  COOKIE = 'sb_code'
  WAYS = %w[wa sms].freeze
  LIVE = 300    # a code lives this many seconds
  AGAIN = 45    # wait before the next one to the same number
  TRIES = 5     # wrong codes, then a new one is needed
  HOUR = 5      # codes to one number in an hour
  DAY = 10      # and in a day
  ACCOUNT = 300 # codes of one account in a day: every message costs money
  TEMPLATE = 'sign_in_code'
  # numbers the staff saved themselves on the tickets page; only shown to an administrator as a proposal, never used by itself
  TICKETS = ENV.fetch('MIDYAF_TICKETS_FILE', '/bot/tickets.json')
  TICKETS_ACCOUNT = ENV.fetch('MIDYAF_TICKETS_ACCOUNT', '1')
  # company => what it needs besides the key
  SMS = { 'taqnyat' => %w[sender], 'corbit' => %w[sender], 'jawaly' => %w[sender id], 'unifonic' => %w[sender], 'msegat' => %w[sender id], 'twilio' => %w[sender id] }.freeze
  # WhatsApp refuses this one person: no reason to tell everybody that WhatsApp is down
  PERSONAL = [131_026, 131_030, 131_049, 131_050, 131_056].freeze

  class Failed < StandardError; end

  module_function

  # ---- settings
  def all
    ((InstallationConfig.find_by(name: CONFIG)&.value || {}).to_h.with_indifferent_access[:accounts] || {})
  end

  def settings(account_id)
    all[account_id.to_s] || {}
  end

  def write(account_id)
    config = InstallationConfig.find_by(name: CONFIG) || InstallationConfig.create!(name: CONFIG, locked: true, value: {})
    config.with_lock do
      every = (config.value || {}).to_h.deep_stringify_keys['accounts'] || {}
      every[account_id.to_s] = yield(every[account_id.to_s] || {}, every)
      config.value = { 'accounts' => every }
      config.save!
    end
  end

  def seal(data, live: nil)
    MidyafSignin.crypt('midyaf sign-in codes').encrypt_and_sign(data.to_json, expires_in: live)
  end

  def open(text)
    JSON.parse(MidyafSignin.crypt('midyaf sign-in codes').decrypt_and_verify(text.to_s))
  end

  # what the sign-in page may know: 'wa', 'sms', both or nothing
  def ways
    sets = all.values
    WAYS.select { |way| sets.any? { |set| set.dig(way, 'on') } }
  rescue StandardError
    []
  end

  # digits with the country, or nil. A number without a country is a Saudi mobile.
  def clean(text)
    d = text.to_s.tr('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789').gsub(/\D/, '').delete_prefix('00')
    d = "966#{d.delete_prefix('0')}" if d.match?(/\A0?5\d{8}\z/)
    d = d.sub(/\A9660/, '966')
    return d if d.match?(/\A9665\d{8}\z/)

    d if !d.start_with?('966') && d.match?(/\A[1-9]\d{9,14}\z/)
  end

  def number(account_id, user_id, text)
    to = text.to_s.strip.empty? ? nil : (clean(text) or raise Failed, 'number')
    raise Failed, 'nobody' unless AccountUser.exists?(account_id: account_id, user_id: user_id)

    write(account_id) do |was, every|
      raise Failed, 'taken' if to && every.any? { |_, set| set['numbers'].to_h.any? { |id, n| n == to && id != user_id.to_s } }

      list = was['numbers'].to_h.except(user_id.to_s)
      was.merge('numbers' => to ? list.merge(user_id.to_s => to) : list)
    end
    MidyafLog.act('SignInNumber', to ? 'update' : 'destroy', name: User.find_by(id: user_id)&.name) # whose, not which number
  end

  def proposals(account_id)
    file = account_id.to_s == TICKETS_ACCOUNT ? TICKETS : File.join(File.dirname(TICKETS), "a#{account_id.to_i}", File.basename(TICKETS)) # as the bot keeps them
    return {} unless File.file?(file) && File.size(file) < 20.megabytes

    has = settings(account_id)['numbers'].to_h
    list = JSON.parse(File.read(file))['staff'].to_h.transform_values { |x| clean(x['phone']) }.compact.reject { |id, to| has.key?(id) || has.value?(to) }
    list = list.reject { |_, to| list.values.count(to) > 1 }
    list.slice(*AccountUser.where(account_id: account_id, user_id: list.keys).pluck(:user_id).map(&:to_s))
  rescue StandardError => e
    Rails.logger.error("[codes] proposals: #{e.class}")
    {}
  end

  def approve(account_id)
    proposals(account_id).each { |id, to| number(account_id, id, to) }
  end

  # ---- WhatsApp: the channel must be the official one; the message is Meta's own text for codes
  def senders(account_id)
    Inbox.where(account_id: account_id, channel_type: 'Channel::Whatsapp').order(:id).select { |i| i.channel.provider == 'whatsapp_cloud' }
  end

  def graph(inbox, path, body = nil)
    set = inbox.channel.provider_config
    url = "#{ENV.fetch('WHATSAPP_CLOUD_BASE_URL', 'https://graph.facebook.com')}/v24.0/#{path.sub('PHONE', set['phone_number_id'].to_s).sub('BUSINESS', set['business_account_id'].to_s)}"
    o = { headers: { 'Authorization' => "Bearer #{set['api_key']}", 'Content-Type' => 'application/json' }, timeout: 10, follow_redirects: false }
    body ? HTTParty.post(url, **o, body: body.to_json) : HTTParty.get(url, **o)
  end

  # approved templates for codes: { name => [languages] }, ours first
  def templates(inbox)
    got = graph(inbox, 'BUSINESS/message_templates?fields=name,language,status,category&category=AUTHENTICATION&limit=100')
    raise Failed, 'refused' unless got.success?

    list = got.parsed_response['data'].select { |t| t['category'] == 'AUTHENTICATION' && t['status'] == 'APPROVED' }.group_by { |t| t['name'] }.transform_values { |t| t.map { |x| x['language'] } }
    list.sort_by { |name, _| name == TEMPLATE ? 0 : 1 }.to_h
  end

  def whatsapp(account_id, inbox_id)
    inbox = senders(account_id).find { |i| i.id == inbox_id.to_i } or raise Failed, 'inbox'
    list = templates(inbox)
    if list.empty?
      %w[ar en].each do |lang|
        graph(inbox, 'BUSINESS/message_templates', { name: TEMPLATE, language: lang, category: 'AUTHENTICATION', message_send_ttl_seconds: LIVE,
                                                     components: [{ type: 'BODY', add_security_recommendation: true }, { type: 'FOOTER', code_expiration_minutes: LIVE / 60 }, { type: 'BUTTONS', buttons: [{ type: 'OTP', otp_type: 'COPY_CODE' }] }] })
      end
      list = templates(inbox)
      raise Failed, 'pending' if list.empty?
    end
    name, langs = list.first
    write(account_id) do |was|
      old = was['wa'].to_h
      now = { 'inbox' => inbox.id, 'template' => name, 'langs' => langs }
      was.merge('wa' => old['inbox'] == inbox.id ? old.merge(now) : now)
    end
  end

  # ---- SMS: the company the account has a contract with
  def sms(account_id, wish)
    provider = wish[:provider].to_s
    raise Failed, 'provider' unless SMS.key?(provider)

    sender, id, key, text = wish.values_at(:sender, :id, :key, :text).map { |x| x.to_s.strip }
    text = '' unless WORDS_IN.include?(provider)
    raise Failed, 'text' unless text.empty? || text.match?(/\A[\p{L}\p{N} ._-]{1,100}\z/)
    key = shared_key(account_id, provider).to_s if key.empty? && settings(account_id).dig('sms', 'provider') != provider # the account of the page «الرسائل النصية»
    id, key = key.split(':', 2) if provider == 'jawaly' && key.include?(':') # that page keeps the two keys of 4jawaly as one
    raise Failed, 'sender' unless sender.match?(/\A[A-Za-z0-9+][A-Za-z0-9 ._+-]{1,39}\z/)
    raise Failed, 'id' unless SMS[provider].exclude?('id') || id.match?(/\A[\x21-\x7E]{3,100}\z/)
    raise Failed, 'key' unless key.empty? || key.match?(/\A[\x21-\x7E]{10,300}\z/)

    write(account_id) do |was|
      old = was['sms'].to_h
      now = { 'provider' => provider, 'sender' => sender, 'id' => id, 'text' => text }
      same = { 'text' => '' }.merge(old.slice(*now.keys)) == now
      raise Failed, 'key' if key.empty? && !(old['provider'] == provider && old['key'])

      now['key'] = key.empty? ? old['key'] : seal(key)
      was.merge('sms' => same && key.empty? ? old : now) # new details must be tried again before anybody sees the button
    end
  end

  # these companies want every text registered with them (Saudi rule from 1 Jan 2027): "text" is its number or name there
  WORDS_IN = %w[taqnyat corbit jawaly].freeze

  def shared_key(account_id, provider)
    set = MidyafSms.settings(account_id)
    MidyafSms.crypt.decrypt_and_verify(set['key']) if set['key'] && set['provider'] == provider
  end

  def forget(account_id)
    write(account_id) { |was| was.except('sms') }
  end

  def switch(account_id, way, on)
    write(account_id) do |was|
      raise Failed, 'untested' if on && !was.dig(way, 'tested')

      was.merge(way => was[way].to_h.merge('on' => on))
    end
  end

  # ---- asking for a code
  def key(*parts)
    "MIDYAF_CODE::#{parts.join('::')}"
  end

  def count(name, seconds)
    n = Redis::Alfred.incr(name).to_i
    Redis::Alfred.expire(name, seconds) if n == 1
    n
  end

  def note(id)
    text = id.to_s.match?(/\A[\w-]{43}\z/) && Redis::Alfred.get(key('note', id))
    text ? open(text) : nil
  rescue StandardError
    nil
  end

  def owner(to, way)
    all.each do |account, set|
      id = set.dig(way, 'on') && set['numbers'].to_h.key(to)
      return [account, id.to_i] if id && AccountUser.exists?(account_id: account, user_id: id)
    end
    nil
  end

  # everybody who offers this way is in trouble: say so instead of letting people wait for a message
  def down?(way)
    all.select { |_, set| set.dig(way, 'on') }.keys.all? { |account| Redis::Alfred.get(key('down', account, way)) }
  end

  # returns the number of this attempt, for the cookie. trial = [account, user]: an administrator tries the settings.
  def ask(to, way, lang, was: nil, trial: nil)
    raise Failed, 'off' unless WAYS.include?(way) && (trial || ways.include?(way))
    raise Failed, 'down' if !trial && down?(way)

    old = note(was)
    old = nil unless old && old['to'] == to && old['trial'] == trial.present? && Redis::Alfred.get(key('tries', was)).to_i < TRIES
    unless Redis::Alfred.set(key('wait', way, to), 1, nx: true, ex: AGAIN)
      return was if old # the page was opened again: the message is already on its way

      raise Failed, 'soon'
    end
    raise Failed, 'slow' if count(key('hour', to), 1.hour.to_i) > HOUR || count(key('day', to), 1.day.to_i) > DAY

    account, user = trial || owner(to, way)
    if old && old['user'] == user
      id = was # asked again: the same code, so any of the messages works; the tries go on counting
      code = old['code']
      Redis::Alfred.expire(key('tries', id), LIVE)
    else
      id = SecureRandom.urlsafe_base64(32)
      code = format('%06d', SecureRandom.random_number(1_000_000))
    end
    Redis::Alfred.setex(key('note', id), seal({ to: to, account: account, user: user, code: code, trial: trial.present? }, live: LIVE), LIVE)
    parcel = { 'way' => way, 'account' => account, 'to' => to, 'code' => code, 'lang' => lang == 'en' ? 'en' : 'ar' }
    if trial
      why = deliver(parcel) and raise Failed, why
    elsif user
      MidyafCodeJob.perform_later(seal(parcel, live: 120))
    end
    id
  end

  # the note of the attempt if the code is right
  def check(id, code)
    data = note(id) or raise Failed, 'old'
    n = count(key('tries', id), LIVE)
    given = code.to_s.tr('٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789').gsub(/\D/, '')
    good = n <= TRIES && data['user'] && ActiveSupport::SecurityUtils.secure_compare(data['code'], given)
    raise Failed, 'wrong' if !good && n < TRIES

    first = Redis::Alfred.delete(key('note', id)).to_i.positive? # one use, also when two requests arrive together
    raise Failed, 'dead' unless good && first

    data
  end

  # ---- sending. nil = handed over, else a word for the administrator
  def deliver(parcel)
    account, way = parcel.values_at('account', 'way')
    raise Failed, 'many' if count(key('account', account), 1.day.to_i) > ACCOUNT

    way == 'wa' ? by_whatsapp(parcel) : by_sms(parcel)
    Redis::Alfred.delete(key('down', account, way))
    Redis::Alfred.delete(key('trouble', account, way))
    nil
  rescue StandardError => e
    why = e.is_a?(Failed) ? e.message : 'network'
    Rails.logger.error("[codes] #{way} #{e.is_a?(Failed) ? why : e.class}")
    Redis::Alfred.setex(key('down', account, way), 1, 2.minutes.to_i) unless why == 'person'
    Redis::Alfred.setex(key('trouble', account, way), { why: why, at: Time.now.to_i }.to_json, 1.day.to_i)
    why
  end

  def trouble(account_id, way)
    text = Redis::Alfred.get(key('trouble', account_id, way))
    text && JSON.parse(text)
  end

  def by_whatsapp(parcel)
    set = settings(parcel['account'])['wa'].to_h
    inbox = senders(parcel['account']).find { |i| i.id == set['inbox'] } or raise Failed, 'inbox'
    lang = set['langs'].find { |l| l.start_with?(parcel['lang']) } || set['langs'].first
    word = [{ type: 'text', text: parcel['code'] }]
    got = graph(inbox, 'PHONE/messages', { messaging_product: 'whatsapp', recipient_type: 'individual', to: parcel['to'], type: 'template',
                                           template: { name: set['template'], language: { code: lang }, components: [{ type: 'body', parameters: word }, { type: 'button', sub_type: 'url', index: '0', parameters: word }] } })
    said = got.parsed_response.is_a?(Hash) ? got.parsed_response : {}
    return if got.success? && said['error'].blank?

    number = said.dig('error', 'code').to_i
    Rails.logger.error("[codes] WhatsApp answered #{got.code} #{number}")
    raise Failed, PERSONAL.include?(number) ? 'person' : 'refused'
  end

  # one message in Arabic (70 letters). A registered text may carry the code once only, and neither first nor last.
  CODE_TEXT = { 'ar' => 'رمز الدخول إلى نظام المحادثات هو {code} ولا تشاركه مع أحد.', 'en' => 'Your code to sign in to the chat system is {code} and nobody else should see it.' }.freeze

  # other companies: the last line lets the phone fill in the code by itself
  def words(parcel, registered: false)
    return CODE_TEXT[parcel['lang']].sub('{code}', parcel['code']) if registered

    text = parcel['lang'] == 'en' ? "Your sign-in code: #{parcel['code']}\nDo not share it." : "رمز الدخول: #{parcel['code']}\nلا تشاركه مع أحد."
    "#{text}\n\n@#{URI(MidyafSignin.home).host} ##{parcel['code']}"
  end

  # Corbit has a service of its own for codes, with ready texts that carry the approved name of the company; without it an ordinary message goes out
  def by_corbit(set, to, parcel, head)
    base = "#{MidyafSms::COMPANIES['corbit']}/api/v1"
    o = { timeout: 12, follow_redirects: false, headers: head.merge('X-Allow-Duplicate' => 'true') } # the same code may be asked for again
    if set['text'].present?
      own = HTTParty.get("#{base}/registered-templates/#{ERB::Util.url_encode(set['text'])}", **o).parsed_response
      name = Array(own.is_a?(Hash) && own['data'].is_a?(Hash) && own['data']['variables']).first&.dig('key') or raise Failed, 'text'
      return HTTParty.post("#{base}/send", **o, body: { templateId: set['text'], vars: { name => parcel['code'] }, number: to, sendAtOption: 'Now' }.to_json)
    end
    ready = HTTParty.get("#{base}/otp/templates", **o)
    list = ready.success? && ready.parsed_response.is_a?(Hash) ? Array(ready.parsed_response['data']).grep(Hash) : []
    one = list.find { |t| t['name'].to_s.match?(/دخول|log ?in|sign ?in/i) } || list.first
    return HTTParty.post("#{base}/otp/send", **o, body: { templateId: one['templateId'].to_s, number: to, code: parcel['code'] }.to_json) if one

    HTTParty.post("#{base}/send", **o, body: { senderName: set['sender'], messageBody: words(parcel, registered: true), number: to, sendAtOption: 'Now' }.to_json)
  end

  def by_sms(parcel)
    set = settings(parcel['account'])['sms'].to_h
    raise Failed, 'off' unless set['key']

    secret = open(set['key'])
    to, text = parcel['to'], words(parcel, registered: WORDS_IN.include?(set['provider']))
    o = { timeout: 12, follow_redirects: false }
    json = { 'Content-Type' => 'application/json', 'Accept' => 'application/json' }
    got, good = case set['provider']
                when 'taqnyat'
                  words = set['text'].present? ? { templateName: set['text'], campaignName: 'midyaf-code', variables: { code: parcel['code'] } } : { body: text }
                  r = HTTParty.post("#{MidyafSms::COMPANIES['taqnyat']}/v1/messages", **o, headers: json.merge('Authorization' => "Bearer #{secret}"), body: words.merge(recipients: [to], sender: set['sender']).to_json)
                  [r, ->(x) { x['statusCode'].to_i == 201 && x['accepted'].to_s.include?(to) }]
                when 'corbit'
                  r = by_corbit(set, to, parcel, json.merge('Authorization' => "Bearer #{secret}"))
                  [r, ->(x) { x.dig('data', 'message', 'id').present? }]
                when 'jawaly'
                  r = HTTParty.post("#{MidyafSms::COMPANIES['jawaly']}/api/v1/account/area/sms/send", **o, headers: json, basic_auth: { username: set['id'], password: secret }, body: { messages: [{ text: text, numbers: [to], sender: set['sender'] }] }.to_json)
                  [r, ->(x) { Array(x['messages']).grep(Hash).first.then { |m| m ? m['err_text'].blank? && Array(m['error_numbers']).empty? : x['job_id'].present? } }]
                when 'unifonic'
                  r = HTTParty.post('https://el.cloud.unifonic.com/rest/SMS/messages', **o, headers: { 'Accept' => 'application/json' }, body: { AppSid: secret, SenderID: set['sender'], Body: text, Recipient: to, responseType: 'JSON' })
                  [r, ->(x) { x['success'].to_s == 'true' }]
                when 'msegat'
                  r = HTTParty.post('https://www.msegat.com/gw/sendsms.php', **o, headers: json, body: { userName: set['id'], apiKey: secret, userSender: set['sender'], numbers: to, msg: text, msgEncoding: 'UTF8' }.to_json)
                  [r, ->(x) { %w[1 M0000].include?(x['code'].to_s) }]
                when 'twilio'
                  r = HTTParty.post("https://api.twilio.com/2010-04-01/Accounts/#{ERB::Util.url_encode(set['id'])}/Messages.json", **o, basic_auth: { username: set['id'], password: secret }, body: { To: "+#{to}", From: set['sender'], Body: text })
                  [r, ->(x) { x['sid'].present? }]
                end
    said = got.parsed_response
    said = (JSON.parse(said) rescue {}) if said.is_a?(String) # rubocop:disable Style/RescueModifier
    return if got.success? && said.is_a?(Hash) && good.call(said)

    Rails.logger.error("[codes] #{set['provider']} answered #{got.code} #{said.is_a?(Hash) ? said.values_at('statusCode', 'errorCode', 'code').compact.first.to_s[0, 20] : ''}")
    raise Failed, 'refused'
  end
end

class MidyafCodeJob < ActiveJob::Base # rubocop:disable Rails/ApplicationJob
  queue_as :critical
  self.log_arguments = false
  discard_on(StandardError) { |_, e| Rails.logger.error("[codes] job #{e.class}") }

  def perform(parcel)
    MidyafCodes.deliver(MidyafCodes.open(parcel))
  end
end

Rails.application.routes.prepend do
  post '/midyaf/sign-in/code', to: 'midyaf_codes#create', format: false
  post '/midyaf/sign-in/code/check', to: 'midyaf_codes#check', format: false
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_codes', to: 'api/v1/accounts/midyaf_codes#show'
    post 'midyaf_codes', to: 'api/v1/accounts/midyaf_codes#create'
  end
end
