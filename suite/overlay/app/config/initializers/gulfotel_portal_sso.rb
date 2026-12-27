# frozen_string_literal: true

# Gulfotel: sign-in from the portal (my.gulfotel.online), the second way in beside Midyaf's own sign-in page
# (owner, 27 Dec 2026: clients may come from either).
#
# The portal's /go/midyaf sends the person to GET /gulfotel/sso/enter?t=<ticket>. The ticket is an
# HS256 JWT, valid at most 120 seconds and only once:
#   iss https://my.gulfotel.online, aud <this host>, sub portal user id, co portal company id,
#   cn company name, nm person name, em email, rl owner|admin|member, stf true for Gulfotel staff,
#   acc optional account id staff stored for the company, act "enter", jti, iat/nbf/exp, kid in the header.
# The key is HKDF-SHA256(portal SESSION_SECRET, salt "gulfotel-midyaf-sso", info kid), stored here in
# installation config GULFOTEL_PORTAL_SSO_KEYS ({"k1": "<base64>"}), written on the server, never printed.
#
# On a good ticket: the company's account (found by acc, then by custom_attributes.gulfotel_company_id,
# else created), the person's user (found by custom_attributes.gulfotel_user_id, then by email, else
# created with a random password nobody knows), the account membership with the portal role
# (owner/admin -> administrator, member -> agent), then Chatwoot's own one-time login link.
# When a person is taken out of the company, the portal calls POST /gulfotel/sso/leave with t=<ticket>, the same kind of ticket with
# act "leave" (sub, em, co): membership in that company's account and every session end. 200 {"ok":true}, also for somebody unknown here.
# Anything wrong -> back to the portal with ?notice=sso-failed. Nothing about the ticket is logged.
# Written against Chatwoot v4.19.0.
module GulfotelPortalSso
  PORTAL = ENV.fetch('GULFOTEL_PORTAL_URL', 'https://my.gulfotel.online').chomp('/')
  ISSUER = ENV.fetch('GULFOTEL_PORTAL_ISSUER', PORTAL)
  CONFIG_NAME = 'GULFOTEL_PORTAL_SSO_KEYS'
  # A client's own copy: the portal's id of that one company. Everybody else is sent back, and no account is ever made here.
  # Not set (test copy): any company with a good ticket gets its own account.
  COMPANY = ENV['GULFOTEL_COMPANY_ID'].to_s.strip.presence
  MAX_AGE = 120
  LEEWAY = 5
  LEFT = 'gulfotel_left'

  module_function

  def frontend
    ENV.fetch('FRONTEND_URL', 'https://app.gulfotel.online').chomp('/')
  end

  def audience
    URI.parse(frontend).host
  end

  # {kid => key bytes}, re-read every 5 minutes so a new key needs no restart.
  def keys
    if @keys.nil? || @keys_at < 5.minutes.ago
      @keys_at = Time.current
      raw = InstallationConfig.find_by(name: CONFIG_NAME)&.value
      raw = JSON.parse(raw) if raw.is_a?(String)
      @keys = (raw || {}).to_h.to_h { |kid, b64| [kid.to_s, Base64.strict_decode64(b64.to_s)] }
                         .select { |_, key| key.bytesize >= 32 }
    end
    @keys
  rescue StandardError
    @keys = {}
  end

  def verify(token, act = 'enter')
    return nil if token.blank? || token.length > 4096

    _, header = JWT.decode(token, nil, false)
    key = keys[header['kid'].to_s]
    return nil unless key && header['alg'] == 'HS256'

    payload, = JWT.decode(token, key, true, algorithm: 'HS256', iss: ISSUER, verify_iss: true,
                                            aud: audience, verify_aud: true, verify_iat: true, leeway: LEEWAY)
    return nil unless payload['act'] == act
    return nil if %w[sub co jti em].any? { |k| payload[k].blank? }
    return nil unless payload['exp'].is_a?(Integer) && payload['iat'].is_a?(Integer)
    return nil if payload['exp'] - payload['iat'] > MAX_AGE
    return nil unless payload['em'].to_s.match?(/\A[^\s@]+@[^\s@]+\.[^\s@]+\z/)

    payload
  rescue JWT::DecodeError, ArgumentError
    nil
  end

  # Each ticket works once.
  def first_use?(jti)
    Redis::Alfred.set("gulfotel_sso_jti:#{Digest::SHA256.hexdigest(jti.to_s)}", 1, nx: true, ex: MAX_AGE + 60)
  end

  # At most 30 tries a minute from one address (the portal itself, for people who leave: 300).
  def throttled?(ip, act = 'ip', most = 30)
    key = "gulfotel_sso_#{act}:#{ip}:#{Time.now.to_i / 60}"
    Redis::Alfred.with do |conn|
      n = conn.incr(key)
      conn.expire(key, 120) if n == 1
      n > most
    end
  end

  def account_for(claims)
    co = claims['co'].to_s
    # two people of a new company at the same moment: the second one waits and finds the account of the first
    ActiveRecord::Base.connection.execute(ActiveRecord::Base.sanitize_sql(['SELECT pg_advisory_xact_lock(hashtext(?))', "gulfotel-company-#{co}"]))
    if COMPANY
      return nil unless co == COMPANY

      account = Account.order(:id).first or return nil # the one setup/base.rb made
    else
      account = Account.find_by(id: claims['acc'].to_i) if claims['acc'].present?
      account ||= Account.where("custom_attributes ->> 'gulfotel_company_id' = ?", co).order(:id).first
      account ||= Account.create!(name: claims['cn'].presence || 'Hotel', locale: 'ar')
    end
    attrs = (account.custom_attributes || {}).to_h
    linked = attrs['gulfotel_company_id']
    return nil if linked.present? && linked != co # this account belongs to another company

    account.update!(custom_attributes: attrs.merge('gulfotel_company_id' => co)) if linked.blank?
    MidyafBase.prepare(account) unless MidyafBase.ready?(account) # a new hotel starts complete: tags, inner inboxes, its own bots
    account
  end

  # ---- a person leaves the company (removed in the portal). Their old messages keep their name.
  def leave(claims)
    co = claims['co'].to_s
    return if COMPANY && co != COMPANY

    account = Account.where("custom_attributes ->> 'gulfotel_company_id' = ?", co).order(:id).first or return
    # The portal's number of this person decides. The e-mail only counts for somebody the portal never sent here.
    user = User.where("custom_attributes ->> 'gulfotel_user_id' = ?", claims['sub'].to_s).order(:id).first
    user ||= User.from_email(claims['em'].to_s.downcase.strip)&.then { |u| u if u.custom_attributes.to_h['gulfotel_user_id'].blank? }
    return if user.nil? || user.type == 'SuperAdmin'

    gone = AccountUser.find_by(account_id: account.id, user_id: user.id)
    return unless gone || user.account_users.none? # never worked here, but works in another hotel: nothing to end

    ActiveRecord::Base.transaction do
      MidyafAccount.with(account) { gone.destroy! } if gone
      # Without a hotel left, the password opens nothing: see Gone below. A new ticket from the portal, or a hotel that adds them again, lifts it.
      user.custom_attributes = user.custom_attributes.to_h.merge(LEFT => Time.current.to_i)
      end_sessions(user)
    end
    ActionCable.server.broadcast("midyaf_out_#{user.id}", {}) # pages that are open right now
  end

  # Everything this person is signed in with ends: browsers, phones, keys, the live connection, a sign-in link that is still on its way.
  # Somebody who also works in another hotel signs in there again. The old password keeps working only where they are still a member.
  def end_sessions(user)
    user.tokens = {}
    user.pubsub_token = SecureRandom.base58(24)
    user.save!(validate: false)
    user.user_sessions.destroy_all
    user.notification_subscriptions.destroy_all
    user.access_token&.regenerate_token
    Redis::Alfred.scan_each(match: format(Redis::Alfred::USER_SSO_AUTH_TOKEN, user_id: user.id, token: '*')) { |link| Redis::Alfred.delete(link) }
  end

  # somebody the portal took out, who works in no hotel here any more
  module Gone
    def active_for_authentication?
      super && !(custom_attributes.to_h[LEFT] && account_users.none?)
    end
  end

  # the live connection of an open page listens for its own end
  module Live
    private

    def ensure_stream
      super
      stream_from("midyaf_out_#{@current_user.id}", ->(_) { connection.close(reason: 'signed_out', reconnect: false) }) if @current_user.is_a?(User)
    end
  end

  def user_for(claims)
    sub = claims['sub'].to_s
    email = claims['em'].to_s.downcase.strip
    user = User.where("custom_attributes ->> 'gulfotel_user_id' = ?", sub).order(:id).first
    user ||= User.from_email(email)
    if user.nil?
      user = User.new(name: claims['nm'].presence || email.split('@').first, email: email,
                      password: "#{SecureRandom.base64(24)}aA1!", custom_attributes: { 'gulfotel_user_id' => sub })
      user.skip_confirmation!
      user.save!
    end
    # The installation's super admin only through a staff ticket.
    return nil if user.type == 'SuperAdmin' && claims['stf'] != true

    attrs = (user.custom_attributes || {}).to_h
    linked = attrs['gulfotel_user_id']
    return nil if linked.present? && linked != sub

    user.update!(custom_attributes: attrs.merge('gulfotel_user_id' => sub)) if linked.blank?
    user.update!(confirmed_at: Time.current) if user.confirmed_at.nil?
    user
  end

  def membership!(account, user, claims)
    role = %w[owner admin].include?(claims['rl']) ? :administrator : :agent
    account_user = AccountUser.find_or_initialize_by(account_id: account.id, user_id: user.id)
    account_user.role = role
    account_user.active_at = Time.current # open this hotel's account, not the last one used
    account_user.save!
    user.update!(custom_attributes: user.custom_attributes.except(LEFT)) if user.custom_attributes.to_h.key?(LEFT)
  end
end

# The controller is app/controllers/gulfotel_portal_sso_controller.rb: defining it
# here, during boot, made `rake assets:precompile` fail (ActionController::Base loads every helper early).
Rails.application.config.to_prepare do
  User.prepend(GulfotelPortalSso::Gone) unless User < GulfotelPortalSso::Gone
  RoomChannel.prepend(GulfotelPortalSso::Live) unless RoomChannel < GulfotelPortalSso::Live
end

Rails.application.routes.prepend do
  get '/gulfotel/sso/enter', to: 'gulfotel_portal_sso#enter'
  post '/gulfotel/sso/leave', to: 'gulfotel_portal_sso#leave'
end
