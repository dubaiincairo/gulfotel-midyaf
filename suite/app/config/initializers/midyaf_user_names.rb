# frozen_string_literal: true

# Midyaf (owner, 22 Dec 2026): "each user should have 1 arabic name for the arabic user pages, and 1 english name
# for the english user pages; for new user, he should have new fields to enter".
#
# Stored in users.custom_attributes: name_ar, name_en. users.name stays as Chatwoot's own name (e-mails to guests, the
# bot, webhooks). Staff lists (assignee, team, agents) get the name in the reader's language through the partial
# patches/_agent.json.jbuilder; names inside activity lines and live updates are swapped in vueapp.html.erb.
# Calls made with an API token (our bot) always get the plain Chatwoot name.
# Mounted into rails and sidekiq as config/initializers. Re-check AgentsController and models/_agent on upgrades.
module MidyafUserNames
  ARABIC = /\p{Arabic}/

  def self.pair(user)
    attrs = user.custom_attributes || {}
    [attrs['name_ar'].presence, attrs['name_en'].presence]
  end

  def self.shown(user, fallback, request)
    return fallback if request.nil? || request.headers['api_access_token'].present? || !user.is_a?(User)

    ar, en = pair(user)
    (I18n.locale.to_s.start_with?('ar') ? ar : en) || fallback
  end

  # every spelling a page may show for this person: Chatwoot name, display name, Arabic, English, and earlier names
  # (custom_attributes name_old, a list), which still stand in old update lines
  def self.all(user)
    ar, en = pair(user)
    { ar: ar, en: en, known: [user.name, user[:display_name], ar, en, *Array((user.custom_attributes || {})['name_old'])].compact_blank.uniq }
  end

  # A rename made elsewhere (profile page, mobile app) updates the name of the same language.
  module Model
    def self.prepended(base)
      base.before_save :midyaf_keep_old_name, if: -> { will_save_change_to_name? && name_was.present? }
      base.before_save :midyaf_sync_names, if: -> { will_save_change_to_name? && name.present? }
    end

    private

    def midyaf_keep_old_name
      attrs = custom_attributes || {}
      self.custom_attributes = attrs.merge('name_old' => (Array(attrs['name_old']) + [name_was]).uniq.last(10))
    end

    def midyaf_sync_names
      return if MidyafUserNames.pair(self).include?(name)

      key = name.match?(MidyafUserNames::ARABIC) ? 'name_ar' : 'name_en'
      self.custom_attributes = (custom_attributes || {}).merge(key => name)
    end
  end

  module Agents
    def create
      super
      midyaf_save_names(@agent) if @agent&.persisted? && !performed?
    end

    def update
      midyaf_save_names(@agent)
      super
    end

    private

    # the list shows a translated name, so the edit form must not write it back as the Chatwoot name
    def agent_params
      permitted = super
      own_fields = params[:name_ar].present? || params[:name_en].present?
      own_fields || MidyafUserNames.pair(@agent).include?(permitted[:name]) ? permitted.except(:name) : permitted
    end

    def midyaf_save_names(user)
      old_ar, old_en = MidyafUserNames.pair(user)
      ar, en = %i[name_ar name_en].map { |k| params[k].to_s.squish.first(120).presence }
      return if ar.nil? && en.nil?

      attrs = (user.custom_attributes || {}).merge({ 'name_ar' => ar, 'name_en' => en }.compact)
      name = user.name
      name = ar if ar && name == old_ar
      name = en if en && name == old_en
      user.update!(custom_attributes: attrs, name: name)
    end
  end
end

Rails.application.config.to_prepare do
  User.prepend(MidyafUserNames::Model) unless User.ancestors.include?(MidyafUserNames::Model)
  c = Api::V1::Accounts::AgentsController
  c.prepend(MidyafUserNames::Agents) unless c.ancestors.include?(MidyafUserNames::Agents)
end
