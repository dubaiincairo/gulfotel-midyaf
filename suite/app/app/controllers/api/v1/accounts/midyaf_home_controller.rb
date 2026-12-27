# frozen_string_literal: true

# Midyaf: figures of the start page for the signed-in person, see config/initializers/midyaf_home.rb.
class Api::V1::Accounts::MidyafHomeController < Api::V1::Accounts::BaseController
  def show
    return head(:forbidden) unless Current.user.is_a?(User)

    return render(json: MidyafHome.fresh(Current.account, Current.user)) if params[:new]

    days = params[:days].to_i == 7 ? 7 : 30
    zone = ActiveSupport::TimeZone[params[:zone].to_s[0, 60]] || Time.zone
    key = ['sb_home', 1, Current.account.id, Current.user.id, Current.account_user&.role, days, zone.tzinfo.name]
    render json: Rails.cache.fetch(key, expires_in: 2.minutes) { MidyafHome.numbers(Current.account, Current.user, days, zone) }
  end
end
