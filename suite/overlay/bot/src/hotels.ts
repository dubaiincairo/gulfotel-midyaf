// One menu bot for every hotel in Midyaf (owner, 27 Dec 2026: one program, an account for each client). Each hotel has its own keys,
// rules, tickets, waiting guests and files; nothing is read from another hotel, and there is no hotel to fall back on.
// Which hotel a request belongs to:
//   webhook        the address: /midyaf-bot/webhook = the hotel this bot was installed with (its settings are in the environment),
//                  /midyaf-bot/webhook/7 = hotel 7. The request must be signed with that hotel's own secret and be about that hotel.
//   website forms  the key they are sent with: every hotel has its own
//   the pages      x-cw-account, the hotel the page is open in; without it the hotel the person works in now. They must belong to it.
//   branches       ?account=7, only from inside the server
// The hotels and their keys come from the app (config/initializers/midyaf_base.rb), asked every minute and when an unknown one appears.
import { createHash, createHmac, timingSafeEqual } from 'node:crypto';
import type { IncomingMessage, ServerResponse } from 'node:http';
import { MenuBot } from './bot.ts';
import { CALLS_PREFIX } from './calls.ts';
import { ChatwootClient } from './chatwoot.ts';
import { loadConfig } from './config.ts';
import { defaultRules, RulesStore, withFirstRules } from './rules.ts';
import { BRANCHES_PATH, createBranchesHandler, createRulesHandler, RULES_PATH } from './rules-http.ts';
import { createBotListener, FORM_ALERT_PATH, WEBHOOK_PATH } from './server.ts';
import { SITE_CHAT_PATH, SiteChat } from './site-chat.ts';
import { StateStore } from './store.ts';
import { createTicketsHandler, TICKETS_PREFIX } from './tickets-http.ts';
import { TicketService, verifyChatwootUser } from './tickets-service.ts';
import { TicketStore } from './tickets.ts';

type Env = Record<string, string | undefined>;
type Log = (message: string) => void;
type Listener = (req: IncomingMessage, res: ServerResponse) => void;

export interface Hotel {
  id: number;
  formKey: string;
  listen: Listener;
  tick(): Promise<void>;
  ticketsTick(): Promise<void>;
  about: string;
}

/** What the app says about one hotel (MidyafBase.hotels). */
export interface Told {
  id: number; url: string; token: string; secret: string; form: string;
  tickets: number | null; agents: number | null; clerk: string | null; site: string | null;
  demo?: number; // invented data, with so many tickets there already: the ticket page does not ask for a WhatsApp number
  rules?: unknown; // what its bot starts with (demo hotels); a hotel's own saved rules come first
}

/** Everything one hotel needs, from its own settings only. */
export function openHotel(env: Env, log: Log = console.log, first?: unknown): Hotel {
  const config = loadConfig(env as NodeJS.ProcessEnv);
  const id = config.accountId;
  const bot = new MenuBot(config, new ChatwootClient(config.chatwootUrl, id, config.botToken), new StateStore(config.stateFile));

  // What the administrators changed on the page «قواعد الرد الآلي»; nothing saved = the built-in rules.
  const rules = new RulesStore(env.RULES_FILE ?? '/data/rules.json', withFirstRules(defaultRules(config, { personId: Number(env.SITE_CHAT_ASSIGNEE_ID ?? 0) }), env.FIRST_RULES_FILE, first));
  bot.rules = rules;

  const ticketStore = new TicketStore(config.tickets.file, Number(env.DEMO_HOTEL || 0));
  const tickets = new TicketService({ ...config.tickets, chatwootUrl: config.chatwootUrl, accountId: id, teamIds: config.teamIds, rules: () => rules.now.tickets }, ticketStore);
  if (env.DEMO_HOTEL) tickets.sendTemplate = async (people) => people.length; // nothing leaves a demo hotel: the ticket only says how many alerts there would be
  // Staff answering a ticket alert must not get the guest menu.
  bot.isStaffPhone = (phone) => ticketStore.isStaffPhone(phone);

  // Website chat → the hotel's inbox "Website agents".
  const siteChat = new SiteChat({ inboxId: Number(env.SITE_CHAT_INBOX_ID ?? 0), botToken: env.SITE_CHAT_BOT_TOKEN?.trim() ?? '',
    adminToken: config.tickets.adminToken, get teamId() { return rules.now.siteChat.teamId; }, get assigneeId() { return rules.now.siteChat.personId; }, chatwootUrl: config.chatwootUrl, accountId: id,
    file: env.SITE_CHAT_FILE ?? '/data/site-chat.json' });

  // The secret already belongs to one hotel; an event about another one is still never handled.
  const handle = bot.handleEvent.bind(bot);
  bot.handleEvent = async (payload: any) => {
    const about = payload?.account?.id ?? payload?.conversation?.account_id;
    if (about !== undefined && Number(about) !== id) return log(`webhook for hotel ${id} was about hotel ${Number(about)}: ignored`);
    return handle(payload);
  };

  const listen = createBotListener(bot, config.webhookSecret, log, config.formAlert.key, createTicketsHandler(tickets, ticketStore, config.chatwootUrl, id, log, Boolean(env.DEMO_HOTEL)), siteChat, undefined,
    createRulesHandler(rules, config.chatwootUrl, id), createBranchesHandler(rules));
  return { id, formKey: config.formAlert.key, listen, tick: () => bot.tick(), ticketsTick: () => tickets.tick(),
    about: `rules: ${rules.own ? `own, version ${rules.rev}` : 'built-in'}, tickets: ${tickets.enabled ? 'on' : 'off'}, site chat: ${siteChat.enabled ? 'on' : 'off'}` };
}

