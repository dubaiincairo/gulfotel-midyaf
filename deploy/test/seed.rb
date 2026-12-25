# frozen_string_literal: true

# The invented hotel of the Midyaf test copy. Everything here is made up: never put a real guest, employee or
# phone number in this file. Safe to run again: it stops when the hotel is already there.
# Run by setup.sh: rails runner - < seed.rb
abort 'seed: this is not the test copy' unless ENV['FRONTEND_URL'] == 'https://test.midyaf.gulfotel.online'

# A fresh installation leaves its "create the first administrator" page open to whoever finds it. Close it.
Redis::Alfred.delete(Redis::Alfred::CHATWOOT_INSTALLATION_ONBOARDING)

HOTEL = 'فندق الواحة (تجريبي)'
if Account.exists?(name: HOTEL)
  puts 'sample hotel already there'
  exit
end

DOMAIN = 'test.midyaf.gulfotel.online'
final = {} # conversation id => [status, time of the last message]
ActiveRecord::Base.transaction do
  account = Account.create!(name: HOTEL, locale: 'ar')
  staff = [['manager', 'سارة المدير', :administrator], ['reception', 'خالد الاستقبال', :agent],
           ['bookings', 'نورة الحجوزات', :agent], ['care', 'ماجد خدمة الضيوف', :agent]].to_h do |key, name, role|
    user = User.new(name: name, email: "#{key}@#{DOMAIN}", password: "#{SecureRandom.base64(24)}aA1!",
                    ui_settings: { 'locale' => 'ar' })
    user.skip_confirmation!
    user.save!
    AccountUser.create!(account: account, user: user, role: role, active_at: Time.current)
    [key, user]
  end

  channels = { whatsapp: 'واتساب (عينة)', site: 'موقع الفندق (عينة)', social: 'وسائل التواصل (عينة)' }.transform_values do |name|
    inbox = Inbox.create!(account: account, name: name, enable_auto_assignment: false, channel: Channel::Api.create!(account: account))
    staff.each_value { |user| InboxMember.create!(inbox: inbox, user: user) }
    inbox
  end

  teams = { reception: ['الاستقبال', %w[reception]], bookings: ['الحجوزات', %w[bookings]], care: ['خدمة الضيوف', %w[care reception]] }
          .transform_values do |(name, members)|
    team = Team.create!(account: account, name: name, allow_auto_assign: false)
    members.each { |key| TeamMember.create!(team: team, user: staff[key]) }
    team
  end

  { 'حجز-جديد' => '#128537', 'شكوى' => '#B3261E', 'صيانة' => '#B26A00', 'فاتورة' => '#3B5BA9' }.each do |title, color|
    Label.create!(account: account, title: title, color: color, show_on_sidebar: true)
  end
  { 'ترحيب' => 'أهلًا بك في فندق الواحة، كيف نقدر نخدمك؟', 'موعد' => 'الدخول من الثالثة عصرًا، والخروج حتى الثانية عشرة ظهرًا.',
    'شكر' => 'شكرًا لتواصلك معنا، ونسعد بخدمتك دائمًا.' }.each do |code, text|
    CannedResponse.create!(account: account, short_code: code, content: text)
  end

  # name, channel, team, person in charge, status, label, [who, text, minutes ago]...
  [
    ['عبدالله السالم', :whatsapp, :bookings, 'bookings', :open, 'حجز-جديد', [
      [:guest, 'السلام عليكم، أبغى غرفة لليلتين من يوم الخميس', 95], [:staff, 'وعليكم السلام، حياك الله. كم عدد الضيوف؟', 90],
      [:guest, 'اثنين كبار وطفل', 88], [:staff, 'متوفرة غرفة ثلاثية مع الإفطار، سعر الليلة ⃁ 420. أثبت لك الحجز؟', 80], [:guest, 'نعم الله يعطيك العافية', 12]]],
    ['هند العتيبي', :whatsapp, :care, 'care', :open, 'صيانة', [
      [:guest, 'التكييف في غرفتي ما يبرد', 40], [:staff, 'نعتذر منك، أرسلنا الفني الآن. كم رقم الغرفة؟', 37], [:guest, '214', 36]]],
    ['James Carter', :site, :reception, 'reception', :open, nil, [
      [:guest, 'Hello, is there parking at the hotel?', 130], [:staff, 'Hello James. Yes, parking is free for our guests.', 125], [:guest, 'Great, and what time is check-in?', 9]]],
    ['فهد الدوسري', :whatsapp, nil, nil, :open, nil, [[:guest, 'مساء الخير، عندكم غرف متصلة للعوائل؟', 6]]],
    ['ريم الحربي', :social, nil, nil, :open, nil, [[:guest, 'كم سعر الغرفة نهاية الأسبوع؟', 22]]],
    ['ماهر الشهري', :whatsapp, :care, 'care', :pending, 'شكوى', [
      [:guest, 'الإفطار اليوم كان متأخر وما لقينا مكان', 300], [:staff, 'نأسف لذلك، نراجع الأمر مع المطعم ونرجع لك اليوم', 290]]],
    ['لينا القحطاني', :site, :bookings, 'bookings', :snoozed, 'حجز-جديد', [
      [:guest, 'أحتاج عرض سعر لعشر غرف لمدة أسبوع', 1500], [:staff, 'أكيد، نجهز العرض ونرسله لك', 1480]]],
    ['Maria Santos', :social, :reception, 'reception', :resolved, nil, [
      [:guest, 'Can I leave my bags after check-out?', 2900], [:staff, 'Of course, we keep them at the front desk until midnight.', 2890], [:guest, 'Thank you!', 2885]]],
    ['سلمان الغامدي', :whatsapp, :reception, 'reception', :resolved, 'فاتورة', [
      [:guest, 'ممكن فاتورة الإقامة باسم الشركة؟', 4400], [:staff, 'تم، أرسلناها على بريدك', 4350], [:guest, 'وصلت شكرًا', 4340]]]
  ].each_with_index do |(name, channel, team, person, status, label, messages), i|
    inbox = channels[channel]
    contact = Contact.create!(account: account, name: name, phone_number: format('+9665000000%02d', i + 1))
    link = ContactInbox.create!(contact: contact, inbox: inbox, source_id: SecureRandom.uuid)
    chat = Conversation.create!(account: account, inbox: inbox, contact: contact, contact_inbox: link,
                                team: team && teams[team], assignee: person && staff[person])
    messages.each do |who, text, ago|
      chat.messages.create!(account: account, inbox: inbox, content: text, created_at: ago.minutes.ago,
                            message_type: who == :guest ? :incoming : :outgoing, sender: who == :guest ? contact : staff[person])
    end
    chat.update_labels([label]) if label
    final[chat.id] = [status, messages.last.last.minutes.ago]
  end
end
# After the save, a guest's message opens its chat again, so the states come last.
final.each do |id, (status, at)|
  Conversation.find(id).update_columns(status: Conversation.statuses[status], last_activity_at: at,
                                       snoozed_until: status == :snoozed ? 1.day.from_now : nil)
end
a = Account.find_by(name: HOTEL)
puts "sample hotel ready: #{a.users.count} staff, #{a.conversations.count} chats, #{a.messages.count} messages"
