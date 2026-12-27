// Branches, guest-facing texts (Saudi Arabic, approved by Khalid) and settings from the environment.

// Alrabie was removed on 4 Nov 2026: closed permanently ("coming soon" on example.com is marketing only).
export type BranchKey = 'nakheel' | 'yasmin' | 'murjan' | 'fayrouz';

export interface Branch {
  key: BranchKey;
  /** List row title shown to the guest (WhatsApp limit: 24 characters). */
  title: string;
  /** Messenger quick-reply button (Meta limit: 20 characters); must also be a title or an alias. */
  button: string;
  /** Chatwoot label added when the guest picks this branch. */
  label: string;
  bookingUrl: string;
  /** Other ways a guest may type the branch name; compared after normalizeText(). */
  aliases: string[];
  /** Distinctive words that identify the branch inside a sentence (e.g. the ad's pre-filled greeting).
   *  Whole words after normalizeText(); no words that are also first names (ربيع). */
  mentions: string[];
}

export const BRANCHES: Branch[] = [];

export const OUTSIDE_HOURS_LABEL = 'خارج-الدوام';

/** A guest who types one of these (alone or in a short message) gets the menu again, even mid-chat.
 *  Matched after normalizeText(), so write the plain form (harakat/ة/أ are folded automatically). */
export const RESTART_KEYWORDS = [
  'قائمة', 'القائمة', 'القايمة', 'منيو', 'المنيو', 'ابدأ', 'ابدا', 'بداية', 'البداية', 'من البداية', 'رجوع', 'ارجع',
  'menu', 'main menu', 'start', 'restart', 'back'
];

/** Midyaf's own WhatsApp numbers (8000 primary, 0049 standby). The website sends its form alerts from 0049 to 8000:
 *  the bot must never answer them (two bots would answer each other), it only labels and opens the chat. */
export const OWN_NUMBERS: string[] = [];
/** Everything from example.com in three groups (owner, 22 Dec 2026). Staff see them as «وكيل المحادثة / التوظيف / النماذج
 *  الأخرى (الموقع الإلكتروني)» or "Chat / Recruitment / Other forms agent (Website)": names in deploy/patches/vueapp.html.erb. */
export const WEBSITE_LABELS = { chat: 'موقع-محادثة', jobs: 'موقع-توظيف', forms: 'موقع-نماذج' } as const;
/** Form type as sent by the website: "Chat Lead: …" (the visitor came through the chat), "Job Application", "B2B Request" … */
export function websiteLabel(type: string): string {
  if (/^\s*chat\b/i.test(type)) return WEBSITE_LABELS.chat;
  return /\b(job|career|recruit|cv)/i.test(type) ? WEBSITE_LABELS.jobs : WEBSITE_LABELS.forms;
}

export const TEXTS = {
  welcome: 'هلا والله ومرحبا 🌿\nوش الفرع اللي حاب تحجز فيه أو تستفسر عنه؟',
  /** Set in Chatwoot by deploy/patches/zz_midyaf.yml (Chatwoot's list button text). */
  listButton: 'اختر الفرع',
  sorry: 'المعذرة ما وصلني اختيارك 🙏\nاختار الفرع من القائمة لو سمحت.',
  /** Last line of the numbered menu on channels without list or buttons (Instagram, TikTok). */
  typeNumber: 'اكتب رقم الفرع أو اسمه 👆',
  reminder: 'حيّاك الله 🌿\nللحين ما وصلنا اختيارك، اختار الفرع من القائمة عشان نحوّلك لفريق الحجوزات.',
  handoff: (branch: string) => `أبشر بعزك 🌿\nلحظات ونحوّلك لفريق حجوزات ${branch}`,
  handoffBusy: (branch: string) =>
    `أبشر بعزك 🌿\nحوّلناك لفريق حجوزات ${branch}، والفريق مشغول شوي حاليًا، وبيردون عليك بأقرب وقت إن شاء الله.`,
  outsideHours: (bookingUrl: string) =>
    `يعطيك العافية على تواصلك معنا 🌙 فريق الحجوزات حاليًا خارج الدوام، وبيرجعون لك بأقرب وقت إن شاء الله.\nوتقدر تحجز على طول من هنا: ${bookingUrl}`
};

/** Opening hours per branch in Asia/Riyadh, e.g. {"fayrouz":{"open":"08:00","close":"23:00"}}. Missing branch = 24/7. */
export type Hours = Partial<Record<BranchKey, { open: string; close: string }>>;

