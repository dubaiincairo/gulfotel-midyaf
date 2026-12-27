# frozen_string_literal: true

# TEST COPY ONLY: an invented hotel group on top of base.rb, so every page has something to show. Never put a real guest, employee or number here.
#   SAMPLE_PASSWORD=… OUT=/out rails runner - < sample.rb      stops when the hotel is already there
abort 'sample: only for a test copy' unless ENV['MIDYAF_TEST'] == 'yes'
account = Account.order(:id).first
if account.inboxes.exists?(name: 'واتساب الحجوزات')
  puts 'sample hotel already there'
  exit
end
# nothing here may call WhatsApp, Meta or a mail server
{ Channel::Whatsapp => %i[setup_webhooks teardown_webhooks sync_templates], Channel::FacebookPage => %i[subscribe unsubscribe], Channel::Instagram => %i[subscribe unsubscribe] }
  .each { |model, names| names.each { |m| model.define_method(m) { |*, **| true } } }
ActiveJob::Base.queue_adapter = :inline if ENV['SAMPLE_INLINE']

rules = JSON.parse(File.read(ENV.fetch('SAMPLE_RULES', '/setup/sample-rules.json')))
host = URI(ENV.fetch('FRONTEND_URL')).host
host = 'example.com' unless host.match?(/[a-z]/)
people = [['khalid', 'Khalid Almutairi', 'خالد المطيري', :administrator, 'digital'], ['noura', 'Noura Alsalem', 'نورة السالم', :administrator, 'online'],
          ['omar', 'Omar Alnasser', 'عمر الناصر', :administrator, 'ceo'], ['majed', 'Majed Alshehri', 'ماجد الشهري', :agent, 'finance'],
          ['faisal', 'Faisal Alqahtani', 'فيصل القحطاني', :agent, 'branch_manager'], ['reem', 'Reem Alotaibi', 'ريم العتيبي', :agent, 'reception'],
          ['yousef', 'Yousef Hamdan', 'يوسف حمدان', :agent, 'reception'], ['lama', 'Lama Alzahrani', 'لمى الزهراني', :agent, 'reception']]
staff = people.to_h do |key, en, ar, role, _|
  user = User.new(name: ar, email: "#{key}@#{host}", password: ENV.fetch('SAMPLE_PASSWORD'), ui_settings: { 'locale' => 'ar' }, custom_attributes: { 'name_ar' => ar, 'name_en' => en })
  user.skip_confirmation!
  user.save!
  AccountUser.create!(account: account, user: user, role: role, active_at: Time.current)
  [key, user]
end

