# frozen_string_literal: true

# Midyaf colleague messages (owner, 22 Dec 2026: "create a message to any colleague in the company").
# One private chat per pair of colleagues, kept in the "Colleague messages" inbox (API channel, no outside connection).
# Only the two people see it, administrators included: see MidyafTeamVisibility (lists, opening, search, live updates).
#   GET  /api/v1/accounts/:account_id/midyaf_colleagues/:user_id  -> { id: <chat number or null> }
#   POST /api/v1/accounts/:account_id/midyaf_colleagues  user_id, content, attachments[]  -> { id: <chat number> }
#
# Groups (owner, 25 Dec 2026: "high management group, as a WhatsApp group, and tailored groups, for example for each branch"): one chat in the same
# inbox with several members, kept in additional_attributes.sb_group { name, team, owner, members }. Only members read it. A group with a team follows
# that team: who joins the team joins the group, who leaves it leaves the group; its owner stays. Administrators create groups; the owner of a group and
# the administrators in it change it.
#   GET    /api/v1/accounts/:account_id/midyaf_groups      -> { can, groups: [{ id, name, team, owner, members, edit, last, by }] }
#   POST   /api/v1/accounts/:account_id/midyaf_groups      name, team, users[]
#   PATCH  /api/v1/accounts/:account_id/midyaf_groups/:id  name, users[]
#   DELETE /api/v1/accounts/:account_id/midyaf_groups/:id  closes it: nobody sees it in the menu any more, the messages stay with its owner
# Controller: midyaf_colleagues_controller.rb. Screen: vueapp.html.erb ("message to a colleague").
module MidyafColleagues
  INBOX_NAME = 'Colleague messages'

  module_function

  def inbox(account)
    account.inboxes.find_by(name: INBOX_NAME)
  end

  def private_chat?(conversation)
    conversation.is_a?(Conversation) && conversation.inbox&.name == INBOX_NAME
  end

  def key(one, two)
    "dm-#{[one.id, two.id].sort.join('-')}"
  end

  def find_chat(account, one, two)
    ContactInbox.find_by(inbox_id: inbox(account)&.id, source_id: key(one, two))&.conversations&.order(:id)&.last
  end

  def open_chat(account, sender, other)
    find_chat(account, sender, other) || create_chat(account, sender, other)
  rescue ActiveRecord::RecordNotUnique
    find_chat(account, sender, other)
  end

  def create_chat(account, sender, other)
    box = inbox(account)
    ActiveRecord::Base.transaction do
      [sender, other].each { |user| InboxMember.find_or_create_by!(inbox_id: box.id, user_id: user.id) }
      # no phone, e-mail or identifier, so it never shows in the contacts list; the screen puts the colleague's name on it
      contact = account.contacts.create!(name: 'Colleague chat')
      link = ContactInbox.create!(contact: contact, inbox: box, source_id: key(sender, other))
      chat = Conversation.create!(account: account, inbox: box, contact: contact, contact_inbox: link, assignee: other,
                                  additional_attributes: { sb_dm: [sender.id, other.id] })
      [sender, other].each { |user| chat.conversation_participants.find_or_create_by!(user_id: user.id) }
      chat
    end
  end

  # ---- groups
  def group(chat)
    chat.additional_attributes.to_h['sb_group'] if private_chat?(chat)
  end

  def groups(account, user = nil)
    box = inbox(account)
    return Conversation.none unless box

    list = account.conversations.where(inbox_id: box.id).where("conversations.additional_attributes -> 'sb_group' IS NOT NULL")
    list = list.where("COALESCE(conversations.additional_attributes -> 'sb_group' ->> 'closed', '') = ''")
    user ? list.where(id: ConversationParticipant.where(account_id: account.id, user_id: user.id).select(:conversation_id)) : list
  end

  # people of this account only; the owner always belongs to the group
  def members_of(account, owner, users, team)
    ids = Array(users).map(&:to_i) + [owner]
    ids += TeamMember.where(team_id: team).pluck(:user_id) if team
    account.account_users.where(user_id: ids.uniq).order(:user_id).pluck(:user_id)
  end

  def create_group(account, owner, name, users: [], team: nil)
    box = inbox(account)
    ids = members_of(account, owner.id, users, team)
    ActiveRecord::Base.transaction do
      contact = account.contacts.create!(name: name)
      link = ContactInbox.create!(contact: contact, inbox: box, source_id: "group-#{SecureRandom.hex(8)}")
      ids.each { |id| InboxMember.find_or_create_by!(inbox_id: box.id, user_id: id) }
      chat = Conversation.create!(account: account, inbox: box, contact: contact, contact_inbox: link, assignee: owner,
                                  additional_attributes: { sb_group: { name: name, team: team, owner: owner.id, extra: Array(users).map(&:to_i) & ids, members: ids } })
      ids.each { |id| chat.conversation_participants.find_or_create_by!(user_id: id) }
      chat.update_columns(waiting_since: nil, first_reply_created_at: chat.created_at) # nobody waits for an answer in a new group: without this it counts as "waiting for your reply"
      chat
    end
  end

  # name and people; a group with a team keeps the people of the team whatever the list says
  def change_group(chat, name: nil, users: nil)
    now = group(chat)
    extra = users ? Array(users).map(&:to_i) : Array(now['extra'])
    ids = members_of(chat.account, now['owner'], extra, now['team'])
    ActiveRecord::Base.transaction do
      (ids - Array(now['members'])).each { |id| InboxMember.find_or_create_by!(inbox_id: chat.inbox_id, user_id: id) }
      chat.contact.update!(name: name) if name && name != chat.contact.name
      chat.update!(additional_attributes: chat.additional_attributes.merge('sb_group' => now.merge('name' => name || now['name'], 'extra' => extra & ids, 'members' => ids)))
      chat.conversation_participants.where.not(user_id: ids).destroy_all
      (ids - chat.conversation_participants.pluck(:user_id)).each { |id| chat.conversation_participants.create!(user_id: id) }
    end
    chat
  end

  def close_group(chat)
    now = group(chat)
    chat.update!(status: :resolved, additional_attributes: chat.additional_attributes.merge('sb_group' => now.merge('closed' => Time.current.to_i, 'members' => [now['owner']])))
    chat.conversation_participants.where.not(user_id: now['owner']).destroy_all
  end

  def follow_team(team_id)
    team = Team.find_by(id: team_id)
    return unless team

    groups(team.account).select { |chat| group(chat)['team'] == team.id }.each { |chat| change_group(chat) }
  rescue StandardError => e
    Rails.logger.error("[midyaf groups] team #{team_id}: #{e.class}")
  end

  module FollowTeam
    def self.prepended(base)
      base.after_commit(on: %i[create destroy]) { MidyafColleagues.follow_team(team_id) }
    end
  end

  # a new message brings a closed or archived colleague chat back (Chatwoot does this only for messages from guests)
  module Reopen
    def self.prepended(base)
      base.after_create_commit :midyaf_reopen_colleague_chat
    end

    private

    def midyaf_reopen_colleague_chat
      return if activity? || conversation.open? || !MidyafColleagues.private_chat?(conversation)

      conversation.open!
    end
  end
end

Rails.application.config.to_prepare do
  Message.prepend(MidyafColleagues::Reopen) unless Message < MidyafColleagues::Reopen
  TeamMember.prepend(MidyafColleagues::FollowTeam) unless TeamMember < MidyafColleagues::FollowTeam
end

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_colleagues/:user_id', to: 'api/v1/accounts/midyaf_colleagues#show'
    post 'midyaf_colleagues', to: 'api/v1/accounts/midyaf_colleagues#create'
    get 'midyaf_groups', to: 'api/v1/accounts/midyaf_colleagues#groups'
    post 'midyaf_groups', to: 'api/v1/accounts/midyaf_colleagues#group_create'
    patch 'midyaf_groups/:id', to: 'api/v1/accounts/midyaf_colleagues#group_update'
    delete 'midyaf_groups/:id', to: 'api/v1/accounts/midyaf_colleagues#group_close'
  end
end
