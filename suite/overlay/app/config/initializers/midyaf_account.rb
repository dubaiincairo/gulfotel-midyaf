# frozen_string_literal: true

# Midyaf is one program with an account for every hotel (owner, 27 Dec 2026). What an administrator saves belongs to that hotel only.
# This file says whose settings are read or written. There is no "first hotel" to fall back on: work without a known account stops with an error.
#   MidyafAccount.id                the hotel of this request, job or thread (Current.account)
#   MidyafAccount.with(account) { } the same for work outside a request: jobs, events, threads. The account comes from the chat or message itself.
#   MidyafAccount.row(name)         its row in installation_configs: "<name>_A<account id>".
# A row from the time when a copy had one hotel (without the ending) stays where it is and is marked with the hotel it belongs to, once.
module MidyafAccount
  class Unknown < StandardError; end
  COOKIE = 'cw_d_session_info'

  module_function

  # an account, its number, or nothing = the one at work
  def id(account = nil)
    account = Current.account if account.nil?
    account = account.id if account.is_a?(Account)
    account.presence&.to_i || raise(Unknown, 'which hotel?')
  end

  def with(account)
    was = Current.account
    Current.account = account || raise(Unknown, 'which hotel?')
    yield
  ensure
    Current.account = was
  end

  def row(name, account = nil)
    number = id(account)
    InstallationConfig.find_by(name: "#{name}_A#{number}") || InstallationConfig.find_by(name: name)&.then { |old| old if owner(old) == number }
  end

  def row!(name, account = nil, first = {})
    row(name, account) || InstallationConfig.create!(name: "#{name}_A#{id(account)}", locked: true, value: first)
  rescue ActiveRecord::RecordNotUnique
    row(name, account)
  end

  # inside row.with_lock
  def put(row, value)
    mark = (row.value || {}).to_h.with_indifferent_access[:account]
    row.value = mark ? value.merge('account' => mark) : value
    row.save!
  end

  def owner(old)
    mark = ->(r) { (r.value || {}).to_h.with_indifferent_access[:account] }
    mark.call(old) || old.with_lock do
      mark.call(old) || Account.minimum(:id).tap { |first| old.update!(value: (old.value || {}).to_h.merge('account' => first)) if first }
    end
  end

  # ---- pages that are opened by address, before the browser asks for anything: who is signed in, and in which hotel.
  # The cookie is only a claim; Chatwoot's own check of the sign-in decides, and the person must belong to the hotel.
  def signed_in(request, wanted = nil)
    said = JSON.parse(request.cookies[COOKIE].to_s.then { |c| c.start_with?('%') ? CGI.unescape(c) : c })
    user = User.find_by(uid: said['uid'].to_s) if said.is_a?(Hash) && said['uid'].present?
    return unless user&.valid_token?(said['access-token'].to_s, said['client'].to_s)

    mine = user.account_users
    wanted = (wanted.presence || request.path[%r{\A/app/accounts/(\d+)}, 1]).to_i
    return mine.where(account_id: wanted).pick(:account_id) if wanted.positive?

    mine.order(Arel.sql('active_at DESC NULLS LAST')).pick(:account_id)
  rescue JSON::ParserError, ArgumentError
    nil
  end
end
