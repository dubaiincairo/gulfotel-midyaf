# The way in from the portal, tried with real tickets on a throw-away copy only (it sets a key and signs in an invented person):
#   docker compose exec rails bundle exec rails runner - < sso-check.rb
# With GULFOTEL_COMPANY_ID=company-a only that company gets in; without it both do, each into its own account.
abort 'throw-away copy only: this copy already has a portal key' if InstallationConfig.exists?(name: GulfotelPortalSso::CONFIG_NAME)
key = SecureRandom.bytes(32)
InstallationConfig.create!(name: GulfotelPortalSso::CONFIG_NAME, value: { 'check' => Base64.strict_encode64(key) })
ask = lambda do |co, over = {}|
  now = Time.now.to_i
  claims = { iss: GulfotelPortalSso::ISSUER, aud: GulfotelPortalSso.audience, sub: "u-#{co}", co: co, cn: co, nm: co, em: "#{co}@example.com", rl: 'owner',
             act: 'enter', jti: SecureRandom.hex, iat: now, exp: now + 60 }.merge(over)
  uri = URI("http://127.0.0.1:3000/gulfotel/sso/enter?t=#{JWT.encode(claims, key, 'HS256', { kid: 'check' })}")
  to = Net::HTTP.start(uri.host, uri.port) { |h| h.get(uri.request_uri, 'Host' => GulfotelPortalSso.audience, 'X-Forwarded-Proto' => 'https')['location'].to_s }
  ActiveRecord::Base.connection.clear_query_cache # rails runner remembers answers; the server changed them meanwhile
  user = User.from_email("#{co}@example.com")
  puts "#{co} #{over.keys.join}: #{to.include?('sso_auth_token') ? 'in' : to[/notice=.*/] || to[0, 60]}, accounts of this person #{user ? user.account_ids : []}, accounts in all #{Account.count}"
end
before = Account.count
puts "company set: #{GulfotelPortalSso::COMPANY.inspect}, accounts before: #{before}"
ask.call('company-a')
ask.call('company-a')
ask.call('company-b')
ask.call('company-b', acc: '1')
ask.call('Company-A')
