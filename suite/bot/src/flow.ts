// Pure menu logic: what the bot should do for a guest message or a reminder tick. No I/O here.
import type { Choice, Reminder, Rules, Slot } from './rules.ts';

/** What the bot remembers about a guest who has not chosen a branch yet. */
export interface MenuState {
  /** Typed replies that were not a branch. */
  misses: number;
  reminded: boolean;
  /** How many reminders went out. Missing = 1 when `reminded`, else 0 (states from before 27 Dec 2026). */
  sent?: number;
  /** When the last branch list was sent (ms). The reminder is due reminderMs after this. */
  lastListAt: number;
  /** The menu was restarted on a chat that is open/assigned (not the bot's own "pending" hold); keep answering it. */
  restarted?: boolean;
  /** When the first list was sent (ms). Missing on chats from before 27 Dec 2026: those are never passed on. */
  since?: number;
}

export type Decision =
  | { kind: 'sendList'; body: string; state: MenuState }
  | { kind: 'silent'; state: MenuState }
  | { kind: 'handoff'; branch: Choice };

export function normalizeText(text: string): string {
  return text
    .normalize('NFKC')
    .toLowerCase()
    .replace(/[ً-ٰٟـ]/g, '') // harakat + tatweel
    .replace(/[أإآٱ]/g, 'ا')
    .replace(/ڤ/g, 'ف')
    .replace(/ى/g, 'ي')
    .replace(/ة/g, 'ه')
    .replace(/[^\p{L}\p{N}]+/gu, ' ')
    .trim();
}

/** Names and words of the choices, prepared once for each version of the rules. */
interface Prepared { on: Choice[]; matches: Array<[string, Choice]>; mentions: Array<[string, Choice]>; restart: Set<string> }
const prepared = new WeakMap<Rules, Prepared>();

function prepare(rules: Rules): Prepared {
  let p = prepared.get(rules);
  if (!p) {
    const on = rules.choices.filter((c) => c.on);
    const names = (pick: (c: Choice) => string[]) => on.flatMap((c) => pick(c).map((name): [string, Choice] => [normalizeText(name), c])).filter(([n]) => n);
    p = { on,
      matches: [...names((c) => [c.title]), ...names((c) => [c.button]), ...names((c) => [c.key, ...c.aliases])],
      mentions: on.flatMap((c) => c.mentions.filter((m) => normalizeText(m)).flatMap(mentionForms).map((form): [string, Choice] => [` ${form} `, c])),
      restart: new Set(rules.again.words.map(normalizeText).filter(Boolean)) };
    prepared.set(rules, p);
  }
  return p;
}

/** The choices the guest sees, in order. */
export function choicesOf(rules: Rules): Choice[] {
  return prepare(rules).on;
}

/** The branch the guest chose: the list row title (how Chatwoot stores a list reply) or the branch name typed alone. */
export function matchBranch(text: string | null | undefined, rules: Rules): Choice | undefined {
  if (!text) return undefined;
  const normalized = normalizeText(text);
  return prepare(rules).matches.find(([name]) => name === normalized)?.[1];
}

/** A mention word plus the Arabic one-letter prefixes guests attach to it (ومرجان، بالفيروز، بالياسمين، للياسمين). */
function mentionForms(word: string): string[] {
  const w = normalizeText(word);
  if (!/^\p{Script=Arabic}/u.test(w)) return [w];
  const forms = ['', 'و', 'ب', 'ف', 'ل'].map((prefix) => prefix + w);
  // An administrator may write the word with or without «ال»; guests write both.
  const bare = w.startsWith('ال') ? w.slice(2) : w;
  forms.push(...['ال', 'وال', 'بال', 'فال', 'لل', 'ولل'].map((prefix) => prefix + bare));
  return forms;
}

/** The one branch a sentence names, e.g. "مرحبا، حابّ أستفسر عن الواحة الياسمين" from an ad's WhatsApp button.
 *  Undefined when no branch or more than one branch is named. */
export function mentionedBranch(text: string | null | undefined, rules: Rules): Choice | undefined {
  if (!text) return undefined;
  const padded = ` ${normalizeText(text)} `;
  const found = new Set(prepare(rules).mentions.filter(([form]) => padded.includes(form)).map(([, b]) => b));
  return found.size === 1 ? [...found][0] : undefined;
}

/** How a channel shows the menu. Chatwoot turns input_select into a WhatsApp list and into Messenger quick replies;
 *  Instagram and TikTok get plain text, so the branches go out as a numbered list. Unknown channel = WhatsApp list. */
export type MenuStyle = 'list' | 'buttons' | 'text';

export function menuStyle(channel: string | null | undefined): MenuStyle {
  if (!channel || channel === 'Channel::Whatsapp') return 'list';
  if (channel === 'Channel::FacebookPage') return 'buttons';
  return 'text';
}

