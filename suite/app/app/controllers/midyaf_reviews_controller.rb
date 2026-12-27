# frozen_string_literal: true

# Midyaf: the way to Google and back when the hotels' Google account is connected, see config/initializers/midyaf_reviews.rb.
class MidyafReviewsController < ActionController::Base # rubocop:disable Rails/ApplicationController
  R = MidyafReviews
  PATH = '/midyaf/reviews'

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action { response.headers['Referrer-Policy'] = 'no-referrer' }
  rescue_from(R::Failed) { |e| finish(no: e.message) }

  def start
    return redirect_to("#{MidyafSignin.home}#{request.fullpath}", allow_other_host: true) unless request.host == URI(MidyafSignin.home).host

    url, note = R.leave(params[:t])
    cookies[R::COOKIE] = { value: note, httponly: true, secure: MidyafSignin.home.start_with?('https'), same_site: :lax, path: PATH, expires: 10.minutes.from_now }
    redirect_to url, allow_other_host: true
  end

  def callback
    @note = R.opened(cookies[R::COOKIE], params[:state])
    cookies.delete(R::COOKIE, path: PATH)
    raise R::Failed, params[:error] == 'access_denied' ? 'cancelled' : 'google' if params[:code].blank?
    raise R::Failed, 'old' unless AccountUser.exists?(account_id: @note['account'], user_id: @note['user'], role: :administrator)

    R.arrived(@note['account'], params[:code])
    finish(ok: 1)
  end

  private

  def finish(result)
    redirect_to @note ? "#{MidyafSignin.home}/app/accounts/#{@note['account'].to_i}/dashboard?reviews=1&#{result.to_query}" : "#{MidyafSignin.home}/app", allow_other_host: true
  end
end
