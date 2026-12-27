// HTTP endpoint for Chatwoot's Agent Bot webhook. Checks Chatwoot's signature, answers at once, works in the background.
import { createHmac, timingSafeEqual } from 'node:crypto';
import type { IncomingMessage, ServerResponse } from 'node:http';
import { TICKETS_PREFIX } from './tickets-http.ts';
import { CALLS_PREFIX } from './calls.ts';
import { BRANCHES_PATH, RULES_PATH } from './rules-http.ts';
import type { FormAlert, MenuBot } from './bot.ts';
import { SITE_CHAT_PATH, toSiteChatEvent, type SiteChat } from './site-chat.ts';

export const WEBHOOK_PATH = '/midyaf-bot/webhook';
export const FORM_ALERT_PATH = '/midyaf-bot/form-alert';
const MAX_FIELD_CHARS = 1500;

function sameKey(expected: string, given: string | undefined): boolean {
  if (!expected || !given) return false;
  const a = Buffer.from(expected);
  const b = Buffer.from(given);
  return a.length === b.length && timingSafeEqual(a, b);
}

/** Only the five text fields, trimmed and capped; anything else in the body is ignored. */
export function toFormAlert(payload: any): FormAlert {
  const field = (v: unknown) => (typeof v === 'string' ? v.trim().slice(0, MAX_FIELD_CHARS) : '');
  return { type: field(payload?.type), name: field(payload?.name), email: field(payload?.email),
    phone: field(payload?.phone), summary: field(payload?.summary) };
}
const MAX_BODY_BYTES = 1_000_000;
const MAX_CLOCK_SKEW_S = 300;

/** Chatwoot signs "<timestamp>.<raw body>" with HMAC-SHA256 and the bot secret (lib/webhooks/trigger.rb). */
export function validSignature(secret: string, timestamp: string | undefined, signature: string | undefined,
  body: string, nowSeconds: number): boolean {
  if (!timestamp || !signature?.startsWith('sha256=')) return false;
  if (Math.abs(nowSeconds - Number(timestamp)) > MAX_CLOCK_SKEW_S) return false;
  const expected = Buffer.from(`sha256=${createHmac('sha256', secret).update(`${timestamp}.${body}`).digest('hex')}`);
  const given = Buffer.from(signature);
  return expected.length === given.length && timingSafeEqual(expected, given);
}

/** What one hotel's bot answers; which hotel a request is for is decided in hotels.ts. */
export function createBotListener(bot: MenuBot, secret: string, log: (m: string) => void = console.log,
  formAlertKey = '', tickets?: (req: IncomingMessage, res: ServerResponse) => Promise<void>, siteChat?: SiteChat,
  calls?: (req: IncomingMessage, res: ServerResponse) => Promise<void>,
  rules?: (req: IncomingMessage, res: ServerResponse) => Promise<void>,
  branches?: (req: IncomingMessage, res: ServerResponse) => void): (req: IncomingMessage, res: ServerResponse) => void {
  const seenDeliveries: string[] = [];

  return (req, res) => {
    if (req.method === 'GET' && (req.url === '/health' || req.url === '/midyaf-bot/health')) {
      res.writeHead(200, { 'Content-Type': 'text/plain' }).end('ok');
      return;
    }
    if (tickets && req.url?.startsWith(TICKETS_PREFIX)) {
      void tickets(req, res).catch((error: unknown) => {
        log(`tickets: ${String(error)}`);
        if (!res.headersSent) res.writeHead(500).end();
      });
      return;
    }
    if (branches && req.url === BRANCHES_PATH) return branches(req, res);
    if (rules && req.url?.split('?')[0] === RULES_PATH) {
      void rules(req, res).catch((error: unknown) => {
        log(`rules: ${String(error)}`);
        if (!res.headersSent) res.writeHead(500).end();
      });
      return;
    }
    if (calls && req.url?.startsWith(CALLS_PREFIX)) {
      void calls(req, res).catch((error: unknown) => {
        log(`calls: ${String(error)}`);
        if (!res.headersSent) res.writeHead(500).end();
      });
      return;
    }
    const isSiteChat = req.method === 'POST' && req.url === SITE_CHAT_PATH && formAlertKey !== '' && Boolean(siteChat?.enabled);
    const isFormAlert = isSiteChat || (req.method === 'POST' && req.url === FORM_ALERT_PATH && formAlertKey !== '');
    if (!isFormAlert && (req.method !== 'POST' || req.url !== WEBHOOK_PATH)) {
      res.writeHead(404).end();
      return;
    }
    if (isFormAlert && !sameKey(formAlertKey, req.headers['x-form-alert-key'] as string | undefined)) {
      log('form alert rejected: bad key');
      res.writeHead(401).end();
      req.resume();
      return;
    }

    const chunks: Buffer[] = [];
    let size = 0;
    req.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size > MAX_BODY_BYTES) req.destroy();
      else chunks.push(chunk);
    });
    req.on('end', () => {
      const body = Buffer.concat(chunks).toString('utf8');
      if (isSiteChat && siteChat) {
        let event;
        try { event = toSiteChatEvent(JSON.parse(body)); } catch { event = null; }
        if (!event) { res.writeHead(400).end(); return; }
        siteChat.handle(event).then(
          () => res.writeHead(200).end(),
          (error: unknown) => {
            log(`site chat failed: ${error instanceof Error ? error.message : String(error)}`);
            res.writeHead(502).end();
          });
        return;
      }
      if (isFormAlert) {
        let alert: FormAlert;
        try {
          alert = toFormAlert(JSON.parse(body));
        } catch {
          res.writeHead(400).end();
          return;
        }
        bot.postFormAlert(alert).then(
          () => res.writeHead(200).end(),
          (error: unknown) => {
            log(`form alert failed: ${error instanceof Error ? error.message : String(error)}`);
            res.writeHead(502).end();
          });
        return;
      }
      const ok = validSignature(secret, req.headers['x-chatwoot-timestamp'] as string | undefined,
        req.headers['x-chatwoot-signature'] as string | undefined, body, Math.floor(Date.now() / 1000));
      if (!ok) {
        log('webhook rejected: bad signature');
        res.writeHead(401).end();
        return;
      }

      let payload: unknown;
      try {
        payload = JSON.parse(body);
      } catch {
        res.writeHead(400).end();
        return;
      }
      res.writeHead(200).end();

      // Chatwoot retries on 429/500; the same delivery id must not be handled twice.
      const delivery = req.headers['x-chatwoot-delivery'] as string | undefined;
      if (delivery) {
        if (seenDeliveries.includes(delivery)) return;
        seenDeliveries.push(delivery);
        if (seenDeliveries.length > 500) seenDeliveries.shift();
      }
      void bot.handleEvent(payload);
    });
  };
}
