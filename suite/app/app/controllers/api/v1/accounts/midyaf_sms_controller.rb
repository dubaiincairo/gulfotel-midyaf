# frozen_string_literal: true

# Midyaf: text messages, see config/initializers/midyaf_sms.rb.
# Everybody: a booking confirmation to the guest of a chat they may open, and "the guest agreed / asked to stop". The page itself: administrators only.
class Api::V1::Accounts::MidyafSmsController < Api::V1::Accounts::BaseController
  S = MidyafSms
  SETTINGS = %w[connect forget save switch text refresh].freeze

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action { head :forbidden unless Current.user.is_a?(User) && Current.account_user }
  rescue_from(S::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    return render json: { on: S.ready?(set), admin: admin? } if params[:view].blank?
    return render json: chat_view if params[:view] == 'chat'
    return head :forbidden unless admin?

    case params[:view]
    when 'set' then render json: state
    when 'messages' then render json: messages
    when 'people' then render json: people
    when 'ads' then render json: ads
    else head :unprocessable_entity
    end
  end

  def create
    what = params[:do].to_s
    return for_guest(what) if params[:chat].present?
    return head :forbidden unless admin?
    return demo if SETTINGS.include?(what) && MidyafDemo.on?(Current.account)

    send("do_#{what}") if respond_to?("do_#{what}", true)
    head :unprocessable_entity unless performed?
  end

  private

  def admin?
    Current.account_user.administrator?
  end

  def set
    @set ||= S.settings
  end

  # as everywhere in the demo hotel: settings can be looked at, not changed
  def demo
    render json: { error: 'demo' }, status: :forbidden
  end

  # ---- in a chat
  def chat
    @chat ||= Current.account.conversations.find_by!(display_id: params[:chat]).tap { |c| authorize c, :show? }
  end

  def chat_view
    guest = chat.contact
    to = S.mobile(guest&.phone_number)
    ok = to && MidyafLog.find('smsok', to, Current.account.id)
    { on: S.ready?(set), mobile: to, name: guest&.name, remind: S.ready?(set) && set.dig('remind', 'on') == true, ads: ok && { yes: ok['data']['yes'], at: ok['at'].to_i }, texts: texts.select { |t| %w[confirm remind].include?(t[:what]) },
      last: to ? MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND data->>'to' = ? ORDER BY id DESC LIMIT 5", Current.account.id, to).map { |r| line(r) } : [] }
  end

  def for_guest(what)
    guest = chat.contact
    case what
    when 'send'
      sent = S.confirm(Current.account, params.merge(to: nil), user: Current.user, chat: chat, contact: guest)
      raise S::Failed, sent['why'] || 'refused' if sent['state'] == 'failed'

      S.tell(chat, "رسالة نصية إلى الضيف:\n#{sent['text']}", Current.user)
    when 'agree' then S.agree(Current.account, guest&.phone_number, true, how: params[:how], said: params[:said], user: Current.user, contact: guest, chat: chat)
    when 'stop' then S.agree(Current.account, guest&.phone_number, false, how: 'whatsapp', said: params[:said], user: Current.user, contact: guest, chat: chat)
    else return head :unprocessable_entity
    end
    render json: chat_view
  end

  # ---- the page
  def texts
    S::TEXTS.keys.product(S::LANGS).map do |what, lang|
      body = S.text_of(set, what, lang)
      { what: what, lang: lang, body: body, ref: set.dig('texts', "#{what}.#{lang}", 'ref'), own: set.dig('texts', "#{what}.#{lang}", 'body').present?, vars: S::TEXTS[what][:vars] }
    end
  end

  # the key only as "saved"
  def state
    { on: S.ready?(set), saved: set['key'].present?, provider: set['provider'], sender: set['sender'], ad: set['ad'], name: set['name'].presence, brand: Current.account.name, price: set['price'] || S::PRICE[set['provider']], own_price: set['price'].present?, prices: S::PRICE,
      limit: set['limit'] || 200, remind: { on: false, days: 1, hour: 11 }.merge(set['remind'].to_h.symbolize_keys), backup: set['backup'] == true, thanks: set['thanks'] != false, tested: set['tested'], texts: texts,
      hook: (set['provider'] == 'taqnyat' && set['hook']) ? "#{MidyafSignin.home}/midyaf/sms/#{set['hook']}" : nil, phrase: set['provider'] == 'taqnyat' ? set['phrase'] : nil, live: S.look, codes: MidyafCodes.settings(Current.account.id).dig('sms', 'key').present?, demo: MidyafDemo.on?(Current.account) }
  end

  def line(row)
    d = row['data']
    { id: row['id'], at: row['at'].to_i, who: row['user_id'], chat: row['chat'] }.merge(d.slice('to', 'what', 'lang', 'text', 'parts', 'cost', 'state', 'why', 'name', 'done').symbolize_keys).merge(due: d['at'])
  end

  def messages
    state = params[:state].to_s[/\A[a-z]{1,12}\z/]
    more = params[:before].to_i.positive? ? "AND id < #{params[:before].to_i}" : ''
    more += " AND data->>'state' = '#{state}'" if state
    rows = MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' #{more} ORDER BY id DESC LIMIT 51", Current.account.id)
    sums = MidyafLog.run("SELECT count(*) AS n, data->>'state' AS s, sum((data->>'parts')::int) AS p, '{}' AS data FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND at > now() - interval '30 days' GROUP BY 2", Current.account.id)
    price = (set['price'] || S::PRICE[set['provider']]).to_f
    gone = sums.select { |r| %w[sent delivered unknown].include?(r['s']) }
    { on: S.ready?(set), saved: set['key'].present?, more: rows.size > 50, list: rows.first(50).map { |r| line(r) }, counts: sums.to_h { |r| [r['s'], r['n'].to_i] }, cost: (gone.sum { |r| r['p'].to_i } * price).round(2), remind: set.dig('remind', 'on') == true, texts: texts }
  end

  def people
    counts = MidyafLog.run("SELECT count(*) AS n, data->>'yes' AS y, '{}' AS data FROM (SELECT DISTINCT ON (ref) * FROM midyaf_log WHERE account_id = ? AND kind = 'smsok' ORDER BY ref, id DESC) x GROUP BY 2", Current.account.id).to_h { |r| [r['y'], r['n'].to_i] }
    list = S.agreed(Current.account.id, yes: { 'yes' => true, 'no' => false }[params[:only]], find: params[:find].to_s.strip.first(60), limit: 100)
    { yes: counts['true'].to_i, no: counts['false'].to_i, list: list.map { |r| { id: r['id'], to: r['ref'], at: r['at'].to_i, who: r['user_id'], chat: r['chat'] }.merge(r['data'].slice('yes', 'how', 'said', 'name').symbolize_keys) } }
  end

  def ads
    rows = MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'smsad' ORDER BY id DESC LIMIT 60", Current.account.id)
    all = S.agreed(Current.account.id, yes: true)
    { list: rows.map { |r| S.ad_view(Current.account, set, r, all) }, ad: set['ad'], provider: set['provider'], price: set['price'] || S::PRICE[set['provider']] || S::PRICE['taqnyat'], ramadan: S::RAMADAN, tags: tags(all), yes: all.size }
  end

  # only tags that somebody who agreed really has
  def tags(people)
    chats = Current.account.conversations.where(contact_id: people.filter_map { |r| r['data']['contact'] })
    Current.account.labels.order(:title).pluck(:title) & ActsAsTaggableOn::Tag.joins(:taggings).where(taggings: { taggable_type: 'Conversation', taggable_id: chats.select(:id) }).distinct.pluck(:name)
  end

  # ---- administrators
  def done(view = state)
    @set = nil
    render json: view.is_a?(Symbol) ? send(view) : view
  end

  def settle(name)
    MidyafLog.act('Sms', 'update', name: name)
    done(:state)
  end

  def do_connect
    S.connect(params)
    settle('connect')
  end

  def do_forget
    S.forget
    settle('forget')
  end

  def do_save
    S.save(params)
    settle('save')
  end

  def do_switch
    S.switch(S.flag(params[:on]))
    settle(S.flag(params[:on]) ? 'on' : 'off')
  end

  def do_text
    S.write_text(params[:what].to_s, params[:lang].to_s, params[:body], params[:ref])
    settle('text')
  end

  def do_refresh
    S.look(fresh: true)
    done(:state)
  end

  # one message to a typed number: a confirmation, or a trial of a saved text to the own mobile
  def do_send
    sent = S.confirm(Current.account, params, user: Current.user, contact: Current.account.contacts.find_by(phone_number: "+#{S.mobile(params[:to])}"))
    raise S::Failed, sent['why'] || 'refused' if sent['state'] == 'failed'

    done(:messages)
  end

  def do_cancel
    S.cancel(params[:id])
    done(:messages)
  end

  def do_agree
    S.agree(Current.account, params[:to], S.flag(params[:yes]), how: params[:how].presence || 'phone', said: params[:said], name: params[:name], user: Current.user, contact: Current.account.contacts.find_by(phone_number: "+#{S.mobile(params[:to])}"))
    done(:people)
  end

  def do_import
    got = S.import(Current.account, params[:list], yes: S.flag(params[:yes]), said: params[:said], user: Current.user)
    MidyafLog.act('SmsPeople', 'update', name: S.flag(params[:yes]) ? 'yes' : 'no', more: { count: got[:added] })
    done(people.merge(got: got))
  end

  def do_ad
    S.ad_save(Current.account, params, Current.user)
    done(:ads)
  end

  def do_ad_list
    csv = S.ad_list(Current.account, params[:id])
    done(ads.merge(csv: csv))
  end

  def do_ad_result
    S.ad_result(Current.account, params)
    done(:ads)
  end

  def do_ad_delete
    S.ad_delete(Current.account, params[:id])
    done(:ads)
  end
end
