# frozen_string_literal: true

# Midyaf: the figures under the start page (owner, 25 Dec 2026: "when i scroll ... the page should show insights graphs").
# Counts only, never names or texts, and only over conversations the person may open (midyaf_team_visibility.rb): an administrator
# gets all branches and channels, an employee the chats of their own teams and inboxes. Colleague chats are never counted.
# Page: brand-assets/midyaf/sb-home.js. Answers are kept for two minutes per person.
module MidyafHome
  LIMIT = 50_000

  module_function

  def numbers(account, user, days, zone)
    now = zone.now
    from = now.beginning_of_day - (days - 1).days
    before = from - days.days
    all = MidyafTeamVisibility.scope_for(account.conversations.where(inbox_id: user.assigned_inboxes.select(:id)), user, account).reorder(nil)
    all = all.where.not(inbox_id: account.inboxes.where(name: MidyafColleagues::INBOX_NAME).select(:id))
    desks = account.inboxes.where(channel_type: 'Channel::Api').where("name ~* 'ticket|تذاكر'").pluck(:id)
    guests = all.where.not(inbox_id: desks)
    rows = guests.where(created_at: from..).limit(LIMIT).pluck(:created_at, :inbox_id, :status, :cached_label_list)
    per_day = rows.map { |r| r[0].in_time_zone(zone).to_date }.tally
    tickets = all.where(inbox_id: desks, created_at: from..).group(:status).count

    { days: (0...days).map { |i| (from + i.days).to_date }.map { |d| [d.iso8601, per_day[d] || 0] },
      total: rows.size, before: guests.where(created_at: before...(now - days.days)).count,
      closed: rows.count { |r| r[2].to_s == 'resolved' },
      inboxes: rows.map { |r| r[1] }.tally, labels: rows.flat_map { |r| r[3].to_s.split(',').map(&:strip) }.tally,
      hours: hours(account, guests, from, zone), reply: median(account, guests, from..now), reply_before: median(account, guests, before...from, 20),
      rating: rating(account, guests, from), tickets: { all: tickets.values.sum, closed: tickets['resolved'].to_i } }
  end

  # Open chats with messages nobody has read yet: the same rule as the blue number in the chat list. It stands on the start page in place of "chats without an employee",
  # which was always 0 because every chat is shared out at once. An administrator answers for all chats they see and has none of their own, so they get all of them (owner,
  # 25 Dec 2026: "how is it zero now?"); an employee gets the chats they have to answer themselves
  def fresh(account, user)
    all = everything?(account, user)
    chats = MidyafTeamVisibility.scope_for(account.conversations.where(inbox_id: user.assigned_inboxes.select(:id)), user, account).reorder(nil).open
    chats = chats.where(assignee_id: user.id) unless all
    unread = Message.where(Conversation.unread_messages_condition(Message.arel_table, Conversation.arel_table)).select('1')
    { fresh: chats.where("EXISTS (#{unread.to_sql})").count, all: all }
  end

  def everything?(account, user)
    account.account_users.find_by(user_id: user.id)&.administrator? || false
  end

  # when guests write: [day of the week 0-6, hour 0-23, messages]
  def hours(account, guests, from, zone)
    at = ActiveRecord::Base.sanitize_sql_array(["(messages.created_at AT TIME ZONE 'UTC' AT TIME ZONE ?)", zone.tzinfo.name])
    dow = Arel.sql("EXTRACT(dow FROM #{at})::int")
    hour = Arel.sql("EXTRACT(hour FROM #{at})::int")
    account.messages.reorder(nil).where(created_at: from.., message_type: :incoming, conversation_id: guests.select(:id)).group(dow, hour).count.map { |(d, h), n| [d, h, n] }
  end

  # half of the guests had their first answer from a person within this many seconds; nothing when there are too few answers to say so
  def median(account, guests, range, least = 5)
    list = account.reporting_events.reorder(nil).where(name: 'first_response', created_at: range, conversation_id: guests.select(:id)).limit(LIMIT).pluck(:value).compact.sort
    list.size < least ? nil : list[list.size / 2].round
  end

  def rating(account, guests, from)
    list = account.csat_survey_responses.reorder(nil).where(created_at: from.., conversation_id: guests.select(:id)).pluck(:rating)
    { count: list.size, mean: list.empty? ? nil : (list.sum.to_f / list.size).round(1) }
  end
end

Rails.application.routes.prepend do
  get '/api/v1/accounts/:account_id/midyaf_home', to: 'api/v1/accounts/midyaf_home#show', format: false, defaults: { format: 'json' }
end
