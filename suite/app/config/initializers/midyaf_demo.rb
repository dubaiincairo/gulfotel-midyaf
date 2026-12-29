# frozen_string_literal: true

# Demo data with an on/off switch (owner, 27 Dec 2026: "the empty tool without demo data … enable demo data with a button (on and off switcher) so that
# the client can see the real rich scene"). Every hotel that switches it on gets a hotel of its own next to its real one, full of invented guests, staff,
# chats, tickets, ratings, mails and meetings (app/services/midyaf_demo_hotel.rb). Nothing invented is ever written into the real hotel, and nothing
# real is ever copied into the demo: on = the administrator works in the demo hotel, off = they are back in their own.
#   GET    /api/v1/accounts/:id/midyaf_demo   { on, can, few }      few = the hotel has hardly any chats of its own yet
#   POST   the administrator goes in: { go: account } or, while it is being made, { wait: true } (ask again)
#   DELETE the administrator goes out: { go: account }
# A demo hotel is an account marked with custom_attributes midyaf_demo_of = the real hotel. In it:
#   - nothing leaves the server: no message, e-mail, invitation or call to WhatsApp, Meta, Google, Zoho, LiveKit or the telephone company
#   - chats, contacts, notes, tags and tickets can be tried freely; settings, staff and channels can only be looked at (OPEN below)
#   - mail, meetings, calls and the state of the channels are answered from here
module MidyafDemo
  MARK = 'midyaf_demo_of'
  STATE = 'midyaf_demo_state' # making (since) | ready
  FEW = 40
  # what can be changed in the demo hotel; everything else is read only
  OPEN = %r{\A(conversations|contacts|notifications|search|canned_responses|labels|custom_filters|bulk_actions|midyaf_(demo|home|desk|find|colleagues|mailbox|meet|sms))(/|\z)}
  SHUT = %w[conversations#transcript contacts#import contacts#export conversations/contact_info_requests#create midyaf_mailbox#connect midyaf_mailbox#finish midyaf_mailbox#destroy midyaf_meet#destroy].freeze

  module_function

  # { demo account => real account }, asked for on every page, so kept in memory for a few seconds
  def all
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return @all[1] if @all && now - @all[0] < 5

    (@all = [now, Account.where("custom_attributes ->> '#{MARK}' IS NOT NULL").pluck(:id, Arel.sql("(custom_attributes ->> '#{MARK}')::int")).to_h])[1]
  end

  def forget_list
    @all = nil
  end

  # is this account (or its number) a demo hotel?
  def on?(account)
    return account.custom_attributes.to_h[MARK].present? if account.is_a?(Account)

    account.present? && all.key?(account.to_i)
  end

  def demo_of(account)
    Account.where("custom_attributes ->> '#{MARK}' = ?", account.id.to_s).order(:id).first
  end

  def home_of(demo)
    Account.find_by(id: demo.custom_attributes[MARK])
  end

  def state(account, user)
    demo = on?(account)
    boss = account.account_users.find_by(user_id: user.id)&.administrator? || false
    { on: demo, can: demo || boss, few: demo || (boss && few?(account)) }
  end

  def few?(account)
    inner = account.inboxes.where(name: [MidyafBase::INBOXES['tickets'], MidyafBase::INBOXES['colleagues']]).select(:id)
    account.conversations.reorder(nil).where.not(inbox_id: inner).limit(FEW).pluck(:id).size < FEW
  end

  # ---- in. nil = still being made
  def enter(account, user)
    demo = demo_of(account)
    unless demo && demo.custom_attributes[STATE] == MidyafDemoHotel::VERSION
      MidyafDemoJob.perform_later(account.id) if Redis::Alfred.set("midyaf_demo_#{account.id}", 1, nx: true, ex: 120)
      return
    end
    MidyafAccount.with(demo) { demo.with_lock { MidyafDemoHotel.new(demo).welcome(user) } }
    forget_list
    demo.id
  end

  def make(account)
    demo = account.with_lock do
      demo_of(account) || Account.create!(name: account.name.include?('تجريبي') ? account.name : "#{account.name} (تجريبي)", locale: account.locale, custom_attributes: { MARK => account.id })
    end
    forget_list
    MidyafBase.prepare(demo)
    MidyafAccount.with(demo) { MidyafDemoHotel.new(demo).build }
  ensure
    Redis::Alfred.delete("midyaf_demo_#{account.id}")
  end

  # ---- out. The person belongs to the demo hotel only while it is on
  def leave(demo, user)
    MidyafAccount.with(demo) do
      Agents::DestroyJob.perform_now(demo, user)
      AccountUser.where(account_id: demo.id, user_id: user.id).delete_all
    end
    home = home_of(demo)
    mine = user.account_users.where(account_id: home&.id).first || user.account_users.order(Arel.sql('active_at DESC NULLS LAST')).first
    mine&.update!(active_at: Time.current)
    mine&.account_id
  end

  # ---- what the demo hotel may do
  module Guard
    private

    def midyaf_demo_guard
      return if request.get? || request.head? || !MidyafDemo.on?(@current_account || @account)

      place = controller_path.delete_prefix('api/v1/accounts/')
      return if place.match?(OPEN) && SHUT.exclude?("#{place}##{action_name}")
      return if controller_path == 'api/v1/accounts' && action_name == 'update_active_at'

      render json: { error: 'demo', message: I18n.locale.to_s.start_with?('ar') ? 'هذه بيانات تجريبية: يمكنك تصفح الإعدادات هنا، وتغييرها من نظامك أنت.' : 'This is demo data: settings can be looked at here and changed in your own system.' }, status: :forbidden
    end
  end

  # an answer written in the demo is shown as delivered and goes nowhere
  module NoReply
    def perform(message_id)
      message = Message.find_by(id: message_id)
      return super unless message && MidyafDemo.on?(message.account_id)

      message.update!(status: :delivered) if message.outgoing? && !message.private?
    end
  end

  module NoChannelJob
    def perform(channel, ...)
      super unless MidyafDemo.on?(channel.account_id)
    end
  end

  module NoMail
    def self.delivering_email(mail)
      to = Array(mail.to) + Array(mail.cc) + Array(mail.bcc)
      mail.perform_deliveries = false if to.any? { |x| x.to_s.end_with?(MidyafDemoHotel::HOST) } || (Current.account && MidyafDemo.on?(Current.account))
    end
  end

  module NoRules
    def alert(account)
      MidyafDemo.on?(account) ? nil : super
    end

    def hand_out(account)
      MidyafDemo.on?(account) ? nil : super
    end
  end

  module Channels
    def check(id)
      MidyafDemo.on?(id) ? Inbox.where(account_id: id).pluck(:id).index_with('ok') : super
    end
  end

  # the demo hotel carries the name and logo of the real one, and never counts as a second hotel in this copy
  module Look
    def brand_of(id)
      super(MidyafDemo.all[id.to_i] || id)
    end

    def names_of(id)
      super(MidyafDemo.all[id.to_i] || id)
    end

    def alone
      demos = MidyafDemo.all.keys
      return super if demos.empty?

      ids = Account.where.not(id: demos).order(:id).limit(2).pluck(:id)
      ids.first if ids.one?
    end
  end

  # ---- pages that otherwise ask Zoho or LiveKit
  module MeetPage
    def list
      return super unless MidyafDemo.on?(Current.account)

      render json: { configured: true, meetings: MidyafDemoHotel.new(Current.account).meetings + own }
    end

    # a meeting made in the demo is remembered for a day; the page /meet/ plays every room that starts with "demo-" by itself (sb-site/meet/demo.js)
    def create
      return super unless MidyafDemo.on?(Current.account)

      case params[:do]
      when 'room'
        room = "demo-#{SecureRandom.hex(4)}"
        made = { title: params[:title].to_s.first(120).presence, at: params[:at].presence&.to_i, minutes: (params[:minutes].presence || 30).to_i, people: Array(params[:people]).map(&:to_i).first(20), ask: true, later: params[:later].present?, made: Time.now.to_i,
                 room: room, by: { id: Current.user.id, name: Current.user.name }, mine: true, now: 0 }
        keep(own + [made]) if made[:at] || made[:later]
        render json: { room: room }
      when 'cancel' then keep(own.reject { |m| m[:room] == params[:room] }) && render(json: { ok: true })
      when 'change'
        keep(own.map { |m| m[:room] == params[:room] ? m.merge({ title: params[:title].presence, at: params[:at]&.to_i, minutes: params[:minutes]&.to_i }.compact) : m })
        render json: { ok: true }
      else render json: { ok: true }
      end
    end

    private

    def state
      MidyafDemo.on?(Current.account) ? { configured: true, can_edit: false, url: nil, name: Current.user.name } : super
    end

    def spot
      "midyaf_demo_meet/#{Current.account.id}/#{Current.user.id}"
    end

    def own
      Rails.cache.read(spot) || []
    end

    def keep(list)
      Rails.cache.write(spot, list.last(20), expires_in: 1.day)
      true
    end
  end

  module MailPage
    def show
      return super unless MidyafDemo.on?(Current.account)

      render json: { ready: true, connected: true, ended: false, address: MidyafDemoMail::ME, name: Current.user.name, from: [], login: nil }
    end

    private

    def box
      MidyafDemo.on?(Current.account) ? MidyafDemoMail.new(Current.account, Current.user) : super
    end
  end

  module SigninPage
    private

    def state
      return super unless MidyafDemo.on?(Current.account)

      super.merge('provider' => 'zoho', 'region' => 'sa', 'client' => '1000.DEMO', 'domains' => ['example.com'], 'on' => true, 'tested' => Time.now.to_i, saved: true, fits: Current.account.users.count, others: [])
    end
  end

  # ---- the call centre page: invented calls (app/services/midyaf_demo_calls.rb), the telephone company is never asked
  module Calls
    def key
      MidyafDemo.on?(Current.account) ? 'demo' : super
    end

    def calls(from, to, **more)
      MidyafDemo.on?(Current.account) ? MidyafDemoCalls.new(Current.account).calls(from, to) : super
    end

    def report(name, from, to, queue: nil, page: 1, **more)
      MidyafDemo.on?(Current.account) ? MidyafDemoCalls.new(Current.account).report(name, from, to, queue, page) : super
    end

    def get(...)
      raise MidyafBevatel::Failed, 'unreachable' if MidyafDemo.on?(Current.account)

      super
    end
  end

  # ---- Google reviews: invented ones in the demo hotel; an answer stays here
  module Reviews
    def call(account_id, ...)
      raise MidyafReviews::Failed, 'google' if MidyafDemo.on?(account_id)

      super
    end

    def sync(account_id)
      MidyafDemo.on?(account_id) ? 0 : super
    end

    def settings(account_id)
      MidyafDemo.on?(account_id) ? super.merge('last' => 6.minutes.ago.to_i) : super
    end

    def answer(message)
      return super unless MidyafDemo.on?(message.account_id)
      return unless message.outgoing? && !message.private? && message.sender.is_a?(User)

      replaced(message.conversation, except: message.id)
      mark(message, { 'state' => 'APPROVED', 'at' => Time.now.to_i }, { status: :delivered, external_error: nil })
    end

    def take_back(message)
      super unless MidyafDemo.on?(message.account_id)
    end
  end

  module ReviewsPage
    private

    def state
      MidyafDemo.on?(Current.account) ? super.merge(client: { saved: true, mine: false, id: nil }) : super
    end
  end

  # ---- text messages: connected to an invented account, everything "arrives" and nothing leaves (settings are refused by the page's own controller)
  module Texts
    SET = { 'provider' => 'taqnyat', 'key' => 'demo', 'sender' => 'HOTEL', 'ad' => 'HOTEL-AD', 'on' => true, 'backup' => true, 'thanks' => true, 'remind' => { 'on' => true, 'days' => 1, 'hour' => 11 } }.freeze

    def settings(account = nil)
      id = MidyafAccount.id(account)
      MidyafDemo.on?(id) ? SET.merge('name' => MidyafDemoHotel::SMS_NAME) : super
    end

    def look(fresh: false)
      return super unless MidyafDemo.on?(Current.account)

      { balance: 1846.5, currency: 'SAR', ends: 7.months.from_now.to_date.iso8601, at: Time.now.to_i, senders: [{ name: 'HOTEL', ok: true }, { name: 'HOTEL-AD', ok: true }] }
    end

    def hand_over(set, data)
      return super unless MidyafDemo.on?(Current.account)

      { 'ref' => "demo-#{SecureRandom.hex(6)}", 'state' => 'delivered', 'done' => Time.now.to_i }
    end

    def call(...)
      raise MidyafSms::Failed, 'off' if MidyafDemo.on?(Current.account)

      super
    end
  end

  # whoever leaves the real hotel (or is no administrator there any more) leaves its demo hotel in the same moment
  module Member
    def self.prepended(base)
      base.after_destroy { MidyafDemo.shut_out(account_id, user_id) }
      base.after_update { MidyafDemo.shut_out(account_id, user_id) if saved_change_to_role? && agent? }
    end
  end

  def shut_out(account_id, user_id)
    demo = all.key(account_id) or return
    AccountUser.where(account_id: demo, user_id: user_id).delete_all
  end
end

class MidyafDemoJob < ActiveJob::Base
  queue_as :high

  def perform(id)
    Account.find_by(id: id)&.then { |account| MidyafDemo.make(account) }
  end
end

ActiveSupport.on_load(:action_mailer) { register_interceptor(MidyafDemo::NoMail) }

Rails.application.config.to_prepare do
  [Api::V1::Accounts::BaseController, Api::V1::AccountsController].each do |c|
    next if c < MidyafDemo::Guard

    c.include(MidyafDemo::Guard)
    c.before_action(:midyaf_demo_guard)
  end
  SendReplyJob.prepend(MidyafDemo::NoReply)
  [Channels::Whatsapp::TemplatesSyncJob, Channels::Whatsapp::HealthSyncJob].each { |j| j.prepend(MidyafDemo::NoChannelJob) }
  AccountUser.prepend(MidyafDemo::Member) unless AccountUser < MidyafDemo::Member
  MidyafRules.singleton_class.prepend(MidyafDemo::NoRules)
  MidyafChannelStatus.singleton_class.prepend(MidyafDemo::Channels)
  MidyafLook.singleton_class.prepend(MidyafDemo::Look)
  MidyafBevatel.singleton_class.prepend(MidyafDemo::Calls)
  MidyafReviews.singleton_class.prepend(MidyafDemo::Reviews)
  MidyafSms.singleton_class.prepend(MidyafDemo::Texts)
  Api::V1::Accounts::MidyafReviewsController.prepend(MidyafDemo::ReviewsPage)
  Api::V1::Accounts::MidyafMeetController.prepend(MidyafDemo::MeetPage)
  Api::V1::Accounts::MidyafMailboxController.prepend(MidyafDemo::MailPage)
  Api::V1::Accounts::MidyafSigninController.prepend(MidyafDemo::SigninPage)
end

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_demo', to: 'api/v1/accounts/midyaf_demo#show'
    post 'midyaf_demo', to: 'api/v1/accounts/midyaf_demo#create'
    delete 'midyaf_demo', to: 'api/v1/accounts/midyaf_demo#destroy'
  end
end
