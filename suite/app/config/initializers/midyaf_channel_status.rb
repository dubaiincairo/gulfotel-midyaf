# frozen_string_literal: true

# Midyaf (owner, 22 Dec 2026: "add the connectivity status for every channel, not only the not connected").
# GET /midyaf/channels.json -> { "<inbox id>": "ok" | "down" | "unknown" }, shown in the Channels menu (vueapp.html.erb).
# Only the channels of the hotel the signed-in person works in (?account=<id>, else the last one used); nobody signed in: {}.
# Each channel is really asked, at most once every 5 minutes for everybody of the hotel together:
#   WhatsApp  : Meta says the number is CONNECTED          Facebook : the page still sends its messages to our app
#   Instagram : Meta accepts the account's key             E-mail   : the mailbox accepts the login
#   Tickets, website agents : our own bot answers           Google reviews : the last round at Google worked
# "unknown" = the check itself could not finish (time-out). No names, keys or numbers are returned.
module MidyafChannelStatus
  GRAPH = 'https://graph.facebook.com/v22.0'
  module_function

  def call(env)
    request = ActionDispatch::Request.new(env)
    id = MidyafAccount.signed_in(request, request.params['account'])
    body = id ? Rails.cache.fetch("midyaf_channel_status/#{id}", expires_in: 5.minutes, race_condition_ttl: 30.seconds) { check(id) } : {}
    [200, { 'content-type' => 'application/json', 'cache-control' => 'no-store' }, [body.to_json]]
  end

  def check(id)
    Inbox.where(account_id: id).includes(:channel).map { |inbox| [inbox.id, probe(inbox.channel)] }
         .map { |id, job| [id, Thread.new { run(job) }] }
         .to_h { |id, thread| [id, thread.value] }
  end

  def run(job)
    job.call ? 'ok' : 'down'
  rescue Net::IMAP::NoResponseError, Net::IMAP::BadResponseError
    'down'
  rescue StandardError => e
    Rails.logger.warn("[midyaf_channel_status] #{e.class}")
    'unknown'
  end

  # Reads what it needs from the database now; the returned job only uses the network.
  def probe(channel)
    return -> { false } if channel.respond_to?(:reauthorization_required?) && channel.reauthorization_required?

    return -> { true } if channel.is_a?(Channel::Api) && channel.inbox&.name == MidyafColleagues::INBOX_NAME # lives on this server only

    return -> { MidyafReviews.working?(channel.account_id) } if MidyafReviews.ours?(channel.inbox) # what the last round at Google said

    case channel
    when Channel::Whatsapp then whatsapp(channel.provider_config)
    when Channel::FacebookPage then facebook(channel.page_id, channel.page_access_token)
    when Channel::Instagram then instagram(channel.access_token)
    when Channel::Email then mail(channel)
    else -> { HTTParty.get("#{MidyafBranches::URL}/health", timeout: 5).success? }
    end
  end

  def whatsapp(config)
    id = config['phone_number_id']
    key = config['api_key']
    -> { graph("#{GRAPH}/#{id}", fields: 'status', access_token: key)&.dig('status') == 'CONNECTED' }
  end

  def facebook(page, key)
    -> { graph("#{GRAPH}/#{page}/subscribed_apps", access_token: key)&.dig('data').present? }
  end

  def instagram(key)
    -> { graph('https://graph.instagram.com/v22.0/me', fields: 'user_id', access_token: key).present? }
  end

  def mail(channel)
    return -> { false } unless channel.imap_enabled

    address, port, ssl, login, password = channel.values_at(:imap_address, :imap_port, :imap_enable_ssl, :imap_login, :imap_password)
    lambda do
      imap = Net::IMAP.new(address, port: port, ssl: ssl, open_timeout: 6)
      imap.login(login, password)
      true
    ensure
      imap&.disconnect
    end
  end

  # nil when Meta refuses the key; an error on Meta's own side counts as "unknown"
  def graph(url, query)
    reply = HTTParty.get(url, query: query, timeout: 6)
    raise "Meta #{reply.code}" if reply.code >= 500 || reply.code == 429

    reply.success? ? reply.parsed_response : nil
  end
end

Rails.application.routes.prepend { get '/midyaf/channels.json', to: ->(env) { MidyafChannelStatus.call(env) }, format: false }
