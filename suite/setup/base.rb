# frozen_string_literal: true

# Prepares a new copy of Midyaf: its name, the first hotel, and the settings file of the menu bot. Every later hotel is made by the program itself.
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
VapidService.public_key # made now: Chatwoot makes this key on the first page anybody opens, and two first visitors in the same second got an error page

account = Account.order(:id).first || Account.create!(name: hotel, locale: 'ar')
MidyafBase.prepare(account) # everything one hotel starts with: suite/overlay/app/config/initializers/midyaf_base.rb, also used for every later hotel
set = MidyafBase.row(account).value.to_h.stringify_keys
menu, site, clerk = AgentBot.find(set['menu']), AgentBot.find(set['site']), User.find(set['clerk'])

FileUtils.mkdir_p(out)
file = File.join(out, 'bot.env')
kept = File.exist?(file) ? File.readlines(file, chomp: true).to_h { |l| l.split('=', 2) } : {}
kept.merge!('CHATWOOT_ACCOUNT_ID' => account.id, 'CHATWOOT_BOT_TOKEN' => MidyafBase.token(menu), 'CHATWOOT_BOT_SECRET' => menu.secret, 'TICKETS_INBOX_ID' => set['tickets'],
            'TICKETS_ADMIN_TOKEN' => MidyafBase.token(clerk), 'SITE_CHAT_INBOX_ID' => set['agents'], 'SITE_CHAT_BOT_TOKEN' => MidyafBase.token(site),
            'FORM_ALERT_INBOX_ID' => set['agents'], 'PUBLIC_URL' => ENV.fetch('FRONTEND_URL'))
kept['FORM_ALERT_KEY'] ||= set['form']
kept['CALL_SECRET'] ||= SecureRandom.hex(32)
File.write(file, kept.map { |k, v| "#{k}=#{v}\n" }.join, perm: 0o600)
puts "ready: company #{account.id}, inboxes #{account.inboxes.count}, tags #{account.labels.count}, bot keys written"
