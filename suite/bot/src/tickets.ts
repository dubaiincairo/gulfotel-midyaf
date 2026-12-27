// Internal staff tickets (Phase 15, 21 Nov 2026): one Chatwoot conversation per ticket in the "Internal Tickets" API inbox.
// The branch is the unit: everyone in the branch team plus the admins follow every ticket of that branch (participants).
// WhatsApp alerts from 8000 only on: new ticket, deadline reached (branch), twice the deadline (admins), closed (requester),
// and a morning summary (admins). Every reply reaches participants as a free Chatwoot app notification.
import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import type { BranchKey } from './config.ts';

/** name/label: Arabic (page, Chatwoot); en: English, used in WhatsApp alerts and the e-mail subject (owner, 21 Nov 2026). */
export interface TicketBranch { key: string; name: string; label: string; en: string; /** Chatwoot team of the branch */ teamId: number }
/** Used until an administrator changes the list on the page «قواعد الرد الآلي»; then rules.tickets.branches counts. */
export const TICKET_BRANCHES: Array<Omit<TicketBranch, 'teamId'> & { key: BranchKey }> = [];

/** The sender's job, filled automatically from their Chatwoot account and shown read-only (owner, 21 Nov 2026).
 *  label = Chatwoot label for reports by department. */
export const ROLES = {
  reception: { name: 'فريق الاستقبال', label: 'قسم-الاستقبال', en: 'Reception' },
  branch_manager: { name: 'مدير الفرع', label: 'قسم-مدير-الفرع', en: 'Branch Manager' },
  ceo: { name: 'المدير التنفيذي', label: 'قسم-المدير-التنفيذي', en: 'CEO' },
  finance: { name: 'المدير المالي', label: 'قسم-الحسابات', en: 'Finance Manager' },
  accountant: { name: 'قسم الحسابات', label: 'قسم-الحسابات', en: 'Accounting' },
  online: { name: 'مسؤول الحجوزات الإلكترونية', label: 'قسم-الحجوزات-أونلاين', en: 'Online Reservations' },
  digital: { name: 'مستشار التحول الرقمي', label: 'قسم-التحول-الرقمي', en: 'Digital Transformation' }
} as const;
export type RoleKey = keyof typeof ROLES;

/** Chatwoot user id → job (owner, 21 Nov 2026). Everyone else in a branch team is reception.
 *  New people (e.g. the accountants) are added with TICKET_ROLES in bot.env, e.g. {"25":"accountant"}. */
export const DEFAULT_ROLES: Record<number, RoleKey> = {};

/** Old tickets (before 21 Nov) stored the department the request was for. */
export const DEPARTMENTS = {
  reception: { name: 'الاستقبال' }, branch_manager: { name: 'مدير الفرع' },
  ceo: { name: 'المدير التنفيذي' }, owners: { name: 'الشركاء (الملاك)' }, accounting: { name: 'قسم الحسابات' }
} as const;

/** Main category of the request (label = Chatwoot label for reports). */
export const CATEGORIES = {
  // Approved list (owner, 21 Nov 2026).
  ota_collection: { name: 'تأخير تحصيل مبالغ المنصات', label: 'تصنيف-تحصيل-المنصات', en: 'OTA payment collection delay' },
  noshow_cancel: { name: 'عدم حضور وإلغاءات', label: 'تصنيف-عدم-حضور-وإلغاء', en: 'No-shows and cancellations' },
  reservation: { name: 'مشاكل الحجوزات والتعديلات', label: 'تصنيف-الحجوزات', en: 'Reservations and changes' },
  rates: { name: 'الأسعار والتوفر في إيزي', label: 'تصنيف-الأسعار-والتوفر', en: 'Rates and availability (eZee)' },
  ota_connection: { name: 'ربط المنصات الإلكترونية', label: 'تصنيف-ربط-المنصات', en: 'OTA connections' },
  payment_invoice: { name: 'مدفوعات وفواتير', label: 'تصنيف-مدفوعات-وفواتير', en: 'Payments and invoices' },
  guest_complaint: { name: 'شكاوى وتقييمات الضيوف', label: 'تصنيف-شكاوى-وتقييمات', en: 'Guest complaints and reviews' },
  government: { name: 'مخالفات وجهات حكومية', label: 'تصنيف-جهات-حكومية', en: 'Government authorities and violations' },
  accounting_link: { name: 'الربط المحاسبي الجديد', label: 'تصنيف-الربط-المحاسبي', en: 'New accounting integration' },
  whatsapp_system: { name: 'نظام الواتساب الموحّد', label: 'تصنيف-نظام-الواتساب', en: 'Unified WhatsApp system' },
  callcenter: { name: 'نظام الكول سنتر السحابي', label: 'تصنيف-الكول-سنتر', en: 'Cloud call center' },
  other: { name: 'أخرى', label: 'تصنيف-أخرى', en: 'Other' }
} as const;
export type CategoryKey = keyof typeof CATEGORIES;

