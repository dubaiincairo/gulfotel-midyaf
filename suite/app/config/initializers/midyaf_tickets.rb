# frozen_string_literal: true

# Midyaf internal tickets (Phase 15, 21 Nov 2026): a ticket is given to its branch team, but nobody in the team is
# picked automatically. Chatwoot v4.19.0 auto-assigns a team member whenever the team changes
# (AssignmentHandler#find_assignee_from_team); in the "Internal Tickets" inbox the branch decides who follows the ticket
# and staff take it themselves. Guest chats (every other inbox) keep Chatwoot's normal auto-assignment.
# Mounted read-only into the rails and sidekiq containers as config/initializers. Re-check on Chatwoot upgrades.
module MidyafTicketsNoAutoAssign
  TICKETS_INBOX_NAME = 'Internal Tickets'

  private

  def find_assignee_from_team
    return nil if inbox&.name == TICKETS_INBOX_NAME

    super
  end
end

Rails.application.config.to_prepare do
  Conversation.prepend(MidyafTicketsNoAutoAssign) unless Conversation.ancestors.include?(MidyafTicketsNoAutoAssign)
end

# E-mail subject for tickets (owner, 21 Nov 2026): English only, "New Ticket (T-0012) - Alwaha Nakheel", instead of
# Chatwoot's "[#167] Conversation Transcript". Applies to the transcript e-mail of the Internal Tickets inbox (automation
# rule "Tickets → e-mail to CEO"); every other e-mail keeps Chatwoot's subject. Branch from the ticket's team.
module MidyafTicketsEmailSubject
 def conversation_transcript(conversation, to_email)
    result = super
    return result unless conversation&.inbox&.name == MidyafTicketsNoAutoAssign::TICKETS_INBOX_NAME

    number = conversation.custom_attributes.to_h['ticket_number'].presence || "##{conversation.display_id}"
    branch = MidyafBranches.tickets(conversation.account_id)[conversation.team&.name]
    message.subject = ["New Ticket (#{number})", branch].compact.join(' - ')
    message.from = MidyafMails.from('en') if MidyafMails.address.present? # the same sender as every notice of the system (midyaf_mails.rb)
    result
  end
end

Rails.application.config.to_prepare do
  unless ConversationReplyMailer.ancestors.include?(MidyafTicketsEmailSubject)
    ConversationReplyMailer.prepend(MidyafTicketsEmailSubject)
  end
end

# Hidden conversations (owner, 23 Dec 2026, about the ten empty copies of one ticket: "i dont want to see them, hide them").
# A conversation with additional_attributes sb_hidden = 'true' is left out of every list and counter. Nothing is deleted: search and
# its own address still open it, and removing the mark brings it back.
module MidyafHidden
  SQL = "COALESCE(conversations.additional_attributes->>'sb_hidden', '') <> 'true'"

  module Finder
    private

    def find_conversation_by_inbox
      super
      @conversations = @conversations.where(SQL)
    end
  end

  module Filter
    def base_relation
      super.where(SQL)
    end
  end
end

Rails.application.config.to_prepare do
  ConversationFinder.prepend(MidyafHidden::Finder) unless ConversationFinder.ancestors.include?(MidyafHidden::Finder)
  Conversations::FilterService.prepend(MidyafHidden::Filter) unless Conversations::FilterService.ancestors.include?(MidyafHidden::Filter)
end
