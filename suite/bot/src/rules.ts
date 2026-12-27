// The rules of the menu bot that an administrator changes on the page «قواعد الرد الآلي» (/dashboard?bot=1, sb-bot.js):
// what the guest reads, the choices, the reminders, who takes a chat over, the ticket deadlines.
// Owner, 27 Dec 2026: "clients should enable/disable/change/edit/add/remove any of them easily without asking us".
// Nothing saved = exactly the built-in behaviour (config.ts + bot.env). Saved rules are used from the next message on, no restart.
import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import { BRANCHES, OUTSIDE_HOURS_LABEL, RESTART_KEYWORDS, TEXTS, type Config } from './config.ts';
import { TICKET_BRANCHES, TICKET_REFERRALS, type Referral, type TicketBranch } from './tickets.ts';

export interface Slot { open: string; close: string; /** 0 = Sunday … 6 = Saturday; missing = every day. */ days?: number[] }

export interface Choice {
  key: string;
  on: boolean;
  /** WhatsApp list row (Meta limit 24 characters). */
  title: string;
  /** Messenger quick reply, and WhatsApp button when the menu has at most three choices (Meta limit 20). */
  button: string;
  /** Chatwoot label of the chat; empty = none. */
  label: string;
  bookingUrl: string;
  /** Names that count only when typed alone; earlier titles are kept here, because old menus stay in the guests' phones. */
  aliases: string[];
  /** Words that mean this choice also inside a sentence. */
  mentions: string[];
  /** Who gets the chat: a person, or (personId 0) a team, where Chatwoot takes the members who are online in turn. */
  teamId: number;
  personId: number;
  /** null = always open. */
  hours: Slot | null;
}

export interface Reminder { on: boolean; /** after the last menu that was sent */ minutes: number; text: string }

export interface Rules {
  on: boolean;
  welcome: string;
  listButton: string;
  typeNumber: string;
  choices: Choice[];
  unclear: { on: boolean; text: string };
  reminders: Reminder[];
  noChoice: { on: boolean; minutes: number; personId: number; teamId: number; inboxIds: number[] };
  handoff: { on: boolean; text: string; busy: string; closed: string; closedLabel: string };
  again: { hours: number; words: string[] };
  silent: { staff: boolean; numbers: string[]; open: boolean };
  forms: { teamId: number };
  siteChat: { personId: number; teamId: number };
  tickets: { urgent: number; high: number; normal: number; summaryOn: boolean; summaryHour: number;
    /** The branches (or departments) a ticket can be about, and the people it can be sent to. */
    branches: TicketBranch[]; people: Referral[] };
  timeZone: string;
}

/** Marks inside the hand-off texts. */
export const NAME = '{name}';
export const LINK = '{link}';
export const MAX_CHOICES = 10; // WhatsApp list
export const MAX_REMINDERS = 5;
/** WhatsApp lets a business answer freely for 24 hours after the guest's last message; one hour is kept free. */
const LAST_MINUTE = 23 * 60;

export function fill(text: string, choice: Pick<Choice, 'title' | 'bookingUrl'>): string {
  const lines = choice.bookingUrl ? text.split('\n') : text.split('\n').filter((l) => !l.includes(LINK));
  return lines.join('\n').replaceAll(NAME, choice.title).replaceAll(LINK, choice.bookingUrl).trim();
}

export function defaultRules(c: Config, site: { personId: number } = { personId: 0 }): Rules {
  return {
    on: BRANCHES.length > 0, // nothing to choose from yet = the bot stays quiet
    welcome: TEXTS.welcome,
    listButton: TEXTS.listButton,
    typeNumber: TEXTS.typeNumber,
    choices: BRANCHES.map((b) => ({ key: b.key, on: true, title: b.title, button: b.button, label: b.label, bookingUrl: b.bookingUrl,
      aliases: [...b.aliases], mentions: [...b.mentions], teamId: c.teamIds[b.key], personId: 0, hours: c.hours[b.key] ?? null })),
    unclear: { on: true, text: TEXTS.sorry },
    reminders: [{ on: true, minutes: c.reminderMs / 60_000, text: TEXTS.reminder }],
    noChoice: { on: c.noChoice.assigneeId > 0, minutes: c.noChoice.ms / 60_000, personId: c.noChoice.assigneeId, teamId: 0, inboxIds: [...c.noChoice.inboxIds] },
    handoff: { on: true, text: TEXTS.handoff(NAME), busy: TEXTS.handoffBusy(NAME), closed: TEXTS.outsideHours(LINK), closedLabel: OUTSIDE_HOURS_LABEL },
    again: { hours: c.sessionGapMs / 3_600_000, words: [...RESTART_KEYWORDS] },
    silent: { staff: true, numbers: [], open: false },
    forms: { teamId: c.formAlert.teamId },
    siteChat: { personId: site.personId, teamId: c.formAlert.teamId },
    tickets: { urgent: 1, high: 4, normal: 24, summaryOn: true, summaryHour: c.tickets.summaryHour,
      branches: TICKET_BRANCHES.map((b) => ({ ...b, teamId: c.teamIds[b.key] })), people: TICKET_REFERRALS.map((p) => ({ ...p })) },
    timeZone: c.timeZone
  };
}

