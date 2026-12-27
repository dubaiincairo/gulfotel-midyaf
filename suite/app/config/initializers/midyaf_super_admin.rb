# frozen_string_literal: true

# Midyaf: one sign-in for the app and the Super Admin console (owner, 22 Dec 2026). The main sign-in decides everything:
#   - side-menu link or typed address: the console opens by itself for Super Admin users who are signed in to the app
#   - not signed in: the main sign-in page opens, then the console
#   - signed out of the app (or that sign-in removed or expired): the console closes too
# POST /midyaf/super_admin_session needs the app's own sign-in; API keys are refused; only Super Admin users.
# Emergency entrance with Chatwoot's own form: /super_admin/sign_in?password=1
MIDYAF_SA_CLIENT = 'midyaf_main_client'

Rails.application.routes.prepend do
  post '/midyaf/super_admin_session', to: 'midyaf_super_admin#create', format: false
end

# A console opened through the main sign-in lives only as long as that sign-in.
Warden::Manager.after_set_user(scope: :super_admin) do |admin, warden, opts|
  client = warden.raw_session[MIDYAF_SA_CLIENT]
  if opts[:event] != :fetch
    warden.raw_session.delete(MIDYAF_SA_CLIENT)
  elsif client.present? && (admin.tokens || {}).dig(client, 'expiry').to_i <= Time.current.to_i
    warden.raw_session.delete(MIDYAF_SA_CLIENT)
    warden.logout(:super_admin)
  end
end

module MidyafSuperAdminDoor
  def new
    return super if params[:password].present? || flash[:error].present?

    response.headers['Cache-Control'] = 'no-store'
    render html: MidyafSuperAdminController::DOOR.html_safe, layout: false # rubocop:disable Rails/OutputSafety
  end
end

# The console in Arabic, right to left, for people whose app language is Arabic (owner, 22 Dec 2026: "translate it 100% to arabic").
# 1. locale = the person's own language in the app (the console's base class is not Chatwoot's, so nothing else sets it: 23 Dec 2026); texts come from config/locales/zz_midyaf_super_admin.yml
# 2. texts written straight into Chatwoot's pages are swapped before the page is sent, from public/brand-assets/midyaf/sa-ar.js
#    (built by make_sa_ar.py); the same file does it in the browser for the parts drawn by JavaScript
# Values in fields, code blocks and scripts are never touched. Any failure sends the page as it was.
module MidyafSuperAdminArabic
  # the app's typeface (owner, 23 Dec 2026)
  FONT = '<link rel="stylesheet" href="/brand-assets/midyaf/plex.css"><style>body,button,input,select,textarea,h1,h2,h3,h4,h5,h6{font-family:"SB Arabic",Inter,system-ui,sans-serif}</style>'
  FILE = Rails.public_path.join('brand-assets/midyaf/sa-ar.js')
  SKIP = %r{(<script\b.*?</script>|<style\b.*?</style>|<textarea\b.*?</textarea>|<pre\b.*?</pre>|<code\b.*?</code>|<!--.*?-->|<(?:"[^"]*"|'[^']*'|[^>"'])*>)}m
  ATTRS = /(\s(?:placeholder|title|aria-label|data-confirm|data-turbo-confirm)=")([^"]*)(")/

  def self.words
    at = File.mtime(FILE).to_i
    return @words if @at == at

    dict, patterns = JSON.parse(File.read(FILE, encoding: 'UTF-8')[/window\.SB_SA = (\[.*\]);$/, 1])
    @words = [dict, patterns.map { |from, to| [Regexp.new(from), to.gsub(/\$(\d)/, '\\\\\1')] }]
    @at = at
    @words
  end

  def self.say(html)
    text = CGI.unescapeHTML(html).gsub(/[[:space:]]+/, ' ').strip
    return html if text.empty? || !text.match?(/[A-Za-z]{2}|\d{1,2}, \d{4}/)

    dict, patterns = words
    out = dict[text]
    if out.nil? && (hit = patterns.find { |from, _| from.match?(text) })
      out = text.sub(hit[0], hit[1])
    end
    return html unless out

    "#{html[/\A[[:space:]]*/]}#{CGI.escapeHTML(out)}#{html[/[[:space:]]*\z/]}"
  end

  def self.page(html)
    html.split(SKIP).map do |part|
      if part.start_with?('<')
        next part if part.start_with?('<script', '<style', '<textarea', '<pre', '<code', '<!--')

        tag = part.gsub(ATTRS) { "#{Regexp.last_match(1)}#{say(Regexp.last_match(2))}#{Regexp.last_match(3)}" }
        tag = tag.gsub(/(\svalue=")([^"]*)(")/) { "#{Regexp.last_match(1)}#{say(Regexp.last_match(2))}#{Regexp.last_match(3)}" } if tag.match?(/\A<input[^>]*type="submit"/)
        tag
      else
        say(part)
      end
    end.join
  end

  def self.prepended(base)
    base.prepend_around_action :midyaf_person_language
    base.after_action :midyaf_arabic_page
  end

  private

  # The same rule as the app: the person's language, else the language of their account.
  def midyaf_person_language(&)
    admin = current_super_admin
    wanted = admin && (admin.ui_settings&.dig('locale').presence || admin.accounts.first&.locale)
    I18n.with_locale(wanted.to_s.start_with?('ar') ? :ar : :en, &)
  end

  def midyaf_arabic_page
    return unless I18n.locale == :ar && response.media_type == 'text/html' && response.body.include?('</head>')

    html = MidyafSuperAdminArabic.page(response.body)
    html = html.sub('<html ', '<html dir="rtl" ') unless html.match?(/<html[^>]*\sdir=/)
    response.body = html.sub('</head>', "#{FONT}<script src=\"/brand-assets/midyaf/sa-ar.js?v=#{File.mtime(FILE).to_i}\"></script></head>")
  rescue StandardError => e
    Rails.logger.error("midyaf super admin arabic: #{e.class} #{e.message}")
  end
end

Rails.application.config.to_prepare do
  SuperAdmin::Devise::SessionsController.prepend(MidyafSuperAdminDoor)
  SuperAdmin::ApplicationController.prepend(MidyafSuperAdminArabic)
end
