# frozen_string_literal: true

# Midyaf: the tickets page /dashboard?tickets=1 (owner, 25 Dec 2026: "when i click on tickets, it should open a page inside the main window, that show the new
# ticket creation and all my previous tickets"). Page: brand-assets/midyaf/sb-tickets.js. This file only reads: the form itself is Midyaf Tickets (Portal Embedded
# version), new tickets are written by the bot (bot/src/tickets-service.ts), where the person who opens one is the contact "staff-<user id>".
#   mine = tickets this person opened, also when the ticket went to a team they do not belong to (then the row cannot be opened: can = false)
#   all  = tickets this person may open anyway (midyaf_team_visibility.rb)
module MidyafDesk
  PAGE = 40
  HOURS = { 'urgent' => 1, 'high' => 4 }.freeze # the rest 24, as in bot/src/tickets.ts

  module_function

  def inboxes(account)
    account.inboxes.where(channel_type: 'Channel::Api').where("name ~* 'ticket|تذاكر'").pluck(:id)
  end

  def list(account, user, who: 'mine', status: 'all', start: 0)
    desks = inboxes(account)
    base = account.conversations.where(inbox_id: desks)
    mine = base.where(contact_id: account.contacts.where(identifier: "staff-#{user.id}").select(:id))
    seen = MidyafTeamVisibility.scope_for(base.where(inbox_id: user.assigned_inboxes.select(:id)), user, account)
    from = (who == 'all' ? seen : mine).reorder(nil)
    counts = from.group(:status).count
    rows = %w[open pending resolved].include?(status) ? from.where(status: status) : from
    rows = rows.includes(:contact, :assignee).order(Arel.sql('CASE conversations.status WHEN 1 THEN 1 ELSE 0 END'), created_at: :desc).offset(start.to_i.clamp(0, 100_000)).limit(PAGE + 1).to_a
    more = rows.size > PAGE
    rows = rows.first(PAGE)
    open = seen.reorder(nil).where(id: rows.map(&:id)).pluck(:id).to_set
    { tickets: rows.map { |c| row(c, open.include?(c.id)) }, more: more, counts: counts.merge('all' => counts.values.sum), others: seen.reorder(nil).where.not(id: mine.select(:id)).exists?,
      inbox: user.assigned_inboxes.where(id: desks).pick(:id) }
  end

  def row(chat, can)
    own = chat.custom_attributes || {}
    { id: chat.display_id, inbox: chat.inbox_id, no: own['ticket_number'], subject: own['ticket_subject'].presence, branch: own['ticket_branch'].presence, category: own['ticket_category'].presence,
      priority: chat.priority, status: chat.status, at: chat.created_at.to_i, due: chat.created_at.to_i + (HOURS[chat.priority.to_s] || 24) * 3600, by: chat.contact&.name, to: chat.assignee&.name, can: can }
  end
end

Rails.application.routes.prepend do
  get '/api/v1/accounts/:account_id/midyaf_desk', to: 'api/v1/accounts/midyaf_desk#show', format: false, defaults: { format: 'json' }
end
