# frozen_string_literal: true

# Midyaf: the words on the button that opens the WhatsApp list of the menu bot. Administrators change them on the page «قواعد الرد الآلي»
# (/dashboard?bot=1); the bot sends them with each menu as content_attributes.list_button. Without them the words of zz_midyaf.yml stay.
module MidyafBotList
  private

  def create_list_payload(message)
    list = super
    own = (message.content_attributes || {}).with_indifferent_access[:list_button].to_s.squish[0, 20]
    own.blank? ? list : list.merge(action: JSON.generate(JSON.parse(list[:action]).merge('button' => own)))
  end
end

# The branches a guest can choose, with their team and booking link, and the branches of the internal tickets: written once, by the administrators, on the same
# page; the bot keeps them (bot/src/rules.ts) and answers GET /midyaf-bot/branches, inside this server only. Captain Hudhud, his answers to guests and the
# subject of the ticket e-mail read them here, so no branch is written in our code. When the bot does not answer, the last answer counts.
module MidyafBranches
  URL = ENV.fetch('MIDYAF_BOT_URL', 'http://bot:3100').chomp('/').freeze
  KEPT = 'midyaf_branches'

  module_function

  # { 'choices' => [{ key title label link teamId on }], 'tickets' => [{ key name en teamId }] } of one hotel
  def told(id = MidyafAccount.id)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    kept = (@told ||= {})[id]
    return kept[1] if kept && now - kept[0] < 30

    fresh = begin
      answer = HTTParty.get("#{URL}/midyaf-bot/branches?account=#{id}", timeout: 1, format: :plain, follow_redirects: false)
      answer.code == 200 ? JSON.parse(answer.body) : nil
    rescue StandardError
      nil
    end
    Rails.cache.write("#{KEPT}/#{id}", fresh) if fresh
    fresh ||= Rails.cache.read("#{KEPT}/#{id}") || { 'choices' => [], 'tickets' => [] }
    @told = {} if @told.size > 500
    @told[id] = [now, fresh]
    fresh
  end

  def on_teams(list, id)
    names = Team.where(account_id: id, id: list.pluck('teamId')).pluck(:id, :name).to_h
    list.filter_map { |b| names[b['teamId']] && [names[b['teamId']], b] }.reverse.to_h.to_a.reverse.to_h
  end

  # name of the team => [name of the branch, booking link]
  def all(id = MidyafAccount.id)
    on_teams(told(id)['choices'], id).transform_values { |b| [b['label'].blank? || b['title'].include?(b['label']) ? b['title'] : "#{b['title']} (#{b['label']})", b['link'].to_s] }
  end

  # name of the team => name of the branch in English, for the subject of the ticket e-mail
  def tickets(id = MidyafAccount.id)
    on_teams(told(id)['tickets'], id).transform_values { |b| b['en'].presence || b['name'] }
  end

  # for the pages: [{ tag, team, ar, en }]; id = nil: nobody is signed in, so no branch is named
  def page(id)
    return [] unless id

    told = told(id)
    english = told['tickets'].to_h { |b| [b['teamId'], b['en']] }
    names = Team.where(account_id: id, id: told['choices'].pluck('teamId')).pluck(:id, :name).to_h
    told['choices'].map { |b| { tag: b['label'].to_s, team: names[b['teamId']].to_s, ar: b['label'].presence&.tr('-_', '  ') || b['title'], en: english[b['teamId']].presence || b['title'] } }
  rescue StandardError
    []
  end

  # the addresses Hudhud may send to a guest: the company's website and its booking pages
  def hosts(id = MidyafAccount.id)
    site = MidyafLook.names_of(id)['site']
    links = told(id)['choices'].filter_map { |b| URI(b['link'].to_s).host rescue nil } # rubocop:disable Style/RescueModifier
    ([site, site.present? && "www.#{site.delete_prefix('www.')}", site.delete_prefix('www.')] + links).select(&:present?).map(&:downcase).uniq
  end
end

Rails.application.config.to_prepare { Whatsapp::Providers::BaseService.prepend(MidyafBotList) }