/** The 9 travel sites the hotels sell on (eZee channels). English names, shown left-to-right. */
export const OTAS = {
  booking: 'Booking.com', agoda: 'Agoda', expedia: 'Expedia', google: 'Google Hotels', trip: 'Trip.com',
  rehlat: 'Rehlat', eet: 'EET Global', hpro: 'HPro Travel', tbo: 'TBO.com'
} as const;
export type OtaKey = keyof typeof OTAS;

/** Deadlines approved by the owner: urgent 1 h, high 4 h, normal 24 h (clock hours, hotels work 24/7). */
export const PRIORITIES = {
  urgent: { hours: 1, chatwoot: 'urgent', name: 'عاجل', en: 'Urgent' },
  high: { hours: 4, chatwoot: 'high', name: 'مهم', en: 'High' },
  normal: { hours: 24, chatwoot: 'medium', name: 'عادي', en: 'Normal' }
} as const;
export type PriorityKey = keyof typeof PRIORITIES;

/** The people a ticket can be referred to (owner, 24 Dec 2026: "the ticket creator should choose the person to refer the ticket to").
 *  id and name = their Chatwoot user, ar = the name staff see. The chosen person is the Chatwoot assignee of the ticket and the
 *  «المسؤول» line in the WhatsApp alerts and the ticket message. */
export interface Referral { id: number; name: string; ar: string }
export const TICKET_REFERRALS: Referral[] = [];

/** Tickets from before the choice existed, and pages opened before the update, stay with Khalid Almutairi (owner, 25 Nov 2026). */
export function referral(id?: number, people: Referral[] = TICKET_REFERRALS): Referral {
  return people.find((p) => p.id === id) ?? people[0] ?? { id: 0, name: '', ar: '' };
}

/** Arabic names of staff whose Chatwoot name is in English, used in the Arabic WhatsApp alerts and the Arabic ticket facts
 *  (owner, 5 Dec 2026: "change to arabic"). Spellings as already used in this project; anyone not listed keeps the
 *  Chatwoot name (most branch staff already have an Arabic one). */
export const STAFF_AR: Record<number, string> = {};
export function arabicName(id: number, name: string): string {
  return STAFF_AR[id] ?? name;
}

/** Hours in correct Arabic: ساعة واحدة، ساعتان، 4 ساعات، 24 ساعة. */
export function hoursAr(n: number): string {
  if (n === 1) return 'ساعة واحدة';
  if (n === 2) return 'ساعتان';
  if (n >= 3 && n <= 10) return `${n} ساعات`;
  return `${n} ساعة`;
}

export const TICKET_LABEL = 'تذكرة';
export const STAFF_LABEL = 'موظف';

export interface Ticket {
  no: string;
  conversationId: number;
  branch: string;
  /** Name and team when the ticket was opened: they count when the branch is no longer on the list. */
  branchName?: string;
  teamId?: number;
  /** Old tickets only. */
  department?: keyof typeof DEPARTMENTS;
  role?: RoleKey;
  category?: CategoryKey;
  ota?: OtaKey;
  reservation?: string;
  priority: PriorityKey;
  subject: string;
  requesterId: number;
  requesterName: string;
  /** The person the sender referred the ticket to. */
  responsibleId?: number;
  responsibleName?: string;
  createdAt: number;
  dueAt: number;
  lateAlerted: boolean;
  escalated: boolean;
  closedNotified: boolean;
  closedAt?: number;
}

export interface StaffRecord {
  phone?: string;
  contactId?: number;
  sourceId?: string;
}

