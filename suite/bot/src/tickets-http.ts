// HTTP routes for the tickets page (https://midyaf.gulfotel.online/tickets/). The page signs in with the employee's own
// Chatwoot email and password and sends Chatwoot's sign-in tokens with each call; the bot checks them with Chatwoot.
import type { IncomingMessage, ServerResponse } from 'node:http';
import { ROLES, normalizePhone, parseTicketInput, type TicketStore } from './tickets.ts';
import { verifyChatwootUser, type StaffUser, type TicketService } from './tickets-service.ts';

export const TICKETS_PREFIX = '/midyaf-bot/tickets/';
const MAX_TICKET_BODY = 6_000_000;

function send(res: ServerResponse, status: number, body: unknown): void {
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' })
    .end(JSON.stringify(body));
}

function readBody(req: IncomingMessage, limit: number): Promise<string> {
  return new Promise((resolve, reject) => {
    const chunks: Buffer[] = [];
    let size = 0;
    req.on('data', (chunk: Buffer) => {
      size += chunk.length;
      if (size > limit) {
        reject(new Error('too large'));
        req.destroy();
      } else chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

export function createTicketsHandler(service: TicketService, store: TicketStore, chatwootUrl: string, accountId: number,
  log: (m: string) => void = console.log, demo = false) {
  const header = (req: IncomingMessage, name: string) => {
    const v = req.headers[name];
    return Array.isArray(v) ? v[0] : v;
  };

  return async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const route = (req.url ?? '').split('?')[0].slice(TICKETS_PREFIX.length);
    if (!service.enabled) return send(res, 503, { error: 'التذاكر غير مفعّلة' });

    let user: StaffUser | null;
    try {
      user = await verifyChatwootUser(chatwootUrl, accountId, {
        token: header(req, 'x-cw-access-token'), client: header(req, 'x-cw-client'), uid: header(req, 'x-cw-uid')
      });
    } catch (error) {
      log(`tickets auth: ${String(error)}`);
      return send(res, 502, { error: 'تعذّر التحقق من الحساب، حاول مرة ثانية' });
    }
    if (!user) {
      req.resume();
      return send(res, 401, { error: 'سجّل الدخول من جديد' });
    }

    try {
      if (req.method === 'GET' && route === 'me') {
        const branches = await service.branchesFor(user);
        const lists = service.lists();
        return send(res, 200, {
          account: accountId,
          name: user.name,
          phone: store.phoneOf(user.id) ?? (demo ? '966520000000' : ''), // a number nobody has; it is shown, never saved or written to
          hours: service.hoursNow(),
          role: ROLES[service.roleOf(user.id)].name,
          people: lists.people.map((p) => ({ id: p.id, name: p.ar, role: ROLES[service.roleOf(p.id)].name })),
          branches: lists.branches.filter((b) => branches.includes(b.key)).map((b) => ({ key: b.key, name: b.name, en: b.en }))
        });
      }
      if (req.method === 'POST' && route === 'phone') {
        const phone = normalizePhone(String(JSON.parse(await readBody(req, 10_000))?.phone ?? ''));
        if (!phone) return send(res, 400, { error: 'رقم الواتساب غير صحيح، اكتبه مثل 05XXXXXXXX' });
        store.setStaff(user.id, { phone });
        log(`tickets: user ${user.id} saved a WhatsApp number`);
        return send(res, 200, { phone });
      }
      if (req.method === 'POST' && route === 'new') {
        let input;
        try {
          input = parseTicketInput(JSON.parse(await readBody(req, MAX_TICKET_BODY)), service.lists());
        } catch (error) {
          return send(res, 400, { error: error instanceof Error && /[؀-ۿ]/.test(error.message) ? error.message : 'البيانات غير مكتملة' });
        }
        const allowed = await service.branchesFor(user);
        if (!allowed.includes(input.branch)) return send(res, 403, { error: 'هذا الفرع ليس من فروعك' });
        const result = await service.createTicket(user, input);
        return send(res, 200, result);
      }
      req.resume();
      return send(res, 404, { error: 'not found' });
    } catch (error) {
      log(`tickets ${route} (user ${user.id}): ${error instanceof Error ? error.message : String(error)}`);
      return send(res, 500, { error: 'صار خطأ، حاول مرة ثانية أو بلّغ الإدارة' });
    }
  };
}
