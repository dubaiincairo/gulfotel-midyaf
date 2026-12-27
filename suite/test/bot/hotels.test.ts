// One bot, several hotels: node --test suite/test/bot/hotels.test.ts   (a small invented app answers in place of Chatwoot)
import assert from 'node:assert/strict';
import { createHmac } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync } from 'node:fs';
import { createServer, type Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, before, test } from 'node:test';
import { createCallsHandler } from '../../bot/src/calls.ts';
import { askHotels, envOf, Hotels, openHotel, type Told } from '../../bot/src/hotels.ts';
import { TicketStore } from '../../bot/src/tickets.ts';

const KEY = 'k'.repeat(64), dir = mkdtempSync(join(tmpdir(), 'hotels-'));
const seen: { method: string; url: string; token: string; body: any }[] = [];
// person → hotels; the hotel they work in now comes first
const people: Record<string, { id: number; role: string; accounts: number[] }> = {
  one: { id: 11, role: 'administrator', accounts: [1] }, seven: { id: 77, role: 'administrator', accounts: [7] }, both: { id: 99, role: 'administrator', accounts: [7, 1] } };
let list: Told[] = [], down = false;
const told = (id: number): Told => ({ id, url: `https://h${id}.example`, token: `bot-${id}`, secret: `secret-${id}`, form: `form-${id}`.repeat(6), tickets: id * 10, agents: id * 10 + 1, clerk: `clerk-${id}`, site: `site-${id}` });
let app: Server, bot: Server, hotels: Hotels, base = '';

before(async () => {
  app = createServer(async (req, res) => {
    let body = ''; for await (const c of req) body += c;
    const json = (x: unknown, status = 200) => res.writeHead(status, { 'content-type': 'application/json' }).end(JSON.stringify(x));
    if (req.url === '/midyaf-inside/hotels') {
      const at = String(req.headers['x-midyaf-at']);
      const good = req.headers['x-midyaf-sign'] === createHmac('sha256', KEY).update(`midyaf-hotels.${at}`).digest('hex');
      return down ? json({}, 502) : good ? json(list) : json({}, 404);
    }
    if (req.url === '/api/v1/profile') {
      const p = people[String(req.headers.uid)];
      return p ? json({ id: p.id, name: String(req.headers.uid), account_id: p.accounts[0], accounts: p.accounts.map((id) => ({ id, role: p.role })) }) : json({}, 401);
    }
    seen.push({ method: req.method!, url: req.url!, token: String(req.headers.api_access_token), body: body && JSON.parse(body) });
    json({ id: 5, payload: [], status: 'pending', inbox_id: 3 });
  });
  await new Promise<void>((r) => app.listen(0, '127.0.0.1', r));
  const url = `http://127.0.0.1:${(app.address() as AddressInfo).port}`;
  const quiet = () => {};
  const own = openHotel({ CHATWOOT_URL: url, CHATWOOT_ACCOUNT_ID: '1', CHATWOOT_BOT_TOKEN: 'bot-1', CHATWOOT_BOT_SECRET: 'secret-1', FORM_ALERT_KEY: 'form-1'.repeat(6), FORM_ALERT_INBOX_ID: '11',
    TICKETS_INBOX_ID: '10', TICKETS_ADMIN_TOKEN: 'clerk-1', STATE_FILE: join(dir, 'state.json'), RULES_FILE: join(dir, 'rules.json'), TICKETS_FILE: join(dir, 'tickets.json'), SITE_CHAT_FILE: join(dir, 'site.json') }, quiet);
  hotels = new Hotels(own, url, () => askHotels(url, KEY), dir, quiet);
  bot = createServer(hotels.listener(createCallsHandler(KEY, '', (req) => hotels.person(req))));
  await new Promise<void>((r) => bot.listen(0, '127.0.0.1', r));
  base = `http://127.0.0.1:${(bot.address() as AddressInfo).port}/midyaf-bot`;
});
after(() => { app.close(); bot.close(); });

