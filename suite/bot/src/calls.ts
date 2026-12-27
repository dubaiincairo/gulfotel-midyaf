// Video calls with screen sharing (owner, 23 Dec 2026). Page: deploy/site/call/index.html (/call/). Sound and picture go straight
// between the browsers (WebRTC); this file only introduces them to each other, and hands out short-lived passwords for the relay
// (coturn on the same server) that is used when two networks cannot reach each other. Nothing is recorded or stored.
//   POST new              staff only (Chatwoot sign-in): a room that works for 24 hours
//   GET  join?room&key…   the events of the room (Server-Sent Events); whoever has the link may enter, four people at most
//   POST send?room&key    one message to one person in the room, or to everybody
// A room is not kept anywhere: its id carries its end time and our signature, so a restart does not break a link already sent.
import { createHash, createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import type { IncomingMessage, ServerResponse } from 'node:http';
import { verifyChatwootUser } from './tickets-service.ts';

export const CALLS_PREFIX = '/midyaf-bot/call/';
const ROOM_HOURS = 24;
const MAX_PEOPLE = 4;
const MAX_ROOMS = 100;
const MAX_MESSAGE = 64_000;
const GRACE_MS = 8_000;

interface Person { id: string; name: string; staff: boolean; res: ServerResponse | null; leaving?: NodeJS.Timeout }

const mac = (secret: string, text: string) => createHmac('sha256', secret).update(text).digest('base64url').slice(0, 22);

export function newRoom(secret: string, now = Date.now()): string {
  const body = `${randomBytes(9).toString('base64url')}.${Math.floor(now / 1000 + ROOM_HOURS * 3600).toString(36)}`;
  return `${body}.${mac(secret, `room:${body}`)}`;
}

export function roomState(secret: string, room: string, now = Date.now()): 'ok' | 'ended' | 'bad' {
  const [id, end, sign, ...rest] = room.split('.');
  if (!id || !end || !sign || rest.length) return 'bad';
  const expected = Buffer.from(mac(secret, `room:${id}.${end}`));
  const given = Buffer.from(sign);
  if (expected.length !== given.length || !timingSafeEqual(expected, given)) return 'bad';
  return parseInt(end, 36) * 1000 > now ? 'ok' : 'ended';
}

/** How two browsers find each other. Without a relay of our own (host empty) they only learn their public address from a free
 *  address service; with it, they also get a password for the relay, valid for six hours (coturn "use-auth-secret"). */
export function relay(secret: string, host: string, who: string, now = Date.now()): { urls: string | string[]; username?: string; credential?: string }[] {
  if (!host) return [{ urls: ['stun:stun.l.google.com:19302', 'stun:stun.cloudflare.com:3478'] }];
  const username = `${Math.floor(now / 1000) + 6 * 3600}:${who}`;
  return [
    { urls: `stun:${host}:3478` },
    { urls: [`turn:${host}:3478?transport=udp`, `turn:${host}:3478?transport=tcp`], username,
      credential: createHmac('sha1', secret).update(username).digest('base64') }
  ];
}

export function createCallsHandler(secret: string, relayHost: string, chatwootUrl: string, accountId: number,
  verify: typeof verifyChatwootUser = verifyChatwootUser) {
  const rooms = new Map<string, Map<string, Person>>();
  const json = (res: ServerResponse, status: number, body: unknown) => {
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' }).end(JSON.stringify(body));
  };
  const say = (person: Person, message: unknown) => person.res?.write(`data: ${JSON.stringify(message)}\n\n`);
  const header = (req: IncomingMessage, name: string) => {
    const v = req.headers[name];
    return Array.isArray(v) ? v[0] : v;
  };
  const leave = (room: string, person: Person) => {
    const people = rooms.get(room);
    if (people?.get(person.id) !== person) return;
    clearTimeout(person.leaving);
    people.delete(person.id);
    for (const other of people.values()) say(other, { t: 'leave', id: person.id });
    if (!people.size) rooms.delete(room);
  };
  const beat = setInterval(() => { for (const people of rooms.values()) for (const p of people.values()) p.res?.write(': \n\n'); }, 20_000);
  beat.unref();

  return async (req: IncomingMessage, res: ServerResponse): Promise<void> => {
    const url = new URL(req.url ?? '', 'http://bot');
    const route = url.pathname.slice(CALLS_PREFIX.length);
    if (!secret) return json(res, 503, { error: 'off' });

    if (req.method === 'POST' && route === 'new') {
      req.resume();
      const user = await verify(chatwootUrl, accountId, { token: header(req, 'x-cw-access-token'),
        client: header(req, 'x-cw-client'), uid: header(req, 'x-cw-uid') });
      return user ? json(res, 200, { room: newRoom(secret), name: user.name }) : json(res, 401, { error: 'sign_in' });
    }

    const room = url.searchParams.get('room') ?? '';
    const key = url.searchParams.get('key') ?? '';
    const state = roomState(secret, room);
    if (state !== 'ok' || !/^[\w-]{20,64}$/.test(key)) {
      req.resume();
      return json(res, state === 'ended' ? 410 : 404, { error: state === 'ended' ? 'ended' : 'bad' });
    }
    // the key stays between this browser and us; the others only see an id made from it
    const id = createHash('sha256').update(key).digest('base64url').slice(0, 12);
    const people = rooms.get(room) ?? new Map<string, Person>();

    if (req.method === 'GET' && route === 'check') return json(res, 200, { people: people.size, full: people.size >= MAX_PEOPLE });

    if (req.method === 'GET' && route === 'join') {
      const again = people.get(id);
      if (!again && (people.size >= MAX_PEOPLE || (!people.size && rooms.size >= MAX_ROOMS))) return json(res, 409, { error: 'full' });
      const name = (url.searchParams.get('name') ?? '').replace(/[\p{C}]/gu, '').trim().slice(0, 40);
      const person: Person = again ?? { id, name, staff: false, res: null };
      clearTimeout(person.leaving);
      person.name = name || person.name;
      person.res?.end();
      person.res = res;
      people.set(id, person);
      rooms.set(room, people);
      res.writeHead(200, { 'Content-Type': 'text/event-stream', 'Cache-Control': 'no-store', 'X-Accel-Buffering': 'no' });
      say(person, { t: 'hello', id, again: Boolean(again), ice: relay(secret, relayHost, id),
        people: [...people.values()].filter((p) => p !== person).map((p) => ({ id: p.id, name: p.name })) });
      if (!again) for (const other of people.values()) if (other !== person) say(other, { t: 'join', id, name: person.name });
      res.on('close', () => {
        if (person.res !== res) return;
        person.res = null;
        person.leaving = setTimeout(() => leave(room, person), GRACE_MS); // a short network cut is not a goodbye
        person.leaving.unref();
      });
      return;
    }

    const person = people.get(id);
    if (req.method === 'POST' && (route === 'send' || route === 'leave') && person) {
      if (route === 'leave') {
        req.resume();
        const open = person.res;
        leave(room, person);
        person.res = null;
        open?.end();
        return json(res, 200, {});
      }
      const chunks: Buffer[] = [];
      let size = 0;
      for await (const chunk of req) {
        size += (chunk as Buffer).length;
        if (size > MAX_MESSAGE) return json(res, 413, { error: 'large' });
        chunks.push(chunk as Buffer);
      }
      let message;
      try {
        message = JSON.parse(Buffer.concat(chunks).toString('utf8'));
      } catch {
        return json(res, 400, { error: 'json' });
      }
      for (const other of people.values()) {
        if (other !== person && (!message?.to || message.to === other.id)) say(other, { t: 'msg', from: id, d: message?.d });
      }
      return json(res, 200, {});
    }
    req.resume();
    return json(res, 404, { error: 'not found' });
  };
}