interface TicketData {
  counter: number;
  lastSummaryDay: string;
  staff: Record<string, StaffRecord>;
  tickets: Record<string, Ticket>;
}

export interface NewTicketInput {
  branch: string;
  category: CategoryKey;
  priority: PriorityKey;
  /** Chatwoot user id, one of TICKET_REFERRALS. */
  refer: number;
  subject: string;
  /** What should have happened / what happened instead (both required), anything else (optional). */
  expected: string;
  actual: string;
  details: string;
  /** Only when the ticket is about a specific guest / a travel site. */
  reservation?: string;
  ota?: OtaKey;
  /** Screenshots: at least 1, at most 3 (owner, 21 Nov 2026: a screenshot is mandatory). */
  photos: Array<{ name: string; type: string; data: Buffer }>;
}

const MAX_SUBJECT = 120;
const MAX_DETAILS = 3000;
const MAX_PHOTO_BYTES = 4_000_000;
export const MAX_PHOTOS = 3;
const KEEP_CLOSED_MS = 30 * 24 * 60 * 60 * 1000;

/** Saudi mobile numbers in any common form → 9665XXXXXXXX. Other countries need the full number with country code. */
export function normalizePhone(input: string): string | null {
  let d = String(input ?? '').replace(/[٠-٩]/g, (c) => String(c.charCodeAt(0) - 0x660)).replace(/\D/g, '');
  if (d.startsWith('00')) d = d.slice(2);
  if (/^05\d{8}$/.test(d)) d = `966${d.slice(1)}`;
  if (/^5\d{8}$/.test(d)) d = `966${d}`;
  if (/^9665\d{8}$/.test(d)) return d;
  if (!d.startsWith('966') && /^[1-9]\d{9,14}$/.test(d)) return d;
  return null;
}

export function formatTicketNo(n: number): string {
  return `T-${String(n).padStart(4, '0')}`;
}

/** WhatsApp template parameters may not contain new lines, tabs or more than 4 spaces in a row. */
export function templateText(value: string, max = 180): string {
  const clean = String(value ?? '').replace(/[\r\n\t]+/g, ' ').replace(/ {2,}/g, ' ').trim();
  return (clean.length > max ? `${clean.slice(0, max - 1)}…` : clean) || '-';
}

export function riyadhTime(ms: number): string {
  return new Intl.DateTimeFormat('en-GB', { timeZone: 'Asia/Riyadh', day: '2-digit', month: 'short', hour: '2-digit',
    minute: '2-digit', hourCycle: 'h23' }).format(new Date(ms));
}

export function riyadhDayAndHour(ms: number): { day: string; hour: number } {
  const parts = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Riyadh', year: 'numeric', month: '2-digit',
    day: '2-digit', hour: '2-digit', hourCycle: 'h23' }).formatToParts(new Date(ms));
  const get = (t: string) => parts.find((p) => p.type === t)?.value ?? '';
  return { day: `${get('year')}-${get('month')}-${get('day')}`, hour: Number(get('hour')) };
}

