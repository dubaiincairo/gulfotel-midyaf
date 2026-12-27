# frozen_string_literal: true

# Midyaf: the public and staff pages with the company's own name (owner, 27 Dec 2026: "the privacy page and the staff guide should take the company
# name from the company name fields instead of hardcoded"). The files stay in deploy/site (mounted at /app/sb-site); inner Caddy sends only the addresses
# below here, everything else of these pages (pictures, styles, fonts) is still served by Caddy itself. Because the name is written in on the server, link
# previews and Meta's check of the privacy page see it too.
# In the files:  {{ar}} {{en}} {{legal_ar}} {{legal_en}} {{email}} {{site}} {{phone}}   from MidyafLook.names
#                {{home}} = https://<this address>, {{host}}, {{maildomain}}, {{icon}} (the company's icon), {{banner}} (picture for link previews)
#                {{js:ar}} inside a script of an HTML page;  {{#x}}…{{/x}} only when x is set, {{^x}}…{{/x}} only when it is not;  x may be "built":
#                the company of MidyafLook::BUILT_IN with nothing changed, which keeps its own drawn banner and icons.
class MidyafPages
  ROOT = Rails.root.join('sb-site')
  FILES = {
    '/privacy' => 'privacy.html', '/privacy/' => 'privacy.html', '/guide' => 'guide.html', '/guide/' => 'guide.html',
    '/help/' => 'help/index.html', '/help/index.html' => 'help/index.html', '/help/guide.js' => 'help/guide.js',
    '/help/content.ar.json' => 'help/content.ar.json', '/help/content.en.json' => 'help/content.en.json',
    '/meet/' => 'meet/index.html', '/meet/index.html' => 'meet/index.html', '/meet/meet.js' => 'meet/meet.js',
    '/tickets/manifest.webmanifest' => 'blue-ticket/app/manifest.webmanifest'
  }.freeze
  ANY = { '/call/' => 'call/index.html', '/tickets/' => 'blue-ticket/app/index.html', '/tickets-portal/' => 'blue-ticket/portal/index.html' }.freeze
  TYPES = { 'html' => 'text/html; charset=utf-8', 'js' => 'text/javascript; charset=utf-8', 'json' => 'application/json; charset=utf-8',
            'webmanifest' => 'application/manifest+json; charset=utf-8' }.freeze
  CAMERA = 'camera=(self), microphone=(self), display-capture=(self)'
  MARK = /\{\{(js:)?([a-z_]+)\}\}/
  PART = /\{\{([#^])([a-z_]+)\}\}(.*?)\{\{\/\2\}\}/m

  class << self
    def file(path)
      FILES[path] || ANY.find { |start, _| path.start_with?(start) }&.last
    end

    # id: the hotel to name; without it the hotel of the address
    def values(host, id = nil)
      names = id ? MidyafLook.shown_names(id) : MidyafLook.names(host)
      brand = id ? MidyafLook.shown_brand(id) : MidyafLook.brand(host)
      home = host != MidyafLook.home_host && MidyafLook.domain?(host) ? "https://#{host}" : ENV.fetch('FRONTEND_URL', '').chomp('/')
      names.merge('host' => home.sub(%r{\Ahttps?://}, ''), 'home' => home, 'maildomain' => names['email'].split('@').last.to_s, 'icon' => brand['icon'].to_s, 'banner' => (brand['touch'] || brand['icon']).to_s,
                  'built' => names['built'] ? '1' : '', 'account' => id.to_s)
    end

    def fill(text, values, type)
      2.times { text = text.gsub(PART) { ($1 == '#') == values[$2].present? ? $3 : '' } }
      text.gsub(MARK) do
        value = values.fetch($2) { next $& }.to_s
        $1 || type != 'html' ? value.to_json[1..-2].gsub("'", '\u0027').gsub('&', '\u0026').gsub('`', '\u0060') : ERB::Util.html_escape(value)
      end
    end

    # a text file as a person at this address reads it (Captain Hudhud reads the staff guide this way)
    def read(name, host, id = nil)
      fill(ROOT.join(name).read, values(host, id), name.split('.').last)
    end
  end

  def initialize(app)
    @app = app
  end

  def call(env)
    path = env['PATH_INFO'].to_s
    name = %w[GET HEAD].include?(env['REQUEST_METHOD']) && self.class.file(path)
    return @app.call(env) unless name && ROOT.join(name).file?

    answer(path, name, env)
  end

  private

  def answer(path, name, env)
    request = Rack::Request.new(env)
    host = request.host.to_s.downcase
    body = Rails.application.executor.wrap { self.class.read(name, host, MidyafLook.shown(request, host)) }
    tag = %("#{Digest::SHA256.hexdigest(body)[0, 24]}")
    head = { 'cache-control' => 'private, no-cache', 'etag' => tag, 'x-content-type-options' => 'nosniff', 'x-robots-tag' => 'noindex, nofollow, noarchive, nosnippet' }
    head['referrer-policy'] = 'no-referrer' if path.start_with?('/call/', '/meet/')
    head['permissions-policy'] = CAMERA if path.start_with?('/call/')
    head['permissions-policy'] = "#{CAMERA}, speaker-selection=(self), screen-wake-lock=(self)" if path.start_with?('/meet/')
    # the web server in front adds the way it packed the answer to the mark ("…-gzip")
    return [304, head, []] if env['HTTP_IF_NONE_MATCH'].to_s.include?(tag[1..-2])

    [200, head.merge('content-type' => TYPES[name.split('.').last], 'content-length' => body.bytesize.to_s), env['REQUEST_METHOD'] == 'HEAD' ? [] : [body]]
  end
end

Rails.application.config.middleware.insert_after MidyafBrandFiles, MidyafPages
