// Turns Chatwoot webhook events and reminder ticks into Chatwoot / WhatsApp calls.
import { STAFF_LABEL } from './tickets.ts';
import { OWN_NUMBERS, WEBSITE_LABELS, websiteLabel, type Config } from './config.ts';
import { toConversationInfo, type ChatwootApi, type ConversationInfo, type MenuRow } from './chatwoot.ts';
import { choicesOf, decideIncoming, isInMenu, isOpen, isRestartKeyword, matchBranch, menuStyle, mentionedBranch, noChoiceDue, reminderDue, remindersSent, sessionExpired, textMenu } from './flow.ts';
import type { MenuState } from './flow.ts';
import { defaultRules, fill, MAX_REMINDERS, RulesStore, type Choice, type Rules } from './rules.ts';
import type { StateStore } from './store.ts';

/** The menu rows for a channel. Chatwoot sends up to three choices on WhatsApp as buttons, which take the short names (20 characters). */
export function menuRows(rules: Rules, style: 'list' | 'buttons'): MenuRow[] {
  const choices = choicesOf(rules);
  const short = style === 'buttons' || choices.length <= 3;
  return choices.map((c) => ({ id: c.key, title: short ? c.button : c.title }));
}

export interface FormAlert {
  type: string;
  name: string;
  email: string;
  phone: string;
  summary: string;
}

/** Staff-facing note for a website form (staff UI is English). */
export function formAlertNote(a: FormAlert): string {
  const lines: Array<[string, string]> = [['Name', a.name], ['Email', a.email], ['Phone', a.phone], ['Details', a.summary]];
  return [`📝 New website form: ${a.type || 'Form'}`, ...lines.filter(([, v]) => v).map(([k, v]) => `${k}: ${v}`)].join('\n');
}

/** True when the message comes from one of our own WhatsApp numbers (website form alerts, 0049 → 8000). */
export function senderPhone(payload: any): string {
  return String(payload?.sender?.phone_number ?? payload?.conversation?.meta?.sender?.phone_number ?? '').replace(/\D/g, '');
}

export function isOwnNumber(payload: any): boolean {
  const phone = senderPhone(payload);
  return phone !== '' && OWN_NUMBERS.includes(phone);
}

type Log = (message: string) => void;

export class MenuBot {
  private readonly queues = new Map<number, Promise<void>>();
  private readonly config: Config;
  private readonly chatwoot: ChatwootApi;
  private readonly store: StateStore;
  private readonly now: () => number;
  private readonly log: Log;
  private readonly sleep: (ms: number) => Promise<void>;
  /** Set by main.ts: true for an employee's saved WhatsApp number (tickets). */
  isStaffPhone: (phone: string) => boolean = () => false;
  /** Set by main.ts: the rules the administrators saved. Until then the built-in ones. */
  rules: RulesStore;
  /** About 6 s in total. */
  readonly assigneeWaitsMs = [500, 1000, 1500, 3000];

  constructor(config: Config, chatwoot: ChatwootApi, store: StateStore,
    now: () => number = Date.now, log: Log = console.log,
    sleep: (ms: number) => Promise<void> = (ms) => new Promise((resolve) => setTimeout(resolve, ms))) {
    this.config = config;
    this.rules = new RulesStore(null, defaultRules(config));
    this.chatwoot = chatwoot;
    this.store = store;
    this.now = now;
    this.log = log;
    this.sleep = sleep;
  }

  /** The bot does not talk to colleagues, nor to the numbers on the administrators' list. */
  private isSilentFor(phone: string): boolean {
    const { staff, numbers } = this.rules.now.silent;
    return phone !== '' && ((staff && this.isStaffPhone(phone)) || numbers.includes(phone));
  }

  /** Runs jobs for the same conversation one after another, so two quick messages can't race. */
  private enqueue(id: number, job: () => Promise<void>): Promise<void> {
    const run = (this.queues.get(id) ?? Promise.resolve())
      .then(job)
      .catch((error: unknown) => this.log(`conversation ${id}: ${error instanceof Error ? error.message : String(error)}`));
    this.queues.set(id, run);
    void run.finally(() => {
      if (this.queues.get(id) === run) this.queues.delete(id);
    });
    return run;
  }

