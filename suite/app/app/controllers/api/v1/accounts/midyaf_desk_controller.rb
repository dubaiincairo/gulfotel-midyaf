# frozen_string_literal: true

# Midyaf: the tickets of the signed-in person, see config/initializers/midyaf_desk.rb.
class Api::V1::Accounts::MidyafDeskController < Api::V1::Accounts::BaseController
  def show
    return head(:forbidden) unless Current.user.is_a?(User)

    render json: MidyafDesk.list(Current.account, Current.user, who: params[:who].to_s, status: params[:status].to_s, start: params[:start])
  end
end
