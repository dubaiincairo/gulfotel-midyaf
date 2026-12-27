/* Midyaf (owner, 23 Dec 2026: "see the emails in their best formatting, like Zoho, Gmail and Outlook"): every received email is shown
   in its own closed frame with the sender's own design (style sheets, tables, colours, direction). Chatwoot's viewer drops the style
   sheets and turns every email to the page's direction. DOMPurify (open source, loaded before this file) cleans the message, and the frame
   itself allows no scripts, so nothing in an email can run or reach the chat system. Emails never leave our server for this.
   Used by the email block in vueapp.html.erb: SB_MAIL(bubble, message). */
(function () {
  var QUOTE = '.gmail_quote_container, .gmail_quote, .zmail_extra, .yahoo_quoted, .protonmail_quote, .moz-cite-prefix, #divRplyFwdMsg, #appendonsend, #x_divRplyFwdMsg, #ms-outlook-mobile-reference-message, [id^="isReplyContent"], blockquote[type="cite"]';
  var CSS = 'html{height:auto!important;background:#fff;color-scheme:light;overflow-x:auto!important;overflow-y:hidden!important}body{height:auto!important;min-height:0!important;margin:0!important;padding:2px 0!important;overflow-wrap:break-word;-webkit-text-size-adjust:100%}' +
    'html{font:14px/1.5 Arial,Helvetica,"Segoe UI",Tahoma,sans-serif;color:#202124}img{max-width:100%}a{color:#0b57d0}pre{white-space:pre-wrap}table{font-size:inherit}' +
    '.sb-plain{white-space:pre-wrap}.sb-q{display:inline-grid;place-items:center;height:18px;min-width:34px;margin:10px 0 4px;padding:0 8px;border:0;border-radius:9px;background:#e8eaed;color:#444746;font:11px/1 Arial;letter-spacing:1px;cursor:pointer}.sb-q:hover{background:#d5d9de}.sb-hide{display:none!important}';
  var CSP = "default-src 'none'; img-src https: http: data: blob: 'self'; style-src 'unsafe-inline' https:; font-src https: data:; media-src https:";
  function esc(t) { return t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;'); }
  function plain(t) {
    var out = [], old = []; t.replace(/\r/g, '').replace(/\n{3,}/g, '\n\n').split('\n').forEach(function (l) { (/^\s*>/.test(l) || old.length ? old : out).push(l); });
    function links(x) { return esc(x).replace(/\bhttps?:\/\/[^\s<>()]+[^\s<>().,;:!?'"]/g, '<a href="$&">$&</a>').replace(/\b[\w.+-]+@[\w-]+\.[\w.-]*\w/g, function (m, i, s) { return /href="[^"]*$/.test(s.slice(0, i)) || /<a [^>]*>[^<]*$/.test(s.slice(0, i)) ? m : '<a href="mailto:' + m + '">' + m + '</a>'; }); }
    // a paragraph is one line, or several that a mail program cut at about 70 letters
    function paras(l) { var p = []; l.forEach(function (x, i) { var b = i ? l[i - 1] : ''; if (b.length > 59 && x.trim() && !/^\s*([-*•>]|\d+[.)])/.test(x) && (words(x) < 4 || rtl(x) === rtl(b))) p[p.length - 1] += '\n' + x; else p.push(x); }); return p.map(function (x) { return '<div>' + (x.trim() ? links(x) : '<br>') + '</div>'; }).join(''); }
    return '<div class="sb-plain">' + paras(out.join('\n').trim().split('\n')) + '</div>' + (old.length ? '<blockquote type="cite" class="sb-plain">' + paras(old) + '</blockquote>' : '');
  }
  function rtl(text) { var a = (text.match(/[\u0590-\u08ff\ufb1d-\ufefc]/g) || []).length, l = (text.match(/[A-Za-z\u00c0-\u024f]/g) || []).length; return a > l * .6; }
  // Direction (owner, 25 Dec 2026: "decide by each paragraph's main language"). The mail has a main side, by its first lines: for the title, the sender and the frame. Inside,
  // each paragraph stands on the side of the language most of its letters are in. What would only jump about stays with the text above: lines of up to three words (names, dates,
  // prices), a signature, a list, the "From, Sent, To" lines of an earlier mail. Tables keep the order of columns their sender saw.
  var BLOCK = 'address,article,blockquote,center,dd,div,dl,dt,h1,h2,h3,h4,h5,h6,li,ol,p,pre,section,header,footer,main,table,tbody,td,tfoot,th,thead,tr,ul,body', LET = 'A-Za-z\\u00c0-\\u024f\\u0590-\\u08ff\\ufb1d-\\ufefc';
  var ONE = new RegExp('[' + LET + ']', 'g'), WORD = new RegExp('\\S*[' + LET + ']\\S*', 'g'), BYE = /^[\s*_-]*(thanks|thank you|many thanks|best|kind|warm|regards|sincerely|yours|cheers|respectfully|شكر|مع |تحيات|أطيب|وتفضل|تفضل|دمتم|--|with (best|kind|warm|many))/i;
  var LABEL = /^\s*(from|sent|date|to|cc|bcc|subject|importance|attachments)\s*:/i, LABEL_AR = /^\s*(من|أ?ُ?رسلت?|تم الإرسال|الإرسال|التاريخ|إلى|الى|نسخة( إلى)?|الموضوع|العنوان)\s*:/;
  function bare(t) { return t.replace(/\S+(@|:\/\/)\S+/g, ' '); } function letters(t) { return (bare(t).match(ONE) || []).length; } function words(t) { return (bare(t).match(WORD) || []).length; }
  function flip(e) { return e.style && /^(rtl|ltr)$/.test(e.style.direction) ? e.style.direction : /^(rtl|ltr)$/i.test(e.getAttribute('dir') || '') ? e.getAttribute('dir').toLowerCase() : ''; }
  function side(e, root, base) { for (; e && e.nodeType === 1; e = e.parentNode) { var d = flip(e); if (d) return d; if (e === root) break; } return base; }
  function block(n) { return n.nodeType === 1 && (n.matches(BLOCK) || n.matches('.sb-q,hr') || !!n.querySelector(BLOCK)); }
  function units(root) {   // the paragraphs: a run of text between two line breaks or blocks
    var out = [], cur = null;
    (function go(b) {
      (function inside(n) {
        for (var c = n.firstChild; c; c = c.nextSibling) {
          if (c.nodeType === 3) { if (!cur) out.push(cur = { b: b, t: '' }); cur.t += c.data; } else if (c.nodeType !== 1 || /^(STYLE|SCRIPT|TITLE)$/i.test(c.nodeName)) continue;
          else if (c.nodeName === 'BR') cur = null; else if (block(c)) { cur = null; if (!c.matches('.sb-q,hr')) go(c); cur = null; } else inside(c);
        }
      })(b);
    })(root); return out.filter(function (u) { return u.t.replace(/[\s\u00a0\u200b-\u200f\ufeff]/g, ''); });
  }
  function way(p) { p = p.filter(function (x) { return letters(x.t) > 1; }); var a = 0; p.slice(0, 3).forEach(function (x) { a += rtl(x.t) ? 1 : -1; }); return (a || (rtl(p.map(function (x) { return x.t; }).join(' ')) ? 1 : -1)) > 0 ? 'rtl' : 'ltr'; }
  function outer(e, sel, root) { var o = null; while ((e = e && e.closest(sel)) && root.contains(e) && e !== root) { o = e; e = e.parentElement; } return o; }
  function decide(root, U, base) {
    var last = {}, bye = {}, said = {}, loose = root.hasAttribute('data-sb-loose'), tabs = new Map(), rows = new Map();
    U.forEach(function (u, i) {
      var t = u.t.trim(), n = letters(t), a = (t.match(/[\u0590-\u08ff\ufb1d-\ufefc]/g) || []).length, k = 0, e = u.b; for (; e && e !== root; e = e.parentElement) if (e.matches('blockquote,.gmail_quote,.sb-old')) k++;
      u.k = k; u.w = words(t); u.own = n ? rtl(t) ? 'rtl' : 'ltr' : /[A-Za-z]/.test(t) || /^[\s+()\d.\/–-]{7,}$/.test(t) ? 'ltr' : ''; if (n && a / n > .3 && a / n < .7 && flip(u.b)) u.own = flip(u.b);   // really half and half: as the sender set it
      u.label = LABEL.test(t) ? 'ltr' : LABEL_AR.test(t) ? 'rtl' : ''; u.list = outer(u.b, 'ul,ol', root); u.sign = !!u.b.closest('.gmail_signature,[id*="ignature"],[data-sb-sign]'); u.hand = u.b !== root && u.b.closest('[data-sb-hand]');
      var c = u.b.closest('td,th'), row = c && root.contains(c) && c.parentElement; if (row && !rows.has(row)) rows.set(row, [].filter.call(row.children, function (x) { return /[^\s\u00a0]/.test(x.textContent); }).length > 1); u.cell = row && rows.get(row) ? c : null;
    });
    U.forEach(function (u, i) {
      var k = u.k, up = last[k], next = U[i + 1], back = U[i - 1], t = u.t.trim(), d;
      if (u.hand) d = flip(u.hand) || base; else if (loose && u.b === root) d = base;
      else if (u.cell) { var tb = u.cell.closest('table'), s; if (!tabs.has(tb)) { s = tb.textContent; tabs.set(tb, letters(s) ? rtl(s) ? 'rtl' : 'ltr' : ''); } u.d = u.w > 8 ? u.own : tabs.get(tb) || up || base; return; }
      else if (u.list) { s = u.list.textContent; d = u.list._d = u.list._d || (words(s) > 3 ? rtl(s) ? 'rtl' : 'ltr' : up || base); }
      else if (u.label && ((next && next.k === k && next.label) || (back && back.k === k && back.label))) d = u.label;
      else {
        if (u.sign || (said[k] && BYE.test(t) && (u.w < 5 || /[,،]$/.test(t)))) bye[k] = true; if (u.w > 8) bye[k] = false;
        if (u.w < 4 || (bye[k] && u.w < 9 && !/[.؟?!]$/.test(t))) d = up && u.own && u.w && next && next.k === k && next.w > 3 && !next.cell && next.own === u.own && (/[,،:!]$/.test(t) || /^H\d$/.test(u.b.nodeName)) ? u.own : up || base;   // "Dear guest," belongs to the text under it
        else d = u.own || up || base;
      }
      if (u.w > 3) said[k] = true; last[k] = u.d = d;
    });
    U.forEach(function (u) { if (u.list) delete u.list._d; });
  }
  function put(e, d, turn, how) { e.setAttribute('dir', d); if (e.style.direction) e.style.direction = d; if (turn) e.style.setProperty('text-align', d === 'rtl' ? 'right' : 'left', how === 'send' ? '' : 'important'); }
  function middle(e, root) { for (; e && e !== root.parentNode && e.nodeType === 1; e = e.parentNode) { var a = (e.style && e.style.textAlign) || e.getAttribute('align') || (e.nodeName === 'CENTER' ? 'center' : ''); if (a && e.nodeName !== 'TABLE') return /center|middle/i.test(a); } return false; }
  function order(nodes, d) { var i = nodes[0].ownerDocument.createElement('bdi'); i.setAttribute('dir', d); nodes[0].parentNode.insertBefore(i, nodes[0]); nodes.forEach(function (n) { i.appendChild(n); }); }
  // base: the main side; sent: the side the sender's program had; way 'live' while a letter is being written (only marks whole paragraphs), 'send' for a letter that leaves
  function sides(root, base, sent, how) {
    var U = units(root), B = [], M = new Map(), live = how === 'live'; decide(root, U, base);
    U.forEach(function (u) { u.s = side(u.b, root, sent); var g = M.get(u.b); if (g) g.u.push(u); else { M.set(u.b, g = { b: u.b, u: [u] }); B.push(g); } });
    if (!live) { var T = [].slice.call(root.querySelectorAll('table')), D = T.map(function (x) { return side(x, root, sent); }); T.forEach(function (x, i) { if (D[i] !== base || flip(x)) x.setAttribute('dir', D[i]); }); }
    U.forEach(function (u) { if (u.list && side(u.list, root, base) !== u.d) put(u.list, u.d, !live && (how === 'send' || (side(u.list, root, sent) !== u.d && !middle(u.list, root))), how); });
    B.forEach(function (g) {
      var b = g.b, d = g.u[0].d, one = b !== root && !b.querySelector(BLOCK) && g.u.every(function (u) { return u.d === d; }), now = side(b, root, base);
      function turn(u) { return how === 'send' ? u.d !== base : u.d !== u.s && !middle(b, root); }
      if (live) { if (one && !g.u[0].hand && now !== d) b.setAttribute('dir', d); return; }
      if (one && (now !== d || turn(g.u[0]))) { put(b, d, turn(g.u[0]), how); now = d; }
      if (g.u.every(function (u) { return u.d === now && (!u.own || u.own === u.d); })) return;
      if (g.u.length === 1 && one) return order([].slice.call(b.childNodes), g.u[0].own);
      // several lines in one block: a break inside bold text or a link comes up first, then each line gets a box of its own
      [].slice.call(b.querySelectorAll('br')).forEach(function (x) { var q = x.parentNode; while (q !== b && !block(q)) q = q.parentNode; if (q !== b) return; while (x.parentNode !== b) { var h = x.parentNode, c = h.cloneNode(false); while (x.nextSibling) c.appendChild(x.nextSibling); h.parentNode.insertBefore(x, h.nextSibling); if (c.childNodes.length) x.parentNode.insertBefore(c, x.nextSibling); } });
      var runs = [], run = null; [].slice.call(b.childNodes).forEach(function (c) { if (c.nodeName === 'BR' || block(c)) { if (run && c.nodeName === 'BR') run.br = c; run = null; } else { if (!run) runs.push(run = { n: [] }); run.n.push(c); } });
      runs = runs.filter(function (x) { return x.n.some(function (c) { return !/^(STYLE|SCRIPT)$/.test(c.nodeName) && c.nodeType !== 8 && (c.textContent || '').replace(/[\s\u00a0\u200b-\u200f\ufeff]/g, ''); }); }); if (runs.length !== g.u.length) return;
      runs.forEach(function (x, i) { var u = g.u[i]; if (u.own && u.own !== u.d) { order(x.n, u.own); x.n = [x.n[0].parentNode]; } if (u.d === now) return; var w = b.ownerDocument.createElement('div'); x.n[0].parentNode.insertBefore(w, x.n[0]); x.n.forEach(function (c) { w.appendChild(c); }); put(w, u.d, turn(u), how); if (x.br) x.br.remove(); });
    });
  }
  function letter(html, base, hand) { var d = new DOMParser().parseFromString('<body>' + html, 'text/html'); if (hand) d.body.setAttribute('data-sb-loose', ''); sides(d.body, base, base, 'send'); d.querySelectorAll('[data-sb-hand],[data-sb-sign]').forEach(function (e) { e.removeAttribute('data-sb-hand'); e.removeAttribute('data-sb-sign'); }); return d.body.innerHTML; }
  // The cleaner checks every value with this, not only addresses: words and numbers (left, 50%, 1) must pass, or the sender's borders, widths, sides and alignment are lost
  // (they were until 25 Dec 2026). Addresses get their own, strict check in urls().
  var VALUE = /^(?:(?:https?|mailto|tel|blob):|data:image\/|[^a-z]|[a-z+.\-]+(?:[^a-z+.\-:]|$))/i;
  function urls(doc, ok) { ['href', 'src', 'srcset', 'background', 'longdesc', 'cite', 'poster'].forEach(function (a) { doc.querySelectorAll('[' + a + ']').forEach(function (e) { if (!ok.test(e.getAttribute(a))) e.removeAttribute(a); }); }); }
  function said(n) { return (n.textContent || '').replace(/[\s\u00a0\u200b-\u200f]/g, '').length > 0 || !!n.querySelector('img'); }
  function build(e) {
    var html = (e.html_content && e.html_content.full) || '', text = (e.text_content && e.text_content.full) || '';
    if (!html && !text) return null; if (!html) html = plain(text);
    var doc = window.DOMPurify.sanitize(html, { WHOLE_DOCUMENT: true, RETURN_DOM: true, ADD_TAGS: ['style', 'center', 'font'], ADD_ATTR: ['target', 'bgcolor', 'background', 'align', 'valign', 'link', 'dir'], FORBID_TAGS: ['form', 'input', 'button', 'select', 'textarea', 'iframe', 'object', 'embed', 'base', 'meta', 'link', 'svg', 'math', 'dialog'], ALLOWED_URI_REGEXP: VALUE });
    var body = doc.querySelector('body') || doc; urls(doc, /^\s*(?:https?:|mailto:|tel:|data:image\/|blob:|\/rails\/|#)/i);
    doc.querySelectorAll('a[href]').forEach(function (a) { a.setAttribute('target', '_blank'); a.setAttribute('rel', 'noopener noreferrer'); });
    doc.querySelectorAll('img').forEach(function (i) { i.setAttribute('referrerpolicy', 'no-referrer'); if (!i.getAttribute('src') || /^cid:/i.test(i.getAttribute('src'))) i.remove(); });
    // the older messages under a reply wait behind •••, unless they are all there is (a forward)
    var first = body.querySelector(QUOTE);
    if (first) {
      var probe = body.cloneNode(true); probe.querySelectorAll('style').forEach(function (s) { s.remove(); }); var p = probe.querySelector(QUOTE), n = p; while (n && n !== probe) { while (n.nextSibling) n.nextSibling.remove(); n = n.parentNode; } p.remove();
      if (said(probe)) {
        var b = doc.ownerDocument.createElement('span'); b.className = 'sb-q'; b.setAttribute('role', 'button'); b.setAttribute('tabindex', '0'); b.textContent = '•••'; first.parentNode.insertBefore(b, first);
        for (n = first; n && n !== body; n = n.parentNode) for (var s = n === first ? first : n.nextSibling; s; s = s.nextSibling) if (s.nodeType === 1) s.classList.add('sb-hide', 'sb-old');
      }
    }
    var set = flip(body) || (doc.getAttribute && flip(doc)) || '', all = units(body), txt = all.map(function (u) { return u.t; }).join(' '), n = letters(txt), a = n ? (txt.match(/[\u0590-\u08ff\ufb1d-\ufefc]/g) || []).length / n : 0;
    var dir = set && !(set === 'rtl' ? a < .15 && n : a > .85) ? set : all.length ? way(all.filter(function (u) { return !u.b.closest('.sb-old'); }).concat(all)) : 'ltr'; body.removeAttribute('dir'); if (body.style.direction) body.style.direction = ''; sides(body, dir, set || 'ltr');
    var css = [].map.call(doc.querySelectorAll('head style'), function (s) { return s.outerHTML; }).join('');
    return '<!DOCTYPE html><html dir="' + esc(dir) + '"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="' + CSP + '"><meta name="referrer" content="no-referrer"><base target="_blank"><style>' + CSS + '</style>' + css + '</head>' + body.outerHTML + '</html>';
  }
  function fit(f) {
    var d = f.contentDocument; if (!d || !d.body || !f.clientWidth) return; var b = d.body; b.style.zoom = '';
    var w = d.documentElement.scrollWidth, a = f.clientWidth; if (w > a + 2) b.style.zoom = String(Math.max(.5, Math.floor(a / w * 1000) / 1000));   // a wide newsletter is made smaller to fit, as on a phone
    size(f);
  }
  function size(f) { var d = f.contentDocument; if (!d || !d.documentElement) return; var h = Math.ceil(d.documentElement.getBoundingClientRect().height) + (d.documentElement.scrollWidth > f.clientWidth + 2 ? 14 : 0); if (h > 0 && Math.abs(h - f._h || 99) > 1 && (f._n = (f._n || 0) + 1) < 400) { f._h = h; f.style.height = Math.min(h, 30000) + 'px'; } }
  // dark app: the email is recoloured like Outlook's dark mode. White paper becomes the card's own colour, light greys dark greys, brand
  // colours stay, and each text keeps its colour if it can still be read on what is now behind it, else its lightness is turned round.
  function rgba(c) { var m = /rgba?\(([\d.]+),? ([\d.]+),? ([\d.]+)(?:[,/ ]+([\d.]+))?/.exec(c); return m ? [+m[1], +m[2], +m[3], m[4] === undefined ? 1 : +m[4]] : [0, 0, 0, 0]; }
  function hsl(c) { var r = c[0] / 255, g = c[1] / 255, b = c[2] / 255, x = Math.max(r, g, b), n = Math.min(r, g, b), l = (x + n) / 2, d = x - n, h = 0; if (!d) return [0, 0, l]; h = x === r ? (g - b) / d + (g < b ? 6 : 0) : x === g ? (b - r) / d + 2 : (r - g) / d + 4; return [h * 60, d / (1 - Math.abs(2 * l - 1)), l]; }
  function rgb(h, s, l) { var a = s * Math.min(l, 1 - l); function f(n) { var k = (n + h / 30) % 12; return Math.round(255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)))); } return [f(0), f(8), f(4), 1]; }
  function lum(c) { var v = [c[0], c[1], c[2]].map(function (x) { x /= 255; return x <= .03928 ? x / 12.92 : Math.pow((x + .055) / 1.055, 2.4); }); return .2126 * v[0] + .7152 * v[1] + .0722 * v[2]; }
  function ratio(a, b) { var x = lum(a), y = lum(b); return (Math.max(x, y) + .05) / (Math.min(x, y) + .05); }
  function css(c) { return 'rgb(' + c[0] + ',' + c[1] + ',' + c[2] + ')'; }
  function paper(c, base) {
    var x = hsl(c), pl = hsl(base)[2]; if (c[3] < .1) return null; if (x[2] < .5) return c;
    if (x[1] > .35 && c[0] + c[1] + c[2] < 690 && x[2] <= .75) return c;                                   // a brand colour
    if (x[2] >= .9) { var spread = Math.max(c[0], c[1], c[2]) - Math.min(c[0], c[1], c[2]); return x[2] > .985 ? base : spread > 14 ? rgb(x[0], .35, pl + .08) : rgb(hsl(base)[0], hsl(base)[1], Math.max(.04, pl - .035)); }
    return rgb(x[0], Math.min(x[1], .4), pl + .06 + (.9 - x[2]) * .25);
  }
  function dark(f, bubble) {
    var d = f.contentDocument, w = f.contentWindow, base = rgba(getComputedStyle(bubble).backgroundColor), jobs = [];
    (function walk(e, bg, free) {   // read everything first, write afterwards: one layout only
      var c = w.getComputedStyle(e), own = rgba(c.backgroundColor), n = null, j = {}; if (/url\(/.test(c.backgroundImage) && e.offsetWidth > 60) free = true;
      if (own[3] >= .1) { n = paper(own, base); bg = n; if (n !== own) j['background-color'] = css(n); if (free && !/url\(/.test(c.backgroundImage)) free = false; }
      if (!free) {
        var t = rgba(c.color); if (ratio(t, bg) < 4.5) { var x = hsl(t), y = rgb(x[0], Math.min(x[1], .85), Math.min(.92, Math.max(.72, 1 - x[2] * .8))); if (ratio(y, bg) < 4.5) y = lum(bg) > .4 ? [20, 22, 26, 1] : [240, 242, 246, 1]; t = y; j.color = css(y); } else j.color = css(t);
        ['top', 'right', 'bottom', 'left'].forEach(function (k) { if (parseFloat(c['border-' + k + '-width']) > 0) { var b = rgba(c['border-' + k + '-color']); if (b[3] > .1 && hsl(b)[2] > .7 && hsl(b)[1] < .6 || b[3] > .1 && hsl(b)[2] < .2) j['border-' + k + '-color'] = 'rgba(255,255,255,.13)'; } });
      }
      jobs.push([e, j]); for (var i = 0; i < e.children.length; i++) if (!/^(STYLE|IMG|BR|SCRIPT)$/.test(e.children[i].tagName)) walk(e.children[i], bg, free);
    })(d.body, base, false);
    d.documentElement.style.setProperty('background', css(base), 'important'); d.documentElement.style.setProperty('color-scheme', 'dark');
    jobs.forEach(function (x) { for (var k in x[1]) x[0].style.setProperty(k, x[1][k], 'important'); });
  }
  window.SB_MAIL_LIB = { sides: sides, letter: letter, value: VALUE, urls: urls, build: build, fit: fit, size: size, dark: dark };   // «بريدي» shows its mails the same way: sb-mailbox.js
  var orig = {}; function isDark() { return document.body.classList.contains('dark'); }
  window.SB_MAIL_ORIGINAL = function (bubble, id) { orig[id] = !orig[id]; var f = bubble.querySelector('iframe.sb-mail-f'); if (f) f._id = 0; bubble.classList.toggle('sb-orig', !!orig[id]); return orig[id]; };
  window.SB_MAIL = function (bubble, m) {
    var a = m.content_attributes || {}, e = a.email || {}, letter = bubble.querySelector('.letter-render'), old = bubble.querySelector('iframe.sb-mail-f');
    var off = !letter || !window.DOMPurify || !!(a.translations && Object.keys(a.translations).length); var host = letter && letter.parentNode;
    if (off) { if (old) old.remove(); bubble.classList.remove('sb-framed'); return; }
    var look = isDark() && !orig[m.id]; bubble.classList.toggle('sb-orig', !!orig[m.id]); if (old && old._id === m.id && old._look === look && old.parentNode === host) return; if (old) old.remove();
    var src; try { src = build(e); } catch (x) { console.warn('mail', x.message); } if (!src) return;
    var f = document.createElement('iframe'); f.className = 'sb-mail-f'; f._id = m.id; f._look = look; f.style.visibility = 'hidden'; f.title = document.querySelector('#app[dir="ltr"]') ? 'Email' : 'نص الرسالة'; f.setAttribute('sandbox', 'allow-same-origin allow-popups allow-popups-to-escape-sandbox'); f.setAttribute('data-sb-own', '');
    f.onload = function () {
      var d = f.contentDocument; if (!d || !d.body) return; if (look) try { dark(f, bubble); } catch (x) { console.warn('mail colours', x.message); } fit(f); f.style.visibility = ''; bubble.classList.add('sb-framed');
      d.querySelectorAll('img').forEach(function (i) { if (!i.complete) i.addEventListener('load', function () { fit(f); }); }); new ResizeObserver(function () { size(f); }).observe(d.documentElement);
      var q = d.querySelector('.sb-q'); if (q) { var flip = function () { d.querySelectorAll('.sb-old').forEach(function (n) { n.classList.toggle('sb-hide'); }); fit(f); }; q.addEventListener('click', flip); q.addEventListener('keydown', function (k) { if (k.key === 'Enter' || k.key === ' ') { k.preventDefault(); flip(); } }); }
      d.addEventListener('keydown', function (k) { if (k.key === 'Escape') f.blur(); });
    };
    f.srcdoc = src; host.insertBefore(f, letter);
  };
  var t = 0; window.addEventListener('resize', function () { clearTimeout(t); t = setTimeout(function () { document.querySelectorAll('iframe.sb-mail-f').forEach(fit); }, 150); });
})();
