# frozen_string_literal: true

# Midyaf: lets whoever has a meeting link into that one meeting, see config/initializers/midyaf_meet.rb.
class MidyafMeetJoinController < ActionController::API
  WRONG = 30 # wrong codes from one address in ten minutes, then a pause: nobody can try codes until one fits

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action { render json: { error: 'slow' }, status: :too_many_requests if Redis::Alfred.get(key).to_i >= WRONG }

  rescue_from MidyafMeet::Failed do |e|
    if e.message == 'bad'
      Redis::Alfred.incr(key)
      Redis::Alfred.expire(key, 600)
    end
    render json: { error: e.message }, status: { 'ended' => 410, 'full' => 409, 'off' => 503 }[e.message] || 404
  end

  def show
    render json: MidyafMeet.info(params[:room])
  end

  def create
    render json: MidyafMeet.join(params[:room], params[:name].presence || 'Guest')
  end

  private

  def key
    "MIDYAF_MEET_WRONG::#{request.remote_ip}"
  end
end
