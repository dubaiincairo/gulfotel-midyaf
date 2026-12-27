# frozen_string_literal: true

# Midyaf: look of the sign-in and start pages, see config/initializers/midyaf_look.rb. Every member reads it, administrators change it.
class Api::V1::Accounts::MidyafLookController < Api::V1::Accounts::BaseController
  L = MidyafLook

  before_action(only: %i[create destroy domain save_domain]) { head :forbidden unless Current.account_user&.administrator? }
  rescue_from(L::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    render json: L.look(Current.account.id)
  end

  def create
    if params[:part].to_s == 'brand'
      L.save_brand(Current.account.id, params)
    else
      L.save(Current.account.id, params[:part].to_s, params)
    end
    done('update')
  end

  # the company's own address: where it stands, and saving it
  def domain
    render json: L.domain_state(Current.account.id)
  end

  def save_domain
    L.save_domain(Current.account.id, params[:domain])
    MidyafLog.act('Look', 'update', name: 'domain') if defined?(MidyafLog)
    render json: L.domain_state(Current.account.id)
  end

  def destroy
    L.forget(Current.account.id, params[:part].to_s)
    done('destroy')
  end

  private

  def done(does)
    MidyafLog.act('Look', does, name: params[:part].to_s) if defined?(MidyafLog)
    render json: L.look(Current.account.id)
  end
end