/** Checks and trims what the tickets page sends. Throws a message the page can show. */
export function parseTicketInput(body: any, lists: { branches: Array<{ key: string }>; people: Referral[] } = { branches: TICKET_BRANCHES, people: TICKET_REFERRALS }): NewTicketInput {
  const branch = lists.branches.find((b) => b.key === body?.branch)?.key;
  if (!branch) throw new Error('اختر الفرع');
  if (!(body?.category in CATEGORIES)) throw new Error('اختر تصنيف الطلب');
  if (!(body?.priority in PRIORITIES)) throw new Error('اختر الأولوية');
  // A page opened before 24 Dec 2026 does not send `refer`: that ticket goes to the first person, as before.
  if (body?.refer !== undefined && !lists.people.some((p) => p.id === Number(body.refer))) throw new Error('اختر من تُحال إليه التذكرة');
  const refer = referral(Number(body?.refer), lists.people).id;
  const clean = (v: unknown, max: number) => String(v ?? '').trim().slice(0, max);
  const subject = String(body?.subject ?? '').replace(/\s+/g, ' ').trim().slice(0, MAX_SUBJECT);
  if (subject.length < 3) throw new Error('اكتب عنوان التذكرة');
  const expected = clean(body?.expected, MAX_DETAILS);
  const actual = clean(body?.actual, MAX_DETAILS);
  if (expected.length < 3) throw new Error('اكتب وش المفروض يصير');
  if (actual.length < 3) throw new Error('اكتب وش اللي صار');
  const details = clean(body?.details, MAX_DETAILS);
  let reservation: string | undefined;
  if (body?.guest === true) {
    reservation = clean(body?.reservation, 60).replace(/\s+/g, ' ');
    if (reservation.length < 2) throw new Error('اكتب رقم الحجز');
  }
  let ota: OtaKey | undefined;
  if (body?.otaRelated === true) {
    if (!(body?.ota in OTAS)) throw new Error('اختر منصة الحجز');
    ota = body.ota as OtaKey;
  }
  // Older page versions sent one `photo`; the current page sends `photos`.
  const raw: any[] = Array.isArray(body?.photos) ? body.photos : body?.photo ? [body.photo] : [];
  if (raw.length === 0) throw new Error('أرفق صورة أو لقطة شاشة واحدة على الأقل');
  if (raw.length > MAX_PHOTOS) throw new Error(`الحد ${MAX_PHOTOS} صور`);
  const photos = raw.map((p, i) => {
    const match = /^data:(image\/(?:jpeg|png|webp));base64,([A-Za-z0-9+/=]+)$/.exec(String(p?.data ?? ''));
    if (!match) throw new Error('الصورة غير مدعومة');
    const data = Buffer.from(match[2], 'base64');
    if (data.length > MAX_PHOTO_BYTES) throw new Error('الصورة كبيرة جدًا');
    const ext = match[1].split('/')[1].replace('jpeg', 'jpg');
    return { name: `screenshot-${i + 1}.${ext}`, type: match[1], data };
  });
  return { branch, category: body.category as CategoryKey, priority: body.priority as PriorityKey, refer, subject, expected, actual,
    details, reservation, ota, photos };
}

export class TicketStore {
  private readonly file: string | null;
  private data: TicketData = { counter: 0, lastSummaryDay: '', staff: {}, tickets: {} };

  // `there`: tickets a demo hotel has from the start, so its next one goes on counting after them
  constructor(file: string | null, there = 0) {
    this.file = file;
    this.data.counter = there;
    if (!file) return;
    try {
      this.data = { ...this.data, ...(JSON.parse(readFileSync(file, 'utf8')) as TicketData) };
    } catch {
      // first start
    }
    this.data.counter = Math.max(this.data.counter, there);
  }

  nextNumber(): string {
    this.data.counter += 1;
    this.save();
    return formatTicketNo(this.data.counter);
  }

  staff(userId: number): StaffRecord {
    return this.data.staff[String(userId)] ?? {};
  }

  setStaff(userId: number, patch: StaffRecord): void {
    this.data.staff[String(userId)] = { ...this.staff(userId), ...patch };
    this.save();
  }

  phoneOf(userId: number): string | undefined {
    return this.data.staff[String(userId)]?.phone;
  }

  isStaffPhone(phone: string): boolean {
    const p = phone.replace(/\D/g, '');
    return p !== '' && Object.values(this.data.staff).some((s) => s.phone === p);
  }

  putTicket(ticket: Ticket): void {
    this.data.tickets[String(ticket.conversationId)] = ticket;
    this.save();
  }

  tickets(): Ticket[] {
    return Object.values(this.data.tickets);
  }

  get lastSummaryDay(): string {
    return this.data.lastSummaryDay;
  }

  set lastSummaryDay(day: string) {
    this.data.lastSummaryDay = day;
    this.save();
  }

  prune(now: number): void {
    let changed = false;
    for (const [id, t] of Object.entries(this.data.tickets)) {
      if (t.closedNotified && t.closedAt && now - t.closedAt > KEEP_CLOSED_MS) {
        delete this.data.tickets[id];
        changed = true;
      }
    }
    if (changed) this.save();
  }

  private save(): void {
    if (!this.file) return;
    mkdirSync(dirname(this.file), { recursive: true });
    const tmp = `${this.file}.tmp`;
    writeFileSync(tmp, JSON.stringify(this.data));
    renameSync(tmp, this.file);
  }
}
