// Website chat (Phase 16, owner 21 Dec 2026): every chat with "Hind Alomari" on example.com is copied into Chatwoot
// inbox "دردشة الموقع (نورة)" (an API inbox), so customer service can read the chats and take the ones handed to a person.
// The website server posts each event to POST /midyaf-bot/site-chat (header x-form-alert-key, same key as form alerts):
//   start: visitor gave name + mobile        → contact (found by mobile, else created) + conversation (pending = bot)
//   turn:  visitor message + Hind's answer  → incoming message + outgoing message signed by Agent Bot "هند العمري"
//   lead:  visitor asked for a person / sent a request → private note, label طلب-موظف, team "website & email", open
// Replies typed in Chatwoot do not reach the website visitor (the widget has no way back): staff call or WhatsApp them.
import { readFileSync, writeFileSync } from 'node:fs';
import { WEBSITE_LABELS } from './config.ts';

export interface SiteChatConfig {
  inboxId: number;
  /** Agent Bot "هند العمري": signs Hind's answers and owns the hand-off. */
  botToken: string;
  /** A user token (the tickets admin token): contacts, conversations, visitor messages. */
  adminToken: string;
  teamId: number;
  /** Owner, 21 Dec 2026: a visitor who asks Hind for a person goes to Noura Alsalem only (user 22), never to Khalid. */
  assigneeId: number;
  chatwootUrl: string;
  accountId: number;
  file: string;
}

export interface SiteChatEvent {
  event: 'start' | 'turn' | 'lead';
  chatId: string;
  name: string;
  phone: string;
  email: string;
  locale: string;
  pagePath: string;
  message: string;
  answer: string;
  kind: string;
  request: string;
}

export const SITE_CHAT_PATH = '/midyaf-bot/site-chat';
export const HANDOFF_LABEL = 'طلب-موظف';
const KEEP_MS = 14 * 24 * 3_600_000;
const KINDS: Record<string, string> = {
  booking: 'طلب حجز', corporate: 'طلب شركات', career: 'طلب توظيف', support: 'طلب التحدث مع موظف', complaint: 'شكوى',
  other: 'طلب'
};

/** Only known text fields, trimmed and capped; anything else is ignored. */
export function toSiteChatEvent(payload: any): SiteChatEvent | null {
  const f = (v: unknown, n = 1500) => (typeof v === 'string' ? v.replace(/\u0000/g, '').trim().slice(0, n) : '');
  const event = f(payload?.event);
  const chatId = f(payload?.chatId, 64);
  if (!['start', 'turn', 'lead'].includes(event) || !/^[A-Za-z0-9_-]{8,64}$/.test(chatId)) return null;
  return { event: event as SiteChatEvent['event'], chatId, name: f(payload?.name, 120), phone: f(payload?.phone, 40),
    email: f(payload?.email, 160), locale: f(payload?.locale, 5), pagePath: f(payload?.pagePath, 180),
    message: f(payload?.message, 2000), answer: f(payload?.answer, 6000), kind: f(payload?.kind, 40),
    request: f(payload?.request, 2000) };
}

/** Saudi mobiles to +9665…; other numbers keep their digits with a +. */
export function e164(phone: string): string {
  let d = phone.replace(/[^\d]/g, '');
  if (!d) return '';
  if (d.startsWith('00')) d = d.slice(2);
  if (d.startsWith('05') && d.length === 10) d = `966${d.slice(1)}`;
  else if (d.startsWith('5') && d.length === 9) d = `966${d}`;
  return d.length >= 8 && d.length <= 15 ? `+${d}` : '';
}

export class SiteChat {
  private map: Record<string, { id: number; at: number }> = {};
  private queue = new Map<string, Promise<unknown>>();

  private readonly cfg: SiteChatConfig;
  private readonly log: (m: string) => void;

  constructor(cfg: SiteChatConfig, log: (m: string) => void = console.log) {
    this.cfg = cfg;
    this.log = log;
    try { this.map = JSON.parse(readFileSync(cfg.file, 'utf8')); } catch { this.map = {}; }
  }

  get enabled(): boolean {
    return Boolean(this.cfg.inboxId && this.cfg.botToken && this.cfg.adminToken);
  }

  /** Events of one chat run one after another (a turn must not create a second conversation while start is running). */
  handle(e: SiteChatEvent): Promise<void> {
    const prev = this.queue.get(e.chatId) ?? Promise.resolve();
    const next = prev.catch(() => undefined).then(() => this.run(e));
    this.queue.set(e.chatId, next);
    void next.finally(() => { if (this.queue.get(e.chatId) === next) this.queue.delete(e.chatId); }).catch(() => undefined);
    return next;
  }

