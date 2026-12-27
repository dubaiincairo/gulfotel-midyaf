/* Midyaf: the switch for demo data (owner, 27 Dec 2026: "the empty tool without demo data … enable demo data with a button, like an on and off switcher").
   On = the administrator goes to the demo hotel next to the real one, off = back to the real one; server: config/initializers/midyaf_demo.rb.
   Real hotel: a card on the start page while it has hardly any chats of its own, later one quiet line at its foot. On phones: the side menu. Demo hotel: a line on top of every page,
   so nobody takes invented data for real. Raise v= in vueapp.html.erb when this changes. */
(function () {
  var st = document.createElement('style'); st.setAttribute('data-sb-own', ''); st.textContent = `
#sb-demo-bar { flex: none; position: relative; z-index: 30; display: flex; align-items: center; justify-content: center; gap: 12px; min-height: 38px; padding: 3px 16px; box-sizing: border-box; background: #e6f0fe; color: #12427f; font-size: 13px; line-height: 20px; } .dark #sb-demo-bar { background: #14294a; color: #cfe2ff; }
#sb-demo-bar b { font-weight: 600; } #sb-demo-bar p { margin: 0; min-width: 0; } html.sb-demo body { display: flex; flex-direction: column; height: 100vh; height: 100dvh; } html.sb-demo #app { flex: 1 1 0; min-height: 0; height: auto; } html.sb-demo #app :is(.h-screen, .h-dvh) { height: 100%; }
.sb-dsw { position: relative; flex: none; width: 44px; height: 26px; margin: 0; padding: 0; border: 0; border-radius: 99px; background: #8b8d98; cursor: pointer; transition: background-color .2s; } .sb-dsw::before { content: ''; position: absolute; inset: -9px; } .sb-dsw i { position: absolute; top: 3px; inset-inline-start: 3px; width: 20px; height: 20px; border-radius: 50%; background: #fff; box-shadow: 0 1px 3px rgb(0 0 0 / .3); transition: inset-inline-start .25s cubic-bezier(.32, .72, 0, 1); }
#sb-land .sb-dsw[aria-checked="false"], .sb-dsw[aria-checked="false"] { background: #8b8d98; } #sb-land .sb-dsw[aria-checked="true"], .sb-dsw[aria-checked="true"] { background: #2781f6; } .sb-dsw[aria-checked="true"] i { inset-inline-start: 21px; } .sb-dsw:disabled { opacity: .6; cursor: default; } .sb-dsw:focus-visible { outline: 2px solid #2781f6; outline-offset: 3px; }
#sb-land .dm { display: flex; align-items: center; gap: 18px; padding: 18px 22px; border: 1px solid #bcd6fb; border-radius: 18px; background: #f3f8ff; } .dark #sb-land .dm { border-color: #24477c; background: #101d33; } #sb-land .dm div { flex: 1; min-width: 0; } #sb-land .dm b { display: block; font-size: 16px; line-height: 26px; font-weight: 600; } #sb-land .dm p { font-size: 14px; line-height: 22px; color: var(--mut); text-wrap: pretty; }
#sb-demo-row { flex: none; display: flex; align-items: center; justify-content: space-between; gap: 12px; min-height: 48px; padding: 0 20px; color: rgb(var(--slate-12)); font-size: 14px; line-height: 20px; }
#sb-land .dm.q { padding: 12px 0 0; border: 0; border-top: 1px solid var(--ln); border-radius: 0; background: none; } #sb-land .dm.q b { font-size: 13px; line-height: 20px; font-weight: 500; } #sb-land .dm.q p { font-size: 13px; line-height: 20px; }
#sb-demo-wait { position: fixed; inset: 0; z-index: 2147481000; display: grid; place-content: center; justify-items: center; gap: 10px; padding: 24px; background: rgb(var(--surface-1)); color: rgb(var(--slate-12)); text-align: center; font-size: 15px; line-height: 24px; } #sb-demo-wait b { font-size: 20px; line-height: 32px; font-weight: 500; }
#sb-demo-say { position: fixed; z-index: 2147480000; bottom: 28px; left: 50%; translate: -50% 0; max-width: min(440px, calc(100vw - 32px)); padding: 12px 18px; border-radius: 14px; background: #1c2024; color: #fff; font-size: 14px; line-height: 22px; text-align: center; box-shadow: 0 10px 30px rgb(0 0 0 / .3); }
@media (max-width: 767px) { #sb-demo-bar p span { display: none; } #sb-land .dm { padding: 16px; gap: 14px; } }`; document.head.append(st);

  var now = null, asked = 0, busy = 0;
  function en() { return window.SB_LTR && window.SB_LTR(); } function L(a, e) { return en() ? e : a; }
  function el(t, c, x) { var d = document.createElement(t); if (c) d.className = c; if (x != null) d.textContent = x; return d; }
  function acct() { return (location.pathname.match(/\/app\/accounts\/(\d+)/) || [])[1]; } function url(a) { return '/api/v1/accounts/' + a + '/midyaf_demo'; }
  function key(a) { return 'sb_demo_' + a; }
  function wide(o) { var b = el('button', 'sb-dsw'); b.type = 'button'; b.append(el('i')); b.setAttribute('role', 'switch'); b.setAttribute('aria-checked', String(!!o)); b.setAttribute('aria-label', L('البيانات التجريبية', 'Demo data')); b.onclick = function () { b.setAttribute('aria-checked', String(!o)); (o ? off : on)(b); }; return b; }

  function tell(x) { var o = document.getElementById('sb-demo-say') || el('div'); o.id = 'sb-demo-say'; o.setAttribute('role', 'status'); o.setAttribute('data-sb-own', ''); o.dir = en() ? 'ltr' : 'rtl'; o.textContent = x; document.body.append(o); clearTimeout(tell.t); tell.t = setTimeout(function () { o.remove(); }, 5000); }
  function wait(x, y) { var o = el('div'); o.id = 'sb-demo-wait'; o.setAttribute('role', 'status'); o.setAttribute('data-sb-own', ''); o.dir = en() ? 'ltr' : 'rtl'; if (window.SB_WAIT) o.innerHTML = window.SB_WAIT(''); o.append(el('b', '', x), el('span', '', y)); document.body.append(o); return o; }
  function go(id) { location.assign('/app/accounts/' + id + '/dashboard'); }
  function lost(b, o, was) { busy = 0; o.remove(); b.setAttribute('aria-checked', String(was)); tell(L('لم يكتمل الطلب. حاول مرة أخرى.', 'That did not work. Please try again.')); }
  function on(b) {
    if (busy) return; busy = 1; var a = acct(), till = Date.now() + 9e4, o = wait(L('نجهّز لك فندقاً تجريبياً', 'Preparing a demo hotel for you'), L('محادثات وتذاكر وتقارير واجتماعات مخترعة. نظامك الحقيقي لا يتغير.', 'Invented chats, tickets, reports and meetings. Your real system stays as it is.'));
    (function ask() { window.axios.post(url(a)).then(function (r) { if (r.data.go) return go(r.data.go); if (Date.now() > till) return lost(b, o, false); setTimeout(ask, 1200); }, function () { lost(b, o, false); }); })();
  }
  function off(b) { if (busy) return; busy = 1; var o = wait(L('نعيدك إلى نظامك', 'Taking you back to your own system'), ''); window.axios.delete(url(acct())).then(function (r) { go(r.data.go || ''); }, function () { lost(b, o, true); }); }

  function bar() {
    var b = document.getElementById('sb-demo-bar'), show = !!(now && now.on && now.at === acct()), l = String(en()); document.documentElement.classList.toggle('sb-demo', show); if (!show) { if (b) b.remove(); return; } if (b && b.dataset.l === l) return;
    var n = el('div'), p = el('p'); n.id = 'sb-demo-bar'; n.dataset.l = l; n.setAttribute('data-sb-own', ''); n.dir = en() ? 'ltr' : 'rtl'; p.append(el('b', '', L('بيانات تجريبية', 'Demo data')), el('span', '', L('. كل ما تراه هنا مخترع، ولا يصل شيء منه إلى أي ضيف.', '. Everything you see here is invented, and nothing reaches a guest.'))); n.append(p, wide(true)); if (b) b.replaceWith(n); else document.body.prepend(n);
  }
  function card() {
    var w = document.querySelector('#sb-land .w'), c = w && w.querySelector('.dm'), l = String(en()); if (!w) return; if (!now || now.on || !now.can || now.at !== acct()) { if (c) c.remove(); return; } if (c && c.dataset.l === l + now.few) return; if (c) c.remove();
    c = el('div', now.few ? 'dm' : 'dm q'); c.dataset.l = l + now.few; var t = el('div'); t.append(el('b', '', now.few ? L('شاهد النظام وهو ممتلئ', 'See the system full of life') : L('بيانات تجريبية', 'Demo data')), el('p', '', now.few ? L('شغّل البيانات التجريبية لترى المحادثات والتذاكر والتقارير والبريد والاجتماعات كما تبدو في فندق يعمل. بياناتك الحقيقية لا تتغير.', 'Switch on demo data to see chats, tickets, reports, mail and meetings the way they look in a busy hotel. Your real data stays as it is.') : L('فندق مخترع للتجربة والتدريب. بياناتك الحقيقية لا تتغير.', 'An invented hotel for trying things out and training. Your real data stays as it is.')));
    c.append(t, wide(false)); if (now.few) w.querySelector('.nu').after(c); else w.append(c);
  }
  // phones have no start page: the switch stands in the side menu, over the person's name
  function row() {
    var m = innerWidth < 768 && document.querySelector('#app aside'), r = document.getElementById('sb-demo-row'), l = String(en()); if (!m || !now || now.on || !now.can || now.at !== acct() || !m.lastElementChild) { if (r) r.remove(); return; }
    if (r && r.dataset.l === l && m.contains(r)) return; if (r) r.remove(); r = el('div'); r.id = 'sb-demo-row'; r.dataset.l = l; r.setAttribute('data-sb-own', ''); r.append(el('span', '', L('بيانات تجريبية', 'Demo data')), wide(false)); var foot = [].filter.call(m.children, function (e) { return e.offsetHeight > 20 && getComputedStyle(e).position !== 'absolute'; }).pop(); if (foot) m.insertBefore(r, foot);
  }
  function draw() { bar(); card(); row(); }
  function ask() {
    var a = acct(); if (!a || !window.axios) return; if (!now || now.at !== a) { try { now = JSON.parse(localStorage.getItem(key(a))); } catch (e) { now = null; } if (now) now.at = a; draw(); }
    if (asked === a) return; asked = a; window.axios.get(url(a)).then(function (r) { now = r.data; now.at = a; try { localStorage.setItem(key(a), JSON.stringify(r.data)); } catch (e) {} draw(); }, function () { now = null; draw(); });
  }
  var hook = setInterval(function () {   // what the demo hotel does not allow is said in words
    if (!window.axios || !window.axios.interceptors) return; clearInterval(hook);
    window.axios.interceptors.response.use(null, function (e) { var d = e && e.response && e.response.status === 403 && e.response.data; if (d && d.error === 'demo') tell(L('هذه بيانات تجريبية: يمكنك تصفح الإعدادات هنا، وتغييرها في نظامك أنت.', 'This is demo data: settings can be looked at here and changed in your own system.')); return Promise.reject(e); });
  }, 300);
  setInterval(ask, 1000); ask(); new MutationObserver(function () { if (document.querySelector('#sb-land .w') && !document.querySelector('#sb-land .dm')) card(); if (innerWidth < 768 && !document.getElementById('sb-demo-row')) row(); }).observe(document.documentElement, { childList: true, subtree: true });
})();
