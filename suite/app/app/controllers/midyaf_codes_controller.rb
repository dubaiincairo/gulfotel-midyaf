# frozen_string_literal: true

# Midyaf: the sign-in page asks for a code and hands it in, see config/initializers/midyaf_codes.rb.
class MidyafCodesController < ActionController::Base # rubocop:disable Rails/ApplicationController
  C = MidyafCodes
  MANY = 60 # requests from one address in ten minutes; a hotel's staff share one address

  skip_forgery_protection # no session here: the cookie below is strict, and the request must come from our own page
  wrap_parameters false
  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action :ours, :slow_down
  rescue_from(C::Failed, MidyafSignin::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def create
    to = C.clean(params[:to]) or raise C::Failed, 'number'
    id = C.ask(to, params[:way].to_s, params[:lang].to_s, was: cookies[C::COOKIE])
    cookies[C::COOKIE] = { value: id, httponly: true, secure: MidyafSignin.home.start_with?('https'), same_site: :strict, path: '/midyaf/sign-in/code', expires: C::LIVE.seconds.from_now }
    render json: { again: C::AGAIN, live: C::LIVE }
  end

  def check
    data = C.check(cookies[C::COOKIE], params[:code])
    raise C::Failed, 'old' if data['trial']

    user = MidyafSignin.member(data['account'], User.find_by(id: data['user'])&.email.to_s)
    raise C::Failed, 'mfa' if user.mfa_enabled?

    cookies.delete(C::COOKIE, path: '/midyaf/sign-in/code')
    render json: { url: "#{MidyafSignin.home}/app/login?#{{ email: ERB::Util.url_encode(user.email), sso_auth_token: user.generate_sso_auth_token, sso_account_id: data['account'] }.to_query}" }
  end

  private

  def ours
    from = URI.parse(request.headers['Origin'].to_s).host
    head :forbidden unless request.content_mime_type == :json && from.present? && from == request.host
  rescue URI::InvalidURIError
    head :forbidden
  end

  def slow_down
    raise C::Failed, 'slow' if C.count("MIDYAF_CODE::from::#{request.remote_ip}", 600) > MANY
  end
end