/** What is wrong, as a short code and the place; the page turns it into words. */
export class BadRules extends Error {
  readonly code: string;
  readonly at: string;
  constructor(code: string, at: string) { super(`${code} at ${at}`); this.code = code; this.at = at; }
}

const chars = (s: string) => [...s].length;

/** Reads what the page sent: only known fields, right types, inside the limits of WhatsApp and Messenger. */
export function parseRules(input: any, was: Rules): Rules {
  const text = (v: unknown, at: string, max: number, need = true): string => {
    const s = typeof v === 'string' ? v.replace(/\r\n?/g, '\n').replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, ' ').trim() : '';
    if (need && !s) throw new BadRules('empty', at);
    if (chars(s) > max) throw new BadRules('long', at);
    return s;
  };
  const line = (v: unknown, at: string, max: number, need = true) => text(typeof v === 'string' ? v.replace(/\s+/g, ' ') : v, at, max, need);
  const whole = (v: unknown, at: string, min: number, max: number): number => {
    const n = typeof v === 'number' ? v : typeof v === 'string' && v.trim() ? Number(v) : NaN;
    if (!Number.isInteger(n) || n < min || n > max) throw new BadRules('number', at);
    return n;
  };
  const id = (v: unknown, at: string) => whole(v ?? 0, at, 0, 2_147_483_647);
  const flag = (v: unknown) => v === true;
  const words = (v: unknown, at: string, most = 40): string[] => {
    if (!Array.isArray(v)) return [];
    const out = [...new Set(v.map((w) => line(w, at, 40, false)).filter(Boolean))];
    if (out.length > most) throw new BadRules('many', at);
    return out;
  };
  const time = (v: unknown, at: string): string => {
    if (typeof v !== 'string' || !/^([01]\d|2[0-3]):[0-5]\d$/.test(v)) throw new BadRules('time', at);
    return v;
  };
  const list = (v: unknown, at: string, max: number): any[] => {
    if (!Array.isArray(v)) throw new BadRules('empty', at);
    if (v.length > max) throw new BadRules('many', at);
    return v;
  };

  const keys = new Set<string>();
  const choices = list(input?.choices, 'choices', MAX_CHOICES).map((c, i): Choice => {
    const at = `choices.${i}`;
    const title = line(c?.title, `${at}.title`, 24);
    const button = line(c?.button, `${at}.button`, 20, false) || title;
    if (chars(button) > 20) throw new BadRules('button', `${at}.button`);
    let key = typeof c?.key === 'string' && /^[a-z0-9_-]{1,30}$/.test(c.key) ? c.key : '';
    for (let n = 1; !key || keys.has(key); n++) key = `c${n}`;
    keys.add(key);
    const label = line(c?.label, `${at}.label`, 60, false);
    if (label && !/^[\p{L}\p{N}][\p{L}\p{N}_-]*$/u.test(label)) throw new BadRules('label', `${at}.label`);
    const bookingUrl = line(c?.bookingUrl, `${at}.bookingUrl`, 400, false);
    if (bookingUrl && !/^https?:\/\/[^\s/]+\.[^\s]+$/i.test(bookingUrl)) throw new BadRules('link', `${at}.bookingUrl`);
    const personId = id(c?.personId, `${at}.who`);
    const teamId = personId ? 0 : id(c?.teamId, `${at}.who`);
    if (c?.on === true && !personId && !teamId) throw new BadRules('who', `${at}.who`);
    let hours: Slot | null = null;
    if (c?.hours) {
      hours = { open: time(c.hours.open, `${at}.hours`), close: time(c.hours.close, `${at}.hours`) };
      if (hours.open === hours.close) throw new BadRules('time', `${at}.hours`);
      const days = Array.isArray(c.hours.days) ? [...new Set<number>(c.hours.days.map((d: unknown) => whole(d, `${at}.hours`, 0, 6)))].sort() : [];
      if (Array.isArray(c.hours.days) && !days.length) throw new BadRules('days', `${at}.hours`);
      if (days.length && days.length < 7) hours.days = days;
    }
    return { key, on: flag(c?.on), title, button, label, bookingUrl, aliases: words(c?.aliases, `${at}.aliases`), mentions: words(c?.mentions, `${at}.mentions`), teamId, personId, hours };
  });
  for (const part of ['title', 'button'] as const) {
    const seen = new Map<string, number>();
    choices.forEach((c, i) => {
      if (!c.on) return;
      const name = c[part].toLowerCase();
      if (seen.has(name)) throw new BadRules('same', `choices.${i}.${part}`);
      seen.set(name, i);
    });
  }
  // A choice that got a new name: menus sent earlier still show the old one, so the old name keeps working.
  for (const c of choices) {
    const old = was.choices.find((o) => o.key === c.key);
    for (const name of old ? [old.title, old.button] : []) {
      if (name !== c.title && name !== c.button && !c.aliases.includes(name) && !choices.some((o) => o !== c && (o.title === name || o.button === name))) {
        c.aliases = [...c.aliases, name].slice(-40);
      }
    }
  }

  const reminders = list(input?.reminders, 'reminders', MAX_REMINDERS).map((r, i): Reminder => ({
    on: flag(r?.on), minutes: whole(r?.minutes, `reminders.${i}.minutes`, 1, LAST_MINUTE), text: text(r?.text, `reminders.${i}.text`, 1000) }));
  if (reminders.filter((r) => r.on).reduce((sum, r) => sum + r.minutes, 0) > LAST_MINUTE) throw new BadRules('day', `reminders.${reminders.length - 1}.minutes`);

  const n = input?.noChoice;
  const personId = id(n?.personId, 'noChoice.who');
  const noChoice = { on: flag(n?.on), minutes: whole(n?.minutes, 'noChoice.minutes', 1, LAST_MINUTE), personId, teamId: personId ? 0 : id(n?.teamId, 'noChoice.who'),
    inboxIds: [...new Set(list(n?.inboxIds ?? [], 'noChoice.inboxes', 50).map((x) => whole(x, 'noChoice.inboxes', 1, 2_147_483_647)))] };
  if (noChoice.on && !noChoice.personId && !noChoice.teamId) throw new BadRules('who', 'noChoice.who');
  if (noChoice.on && !noChoice.inboxIds.length) throw new BadRules('inboxes', 'noChoice.inboxes');

  const closedLabel = line(input?.handoff?.closedLabel, 'handoff.closedLabel', 60, false);
  if (closedLabel && !/^[\p{L}\p{N}][\p{L}\p{N}_-]*$/u.test(closedLabel)) throw new BadRules('label', 'handoff.closedLabel');
  const numbers = words(input?.silent?.numbers, 'silent.numbers', 100).map((p) => {
    let d = p.replace(/\D/g, '').replace(/^00/, '');
    if (/^05\d{8}$/.test(d)) d = `966${d.slice(1)}`;
    if (!/^\d{8,15}$/.test(d)) throw new BadRules('phone', 'silent.numbers');
    return d;
  });
  const timeZone = line(input?.timeZone, 'timeZone', 60);
  try { new Intl.DateTimeFormat('en', { timeZone }); } catch { throw new BadRules('zone', 'timeZone'); }

  const taken = new Set<string>();
  const ticketBranches = list(input?.tickets?.branches, 'tickets.branches', 60).map((b, i): TicketBranch => {
    const at = `tickets.branches.${i}`;
    let key = typeof b?.key === 'string' && /^[a-z0-9_-]{1,30}$/.test(b.key) ? b.key : '';
    for (let n = 1; !key || taken.has(key); n++) key = `b${n}`;
    taken.add(key);
    const name = line(b?.name, `${at}.name`, 60);
    const label = line(b?.label, `${at}.label`, 60, false);
    if (label && !/^[\p{L}\p{N}][\p{L}\p{N}_-]*$/u.test(label)) throw new BadRules('label', `${at}.label`);
    const teamId = id(b?.teamId, `${at}.who`);
    if (!teamId) throw new BadRules('who', `${at}.who`);
    return { key, name, label, en: line(b?.en, `${at}.en`, 60, false) || name, teamId };
  });
  if (!ticketBranches.length) throw new BadRules('empty', 'tickets.branches');
  ticketBranches.forEach((b, i) => { if (ticketBranches.findIndex((o) => o.name === b.name) !== i) throw new BadRules('same', `tickets.branches.${i}.name`); });
  const people = list(input?.tickets?.people, 'tickets.people', 60).map((p): Referral => {
    const name = line(p?.name, 'tickets.people', 100);
    return { id: whole(p?.id, 'tickets.people', 1, 2_147_483_647), name, ar: line(p?.ar, 'tickets.people', 100, false) || name };
  }).filter((p, i, all) => all.findIndex((o) => o.id === p.id) === i);
  if (!people.length) throw new BadRules('empty', 'tickets.people');

  const sitePerson = id(input?.siteChat?.personId, 'siteChat.who');
  const rules: Rules = {
    on: flag(input?.on),
    welcome: text(input?.welcome, 'welcome', 1000),
    listButton: line(input?.listButton, 'listButton', 20),
    typeNumber: line(input?.typeNumber, 'typeNumber', 200),
    choices,
    unclear: { on: flag(input?.unclear?.on), text: text(input?.unclear?.text, 'unclear.text', 1000) },
    reminders,
    noChoice,
    handoff: { on: flag(input?.handoff?.on), text: text(input?.handoff?.text, 'handoff.text', 1000), busy: text(input?.handoff?.busy, 'handoff.busy', 1000),
      closed: text(input?.handoff?.closed, 'handoff.closed', 1000), closedLabel },
    again: { hours: whole(input?.again?.hours, 'again.hours', 1, 24 * 30), words: words(input?.again?.words, 'again.words') },
    silent: { staff: flag(input?.silent?.staff), numbers: [...new Set(numbers)], open: flag(input?.silent?.open) },
    forms: { teamId: id(input?.forms?.teamId, 'forms.who') },
    siteChat: { personId: sitePerson, teamId: id(input?.siteChat?.teamId, 'siteChat.who') },
    tickets: { urgent: whole(input?.tickets?.urgent, 'tickets.urgent', 1, 720), high: whole(input?.tickets?.high, 'tickets.high', 1, 720),
      normal: whole(input?.tickets?.normal, 'tickets.normal', 1, 720), summaryOn: flag(input?.tickets?.summaryOn), summaryHour: whole(input?.tickets?.summaryHour, 'tickets.summaryHour', 0, 23),
      branches: ticketBranches, people },
    timeZone
  };
  if (rules.on && !choices.some((c) => c.on)) throw new BadRules('nochoices', 'choices');
  return rules;
}

