# frozen_string_literal: true

# Midyaf: what the menu bot asks from inside the server, see config/initializers/midyaf_base.rb. Everybody else gets "not found".
class MidyafInsideController < ActionController::API
  def hotels
    return head :not_found unless MidyafBase.asked_by_bot?(request)

    response.headers['Cache-Control'] = 'no-store'
    render json: MidyafBase.hotels
  end
end
