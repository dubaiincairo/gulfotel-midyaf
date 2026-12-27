# frozen_string_literal: true

# Midyaf: Claude key for the AI button, see config/initializers/midyaf_claude.rb.
class Api::V1::Accounts::MidyafClaudeController < Api::V1::Accounts::BaseController
  before_action :super_admin_only, except: [:show]

  def show
    now = MidyafClaude.settings
    render json: { configured: MidyafClaude.key.present? || openai_key?, claude: MidyafClaude.key.present?, can_edit: super_admin?,
                   last4: super_admin? ? now[:last4] : nil, model: MidyafClaude.model }
  end

  def create
    key = params[:key].to_s.strip.presence || MidyafClaude.key
    model = params[:model].to_s
    return render json: { error: 'format' }, status: :unprocessable_entity unless key&.match?(/\Ask-ant-[\w-]{20,300}\z/)
    return render json: { error: 'no_model' }, status: :unprocessable_entity unless MidyafClaude::MODELS.include?(model)

    result = MidyafClaude.check(key, model)
    return render json: { error: result }, status: :unprocessable_entity unless result == :ok

    MidyafClaude.save(key, model)
    show
  end

  def destroy
    MidyafClaude.row&.destroy!
    show
  end

  private

  def super_admin?
    Current.user.is_a?(SuperAdmin)
  end

  def super_admin_only
    head :forbidden unless super_admin?
  end

  def openai_key?
    InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_API_KEY')&.value.present?
  end
end