  /** Chatwoot Agent Bot webhook payload. */
  handleEvent(payload: any): Promise<void> {
    // Message events (created, and updated = WhatsApp sent/delivered/read) carry the chat in .conversation;
    // conversation events are the chat itself.
    const raw = String(payload?.event).startsWith('message_') ? payload.conversation : payload;
    if (!raw?.id || !payload?.event) return Promise.resolve();
    const conversation = toConversationInfo(raw);

    return this.enqueue(conversation.id, async () => {
      const id = conversation.id;
      const isGuestMessage = payload.event === 'message_created' && payload.message_type === 'incoming' && !payload.private;
      // "Held" = the bot is running the menu: Chatwoot's own pending hold, or a session we restarted on an open chat.
      const held = isInMenu(conversation) || this.store.get(id)?.restarted === true;

      if (!held) {
        // Handed off to a team, resolved, or a person took over. A guest who comes back for a NEW session
        // (asked for the menu, the chat is resolved, or it has been idle past the session gap) starts over.
        if (isGuestMessage && this.rules.now.on && !isOwnNumber(payload) && !this.isSilentFor(senderPhone(payload))
            && this.isNewSession(conversation, payload.content, id)) {
          await this.restartMenu(conversation, payload.content);
          return;
        }
        if (isGuestMessage) this.store.markSeen(id, this.now()); // remember activity to measure the next gap
        this.store.delete(id); // handed off, resolved, or a person took over: drop any stale menu memory
        return;
      }

      if (!isGuestMessage) return;
      this.store.markSeen(id, this.now());
      if (isOwnNumber(payload)) {
        await this.chatwoot.addLabels(conversation.id, [WEBSITE_LABELS.forms]);
        await this.assignFormTeam(conversation.id);
        await this.chatwoot.handOff(conversation.id);
        this.store.delete(conversation.id);
        this.log(`conversation ${conversation.id}: website form alert (own number), opened without a reply`);
        return;
      }
      if (this.isSilentFor(senderPhone(payload))) {
        // An employee answering a ticket alert: no guest menu, no reply; staff see a note and the label.
        if (this.isStaffPhone(senderPhone(payload))) {
          await this.chatwoot.addLabels(conversation.id, [STAFF_LABEL]);
          await this.chatwoot.sendNote(conversation.id,
            'Staff member (number saved on the tickets page). Internal tickets are answered in the Internal Tickets inbox, not here. The bot stays silent in this chat.');
        } else await this.chatwoot.sendNote(conversation.id, 'This number is on the list of numbers the bot does not answer.');
        if (this.rules.now.silent.open) await this.chatwoot.handOff(conversation.id);
        this.store.delete(conversation.id);
        this.log(`conversation ${conversation.id}: staff number, menu skipped`);
        return;
      }
      if (!this.rules.now.on) { // the menu is switched off: every guest goes straight to the staff
        await this.chatwoot.handOff(id);
        this.store.delete(id);
        this.log(`conversation ${id}: menu is off, opened for the staff`);
        return;
      }
      await this.onGuestMessage(conversation, payload.content);
    });
  }

  /** A guest message on a chat the bot is no longer holding starts fresh when it's a genuine new session:
   *  the guest asked for the menu; the chat is resolved; it was reopened into the bot's hold with the previous
   *  team still attached (Chatwoot sets a reopened agent-bot chat back to "pending" but keeps its team, which is
   *  exactly a returning customer — an active agent chat is "open", so this never interrupts a live agent); or
   *  it has been idle past the session gap. */
  private isNewSession(conversation: ConversationInfo, content: string | null, id: number): boolean {
    return isRestartKeyword(content, this.rules.now)
      || conversation.status === 'resolved'
      || (conversation.status === 'pending' && conversation.teamId !== null)
      || sessionExpired(this.store.lastSeen(id), this.now(), this.rules.now.again.hours * 3_600_000);
  }