/** The numbered menu for text-only channels: body, the branches 1..n (English digits), how to answer. */
export function textMenu(body: string, rules: Rules): string {
  return [body, '', ...choicesOf(rules).map((b, i) => `${i + 1}. ${b.title}`), '', rules.typeNumber].join('\n');
}

const DIGITS: Record<string, string> = { '٠': '0', '١': '1', '٢': '2', '٣': '3', '٤': '4', '٥': '5', '٦': '6', '٧': '7', '٨': '8', '٩': '9',
  '۰': '0', '۱': '1', '۲': '2', '۳': '3', '۴': '4', '۵': '5', '۶': '6', '۷': '7', '۸': '8', '۹': '9' };

/** A reply that is only a menu number (1-10, also Arabic-Indic digits), e.g. "2" or "٣." */
export function pickedNumber(text: string | null | undefined, rules: Rules): Choice | undefined {
  if (!text) return undefined;
  const ascii = text.trim().replace(/[٠-٩۰-۹]/g, (d) => DIGITS[d]).replace(/[.\-)\s]+$/u, '');
  if (!/^\d{1,2}$/.test(ascii)) return undefined;
  return choicesOf(rules)[Number(ascii) - 1];
}

/** Only guests still in the menu: Chatwoot keeps bot conversations "pending" until the bot hands off. */
export function isInMenu(conversation: { status: string; teamId: number | null }): boolean {
  return conversation.status === 'pending' && conversation.teamId === null;
}

/** The guest explicitly asked for the menu ("menu", "القائمة", "ابدأ", ...), alone or in a short message. */
export function isRestartKeyword(text: string | null | undefined, rules: Rules): boolean {
  if (!text) return false;
  const norm = normalizeText(text);
  if (!norm) return false;
  const words = prepare(rules).restart;
  if (words.has(norm)) return true;
  const tokens = norm.split(' ');
  if (tokens.length > 3) return false; // avoid matching "رجوع" etc. inside a real sentence
  return tokens.some((t) => words.has(t));
}

/** A new WhatsApp session: the chat has been idle at least gapMs. Unknown (never seen) is NOT treated as new,
 *  so turning this on does not restart conversations that are already being handled. */
export function sessionExpired(lastSeen: number | undefined, now: number, gapMs: number): boolean {
  return lastSeen !== undefined && now - lastSeen >= gapMs;
}

export function decideIncoming(text: string | null | undefined, state: MenuState | undefined, now: number, rules: Rules): Decision {
  // A bare number counts only after a menu was sent ("2" as a first message is more likely "2 guests").
  const branch = matchBranch(text, rules) ?? mentionedBranch(text, rules) ?? (state ? pickedNumber(text, rules) : undefined);
  if (branch) return { kind: 'handoff', branch };

  if (!state) return { kind: 'sendList', body: rules.welcome, state: { misses: 0, reminded: false, lastListAt: now, since: now } };

  const misses = state.misses + 1;
  if (misses === 1 && rules.unclear.on) return { kind: 'sendList', body: rules.unclear.text, state: { ...state, misses, lastListAt: now } };
  return { kind: 'silent', state: { ...state, misses } };
}

/** The next reminder of a guest who still has not chosen; its minutes count from the last menu that went out. */
export function reminderDue(state: MenuState, now: number, rules: Rules): Reminder | undefined {
  const next = rules.reminders.filter((r) => r.on)[remindersSent(state)];
  return next && now - state.lastListAt >= next.minutes * 60_000 ? next : undefined;
}

export function remindersSent(state: MenuState): number {
  return state.sent ?? (state.reminded ? 1 : 0);
}

/** No branch chosen noChoiceMs after the first list: a person takes over. */
export function noChoiceDue(state: MenuState, now: number, noChoiceMs: number): boolean {
  return state.since !== undefined && now - state.since >= noChoiceMs;
}

function minutes(hhmm: string): number {
  const [h, m] = hhmm.split(':').map(Number);
  return h * 60 + m;
}

const DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

/** True when no hours are set (24/7) or the time in timeZone is inside them. Hours past midnight belong to the day they began. */
export function isOpen(slot: Slot | null, now: Date, timeZone: string): boolean {
  if (!slot) return true;

  const parts = new Intl.DateTimeFormat('en-GB', { timeZone, weekday: 'short', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })
    .formatToParts(now);
  const part = (type: string) => parts.find((p) => p.type === type)?.value ?? '';
  const current = Number(part('hour')) * 60 + Number(part('minute'));
  const today = DAYS.indexOf(part('weekday'));
  const works = (day: number) => !slot.days || slot.days.includes((day + 7) % 7);
  const open = minutes(slot.open);
  const close = minutes(slot.close);
  if (open <= close) return works(today) && current >= open && current < close;
  return (works(today) && current >= open) || (works(today - 1) && current < close);
}
