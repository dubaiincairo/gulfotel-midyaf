# frozen_string_literal: true

# Midyaf: the Bevatel phone inside the chat system (owner, 24 Dec 2026: WebRTC phone, click-to-call, who is calling with the chats).
# Page: brand-assets/midyaf/sb-phone.js (JsSIP, MIT). The call itself goes straight from the employee's browser to Bevatel, because
# Bevatel's phone server answers only inside Saudi Arabia, not to this server. Here: who has which extension, one device at a time,
# who is calling, and the note after a call.
#   GET  /api/v1/accounts/:account_id/midyaf_phone                  my line, the other lines; Super Admins also see the settings
#   GET  …/midyaf_phone/calls                                       my last calls and my branch's missed calls (Bevatel's call list)
#   POST … { do: 'claim', client, force }  this device takes the line (or { busy: true }) and gets the sign-in for it
#        { do: 'beat' | 'free', client }   still here / gone           { do: 'dial' }  sign-in for calling out only
#        { do: 'who', number }             the guest and the chats this employee may see
#        { do: 'note', … }                 a note after a call, in the guest's last chat or on the contact
#        administrators of the account: { do: 'provider' | 'numbers' | 'queues' | 'line' | 'line_delete', … }
# Every account has its own provider, departments, lines and rules (owner, 24 Dec 2026: "this solution will be sold as SAAS, so every
# client has its information"): MIDYAF_PHONE = { accounts: { "1": { provider, numbers, queues, lines, dialer } } }.
# mode 'web' = rings in the browser; 'desk' = the desk phone stays, the browser only starts calls: it rings the desk phone first and then
# passes that call on to the guest, with the sign-in of the extension chosen as "dialer".
# Kept: MD5(extension:realm:password), encrypted, never the password itself. It is sent only to the employee whose line it is.
module MidyafPhone
  CONFIG = 'MIDYAF_PHONE'
  EMPTY = { 'provider' => { 'kind' => 'bevatel', 'name' => 'Bevatel', 'host' => '', 'url' => '', 'realm' => 'asterisk', 'stun' => '', 'turn' => '', 'turn_user' => '', 'main' => '' },
            'numbers' => { 'country' => '966', 'size' => 9, 'trunk' => '0', 'abroad' => '00', 'world' => true, 'note' => true, 'days' => 3 },
            'queues' => [], 'lines' => {}, 'dialer' => nil }.freeze
  FIRST = {}.freeze
  LEASE = 80 # seconds a device keeps a line without a sign of life
  MISSED = %w[ABANDON EXITWITHTIMEOUT EXITEMPTY EXITWITHKEY RINGNOANSWER].freeze

  class Failed < StandardError; end

  module_function

  def row
    InstallationConfig.find_by(name: CONFIG)
  end

  def settings(account, config = row)
    value = (config&.value || {}).to_h.deep_stringify_keys
    mine = value.dig('accounts', account.id.to_s)
    mine ||= FIRST.deep_merge('lines' => value['lines'], 'dialer' => value['dialer']) if value['lines'] && account.id == Account.minimum(:id)
    EMPTY.deep_merge(mine || {}).deep_dup
  end

  def change(account)
    config = row || InstallationConfig.create!(name: CONFIG, locked: true, value: {})
    config.with_lock { save(config, account) { |now| yield now } }
  end

  def save(config, account)
    now = settings(account, config)
    yield now
    value = (config.value || {}).to_h.deep_stringify_keys
    first = Account.minimum(:id) # what was saved before accounts were kept apart moves to the first account
    before = value['lines'] ? { first.to_s => settings(Account.find(first), config) } : {}
    config.value = value.except('lines', 'dialer').merge('accounts' => before.merge(value['accounts'] || {}, account.id.to_s => now))
    config.save!
  end

  def crypt
    ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key('midyaf phone key', 32), cipher: 'aes-256-gcm')
  end

  def reveal(kept)
    kept.presence && crypt.decrypt_and_verify(kept)
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  # The kept password belongs to one realm: another realm needs it typed again.
  def ready?(now, ext)
    line = now.dig('lines', ext.to_s) || {}
    line['ha1'].present? && (line['realm'] || 'asterisk') == now.dig('provider', 'realm')
  end

  # [extension, its settings] of one employee: their own line, else one they share ("also"). A shared line still rings on one device at a time (lease below)
  def line(account, user)
    lines = settings(account)['lines']
    lines.find { |_, l| l['user'] == user.id } || lines.find { |_, l| Array.wrap(l['also']).include?(user.id) }
  end

  def sip(account, ext)
    now = settings(account)
    provider = now['provider']
    raise Failed, 'no_password' unless ready?(now, ext)
    raise Failed, 'no_server' if provider['url'].blank? || provider['host'].blank?

    ice = [provider['stun'].presence && { urls: provider['stun'] },
           provider['turn'].presence && { urls: provider['turn'], username: provider['turn_user'], credential: reveal(provider['turn_pass']).to_s }].compact
    { host: provider['host'], url: provider['url'], realm: provider['realm'], ext: ext, ha1: reveal(now.dig('lines', ext, 'ha1')), ice: ice }
  end

  # ---- what an administrator writes; everything is checked here
  def text(value, most)
    value.to_s.gsub(/\p{C}/, '').strip[0, most]
  end

  def fits!(value, pattern, why)
    value.match?(pattern) ? value : raise(Failed, why)
  end

  def yes(value)
    ActiveModel::Type::Boolean.new.cast(value) || false
  end

  def save_provider(account, d)
    change(account) do |now|
      p = now['provider']
      p['kind'] = d[:kind].to_s == 'other' ? 'other' : 'bevatel'
      p['name'] = text(d[:name], 40)
      p['host'] = fits!(text(d[:host], 253).downcase, /\A[a-z0-9]([a-z0-9.-]*[a-z0-9])\z/, 'host')
      p['url'] = fits!(text(d[:url], 300), %r{\Awss://[A-Za-z0-9.-]+(:\d{1,5})?(/[\w./-]*)?\z}, 'url')
      p['realm'] = fits!(text(d[:realm], 100).presence || 'asterisk', /\A[^"\\:]+\z/, 'realm')
      p['stun'] = fits!(text(d[:stun], 200), /\A(stuns?:[A-Za-z0-9.-]+(:\d{1,5})?)?\z/, 'stun')
      p['turn'] = fits!(text(d[:turn], 200), /\A(turns?:[A-Za-z0-9.-]+(:\d{1,5})?(\?transport=(udp|tcp))?)?\z/, 'turn')
      p['turn_user'] = text(d[:turn_user], 100)
      p['main'] = fits!(d[:main].to_s.gsub(/[\s()-]/, ''), /\A(\+?\d{3,15})?\z/, 'main')
      p['turn_pass'] = crypt.encrypt_and_sign(d[:turn_pass].to_s[0, 200]) if d[:turn_pass].present?
      p.delete('turn_pass') if p['turn'].empty?
    end
  end

  def save_numbers(account, d)
    change(account) do |now|
      now['numbers'] = { 'country' => fits!(d[:country].to_s.delete('+ '), /\A[1-9]\d{0,2}\z/, 'country'), 'size' => d[:size].to_i.clamp(6, 12), 'trunk' => fits!(d[:trunk].to_s.strip, /\A\d{0,2}\z/, 'trunk'),
                         'abroad' => fits!(d[:abroad].to_s.strip, /\A(\+|\d{1,4})\z/, 'abroad'), 'world' => yes(d[:world]), 'note' => yes(d[:note]), 'days' => d[:days].to_i.clamp(1, 7) }
    end
  end

  def save_queues(account, list)
    queues = Array(list).first(60).map do |q|
      { 'id' => fits!(q[:id].to_s.strip, /\A\d{1,8}\z/, 'queue'), 'ar' => text(q[:ar], 40), 'en' => text(q[:en], 40) }
    end
    raise Failed, 'queue_name' if queues.any? { |q| q['ar'].blank? && q['en'].blank? }
    raise Failed, 'queue_twice' if queues.pluck('id').uniq.size < queues.size

    queues.each { |q| q['ar'] = q['ar'].presence || q['en']; q['en'] = q['en'].presence || q['ar'] }
    change(account) do |now|
      now['queues'] = queues
      now['lines'].each_value { |l| l['queue'] = nil unless queues.any? { |q| q['id'] == l['queue'] } }
    end
  end

  # was: the extension before it was changed, empty for a new line
  def save_line(account, was, ext, queue: nil, user: nil, also: nil, mode: nil, password: nil, dialer: false)
    fits!(ext, /\A\d{2,8}\z/, 'ext')
    change(account) do |now|
      raise Failed, 'ext_twice' if ext != was && now['lines'].key?(ext)
      raise Failed, 'many' if was.blank? && now['lines'].size >= 200

      kept = now['lines'][was] || {}
      now['lines'].each_value { |l| l['user'] = nil if user && l['user'] == user } # one line for each person
      kept.except!('ha1', 'realm') if ext != was
      kept.merge!('queue' => now['queues'].pluck('id').find { |id| id == queue.to_s }, 'user' => user, 'also' => Array.wrap(also).uniq - [user], 'mode' => mode == 'desk' ? 'desk' : 'web')
      if password.present?
        realm = now.dig('provider', 'realm')
        kept.merge!('ha1' => crypt.encrypt_and_sign(Digest::MD5.hexdigest("#{ext}:#{realm}:#{password}")), 'realm' => realm)
      end
      now['lines'] = now['lines'].except(was).merge(ext => kept).sort_by { |e, _| [e.size, e] }.to_h
      now['dialer'] = nil if [was, ext].include?(now['dialer'])
      now['dialer'] = ext if dialer
    end
    [was, ext].uniq.each { |e| Redis::Alfred.delete(lease(account, e)) }
  end

  def delete_line(account, ext)
    change(account) do |now|
      now['lines'].delete(ext)
      now['dialer'] = nil if now['dialer'] == ext
    end
    Redis::Alfred.delete(lease(account, ext))
  end

  # ---- one device at a time: two devices on one extension push each other out at Bevatel and calls get lost
  def lease(account, ext)
    "MIDYAF_PHONE_LINE::#{account.id}::#{ext}"
  end

  def claim(account, ext, client, force)
    holder = Redis::Alfred.get(lease(account, ext))
    return false if holder.present? && holder != client && !force

    Redis::Alfred.setex(lease(account, ext), client, LEASE)
    true
  end

  def beat(account, ext, client)
    holder = Redis::Alfred.get(lease(account, ext))
    return false if holder.present? && holder != client

    Redis::Alfred.setex(lease(account, ext), client, LEASE)
    true
  end

  def free(account, ext, client)
    Redis::Alfred.delete(lease(account, ext)) if Redis::Alfred.get(lease(account, ext)) == client
  end

  # ---- calls of the last days for one line: its own, and the missed ones of its branch
  def calls(account, ext)
    return [] unless MidyafBevatel.key

    now = settings(account)
    own = now.dig('lines', ext, 'queue')
    queues = now['queues'].pluck('id')
    day = MidyafBevatel.today
    all = MidyafBevatel.calls(day - (now.dig('numbers', 'days').to_i.clamp(1, 7) - 1), day)
    spoken = {} # phone => time of the last call somebody talked on; all is newest first
    all.each { |c| spoken[c[4]] ||= c[1] if c[4] && c[7].positive? }
    waiting = {}
    all.filter_map do |c|
      queue = c[2].to_s
      missed = own && queue == own && MISSED.include?(c[5])
      next unless missed || c[3].to_s == ext

      open = missed && c[4] && !(spoken[c[4]] && spoken[c[4]] > c[1]) && !waiting[c[4]]
      waiting[c[4]] = true if open
      { id: c[0], at: c[1], phone: c[4], kind: missed ? 'missed' : (queues.include?(queue) ? 'in' : 'out'), wait: c[6], talk: c[7], open: open || false }
    end.first(60)
  end
end

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_phone', to: 'api/v1/accounts/midyaf_phone#show'
    get 'midyaf_phone/calls', to: 'api/v1/accounts/midyaf_phone#calls'
    post 'midyaf_phone', to: 'api/v1/accounts/midyaf_phone#create'
  end
end
