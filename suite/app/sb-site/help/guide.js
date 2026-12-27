/* Staff guide: home, categories, articles, search. Content: content.<ar|en>.json (built by build.py). */
(function () {
  var $ = function (i) { return document.getElementById(i); }, root = document.documentElement, D = [], byId = {}, cur = '', bk;
  function L(a, e) { return l === 'en' ? e : a; }
  function esc(s) { return s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;'); }
  function I(p, c) { return '<svg viewBox="0 0 24 24" aria-hidden="true"' + (c ? ' class="' + c + '"' : '') + '>' + p + '</svg>'; }
  var P = {
    find: '<circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/>', next: '<path d="m9 6 6 6-6 6"/>', down: '<path d="m6 9 6 6 6-6"/>', x: '<path d="M6 6l12 12M18 6 6 18"/>', menu: '<path d="M4 7h16M4 12h16M4 17h16"/>',
    moon: '<path d="M20 14.5A8 8 0 0 1 9.5 4 8 8 0 1 0 20 14.5z"/>', sun: '<circle cx="12" cy="12" r="4"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M18.4 5.6 17 7M7 17l-1.4 1.4"/>', open: '<path d="M14 5h5v5M19 5l-8 8M18 14v4a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h4"/>',
    tip: '<path d="M9 18h6M10 21h4M12 3a6 6 0 0 0-3.5 10.9c.6.5 1 1.2 1 2.1h5c0-.9.4-1.6 1-2.1A6 6 0 0 0 12 3z"/>', warn: '<path d="M12 4 2.8 19.5h18.4zM12 10v4M12 17v.1"/>',
    start: '<path d="M12 3l2.5 6.5L21 12l-6.500 2.500L12 21l-2.500-6.500L3 12l6.500-2.500z"/>', chats: '<path d="M4 5h16v11H9l-5 4z"/>', whatsapp: '<path d="M4 20l1.300-4A8 8 0 1 1 8.500 19z"/><path d="M9 9.500c0 3 2.500 5.500 5.500 5.500"/>', faster: '<path d="M13 3 5 14h6l-1 7 8-11h-6z"/>', team: '<circle cx="9" cy="8" r="3.500"/><path d="M3 20c0-3.500 2.500-6 6-6s6 2.500 6 6M16 5a3.500 3.500 0 0 1 0 6.500M18 14.500c2 .8 3 2.800 3 5.500"/>',
    guests: '<rect x="4" y="4" width="16" height="16" rx="3"/><circle cx="12" cy="10" r="2.500"/><path d="M7.500 17c.7-2 2.300-3 4.500-3s3.800 1 4.500 3"/>', alerts: '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.500 2h-15zM10 21h4"/>', channels: '<path d="M4 13h4l1.500 3h5L16 13h4M4 13l2.500-8h11L20 13v6H4z"/>', admin: '<path d="M4 7h9M17 7h3M4 17h3M11 17h9"/><circle cx="15" cy="7" r="2"/><circle cx="9" cy="17" r="2"/>', reports: '<path d="M4 20h16M7 16v-5M12 16V6M17 16V9"/>', help: '<circle cx="12" cy="12" r="9"/><path d="M9.500 9.500a2.500 2.500 0 1 1 3.500 2.300c-.7.3-1 .8-1 1.700M12 17v.1"/>'
  };
  var C = [
    ['start', '#1b6fe0', 'ابدأ من هنا', 'Start here', 'الدخول والصفحة الرئيسية وحسابك', 'Signing in, the home page and your account'],
    ['chats', '#1b6fe0', 'المحادثات', 'Conversations', 'الرد والملاحظات والإسناد والحل', 'Replying, notes, assigning and resolving'],
    ['whatsapp', '#0f9d58', 'واتساب', 'WhatsApp', 'مهلة 24 ساعة والقوالب وبوت القائمة', 'The 24-hour limit, templates and the menu bot'],
    ['faster', '#d97706', 'اعمل أسرع', 'Work faster', 'الردود الجاهزة والماكرو والاختصارات والمساعد', 'Canned responses, macros, shortcuts and the assistant'],
    ['team', '#7c5ce0', 'التذاكر والزملاء والاجتماعات', 'Tickets, colleagues and meetings', 'اطلب عملاً، راسل زميلاً، ابدأ مكالمة فيديو', 'Ask for work, write to a colleague, start a video call'],
    ['guests', '#0e8f9c', 'الضيوف', 'Guests', 'بيانات الضيف والدمج والملاحظات', "A guest's details, merging and notes"],
    ['alerts', '#d64545', 'الإشعارات', 'Notifications', 'تفعيلها واختيارها وحل مشاكلها', 'Turning them on, choosing and fixing them'],
    ['channels', '#0e8f9c', 'القنوات', 'Channels', 'واتساب والبريد والموقع والمكالمات', 'WhatsApp, e-mail, the website and calls'],
    ['admin', '#5d6573', 'الإدارة والإعدادات', 'Administration and settings', 'الموظفين والفرق والأتمتة والقنوات', 'Staff, teams, automation and channels'],
    ['reports', '#7c5ce0', 'التقارير', 'Reports', 'قراءة الأرقام واتخاذ القرار', 'Reading the numbers and deciding'],
    ['help', '#d97706', 'المساعدة والأمان', 'Help and security', 'مشاكل شائعة وأسلوب الرد ومعاني الكلمات', 'Common problems, writing well and what words mean']
  ];
  function cat(id) { return C.filter(function (c) { return c[0] === id; })[0]; }
  function inCat(id) { return D.filter(function (a) { return a.cat === id; }); }
  function cn(c) { return L(c[2], c[3]); }
  function num(n) { return l === 'en' ? n + (n === 1 ? ' article' : ' articles') : n === 1 ? 'مقال واحد' : n === 2 ? 'مقالان' : n < 11 ? n + ' مقالات' : n + ' مقالاً'; }
  function nrm(s) { return s.toLowerCase().replace(/[\u064b-\u0652\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي'); }
  function row(a) { return '<a class="row" href="#' + a.id + '"><div><b>' + esc(a.t) + '</b><span>' + esc(a.s) + '</span></div>' + I(P.next, 'fl') + '</a>'; }
  function crumbs(c, t) { return '<div class="cr"><a href="#">' + L('الدليل', 'Guide') + '</a>' + I(P.next, 'fl') + (t ? '<a href="#c-' + c[0] + '">' + cn(c) + '</a>' : '<span>' + cn(c) + '</span>') + '</div>'; }

  function top() {
    var dk = root.classList.contains('dark');
    $('top').innerHTML = '<button class="b ic mn" id="mn" type="button" aria-label="' + L('قائمة الدليل', 'Guide menu') + '">' + I(P.menu) + '</button><a class="logo" href="#"><img src="/android-icon-192x192.png" alt=""><b>' + L('دليل {{ar}}', '{{en}} guide') + '</b></a><span class="sp"></span>' +
      '<button class="b sr" id="sr" type="button" aria-label="' + L('ابحث في الدليل', 'Search the guide') + '">' + I(P.find) + '<span>' + L('ابحث', 'Search') + '</span><kbd>/</kbd></button>' +
      '<button class="b" id="lg" type="button" lang="' + L('en', 'ar') + '">' + L('English', 'العربية') + '</button><button class="b ic" id="th" type="button" aria-label="' + (dk ? L('الوضع الفاتح', 'Light mode') : L('الوضع الداكن', 'Dark mode')) + '">' + I(dk ? P.sun : P.moon) + '</button>' +
      '<a class="b go" href="/app" aria-label="' + L('افتح النظام', 'Open the system') + '"><span>' + L('افتح النظام', 'Open the system') + '</span>' + I(P.open, 'fl') + '</a>';
    $('skip').textContent = L('إلى المحتوى', 'Skip to content');
    $('sr').onclick = search; $('mn').onclick = function () { root.classList.toggle('menu'); };
    $('lg').onclick = function () { l = L('en', 'ar'); st('sb_help_l', l); root.lang = l; root.dir = L('rtl', 'ltr'); if (Q.get('l')) { Q.delete('l'); history.replaceState(null, '', location.pathname + (Q + '' ? '?' + Q : '') + location.hash); } load(); };
    $('th').onclick = function () { st('color_scheme', root.classList.toggle('dark') ? 'dark' : 'light'); top(); };
  }
  function side(a, c) {
    return '<nav class="side" aria-label="' + L('أقسام الدليل', 'Guide sections') + '">' + C.map(function (k) {
      return '<details' + (k === c ? ' open' : '') + '><summary><i style="--c:' + k[1] + '">' + I(P[k[0]]) + '</i>' + cn(k) + I(P.down, 'ch') + '</summary><ul>' + inCat(k[0]).map(function (x) { return '<li><a href="#' + x.id + '"' + (x === a ? ' aria-current="page"' : '') + '>' + esc(x.t) + '</a></li>'; }).join('') + '</ul></details>';
    }).join('') + '</nav>';
  }
  function home() {
    document.title = L('دليل الاستخدام | {{ar}}', 'User guide | {{en}}');
    $('app').innerHTML = '<main id="main" tabindex="-1"><section class="hero"><h1>' + L('كيف نساعدك؟', 'How can we help?') + '</h1><p>' + L('كل ما تحتاجه لاستخدام نظام المحادثات، خطوة بخطوة.', 'Everything you need to use the chat system, step by step.') + '</p>' +
      '<button class="big" id="big" type="button">' + I(P.find) + '<span>' + L('ابحث: قالب، تذكرة، إشعارات…', 'Search: template, ticket, notifications…') + '</span><kbd>/</kbd></button>' +
      '<div class="pop">' + ['reply', 'whatsapp-24h', 'ticket-new', 'notifications-on'].map(function (k) { return byId[k] ? '<a href="#' + k + '">' + esc(byId[k].t) + '</a>' : ''; }).join('') + '</div></section><div class="wrap"><h2>' + L('الأقسام', 'Sections') + '</h2><div class="cats">' +
      C.map(function (c) { return '<a class="cat" href="#c-' + c[0] + '"><i style="--c:' + c[1] + '">' + I(P[c[0]]) + '</i><b>' + cn(c) + '</b><span>' + L(c[4], c[5]) + '</span><small>' + num(inCat(c[0]).length) + '</small></a>'; }).join('') +
      '</div><h2>' + L('ابدأ بهذه المقالات', 'Good first reads') + '</h2><div class="rec">' + D.filter(function (a) { return a.rec; }).slice(0, 10).map(row).join('') + '</div>' + ask() + '</div></main>';
    $('big').onclick = search;
  }
  function ask() { return '<div class="ask"><div><b>' + L('لم تجد الجواب؟', "Didn't find the answer?") + '</b><p>' + L('أرسل تذكرة وسيتابعها مدير النظام.', 'Send a ticket and the system administrator will follow it.') + '</p></div><a class="b go" href="/tickets-portal/">' + L('إرسال تذكرة', 'Send a ticket') + '</a></div>'; }
  function category(c) {
    document.title = cn(c) + L(' | دليل {{ar}}', ' | {{en}} guide');
    $('app').innerHTML = '<div class="in">' + side(null, c) + '<main class="p" id="main" tabindex="-1">' + crumbs(c) + '<h1>' + cn(c) + '</h1><p class="s">' + L(c[4], c[5]) + '</p><div class="list">' + inCat(c[0]).map(row).join('') + '</div></main></div>';
  }
  function article(a) {
    var c = cat(a.cat), i = D.indexOf(a), p = D[i - 1], n = D[i + 1], toc = a.toc.length > 1, mins = Math.max(1, Math.round(a.x.split(' ').length / 160));
    document.title = a.t + L(' | دليل {{ar}}', ' | {{en}} guide');
    $('app').innerHTML = '<div class="in' + (toc ? ' toc' : '') + '">' + side(a, c) + '<main class="p" id="main" tabindex="-1">' + crumbs(c, 1) + '<h1>' + esc(a.t) + '</h1><p class="s">' + esc(a.s) + '</p>' +
      '<div class="t">' + (a.go && '{{account}}' ? '<a class="b" href="/app/accounts/{{account}}/' + a.go + '">' + L('افتح هذه الصفحة في النظام', 'Open this page in the system') + I(P.open, 'fl') + '</a>' : '') + '<span>' + L('قراءة ' + (mins === 1 ? 'دقيقة' : mins === 2 ? 'دقيقتين' : mins + ' دقائق'), mins + ' min read') + (a.adm ? L(' · للمديرين', ' · For administrators') : '') + '</span></div>' +
      '<div class="art">' + a.h + '</div><div class="nx">' + (p ? '<a href="#' + p.id + '"><small>' + L('السابق', 'Previous') + '</small><b>' + esc(p.t) + '</b></a>' : '') + (n ? '<a href="#' + n.id + '"><small>' + L('التالي', 'Next') + '</small><b>' + esc(n.t) + '</b></a>' : '') + '</div>' +
      '<p class="end">' + L('ما زلت بحاجة إلى مساعدة؟ ', 'Still need help? ') + '<a href="/tickets-portal/">' + L('أرسل تذكرة', 'Send a ticket') + '</a></p></main>' +
      (toc ? '<aside><b>' + L('في هذه الصفحة', 'On this page') + '</b>' + a.toc.map(function (t) { return '<a href="#' + a.id + '/' + t[0] + '" data-s="' + t[0] + '">' + esc(t[1]) + '</a>'; }).join('') + '</aside>' : '') + '</div>';
    [].forEach.call(document.querySelectorAll('.note'), function (e) { e.insertAdjacentHTML('afterbegin', I(e.classList.contains('tip') ? P.tip : P.warn)); });
    [].forEach.call(document.querySelectorAll('.tb table'), function (t) {   // on a phone each row becomes a small card, so the cells carry their heading
      var h = [].map.call(t.querySelectorAll('th'), function (x) { return x.textContent; });
      [].forEach.call(t.querySelectorAll('tbody tr'), function (r) { [].forEach.call(r.children, function (d, j) { if (j && h[j]) d.setAttribute('data-h', h[j]); }); });
    });
    var links = [].slice.call(document.querySelectorAll('aside a')), heads = [].slice.call(document.querySelectorAll('.art h2'));
    onscroll = links.length ? function () { var k = 0; heads.forEach(function (h, j) { if (h.getBoundingClientRect().top < 130) k = j; }); if (innerHeight + scrollY > document.body.scrollHeight - 4) k = heads.length - 1; links.forEach(function (x, j) { x.classList.toggle('on', j === k); }); } : null; if (onscroll) onscroll();
    [].slice.call(document.querySelectorAll('.art img'), 0, 2).forEach(function (m, j) { m.loading = 'eager'; if (!j) m.fetchPriority = 'high'; });
    later(function () { [].forEach.call(document.querySelectorAll('.art img'), function (m) { m.loading = 'eager'; }); if (n) warm(n); });
    var on = document.querySelector('.side [aria-current]'), nav = document.querySelector('.side'); if (on && nav.scrollHeight > nav.clientHeight) nav.scrollTop = on.offsetTop - nav.clientHeight / 2;
  }

  // Pictures are fetched before they are needed: the rest of this article and the next one when the page is idle, any other when the pointer reaches its link
  var warmed = {}, slow = navigator.connection && navigator.connection.saveData;
  function later(f) { if (!slow) setTimeout(function () { (window.requestIdleCallback || setTimeout)(f); }, 700); }
  function warm(a) { if (!a || slow || warmed[l + a.id]) return; warmed[l + a.id] = 1; var d = new DOMParser().parseFromString(a.h, 'text/html'); [].slice.call(d.querySelectorAll('picture'), 0, 4).forEach(function (p) { var s = p.querySelector('source'), m = new Image(); m.sizes = s.sizes; m.srcset = s.srcset; }); }
  ['pointerover', 'touchstart', 'focusin'].forEach(function (t) { document.addEventListener(t, function (e) { var x = e.target.closest && e.target.closest('a[href^="#"]'); if (x) warm(byId[x.getAttribute('href').slice(1).split('/')[0]]); }, { passive: true }); });

  function route(first) {
    var h; try { h = decodeURIComponent(location.hash.slice(1)); } catch (e) { h = ''; }
    if (h === 'main') return;
    var part = h.split('/'), k = part[0], a = byId[k], c = k.slice(0, 2) === 'c-' && cat(k.slice(2)), key = l + (a ? a.id : c ? h : '');
    root.classList.remove('menu'); if ($('find').open) $('find').close();
    if (key !== cur) { onscroll = null; if (a) article(a); else if (c) category(c); else home(); cur = key; if (!part[1]) scrollTo(0, 0); if (!first) $('main').focus({ preventScroll: true }); }
    if (part[1] && $(part[1])) $(part[1]).scrollIntoView(); else if (a && !first) scrollTo(0, 0);
  }

  function search() {
    var f = $('find'), sel = 0;
    f.innerHTML = '<div class="fi">' + I(P.find) + '<input type="search" id="q" autocomplete="off" enterkeyhint="search" placeholder="' + L('اكتب كلمة أو سؤالاً', 'Type a word or a question') + '" aria-label="' + L('ابحث في الدليل', 'Search the guide') + '"><button class="b ic" type="button" id="qx" aria-label="' + L('إغلاق', 'Close') + '">' + I(P.x) + '</button></div><div class="fr" id="qr" aria-live="polite"></div>';
    var q = $('q'), r = $('qr');
    function mark(t, ws) {   // highlight on the original text: walk it letter by letter so accents and hamza do not break the match
      var n = '', at = []; for (var i = 0; i < t.length; i++) { var y = nrm(t[i]); for (var j = 0; j < y.length; j++) { n += y[j]; at.push(i); } } at.push(t.length);
      var on = {}; ws.forEach(function (w) { var p = n.indexOf(w); while (p >= 0) { for (var z = at[p]; z < at[p + w.length]; z++) on[z] = 1; p = n.indexOf(w, p + w.length); } });
      var o = '', m = 0; for (i = 0; i < t.length; i++) { if (!!on[i] !== !!m) { o += m ? '</mark>' : '<mark>'; m = !m; } o += esc(t[i]); } return o + (m ? '</mark>' : '');
    }
    function draw() {
      var ws = nrm(q.value).split(/[\s،,؟?.]+/).filter(function (w) { return w.length > 1; }).map(function (w) { return l === 'ar' && w.length > 4 ? w.replace(/^(ال|وال|بال)/, '') : w; }), hits; sel = 0;
      if (!ws.length) hits = D.filter(function (a) { return a.rec; }).slice(0, 7).map(function (a) { return [1, a]; });
      else hits = D.map(function (a) { var t = nrm(a.t), s = nrm(a.s), x = nrm(a.x), al = a.also.join(' '), n = 0, all = ws.every(function (w) { var v = (t.indexOf(w) >= 0 ? 40 : 0) + (s.indexOf(w) >= 0 ? 12 : 0) + (al.indexOf(w) >= 0 ? 15 : 0) + Math.min(8, x.split(w).length - 1); n += v; return v; }); return [all ? n : 0, a]; }).filter(function (h) { return h[0]; }).sort(function (a, b) { return b[0] - a[0]; }).slice(0, 12);
      r.innerHTML = hits.length ? hits.map(function (h, i) {
        var a = h[1], x = a.s, p = -1; if (ws.length && !ws.some(function (w) { return nrm(a.s).indexOf(w) >= 0; })) { ws.some(function (w) { p = nrm(a.x).indexOf(w); return p >= 0; }); if (p >= 0) x = (p > 40 ? '…' : '') + a.x.slice(p > 40 ? a.x.indexOf(' ', p - 40) + 1 : 0, p + 90) + '…'; }
        return '<a href="#' + a.id + '"' + (i ? '' : ' class="on"') + '><small>' + cn(cat(a.cat)) + '</small><b>' + mark(a.t, ws) + '</b><span>' + mark(x, ws) + '</span></a>';
      }).join('') : '<p>' + L('لا توجد نتائج. جرّب كلمة أخرى مثل «قالب» أو «وسم».', 'No results. Try another word, such as "template" or "label".') + '</p>';
      r.scrollTop = 0;
    }
    q.oninput = draw; $('qx').onclick = function () { f.close(); };
    q.onkeydown = function (e) {
      var a = r.querySelectorAll('a'); if (!a.length) return;
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); a[sel].classList.remove('on'); sel = (sel + (e.key === 'ArrowDown' ? 1 : a.length - 1)) % a.length; a[sel].classList.add('on'); a[sel].scrollIntoView({ block: 'nearest' }); }
      else if (e.key === 'Enter' && !e.isComposing) { e.preventDefault(); location.hash = a[sel].getAttribute('href'); f.close(); }
    };
    r.onclick = function (e) { if (e.target.closest('a')) f.close(); };
    draw(); if (!f.open) f.showModal(); q.focus();
  }
  ['find', 'zoom'].forEach(function (i) { $(i).addEventListener('click', function (e) { if (e.target === this || i === 'zoom') this.close(); }); });
  document.addEventListener('click', function (e) { var b = e.target.closest('.pic'), m; if (!b) return; m = b.querySelector('img'); $('zoom').innerHTML = '<button type="button" aria-label="' + L('إغلاق', 'Close') + '">' + I(P.x) + '</button><img src="' + b.dataset.big + '" alt="' + esc(m.alt) + '">'; $('zoom').showModal(); });
  document.addEventListener('keydown', function (e) { if (/INPUT|TEXTAREA/.test(e.target.tagName) || $('find').open) return; if (e.key === '/' || e.key === 'k' && (e.ctrlKey || e.metaKey)) { e.preventDefault(); search(); } });

  function load() {
    var want = l; top();
    (window.GD && GD[0] === want ? GD[1] : fetch('content.' + want + '.json?v=' + GV).then(function (r) { if (!r.ok) throw 0; return r.json(); })).then(function (d) {
      if (want !== l) return; D = []; C.forEach(function (c) { d.forEach(function (a) { if (a.cat === c[0]) D.push(a); }); }); byId = {};
      D.forEach(function (a) { a.also.forEach(function (x) { byId[x] = a; }); }); D.forEach(function (a) { byId[a.id] = a; }); cur = ''; route(true);
    }).catch(function () { $('app').innerHTML = '<main id="main" class="p" tabindex="-1"><h1>' + L('تعذر فتح الدليل', 'The guide could not open') + '</h1><p class="s">' + L('تأكد من الإنترنت ثم أعد تحميل الصفحة.', 'Check your internet, then reload the page.') + '</p></main>'; });
  }
  addEventListener('hashchange', function () { route(false); });
  load();
})();
