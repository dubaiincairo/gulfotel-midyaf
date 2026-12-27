# frozen_string_literal: true

# Midyaf: sign in with the company account, Zoho or Google (owner, 24 Dec 2026). Our own code: Chatwoot's SAML is a paid function and stays off.
#   1. /midyaf/sign-in/start remembers a random state in a sealed cookie and sends the person to the provider.
#   2. The provider sends them back to /midyaf/sign-in/callback with a code, which the server exchanges for an identity token.
#   3. The token must be signed by the provider, be meant for our client, be fresh, and carry a confirmed address in one of the company's domains.
#   4. That address must already be a member of the account. Nobody is ever added here. Then Chatwoot's own one-time sign-in link finishes the job.
# Signing in with a password keeps working: the mobile app needs it, and a wrong setting must never lock everybody out.
# Kept for each account (the system will be sold as a service): MIDYAF_SIGNIN = { accounts: { "1": { provider, region, client, secret (sealed), domains, on, tested } } }
module MidyafSignin
  CONFIG = 'MIDYAF_SIGNIN'
  COOKIE = 'sb_signin'
  ZOHO = { 'com' => 'accounts.zoho.com', 'sa' => 'accounts.zoho.sa', 'eu' => 'accounts.zoho.eu', 'in' => 'accounts.zoho.in', 'ae' => 'accounts.zoho.ae', 'uk' => 'accounts.zoho.uk',
           'au' => 'accounts.zoho.com.au', 'jp' => 'accounts.zoho.jp', 'ca' => 'accounts.zohocloud.ca', 'sg' => 'accounts.zoho.sg' }.freeze
  # addresses anybody can open: never a company's domain
  PUBLIC = %w[gmail.com googlemail.com hotmail.com outlook.com live.com msn.com yahoo.com icloud.com me.com zoho.com zohomail.com zohomail.sa proton.me protonmail.com aol.com].freeze

  class Failed < StandardError; end

  module_function

  def row
    InstallationConfig.find_by(name: CONFIG)
  end

  def all
    ((row&.value || {}).to_h.with_indifferent_access[:accounts] || {})
  end

  def settings(account_id)
    all[account_id.to_s] || {}
  end

  def write(account_id)
    config = row || InstallationConfig.create!(name: CONFIG, locked: true, value: {})
    config.with_lock do
      config = row
      every = (config.value || {}).to_h.deep_stringify_keys['accounts'] || {}
      now = yield(every[account_id.to_s] || {})
      now ? every[account_id.to_s] = now : every.delete(account_id.to_s)
      config.value = { 'accounts' => every }
      config.save!
    end
  end

  def crypt(name = 'midyaf sign-in key')
    ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key(name, 32), cipher: 'aes-256-gcm')
  end

  def home
    ENV.fetch('FRONTEND_URL', 'http://localhost:3000').chomp('/')
  end

  # Where a person goes after the provider: the company's own address when they started there, else the common one. The provider itself always sends people
  # to the common address (that is the one written down there), so "from" travels in the sealed cookie and counts only when it is really this company's address.
  def door(from, account_id = nil)
    return home if from.blank?

    account_id ? (MidyafLook.brand_of(account_id)['domain'] == from ? "https://#{from}" : home) : (MidyafLook.domain?(from) ? "https://#{from}" : home)
  end

  # nil on the common address
  def own(host)
    host.to_s.downcase.then { |h| h if h != MidyafLook.home_host && MidyafLook.domain?(h) }
  end

  def back
    "#{home}/midyaf/sign-in/callback"
  end

  # where the provider lives; only addresses from this list are ever called
  def places(set)
    return { auth: 'https://accounts.google.com/o/oauth2/v2/auth', token: 'https://oauth2.googleapis.com/token', keys: 'https://www.googleapis.com/oauth2/v3/certs', names: %w[https://accounts.google.com accounts.google.com] } if set['provider'] == 'google'

    host = ZOHO.fetch(set['region'], ZOHO['com'])
    { auth: "https://#{host}/oauth/v2/auth", token: "https://#{host}/oauth/v2/token", keys: "https://#{host}/oauth/v2/keys", names: ["https://#{host}", host] }
  end

  def save(account_id, wish)
    provider = wish[:provider] == 'google' ? 'google' : 'zoho'
    region = ZOHO.key?(wish[:region].to_s) ? wish[:region].to_s : 'com'
    client, secret = wish.values_at(:client, :secret).map { |x| x.to_s.strip }
    domains = wish[:domains].to_s.downcase.split(/[\s,،;]+/).map { |d| d.delete_prefix('@') }.reject(&:empty?).uniq
    raise Failed, 'client' unless client.match?(/\A[\w.-]{10,200}\z/)
    raise Failed, 'secret' unless secret.empty? || secret.match?(/\A[\x21-\x7E]{10,200}\z/)
    raise Failed, 'domains' if domains.empty? || domains.size > 20 || domains.any? { |d| !d.match?(/\A[a-z0-9-]+(\.[a-z0-9-]+)+\z/) }
    raise Failed, 'public' if domains.intersect?(PUBLIC)
    raise Failed, 'taken' if all.any? { |id, set| id != account_id.to_s && set['domains'].to_a.intersect?(domains) }

    write(account_id) do |was|
      same = was.values_at('provider', 'region', 'client') == [provider, region, client]
      raise Failed, 'secret' if secret.empty? && !(same && was['secret'])

      now = { 'provider' => provider, 'region' => region, 'client' => client, 'domains' => domains, 'secret' => secret.empty? ? was['secret'] : crypt.encrypt_and_sign(secret) }
      # new access details must be tried again before the button is shown
      same && secret.empty? ? now.merge(was.slice('on', 'tested')) : now
    end
  end

  def switch(account_id, on)
    write(account_id) do |was|
      raise Failed, 'untested' if on && !was['tested']

      was.merge('on' => on)
    end
  end

  def forget(account_id)
    write(account_id) { nil }
  end

  def tested(account_id)
    write(account_id) { |was| was.merge('tested' => Time.now.to_i) }
  end

  # what the sign-in page may know: the provider's name, or 'ask' when several companies use this server and the address decides
  def button(host = nil)
    if own(host) # a company's own address: only this company counts
      set = settings(MidyafLook.company('brand', host)&.first)
      return set['on'] ? set['provider'] : nil
    end

    on = all.values.select { |set| set['on'] }
    on.empty? ? nil : (on.one? ? on.first['provider'] : 'ask')
  rescue StandardError
    nil
  end

  def account_for(email, from = nil)
    if own(from)
      id = MidyafLook.company('brand', from)&.first
      raise Failed, 'off' unless settings(id)['on']

      return id
    end

    on = all.select { |_, set| set['on'] }
    return on.keys.first if on.one?

    domain = email.to_s.downcase.split('@').last
    on.find { |_, set| set['domains'].include?(domain) }&.first or raise Failed, 'company'
  end

  # a person who tries the settings before they are switched on
  def trial(account_id, user_id)
    crypt('midyaf sign-in trial').encrypt_and_sign({ 'account' => account_id.to_s, 'user' => user_id }.to_json, expires_in: 5.minutes)
  end

  def trial_of(text)
    JSON.parse(crypt('midyaf sign-in trial').decrypt_and_verify(text.to_s))
  rescue StandardError
    raise Failed, 'old'
  end

  # [address of the provider, text for the cookie]
  def leave(account_id, trial: nil, from: nil)
    set = settings(account_id)
    raise Failed, 'off' unless set['secret'] && (set['on'] || trial)

    state = SecureRandom.urlsafe_base64(32)
    ask = { response_type: 'code', client_id: set['client'], redirect_uri: back, scope: set['provider'] == 'google' ? 'openid email' : 'email', state: state }
    ask[:hd] = set['domains'].first if set['provider'] == 'google' && set['domains'].one?
    [ "#{places(set)[:auth]}?#{ask.to_query}", crypt('midyaf sign-in cookie').encrypt_and_sign({ 'state' => state, 'account' => account_id.to_s, 'trial' => trial, 'from' => from }.compact.to_json, expires_in: 10.minutes) ]
  end

  # the cookie of this browser must hold the state that came back
  def opened(cookie, state)
    note = JSON.parse(crypt('midyaf sign-in cookie').decrypt_and_verify(cookie.to_s))
    raise Failed, 'old' unless state.present? && ActiveSupport::SecurityUtils.secure_compare(note['state'], state.to_s)

    note
  rescue Failed
    raise
  rescue StandardError
    raise Failed, 'old'
  end

  # the confirmed address behind the code
  def address(account_id, code)
    set = settings(account_id)
    raise Failed, 'off' unless set['secret']

    answer = HTTParty.post(places(set)[:token], timeout: 12, follow_redirects: false, headers: { 'Accept' => 'application/json' },
                                                body: { grant_type: 'authorization_code', client_id: set['client'], client_secret: crypt.decrypt_and_verify(set['secret']), redirect_uri: back, code: code.to_s })
    said = answer.parsed_response.is_a?(Hash) ? answer.parsed_response : {}
    if said['id_token'].blank?
      why = said['error'].to_s[/\A[\w -]{1,60}\z/]
      Rails.logger.error("[sign-in] #{set['provider']} answered #{answer.code} #{why}")
      raise Failed, why.to_s.match?(/client/) ? 'refused' : 'provider'
    end
    who = read(set, said['id_token'])
    email = who['email'].to_s.strip.downcase
    raise Failed, 'unconfirmed' unless email.include?('@') && who['email_verified'].to_s == 'true'
    raise Failed, 'domain' unless set['domains'].include?(email.split('@').last)

    email
  rescue Failed
    raise
  rescue StandardError => e
    Rails.logger.error("[sign-in] #{e.class}")
    raise Failed, 'provider'
  end

  def read(set, token)
    spot = places(set)
    find = lambda do |o|
      Rails.cache.delete("sb_signin_keys:#{spot[:keys]}") if o[:invalidate] || o[:kid_not_found]
      Rails.cache.fetch("sb_signin_keys:#{spot[:keys]}", expires_in: 6.hours) do
        got = HTTParty.get(spot[:keys], timeout: 8, follow_redirects: false, format: :json)
        raise Failed, 'provider' unless got.code == 200

        { 'keys' => got.parsed_response['keys'].select { |k| k['use'] == 'sig' && k['kty'] == 'RSA' } }
      end.deep_symbolize_keys
    end
    who, = JWT.decode(token, nil, true, algorithms: %w[RS256 RS384], jwks: find, aud: set['client'], verify_aud: true, leeway: 60, required_claims: %w[exp aud iss email])
    raise Failed, 'provider' unless spot[:names].include?(who['iss'].to_s.chomp('/'))

    who
  rescue JWT::DecodeError => e
    Rails.logger.error("[sign-in] token refused: #{e.class}")
    raise Failed, 'provider'
  end

  # the member of this account with that address; like Chatwoot's own Google sign-in, a person who never confirmed gets a new random password
  def member(account_id, email)
    user = User.from_email(email)
    raise Failed, 'nobody' unless user && AccountUser.exists?(account_id: account_id, user_id: user.id)

    unless user.confirmed?
      user.skip_confirmation!
      user.password = "#{SecureRandom.hex(16)}aA1!"
      user.save!
    end
    raise Failed, 'nobody' unless user.active_for_authentication?

    user
  end
end

Rails.application.routes.prepend do
  get '/midyaf/sign-in/start', to: 'midyaf_signin#start', format: false
  get '/midyaf/sign-in/callback', to: 'midyaf_signin#callback', format: false
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_signin', to: 'api/v1/accounts/midyaf_signin#show'
    post 'midyaf_signin', to: 'api/v1/accounts/midyaf_signin#create'
    delete 'midyaf_signin', to: 'api/v1/accounts/midyaf_signin#destroy'
  end
end