  private async run(e: SiteChatEvent): Promise<void> {
    const id = await this.conversation(e);
    if (e.event === 'turn') {
      if (e.message) await this.api('admin', 'POST', `/conversations/${id}/messages`, { content: e.message, message_type: 'incoming' });
      if (e.answer) await this.api('bot', 'POST', `/conversations/${id}/messages`, { content: e.answer, message_type: 'outgoing' });
    } else if (e.event === 'lead') {
      const lines = [`🙋 ${KINDS[e.kind] ?? KINDS.other} من دردشة الموقع`, e.name && `الاسم: ${e.name}`,
        e.phone && `الجوال: ${e.phone}`, e.email && `البريد: ${e.email}`, e.request && `الطلب: ${e.request}`,
        'الرد من هنا لا يصل للزائر: تواصل معه بالاتصال أو واتساب ٩٢٠٠.'].filter(Boolean).join('\n');
      await this.api('admin', 'POST', `/conversations/${id}/messages`, { content: lines, message_type: 'outgoing', private: true });
      const current = (await this.api('admin', 'GET', `/conversations/${id}/labels`))?.payload ?? [];
      await this.api('admin', 'POST', `/conversations/${id}/labels`, { labels: [...new Set([...current, HANDOFF_LABEL])] });
      // Noura first, then the team: Chatwoot keeps an assignee who is in the team, so team auto-assignment cannot pick Khalid.
      if (this.cfg.assigneeId > 0) await this.api('admin', 'POST', `/conversations/${id}/assignments`, { assignee_id: this.cfg.assigneeId });
      if (this.cfg.teamId > 0) await this.api('admin', 'POST', `/conversations/${id}/assignments`, { team_id: this.cfg.teamId });
      await this.api('bot', 'POST', `/conversations/${id}/toggle_status`, { status: 'open' });
    }
    this.log(`site chat ${e.chatId.slice(0, 8)}: ${e.event} → conversation ${id}`);
  }

  private async conversation(e: SiteChatEvent): Promise<number> {
    const known = this.map[e.chatId];
    if (known) { known.at = Date.now(); this.save(); return known.id; }
    const contactId = await this.contact(e);
    await this.api('admin', 'POST', `/contacts/${contactId}/contact_inboxes`, { inbox_id: this.cfg.inboxId, source_id: e.chatId })
      .catch(() => undefined); // already linked
    const created = await this.api('admin', 'POST', '/conversations', {
      inbox_id: this.cfg.inboxId, contact_id: contactId, source_id: e.chatId, status: 'pending',
      additional_attributes: { referer: e.pagePath ? `https://example.com${e.pagePath}` : 'https://example.com', language: e.locale }
    });
    const id = Number(created?.id);
    if (!id) throw new Error('Chatwoot did not return a conversation id');
    this.map[e.chatId] = { id, at: Date.now() };
    this.save();
    await this.api('admin', 'POST', `/conversations/${id}/labels`, { labels: [WEBSITE_LABELS.chat] });
    const where = e.pagePath ? ` من الصفحة ${e.pagePath}` : '';
    await this.api('admin', 'POST', `/conversations/${id}/messages`, {
      content: `بدأ الزائر محادثة مع نورة على الموقع${where}. تُنقل هنا رسائل الزائر وردود نورة.`, message_type: 'outgoing', private: true });
    return id;
  }

  private async contact(e: SiteChatEvent): Promise<number> {
    const phone = e164(e.phone);
    if (phone) {
      const found = await this.api('admin', 'GET', `/contacts/search?q=${encodeURIComponent(phone.slice(1))}&include_contacts=true`);
      const hit = (found?.payload ?? []).find((c: any) => c.phone_number === phone);
      if (hit?.id) return Number(hit.id);
    }
    const body: Record<string, string> = { name: e.name || 'زائر الموقع' };
    if (phone) body.phone_number = phone;
    if (e.email && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e.email)) body.email = e.email;
    const made = await this.api('admin', 'POST', '/contacts', body);
    const id = Number(made?.payload?.contact?.id ?? made?.payload?.id ?? made?.id);
    if (!id) throw new Error('Chatwoot did not return a contact id');
    return id;
  }

  private save(): void {
    const now = Date.now();
    for (const [k, v] of Object.entries(this.map)) if (now - v.at > KEEP_MS) delete this.map[k];
    try { writeFileSync(this.cfg.file, JSON.stringify(this.map)); } catch (error) { this.log(`site chat: cannot save state: ${String(error)}`); }
  }

  private async api(who: 'admin' | 'bot', method: string, path: string, body?: unknown): Promise<any> {
    const response = await fetch(`${this.cfg.chatwootUrl}/api/v1/accounts/${this.cfg.accountId}${path}`, {
      method,
      headers: { api_access_token: who === 'bot' ? this.cfg.botToken : this.cfg.adminToken, 'Content-Type': 'application/json',
        'X-Forwarded-Proto': 'https' },
      redirect: 'error',
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: AbortSignal.timeout(15_000)
    });
    if (!response.ok) throw new Error(`Chatwoot ${method} ${path.split('?')[0]} → HTTP ${response.status}`);
    const text = await response.text();
    return text ? JSON.parse(text) : null;
  }
}
