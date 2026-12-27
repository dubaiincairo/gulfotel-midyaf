# frozen_string_literal: true

# Midyaf: the record of who changed, deleted or signed in (owner, 24 Dec 2026). Own table midyaf_log, made at the first start; nothing
# of Chatwoot's tables is changed. kind 'act' = the record shown to administrators, 'close' = answers before closing, 'campaign' = one message
# of a campaign. Only fields listed in WATCH are written with their values: never passwords, keys or channel settings.
module MidyafLog
  # model => [events, fields shown with old and new value, field for the name]
  WATCH = {
    'User' => [%i[create destroy update], %w[name email], 'name'], 'AccountUser' => [%i[create destroy update], %w[role], nil],
    'Team' => [%i[create destroy update], %w[name description allow_auto_assign], 'name'], 'TeamMember' => [%i[create destroy], [], nil],
    'Inbox' => [%i[create destroy update], %w[name greeting_enabled greeting_message enable_auto_assignment csat_survey_enabled working_hours_enabled out_of_office_message], 'name'],
    'InboxMember' => [%i[create destroy], [], nil], 'Label' => [%i[create destroy update], %w[title description show_on_sidebar], 'title'],
    'CannedResponse' => [%i[create destroy update], %w[short_code content], 'short_code'], 'AutomationRule' => [%i[create destroy update], %w[name active], 'name'],
    'Macro' => [%i[create destroy update], %w[name visibility], 'name'], 'Campaign' => [%i[create destroy update], %w[title message scheduled_at], 'title'],
    'Webhook' => [%i[create destroy update], [], nil], 'AgentBot' => [%i[create destroy update], %w[name], 'name'], 'CustomAttributeDefinition' => [%i[create destroy update], %w[attribute_display_name], 'attribute_display_name'],
    'Contact' => [%i[destroy], [], 'name'], 'Conversation' => [%i[destroy], [], nil], 'Account' => [%i[update], %w[name locale auto_resolve_duration], 'name'],
    'InstallationConfig' => [%i[create destroy update], [], 'name'], 'Integrations::Hook' => [%i[create destroy update], [], 'app_id']
  }.freeze
  QUIET = %w[MIDYAF_MEETINGS MIDYAF_HUDHUD_COUNT INSTALLATION_IDENTIFIER].freeze # rows that are written by the system all the time

  module_function

  def db
    ActiveRecord::Base.connection
  end

  def ready!
    return if @ready

    db.execute(<<~SQL.squish)
      CREATE TABLE IF NOT EXISTS midyaf_log (id bigserial PRIMARY KEY, at timestamptz NOT NULL DEFAULT now(), kind varchar(20) NOT NULL, user_id bigint, ref varchar(255), chat integer, data jsonb NOT NULL DEFAULT '{}');
      CREATE INDEX IF NOT EXISTS midyaf_log_kind_at ON midyaf_log (kind, at DESC); CREATE INDEX IF NOT EXISTS midyaf_log_ref ON midyaf_log (ref)
    SQL
    @ready = true
  end

  def run(sql, *values)
    ready!
    db.select_all(ActiveRecord::Base.sanitize_sql([sql, *values])).to_a.map { |r| r.merge('data' => r['data'].is_a?(String) ? JSON.parse(r['data']) : r['data']) }
  end

  def add(kind, user: nil, ref: nil, chat: nil, data: {})
    run('INSERT INTO midyaf_log (kind, user_id, ref, chat, data) VALUES (?, ?, ?, ?, ?) RETURNING id, data', kind, user&.id, ref&.to_s&.first(255), chat&.display_id, data.to_json).first['id']
  end

  def find(kind, ref)
    ref.present? ? run('SELECT * FROM midyaf_log WHERE kind = ? AND ref = ? ORDER BY id DESC LIMIT 1', kind, ref.to_s).first : nil
  end

  def change(id, data)
    run('UPDATE midyaf_log SET data = ? WHERE id = ? RETURNING id, data', data.to_json, id)
  end

  def rows(kind, from: nil, to: nil, user: nil, what: nil, limit: 200, before: nil)
    where = ['kind = ?']
    values = [kind]
    { 'at >= ?' => from, 'at < ?' => to, 'user_id = ?' => user, 'id < ?' => before }.each { |sql, value| where << sql and values << value if value }
    where << "data->>'what' IN (?)" and values << what if what.present?
    run("SELECT * FROM midyaf_log WHERE #{where.join(' AND ')} ORDER BY id DESC LIMIT #{limit.to_i}", *values)
  end

  # who did it: the signed-in person, else the system (jobs, bots)
  def act(what, does, name: nil, chat: nil, more: {}, user: nil)
    who = user || (Current.user if Current.user.is_a?(User)) || (Current.executed_by if Current.executed_by.is_a?(User))
    add('act', user: who, chat: chat, data: { what: what, does: does, name: name.to_s[0, 160].presence, ip: Thread.current[:sb_ip] }.merge(more).compact)
  rescue StandardError => e
    Rails.logger.error("[log] #{e.class}: #{e.message.to_s[0, 200]}")
  end

  def short(value)
    value.is_a?(String) ? value[0, 300] : value
  end

  def saw(record, does)
    what = record.class.base_class.name
    what = record.class.name unless WATCH.key?(what)
    _, fields, title = WATCH[what]
    return if what == 'InstallationConfig' && QUIET.include?(record.name)

    diff = does == 'update' ? record.previous_changes.slice(*fields).transform_values { |v| v.map { |x| short(x) } } : {}
    return if does == 'update' && diff.empty? && !%w[InstallationConfig Webhook Integrations::Hook].include?(what)
    return if does == 'update' && diff.empty? && (record.previous_changes.keys - %w[updated_at]).empty?

    more = diff.present? ? { diff: diff } : {}
    name = title ? record[title] : nil
    case what
    when 'AccountUser' then name = record.user&.name
    when 'TeamMember' then name = record.user&.name; more[:in] = record.team&.name
    when 'InboxMember' then name = record.user&.name; more[:in] = record.inbox&.name
    when 'Conversation' then more[:guest] = record.contact&.name
    end
    act(what, does, name: name, chat: what == 'Conversation' ? record : nil, more: more)
  rescue StandardError => e
    Rails.logger.error("[log] #{e.class}: #{e.message.to_s[0, 200]}")
  end

  module Ip
    extend ActiveSupport::Concern
    included do
      before_action { Thread.current[:sb_ip] = request.remote_ip }
      after_action { Thread.current[:sb_ip] = nil }
    end
  end

  # a deleted message keeps its place in the chat, only its text goes: what it said is kept here for administrators
  module Messages
    def destroy
      return render json: { error: 'not_allowed' }, status: :forbidden if MidyafRoles.barred?(Current.account_user, 'keep_messages')

      was = message
      said = was.content.to_s[0, 300]
      files = was.attachments.size
      super.tap { MidyafLog.act('Message', 'destroy', chat: was.conversation, more: { said: said.presence, files: files.positive? ? files : nil }.compact) if response.successful? }
    end
  end

  module SignIn
    def create
      Thread.current[:sb_ip] = request.remote_ip
      super.tap { MidyafLog.act('User', response.successful? ? 'signin' : 'refused', user: (@resource if response.successful?), name: response.successful? ? nil : params[:email].to_s[0, 80]) if params[:email].present? || @resource }
    end

    def destroy
      who = current_user
      super.tap { MidyafLog.act('User', 'signout', user: who) if who }
    end
  end

  module Export
    def export
      super.tap { MidyafLog.act('Contact', 'export') if response.successful? }
    end
  end
end

Rails.application.config.to_prepare do
  MidyafLog::WATCH.each do |name, (events, _)|
    klass = name.safe_constantize or next
    next if klass.instance_variable_get(:@midyaf_watched)

    klass.instance_variable_set(:@midyaf_watched, true)
    events.each { |event| klass.after_commit(-> { MidyafLog.saw(self, event.to_s) }, on: event) }
  end
  Api::BaseController.include(MidyafLog::Ip) unless Api::BaseController < MidyafLog::Ip
  { Api::V1::Accounts::Conversations::MessagesController => MidyafLog::Messages, DeviseOverrides::SessionsController => MidyafLog::SignIn,
    Api::V1::Accounts::ContactsController => MidyafLog::Export }.each { |klass, patch| klass.prepend(patch) unless klass < patch }
end
