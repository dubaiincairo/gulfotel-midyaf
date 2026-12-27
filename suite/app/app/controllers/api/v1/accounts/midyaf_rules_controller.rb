# frozen_string_literal: true

# Midyaf: quality and follow-up, see config/initializers/midyaf_rules.rb.
class Api::V1::Accounts::MidyafRulesController < Api::V1::Accounts::BaseController
  R = MidyafRules
  VIEWS = %w[waiting speed answers ratings campaigns log].freeze
  CHANGES = %w[targets closing share role_save role_delete role_give].freeze

  before_action { response.headers['Cache-Control'] = 'no-store' }
  rescue_from(R::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    view = params[:view].to_s
    return render json: settings if view.blank?
    return head :unprocessable_entity unless VIEWS.include?(view)
    return head :forbidden unless view == 'waiting' || (%w[log campaigns].include?(view) ? admin? : quality?)

    send("see_#{view}")
  end

  def create
    action = params[:do].to_s
    return close if action == 'close'
    return quality? ? note : head(:forbidden) if action == 'note'
    return head :forbidden unless admin?
    return head :unprocessable_entity unless CHANGES.include?(action)

    before = R.data
    send("set_#{action}")
    MidyafLog.act('Rules', 'update', name: action)
    R.allow_alerts(Current.account) if action == 'targets' && !before['targets']['on'] && R.data['targets']['on']
    R.instance_variable_set(:@quick, nil)
    render json: settings
  end

  private

  def admin?
    Current.account_user&.administrator?
  end

  def quality?
    MidyafRoles.can?(Current.account_user, 'quality')
  end

  def mine
    Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account).perform
  end

  def settings
    rules = R.data
    base = { admin: admin?, quality: quality?, rights: MidyafRoles.rights(Current.account_user), closing: rules['closing'], targets: rules['targets'].slice('on') }
    return base unless quality?

    people = Current.account.account_users.includes(:user).map { |a| { id: a.user_id, name: a.user.name, admin: a.administrator? } }
    base.merge!(people: people, teams: Current.account.teams.order(:id).pluck(:id, :name), targets: rules['targets'])
    return base unless admin?

    ids = Current.account.account_users.where(role: :agent).pluck(:user_id) + Current.account.administrators.pluck(:id)
    base.merge(share: rules['share'], roles: rules['roles'], given: rules['given'], loads: R.loads(Current.account, ids))
  end

  # ---- parts of the page
  def see_waiting
    list = R.waiting(Current.account, mine).sort_by { |w| w[:due] || (w[:start] + 10.years) }
    now = Time.current
    full = params[:full].present?
    render json: { now: now.to_i, on: R.quick['targets']['on'], list: list.first(300).map do |w|
      chat = w[:chat]
      row = { chat: chat.display_id, since: w[:start].to_i, due: w[:due]&.to_i, target: w[:target], first: w[:first], mail: w[:group] == 'mail' }
      full ? row.merge(guest: chat.contact&.name, team: chat.team_id, user: chat.assignee_id, inbox: chat.inbox&.name, count: w[:count]) : row
    end }
  end

  def span
    days = params[:days].to_i.clamp(1, 90)
    [(days - 1).days.ago.in_time_zone(R::ZONE).beginning_of_day, Time.current]
  end

  def my_teams
    return nil if admin? || MidyafRoles.can?(Current.account_user, 'all_chats')

    TeamMember.where(user_id: Current.user.id).pluck(:team_id)
  end

  def see_speed
    list = R.speed(Current.account, *span)
    teams = my_teams
    list = list.select { |x| teams.include?(x[:team]) } if teams
    render json: { from: span[0].to_i, list: list.last(5000) }
  end

  def see_answers
    teams = my_teams
    list = MidyafLog.rows('close', from: span[0], limit: 5000)
    list = list.select { |r| teams.include?(r['data']['team']) } if teams
    render json: { fields: R.data['closing']['fields'], list: list.map { |r| { at: r['at'].to_i, user: r['user_id'], chat: r['chat'], given: r['data'] } } }
  end

  def see_ratings
    list = Current.account.csat_survey_responses.where(conversation_id: mine.select(:id), created_at: span[0]..span[1]).includes(:contact, :conversation, :assigned_agent, :review_notes_updated_by).order(id: :desc).limit(300)
    render json: { list: list.map { |r| rating(r) } }
  end

  def rating(row)
    { id: row.id, at: row.created_at.to_i, stars: row.rating, said: row.feedback_message, guest: row.contact&.name, chat: row.conversation&.display_id, team: row.conversation&.team_id, user: row.assigned_agent_id,
      note: row.csat_review_notes, by: row.review_notes_updated_by&.name, noted: row.review_notes_updated_at&.to_i }
  end

  def see_campaigns
    render json: { list: R.campaigns(Current.account) }
  end

  def see_log
    from, to = span
    list = MidyafLog.rows('act', from: from, to: to, user: params[:user].presence&.to_i, what: Array(params[:what]).first(12).presence, before: params[:before].presence&.to_i, limit: 101)
    names = User.where(id: list.filter_map { |r| r['user_id'] }.uniq).pluck(:id, :name).to_h
    render json: { more: list.size > 100, list: list.first(100).map { |r| { id: r['id'], at: r['at'].to_i, who: names[r['user_id']], user: r['user_id'], chat: r['chat'] }.merge(r['data'].symbolize_keys) } }
  end

  # ---- employees: the answers before closing, for one chat or several
  def close
    chats = Current.account.conversations.where(display_id: Array(params[:chats]).first(200).map(&:to_i)).to_a
    raise R::Failed, 'chat' if chats.empty?

    chats.each { |chat| authorize chat, :show? }
    chats.each { |chat| R.answer(Current.user, chat, params[:given].to_unsafe_h) }
    render json: { ok: chats.size }
  end

  def note
    row = Current.account.csat_survey_responses.where(conversation_id: mine.select(:id)).find(params[:id])
    row.update!(csat_review_notes: params[:text].to_s.strip[0, 2000].presence, review_notes_updated_by: Current.user, review_notes_updated_at: Time.current)
    render json: rating(row)
  end

  # ---- administrators
  def flag(value)
    ActiveModel::Type::Boolean.new.cast(value) || false
  end

  def people(ids)
    Current.account.account_users.where(user_id: Array(ids)).pluck(:user_id)
  end

  def set_targets
    was = R.data['targets']
    on = flag(params[:on])
    pair = ->(p) { { 'first' => p&.dig(:first).to_i.clamp(0, 2880), 'next' => p&.dig(:next).to_i.clamp(0, 2880) } }
    from = params[:from].to_i.clamp(0, 23)
    to = params[:to].to_i.clamp(1, 24)
    raise R::Failed, 'hours' if to <= from

    R.save('targets', { 'on' => on, 'chat' => pair.call(params[:chat]), 'mail' => pair.call(params[:mail]), 'from' => from, 'to' => to, 'people' => people(params[:people]), 'since' => on ? (was['on'] ? was['since'] : Time.current.to_i) : nil })
  end

  def set_closing
    fields = Array(params[:fields]).first(5).map do |f|
      options = Array(f[:options]).first(15).map { |o| [o[0].to_s.strip[0, 60], (o[1].presence || o[0]).to_s.strip[0, 60]] }.reject { |o| o[0].blank? }
      raise R::Failed, 'title' if f[:ar].to_s.strip.blank?

      { 'key' => f[:key].to_s[/\A[a-z0-9_]{1,20}\z/] || SecureRandom.alphanumeric(8).downcase, 'ar' => f[:ar].to_s.strip[0, 80], 'en' => (f[:en].presence || f[:ar]).to_s.strip[0, 80], 'must' => flag(f[:must]), 'options' => options.uniq(&:first) }
    end
    raise R::Failed, 'title' if flag(params[:on]) && fields.empty?

    R.save('closing', { 'on' => flag(params[:on]), 'fields' => fields })
  end

  def set_share
    own = (params[:people]&.to_unsafe_h || {}).select { |id, n| people([id]).any? && n.present? }.transform_values { |n| n.to_i.clamp(0, 500) }
    R.save('share', { 'on' => flag(params[:on]), 'max' => params[:max].to_i.clamp(1, 500), 'days' => params[:days].to_i.clamp(1, 30), 'people' => own })
  end

  def set_role_save
    name = params[:name].to_s.strip[0, 40]
    raise R::Failed, 'title' if name.blank?

    roles = R.data['roles']
    id = roles.key?(params[:id].to_s) ? params[:id].to_s : SecureRandom.alphanumeric(6).downcase
    raise R::Failed, 'many' if roles.size >= 20 && !roles.key?(id)

    R.save('roles', roles.merge(id => { 'name' => name, 'can' => Array(params[:can]).map(&:to_s) & MidyafRoles::RIGHTS }))
  end

  def set_role_delete
    R.save('roles', R.data['roles'].except(params[:id].to_s))
    R.save('given', R.data['given'].reject { |_, role| role == params[:id].to_s })
  end

  def set_role_give
    id = people([params[:user]]).first or raise R::Failed, 'person'
    given = R.data['given'].except(id.to_s)
    given[id.to_s] = params[:role].to_s if R.data['roles'].key?(params[:role].to_s)
    R.save('given', given)
  end
end
