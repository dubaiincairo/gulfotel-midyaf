# frozen_string_literal: true

require 'net/http'
require 'resolv'

# Midyaf: the look of the sign-in page and of the start page, set by the administrators of the account (owner, 25 Dec 2026: "the settings should have the
# ability to change the banner ... and the main login banner also and the welcome line and the second welcome line"). Page: brand-assets/midyaf/sb-look.js,
# /dashboard?look=1. Kept for each account (the system will be sold as a service); nothing set = the pictures and words built into vueapp.html.erb.
#   part 'in' = sign-in page (public: everybody who opens it sees it), 'home' = start page
#   ar1 ar2 en1 en2 = first and second line; pic = still picture; film = film without sound, pic is then its first frame; name = first name after the line (home)
# White label (owner, 27 Dec 2026: "a 100% tailored white label system under the name of the company"), part 'brand':
#   ar en = name of the company; logo = for light pages, light = for dark pictures; icon = tab and app icon (512 px, drawn by the page from the uploaded
#   picture) with touch (filled, for phones), badge (with a red dot) and mono (Android status bar); domain = the company's own address.
#   The pages take these from MidyafLook.brand(host); files with a fixed name (favicon-32x32.png, manifest.json …) are answered by MidyafBrandFiles below.
#   legal_ar legal_en email site phone = what the public pages say about the company (privacy policy, guides, ticket page); live = its own address was seen working.
#   Every name shown anywhere comes from MidyafLook.names(host) / names_of(account): nothing else in the system writes the name of a company.
# Files: storage/sb-look/<account>/<fingerprint>.<ext> on the same volume as all uploads, so they are in the nightly backup.
module MidyafLook
  CONFIG = 'MIDYAF_LOOK'
  PARTS = %w[in home].freeze
  LINES = { 'ar1' => 40, 'en1' => 40, 'ar2' => 80, 'en2' => 80 }.freeze
  TYPES = { 'jpg' => 'image/jpeg', 'png' => 'image/png', 'webp' => 'image/webp', 'mp4' => 'video/mp4' }.freeze
  PIC_MAX = 4.megabytes
  FILM_MAX = 25.megabytes
  NAME_MAX = 40
  IMAGES = %w[logo light icon touch badge mono].freeze
  DOMAIN = /\A(?=.{4,190}\z)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,60}[a-z0-9]\z/
  MORE = { 'legal_ar' => 80, 'legal_en' => 80, 'email' => 100, 'site' => 100, 'phone' => 24 }.freeze
  # The product itself, for whoever has not filled the fields.
  BUILT_IN = { 'ar' => 'مضياف', 'en' => 'Midyaf', 'legal_ar' => 'غلفوتيل', 'legal_en' => 'Gulfotel', 'email' => 'hello@gulfotel.online', 'site' => 'gulfotel.online', 'phone' => '' }.freeze
  CLEAN = /[\\"<>[:cntrl:]]/
  FILE = /\A[0-9a-f]{32}\.(jpg|png|webp|mp4)\z/

  class Failed < StandardError; end

  module_function

  def row
    InstallationConfig.find_by(name: CONFIG)
  end

  def all
    ((row&.value || {}).to_h.deep_stringify_keys['accounts'] || {})
  end

  def look(account_id)
    part = all[account_id.to_s] || {}
    PARTS.index_with { |k| part[k] || {} }.merge('brand' => part['brand'] || {}, 'names' => names_of(account_id), 'home_host' => home_host)
  end

  # the address everybody uses today (FRONTEND_URL)
  def home_host
    URI(ENV.fetch('FRONTEND_URL', '')).host.to_s.downcase
  rescue URI::InvalidURIError
    ''
  end

  # The company behind an address: the one that saved it as its own; on the common address, when it is the only company on this server.
  def company(part, host = nil)
    every = all
    own = host.present? && every.find { |_, x| x.dig('brand', 'domain') == host.to_s.downcase }
    return own if own

    # on the common address nobody is known yet: a hotel shows there only when it is the only one in this copy
    set = every.select { |_, x| x[part].present? && (part != 'brand' || x['brand'].except('domain', 'live').present?) }
    set.one? && alone ? set.first : nil
  end

  # the number of the only hotel in this copy, or nil when there are several
  def alone
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    return @alone[1] if @alone && now - @alone[0] < 5

    ids = Account.order(:id).limit(2).pluck(:id)
    (@alone = [now, (ids.first if ids.one?)])[1]
  end

  # the hotel that has this address as its own
  def at(host)
    all.find { |_, x| host.present? && x.dig('brand', 'domain') == host.to_s.downcase }&.first&.to_i
  end

  # The hotel whose name and logo a page shows: where the person is signed in, else the hotel of the address. nil = the product's own.
  def shown(request, host = request.host.to_s.downcase)
    MidyafAccount.signed_in(request) || company('brand', host)&.first&.to_i || alone
  rescue StandardError
    nil
  end

  def shown_brand(id)
    id ? brand_of(id) : {}
  end

  def shown_names(id)
    names_of(id)
  end

  # the sign-in page does not know the company yet
  def door(host = nil)
    company('in', host)&.last&.dig('in').presence
  rescue StandardError
    nil
  end

  # {} = the built-in names and logos. Asked for on every page, so kept in memory for a few seconds.
  def brand(host = nil)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    kept = (@brands ||= {})[host]
    return kept[1] if kept && now - kept[0] < 5

    found = company('brand', host)&.last&.dig('brand') || {}
    @brands = {} if @brands.size > 200
    @brands[host] = [now, found]
    found
  rescue StandardError
    {}
  end

  def brand_of(account_id)
    all.dig(account_id.to_s, 'brand') || {}
  end

  # ---- what the company is called: { ar en legal_ar legal_en email site phone built }. Never empty names; the other fields may be ''.
  def names(host = nil)
    names_of(company('brand', host)&.first || alone)
  rescue StandardError
    names_from({}, nil)
  end

  def names_of(account_id)
    now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    kept = (@names ||= {})[account_id.to_s]
    return kept[1] if kept && now - kept[0] < 5

    found = names_from(brand_of(account_id), account_id)
    @names = {} if @names.size > 200
    @names[account_id.to_s] = [now, found]
    found
  end

  def names_from(own, account_id)
    first = home_host.end_with?(BUILT_IN['site']) && (account_id.nil? || account_id.to_s == first_account.to_s)
    base = (account_id.nil? || first) && %w[ar en].all? { |k| own[k].blank? || own[k] == BUILT_IN[k] } ? BUILT_IN : {}
    spare = own['ar'] || own['en'] || (Account.where(id: account_id).pick(:name) if base.empty? && account_id)
    ar = own['ar'] || base['ar'] || spare || 'بوابة الفنادق'
    en = own['en'] || base['en'] || spare || 'Hotels Portal'
    { 'ar' => ar, 'en' => en, 'legal_ar' => own['legal_ar'] || base['legal_ar'] || ar, 'legal_en' => own['legal_en'] || base['legal_en'] || en,
      'email' => own['email'] || base['email'] || '', 'site' => own['site'] || base['site'] || '', 'phone' => own['phone'] || base['phone'] || '',
      'built' => base.any? && own.slice(*IMAGES).empty? }
  end

  def first_account
    @first_account ||= Account.minimum(:id)
  end

  # the address people of this company use, for links in e-mails: its own once it was seen working, else the common one
  def address(account_id)
    own = brand_of(account_id)
    own['domain'].present? && own['live'] == own['domain'] ? "https://#{own['domain']}" : ENV.fetch('FRONTEND_URL', '').chomp('/')
  rescue StandardError
    ENV.fetch('FRONTEND_URL', '').chomp('/')
  end

  def domain?(host)
    host.present? && all.any? { |_, x| x.dig('brand', 'domain') == host.to_s.downcase }
  end

  def save_brand(account_id, wish)
    names = %w[ar en].to_h { |k| [k, wish[k].to_s.gsub(CLEAN, ' ').squish] }
    raise Failed, 'long' if names.values.any? { |x| x.length > NAME_MAX }

    more = MORE.keys.select { |k| wish.key?(k) }.to_h { |k| [k, wish[k].to_s.gsub(CLEAN, ' ').squish] }
    raise Failed, 'long' if more.any? { |k, x| x.length > MORE[k] }

    more['site'] = more['site'].downcase.sub(%r{\Ahttps?://}, '').sub(%r{[/:].*\z}, '').delete_suffix('.') if more['site'].present?
    raise Failed, 'site' if more['site'].present? && !more['site'].match?(DOMAIN)
    raise Failed, 'email' if more['email'].present? && !more['email'].match?(/\A[^\s@&?]+@([a-z0-9-]+\.)+[a-z]{2,}\z/i)
    raise Failed, 'phone' if more['phone'].present? && !more['phone'].match?(/\A\+?[0-9][0-9 ()-]{3,}\z/)

    names.merge!(more)
    files = IMAGES.to_h { |k| [k, wish[k].present? ? keep(account_id, wish[k], %w[png], 1.megabyte) : nil] }.compact
    drop = Array(wish[:drop]).map(&:to_s) & IMAGES
    write(account_id) { |was| was.merge('brand' => (was['brand'] || {}).except(*drop).merge(files).merge(names).compact_blank) }
  end

  def save_domain(account_id, wish)
    name = wish.to_s.strip.downcase.sub(%r{\Ahttps?://}, '').sub(%r{[/:].*\z}, '').delete_suffix('.')
    raise Failed, 'domain' unless name.match?(DOMAIN) || (name.empty? && wish.to_s.strip.empty?)
    raise Failed, 'same' if name.present? && name == home_host
    raise Failed, 'taken' if name.present? && all.any? { |id, x| id != account_id.to_s && x.dig('brand', 'domain') == name }

    write(account_id) { |was| was.merge('brand' => (was['brand'] || {}).merge('domain' => name, 'live' => (was.dig('brand', 'live') if was.dig('brand', 'live') == name)).compact_blank) }
  end

  # Where the company's own address stands: 'dns' = it does not lead here yet, 'soon' = it does, the certificate is on its way, 'on' = it works.
  # The web request goes only to our own server (the address must already lead here), never anywhere a visitor could choose.
  def domain_state(account_id)
    name = brand_of(account_id)['domain']
    return { state: 'none' } if name.blank?

    ours = addresses(home_host)
    theirs = addresses(name)
    now = { domain: name, target: home_host, ip: ours.first }
    return now.merge(state: 'dns', found: theirs.first(4)) unless ours.present? && theirs.present? && (theirs - ours).empty?

    return now.merge(state: 'soon') unless answers?(name, ours.first)

    write(account_id) { |was| was.merge('brand' => was['brand'].merge('live' => name)) } if brand_of(account_id)['live'] != name
    now.merge(state: 'on')
  end

  def addresses(name)
    Resolv::DNS.open do |dns|
      dns.timeouts = [2, 2]
      dns.getresources(name, Resolv::DNS::Resource::IN::A).map { |x| x.address.to_s }.uniq.sort
    end
  rescue Resolv::ResolvError, SystemCallError, SocketError
    []
  end

  def answers?(name, address)
    http = Net::HTTP.new(name, 443, nil)
    http.ipaddr = address
    http.use_ssl = true
    http.open_timeout = http.read_timeout = 8
    http.get("/midyaf/domain?domain=#{name}").body.to_s == "ok #{name}"
  rescue StandardError
    false
  end

  def write(account_id)
    config = row || InstallationConfig.create!(name: CONFIG, locked: true, value: {})
    config.with_lock do
      every = (config.value || {}).to_h.deep_stringify_keys['accounts'] || {}
      now = yield(every[account_id.to_s] || {}).compact_blank
      now.empty? ? every.delete(account_id.to_s) : every[account_id.to_s] = now
      config.value = { 'accounts' => every }
      config.save!
      @brands = {}
      @names = {}
      tidy(account_id, now)
    end
  end

  def save(account_id, part, wish)
    raise Failed, 'part' unless PARTS.include?(part)

    lines = LINES.to_h { |k, max| [k, wish[k].to_s.gsub(/[\\"<>[:cntrl:]]/, ' ').squish[0, max]] }
    pic = keep(account_id, wish[:pic], %w[jpg png webp], PIC_MAX) if wish[:pic].present?
    film = keep(account_id, wish[:film], %w[mp4], FILM_MAX) if wish[:film].present?
    raise Failed, 'pic' if film && !pic

    write(account_id) do |was|
      old = was[part] || {}
      files = pic ? { 'pic' => pic, 'film' => film } : (wish[:plain].to_s == '1' ? {} : old.slice('pic', 'film'))
      was.merge(part => lines.merge(files).merge('name' => part == 'home' && wish[:name].to_s == '0' ? '0' : nil).compact_blank)
    end
  end

  def forget(account_id, part)
    raise Failed, 'part' unless (PARTS + ['brand']).include?(part)

    # the company's own address stays: it is not a matter of looks
    write(account_id) { |was| was.merge(part => part == 'brand' ? (was['brand'] || {}).slice('domain', 'live') : nil).compact_blank }
  end

  # the type is read from the file itself, never taken from its name
  def kind(head)
    return 'jpg' if head.start_with?("\xFF\xD8\xFF".b)
    return 'png' if head.start_with?("\x89PNG\r\n\x1A\n".b)
    return 'webp' if head[0, 4] == 'RIFF'.b && head[8, 4] == 'WEBP'.b
    return 'mp4' if head[4, 4] == 'ftyp'.b
  end

  def keep(account_id, file, allowed, max)
    raise Failed, 'type' unless file.respond_to?(:read)
    raise Failed, 'big' if file.size > max

    data = file.read.b
    type = kind(data[0, 16])
    raise Failed, 'type' unless allowed.include?(type)
    raise Failed, 'codec' if type == 'mp4' && !data.include?('avc1'.b)

    name = "#{Digest::SHA256.hexdigest(data)[0, 32]}.#{type}"
    dir = folder(account_id)
    FileUtils.mkdir_p(dir)
    File.binwrite(dir.join(name), data)
    "/midyaf/look/#{account_id.to_i}/#{name}"
  end

  def folder(account_id)
    Rails.root.join('storage', 'sb-look', account_id.to_i.to_s)
  end

  # files nobody uses any more; an hour of grace for pages that are still open
  def tidy(account_id, now)
    used = now.values.flat_map { |x| x.values_at('pic', 'film', *IMAGES) }.compact.map { |x| File.basename(x) }
    Dir[folder(account_id).join('*')].each { |f| File.delete(f) if used.exclude?(File.basename(f)) && File.mtime(f) < 1.hour.ago }
  end

  # answers "give me bytes 0 to 1" too: Safari plays no film without it
  FILES = lambda do |env|
    at = env['action_dispatch.request.path_parameters']
    next [404, {}, []] unless at[:account].to_s.match?(/\A\d+\z/) && at[:file].to_s.match?(FILE)

    head = { 'cache-control' => 'public, max-age=31536000, immutable', 'x-content-type-options' => 'nosniff' }
    status, was, body = Rack::Files.new(folder(at[:account]).to_s).call(env.merge('PATH_INFO' => "/#{at[:file]}", 'SCRIPT_NAME' => ''))
    [status, was.merge(status < 300 ? head.merge('content-type' => TYPES[at[:file].split('.').last]) : {}), body]
  end
end

# In front of everything: the files browsers and phones ask for under a fixed name, in the company's own look; the list of apps (manifest);
# and the question of the web server in front of us, whether an address belongs to one of our companies (only then it gets a certificate).
class MidyafBrandFiles
  ICONS = %r{\A/(?:favicon-\d+x\d+\.png|favicon\.ico|(?:android|ms)-icon-\d+x\d+\.png|brand-assets/(?:midyaf/)?logo_thumbnail\.(?:svg|png))\z}
  PATHS = { %r{\A/favicon-badge-\d+x\d+\.png\z} => %w[badge icon], ICONS => %w[icon], %r{\A/apple-(?:touch-)?icon[a-z0-9-]*\.png\z} => %w[touch icon],
            %r{\A/notification-badge\.png\z} => %w[mono], %r{\A/brand-assets/(?:midyaf/)?logo\.(?:svg|png)\z} => %w[logo light],
            %r{\A/brand-assets/(?:midyaf/)?logo_dark\.(?:svg|png)\z} => %w[light logo], %r{\A/brand-assets/midyaf/wordmark-(?:ar|en)\.svg\z} => %w[light logo] }.freeze
  FIRST = %r{\A/(?:favicon|android-icon|ms-icon|apple-|notification-badge|manifest\.json|brand-assets/|midyaf/domain)}

  def initialize(app)
    @app = app
  end

  def call(env)
    path = env['PATH_INFO'].to_s
    return @app.call(env) unless path.match?(FIRST) && %w[GET HEAD].include?(env['REQUEST_METHOD'])

    ours(path, env) || @app.call(env)
  end

  private

  def ours(path, env)
    request = Rack::Request.new(env)
    return domain(request.params['domain'].to_s.downcase) if path == '/midyaf/domain'

    keys = path == '/manifest.json' ? [] : PATHS.find { |pattern, _| path.match?(pattern) }&.last
    return unless keys

    brand, names = Rails.application.executor.wrap { MidyafLook.shown(request).then { |id| [MidyafLook.shown_brand(id), MidyafLook.shown_names(id)] } }
    return if names['built']
    return manifest(brand, names) if keys.empty?

    file(brand.values_at(*keys).compact.first, env) || drawn(path, keys, names)
  rescue StandardError => e
    Rails.logger.warn("[look] #{e.class}: #{e.message}")
    nil
  end

  def file(url, env)
    account, name = url.to_s.split('/').last(2)
    return unless name.to_s.match?(MidyafLook::FILE)

    head = { 'cache-control' => 'no-cache', 'etag' => %("#{name}"), 'x-content-type-options' => 'nosniff' }
    return [304, head, []] if env['HTTP_IF_NONE_MATCH'].to_s.include?(name)

    at = MidyafLook.folder(account).join(name)
    return unless at.file?

    body = at.binread
    [200, head.merge('content-type' => MidyafLook::TYPES[name.split('.').last], 'content-length' => body.bytesize.to_s), env['REQUEST_METHOD'] == 'HEAD' ? [] : [body]]
  end

  # a company without pictures of its own: its name instead of a logo, its first letter instead of an icon. Never the logo of somebody else.
  def drawn(path, keys, names)
    return if keys == %w[mono]

    if keys.first.in?(%w[icon badge touch])
      dot = '<circle cx="75" cy="25" r="17" fill="#e5484d"/>' if keys.first == 'badge'
      round = keys.first == 'touch' ? 0 : 22
      return svg(100, 100, %(<rect width="100" height="100" rx="#{round}" fill="#1f2937"/><text x="50" y="68" font-size="52" font-weight="600" text-anchor="middle" fill="#fff">#{h(names['ar'][0])}</text>#{dot}))
    end

    name = names[path.match?(/wordmark-en/) ? 'en' : 'ar']
    wide = [(name.length * 26) + 24, 140].max
    svg(wide, 64, %(<text x="#{wide / 2}" y="44" font-size="38" font-weight="600" text-anchor="middle" fill="#{keys.first == 'logo' ? '#1c2024' : '#fff'}">#{h(name)}</text>))
  end

  def svg(wide, high, inside)
    body = %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 #{wide} #{high}" width="#{wide}" height="#{high}" font-family="IBM Plex Sans Arabic,Segoe UI,Tahoma,Arial,sans-serif">#{inside}</svg>)
    [200, { 'content-type' => 'image/svg+xml; charset=utf-8', 'cache-control' => 'no-cache', 'x-content-type-options' => 'nosniff', 'content-length' => body.bytesize.to_s }, [body]]
  end

  def h(text)
    ERB::Util.html_escape(text)
  end

  def manifest(brand, names)
    own = JSON.parse(Rails.public_path.join('manifest.json').read)
    own = own.merge('name' => names['en'], 'short_name' => names['en'])
    if brand['icon']
      own['icons'] = [{ 'src' => brand['icon'], 'sizes' => '512x512', 'type' => 'image/png', 'purpose' => 'any' },
                      { 'src' => brand['touch'] || brand['icon'], 'sizes' => '512x512', 'type' => 'image/png', 'purpose' => 'maskable' }]
    end
    [200, { 'content-type' => 'application/manifest+json; charset=utf-8', 'cache-control' => 'no-cache' }, [own.to_json]]
  end

  def domain(name)
    known = name.match?(MidyafLook::DOMAIN) && Rails.application.executor.wrap { MidyafLook.domain?(name) }
    [known ? 200 : 404, { 'content-type' => 'text/plain', 'cache-control' => 'no-store' }, [known ? "ok #{name}" : 'no']]
  end
end

Rails.application.config.middleware.insert_before 0, MidyafBrandFiles

Rails.application.routes.prepend do
  get '/midyaf/look/:account/:file', to: MidyafLook::FILES, format: false, constraints: { file: /[^\/]+/ }
  scope '/api/v1/accounts/:account_id', defaults: { format: 'json' }, format: false do
    get 'midyaf_look', to: 'api/v1/accounts/midyaf_look#show'
    post 'midyaf_look', to: 'api/v1/accounts/midyaf_look#create'
    get 'midyaf_look/domain', to: 'api/v1/accounts/midyaf_look#domain'
    post 'midyaf_look/domain', to: 'api/v1/accounts/midyaf_look#save_domain'
    delete 'midyaf_look', to: 'api/v1/accounts/midyaf_look#destroy'
  end
end
