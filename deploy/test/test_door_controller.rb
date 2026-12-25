# frozen_string_literal: true

# Midyaf TEST COPY ONLY: see test_door.rb.
class TestDoorController < ActionController::Base
  PEOPLE = { 'manager' => 'manager@test.midyaf.gulfotel.online', 'agent' => 'reception@test.midyaf.gulfotel.online' }.freeze
  TEXT = {
    'ar' => { dir: 'rtl', title: 'نسخة تجريبية من مضياف', note: 'فندق وضيوف من الخيال. لا تصل من هنا أي رسالة إلى ضيف حقيقي.',
              code: 'رمز الدخول', manager: 'الدخول مديرًا', agent: 'الدخول موظف استقبال', wrong: 'رمز الدخول غير صحيح.',
              other: 'en', other_name: 'English' },
    'en' => { dir: 'ltr', title: 'Midyaf test copy', note: 'An invented hotel with invented guests. Nothing sent here reaches a real guest.',
              code: 'Passcode', manager: 'Enter as manager', agent: 'Enter as receptionist', wrong: 'That passcode is not right.',
              other: 'ar', other_name: 'العربية' }
  }.freeze

  protect_from_forgery with: :exception
  rescue_from(ActionController::InvalidAuthenticityToken) { redirect_to '/enter' }
  before_action do
    response.headers['Cache-Control'] = 'no-store'
    response.headers['X-Robots-Tag'] = 'noindex, nofollow'
  end

  def show
    page
  end

  def open
    code = ENV['TEST_PASSCODE'].to_s
    given = params[:code].to_s.strip
    allowed = code.length >= 12 && !GulfotelPortalSso.throttled?(request.remote_ip)
    return page(wrong: true) unless allowed && ActiveSupport::SecurityUtils.secure_compare(given, code)

    user = User.from_email(PEOPLE.fetch(params[:as].to_s, PEOPLE['manager']))
    return page(wrong: true) if user.nil?

    lang = TEXT.key?(params[:lang].to_s) ? params[:lang].to_s : 'ar'
    user.update!(ui_settings: (user.ui_settings || {}).merge('locale' => lang))
    redirect_to user.generate_sso_link, allow_other_host: true
  end

  private

  def page(wrong: false)
    lang = TEXT.key?(params[:lang].to_s) ? params[:lang].to_s : 'ar'
    render inline: PAGE, layout: false, status: (wrong ? :unauthorized : :ok), locals: { t: TEXT[lang], lang: lang, wrong: wrong }
  end

  PAGE = <<~'ERB'
    <!doctype html>
    <html lang="<%= lang %>" dir="<%= t[:dir] %>">
    <head>
      <meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
      <meta name="robots" content="noindex, nofollow"><title><%= t[:title] %></title>
      <link rel="icon" href="/favicon-32x32.png">
      <style>
        :root { color-scheme: light dark; --bg: #f5faf6; --card: #fff; --ink: #14241a; --soft: #4b5f52; --line: #cfe0d3; --brand: #128537; --bad: #b3261e; }
        @media (prefers-color-scheme: dark) { :root { --bg: #0a130b; --card: #131f16; --ink: #eaf5ec; --soft: #a9bfaf; --line: #2c4a34; --bad: #ff8a80; } }
        * { box-sizing: border-box; }
        body { margin: 0; min-height: 100vh; display: grid; place-items: center; padding: 24px; background: var(--bg); color: var(--ink); font: 16px/1.6 system-ui, "Segoe UI", Tahoma, sans-serif; }
        main { width: 100%; max-width: 400px; padding: 32px; background: var(--card); border: 1px solid var(--line); border-radius: 14px; }
        img { display: block; height: 40px; width: auto; margin-bottom: 20px; }
        img.night { display: none; }
        @media (prefers-color-scheme: dark) { img.day { display: none; } img.night { display: block; } }
        h1 { margin: 0 0 6px; font-size: 22px; line-height: 1.35; }
        p { margin: 0 0 20px; color: var(--soft); }
        p.bad { color: var(--bad); margin: 8px 0 0; }
        label { display: block; margin-bottom: 6px; font-weight: 600; }
        input[type=password] { width: 100%; height: 46px; padding: 0 14px; font: inherit; color: inherit; background: transparent; border: 1px solid var(--line); border-radius: 10px; direction: ltr; }
        button { width: 100%; min-height: 46px; margin-top: 12px; font: inherit; font-weight: 600; border-radius: 10px; border: 1px solid var(--brand); cursor: pointer; background: var(--brand); color: #fff; }
        button.second { background: transparent; color: inherit; border-color: var(--line); }
        :focus-visible { outline: 3px solid var(--brand); outline-offset: 2px; }
        a { display: inline-block; margin-top: 20px; color: var(--soft); }
      </style>
    </head>
    <body><main>
      <img class="day" src="/gulfotel/midyaf-<%= lang %>.svg?v=2" alt=""><img class="night" src="/gulfotel/midyaf-<%= lang %>-dark.svg?v=2" alt="">
      <h1><%= t[:title] %></h1><p><%= t[:note] %></p>
      <form method="post" action="/enter?lang=<%= lang %>">
        <input type="hidden" name="authenticity_token" value="<%= form_authenticity_token %>">
        <label for="code"><%= t[:code] %></label>
        <input id="code" name="code" type="password" autocomplete="current-password" required autofocus>
        <% if wrong %><p class="bad" role="alert"><%= t[:wrong] %></p><% end %>
        <button name="as" value="manager"><%= t[:manager] %></button>
        <button name="as" value="agent" class="second"><%= t[:agent] %></button>
      </form>
      <a href="/enter?lang=<%= t[:other] %>" lang="<%= t[:other] %>"><%= t[:other_name] %></a>
    </main></body></html>
  ERB
end