export interface Config {
  port: number;
  chatwootUrl: string;
  accountId: number;
  botToken: string;
  webhookSecret: string;
  teamIds: Record<BranchKey, number>;
  reminderMs: number;
  /** Guests who choose no branch (owner, 27 Dec 2026): after `ms` the chat opens for one person. assigneeId 0 = off. */
  noChoice: { ms: number; assigneeId: number; inboxIds: number[] };
  /** A guest message this long after the chat's last activity starts a fresh menu (new WhatsApp session). */
  sessionGapMs: number;
  hours: Hours;
  timeZone: string;
  stateFile: string;
  /** Website form alerts (POST /midyaf-bot/form-alert). Empty key = endpoint off. */
  formAlert: { key: string; inboxId: number; sourceId: string; teamId: number };
  /** Internal staff tickets (Phase 15). Empty admin token or inbox = tickets off. */
  tickets: { inboxId: number; adminToken: string; adminIds: number[]; publicUrl: string; waToken: string;
    waPhoneId: string; graphUrl: string; summaryHour: number; file: string; roles: Record<string, string> };
}

function required(env: NodeJS.ProcessEnv, name: string): string {
  const value = env[name]?.trim();
  if (!value) throw new Error(`Missing setting ${name}`);
  return value;
}

export function loadConfig(env: NodeJS.ProcessEnv = process.env): Config {
  const teamIds = Object.fromEntries(
    BRANCHES.map((b) => [b.key, Number(required(env, `TEAM_ID_${b.key.toUpperCase()}`))])
  ) as Record<BranchKey, number>;

  return {
    port: Number(env.PORT ?? 3100),
    chatwootUrl: (env.CHATWOOT_URL ?? 'http://rails:3000').replace(/\/$/, ''),
    accountId: Number(env.CHATWOOT_ACCOUNT_ID ?? 1),
    botToken: required(env, 'CHATWOOT_BOT_TOKEN'),
    webhookSecret: required(env, 'CHATWOOT_BOT_SECRET'),
    teamIds,
    reminderMs: Number(env.REMINDER_MINUTES ?? 30) * 60_000,
    noChoice: {
      ms: Number(env.NO_CHOICE_MINUTES ?? 60) * 60_000,
      // Live: 22 = Noura Alsalem, central reservation office; inbox 4 = 8000 only.
      assigneeId: Number(env.NO_CHOICE_ASSIGNEE_ID ?? 0) || 0,
      inboxIds: (env.NO_CHOICE_INBOX_IDS ?? '').split(',').map(Number).filter(Boolean)
    },
    sessionGapMs: Number(env.SESSION_GAP_HOURS ?? 24) * 3_600_000,
    hours: env.BRANCH_HOURS ? (JSON.parse(env.BRANCH_HOURS) as Hours) : {},
    timeZone: env.TZ_BRANCHES ?? 'Asia/Riyadh',
    stateFile: env.STATE_FILE ?? '/data/state.json',
    formAlert: {
      key: env.FORM_ALERT_KEY?.trim() ?? '',
      // Live value in bot.env: inbox 9 "Website agents", source id "website-forms" (owner, 22 Dec 2026: forms are not WhatsApp).
      // The defaults are the old place, the 8000 inbox under the 0049 contact. Notes only, never messaged.
      inboxId: Number(env.FORM_ALERT_INBOX_ID ?? 0),
      sourceId: env.FORM_ALERT_SOURCE_ID ?? 'website-forms',
      // Team "Website & Email" (Khalid + Noura): form chats are assigned to one of them. 0 = no team (any inbox member).
      teamId: Number(env.FORM_ALERT_TEAM_ID ?? 0) || 0
    },
    tickets: {
      inboxId: Number(env.TICKETS_INBOX_ID ?? 0),
      adminToken: env.TICKETS_ADMIN_TOKEN?.trim() ?? '',
      // Owner, 21 Nov 2026: CEO, Noura, Khalid, Majed follow every ticket.
      adminIds: (env.TICKET_ADMIN_IDS ?? '').split(',').map(Number).filter(Boolean),
      publicUrl: (env.PUBLIC_URL ?? 'https://midyaf.gulfotel.online').replace(/\/$/, ''),
      waToken: env.WA_TOKEN?.trim() ?? '',
      // 8000 00001 (primary number), alerts are templates sent straight through the WhatsApp Cloud API.
      waPhoneId: env.WA_PHONE_ID?.trim() ?? '',
      graphUrl: (env.GRAPH_URL ?? 'https://graph.facebook.com/v23.0').replace(/\/$/, ''),
      summaryHour: Number(env.TICKETS_SUMMARY_HOUR ?? 8),
      file: env.TICKETS_FILE ?? '/data/tickets.json',
      // Extra user id → job, e.g. {"25":"accountant"} (tickets.ts ROLES / DEFAULT_ROLES).
      roles: env.TICKET_ROLES ? (JSON.parse(env.TICKET_ROLES) as Record<string, string>) : {}
    }
  };
}
