# frozen_string_literal: true

# Midyaf: an agent only sees conversations of their own team(s), plus conversations assigned to them
# or where they are a participant. Administrators (and the agent bot) still see everything.
#
# Chatwoot community edition only limits agents by inbox membership, and Midyaf has one WhatsApp
# inbox for all 5 branches. This initializer narrows every place an agent can see a conversation:
#   1. lists, counts, contact/company conversation lists, bulk actions (Conversations::PermissionFilterService)
#   2. opening a conversation, its messages, replies (ConversationPolicy#show?)
#   3. search (SearchService conversations + messages)
#   4. live websocket updates (ActionCableListener#user_tokens)
#   5. "new conversation" notifications (NotificationListener)
# Colleague messages (midyaf_colleagues.rb, 22 Dec 2026) are stricter: only the two people in the chat, not even administrators.
#
# Mounted read-only into the rails and sidekiq containers as config/initializers (see docker-compose.yml).
# Written against Chatwoot v4.19.0: re-check every hook below before upgrading (docs/RUNBOOK.md).
module MidyafTeamVisibility
  module_function

  def agent?(user, account)
    return false unless user.is_a?(User) && account

    account.account_users.find_by(user_id: user.id)&.agent? || false
  end

  def visible_scope(conversations, user, account)
    team_ids = TeamMember.joins(:team).where(user_id: user.id, teams: { account_id: account.id }).select(:team_id)
    participating = ConversationParticipant.where(account_id: account.id, user_id: user.id).select(:conversation_id)

    conversations.where(team_id: team_ids)
                 .or(conversations.where(assignee_id: user.id))
                 .or(conversations.where(id: participating))
  end

  # administrators: everything except other people's colleague chats
  def without_private(conversations, user, account)
    private_inboxes = Inbox.where(account_id: account.id, name: MidyafColleagues::INBOX_NAME).select(:id)
    participating = ConversationParticipant.where(account_id: account.id, user_id: user.id).select(:conversation_id)

    conversations.where.not(inbox_id: private_inboxes).or(conversations.where(id: participating))
  end

  def scope_for(conversations, user, account)
    return conversations unless user.is_a?(User) && account

    agent?(user, account) ? visible_scope(conversations, user, account) : without_private(conversations, user, account)
  end

  def allowed_user_ids(conversation)
    ids = [conversation.assignee_id]
    ids += TeamMember.where(team_id: conversation.team_id).pluck(:user_id) if conversation.team_id
    ids += ConversationParticipant.where(conversation_id: conversation.id).pluck(:user_id) if conversation.id
    ids.compact.uniq
  end

  def can_see?(conversation, user)
    allowed_user_ids(conversation).include?(user.id)
  end

  def conversation_from(event)
    data = event.respond_to?(:data) ? event.data : nil
    return unless data.is_a?(Hash)

    conversation = data[:conversation] || data[:message].try(:conversation)
    conversation.is_a?(Conversation) ? conversation : nil
  end

  module PermissionFilter
    def perform
      MidyafTeamVisibility.scope_for(super, user, account)
    end
  end

  module Policy
    def show?
      return false unless super
      return true unless MidyafTeamVisibility.agent?(user, account) || (user.is_a?(User) && MidyafColleagues.private_chat?(record))

      MidyafTeamVisibility.can_see?(record, user)
    end
  end

  module Search
    private

    def filter_conversations
      @conversations = MidyafTeamVisibility.scope_for(super, current_user, current_account)
    end

    def message_base_query
      visible = MidyafTeamVisibility.scope_for(current_account.conversations, current_user, current_account)
      super.where(conversation_id: visible.select(:id))
    end
  end

  # Every public listener method receives one event. Remember its conversation for the duration of the call,
  # so user_tokens (which every conversation/message broadcast goes through) can drop agents outside the team.
  def cable_module
    Module.new do
      ActionCableListener.public_instance_methods(false).each do |name|
        define_method(name) do |event|
          previous = Thread.current[:midyaf_cable_conversation]
          Thread.current[:midyaf_cable_conversation] = MidyafTeamVisibility.conversation_from(event)
          super(event)
        ensure
          Thread.current[:midyaf_cable_conversation] = previous
        end
      end

      private

      def user_tokens(account, agents)
        conversation = Thread.current[:midyaf_cable_conversation]
        if conversation
          allowed = MidyafTeamVisibility.allowed_user_ids(conversation)
          return User.where(id: allowed).pluck(:pubsub_token) if MidyafColleagues.private_chat?(conversation)

          agents = agents.select { |agent| allowed.include?(agent.id) }
        end
        super(account, agents)
      end
    end
  end

  module Notifications
    def conversation_created(event)
      midyaf_notify_creation(event)
    end

    def conversation_bot_handoff(event)
      midyaf_notify_creation(event)
    end

    private

    def midyaf_notify_creation(event)
      conversation, account = extract_conversation_and_account(event)
      return if conversation.pending? || MidyafColleagues.private_chat?(conversation)

      allowed = MidyafTeamVisibility.allowed_user_ids(conversation) + account.administrators.pluck(:id)
      conversation.inbox.members.each do |agent|
        next unless allowed.include?(agent.id)

        NotificationBuilder.new(
          notification_type: 'conversation_creation',
          user: agent,
          account: account,
          primary_actor: conversation
        ).perform
      end
    end
  end
end

Rails.application.config.to_prepare do
  {
    Conversations::PermissionFilterService => MidyafTeamVisibility::PermissionFilter,
    ConversationPolicy => MidyafTeamVisibility::Policy,
    SearchService => MidyafTeamVisibility::Search,
    NotificationListener => MidyafTeamVisibility::Notifications
  }.each { |klass, patch| klass.prepend(patch) unless klass < patch }

  unless ActionCableListener.instance_variable_get(:@midyaf_patched)
    ActionCableListener.prepend(MidyafTeamVisibility.cable_module)
    ActionCableListener.instance_variable_set(:@midyaf_patched, true)
  end
end
