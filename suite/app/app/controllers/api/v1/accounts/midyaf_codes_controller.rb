# frozen_string_literal: true

# Midyaf: settings of the sign-in codes, administrators of the account only, see config/initializers/midyaf_codes.rb.
class Api::V1::Accounts::MidyafCodesController < Api::V1::Accounts::BaseController
  C = MidyafCodes

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action { head :forbidden unless Current.account_user&.administrator? && Current.user.is_a?(User) }
  rescue_from(C::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    render json: state
  end

  def create
    id = Current.account.id
    way = C::WAYS.include?(params[:way]) ? params[:way] : 'wa'
    case params[:do]
    when 'wa' then C.whatsapp(id, params[:inbox])
    when 'sms' then C.sms(id, params)
    when 'forget' then C.forget(id)
    when 'switch' then C.switch(id, way, params[:on].to_s == 'true')
    when 'number' then C.number(id, params[:user].to_i, params[:to])
    when 'approve' then C.approve(id)
    when 'try'
      mine = C.settings(id)['numbers'].to_h[Current.user.id.to_s] or raise C::Failed, 'mine'
      return render json: { try: C.ask(mine, way, params[:lang].to_s, was: params[:try], trial: [id.to_s, Current.user.id]), again: C::AGAIN }
    when 'tried'
      data = C.check(params[:try], params[:code])
      raise C::Failed, 'old' unless data['trial'] && data['account'] == id.to_s && data['user'] == Current.user.id

      C.write(id) { |was| was.merge(way => was[way].to_h.merge('tested' => Time.now.to_i)) }
    else return head(:unprocessable_entity)
    end
    render json: state
  end

  private

  # the key only as "saved"
  def state
    set = C.settings(Current.account.id)
    wa, sms = C::WAYS.map { |w| set[w].to_h }
    { me: Current.user.id, numbers: set['numbers'].to_h, proposals: C.proposals(Current.account.id), companies: C::SMS, shared: MidyafSms.settings(Current.account.id).then { |s| s['provider'] if s['key'] }, registered: C::WORDS_IN, code_text: C::CODE_TEXT,
      senders: C.senders(Current.account.id).map { |i| { id: i.id, name: i.name, phone: i.channel.phone_number } },
      wa: wa.slice('inbox', 'template', 'on', 'tested').merge(trouble: C.trouble(Current.account.id, 'wa')),
      sms: sms.slice('provider', 'sender', 'id', 'text', 'on', 'tested').merge(saved: sms['key'].present?, trouble: C.trouble(Current.account.id, 'sms')) }
  end
end
