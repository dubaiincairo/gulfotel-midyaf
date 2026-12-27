# frozen_string_literal: true

# What every new client of Midyaf starts with: the company, the three inner inboxes (tickets, colleague messages, website agents), the ticket
# fields and tags, the menu bot and the ticket account. No branches, no staff, no channels: the client's administrator adds those on the settings pages.
# Safe to run again.   HOTEL="…" OUT=/out rails runner - < base.rb   writes the bot's keys to $OUT/bot.env (never printed).
require 'fileutils'
hotel = ENV.fetch('HOTEL')
out = ENV.fetch('OUT', '/out')
Redis::Alfred.delete(Redis::Alfred::CHATWOOT_INSTALLATION_ONBOARDING) # the open page "create the first administrator"

# INSTALLATION_NAME stays as Chatwoot sets it: the free edition puts it back every night, the pages translate from it and never show it.
{ 'INSTALLATION_NAME' => 'Chatwoot', 'BRAND_NAME' => 'Midyaf', 'BRAND_URL' => 'https://gulfotel.online', 'WIDGET_BRAND_URL' => 'https://gulfotel.online',
  'PRIVACY_URL' => "#{ENV.fetch('FRONTEND_URL')}/privacy", 'TERMS_URL' => 'https://gulfotel.online' }.each do |name, value|
  row = InstallationConfig.find_or_initialize_by(name: name)
  row.value = value
  row.save!
end
GlobalConfig.clear_cache

account = Account.order(:id).first || Account.create!(name: hotel, locale: 'ar')
account.update!(feature_flags: 1_586_398_054_015_565_703, settings: (account.settings || {}).merge('auto_resolve_after' => nil, 'auto_resolve_ignore_waiting' => true))

TAGS = { 'خارج-الدوام' => ['#7f8c8d', true], 'نموذج-الموقع' => ['#2b6fe8', false], 'تذكرة' => ['#243261', true], 'قسم-الاستقبال' => ['#1f6fd1', true],
         'قسم-مدير-الفرع' => ['#7c3aed', true], 'قسم-المدير-التنفيذي' => ['#c3a265', true], 'قسم-الحسابات' => ['#15803d', true], 'موظف' => ['#6b7280', true],
         'قسم-الحجوزات-أونلاين' => ['#0f766e', true], 'قسم-التحول-الرقمي' => ['#6d28d9', true], 'تصنيف-تحصيل-المنصات' => ['#b45309', false],
         'تصنيف-عدم-حضور-وإلغاء' => ['#b45309', false], 'تصنيف-الحجوزات' => ['#1d4ed8', false], 'تصنيف-الأسعار-والتوفر' => ['#1d4ed8', false],
         'تصنيف-شكاوى-وتقييمات' => ['#be123c', false], 'تصنيف-جهات-حكومية' => ['#be123c', false], 'تصنيف-أخرى' => ['#6b7280', false],
         'تصنيف-ربط-المنصات' => ['#1d4ed8', false], 'تصنيف-مدفوعات-وفواتير' => ['#15803d', false], 'تصنيف-الربط-المحاسبي' => ['#15803d', false],
         'تصنيف-نظام-الواتساب' => ['#4338ca', false], 'تصنيف-الكول-سنتر' => ['#4338ca', false], 'دفع' => ['#059669', true], 'طلب-موظف' => ['#E5484D', true],
         'موقع-محادثة' => ['#2b6fe8', false], 'موقع-توظيف' => ['#7c5cfc', false], 'موقع-نماذج' => ['#0e9f8e', false], 'مهم' => ['#f5a524', true] }.freeze
TAGS.each { |title, (color, side)| account.labels.find_or_create_by!(title: title) { |l| l.color = color; l.show_on_sidebar = side } }

[['ticket_number', 'Ticket number'], ['ticket_branch', 'Ticket branch'], ['ticket_department', 'Ticket department'], ['ticket_due', 'Ticket deadline (Riyadh)'],
 ['ticket_subject', 'Ticket subject'], ['ticket_role', 'Ticket sender department'], ['ticket_category', 'Ticket category'], ['ticket_ota', 'Ticket travel site'],
 ['ticket_reservation', 'Ticket reservation number']].each do |key, name|
  account.custom_attribute_definitions.find_or_create_by!(attribute_key: key, attribute_model: 'conversation_attribute') { |d| d.attribute_display_name = name; d.attribute_display_type = 'text' }
end

inner = ['Internal Tickets', 'Colleague messages', 'Website agents'].to_h do |name|
  [name, account.inboxes.find_by(name: name) || account.inboxes.create!(name: name, channel: Channel::Api.create!(account: account), enable_auto_assignment: name == 'Website agents')]
end

host = URI(ENV.fetch('FRONTEND_URL')).host
mail = "tickets-bot@#{host.match?(/[a-z]/) ? host : 'example.com'}"
clerk = User.find_by(email: mail)
unless clerk
  clerk = User.new(name: 'Midyaf Tickets', display_name: 'Midyaf Tickets', email: mail, password: "#{SecureRandom.base58(24)}aA1!")
  clerk.skip_confirmation!
  clerk.save!
end
AccountUser.find_or_create_by!(account: account, user: clerk) { |x| x.role = :administrator }
NotificationSetting.where(account_id: account.id, user_id: clerk.id).find_each { |n| n.update!(selected_push_flags: [], selected_email_flags: []) }
InboxMember.find_or_create_by!(inbox: inner['Internal Tickets'], user: clerk)

# Chatwoot calls a bot only at a public address: the company's own. The sealed test copy has none, so it calls the bot inside.
caller = ENV['SAFE_FETCH_ALLOW_PRIVATE_NETWORK'] == 'true' ? ENV.fetch('MIDYAF_BOT_URL', 'http://bot:3100') : ENV.fetch('FRONTEND_URL')
menu = AgentBot.find_or_create_by!(account: account, name: 'Midyaf Menu Bot') { |b| b.outgoing_url = "#{caller.chomp('/')}/midyaf-bot/webhook" }
site = AgentBot.find_or_create_by!(account: account, name: 'مساعد الموقع') { |b| b.description = 'Website chat: signs its own replies only' }
AgentBotInbox.find_or_create_by!(inbox: inner['Website agents'], agent_bot: site)
key = ->(owner) { (owner.access_token || AccessToken.create!(owner: owner)).token }

FileUtils.mkdir_p(out)
file = File.join(out, 'bot.env')
kept = File.exist?(file) ? File.readlines(file, chomp: true).to_h { |l| l.split('=', 2) } : {}
kept.merge!('CHATWOOT_ACCOUNT_ID' => account.id, 'CHATWOOT_BOT_TOKEN' => key.call(menu), 'CHATWOOT_BOT_SECRET' => menu.secret, 'TICKETS_INBOX_ID' => inner['Internal Tickets'].id,
            'TICKETS_ADMIN_TOKEN' => key.call(clerk), 'SITE_CHAT_INBOX_ID' => inner['Website agents'].id, 'SITE_CHAT_BOT_TOKEN' => key.call(site),
            'FORM_ALERT_INBOX_ID' => inner['Website agents'].id, 'PUBLIC_URL' => ENV.fetch('FRONTEND_URL'))
kept['FORM_ALERT_KEY'] ||= SecureRandom.hex(24)
kept['CALL_SECRET'] ||= SecureRandom.hex(32)
File.write(file, kept.map { |k, v| "#{k}=#{v}\n" }.join, perm: 0o600)
puts "ready: company #{account.id}, inboxes #{inner.size}, tags #{account.labels.count}, bot keys written"
