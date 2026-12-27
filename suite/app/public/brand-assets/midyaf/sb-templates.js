/* WhatsApp templates a person can understand (owner, 24 Dec 2026: "very strange to any user and not understandable"), loaded by vueapp.html.erb.
   Chatwoot shows the raw template: its file name, HEADER / BODY, *stars* and {{1}}. Here each one is drawn as the message the guest sees, with a
   plain name, and each box says what to write in it. Templates the system sends by itself (tickets, rating, website form) are left out of the two
   lists for guests; Settings > Templates still shows them, marked «آلي». A new template needs no change here: give it a line in NAMES for a nicer
   name. Raise v= in vueapp.html.erb when this changes. */
(function () {
  var NAMES = [
    [/^midyaf_tickets_summary/, 'ملخص التذاكر الصباحي', 'Morning ticket summary', 1], [/^midyaf_ticket_new/, 'تذكرة جديدة', 'New ticket', 1], [/^midyaf_ticket_(overdue|late)/, 'تذكرة متأخرة', 'Late ticket', 1],
    [/^midyaf_ticket_closed/, 'تذكرة مغلقة', 'Closed ticket', 1], [/^midyaf_ticket_resolved/, 'تذكرة محلولة', 'Resolved ticket', 1], [/^midyaf_ticket/, 'تنبيه تذكرة', 'Ticket alert', 1],
    [/^new_form_submission/, 'نموذج جديد من الموقع', 'New website form', 1], [/^customer_satisfaction_survey/, 'طلب تقييم الخدمة', 'Rating request', 1],
    [/^guest_follow_?up/, 'متابعة طلب الضيف', 'Follow up a request'], [/^guest_booking/, 'بخصوص الحجز', 'About a booking'], [/^guest_missed/, 'نعتذر عن التأخر', 'Sorry for the delay']
  ];
  var css = `
.sb-tp { display: grid; gap: 10px; text-align: start; } .sb-tp .h { display: flex; align-items: center; gap: 8px; min-width: 0; } .sb-tp .h b { font-size: 14px; line-height: 20px; font-weight: 600; color: rgb(var(--slate-12)); } .sb-tp .h i { flex: none; padding: 2px 8px; border-radius: 99px; background: rgba(var(--alpha-2)); color: rgb(var(--slate-11)); font-size: 12px; line-height: 16px; font-style: normal; }
.sb-wa { max-width: 340px; border-radius: var(--sb-r3, 14px); border-start-start-radius: 4px; background: #e2f7da; color: #122b1b; font-size: 14px; line-height: 21px; overflow: hidden; } .dark .sb-wa { background: #144d37; color: #ecf8f0; } .sb-wa > div { padding: 10px 12px; white-space: pre-line; overflow-wrap: anywhere; } .sb-wa b { font-weight: 600; } .sb-wa b.t { display: block; margin-bottom: 4px; } .sb-wa small { display: block; margin-top: 6px; font-size: 12px; line-height: 16px; opacity: .72; }
.sb-wa mark { padding: 1px 6px; border-radius: 6px; background: rgb(255 255 255 / .78); color: #0b5fcb; } .dark .sb-wa mark { background: rgb(0 0 0 / .28); color: #a9d0ff; } .sb-wa mark.on { background: none; padding: 0; color: inherit; font-weight: 600; } .sb-wa .b { display: block; padding: 9px 12px; border-top: 1px solid rgb(0 0 0 / .09); text-align: center; color: #0a6fd6; font-weight: 500; } .dark .sb-wa .b { border-color: rgb(255 255 255 / .12); color: #8fc3ff; }
[data-sb-tl] > div > button { padding: 14px !important; border: 1px solid rgb(var(--border-weak)); border-radius: var(--sb-r3, 14px) !important; } [data-sb-tl] > div > button > div:not(.sb-tp), [data-sb-tl] > div > hr, [data-sb-to] > :not(.sb-tp) { display: none !important; } [data-sb-tl] > div[data-sb-hide], [data-sb-to][data-sb-hide] { display: none !important; }
[data-sb-tl] { display: grid; gap: 10px; align-content: start; max-height: min(56dvh, 520px) !important; background: none !important; outline: 0 !important; padding: 1px !important; } .sb-tn { padding: 24px 16px; text-align: center; color: rgb(var(--slate-11)); font-size: 14px; line-height: 22px; text-wrap: balance; } .sb-tn b { display: block; color: rgb(var(--slate-12)); font-weight: 600; }
[data-sb-tf] { background: none !important; padding: 0 !important; } [data-sb-tf] > :not(.sb-tp) { display: none !important; } [data-sb-tw] p.font-semibold { display: none; }
[data-sb-l] { display: grid !important; grid-template-columns: minmax(0, 1fr); gap: 4px; margin-bottom: 12px !important; } [data-sb-l]::before { content: attr(data-sb-l); font-size: 13px; line-height: 20px; font-weight: 500; color: rgb(var(--slate-12)); text-align: start; }
.sb-auto { flex: none; padding: 2px 8px; border-radius: 99px; background: rgba(var(--alpha-2)); color: rgb(var(--slate-11)); font-size: 12px; line-height: 16px; } @media (max-width: 767px) { [data-sb-l] input { font-size: 16px !important; min-height: 44px; } }
`;
  function L(a, e) { return document.querySelector('#app[dir="rtl"]') ? a : e; }
  function esc(x) { return String(x == null ? '' : x).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function get() { return window.SB_MENU.vueApp().config.globalProperties.$store.getters; }
  function all() { var o = []; (get()['inboxes/getInboxes'] || []).forEach(function (i) { [].concat(i.message_templates || []).forEach(function (t) { if (t && t.name) o.push(t); }); }); return o; }
  function find(name, lang) { var m = all().filter(function (t) { return t.name === name; }); return m.find(function (t) { return t.language === lang; }) || m[0]; }
  function known(n) { return NAMES.find(function (x) { return x[0].test(n); }); }
  function auto(n) { var k = known(n); return !!(k && k[3]); }
  function title(n) { var k = known(n); return k ? L(k[1], k[2]) : n.replace(/^midyaf_/, '').replace(/_v?\d+$/, '').replace(/_/g, ' '); }
  function full(n) { var v = n.match(/_v?(\d+)$/); return title(n) + (v ? L(' (إصدار ', ' (version ') + v[1] + ')' : ''); }
  function part(t, k) { return (t.components || []).find(function (c) { return String(c.type).toUpperCase() === k; }) || {}; }
  // the example approved with the template, for box number i (or box called key)
  function sample(c, key, i) {
    var e = c.example || {}, n = [].concat(e.body_text_named_params || [], e.header_text_named_params || []).find(function (x) { return x.param_name === key; }); if (n) return n.example;
    var l = c.type && String(c.type).toUpperCase() === 'HEADER' ? e.header_text : (e.body_text || [])[0]; return (l || [])[i] || '';
  }
  function keys(text) { var o = []; String(text || '').replace(/{{\s*([^}]+?)\s*}}/g, function (m, k) { if (o.indexOf(k) < 0) o.push(k); }); return o; }
  // what to write: the word before the box («الفرع: {{1}}»), a name after a greeting, else its number
  function label(c, k, i) {
    var t = String(c.text || '').replace(/[*_~]/g, ''), at = t.indexOf('{{' + k + '}}'), before = at < 0 ? '' : t.slice(0, at).split('\n').pop(), m = before.match(/([^:،,.]{2,40})[:：]\s*$/);
    if (/(مرحب[اً]*|أهل[اً]*|عزيز[يت]*|الأستاذ|ضيفنا|hello|hi|dear)\s*(بك\s*)?$/i.test(before.trim())) return L('اسم الضيف', 'Guest name'); if (m) return m[1].trim(); if (!/^\d+$/.test(k)) return k.replace(/_/g, ' ');
    return L('الخانة ', 'Box ') + (i + 1);
  }
  function rich(text, c, vals) {
    var ks = keys(text), h = esc(text).replace(/{{\s*([^}]+?)\s*}}/g, function (m, k) { var i = ks.indexOf(k), v = vals && vals[k]; return '<mark' + (v ? ' class="on"' : '') + '><bdi>' + esc(v || sample(c, k, i) || label(c, k, i)) + '</bdi></mark>'; });
    return h.replace(/\*([^*\n]+)\*/g, '<b>$1</b>').replace(/(^|\s)_([^_\n]+)_(?=\s|$)/g, '$1<em>$2</em>');
  }
  var MEDIA = { IMAGE: ['صورة', 'Picture'], VIDEO: ['مقطع فيديو', 'Video'], DOCUMENT: ['ملف', 'File'], LOCATION: ['موقع على الخريطة', 'Location'] };
  function bubble(t, hv, bv) {
    var h = part(t, 'HEADER'), b = part(t, 'BODY'), f = part(t, 'FOOTER'), n = part(t, 'BUTTONS'), md = MEDIA[h.format];
    return '<div class="sb-wa" dir="auto"><div dir="auto">' + (h.text ? '<b class="t">' + rich(h.text, h, hv) + '</b>' : md ? '<b class="t">[' + L(md[0], md[1]) + ']</b>' : '') + rich(b.text, b, bv) + (f.text ? '<small>' + esc(f.text) + '</small>' : '') + '</div>' + (n.buttons || []).map(function (x) { return '<span class="b" dir="auto">' + esc(x.text) + '</span>'; }).join('') + '</div>';
  }
  function lang(t) { try { return new Intl.DisplayNames([L('ar', 'en')], { type: 'language' }).of(String(t.language).replace('_', '-')); } catch (e) { return t.language; } }
  function head(t) { var other = String(t.language).slice(0, 2) !== L('ar', 'en'); return '<div class="h"><b dir="auto">' + esc(title(t.name)) + '</b>' + (other ? '<i>' + esc(lang(t)) + '</i>' : '') + '</div>'; }
  function own(el, html, k) { var o = el.querySelector(':scope > .sb-tp'); if (o && o.dataset.k === k) return; if (o) o.remove(); o = document.createElement('div'); o.className = 'sb-tp'; o.dataset.k = k; o.setAttribute('data-sb-own', ''); o.innerHTML = html; el.appendChild(o); }
  function nothing(box, on, before) {
    var n = box.querySelector(':scope > .sb-tn'); if (!on) { if (n) n.remove(); return; } if (n) return;
    n = document.createElement('div'); n.className = 'sb-tn'; n.setAttribute('data-sb-own', ''); n.innerHTML = '<b>' + L('لا يوجد قالب مناسب للضيوف', 'No template for guests yet') + '</b>' + L('يمكنك الرد عندما يكتب الضيف مرة أخرى.', 'You can reply when the guest writes again.'); box.appendChild(n);
  }
  function lists() {
    document.querySelectorAll('.max-h-\\[18\\.75rem\\]').forEach(function (box) {   // from a chat
      var rows = [].filter.call(box.children, function (d) { return d.querySelector(':scope > button'); }), shown = 0; if (!rows.length && !box.hasAttribute('data-sb-tl')) return; box.setAttribute('data-sb-tl', ''); var q = box.parentElement.querySelector('input[type="search"]'), ph = L('ابحث في القوالب', 'Search templates'); if (q && q.placeholder !== ph) q.placeholder = ph;
      rows.forEach(function (d) { var b = d.querySelector(':scope > button'), p = b.querySelector('p.text-sm'), s = b.querySelector('p.text-sm + span'), n = p && p.textContent.trim(), t = n && find(n, s && s.textContent.split(':').pop().trim()); if (!t) { shown++; return; } d.toggleAttribute('data-sb-hide', auto(n)); if (auto(n)) return; shown++; own(b, head(t) + bubble(t), n + t.language + L(1, 0)); });
      nothing(box, rows.length && !shown);
    });
    document.querySelectorAll('.w-\\[21\\.875rem\\]').forEach(function (box) {       // from «رسالة جديدة»
      var rows = [].filter.call(box.children, function (d) { return d.matches('.cursor-pointer') && d.querySelector(':scope > p.line-clamp-2'); }), shown = 0; if (!rows.length) return;
      rows.forEach(function (d) { var n = d.querySelector(':scope > span').textContent.trim(), tx = d.querySelector(':scope > p').textContent.trim(), t = all().find(function (x) { return x.name === n && String(part(x, 'BODY').text || '').trim() === tx; }) || find(n); if (!t) { shown++; return; } d.setAttribute('data-sb-to', ''); d.toggleAttribute('data-sb-hide', auto(n)); if (auto(n)) return; shown++; own(d, head(t) + bubble(t), n + t.language + L(1, 0)); });
      nothing(box, !shown);
    });
  }
  function guest() { try { var n = (((get().getSelectedChat || {}).meta || {}).sender || {}).name || ''; return /\d{5}/.test(n) ? '' : n.trim(); } catch (e) { return ''; } }
  function form() {
    document.querySelectorAll('.bg-n-alpha-black2.p-4.mb-4').forEach(function (card) {
      var h3 = card.querySelector('h3'), n = h3 && h3.textContent.trim(), sp = card.querySelector('h3 + span'), t = n && find(n, sp && sp.textContent.split(':').pop().trim()), w = card.nextElementSibling; if (!t) return;
      card.setAttribute('data-sb-tf', ''); var hv = {}, bv = {}, H = part(t, 'HEADER'), B = part(t, 'BODY'), ins = w && !w.matches('footer') ? [].slice.call(w.querySelectorAll('input')) : [], hk = H.text ? keys(H.text) : [], bk = keys(B.text);
      if (H.format && MEDIA[H.format]) ins = ins.slice(H.format === 'DOCUMENT' ? 2 : 1);
      if (ins.length) w.setAttribute('data-sb-tw', '');
      ins.forEach(function (el, i) {
        var inH = i < hk.length, j = inH ? i : i - hk.length, c = inH ? H : B, k = (inH ? hk : bk)[j], row = el.closest('.mb-2\\.5'), lb = k == null ? L('نهاية رابط الزر', 'End of the button link') : label(c, k, j), ex = k == null ? '' : sample(c, k, j);
        if (row && row.getAttribute('data-sb-l') !== lb) { row.setAttribute('data-sb-l', lb); el.setAttribute('aria-label', lb); el.setAttribute('dir', 'auto'); }
        var ph = ex ? L('مثال: ', 'Example: ') + ex : ''; if (el.placeholder !== ph) el.placeholder = ph;
        if (lb === L('اسم الضيف', 'Guest name') && !el.dataset.sbf) { el.dataset.sbf = 1; var g = !el.value && document.querySelector('.conversation-details-wrap') && guest(); if (g) { el.value = g; el.dispatchEvent(new Event('input', { bubbles: true })); } }
        if (k != null && el.value) (inH ? hv : bv)[k] = el.value;
      });
      own(card, head(t) + bubble(t, hv, bv), n + t.language + L(1, 0) + JSON.stringify([hv, bv]));
      var md = card.closest('.modal-content'), p = (md = md && md.parentElement) && [].find.call(md.querySelectorAll('p'), function (x) { return x.textContent.indexOf(n) >= 0 && !x.closest('.sb-tp'); }); if (p) p.textContent = ins.length ? L('املأ الخانات، وشاهد الرسالة كما تصل إلى الضيف.', 'Fill in the boxes and see the message as the guest gets it.') : L('هكذا تصل الرسالة إلى الضيف.', 'This is how the guest gets the message.');
    });
  }
  function settings() {
    if (!/\/settings\/templates/.test(location.pathname)) return;
    document.querySelectorAll('main .divide-y > .group.cursor-pointer .text-heading-3, .sb-tset').forEach(function (e) {
      var n = e.dataset.sbN && full(e.dataset.sbN) === e.textContent.trim() ? e.dataset.sbN : e.textContent.trim(); if (!known(n)) return;
      if (e.dataset.sbN !== n || e.textContent.trim() !== full(n)) { e.dataset.sbN = n; e.title = n; e.classList.add('sb-tset'); e.firstChild.nodeValue = full(n); }
      var g = e.parentElement.querySelector(':scope > .sb-auto'), txt = L('آلي', 'Automatic'); if (auto(n) !== !!g || g && g.textContent !== txt) { if (g) g.remove(); if (auto(n)) { g = document.createElement('span'); g.className = 'sb-auto'; g.setAttribute('data-sb-own', ''); g.textContent = txt; e.after(g); } }
    });
  }
  // for the 24-hour message: is there anything a person could send in this chat?
  window.SB_TPL = { any: function (inbox) { try { return [].concat((get()['inboxes/getFilteredWhatsAppTemplates'](inbox)) || []).some(function (t) { return !auto(t.name); }); } catch (e) { return true; } } };
  var st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);
  function run() { if (!window.SB_MENU || !document.querySelector('#app')) return; try { lists(); form(); settings(); } catch (e) { if (window.SB_DEBUG) console.error(e); } }
  setInterval(run, 250); window.SB_DRAW(run); document.addEventListener('input', function (e) { if (e.target.closest && e.target.closest('[data-sb-tw]')) setTimeout(run, 0); }, true); document.addEventListener('click', function () { setTimeout(run, 30); }, true);
})();
