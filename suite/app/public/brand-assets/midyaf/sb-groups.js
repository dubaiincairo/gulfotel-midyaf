/* Groups of colleagues (owner, 25 Dec 2026: "high management group, as a WhatsApp group, and tailored groups, for example for each branch").
   Server: midyaf_colleagues.rb. This file: the list for the side menu, the window that makes or changes a group, the button «الأعضاء» over the chat.
   Names, sides and "unread" inside the chat: vueapp.html.erb, "message to a colleague".
   window.SB_GROUPS = { list, can, inbox, fresh(group), edit(group), load() } */
(function () {
  function L(a, e) { return window.SB_LTR && window.SB_LTR() ? e : a; }
  function M() { return window.SB_MENU; } function get(n) { try { return M().getter(n); } catch (e) { return null; } }
  function esc(t) { return String(t == null ? '' : t).replace(/[&<>"]/g, function (c) { return '&#' + c.charCodeAt(0) + ';'; }); }
  function api(id) { return '/api/v1/accounts/' + M().acct() + '/midyaf_groups' + (id ? '/' + id : ''); }
  function me() { return get('getCurrentUserID'); } function key() { return 'sb_groups_' + M().acct() + '_' + me(); }
  function name(a) { return a.sb_names ? L(a.sb_names.ar, a.sb_names.en) || a.name : a.name; }
  function staff() { var no = window.SB_DM_HIDE || []; return (get('agents/getAgents') || []).filter(function (a) { return no.indexOf(a.id) < 0; }); }
  function people(ids) { return staff().filter(function (a) { return ids.indexOf(a.id) >= 0; }); }
  var G = window.SB_GROUPS = { list: [], can: false, inbox: null, fresh: fresh, edit: edit, load: load }, at = 0;
  function take(d) { G.list = (d.groups || []).slice().sort(function (a, b) { return (a.team ? 1 : 0) - (b.team ? 1 : 0) || a.id - b.id; }); G.can = !!d.can; G.inbox = d.inbox; if (window.SB_ROWS) window.SB_ROWS(); }
  function load() { at = Date.now(); return window.axios.get(api()).then(function (r) { try { localStorage.setItem(key(), JSON.stringify(r.data)); } catch (e) {} take(r.data); }, function () {}); }
  function fresh(g) {
    var c = (get('getAllConversations') || []).filter(function (x) { return x.id === g.id; })[0]; if (c) return c.unread_count > 0 ? 1 : 0;
    var s = 0; try { s = +localStorage.getItem('sb_dm_' + g.id) || 0; } catch (e) {} return g.last > s && g.by !== me() ? 1 : 0;
  }
  // the list is known before the menu is drawn: what this device saw last, then the truth from the server
  (function begin() { if (!M() || !window.axios || !M().acct() || !me()) return setTimeout(begin, 150); try { var d = JSON.parse(localStorage.getItem(key()) || 'null'); if (d) take(d); } catch (e) {} load(); })();
  setInterval(function () { if (!document.hidden && Date.now() - at > 60000 && M() && me()) load(); }, 15000); document.addEventListener('visibilitychange', function () { if (!document.hidden && Date.now() - at > 20000 && M() && me()) load(); });

  var css = document.createElement('style'); css.textContent = [
    '#sb-mail-new .sb-gk { display: flex; gap: 6px; padding: 12px 16px 4px; flex: none; } #sb-mail-new .sb-gk button { flex: 1; min-height: 40px; padding: 0 10px; border-radius: var(--sb-r2); background: rgba(var(--alpha-2)); color: rgb(var(--slate-11)); font-size: 14px; } #sb-mail-new .sb-gk button[aria-checked="true"] { background: rgb(39 129 246 / .14); color: #1a6fe0; font-weight: 600; } html.dark #sb-mail-new .sb-gk button[aria-checked="true"], body.dark #sb-mail-new .sb-gk button[aria-checked="true"] { color: #8cbcff; }',
    '#sb-mail-new select { flex: 1; min-width: 0; height: 44px; margin: 0; border: 0; background-color: transparent; color: inherit; font: inherit; font-size: 15px; box-shadow: none; }',
    '#sb-mail-new .r[hidden] { display: none; } #sb-mail-new .hint { margin: 0; padding: 8px 16px; font-size: 13px; line-height: 20px; color: rgb(var(--slate-11)); flex: none; } #sb-mail-new .who h3 { margin: 10px 8px 4px; font-size: 13px; line-height: 20px; font-weight: 600; color: rgb(var(--slate-11)); }',
    '#sb-mail-new .who button > span { flex: 1; min-width: 0; overflow: hidden; overflow: clip visible; text-overflow: ellipsis; white-space: nowrap; } #sb-mail-new .who button:hover { background: rgba(var(--alpha-1)); } #sb-mail-new .who button u { flex: none; width: 22px; height: 22px; border: 1.5px solid rgb(var(--slate-8)); border-radius: 7px; display: grid; place-items: center; text-decoration: none; color: transparent; } #sb-mail-new .who button[aria-checked="true"] u { background: #2781f6; border-color: #2781f6; color: #fff; } #sb-mail-new .who button[disabled] { cursor: default; opacity: 1; } #sb-mail-new .who button[disabled] u { opacity: .55; } #sb-mail-new .who small { flex: none; font-size: 12px; color: rgb(var(--slate-11)); }',
    '#sb-mail-new footer .bad { color: rgb(var(--ruby-11, 206 44 49)); } .sb-gm { display: inline-flex; align-items: center; gap: 6px; flex: none; height: 32px; margin: 0; padding: 0 10px; border: 0; border-radius: var(--sb-r1); background: rgba(var(--alpha-2)); color: rgb(var(--slate-12)); font: inherit; font-size: 13px; cursor: pointer; } .sb-gm:hover { background: rgba(var(--alpha-3, var(--alpha-2))); } .sb-gm span { font-variant-numeric: tabular-nums; }',
    '@media (max-width: 767px) { .sb-gm { width: 40px; height: 40px; padding: 0; justify-content: center; border-radius: 99px; } .sb-gm b, .sb-gm span { display: none; } }'].join('\n'); document.head.appendChild(css);

  function face(a) {
    var i = document.createElement('i'), f = window.SB_STAFF_FACE && window.SB_STAFF_FACE(a.name, a.thumbnail);
    if (a.thumbnail) i.style.backgroundImage = 'url("' + encodeURI(a.thumbnail) + '")'; else if (!(window.SB_PAINT && window.SB_FACE && window.SB_FACE.sex(a.name) && window.SB_PAINT(i, a.name))) i.textContent = f ? '' : name(a).charAt(0); return i;
  }
  // making a group, changing it, or only looking who is in it
  function edit(g) {
    if (document.getElementById('sb-mail-new')) return; var may = !g || g.edit, own = g ? g.owner : me(), st = { team: g ? g.team : null, by: g ? (g.team ? 'team' : 'people') : 'people', pick: {}, busy: false, named: !!g };
    (g ? (g.team ? g.extra || [] : g.members) : []).forEach(function (i) { if (i !== own) st.pick[i] = 1; });
    try { var s = M().vueApp().config.globalProperties.$store; s.dispatch('agents/get'); if (!(get('teams/getTeams') || []).length) s.dispatch('teams/get'); } catch (e) {}
    var box = document.createElement('div'), was = document.activeElement; box.id = 'sb-mail-new'; box.dir = L('rtl', 'ltr'); box.setAttribute('role', 'dialog'); box.setAttribute('aria-modal', 'true'); box.setAttribute('data-sb-own', '');
    var title = !g ? L('مجموعة جديدة', 'New group') : may ? L('تعديل المجموعة', 'Change the group') : g.name; box.setAttribute('aria-label', title);
    box.innerHTML = '<header><button type="button" class="x" aria-label="' + L('إغلاق', 'Close') + '"><span class="i-lucide-x" style="width:20px;height:20px"></span></button><h2></h2>' + (may ? '<button type="button" class="go">' + (g ? L('حفظ', 'Save') : L('إنشاء', 'Create')) + '</button>' : '') + '</header>' +
      (may ? '<div class="r"><label for="sb-g-n">' + L('الاسم', 'Name') + '</label><input id="sb-g-n" maxlength="60" dir="auto" autocomplete="off" placeholder="' + L('مثال: الإدارة العليا', 'Example: Management') + '"></div>' : '') +
      (may && !g ? '<div class="sb-gk" role="radiogroup" aria-label="' + L('من في المجموعة', 'Who is in the group') + '"><button type="button" role="radio" data-by="people">' + L('أشخاص أختارهم', 'People I choose') + '</button><button type="button" role="radio" data-by="team">' + L('فريق فرع أو قسم', 'A branch or a team') + '</button></div>' : '') +
      '<div class="r tm" hidden><label for="sb-g-t">' + L('الفريق', 'Team') + '</label><select id="sb-g-t"></select></div><p class="hint"></p><div class="err" role="alert" hidden></div><ul class="who"></ul>' + (g && may ? '<footer><button type="button" class="bad">' + L('إغلاق المجموعة', 'Close the group') + '</button></footer>' : '');
    box.querySelector('h2').textContent = title; var n = box.querySelector('#sb-g-n'), sel = box.querySelector('select'), ul = box.querySelector('.who'), go = box.querySelector('.go'), er = box.querySelector('.err'); if (n) n.value = g ? g.name : '';
    function shut() { document.removeEventListener('keydown', key2); clearInterval(tick); box.remove(); if (was && was.isConnected && was.focus) was.focus(); } function key2(e) { if (e.key === 'Escape') { e.stopPropagation(); shut(); } } document.addEventListener('keydown', key2); box.querySelector('.x').onclick = shut;
    function teams() { return (get('teams/getTeams') || []).slice(); } function tname(t) { return (window.SB_AR || {})[t.name] && L(1, 0) ? window.SB_AR[t.name] : t.name; }
    function inTeam() { return st.members || []; }
    function bad(t) { er.hidden = !t; er.textContent = t || ''; }
    function crew(id) { st.members = null; draw(); if (!id) return; window.axios.get('/api/v1/accounts/' + M().acct() + '/teams/' + id + '/team_members').then(function (r) { if (st.team !== id) return; st.members = r.data.map(function (a) { return a.id; }); draw(); }, function () { bad(L('تعذّر جلب أعضاء الفريق. حاول مرة أخرى.', 'Could not load the team. Please try again.')); }); }
    function draw() {
      box.querySelectorAll('[data-by]').forEach(function (b) { b.setAttribute('aria-checked', String(b.dataset.by === st.by)); }); var tm = box.querySelector('.tm'); tm.hidden = !(may && !g && st.by === 'team');
      if (!tm.hidden) { var ts = teams(), sg = ts.length + L('a', 'e'); if (sel.dataset.s !== sg) { sel.dataset.s = sg; sel.innerHTML = '<option value="">' + L('اختر الفريق', 'Choose the team') + '</option>' + ts.map(function (t) { return '<option value="' + t.id + '">' + esc(tname(t)) + '</option>'; }).join(''); sel.value = st.team || ''; } }
      var team = st.by === 'team', lock = team ? (g ? g.members.filter(function (i) { return !st.pick[i] && i !== own; }) : inTeam()) : [];
      box.querySelector('.hint').textContent = !may ? L('الرسائل هنا لا يراها إلا أعضاء المجموعة.', 'Only the members of the group see the messages here.') : team ? L('من ينضم إلى الفريق يدخل المجموعة تلقائياً، ومن يغادره يخرج منها. ويمكنك إضافة أشخاص من خارجه.', 'Whoever joins the team is in the group by itself, and whoever leaves it is out. You can add people from outside the team.') : L('لا يرى الرسائل إلا أعضاء المجموعة، حتى المدير من خارجها لا يراها. والعضو الجديد يرى الرسائل السابقة.', 'Only the members see the messages, not even an administrator outside the group. A new member sees the earlier messages.');
      var all = staff().sort(function (a, b) { return name(a).localeCompare(name(b), L('ar', 'en')); }), inn = [], out = []; all.forEach(function (a) { (a.id === own || lock.indexOf(a.id) >= 0 || (g && st.first[a.id]) ? inn : out).push(a); }); if (!may) { inn = people(g.members); out = []; }
      if (team && !st.team) { inn = []; out = []; }
      var sig = JSON.stringify([st.by, st.team, st.pick, inn.length, out.length, may]); if (ul.dataset.s === sig) return; ul.dataset.s = sig; var top = ul.scrollTop; ul.textContent = '';
      function part(t, l) { if (!l.length) return; var h = document.createElement('h3'); h.textContent = t; ul.appendChild(h); l.forEach(row); }
      function row(a) {
        var li = document.createElement('li'), b = document.createElement('button'), s = document.createElement('span'), fix = !may || a.id === own || lock.indexOf(a.id) >= 0, on = fix || !!st.pick[a.id]; b.type = 'button'; s.textContent = name(a); b.append(face(a), s);
        var no = a.id === own ? L('صاحب المجموعة', 'Owner') : may && lock.indexOf(a.id) >= 0 ? L('من الفريق', 'In the team') : ''; if (no) { var m = document.createElement('small'); m.textContent = no; b.append(m); }
        if (may) { b.setAttribute('role', 'checkbox'); b.setAttribute('aria-checked', String(on)); b.insertAdjacentHTML('beforeend', '<u><svg viewBox="0 0 24 24" width="14" height="14" fill="none" stroke="currentColor" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="m5 12 5 5L20 7"/></svg></u>'); }
        b.disabled = fix; b.dataset.id = a.id; b.onclick = function () { if (st.pick[a.id]) delete st.pick[a.id]; else st.pick[a.id] = 1; draw(); var x = ul.querySelector('[data-id="' + a.id + '"]'); if (x) x.focus(); }; li.appendChild(b); ul.appendChild(li);
      }
      part(L('الأعضاء', 'Members') + ' (' + (may ? inn.filter(function (a) { return a.id === own || lock.indexOf(a.id) >= 0 || st.pick[a.id]; }).length + out.filter(function (a) { return st.pick[a.id]; }).length : inn.length) + ')', inn); if (out.length) part(team ? L('أشخاص من خارج الفريق', 'People from outside the team') : L('اختر الأعضاء', 'Choose the members'), out); ul.scrollTop = top;
    }
    st.first = {}; if (g) Object.keys(st.pick).forEach(function (i) { st.first[i] = 1; });
    box.querySelectorAll('[data-by]').forEach(function (b) { b.onclick = function () { st.by = b.dataset.by; if (st.by === 'people') { st.team = null; } st.pick = {}; bad(); draw(); if (!tm0().hidden) sel.focus(); }; }); function tm0() { return box.querySelector('.tm'); }
    sel.onchange = function () { st.team = +sel.value || null; var t = teams().filter(function (x) { return x.id === st.team; })[0]; if (t && !st.named) n.value = L('فريق ', '') + tname(t) + L('', ' team'); bad(); crew(st.team); }; if (n) n.oninput = function () { st.named = !!n.value.trim(); bad(); };
    if (go) go.onclick = function () {
      if (st.busy) return; var nm = n.value.trim(), us = Object.keys(st.pick).map(Number); if (!nm) { bad(L('اكتب اسم المجموعة.', 'Write the name of the group.')); return n.focus(); } if (st.by === 'team' && !st.team) return bad(L('اختر الفريق.', 'Choose the team.')); if (st.by === 'people' && !us.length) return bad(L('اختر عضواً واحداً على الأقل.', 'Choose at least one member.'));
      st.busy = true; go.disabled = true; bad(); var body = { name: nm, users: us }; if (!g && st.by === 'team') body.team = st.team;
      (g ? window.axios.patch(api(g.id), body) : window.axios.post(api(), body)).then(function (r) { shut(); load().then(function () { if (!g) M().vueApp().config.globalProperties.$router.push('/app/accounts/' + M().acct() + '/inbox/' + G.inbox + '/conversations/' + r.data.id); }); }, function () { st.busy = false; go.disabled = false; bad(L('لم تُحفظ المجموعة. حاول مرة أخرى.', 'The group was not saved. Please try again.')); });
    };
    var end = box.querySelector('footer .bad'); if (end) end.onclick = function () { if (st.busy || !window.confirm(L('إغلاق المجموعة؟ لن يراها الأعضاء بعد ذلك.', 'Close the group? The members will no longer see it.'))) return; st.busy = true; window.axios.delete(api(g.id)).then(function () { shut(); load(); M().vueApp().config.globalProperties.$router.push('/app/accounts/' + M().acct() + '/dashboard'); }, function () { st.busy = false; bad(L('لم تُغلق المجموعة. حاول مرة أخرى.', 'The group was not closed. Please try again.')); }); };
    var tick = setInterval(draw, 700); document.body.appendChild(box); draw(); (n || box.querySelector('.x')).focus();
  }

  // «الأعضاء» over an open group
  window.SB_DRAW(function () {
    var c = document.documentElement.classList.contains('sb-grp-chat') && get('getSelectedChat'), w = c && document.querySelector('.conversation-details-wrap .header-actions-wrap'), b = document.querySelector('.sb-gm'), a = c && c.additional_attributes && c.additional_attributes.sb_group;
    if (!w || !a) { if (b) b.remove(); return; } if (!b || !w.contains(b)) { if (b) b.remove(); b = document.createElement('button'); b.type = 'button'; b.className = 'sb-gm'; b.setAttribute('data-sb-own', ''); b.innerHTML = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/><circle cx="9" cy="7" r="4"/></svg><b style="font-weight:400"></b><span></span>'; b.onclick = function () { var id = (get('getSelectedChat') || {}).id, g = G.list.filter(function (x) { return x.id === id; })[0]; if (g) edit(g); else load().then(function () { g = G.list.filter(function (x) { return x.id === id; })[0]; if (g) edit(g); }); }; w.prepend(b); }
    var t = L('الأعضاء', 'Members'), k = String(people(a.members || []).length || (a.members || []).length); if (b.children[1].textContent !== t) { b.children[1].textContent = t; } if (b.children[2].textContent !== k) b.children[2].textContent = k; if (b.getAttribute('aria-label') !== t + ' ' + k) b.setAttribute('aria-label', t + ' ' + k);
  });
})();
