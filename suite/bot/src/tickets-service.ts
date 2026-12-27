// Creates tickets in Chatwoot, follows their deadlines and status, and sends the WhatsApp alerts.
import type { BranchKey } from './config.ts';
import { bidiLine, hasArabic, ltr, rtl } from './bidi.ts';
import {
  CATEGORIES, DEFAULT_ROLES, OTAS, PRIORITIES, ROLES, TICKET_BRANCHES, TICKET_LABEL, TICKET_REFERRALS, arabicName, hoursAr, referral,
  riyadhDayAndHour, riyadhTime, templateText, type NewTicketInput, type Referral, type RoleKey, type Ticket, type TicketBranch, type TicketStore
} from './tickets.ts';

/** WhatsApp templates (ar, account 1523544236288961), every line starts in Arabic so WhatsApp shows it right-to-left
 *  (owner, 25 Nov 2026): header «تذكرة جديدة رقم T-0012», Arabic body with bold labels, sender («المرسل») and responsible
 *  («المسؤول») lines, footer «الواحة · نظام التذاكر الداخلية». */
export const TEMPLATES = {
  new: 'midyaf_ticket_new_v4',
  overdue: 'midyaf_ticket_overdue_v3',
  closed: 'midyaf_ticket_resolved',
  summary: 'midyaf_tickets_summary'
} as const;

/** Markdown for Chatwoot (web, app) and the transcript e-mail: lines inside a block end with a hard break (two spaces),
 *  blocks are paragraphs. Each line keeps its own direction (Arabic RTL, English LTR). */
const RLM = '\u200f';

/** One line of an Arabic message, always a right-to-left paragraph; English-only lines too (kept LTR inside). */
function rtlLine(l: string): string {
  return hasArabic(l) ? bidiLine(l) : `${RLM}${ltr(l)}`;
}

export function markdownBlocks(blocks: string[][], bidi = true): string {
  const line = (l: string) => {
    if (!bidi) return l;
    // A whole bold line keeps ** outside the direction marks, so the bold also closes after Arabic punctuation (؟ ، .).
    const bold = /^\*\*(.+)\*\*$/.exec(l);
    return bold && !bold[1].includes('**') ? `**${rtlLine(bold[1])}**` : rtlLine(l);
  };
  return blocks.filter((b) => b.length > 0).map((b) => b.map(line).join('  \n')).join('\n\n');
}