/** The settings of a hotel the app told us about. Only its own values: nothing comes along from this program's environment. */
export function envOf(told: Told, chatwootUrl: string, dir: string): Env {
  // a demo hotel that is built again has new teams, chats and tickets: what was saved for the one before does not fit it any more
  const at = `${dir}/a${told.id}${told.demo ? `/${createHash('sha256').update(JSON.stringify(told.rules ?? '')).digest('hex').slice(0, 12)}` : ''}`;
  return { CHATWOOT_URL: chatwootUrl, CHATWOOT_ACCOUNT_ID: String(told.id), CHATWOOT_BOT_TOKEN: told.token, CHATWOOT_BOT_SECRET: told.secret, PUBLIC_URL: told.url,
    TICKETS_INBOX_ID: String(told.tickets ?? 0), TICKETS_ADMIN_TOKEN: told.clerk ?? '', SITE_CHAT_INBOX_ID: String(told.agents ?? 0), SITE_CHAT_BOT_TOKEN: told.site ?? '',
    FORM_ALERT_INBOX_ID: String(told.agents ?? 0), FORM_ALERT_KEY: told.form, DEMO_HOTEL: told.demo ? String(told.demo) : '',
    STATE_FILE: `${at}/state.json`, RULES_FILE: `${at}/rules.json`, TICKETS_FILE: `${at}/tickets.json`, SITE_CHAT_FILE: `${at}/site-chat.json` };
}

/** Asks the app which hotels there are. */
export async function askHotels(chatwootUrl: string, key: string, now = Date.now()): Promise<Told[]> {
  const at = String(Math.floor(now / 1000));
  const response = await fetch(`${chatwootUrl}/midyaf-inside/hotels`, { redirect: 'error', signal: AbortSignal.timeout(10_000),
    headers: { 'X-Midyaf-At': at, 'X-Midyaf-Sign': createHmac('sha256', key).update(`midyaf-hotels.${at}`).digest('hex'), 'X-Forwarded-Proto': 'https' } });
  if (!response.ok) throw new Error(`hotels → HTTP ${response.status}`);
  const list = await response.json() as Told[];
  return list.filter((t) => Number.isInteger(t?.id) && t.id > 0 && t.token && t.secret);
}

/** The hotel a signed-in person works in at the moment, as the app knows it. null = not signed in. */
export async function hotelOf(chatwootUrl: string, auth: { token?: string; client?: string; uid?: string }): Promise<number | null> {
  if (!auth.token || !auth.client || !auth.uid) return null;
  const response = await fetch(`${chatwootUrl}/api/v1/profile`, { redirect: 'error', signal: AbortSignal.timeout(10_000),
    headers: { 'access-token': auth.token, client: auth.client, uid: auth.uid, 'token-type': 'Bearer', 'X-Forwarded-Proto': 'https' } });
  if (!response.ok) return null;
  return Number(((await response.json()) as any)?.account_id) || null;
}

const header = (req: IncomingMessage, name: string) => { const v = req.headers[name]; return Array.isArray(v) ? v[0] : v; };
export const signIn = (req: IncomingMessage) => ({ token: header(req, 'x-cw-access-token'), client: header(req, 'x-cw-client'), uid: header(req, 'x-cw-uid') });
const same = (a: string, b: string) => { const x = Buffer.from(a), y = Buffer.from(b); return x.length > 0 && x.length === y.length && timingSafeEqual(x, y); };
const PAUSE_MS = 5_000;

export class Hotels {
  private readonly own: Hotel;
  private readonly others = new Map<number, { hotel: Hotel; from: string }>();
  private readonly chatwootUrl: string;
  private readonly ask: () => Promise<Told[]>;
  private readonly dir: string;
  private readonly log: Log;
  private asked = 0;
  private running: Promise<boolean> | null = null;

  constructor(own: Hotel, chatwootUrl: string, ask: () => Promise<Told[]>, dir = '/data', log: Log = console.log) {
    this.own = own;
    this.chatwootUrl = chatwootUrl;
    this.ask = ask;
    this.dir = dir;
    this.log = log;
  }

