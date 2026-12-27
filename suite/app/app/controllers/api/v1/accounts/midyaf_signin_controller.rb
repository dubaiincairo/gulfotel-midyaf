# frozen_string_literal: true

# Midyaf: settings of the company sign-in, administrators of the account only, see config/initializers/midyaf_signin.rb.
class Api::V1::Accounts::MidyafSigninController < Api::V1::Accounts::BaseController
  S = MidyafSignin

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action { head :forbidden unless Current.account_user&.administrator? }
  rescue_from(S::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    render json: state
  end

  def create
    case params[:do]
    when 'save' then S.save(Current.account.id, params)
    when 'switch' then S.switch(Current.account.id, params[:on].to_s == 'true')
    when 'try'
      raise S::Failed, 'off' if S.settings(Current.account.id)['secret'].blank?

      return render json: { url: "#{S.home}/midyaf/sign-in/start?#{{ try: S.trial(Current.account.id, Current.user.id), from: S.own(request.host) }.compact.to_query}" }
    else return head(:unprocessable_entity)
    end
    render json: state
  end

  def destroy
    S.forget(Current.account.id)
    render json: state
  end

  private

  # the secret only as "saved"; members whose address does not fit keep their password
  def state
    set = S.settings(Current.account.id)
    fits, others = Current.account.users.order(:id).pluck(:id, :email).partition { |_, email| set['domains'].to_a.include?(email.split('@').last) }
    set.slice('provider', 'region', 'client', 'domains', 'on', 'tested').merge(saved: set['secret'].present?, back: S.back, home: S.home, regions: S::ZOHO.keys, fits: fits.size, others: others.map(&:first))
  end
end
