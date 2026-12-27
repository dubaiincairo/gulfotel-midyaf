# frozen_string_literal: true

# Midyaf: video meetings for signed-in staff, see config/initializers/midyaf_meet.rb.
class Api::V1::Accounts::MidyafMeetController < Api::V1::Accounts::BaseController
  rescue_from MidyafMeet::Failed do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def show
    render json: state
  end

  def list
    render json: { configured: MidyafMeet.access.present?, meetings: MidyafMeet.mine(Current.account, Current.user, quick: params[:quick].present?) }
  end

  def create
    case params[:do]
    when 'room'
      raise MidyafMeet::Failed, 'off' unless MidyafMeet.access

      code, meeting = MidyafMeet.new_room(Current.account, Current.user, wish)
      MidyafMeet.tell(Current.account, Current.user, code, meeting, meeting['people'], 'new')
      render json: { room: code }
    when 'change' then change
    when 'cancel'
      gone = MidyafMeet.cancel(params[:room].to_s, Current.account, Current.user)
      MidyafMeet.tell(Current.account, Current.user, params[:room], gone, gone['people'], 'cancelled') if gone['at'].to_i > Time.now.to_i
      render json: { ok: true }
    when 'invite'
      MidyafMeet.invite(params[:room].to_s, Current.account, Current.user, params[:people])
      render json: { ok: true }
    when 'join' then render json: MidyafMeet.join(params[:room], params[:name], Current.user, Current.account)
    when 'host' then render json: MidyafMeet.host(Current.account, params[:room], params[:what], params[:who], params[:track])
    when 'key'
      return head :forbidden unless super_admin?

      url = params[:url].to_s.strip.downcase.chomp('/').sub(/\Ahttps:/, 'wss:')
      key, secret = params.values_at(:key, :secret).map { |x| x.to_s.strip }
      raise MidyafMeet::Failed, 'format' unless key.match?(/\A\w{8,64}\z/) && secret.match?(/\A[\x21-\x7E]{20,200}\z/)

      MidyafMeet.check(url, key, secret)
      MidyafMeet.save(url, key, secret)
      render json: state
    else
      head :unprocessable_entity
    end
  end

  def destroy
    return head :forbidden unless super_admin?

    MidyafMeet.row&.destroy!
    render json: state
  end

  private

  def wish
    params.permit(:title, :at, :minutes, :later, :ask, people: []).to_h.with_indifferent_access
  end

  # new people get the invitation; everybody else hears only about a new time
  def change
    before, after = MidyafMeet.change(params[:room].to_s, Current.account, Current.user, wish)
    fresh = after['people'] - Array(before['people'])
    MidyafMeet.tell(Current.account, Current.user, params[:room], after, fresh, 'new')
    MidyafMeet.tell(Current.account, Current.user, params[:room], after, after['people'] - fresh, 'moved') if after['at'] && after['at'] != before['at']
    render json: { ok: true }
  end

  def state
    { configured: MidyafMeet.access.present?, can_edit: super_admin?, url: super_admin? ? MidyafMeet.settings[:url] : nil, name: Current.user.name }
  end

  def super_admin?
    Current.user.is_a?(SuperAdmin)
  end
end
