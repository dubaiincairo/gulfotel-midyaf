// Chatwoot API calls the Agent Bot token is allowed to make (access_token_auth_helper.rb, v4.19.0).

export interface ConversationInfo {
  id: number;
  status: string;
  teamId: number | null;
  /** The person assigned (not the bot, which "holds" the chat while it is pending). */
  assigneeId: number | null;
  /** Inbox channel type, e.g. Channel::Whatsapp, Channel::FacebookPage, Channel::Instagram, Channel::Tiktok. */
  channel: string | null;
  inboxId: number | null;
}

export interface MenuRow {
  id: string;
  title: string;
}

export interface ChatwootApi {
  getConversation(id: number): Promise<ConversationInfo>;
  sendText(id: number, content: string): Promise<void>;
  sendSelect(id: number, body: string, rows: MenuRow[], listButton?: string): Promise<void>;
  addLabels(id: number, labels: string[]): Promise<void>;
  assignTeam(id: number, teamId: number): Promise<void>;
  assignPerson(id: number, userId: number): Promise<void>;
  handOff(id: number): Promise<void>;
  /** New conversation for an existing contact of the inbox; returns its id. */
  createConversation(inboxId: number, sourceId: string): Promise<number>;
  /** Private note: shown to staff only, never sent on WhatsApp. */
  sendNote(id: number, content: string): Promise<void>;
}

/** Reads the fields the bot needs from a Chatwoot conversation (webhook payload or API response). */
export function toConversationInfo(raw: any): ConversationInfo {
  return {
    id: Number(raw.id),
    status: String(raw.status),
    teamId: raw.meta?.team?.id ?? null,
    assigneeId: raw.meta?.assignee_type === 'User' ? (raw.meta?.assignee?.id ?? null) : null,
    channel: typeof raw.channel === 'string' ? raw.channel : null,
    inboxId: Number(raw.inbox_id) || null
  };
}

export class ChatwootClient implements ChatwootApi {
  private readonly base: string;
  private readonly token: string;

  constructor(url: string, accountId: number, token: string) {
    this.base = `${url}/api/v1/accounts/${accountId}/conversations`;
    this.token = token;
  }

  private async request(method: string, path: string, body?: unknown): Promise<any> {
    const response = await fetch(`${this.base}${path}`, {
      method,
      // Internal http call; tell Rails it is behind https (Caddy) so FORCE_SSL=true does not redirect it.
      headers: { api_access_token: this.token, 'Content-Type': 'application/json', 'X-Forwarded-Proto': 'https' },
      redirect: 'error',
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: AbortSignal.timeout(15_000)
    });
    if (!response.ok) throw new Error(`Chatwoot ${method} ${path} → HTTP ${response.status}`);
    const text = await response.text();
    return text ? JSON.parse(text) : null;
  }

  async getConversation(id: number): Promise<ConversationInfo> {
    return toConversationInfo(await this.request('GET', `/${id}`));
  }

  async sendText(id: number, content: string): Promise<void> {
    await this.request('POST', `/${id}/messages`, { content, message_type: 'outgoing', private: false });
  }

  /** WhatsApp: list (rows > 3), button text = listButton (deploy/patches/midyaf_bot.rb), else zz_midyaf.yml.
   *  Messenger: quick-reply buttons (send_on_facebook_service.rb). */
  async sendSelect(id: number, body: string, rows: MenuRow[], listButton = ''): Promise<void> {
    await this.request('POST', `/${id}/messages`, {
      content: body,
      message_type: 'outgoing',
      content_type: 'input_select',
      content_attributes: { items: rows.map((r) => ({ title: r.title, value: r.id })), ...(listButton && { list_button: listButton }) }
    });
  }

  /** The labels endpoint replaces the whole list, so merge with the current labels first. */
  async addLabels(id: number, labels: string[]): Promise<void> {
    const current = (await this.request('GET', `/${id}/labels`))?.payload ?? [];
    await this.request('POST', `/${id}/labels`, { labels: [...new Set([...current, ...labels])] });
  }

  /** While the bot holds the chat Chatwoot does not auto-assign; that happens at hand-off (auto_assignment_handler.rb). */
  async assignTeam(id: number, teamId: number): Promise<void> {
    await this.request('POST', `/${id}/assignments`, { team_id: teamId });
  }

  async assignPerson(id: number, userId: number): Promise<void> {
    await this.request('POST', `/${id}/assignments`, { assignee_id: userId });
  }

  /** pending → open by the bot = Chatwoot's bot hand-off: notifies the team and auto-assigns an online team member. */
  async handOff(id: number): Promise<void> {
    await this.request('POST', `/${id}/toggle_status`, { status: 'open' });
  }

  /** No initial message on purpose: on a WhatsApp inbox it would be sent to the contact. */
  async createConversation(inboxId: number, sourceId: string): Promise<number> {
    const created = await this.request('POST', '', { inbox_id: inboxId, source_id: sourceId });
    const id = Number(created?.id);
    if (!id) throw new Error('Chatwoot did not return a conversation id');
    return id;
  }

  async sendNote(id: number, content: string): Promise<void> {
    await this.request('POST', `/${id}/messages`, { content, message_type: 'outgoing', private: true });
  }
}
