// GET / PUT / DELETE /midyaf-bot/rules for the settings page (sb-bot.js). Administrators of the account only: the page sends the
// person's own Chatwoot sign-in, the bot asks Chatwoot who that is. No other key opens this door.
import type { IncomingMessage, ServerResponse } from 'node:http';
import { BadRules, type RulesStore } from './rules.ts';
import { verifyChatwootUser, type StaffUser } from './tickets-service.ts';

export const RULES_PATH = '/midyaf-bot/rules';
export const BRANCHES_PATH = '/midyaf-bot/branches';
const MAX_BODY = 200_000;

function send(res: ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' }).end(JSON.stringify(body));
}

async function readJson(req: IncomingMessage): Promise<any> {
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of req) {
    size += (chunk as Buffer).length;
    if (size > MAX_BODY) throw new BadRules('big', '');
    chunks.push(chunk as Buffer);
  }
  try { return JSON.parse(Buffer.concat(chunks).toString('utf8')); } catch { throw new BadRules('json', ''); }
}

/** The branches and their booking links for Captain Hudhud and the ticket e-mails (deploy/patches/midyaf_bot.rb). Only from inside the
 *  server: everything from outside comes through the web server, which adds x-forwarded-for. */
export function createBranchesHandler(store: RulesStore) {
  return (req: IncomingMessage, res: ServerResponse): void => {
    if (req.method !== 'GET' || req.headers['x-forwarded-for']) return send(res, 404, { error: 'not found' });
    send(res, 200, { choices: store.now.choices.map((c) => ({ key: c.key, on: c.on, title: c.title, label: c.label, link: c.bookingUrl, teamId: c.teamId })),
      tickets: store.now.tickets.branches });
  };
}

export function createRulesHandler(store: RulesStore, chatwootUrl: string, accountId: number, log: (m: string) => void = console.log) {
  const head = (req: IncomingMessage, name: string) => { const v = req.headers[name]; return Array.isArray(v) ? v[0] : v; };
  const state = () => ({ rev: store.rev, own: store.own, rules: store.now, defaults: store.defaults, log: store.log });

  return async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    let user: StaffUser | null;
    try {
      user = await verifyChatwootUser(chatwootUrl, accountId, { token: head(req, 'x-cw-access-token'), client: head(req, 'x-cw-client'), uid: head(req, 'x-cw-uid') });
    } catch (error) {
      log(`rules sign-in check: ${String(error)}`);
      req.resume();
      return send(res, 502, { error: 'signin' });
    }
    if (!user || user.role !== 'administrator') {
      req.resume();
      return send(res, user ? 403 : 401, { error: user ? 'admin' : 'signin' });
    }
    try {
      if (req.method === 'GET') return send(res, 200, state());
      if (req.method !== 'PUT' && req.method !== 'DELETE') { req.resume(); return send(res, 405, { error: 'method' }); }
      const body = await readJson(req);
      // Somebody else saved in the meantime: never overwrite their change without a word.
      if (Number(body?.rev) !== store.rev) return send(res, 409, { error: 'changed', ...state() });
      if (req.method === 'PUT') store.save(body.rules, user.name);
      else store.reset(user.name);
      log(`rules ${req.method === 'PUT' ? 'saved' : 'set back'} by user ${user.id}, version ${store.rev}`);
      return send(res, 200, state());
    } catch (error) {
      if (error instanceof BadRules) return send(res, 422, { error: error.code, at: error.at });
      log(`rules: ${error instanceof Error ? error.message : String(error)}`);
      return send(res, 500, { error: 'server' });
    }
  };
}
