# frozen_string_literal: true

# Midyaf: our own call centre dashboard on Bevatel's API (owner, 22 Dec 2026: "build here a full detailed dashboard using the
# api of bevatel instead of putting bevatel inside the chatwoot"). API: https://developers.bevatel.com/api-v1 (100 requests a minute).
#   GET    /api/v1/accounts/:account_id/midyaf_bevatel?from=YYYY-MM-DD&to=YYYY-MM-DD[&sync=1] (31 days at most) -> { calls, names, … }
#   POST   … key  -> checked with Bevatel first, then stored        DELETE … -> removes the key
#   GET    … report=<name>&from=&to=[&queue=][&page=][&sync=1] -> { rows, meta }: Bevatel's own ready reports (REPORTS below), so this page
#          can replace Bevatel's dashboard (owner, 23 Dec 2026). Only the names in REPORTS can be asked for.
# Administrators of the account read it, and save or remove its key. The key is stored encrypted, never sent to a browser or a log.
# The overview has one source: the list of calls. Its figures are counted from it in the browser (brand-assets/midyaf/sb-calls.js),
# so any filter is instant. Finished days are kept for two weeks, today for 45 seconds. Days are Riyadh days.
module MidyafBevatel
  CONFIG = 'MIDYAF_BEVATEL'
  URL = 'https://api.bevatel.com/v1/reports/'
  ZONE = '+03:00'
  PER_PAGE = 100
  REPORTS = {
    'agents' => 'agents/availability/metrics', 'pauses' => 'agents/pauses/metrics', 'dispositions' => 'agents/call-dispositions/metrics',
    'answered_agents' => 'answered/by-agents/metrics', 'answered_length' => 'answered/by-call-duration/metrics',
    'answered_causes' => 'answered/by-disconnection-causes/metrics', 'answered_speed' => 'answered/service-level/metrics',
    'missed_summary' => 'unanswered/summary', 'missed_causes' => 'unanswered/by-disconnection-causes/metrics',
    'missed_speed' => 'unanswered/service-level/metrics', 'numbers' => 'distribution/by-did/metrics', 'queues' => 'distribution/by-queues/metrics',
    'outgoing_agents' => 'outbound/dialed-by-agents/metrics', 'outgoing_causes' => 'outbound/by-disconnection-causes/metrics',
    'steps' => 'distribution/detailed-calls', 'recordings' => '../ai/analysis-reports'
  }.freeze
  PAGED = %w[steps recordings].freeze

  class Failed < StandardError; end

  module_function

  def row
    InstallationConfig.find_by(name: CONFIG)
  end

  # outside a page (Hudhud's job) nobody has said which account it is
  def for(account)
    before = Current.account
    Current.account = account
    yield
  ensure
    Current.account = before
  end

  # Each account has its own key (24 Dec 2026); the one saved before that belongs to the first account.
  def settings
    value = (row&.value || {}).to_h.with_indifferent_access
    id = MidyafAccount.id # without a known hotel this stops, it never takes the first one
    value.dig(:accounts, id.to_s) || (id == Account.minimum(:id) ? value.slice(:key, :last4) : {})
  end

  def crypt
    ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key('midyaf bevatel key', 32), cipher: 'aes-256-gcm')
  end

  def key
    settings[:key].presence && crypt.decrypt_and_verify(settings[:key])
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  def save(key)
    config = row || InstallationConfig.new(name: CONFIG, locked: true)
    value = (config.value || {}).to_h.deep_stringify_keys
    config.value = value.merge('accounts' => (value['accounts'] || {}).merge(Current.account.id.to_s => { 'key' => crypt.encrypt_and_sign(key), 'last4' => key.last(4) }))
    config.save!
  end

  def forget
    return unless (config = row)

    value = config.value.to_h.deep_stringify_keys
    value = value.except('key', 'last4') if Current.account.id == Account.minimum(:id)
    config.value = value.merge('accounts' => (value['accounts'] || {}).merge(Current.account.id.to_s => {}))
    config.save!
  end

  # the days kept for one account are never shown to another; the first account keeps the names it had
  def shelf
    id = MidyafAccount.id
    id == Account.minimum(:id) ? '' : "a#{id}/"
  end

  def get(path, query = {}, key: self.key)
    response = HTTParty.get(URI.join(URL, path).to_s, query: query, headers: { 'Authorization' => "Bearer #{key}", 'Accept' => 'application/json' }, timeout: 10)
    case response.code
    when 200 then response.parsed_response
    when 401, 403 then raise Failed, 'bad_key'
    when 429 then raise Failed, 'busy'
    else
      Rails.logger.error("[midyaf bevatel] #{path} answered #{response.code}")
      raise Failed, 'unreachable'
    end
  rescue Failed
    raise
  rescue StandardError => e
    Rails.logger.error("[midyaf bevatel] #{path} #{e.class}")
    raise Failed, 'unreachable'
  end

  def today
    Time.current.in_time_zone('Asia/Riyadh').to_date
  end

  # [[id, "YYYY-MM-DD HH:MM:SS", queue, agent number, phone, event, wait, talk], …], newest first
  # sync: true = the "Sync now" button: today and yesterday straight from Bevatel, whatever is kept
  def calls(from, to, sync: false)
    days = (from..to).to_a
    kept = Rails.cache.read_multi(*days.map { |d| cache_key(d) })
    kept = kept.except(cache_key(today), cache_key(today - 1)) if sync
    missing = days.reject { |d| kept.key?(cache_key(d)) }
    if missing.any?
      fresh = fetch(missing.min, missing.max).group_by { |c| c[1][0, 10] }
      (missing.min..missing.max).each do |d|
        kept[cache_key(d)] = fresh[d.iso8601] || []
        Rails.cache.write(cache_key(d), kept[cache_key(d)], expires_in: d < today ? 14.days : 45.seconds)
      end
    end
    days.reverse.flat_map { |d| kept[cache_key(d)] }
  end

  # One of Bevatel's ready reports. Recording links in it work for about an hour, so nothing with a link is kept longer than a few minutes.
  def report(name, from, to, queue: nil, page: 1, sync: false)
    query = { from_date: from.strftime('%d-%m-%Y'), to_date: to.strftime('%d-%m-%Y'), time_zone: ZONE }
    query[:queue] = queue if queue
    query.merge!(page: page, per_page: 25) if PAGED.include?(name)
    id = "midyaf_bevatel/#{shelf}r1/#{name}/#{Digest::SHA256.hexdigest(query.to_json)}"
    Rails.cache.delete(id) if sync
    Rails.cache.fetch(id, expires_in: to < today && PAGED.exclude?(name) ? 7.days : 2.minutes) do
      answer = get(REPORTS.fetch(name), query)
      rows = answer.is_a?(Hash) && answer.key?('data') ? answer['data'] : answer
      { rows: rows.is_a?(Hash) ? [rows] : Array(rows), meta: answer.is_a?(Hash) ? (answer['meta'] || {}).slice('current_page', 'last_page', 'total') : {} }
    end
  end

  def cache_key(day)
    "midyaf_bevatel/#{shelf}1/#{day.iso8601}"
  end

  def fetch(from, to)
    query = { from_date: from.strftime('%d-%m-%Y'), to_date: to.strftime('%d-%m-%Y'), time_zone: ZONE, per_page: PER_PAGE }
    secret = key
    first = get('calls', query.merge(page: 1), key: secret)
    rest = (2..first.dig('meta', 'last_page').to_i).each_slice(4).flat_map do |pages|
      pages.map { |page| Thread.new { Thread.current.report_on_exception = false; get('calls', query.merge(page: page), key: secret) } }.map(&:value)
    end
    [first, *rest].flat_map { |r| r['data'] || [] }.uniq { |c| c['id'] }.then { |all| plan = plan_now; all.map { |c| slim(c, plan) } }.sort_by { |c| c[1] }.reverse
  end

  def plan_now
    (Current.account ? MidyafPhone.settings(Current.account) : MidyafPhone::EMPTY)['numbers']
  end

  def slim(call, plan = nil)
    [call['id'], call['date'].to_s, call['queue_number'], call['agent_number'], phone(call['number'], plan), call['event'],
     seconds(call['wait_time']), seconds(call['talk_time'])]
  end

  # The same guest arrives as 0551234567, 551234567 or 966551234567; country and length: phone settings of the account
  def phone(number, plan = nil)
    plan ||= Current.account ? MidyafPhone.settings(Current.account)['numbers'] : MidyafPhone::EMPTY['numbers']
    digits = number.to_s.gsub(/\D/, '').sub(/\A#{Regexp.escape(plan['abroad'].delete('+'))}/, '')
    return nil if digits.empty?

    local = digits.sub(/\A#{plan['country']}/, '').sub(/\A#{plan['trunk']}/, '')
    local.match?(/\A[1-9]\d{#{plan['size'].to_i - 1}}\z/) ? "#{plan['country']}#{local}" : digits
  end

  def seconds(clock)
    clock.to_s.split(':').reduce(0) { |sum, part| (sum * 60) + part.to_i }
  end
end

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_bevatel', to: 'api/v1/accounts/midyaf_bevatel#show'
    post 'midyaf_bevatel', to: 'api/v1/accounts/midyaf_bevatel#create'
    delete 'midyaf_bevatel', to: 'api/v1/accounts/midyaf_bevatel#destroy'
  end
end
