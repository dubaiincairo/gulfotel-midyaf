# frozen_string_literal: true

# Midyaf: Google reviews of the hotels as a channel, answered from here (owner, 24 Dec 2026).
#   - Every ten minutes the server asks Google for new and changed reviews (Business Profile Reviews API) of the hotels that were chosen.
#   - Each review is one chat in the channel "Google reviews", in the branch team of the hotel. Stars and text are the guest's message.
#   - What an employee writes there (not a private note) becomes the hotel's public reply on Google. Google keeps one reply for each review, so a
#     second message replaces the first, and deleting it takes it away from Google. Google checks replies; its answer is shown under the message.
#   - Nothing automatic is ever sent: no bot, no greeting, no rating request. Only a person's message goes out.
# Google opens this service only for approved projects ("Application for basic API access"). One project serves the whole server; each account
# connects its own Google account. MIDYAF_REVIEWS = { client: { id, secret (sealed), by: "<account>" }, accounts: { "1": { refresh (sealed), who,
# inbox, places: [{ id, title, city, open, team, label, on, stars, count }], days, on, last } } }
module MidyafReviews
  CONFIG = 'MIDYAF_REVIEWS'
  COOKIE = 'sb_reviews'
  NAME = 'Google reviews'
  MARK = { 'sb' => 'google_reviews' }.freeze # on the channel, so renaming it breaks nothing
  AUTH = 'https://accounts.google.com/o/oauth2/v2/auth'
  TOKEN = 'https://oauth2.googleapis.com/token'
  SCOPE = 'openid email https://www.googleapis.com/auth/business.manage'
  ACCOUNTS = 'https://mybusinessaccountmanagement.googleapis.com/v1/accounts'
  PLACES = 'https://mybusinessbusinessinformation.googleapis.com/v1'
  REVIEWS = 'https://businessprofilereviews.googleapis.com/v1alpha'
  DAYS = [30, 90, 365].freeze # how far back the first import looks
  LONG = 4096                 # bytes Google accepts in a reply

  class Failed < StandardError; end

  module_function

  # ---- settings
  def data
    (InstallationConfig.find_by(name: CONFIG)&.value || {}).to_h.with_indifferent_access
  end

  def settings(account_id)
    (data[:accounts] || {})[account_id.to_s] || {}
  end

  # yields [client, settings of the account]; returns the same pair changed
  def write(account_id)
    config = InstallationConfig.find_by(name: CONFIG) || InstallationConfig.create!(name: CONFIG, locked: true, value: {})
    config.with_lock do
      all = (config.value || {}).to_h.deep_stringify_keys
      every = all['accounts'] || {}
      client, mine = yield(all['client'], every[account_id.to_s] || {})
      mine ? every[account_id.to_s] = mine : every.delete(account_id.to_s)
      config.value = { 'client' => client, 'accounts' => every }.compact
      config.save!
    end
  end

  def change(account_id, more)
    write(account_id) { |client, was| [client, was.merge(more)] }
  end

  def seal(text, name = 'key', live: nil)
    MidyafSignin.crypt("midyaf reviews #{name}").encrypt_and_sign(text.to_s, expires_in: live)
  end

  def open(text, name = 'key')
    MidyafSignin.crypt("midyaf reviews #{name}").decrypt_and_verify(text.to_s)
  end

  def back
    "#{MidyafSignin.home}/midyaf/reviews/callback"
  end

  # the first account that saved the project keeps it; other companies on this server only connect
  def client(account_id, wish)
    id, secret = wish.values_at(:client, :secret).map { |x| x.to_s.strip }
    raise Failed, 'client' unless id.match?(/\A[\w-]{10,150}\.apps\.googleusercontent\.com\z/)
    raise Failed, 'secret' unless secret.empty? || secret.match?(/\A[\x21-\x7E]{10,200}\z/)

    write(account_id) do |was, mine|
      raise Failed, 'client' if was && was['by'] != account_id.to_s
      raise Failed, 'secret' if secret.empty? && !(was && was['id'] == id)

      same = was && was['id'] == id && secret.empty?
      [same ? was : { 'id' => id, 'secret' => seal(secret), 'by' => account_id.to_s }, same ? mine : mine.except('refresh', 'who')]
    end
  end

  # ---- connecting the Google account that manages the hotels
  def ticket(account_id, user_id)
    seal({ account: account_id.to_s, user: user_id }.to_json, 'ticket', live: 5.minutes)
  end

  def leave(text)
    who = JSON.parse(open(text, 'ticket'))
    key = data[:client] or raise Failed, 'client'
    state = SecureRandom.urlsafe_base64(32)
    ask = { response_type: 'code', client_id: key['id'], redirect_uri: back, scope: SCOPE, state: state, access_type: 'offline', prompt: 'consent', include_granted_scopes: 'false' }
    ["#{AUTH}?#{ask.to_query}", seal(who.merge(state: state).to_json, 'cookie', live: 10.minutes)]
  rescue ActiveSupport::MessageEncryptor::InvalidMessage, JSON::ParserError
    raise Failed, 'old'
  end

  def opened(cookie, state)
    note = JSON.parse(open(cookie, 'cookie'))
    raise Failed, 'old' unless state.present? && ActiveSupport::SecurityUtils.secure_compare(note['state'], state.to_s)

    note
  rescue ActiveSupport::MessageEncryptor::InvalidMessage, JSON::ParserError
    raise Failed, 'old'
  end

  def arrived(account_id, code)
    said = exchange(grant_type: 'authorization_code', code: code.to_s, redirect_uri: back)
    raise Failed, 'scope' unless said['scope'].to_s.include?('business.manage')
    raise Failed, 'google' if said['refresh_token'].blank?

    who = (JWT.decode(said['id_token'].to_s, nil, false).first['email'] rescue nil) # rubocop:disable Style/RescueModifier -- only shown to the administrator
    Rails.cache.delete("sb_reviews_token:#{account_id}")
    change(account_id, 'refresh' => seal(said['refresh_token']), 'who' => who)
  end

  def exchange(body)
    key = data[:client] or raise Failed, 'client'
    got = HTTParty.post(TOKEN, timeout: 12, follow_redirects: false, body: body.merge(client_id: key['id'], client_secret: open(key['secret'])))
    said = got.parsed_response.is_a?(Hash) ? got.parsed_response : {}
    return said if got.success? && said['access_token'].present?

    Rails.logger.error("[reviews] sign-in answered #{got.code} #{said['error'].to_s[/\A[\w-]{1,40}\z/]}")
    raise Failed, { 'invalid_grant' => 'again', 'invalid_client' => 'refused', 'unauthorized_client' => 'refused' }[said['error']] || 'google'
  end

  def token(account_id)
    kept = Rails.cache.read("sb_reviews_token:#{account_id}")
    return open(kept) if kept

    set = settings(account_id)
    raise Failed, 'again' if set['refresh'].blank?

    said = exchange(grant_type: 'refresh_token', refresh_token: open(set['refresh']))
    Rails.cache.write("sb_reviews_token:#{account_id}", seal(said['access_token']), expires_in: 45.minutes)
    said['access_token']
  end

  def call(account_id, verb, url, body = nil)
    o = { headers: { 'Authorization' => "Bearer #{token(account_id)}", 'Accept' => 'application/json' }, timeout: 20, follow_redirects: false }
    o = o.merge(body: body.to_json, headers: o[:headers].merge('Content-Type' => 'application/json')) if body
    got = HTTParty.public_send(verb, url, **o)
    return got.parsed_response.is_a?(Hash) ? got.parsed_response : {} if got.success?

    raise Failed, why(got, url)
  rescue SocketError, Timeout::Error, SystemCallError, OpenSSL::SSL::SSLError, HTTParty::Error
    raise Failed, 'google'
  end

  # Google's refusals in one word each
  def why(got, url)
    error = got.parsed_response.is_a?(Hash) ? got.parsed_response['error'].to_h : {}
    hints = Array(error['details']).grep(Hash)
    meta = hints.filter_map { |d| d['metadata'] }.reduce({}, :merge)
    reason = hints.filter_map { |d| d['reason'] }.first
    Rails.logger.error("[reviews] #{URI(url).host} answered #{got.code} #{reason}")
    case got.code
    when 400 then 'invalid'
    when 401 then 'again'
    when 403 then reason == 'SERVICE_DISABLED' ? 'disabled' : 'forbidden'
    when 404 then 'gone'
    when 429 then meta['quota_limit_value'] == '0' ? 'quota' : 'busy'
    else 'google'
    end
  end

  # every hotel the connected Google account manages
  def places(account_id)
    found = []
    pages(account_id, ACCOUNTS, {}, 'accounts', 5) do |a|
      pages(account_id, "#{PLACES}/#{a['name']}/locations", { readMask: 'name,title,storefrontAddress,metadata,openInfo', pageSize: 100 }, 'locations', 10) do |l|
        found << { 'id' => l['name'], 'title' => l['title'].to_s[0, 120], 'city' => l.dig('storefrontAddress', 'locality').to_s[0, 60], 'open' => l.dig('openInfo', 'status').to_s[0, 30] }
      end
    end
    found.uniq { |x| x['id'] }.select { |x| x['id'].to_s.match?(%r{\Alocations/\d+\z}) }
  end

  def pages(account_id, url, query, list, most)
    page = nil
    most.times do
      ask = query.merge(page ? { pageToken: page } : {})
      said = call(account_id, :get, ask.empty? ? url : "#{url}?#{ask.to_query}")
      Array(said[list]).each { |x| return if yield(x) == :enough }
      page = said['nextPageToken'].presence or return
    end
  end

  # ---- the channel
  def inbox(account_id)
    Inbox.find_by(account_id: account_id, id: settings(account_id)['inbox'])
  end

  def ours?(inbox)
    inbox&.channel_type == 'Channel::Api' && inbox.channel&.additional_attributes.to_h['sb'] == MARK['sb']
  end

  # members: the same people who answer WhatsApp, never "everybody"
  def inbox!(account)
    inbox(account.id) || ActiveRecord::Base.transaction do
      channel = Channel::Api.create!(account: account, additional_attributes: MARK)
      box = account.inboxes.create!(name: NAME, channel: channel, enable_auto_assignment: false, csat_survey_enabled: false, greeting_enabled: false, working_hours_enabled: false)
      like = account.inboxes.where(channel_type: 'Channel::Whatsapp').max_by { |i| i.inbox_members.count }
      people = like ? like.inbox_members.pluck(:user_id) : account.administrators.pluck(:id)
      people.each { |id| InboxMember.create!(inbox: box, user_id: id) }
      change(account.id, 'inbox' => box.id)
      box
    end
  end

  # wish = [{ id, team, label, on }]; only hotels Google really shows for this account
  def choose(account, wish, days)
    known = places(account.id).index_by { |x| x['id'] }
    old = Array(settings(account.id)['places']).index_by { |x| x['id'] }
    teams = account.teams.pluck(:id)
    labels = account.labels.pluck(:title)
    list = wish.filter_map do |w|
      place = known[w['id'].to_s] or next
      old[place['id']].to_h.slice('stars', 'count', 'since').merge(place, 'team' => (w['team'].to_i if teams.include?(w['team'].to_i)), 'label' => (w['label'] if labels.include?(w['label'])), 'on' => w['on'].to_s == 'true')
    end
    raise Failed, 'none' if list.none? { |x| x['on'] }

    inbox!(account)
    change(account.id, 'places' => list, 'days' => DAYS.include?(days.to_i) ? days.to_i : 90, 'on' => true)
    MidyafReviewsJob.perform_later('sync', account.id)
  end

  def forget(account_id)
    Rails.cache.delete("sb_reviews_token:#{account_id}")
    write(account_id) { |client, was| [client, was.slice('inbox').merge('on' => false)] } # the chats stay
  end

  # ---- reading. Returns how many reviews were new or changed
  def sync(account_id)
    set = settings(account_id)
    box = inbox(account_id)
    return 0 unless set['on'] && box
    return 0 unless Redis::Alfred.set("MIDYAF_REVIEWS::busy::#{account_id}", 1, nx: true, ex: 15.minutes.to_i)

    start = Time.now.to_i
    done = 0
    list = Array(set['places']).map do |place|
      next place unless place['on']

      since = place['since'] ? Time.zone.at(place['since']) - 2.days : set['days'].to_i.days.ago
      # Google lists the last changed review first
      pages(account_id, "#{REVIEWS}/#{place['id']}/reviews", { pageSize: 50 }, 'reviews', 40) do |r|
        next :enough if Time.zone.parse(r['updateTime'] || r['createTime']) < since

        done += 1 if take(box, place, r, quiet: place['since'].nil?)
        nil
      end
      sum = call(account_id, :get, "#{REVIEWS}/#{place['id']}/reviewSummary")
      place.merge('since' => start, 'stars' => sum['averageRating'], 'count' => sum['reviewCount']).compact
    end
    # the hotels may have been chosen again meanwhile: only the numbers are carried over
    write(account_id) do |client, was|
      now = list.index_by { |x| x['id'] }
      [client, was.merge('last' => start, 'places' => Array(was['places']).map { |x| x.merge(now[x['id']].to_h.slice('since', 'stars', 'count')) })]
    end
    Redis::Alfred.delete("MIDYAF_REVIEWS::trouble::#{account_id}")
    done
  rescue Failed => e
    Redis::Alfred.setex("MIDYAF_REVIEWS::trouble::#{account_id}", { why: e.message, at: Time.now.to_i }.to_json, 2.days.to_i)
    0
  ensure
    Redis::Alfred.delete("MIDYAF_REVIEWS::busy::#{account_id}") if start
  end

  def busy?(account_id)
    Redis::Alfred.get("MIDYAF_REVIEWS::busy::#{account_id}").present?
  end

  def working?(account_id)
    set = settings(account_id)
    set['on'] && set['refresh'].present? && trouble(account_id).nil?
  end

  def trouble(account_id)
    text = Redis::Alfred.get("MIDYAF_REVIEWS::trouble::#{account_id}")
    text && JSON.parse(text)
  end

  # events of old reviews would ring everybody's phone: the first import is silent
  def silently(quiet)
    was = Thread.current[:sb_quiet]
    Thread.current[:sb_quiet] = quiet
    yield
  ensure
    Thread.current[:sb_quiet] = was
  end

  def stars(review)
    n = review['starRating'].to_i.clamp(1, 5)
    ('★' * n) + ('☆' * (5 - n))
  end

  def words(review)
    [stars(review), review['comment'].to_s.strip[0, 10_000].presence].compact.join("\n")
  end

  # what our page draws as a card
  def card(place, review, more = {})
    media = Array(review['reviewMediaItems']).first(10).filter_map { |m| { 'pic' => m['thumbnailUrl'], 'film' => m['videoUrl'] }.compact if picture?(m['thumbnailUrl']) }
    { 'sb_review' => { 'stars' => review['starRating'].to_i.clamp(1, 5), 'place' => place['title'], 'url' => (review['reviewReplyUrl'] if review['reviewReplyUrl'].to_s.start_with?('https://')), 'media' => media }.compact.merge(more) }
  end

  def picture?(url)
    uri = URI.parse(url.to_s)
    uri.scheme == 'https' && uri.host.to_s.match?(/(\A|\.)(googleusercontent|ggpht|google)\.com\z/)
  rescue URI::InvalidURIError
    false
  end

  def print_of(review)
    Digest::SHA256.hexdigest(words(review))[0, 24]
  end

  def flat(text)
    text.to_s.gsub(/\s+/, ' ').strip
  end

  # true when something was written
  def take(box, place, review, quiet: false)
    source = "google:#{review['name']}"
    chat = ContactInbox.find_by(inbox_id: box.id, source_id: source)&.conversations&.order(:id)&.last
    silently(quiet || (chat.nil? && Time.zone.parse(review['createTime']) < 3.days.ago)) { chat ? renew(chat, place, review) : start(box, place, review, source) }
  rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique, ArgumentError, TypeError => e
    Rails.logger.error("[reviews] one review skipped: #{e.class}")
    false
  end

  def start(box, place, review, source)
    at = Time.zone.parse(review['createTime'])
    who = review['reviewer'].to_h
    guest = box.account.contacts.create!(name: who['displayName'].to_s.strip[0, 100].presence || 'Google user', additional_attributes: { 'sb' => MARK['sb'] })
    link = ContactInbox.create!(contact: guest, inbox: box, source_id: source)
    low = review['starRating'].to_i <= 2
    chat = Conversation.create!(account_id: box.account_id, inbox_id: box.id, contact_id: guest.id, contact_inbox_id: link.id, status: :open, priority: (low ? :high : nil), team_id: place['team'],
                                created_at: at, last_activity_at: at, additional_attributes: { 'sb_review' => { 'name' => review['name'], 'print' => print_of(review), 'stars' => review['starRating'].to_i } })
    chat.update!(label_list: [place['label']]) if place['label'].present?
    chat.messages.create!(account_id: box.account_id, inbox_id: box.id, message_type: :incoming, sender: guest, content: words(review), content_attributes: card(place, review), created_at: at)
    answered(chat, review['reviewReply']) if review['reviewReply'].present?
    Avatar::AvatarFromUrlJob.perform_later(guest, who['profilePhotoUri']) if picture?(who['profilePhotoUri'])
    true
  end

  # a reply written on Google itself, not here
  def answered(chat, reply)
    at = Time.zone.parse(reply['updateTime'] || Time.current.iso8601)
    replaced(chat)
    chat.messages.create!(account_id: chat.account_id, inbox_id: chat.inbox_id, message_type: :outgoing, content: reply['comment'].to_s[0, 10_000], created_at: at, content_attributes: { 'sb_reply' => state(reply).merge('from' => 'google') })
    chat.reload.update!(status: :resolved, waiting_since: nil, first_reply_created_at: chat.first_reply_created_at || at)
  end

  def state(reply)
    { 'state' => reply['reviewReplyState'].presence || 'APPROVED', 'why' => reply['policyViolation'], 'at' => Time.zone.parse(reply['updateTime'] || Time.current.iso8601).to_i }.compact
  end

  def replies(chat)
    chat.messages.where(message_type: :outgoing, private: false).order(:id).select { |m| m.content_attributes['sb_reply'] && !m.content_attributes['deleted'] }
  end

  def replaced(chat, except: nil)
    replies(chat).each { |m| mark(m, 'old' => true) if m.id != except && !m.content_attributes.dig('sb_reply', 'old') }
  end

  def mark(message, more, columns = {})
    message.update!(content_attributes: message.content_attributes.to_h.merge('sb_reply' => message.content_attributes['sb_reply'].to_h.merge(more).compact), **columns)
  end

  def renew(chat, place, review)
    known = chat.additional_attributes['sb_review'].to_h
    fresh = false
    if known['print'] != print_of(review)
      chat.update!(additional_attributes: chat.additional_attributes.merge('sb_review' => known.merge('print' => print_of(review), 'stars' => review['starRating'].to_i)))
      chat.messages.create!(account_id: chat.account_id, inbox_id: chat.inbox_id, message_type: :incoming, sender: chat.contact, content: words(review), content_attributes: card(place, review, 'edited' => true))
      fresh = true
    end
    reply = review['reviewReply'] or return fresh
    mine = replies(chat).reject { |m| m.content_attributes.dig('sb_reply', 'old') }.last
    now = state(reply)
    if mine && flat(plain(mine.content)) == flat(reply['comment'])
      return fresh if mine.content_attributes['sb_reply'].slice('state', 'why') == now.slice('state', 'why')

      refused = now['state'] == 'REJECTED'
      mark(mine, now, refused ? { status: :failed, external_error: 'Google did not accept this reply' } : { status: :delivered })
      chat.reload.open! if refused && !chat.open?
      return true
    end
    return fresh if mine && now['at'] <= mine.content_attributes.dig('sb_reply', 'at').to_i # Google still shows the earlier text

    answered(chat, reply)
    true
  end

  # ---- answering
  def plain(text)
    text.to_s.gsub(/(\*\*|__)(?=\S)(.+?)(?<=\S)\1/m, '\2').gsub(/\[([^\]]+)\]\((https?:[^)\s]+)\)/, '\1 \2').gsub(/\\([\\`*_{}\[\]()#+\-.!~>|])/, '\1').strip
  end

  def answer(message)
    return unless message.outgoing? && !message.private? && message.sender.is_a?(User) && !message.content_attributes['deleted']

    chat = message.conversation
    text = plain(message.content)
    raise Failed, 'text' if text.empty? || message.attachments.any?
    raise Failed, 'long' if text.bytesize > LONG

    said = call(message.account_id, :patch, "#{REVIEWS}/#{chat.additional_attributes.dig('sb_review', 'name')}/reply", { comment: text })
    replaced(chat, except: message.id)
    mark(message, { 'state' => said['reviewReplyState'].presence_in(%w[PENDING APPROVED REJECTED]) || 'PENDING', 'at' => Time.now.to_i, 'why' => said['policyViolation'] }, { status: :sent, external_error: nil })
  rescue Failed => e
    message.update!(status: :failed, external_error: SAY[e.message] || SAY['google'])
  end

  # shown by the app when somebody touches the red sign; our page has its own words in both languages (code first)
  SAY = { 'text' => 'text: Google accepts text only, without files', 'long' => 'long: The reply is too long for Google', 'gone' => 'gone: The guest deleted this review', 'again' => 'again: The Google account must be connected again',
          'quota' => 'quota: Google has not approved the access yet', 'busy' => 'busy: Google asks to wait a little', 'forbidden' => 'forbidden: The connected Google account may not reply for this hotel',
          'invalid' => 'invalid: Google did not accept this text', 'disabled' => 'disabled: The reviews service is not switched on at Google', 'google' => 'google: Google did not answer' }.freeze

  # an employee deleted the reply here: it leaves Google too
  def take_back(message)
    mine = message.content_attributes['sb_reply']
    return if mine.nil? || mine['old']

    call(message.account_id, :delete, "#{REVIEWS}/#{message.conversation.additional_attributes.dig('sb_review', 'name')}/reply")
  rescue Failed => e
    raise unless e.message == 'gone'
  end

  # for Captain Hudhud, when an employee asks for a suggestion
  def hint(chat)
    return '' unless ours?(chat.inbox)

    'This is a public review on Google, and the reply is public too: everybody reads it. Answer in the language of the review, two to four short sentences. Thank the guest by first name, name what they liked or disliked, apologise once where something went wrong and say what the hotel does about it. ' \
      'Never mention booking details, room numbers, payments or other private things; invite the guest to contact the hotel instead. No discounts or gifts, no request to change the review.'
  end

  # chats waiting for a reply, for the settings page
  def waiting(account_id)
    box = inbox(account_id) or return {}
    box.conversations.where(status: %i[open pending]).group(:team_id).count
  end

  module Send
    def perform(message_id)
      message = Message.find_by(id: message_id)
      message && MidyafReviews.ours?(message.inbox) ? MidyafReviews.answer(message) : super
    end
  end

  module Quiet
    def dispatch(...)
      super unless Thread.current[:sb_quiet]
    end
  end

  module TakeBack
    def destroy
      MidyafReviews.take_back(message) if MidyafReviews.ours?(message.inbox)
      super
    rescue MidyafReviews::Failed => e
      render json: { error: MidyafReviews::SAY[e.message] || e.message }, status: :unprocessable_entity
    end
  end
end

class MidyafReviewsJob < ActiveJob::Base # rubocop:disable Rails/ApplicationJob
  queue_as :low
  discard_on(StandardError) { |_, e| Rails.logger.error("[reviews] #{e.class}: #{e.message.to_s[0, 200]}") }

  def perform(does = 'all', account_id = nil)
    return MidyafReviews.sync(account_id) if does == 'sync'

    (MidyafReviews.data[:accounts] || {}).each { |id, set| MidyafReviewsJob.perform_later('sync', id.to_i) if set['on'] && set['refresh'].present? }
  end
end

Rails.application.config.to_prepare do
  { SendReplyJob => MidyafReviews::Send, Dispatcher => MidyafReviews::Quiet, Api::V1::Accounts::Conversations::MessagesController => MidyafReviews::TakeBack }.each { |klass, patch| klass.prepend(patch) unless klass < patch }
  Sidekiq::Cron::Job.create(name: 'midyaf_reviews', cron: '*/10 * * * *', class: 'MidyafReviewsJob', queue: 'low', active_job: true) if Sidekiq.server?
end

Rails.application.routes.prepend do
  get '/midyaf/reviews/start', to: 'midyaf_reviews#start', format: false
  get '/midyaf/reviews/callback', to: 'midyaf_reviews#callback', format: false
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_reviews', to: 'api/v1/accounts/midyaf_reviews#show'
    post 'midyaf_reviews', to: 'api/v1/accounts/midyaf_reviews#create'
  end
end
