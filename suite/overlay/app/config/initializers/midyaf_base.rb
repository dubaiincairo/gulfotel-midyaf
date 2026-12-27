# frozen_string_literal: true

# What every hotel starts with in Midyaf: the functions that are on, tags, ticket fields, the three inner inboxes (tickets, colleague messages,
# website agents), its own menu bot, its own bot for the website chat and its own ticket account. No branches, staff or channels: the hotel's
# administrator adds those on the settings pages. Run for the first hotel by suite/setup/base.rb and for every later one when it is made
# (from the portal, or on the console). Safe to run again.
#
# The menu bot is one program for all hotels. It asks here, from inside only, which hotels there are and with which keys it may work in each:
#   GET /midyaf-inside/hotels   signed with CALL_SECRET, a key that both programs get at installation and that no page ever shows
# The keys themselves are not copied anywhere: they are read from the bot and the ticket account of that hotel when asked.
module MidyafBase
  CONFIG = 'MIDYAF_BOT' # row MIDYAF_BOT_A<account>: { menu site tickets agents clerk (record numbers), form (key of the website's forms), rules (what the bot starts with; demo hotels only) }
  FEATURES = 1_586_398_054_015_565_703
  MENU = 'Midyaf Menu Bot'
  SITE = 'مساعد الموقع'
  INBOXES = { 'tickets' => 'Internal Tickets', 'colleagues' => 'Colleague messages', 'agents' => 'Website agents' }.freeze
  TAGS = { 'خارج-الدوام' => ['#7f8c8d', true], 'نموذج-الموقع' => ['#2b6fe8', false], 'تذكرة' => ['#243261', true], 'قسم-الاستقبال' => ['#1f6fd1', true],
           'قسم-مدير-الفرع' => ['#7c3aed', true], 'قسم-المدير-التنفيذي' => ['#c3a265', true], 'قسم-الحسابات' => ['#15803d', true], 'موظف' => ['#6b7280', true],
           'قسم-الحجوزات-أونلاين' => ['#0f766e', true], 'قسم-التحول-الرقمي' => ['#6d28d9', true], 'تصنيف-تحصيل-المنصات' => ['#b45309', false],
           'تصنيف-عدم-حضور-وإلغاء' => ['#b45309', false], 'تصنيف-الحجوزات' => ['#1d4ed8', false], 'تصنيف-الأسعار-والتوفر' => ['#1d4ed8', false],
           'تصنيف-شكاوى-وتقييمات' => ['#be123c', false], 'تصنيف-جهات-حكومية' => ['#be123c', false], 'تصنيف-أخرى' => ['#6b7280', false],
           'تصنيف-ربط-المنصات' => ['#1d4ed8', false], 'تصنيف-مدفوعات-وفواتير' => ['#15803d', false], 'تصنيف-الربط-المحاسبي' => ['#15803d', false],
           'تصنيف-نظام-الواتساب' => ['#4338ca', false], 'تصنيف-الكول-سنتر' => ['#4338ca', false], 'دفع' => ['#059669', true], 'طلب-موظف' => ['#E5484D', true],
           'موقع-محادثة' => ['#2b6fe8', false], 'موقع-توظيف' => ['#7c5cfc', false], 'موقع-نماذج' => ['#0e9f8e', false], 'مهم' => ['#f5a524', true] }.freeze
  FIELDS = { 'ticket_number' => 'Ticket number', 'ticket_branch' => 'Ticket branch', 'ticket_department' => 'Ticket department', 'ticket_due' => 'Ticket deadline (Riyadh)',
             'ticket_subject' => 'Ticket subject', 'ticket_role' => 'Ticket sender department', 'ticket_category' => 'Ticket category', 'ticket_ota' => 'Ticket travel site',
             'ticket_reservation' => 'Ticket reservation number' }.freeze

  module_function

  def row(account)
    InstallationConfig.find_by(name: "#{CONFIG}_A#{MidyafAccount.id(account)}")
  end

  def ready?(account)
    row(account).present?
  end

  def prepare(account)
    MidyafAccount.with(account) do
      account.with_lock { row(account) || build(account) }
    end
  end

  def build(account)
    account.update!(feature_flags: FEATURES, settings: (account.settings || {}).merge('auto_resolve_after' => nil, 'auto_resolve_ignore_waiting' => true))
    TAGS.each { |title, (color, side)| account.labels.find_or_create_by!(title: title) { |l| l.assign_attributes(color: color, show_on_sidebar: side) } }
    FIELDS.each do |key, name|
      account.custom_attribute_definitions.find_or_create_by!(attribute_key: key, attribute_model: 'conversation_attribute') { |d| d.assign_attributes(attribute_display_name: name, attribute_display_type: 'text') }
    end
    inner = INBOXES.transform_values do |name|
      account.inboxes.find_by(name: name) || account.inboxes.create!(name: name, channel: Channel::Api.create!(account: account), enable_auto_assignment: name == INBOXES['agents'])
    end
    clerk = clerk_of(account)
    InboxMember.find_or_create_by!(inbox: inner['tickets'], user: clerk)
    menu = AgentBot.find_or_create_by!(account: account, name: MENU) { |b| b.outgoing_url = webhook(account) }
    site = AgentBot.find_or_create_by!(account: account, name: SITE) { |b| b.description = 'Website chat: signs its own replies only' }
    AgentBotInbox.find_or_create_by!(inbox: inner['agents'], agent_bot: site)
    InstallationConfig.create!(name: "#{CONFIG}_A#{account.id}", locked: true,
                               value: { 'menu' => menu.id, 'site' => site.id, 'tickets' => inner['tickets'].id, 'agents' => inner['agents'].id, 'clerk' => clerk.id, 'form' => first?(account) && ENV['FORM_ALERT_KEY'].presence || SecureRandom.hex(24) })
  end

  # The hotel the menu bot was installed with: its keys are in the bot's own settings file, and its webhook address has no number
  def first?(account)
    (ENV['CHATWOOT_ACCOUNT_ID'].presence&.to_i || Account.minimum(:id)) == account.id
  end

  # Chatwoot calls a bot only at a public address: the company's own. The sealed test copy has none, so it calls the bot inside.
  def webhook(account)
    door = ENV['SAFE_FETCH_ALLOW_PRIVATE_NETWORK'] == 'true' ? ENV.fetch('MIDYAF_BOT_URL', 'http://bot:3100') : ENV.fetch('FRONTEND_URL')
    "#{door.chomp('/')}/midyaf-bot/webhook#{"/#{account.id}" unless first?(account)}"
  end

  # the account that writes tickets: one for each hotel, so its key opens that hotel only
  def clerk_of(account)
    host = URI(ENV.fetch('FRONTEND_URL')).host
    mail = "tickets-bot#{"-#{account.id}" unless first?(account)}@#{host.match?(/[a-z]/) ? host : 'example.com'}"
    clerk = User.find_by(email: mail)
    unless clerk
      clerk = User.new(name: 'Midyaf Tickets', display_name: 'Midyaf Tickets', email: mail, password: "#{SecureRandom.base58(24)}aA1!")
      clerk.skip_confirmation!
      clerk.save!
    end
    AccountUser.find_or_create_by!(account: account, user: clerk) { |x| x.role = :administrator }
    NotificationSetting.where(account_id: account.id, user_id: clerk.id).find_each { |n| n.update!(selected_push_flags: [], selected_email_flags: []) }
    clerk
  end

  # the service users of all hotels: never shown in a list of colleagues
  def clerks
    InstallationConfig.where('name LIKE ?', "#{CONFIG}_A%").filter_map { |r| r.value.to_h.stringify_keys['clerk'] }
  end

  def token(owner)
    (owner.access_token || AccessToken.create!(owner: owner)).token
  end

  # ---- for the menu bot
  # Every hotel that is open and prepared. A record that is gone, or belongs to another hotel, gives no key.
  def hotels
    Account.active.order(:id).filter_map do |account|
      set = row(account)&.value.to_h.stringify_keys
      menu = AgentBot.find_by(id: set['menu'], account_id: account.id) or next
      site = AgentBot.find_by(id: set['site'], account_id: account.id)
      clerk = account.administrators.find_by(id: set['clerk'])
      { id: account.id, url: MidyafLook.address(account.id), token: token(menu), secret: menu.secret, form: set['form'],
        tickets: account.inboxes.find_by(id: set['tickets'])&.id, agents: account.inboxes.find_by(id: set['agents'])&.id, clerk: clerk && token(clerk), site: site && token(site), rules: set['rules'], demo: (MidyafDemoHotel::FIRST_TICKETS if defined?(MidyafDemo) && MidyafDemo.on?(account)) }.compact
    end
  end

  def asked_by_bot?(request)
    key = ENV['CALL_SECRET'].to_s
    at = request.headers['X-Midyaf-At'].to_s
    return false if key.length < 32 || request.headers['X-Forwarded-For'].present? || (Time.now.to_i - at.to_i).abs > 60

    ActiveSupport::SecurityUtils.secure_compare(OpenSSL::HMAC.hexdigest('SHA256', key, "midyaf-hotels.#{at}"), request.headers['X-Midyaf-Sign'].to_s)
  end
end

# A hotel made anywhere else (console) gets the same start, a moment later.
class MidyafBaseJob < ActiveJob::Base
  queue_as :default

  def perform(id)
    Account.find_by(id: id)&.then { |account| MidyafBase.prepare(account) }
  end
end

Rails.application.config.to_prepare do
  Account.after_create_commit { MidyafBaseJob.perform_later(id) unless MidyafBase.ready?(self) } unless Account.instance_variable_get(:@midyaf_base)
  Account.instance_variable_set(:@midyaf_base, true)
end

Rails.application.routes.prepend do
  get '/midyaf-inside/hotels', to: 'midyaf_inside#hotels'
end