const as = (uid: string, account?: number) => ({ 'x-cw-access-token': 't', 'x-cw-client': 'c', 'x-cw-uid': uid, ...(account ? { 'x-cw-account': String(account) } : {}) });
const event = (path: string, secret: string, payload: unknown) => {
  const body = JSON.stringify(payload), at = String(Math.floor(Date.now() / 1000));
  return fetch(`${base}${path}`, { method: 'POST', body, headers: { 'x-chatwoot-timestamp': at, 'x-chatwoot-signature': `sha256=${createHmac('sha256', secret).update(`${at}.${body}`).digest('hex')}` } });
};
const guest = (account: number, id = 5) => ({ event: 'message_created', account: { id: account }, message_type: 'incoming', content: 'مرحبا', content_type: 'text', sender: { type: 'contact', phone_number: '+966511111111' },
  conversation: { id, status: 'pending', inbox_id: 3, channel: 'Channel::Whatsapp', meta: {}, messages: [] } });
const settle = () => new Promise((r) => setTimeout(r, 150));

test('an unknown hotel gets nothing, and is asked for again later when the app is down', async () => {
  down = true;
  assert.equal((await event('/webhook/7', 'secret-7', guest(7))).status, 500); // Chatwoot sends it again
  down = false;
  await hotels.refresh();
  assert.equal((await event('/webhook/7', 'secret-7', guest(7))).status, 404);
  assert.equal(seen.length, 0);
});

test('rules are saved and read for one hotel only', async () => {
  list = [told(1), told(7)];
  await hotels.refresh();
  const read = async (uid: string, account?: number) => { const r = await fetch(`${base}/rules`, { headers: as(uid, account) }); return { status: r.status, body: r.ok ? await r.json() as any : null }; };
  const { rev, rules } = (await read('seven', 7)).body;
  rules.on = true; rules.welcome = 'أهلا بكم في الفندق السابع';
  rules.choices = [{ key: 'a', on: true, title: 'فرع البحر', button: 'فرع البحر', label: '', bookingUrl: '', aliases: [], mentions: [], teamId: 70, personId: 0, hours: null }];
  rules.tickets.branches = [{ key: 'a', name: 'فرع البحر', en: 'Sea', label: '', teamId: 70 }]; rules.tickets.people = [{ id: 77, name: 'Seven', ar: 'سبعة' }];
  assert.equal((await fetch(`${base}/rules`, { method: 'PUT', headers: as('seven', 7), body: JSON.stringify({ rev, rules }) })).status, 200);
  assert.match(JSON.stringify((await read('seven')).body.rules), /السابع/); // without a number: the hotel the person works in
  assert.doesNotMatch(JSON.stringify((await read('one')).body), /السابع/);
  assert.doesNotMatch(JSON.stringify((await read('both', 1)).body), /السابع/);
  assert.match(JSON.stringify((await read('both')).body), /السابع/);
  assert.equal((await read('one', 7)).status, 401); // not a member there
  assert.equal((await read('seven', 1)).status, 401);
  assert.equal((await read('nobody', 7)).status, 401);
  assert.equal((await read('seven', 8)).status, 403);
  assert.match(readFileSync(join(dir, 'a7/rules.json'), 'utf8'), /السابع/);
  assert.equal(existsSync(join(dir, 'rules.json')), false);
});

test('branches are told from inside only, and only for the hotel asked for', async () => {
  const ask = async (query: string, headers = {}) => { const r = await fetch(`${base}/branches${query}`, { headers }); return r.ok ? JSON.stringify(await r.json()) : r.status; };
  assert.match(String(await ask('?account=7')), /البحر/);
  assert.doesNotMatch(String(await ask('?account=1')), /البحر/);
  assert.equal(await ask(''), 404);
  assert.equal(await ask('?account=7', { 'x-forwarded-for': '1.2.3.4' }), 404);
});

test('a guest is answered with the key and the words of their own hotel', async () => {
  seen.length = 0;
  assert.equal((await event('/webhook/7', 'secret-7', guest(7))).status, 200);
  await settle();
  assert.ok(seen.length > 0);
  assert.ok(seen.every((s) => s.url.startsWith('/api/v1/accounts/7/') && s.token === 'bot-7'), JSON.stringify(seen));
  assert.ok(seen.some((s) => String(s.body?.content).includes('السابع')));
  seen.length = 0;
  assert.equal((await event('/webhook', 'secret-1', guest(1))).status, 200); // hotel 1 has no rules yet: quiet
  await settle();
  assert.ok(seen.every((s) => s.url.startsWith('/api/v1/accounts/1/') && !String(s.body?.content).includes('السابع')));
  assert.match(readFileSync(join(dir, 'a7/state.json'), 'utf8'), /"5"/);
});

