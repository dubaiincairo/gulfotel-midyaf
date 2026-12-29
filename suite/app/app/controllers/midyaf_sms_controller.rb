# frozen_string_literal: true

# Midyaf: the address where Taqnyat tells a hotel that a text message arrived, see config/initializers/midyaf_sms.rb.
# The address itself is the secret; the answer is the pass phrase the hotel typed at Taqnyat.
class MidyafSmsController < ActionController::Base # rubocop:disable Rails/ApplicationController
  skip_forgery_protection
  wrap_parameters false

  def create
    return head :payload_too_large if request.content_length.to_i > 512.kilobytes

    said = JSON.parse(request.raw_post) rescue request.request_parameters.to_h # rubocop:disable Style/RescueModifier
    phrase = MidyafSms.told(params[:token], said) or return head :not_found
    response.headers['Cache-Control'] = 'no-store'
    render plain: phrase
  end
end
