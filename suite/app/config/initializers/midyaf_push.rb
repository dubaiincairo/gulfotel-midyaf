# frozen_string_literal: true

# Midyaf (owner, 23 Dec 2026): notifications of the web app, so nobody needs the Chatwoot phone app.
# Chatwoot sends browsers only an English title ("A new message is created in conversation (#810)"). Here the notification reads like a chat
# app: who wrote, and the first words, in the person's own language. The phone app's notifications are not touched.
# POST …/midyaf_push { endpoint } sends one test notification to the asking browser. The card that asks people is in vueapp.html.erb (#sb-bell).
module MidyafPush
  WORDS = {
    'conversation_creation' => ['محادثة جديدة', 'New chat'], 'conversation_assignment' => ['محادثة أُسندت إليك', 'A chat was assigned to you'],
    'conversation_mention' => ['ذُكر اسمك في محادثة', 'You were mentioned in a chat'], 'sla_missed_first_response' => ['تأخر الرد الأول', 'First reply is late'],
    'sla_missed_next_response' => ['تأخر الرد', 'Reply is late'], 'sla_missed_resolution' => ['تأخر إنهاء المحادثة', 'Chat is overdue']
  }.freeze

  module_function

  def locale(user, account)
    (user.ui_settings || {})['locale'].presence || account&.locale || 'ar'
  end

  def text(notification)
    lang = locale(notification.user, notification.account)
    I18n.with_locale(I18n.available_locales.map(&:to_s).include?(lang) ? lang : 'en') do
      words = WORDS[notification.notification_type]
      sender, content = notification.push_message_body.to_s.split(': ', 2)
      next [words[lang == 'ar' ? 0 : 1], [sender, content].compact_blank.join(': ')] if words
      next [notification.push_message_title, ''] if content.blank?

      [sender.presence || MidyafLook.names_of(notification.account_id)['en'], content]
    end
  end

  module Message
    def push_message
      title, body = MidyafPush.text(notification)
      super.merge(title: title, body: body)
    rescue StandardError => e
      Rails.logger.error("midyaf_push: #{e.class} #{e.message}")
      super
    end
  end

  def test(user, account, endpoint)
    sub = user.notification_subscriptions.browser_push.find_by(identifier: endpoint) or return 'missing'
    arabic = locale(user, account) == 'ar'
    data = sub.subscription_attributes
    WebPush.payload_send(
      message: { title: arabic ? 'الإشعارات تعمل' : 'Notifications are on', body: arabic ? 'ستصلك رسائل الضيوف والتذاكر هنا.' : 'Guest messages and tickets will arrive here.',
                 tag: 'sb-test', url: "#{ENV.fetch('FRONTEND_URL')}/app/accounts/#{account.id}/dashboard" }.to_json,
      endpoint: data['endpoint'], p256dh: data['p256dh'], auth: data['auth'],
      vapid: { subject: ENV.fetch('FRONTEND_URL'), public_key: VapidService.public_key, private_key: VapidService.private_key },
      ssl_timeout: 5, open_timeout: 5, read_timeout: 5
    )
    'sent'
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription, WebPush::Unauthorized
    sub.destroy!
    'expired'
  rescue StandardError => e
    Rails.logger.error("midyaf_push test: #{e.class} #{e.message}")
    'failed'
  end
end

Rails.application.config.to_prepare do
  Notification::PushNotificationService.prepend(MidyafPush::Message) unless Notification::PushNotificationService < MidyafPush::Message
end

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    post 'midyaf_push', to: 'api/v1/accounts/midyaf_push#create'
  end
end
