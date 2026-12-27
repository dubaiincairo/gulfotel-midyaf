# frozen_string_literal: true

# Midyaf: quality and follow-up (owner, 24 Dec 2026: "the other paid features, kindly proceed to create them one by one"). Our own code.
#   targets  how long a guest may wait for a person's answer, with alerts          closing  questions an employee answers before closing a chat
#   share    new chats go to the person with the fewest, up to a maximum           notes    a manager's note on a guest rating
#   campaigns  sent, delivered, read, failed, answered                             roles    midyaf_roles.rb     record    midyaf_log.rb
# Page: brand-assets/midyaf/sb-rules.js.  Everything is off until an administrator switches it on there.
#   GET  /api/v1/accounts/:account_id/midyaf_rules            rules, people, branches (administrators); the closing questions (everybody)
#        ?view=waiting|speed|answers|ratings|campaigns|log       one part of the page; "waiting" also feeds the clocks in the chat list
#   POST … do=targets|closing|share|role_save|role_delete|role_give|note (administrators), do=close (employees)
#
# "Waiting" is counted by us, not with Chatwoot's waiting_since: the menu bot's answers clear that one although no person has answered.
# It starts with the first guest message after the last answer of a person, or when the bot handed the chat over, whichever is later.
module MidyafRules
  CONFIG = 'MIDYAF_RULES'
  ZONE = 'Asia/Riyadh'
  TICKETS = 'Internal Tickets'
  RECENT = 14 # days without a sign of life after which a chat no longer counts as waiting
  THANKS = %w[شكرا جزيلا لك لكم مشكور مشكورين يعطيك يعطيكم العافيه الله يعافيك تسلم تسلمون تمام اوكي اوك حسنا طيب جزاك خيرا كثيرا ok okay okey k thanks thank you u thx a lot so much very great noted].freeze
  DEFAULTS = {
    'targets' => { 'on' => false, 'chat' => { 'first' => 10, 'next' => 15 }, 'mail' => { 'first' => 0, 'next' => 0 }, 'from' => 0, 'to' => 24, 'people' => [], 'since' => nil },
    'closing' => { 'on' => false, 'fields' => [
      { 'key' => 'result', 'ar' => 'كيف انتهت المحادثة؟', 'en' => 'How did the chat end?', 'must' => true,
        'options' => [['تم الحجز', 'Booked'], ['استفسار فقط', 'Question only'], ['السعر غير مناسب', 'Price too high'], ['لا توجد غرف', 'No rooms free'], ['شكوى تم حلها', 'Complaint solved'], ['لم يرد الضيف', 'Guest did not answer'], ['أخرى', 'Other']] },
      { 'key' => 'booking', 'ar' => 'رقم الحجز، إن وجد', 'en' => 'Booking number, if any', 'must' => false, 'options' => [] }
    ] },
    'share' => { 'on' => false, 'max' => 15, 'days' => 3, 'people' => {} },
    'roles' => {}, 'given' => {}
  }.freeze

  class Failed < StandardError; end

  module_function

  # ---- settings
  # Every hotel has its own; without a name the hotel at work (midyaf_account.rb)
  def data(account = nil)
    value = (MidyafAccount.row(CONFIG, account)&.value || {}).to_h.deep_stringify_keys
    DEFAULTS.to_h { |k, v| [k, v.is_a?(Hash) && !%w[roles given].include?(k) ? v.merge(value[k] || {}) : (value[k] || v)] }
  end

  def save(part, value)
    row = MidyafAccount.row!(CONFIG)
    row.with_lock { MidyafAccount.put(row, data.merge(part => value)) }
    GlobalConfig.clear_cache
    data
  end

  # the settings are read on every new chat and every closing: a few seconds of memory are enough
  def quick(account = nil)
    id = MidyafAccount.id(account)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    kept = (@quick ||= {})[id]
    return kept[1] if kept && now - kept[0] < 5

    data(id).tap { |found| (@quick ||= {})[id] = [now, found] }
  end

  def guest_inboxes(account)
    account.inboxes.where.not(name: [TICKETS, MidyafColleagues::INBOX_NAME])
  end

  def kind(inbox)
    %w[Channel::Email Channel::Api].include?(inbox.channel_type) ? 'mail' : 'chat'
  end

  # ---- who is waiting
  PERSON = "m.message_type = 1 AND NOT m.private AND (m.sender_type = 'User' OR COALESCE(m.content_attributes::text, '') LIKE '%external_echo%') AND COALESCE(m.content_attributes::text, '') NOT LIKE '%automation_rule_id%'"
  WAITING = <<~SQL.squish
    SELECT c.id, h.last AS answered, o.opened FROM conversations c
    LEFT JOIN LATERAL (SELECT max(m.created_at) AS last FROM messages m WHERE m.conversation_id = c.id AND #{PERSON}) h ON true
    LEFT JOIN LATERAL (SELECT max(e.created_at) AS opened FROM reporting_events e WHERE e.conversation_id = c.id AND e.name IN ('conversation_opened', 'conversation_bot_handoff')) o ON true
    WHERE c.id IN (:ids)
  SQL

  # "شكراً", "ok thank you", 👍: a guest who says only that does not wait for an answer
  def thanks?(text)
    text = text.to_s
    words = text.gsub(/[\u064B-\u0652]/, '').tr('أإآة', 'اااه').downcase.gsub(/[^\p{L} ]/, ' ').split
    return text.present? && text.length <= 8 && !text.match?(/[\d?؟]/) if words.empty?

    words.size <= 6 && !text.match?(/[\d?؟]/) && (words - THANKS).empty?
  end

  def waiting(account, chats = nil)
    rules = quick(account)['targets']
    boxes = guest_inboxes(account).index_by(&:id)
    chats = (chats || account.conversations).where(inbox_id: boxes.keys, status: :open).where('conversations.last_activity_at > ?', RECENT.days.ago).to_a
    return [] if chats.empty?

    times = Conversation.connection.select_all(Conversation.sanitize_sql([WAITING, { ids: chats.map(&:id) }])).index_by { |r| r['id'] }
    came = Message.where(conversation_id: chats.map(&:id), message_type: :incoming).where('created_at > ?', (RECENT + 1).days.ago).order(:created_at)
                  .pluck(:conversation_id, :created_at, :content, Arel.sql('EXISTS (SELECT 1 FROM attachments a WHERE a.message_id = messages.id)')).group_by(&:first)
    chats.filter_map do |chat|
      answered = times.dig(chat.id, 'answered')
      opened = times.dig(chat.id, 'opened')
      left = (came[chat.id] || []).select { |m| answered.nil? || m[1] > answered }
      next if left.empty? || (answered && left.all? { |m| !m[3] && thanks?(m[2]) })

      # the bot spoke with the guest first: a person is needed from the moment it handed over
      start = [left.first[1], (opened if opened && (answered.nil? || opened > answered))].compact.max
      first = answered.nil? || (opened && opened > answered)
      group = kind(boxes[chat.inbox_id])
      target = rules[group][first ? 'first' : 'next'].to_i
      due = rules['on'] && target.positive? ? add(start, target, rules) : nil
      { chat: chat, start: start, due: due, target: target, first: first, count: left.size, group: group }
    end
  end

  # start + minutes, counting only the hours in which guests are answered
  def add(start, minutes, rules)
    from = rules['from'].to_i
    to = rules['to'].to_i
    return start + minutes.minutes if from.zero? && to == 24

    at = start.in_time_zone(ZONE)
    left = minutes * 60
    60.times do
      day = at.beginning_of_day
      opens = day + from.hours
      closes = day + to.hours
      at = opens if at < opens
      if at < closes
        return at + left if at + left <= closes

        left -= closes - at
      end
      at = day + 1.day
    end
    at
  end

  def minutes_between(start, stop, rules)
    from = rules['from'].to_i
    to = rules['to'].to_i
    return (stop - start) / 60.0 if from.zero? && to == 24

    day = start.in_time_zone(ZONE).beginning_of_day
    sum = 0
    while day < stop
      sum += [[stop, day + to.hours].min - [start, day + from.hours].max, 0].max
      day += 1.day
    end
    sum / 60.0
  end

  # every minute: tell the person (or the branch) when a guest waits too long, and the chosen people when it is twice too long
  def alert(account)
    rules = quick(account)['targets']
    return 0 unless rules['on']

    since = Time.zone.at(rules['since'].to_i)
    told = 0
    now = Time.current
    waiting(account).each do |w|
      next if w[:due].nil? || w[:due] > now || w[:due] < since

      chat = w[:chat]
      told += tell(chat, w, 'late', [chat.assignee_id].compact.presence || branch(chat))
      told += tell(chat, w, 'very', rules['people']) if minutes_between(w[:start], now, rules) >= w[:target] * 2
    end
    told
  end

  def branch(chat)
    return [] unless chat.team_id

    TeamMember.where(team_id: chat.team_id).pluck(:user_id) & InboxMember.where(inbox_id: chat.inbox_id).pluck(:user_id)
  end

  def tell(chat, wait, stage, ids)
    return 0 if ids.blank?
    return 0 unless Redis::Alfred.set("sb_late:#{chat.id}:#{wait[:start].to_i}:#{stage}", 1, nx: true, ex: 14.days.to_i)

    User.where(id: ids).count do |user|
      NotificationBuilder.new(notification_type: wait[:first] ? 'sla_missed_first_response' : 'sla_missed_next_response', user: user, account: chat.account, primary_actor: chat).perform
    end
  rescue StandardError => e
    Rails.logger.error("[rules] #{e.class}: #{e.message.to_s[0, 200]}")
    0
  end

  # the alerts reach the phone and the browser only when the person's settings say so; switching the targets on says yes for everybody
  def allow_alerts(account)
    NotificationSetting.where(account_id: account.id).find_each do |s|
      s.push_sla_missed_first_response = true
      s.push_sla_missed_next_response = true
      s.save!
    end
  end

  # how fast people answered in a period: every answer of a person with the wait before it, counted from the messages themselves
  def speed(account, from, to)
    rules = quick(account)['targets']
    boxes = guest_inboxes(account).index_by(&:id)
    # two more days before the period, so that a wait that began earlier is not cut off
    rows = Message.where(account_id: account.id, inbox_id: boxes.keys, private: false).where(message_type: %i[incoming outgoing]).where(created_at: (from - 2.days)..to)
                  .order(:conversation_id, :created_at, :id).pluck(:conversation_id, :created_at, :message_type, :sender_type, :sender_id, :inbox_id, Arel.sql('left(messages.content, 80)'), Arel.sql("messages.content_attributes::text LIKE '%automation_rule_id%'"))
    chats = Conversation.where(id: rows.map(&:first).uniq).pluck(:id, :display_id, :team_id).index_by(&:first)
    opened = ReportingEvent.where(account_id: account.id, name: %w[conversation_opened conversation_bot_handoff], created_at: (from - 2.days)..to).pluck(:conversation_id, :created_at).group_by(&:first)
    rows.group_by(&:first).flat_map do |id, list|
      start = nil
      seen = false
      list.filter_map do |_, at, type, sender, person, inbox, text, auto|
        if type == 'incoming'
          start ||= at unless seen && thanks?(text)
          next
        end
        next if sender != 'User' || auto

        hand = opened[id]&.map(&:last)&.select { |t| t <= at && start && t > start }&.max
        wait = start && [at - (hand || start), 0].max
        first = !seen
        begun = hand || start
        start = nil
        seen = true
        next if wait.nil? || at < from

        target = rules[kind(boxes[inbox])][first ? 'first' : 'next'].to_i
        minutes = minutes_between(begun, at, rules)
        { chat: chats.dig(id, 1), team: chats.dig(id, 2), user: person, at: at.to_i, minutes: minutes.round(1), first: first, group: kind(boxes[inbox]), ok: target.zero? ? nil : minutes <= target }
      end
    end
  end

  # ---- fair sharing: the online person with the fewest live chats, never above the maximum
  def loads(account, ids)
    rule = quick(account)['share']
    count = Conversation.where(account_id: account.id, status: :open, assignee_id: ids, inbox_id: guest_inboxes(account).select(:id))
                        .where('last_activity_at > ?', rule['days'].to_i.days.ago).group(:assignee_id).count
    ids.index_with { |id| count[id].to_i }
  end

  def limit(account, id)
    rule = quick(account)['share']
    (rule['people'][id.to_s].presence || rule['max']).to_i
  end

  module Fair
    def available_agent(allowed_agent_ids: [])
      return super unless MidyafRules.quick(inbox.account)['share']['on'] && MidyafRules.guest_inboxes(inbox.account).exists?(id: inbox.id)

      loads = MidyafRules.loads(inbox.account, allowed_agent_ids.map(&:to_i))
      free = loads.select { |id, n| n < MidyafRules.limit(inbox.account, id) }
      least = free.values.min
      super(allowed_agent_ids: free.select { |_, n| n == least }.keys.map(&:to_s)) # among equals, Chatwoot's own turn-taking
    end
  end

  # chats nobody could take when they came in: again every minute, oldest first
  def hand_out(account)
    return 0 unless quick(account)['share']['on']

    chats = account.conversations.where(status: :open, assignee_id: nil, assignee_agent_bot_id: nil).where.not(team_id: nil)
                   .where(inbox_id: guest_inboxes(account).where(enable_auto_assignment: true).select(:id)).where('last_activity_at > ?', 1.day.ago).order(:last_activity_at).limit(30)
    chats.count do |chat|
      ids = chat.team.allow_auto_assign ? branch(chat) : []
      next false if ids.empty?

      AutoAssignment::AgentAssignmentService.new(conversation: chat, allowed_agent_ids: ids).perform
      chat.reload.assignee_id.present?
    end
  end

  # ---- questions before closing
  def pass(user, chat)
    "sb_close:#{user.id}:#{chat.id}"
  end

  def asks?(user, chat)
    rule = quick(chat.account)['closing']
    return false unless rule['on'] && rule['fields'].present? && user.is_a?(User) && !chat.resolved? && guest_inboxes(chat.account).exists?(id: chat.inbox_id)

    !Redis::Alfred.get(pass(user, chat))
  end

  def answer(user, chat, given)
    given = given.to_h.stringify_keys
    values = quick(chat.account)['closing']['fields'].to_h do |f|
      said = given[f['key']].to_s.strip[0, 200]
      raise Failed, 'missing' if f['must'] && said.blank?
      raise Failed, 'option' if said.present? && f['options'].present? && f['options'].none? { |o| o[0] == said }

      ["close_#{f['key']}", said]
    end
    chat.update!(custom_attributes: (chat.custom_attributes || {}).merge(values))
    MidyafLog.add('close', user: user, chat: chat, data: values.merge('team' => chat.team_id))
    Redis::Alfred.set(pass(user, chat), 1, ex: 120)
  end

  module Close
    def toggle_status
      closing = params[:status].present? ? params[:status] == 'resolved' : @conversation.open?
      return render json: { error: 'close_fields', message: 'close_fields' }, status: :unprocessable_entity if closing && request.headers['api_access_token'].blank? && MidyafRules.asks?(Current.user, @conversation)

      super
    end
  end

  module CloseMany
    def create
      if params[:type].to_s.casecmp?('conversation') && params.dig(:fields, :status) == 'resolved' && request.headers['api_access_token'].blank?
        chats = Current.account.conversations.where(display_id: Array(params[:ids]).first(200))
        return render json: { error: 'close_fields', message: 'close_fields' }, status: :unprocessable_entity if chats.any? { |chat| MidyafRules.asks?(Current.user, chat) }
      end
      super
    end
  end

  # ---- campaigns: Chatwoot sends the messages and forgets them. Here every message of a campaign is kept with what became of it.
  module Campaign
    def process_contact(contact)
      Thread.current[:sb_campaign] = [campaign.id, contact.id, campaign.account_id]
      super
    ensure
      Thread.current[:sb_campaign] = nil
    end
  end

  module Send
    def send_template(phone_number, *rest)
      id = super
      now = Thread.current[:sb_campaign]
      MidyafLog.add('campaign', account: now[2], ref: id.presence, data: { campaign: now[0], contact: now[1], state: id.present? ? 'sent' : 'failed' }) if now
      id
    end
  end

  module Status
    ORDER = %w[sent delivered read].freeze

    def process_statuses
      status = @processed_params[:statuses].first
      MidyafRules.seen(status, inbox.account_id)
      super
    end
  end

  def seen(status, account)
    row = MidyafLog.find('campaign', status[:id], account) or return
    was = Status::ORDER.index(row['data']['state']) || -1
    now = status[:status].to_s
    return unless now == 'failed' || (Status::ORDER.index(now) || -1) > was

    MidyafLog.change(row['id'], row['data'].merge('state' => now, now => Time.current.to_i, 'why' => (status[:errors]&.first || {})[:title].to_s[0, 120].presence).compact)
  rescue StandardError => e
    Rails.logger.error("[rules] #{e.class}: #{e.message.to_s[0, 200]}")
  end

  def campaigns(account)
    sent = MidyafLog.rows('campaign', account: account.id, limit: 20_000).group_by { |r| r['data']['campaign'] }
    account.campaigns.where(campaign_type: :one_off).order(id: :desc).limit(50).map do |c|
      rows = sent[c.id] || []
      people = rows.map { |r| r['data']['contact'] }
      start = rows.map { |r| r['at'] }.min
      back = start && people.any? ? Message.where(account_id: account.id, inbox_id: c.inbox_id, message_type: :incoming, sender_type: 'Contact', sender_id: people, created_at: start..(start + 7.days)).distinct.count(:sender_id) : 0
      state = ->(*x) { rows.count { |r| x.include?(r['data']['state']) } }
      { id: c.display_id, title: c.title, at: (c.started_at || c.scheduled_at)&.to_i, status: c.campaign_status, text: c.message.to_s[0, 300], inbox: c.inbox&.name, sent: rows.size,
        delivered: state.call('delivered', 'read'), read: state.call('read'), failed: state.call('failed'), answered: back, why: rows.filter_map { |r| r['data']['why'] }.tally.max_by(&:last)&.first }
    end
  end

  # ---- the minute job
  def tick
    return unless Redis::Alfred.set('sb_rules_tick', 1, nx: true, ex: 50)

    # every hotel in turn; trouble in one never keeps the next one waiting
    Account.active.find_each.to_h do |account|
      done = MidyafAccount.with(account) { { alerts: alert(account), given: hand_out(account) } }
      [account.id, done]
    rescue StandardError => e
      Rails.logger.error("[rules] hotel #{account.id}: #{e.class}: #{e.message.to_s[0, 200]}")
      [account.id, nil]
    end
  end
end

class MidyafRulesJob < ActiveJob::Base
  queue_as :default
  discard_on(StandardError) { |_, e| Rails.logger.error("[rules] #{e.class}: #{e.message.to_s[0, 300]}") }

  def perform
    MidyafRules.tick
  end
end

Rails.application.config.to_prepare do
  { AutoAssignment::InboxRoundRobinService => MidyafRules::Fair, Api::V1::Accounts::ConversationsController => MidyafRules::Close,
    Api::V1::Accounts::BulkActionsController => MidyafRules::CloseMany, Whatsapp::OneoffCampaignService => MidyafRules::Campaign,
    Whatsapp::Providers::WhatsappCloudService => MidyafRules::Send, Whatsapp::IncomingMessageBaseService => MidyafRules::Status }.each { |klass, patch| klass.prepend(patch) unless klass < patch }
  Sidekiq::Cron::Job.create(name: 'midyaf_rules', cron: '* * * * *', class: 'MidyafRulesJob', queue: 'default', active_job: true) if Sidekiq.server?
end

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_rules', to: 'api/v1/accounts/midyaf_rules#show'
    post 'midyaf_rules', to: 'api/v1/accounts/midyaf_rules#create'
  end
end
