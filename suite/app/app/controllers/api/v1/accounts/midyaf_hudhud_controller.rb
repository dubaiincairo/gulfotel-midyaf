# frozen_string_literal: true

# Midyaf: Captain Hudhud, see config/initializers/midyaf_hudhud.rb.
#   GET  …/midyaf_hudhud                -> settings (administrators; keys only as "connected" and the last four signs)
#        ?chat=<number>                    -> what the panel in a chat shows    ?days=7|30|90 -> results and topics (administrators)
#   POST … do=ask|hear|suggest|remember|memory_add|memory_delete|translate|voice, chat=<number>   -> employees, only for chats they may open
#        do=auto|switches|topic_save|topic_delete|topics_read|situation_save|situation_delete|voice_key|rooms_key  -> administrators
# Long work answers { job }; its result comes from …/midyaf_assistant?job=<id>.
class Api::V1::Accounts::MidyafHudhudController < Api::V1::Accounts::BaseController
  IN_CHAT = %w[ask hear suggest remember memory_add memory_delete translate voice].freeze
  SETTINGS = %w[auto switches topic_save topic_delete topics_read situation_save situation_delete voice_key rooms_key].freeze
  LIMITS = { 'topics' => 12, 'situations' => 20 }.freeze

  rescue_from MidyafAssistant::Failed do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def show
    return render json: panel if params[:chat].present?
    return head :forbidden unless admin?

    params[:days].present? ? render(json: results) : render(json: settings)
  end

  def create
    action = params[:do].to_s
    return head :unprocessable_entity unless (IN_CHAT + SETTINGS).include?(action)
    return head :forbidden if SETTINGS.include?(action) && !admin?

    send("do_#{action}")
  end

  private

  # ---- in a chat
  def chat
    @chat ||= Current.account.conversations.find_by!(display_id: params[:chat].to_i).tap do |found|
      authorize found, :show?
      raise ActiveRecord::RecordNotFound if MidyafColleagues.private_chat?(found)
    end
  end

  def scope
    found = Conversations::PermissionFilterService.new(Current.account.conversations, Current.user, Current.account).perform
    found.where.not(inbox_id: Current.account.inboxes.where(name: MidyafColleagues::INBOX_NAME).select(:id))
  end

  def panel
    silent = chat.messages.joins(:attachments).where(attachments: { file_type: :audio }).where("COALESCE(attachments.meta ->> 'transcribed_text', '') = ''").count
    { ready: MidyafClaude.key.present?, guest: chat.contact&.name, memory: MidyafHudhud.memory(chat.contact), silent: silent, voice: MidyafHudhud.data['keys']['voice'].present?,
      auto: MidyafHudhud.duty(chat).present?, visit: MidyafHudhud.visit(chat), labels: chat.label_list, importance: chat.priority }
  end

  def do_ask
    turns = Array(params[:messages]).last(12).map { |m| { role: m[:role].to_s, content: MidyafAssistant.clean(m[:content], 2000) } }
    turns.shift while turns.any? && turns.first[:role] != 'user'
    raise MidyafAssistant::Failed, 'empty' unless turns.any? && turns.last[:role] == 'user' && turns.all? { |t| %w[user assistant].include?(t[:role]) && t[:content].present? }

    here = params[:chat].present? ? chat : nil
    lang = params[:lang].to_s == 'en' ? 'en' : 'ar'
    page = params[:page].to_s[%r{\A[\w/-]{1,80}\z}]
    user = Current.user
    account = Current.account
    mine = scope
    work { |tell| MidyafHudhudAgent.new(user, account, mine, here: here, lang: lang, page: page, tell: tell).ask(turns) }
  end

  # What the person said to Hudhud, as text in his question box. The sound is not kept.
  def do_hear
    raise MidyafAssistant::Failed, 'no_voice' unless MidyafHudhud.key('voice')

    sound = params[:sound]
    raise MidyafAssistant::Failed, 'voice' unless sound.respond_to?(:read) && sound.size.between?(500, 4.megabytes) && sound.content_type.to_s.start_with?('audio/')

    limited!
    said = MidyafHudhud.write_out(sound.tempfile, 'said.webm', sound.content_type)
    MidyafHudhud.count('voice')
    render json: { text: said }
  end

  def do_suggest
    here = chat
    lang = params[:lang].to_s == 'ar' ? 'ar' : 'en'
    work { MidyafHudhud.suggest(here, lang) }
  end

  def do_remember
    here = chat
    work do
      MidyafHudhud.remember(here)
      { 'memory' => MidyafHudhud.memory(here.contact) }
    end
  end

  def do_memory_add
    raise MidyafAssistant::Failed, 'empty' if params[:text].to_s.strip.length < 4

    MidyafHudhud.add_memory(chat.contact, params[:text], chat.display_id, Current.user.id)
    render json: panel
  end

  def do_memory_delete
    MidyafHudhud.drop_memory(chat.contact, params[:id].to_s)
    render json: panel
  end

  def do_translate
    here = chat
    lang = params[:lang].to_s == 'ar' ? 'ar' : 'en'
    work { MidyafHudhud.translate_chat(here, lang) }
  end

  def do_voice
    raise MidyafAssistant::Failed, 'no_voice' unless MidyafHudhud.key('voice')

    sounds = chat.messages.joins(:attachments).where(attachments: { file_type: :audio }).reorder(id: :desc).distinct.limit(10).to_a
    limited!
    render json: { job: MidyafAssistant.start { sounds.each { |m| MidyafHudhud.listen(m) } && { 'done' => true } } }
  end

  def work(&)
    raise MidyafAssistant::Failed, 'no_key' unless MidyafClaude.key

    limited!
    render json: { job: MidyafAssistant.start(&) }
  end

  def limited!
    asked = Rails.cache.increment("midyaf_assistant/asked/#{Current.user.id}/#{Time.current.to_i / 3600}", 1, expires_in: 1.hour).to_i
    raise MidyafAssistant::Failed, 'busy' if asked > 60
  end

  # ---- administrators
  def do_auto
    known = MidyafHudhud.teams(Current.account).pluck(:id)
    inboxes = MidyafHudhud.guest_inboxes(Current.account).pluck(:id)
    times = %w[from to].index_with { |k| params[k].to_s[/\A([01]\d|2[0-3]):[0-5]\d\z/] }
    raise MidyafAssistant::Failed, 'hours' if times.value?(nil)

    wish = { 'mode' => %w[off trial live].include?(params[:mode]) ? params[:mode] : 'off', 'teams' => Array(params[:teams]).map(&:to_i) & known, 'inboxes' => Array(params[:inboxes]).map(&:to_i) & inboxes,
             'close' => [0, 6, 12, 24].include?(params[:close].to_i) ? params[:close].to_i : 0 }.merge(times)
    raise MidyafAssistant::Failed, 'where' if wish['mode'] != 'off' && (wish['teams'].empty? || wish['inboxes'].empty?)
    raise MidyafAssistant::Failed, 'no_key' if wish['mode'] != 'off' && !MidyafClaude.key

    words = %w[hello_ar hello_en hand_ar hand_en].index_with { |k| MidyafAssistant.clean(params[k], 300) }
    raise MidyafAssistant::Failed, 'words' if words.values.any?(&:empty?)

    MidyafHudhud.change { |now| now['auto'] = wish.merge(words) }
    render json: settings
  end

  def do_switches
    MidyafHudhud.change { |now| %w[memory translate voice].each { |k| now['switches'][k] = ActiveModel::Type::Boolean.new.cast(params[k]) unless params[k].nil? } }
    render json: settings
  end

  def do_topic_save
    store('topics', { 'name' => MidyafAssistant.clean(params[:name], 60), 'about' => MidyafAssistant.clean(params[:about], 300) }, %w[name])
  end

  def do_situation_save
    store('situations', { 'when' => MidyafAssistant.clean(params[:when], 300), 'do' => MidyafAssistant.clean(params[:then], 1500), 'on' => params[:on].to_s != 'false' }, %w[when do])
  end

  def do_topic_delete
    drop('topics')
  end

  def do_situation_delete
    drop('situations')
  end

  def do_topics_read
    raise MidyafAssistant::Failed, 'no_topics' if MidyafHudhud.data['topics'].empty?

    account = Current.account
    work { MidyafHudhud.sort_all(account) }
  end

  # An empty key disconnects. The key is tried once before it is kept.
  def do_voice_key
    connect('voice') do |key|
      answer = HTTParty.get('https://api.elevenlabs.io/v1/models', headers: { 'xi-api-key' => key }, timeout: 15)
      raise MidyafAssistant::Failed, 'bad_voice_key' unless answer.code == 200
    end
  end

  def do_rooms_key
    slug = params[:branch].to_s
    raise MidyafAssistant::Failed, 'where' unless MidyafHudhud.branches.key?(slug)

    hotel = params[:hotel].to_s[/\A\d{1,11}\z/]
    connect("rooms_#{slug}", { 'hotel' => hotel }) do |key|
      raise MidyafAssistant::Failed, 'rooms_key' unless hotel

      MidyafHudhud.rooms(hotel, key, Time.current.in_time_zone(MidyafHudhud::ZONE).to_date + 7, 1, 2)
    end
  end

  def connect(name, more = {})
    key = params[:key].to_s.strip
    if key.empty?
      MidyafHudhud.change { |now| now['keys'].delete(name) }
    else
      raise MidyafAssistant::Failed, 'key_shape' unless key.match?(/\A[!-~]{8,300}\z/)

      yield key
      MidyafHudhud.change { |now| now['keys'][name] = more.merge('key' => MidyafClaude.crypt.encrypt_and_sign(key), 'last4' => key.last(4)) }
    end
    render json: settings
  rescue SocketError, Timeout::Error, SystemCallError, OpenSSL::SSL::SSLError
    raise MidyafAssistant::Failed, 'unreachable'
  end

  def store(list, fields, needed)
    raise MidyafAssistant::Failed, 'empty' if fields.values_at(*needed).any?(&:blank?)

    MidyafHudhud.change do |now|
      old = now[list].find { |x| x['id'] == params[:id].to_s }
      raise MidyafAssistant::Failed, 'full' if !old && now[list].size >= LIMITS[list]

      old ? old.merge!(fields) : now[list] << fields.merge('id' => MidyafAssistant.id)
    end
    render json: settings
  end

  def drop(list)
    MidyafHudhud.change { |now| now[list].reject! { |x| x['id'] == params[:id].to_s } }
    render json: settings
  end

  def settings
    now = MidyafHudhud.data
    now.except('keys', 'use').merge(ready: MidyafClaude.key.present?, keys: now['keys'].transform_values { |k| k.except('key') },
                                    branches: MidyafHudhud.teams(Current.account).map { |t| { id: t.id, name: t.name } },
                                    channels: MidyafHudhud.guest_inboxes(Current.account).order(:id).map { |i| { id: i.id, name: i.name, type: i.channel_type } })
  end

  def results
    days = [7, 30, 90].include?(params[:days].to_i) ? params[:days].to_i : 30
    MidyafHudhud.report(Current.account, days).merge(topics: MidyafHudhud.topics(Current.account, days), unread: MidyafHudhud.data['topics'].any? ? MidyafHudhud.unread(Current.account).count : 0)
  end

  def admin?
    Current.account_user&.administrator?
  end
end
