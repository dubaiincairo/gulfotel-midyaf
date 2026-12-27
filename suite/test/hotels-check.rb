# Several hotels in one Midyaf, tried the way people use it, on a throw-away copy only (it makes hotels and people and leaves them there):
#   docker compose exec -T rails bundle exec rails runner - < hotels-check.rb
# Two new companies come in from the portal; settings, guests, the timer, meetings, pages and the log are then compared; at the end a person leaves.
abort 'throw-away copy only: this copy already has a portal key' if InstallationConfig.exists?(name: GulfotelPortalSso::CONFIG_NAME)
$stdout.sync = true
BAD = []
ok = ->(what, good, more = nil) { puts "#{good ? 'ok  ' : 'FAIL'} #{what}#{" (#{more})" if more && !good}"; BAD << what unless good }
fresh = -> { ActiveRecord::Base.connection.clear_query_cache }
KEY = SecureRandom.bytes(32)
InstallationConfig.create!(name: GulfotelPortalSso::CONFIG_NAME, value: { 'check' => Base64.strict_encode64(KEY) })
HOST = GulfotelPortalSso.audience
web = lambda do |verb, path, body = nil, head = {}, to: 'http://caddy:80'|
  uri = URI("#{to}#{path}")
  ask = Net::HTTP.const_get(verb.to_s.capitalize).new(uri.request_uri, { 'Host' => HOST, 'X-Forwarded-Proto' => 'https' }.merge(body.is_a?(Hash) ? { 'Content-Type' => 'application/json' } : {}).merge(head))
  ask.body = body.is_a?(Hash) ? body.to_json : body if body
  Net::HTTP.start(uri.host, uri.port, read_timeout: 60) { |h| h.request(ask) }.tap { fresh.call }
end
ticket = lambda do |co, who, over = {}|
  now = Time.now.to_i
  JWT.encode({ iss: GulfotelPortalSso::ISSUER, aud: HOST, sub: "u-#{who}", co: co, cn: "Hotel #{co}", nm: who, em: "#{who}@example.com", rl: 'owner', act: 'enter', jti: SecureRandom.hex, iat: now, exp: now + 60 }.merge(over), KEY, 'HS256', { kid: 'check' })
end
# every try from another address, or Chatwoot's own limit for sign-ins stops this check
tries = 0
door = ->(body) { web.call(:post, '/auth/sign_in', body, { 'X-Forwarded-For' => "203.0.#{113 + ((tries += 1) / 250)}.#{(tries % 250) + 1}" }, to: 'http://127.0.0.1:3000') }
# through the portal's door and Chatwoot's own sign-in, like a browser: gives the headers of the session
enter = lambda do |co, who, over = {}|
  to = web.call(:get, "/gulfotel/sso/enter?t=#{ticket.call(co, who, over)}")['location'].to_s
  link = Rack::Utils.parse_query(URI(to).query)
  next nil unless link['sso_auth_token']

  r = door.call({ email: link['email'], sso_auth_token: link['sso_auth_token'] })
  { 'access-token' => r['access-token'], 'client' => r['client'], 'uid' => r['uid'], 'token-type' => 'Bearer' }
end
cw = ->(h, id = nil) { { 'x-cw-access-token' => h['access-token'], 'x-cw-client' => h['client'], 'x-cw-uid' => h['uid'] }.merge(id ? { 'x-cw-account' => id.to_s } : {}) }
cookie = ->(h) { { 'Cookie' => "cw_d_session_info=#{CGI.escape(h.to_json)}" } }

# ---- two companies from the portal
b_h = enter.call('company-b', 'basma')
c_h = enter.call('company-c', 'camel')
b, c = %w[company-b company-c].map { |co| Account.find_by("custom_attributes ->> 'gulfotel_company_id' = ?", co) }
a = Account.first
ok['both companies are in, each in its own hotel', b && c && [a, b, c].uniq.size == 3 && b_h['access-token'].present? && c_h['access-token'].present?]
[b, c].each do |x|
  ok["hotel #{x.id} starts complete", x.labels.count == MidyafBase::TAGS.size && x.inboxes.pluck(:name).sort == MidyafBase::INBOXES.values.sort && x.custom_attribute_definitions.count == 9 && AgentBot.where(account: x).count == 2, [x.labels.count, x.inboxes.count, x.custom_attribute_definitions.count]]
end
keys = [a, b, c].map { |x| AgentBot.find_by(account: x, name: MidyafBase::MENU) }
ok['three menu bots, three secrets, own addresses', keys.map(&:secret).uniq.size == 3 && keys.map(&:outgoing_url).uniq.size == 3 && keys[1].outgoing_url.end_with?("/webhook/#{b.id}"), keys.map(&:outgoing_url)]
ok['many at the same moment make one hotel', (Array.new(4) { |i| Thread.new { web.call(:get, "/gulfotel/sso/enter?t=#{ticket.call('company-d', "dana#{i}")}") } }.each(&:join); fresh.call; Account.where("custom_attributes ->> 'gulfotel_company_id' = 'company-d'").count == 1)]

# ---- what was saved before belongs to the first hotel
boss = User.create!(name: 'Boss', email: 'boss@example.com', password: "Aa1!#{SecureRandom.hex(12)}", confirmed_at: Time.current)
AccountUser.create!(account: a, user: boss, role: :administrator)
a_h = boss.create_new_auth_token.slice('access-token', 'client', 'uid', 'token-type')
get = ->(h, id, part) { web.call(:get, "/api/v1/accounts/#{id}/#{part}", nil, h) }
post = ->(h, id, part, body) { web.call(:post, "/api/v1/accounts/#{id}/#{part}", body, h) }
if InstallationConfig.exists?(name: 'MIDYAF_ASSISTANT')
  ok['answers from before: the first hotel still has them', get[a_h, a.id, 'midyaf_assistant'].body.include?('OLD-Q')]
  ok['answers from before: the others do not', !get[b_h, b.id, 'midyaf_assistant'].body.include?('OLD-Q') && !get[b_h, b.id, 'midyaf_hudhud'].body.include?('OLD-topic') && !get[b_h, b.id, 'midyaf_rules'].body.include?('OLD-role')]
end

# ---- settings, saved for real
{ 'midyaf_assistant' => { do: 'faq_save', q: 'MARK-Q %s', a: 'MARK-A %s' }, 'midyaf_hudhud' => { do: 'topic_save', name: 'MARK-topic %s', about: 'x' }, 'midyaf_rules' => { do: 'closing', on: true, fields: [{ ar: 'MARK-field %s', en: 'MARK-field %s' }] } }.each do |part, body|
  [[a_h, a], [b_h, b], [c_h, c]].each { |h, x| r = post[h, x.id, part, JSON.parse(body.to_json.gsub('%s', "h#{x.id}"))]; ok["#{part}: hotel #{x.id} saves", r.code == '200', r.body[0, 100]] }
  [[a_h, a], [b_h, b], [c_h, c]].each { |h, x| found = get[h, x.id, part].body.scan(/MARK-\w+ h(\d+)/).flatten.uniq; ok["#{part}: hotel #{x.id} reads only its own", found == [x.id.to_s], found] }
end
job = JSON.parse(post[b_h, b.id, 'midyaf_assistant', { do: 'site' }].body) rescue {}
ok['a job of one hotel cannot be read in another', (MidyafAccount.with(b) { MidyafAssistant.start { { 'MARK' => MidyafAccount.id } } }).then { |id| sleep 1; get[b_h, b.id, "midyaf_assistant?job=#{id}"].body.include?('MARK') && !get[c_h, c.id, "midyaf_assistant?job=#{id}"].body.include?('MARK') }]
begin
  Current.reset; MidyafAssistant.data; ok['without a known hotel nothing is read', false]
rescue MidyafAccount::Unknown
  ok['without a known hotel nothing is read', true]
end

# ---- the phone company's key, and that nothing falls back to the first hotel
MidyafAccount.with(b) { MidyafBevatel.save('check-key-of-b') }
state_of = ->(h, x) { r = get[h, x.id, 'midyaf_bevatel']; [r.code, (JSON.parse(r.body)['configured'] rescue nil)] }
ok["the phone company's key counts in its own hotel only", state_of[b_h, b] == ['200', true] && state_of[c_h, c] == ['200', false] && state_of[a_h, a] == ['200', false], [state_of[a_h, a], state_of[b_h, b], state_of[c_h, c]]]
MidyafAccount.with(b) { MidyafBevatel.forget }
ok['the phone page opens in every hotel', [[a_h, a], [b_h, b], [c_h, c]].all? { |h, x| get[h, x.id, 'midyaf_phone'].code == '200' }]
ok['the key is not read without a known hotel', (begin; Current.reset; MidyafBevatel.key; false; rescue MidyafAccount::Unknown; true; end)]

# ---- the log
web.call(:post, "/api/v1/accounts/#{b.id}/teams", { name: 'mark-team-b' }, b_h)
web.call(:post, "/api/v1/accounts/#{c.id}/teams", { name: 'mark-team-c' }, c_h)
log = ->(h, x) { get[h, x.id, 'midyaf_rules?view=log'].body }
ok['the record of changes shows the own hotel only', log[b_h, b].include?('mark-team-b') && !log[b_h, b].include?('mark-team-c') && log[c_h, c].include?('mark-team-c') && !log[a_h, a].include?('mark-team')]
ok['the old record stayed with the first hotel', JSON.parse(log[a_h, a]).to_json.length > 1000]
ok['a sign-in is seen where the person works', log[b_h, b].include?('basma') && !log[c_h, c].include?('basma')]

# ---- the menu bot: rules, then a guest in each hotel
60.times { break if web.call(:get, '/midyaf-bot/rules', nil, cw[c_h, c.id]).code == '200'; sleep 2 }
rules = lambda do |h, x|
  now = JSON.parse(web.call(:get, '/midyaf-bot/rules', nil, cw[h, x.id]).body)
  team = x.teams.first
  r = now['rules'].deep_dup
  r.merge!('on' => true, 'welcome' => "MARK-welcome h#{x.id}", 'choices' => [{ 'key' => 'a', 'on' => true, 'title' => "Branch h#{x.id}", 'button' => '', 'label' => '', 'bookingUrl' => "https://h#{x.id}.example/book", 'aliases' => [], 'mentions' => [], 'teamId' => team.id, 'personId' => 0, 'hours' => nil }])
  r['tickets'].merge!('branches' => [{ 'key' => 'a', 'name' => "Branch h#{x.id}", 'en' => "Branch h#{x.id}", 'label' => '', 'teamId' => team.id }], 'people' => [{ 'id' => x.users.first.id, 'name' => 'x', 'ar' => 'x' }])
  web.call(:put, '/midyaf-bot/rules', { rev: now['rev'], rules: r }, cw[h, x.id])
end
[[b_h, b], [c_h, c]].each { |h, x| r = rules[h, x]; ok["the bot saves the rules of hotel #{x.id}", r.code == '200', r.body[0, 200]] }
ok['rules of another hotel are closed', web.call(:get, '/midyaf-bot/rules', nil, cw[b_h, c.id]).code == '401' && web.call(:get, '/midyaf-bot/rules', nil, cw[b_h, a.id]).code == '401']
ok['the first hotel kept its rules', !web.call(:get, '/midyaf-bot/rules', nil, cw[a_h, a.id]).body.include?('MARK-welcome')]
chats = [b, c].to_h do |x|
  box = x.inboxes.create!(name: 'Guests', channel: Channel::Api.create!(account: x))
  AgentBotInbox.create!(inbox: box, agent_bot: AgentBot.find_by(account: x, name: MidyafBase::MENU))
  guest = x.contacts.create!(name: "Guest h#{x.id}", phone_number: "+9665000000#{10 + x.id}")
  link = ContactInbox.create!(contact: guest, inbox: box, source_id: SecureRandom.uuid)
  chat = Conversation.create!(account: x, inbox: box, contact: guest, contact_inbox: link, status: :pending)
  chat.messages.create!(account: x, inbox: box, message_type: :incoming, content: 'السلام عليكم', sender: guest)
  [x.id, chat]
end
30.times { fresh.call; break if chats.values.all? { |chat| chat.messages.outgoing.exists? }; sleep 1 }
chats.each { |id, chat| said = chat.messages.outgoing.pluck(:content).join(' '); ok["a guest of hotel #{id} is welcomed with its own words", said.scan(/MARK-welcome h(\d+)/).flatten.uniq == [id.to_s], said[0, 120]] }
chats.each { |_, chat| chat.messages.create!(account: chat.account, inbox: chat.inbox, message_type: :incoming, content: '1', sender: chat.contact) }
30.times { fresh.call; break if chats.values.all? { |chat| chat.reload.team_id }; sleep 1 }
chats.each { |id, chat| ok["the choice goes to the team of hotel #{id}", chat.reload.team&.account_id == id && chat.open?, chat.status] }
ok['branches inside the program', MidyafBranches.all(b.id).to_json.include?("h#{b.id}") && !MidyafBranches.all(b.id).to_json.include?("h#{c.id}")]
form = ->(x) { MidyafBase.row(x).value.to_h.stringify_keys['form'] }
ok['website forms arrive in the hotel of their key', web.call(:post, '/midyaf-bot/site-chat', { event: 'start', chatId: 'chat-of-c-1', name: 'Web guest', phone: '0512345678' }, { 'x-form-alert-key' => form[c] }).code == '200' && c.contacts.exists?(name: 'Web guest') && Contact.where(name: 'Web guest').count == 1]
me = JSON.parse(web.call(:get, '/midyaf-bot/tickets/me', nil, cw[c_h]).body)
ok['the ticket form knows its hotel without being told', me['account'] == c.id && me['branches'].pluck('name') == ["Branch h#{c.id}"], me]
ok['the inside address is closed from outside', web.call(:get, '/midyaf-inside/hotels').code == '404' && web.call(:get, '/midyaf-inside/hotels', nil, {}, to: 'http://127.0.0.1:3000').code == '404']

# ---- the timer: late chats are looked for in every hotel
[b, c].each { |x| MidyafAccount.with(x) { MidyafRules.save('targets', MidyafRules.data['targets'].merge('on' => true)) } }
Redis::Alfred.delete('sb_rules_tick'); MidyafRules.instance_variable_set(:@quick, nil)
done = MidyafRules.tick
ok['the timer visits every hotel', done.keys.sort == Account.active.pluck(:id).sort && done.values.all?, done]

# ---- pages
page = ->(h, path = '/app/accounts/1/dashboard') { web.call(:get, path, nil, h ? cookie[h] : {}).body.force_encoding('UTF-8') }
35.times { break if page[b_h, "/app/accounts/#{b.id}/dashboard"][/SB_BRANCHES = (.*?);/, 1].to_s.include?("h#{b.id}"); sleep 1 } # the app asks the bot every 30 seconds
ok['the page names branches of the signed-in hotel only', page[b_h, "/app/accounts/#{b.id}/dashboard"][/SB_BRANCHES = (.*?);/, 1].to_s.then { |x| x.include?("h#{b.id}") && !x.include?("h#{c.id}") }]
ok["no branches for strangers, nor at another hotel's address", page[nil, '/app/login'][/SB_BRANCHES = (.*?);/, 1] == '[]' && page[b_h, "/app/accounts/#{c.id}/dashboard"][/SB_BRANCHES = (.*?);/, 1] == '[]']
state = ->(h, id) { JSON.parse(web.call(:get, "/midyaf/channels.json#{"?account=#{id}" if id}", nil, h ? cookie[h] : {}).body) }
ok['channel states: own hotel only, none for strangers', state[nil, b.id] == {} && state[b_h, c.id] == {} && state[b_h, b.id].to_json.length > 5, [state[nil, b.id], state[b_h, c.id], state[b_h, b.id]]]
post[c_h, c.id, 'midyaf_look', { part: 'brand', ar: 'فندق سي', en: 'MARK-look c' }]
sleep 6
ok['name on the pages: own hotel when signed in, the product for strangers', page[c_h, "/app/accounts/#{c.id}/dashboard"].include?('MARK-look c') && !page[b_h, "/app/accounts/#{b.id}/dashboard"].include?('MARK-look c') && !page[nil, '/app/login'].include?('MARK-look c') && !page[nil, '/privacy'].include?('MARK-look c') && page[c_h, '/privacy'].then { |x| x.include?('MARK-look c') || x.include?('فندق سي') }]

# ---- meetings (the calls themselves need the meeting service; here only who may do what)
MidyafMeet.write { |book| book['checkroom'] = { 'account' => b.id, 'at' => Time.now.to_i } } if MidyafMeet.respond_to?(:write)
begin
  MidyafMeet.ours!({ 'account' => b.id }, c); ok["another hotel cannot run a meeting", false]
rescue MidyafMeet::Failed
  ok['another hotel cannot run a meeting', (MidyafMeet.ours!({ 'account' => b.id }, b); true)]
end

# ---- a person leaves
enter.call('company-b', 'nada', rl: 'member')
nada = User.from_email('nada@example.com')
n_h = enter.call('company-b', 'nada', rl: 'member')
nada.update!(password: 'Nada-check-1!'); n_h = enter.call('company-b', 'nada', rl: 'member')
token, cable = nada.reload.access_token.token, nada.pubsub_token
chats[b.id].messages.create!(account: b, inbox: chats[b.id].inbox, message_type: :outgoing, content: 'from nada', sender: nada)
chats[b.id].update!(assignee: nada)
leave = ->(co, who, over = {}) { web.call(:post, '/gulfotel/sso/leave', URI.encode_www_form(t: ticket.call(co, who, { act: 'leave' }.merge(over))), { 'Content-Type' => 'application/x-www-form-urlencoded' }) }
ok['before: signed in', get[n_h, b.id, 'conversations'].code == '200' && door.call({ email: 'nada@example.com', password: 'Nada-check-1!' }).code == '200']
ok['a wrong ticket is refused without a word', [leave.call('company-b', 'nada', act: 'enter'), leave.call('company-b', 'nada', aud: 'x'), leave.call('company-b', 'nada', exp: Time.now.to_i + 900), web.call(:post, '/gulfotel/sso/leave', 't=x', { 'Content-Type' => 'application/x-www-form-urlencoded' })].all? { |r| r.code == '401' && r.body.to_s.empty? }]
ok['a leave ticket does not open the door', web.call(:get, "/gulfotel/sso/enter?t=#{ticket.call('company-b', 'nada', act: 'leave')}")['location'].include?('sso-failed')]
ok['leaving another company changes nothing here', leave.call('company-c', 'nada').code == '200' && get[n_h, b.id, 'conversations'].code == '200' && AccountUser.exists?(account: b, user: nada)]
same = { jti: SecureRandom.hex }
r = leave.call('company-b', 'nada', same)
ok['leave: {"ok":true}', r.code == '200' && JSON.parse(r.body) == { 'ok' => true }, "#{r.code} #{r.body}"]
ok['each ticket works once', leave.call('company-b', 'nada', same).code == '401']
nada.reload
ok['no longer a member, session and keys ended', !AccountUser.exists?(account: b, user: nada) && get[n_h, b.id, 'conversations'].code == '401' && web.call(:get, '/api/v1/profile', nil, { 'api_access_token' => token }).code == '401' && nada.pubsub_token != cable && nada.tokens == {}]
ok['the own sign-in page does not let them in', door.call({ email: 'nada@example.com', password: 'Nada-check-1!' }).then { |x| x.code == '401' }]
ok['old messages keep the name', Message.find_by(content: 'from nada').sender == nada && nada.name == 'nada']
20.times { fresh.call; break unless chats[b.id].reload.assignee_id; sleep 1 }
ok['their chats are free for others', chats[b.id].reload.assignee_id.nil?]
ok['somebody unknown: also {"ok":true}', leave.call('company-b', 'nobody').then { |x| x.code == '200' && JSON.parse(x.body) == { 'ok' => true } } && leave.call('company-zzz', 'nada').code == '200']
ok['a good ticket brings them back', enter.call('company-b', 'nada', rl: 'member').then { |h| h && get[h, b.id, 'conversations'].code == '200' } && door.call({ email: 'nada@example.com', password: 'Nada-check-1!' }).code == '200']
puts BAD.empty? ? "\nALL GOOD" : "\n#{BAD.size} FAILED: #{BAD.join(' | ')}"
