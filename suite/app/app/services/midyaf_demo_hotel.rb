# frozen_string_literal: true

# Everything in a demo hotel (config/initializers/midyaf_demo.rb). All of it is invented: no real guest, employee, number or booking.
# Phone numbers start with +96652000, a range nobody has; e-mails end with .invalid or example.com.
# Written straight into the tables: no event, no bot, no message and no notification comes from making it.
class MidyafDemoHotel
  VERSION = '3' # another number = the demo hotels are filled again the next time somebody switches the demo on
  HOST = 'demo.midyaf.invalid'
  SMS_NAME = 'فندق الواحة'
  ZONE = 'Asia/Riyadh'
  STAFF = [['khawla', 'خولة السبيعي', 'Khawla Alsubaie', :administrator], ['mohamed', 'محمد الدوسري', 'Mohamed Aldosari', :administrator], ['ahmed', 'أحمد العتيبي', 'Ahmed Alotaibi', :agent],
           ['moustafa', 'مصطفى منصور', 'Moustafa Mansour', :agent], ['fahd', 'فهد القحطاني', 'Fahd Alqahtani', :agent], ['salma', 'سلمى الشمري', 'Salma Alshammari', :agent],
           ['mohsen', 'محسن باوزير', 'Mohsen Bawazir', :agent], ['marwan', 'مروان الحربي', 'Marwan Alharbi', :agent]].freeze
  # key, tag, city, colour, English, who works there
  BRANCHES = [['nakheel', 'النخيل', 'الرياض', '#1f93ff', 'Nakheel', %w[salma ahmed]], ['yasmin', 'الياسمين', 'الرياض', '#8e44ad', 'Yasmin', %w[fahd salma]],
              ['murjan', 'المرجان', 'جدة', '#d35400', 'Murjan', %w[marwan]], ['fayrouz', 'الفيروز', 'الخبر', '#0f9d74', 'Fayrouz', %w[mohsen moustafa]]].freeze
  TAGS = [['مهم', 8], ['دفع', 9], ['خارج-الدوام', 7]].freeze
  FIRST = { ar: %w[نورة عبدالله أسماء خالد ريم سلطان هند ماجد لطيفة يوسف مها تركي دانة بندر العنود سعود شهد ناصر غادة عبدالرحمن منيرة طلال أمل راشد جواهر حمد ليان فيصل هيا مشعل مريم حسن فاطمة علي زينب عمر ياسمين كريم],
            en: %w[James Maria Omar Priya Ahmed Sofia Daniel Aisha] }.freeze
  LAST = { ar: %w[الغامدي الزهراني المطيري الشهري العنزي السالم الراشد الرشيدي البلوي الجهني المالكي العمري الخالدي الهاجري المري النعيمي الكعبي المنصوري الصباح السيد],
           en: %w[Carter Santos Hassan Nair Khan Rossi Miller Rahman] }.freeze
  # past chats. g = guest, s = staff
  TALKS = [
    [[:g, 'السلام عليكم، كم سعر الغرفة لليلتين نهاية الأسبوع؟'], [:s, 'وعليكم السلام ورحمة الله، حياك الله. الغرفة المزدوجة 420 ريال لليلة شامل الإفطار'], [:g, 'ممتاز، احجزها لي باسمي'], [:s, 'تم الحجز، ووصلك رقم التأكيد هنا. ننتظركم'], [:g, 'الله يعطيكم العافية']],
    [[:g, 'أبغى أمدد إقامتي ليلة زيادة لو سمحتم'], [:s, 'أبشر، كم رقم الغرفة؟'], [:g, '312'], [:s, 'تم التمديد إلى الغد الساعة 12 ظهراً'], [:g, 'مشكورين']],
    [[:g, 'هل يوجد توصيل من المطار؟'], [:s, 'نعم، السيارة بـ 120 ريال وتستوعب أربعة أشخاص. متى موعد وصولكم؟'], [:g, 'بكرة الساعة 6 مساء'], [:s, 'سجلناها، والسائق يتواصل معك قبل الوصول بنصف ساعة']],
    [[:g, 'التكييف في الغرفة ضعيف'], [:s, 'نعتذر منك، أرسلنا الفني الآن'], [:g, 'وصل وصلحه، شكراً على السرعة'], [:s, 'العفو، راحتك تهمنا']],
    [[:g, 'ممكن فاتورة ضريبية باسم الشركة؟'], [:s, 'أكيد، أرسل لنا اسم الشركة والرقم الضريبي'], [:g, 'أرسلتها على البريد'], [:s, 'وصلت، والفاتورة جاهزة الآن على بريدك']],
    [[:g, 'عندكم غرف متصلة للعوائل؟'], [:s, 'نعم، جناح عائلي بغرفتين وصالة بسعر 780 ريال'], [:g, 'فيه مسبح للأطفال؟'], [:s, 'نعم، مفتوح من التاسعة صباحاً إلى العاشرة مساءً'], [:g, 'تمام نفكر ونرد عليكم']],
    [[:g, 'متى وقت الدخول والخروج؟'], [:s, 'الدخول من الثالثة عصراً والخروج حتى الثانية عشرة ظهراً'], [:g, 'ممكن دخول مبكر؟'], [:s, 'حسب التوفر، ونبلغك صباح يوم الوصول']],
    [[:g, 'نسيت شاحن الجوال في الغرفة 208'], [:s, 'وجدناه ومحفوظ عند الاستقبال'], [:g, 'أمر عليكم اليوم إن شاء الله'], [:s, 'حياك الله في أي وقت']],
    [[:g, 'أبغى ألغي حجزي ليوم الخميس'], [:s, 'تم الإلغاء بدون رسوم، ونتشرف بك في وقت آخر'], [:g, 'شكراً لتعاونكم']],
    [[:g, 'الإفطار كان رائع، شكراً لفريق المطعم'], [:s, 'يسعدنا كلامك، وسننقل شكرك للفريق']],
    [[:g, 'كم سعر قاعة الاجتماعات لثلاثين شخص؟'], [:s, 'القاعة 1,500 ريال لليوم مع القهوة والشاشة'], [:g, 'نحتاجها يوم الأحد القادم'], [:s, 'متاحة، وأرسلنا لك العرض']],
    [[:g, 'وين موقعكم بالضبط؟'], [:s, 'أرسلنا لك الموقع على الخريطة، والمواقف مجانية للضيوف'], [:g, 'وصلني، شكراً']]
  ].freeze
  ENGLISH = [
    [[:g, 'Hello, is parking free for guests?'], [:s, 'Hello and welcome. Yes, parking is free during your stay.'], [:g, 'Perfect, thank you!']],
    [[:g, 'Can I change my booking from two nights to three?'], [:s, 'Of course. The third night is SAR 390, breakfast included. Shall I confirm it?'], [:g, 'Yes please'], [:s, 'Done, the new confirmation is on its way to your e-mail.']],
    [[:g, 'Do you have a room with two single beds?'], [:s, 'Yes, our twin room is available for those dates at SAR 410 a night.'], [:g, 'Great, please book it.'], [:s, 'Booked. We look forward to welcoming you.']]
  ].freeze
  # chats of today: name, channel, branch, who (nil = nobody yet, :me = the person who looks), tag, minutes since the last line, lines
  LIVE = [
    ['خولة المنصوري', :wa, 'nakheel', :me, 'مهم', 3, [[:g, 'السلام عليكم، حجزت غرفتين لنهاية الأسبوع وأحتاج سرير أطفال'], [:s, 'وعليكم السلام أستاذة خولة، حياك الله. كم عمر الطفل؟'], [:g, 'سنة ونص'], [:g, 'وممكن تكون الغرفتين جنب بعض؟']]],
    ['فهد الراشد', :wa, 'yasmin', :me, nil, 9, [[:g, 'مساء الخير، عندكم جناح لثلاث ليالي من يوم الأحد؟']]],
    ['سلمى الكعبي', :ig, 'murjan', :me, nil, 14, [[:g, 'شفت عرض الإفطار في صفحتكم، هل يشمل الأطفال؟'], [:s, 'أهلاً سلمى، نعم الأطفال تحت ست سنوات مجاناً'], [:g, 'حلو! وكم السعر لشخصين بالغين؟']]],
    ['مروان الجهني', :wa, 'fayrouz', :me, 'دفع', 22, [[:g, 'حوّلت مبلغ الحجز، ممكن تأكدون الاستلام؟'], [:s, 'أهلاً أستاذ مروان، نراجع التحويل الآن'], [:g, 'تمام أنتظركم'], [:g, 'رقم العملية ينتهي بـ 4471']]],
    ['محمد الهاجري', :mail, 'corporate', :me, nil, 41, [[:g, "السلام عليكم\n\nنرغب في عرض سعر لعشرين غرفة لمدة أسبوع لموظفي شركتنا، مع قاعة اجتماعات ليومين.\n\nمع التحية\nمحمد الهاجري"]]],
    ['مصطفى السيد', :wa, 'nakheel', 'salma', nil, 6, [[:g, 'وصلنا المطار، السيارة وين نلاقيها؟'], [:s, 'الحمد لله على السلامة، السائق أبو أحمد ينتظرك عند بوابة 4'], [:g, 'شفته، شكراً لكم']]],
    ['محسن العمري', :fb, 'murjan', 'marwan', nil, 17, [[:g, 'هل المسبح مفتوح اليوم؟'], [:s, 'نعم حتى العاشرة مساءً'], [:g, 'وفيه وقت خاص للعوائل؟']]],
    ['أحمد الزهراني', :wa, 'fayrouz', 'mohsen', 'مهم', 28, [[:g, 'المصعد متوقف من نص ساعة وعندي والدتي كبيرة في السن'], [:s, 'نعتذر منك جداً، فريق الصيانة في الموقع ونساعد الوالدة الآن'], [:g, 'وصل الموظف وساعدنا، الله يجزاكم خير']]],
    ['James Carter', :site, 'nakheel', 'ahmed', nil, 33, [[:g, 'Hello, do you have airport pick-up tomorrow at 7 pm?'], [:s, 'Hello James, yes we do. How many guests are coming?'], [:g, 'Two adults and one child']]],
    ['نورة الخالدي', :wa, 'yasmin', 'fahd', nil, 52, [[:g, 'ممكن تأخير الخروج إلى الثالثة؟'], [:s, 'أبشري، مددنا لك الخروج إلى الثالثة بدون رسوم'], [:g, 'يعطيكم العافية ما قصرتم']]],
    ['Maria Santos', :fb, 'fayrouz', 'moustafa', nil, 65, [[:g, 'Can I leave my bags after check-out?'], [:s, 'Of course, we keep them at the front desk until midnight.'], [:g, 'Thank you!']]],
    ['عبدالله المري', :wa, nil, nil, nil, 2, [[:g, 'السلام عليكم، أبغى حجز لليلة وحدة']]],
    ['ريم الصباح', :ig, nil, nil, nil, 8, [[:g, 'مرحبا، هل عندكم فرع في الكويت؟']]],
    ['سلطان المالكي', :wa, 'nakheel', nil, 'خارج-الدوام', 74, [[:g, 'فيه غرفة الليلة لشخصين؟']]],
    ['هند النعيمي', :mail, 'corporate', 'khawla', nil, 95, [[:g, "مرحباً\n\nنود تجديد عقد الشركات للسنة القادمة، ونرجو إرسال الأسعار الجديدة.\n\nهند النعيمي"], [:s, 'أهلاً أستاذة هند، نجهز العرض ونرسله لك اليوم']]],
    ['تركي العنزي', :site, 'nakheel', 'salma', nil, 120, [[:g, 'أبغى أعرف سياسة الإلغاء'], [:s, 'الإلغاء مجاني حتى 24 ساعة قبل الوصول'], [:g, 'واضح، شكراً']]],
    ['لطيفة الرشيدي', :wa, 'murjan', 'marwan', nil, 150, [[:g, 'نحتاج ثلاث غرف متجاورة لعائلة'], [:s, 'متوفرة في الدور الثالث، أحجزها لك؟'], [:g, 'إيه احجزها الله يسعدك'], [:s, 'تم الحجز، وأرسلنا لك التأكيد']]],
    ['Priya Nair', :mail, 'yasmin', 'fahd', nil, 190, [[:g, "Hello,\n\nCould you please send me the invoice for my stay last week?\n\nKind regards\nPriya"], [:s, 'Dear Priya, the invoice is attached to this e-mail. Thank you for staying with us.'], [:g, 'Received, thank you!']]]
  ].freeze
  # subject, branch, category tag, category, priority, hours ago, state, from, to, what should be, what is, last note
  FIRST_TICKETS = 46 # so many are there from the start; the bot goes on counting after them
  TICKETS = [
    ['المكيف لا يبرد في الغرفة 305', 'nakheel', 'تصنيف-شكاوى-وتقييمات', 'شكاوى وتقييمات', :urgent, 1.4, :open, 'salma', :me, 'أن يعمل المكيف طوال الإقامة', 'الضيف يشتكي من الحرارة منذ العصر', 'الفني في الطريق'],
    ['سعر الجناح في منصة الحجز أقل من سعرنا', 'yasmin', 'تصنيف-الأسعار-والتوفر', 'الأسعار والتوفر', :high, 3.1, :open, 'fahd', 'khawla', 'أن يتطابق السعر في كل المنصات', 'المنصة تعرض 610 ريال بدل 780 ريال', 'راجعنا الربط ونحتاج تأكيد السعر'],
    ['مبلغ لم يصل من منصة الحجز', 'murjan', 'تصنيف-تحصيل-المنصات', 'تحصيل المنصات', nil, 23, :open, 'marwan', 'mohamed', 'أن يصل مبلغ الأسبوع الماضي', 'وصل 8 حجوزات من 11', nil],
    ['ضيف يطلب استرجاع مبلغ التأمين', 'fayrouz', 'تصنيف-مدفوعات-وفواتير', 'مدفوعات وفواتير', :high, 1.2, :open, 'mohsen', :me, 'إرجاع التأمين يوم الخروج', 'خرج الضيف أمس ولم يصله المبلغ', nil],
    ['تجديد شهادة الدفاع المدني', 'nakheel', 'تصنيف-جهات-حكومية', 'جهات حكومية', nil, 9, :open, 'ahmed', 'mohamed', 'التجديد قبل نهاية الشهر', 'الموعد الأول يوم الأربعاء', 'تم حجز الموعد'],
    ['حجز مكرر لنفس الضيف', 'fayrouz', 'تصنيف-الحجوزات', 'الحجوزات', nil, 5, :open, 'moustafa', 'khawla', 'حجز واحد للضيف', 'يظهر حجزان بنفس التاريخ', nil],
    ['طلب مناشف إضافية لكل الدور الثاني', 'yasmin', 'تصنيف-أخرى', 'أخرى', nil, 26, :resolved, 'fahd', 'salma', 'توفير المناشف قبل الظهر', 'الكمية ناقصة بعد الغسيل', 'وصلت الكمية'],
    ['المصعد الأيسر متوقف', 'fayrouz', 'تصنيف-شكاوى-وتقييمات', 'شكاوى وتقييمات', :urgent, 30, :resolved, 'mohsen', 'moustafa', 'أن يعمل المصعدان', 'توقف المصعد الأيسر مرتين اليوم', 'تم الإصلاح وتبديل القطعة'],
    ['ضيف لم يحضر ويطلب استرجاع المبلغ', 'murjan', 'تصنيف-عدم-حضور-وإلغاء', 'عدم حضور وإلغاء', nil, 52, :resolved, 'marwan', 'khawla', 'تطبيق سياسة الإلغاء', 'الضيف اتصل بعد موعد الوصول', 'تم الرد على الضيف'],
    ['فاتورة شركة بدون رقم ضريبي', 'nakheel', 'تصنيف-مدفوعات-وفواتير', 'مدفوعات وفواتير', nil, 75, :resolved, 'salma', 'mohamed', 'أن تحمل الفاتورة الرقم الضريبي', 'صدرت الفاتورة بدونه', 'صدرت فاتورة جديدة'],
    ['انقطاع الإنترنت في الدور الرابع', 'yasmin', 'تصنيف-أخرى', 'أخرى', :high, 98, :resolved, 'fahd', 'ahmed', 'إنترنت مستقر في كل الغرف', 'الشبكة ضعيفة من الغرفة 401 إلى 410', 'تم تبديل جهاز الشبكة'],
    ['تقييم سلبي يحتاج رداً', 'nakheel', 'تصنيف-شكاوى-وتقييمات', 'شكاوى وتقييمات', nil, 120, :resolved, 'ahmed', 'khawla', 'رد خلال يوم واحد', 'تقييم بنجمتين بسبب تأخر الدخول', 'تم الرد والتواصل مع الضيف']
  ].freeze
  # Google reviews: guest, stars, branch, days ago, text, the answer (nil = still waiting)
  REVIEWS = [
    ['أسماء العمري', 5, 'nakheel', 0.1, 'فندق نظيف وموظفون في قمة الذوق، والإفطار متنوع. أكيد نرجع لكم.', nil],
    ['فهد المطيري', 2, 'fayrouz', 0.3, 'انتظرت أربعين دقيقة عند تسجيل الدخول مع أن حجزي مؤكد.', nil],
    ['Omar Rahman', 4, 'murjan', 0.8, 'Great location near the sea and very friendly staff. The gym is a bit small.', nil],
    ['خولة الشهري', 5, 'yasmin', 1.6, 'الجناح واسع ومناسب للعائلة، وشكر خاص لموظف الاستقبال فهد.', 'شكراً لك خولة على كلماتك الجميلة. أوصلنا شكرك لفهد، ونسعد باستقبالكم مرة أخرى.'],
    ['محمد السالم', 3, 'nakheel', 2.4, 'الغرفة ممتازة لكن الإنترنت ضعيف في الدور الرابع.', 'شكراً لك محمد. عالجنا ضعف الشبكة في الدور الرابع، ونتطلع إلى زيارتك القادمة.'],
    ['Sofia Miller', 5, 'nakheel', 4, 'Spotless room, quick check-in and the best breakfast of our trip.', 'Thank you Sofia! We are happy you enjoyed your stay and the breakfast. See you again soon.'],
    ['أحمد البلوي', 5, 'murjan', 6, 'الإطلالة رائعة والخدمة سريعة.', 'شكراً لك أحمد، يسعدنا أن الإطلالة أعجبتك.'],
    ['ليان الغامدي', 4, 'fayrouz', 9, 'تجربة جميلة، وأتمنى زيادة مواقف السيارات.', 'شكراً لك ليان. ملاحظتك عن المواقف وصلت إلى إدارة الفندق.'],
    ['مصطفى حسن', 1, 'yasmin', 13, 'صوت الصيانة كان مزعجاً في الصباح.', 'نعتذر منك مصطفى. انتهت أعمال الصيانة، ونتمنى أن نعوضك في زيارة قادمة.'],
    ['سلمى الخالدي', 5, 'yasmin', 17, 'أفضل استقبال، والأطفال استمتعوا بالمسبح.', 'شكراً لك سلمى، سعداء أن الأطفال استمتعوا.']
  ].freeze
  STARS = { 'nakheel' => [4.6, 812], 'yasmin' => [4.4, 537], 'murjan' => [4.5, 694], 'fayrouz' => [4.1, 368] }.freeze
  PRIORITY = { urgent: ['عاجل', 1], high: ['مهم', 4], nil => ['عادي', 24] }.freeze

  def initialize(account)
    @account = account
  end

  # ---- made once, by the job. Safe to run again: it starts from an empty hotel
  def build
    @rng = Random.new(77)
    @now = Time.current.change(usec: 0)
    ActiveRecord::Base.transaction do
      clear
      people
      places
      channels
      rules
      rows = past + live
      write(rows)
      tickets
      colleagues
      texts
      MidyafPhone.change(@account) { |now| MidyafDemoCalls.phone(now, @staff) }
    end
    reviews # after the rest is saved: the app opens a chat again when its first message is saved, before the answer closes it
    mark
  end

  # ---- somebody switches it on: the times move up to now, and some of the chats and tickets are theirs
  def welcome(user)
    was = @account.custom_attributes['midyaf_demo_at'].to_i
    catch_up(Time.current.to_i - was) if Time.current.to_i - was > 1.hour
    AccountUser.insert_all([{ account_id: @account.id, user_id: user.id, role: 1, availability: 0, auto_offline: true, active_at: Time.current, created_at: Time.current, updated_at: Time.current }])
    AccountUser.where(account_id: @account.id, user_id: user.id).update_all(role: 1, active_at: Time.current)
    quiet(user.id)
    @account.conversations.where("additional_attributes ->> 'demo' = 'me'").reorder(nil).update_all(assignee_id: user.id) # whoever came last
    my_tickets(user)
    hello(user)
    demo_staff.each { |u| OnlineStatusTracker.set_status(@account.id, u.id, 'online') }
  end

  # two planned meetings, always in the future
  def meetings
    ids = demo_staff.to_h { |u| [u.email.split('@').first, u] }
    day = Time.current.in_time_zone(ZONE)
    soon = (day + 95.minutes).change(min: (day.min / 30) * 30)
    [['اجتماع مدراء الفروع', soon, 30, %w[khawla mohamed fahd marwan]], ['مراجعة أسعار الموسم', (day + 1.day).change(hour: 11), 45, %w[khawla mohamed]], ['تدريب موظفي الاستقبال', (day + 3.days).change(hour: 14), 60, %w[salma ahmed moustafa]]]
      .each_with_index.filter_map do |(title, at, minutes, who), i|
        by = ids[who.first] or next
        { title: title, at: at.to_i, minutes: minutes, people: who.drop(1).filter_map { |k| ids[k]&.id }, ask: false, later: false, made: at.to_i - 86_400, room: "demo-#{i + 1}", by: { id: by.id, name: by.name }, mine: false, now: 0 }
      end
  end

  private

  # ---- people: the same invented eight in every demo hotel. Nobody can sign in as them and no e-mail reaches them
  def demo_staff
    @demo_staff ||= User.where(email: STAFF.map { |k, *| "#{k}@#{HOST}" }).order(:id).to_a
  end

  def people
    @staff = STAFF.to_h do |key, ar, en, role|
      user = User.find_by(email: "#{key}@#{HOST}")
      unless user
        user = User.new(name: ar, email: "#{key}@#{HOST}", password: "#{SecureRandom.base58(24)}aA1!", ui_settings: { 'locale' => 'ar' }, custom_attributes: { 'name_ar' => ar, 'name_en' => en })
        user.skip_confirmation!
        user.save!
      end
      AccountUser.insert_all([{ account_id: @account.id, user_id: user.id, role: role == :administrator ? 1 : 0, availability: 0, auto_offline: false, active_at: @now, created_at: @now, updated_at: @now }])
      quiet(user.id)
      [key, user]
    end
  end

  def quiet(user_id)
    NotificationSetting.where(account_id: @account.id, user_id: user_id).first_or_initialize.update!(selected_email_flags: [], selected_push_flags: [])
  end

  def places
    @teams = BRANCHES.to_h do |key, tag, _, color, _, who|
      @account.labels.find_or_create_by!(title: tag) { |l| l.assign_attributes(color: color, show_on_sidebar: true) }
      [key, team(key, who)]
    end
    @teams['corporate'] = team('corporate contracts', %w[khawla mohamed])
    @teams['web'] = team('website & email', %w[khawla ahmed])
    { 'ترحيب' => 'أهلاً وسهلاً بك، كيف نقدر نخدمك؟', 'موعد' => 'الدخول من الثالثة عصراً، والخروج حتى الثانية عشرة ظهراً.', 'موقف' => 'مواقف السيارات مجانية لضيوف الفندق.',
      'إفطار' => 'الإفطار من السادسة والنصف حتى العاشرة والنصف صباحاً.', 'إلغاء' => 'الإلغاء مجاني حتى 24 ساعة قبل الوصول.' }
      .each { |code, text| @account.canned_responses.find_or_create_by!(short_code: code) { |c| c.content = text } }
  end

  def team(name, who)
    Team.create!(account: @account, name: name).tap { |t| TeamMember.insert_all(who.map { |w| { team_id: t.id, user_id: @staff[w].id, created_at: @now, updated_at: @now } }) }
  end

  # keys that open nothing; nothing is asked at WhatsApp or Meta when they are written like this
  def channels
    base = { account_id: @account.id, created_at: @now, updated_at: @now }
    no = @account.id
    made = {
      wa: ['واتساب الحجوزات', Channel::Whatsapp, { phone_number: format('+96652000%04d', no % 10_000), provider: 'whatsapp_cloud', provider_config: { 'phone_number_id' => "demo-#{no}", 'business_account_id' => "demo-#{no}", 'api_key' => 'demo' }, message_templates_last_updated: 50.years.from_now, phone_number_health_checked_at: 50.years.from_now }],
      ig: ['إنستغرام', Channel::Instagram, { instagram_id: "demo-#{no}", access_token: 'demo', expires_at: 50.years.from_now }],
      fb: ['فيسبوك', Channel::FacebookPage, { page_id: "demo-#{no}", user_access_token: 'demo', page_access_token: 'demo' }],
      mail: ['بريد الحجوزات', Channel::Email, { email: "booking-#{no}@#{HOST}", forward_to_email: "in-#{no}@#{HOST}" }]
    }
    @inboxes = made.transform_values do |name, model, row|
      id = model.insert_all!([base.merge(row)], returning: %w[id]).first['id']
      Inbox.insert_all!([{ account_id: @account.id, channel_id: id, channel_type: model.name, name: name, enable_auto_assignment: false, created_at: @now, updated_at: @now }], returning: %w[id]).first['id']
    end
    @inboxes[:site] = @account.inboxes.find_by!(name: MidyafBase::INBOXES['agents']).id
    @desk = @account.inboxes.find_by!(name: MidyafBase::INBOXES['tickets']).id
    InboxMember.insert_all(([@desk] + @inboxes.values).product(@staff.values).map { |i, u| { inbox_id: i, user_id: u.id, created_at: @now, updated_at: @now } })
    @account.update_account_cache if @account.respond_to?(:update_account_cache)
  end

  # the branches for the menu bot and the ticket form
  def rules
    choices = BRANCHES.map do |key, tag, city, _, en, _|
      { key: key, on: true, title: "فندق #{tag} - #{city}", button: tag, label: tag, bookingUrl: "https://book.example.com/#{key}", aliases: [tag, "فندق #{tag}", key], mentions: [tag, key, en], teamId: @teams[key].id, personId: 0, hours: nil }
    end
    set = { on: true, welcome: "هلا والله ومرحبا 🌿\nوش الفرع اللي حاب تحجز فيه أو تستفسر عنه؟", choices: choices, forms: { teamId: @teams['web'].id }, siteChat: { personId: @staff['khawla'].id, teamId: @teams['web'].id },
            tickets: { branches: BRANCHES.map { |key, tag, _, _, en, _| { key: key, name: "فندق #{tag}", label: tag, en: en, teamId: @teams[key].id } },
                       people: %w[khawla mohamed ahmed moustafa].map { |k| STAFF.assoc(k).then { |_, ar, en, _| { id: @staff[k].id, name: en, ar: ar } } } } }
    row = MidyafBase.row(@account)
    MidyafAccount.put(row, row.value.to_h.merge('rules' => set.deep_stringify_keys))
  end

  # the channel of Google reviews, written by the same code that writes the real ones
  def reviews
    places = BRANCHES.each_with_index.map do |(key, tag, city, *), i|
      { 'id' => "locations/#{@account.id}#{i}", 'title' => "فندق #{tag}", 'city' => city, 'open' => 'OPEN', 'team' => @teams[key].id, 'label' => tag, 'on' => true, 'stars' => STARS[key][0], 'count' => STARS[key][1], 'since' => @now.to_i }
    end
    box = MidyafReviews.inbox!(@account)
    InboxMember.insert_all(@staff.values.map { |u| { inbox_id: box.id, user_id: u.id, created_at: @now, updated_at: @now } })
    MidyafReviews.change(@account.id, 'places' => places, 'days' => 90, 'on' => true, 'refresh' => 'demo', 'who' => 'hotel@example.com')
    MidyafReviews.silently(true) do
      REVIEWS.reverse.each_with_index do |(name, stars, branch, ago, text, answer), i|
        at = @now - (ago * 86_400).to_i.seconds
        review = { 'name' => "demo/#{@account.id}/#{i}", 'starRating' => stars, 'comment' => text, 'createTime' => at.iso8601, 'reviewer' => { 'displayName' => name } }
        review['reviewReply'] = { 'comment' => answer, 'updateTime' => (at + 3.hours).iso8601 } if answer
        MidyafReviews.start(box, places[BRANCHES.index { |b| b[0] == branch }], review, "google:#{review['name']}")
      end
    end
  end

  # ---- text messages, consents and advertising campaigns (config/initializers/midyaf_sms.rb)
  def texts
    MidyafLog.run("DELETE FROM midyaf_log WHERE account_id = ? AND kind IN ('sms', 'smsok', 'smsad') RETURNING id, data", @account.id)
    guests = @account.contacts.where.not(phone_number: nil).order(:id).pluck(:id, :name, :phone_number)
    return if guests.size < 60

    set = MidyafSms.settings(@account)
    rows = []
    add = ->(kind, at, who, ref, data) { rows << ActiveRecord::Base.sanitize_sql(['(?, ?, ?, ?, ?, ?)', @account.id, kind, at, who, ref, data.compact.to_json]) }
    staff = @staff.values
    guests.first(640).each_with_index do |(id, name, phone), i|
      ok = (i % 23).nonzero?
      add.call('smsok', @now - (3 + (i % 57)).days - (i % 11).hours, staff[i % staff.size].id, phone.delete('+'), { yes: true, how: %w[reception form whatsapp site][i % 4], said: 'أوافق على استقبال عروض الفندق', name: name, contact: id })
      add.call('smsok', @now - (i % 40).hours, nil, phone.delete('+'), { yes: false, how: 'whatsapp', said: 'إيقاف', name: name, contact: id }) unless ok
    end
    one = lambda do |i, what, ago, state, more = {}, come: (i % 6)|
      id, name, phone = guests[-1 - i]
      lang = name.match?(/[a-z]/i) ? 'en' : 'ar'
      vars = what == 'backup' ? {} : { 'booking' => (48_210 + (i * 7)).to_s, 'arrival' => MidyafSms.day((@now + come.days).in_time_zone(ZONE).to_date, lang) }
      text = MidyafSms.fill(MidyafSms.text_of(set, what, lang), vars)
      sent = @now - ago.minutes
      add.call('sms', sent, what == 'confirm' ? staff[i % staff.size].id : nil, "demo-#{i}", { to: phone.delete('+'), what: what, lang: lang, vars: vars, text: text, parts: MidyafSms.parts(text), price: 0.106, state: state, provider: 'taqnyat', contact: id, name: name, sent: sent.to_i, done: (sent.to_i + 9 if state == 'delivered') }.merge(more))
    end
    120.times { |i| one.call(i + 8, i % 9 == 4 ? 'backup' : i % 3 == 2 ? 'remind' : 'confirm', 90 + (i * 340), i % 31 == 30 ? 'failed' : 'delivered', i % 31 == 30 ? { why: 'phone' } : {}) }
    one.call(1, 'confirm', 12, 'delivered')
    one.call(2, 'backup', 47, 'delivered')
    one.call(3, 'confirm', 66, 'failed', { why: 'phone' })
    tomorrow = @now.in_time_zone(ZONE).beginning_of_day + 1.day
    3.times { |i| one.call(4 + i, 'remind', 30 + (i * 20), 'waiting', { at: (tomorrow + 11.hours).to_i, sent: nil }, come: 2) }
    text = 'فندق الواحة: خصم 20% على الأجنحة نهاية هذا الأسبوع. احجز الآن وأهلاً بك.'
    add.call('smsad', @now - 9.days, staff[0].id, nil, { title: 'عرض نهاية الأسبوع', text: text, at: (tomorrow - 9.days + 17.hours).to_i, tags: [], parts: MidyafSms.parts(text), people: 604, listed: (@now - 9.days).to_i, result: { sent: 604, delivered: 571, cost: 128.05, at: (@now - 7.days).to_i } })
    text = 'فندق الواحة: عشاء عائلي مع كل إقامة ليلتين في رمضان. أهلاً بك.'
    add.call('smsad', @now - 3.hours, staff[0].id, nil, { title: 'باقة رمضان العائلية', text: text, at: (tomorrow + 1.day + 17.hours).to_i, tags: [], parts: MidyafSms.parts(text) })
    MidyafLog.ready!
    rows.sort_by { |r| r[/'\d{4}-\d\d-\d\d [\d:.]+'/].to_s }.each_slice(400) { |part| MidyafLog.db.execute("INSERT INTO midyaf_log (account_id, kind, at, user_id, ref, data) VALUES #{part.join(', ')}") }
  end

  # ---- chats. One row: { name, channel, branch, who, tags, status, first, lines: [[who, text, time]], me, rate }
  def past
    today = @now.in_time_zone(ZONE).beginning_of_day
    hours = [1, 1, 0, 0, 0, 0, 1, 2, 4, 7, 9, 9, 7, 6, 5, 6, 8, 9, 10, 10, 9, 7, 4, 2].each_with_index.flat_map { |n, h| [h] * n }
    (1..59).flat_map do |back|
      day = today - back.days
      many = (back < 30 ? 17 : 13) + (day.thursday? || day.friday? ? 6 : 0) + @rng.rand(-3..4) - (back < 30 ? back / 8 : 0)
      Array.new(many) { one(day + pick(hours).hours + @rng.rand(3600).seconds, back) }
    end + Array.new([(@now - today) / 3600, 1].max.to_i.clamp(1, 14)) { one(today + (@rng.rand * [(@now - today) - 5400, 60].max).seconds, 0) }
  end

  def one(first, back)
    channel = pick(%i[wa wa wa wa wa wa ig ig fb mail site])
    english = @rng.rand < 0.14
    set = english ? :en : :ar
    branch = pick(BRANCHES + BRANCHES.first(2))
    lines = pick(english ? ENGLISH : TALKS)
    wait = (back < 30 ? 70 : 130) + @rng.rand(back < 30 ? 420 : 780)
    at = first
    lines = lines.each_with_index.map { |(from, text), i| [from, text, i.zero? ? at : at += (i == 1 ? wait : @rng.rand(60..540))] }
    early = [at - (@now - 60), 0].max # nobody writes in the future
    first -= early
    lines.each { |l| l[2] -= early }
    tags = [branch[1]] + TAGS.filter_map { |t, per| t if @rng.rand(100) < per }
    { name: "#{pick(FIRST[set])} #{pick(LAST[set])}", channel: channel, branch: branch[0], who: pick(branch[5]), tags: tags, status: @rng.rand < 0.97 || back > 2 ? :resolved : :open, first: first, lines: lines, rate: (pick([5, 5, 5, 5, 5, 4, 4, 3, 2]) if @rng.rand < 0.3) }
  end

  def live
    LIVE.map do |name, channel, branch, who, tag, ago, lines|
      last = @now - ago.minutes
      times = lines.each_index.map { |i| last - ((lines.size - 1 - i) * 4).minutes }
      { name: name, channel: channel, branch: branch, who: who.is_a?(String) ? who : nil, me: who == :me, tags: [BRANCHES.assoc(branch)&.at(1), tag].compact, status: branch ? :open : :pending, first: times.first,
        lines: lines.each_with_index.map { |(from, text), i| [from, text, times[i]] } }
    end
  end

  def write(rows)
    base = { account_id: @account.id }
    guests = insert(Contact, rows.each_with_index.map do |r, i|
      at = r[:first]
      base.merge(name: r[:name], phone_number: (format('+96652000%04d', 1 + i) if r[:channel] == :wa), email: ("guest#{i + 1}@example.com" if r[:channel] == :mail), contact_type: 1, additional_attributes: { 'city' => BRANCHES.assoc(r[:branch])&.at(2) }.compact,
                 custom_attributes: {}, last_activity_at: r[:lines].last[2], created_at: at, updated_at: at)
    end)
    links = insert(ContactInbox, rows.each_with_index.map { |r, i| { contact_id: guests[i], inbox_id: @inboxes[r[:channel]], source_id: "demo#{@account.id}-#{i + 1}", hmac_verified: false, pubsub_token: SecureRandom.base58(24), created_at: r[:first], updated_at: r[:first] } })
    chats = insert(Conversation, rows.each_with_index.map do |r, i|
      last = r[:lines].last
      answer = r[:lines].find { |l| l[0] == :s }
      open = r[:status] != :resolved
      base.merge(inbox_id: @inboxes[r[:channel]], contact_id: guests[i], contact_inbox_id: links[i], status: r[:status], assignee_id: @staff[r[:who]]&.id, team_id: r[:branch] && @teams[r[:branch]].id, uuid: SecureRandom.uuid, display_id: i + 1,
                 additional_attributes: { 'demo' => (r[:me] ? 'me' : 'yes') }.merge(r[:channel] == :mail ? { 'mail_subject' => 'استفسار عن الحجز' } : {}), custom_attributes: {}, cached_label_list: r[:tags].join(', '), first_reply_created_at: answer&.last,
                 waiting_since: (last[2] if open && last[0] == :g), agent_last_seen_at: open ? (last[0] == :g ? answer&.last : last[2]) : last[2], assignee_last_seen_at: nil, contact_last_seen_at: last[2], last_activity_at: last[2], created_at: r[:first], updated_at: last[2])
    end)
    say(rows.each_with_index.flat_map { |r, i| r[:lines].map { |from, text, at| line(chats[i], @inboxes[r[:channel]], from, text, at, from == :g ? guests[i] : (@staff[r[:who]] || @staff['khawla']).id) } })
    tag(rows.each_with_index.map { |r, i| [chats[i], r[:tags], r[:first]] })
    events(rows, chats)
    ratings(rows, chats, guests)
  end

  def line(chat, inbox, from, text, at, sender, hidden: false)
    { account_id: @account.id, inbox_id: inbox, conversation_id: chat, content: text, processed_message_content: text, message_type: from == :g ? 0 : 1, status: from == :g ? 0 : 2, private: hidden, content_type: 0, content_attributes: {}, additional_attributes: {},
      sender_type: from == :g ? 'Contact' : 'User', sender_id: sender, created_at: at, updated_at: at }
  end

  def say(rows)
    insert(Message, rows)
  end

  def insert(model, rows)
    rows.each_slice(500).flat_map { |part| model.insert_all!(part, returning: %w[id]).rows.flatten }
  end

  def tag(list)
    ids = list.flat_map { |x| x[1] }.uniq.to_h { |name| [name, ActsAsTaggableOn::Tag.find_or_create_by!(name: name).id] }
    rows = list.flat_map { |chat, names, at| names.uniq.map { |n| { tag_id: ids[n], taggable_type: 'Conversation', taggable_id: chat, context: 'labels', created_at: at } } }
    rows.each_slice(500) { |part| ActsAsTaggableOn::Tagging.insert_all!(part) } if rows.any?
  end

  def events(rows, chats)
    list = rows.each_with_index.flat_map do |r, i|
      answer = r[:lines].find { |l| l[0] == :s }&.last
      row = ->(name, to) { { account_id: @account.id, name: name, value: to - r[:first], value_in_business_hours: to - r[:first], inbox_id: @inboxes[r[:channel]], user_id: @staff[r[:who]]&.id, conversation_id: chats[i], event_start_time: r[:first], event_end_time: to, created_at: to, updated_at: to } }
      [(row.call('first_response', answer) if answer), (row.call('reply_time', answer) if answer), (row.call('conversation_resolved', r[:lines].last[2]) if r[:status] == :resolved)].compact
    end
    list.each_slice(500) { |part| ReportingEvent.insert_all!(part) }
  end

  def ratings(rows, chats, guests)
    rated = rows.each_index.select { |i| rows[i][:rate] && rows[i][:status] == :resolved }
    asked = say(rated.map { |i| line(chats[i], @inboxes[rows[i][:channel]], :s, 'كيف تقيّم خدمتنا؟', rows[i][:lines].last[2], nil).merge(message_type: 3, content_type: 9, sender_type: nil, content_attributes: { 'submitted_values' => { 'csat_survey_response' => { 'rating' => rows[i][:rate] } } }) })
    words = { 5 => ['خدمة ممتازة وسريعة', 'فريق رائع', nil, nil], 4 => ['جيد جداً', nil], 3 => ['الخدمة جيدة لكن الرد تأخر'], 2 => ['انتظرت طويلاً عند الدخول'] }
    list = rated.each_with_index.map { |i, n| at = rows[i][:lines].last[2]; { account_id: @account.id, conversation_id: chats[i], message_id: asked[n], rating: rows[i][:rate], feedback_message: pick(words[rows[i][:rate]]), contact_id: guests[i], assigned_agent_id: @staff[rows[i][:who]]&.id, created_at: at, updated_at: at } }
    CsatSurveyResponse.insert_all!(list) if list.any?
  end

  # ---- tickets: the same shape as the ones the bot writes (bot/src/tickets-service.ts)
  def tickets
    senders = @staff.to_h { |key, user| [key, staff_contact(user)] }
    old = Array.new(FIRST_TICKETS - TICKETS.size) { |i| TICKETS[6 + (i % 6)].dup.tap { |t| t[1] = pick(BRANCHES)[0]; t[5] = 130 + (i * 15); t[7] = BRANCHES.assoc(t[1])[5].first } }
    all = (TICKETS + old).sort_by { |t| -t[5] }
    rows = all.each_with_index.map do |t, i|
      subject, branch, _, category, priority, ago, state, from, to = t
      at = @now - (ago * 3600).seconds
      done = state == :resolved ? at + pick([2, 3, 5, 8, 20]).hours : nil
      person = @staff[from]
      { account_id: @account.id, inbox_id: @desk, contact_id: senders[from][0], contact_inbox_id: senders[from][1], status: state, priority: priority, assignee_id: to == :me ? nil : @staff[to].id, team_id: @teams[branch].id, uuid: SecureRandom.uuid, display_id: i + 1,
        additional_attributes: { 'demo' => to == :me ? 'me' : 'yes', 'demo_ticket' => state.to_s }, custom_attributes: { 'ticket_number' => format('T-%04d', i + 1), 'ticket_branch' => "فندق #{BRANCHES.assoc(branch)[1]}", 'ticket_role' => 'الاستقبال', 'ticket_category' => category, 'ticket_ota' => 'لا يوجد',
                                                                                                          'ticket_reservation' => '', 'ticket_due' => due(at, priority), 'ticket_subject' => subject },
        cached_label_list: ['تذكرة', BRANCHES.assoc(branch)[1], 'قسم-الاستقبال', t[2]].join(', '), first_reply_created_at: at + 10.minutes, waiting_since: nil, agent_last_seen_at: done || (at + 10.minutes), last_activity_at: done || (at + 10.minutes), created_at: at, updated_at: done || at, _who: person }
    end
    ids = insert(Conversation, rows.map { |r| r.except(:_who) })
    lines = all.each_with_index.flat_map { |t, i| ticket_lines(t, rows[i], ids[i], i + 1) }
    say(lines)
    tag(all.each_with_index.map { |t, i| [ids[i], rows[i][:cached_label_list].split(', '), rows[i][:created_at]] })
    # the numbers the bot gives to the next ones start after these
    ReportingEvent.insert_all!(rows.each_with_index.filter_map { |r, i| r[:status] == :resolved && { account_id: @account.id, name: 'conversation_resolved', value: r[:last_activity_at] - r[:created_at], value_in_business_hours: r[:last_activity_at] - r[:created_at], inbox_id: @desk, user_id: r[:assignee_id], conversation_id: ids[i], event_start_time: r[:created_at], event_end_time: r[:last_activity_at], created_at: r[:last_activity_at], updated_at: r[:last_activity_at] } })
  end

  def ticket_lines(row, chat, id, number)
    subject, branch, _, category, priority, _, state, _, to, want, real, note = row
    name = to == :me ? 'أنت' : STAFF.assoc(to)[1]
    text = ["**تذكرة جديدة (#{format('T-%04d', number)})**\n**#{subject}**", "**الفرع:** فندق #{BRANCHES.assoc(branch)[1]}\n**المرسل:** #{chat[:_who].name}\n**القسم:** الاستقبال\n**المسؤول:** #{name}\n**الأولوية:** #{PRIORITY[priority][0]}\n**الموعد النهائي:** #{chat[:custom_attributes]['ticket_due']} (توقيت الرياض)\n**التصنيف:** #{category}",
            "**المفترض أن يحدث:**\n#{want}", "**ما حدث فعلًا:**\n#{real}"].join("\n\n")
    who = to == :me ? @staff['khawla'].id : @staff[to].id
    [line(id, @desk, :g, text, chat[:created_at], chat[:contact_id]), (line(id, @desk, :s, note, chat[:last_activity_at], who, hidden: state != :resolved) if note)].compact
  end

  def due(at, priority)
    (at + PRIORITY[priority][1].hours).in_time_zone(ZONE).strftime('%Y-%m-%d %H:%M')
  end

  def staff_contact(user)
    contact = Contact.find_by(account_id: @account.id, identifier: "staff-#{user.id}") || Contact.create!(account: @account, name: user.name, identifier: "staff-#{user.id}")
    link = ContactInbox.find_by(contact_id: contact.id, inbox_id: @desk) || ContactInbox.create!(contact: contact, inbox_id: @desk, source_id: SecureRandom.uuid)
    [contact.id, link.id]
  end

  # four of the tickets were opened by the person who looks, so the page "my tickets" is not empty
  def my_tickets(user)
    @desk ||= @account.inboxes.find_by!(name: MidyafBase::INBOXES['tickets']).id
    contact, link = staff_contact(user)
    return if @account.conversations.exists?(contact_id: contact)

    ours = (demo_staff.map(&:id) + [user.id]).map { |id| "staff-#{id}" }
    others = @account.contacts.where("identifier LIKE 'staff-%'").where.not(identifier: ours).pluck(:id) # the person who looked before
    mine = @account.conversations.reorder(nil).where(inbox_id: @desk)
    ids = mine.where(contact_id: others).pluck(:id).presence || (mine.open.order(created_at: :desc).limit(2).pluck(:id) + mine.resolved.order(created_at: :desc).limit(4).pluck(:id))
    Conversation.where(id: ids).update_all(contact_id: contact, contact_inbox_id: link)
    Message.where(conversation_id: ids, message_type: :incoming).reorder(nil).update_all(sender_id: contact)
  end

  def colleagues
    group = MidyafColleagues.create_group(@account, @staff['mohamed'], 'مدراء الفروع', users: %w[khawla fahd marwan mohsen salma].map { |k| @staff[k].id })
    chatter(group, [['mohamed', 'صباح الخير جميعاً، نسبة الإشغال أمس 91٪ 👏'], ['marwan', 'ما شاء الله، والخميس عندنا شبه مكتمل'], ['salma', 'النخيل كذلك، بقي أربع غرف فقط']], 50)
  end

  # a chat of the person who looks with two colleagues, and their place in the group
  def hello(user)
    @staff ||= demo_staff.to_h { |u| [u.email.split('@').first, u] }
    { 'salma' => ['مساء الخير، وصلت عائلة الراشد وجهزنا لهم الجناح', 'والغرفة 305 نحتاج موافقتك على تبديلها'], 'moustafa' => ['أرفقت تقرير الصيانة في التذكرة، تقدر تراجعه متى ما تيسر لك'] }.each_with_index do |(key, lines), i|
      next if MidyafColleagues.find_chat(@account, @staff[key], user)

      chat = MidyafColleagues.open_chat(@account, @staff[key], user)
      chatter(chat, lines.map { |t| [key, t] }, 11 + (i * 25))
    end
    MidyafColleagues.groups(@account).each do |chat|
      now = MidyafColleagues.group(chat)
      next if now['members'].include?(user.id)

      ids = (now['members'] + [user.id]).uniq
      InboxMember.insert_all([{ inbox_id: chat.inbox_id, user_id: user.id, created_at: Time.current, updated_at: Time.current }])
      ConversationParticipant.insert_all([{ account_id: @account.id, conversation_id: chat.id, user_id: user.id, created_at: Time.current, updated_at: Time.current }])
      chat.update_columns(additional_attributes: chat.additional_attributes.merge('sb_group' => now.merge('members' => ids, 'extra' => (Array(now['extra']) + [user.id]).uniq)))
    end
  end

  def chatter(chat, lines, ago)
    now = Time.current
    rows = lines.each_with_index.map { |(who, text), i| line(chat.id, chat.inbox_id, :s, text, now - (ago - (i * 2)).minutes, @staff[who].id) }
    Message.insert_all!(rows)
    chat.update_columns(last_activity_at: rows.last[:created_at], first_reply_created_at: rows.first[:created_at], waiting_since: nil)
  end

  def mark
    @account.update_columns(custom_attributes: @account.custom_attributes.merge(MidyafDemo::STATE => VERSION, 'midyaf_demo_at' => @now.to_i))
  end

  # The open chats move by the exact time that passed, so "three minutes ago" stays true; the closed ones by whole days, so the busy hours of the day stay where they are.
  # A chat or ticket somebody wrote in since the last time already has the right time: it stays, and moves along from the next time on.
  def catch_up(seconds)
    days = (seconds / 86_400) * 86_400
    touched = @account.conversations.reorder(nil).where('last_activity_at > ?', Time.current - seconds + 30.seconds).pluck(:id)
    open = @account.conversations.reorder(nil).where.not(status: :resolved).where.not(id: touched).pluck(:id)
    kept = open + touched
    shift(Conversation.where(id: open), Message.where(conversation_id: open), ReportingEvent.where(conversation_id: open), CsatSurveyResponse.where(conversation_id: open), seconds)
    if days.positive?
      gone = Conversation.where(account_id: @account.id).where.not(id: kept)
      shift(gone, Message.where(account_id: @account.id).where.not(conversation_id: kept), ReportingEvent.where(account_id: @account.id).where.not(conversation_id: kept), CsatSurveyResponse.where(account_id: @account.id).where.not(conversation_id: kept), days)
    end
    @account.conversations.reorder(nil).where("custom_attributes ->> 'ticket_due' IS NOT NULL").find_each { |c| c.update_columns(custom_attributes: c.custom_attributes.merge('ticket_due' => due(c.created_at, c.priority&.to_sym))) }
    texts_later(seconds)
    # the clock of the closed chats is a few hours behind; what is left over is added the next time
    @account.update_columns(custom_attributes: @account.custom_attributes.merge('midyaf_demo_at' => Time.current.to_i))
  end

  # the text messages move by whole days; what somebody sent in the demo itself is already in the past and moves along
  def texts_later(seconds)
    days = (seconds + 43_200) / 86_400
    return unless days.positive?

    jump = days * 86_400
    MidyafLog.run("UPDATE midyaf_log SET at = LEAST(at + interval '#{jump} seconds', now()), data = data || CASE WHEN jsonb_exists(data, 'at') THEN jsonb_build_object('at', (data->>'at')::bigint + #{jump}) ELSE '{}'::jsonb END WHERE account_id = #{@account.id.to_i} AND kind IN ('sms', 'smsok', 'smsad') RETURNING id, data")
  end

  def shift(chats, messages, events, ratings, seconds)
    move = ->(list, *columns) { list.reorder(nil).update_all(columns.map { |c| "#{c} = CASE WHEN #{c} IS NOT NULL THEN LEAST(#{c} + interval '#{seconds.to_i} seconds', now() at time zone 'utc') END" }.join(', ')) }
    move.call(messages, :created_at, :updated_at)
    move.call(events, :created_at, :updated_at, :event_start_time, :event_end_time)
    move.call(ratings, :created_at, :updated_at)
    move.call(chats, :created_at, :updated_at, :last_activity_at, :first_reply_created_at, :waiting_since, :agent_last_seen_at, :contact_last_seen_at)
  end

  # ---- only ever this one demo hotel
  def clear
    raise 'not a demo hotel' unless MidyafDemo.on?(@account)

    id = @account.id
    chats = Conversation.where(account_id: id).reorder(nil).select(:id)
    ActsAsTaggableOn::Tagging.where(taggable_type: 'Conversation', taggable_id: chats).delete_all
    [CsatSurveyResponse, ReportingEvent, Attachment, Message, ConversationParticipant, Notification, Mention, Note].each { |m| m.where(account_id: id).reorder(nil).delete_all }
    Conversation.where(account_id: id).delete_all
    ContactInbox.where(contact_id: Contact.where(account_id: id).reorder(nil).select(:id)).delete_all
    Contact.where(account_id: id).delete_all
    TeamMember.where(team_id: Team.where(account_id: id).select(:id)).delete_all
    Team.where(account_id: id).delete_all
    stars = MidyafReviews.inbox(id)
    gone = Inbox.where(account_id: id, channel_type: %w[Channel::Whatsapp Channel::Instagram Channel::FacebookPage Channel::Email]).or(Inbox.where(account_id: id, id: stars&.id))
    [InboxMember, AgentBotInbox].each { |m| m.where(inbox_id: gone.select(:id)).delete_all }
    gone.delete_all
    Channel::Api.where(account_id: id, id: stars.channel_id).delete_all if stars
    [Channel::Whatsapp, Channel::Instagram, Channel::FacebookPage, Channel::Email].each { |m| m.where(account_id: id).delete_all }
  end

  def pick(list)
    list[@rng.rand(list.size)]
  end
end
