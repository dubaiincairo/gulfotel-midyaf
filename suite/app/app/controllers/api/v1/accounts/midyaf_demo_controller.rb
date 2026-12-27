# frozen_string_literal: true

# Midyaf: the demo data switch, see config/initializers/midyaf_demo.rb. Administrators only, and only for themselves.
class Api::V1::Accounts::MidyafDemoController < Api::V1::Accounts::BaseController
  before_action { head :forbidden unless Current.user.is_a?(User) && !authenticate_by_access_token? }

  def show
    render json: MidyafDemo.state(Current.account, Current.user)
  end

  def create
    return render(json: { go: Current.account.id }) if MidyafDemo.on?(Current.account)
    return head(:forbidden) unless Current.account_user&.administrator?

    demo = MidyafDemo.enter(Current.account, Current.user)
    render json: demo ? { go: demo } : { wait: true }
  end

  def destroy
    return render(json: { go: Current.account.id }) unless MidyafDemo.on?(Current.account)

    render json: { go: MidyafDemo.leave(Current.account, Current.user) }
  end
end