  /** Start the menu over on a chat that already left the bot's hold (returning guest / new session).
   *  The chat stays open/assigned in Chatwoot; the restarted flag lets the bot keep answering it. */
  private async restartMenu(conversation: ConversationInfo, content: string | null): Promise<void> {
    const id = conversation.id;
    this.store.delete(id);
    this.store.markSeen(id, this.now());
    const rules = this.rules.now;
    const branch = matchBranch(content, rules) ?? mentionedBranch(content, rules);
    if (branch) { // already named the branch (e.g. an ad greeting): hand off straight away
      await this.handOff(id, branch);
      return;
    }
    await this.sendMenu(conversation, rules.welcome);
    this.store.set(id, { misses: 0, reminded: false, lastListAt: this.now(), since: this.now(), restarted: true });
    this.log(`conversation ${id}: menu restarted (new session)`);
  }

  private async onGuestMessage(conversation: ConversationInfo, content: string | null): Promise<void> {
    const decision = decideIncoming(content, this.store.get(conversation.id), this.now(), this.rules.now);
    switch (decision.kind) {
      case 'handoff':
        await this.handOff(conversation.id, decision.branch);
        return;
      case 'sendList':
        await this.sendMenu(conversation, decision.body);
        this.store.set(conversation.id, decision.state);
        this.log(`conversation ${conversation.id}: list sent (${decision.state.misses === 0 ? 'welcome' : 'sorry'})`);
        return;
      case 'silent':
        this.store.set(conversation.id, decision.state);
    }
  }

  private async sendMenu(conversation: ConversationInfo, body: string): Promise<void> {
    const style = menuStyle(conversation.channel);
    const rules = this.rules.now;
    if (style === 'text') await this.chatwoot.sendText(conversation.id, textMenu(body, rules));
    else await this.chatwoot.sendSelect(conversation.id, body, menuRows(rules, style), rules.listButton);
  }

  private async handOff(id: number, choice: Choice): Promise<void> {
    const { handoff, timeZone } = this.rules.now;
    const open = isOpen(choice.hours, new Date(this.now()), timeZone);
    const labels = [choice.label, open ? '' : handoff.closedLabel].filter(Boolean);
    if (labels.length) await this.chatwoot.addLabels(id, labels);
    if (choice.personId) await this.chatwoot.assignPerson(id, choice.personId);
    else await this.chatwoot.assignTeam(id, choice.teamId);
    // Team first, then hand-off: Chatwoot notifies that team and picks an online member of it.
    await this.chatwoot.handOff(id);
    this.store.delete(id);

    if (handoff.on) {
      const text = open ? (await this.waitForAssignee(id)) ? handoff.text : handoff.busy : handoff.closed;
      await this.chatwoot.sendText(id, fill(text, choice));
    }
    this.log(`conversation ${id}: handed off to ${choice.key}${open ? '' : ' (outside hours)'}`);
  }

  /** Assignment V2 picks the agent in a background job, so look a few times. No one assigned = no one online. */
  private async waitForAssignee(id: number): Promise<boolean> {
    for (const delay of this.assigneeWaitsMs) {
      await this.sleep(delay);
      if ((await this.chatwoot.getConversation(id)).assigneeId) return true;
    }
    return false;
  }

  /** Website form → its own chat in the website inbox (FORM_ALERT_INBOX_ID, 9 since 22 Dec 2026): private note, label, team "Website & Email", open
   *  (Chatwoot then assigns one member of that team: Khalid or Noura, owner's instruction 19 Nov 2026). */
  async postFormAlert(alert: FormAlert): Promise<number> {
    const { inboxId, sourceId } = this.config.formAlert;
    const id = await this.chatwoot.createConversation(inboxId, sourceId);
    await this.chatwoot.sendNote(id, formAlertNote(alert));
    await this.chatwoot.addLabels(id, [websiteLabel(alert.type)]);
    await this.assignFormTeam(id);
    await this.chatwoot.handOff(id);
    this.log(`conversation ${id}: website form alert (${alert.type || 'form'})`);
    return id;
  }