export interface Change { at: number; by: string; what: string[] }
interface Saved { rev: number; rules: Rules | null; log: Change[] }

/** The saved rules: a small JSON file next to the bot's other files (same volume, so in the nightly backup). file = null: memory only (tests). */
export class RulesStore {
  readonly defaults: Rules;
  private readonly file: string | null;
  private saved: Saved = { rev: 0, rules: null, log: [] };

  constructor(file: string | null, defaults: Rules, log: (m: string) => void = console.log) {
    this.file = file;
    this.defaults = defaults;
    if (!file) return;
    let raw: string;
    try { raw = readFileSync(file, 'utf8'); } catch { return; } // nothing saved yet
    try {
      const data = JSON.parse(raw) as Saved;
      // Fields added after the file was written take their built-in value.
      const rules = data.rules ? parseRules(merge(defaults, data.rules), defaults) : null;
      this.saved = { rev: Number(data.rev) || 0, rules, log: Array.isArray(data.log) ? data.log : [] };
    } catch (error) {
      log(`rules file not used, built-in rules apply: ${String(error)}`);
      try { writeFileSync(`${file}.broken`, raw); } catch { /* only a copy for us */ }
    }
  }

  get now(): Rules { return this.saved.rules ?? this.defaults; }
  get rev(): number { return this.saved.rev; }
  get own(): boolean { return this.saved.rules !== null; }
  get log(): Change[] { return this.saved.log; }

