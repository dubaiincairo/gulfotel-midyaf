# frozen_string_literal: true

# Midyaf: call centre dashboard, see config/initializers/midyaf_bevatel.rb.
class Api::V1::Accounts::MidyafBevatelController < Api::V1::Accounts::BaseController
  before_action :administrator_only
  before_action :editors_only, except: [:show]

  def show
    return render json: state unless MidyafBevatel.key && params[:from].present?

    from = Date.iso8601(params[:from].to_s)
    to = [Date.iso8601(params[:to].to_s), MidyafBevatel.today].min
    return render json: { error: 'range' }, status: :unprocessable_entity if to < from || (to - from) > 30

    return report(from, to) if params[:report].present?

    calls = MidyafBevatel.calls(from, to, sync: params[:sync].present?)
    render json: state.merge(calls: calls, names: names(calls), now: Time.current.in_time_zone('Asia/Riyadh').strftime('%F %T'))
  rescue Date::Error
    render json: { error: 'range' }, status: :unprocessable_entity
  rescue MidyafBevatel::Failed => e
    render json: state.merge(error: e.message), status: :unprocessable_entity
  end

  def create
    key = params[:key].to_s.strip.sub(/\ABearer\s+/i, '')
    return render json: { error: 'format' }, status: :unprocessable_entity unless key.match?(/\A[\x21-\x7E]{16,4000}\z/)

    MidyafBevatel.get('summary/calls', key: key)
    MidyafBevatel.save(key)
    render json: state
  rescue MidyafBevatel::Failed => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def destroy
    MidyafBevatel.forget
    render json: state
  end

  private

  def report(from, to)
    return render json: { error: 'report' }, status: :unprocessable_entity unless MidyafBevatel::REPORTS.key?(params[:report])

    found = MidyafBevatel.report(params[:report], from, to, queue: params[:queue].to_s[/\A\d{1,8}\z/], page: params[:page].to_i.clamp(1, 1000), sync: params[:sync].present?)
    render json: state.merge(found, names: names(found[:rows].then { |rows| plan = MidyafBevatel.plan_now; rows.map { |r| [nil, nil, nil, nil, MidyafBevatel.phone(r['number'], plan)] } }))
  end

  def state
    { configured: MidyafBevatel.key.present?, can_edit: editor?, last4: editor? ? MidyafBevatel.settings[:last4] : nil }.merge(places)
  end

  def names(calls)
    phones = calls.filter_map { |c| c[4] && "+#{c[4]}" }.uniq
    Current.account.contacts.where(phone_number: phones).pluck(:phone_number, :name, :id).to_h { |phone, name, id| [phone.delete('+'), [name, id]] }
  end

  def administrator_only
    head :forbidden unless MidyafRoles.can?(Current.account_user, 'calls')
  end

  # departments and extensions of this account, from the phone settings
  def places
    now = MidyafPhone.settings(Current.account)
    { queues: now['queues'], lines: now['lines'].transform_values { |l| l['queue'] } }
  end

  def editor?
    Current.account_user&.administrator? || Current.user.is_a?(SuperAdmin)
  end

  def editors_only
    head :forbidden unless editor?
  end
end