  /** Team first, then hand-off, so auto-assignment only picks a member of the form team. No team set = any inbox member. */
  private async assignFormTeam(id: number): Promise<void> {
    const { teamId } = this.rules.now.forms;
    if (teamId > 0) await this.chatwoot.assignTeam(id, teamId);
  }

  private passesOn(conversation: ConversationInfo): boolean {
    const { on, inboxIds } = this.rules.now.noChoice;
    return on && conversation.inboxId !== null && inboxIds.includes(conversation.inboxId);
  }

  /** No branch chosen in time: the chat leaves "pending" (where staff don't see it) and opens for one person or one team.
   *  Nothing is sent to the guest. */
  private async passOn(id: number, state: MenuState): Promise<void> {
    if (this.store.get(id) !== state) return; // the guest wrote or chose meanwhile
    const { personId, teamId, minutes } = this.rules.now.noChoice;
    const conversation = await this.chatwoot.getConversation(id);
    if (!this.passesOn(conversation)) { // another channel: stays with the menu, don't ask again
      this.store.set(id, { ...state, since: undefined });
      return;
    }
    const taken = conversation.assigneeId !== null && conversation.assigneeId !== personId;
    if (conversation.status !== 'pending' || taken) {
      this.store.delete(id);
      return;
    }
    // Person first, then open: Chatwoot would otherwise pick any online member of the inbox.
    if (personId) await this.chatwoot.assignPerson(id, personId);
    else await this.chatwoot.assignTeam(id, teamId);
    await this.chatwoot.handOff(id);
    this.store.delete(id);
    this.log(`conversation ${id}: no branch chosen, opened for ${personId ? `user ${personId}` : `team ${teamId}`}`);
    await this.chatwoot.sendNote(id,
      `The guest did not choose a branch within ${minutes} minutes. The chat was opened for the staff.`);
  }

  /** Called every 30 s: the next reminder of guests who still haven't chosen; after noChoice.minutes the chat goes to the staff. */
  async tick(): Promise<void> {
    const now = this.now();
    this.store.prune(now);
    const rules = this.rules.now;
    if (!rules.on) return this.releaseAll();
    if (rules.noChoice.on) {
      const late = this.store.entries().filter(([, state]) => noChoiceDue(state, now, rules.noChoice.minutes * 60_000));
      await Promise.all(late.map(([id, state]) => this.enqueue(id, () => this.passOn(id, state))));
    }
    const due = this.store.entries().filter(([, state]) => reminderDue(state, now, rules));
    await Promise.all(due.map(([id, state]) => this.enqueue(id, async () => {
      if (this.store.get(id) !== state) return; // changed while waiting in the queue
      const reminder = reminderDue(state, now, rules);
      if (!reminder) return;
      const conversation = await this.chatwoot.getConversation(id);
      const sent = remindersSent(state) + 1;
      if (!isInMenu(conversation)) {
        // A returning guest still carries the old team: no reminder, but the chat is hidden too, so keep the clock.
        if (conversation.status === 'pending' && this.passesOn(conversation)) this.store.set(id, { ...state, reminded: true, sent: MAX_REMINDERS });
        else this.store.delete(id);
        return;
      }
      await this.sendMenu(conversation, reminder.text);
      this.store.set(id, { ...state, reminded: true, sent, lastListAt: this.now() });
      this.log(`conversation ${id}: reminder ${sent} sent`);
    })));
  }

  /** The menu was switched off while guests were still in it: their chats open for the staff. */
  private async releaseAll(): Promise<void> {
    await Promise.all(this.store.entries().map(([id, state]) => this.enqueue(id, async () => {
      if (this.store.get(id) !== state) return;
      if ((await this.chatwoot.getConversation(id)).status === 'pending') await this.chatwoot.handOff(id);
      this.store.delete(id);
      this.log(`conversation ${id}: menu is off, opened for the staff`);
    })));
  }
}
