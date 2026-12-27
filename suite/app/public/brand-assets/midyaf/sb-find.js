/* Find everything, and the media of a chat (owner, 24 Dec 2026), loaded by vueapp.html.erb. Server: deploy/patches/midyaf_find.rb.
   1. Search: the magnifier in the menu, Ctrl+K / ⌘K and the /search address open one window that looks through every message ever written.
   2. Media: under the name of the guest two tabs, «المحادثة» and «الوسائط»: pictures and videos, files, links, voice messages, like in WhatsApp.
   Both can jump to the exact message, however old it is. Raise v= in vueapp.html.erb when this changes. */
(function () {
  var css = `
#sb-find-b { position: fixed; inset: 0; z-index: 10050; display: flex; justify-content: center; align-items: flex-start; padding: 9vh 16px 16px; background: rgb(0 0 0 / .42); }
#sb-find { width: min(680px, 100%); max-height: 80vh; display: flex; flex-direction: column; overflow: hidden; border: 1px solid rgb(var(--border-weak)); border-radius: var(--sb-r3, 14px); background: rgb(var(--solid-1)); box-shadow: 0 24px 70px rgb(0 0 0 / .3); }
:is(#sb-find, #sb-media, #sb-mt) { --ln: rgb(var(--slate-4)); --mut: rgb(var(--slate-11)); font-family: var(--sb-font); font-size: 14px; line-height: 22px; color: rgb(var(--slate-12)); }
:is(#sb-find, #sb-media, #sb-mt, #sb-view) :is(*, *::before) { box-sizing: border-box; } :is(#sb-find, #sb-media, #sb-mt, #sb-view) :is(button, input, select) { font: inherit; color: inherit; margin: 0; } :is(#sb-find, #sb-media, #sb-mt) button { cursor: pointer; border: 0; background: none; padding: 0; } :is(#sb-find, #sb-media, #sb-mt, #sb-view) :is(button, a, select):focus-visible { outline: 2px solid #2781f6; outline-offset: -2px; }
#sb-find .top { display: flex; align-items: center; gap: 10px; padding: 0 16px; min-height: 54px; } #sb-find .top > i { flex: none; width: 18px; height: 18px; color: var(--mut); } #sb-find .top input { flex: 1; min-width: 0; height: 54px; padding: 0; border: 0 !important; outline: 0 !important; box-shadow: none !important; background: none; font-size: 16px; } #sb-find .top input::placeholder { color: var(--mut); opacity: 1; } #sb-find .top input::-webkit-search-cancel-button { display: none; }
#sb-find .x { display: grid; place-items: center; width: 32px; height: 32px; border-radius: var(--sb-r1, 8px); color: var(--mut); } #sb-find .x:hover { background: rgba(var(--alpha-2)); }
#sb-find .fl { display: flex; align-items: center; gap: 6px; padding: 0 12px 10px; border-bottom: 1px solid var(--ln); overflow-x: auto; scrollbar-width: none; } #sb-find .fl::-webkit-scrollbar { display: none; } #sb-find .fl button { flex: none; height: 30px; padding: 0 11px; border-radius: 99px; background: rgba(var(--alpha-2)); font-size: 13px; white-space: nowrap; } #sb-find .fl button[aria-pressed="true"] { background: #2781f6; color: #fff; } #sb-find .fl select { flex: none; height: 30px; max-width: 150px; padding-block: 0; padding-inline: 10px 28px; border: 1px solid var(--ln); border-radius: 99px; background-color: transparent; font-size: 13px; line-height: 20px; } #sb-find .fl .gap { flex: 1; min-width: 4px; }
#sb-find .res { flex: 1; min-height: 0; overflow: auto; padding: 6px; } #sb-find h3 { margin: 0; padding: 8px 10px 4px; font-size: 12px; line-height: 18px; font-weight: 500; color: var(--mut); }
#sb-find .it { display: flex; align-items: flex-start; gap: 10px; width: 100%; padding: 9px 10px; border-radius: var(--sb-r2, 10px); text-align: start; } #sb-find .it:is(:hover, .on) { background: rgba(var(--alpha-2)); } #sb-find .it > i { flex: none; width: 16px; height: 16px; margin-top: 3px; } #sb-find .it > div { flex: 1; min-width: 0; } #sb-find .l1 { display: flex; align-items: baseline; gap: 6px; font-size: 13px; line-height: 20px; color: var(--mut); } #sb-find .l1 b { font-weight: 500; color: rgb(var(--slate-12)); overflow: hidden; overflow: clip visible; min-width: 0; text-overflow: ellipsis; white-space: nowrap; } #sb-find .l1 span { overflow: hidden; overflow: clip visible; min-width: 0; text-overflow: ellipsis; white-space: nowrap; } #sb-find .l1 time { flex: none; margin-inline-start: auto; padding-inline-start: 8px; font-size: 12px; }
#sb-find .tx { display: -webkit-box; -webkit-box-orient: vertical; -webkit-line-clamp: 2; overflow: hidden; overflow-wrap: anywhere; } #sb-find .tx + .tx { font-size: 13px; color: var(--mut); } #sb-find mark { padding: 0 1px; border-radius: 3px; background: #ffe48a; color: #1c1d1f; } #sb-find .nt { flex: none; padding: 0 7px; border-radius: 99px; background: rgb(255 197 61 / .22); font-size: 12px; line-height: 18px; color: rgb(var(--slate-12)); }
#sb-find .em { padding: 28px 16px; text-align: center; color: var(--mut); } #sb-find .em b { display: block; font-weight: 500; color: rgb(var(--slate-12)); } #sb-find .mo { display: block; width: 100%; height: 38px; border-radius: var(--sb-r2, 10px); color: #2781f6 !important; } #sb-find .mo:hover { background: rgba(var(--alpha-2)); }
#sb-find footer { display: flex; align-items: center; gap: 14px; padding: 8px 16px; border-top: 1px solid var(--ln); font-size: 12px; line-height: 18px; color: var(--mut); } #sb-find footer kbd { font: inherit; padding: 0 5px; border: 1px solid var(--ln); border-radius: 5px; } #sb-find footer button { margin-inline-start: auto; font-size: 12px; color: #2781f6; }
@media (max-width: 767px) { #sb-find-b { padding: 0; background: rgb(var(--solid-1)); } #sb-find { width: 100%; max-height: none; height: 100%; border: 0; border-radius: 0; box-shadow: none; padding-top: env(safe-area-inset-top); } #sb-find footer { display: none; } #sb-find .fl button, #sb-find .fl select { height: 36px; } #sb-find .fl select { font-size: 16px; zoom: .82; height: 44px; } #sb-find .res { padding-bottom: calc(16px + env(safe-area-inset-bottom)); } #sb-find .x { width: 40px; height: 40px; } }
@media (prefers-reduced-motion: no-preference) { #sb-find { animation: sb-fd .18s var(--sb-ease, ease-out); } @keyframes sb-fd { from { opacity: 0; transform: translateY(-6px); } } }
#sb-mt { flex: none; display: flex; gap: 4px; height: 38px; padding: 0 12px; border-bottom: 1px solid var(--ln); background: rgb(var(--surface-1)); } .conversation-details-wrap:has(> #sb-mt) > div:has(.header-actions-wrap) { border-bottom: 0 !important; } #sb-mt button { position: relative; padding: 0 10px; font-size: 13px; color: var(--mut); } #sb-mt button:hover { color: rgb(var(--slate-12)); } #sb-mt button[aria-selected="true"] { color: #2781f6; font-weight: 500; } #sb-mt button[aria-selected="true"]::after { content: ''; position: absolute; inset: auto 10px -1px; height: 2px; border-radius: 2px; background: #2781f6; } #sb-mt small { font-size: 12px; font-weight: 400; margin-inline-start: 4px; color: var(--mut); }
.dark #sb-mt button[aria-selected="true"], .dark :is(#sb-find footer button, #sb-find .mo, #sb-media a.u) { color: #6aa9ff !important; }
#sb-mt-li { flex: none; margin: 0 8px; } #sb-mt-li button { display: flex; align-items: center; gap: 6px; height: 32px; padding: 0 10px; border: 0; border-radius: var(--sb-r1, 8px); background: none; font: 400 14px/20px var(--sb-font); color: rgb(var(--slate-11)); white-space: nowrap; cursor: pointer; } #sb-mt-li button:hover { color: rgb(var(--slate-12)); } #sb-mt-li button[aria-pressed="true"] { background: rgb(var(--slate-4)); color: rgb(var(--slate-12)); } #sb-mt-li button:focus-visible { outline: 2px solid #2781f6; } #sb-mt-li small { font-size: 12px; color: rgb(var(--slate-11)); }
ul.sb-m-open::before { opacity: 0; } ul.sb-m-open > li > a[class*="after:h-[2px]"].text-n-blue-11 { color: rgb(var(--slate-11)); background: none; }
@media (max-width: 767px) { .conversation-details-wrap ul:has(> #sb-mt-li) { padding-inline: 10px; } .conversation-details-wrap ul:has(> #sb-mt-li) > li { margin-inline: 2px; } #sb-mt-li button { height: 36px; } }
#sb-media { position: absolute; inset-inline: 0; bottom: 0; z-index: 20; display: flex; flex-direction: column; background: rgb(var(--surface-1)); } #sb-media .bar { flex: none; display: flex; align-items: center; gap: 6px; flex-wrap: wrap; padding: 10px 16px; } #sb-media .bar button { height: 30px; padding: 0 11px; border-radius: 99px; background: rgba(var(--alpha-2)); font-size: 13px; white-space: nowrap; } #sb-media .bar button[aria-pressed="true"] { background: #2781f6; color: #fff; } #sb-media .bar label { display: flex; align-items: center; gap: 7px; margin: 0; margin-inline-start: auto; font-size: 13px; color: var(--mut); cursor: pointer; } #sb-media .bar input { width: 16px; height: 16px; margin: 0; accent-color: #2781f6; }
#sb-media .bd { flex: 1; min-height: 0; overflow: auto; padding: 0 16px 24px; } #sb-media h3 { margin: 0; padding: 10px 0 8px; font-size: 13px; line-height: 20px; font-weight: 500; color: var(--mut); } #sb-media .gr { display: grid; grid-template-columns: repeat(auto-fill, minmax(116px, 1fr)); gap: 6px; } #sb-media .gr button { position: relative; aspect-ratio: 1; overflow: hidden; border-radius: var(--sb-r1, 8px); background: rgba(var(--alpha-2)); } #sb-media .gr :is(img, video) { width: 100%; height: 100%; object-fit: cover; display: block; } #sb-media .gr .pl { position: absolute; inset: 0; margin: auto; width: 38px; height: 38px; display: grid; place-items: center; border-radius: 50%; background: rgb(0 0 0 / .55); color: #fff; } #sb-media .gr .no { display: grid; place-items: center; height: 100%; padding: 8px; font-size: 12px; line-height: 18px; color: var(--mut); }
#sb-media .rw { display: flex; align-items: center; gap: 12px; padding: 10px 0; border-top: 1px solid var(--ln); } #sb-media h3 + .rw { border-top: 0; padding-top: 2px; } #sb-media .rw > i { flex: none; width: 24px; height: 24px; color: var(--mut); } #sb-media .rw > div { flex: 1; min-width: 0; } #sb-media .rw :is(b, a.u) { display: block; font-weight: 500; overflow: hidden; overflow: clip visible; min-width: 0; text-overflow: ellipsis; white-space: nowrap; } #sb-media a.u { color: #2781f6; } #sb-media .rw small { display: block; font-size: 12px; line-height: 18px; color: var(--mut); overflow: hidden; overflow: clip visible; min-width: 0; text-overflow: ellipsis; white-space: nowrap; } #sb-media .rw p { margin: 4px 0 0; font-size: 13px; line-height: 20px; overflow-wrap: anywhere; } #sb-media .rw audio { width: 100%; max-width: 380px; height: 36px; margin-bottom: 4px; } #sb-media .ib { flex: none; display: grid; place-items: center; width: 34px; height: 34px; border-radius: var(--sb-r1, 8px); color: var(--mut); } #sb-media .ib:hover { background: rgba(var(--alpha-2)); color: rgb(var(--slate-12)); } #sb-media .em { padding: 56px 16px; text-align: center; color: var(--mut); }
@media (max-width: 767px) { #sb-media .bar { padding: 10px 12px; } #sb-media .bar button { height: 36px; } #sb-media .bar label { min-height: 36px; } #sb-media .bd { padding: 0 12px calc(24px + env(safe-area-inset-bottom)); } #sb-media .gr { grid-template-columns: repeat(3, 1fr); gap: 4px; } #sb-media .ib { width: 40px; height: 40px; } }
#sb-view { position: fixed; inset: 0; z-index: 10060; display: flex; flex-direction: column; background: rgb(10 11 13 / .95); color: #fff; font-family: var(--sb-font); font-size: 14px; line-height: 20px; } #sb-view header { flex: none; display: flex; align-items: center; gap: 4px; padding: calc(8px + env(safe-area-inset-top)) 12px 8px; } #sb-view header div { flex: 1; min-width: 0; } #sb-view header small { display: block; font-size: 12px; opacity: .75; } #sb-view :is(button, a.d) { display: inline-flex; align-items: center; justify-content: center; gap: 6px; height: 40px; min-width: 40px; padding: 0 10px; border: 0; border-radius: var(--sb-r1, 8px); background: none; color: #fff; cursor: pointer; } #sb-view :is(button, a.d):hover { background: rgb(255 255 255 / .14); } #sb-view main { flex: 1; min-height: 0; display: flex; align-items: center; justify-content: center; padding: 0 8px calc(12px + env(safe-area-inset-bottom)); position: relative; } #sb-view :is(img, video) { max-width: 100%; max-height: 100%; object-fit: contain; border-radius: 6px; } #sb-view .nv { position: absolute; top: calc(50% - 22px); height: 44px; width: 44px; border-radius: 50%; background: rgb(0 0 0 / .5); } #sb-view .p { inset-inline-start: 12px; } #sb-view .n { inset-inline-end: 12px; }
`;
  var st = document.createElement('style'); st.textContent = css; document.head.appendChild(st);
  function ar() { return !!document.querySelector('#app[dir="rtl"]'); }
  function L(a, e) { return ar() ? a : e; }
  function esc(x) { return String(x == null ? '' : x).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function ic(n) { return '<i class="i-lucide-' + n + '" aria-hidden="true"></i>'; }
  function M() { return window.SB_MENU; }
  function api(p, q) { return window.axios.get('/api/v1/accounts/' + M().acct() + '/midyaf_find' + p, { params: q }).then(function (r) { return r.data; }); }
  function vue() { var v = M() && M().vueApp(); return v && v.config.globalProperties; }
  function get(k) { try { return M().getter(k); } catch (e) { return null; } }
  function loc() { return ar() ? 'ar-SA-u-ca-gregory-nu-latn' : 'en-GB'; }
  function when(s) { var d = new Date(s * 1000), n = new Date(); return d.toDateString() === n.toDateString() ? d.toLocaleTimeString(ar() ? loc() : 'en-US', { hour: 'numeric', minute: '2-digit' }) : d.toLocaleDateString(loc(), d.getFullYear() === n.getFullYear() ? { day: 'numeric', month: 'short' } : { day: 'numeric', month: 'short', year: 'numeric' }); }
  function month(s) { return new Date(s * 1000).toLocaleDateString(loc(), { month: 'long', year: 'numeric' }); }
  var CH = { Whatsapp: 'whatsapp', FacebookPage: 'messenger', Instagram: 'instagram', Tiktok: 'tiktok', Email: 'mail', WebWidget: 'website', Api: 'api', Telegram: 'telegram' };
  function chan(t) { return '<i class="i-woot-' + (CH[String(t).replace('Channel::', '')] || 'api') + '" aria-hidden="true"></i>'; }

  /* the same spelling rules as MidyafFind.fold, with the place of every letter, so the found words can be marked in the original text */
  var FROM = 'أإآٱىیةؤئکڤ٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹\n\r\t\u00A0', TO = 'اااايي\u0647\u0648يكف01234567890123456789    ', DROP = /[\u064B-\u0655\u0670\u0640\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF*]/;
  function fold(text) { var s = '', at = []; for (var i = 0; i < text.length; i++) { var c = text[i].toLowerCase(), k = FROM.indexOf(c); if (DROP.test(c)) continue; c = k < 0 ? c : TO[k]; if (c === ' ' && s.slice(-1) === ' ') continue; for (var j = 0; j < c.length; j++) { s += c[j]; at.push(i); } } return { s: s, at: at }; }
  function words(q) { var x = q.trim().match(/^["“”«]([^]+?)["“”»]?$/), p = fold(x ? x[1] : q).s.trim(); return p ? (x ? [p] : [p].concat(p.split(' '))) : []; }
  function mark(text, ws) {
    text = String(text || ''); var f = fold(text), hit = new Array(text.length), some = 0;
    ws.some(function (w, n) { for (var i = f.s.indexOf(w); w && i > -1; i = f.s.indexOf(w, i + w.length)) { some = 1; for (var k = f.at[i]; k <= f.at[i + w.length - 1]; k++) hit[k] = 1; } return n === 0 && some; });
    var a = hit.indexOf(1), from = a > 110 ? a - 70 : 0, h = from ? '…' : ''; for (var i = from, on = 0; i < text.length; i++) { if (!!hit[i] !== !!on) { h += on ? '</mark>' : '<mark>'; on = !on; } h += esc(text[i]); } return h + (on ? '</mark>' : '');
  }

  /* ---- jump to one message ---- */
  var trip = 0;
  function jump(chat, id) {
    var v = vue(), me = ++trip, asked = 0, t0 = Date.now(), seen = 0; if (!v) return; shut(); media(false);
    var path = '/app/accounts/' + M().acct() + '/conversations/' + chat; v.$router.push(path + (id ? '?messageId=' + id : '')); if (!id) return;
    (function step() {
      if (me !== trip || Date.now() - t0 > 12000) return; var cur = get('getSelectedChat') || {}, el = cur.id === chat && document.getElementById('message' + id);
      if (el) { el.scrollIntoView({ block: 'center' }); if (seen++ < 4) return setTimeout(step, 220); var b = el.querySelector('.message-bubble-container, [data-bubble-name]') || el; b.animate([{ boxShadow: '0 0 0 3px #2781f6', borderRadius: '12px' }, { boxShadow: '0 0 0 3px #2781f6', borderRadius: '12px', offset: .7 }, { boxShadow: '0 0 0 3px transparent', borderRadius: '12px' }], 2600); return; }
      if (cur.id === chat && cur.dataFetched && !asked && cur.messages && cur.messages[0]) { asked = 1; v.$store.dispatch('fetchPreviousMessages', { conversationId: chat, after: id, before: cur.messages[0].id }).catch(function () {}); }
      setTimeout(step, 200);
    })();
  }
  window.SB_JUMP = jump;

  /* ---- search ---- */
  var box, S = {}, late, n = 0, back;
  function old() { try { return JSON.parse(localStorage.getItem('sb_find') || '[]'); } catch (e) { return []; } }
  function keep(q) { q = q.trim(); if (q.length < 2) return; localStorage.setItem('sb_find', JSON.stringify([q].concat(old().filter(function (x) { return x !== q; })).slice(0, 6))); }
  function shut() { if (!box) return; n++; clearTimeout(late); box.remove(); box = null; if (back && back.isConnected) back.focus({ preventScroll: true }); }
  function open(q) {
    if (box) { box.querySelector('input').focus(); return; } back = document.activeElement; S = { q: q || '', who: '', days: '', inbox: '', page: 1, r: null };
    var inb = (get('inboxes/getInboxes') || []);
    box = document.createElement('div'); box.id = 'sb-find-b'; box.setAttribute('data-sb-own', ''); box.dir = L('rtl', 'ltr');
    box.innerHTML = '<div id="sb-find" role="dialog" aria-modal="true" aria-label="' + L('البحث', 'Search') + '"><div class="top">' + ic('search') + '<input type="search" dir="auto" autocomplete="off" spellcheck="false" maxlength="200" placeholder="' + L('ابحث في كل الرسائل والضيوف', 'Search all messages and guests') + '" aria-label="' + L('ابحث في كل الرسائل والضيوف', 'Search all messages and guests') + '"><button type="button" class="x" aria-label="' + L('إغلاق', 'Close') + '">' + ic('x') + '</button></div><div class="fl" role="group" aria-label="' + L('من كتب الرسالة', 'Who wrote it') + '">' +
      [['', L('الكل', 'All')], ['me', L('رسائلي', 'My messages')], ['guest', L('الضيوف', 'Guests')], ['staff', L('الموظفين', 'Employees')], ['note', L('الملاحظات', 'Notes')]].map(function (x) { return '<button type="button" data-w="' + x[0] + '" aria-pressed="' + !x[0] + '">' + x[1] + '</button>'; }).join('') + '<span class="gap"></span>' +
      '<select data-s="days" aria-label="' + L('المدة', 'Period') + '">' + [['', L('كل الأوقات', 'Any time')], [1, L('آخر 24 ساعة', 'Last 24 hours')], [7, L('آخر 7 أيام', 'Last 7 days')], [30, L('آخر 30 يوماً', 'Last 30 days')]].map(function (x) { return '<option value="' + x[0] + '">' + x[1] + '</option>'; }).join('') + '</select>' +
      (inb.length > 1 ? '<select data-s="inbox" aria-label="' + L('القناة', 'Channel') + '"><option value="">' + L('كل القنوات', 'All channels') + '</option>' + inb.map(function (i) { return '<option value="' + i.id + '">' + esc(((window.SB_LTR() ? window.SB_EN : window.SB_AR) || {})[i.name] || i.name) + '</option>'; }).join('') + '</select>' : '') + '</div><div class="res" aria-live="polite"></div><footer><span><kbd>↑</kbd> <kbd>↓</kbd> ' + L('للتنقل', 'to move') + '</span><span><kbd>Enter</kbd> ' + L('للفتح', 'to open') + '</span><button type="button" data-cmd>' + L('الأوامر السريعة', 'Quick commands') + '</button></footer></div>';
    document.body.appendChild(box); var i = box.querySelector('input'); i.value = S.q;
    i.addEventListener('input', function () { S.q = i.value; clearTimeout(late); late = setTimeout(run, 220); });
    box.addEventListener('mousedown', function (e) { if (e.target === box) shut(); });
    box.addEventListener('change', function (e) { var k = e.target.dataset.s; if (k) { S[k] = e.target.value; run(); } });
    box.addEventListener('click', function (e) {
      var b = e.target.closest('button'); if (!b) return; if (b.classList.contains('x')) return shut();
      if (b.dataset.w != null) { S.who = b.dataset.w; box.querySelectorAll('[data-w]').forEach(function (x) { x.setAttribute('aria-pressed', x === b); }); return run(); }
      if (b.dataset.q != null) { i.value = S.q = b.dataset.q; i.focus(); return run(); }
      if (b.hasAttribute('data-cmd')) { shut(); var nk = document.querySelector('ninja-keys'); return nk && nk.open(); }
      if (b.classList.contains('mo')) return more(b); if (b.dataset.c) { keep(S.q); jump(+b.dataset.c, +b.dataset.m || 0); }
    });
    box.addEventListener('keydown', function (e) {
      e.stopPropagation(); if (e.key === 'Escape') return shut();
      if (e.key === 'Tab') { var f = [].slice.call(box.querySelectorAll('input, select, button')).filter(function (x) { return x.offsetParent; }); if (e.shiftKey ? e.target === f[0] : e.target === f[f.length - 1]) { e.preventDefault(); (e.shiftKey ? f[f.length - 1] : f[0]).focus(); } return; }
      if (e.target !== i || !/^(ArrowDown|ArrowUp|Enter)$/.test(e.key) || e.isComposing) return; var a = [].slice.call(box.querySelectorAll('.it')), k = a.findIndex(function (x) { return x.classList.contains('on'); }); if (!a.length) return; e.preventDefault();
      if (e.key === 'Enter') return a[Math.max(k, 0)].click(); if (k > -1) a[k].classList.remove('on'); k = (k + (e.key === 'ArrowDown' ? 1 : -1) + a.length) % a.length; a[k].classList.add('on'); a[k].scrollIntoView({ block: 'nearest' });
    });
    i.focus(); run();
  }
  function ask(page) { return api('', { q: S.q, who: S.who || undefined, days: S.days || undefined, inbox: S.inbox || undefined, page: page }); }
  function run() {
    if (!box) return; var me = ++n, res = box.querySelector('.res'); clearTimeout(late);
    if (S.q.trim().length < 2 && !/^\d$/.test(S.q.trim())) { var o = old(); S.r = null; res.innerHTML = (o.length ? '<h3>' + L('بحثت عنه مؤخراً', 'Recent searches') + '</h3>' + o.map(function (x) { return '<button type="button" class="it" data-q="' + esc(x) + '">' + ic('history') + '<div dir="auto">' + esc(x) + '</div></button>'; }).join('') : '<div class="em"><b>' + L('اكتب أي كلمة تتذكرها', 'Type any word you remember') + '</b>' + L('للبحث عن جملة كما هي، ضعها بين علامتي " "', 'To find an exact sentence, put it between " "') + '</div>'); return; }
    if (!S.r) res.innerHTML = '<div class="em">' + L('جارٍ البحث…', 'Searching…') + '</div>';
    ask(1).then(function (r) { if (me !== n || !box) return; S.r = r; S.page = 1; show(); res.scrollTop = 0; }, function () { if (me === n && box) { S.r = null; res.innerHTML = '<div class="em"><b>' + L('تعذر البحث', 'Search did not work') + '</b>' + L('تأكد من الاتصال ثم حاول مرة أخرى.', 'Check your connection and try again.') + '</div>'; } });
  }
  function more(b) { var me = n; b.disabled = true; ask(S.page + 1).then(function (r) { if (me !== n || !box) return; S.page++; S.r.more = r.more; S.r.messages = S.r.messages.concat(r.messages); show(); }, function () { b.disabled = false; }); }
  function show() {
    var r = S.r, ws = words(S.q), res = box.querySelector('.res'), h = '', plain = !S.who && !S.days && !S.inbox;
    if (plain && r.people.length) h += '<h3>' + L('الضيوف', 'Guests') + '</h3>' + r.people.map(function (p) { return '<button type="button" class="it" data-c="' + p.chat + '">' + chan(p.channel) + '<div><div class="l1"><b><bdi>' + mark(p.name || p.phone || p.email, ws) + '</bdi></b><span><bdi dir="ltr">' + esc(p.phone || p.email || '') + '</bdi></span><time>' + when(p.at) + '</time></div></div></button>'; }).join('');
    if (r.messages.length) h += '<h3>' + L('الرسائل', 'Messages') + '</h3>' + r.messages.map(function (m) {
      var by = m.by === 'me' ? L('أنت', 'You') : m.by === 'guest' ? L('الضيف', 'Guest') : m.sender || L('رد آلي', 'Automatic reply');
      return '<button type="button" class="it" data-c="' + m.chat + '" data-m="' + m.id + '">' + chan(m.channel) + '<div><div class="l1"><b><bdi>' + esc(m.name || '#' + m.chat) + '</bdi></b><span>' + esc(by) + '</span>' + (m.note ? '<span class="nt">' + L('ملاحظة', 'Note') + '</span>' : '') + '<time>' + when(m.at) + '</time></div>' + (m.text ? '<div class="tx" dir="auto">' + mark(m.text, ws) + '</div>' : '') + m.files.map(function (f) { return (f.name ? '<div class="tx" dir="auto">' + mark(f.name, ws) + '</div>' : '') + (f.words ? '<div class="tx" dir="auto">' + mark(f.words, ws) + '</div>' : ''); }).join('') + '</div></button>'; }).join('') + (r.more ? '<button type="button" class="mo">' + L('عرض المزيد', 'Show more') + '</button>' : '');
    res.innerHTML = h || '<div class="em"><b>' + L('لا توجد نتائج', 'Nothing found') + '</b>' + (plain ? L('جرّب كلمة واحدة من الجملة.', 'Try one word of the sentence.') : L('جرّب «الكل» و«كل الأوقات».', 'Try "All" and "Any time".')) + '</div>';
  }
  window.SB_FIND = open;
  document.addEventListener('focusin', function (e) { if (box && !box.contains(e.target)) box.querySelector('input').focus(); }, true);   // the reply box of a chat takes the focus when it loads
  document.addEventListener('keydown', function (e) { if ((e.metaKey || e.ctrlKey) && !e.shiftKey && !e.altKey && e.code === 'KeyK' && M() && /\/app\/accounts\//.test(location.pathname)) { e.preventDefault(); e.stopImmediatePropagation(); if (box) shut(); else open(); } }, true);

  /* ---- the media tab ---- */
  var tabs, panel, D = { chat: 0 }, KINDS = [['pic', 'صور وفيديو', 'Photos and videos'], ['file', 'ملفات', 'Files'], ['link', 'روابط', 'Links'], ['voice', 'رسائل صوتية', 'Voice messages']], EXT = { pdf: 'pdf', doc: 'doc', docx: 'doc', xls: 'xls', xlsx: 'xls', csv: 'csv', ppt: 'ppt', pptx: 'ppt', zip: 'zip', rar: 'zip', txt: 'txt' };
  function load() { var c = D.chat, all = D.all; return api('/media', { chat: c, all: all ? 1 : undefined }).then(function (r) { if (c !== D.chat || all !== D.all) return; D.r = r; D.err = 0; strip(); if (panel) paint(); }, function () { if (c === D.chat) { D.err = 1; if (panel) paint(); } }); }
  function strip() {
    if (!tabs) return; var on = !!panel, k = D.r ? D.r.items.length : 0; if (tabs.tagName === 'LI') { tabs.parentElement.classList.toggle('sb-m-open', on); tabs.innerHTML = '<button type="button" data-m="1" aria-pressed="' + on + '">' + L('الوسائط', 'Media') + (k ? '<small>' + k + '</small>' : '') + '</button>'; return; }
    tabs.innerHTML = '<button type="button" role="tab" data-m="0" aria-selected="' + !on + '">' + L('المحادثة', 'Chat') + '</button><button type="button" role="tab" data-m="1" aria-selected="' + on + '">' + L('الوسائط', 'Media') + (k ? '<small>' + k + '</small>' : '') + '</button>';
  }
  function media(on) {
    if (!on) { if (panel) { panel.remove(); panel = null; if (D.all) { D.all = 0; load(); } strip(); } return; } if (panel || !tabs) return;
    panel = document.createElement('section'); panel.id = 'sb-media'; panel.setAttribute('data-sb-own', ''); panel.setAttribute('role', 'tabpanel'); panel.setAttribute('aria-label', L('الوسائط', 'Media')); wrapOf().appendChild(panel); place();
    panel.addEventListener('click', function (e) { var b = e.target.closest('button'); if (!b) return; if (b.dataset.k) { D.k = b.dataset.k; return paint(); } if (b.dataset.v) return view(+b.dataset.v); if (b.dataset.j) { var x = D.r.items[+b.dataset.j]; jump(x.chat, x.id); } });
    panel.addEventListener('change', function (e) { if (e.target.type === 'checkbox') { D.all = e.target.checked ? 1 : 0; D.r = null; paint(); load(); } });
    strip(); paint(); load();
  }
  function wrapOf() { return tabs.closest('.conversation-details-wrap'); }
  function place() { if (panel && tabs) { var w = wrapOf(), b = tabs.tagName === 'LI' ? tabs.closest('.conversation-details-wrap > div') : tabs; if (w && b) panel.style.top = b.offsetTop + b.offsetHeight + 'px'; } }
  function host(u) { try { return new URL(u).hostname.replace(/^www\./, ''); } catch (e) { return u; } }
  function size(b) { return !b ? '' : b < 1048576 ? Math.max(1, Math.round(b / 1024)) + ' KB' : (b / 1048576).toFixed(1) + ' MB'; }
  function who(x) { return (x.by === 'guest' ? L('الضيف', 'Guest') : x.sender || L('رد آلي', 'Automatic reply')) + ' · ' + when(x.at); }
  function go(i) { return '<button type="button" class="ib" data-j="' + i + '" title="' + L('إظهار في المحادثة', 'Show in chat') + '" aria-label="' + L('إظهار في المحادثة', 'Show in chat') + '">' + ic('message-circle') + '</button>'; }
  function down(x) { return /active_storage/.test(x.url) ? x.url + (x.url.indexOf('?') < 0 ? '?' : '&') + 'disposition=attachment' : x.url; }
  function paint() {
    var r = D.r; if (!r) { panel.innerHTML = '<div class="em">' + (D.err ? L('تعذر التحميل. حاول مرة أخرى.', 'Could not load. Try again.') : L('جارٍ التحميل…', 'Loading…')) + '</div>'; return; }
    var have = KINDS.filter(function (k) { return r.items.some(function (x) { return x.kind === k[0]; }); }), last = ''; if (!have.some(function (k) { return k[0] === D.k; })) D.k = have[0] && have[0][0];
    var h = (have.length || r.others ? '<div class="bar">' + have.map(function (k) { return '<button type="button" data-k="' + k[0] + '" aria-pressed="' + (D.k === k[0]) + '">' + L(k[1], k[2]) + ' ' + r.items.filter(function (x) { return x.kind === k[0]; }).length + '</button>'; }).join('') + (r.others ? '<label><input type="checkbox"' + (D.all ? ' checked' : '') + '>' + L('كل محادثات الضيف', 'All chats of this guest') + '</label>' : '') + '</div>' : '') + '<div class="bd">', grid = 0;
    r.items.forEach(function (x, i) {
      if (x.kind !== D.k) return; var m = month(x.at); if (m !== last) { h += (grid ? '</div>' : '') + '<h3>' + m + '</h3>'; last = m; grid = x.kind === 'pic'; if (grid) h += '<div class="gr">'; }
      if (x.kind === 'pic') { var vid = /video|reel/.test(x.type); h += '<button type="button" data-v="' + i + '" aria-label="' + esc((vid ? L('فيديو', 'Video') : L('صورة', 'Photo')) + ' · ' + who(x)) + '">' + (vid ? '<video src="' + esc(x.url) + '#t=0.1" preload="metadata" muted playsinline></video><span class="pl">' + ic('play') + '</span>' : '<img src="' + esc(x.thumb || x.url) + '" alt="" loading="lazy">') + '</button>'; }
      else if (x.kind === 'file') h += '<div class="rw"><i class="i-woot-file-' + (EXT[(x.name || '').split('.').pop().toLowerCase()] || 'txt') + '" aria-hidden="true"></i><div><a class="u" href="' + esc(x.url) + '" target="_blank" rel="noopener" dir="auto">' + esc(x.name || L('ملف', 'File')) + '</a><small>' + esc([size(x.size), who(x)].filter(Boolean).join(' · ')) + '</small></div><a class="ib" href="' + esc(down(x)) + '" download title="' + L('تنزيل', 'Download') + '" aria-label="' + L('تنزيل', 'Download') + '">' + ic('download') + '</a>' + go(i) + '</div>';
      else if (x.kind === 'link') h += '<div class="rw">' + ic('link') + '<div><a class="u" href="' + esc(x.url) + '" target="_blank" rel="noopener noreferrer"><bdi dir="ltr">' + esc(host(x.url)) + '</bdi></a><small><bdi dir="ltr">' + esc(x.url.replace(/^https?:\/\/(www\.)?/, '')) + '</bdi></small><small>' + esc(who(x)) + '</small></div>' + go(i) + '</div>';
      else h += '<div class="rw"><div><audio controls preload="none" src="' + esc(x.url) + '"></audio><small>' + esc(who(x)) + '</small>' + (x.words ? '<p dir="auto">' + esc(x.words) + '</p>' : '') + '</div>' + go(i) + '</div>';
    });
    panel.innerHTML = h + (grid ? '</div>' : '') + (have.length ? '' : '<div class="em">' + L('لا توجد صور أو ملفات أو روابط في هذه المحادثة', 'No photos, files or links in this chat') + '</div>') + '</div>';
    panel.querySelectorAll('.gr :is(img, video)').forEach(function (e) { e.onerror = function () { var s = document.createElement('span'); s.className = 'no'; s.textContent = L('لم تعد متاحة', 'No longer available'); if (e.nextSibling) e.nextSibling.remove(); e.replaceWith(s); }; });
  }
  function view(i) {
    var all = D.r.items.map(function (x, k) { return x.kind === 'pic' ? k : -1; }).filter(function (k) { return k > -1; }), at = all.indexOf(i), v = document.createElement('div'), was = document.activeElement, x0; v.id = 'sb-view'; v.dir = L('rtl', 'ltr'); v.setAttribute('data-sb-own', ''); v.setAttribute('role', 'dialog'); v.setAttribute('aria-modal', 'true'); v.tabIndex = -1;
    function off() { v.remove(); document.removeEventListener('keydown', key, true); if (was && was.isConnected) was.focus({ preventScroll: true }); }
    function step(d) { if (all[at + d] != null) { at += d; draw(); } }
    function key(e) { if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); off(); } else if (/^Arrow(Left|Right)$/.test(e.key)) { e.preventDefault(); e.stopPropagation(); step((e.key === 'ArrowLeft') === ar() ? 1 : -1); } }
    function draw() { var x = D.r.items[all[at]]; v.innerHTML = '<header><div>' + esc(x.by === 'guest' ? L('الضيف', 'Guest') : x.sender || L('رد آلي', 'Automatic reply')) + '<small>' + esc(when(x.at)) + ' · <bdi dir="ltr">' + (at + 1) + ' / ' + all.length + '</bdi></small></div><button type="button" data-a="go">' + ic('message-circle') + '<span>' + L('إظهار في المحادثة', 'Show in chat') + '</span></button><a class="d" href="' + esc(down(x)) + '" download aria-label="' + L('تنزيل', 'Download') + '">' + ic('download') + '</a><button type="button" data-a="off" aria-label="' + L('إغلاق', 'Close') + '">' + ic('x') + '</button></header><main>' + (/video|reel/.test(x.type) ? '<video src="' + esc(x.url) + '" controls autoplay playsinline></video>' : '<img src="' + esc(x.url) + '" alt="">') + (at ? '<button type="button" class="nv p" data-a="p" aria-label="' + L('الأحدث', 'Newer') + '">' + ic(ar() ? 'chevron-right' : 'chevron-left') + '</button>' : '') + (at < all.length - 1 ? '<button type="button" class="nv n" data-a="n" aria-label="' + L('الأقدم', 'Older') + '">' + ic(ar() ? 'chevron-left' : 'chevron-right') + '</button>' : '') + '</main>'; }
    v.addEventListener('click', function (e) { var b = e.target.closest('[data-a]'), a = b && b.dataset.a; if (a === 'off' || e.target.tagName === 'MAIN') return off(); if (a === 'p') step(-1); if (a === 'n') step(1); if (a === 'go') { var x = D.r.items[all[at]]; off(); jump(x.chat, x.id); } });
    v.addEventListener('touchstart', function (e) { x0 = e.touches.length === 1 ? e.touches[0].clientX : null; }, { passive: true }); v.addEventListener('touchend', function (e) { if (x0 == null || !e.changedTouches[0]) return; var d = e.changedTouches[0].clientX - x0; x0 = null; if (Math.abs(d) > 60) step((d > 0) === ar() ? 1 : -1); });
    document.addEventListener('keydown', key, true); draw(); document.body.appendChild(v); v.focus();
  }
  function tend() {
    var wrap = document.querySelector('#app main .conversation-details-wrap'), head = wrap && [].slice.call(wrap.children).find(function (c) { return c.querySelector('.header-actions-wrap'); }), chat = head && get('getSelectedChat'), id = chat && chat.id;
    if (!id) { if (tabs) { tabs.remove(); tabs = null; if (panel) { panel.remove(); panel = null; } D = { chat: 0 }; } return; }
    var row = [].slice.call(wrap.children).find(function (c) { return c !== head && c.querySelector(':scope > ul > li'); }), ul = row && row.querySelector(':scope > ul'), first = ul && ul.querySelector(':scope > li:not(#sb-mt-li)'), li = !!(first && first.offsetParent);
    if (tabs && (tabs.tagName === 'LI') !== li) { tabs.remove(); tabs = null; }
    if (!tabs) {
      tabs = document.createElement(li ? 'li' : 'div'); tabs.id = li ? 'sb-mt-li' : 'sb-mt'; if (!li) tabs.setAttribute('role', 'tablist'); tabs.setAttribute('data-sb-own', '');
      tabs.addEventListener('click', function (e) { var b = e.target.closest('button'); if (b) media(b.dataset.m === '1'); }); D.sign = '';
    }
    if (li) { if (tabs.parentElement !== ul) { ul.appendChild(tabs); if (!ul._sb) { ul._sb = 1; ul.addEventListener('click', function (e) { if (!e.target.closest('#sb-mt-li')) media(false); }, true); } } }
    else if (tabs.previousElementSibling !== head) head.after(tabs);
    if (panel && !panel.isConnected) wrap.appendChild(panel);
    var sign = id + '|' + ar(), last = (chat.messages || []).slice(-1)[0], m = last && last.id;
    if (sign !== D.sign) { if (panel) { panel.remove(); panel = null; } D = { chat: id, sign: sign, m: m, all: 0 }; strip(); clearTimeout(tend.t); tend.t = setTimeout(load, 350); }
    else if (m !== D.m) { D.m = m; if (last && ((last.attachments || []).length || /https?:/.test(last.content || ''))) { clearTimeout(tend.t); tend.t = setTimeout(load, 900); } }
    place();
  }
  window.SB_DRAW(function () { if (M()) tend(); }); window.addEventListener('resize', place);

  /* every way to the old search page opens the window instead; its address still works */
  (function guard() {
    var v = vue(); if (!v || !v.$router) return setTimeout(guard, 300);
    v.$router.beforeEach(function (to) { if (to.name === 'search') { open(to.query.q); return false; } shut(); if (panel && to.params.conversation_id === undefined) media(false); });
    if (v.$router.currentRoute.value.name === 'search') { var q = v.$router.currentRoute.value.query.q; v.$router.replace('/app/accounts/' + M().acct() + '/dashboard').then(function () { open(q); }); }
  })();
})();
