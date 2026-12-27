# frozen_string_literal: true

# Midyaf: the e-mails this system sends to its own staff (owner, 25 Dec 2026: "this mix is very bad ui/ux" and "add all chatwoot system relevant emails
# to «بوابة الفنادق» so that they appear only in it"). Our own code. Mails to guests (ConversationReplyMailer) are not touched.
#   1. Sender: every one of these mails comes from «بوابة الفنادق» / "Hotels Portal", at the address the system always had. That name is also how
#      «بريدي» knows them (midyaf_mailbox.rb): there they have a folder of their own and stay out of the inbox and the sent mails.
#   2. The notices about chats and tickets are written here: one language, the person's own, right to left or left to right as a whole. Only the words of the
#      guest keep the direction of their own language, inside their box.
#   3. The name at the foot is the company's, not Chatwoot's: Chatwoot puts its own name back into the settings every night (docs/SETUP_LOG.md), so it is read from
#      the sender (MAILER_SENDER_EMAIL) and, on Arabic mails, from the name of the account. Nothing about a client is written here.
module MidyafMails
  NAME = { 'ar' => 'بوابة الفنادق', 'en' => 'Hotels Portal' }.freeze
  FONT = "'IBM Plex Sans Arabic','Segoe UI',Tahoma,Arial,sans-serif"
  ARABIC = /[\u0590-\u08ff\ufb1d-\ufefc]/
  # what happened: about a chat, about a ticket (Arabic, English)
  WORDS = {
    'conversation_assignment' => [['أُسندت إليك محادثة', 'A chat was assigned to you'], ['أُسندت إليك تذكرة', 'A ticket was assigned to you']],
    'conversation_creation' => [['محادثة جديدة', 'New chat'], ['تذكرة جديدة', 'New ticket']],
    'conversation_mention' => [['ذُكر اسمك في محادثة', 'You were mentioned in a chat'], ['ذُكر اسمك في تذكرة', 'You were mentioned in a ticket']],
    'assigned_conversation_new_message' => [['رسالة جديدة في محادثة مسندة إليك', 'New message in your chat'], ['رد جديد في تذكرة مسندة إليك', 'New reply in your ticket']],
    'participating_conversation_new_message' => [['رسالة جديدة في محادثة تتابعها', 'New message in a chat you follow'], ['رد جديد في تذكرة تتابعها', 'New reply in a ticket you follow']],
    'sla_missed_first_response' => [['تأخر الرد الأول على محادثة', 'The first reply is late'], ['تأخر الرد الأول على تذكرة', 'The first reply to a ticket is late']],
    'sla_missed_next_response' => [['تأخر الرد على محادثة', 'A reply is late'], ['تأخر الرد على تذكرة', 'A reply to a ticket is late']],
    'sla_missed_resolution' => [['محادثة لم تنتهِ في وقتها', 'A chat is overdue'], ['تذكرة لم تنتهِ في وقتها', 'A ticket is overdue']],
    'voice_call_missed' => [['مكالمة فائتة', 'Missed call'], ['مكالمة فائتة', 'Missed call']]
  }.freeze
  CHANNEL = { 'Channel::Whatsapp' => %w[واتساب WhatsApp], 'Channel::FacebookPage' => %w[فيسبوك Facebook], 'Channel::Instagram' => %w[إنستغرام Instagram], 'Channel::Tiktok' => ['تيك توك', 'TikTok'],
              'Channel::Email' => ['البريد الإلكتروني', 'E-mail'], 'Channel::WebWidget' => %w[الموقع Website], 'Channel::Sms' => ['رسائل SMS', 'SMS'] }.freeze
  # the subjects Chatwoot gave these mails before they had a sender's name of their own
  OLD = /\[ID - \d+\]|\AThis email has been sent via automation rule|\AYour (Slack|Dialogflow|OpenAI) integration|\AYour (Facebook page|Instagram|TikTok|Whatsapp) connection|\AYour email inbox has been disconnected|\AYour Chatwoot account|\AContact (Import|Export)|contacts? export file/i

  # copies of a ticket or a chat (ConversationReplyMailer): "Name from Channel" at the system's address, with one of these subjects (owner, 25 Dec 2026: the inbox still showed them)
  COPY = /\ANew Ticket \((T-|#)|\A\[#\d+\] /
  COPY_NAME = /\S (من|from) \S/

  module_function

  def sender
    Mail::Address.new(ENV.fetch('MAILER_SENDER_EMAIL', ''))
  rescue Mail::Field::ParseError
    Mail::Address.new('')
  end

  def address
    @address ||= sender.address.to_s.downcase
  end

  def from(lang)
    mail = Mail::Address.new(address)
    mail.display_name = NAME[lang] || NAME['en']
    mail.format
  end

  def brand(account = nil, lang = 'en')
    white = account && defined?(MidyafLook) ? MidyafLook.brand_of(account.id) : {} # the name set on the page «شكل النظام»
    return white[lang] || white.values_at('ar', 'en').compact.first if white['ar'] || white['en']

    own = account&.name.to_s
    return own if lang == 'ar' && own.match?(ARABIC)

    sender.display_name.presence || own.presence || NAME[lang]
  end

  def old_subjects
    @old_subjects ||= %w[confirmation_instructions reset_password_instructions unlock_instructions password_change email_changed].product(%i[ar en]).filter_map do |key, lang|
      I18n.t("devise.mailer.#{key}.subject", locale: lang, default: nil)&.downcase
    end
  end

  # is this one of the system's own mails? (a mail as «بريدي» gets it from the mail provider)
  def ours?(mail, name, subject)
    return false if address.empty? || mail.to_s.downcase.exclude?(address)
    return true if NAME.value?(name) || (subject.to_s.match?(COPY) && name.to_s.match?(COPY_NAME))

    name.to_s.casecmp?(sender.display_name.to_s) && (subject.to_s.match?(OLD) || old_subjects.include?(subject.to_s.strip.downcase))
  end

  # the links in a mail lead to the company's own address (page «شكل النظام»), once it was seen working
  def home(mail, account)
    common = ENV.fetch('FRONTEND_URL', '').chomp('/')
    own = account && MidyafLook.address(account.id)
    return if common.empty? || own.blank? || own == common

    ([mail] + mail.all_parts.to_a).each do |part|
      next if part.multipart? || part.attachment? || !part.content_type.to_s.match?(%r{\Atext/})

      text = part.body.decoded.dup.force_encoding('UTF-8')
      part.body = text.gsub(%r{#{Regexp.escape(common)}(?=[/"'?\s<]|\z)}, own) if text.include?(common)
    end
  rescue StandardError => e
    Rails.logger.error("midyaf_mails: #{e.class} #{e.message.to_s.first(200)}")
  end

  # ---- a notice about a chat or a ticket
  def lang(user, account)
    (user.ui_settings || {})['locale'].presence.then { |x| x || account&.locale || 'ar' }.to_s.start_with?('ar') ? 'ar' : 'en'
  end

  def way(text)
    arabic = text.to_s.scan(ARABIC).size
    arabic > text.to_s.scan(/[A-Za-z\u00c0-\u024f]/).size * 0.6 ? 'rtl' : 'ltr'
  end

  def side(dir)
    dir == 'rtl' ? 'right' : 'left'
  end

  def h(text)
    ERB::Util.html_escape(text.to_s)
  end

  # plain words of a message: names instead of mention links, no signs of formatting
  def plain(content)
    text = content.to_s.gsub(%r{\[(@[^\]]+)\]\(mention://[^)]*\)}, '\1').gsub(/!?\[([^\]]*)\]\((https?:[^)\s]+)[^)]*\)/, '\1').gsub(/<[^>\n]{1,300}>/, ' ')
    text.gsub(/^\s{0,3}#+\s*/, '').gsub(/(\*\*|__|~~|`)/, '').gsub(/(?<!\w)\*(\S[^*\n]*)\*(?!\w)/, '\1').gsub(/\\$/, '').gsub(/\n{3,}/, "\n\n").strip.truncate(700)
  end

  def said(message, lang)
    text = plain(message.content)
    files = message.attachments.size
    text = [text, files.positive? ? (lang == 'ar' ? "(#{files == 1 ? 'مع ملف مرفق' : 'مع ملفات مرفقة'})" : "(with #{files == 1 ? 'a file' : 'files'})") : nil].compact_blank.join("\n") if files.positive?
    who = message.sender
    name = who.is_a?(Contact) ? who.name : who.try(:available_name) || who.try(:name)
    [name.presence || (lang == 'ar' ? 'رد تلقائي' : 'Automatic reply'), text]
  end

  # the last words of the chat; where only notes exist (forms of the website), the last note
  def messages(chat, mention)
    return [mention] if mention

    list = chat.messages.where(message_type: %i[incoming outgoing]).reorder(created_at: :desc)
    (list.where(private: false).limit(2).to_a.presence || list.limit(1).to_a).reverse
  end

  def notice(kind, chat, person, mention: nil, link: nil, settings: nil)
    lang = lang(person, chat.account)
    I18n.with_locale(I18n.available_locales.include?(lang.to_sym) ? lang : I18n.default_locale) do
      own = chat.custom_attributes || {}
      ticket = own['ticket_number'].presence
      at = lang == 'ar' ? 0 : 1
      title = WORDS.fetch(kind)[ticket ? 1 : 0][at]
      guest = chat.contact&.name.to_s
      about = ticket ? own['ticket_subject'].presence || guest : guest
      number = ticket || "##{chat.display_id}"
      facts = if ticket
                [[%w[الموضوع Subject], about], [%w[مقدم\ الطلب Asked\ by], guest], [%w[رقم\ التذكرة Ticket], number]]
              else
                [[%w[من From], guest], [%w[القناة Channel], CHANNEL.dig(chat.inbox&.channel_type, at) || chat.inbox&.name], [%w[رقم\ المحادثة Chat], number]]
              end
      { subject: "#{title}: #{[about.presence, number].compact.join(' · ')}".truncate(180), from: from(lang),
        html: page(lang, title, facts.map { |k, v| [k[at], v] }.reject { |_, v| v.blank? }, messages(chat, mention).map { |m| said(m, lang) }.reject { |_, t| t.blank? }, brand(chat.account, lang),
                   button: [lang == 'ar' ? (ticket ? 'افتح التذكرة' : 'افتح المحادثة') : (ticket ? 'Open the ticket' : 'Open the chat'), link], settings: settings) }
    end
  end

  # tables and styles on every tag: that is what mail programs understand
  def page(lang, title, facts, words, brand, button:, settings:)
    dir = lang == 'ar' ? 'rtl' : 'ltr'
    side = side(dir)
    cell = "font-family:#{FONT};text-align:#{side};"
    rows = facts.map { |k, v| %(<tr><td style="#{cell}padding:5px 0;padding-#{dir == 'rtl' ? 'left' : 'right'}:18px;font-size:14px;line-height:22px;color:#60646c;white-space:nowrap;vertical-align:top">#{h(k)}</td><td width="100%" style="#{cell}padding:5px 0;font-size:14px;line-height:22px;color:#1c2024"><bdi>#{h(v)}</bdi></td></tr>) }.join
    said = words.map do |who, text|
      d = way(text)
      %(<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin-top:14px"><tr><td style="#{cell}padding:0 2px 5px;font-size:13px;line-height:20px;color:#60646c"><bdi>#{h(who)}</bdi></td></tr>) +
        %(<tr><td dir="#{d}" bgcolor="#f4f5f7" style="font-family:#{FONT};text-align:#{side(d)};padding:14px 16px;border-radius:12px;background-color:#f4f5f7;font-size:15px;line-height:25px;color:#1c2024">#{h(text).gsub(/\r?\n/, '<br>')}</td></tr></table>)
    end.join
    why = lang == 'ar' ? "وصلك هذا البريد من نظام المحادثات والتذاكر في #{brand}." : "This e-mail comes from the chat and ticket system of #{brand}."
    tune = lang == 'ar' ? 'اختر ما يصلك بالبريد' : 'Choose what you get by e-mail'
    <<~HTML
      <!DOCTYPE html>
      <html lang="#{lang}" dir="#{dir}"><head><meta http-equiv="Content-Type" content="text/html; charset=UTF-8"><meta name="viewport" content="width=device-width"><title>#{h(title)}</title></head>
      <body dir="#{dir}" bgcolor="#eef0f3" style="margin:0;padding:0;background-color:#eef0f3">
      <table role="presentation" dir="#{dir}" width="100%" cellpadding="0" cellspacing="0" bgcolor="#eef0f3" style="background-color:#eef0f3"><tr><td align="center" style="padding:28px 14px">
      <table role="presentation" dir="#{dir}" width="100%" cellpadding="0" cellspacing="0" style="max-width:580px">
      <tr><td style="#{cell}padding:0 6px 12px;font-size:14px;line-height:22px;color:#60646c">#{h(NAME[lang])}</td></tr>
      <tr><td bgcolor="#ffffff" style="background-color:#ffffff;border-radius:18px;padding:26px 26px 28px">
      <h1 style="#{cell}margin:0 0 10px;font-size:20px;line-height:32px;font-weight:600;color:#1c2024">#{h(title)}</h1>
      <table role="presentation" dir="#{dir}" width="100%" cellpadding="0" cellspacing="0">#{rows}</table>
      #{said}
      #{%(<table role="presentation" dir="#{dir}" cellpadding="0" cellspacing="0" style="margin-top:22px"><tr><td bgcolor="#1a6fe0" style="border-radius:99px;background-color:#1a6fe0"><a href="#{h(button[1])}" style="display:inline-block;padding:11px 26px;font-family:#{FONT};font-size:15px;line-height:22px;font-weight:500;color:#ffffff;text-decoration:none">#{h(button[0])}</a></td></tr></table>) if button[1].present?}
      </td></tr>
      <tr><td style="#{cell}padding:16px 6px 0;font-size:13px;line-height:21px;color:#60646c">#{h(why)}#{%(<br><a href="#{h(settings)}" style="color:#1a6fe0;text-decoration:none">#{h(tune)}</a>) if settings.present?}</td></tr>
      </table></td></tr></table></body></html>
    HTML
  end

  # every mail of the system to its own people: the sender's name, and the company's name inside
  module Every
    def mail(headers = {}, &block)
      from = headers[:from] || headers['from']
      if !is_a?(ConversationReplyMailer) && MidyafMails.address.present? && (from.blank? || from.to_s.downcase.include?(MidyafMails.address))
        headers = headers.to_h.symbolize_keys.merge(from: @midyaf_from || MidyafMails.from('en'))
      end
      made = super(headers, &block)
      MidyafMails.home(made, midyaf_account) unless is_a?(ConversationReplyMailer)
      made
    end

    private

    # the company this mail is about; a person's own mail (new password) counts when they belong to one company only
    def midyaf_account
      about = @conversation&.account || @account || Current.account
      return about if about

      ids = AccountUser.where(user_id: @resource.id).limit(2).pluck(:account_id) if @resource.is_a?(User)
      Account.find_by(id: ids.first) if ids&.one?
    end

    def liquid_locals
      super.merge(global_config: { 'BRAND_NAME' => MidyafMails.brand(midyaf_account), 'BRAND_URL' => ENV.fetch('FRONTEND_URL', '') })
    end
  end

  module Notices
    private

    def send_mail_with_liquid(*args)
      made = begin
        MidyafMails.notice(action_name.to_s, @conversation, @agent, mention: (@message if action_name.to_s == 'conversation_mention'), link: @action_url,
                                                                       settings: "#{app_account_url(@conversation.account_id)}/profile/settings")
      rescue StandardError => e
        Rails.logger.error("midyaf_mails: #{e.class} #{e.message.to_s.first(200)}")
        nil
      end
      return super unless made

      @midyaf_from = made[:from]
      mail(to: args.first[:to], subject: made[:subject]) { |format| format.html { render html: made[:html].html_safe, layout: false } } # rubocop:disable Rails/OutputSafety
    end
  end
end

Rails.application.config.to_prepare do
  ApplicationMailer.prepend(MidyafMails::Every) unless ApplicationMailer.ancestors.include?(MidyafMails::Every)
  notices = AgentNotifications::ConversationNotificationsMailer
  notices.prepend(MidyafMails::Notices) unless notices.ancestors.include?(MidyafMails::Notices)
end
