# frozen_string_literal: true

# Midyaf: private chat with a colleague, and groups of colleagues, see config/initializers/midyaf_colleagues.rb.
class Api::V1::Accounts::MidyafColleaguesController < Api::V1::Accounts::BaseController
  before_action :people_only
  before_action :set_colleague, only: %i[show create]
  before_action :set_group, only: %i[group_update group_close]

  def show
    render json: { id: MidyafColleagues.find_chat(Current.account, Current.user, @colleague)&.display_id }
  end

  def create
    return head :unprocessable_entity if params[:content].blank? && params[:attachments].blank?

    chat = MidyafColleagues.open_chat(Current.account, Current.user, @colleague)
    Messages::MessageBuilder.new(Current.user, chat, params).perform
    render json: { id: chat.display_id }
  end

  def groups
    list = MidyafColleagues.groups(Current.account, Current.user).order(:id).to_a
    last = Message.where(conversation_id: list.map(&:id)).where(message_type: %i[incoming outgoing]).select('DISTINCT ON (conversation_id) conversation_id, created_at, sender_id').reorder('conversation_id, created_at DESC').index_by(&:conversation_id)
    render json: { can: admin?, inbox: MidyafColleagues.inbox(Current.account)&.id, groups: list.map { |chat| row(chat, last[chat.id]) } }
  end

  def group_create
    return head :forbidden unless admin?

    name = title or return head(:unprocessable_entity)
    team = Current.account.teams.find_by(id: params[:team])&.id
    return head :unprocessable_entity if team.nil? && Array(params[:users]).empty?

    chat = MidyafColleagues.create_group(Current.account, Current.user, name, users: params[:users], team: team)
    MidyafLog.act('Group', 'create', name: name)
    render json: row(chat)
  end

  def group_update
    name = title or return head(:unprocessable_entity)

    MidyafColleagues.change_group(@group, name: name, users: params[:users])
    MidyafLog.act('Group', 'update', name: name)
    render json: row(@group)
  end

  def group_close
    MidyafColleagues.close_group(@group)
    MidyafLog.act('Group', 'destroy', name: MidyafColleagues.group(@group)['name'])
    head :ok
  end

  private

  def people_only
    head :forbidden unless Current.user.is_a?(User)
  end

  def admin?
    Current.account_user&.administrator?
  end

  def title
    params[:name].to_s.squish[0, 60].presence
  end

  def row(chat, last = nil)
    g = MidyafColleagues.group(chat)
    { id: chat.display_id, name: g['name'], team: g['team'], owner: g['owner'], members: g['members'], extra: g['extra'], edit: change?(g), last: last&.created_at.to_i, by: last&.sender_id }
  end

  def change?(group)
    admin? || group['owner'] == Current.user.id
  end

  def set_colleague
    @colleague = Current.account.users.find(params[:user_id])
    head :unprocessable_entity if @colleague.id == Current.user.id
  end

  # only a group this person is in
  def set_group
    @group = MidyafColleagues.groups(Current.account, Current.user).find_by!(display_id: params[:id])
    head :forbidden unless change?(MidyafColleagues.group(@group))
  end
end
