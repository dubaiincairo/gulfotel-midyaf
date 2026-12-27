# frozen_string_literal: true

# Midyaf: the way out to the company account and back, see config/initializers/midyaf_signin.rb.
class MidyafSigninController < ActionController::Base # rubocop:disable Rails/ApplicationController
  S = MidyafSignin
  MANY = 60 # visits from one address in ten minutes; a hotel's staff share one address

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action { response.headers['Referrer-Policy'] = 'no-referrer' }
  before_action :slow_down
  rescue_from(S::Failed, MidyafMailbox::Failed) { |e| leave_with(e.message) }

  def start
    # the cookie must belong to the address the provider sends people back to
    unless request.host == URI(S.home).host
      from = S.own(request.host)
      return redirect_to("#{S.home}/midyaf/sign-in/start?#{params.permit(:email, :try, :mail).to_h.merge(from ? { from: from } : {}).to_query}", allow_other_host: true)
    end
    @from = S.own(params[:from])

    if params[:mail].present? # somebody connects their own mailbox, see midyaf_mailbox.rb
      person = MidyafMailbox.ticket_of(params[:mail])
      url, note = MidyafMailbox.leave(person['account'], person['user'], from: @from)
      return go(url, note)
    end
    trial = params[:try].present? ? S.trial_of(params[:try]) : nil
    url, note = S.leave(trial ? trial['account'] : S.account_for(params[:email], @from), trial: trial && trial['user'], from: @from)
    go(url, note)
  end

  def callback
    note = S.opened(cookies[S::COOKIE], params[:state])
    @trial = note['trial'] && note
    @from = note['from']
    @account = note['account']
    cookies.delete(S::COOKIE, path: '/midyaf/sign-in')
    return mail_back(note) if note['mail']

    raise S::Failed, params[:error] == 'access_denied' ? 'cancelled' : 'provider' if params[:code].blank?

    email = S.address(note['account'], params[:code])
    if @trial
      S.tested(note['account'])
      return redirect_to(page(ok: email), allow_other_host: true)
    end
    user = S.member(note['account'], email)
    redirect_to "#{door}/app/login?#{{ email: ERB::Util.url_encode(user.email), sso_auth_token: user.generate_sso_auth_token, sso_account_id: note['account'] }.to_query}", allow_other_host: true
  end

  private

  def door
    S.door(@from, @account)
  end

  def go(url, note)
    cookies[S::COOKIE] = { value: note, httponly: true, secure: request.ssl? || S.home.start_with?('https'), same_site: :lax, path: '/midyaf/sign-in', expires: 10.minutes.from_now }
    redirect_to url, allow_other_host: true
  end

  # the page itself, signed in as the same person, picks the key up
  def mail_back(note)
    raise MidyafMailbox::Failed, params[:error] == 'access_denied' ? 'cancelled' : 'provider' if params[:code].blank?

    redirect_to "#{door}/app/accounts/#{note['account'].to_i}/dashboard?#{{ mail: 1, done: MidyafMailbox.arrived(note, params[:code]) }.to_query}", allow_other_host: true
  rescue MidyafMailbox::Failed => e
    redirect_to "#{door}/app/accounts/#{note['account'].to_i}/dashboard?#{{ mail: 1, no: e.message }.to_query}", allow_other_host: true
  end

  def page(result)
    "#{door}/app/accounts/#{@trial['account']}/dashboard?signin=1&#{result.to_query}"
  end

  def leave_with(why)
    Rails.logger.warn("[sign-in] #{why}")
    redirect_to @trial ? page(no: why) : "#{door}/app/login?sb_no=#{ERB::Util.url_encode(why)}", allow_other_host: true
  end

  def slow_down
    key = "MIDYAF_SIGNIN::#{request.remote_ip}"
    count = Redis::Alfred.incr(key).to_i
    Redis::Alfred.expire(key, 600) if count == 1
    redirect_to "#{S.home}/app/login?sb_no=slow", allow_other_host: true if count > MANY
  end
end
