# frozen_string_literal: true

# Midyaf: our own roles for employees (owner, 24 Dec 2026). A role adds rights to an employee, or takes one away; administrators keep all
# rights. Roles and who has them are kept for each hotel with its other rules (midyaf_rules.rb) and changed on the same page.
#   reports        the report pages and guest ratings        quality   the page "Quality and follow-up" for the branches the person sees
#   all_chats      chats of every branch (colleague chats stay private)          contacts  import, export and delete guests
#   calls          the call centre page                      keep_messages  (takes away) may not delete messages
module MidyafRoles
  RIGHTS = %w[reports quality all_chats contacts calls keep_messages].freeze

  module_function

  def rights(account_user)
    return [] unless account_user&.agent?

    rules = MidyafRules.quick(account_user.account_id)
    Array(rules['roles'].dig(rules['given'][account_user.user_id.to_s].to_s, 'can')) & RIGHTS
  end

  def can?(account_user, right)
    account_user.present? && (account_user.administrator? || rights(account_user).include?(right))
  end

  def barred?(account_user, right)
    rights(account_user).include?(right)
  end

  module Person
    def permissions
      mine = MidyafRoles.rights(self)
      super + [('report_manage' if mine.include?('reports')), ('contact_manage' if mine.include?('contacts'))].compact
    end
  end

  module Reports
    %i[view? index? metrics? download?].each do |name|
      define_method(name) { MidyafRoles.can?(@account_user, 'reports') || (defined?(super) ? super() : false) }
    end
  end

  module Contacts
    %i[import? export? destroy?].each { |name| define_method(name) { super() || MidyafRoles.can?(@account_user, 'contacts') } }
  end

  # "sees every branch" is decided in one place: midyaf_team_visibility.rb asks agent? everywhere
  module Sees
    def agent?(user, account)
      super && !MidyafRoles.can?(account.account_users.find_by(user_id: user.id), 'all_chats')
    end

    def allowed_user_ids(conversation)
      return super if MidyafColleagues.private_chat?(conversation)

      rules = MidyafRules.quick(conversation.account_id)
      seers = rules['given'].select { |_, role| Array(rules['roles'].dig(role.to_s, 'can')).include?('all_chats') }.keys.map(&:to_i)
      (super + seers).uniq
    end
  end
end

Rails.application.config.to_prepare do
  { AccountUser => MidyafRoles::Person, ReportPolicy => MidyafRoles::Reports, CsatSurveyResponsePolicy => MidyafRoles::Reports,
    ContactPolicy => MidyafRoles::Contacts }.each { |klass, patch| klass.prepend(patch) unless klass < patch }
  MidyafTeamVisibility.singleton_class.prepend(MidyafRoles::Sees) unless MidyafTeamVisibility.singleton_class < MidyafRoles::Sees
end
