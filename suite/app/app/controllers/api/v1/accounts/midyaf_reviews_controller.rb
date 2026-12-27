# frozen_string_literal: true

# Midyaf: settings of the Google reviews, administrators of the account only, see config/initializers/midyaf_reviews.rb.
class Api::V1::Accounts::MidyafReviewsController < Api::V1::Accounts::BaseController
  R = MidyafReviews

  before_action { response.headers['Cache-Control'] = 'no-store' }
  before_action { head :forbidden unless Current.account_user&.administrator? && Current.user.is_a?(User) }
  rescue_from(R::Failed) { |e| render json: { error: e.message }, status: :unprocessable_entity }

  def show
    render json: state
  end

  def create
    id = Current.account.id
    case params[:do]
    when 'client' then R.client(id, params)
    when 'connect' then return render json: { url: "#{MidyafSignin.home}/midyaf/reviews/start?#{{ t: R.ticket(id, Current.user.id) }.to_query}" }
    when 'places' then return render json: { found: R.places(id) }
    when 'choose' then R.choose(Current.account, Array(params[:places]).map { |x| x.permit(:id, :team, :label, :on).to_h }, params[:days])
    when 'switch' then R.change(id, 'on' => params[:on].to_s == 'true')
    when 'now' then MidyafReviewsJob.perform_later('sync', id)
    when 'forget' then R.forget(id)
    else return head(:unprocessable_entity)
    end
    render json: state
  end

  private

  # keys only as "saved"
  def state
    set = R.settings(Current.account.id)
    client = R.data[:client]
    mine = client.nil? || client['by'] == Current.account.id.to_s
    { client: { saved: client.present?, mine: mine, id: (client['id'] if client && mine) }, back: R.back, home: MidyafSignin.home, connected: set['refresh'].present?, who: set['who'], on: set['on'] == true, busy: R.busy?(Current.account.id), last: set['last'], days: set['days'] || 90,
      inbox: R.inbox(Current.account.id)&.id, places: Array(set['places']).map { |x| x.except('since') }, waiting: R.waiting(Current.account.id), trouble: R.trouble(Current.account.id), teams: Current.account.teams.order(:name).map { |t| { id: t.id, name: t.name } }, labels: Current.account.labels.order(:title).pluck(:title) }
  end
end
