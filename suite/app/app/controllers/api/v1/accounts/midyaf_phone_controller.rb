# frozen_string_literal: true

# Midyaf: the Bevatel phone in the browser, see config/initializers/midyaf_phone.rb.
class Api::V1::Accounts::MidyafPhoneController < Api::V1::Accounts::BaseController
  P = MidyafPhone

  before_action { response.headers['Cache-Control'] = 'no-store' }
  rescue_from(P::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    render json: state
  end

  def calls
    return head :forbidden unless ext

    list = P.calls(Current.account, ext)
    names = guests(list.pluck(:phone))
    render json: { calls: list.map { |c| c.merge(name: names[c[:phone]]) } }
  rescue MidyafBevatel::Failed => e
    render json: { calls: [], error: e.message }
  end

  def create
    case params[:do]
    when 'provider', 'numbers', 'queues', 'line', 'line_delete' then admin? ? set_up : head(:forbidden)
    when 'who' then ext || admin? ? render(json: who(params[:number].to_s)) : head(:forbidden)
    when 'note' then ext ? note : head(:forbidden)
    when 'claim', 'beat', 'free', 'dial' then ext ? device : head(:forbidden)
    else head :unprocessable_entity
    end
  end

  private

  def mine
    @mine ||= P.line(Current.account, Current.user) || []
  end

  def ext
    mine[0]
  end

  def desk?
    mine.dig(1, 'mode') == 'desk'
  end

  def admin?
    Current.account_user&.administrator? || Current.user.is_a?(SuperAdmin)
  end

  def state
    now = P.settings(Current.account)
    people = User.where(id: now['lines'].values.filter_map { |l| l['user'] }).index_by(&:id)
    { line: ext && { ext: ext, mode: desk? ? 'desk' : 'web', ready: P.ready?(now, desk? ? now['dialer'] : ext) }, can_edit: admin?, numbers: now['numbers'], queues: now['queues'],
      main: now.dig('provider', 'main'), kind: now.dig('provider', 'kind'), team: now['lines'].map { |e, l| { ext: e, queue: l['queue'], name: people[l['user']]&.name } } }.merge(admin? ? { setup: setup(now) } : {})
  end

  # for the settings page; passwords only as "saved"
  def setup(now)
    { provider: now['provider'].except('turn_pass').merge('turn_saved' => now.dig('provider', 'turn_pass').present?),
      lines: now['lines'].map { |e, l| { ext: e, queue: l['queue'], user: l['user'], also: Array.wrap(l['also']), mode: l['mode'] || 'web', password: P.ready?(now, e), old: l['ha1'].present? && !P.ready?(now, e), dialer: now['dialer'] == e } },
      records: { saved: MidyafBevatel.key.present?, last4: MidyafBevatel.settings[:last4] } }
  end

  def set_up
    account = Current.account
    case params[:do]
    when 'provider' then P.save_provider(account, params)
    when 'numbers' then P.save_numbers(account, params)
    when 'queues' then P.save_queues(account, params[:queues])
    when 'line_delete' then P.delete_line(account, params[:ext].to_s)
    when 'line'
      password = params[:password].to_s.strip
      raise P::Failed, 'format' unless password.empty? || password.match?(/\A[\x21-\x7E]{6,100}\z/)

      P.save_line(account, params[:was].to_s, params[:ext].to_s.strip, queue: params[:queue], user: params[:user].presence && account.users.find(params[:user]).id,
                                                                       also: account.users.where(id: Array.wrap(params[:also]).first(5)).pluck(:id),
                                                                       mode: params[:mode], password: password, dialer: P.yes(params[:dialer]))
    end
    @mine = nil
    render json: state
  end

  def device
    client = params[:client].to_s[/\A[\w-]{8,64}\z/] or return head(:unprocessable_entity)
    case params[:do]
    when 'claim'
      raise P::Failed, 'desk' if desk?
      return render json: { busy: true } unless P.claim(Current.account, ext, client, params[:force].present?)

      render json: { sip: P.sip(Current.account, ext) }
    when 'beat' then render json: { ok: P.beat(Current.account, ext, client) }
    when 'free'
      P.free(Current.account, ext, client)
      render json: { ok: true }
    when 'dial'
      from = desk? ? P.settings(Current.account)['dialer'] : ext
      raise P::Failed, 'no_dialer' if from.blank?

      render json: { sip: P.sip(Current.account, from), desk: desk? ? ext : nil }
    end
  end

  # ---- who is calling
  def guests(phones)
    Current.account.contacts.where(phone_number: phones.compact.uniq.map { |p| "+#{p}" }).pluck(:phone_number, :name).to_h { |phone, name| [phone.delete('+'), name] }
  end

  def guest(number)
    phone = MidyafBevatel.phone(number)
    phone && phone.length > 6 ? Current.account.contacts.find_by(phone_number: "+#{phone}") : nil
  end

  # guests' chats only: no tickets, no messages between colleagues
  def chats(contact)
    aside = Current.account.inboxes.where(name: ['Internal Tickets', MidyafColleagues::INBOX_NAME]).select(:id)
    MidyafFind.chats(Current.user, Current.account).where(contact_id: contact.id).where.not(inbox_id: aside).reorder(last_activity_at: :desc)
  end

  def who(number)
    digits = number.gsub(/\D/, '')
    lines = P.settings(Current.account)['lines']
    if lines.key?(digits)
      user = User.find_by(id: lines.dig(digits, 'user'))
      return { ext: digits, name: user&.name }
    end
    contact = guest(number) or return { phone: MidyafBevatel.phone(number) }

    seen = chats(contact)
    { phone: contact.phone_number.delete('+'), id: contact.id, name: contact.name, face: contact.avatar_url, email: contact.email, count: seen.count,
      chats: seen.limit(3).includes(:inbox).map { |c| chat(c) } }
  end

  def chat(conversation)
    last = conversation.messages.where(message_type: %i[incoming outgoing]).where(private: false).reorder(created_at: :desc).first
    { id: conversation.display_id, inbox: conversation.inbox.name, channel: conversation.inbox.channel_type, status: conversation.status, labels: conversation.cached_label_list_array,
      at: conversation.last_activity_at.to_i, by: last && (last.incoming? ? 'guest' : 'staff'), text: last&.content.to_s.squish.truncate(140) }
  end

  # ---- after the call
  def note
    text = params[:text].to_s.strip[0, 4000]
    contact = guest(params[:number].to_s)
    if contact.nil?
      name, phone = params[:name].to_s.strip[0, 120], MidyafBevatel.phone(params[:number].to_s)
      raise P::Failed, 'no_name' if name.blank? || phone.blank? || phone.length < 8

      contact = Current.account.contacts.create!(name: name, phone_number: "+#{phone}")
    end
    return render json: { contact: contact.id } if text.blank?

    last = chats(contact).first
    if last
      Messages::MessageBuilder.new(Current.user, last, ActionController::Parameters.new(content: text, private: true, message_type: 'outgoing')).perform
    else
      contact.notes.create!(content: text, account: Current.account, user: Current.user)
    end
    render json: { contact: contact.id, chat: last&.display_id }
  rescue ActiveRecord::RecordInvalid
    raise P::Failed, 'phone'
  end
end