test("another hotel's secret, or an event about another hotel, does nothing", async () => {
  seen.length = 0;
  assert.equal((await event('/webhook/7', 'secret-1', guest(7))).status, 401);
  assert.equal((await event('/webhook', 'secret-7', guest(1))).status, 401);
  await event('/webhook/7', 'secret-7', guest(1));
  await settle();
  assert.equal(seen.length, 0);
});

test('website forms go to the hotel whose key they carry', async () => {
  const send = (key: string) => fetch(`${base}/form-alert`, { method: 'POST', headers: { 'x-form-alert-key': key }, body: JSON.stringify({ type: 'Contact', name: 'Guest' }) });
  seen.length = 0;
  assert.equal((await send('form-7'.repeat(6))).status, 200);
  assert.ok(seen.length && seen.every((s) => s.url.startsWith('/api/v1/accounts/7/')));
  assert.equal((await send('wrong')).status, 401);
  assert.equal((await send('')).status, 401);
});

test('tickets, their staff and calls belong to the hotel of the person', async () => {
  const phone = await fetch(`${base}/tickets/phone`, { method: 'POST', headers: as('seven', 7), body: JSON.stringify({ phone: '0512345678' }) });
  assert.equal(phone.status, 200);
  assert.match(readFileSync(join(dir, 'a7/tickets.json'), 'utf8'), /966512345678/);
  const me = await (await fetch(`${base}/tickets/me`, { headers: as('both') })).json() as any;
  assert.equal(me.account, 7);
  assert.deepEqual(me.branches.map((b: any) => b.en), ['Sea']);
  const other = await (await fetch(`${base}/tickets/me`, { headers: as('both', 1) })).json() as any;
  assert.deepEqual([other.account, other.branches], [1, []]);
  assert.equal((await fetch(`${base}/call/new`, { method: 'POST', headers: as('seven') })).status, 200);
  assert.equal((await fetch(`${base}/call/new`, { method: 'POST', headers: as('seven', 1) })).status, 401);
});

test('new keys are taken over, and a closed hotel stops', async () => {
  list = [told(1), { ...told(7), secret: 'new-7' }];
  await hotels.refresh();
  assert.equal((await event('/webhook/7', 'secret-7', guest(7))).status, 401);
  assert.equal((await event('/webhook/7', 'new-7', guest(7, 6))).status, 200);
  down = true; await hotels.refresh(); down = false;
  assert.ok(hotels.get(7)); // no answer is not "closed"
  list = [told(1)];
  await hotels.refresh();
  assert.equal(hotels.get(7), undefined);
  assert.equal((await event('/webhook/7', 'new-7', guest(7))).status, 404);
});

test('a ticket opened in a demo hotel is counted after the ones it came with; a real hotel starts at 1', () => {
  const file = join(dir, 'demo-tickets.json');
  assert.equal(new TicketStore(file, 46).nextNumber(), 'T-0047');
  assert.equal(new TicketStore(file, 46).nextNumber(), 'T-0048');
  assert.equal(new TicketStore(join(dir, 'real-tickets.json')).nextNumber(), 'T-0001');
});

test('a demo hotel that is built again starts with its new teams; a real hotel always keeps its own files', () => {
  const files = (t: Told) => { const e = envOf(t, 'http://app', '/data'); return [e.RULES_FILE, e.TICKETS_FILE]; };
  const demo = (teamId: number) => files({ ...told(2), demo: 46, rules: { tickets: { branches: [{ teamId }] } } });
  assert.deepEqual(demo(32), demo(32));
  assert.notDeepEqual(demo(32), demo(44));
  assert.deepEqual(files(told(2)), ['/data/a2/rules.json', '/data/a2/tickets.json']);
  assert.deepEqual(files({ ...told(2), rules: { x: 1 } }), ['/data/a2/rules.json', '/data/a2/tickets.json']);
});
