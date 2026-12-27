// Draws Midyaf's own icons, logos and app list into suite/overlay from patches/brand/*.svg. Run once: node suite/tools/icons.cjs
// The square mark is the first letter of the wordmark with its two marks, on the navy of the system.
const { chromium } = require('playwright'); const fs = require('fs'); const path = require('path');
const root = path.join(__dirname, '..', '..'), brand = n => fs.readFileSync(path.join(root, 'patches/brand', n), 'utf8');
const pub = path.join(root, 'suite/overlay/app/public'), own = path.join(pub, 'brand-assets/midyaf');
const GROUND = '#072858';
(async () => {
  fs.mkdirSync(own, { recursive: true });
  for (const l of ['ar', 'en']) fs.writeFileSync(path.join(own, `wordmark-${l}.svg`), brand(`midyaf-${l}-dark.svg`));
  fs.writeFileSync(path.join(own, 'logo.svg'), brand('midyaf-ar.svg')); fs.writeFileSync(path.join(own, 'logo_dark.svg'), brand('midyaf-ar-dark.svg'));
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 512, height: 512 } });
  await p.setContent(brand('midyaf-en-dark.svg'));
  const letter = await p.evaluate(() => [...document.querySelectorAll('svg path')].filter(e => { const r = e.getBBox(); return r.x < 900 && r.width < 1200; }).map(e => ({ d: e.getAttribute('d'), y: e.getBBox().y })).sort((a, b) => a.y - b.y).map(e => e.d));
  if (letter.length !== 2) throw new Error('the first letter is drawn differently now');
  // r = rounding of the corners (0 for phones, which cut the corners themselves), k = how much of the square the letter fills
  const tile = (size, { r = .22, k = .64, ground = GROUND, ink = ['#ffffff', '#f0a27c'], dot = '' } = {}) => { const h = size * k, w = h * 1133 / 1537, s = h / 1537;
    return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}">${ground ? `<rect width="${size}" height="${size}" rx="${size * r}" fill="${ground}"/>` : ''}<g transform="translate(${(size - w) / 2} ${(size - h) / 2}) scale(${s}) translate(-23.6 -479.6)"><path d="${letter[0]}" fill="${ink[0]}"/><path d="${letter[1]}" fill="${ink[1]}"/></g>${dot}</svg>`; };
  const shot = async (name, size, opt) => { const q = await b.newPage({ viewport: { width: size, height: size } }); await q.setContent(`<style>html,body{margin:0;background:transparent}svg{display:block}</style>${tile(size, opt)}`); await q.screenshot({ path: path.join(pub, name), omitBackground: true }); await q.close(); };
  fs.writeFileSync(path.join(own, 'logo_thumbnail.svg'), tile(512)); fs.writeFileSync(path.join(pub, 'brand-assets/logo_thumbnail.svg'), tile(512));
  for (const n of [16, 32, 96, 512]) await shot(`favicon-${n}x${n}.png`, n, n < 40 ? { k: .74 } : {});
  for (const n of [16, 32, 96]) await shot(`favicon-badge-${n}x${n}.png`, n, { k: .7, dot: `<circle cx="${n * .78}" cy="${n * .22}" r="${n * .22}" fill="#e5484d"/>` });
  for (const n of [36, 48, 72, 96, 144, 192]) await shot(`android-icon-${n}x${n}.png`, n);
  const phone = { r: 0, k: .56 };
  for (const n of [57, 60, 72, 76, 114, 120, 144, 152, 180]) await shot(`apple-icon-${n}x${n}.png`, n, phone);
  for (const n of ['apple-icon', 'apple-icon-precomposed', 'apple-touch-icon', 'apple-touch-icon-precomposed']) await shot(`${n}.png`, 192, phone);
  for (const n of [70, 144, 150, 310]) await shot(`ms-icon-${n}x${n}.png`, n, phone);
  await shot('notification-badge.png', 96, { ground: '', ink: ['#ffffff', '#ffffff'], k: .8 });   // Android draws only the shape
  const png = fs.readFileSync(path.join(pub, 'favicon-32x32.png')), head = Buffer.alloc(22);   // .ico = a small header in front of the same picture
  head.writeUInt16LE(1, 2); head.writeUInt16LE(1, 4); head[6] = 32; head[7] = 32; head.writeUInt16LE(1, 10); head.writeUInt16LE(32, 12); head.writeUInt32LE(png.length, 14); head.writeUInt32LE(22, 18);
  fs.writeFileSync(path.join(pub, 'favicon.ico'), Buffer.concat([head, png]));
  fs.writeFileSync(path.join(pub, 'manifest.json'), JSON.stringify({ name: 'Midyaf', short_name: 'Midyaf', icons: [36, 48, 72, 96, 144, 192].map(n => ({ src: `/android-icon-${n}x${n}.png`, sizes: `${n}x${n}`, type: 'image/png' })).concat({ src: '/favicon-512x512.png', sizes: '512x512', type: 'image/png' }), start_url: '/', display: 'standalone', background_color: GROUND, theme_color: GROUND }, null, 2) + '\n');
  // the navy background of a meeting and the link preview of the ticket page
  const site = path.join(root, 'suite/overlay/app/sb-site'), pic = async (name, width, height, html) => { const q = await b.newPage({ viewport: { width, height } }); await q.setContent(`<style>html,body{margin:0;height:100%}svg{display:block}</style>${html}`); fs.mkdirSync(path.dirname(path.join(site, name)), { recursive: true }); await q.screenshot({ path: path.join(site, name), type: 'jpeg', quality: 90 }); await q.close(); };
  const word = (l, w) => brand(`midyaf-${l}-dark.svg`).replace('<svg ', `<svg width="${w}" `);
  await pic('meet/bg/navy.jpg', 1280, 720, `<div style="height:100%;background:radial-gradient(circle at 78% 6%,#1f55a8 0,transparent 46%),radial-gradient(circle at 0 100%,#0d4a55 0,transparent 42%),#0a2042"><div style="position:absolute;left:64px;top:44px">${word('en', 210)}</div></div>`);
  await pic('blue-ticket/app/og-v1.jpg', 1200, 630, `<div style="height:100%;display:grid;place-items:center;background:radial-gradient(circle at 80% 0,#1f55a8 0,transparent 55%),#072858">${word('ar', 520)}</div>`);
  await b.close();
})();