/** Free text typed by staff: one line per line, with a leading Markdown marker (#, >, -, *, 1.) shown as typed. */
export function plainLines(text: string): string[] {
  return text.split(/\r?\n/).map((l) => l.trim()).filter(Boolean).map((l) => l.replace(/^([#>*+-]|\d+[.)])(?=\s|$)/, '\\$1'));
}

export interface TicketsConfig {
  chatwootUrl: string;
  accountId: number;
  inboxId: number;
  adminToken: string;
  adminIds: number[];
  teamIds: Record<BranchKey, number>;
  publicUrl: string;
  waToken: string;
  waPhoneId: string;
  graphUrl: string;
  summaryHour: number;
  /** Deadlines in hours and the morning summary, set on the page «قواعد الرد الآلي». Missing = built-in. */
  rules?: () => { urgent: number; high: number; normal: number; summaryOn: boolean; summaryHour: number; branches?: TicketBranch[]; people?: Referral[] };
  /** Extra user id → job overrides from bot.env TICKET_ROLES (e.g. new accountants). */
  roles?: Record<string, string>;
}

export interface StaffUser {
  id: number;
  name: string;
  role: string;
}

/** Signed-in Chatwoot user, from the tokens Chatwoot gave the tickets page at sign-in. */
export async function verifyChatwootUser(chatwootUrl: string, accountId: number,
  auth: { token?: string; client?: string; uid?: string }): Promise<StaffUser | null> {
  if (!auth.token || !auth.client || !auth.uid) return null;
  const response = await fetch(`${chatwootUrl}/api/v1/profile`, {
    headers: { 'access-token': auth.token, client: auth.client, uid: auth.uid, 'token-type': 'Bearer',
      'X-Forwarded-Proto': 'https' },
    redirect: 'error',
    signal: AbortSignal.timeout(10_000)
  });
  if (!response.ok) return null;
  const profile = await response.json() as any;
  const account = (profile?.accounts ?? []).find((a: any) => Number(a.id) === accountId);
  if (!account || !profile?.id) return null;
  return { id: Number(profile.id), name: String(profile.available_name || profile.name || ''), role: String(account.role) };
}

type Log = (message: string) => void;

export class TicketService {
  private readonly cfg: TicketsConfig;
  private readonly store: TicketStore;
  private readonly log: Log;
  private readonly now: () => number;
  private teamCache = new Map<number, { at: number; ids: number[] }>();
  private busy = false;

  constructor(cfg: TicketsConfig, store: TicketStore, log: Log = console.log, now: () => number = Date.now) {
    this.cfg = cfg;
    this.store = store;
    this.log = log;
    this.now = now;
  }

  /** Deadlines for new tickets; a ticket keeps the one it was opened with. */
  hoursNow(): Record<keyof typeof PRIORITIES, number> {
    const r = this.cfg.rules?.();
    return { urgent: r?.urgent ?? PRIORITIES.urgent.hours, high: r?.high ?? PRIORITIES.high.hours, normal: r?.normal ?? PRIORITIES.normal.hours };
  }

  get enabled(): boolean {
    return Boolean(this.cfg.adminToken && this.cfg.inboxId);
  }

  private async api(method: string, path: string, body?: unknown): Promise<any> {
    const isForm = body instanceof FormData;
    const response = await fetch(`${this.cfg.chatwootUrl}/api/v1/accounts/${this.cfg.accountId}${path}`, {
      method,
      headers: { api_access_token: this.cfg.adminToken, 'X-Forwarded-Proto': 'https',
        ...(isForm || body === undefined ? {} : { 'Content-Type': 'application/json' }) },
      redirect: 'error',
      body: body === undefined ? undefined : isForm ? body : JSON.stringify(body),
      signal: AbortSignal.timeout(20_000)
    });
    const text = await response.text();
    if (!response.ok) throw new Error(`Chatwoot ${method} ${path.split('?')[0]} → HTTP ${response.status} ${text.slice(0, 200)}`);
    return text ? JSON.parse(text) : null;
  }

  async teamMemberIds(teamId: number): Promise<number[]> {
    const cached = this.teamCache.get(teamId);
    if (cached && this.now() - cached.at < 10 * 60_000) return cached.ids;
    const members = await this.api('GET', `/teams/${teamId}/team_members`);
    const ids = (Array.isArray(members) ? members : members?.payload ?? []).map((m: any) => Number(m.id)).filter(Boolean);
    this.teamCache.set(teamId, { at: this.now(), ids });
    return ids;
  }

  /** The sender's job: bot.env TICKET_ROLES, then the owner's list, else reception. */
  roleOf(userId: number): RoleKey {
    const override = this.cfg.roles?.[String(userId)];
    if (override && override in ROLES) return override as RoleKey;
    return DEFAULT_ROLES[userId] ?? 'reception';
  }

  /** The branches and the people a ticket can go to, as the administrators set them. */
  lists(): { branches: TicketBranch[]; people: Referral[] } {
    const rules = this.cfg.rules?.();
    return { branches: rules?.branches ?? TICKET_BRANCHES.map((b) => ({ ...b, teamId: this.cfg.teamIds[b.key] })), people: rules?.people ?? TICKET_REFERRALS };
  }

  /** A ticket keeps its branch when that branch was taken off the list later. */
  private branchOf(ticket: Ticket): TicketBranch {
    return this.lists().branches.find((b) => b.key === ticket.branch) ?? { key: ticket.branch, name: ticket.branchName ?? ticket.branch,
      en: ticket.branchName ?? ticket.branch, label: '', teamId: ticket.teamId ?? 0 };
  }

  /** Branches a person may open tickets for: their branch team(s); admins may pick any branch. */
  async branchesFor(user: StaffUser): Promise<string[]> {
    if (user.role === 'administrator' || this.cfg.adminIds.includes(user.id)) return this.lists().branches.map((b) => b.key);
    const result: string[] = [];
    for (const b of this.lists().branches) {
      if ((await this.teamMemberIds(b.teamId)).includes(user.id)) result.push(b.key);
    }
    return result;
  }

  /** One Chatwoot contact per employee in the tickets inbox, so their ticket text shows under their own name. */
  private async contactFor(user: StaffUser): Promise<{ contactId: number; sourceId: string }> {
    const known = this.store.staff(user.id);
    if (known.contactId && known.sourceId) return { contactId: known.contactId, sourceId: known.sourceId };
    const identifier = `staff-${user.id}`;
    let contactId: number | undefined;
    let sourceId: string | undefined;
    try {
      const created = await this.api('POST', '/contacts', { name: user.name, identifier, inbox_id: this.cfg.inboxId });
      const payload = created?.payload ?? created;
      contactId = Number(payload?.contact?.id ?? payload?.id);
      sourceId = payload?.contact_inbox?.source_id ?? payload?.contact?.contact_inboxes?.[0]?.source_id;
    } catch (error) {
      const found = await this.api('GET', `/contacts/search?q=${encodeURIComponent(identifier)}`);
      contactId = Number((found?.payload ?? []).find((c: any) => c.identifier === identifier)?.id);
      if (!contactId) throw error;
    }
    if (!sourceId) {
      const ci = await this.api('POST', `/contacts/${contactId}/contact_inboxes`, { inbox_id: this.cfg.inboxId });
      sourceId = ci?.source_id ?? ci?.payload?.source_id;
    }
    if (!contactId || !sourceId) throw new Error('could not prepare the employee contact');
    this.store.setStaff(user.id, { contactId, sourceId });
    return { contactId, sourceId };
  }

  private conversationUrl(id: number): string {
    return `${this.cfg.publicUrl}/app/accounts/${this.cfg.accountId}/conversations/${id}`;
  }

  async createTicket(user: StaffUser, input: NewTicketInput): Promise<{ no: string; conversationId: number; url: string; people: number; whatsapp: number }> {
    const { branches, people: responsibles } = this.lists();
    const branch = branches.find((b) => b.key === input.branch)!;
    const roleKey = this.roleOf(user.id);
    const role = ROLES[roleKey];
    const category = CATEGORIES[input.category];
    const ota = input.ota ? OTAS[input.ota] : '';
    const prio = { ...PRIORITIES[input.priority], hours: this.hoursNow()[input.priority] };
    const responsible = referral(input.refer, responsibles);
    const createdAt = this.now();
    const dueAt = createdAt + prio.hours * 3_600_000;
    const { contactId, sourceId } = await this.contactFor(user);
    const no = this.store.nextNumber();
    const attributes = { ticket_number: no, ticket_branch: branch.name, ticket_role: role.name, ticket_category: category.name,
      ticket_ota: ota || 'لا يوجد', ticket_reservation: input.reservation ?? '', ticket_due: riyadhTime(dueAt),
      ticket_subject: input.subject };

    const conversation = await this.api('POST', '/conversations', {
      source_id: sourceId, inbox_id: this.cfg.inboxId, contact_id: contactId, status: 'open', custom_attributes: attributes
    });
    const id = Number(conversation?.id);
    if (!id) throw new Error('Chatwoot did not return a conversation id');

    // Who follows the ticket: the whole branch team, the admins, and the person who opened it.
    const teamId = branch.teamId;
    const branchIds = await this.teamMemberIds(teamId);
    // Only members of the ticket inbox can follow: Chatwoot refuses the whole list if one person has no access to it
    // (22 Dec 2026: one such team member left 11 tickets without their text).
    const wanted = [...new Set([...branchIds, ...this.cfg.adminIds, user.id, responsible.id])];
    const members = await this.inboxMemberIds();
    const people = members.length ? wanted.filter((p) => members.includes(p)) : wanted;

    // Team first (Chatwoot clears the assignee when the team changes), then the person the sender chose as the assignee.
    await this.api('POST', `/conversations/${id}/assignments`, { team_id: teamId });
    await this.api('POST', `/conversations/${id}/assignments`, { assignee_id: responsible.id });
    await this.api('PATCH', `/conversations/${id}`, { priority: prio.chatwoot });
    await this.api('POST', `/conversations/${id}/custom_attributes`, { custom_attributes: attributes });
    // Labels for Chatwoot reports: branch, the sender's department, the category.
    await this.api('POST', `/conversations/${id}/labels`, { labels: [...new Set([TICKET_LABEL, branch.label, role.label, category.label].filter(Boolean))] });
    // Followers are a side matter: a failure here must never stop the employee's text from being posted.
    try {
      await this.api('POST', `/conversations/${id}/participants`, { user_ids: people });
    } catch (error) {
      this.log(`ticket ${no}: followers not added: ${error instanceof Error ? error.message : String(error)}`);
    }

    const deadline = `${prio.name} (المهلة ${hoursAr(prio.hours)})`;
    // WhatsApp alerts and the Arabic facts carry Arabic values (owner, 5 Dec 2026); the English staff card keeps English.
    const sender = arabicName(user.id, user.name);
    const recipients = people.filter((p) => p !== user.id);
    const sent = await this.sendTemplate(recipients, TEMPLATES.new, no,
      [branch.name, deadline, input.subject, sender, role.name, responsible.ar], id);

    // The request itself, as the employee's own message (participants get the app notification; the CEO gets it by e-mail).
    // 100% right-to-left (owner, 25 Nov 2026): Arabic title «تذكرة جديدة (T-0012)», then the facts, then the employee's text.
    const facts = [
      `**الفرع:** ${branch.name}`,
      `**المرسل:** ${sender}`,
      `**القسم:** ${role.name}`,
      `**المسؤول:** ${responsible.ar}`,
      `**الأولوية:** ${deadline}`,
      `**الموعد النهائي:** ${riyadhTime(dueAt)} (توقيت الرياض)`,
      `**التصنيف:** ${category.name}`,
      ...(ota ? [`**منصة الحجز:** ${ota}`] : []),
      ...(input.reservation ? [`**رقم الحجز:** ${input.reservation}`] : [])
    ];
    const content = markdownBlocks([
      [`**تذكرة جديدة (${no})**`, `**${input.subject.replace(/\*/g, '')}**`],
      facts,
      ['**المفترض أن يحدث:**', ...plainLines(input.expected)],
      ['**ما حدث فعلًا:**', ...plainLines(input.actual)],
      ...(input.details ? [['**تفاصيل إضافية:**', ...plainLines(input.details)]] : [])
    ]);
    const form = new FormData();
    form.append('content', content);
    form.append('message_type', 'incoming');
    for (const photo of input.photos) {
      form.append('attachments[]', new Blob([new Uint8Array(photo.data)], { type: photo.type }), photo.name);
    }
    await this.api('POST', `/conversations/${id}/messages`, form);

    // Staff card (private note) in English; Arabic names kept right-to-left inside it.
    const named = (name: string) => (hasArabic(name) ? rtl(name) : name);
    await this.note(id, markdownBlocks([
      [`**🎫 Ticket ${no}**`],
      [
        `**Branch:** ${branch.en}`,
        `**Sender:** ${named(user.name)} (${role.en})`,
        `**Responsible:** ${responsible.name}`,
        `**Priority:** ${prio.en} · deadline ${prio.hours} h`,
        `**Due:** ${riyadhTime(dueAt)} (Riyadh time)`,
        `**Category:** ${category.en}`,
        ...(ota ? [`**Travel site:** ${ota}`] : []),
        ...(input.reservation ? [`**Reservation:** ${named(input.reservation)}`] : [])
      ],
      [`**Followers:** ${people.length} (branch team + admins) · WhatsApp alert sent to ${sent}`]
    ], false));

    const ticket: Ticket = { no, conversationId: id, branch: input.branch, role: roleKey, category: input.category,
      ota: input.ota, reservation: input.reservation,
      priority: input.priority, subject: input.subject, requesterId: user.id, requesterName: user.name, responsibleId: responsible.id, responsibleName: responsible.ar,
      branchName: branch.name, teamId: branch.teamId,
      createdAt, dueAt, lateAlerted: false, escalated: false, closedNotified: false };
    this.store.putTicket(ticket);

    this.log(`ticket ${no}: conversation ${id}, ${branch.key}, ${roleKey}, ${input.category}, ${input.priority}, to ${responsible.id}, ${people.length} followers, ${sent} WhatsApp`);
    return { no, conversationId: id, url: this.conversationUrl(id), people: people.length, whatsapp: sent };
  }

  private async note(id: number, content: string): Promise<void> {
    await this.api('POST', `/conversations/${id}/messages`, { content, message_type: 'outgoing', private: true });
  }

  /** WhatsApp template from 8000 to each person with a saved number. Returns how many were accepted by Meta. */
  private async inboxMemberIds(): Promise<number[]> {
    try {
      const members = await this.api('GET', `/inbox_members/${this.cfg.inboxId}`);
      return (Array.isArray(members) ? members : members?.payload ?? []).map((m: any) => Number(m.id)).filter(Boolean);
    } catch (error) {
      this.log(`tickets: inbox members: ${error instanceof Error ? error.message : String(error)}`);
      return [];
    }
  }

  async sendTemplate(userIds: number[], name: string, header: string | null, params: string[], conversationId?: number): Promise<number> {
    if (!this.cfg.waToken || !this.cfg.waPhoneId) return 0;
    const phones = [...new Set(userIds.map((u) => this.store.phoneOf(u)).filter((p): p is string => Boolean(p)))];
    let ok = 0;
    for (const to of phones) {
      const components: any[] = [];
      if (header) components.push({ type: 'header', parameters: [{ type: 'text', text: templateText(header, 40) }] });
      components.push({ type: 'body', parameters: params.map((p) => ({ type: 'text', text: templateText(p) })) });
      if (conversationId) {
        components.push({ type: 'button', sub_type: 'url', index: '0', parameters: [{ type: 'text', text: String(conversationId) }] });
      }
      try {
        const response = await fetch(`${this.cfg.graphUrl}/${this.cfg.waPhoneId}/messages`, {
          method: 'POST',
          headers: { Authorization: `Bearer ${this.cfg.waToken}`, 'Content-Type': 'application/json' },
          body: JSON.stringify({ messaging_product: 'whatsapp', to, type: 'template',
            template: { name, language: { code: 'ar' }, components } }),
          signal: AbortSignal.timeout(15_000)
        });
        if (response.ok) ok += 1;
        else this.log(`whatsapp ${name} to …${to.slice(-4)}: HTTP ${response.status} ${(await response.text()).slice(0, 200)}`);
      } catch (error) {
        this.log(`whatsapp ${name} to …${to.slice(-4)}: ${String(error)}`);
      }
    }
    return ok;
  }

  /** Every minute: closed tickets → requester; deadline → branch; twice the deadline → admins; morning summary. */
  async tick(): Promise<void> {
    if (!this.enabled || this.busy) return;
    this.busy = true;
    try {
      const now = this.now();
      this.store.prune(now);
      for (const ticket of this.store.tickets()) {
        if (ticket.closedNotified && ticket.closedAt && now - ticket.closedAt > 7 * 24 * 3_600_000) continue;
        try {
          await this.follow(ticket, now);
        } catch (error) {
          this.log(`ticket ${ticket.no}: ${error instanceof Error ? error.message : String(error)}`);
        }
      }
      await this.summary(now);
    } finally {
      this.busy = false;
    }
  }

  private async follow(ticket: Ticket, now: number): Promise<void> {
    const conv = await this.api('GET', `/conversations/${ticket.conversationId}`);
    const status = String(conv?.status);
    const branch = this.branchOf(ticket);
    const prio = { ...PRIORITIES[ticket.priority], hours: Math.round((ticket.dueAt - ticket.createdAt) / 3_600_000) };
    const people = [arabicName(ticket.requesterId, ticket.requesterName), ticket.responsibleName ?? referral(ticket.responsibleId, this.lists().people).ar];

    if (status === 'resolved') {
      if (!ticket.closedNotified) {
        // Closing goes to the same people as the opening alert: branch team, admins and the requester (owner, 12 Dec 2026).
        const branchIds = await this.teamMemberIds(branch.teamId);
        const recipients = [...new Set([...branchIds, ...this.cfg.adminIds, ticket.requesterId])];
        const sent = await this.sendTemplate(recipients, TEMPLATES.closed, ticket.no,
          [branch.name, ticket.subject, ...people], ticket.conversationId);
        this.store.putTicket({ ...ticket, closedNotified: true, closedAt: now });
        this.log(`ticket ${ticket.no}: resolved, closing WhatsApp sent to ${sent} of ${recipients.length} people`);
      }
      return;
    }
    if (ticket.closedNotified) {
      ticket = { ...ticket, closedNotified: false, closedAt: undefined }; // reopened
      this.store.putTicket(ticket);
    }
    if (status === 'snoozed') return;

    if (!ticket.lateAlerted && now >= ticket.dueAt) {
      const ids = await this.teamMemberIds(branch.teamId);
      const sent = await this.sendTemplate(ids, TEMPLATES.overdue, ticket.no,
        [`انتهت المهلة (${hoursAr(prio.hours)}) ولم تُغلق بعد`, branch.name, ticket.subject, ...people], ticket.conversationId);
      this.store.putTicket(ticket = { ...ticket, lateAlerted: true });
      await this.note(ticket.conversationId, markdownBlocks([[`**⏰ Deadline passed (${ticket.no})**`,
        `Not closed within ${prio.hours} h. WhatsApp alert sent to ${sent} people of the ${branch.en} team.`]]));
    }
    if (!ticket.escalated && now >= ticket.createdAt + 2 * prio.hours * 3_600_000) {
      const sent = await this.sendTemplate(this.cfg.adminIds, TEMPLATES.overdue, ticket.no,
        [`تصعيد: مضى ضعف المهلة (${hoursAr(prio.hours * 2)}) ولم تُغلق بعد`, branch.name, ticket.subject, ...people], ticket.conversationId);
      this.store.putTicket({ ...ticket, escalated: true });
      await this.note(ticket.conversationId, markdownBlocks([[`**🔺 Escalated (${ticket.no})**`,
        `Still open after ${prio.hours * 2} h (twice the deadline). WhatsApp alert sent to ${sent} admins.`]]));
    }
  }

  private async summary(now: number): Promise<void> {
    const { day, hour } = riyadhDayAndHour(now);
    const rules = this.cfg.rules?.();
    if (rules && !rules.summaryOn) return;
    if (hour < (rules?.summaryHour ?? this.cfg.summaryHour) || this.store.lastSummaryDay === day) return;
    this.store.lastSummaryDay = day;
    const open = this.store.tickets().filter((t) => !t.closedNotified);
    if (open.length === 0) return;
    const late = open.filter((t) => now >= t.dueAt).length;
    // Arabic branch names (owner, 5 Dec 2026), e.g. "الواحة النخيل (3) · المرجان من الواحة (1)".
    const names = this.lists().branches.map((b) => b.name);
    const order = (name: string) => names.includes(name) ? names.indexOf(name) : names.length;
    const byBranch = [...new Set(open.map((t) => this.branchOf(t).name))].map((name) => [name, open.filter((t) => this.branchOf(t).name === name).length] as const)
      .sort((a, b) => order(a[0]) - order(b[0])).map(([name, n]) => `${name} (${n})`).join(' · ');
    const sent = await this.sendTemplate(this.cfg.adminIds, TEMPLATES.summary, null, [String(open.length), String(late), byBranch]);
    this.log(`tickets summary ${day}: ${open.length} open, ${late} late, sent to ${sent}`);
  }
}
