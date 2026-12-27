# What belonged to one client, taken out by suite/import.py after the copy: (file, text to find or 're:' + pattern, new text).
# Each place must be found exactly once; when the source changes there, the import stops and says where.
PAGE = 'app/app/views/layouts/vueapp.html.erb'
INIT = 'app/config/initializers/'
JS = 'app/public/brand-assets/midyaf/'
EDITS = [
    # the link preview shows Midyaf's icon; the source has a picture of the client's reception there
    (PAGE, r're:    <meta property="og:image" content="<%= ENV\.fetch[^\n]*og-banner.*?(?=    <meta property="og:locale")', '    <meta property="og:image" content="<%= ENV.fetch(\'FRONTEND_URL\', \'\').chomp(\'/\') %>/favicon-512x512.png">\n'),
    # lists that belonged to one installation: branches, website agents and id numbers of its channels and teams
    (PAGE, r"re: if \(!BRANCHES\.length\) BRANCHES = \[[^\]]*\];", ''),
    (PAGE, '/og-banner-v7.jpg">', '/favicon-512x512.png">'),
    ('app/sb-site/guide.html', r're:<meta property="og:image" content="\{\{home\}\}/og-banner-v7\.jpg">', '<meta property="og:image" content="{{home}}/favicon-512x512.png">'),
    ('app/sb-site/guide.html', '{{home}}/og-banner-v7.jpg', '{{home}}/favicon-512x512.png'),
    ('app/sb-site/guide.html', r're:<svg class="wm" .*?</svg>', '<img class="wm" src="/brand-assets/midyaf/logo.svg" alt="">'),
    # the number is written only when the company filled it in
    ('app/sb-site/blue-ticket/app/index.html', 'من رقم {{ar}} <bdi dir="ltr">{{phone}}</bdi>.', 'من رقم {{ar}}{{#phone}} <bdi dir="ltr">{{phone}}</bdi>.{{/phone}}'),
    ('app/sb-site/blue-ticket/portal/index.html', 'من رقم {{ar}} <bdi dir="ltr">{{phone}}</bdi>.', 'من رقم {{ar}}{{#phone}} <bdi dir="ltr">{{phone}}</bdi>.{{/phone}}'),
    # one installation's id numbers -> the same channel or team by its name
    (PAGE, 'var SITE_CHAT_INBOX = 9;', "var SITE_CHAT = 'Website agents';"),
    (PAGE, 'ib.id !== SITE_CHAT_INBOX', 'ib.name !== SITE_CHAT'),
    (PAGE, 'if (list.some(function (ib) { return ib.id === 4; })) WEB.forEach', 'if (list.some(function (ib) { return ib.name === SITE_CHAT; })) WEB.forEach'),
    (PAGE, 'if (list.some(function (ib) { return ib.id === 4; })) SOON.forEach', "if (list.some(function (ib) { return ib.channel_type === 'Channel::Whatsapp'; })) SOON.forEach"),
    (PAGE, r"re:why: \['TikTok is not connected yet:.*?\] \},", "why: ['TikTok is not connected yet.', 'قناة تيك توك غير متصلة بعد.'] },"),
    (PAGE, r"re:why: \['Snapchat does not let other.*?\] \},", "why: ['Snapchat does not let other systems receive its messages, so chats cannot arrive here.', 'سناب شات لا يسمح للأنظمة الأخرى باستقبال رسائله، لذلك لا تصل المحادثات هنا.'] },"),
    (PAGE, r"re:window\.SB_EN = \{ 'Midyaf WhatsApp.*?'Google reviews': 'Google reviews', 'Internal Tickets': 'Internal tickets'[^}]*\};", "window.SB_EN = { 'Google reviews': 'Google reviews', 'Internal Tickets': 'Internal tickets' };"),
    (PAGE, 't.id !== 6;', "t.name !== 'website & email';"),
    (PAGE, r"re:\[\['النخيل', 'Nakheel'\], .*?\['fayrouz', 'Fayrouz'\], \['website & email'", "[['website & email'"),
    (PAGE, "'Website forms (example.com)'", "'Website forms'"),
    (PAGE, r"re:var TEAM = \{ 'nakheel': .*?'Fayrouz team'\],", 'var TEAM = {'),
    (PAGE, r"re:var BRANCH = \{ 'النخيل'[^}]*\}", 'var BRANCH = {}'),
    # ---- the name shown until a company fills its own
    (INIT + 'midyaf_look.rb', r"re:  # The company this system was first built for.*?'phone' => '[^']*' \}\.freeze",
     "  # The product itself, for whoever has not filled the fields.\n"
     "  BUILT_IN = { 'ar' => 'مضياف', 'en' => 'Midyaf', 'legal_ar' => 'غلفوتيل', 'legal_en' => 'Gulfotel', 'email' => 'hello@gulfotel.online', 'site' => 'gulfotel.online', 'phone' => '' }.freeze"),
    # ---- one company's own answers and numbers
    (INIT + 'midyaf_assistant.rb', r"re:  CLOSED = \{[^\n]*\n", '  CLOSED = {}.freeze\n'),
    (INIT + 'midyaf_assistant.rb', " unless site_host == 'example.com'", ''),
    (INIT + 'midyaf_assistant.rb', "#{'anything about the closed Alrabie branch, ' if CLOSED[site_host]}", ''),
    (INIT + 'midyaf_hudhud.rb', ' && !path.to_s.match?(/rabie/i)', ''),
    (INIT + 'midyaf_phone.rb', r"re:  # what Midyaf used before settings were kept.*?\n  LEASE", '  FIRST = {}.freeze\n  LEASE'),
    (JS + 'sb-calls.js', r"re:var Q = \{[^\n]*\n  var AG = \{[^\n]*\n", 'var Q = {}, AG = {};\n'),
    (JS + 'sb-calls.js', r"re:var STAFF = \[\[[^\n]*\n", 'var STAFF = [];\n'),
    (JS + 'sb-assistant.js', r"re:var NAMES = \{ nakheel:[^\n]*\n", 'var NAMES = {};\n'),
    (JS + 'sb-hudhud.js', r"re:var BR = \{ nakheel:.*?\] \}, ST", 'var BR = {}, ST'),
    ('app/sb-site/guide.html', r're:        <div class="rep wide"><span class="what">موقع الفرع على الخريطة.*?(?=        <div class="rep wide"><span class="what">رابط حجز)', ''),
    # ---- the menu bot: no branches, people or roles of its own; a hotel's first rules come from FIRST_RULES_FILE, later from the rules page
    ('bot/src/config.ts', r're:export const BRANCHES: Branch\[\] = \[.*?\n\];', 'export const BRANCHES: Branch[] = [];'),
    ('bot/src/config.ts', r're:export const OWN_NUMBERS = \[[^\]]*\];', 'export const OWN_NUMBERS: string[] = [];'),
    ('bot/src/config.ts', 'يعطيك العافية على تواصلك مع الواحة 🌙', 'يعطيك العافية على تواصلك معنا 🌙'),
    ('bot/src/config.ts', "(env.NO_CHOICE_INBOX_IDS ?? '4')", "(env.NO_CHOICE_INBOX_IDS ?? '')"),
    ('bot/src/config.ts', 'Number(env.FORM_ALERT_INBOX_ID ?? 4)', 'Number(env.FORM_ALERT_INBOX_ID ?? 0)'),
    ('bot/src/config.ts', "env.FORM_ALERT_SOURCE_ID ?? '966500000049'", "env.FORM_ALERT_SOURCE_ID ?? 'website-forms'"),
    ('bot/src/main.ts', 'process.env.SITE_CHAT_ASSIGNEE_ID ?? 22', 'process.env.SITE_CHAT_ASSIGNEE_ID ?? 0'),
    ('bot/src/rules.ts', 'return {\n    on: true,\n', 'return {\n    on: BRANCHES.length > 0, // nothing to choose from yet = the bot stays quiet\n'),
    ('bot/src/tickets.ts', r're:export const TICKET_BRANCHES: ([^\n]*) = \[.*?\n\];', "export const TICKET_BRANCHES: Array<Omit<TicketBranch, 'teamId'> & { key: BranchKey }> = [];"),
    ('bot/src/tickets.ts', r're:export const DEFAULT_ROLES: Record<number, RoleKey> = \{.*?\n\};', 'export const DEFAULT_ROLES: Record<number, RoleKey> = {};'),
    ('bot/src/tickets.ts', r're:export const TICKET_REFERRALS: Referral\[\] = \[.*?\n\];', 'export const TICKET_REFERRALS: Referral[] = [];'),
    ('bot/src/tickets.ts', 'return people.find((p) => p.id === id) ?? people[0];', "return people.find((p) => p.id === id) ?? people[0] ?? { id: 0, name: '', ar: '' };"),
    ('bot/src/tickets.ts', r're:export const STAFF_AR: Record<number, string> = \{.*?\n\};', 'export const STAFF_AR: Record<number, string> = {};'),
]
