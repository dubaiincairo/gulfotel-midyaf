# frozen_string_literal: true

# The mailbox of the demo hotel (config/initializers/midyaf_demo.rb): the same answers as MidyafMailbox::Box, from invented mails instead of Zoho.
# What somebody reads, flags or deletes is remembered for a day; a mail that is "sent" goes nowhere.
class MidyafDemoMail
  ME = 'you@example.com'
  FOLDERS = [['1', 'Inbox', 'Inbox'], ['2', 'Sent', 'Sent'], ['3', 'Drafts', 'Drafts'], ['4', 'Trash', 'Trash'], ['5', 'الموردون', 'Custom'], ['6', 'عقود الشركات', 'Custom']].freeze
  # folder, minutes ago, name, address, subject, text, unread, flag
  MAILS = [
    ['1', 7, 'خولة السبيعي', 'khawla@example.com', 'عرض مجموعة شركة الأفق: 20 غرفة', "مساء الخير،\n\nأرفقت لكم مسودة العرض لمجموعة شركة الأفق: 20 غرفة لمدة أسبوع مع قاعة الاجتماعات ليومين.\n\nأرجو المراجعة قبل الساعة الخامسة حتى نرسله للعميل اليوم.\n\nشكراً،\nخولة", true, true],
    ['1', 26, 'محمد الدوسري', 'mohamed@example.com', 'تقرير الإشغال الأسبوعي', "السلام عليكم،\n\nنسبة الإشغال هذا الأسبوع 88٪ بزيادة 6 نقاط عن الأسبوع الماضي.\n\nالنخيل 93٪\nالياسمين 90٪\nالمرجان 85٪\nالفيروز 84٪\n\nمحمد", true, false],
    ['1', 58, 'منصة الحجوزات', 'partners@example.com', 'New reservation: 3 nights, Deluxe Room', "Dear partner,\n\nYou have received a new reservation.\n\nGuest: Omar Hassan\nRoom: Deluxe Room\nNights: 3\nTotal: SAR 1,260\n\nBest regards,\nPartner team", true, false],
    ['1', 95, 'مغسلة النقاء', 'info@laundry.example.com', 'جدول استلام المفارش', "الأخوة الكرام،\n\nسيكون استلام المفارش يومياً الساعة الثامنة صباحاً ابتداءً من الأحد.\n\nمغسلة النقاء", true, false],
    ['1', 180, 'أحمد العتيبي', 'ahmed@example.com', 'صور الغرف الجديدة', "أهلاً،\n\nانتهينا من تصوير غرف الدور الثالث، والصور جاهزة للنشر في الموقع.\n\nأحمد", false, false],
    ['1', 320, 'مروان الحربي', 'marwan@example.com', 'طلب إجازة: 3 أيام', "السلام عليكم،\n\nأرجو الموافقة على إجازة لمدة ثلاثة أيام من يوم الثلاثاء القادم، ومحسن يغطي المناوبة.\n\nمروان", false, true],
    ['1', 1500, 'سلمى الشمري', 'salma@example.com', 'شكر من ضيفة', "مساء الخير،\n\nأحببت أن أشارككم رسالة وصلتنا من ضيفة: «أفضل استقبال مررت به هذا العام».\n\nسلمى", false, false],
    ['1', 1720, 'Daniel Miller', 'daniel@travel.example.com', 'Group booking in March', "Hello,\n\nWe are planning a group of 34 guests for five nights in March. Could you please send us your group rates?\n\nKind regards,\nDaniel Miller", false, false],
    ['1', 3100, 'فهد القحطاني', 'fahd@example.com', 'محضر اجتماع الفروع', "الزملاء الأعزاء،\n\nأهم ما اتفقنا عليه:\n1. توحيد وقت الدخول إلى الثالثة عصراً\n2. تدريب موظفي الاستقبال يوم الأربعاء\n3. مراجعة أسعار الموسم\n\nفهد", false, false],
    ['2', 40, 'أنت', ME, 'رد: عرض مجموعة شركة الأفق', "شكراً خولة، العرض ممتاز. أضيفي خصم 5٪ للحجز قبل نهاية الشهر.", false, false],
    ['2', 1400, 'أنت', ME, 'رد: شكر من ضيفة', "كلام يسعدنا جميعاً، شكراً لك ولفريق الاستقبال.", false, false],
    ['5', 900, 'مخبز السنابل', 'orders@bakery.example.com', 'قائمة المخبوزات للأسبوع القادم', "مرحباً،\n\nنرسل لكم قائمة المخبوزات اليومية للإفطار مع الأسعار الجديدة.\n\nمخبز السنابل", true, false],
    ['6', 2600, 'هند النعيمي', 'hind@corp.example.com', 'تجديد عقد الشركات', "مرحباً،\n\nنرغب في تجديد العقد للسنة القادمة بنفس الشروط، ونرجو إرسال النسخة للتوقيع.\n\nهند النعيمي", false, true]
  ].freeze

  def initialize(account, user)
    @key = "midyaf_demo_mail/#{account.id}/#{user.id}"
    @done = Rails.cache.read(@key) || {}
  end

  def folders
    FOLDERS.map { |id, name, kind| { id: id, name: name, kind: kind, path: "/#{name}" } }
  end

  def unread(folder = nil)
    here = mails.select { |m| m[:unread] }.map { |m| m[:folder] }.tally
    { unread: folder.present? ? here[folder.to_s].to_i : here.values.sum, portal: 0, folders: here }
  end

  def list(folder:, start: 1, only: nil, words: nil, **)
    rows = words.present? ? mails.select { |m| "#{m[:subject]} #{m[:words]} #{m[:name]}".downcase.include?(words.to_s.downcase) } : mails.select { |m| m[:folder] == folder.to_s }
    rows = rows.select { |m| m[only == 'files' ? :files : only.to_sym] } if %w[unread flag files].include?(only.to_s)
    rows = [] if start.to_i > 1
    { mails: rows, more: false, next: rows.size + 1 }
  end

  def thread(number)
    mails.select { |m| m[:thread] == number.to_s }
  end

  def read(folder, id, files: false) # rubocop:disable Lint/UnusedMethodArgument
    mail = MAILS[id.to_i - 101] or raise MidyafMailbox::Failed, 'gone'
    { id: id.to_s, folder: folder.to_s, html: "<div dir=\"auto\">#{ERB::Util.html_escape(mail[5]).gsub("\n", '<br>')}</div>", to: ME, cc: '', bcc: '', reply: mail[3], files: [], inline: [] }
  end

  def act(what, ids, folder: nil, to: nil) # rubocop:disable Lint/UnusedMethodArgument
    change = { 'read' => { unread: false }, 'unread' => { unread: true }, 'flag' => { flag: true }, 'unflag' => { flag: false }, 'delete' => { folder: '4' }, 'move' => { folder: to.to_s }, 'archive' => { folder: '4' }, 'spam' => { folder: '4' } }[what] || {}
    Array.wrap(ids).each { |id| @done[id.to_s] = (@done[id.to_s] || {}).merge(change) }
    Rails.cache.write(@key, @done, expires_in: 1.day)
  end

  def signature = ''
  def upload(name, _data) = { id: 'demo', name: name, size: 0 }
  def carry(*) = []
  def send_mail(*, **) = true
  def file(*) = raise(MidyafMailbox::Failed, 'gone')
  def inline(*) = raise(MidyafMailbox::Failed, 'gone')

  private

  def mails
    now = Time.now.to_i
    MAILS.each_with_index.map do |(folder, ago, name, from, subject, text, unread, flag), i|
      id = (101 + i).to_s
      { id: id, folder: folder, thread: id, count: 1, from: from, name: name, to: folder == '2' ? 'khawla@example.com' : ME, cc: '', subject: subject, words: text.squish.first(220), at: now - (ago * 60), unread: unread, flag: flag, files: false, inline: false, answered: false }.merge(@done[id] || {})
    end.sort_by { |m| -m[:at] }
  end
end
