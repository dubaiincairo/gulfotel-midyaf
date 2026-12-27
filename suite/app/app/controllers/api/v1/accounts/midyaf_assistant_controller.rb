# frozen_string_literal: true

# Midyaf: the assistant page, see config/initializers/midyaf_assistant.rb.
class Api::V1::Accounts::MidyafAssistantController < Api::V1::Accounts::BaseController
  OPEN = %w[ask].freeze
  CHANGES = %w[faq_save faq_delete page_save file_save page_delete site rules gap_delete suggestion_delete learn].freeze

  rescue_from MidyafAssistant::Failed do |e|
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def show
    return render json: MidyafAssistant.job(params[:job].to_s[/\A\h{24}\z/]) if params[:job].present?

    render json: state
  end

  def create
    action = params[:do].to_s
    return head :unprocessable_entity unless (OPEN + CHANGES).include?(action)
    return head :forbidden if CHANGES.include?(action) && !admin?

    send("do_#{action}")
  end

  private

  def do_faq_save
    question = MidyafAssistant.clean(params[:q], 300)
    answer = MidyafAssistant.clean(params[:a], 4000)
    raise MidyafAssistant::Failed, 'empty' if question.empty? || answer.empty?

    fields = { 'q' => question, 'a' => answer, 'by' => Current.user.id, 'at' => Time.current.to_i }
    MidyafAssistant.change do |now|
      old = now['faqs'].find { |f| f['id'] == params[:id].to_s }
      raise MidyafAssistant::Failed, 'full' if !old && now['faqs'].size >= MidyafAssistant::LIMITS['faqs']

      old ? old.merge!(fields) : now['faqs'].unshift(fields.merge('id' => MidyafAssistant.id))
      %w[gaps suggestions].each { |list| now[list].reject! { |x| x['id'] == params[:from].to_s } }
    end
    render json: state
  end

  def do_page_save
    page = MidyafAssistant.read(MidyafAssistant.address(params[:url]))
    MidyafAssistant.change do |now|
      old = now['pages'].find { |p| p['url'] == page['url'] }
      raise MidyafAssistant::Failed, 'full' if !old && now['pages'].size >= MidyafAssistant::LIMITS['pages']

      old ? old.merge!(page) : now['pages'] << page.merge('id' => MidyafAssistant.id)
    end
    render json: state
  end

  def do_file_save
    ready!
    file = params[:file]
    raise MidyafAssistant::Failed, 'file' unless file.respond_to?(:read) && file.size.between?(1, 10.megabytes)

    bytes = file.read
    raise MidyafAssistant::Failed, 'file' unless bytes.start_with?('%PDF')

    name = MidyafAssistant.clean(file.original_filename, 160)
    render json: { job: MidyafAssistant.start { MidyafAssistant.read_file(name, bytes) } }
  end

  def do_site
    render json: { urls: MidyafAssistant.site }
  end

  def do_rules
    MidyafAssistant.change { |now| now['rules'] = MidyafAssistant::RULES.keys.index_with { |k| MidyafAssistant.clean(params[k], 3000) } }
    render json: state
  end

  { 'faq' => 'faqs', 'page' => 'pages', 'gap' => 'gaps', 'suggestion' => 'suggestions' }.each do |name, list|
    define_method("do_#{name}_delete") do
      MidyafAssistant.change { |now| now[list].reject! { |x| x['id'] == params[:id].to_s } }
      render json: state
    end
  end

  def do_ask
    turns = Array(params[:messages]).last(12).map { |m| { role: m[:role].to_s, content: MidyafAssistant.clean(m[:content], 2000) } }
    turns.shift while turns.any? && turns.first[:role] != 'user'
    valid = turns.any? && turns.last[:role] == 'user' && turns.all? { |t| %w[user assistant].include?(t[:role]) && t[:content].present? }
    raise MidyafAssistant::Failed, 'empty' unless valid

    ready!
    raise MidyafAssistant::Failed, 'busy' if Rails.cache.increment("midyaf_assistant/asked/#{Current.user.id}/#{Time.current.to_i / 3600}", 1, expires_in: 1.hour).to_i > 60

    render json: { job: MidyafAssistant.start { MidyafAssistant.ask(turns) } }
  end

  def do_learn
    ready!
    account = Current.account
    render json: { job: MidyafAssistant.start { MidyafAssistant.learn(account) } }
  end

  def ready!
    raise MidyafAssistant::Failed, 'no_key' unless MidyafClaude.key
  end

  def admin?
    Current.account_user&.administrator?
  end

  def state
    now = MidyafAssistant.data
    { ready: MidyafClaude.key.present?, can_edit: admin?, can_key: Current.user.is_a?(SuperAdmin), faqs: now['faqs'], rules: now['rules'],
      pages: now['pages'].map { |p| p.except('text').merge('size' => p['text'].length) },
      gaps: admin? ? now['gaps'] : [], suggestions: admin? ? now['suggestions'] : [] }
  end
end
