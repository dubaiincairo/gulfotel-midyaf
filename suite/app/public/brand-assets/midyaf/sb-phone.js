/* الهاتف / Phone: Bevatel calls inside the chat system (owner, 24 Dec 2026), loaded by vueapp.html.erb. Server: deploy/patches/midyaf_phone.rb.
   - "web" line: the browser is the phone. JsSIP (jssip-3.15.1.min.js, MIT, loaded only when a call or the switch needs it) talks to Bevatel
     directly; that server answers only inside Saudi Arabia. Receiving is off until the person switches it on, on one device at a time.
   - "desk" line: the desk phone stays. Calling out rings the desk phone first and then passes that call to the guest. After a call the card
     with the guest and the note appears here (Bevatel's list, about a minute later).
   - tel: links anywhere open the phone with the number filled in; nothing is dialled before the person presses Call. window.SB_DIAL(number).
   One tab owns the phone (navigator.locks); the others show the same call and send their presses to it (BroadcastChannel).
   Raise v= in vueapp.html.erb when this changes. */
(function () {
  var LIB = '/brand-assets/midyaf/jssip-3.15.1.min.js';
  var Q = {}, N = { country: '966', size: 9, trunk: '0', abroad: '00', world: true, note: true }, ice = [];   // departments and number rules: phone settings of the account
  var css = `
#sb-ph { position: fixed; z-index: 10040; bottom: 20px; inset-inline-start: var(--sb-ph-x, 20px); width: 340px; max-width: calc(100vw - 24px); max-height: calc(100dvh - 40px); display: flex; flex-direction: column; overflow: hidden; border: 1px solid rgb(var(--border-weak)); border-radius: 20px; background: rgb(var(--solid-1)); color: rgb(var(--slate-12)); font: 400 14px/22px var(--sb-font, sans-serif); box-shadow: 0 24px 64px rgb(0 0 0 / .28), 0 2px 8px rgb(0 0 0 / .1); --ln: rgb(var(--slate-5)); --mut: rgb(var(--slate-11)); --go: #1f8a4c; --no: #d93a40; }
#sb-ph * { box-sizing: border-box; } #sb-ph :is(button, input, textarea, select) { font: inherit; color: inherit; margin: 0; } #sb-ph p { margin: 0; } #sb-ph .s { color: var(--mut); font-size: 13px; line-height: 20px; } #sb-ph svg { width: 18px; height: 18px; flex: none; } #sb-ph [hidden] { display: none !important; }
#sb-ph header { display: flex; align-items: center; gap: 4px; flex: none; padding: 10px 10px 6px 14px; } #sb-ph:dir(rtl) header { padding: 10px 14px 6px 10px; } #sb-ph header b { flex: 1; min-width: 0; font-weight: 600; font-size: 15px; } #sb-ph header b small { display: block; font-size: 12px; line-height: 16px; font-weight: 400; color: var(--mut); }
#sb-ph .ib { display: grid; place-items: center; flex: none; width: 36px; height: 36px; padding: 0; border: 0; border-radius: 10px; background: none; color: var(--mut); cursor: pointer; } #sb-ph .ib:hover { background: rgba(var(--alpha-2)); color: rgb(var(--slate-12)); } #sb-ph .ib[aria-pressed="true"] { color: #2781f6; background: rgb(39 129 246 / .1); } #sb-ph :is(button, input, textarea, select):focus-visible { outline: 2px solid #2781f6; outline-offset: 1px; }
#sb-ph .bd { flex: 1; min-height: 0; overflow: auto; overscroll-behavior: contain; padding: 4px 14px 16px; display: grid; gap: 12px; align-content: start; }
#sb-ph .on { display: flex; align-items: center; gap: 10px; min-height: 44px; padding: 8px 12px; border-radius: 12px; background: rgb(var(--solid-2)); border: 1px solid var(--ln); } #sb-ph .on > div { flex: 1; min-width: 0; } #sb-ph .on .s { display: block; }
#sb-ph .sw { position: relative; flex: none; width: 44px; height: 26px; padding: 0; border: 0; border-radius: 99px; background: rgb(var(--slate-7)); cursor: pointer; transition: background .2s; } #sb-ph .sw::after { content: ""; position: absolute; top: 3px; inset-inline-start: 3px; width: 20px; height: 20px; border-radius: 50%; background: #fff; box-shadow: 0 1px 3px rgb(0 0 0 / .3); transition: translate .25s var(--sb-ease, ease); } #sb-ph .sw[aria-checked="true"] { background: var(--go); } #sb-ph .sw[aria-checked="true"]::after { translate: 18px 0; } #sb-ph:dir(rtl) .sw[aria-checked="true"]::after { translate: -18px 0; }
#sb-ph .nr { display: flex; align-items: center; gap: 4px; border-bottom: 2px solid var(--ln); } #sb-ph .nr:focus-within { border-color: #2781f6; } #sb-ph .nr input { flex: 1; min-width: 0; height: 48px; padding: 0; border: 0; outline: 0; background: none; text-align: center; font-size: 22px; font-weight: 500; } #sb-ph .nr input::placeholder { font-size: 14px; font-weight: 400; color: var(--mut); }
#sb-ph .keys { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; direction: ltr; } #sb-ph .keys button { height: 50px; padding: 0; border: 0; border-radius: 14px; background: rgba(var(--alpha-2)); font-size: 20px; line-height: 22px; font-weight: 500; cursor: pointer; touch-action: manipulation; transition: background .12s, scale .12s; } #sb-ph .keys button:hover { background: rgba(var(--alpha-3)); } #sb-ph .keys button:active { scale: .94; } #sb-ph .keys small { display: block; height: 12px; font-size: 9px; line-height: 12px; letter-spacing: 1px; color: var(--mut); font-weight: 400; }
#sb-ph .big { display: flex; align-items: center; justify-content: center; gap: 8px; width: 100%; min-height: 48px; padding: 0 16px; border: 0; border-radius: 14px; background: var(--go); color: #fff; font-weight: 500; font-size: 15px; cursor: pointer; } #sb-ph .big:hover { filter: brightness(1.08); } #sb-ph .big:disabled { opacity: .45; cursor: default; filter: none; } #sb-ph .big.no { background: var(--no); } #sb-ph .big.sec { background: rgba(var(--alpha-2)); color: inherit; } #sb-ph .two { display: grid; grid-template-columns: 1fr 1fr; gap: 10px; }
#sb-ph .er { padding: 10px 12px; border-radius: 12px; background: rgb(229 72 77 / .13); } #sb-ph .ok { padding: 10px 12px; border-radius: 12px; background: rgb(48 164 108 / .14); }
#sb-ph .who { display: grid; justify-items: center; gap: 2px; padding: 26px 0 2px; text-align: center; } #sb-ph .who b { font-size: 18px; line-height: 26px; font-weight: 600; overflow-wrap: anywhere; } #sb-ph .av { position: relative; display: grid; place-items: center; width: 72px; height: 72px; margin-bottom: 14px; border-radius: 50%; background: rgb(39 129 246 / .14) center / cover; color: #2781f6; font-size: 26px; font-style: normal; } #sb-ph .av svg { width: 30px; height: 30px; } #sb-ph .tm { font-variant-numeric: tabular-nums; font-size: 15px; color: var(--go); font-weight: 500; } .dark #sb-ph .tm { color: #4cc38a; }
#sb-ph .tl { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; } #sb-ph .tl button { display: grid; justify-items: center; gap: 4px; padding: 10px 2px 8px; border: 0; border-radius: 14px; background: rgba(var(--alpha-2)); font-size: 12px; line-height: 16px; cursor: pointer; } #sb-ph .tl button:hover { background: rgba(var(--alpha-3)); } #sb-ph .tl button[aria-pressed="true"] { background: #2781f6; color: #fff; } #sb-ph .tl button:disabled { opacity: .45; cursor: default; }
#sb-ph ul { margin: 0; padding: 0; list-style: none; display: grid; gap: 6px; } #sb-ph .rw { display: flex; align-items: center; gap: 10px; width: 100%; min-height: 48px; padding: 8px 10px; border: 1px solid var(--ln); border-radius: 12px; background: rgb(var(--solid-2)); text-align: start; cursor: pointer; } #sb-ph .rw:hover { border-color: #2781f6; } #sb-ph .rw > div { flex: 1; min-width: 0; } #sb-ph .rw :is(b, .s) { display: block; overflow: hidden; overflow: clip visible; min-width: 0; text-overflow: ellipsis; white-space: nowrap; } #sb-ph .rw b { font-weight: 500; } #sb-ph .rw .d { color: var(--mut); } #sb-ph .rw .d.miss { color: var(--no); } #sb-ph .rw .d.in { color: var(--go); } #sb-ph .rw .d.out { color: #2781f6; } #sb-ph li { display: flex; gap: 4px; align-items: center; }
#sb-ph .tag { flex: none; padding: 1px 8px; border-radius: 99px; background: rgb(217 58 64 / .13); color: var(--no); font-size: 12px; line-height: 18px; } .dark #sb-ph .tag { color: #ff8f93; } #sb-ph h3 { margin: 0; font-size: 13px; line-height: 20px; font-weight: 500; color: var(--mut); }
#sb-ph :is(textarea, .tx, select) { width: 100%; padding: 8px 12px; border: 1px solid var(--ln); border-radius: 12px; background: rgb(var(--surface-1)); } #sb-ph textarea { min-height: 72px; max-height: 180px; resize: none; field-sizing: content; } #sb-ph :is(.tx, select) { height: 40px; } #sb-ph label { display: grid; gap: 4px; font-size: 13px; line-height: 20px; } #sb-ph label.ck { display: flex; align-items: center; gap: 8px; } #sb-ph .ln { display: grid; gap: 8px; padding: 12px; border: 1px solid var(--ln); border-radius: 14px; } #sb-ph .ln .h { display: flex; justify-content: space-between; gap: 8px; } #sb-ph input[type="range"] { width: 100%; accent-color: #2781f6; }
#sb-ph.mini { width: auto; min-width: 250px; border-radius: 99px; cursor: pointer; } #sb-ph.mini .mn { display: flex; align-items: center; gap: 10px; padding: 6px; } #sb-ph.mini .av { width: 40px; height: 40px; margin: 0; font-size: 16px; } #sb-ph.mini .av svg { width: 18px; height: 18px; } #sb-ph.mini .mn > div { flex: 1; min-width: 0; } #sb-ph.mini .mn b { display: block; max-width: 180px; overflow: hidden; overflow: clip visible; min-width: 0; text-overflow: ellipsis; white-space: nowrap; font-weight: 500; line-height: 20px; } #sb-ph.mini .tm { font-size: 13px; line-height: 18px; } #sb-ph.mini .ib { width: 40px; height: 40px; border-radius: 50%; } #sb-ph .ib.hang, #sb-ph .ib.hang:hover { background: var(--no); color: #fff; }
#sb-ph-top { position: relative; flex: none; width: 32px; } #sb-ph-top svg { width: 16px; height: 16px; flex: none; } #sb-ph-top i { position: absolute; top: -3px; inset-inline-end: -3px; width: 10px; height: 10px; border: 2px solid rgb(var(--solid-1)); border-radius: 50%; background: #30a46c; } #sb-ph-top i.w { background: #f5a524; } #sb-ph-top em { position: absolute; top: -7px; inset-inline-end: -7px; min-width: 18px; padding: 0 5px; border-radius: 99px; background: #d93a40; color: #fff; font: 500 11px/18px var(--sb-font, sans-serif); text-align: center; }

.sb-ph-b { display: grid; place-items: center; flex: none; width: 32px; height: 32px; padding: 0; border: 0; border-radius: 10px; background: none; color: rgb(var(--slate-11)); cursor: pointer; } .sb-ph-b:hover { background: rgba(var(--alpha-2)); color: #1f8a4c; }
#sb-ph.log { height: 496px; } #sb-ph.log .bd:has(.em) { align-content: stretch; } #sb-ph .em { align-self: center; display: grid; justify-items: center; gap: 4px; padding: 0 16px 24px; text-align: center; } #sb-ph .em i { display: grid; place-items: center; width: 64px; height: 64px; margin-bottom: 10px; border-radius: 50%; background: rgb(39 129 246 / .1); color: #2781f6; } #sb-ph .em i svg { width: 28px; height: 28px; } #sb-ph .em b { font-size: 15px; font-weight: 600; } #sb-ph .em .ld { width: 28px; height: 28px; margin-bottom: 8px; } #sb-ph .ld circle { fill: none; stroke-width: 3; stroke: rgb(39 129 246 / .18); } #sb-ph .ld circle + circle { stroke: #2781f6; stroke-linecap: round; stroke-dasharray: 16 47; transform-origin: 50% 50%; transform-box: view-box; animation: sb-turn .9s linear infinite; }
@media (max-width: 767px) { #sb-ph.log { height: 540px; } #sb-ph:not(.mini) { inset: auto 0 0 0; width: 100%; max-width: none; max-height: calc(100dvh - env(safe-area-inset-top) - 24px); border-radius: 24px 24px 0 0; padding-bottom: env(safe-area-inset-bottom); } #sb-ph.mini { inset: calc(env(safe-area-inset-top) + 8px) 12px auto 12px; max-width: none; } #sb-ph .ib { width: 44px; height: 44px; } #sb-ph :is(input, textarea, select) { font-size: 16px; } #sb-ph .keys button { height: 56px; } }
@media (prefers-reduced-motion: no-preference) { #sb-ph { animation: sb-ph-in .3s var(--sb-ease, ease-out); } @keyframes sb-ph-in { from { opacity: 0; transform: translateY(24px); } } #sb-ph .av.rg::before, #sb-ph .av.rg::after { content: ""; position: absolute; inset: 0; border-radius: 50%; border: 2px solid var(--go); animation: sb-ph-rg 1.8s ease-out infinite; } #sb-ph .av.rg::after { animation-delay: .9s; } @keyframes sb-ph-rg { to { transform: scale(1.7); opacity: 0; } } #sb-ph .big.ans svg { animation: sb-ph-sh 1.2s ease-in-out infinite; } @keyframes sb-ph-sh { 0%, 50%, 100% { rotate: 0deg; } 10%, 30% { rotate: 14deg; } 20%, 40% { rotate: -14deg; } } }
`;
  var I = {
    phone: '<path d="M13.832 16.568a1 1 0 0 0 1.213-.303l.355-.465A2 2 0 0 1 17 15h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2A18 18 0 0 1 2 4a2 2 0 0 1 2-2h3a2 2 0 0 1 2 2v3a2 2 0 0 1-.8 1.600l-.468.351a1 1 0 0 0-.292 1.233 14 14 0 0 0 6.392 6.384"/>',
    down: '<g transform="rotate(135 12 12)"><path d="M13.832 16.568a1 1 0 0 0 1.213-.303l.355-.465A2 2 0 0 1 17 15h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2A18 18 0 0 1 2 4a2 2 0 0 1 2-2h3a2 2 0 0 1 2 2v3a2 2 0 0 1-.8 1.600l-.468.351a1 1 0 0 0-.292 1.233 14 14 0 0 0 6.392 6.384"/></g>',
    x: '<path d="M18 6 6 18M6 6l12 12"/>', gear: '<path d="M4 6h9M17 6h3M4 12h3M11 12h9M4 18h9M17 18h3"/><circle cx="15" cy="6" r="2"/><circle cx="9" cy="12" r="2"/><circle cx="15" cy="18" r="2"/>', list: '<circle cx="12" cy="12" r="10"/><path d="M12 6v6l4 2"/>', keys: '<path d="M5 5h.01M12 5h.01M19 5h.01M5 12h.01M12 12h.01M19 12h.01M5 19h.01M12 19h.01M19 19h.01" stroke-width="3.500"/>',
    mic: '<path d="M12 19v3M19 10v2a7 7 0 0 1-14 0v-2"/><rect x="9" y="2" width="6" height="13" rx="3"/>', off: '<path d="M12 19v3M15 9.340V5a3 3 0 0 0-5.680-1.330M16.950 16.950A7 7 0 0 1 5 12v-2M18.890 13.230A7 7 0 0 0 19 12v-2M2 2l20 20M9 9v3a3 3 0 0 0 5.120 2.120"/>', hold: '<rect x="14" y="4" width="4" height="16" rx="1"/><rect x="6" y="4" width="4" height="16" rx="1"/>', play: '<path d="M7 4v16l13-8z"/>', move: '<path d="m16 3 4 4-4 4M20 7H4M8 21l-4-4 4-4M4 17h16"/>',
    del: '<path d="M10 5a2 2 0 0 0-1.344.519l-6.328 5.740a1 1 0 0 0 0 1.481l6.328 5.741A2 2 0 0 0 10 19h10a2 2 0 0 0 2-2V7a2 2 0 0 0-2-2zM12 9l6 6M18 9l-6 6"/>', min: '<path d="M5 12h14"/>', chat: '<path d="M7.900 20A9 9 0 1 0 4 16.100L2 22Z"/>', user: '<circle cx="12" cy="8" r="5"/><path d="M20 21a8 8 0 0 0-16 0"/>', inn: '<path d="M17 7 7 17M17 17H7V7"/>', out: '<path d="M7 17 17 7M7 7h10v10"/>', miss: '<path d="m22 2-6 6M16 2l6 6"/><path d="M13.832 16.568a1 1 0 0 0 1.213-.303l.355-.465A2 2 0 0 1 17 15h3a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2A18 18 0 0 1 2 4a2 2 0 0 1 2-2h3a2 2 0 0 1 2 2v3a2 2 0 0 1-.8 1.600l-.468.351a1 1 0 0 0-.292 1.233 14 14 0 0 0 6.392 6.384"/>'
  };
  var me = null, box = null, open = false, view = 'pad', dial = '', hits = [], hint = null, log = null, gone = {}, err = '', done = '', mini = false, lang = '', asked = 0, linked = 0, badge = 0;
  // reg: off | wait | on | busy (another device has it) | bad (no way to the server) | no (sign-in refused)
  var reg = 'off', call = null, ua = null, kind = '', boss = false, session = null, beat = 0, tick = 0, host = '';
  var CID = (function () { try { var k = sessionStorage.getItem('sb_ph_id'); if (!k) { k = Array.from(crypto.getRandomValues(new Uint8Array(9)), function (b) { return b.toString(16).padStart(2, '0'); }).join(''); sessionStorage.setItem('sb_ph_id', k); } return k; } catch (e) { return 'x' + Date.now() + 'abc'; } })();
  var air = window.BroadcastChannel ? new BroadcastChannel('sb-phone') : { postMessage: function () {} };
  function ar() { return !(window.SB_LTR && window.SB_LTR()); }
  function L(a, e) { return ar() ? a : e; }
  function esc(x) { return String(x == null ? '' : x).replace(/[&<>"]/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]; }); }
  function ic(n) { return '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + I[n] + '</svg>'; }
  function keep(k, v) { try { if (v === undefined) return localStorage.getItem(k); if (v === null) localStorage.removeItem(k); else localStorage.setItem(k, v); } catch (e) {} return null; }
  function url(x) { return '/api/v1/accounts/' + window.SB_MENU.acct() + '/midyaf_phone' + (x || ''); }
  function post(d) { return window.axios.post(url(), d).then(function (r) { return r.data; }); }
  function digits(n) { return String(n || '').replace(/[٠-٩]/g, function (d) { return '٠١٢٣٤٥٦٧٨٩'.indexOf(d); }).replace(/[^\d+*#]/g, ''); }
  function set(d) { me = d; Q = {}; (d.queues || []).forEach(function (q) { Q[q.id] = [q.ar, q.en]; }); if (d.numbers) N = d.numbers; }
  function cut(n, p) { return p && n.indexOf(p) === 0 ? n.slice(p.length) : n; }
  function own1(l) { return l.length === N.size && l[0] !== '0'; }
  function same(n) { n = cut(digits(n), '+'); var x = cut(n, N.abroad), l = cut(cut(x, N.country), N.trunk); return own1(l) ? N.country + l : x; }
  function home(s) { return s.indexOf(N.country) === 0 && own1(s.slice(N.country.length)) ? s.slice(N.country.length) : ''; }
  // how the call centre wants it: 05… inside the country, 00… for the rest of the world, extensions and short numbers as they are
  function wire(n) { var s = same(n), h = home(s); if (h) return N.trunk + h; return far(n) ? N.abroad + s : digits(n); }
  function far(n) { var d = digits(n), s = same(n); return !home(s) && !mate(s) && (d[0] === '+' || N.abroad !== '+' && d.indexOf(N.abroad) === 0 && d.length > 8 || s.length > N.size + 1); }
  function nice(n) { var s = same(n), h = home(s), t; if (!s) return L('رقم مخفي', 'Hidden number'); if (h) { t = N.trunk + h; return t.slice(0, t.length - 7) + ' ' + t.slice(-7, -4) + ' ' + t.slice(-4); } return far(n) ? '+' + s : s; }
  function bdi(t) { return '<bdi dir="ltr">' + esc(t) + '</bdi>'; }
  function staff(n) { return n ? (window.SB_PERSON && window.SB_PERSON(n)) || (window.SB_WHO ? window.SB_WHO(n) : n) || n : ''; }
  function mate(ext) { return (me && me.team || []).filter(function (t) { return t.ext === ext; })[0]; }
  function branch(t) { return Q[t.queue] ? L(Q[t.queue][0], Q[t.queue][1]) : L('خط ', 'Line ') + t.ext; }
  function clock(s) { s = Math.max(0, Math.round(s)); var h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60; return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(s % 60).padStart(2, '0'); }
  function title(c) { var g = c.guest || {}; if (g.ext) { var t = mate(g.ext); return staff(g.name) || (t ? branch(t) : g.ext); } return g.name || nice(c.number); }
  function web() { return !!(me && me.line && me.line.mode === 'web'); }
  function wants() { return web() && me.line.ready && keep('sb_ph_on') === '1'; }

  // ---- sounds: made here, no files
  var au = null, ringing = 0; function sound() { try { au = au || new (window.AudioContext || window.webkitAudioContext)(); if (au.state === 'suspended') au.resume(); } catch (e) {} return au; }
  function tone(f, at, len, vol) { var a = au, o = a.createOscillator(), g = a.createGain(); o.frequency.value = f; o.connect(g); g.connect(a.destination); g.gain.setValueAtTime(0, at); g.gain.linearRampToValueAtTime(vol, at + .02); g.gain.setValueAtTime(vol, at + len - .03); g.gain.linearRampToValueAtTime(0, at + len); o.start(at); o.stop(at + len); }
  function ring(how) {
    clearInterval(ringing); ringing = 0; if (!how || !sound()) return; var v = Math.max(0, Math.min(1, +(keep('sb_ph_vol') || .7)));
    function go() { var t = au.currentTime + .05; if (how === 'in') [0, .18, .36, .9, 1.08, 1.26].forEach(function (x, i) { tone(i % 3 === 1 ? 987.77 : i % 3 === 2 ? 1174.66 : 783.99, t + x, .17, v * .32); }); else tone(425, t, 1.2, .06); }
    go(); ringing = setInterval(go, how === 'in' ? 3000 : 4600);
  }
  function blip(k) { if (!sound()) return; var R = { 1: 697, 2: 697, 3: 697, 4: 770, 5: 770, 6: 770, 7: 852, 8: 852, 9: 852, '*': 941, 0: 941, '#': 941 }, C = { 1: 1209, 4: 1209, 7: 1209, '*': 1209, 2: 1336, 5: 1336, 8: 1336, 0: 1336, 3: 1477, 6: 1477, 9: 1477, '#': 1477 }, t = au.currentTime + .01; tone(R[k], t, .1, .05); tone(C[k], t, .1, .05); }

  // ---- one tab owns the phone
  var letgo = null;
  function own(steal) {
    if (boss) return Promise.resolve(true); if (!navigator.locks) { boss = true; return Promise.resolve(true); }
    return new Promise(function (ok) {
      navigator.locks.request('sb-phone', steal ? { steal: true } : { ifAvailable: true }, function (lock) {
        if (!lock) { ok(false); return; } boss = true; ok(true); return new Promise(function (r) { letgo = r; });
      }).catch(function () { boss = false; down(true); reg = 'off'; draw(); });   // another tab of this browser took over
    });
  }
  function tell() { if (boss) air.postMessage({ k: 'now', reg: reg, call: call && plain(call), n: CID }); }
  function plain(c) { var o = {}; Object.keys(c).forEach(function (k) { if (typeof c[k] !== 'function') o[k] = c[k]; }); return o; }
  air.onmessage = function (e) {
    var d = e.data || {}; if (d.k === 'now' && !boss) { var had = call; reg = d.reg; if (d.call && gone[d.call.id]) d.call = null; if (had && d.call && had.id === d.call.id) ['note', 'name', 'keys', 'move'].forEach(function (k) { d.call[k] = had[k]; }); if (had && had.stage === 'ended' && !d.call) d.call = had; call = d.call; if (call && (!had || had.id !== call.id)) { open = true; mini = false; view = 'call'; } draw(); }
    if (d.k === 'do' && boss) act(d.a, d.v); if (d.k === 'hi' && boss) tell(); if (d.k === 'bye' && !boss && wants()) setTimeout(start, 300);
  };

  // ---- line up / down
  function lib() { return window.JsSIPM ? Promise.resolve() : new Promise(function (ok, no) { var s = document.createElement('script'); s.src = LIB; s.onload = ok; s.onerror = function () { no(new Error('lib')); }; document.head.appendChild(s); }); }
  function down(quiet) { clearInterval(beat); beat = 0; ring(); var u = ua; ua = null; kind = ''; session = null; if (u) try { if (u.isRegistered && u.isRegistered()) u.unregister(); u.removeAllListeners(); setTimeout(function () { try { u.stop(); } catch (e) {} }, quiet ? 0 : 400); } catch (e) {} }
  function up(sip, register) {
    return lib().then(function () {
      return new Promise(function (ok, no) {
        down(true); host = sip.host; ice = sip.ice || []; var J = window.JsSIPM, t = setTimeout(function () { no(new Error('far')); }, 12000);
        ua = new J.UA({ sockets: [new J.WebSocketInterface(sip.url)], uri: 'sip:' + sip.ext + '@' + sip.host, authorization_user: sip.ext, realm: sip.realm, ha1: sip.ha1, register: !!register, register_expires: 120, session_timers: false, user_agent: 'Phone', connection_recovery_max_interval: 20 });
        kind = register ? 'full' : 'out'; var mine = ua;
        ua.on('connected', function () { if (ua !== mine) return; clearTimeout(t); if (!register) ok(); });
        ua.on('registered', function () { if (ua !== mine) return; reg = 'on'; clearTimeout(t); ok(); draw(); });
        ua.on('registrationFailed', function (e) { if (ua !== mine) return; clearTimeout(t); var c = e.response && e.response.status_code; reg = c === 401 || c === 403 ? 'no' : 'bad'; no(new Error(reg)); draw(); });
        ua.on('disconnected', function () { if (ua !== mine || !register) return; reg = 'bad'; draw(); });
        ua.on('newRTCSession', function (e) { if (e.originator === 'remote') coming(e.session, e.request); });
        ua.start();
      });
    });
  }
  function start(force) {   // receiving calls on this device
    if (!wants()) return; return own().then(function (yes) {
      if (!yes) { air.postMessage({ k: 'hi' }); return; } if (kind === 'full' && ua || call && call.stage !== 'ended') return; reg = 'wait'; draw();
      return post({ do: 'claim', client: CID, force: force ? 1 : '' }).then(function (r) {
        if (r.busy) { reg = 'busy'; draw(); return; } clearInterval(beat);
        return up(r.sip, true).catch(function (e) { if (reg === 'wait') reg = e.message === 'no' ? 'no' : 'bad'; draw(); }).then(function () {
          clearInterval(beat); beat = setInterval(function () { post({ do: 'beat', client: CID }).then(function (x) { if (x.ok) return; if (call && call.stage !== 'ended') return; down(); reg = 'busy'; draw(); }).catch(function () {}); }, 30000);
        });
      }).catch(function (e) { reg = 'bad'; err = why(e); draw(); });
    });
  }
  function stop() { keep('sb_ph_on', '0'); down(); if (web()) post({ do: 'free', client: CID }).catch(function () {}); reg = 'off'; draw(); }

  // ---- calls
  function why(e) {
    var c = e && e.response && e.response.data && e.response.data.error || e && e.message;
    return { far: me && me.kind === 'other' ? L('لا يوجد رد من خادم الهاتف. تحقق من الإنترنت.', 'The phone server does not answer. Check your connection.') : L('لا يوجد رد من خادم الهاتف. يعمل الهاتف من داخل السعودية فقط، ودون VPN.', 'The phone server does not answer. The phone works only inside Saudi Arabia, without a VPN.'), world: L('الاتصال بأرقام خارج البلد متوقف في إعدادات الهاتف.', 'Calls abroad are switched off in the phone settings.'), no_server: L('لم تُكتب بيانات مزود الهاتف بعد. افتح إعدادات الهاتف.', 'The details of the phone provider are missing. Open the phone settings.'), bad: L('لا يوجد اتصال بخادم الهاتف.', 'No connection to the phone server.'), no: L('رفض مركز الاتصال كلمة مرور الخط. اطلب من مدير النظام تحديثها.', 'The call centre refused the password of this line. Ask the system administrator to update it.'),
      no_password: L('لم تُحفظ كلمة مرور هذا الخط بعد. اطلبها من مدير النظام.', 'The password of this line is not saved yet. Ask the system administrator.'), no_dialer: L('لم يُحدد الخط الذي يبدأ المكالمات لهواتف المكتب. اطلب ذلك من مدير النظام.', 'No line is chosen to start calls for desk phones. Ask the system administrator.'), mic: L('المتصفح لا يسمح باستخدام الميكروفون. اسمح به من القفل بجانب عنوان الصفحة.', 'The browser does not allow the microphone. Allow it with the lock beside the page address.'),
      no_name: L('اكتب اسم الضيف أولاً.', 'Write the name of the guest first.'), phone: L('لم يُحفظ الرقم. راجعه ثم حاول مرة أخرى.', 'The number was not saved. Check it and try again.'), format: L('كلمة المرور قصيرة أو فيها مسافة.', 'The password is too short or contains a space.') }[c] || L('لم يتم ذلك. حاول مرة أخرى.', 'That did not work. Try again.');
  }
  function cause(e, dir) {
    var c = e.cause, s = e.message && e.message.status_code; if (/User Denied|Media/i.test(c)) return why({ message: 'mic' });
    if (s === 486 || s === 600 || c === 'Busy') return L('الرقم مشغول', 'Busy'); if (s === 603 || c === 'Rejected') return dir === 'out' ? L('لم تتم المكالمة: رفضها الطرف الآخر أو مركز الاتصال', 'Not connected: refused by the other side or the call centre') : L('رفضت المكالمة', 'You declined');
    if (c === 'Canceled') return dir === 'in' ? L('مكالمة فائتة', 'Missed call') : L('أُلغيت المكالمة', 'Cancelled'); if (s === 480 || s === 408 || c === 'No Answer' || c === 'Request Timeout') return L('لا يوجد رد', 'No answer'); if (s === 404 || s === 484) return L('الرقم غير صحيح', 'The number is not right'); if (s === 503 || s === 502) return L('الرقم غير متاح الآن', 'The number cannot be reached now'); if (c === 'Connection Error') return why({ message: 'bad' }); return L('انتهت المكالمة', 'The call ended');
  }
  function find(c) { post({ do: 'who', number: c.number }).then(function (g) { if (call && call.id === c.id) { call.guest = g; draw(); note(call); } }).catch(function () {}); }
  function media() { var m = keep('sb_ph_mic'); return { audio: { deviceId: m ? { ideal: m } : undefined, echoCancellation: true, noiseSuppression: true, autoGainControl: true }, video: false }; }
  function hear(pc) { pc.addEventListener('track', function (e) { var a = document.getElementById('sb-ph-a') || document.body.appendChild(Object.assign(document.createElement('audio'), { id: 'sb-ph-a', autoplay: true })), sp = keep('sb_ph_spk'); a.setAttribute('data-sb-own', ''); a.srcObject = e.streams[0]; if (sp && a.setSinkId) a.setSinkId(sp).catch(function () {}); a.play().catch(function () {}); }); }
  function follow(s, c) {
    session = s; var q = 0; s.on('icecandidate', function (e) { clearTimeout(q); q = setTimeout(e.ready, 250); });   // the server is on the open internet: no need to wait for more addresses
    s.on('peerconnection', function (e) { hear(e.peerconnection); }); if (s.connection) hear(s.connection);
    s.on('accepted', function () { ring(); if (call !== c) return; if (c.desk && c.stage === 'desk') return; c.stage = 'live'; c.t0 = Date.now(); draw(); });
    s.on('ended', function () { over(c, L('انتهت المكالمة', 'The call ended')); }); s.on('failed', function (e) { c.lost = c.dir === 'in' && e.cause === 'Canceled' && !/elsewhere/i.test(e.message && e.message.getHeader && e.message.getHeader('Reason') || ''); if (c.dir === 'in' && e.cause === 'Canceled' && !c.lost) { ring(); session = null; if (call === c) { call = null; open = false; } draw(); tidy(); return; } over(c, cause(e, c.dir)); });
    s.on('hold', function (e) { if (e.originator === 'local') c.held = true; draw(); }); s.on('unhold', function (e) { if (e.originator === 'local') c.held = false; draw(); }); s.on('muted', function () { c.muted = true; draw(); }); s.on('unmuted', function () { c.muted = false; draw(); });
  }
  function over(c, text) { ring(); session = null; if (call !== c || c.stage === 'ended') return; c.talk = c.t0 ? Math.round((Date.now() - c.t0) / 1000) : 0; c.stage = 'ended'; c.end = text; c.keys = c.move = false; note(null); if (mini) mini = false; draw(); tidy(); setTimeout(calls, 65000); }
  function tidy() { if (kind === 'out') { down(); reg = 'off'; draw(); } }
  function coming(s, rq) {
    var id = s.remote_identity, from = id && id.uri && id.uri.user || ''; if (call && call.stage !== 'ended' || !boss) { s.terminate({ status_code: 486 }); return; }
    call = { id: Date.now(), dir: 'in', number: /^(anonymous|unknown|restricted)$/i.test(from) ? '' : from, stage: 'ring', guest: null, note: '', name: '' }; open = true; mini = false; view = 'call'; err = done = ''; follow(s, call); ring('in'); draw(); note(call); if (call.number) find(call);
  }
  function dialOut(n) {
    if (!me || !me.line || call && call.stage !== 'ended') return; n = digits(n); if (n.replace(/\D/g, '').length < 2) return; if (!N.world && far(n)) { err = why({ message: 'world' }); open = true; mini = false; return draw(); }
    if (!me.line.ready) { err = why({ message: web() ? 'no_password' : 'no_dialer' }); draw(); return; }
    var c = call = { id: Date.now(), dir: 'out', number: n, stage: 'wait', guest: hint && same(hint.phone || hint.ext) === same(n) ? hint : null, note: '', name: '', desk: !web() }; err = done = ''; view = 'call'; open = true; mini = false; sound(); draw(); if (!c.guest || !c.guest.chats) find(c);
    own(true).then(function () { return kind === 'full' && ua && ua.isRegistered() ? null : post({ do: 'dial', client: CID }).then(function (r) { c.ext = r.desk; return up(r.sip, false); }); }).then(function () {
      if (call !== c || c.stage === 'ended') { tidy(); return; } var o = { pcConfig: { iceServers: ice } }, quiet = null;
      if (c.desk) { quiet = sound().createMediaStreamDestination(); o.mediaStream = quiet.stream; } else o.mediaConstraints = media();
      c.stage = c.desk ? 'desk' : 'call'; draw(); var s = ua.call('sip:' + (c.desk ? c.ext : wire(n)) + '@' + host, o); follow(s, c);
      s.on('progress', function (e) { if (call !== c) return; if (!c.desk) { c.stage = 'ringing'; if (!(e.response && e.response.body)) ring('out'); draw(); } });
      if (c.desk) s.on('confirmed', function () {   // the desk phone was picked up: hand it over to the guest's number
        c.stage = 'pass'; draw(); s.refer('sip:' + wire(n) + '@' + host, { eventHandlers: { accepted: function () { finish(); }, failed: function () { over(c, L('لم يتم تحويل المكالمة إلى الضيف', 'The call could not be passed to the guest')); s.terminate(); }, requestFailed: function () { over(c, L('لم يتم تحويل المكالمة إلى الضيف', 'The call could not be passed to the guest')); s.terminate(); } } });
        function finish() { c.handed = true; over(c, L('المكالمة الآن على هاتف مكتبك', 'The call is now on your desk phone')); try { if (!s.isEnded()) s.terminate(); } catch (e) {} }
      });
    }).catch(function (e) { over(c, why(e)); });
  }
  function act(a, v) {
    if (!boss) { air.postMessage({ k: 'do', a: a, v: v }); return; } var c = call, s = session; if (!c) return;
    if (a === 'answer' && s && c.stage === 'ring') { ring(); c.stage = 'wait'; draw(); s.answer({ mediaConstraints: media(), pcConfig: { iceServers: ice } }); }
    if (a === 'hang') { if (s && !s.isEnded()) { try { if (c.stage === 'ring') s.terminate({ status_code: 486 }); else s.terminate(); } catch (e) { over(c, L('انتهت المكالمة', 'The call ended')); } } else over(c, L('أُلغيت المكالمة', 'Cancelled')); }
    if (!s || c.stage !== 'live') return;
    if (a === 'mute') { if (s.isMuted().audio) s.unmute({ audio: true }); else s.mute({ audio: true }); }
    if (a === 'hold') { if (s.isOnHold().local) s.unhold(); else s.hold(); }
    if (a === 'tone') { s.sendDTMF(v, { transportType: 'RFC2833' }); blip(v); }
    if (a === 'pass' && !N.world && far(v)) { c.oops = why({ message: 'world' }); return draw(); }
    if (a === 'pass') { c.passing = true; draw(); s.refer('sip:' + wire(v) + '@' + host, { eventHandlers: { accepted: function () { var t = mate(v); over(c, L('حُولت المكالمة إلى ', 'Transferred to ') + (t ? branch(t) : nice(v))); try { s.terminate(); } catch (e) {} }, failed: no, requestFailed: no } }); }
    function no() { c.passing = false; c.oops = L('لم يتم التحويل. الضيف ما زال معك.', 'The transfer did not work. The guest is still with you.'); draw(); }
  }
  // a message of the computer when this window is behind others
  var card = null; function note(c) {
    if (card) { try { card.close(); } catch (e) {} card = null; } if (!c || c.stage !== 'ring' || !document.hidden || !window.Notification || Notification.permission !== 'granted') return;
    try { card = new Notification(L('مكالمة واردة', 'Incoming call'), { body: title(c), tag: 'sb-phone', requireInteraction: true, lang: L('ar', 'en'), dir: L('rtl', 'ltr'), icon: '/brand-assets/midyaf/logo_thumbnail.svg' }); card.onclick = function () { window.focus(); card.close(); }; } catch (e) {}
  }

  // ---- the list of calls; on a desk line also "you have just spoken with"
  function calls() {
    if (!me || !me.line || document.hidden && web()) return; return window.axios.get(url('/calls')).then(function (r) {
      var was = log; log = r.data.calls; badge = log.filter(function (c) { return c.open; }).length;
      if (!web() && was && !(call && call.stage !== 'ended')) { var n = log.filter(function (c) { return c.kind !== 'missed' && c.talk > 0 && c.phone && !was.some(function (w) { return w.id === c.id; }); })[0]; if (n && !(call && same(call.number) === n.phone && !call.handed)) { call = { id: Date.now(), dir: n.kind, number: n.phone, stage: 'ended', talk: n.talk, end: L('انتهت المكالمة على هاتف مكتبك', 'The call on your desk phone ended'), guest: null, note: '', name: '' }; open = true; mini = false; view = 'call'; find(call); } }
      draw();
    }).catch(function () { if (!log) { log = []; draw(); } });
  }

  // ---- drawing
  function av(c, cls) { var g = c.guest || {}; return '<i class="av ' + (cls || '') + '"' + (g.face ? ' style="background-image:url(&quot;' + esc(encodeURI(g.face)) + '&quot;)"' : ' data-n="' + esc(g.name || '') + '"') + '>' + (g.face ? '' : ic('user')) + '</i>'; }
  function pad(a) { return '<div class="keys">' + ['1', '2ABC', '3DEF', '4GHI', '5JKL', '6MNO', '7PQRS', '8TUV', '9WXYZ', '*', '0+', '#'].map(function (k) { return '<button type="button" data-a="' + a + '" data-v="' + k[0] + '">' + k[0] + '<small>' + k.slice(1) + '</small></button>'; }).join('') + '</div>'; }
  function ib(a, icon, text, on) { return '<button type="button" class="ib" data-a="' + a + '" title="' + text + '" aria-label="' + text + '"' + (on == null ? '' : ' aria-pressed="' + !!on + '"') + '>' + ic(icon) + '</button>'; }
  function status() {
    if (!web()) return { off: '' }[reg] || L('المكالمات ترن على هاتف مكتبك', 'Calls ring on your desk phone');
    return { off: L('المكالمات الواردة لا ترن هنا', 'Incoming calls do not ring here'), wait: L('جارٍ الاتصال بمركز الاتصال…', 'Connecting to the call centre…'), on: L('المكالمات الواردة ترن هنا', 'Incoming calls ring here'), busy: L('الهاتف يعمل على جهاز آخر', 'The phone is on, on another device'), bad: L('لا يوجد اتصال بخادم الهاتف', 'No connection to the phone server'), no: L('رفض مركز الاتصال كلمة مرور الخط', 'The call centre refused the password') }[reg];
  }
  function chats(g) {
    if (!g || !g.chats || !g.chats.length) return ''; return '<h3>' + L('آخر محادثاته', 'Latest chats') + (g.count > 3 ? ' · ' + g.count : '') + '</h3><ul>' + g.chats.map(function (c) { return '<li><button type="button" class="rw" data-a="chat" data-v="' + c.id + '"><span class="d">' + ic('chat') + '</span><div><b>' + esc(c.text || L('محادثة', 'Chat') + ' #' + c.id) + '</b><span class="s">' + esc((c.labels || []).slice(0, 2).map(tag).concat(ago(c.at)).join(' · ')) + '</span></div></button></li>'; }).join('') + '</ul>';
  }
  function tag(t) { if (ar()) return t.replace(/^(تصنيف|قسم|موقع)-/, '').replace(/-/g, ' '); var b = Object.keys(Q).filter(function (k) { return Q[k][0] === t; })[0], x = (window.SB_MENU.TAGS || []).filter(function (y) { return y[0] === t; })[0]; return b ? Q[b][1] : x ? x[1] : t; }
  function ago(at) { var s = Date.now() / 1000 - at, d = new Date(at * 1000), o = s < 72000 ? { hour: 'numeric', minute: '2-digit', hour12: true } : { day: 'numeric', month: 'long' }; return d.toLocaleString(ar() ? 'ar-EG-u-nu-latn' : 'en-GB', o).replace(/[ap]m/, function (x) { return x.toUpperCase(); }); }
  function row(c) {
    var t = new Date(c.at.replace(' ', 'T') + '+03:00').getTime() / 1000, k = { missed: ['miss', 'miss', L('فائتة', 'Missed')], in: ['inn', 'in', L('واردة', 'Incoming')], out: ['out', 'out', L('صادرة', 'Outgoing')] }[c.kind];
    return '<li><button type="button" class="rw" data-a="fill" data-v="' + esc(c.phone || '') + '"' + (c.phone ? '' : ' disabled') + '><span class="d ' + k[1] + '" title="' + k[2] + '">' + ic(k[0]) + '</span><div><b>' + (c.name ? esc(c.name) : bdi(nice(c.phone))) + '</b><span class="s">' + k[2] + ' · ' + esc(ago(t)) + (c.talk ? ' · ' + bdi(clock(c.talk)) : '') + '</span></div>' + (c.open ? '<span class="tag">' + L('بلا رد', 'Call back') + '</span>' : '') + '</button></li>';
  }
  function body() {
    if (view === 'log') return !log ? '<div class="em" role="status"><svg class="ld" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="10"/><circle cx="12" cy="12" r="10"/></svg><span class="s">' + L('جارٍ التحميل…', 'Loading…') + '</span></div>' : log.length ? '<ul>' + log.map(row).join('') + '</ul>' : '<div class="em"><i>' + ic('list') + '</i><b>' + L('لا توجد مكالمات حديثة', 'No recent calls') + '</b><span class="s">' + L('هنا تظهر مكالمات خطك في الأيام الأخيرة', 'Recent calls of your line appear here') + '</span></div>';
    if (view === 'call' && call) return inCall(call);
    if (!me.line) return '<p class="s">' + L('ليس لك خط هاتف. اختر لنفسك خطاً من إعدادات الهاتف.', 'You have no phone line. Give yourself one in the phone settings.') + '</p><button type="button" class="big" data-a="set">' + L('إعدادات الهاتف', 'Phone settings') + '</button>';
    var on = keep('sb_ph_on') === '1', g = hint, h = '';
    h += '<div class="on"><div><b style="font-weight:500">' + (web() ? L('استقبال المكالمات', 'Receive calls') : L('هاتف المكتب', 'Desk phone')) + '</b><span class="s">' + status() + '</span></div>' + (web() ? reg === 'busy' && on ? '<button type="button" class="big sec" style="width:auto;min-height:36px" data-a="here">' + L('استخدمه هنا', 'Use it here') + '</button>' : '<button type="button" class="sw" role="switch" data-a="on" aria-checked="' + on + '" aria-label="' + L('استقبال المكالمات', 'Receive calls') + '"></button>' : '') + '</div>';
    if (!me.line.ready) h += '<p class="er">' + why({ message: web() ? 'no_password' : 'no_dialer' }) + '</p>'; else if (web() && on && (reg === 'bad' || reg === 'no')) h += '<p class="er">' + why({ message: reg === 'bad' ? 'far' : 'no' }) + '</p>';
    h += '<form data-f="dial"><div class="nr"><input id="sb-ph-n" type="text" inputmode="tel" autocomplete="off" dir="auto" value="' + esc(dial) + '" placeholder="' + L('رقم أو اسم ضيف', 'A number or a guest’s name') + '" aria-label="' + L('رقم أو اسم ضيف', 'A number or a guest’s name') + '">' + (dial ? ib('del', 'del', L('حذف', 'Delete')) : '') + '</div></form>';
    if (hits.length) return h + '<ul>' + hits.map(function (x) { return '<li><button type="button" class="rw" data-a="fill" data-v="' + esc(x.phone_number) + '"><span class="d">' + ic('user') + '</span><div><b>' + esc(x.name) + '</b><span class="s">' + bdi(nice(x.phone_number)) + '</span></div></button></li>'; }).join('') + '</ul>';
    if (g && (g.name || g.ext) && same(g.phone || g.ext) === same(dial)) h += '<p style="text-align:center"><b style="font-weight:500">' + esc(title({ guest: g, number: dial })) + '</b></p>';
    return h + pad('key') + '<button type="button" class="big" data-a="dial"' + (/[A-Za-z؀-ۿ]/.test(dial.replace(/[٠-٩]/g, '')) || digits(dial).length < 3 || !me.line.ready ? ' disabled' : '') + '>' + ic('phone') + L('اتصال', 'Call') + '</button>';
  }
  function inCall(c) {
    var g = c.guest || {}, live = c.stage === 'live', known = g.id || g.ext;
    var line = { wait: L('جارٍ الاتصال…', 'Connecting…'), call: L('جارٍ الاتصال…', 'Calling…'), ringing: L('يرن عند الطرف الآخر…', 'Ringing…'), ring: L('مكالمة واردة', 'Incoming call'), desk: L('ارفع سماعة هاتفك ', 'Pick up your desk phone ') + (c.ext || ''), pass: L('جارٍ تحويلك إلى الضيف…', 'Connecting you to the guest…'), ended: c.end }[c.stage];
    var h = '<div class="who">' + av(c, /^(ring|ringing|desk)$/.test(c.stage) ? 'rg' : '') + '<b>' + (g.name || g.ext ? esc(title(c)) : bdi(nice(c.number))) + '</b>' + (g.name && !g.ext ? '<span class="s">' + bdi(nice(c.number)) + '</span>' : c.guest && !known && c.number ? '<span class="s">' + L('رقم جديد، غير محفوظ', 'New number, not saved') + '</span>' : '') + (live ? '<span class="tm" data-t>' + clock((Date.now() - c.t0) / 1000) + '</span>' + (c.held ? '<span class="s">' + L('الضيف في الانتظار', 'The guest is on hold') + '</span>' : '') : '<span class="s" role="status">' + esc(line) + (c.stage === 'ended' && c.talk ? ' · ' + bdi(clock(c.talk)) : '') + '</span>') + '</div>';
    if (c.oops) h += '<p class="er">' + esc(c.oops) + '</p>';
    if (c.stage === 'ring') return h + '<div class="two"><button type="button" class="big ans" data-a="answer">' + ic('phone') + L('رد', 'Answer') + '</button><button type="button" class="big no" data-a="hang">' + ic('down') + L('رفض', 'Decline') + '</button></div>' + chats(g);
    if (c.stage === 'ended') {
      h += done ? '<p class="ok">' + done + '</p>' : !N.note || c.dir === 'in' && c.lost || !c.number || g.ext ? '' : '<form data-f="note" style="display:grid;gap:8px">' + (c.guest && !known ? '<input class="tx" id="sb-ph-w" maxlength="120" value="' + esc(c.name) + '" placeholder="' + L('اسم الضيف لحفظه', 'Name of the guest, to save it') + '">' : '') + '<textarea id="sb-ph-t" maxlength="3500" placeholder="' + L('ملاحظة عن المكالمة، يراها الموظفون فقط', 'A note about the call; only staff see it') + '">' + esc(c.note) + '</textarea><button class="big" style="background:#2781f6"' + (c.note.trim() || c.guest && !known && c.name.trim() ? '' : ' disabled') + '>' + L('حفظ', 'Save') + '</button></form>';
      return h + chats(g) + '<div class="two"><button type="button" class="big sec" data-a="again"' + (c.number ? '' : ' disabled') + '>' + ic('phone') + L('اتصال', 'Call') + '</button><button type="button" class="big sec" data-a="done">' + L('إغلاق', 'Close') + '</button></div>';
    }
    if (live) {
      function b(a, icon, t, on, dis) { return '<button type="button" data-a="' + a + '" aria-pressed="' + !!on + '"' + (dis ? ' disabled' : '') + '>' + ic(icon) + t + '</button>'; }
      h += '<div class="tl">' + b('mute', c.muted ? 'off' : 'mic', c.muted ? L('إلغاء الكتم', 'Unmute') : L('كتم', 'Mute'), c.muted) + b('hold', c.held ? 'play' : 'hold', c.held ? L('متابعة', 'Resume') : L('انتظار', 'Hold'), c.held) + b('pads', 'keys', L('الأرقام', 'Keypad'), c.keys) + b('move', 'move', L('تحويل', 'Transfer'), c.move, c.passing) + '</div>';
      if (c.keys) h += pad('tone'); if (c.passing) h += '<p class="s" style="text-align:center">' + L('جارٍ التحويل…', 'Transferring…') + '</p>';
      else if (c.move) h += '<h3>' + L('إلى من تحول المكالمة؟', 'Transfer to whom?') + '</h3><ul>' + me.team.filter(function (t) { return t.ext !== me.line.ext; }).map(function (t) { return '<li><button type="button" class="rw" data-a="pass" data-v="' + t.ext + '"><div><b>' + esc(branch(t)) + '</b><span class="s">' + esc((t.name ? staff(t.name) + ' · ' : '') + t.ext) + '</span></div>' + ic('move') + '</button></li>'; }).join('') + '</ul><form data-f="pass"><div class="nr"><input id="sb-ph-m" inputmode="tel" dir="ltr" autocomplete="off" placeholder="' + L('أو رقم آخر ثم Enter', 'Or another number, then Enter') + '"></div></form>';
    }
    return h + '<button type="button" class="big no" data-a="hang">' + ic('down') + (live ? L('إنهاء المكالمة', 'End call') : L('إلغاء', 'Cancel')) + '</button>' + (c.keys || c.move ? '' : chats(g));
  }
  var tall = 0; function draw() {
    tell(); item(); if (!me || !open) { if (box) { box.remove(); box = null; } return; } var busy = call && call.stage !== 'ended', small = mini && call && call.stage === 'live';
    if (!box) { box = document.createElement('section'); box.id = 'sb-ph'; box.setAttribute('data-sb-own', ''); box.setAttribute('role', 'dialog'); box.addEventListener('click', press); box.addEventListener('submit', send); box.addEventListener('input', typed); box.addEventListener('keydown', function (e) { if (e.key === 'Escape') { e.stopPropagation(); away(); } }); document.body.appendChild(box); }
    box.dir = L('rtl', 'ltr'); box.className = small ? 'mini' : view === 'log' ? 'log' : ''; box.setAttribute('aria-label', L('الهاتف', 'Phone')); fit(); var f = document.activeElement, id = f && box.contains(f) && f.id, at = id && f.selectionStart, old = box.querySelector('.bd'), top = old && box._v === view ? old.scrollTop : 0;
    if (small) box.innerHTML = '<div class="mn" data-a="full">' + av(call) + '<div><b>' + (call.guest && (call.guest.name || call.guest.ext) ? esc(title(call)) : bdi(nice(call.number))) + '</b><span class="tm" data-t>' + clock((Date.now() - call.t0) / 1000) + '</span></div>' + ib('mute', call.muted ? 'off' : 'mic', call.muted ? L('إلغاء الكتم', 'Unmute') : L('كتم', 'Mute'), call.muted) + '<button type="button" class="ib hang" data-a="hang" aria-label="' + L('إنهاء المكالمة', 'End call') + '">' + ic('down') + '</button></div>';
    else box.innerHTML = '<header><b>' + (view === 'log' ? L('المكالمات', 'Calls') : L('الهاتف', 'Phone')) + (me.line ? '<small>' + L('خط ', 'Line ') + bdi(me.line.ext) + (mate(me.line.ext) ? ' · ' + esc(branch(mate(me.line.ext))) : '') + '</small>' : '') + '</b>' + (busy ? (call.stage === 'live' ? ib('min', 'min', L('تصغير', 'Make small')) : '') : (me.line ? ib('v:pad', 'keys', L('لوحة الأرقام', 'Keypad'), view === 'pad' || view === 'call') + ib('v:log', 'list', L('المكالمات', 'Calls'), view === 'log') : '') + ib('set', 'gear', L('إعدادات الهاتف', 'Phone settings')) + ib('shut', 'x', L('إغلاق', 'Close'))) + '</header><div class="bd">' + (err ? '<p class="er" role="alert">' + esc(err) + '</p>' : '') + body() + '</div>';
    // the list of calls is as tall as the keypad, empty or full (owner, 25 Dec 2026: "as any softphone application")
    if (!small && view === 'pad' && !hits.length && me.line) tall = box.offsetHeight; box.style.height = !small && view === 'log' && tall ? tall + 'px' : '';
    box._v = view; box.querySelectorAll('.av[data-n]').forEach(function (e) { var n = e.dataset.n; if (n && window.SB_PAINT) { var ks = e.innerHTML; e.innerHTML = ''; if (!window.SB_PAINT(e, n) && !e.style.backgroundImage) e.innerHTML = ks; } });
    if (top) box.querySelector('.bd').scrollTop = top; if (id) { var x = document.getElementById(id); if (x) { x.focus({ preventScroll: true }); try { x.setSelectionRange(at, at); } catch (e) {} } }
    clearInterval(tick); if (call && call.stage === 'live') tick = setInterval(function () { document.querySelectorAll('#sb-ph [data-t]').forEach(function (e) { e.textContent = clock((Date.now() - call.t0) / 1000); }); }, 500);
  }
  function fit() { var a = document.querySelector('aside'), r = a && innerWidth >= 768 ? a.getBoundingClientRect() : null, w = r && r.width ? (ar() ? innerWidth - r.left : r.right) : 0; if (box) box.style.setProperty('--sb-ph-x', Math.round(w + 12) + 'px'); }
  function away() { if (call && call.stage === 'live') mini = true; else if (!call || call.stage === 'ended') { open = false; if (call) { gone[call.id] = 1; call = null; view = 'pad'; } } err = done = ''; draw(); }
  function show(v) { open = true; mini = false; err = done = ''; if (call && call.stage !== 'ended') view = 'call'; else { view = v || 'pad'; if (view === 'log' || !log) calls(); } draw(); if (view === 'pad' && innerWidth > 767) { var i = document.getElementById('sb-ph-n'); if (i) i.focus(); } }
  function fill(n) { dial = mate(same(n)) ? same(n) : nice(n); hits = []; hint = null; call = call && call.stage !== 'ended' ? call : null; show('pad'); look(); }
  // whose number is it / which numbers has this name
  var lt = 0; function look() {
    clearTimeout(lt); var q = dial.trim(); if (/[A-Za-z؀-ۿ]/.test(q.replace(/[٠-٩]/g, ''))) { if (q.length < 2) { hits = []; return; } lt = setTimeout(function () { window.axios.get('/api/v1/accounts/' + window.SB_MENU.acct() + '/contacts/search', { params: { q: q, page: 1, include_contact_inboxes: false } }).then(function (r) { if (dial.trim() !== q) return; hits = (r.data.payload || []).filter(function (c) { return c.phone_number; }).slice(0, 6); draw(); }).catch(function () {}); }, 260); return; }
    hits = []; var n = same(q); if (!mate(n) && n.length < N.size) { hint = null; return; } lt = setTimeout(function () { post({ do: 'who', number: q }).then(function (g) { if (dial.trim() === q) { hint = g; draw(); } }).catch(function () {}); }, 260);
  }
  function go(path) { window.SB_MENU.vueApp().config.globalProperties.$router.push('/app/accounts/' + window.SB_MENU.acct() + path); }
  function press(e) {
    var b = e.target.closest('[data-a]'); if (!b || b.disabled) return; var a = b.dataset.a, v = b.dataset.v; sound(); err = '';
    if (a.indexOf('v:') === 0) { call = null; show(a.slice(2)); return; }
    if (a === 'set') { go('/dashboard?phone=1'); if (call && call.stage === 'live') mini = true; else open = !!(call && call.stage !== 'ended'); return draw(); }
    if (a === 'shut') return away(); if (a === 'min') { mini = true; return draw(); } if (a === 'full') { mini = false; return draw(); }
    if (a === 'on') { if (window.Notification && Notification.permission === 'default') try { Notification.requestPermission(); } catch (x) {} if (keep('sb_ph_on') === '1') { if (!boss) own(true).then(stop); else stop(); } else { keep('sb_ph_on', '1'); warm().then(function () { own(true).then(function () { start(); }); }).catch(function () { keep('sb_ph_on', '0'); err = why({ message: 'mic' }); draw(); }); draw(); } return; }
    if (a === 'here') { own(true).then(function () { start(true); }); return; }
    if (a === 'key') { dial = digits(dial) + v; blip(v); look(); return draw(); } if (a === 'del') { dial = dial.trim().slice(0, -1).trim(); look(); return draw(); } if (a === 'fill') { return fill(v); }
    if (a === 'dial') return dialOut(dial); if (a === 'again') { var n = call.number; call = null; return dialOut(n); } if (a === 'done') return away();
    if (a === 'chat') { go('/conversations/' + v); if (call && call.stage === 'live') mini = true; else if (innerWidth < 768) open = !!(call && call.stage !== 'ended'); return draw(); }
    if (a === 'pads') { call.keys = !call.keys; call.move = false; return draw(); } if (a === 'move') { call.move = !call.move; call.keys = false; call.oops = ''; return draw(); }
    act(a, v);
  }
  // the browser asks for the microphone now, not when the first guest is waiting
  function warm() { return navigator.mediaDevices.getUserMedia({ audio: true }).then(function (s) { s.getTracks().forEach(function (t) { t.stop(); }); }); }
  function typed(e) { var i = e.target; if (i.id === 'sb-ph-n') { dial = i.value; var was = hits.length; look(); draw(); } if (call && i.id === 'sb-ph-t') { call.note = i.value; ready(); } if (call && i.id === 'sb-ph-w') { call.name = i.value; ready(); } }
  function ready() { var b = box.querySelector('[data-f="note"] .big'); if (b) b.disabled = !(call.note.trim() || call.name.trim()); }
  function send(e) {
    e.preventDefault(); var f = e.target, k = f.dataset.f; if (k === 'dial') { if (hits.length === 1) return fill(hits[0].phone_number); if (!/[A-Za-z؀-ۿ]/.test(dial.replace(/[٠-٩]/g, ''))) dialOut(dial); return; }
    if (k === 'pass') { var n = digits(f.querySelector('input').value); if (n.length > 2) act('pass', n); return; }
    if (k === 'note') {
      var c = call, head = '📞 ' + (c.dir === 'in' ? L('مكالمة واردة', 'Incoming call') : L('مكالمة صادرة', 'Outgoing call')) + (c.talk ? ' (' + clock(c.talk) + ')' : ''), b = f.querySelector('.big'); b.disabled = true;
      post({ do: 'note', number: c.number, name: c.name, text: c.note.trim() ? head + '\n' + c.note.trim() : '' }).then(function (r) { if (call !== c) return; err = ''; done = (r.chat ? L('حُفظت الملاحظة في محادثة الضيف.', 'The note is in the guest’s chat.') : c.note.trim() ? L('حُفظت الملاحظة في صفحة الضيف.', 'The note is on the guest’s page.') : L('حُفظ الضيف.', 'The guest is saved.')); draw(); }).catch(function (x) { err = why(x); draw(); }); return;
    }
  }

  // ---- the button at the top of the side menu (always in sight, on every page), its key Alt+T, the button in a chat, tel: links. The rows «مركز الاتصال»
  // (live phone, dashboard, settings) are a group of the side menu: vueapp.html.erb, GROUPS (owner, 25 Dec 2026)
  window.SB_PHONE_NAV = function () { return me && (me.line || me.can_edit) ? { tap: tap, missed: function () { return badge; } } : null; };
  function item() {
    var pen = document.querySelector('aside > section button:has([class*="i-lucide-pen"], [class*="i-lucide-square-pen"])'), b = document.getElementById('sb-ph-top'); if (!window.SB_PHONE_NAV() || !pen) { if (b) b.remove(); return; } var at = pen.closest('span.inline-flex') || pen;
    if (!b) { b = document.createElement('button'); b.type = 'button'; b.id = 'sb-ph-top'; b.setAttribute('data-sb-own', ''); b.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + I.phone + '</svg>'; b.addEventListener('click', tap); }
    if (b.previousElementSibling !== at) at.after(b); if (b.className !== pen.className) b.className = pen.className;
    var n = L('الهاتف المباشر', 'Live phone') + (badge ? L('، مكالمات فائتة: ', ', missed calls: ') + badge : '') + (innerWidth < 768 ? '' : ' (' + (/Mac/.test(navigator.platform) ? '⌥T' : 'Alt+T') + ')'); if (b.title !== n) { b.title = n; b.setAttribute('aria-label', n); }
    var want = badge ? '<em>' + (badge > 99 ? '99+' : badge) + '</em>' : reg === 'on' ? '<i></i>' : wants() && reg !== 'off' ? '<i class="w"></i>' : '', old = b.querySelector('em, i'); if ((old ? old.outerHTML : '') !== want) { if (old) old.remove(); if (want) b.insertAdjacentHTML('beforeend', want); }
  }
  document.addEventListener('keydown', function (e) { if (e.altKey && !e.ctrlKey && !e.metaKey && !e.shiftKey && e.code === 'KeyT' && window.SB_PHONE_NAV()) { e.preventDefault(); e.stopPropagation(); if (!e.repeat) tap(); } }, true);
  function tap() { if (open && !mini && !(call && call.stage !== 'ended')) return away(); show(call ? 'call' : badge && view !== 'log' ? 'log' : 'pad'); if (innerWidth < 768) setTimeout(function () { ['pointerdown', 'click'].forEach(function (x) { document.body.dispatchEvent(new PointerEvent(x, { bubbles: true })); }); }, 50); }
  function header() {
    var c = me && me.line && window.SB_MENU.getter('getSelectedChat'), p = c && c.meta && c.meta.sender && c.meta.sender.phone_number, w = innerWidth >= 768 && /\/conversations\/\d+/.test(location.pathname) && document.querySelector('.conversation-details-wrap .header-actions-wrap'), b = document.querySelector('.sb-ph-b');
    if (!w || !p) { if (b) b.remove(); return; } if (!b || !w.contains(b)) { if (b) b.remove(); b = document.createElement('button'); b.type = 'button'; b.className = 'sb-ph-b'; b.setAttribute('data-sb-own', ''); b.innerHTML = '<svg viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + I.phone + '</svg>'; b.onclick = function () { fill(b._p); }; w.prepend(b); } b._p = p; var t = L('اتصال هاتفي بالضيف', 'Phone the guest'); if (b.title !== t) { b.title = t; b.setAttribute('aria-label', t); }
  }
  document.addEventListener('click', function (e) { var a = e.target.closest && e.target.closest('a[href^="tel:"]'); if (!a || !me || !me.line || e.target.closest('button') && !a.contains(e.target.closest('button'))) return; var n = decodeURIComponent(a.getAttribute('href').slice(4)); if (digits(n).length < 3) return; e.preventDefault(); e.stopPropagation(); fill(n); }, true);
  window.SB_DIAL = function (n) { if (me && me.line) fill(n); else location.href = 'tel:' + n; };
  window.SB_PHONE = function () { return me && (me.line || me.can_edit) ? show() || true : false; };
  window.addEventListener('beforeunload', function (e) { if (boss && call && /live|ringing|call$/.test(call.stage)) { e.preventDefault(); e.returnValue = ''; } });
  window.addEventListener('pagehide', function () { if (!boss) return; if (kind === 'full') { try { ua.unregister(); } catch (e) {} } air.postMessage({ k: 'bye' }); if (letgo) letgo(); });
  window.addEventListener('online', function () { if (wants() && boss && reg !== 'on') start(); });
  window.addEventListener('resize', fit);

  function boot() {
    if (!window.SB_MENU || !window.axios || !window.SB_MENU.acct() || !window.SB_MENU.getter('getCurrentUserID')) return; if (!asked) { asked = 1; if (!document.getElementById('sb-ph-css')) { var s = document.createElement('style'); s.id = 'sb-ph-css'; s.textContent = css; document.head.appendChild(s); }
      window.axios.get(url()).then(function (r) { set(r.data); draw(); if (!me.line) return; setTimeout(calls, 2500); setInterval(calls, web() ? 180000 : 60000); air.postMessage({ k: 'hi' }); start(); }).catch(function () { setTimeout(function () { asked = 0; }, 60000); }); }
    if (!me) return; if (!linked) { linked = 1; if (/[?&]phone=live/.test(location.search) && window.SB_PHONE_NAV() && !open) show('pad'); } var l = L('a', 'e'); if (l !== lang) { lang = l; draw(); } item(); header(); fit(); page();
    if (wants() && !boss && reg === 'off') start(); if (wants() && boss && reg === 'busy' && Date.now() % 60000 < 1600) start();
  }
  // ---- the settings page (sb-phone-set.js) on /dashboard?phone=1; /dashboard?phone=live opens the phone itself
  window.SB_PH = { me: function () { return me; }, state: function () { return { reg: reg, line: status() }; }, keep: keep, why: why, wants: wants, go: go, staff: staff, lib: lib,
    change: function (d) { var was = me && me.line && me.line.ext + me.line.mode + me.line.ready; set(d); if ((me.line && me.line.ext + me.line.mode + me.line.ready) !== was) { down(); reg = 'off'; } draw(); if (wants()) start(); }, renew: function () { down(); reg = 'off'; draw(); if (wants()) start(); },
    receive: function (yes) { if (!yes) { if (boss) stop(); else own(true).then(stop); return Promise.resolve(); } keep('sb_ph_on', '1'); if (window.Notification && Notification.permission === 'default') try { Notification.requestPermission(); } catch (x) {} return warm().then(function () { return own(true).then(function () { return start(); }); }, function (e) { keep('sb_ph_on', '0'); throw new Error('mic'); }); },
    ring: function () { sound(); ring('in'); setTimeout(function () { if (!(call && call.stage === 'ring')) ring(); }, 1600); } };
  var asks = 0; function page() {
    var on = /\/dashboard$/.test(location.pathname) && /[?&]phone=1/.test(location.search) && me && (me.line || me.can_edit), main = on && document.querySelector('#app main'); if (window.SB_PHONE_SET) window.SB_PHONE_SET(main || null); else if (main && !asks) { asks = 1; var s = document.createElement('script'); s.src = '/brand-assets/midyaf/sb-phone-set.js?v=5'; s.onload = page; s.onerror = function () { asks = 0; }; document.head.appendChild(s); }
  }
  new MutationObserver(function () { if (me && /[?&]phone=1/.test(location.search) !== !!document.getElementById('sb-pset')) page(); }).observe(document.documentElement, { childList: true, subtree: true });
  setInterval(boot, 1500); setTimeout(boot, 300); window.SB_DRAW(function () { if (me) { item(); header(); } });
})();