  save(input: unknown, by: string, at: number = Date.now()): Rules {
    const next = parseRules(input, this.now);
    return this.put(next, by, at);
  }

  reset(by: string, at: number = Date.now()): Rules {
    this.write({ rev: this.saved.rev + 1, rules: null, log: [{ at, by, what: ['reset'] }, ...this.saved.log].slice(0, 30) });
    return this.now;
  }

  private put(next: Rules, by: string, at: number): Rules {
    const before = this.now as unknown as Record<string, unknown>;
    const what = Object.entries(next).filter(([k, v]) => JSON.stringify(v) !== JSON.stringify(before[k])).map(([k]) => k);
    if (!what.length) return this.now;
    this.write({ rev: this.saved.rev + 1, rules: next, log: [{ at, by, what }, ...this.saved.log].slice(0, 30) });
    return next;
  }

  private write(next: Saved): void {
    if (this.file) {
      mkdirSync(dirname(this.file), { recursive: true });
      writeFileSync(`${this.file}.tmp`, JSON.stringify(next), { mode: 0o600 });
      renameSync(`${this.file}.tmp`, this.file);
    }
    this.saved = next; // only after the file is safe
  }
}

/** Another company: its own first rules (a part of them is enough) from a file, in place of the built-in ones. */
export function withFirstRules(defaults: Rules, file: string | undefined, told?: unknown): Rules {
  const first = file ? JSON.parse(readFileSync(file, 'utf8')) : told;
  return first ? parseRules(merge(defaults, first), defaults) : defaults;
}

function merge(base: any, own: any): any {
  if (own === undefined) return base;
  if (Array.isArray(base) || base === null || typeof base !== 'object' || typeof own !== 'object' || own === null) return own;
  return Object.fromEntries([...new Set([...Object.keys(base), ...Object.keys(own)])].map((k) => [k, merge(base[k], own[k])]));
}
