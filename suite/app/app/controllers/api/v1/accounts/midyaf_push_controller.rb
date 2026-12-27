# frozen_string_literal: true

# Midyaf: one test notification to the browser that asks, see config/initializers/midyaf_push.rb.
class Api::V1::Accounts::MidyafPushController < Api::V1::Accounts::BaseController
  def create
    render json: { result: MidyafPush.test(current_user, Current.account, params[:endpoint].to_s) }
  end
end
