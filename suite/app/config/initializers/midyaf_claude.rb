# frozen_string_literal: true

# Midyaf: the AI button in the reply box runs on Claude (owner, 22 Dec 2026: "give me a popup to insert the new api from
# claude api platform"). Chatwoot v4.19 only knows an OpenAI key here (CAPTAIN_OPEN_AI_API_KEY); RubyLLM, the library it already
# uses, also speaks Claude's own API, so the calls of Captain::BaseTaskService (suggest a reply, rewrite, summarise, follow up)
# are sent to Claude as soon as a key is saved. Without a key everything behaves as before.
#   GET    /api/v1/accounts/:account_id/midyaf_claude  -> { configured, last4, model, can_edit }
#   POST   … key (optional once one is saved), model      -> the key is checked with Anthropic first (free call), then stored
#   DELETE …                                              -> removes the key
# Only Super Admins may save or remove it. The key is stored encrypted and is never sent back to a browser or written to a log.
# Controller: midyaf_claude_controller.rb. Screen: vueapp.html.erb ("Claude key"). Re-check on Chatwoot upgrades.
module MidyafClaude
  CONFIG = 'MIDYAF_CLAUDE'
  # The popup in vueapp.html.erb shows the same list with prices: keep the two equal.
  MODELS = %w[claude-opus-5-6 claude-sonnet-5-6 claude-haiku-5-5].freeze
  URL = 'https://api.anthropic.com/v1/models/'

  module_function

  def row
    InstallationConfig.find_by(name: CONFIG)
  end

  def settings
    (row&.value || {}).to_h.with_indifferent_access
  end

  def crypt
    ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key('midyaf claude key', 32), cipher: 'aes-256-gcm')
  end

  def key
    settings[:key].presence && crypt.decrypt_and_verify(settings[:key])
  rescue ActiveSupport::MessageEncryptor::InvalidMessage
    nil
  end

  def model
    MODELS.include?(settings[:model]) ? settings[:model] : MODELS.first
  end

  def save(key, model)
    config = row || InstallationConfig.new(name: CONFIG, locked: true)
    config.value = { 'key' => crypt.encrypt_and_sign(key), 'last4' => key.last(4), 'model' => model }
    config.save!
  end

  # :ok, :bad_key, :no_model or :unreachable
  def check(key, model)
    response = HTTParty.get("#{URL}#{model}", headers: { 'x-api-key' => key, 'anthropic-version' => '2023-06-01' }, timeout: 15)
    case response.code
    when 200 then :ok
    when 401, 403 then :bad_key
    when 404 then :no_model
    else :unreachable
    end
  rescue StandardError
    :unreachable
  end

  # A chat with Claude on the saved key; also used by midyaf_assistant.rb
  def chat(model, system, schema = nil)
    context = RubyLLM.context { |config| config.anthropic_api_key = key }
    # the ids are newer than the list inside this RubyLLM version, so its own check is skipped
    chat = context.chat(model: model, provider: :anthropic, assume_model_exists: true)
    # short office texts: little thinking, quick answer; thinking counts in the output limit
    chat.with_max_output_tokens(16_000).with_provider_options(output_config: { effort: 'low' })
    chat.with_instructions(system) if system
    chat.with_schema(schema) if schema
    chat
  end

  module Tasks
    private

    def system_llm_credential
      key = MidyafClaude.key
      key ? { api_key: key, source: :midyaf_claude } : super
    end

    def llm_credential
      @llm_credential ||= MidyafClaude.key ? system_llm_credential : super
    end

    def resolved_model(model:, feature:)
      llm_credential&.dig(:source) == :midyaf_claude ? MidyafClaude.model : super
    end

    def execute_ruby_llm_request(model:, messages:, schema: nil, tools: [], feature: nil)
      return super unless llm_credential[:source] == :midyaf_claude

      turns = messages.reject { |m| m[:role] == 'system' }
      return { error: 'No conversation messages provided', error_code: 400, request_messages: messages } if turns.empty?

      chat = claude_chat(model, messages, schema, tools)
      add_messages_if_needed(chat, turns)
      response = chat.ask(turns.last[:content])
      return { error: I18n.t('midyaf_claude.no_answer'), request_messages: messages } if response.content.blank?

      build_ruby_llm_response(response, messages, schema: schema)
    rescue RubyLLM::UnauthorizedError, RubyLLM::ForbiddenError
      { error: I18n.t('midyaf_claude.bad_key'), request_messages: messages }
    rescue StandardError => e
      Rails.logger.error("[midyaf claude] #{e.class}: #{e.message.to_s[0, 300]}")
      { error: I18n.t(e.message.to_s.match?(/credit balance/i) ? 'midyaf_claude.no_credit' : 'midyaf_claude.failed'), request_messages: messages }
    end

    def claude_chat(model, messages, schema, tools)
      system = messages.find { |m| m[:role] == 'system' }&.dig(:content)
      # "suggest a reply" writes from the hotel's own answers and rules (midyaf_assistant.rb)
      system = [system, MidyafAccount.with(account) { MidyafAssistant.instructions(messages.last[:content].to_s.last(3000)) }].compact.join("\n\n") if is_a?(Captain::ReplySuggestionService)
      chat = MidyafClaude.chat(model, system, schema)
      tools.each { |tool| chat.with_tools(tool) }
      chat
    end
  end
end

Rails.application.config.to_prepare do
  Captain::BaseTaskService.prepend(MidyafClaude::Tasks) unless Captain::BaseTaskService < MidyafClaude::Tasks
end

Rails.application.config.filter_parameters += [/\Akey\z/]

Rails.application.routes.prepend do
  scope '/api/v1/accounts/:account_id', format: false, defaults: { format: 'json' } do
    get 'midyaf_claude', to: 'api/v1/accounts/midyaf_claude#show'
    post 'midyaf_claude', to: 'api/v1/accounts/midyaf_claude#create'
    delete 'midyaf_claude', to: 'api/v1/accounts/midyaf_claude#destroy'
  end
end