  all(): Hotel[] { return [this.own, ...[...this.others.values()].map((o) => o.hotel)]; }

  get(id: number): Hotel | undefined { return id === this.own.id ? this.own : this.others.get(id)?.hotel; }

  /** false = the app did not answer; the hotels known so far stay. */
  refresh(): Promise<boolean> {
    this.running ??= this.read().finally(() => { this.running = null; });
    return this.running;
  }

  private async read(): Promise<boolean> {
    this.asked = Date.now();
    let list: Told[];
    try { list = await this.ask(); } catch (error) { this.log(`hotels: ${error instanceof Error ? error.message : String(error)}`); return false; }
    const open = new Set(list.map((t) => t.id));
    for (const id of this.others.keys()) if (!open.has(id)) { this.others.delete(id); this.log(`hotel ${id}: closed`); }
    for (const told of list) {
      if (told.id === this.own.id) continue;
      const from = JSON.stringify(told);
      if (this.others.get(told.id)?.from === from) continue;
      try {
        const hotel = openHotel(envOf(told, this.chatwootUrl, this.dir), this.log, told.rules);
        this.others.set(told.id, { hotel, from });
        this.log(`hotel ${told.id}: open (${hotel.about})`);
      } catch (error) { this.log(`hotel ${told.id}: ${error instanceof Error ? error.message : String(error)}`); }
    }
    return true;
  }

  /** undefined = there is no such hotel; null = the app could not be asked, so nobody knows. */
  async find(id: number): Promise<Hotel | undefined | null> {
    const known = this.get(id);
    if (known || !Number.isInteger(id) || id < 1) return known;
    if (!this.running && Date.now() - this.asked < PAUSE_MS) return undefined; // asked a moment ago; strangers cannot make us ask all day
    const answered = await this.refresh();
    return this.get(id) ?? (answered ? undefined : null);
  }

  /** The hotel of a page's request, or null for somebody who is not signed in. */
  async ofPerson(req: IncomingMessage): Promise<number | null> {
    const said = header(req, 'x-cw-account')?.trim();
    if (said) return /^\d{1,10}$/.test(said) ? Number(said) : null;
    return hotelOf(this.chatwootUrl, signIn(req));
  }

  /** The person behind a request, in the hotel the page is open in. */
  async person(req: IncomingMessage) {
    const id = await this.ofPerson(req);
    return id && (await this.find(id)) ? verifyChatwootUser(this.chatwootUrl, id, signIn(req)) : null;
  }

  listener(calls: (req: IncomingMessage, res: ServerResponse) => Promise<void>): Listener {
    const end = (req: IncomingMessage, res: ServerResponse, status: number) => { req.resume(); if (!res.headersSent) res.writeHead(status).end(); };
    const pass = (hotel: Hotel | undefined | null, req: IncomingMessage, res: ServerResponse, otherwise: number) => {
      // 500: Chatwoot sends the event again later, so a guest's message is not lost while the app restarts
      if (hotel) hotel.listen(req, res);
      else end(req, res, hotel === null ? 500 : otherwise);
    };
    const go = async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
      const [path, query = ''] = (req.url ?? '').split('?');
      if (req.method === 'GET' && (path === '/health' || path === '/midyaf-bot/health')) { res.writeHead(200, { 'Content-Type': 'text/plain' }).end('ok'); return; }
      if (path.startsWith(CALLS_PREFIX)) return calls(req, res);
      if (path === WEBHOOK_PATH) { this.own.listen(req, res); return; }
      const number = path.startsWith(`${WEBHOOK_PATH}/`) && /^\d{1,10}$/.exec(path.slice(WEBHOOK_PATH.length + 1))?.[0];
      if (number) {
        const hotel = await this.find(Number(number));
        req.url = WEBHOOK_PATH;
        return pass(hotel, req, res, 404);
      }
      if (path === FORM_ALERT_PATH || path === SITE_CHAT_PATH) {
        const key = header(req, 'x-form-alert-key') ?? '';
        return pass(this.all().find((h) => same(h.formKey, key)), req, res, 401);
      }
      if (path === BRANCHES_PATH) {
        if (header(req, 'x-forwarded-for')) return end(req, res, 404);
        const hotel = await this.find(Number(new URLSearchParams(query).get('account')));
        req.url = BRANCHES_PATH;
        return pass(hotel, req, res, 404);
      }
      if (path === RULES_PATH || path.startsWith(TICKETS_PREFIX)) {
        const id = await this.ofPerson(req);
        return pass(id ? await this.find(id) : undefined, req, res, id ? 403 : 401);
      }
      end(req, res, 404);
    };
    return (req, res) => void go(req, res).catch((error: unknown) => {
      this.log(`request: ${error instanceof Error ? error.message : String(error)}`);
      end(req, res, 502);
    });
  }
}
