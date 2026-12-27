import { MenuBot } from './bot.ts';
import { ChatwootClient } from './chatwoot.ts';
import { createCallsHandler } from './calls.ts';
import { loadConfig } from './config.ts';
import { createBotServer } from './server.ts';
import { SiteChat } from './site-chat.ts';
import { defaultRules, RulesStore, withFirstRules } from './rules.ts';
import { createBranchesHandler, createRulesHandler } from './rules-http.ts';
import { StateStore } from './store.ts';
import { createTicketsHandler } from './tickets-http.ts';
import { TicketService } from './tickets-service.ts';
import { TicketStore } from './tickets.ts';

const config = loadConfig();
const chatwoot = new ChatwootClient(config.chatwootUrl, config.accountId, config.botToken);
const bot = new MenuBot(config, chatwoot, new StateStore(config.stateFile));

// What the administrators changed on the page «قواعد الرد الآلي»; nothing saved = the built-in rules.
const rules = new RulesStore(process.env.RULES_FILE ?? '/data/rules.json', withFirstRules(defaultRules(config, { personId: Number(process.env.SITE_CHAT_ASSIGNEE_ID ?? 0) }), process.env.FIRST_RULES_FILE));
bot.rules = rules;

const ticketStore = new TicketStore(config.tickets.file);
const tickets = new TicketService({ ...config.tickets, chatwootUrl: config.chatwootUrl, accountId: config.accountId,
  teamIds: config.teamIds, rules: () => rules.now.tickets }, ticketStore);
// Staff answering a ticket alert on 8000 must not get the guest menu.
bot.isStaffPhone = (phone) => ticketStore.isStaffPhone(phone);

// Website chat with Hind → inbox "دردشة الموقع (نورة)" (Phase 16). Off until SITE_CHAT_INBOX_ID + SITE_CHAT_BOT_TOKEN are set.
const siteChat = new SiteChat({ inboxId: Number(process.env.SITE_CHAT_INBOX_ID ?? 0), botToken: process.env.SITE_CHAT_BOT_TOKEN?.trim() ?? '',
  adminToken: config.tickets.adminToken, get teamId() { return rules.now.siteChat.teamId; }, get assigneeId() { return rules.now.siteChat.personId; }, chatwootUrl: config.chatwootUrl, accountId: config.accountId,
  file: process.env.SITE_CHAT_FILE ?? '/data/site-chat.json' });

createBotServer(bot, config.webhookSecret, console.log, config.formAlert.key,
  createTicketsHandler(tickets, ticketStore, config.chatwootUrl, config.accountId), siteChat,
  createCallsHandler(process.env.CALL_SECRET?.trim() ?? '', process.env.CALL_RELAY_HOST?.trim() ?? '', config.chatwootUrl, config.accountId),
  createRulesHandler(rules, config.chatwootUrl, config.accountId), createBranchesHandler(rules)).listen(config.port, () => {
  console.log(`menu bot listening on ${config.port} (rules: ${rules.own ? `own, version ${rules.rev}` : 'built-in'}, tickets: ${tickets.enabled ? 'on' : 'off'}, site chat: ${siteChat.enabled ? 'on' : 'off'})`);
});
setInterval(() => void bot.tick().catch((error: unknown) => console.log(`tick: ${String(error)}`)), 30_000);
setInterval(() => void tickets.tick().catch((error: unknown) => console.log(`tickets tick: ${String(error)}`)), 60_000);