branches = { 'nakheel' => 'النخيل', 'yasmin' => 'الياسمين', 'murjan' => 'المرجان', 'fayrouz' => 'الفيروز' }
teams = branches.keys.zip([%w[faisal reem], %w[reem], %w[yousef], %w[lama yousef]]).to_h { |k, who| [k, [Team.create!(account: account, name: k), who]] }
teams['web'] = [Team.create!(account: account, name: 'website & email'), %w[noura khalid]]
teams['corporate'] = [Team.create!(account: account, name: 'corporate contracts'), %w[noura]]
teams['agents'] = [Team.create!(account: account, name: 'travel agents'), %w[noura]]
teams.transform_values! { |team, who| team.add_members(who.map { |w| staff[w].id }); team }
%w[#1f93ff #8e44ad #d35400 #c0392b].zip(branches.values) { |c, t| account.labels.create!(title: t, color: c, show_on_sidebar: true) }

wa = Channel::Whatsapp.new(account: account, phone_number: '+966500000001', provider: 'whatsapp_cloud',
                           provider_config: { 'phone_number_id' => '1', 'business_account_id' => '1', 'api_key' => 'sample', 'webhook_verify_token' => 'sample' })
wa.save!(validate: false)
channels = {
  wa: ['واتساب الحجوزات', wa],
  fb: ['فيسبوك', Channel::FacebookPage.create!(account: account, page_id: '1', user_access_token: 'sample', page_access_token: 'sample')],
  ig: ['إنستغرام', Channel::Instagram.create!(account: account, instagram_id: '1', access_token: 'sample', expires_at: 1.year.from_now)],
  mail: ['البريد', Channel::Email.create!(account: account, email: 'info@example.com')]
}.transform_values { |name, channel| account.inboxes.create!(name: name, channel: channel, enable_auto_assignment: false) }
channels[:site] = account.inboxes.find_by!(name: 'Website agents')
(channels.values + account.inboxes.where(name: 'Internal Tickets')).each { |i| staff.each_value { |u| InboxMember.find_or_create_by!(inbox: i, user: u) } }
menu = AgentBot.find_by!(account: account, name: 'Midyaf Menu Bot')
%i[wa fb ig].each { |k| AgentBotInbox.create!(inbox: channels[k], agent_bot: menu) }
{ 'ترحيب' => 'أهلاً بك في الواحة، كيف نقدر نخدمك؟', 'موعد' => 'الدخول من الثالثة عصراً، والخروج حتى الثانية عشرة ظهراً.', 'شكر' => 'شكراً لتواصلك معنا، ونسعد بخدمتك دائماً.',
  'موقف' => 'مواقف السيارات مجانية لضيوف الفندق.' }.each { |code, text| account.canned_responses.create!(short_code: code, content: text) }

# ---- guests. [name, channel, branch, person, status, label, [who, text]...]; the minutes are spread below
talks = [
  ['عبدالله السالم', :wa, 'nakheel', 'reem', :open, nil, [[:g, 'السلام عليكم، أبغى غرفة لليلتين من يوم الخميس'], [:s, 'وعليكم السلام، حياك الله. كم عدد الضيوف؟'], [:g, 'اثنين كبار وطفل'], [:s, 'متوفرة غرفة ثلاثية مع الإفطار. أثبّت لك الحجز؟'], [:g, 'نعم الله يعطيك العافية']]],
  ['هند العتيبي', :wa, 'yasmin', 'reem', :open, 'مهم', [[:g, 'التكييف في غرفتي ما يبرد'], [:s, 'نعتذر منك، أرسلنا الفني الآن. كم رقم الغرفة؟'], [:g, '214']]],
  ['James Carter', :site, nil, 'noura', :open, 'موقع-محادثة', [[:g, 'Hello, is there parking at the hotel?'], [:s, 'Hello James. Yes, parking is free for our guests.'], [:g, 'Great, and what time is check-in?']]],
  ['فهد الدوسري', :wa, nil, nil, :pending, nil, [[:g, 'مساء الخير، عندكم غرف متصلة للعوائل؟']]],
  ['ريم الحربي', :ig, nil, nil, :pending, nil, [[:g, 'كم سعر الغرفة نهاية الأسبوع؟']]],
  ['ماهر الشهراني', :wa, 'murjan', 'yousef', :open, nil, [[:g, 'الإفطار اليوم كان متأخر وما لقينا مكان'], [:s, 'نأسف لذلك، نراجع الأمر مع المطعم ونرجع لك اليوم']]],
  ['لينا القحطاني', :mail, 'web', 'noura', :snoozed, nil, [[:g, 'أحتاج عرض سعر لعشر غرف لمدة أسبوع'], [:s, 'أكيد، نجهز العرض ونرسله لك']]],
  ['Maria Santos', :fb, 'fayrouz', 'lama', :open, nil, [[:g, 'Can I leave my bags after check-out?'], [:s, 'Of course, we keep them at the front desk until midnight.'], [:g, 'Thank you!']]],
  ['سلمان الغامدي', :wa, 'fayrouz', 'lama', :open, 'دفع', [[:g, 'ممكن فاتورة الإقامة باسم الشركة؟'], [:s, 'تم، أرسلناها على بريدك'], [:g, 'وصلت شكراً']]],
  ['نواف الرشيد', :site, 'web', 'khalid', :open, 'موقع-توظيف', [[:g, 'السلام عليكم، هل عندكم وظائف استقبال؟']]],
  ['Emma Wilson', :mail, 'web', nil, :open, nil, [[:g, 'Hello, I would like to change my booking from two nights to three nights. Is that possible?']]],
  ['أحمد باوزير', :wa, 'nakheel', nil, :open, nil, [[:g, 'فيه غرفة الليلة لشخصين؟']]]
]
names = %w[سعد نايف تركي بدر راكان مشعل عادل حسن علي وليد منى سمر دانة غادة أمل جود شهد لولوة هيا رنا]
120.times { |i| k = branches.keys[(i * 7) % 4]
  talks << ["#{names[i % 20]} #{%w[الأحمد الخالد العلي الحسن السعيد الراشد][i % 6]}", %i[wa wa wa ig fb site][i % 6], k, { 'nakheel' => 'reem', 'yasmin' => 'reem', 'murjan' => 'yousef', 'fayrouz' => 'lama' }[k], :resolved, nil,
            [[:g, ['كم سعر الليلة؟', 'هل يوجد إفطار؟', 'أبغى أمدد ليلة', 'وين موقعكم؟', 'عندكم توصيل من المطار؟'][i % 5]], [:s, 'حياك الله، تم الرد على طلبك.'], [:g, 'شكراً لكم']]] }
final = {}
event = lambda do |chat, name, from, to, user|
  ReportingEvent.create!(account_id: account.id, name: name, value: to - from, value_in_business_hours: to - from, inbox_id: chat.inbox_id, user_id: user&.id,
                         conversation_id: chat.id, event_start_time: from, event_end_time: to, created_at: to, updated_at: to)
end
ActiveRecord::Base.logger = nil
Conversation.skip_callback(:commit, :after, :notify_conversation_creation, raise: false) # the bot must not answer while the old chats are written
talks.each_with_index do |(name, channel, branch, person, status, label, lines), i|
  inbox = channels[channel]
  phone = format('+96650%07d', i + 1)
  contact = account.contacts.create!(name: name, phone_number: (phone if channel == :wa), email: ("guest#{i + 1}@example.com" if channel == :mail))
  link = ContactInbox.create!(contact: contact, inbox: inbox, source_id: { wa: phone.delete('+'), mail: contact.email }[channel] || (channel == :site ? SecureRandom.uuid : (10_000 + i).to_s))
  last = status == :resolved ? ((i * 6.1) + 40).hours.ago : ((i * 9) + 4).minutes.ago
  first = last - (lines.size * 7).minutes
  who = person && staff[person]
  chat = Conversation.create!(account: account, inbox: inbox, contact: contact, contact_inbox: link, team: branch && teams[branch], assignee: who, created_at: first)
  at = lines.each_index.map { |n| first + ((n + 1) * 7).minutes }
  lines.each_with_index do |(from, text), n|
    row = { conversation_id: chat.id, account_id: account.id, inbox_id: inbox.id, content: text, processed_message_content: text, message_type: from == :g ? 0 : 1, status: from == :g ? 0 : 2,
            content_type: 0, content_attributes: {}, additional_attributes: {}, sender_type: from == :g ? 'Contact' : 'User', sender_id: from == :g ? contact.id : (who || staff['noura']).id, created_at: at[n], updated_at: at[n] }
    Message.insert!(row)
  end
  chat.update_labels([(branches[branch]), label].compact)
  if lines.any? { |x| x[0] == :s }
    event.call(chat, 'first_response', first, first + (3 + (i % 9)).minutes, who)
    event.call(chat, 'reply_time', first, first + (4 + (i % 9)).minutes, who)
  end
  event.call(chat, 'conversation_resolved', first, last, who) if status == :resolved
  final[chat.id] = { status: Conversation.statuses[status], created_at: first, last_activity_at: last, first_reply_created_at: (first + 5.minutes if lines.any? { |x| x[0] == :s }),
                     waiting_since: (last if lines.last[0] == :g && status != :resolved), agent_last_seen_at: (status == :resolved ? last : nil), snoozed_until: (1.day.from_now if status == :snoozed) }
end
final.each { |id, row| Conversation.where(id: id).update_all(row) }

chat = MidyafColleagues.open_chat(account, staff['noura'], staff['khalid'])
chat.messages.create!(account: account, inbox: chat.inbox, message_type: :outgoing, content: 'صباح الخير خالد، هل اكتمل جدول المناوبات؟', sender: staff['noura'])
MidyafColleagues.create_group(account, staff['khalid'], 'فريق النخيل', team: teams['nakheel'].id) rescue puts("group: #{$ERROR_INFO.class}")

# ---- the first rules of the menu bot: the same as in the source, with this hotel's own numbers
keys = rules.delete('teams')
old = keys.each_with_index.to_h { |k, i| [101 + i, teams[k].id] }.merge(6 => teams['web'].id)
person = { 1 => 'khalid', 22 => 'noura', 18 => 'omar', 21 => 'majed' }.transform_values { |k| staff[k].id }
rules['on'] = true
(rules['choices'] + rules['tickets']['branches']).each { |c| c['teamId'] = old.fetch(c['teamId']) }
rules['tickets']['people'].each { |p| p['id'] = person.fetch(p['id']) }
rules['noChoice'].merge!('personId' => person[22], 'inboxIds' => [channels[:wa].id])
rules['forms']['teamId'] = teams['web'].id
rules['siteChat'].merge!('personId' => person[22], 'teamId' => teams['web'].id)
out = ENV.fetch('OUT', '/out')
File.write(File.join(out, 'first-rules.json'), JSON.pretty_generate(rules))
File.open(File.join(out, 'bot.env'), 'a') do |f|
  f.puts "TICKET_ADMIN_IDS=#{%w[khalid noura omar].map { |k| staff[k].id }.join(',')}", "TICKET_ROLES=#{people.to_h { |k, _, _, _, job| [staff[k].id, job] }.to_json}", 'FIRST_RULES_FILE=/setup/first-rules.json'
end
puts "sample hotel ready: #{staff.size} staff, #{teams.size} teams, #{account.conversations.count} chats, #{account.messages.count} messages"
