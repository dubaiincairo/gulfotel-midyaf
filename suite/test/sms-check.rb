# Text messages (config/initializers/midyaf_sms.rb) against three stand-in companies, on a throw-away copy only (it makes two hotels and leaves them there).
# The copy's .env needs MIDYAF_TAQNYAT_URL=http://rails:9701, MIDYAF_CORBIT_URL=http://rails:9702 and MIDYAF_JAWALY_URL=http://rails:9703, so nothing can reach the real companies:
#   docker compose exec -T rails bundle exec rails runner - < sms-check.rb
abort 'the three stand-in addresses are missing in .env' unless MidyafSms::COMPANIES.values == %w[http://rails:9701 http://rails:9702 http://rails:9703]
$stdout.sync = true
BAD = []
ok = ->(what, good, more = nil) { puts "#{good ? 'ok  ' : 'FAIL'} #{what}#{" (#{more})" if more && !good}"; BAD << what unless good }
says = ->(word, what, &work) { got = begin; work.call; 'nothing'; rescue MidyafSms::Failed => e; e.message; end; ok.call(what, got == word, got) }
fresh = -> { ActiveRecord::Base.connection.clear_query_cache }

# ---- the three companies. SEEN = what they were asked; ACT = how they behave next
SEEN = Queue.new
LAST = []
ACT = {}
GOOD = 'good-key-of-the-hotel-123'
PAIR = %w[the-app-key-77 the-app-secret-88].freeze
# 4jawaly: the answers as its own published package reads them (n8n-nodes-fourjawaly 1.20.2)
def jawaly(verb, path, head, body)
  return [400, { code: 400, message: 'التوكن منتهى او انة غير مفعل', is_token_expired: true }] unless head['authorization'] == "Basic #{Base64.strict_encode64(PAIR.join(':'))}"
  return ACT.delete(:next) if ACT[:next] && verb == 'POST'

  case path
  when %r{\A/api/v1/account/area/me/packages\?} then [200, { code: 200, total_balance: 640 }]
  when %r{\A/api/v1/account/area/senders\?} then [200, { code: 200, items: { data: [{ sender_name: 'OASIS', is_default: 1, status: 1 }] } }]
  when '/api/v1/account/area/sms/send' then [200, { code: 200, job_id: SecureRandom.hex(6), messages: [{ inserted_numbers: body['messages'][0]['numbers'].size, error_numbers: [] }] }]
  else [405, { message: '' }]
  end
end

def answer(port, verb, path, head, body)
  return jawaly(verb, path, head, body) if port == 9703
  return [401, port == 9701 ? { statusCode: 401, message: 'Unauthorized' } : { code: 'C-02001' }] unless head['authorization'] == "Bearer #{GOOD}"
  return ACT.delete(:next) if ACT[:next] && verb == 'POST' && path.match?(%r{/messages|/send\z})

  id = "m#{SecureRandom.hex(6)}"
  if port == 9701
    case path
    when '/account/balance' then [200, { statusCode: 200, accountStatus: 'active', accountExpiryDate: '2027-11-01', balance: '1,250.75', currency: 'SAR' }]
    when '/v1/messages/senders' then [200, { statusCode: 200, senders: [{ senderName: 'OASIS', status: 'active' }, { senderName: 'OASIS-AD', status: 'pending' }] }]
    when '/v1/messages' then [201, { statusCode: 201, messageId: id, cost: 0.1, accepted: "[#{body['recipients'].join(',')},]" }]
    else [404, {}]
    end
  else
    case path
    when '/api/v1/get-balance' then [200, { status: 'Success', data: { balance: 900 } }]
    when '/api/v1/sendernames' then [200, { data: [{ name: 'OASIS', status: 'approved' }] }]
    when '/api/v1/send', '/api/v1/otp/send' then [200, { status: 'Success', data: { message: { id: id, status: 'pending' } } }]
    when %r{\A/api/v1/message-report/} then ACT[:report] ? [200, { jobId: 'j', msgs: [{ destAddress: '9665', accepted: true, status: ACT[:report] }] }] : [422, { code: 'C-10001' }]
    when %r{\A/api/v1/registered-templates/} then [200, { data: { variables: [{ key: 'day', position: 2 }, { key: 'number', position: 1 }] } }]
    when '/api/v1/otp/templates' then ACT[:codes] ? [200, { data: [{ templateId: 7, name: 'Payment' }, { templateId: 9, name: 'رمز تسجيل الدخول' }] }] : [403, { code: 'C-16001' }]
    else [404, {}]
    end
  end
end
[9701, 9702, 9703].each do |port|
  door = TCPServer.new('0.0.0.0', port)
  Thread.new do
    loop do
      Thread.new(door.accept) do |s|
        verb, path = s.gets.to_s.split
        head = {}
        while (l = s.gets.to_s.chomp) != ''
          k, v = l.split(': ', 2)
          head[k.downcase] = v
        end
        text = s.read(head['content-length'].to_i).to_s
        body = text.empty? ? {} : JSON.parse(text)
        LAST << { port: port, verb: verb, path: path, head: head, body: body }
        if ACT[:cut] && path.match?(%r{/messages\z|/send\z})
          ACT.delete(:cut)
          s.close # the line breaks after the message was taken
        else
          code, said = answer(port, verb, path, head, body)
          out = said.to_json
          s.write("HTTP/1.1 #{code} X\r\nContent-Type: application/json\r\nContent-Length: #{out.bytesize}\r\nConnection: close\r\n\r\n#{out}")
          s.close
        end
      rescue StandardError => e
        puts "stand-in: #{e.class} #{e.message}"
      end
    end
  end
end
sends = -> { LAST.select { |x| x[:path].match?(%r{/v1/messages\z|/send\z}) } }

# ---- two hotels with an administrator and an agent each, one guest and one chat in the first
tag = SecureRandom.hex(3)
person = lambda do |account, role|
  u = User.new(name: "sms #{role}", email: "#{role}-#{tag}-#{account.id}@example.com", password: "#{SecureRandom.hex(12)}aA1!")
  u.skip_confirmation!
  u.save!
  AccountUser.create!(account: account, user: u, role: role)
  u
end
a, b = %w[one two].map { |n| Account.create!(name: "sms #{n} #{tag}", locale: 'ar') }
boss, clerk, other = person.call(a, :administrator), person.call(a, :agent), person.call(b, :administrator)
box = Channel::Api.create!(account: a).then { |ch| Inbox.create!(account: a, channel: ch, name: 'x') }
InboxMember.create!(inbox: box, user: clerk)
guest = a.contacts.create!(name: 'Fahd', phone_number: '+966520001111')
link = ContactInbox.create!(contact: guest, inbox: box, source_id: SecureRandom.hex)
chat = Conversation.create!(account: a, inbox: box, contact: guest, contact_inbox: link, assignee: clerk)
web = lambda do |user, account, body = nil, query = ''|
  uri = URI("http://127.0.0.1:3000/api/v1/accounts/#{account.id}/midyaf_sms#{query}")
  ask = (body ? Net::HTTP::Post : Net::HTTP::Get).new(uri.request_uri, { 'Host' => MidyafSignin.home.then { |h| URI(h).host }, 'X-Forwarded-Proto' => 'https', 'Content-Type' => 'application/json', 'api_access_token' => user.access_token.token })
  ask.body = body.to_json if body
  r = Net::HTTP.start(uri.host, uri.port, read_timeout: 60) { |h| h.request(ask) }
  fresh.call
  [r.code.to_i, (JSON.parse(r.body) rescue {})]
end
line = ->(id) { MidyafLog.run('SELECT * FROM midyaf_log WHERE id = ?', id).first }
newest = ->(account = a) { MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' ORDER BY id DESC LIMIT 1", account.id).first }
arrive = (MidyafSms.today + 10).iso8601

# ---- settings
c, d = web.call(boss, a, nil, '?view=set')
ok.call('nothing is connected at first', c == 200 && !d['saved'] && !d['on'], [c, d].to_s[0, 300])
ok.call('the agent sees no settings', web.call(clerk, a, nil, '?view=set')[0] == 403)
ok.call('the agent changes no settings', web.call(clerk, a, { do: 'connect', provider: 'taqnyat', key: GOOD })[0] == 403)
ok.call('somebody of another hotel gets nothing', [401, 403, 404].include?(web.call(other, a, nil, '?view=set')[0]))
c, d = web.call(boss, a, { do: 'connect', provider: 'taqnyat', key: 'wrong-key-0000000' })
ok.call('a wrong key is refused', c == 422 && d['error'] == 'key', d.to_s)
ok.call('and not kept', !web.call(boss, a, nil, '?view=set')[1]['saved'])
c, d = web.call(boss, a, { do: 'connect', provider: 'taqnyat', key: GOOD })
ok.call('Taqnyat: balance and sender names', c == 200 && d.dig('live', 'balance') == 1250.75 && d.dig('live', 'senders').map { |s| s['ok'] } == [true, false], d['live'].to_s)
ok.call('the key is never shown', !d.to_s.include?(GOOD) && !MidyafAccount.row('MIDYAF_SMS', a).value.to_s.include?(GOOD))
ok.call('it cannot be switched on without a sender name', web.call(boss, a, { do: 'switch', on: true })[1]['error'] == 'sender')
ok.call('an advertising name is no service name', web.call(boss, a, { do: 'save', sender: 'OASIS-AD' })[1]['error'] == 'sender')
c, d = web.call(boss, a, { do: 'save', sender: 'OASIS', ad: 'OASIS-ad', name: 'فندق الواحة', remind: { on: true, days: 1, hour: 11 }, backup: true })
ok.call('names are kept', c == 200 && d['ad'] == 'OASIS-AD' && d['name'] == 'فندق الواحة' && !d['on'], d.to_s[0, 300])
ok.call('off: no message goes out', web.call(boss, a, { do: 'send', to: '0520001111', booking: '481', arrival: arrive })[1]['error'] == 'off' && sends.call.empty?)
ok.call('switched on', web.call(boss, a, { do: 'switch', on: true })[1]['on'])
ok.call('the other hotel is still empty', !web.call(other, b, nil, '?view=set')[1]['saved'])

# ---- confirmation from a chat by an agent
c, d = web.call(clerk, a, { do: 'send', chat: chat.display_id, booking: '48210', arrival: arrive })
sent = sends.call.last
ok.call('an agent sends a confirmation from the chat', c == 200 && sent && sent[:body]['recipients'] == ['966520001111'] && sent[:body]['sender'] == 'OASIS' && sent[:body]['body'].include?('48210'), [c, d].to_s[0, 300])
ok.call('the staff see a private note', chat.messages.reorder(:id).last.then { |m| m&.private && m.content.include?('48210') })
wait, first = d['last'].first(2)
ok.call('the reminder waits for the day before', wait['state'] == 'waiting' && wait['due'] == (ActiveSupport::TimeZone['Asia/Riyadh'].parse(arrive) - 13.hours).to_i, wait.to_s)
ok.call('the confirmation is "sent"', first['state'] == 'sent')
ok.call('the same text twice is stopped', web.call(clerk, a, { do: 'send', chat: chat.display_id, booking: '48210', arrival: arrive })[1]['error'] == 'twice')
ok.call('an agent cannot send to a typed number', web.call(clerk, a, { do: 'send', to: '0520001112', booking: '1', arrival: arrive })[0] == 403)
ok.call('a booking number with a link is refused', web.call(clerk, a, { do: 'send', chat: chat.display_id, booking: 'http://x.y', arrival: arrive })[1]['error'] == 'booking')
ok.call('a date in the past is refused', web.call(clerk, a, { do: 'send', chat: chat.display_id, booking: '1', arrival: '2020-01-01' })[1]['error'] == 'arrival')
web.call(clerk, a, { do: 'send', chat: chat.display_id, booking: '48210', arrival: (Date.iso8601(arrive) + 2).iso8601 })
rows = MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND data->>'what' = 'remind' ORDER BY id", a.id)
ok.call('a new date replaces the reminder', rows.map { |r| r['data']['state'] } == %w[cancelled waiting], rows.map { |r| r['data']['state'] }.to_s)
ok.call('a number abroad is refused', web.call(boss, a, { do: 'send', to: '+971501234567', booking: '1', arrival: arrive })[1]['error'] == 'mobile')

# ---- Taqnyat tells us
hook = ->(token, body) { Net::HTTP.start('127.0.0.1', 3000) { |h| h.post("/midyaf/sms/#{token}", body.to_json, { 'Content-Type' => 'application/json', 'X-Forwarded-Proto' => 'https' }) }.tap { fresh.call } }
set = MidyafSms.settings(a)
ref = line.call(first['id'])['ref']
r = hook.call(set['hook'], { messageId: ref, status: 'DELIVRD', recipient: '966520001111' })
ok.call('the notice is answered with the pass phrase', r.code == '200' && r.body == set['phrase'], "#{r.code} #{r.body[0, 80]}")
ok.call('the message is "delivered"', line.call(first['id'])['data']['state'] == 'delivered')
ok.call('a wrong address gets nothing', hook.call('x' * 43, { messageId: ref, status: 'UNDELIV' }).code == '404')
hook.call(set['hook'], { messageId: ref, status: 'UNDELIV' })
ok.call('"delivered" stays delivered', line.call(first['id'])['data']['state'] == 'delivered')

# ---- what can go wrong
{ [200, { statusCode: 3, message: 'x' }] => 'balance', [400, { statusCode: 13 }] => 'sender', [400, { statusCode: 131 }] => 'text', [403, { statusCode: 102 }] => 'rights', [429, {}] => 'busy' }.each_with_index do |(act, word), i|
  ACT[:next] = act
  ok.call("Taqnyat refuses: #{word}", web.call(boss, a, { do: 'send', what: 'remind', to: "05200022#{10 + i}", booking: '7', arrival: arrive })[1]['error'] == word, newest.call['data'].to_s)
end
ACT[:cut] = true
n = sends.call.size
web.call(boss, a, { do: 'send', what: 'remind', to: '0520003333', booking: '8', arrival: arrive })
ok.call('a broken line is "not certain" and not sent again', newest.call['data']['state'] == 'unknown' && sends.call.size == n + 1, "#{newest.call['data']['state']} #{sends.call.size - n}")
MidyafAccount.with(a) { MidyafSms.save({ limit: 1 }) }
ok.call('the daily limit holds', web.call(boss, a, { do: 'send', what: 'remind', to: '0520003334', booking: '9', arrival: arrive })[1]['error'] == 'limit')
MidyafAccount.with(a) { MidyafSms.save({ limit: 200 }) }

# ---- reminders that are due, and the timer
id = MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND data->>'state' = 'waiting' ORDER BY id DESC LIMIT 1", a.id).first['id']
MidyafLog.run('UPDATE midyaf_log SET data = data || ? WHERE id = ? RETURNING id, data', { at: Time.now.to_i - 60 }.to_json, id)
n = sends.call.size
MidyafAccount.with(a) { MidyafSms.round(a) }
40.times { break if line.call(id).tap { fresh.call }['data']['state'] == 'sent'; sleep 0.5 }
ok.call('a due reminder goes out once', line.call(id)['data']['state'] == 'sent' && sends.call.size == n + 1, "#{line.call(id)['data']['state']} #{sends.call.size - n}")
one = MidyafAccount.with(a) { MidyafSms.order(a, what: 'remind', to: '0520004443', lang: 'ar', vars: { 'booking' => '1', 'arrival' => 'x' }, at: 1.hour.from_now) }
n = sends.call.size
got = 3.times.map { Thread.new { ActiveRecord::Base.connection_pool.with_connection { MidyafSms.deliver(one) } } }.map(&:value)
ok.call('three processes at once: a message is taken only once', got.compact.size == 1 && sends.call.size == n + 1, "#{got.compact.size} #{sends.call.size - n}")
late = MidyafAccount.with(a) { MidyafSms.order(a, what: 'remind', to: '0520004444', lang: 'ar', vars: { 'booking' => '1', 'arrival' => 'x' }, at: 7.hours.ago) }
MidyafAccount.with(a) { MidyafSms.round(a) }
ok.call('much too late: not sent', line.call(late)['data'].values_at('state', 'why') == %w[failed late])
web.call(boss, a, { do: 'send', to: '0520005555', booking: '55', arrival: arrive })
id = newest.call['id']
ok.call('a reminder can be cancelled', web.call(boss, a, { do: 'cancel', id: id })[0] == 200 && line.call(id)['data']['state'] == 'cancelled')
ok.call('not by another hotel', web.call(other, b, { do: 'cancel', id: rows.last['id'] })[1]['error'] == 'gone')

# ---- a WhatsApp reply that did not arrive
said = chat.messages.create!(account_id: a.id, inbox_id: box.id, message_type: :outgoing, content: 'x', sender: clerk, source_id: "wamid.#{tag}")
n = sends.call.size
MidyafAccount.with(a) { 2.times { MidyafSms.backup(said, 131_026) } }
ok.call('the guest is told by text message, once a day', sends.call.size == n + 1 && newest.call['data']['what'] == 'backup', "#{sends.call.size - n}")
MidyafAccount.with(a) { MidyafSms.save({ backup: false }) }

# ---- registered texts
says.call('vars', 'an unknown value is refused') { MidyafAccount.with(a) { MidyafSms.write_text('confirm', 'ar', 'حجزك {price} مؤكد لدينا', '') } }
says.call('edges', 'a text may not end with a value') { MidyafAccount.with(a) { MidyafSms.write_text('confirm', 'ar', 'رقم حجزك هو {booking}', '') } }
MidyafAccount.with(a) { MidyafSms.write_text('confirm', 'ar', 'حجزك رقم {booking} مؤكد والوصول {arrival} بإذن الله', 'booking_ok') }
web.call(boss, a, { do: 'send', to: '0520006666', booking: '66', arrival: arrive })
x = sends.call.last[:body]
ok.call('Taqnyat gets the registered name and the values only', x['templateName'] == 'booking_ok' && x['variables'].keys == %w[booking arrival] && !x.key?('body'), x.to_s)

# ---- agreed and stopped
ok.call('the agent writes down that the guest agreed', web.call(clerk, a, { do: 'agree', chat: chat.display_id, how: 'reception' })[1].dig('ads', 'yes') == true)
ok.call('the agent does not see the whole list', web.call(clerk, a, nil, '?view=people')[0] == 403)
c, d = web.call(boss, a, { do: 'import', yes: true, said: 'نموذج الاستقبال', list: "0520007001, سارة\n0520007002;علي\n0520007001\nabc\n+966520001111, Fahd\n" })
ok.call('a list comes in', d['got'] == { 'added' => 2, 'had' => 2, 'stopped' => 0, 'wrong' => 1 } && d['yes'] == 3, d['got'].to_s)
ok.call('without proof it does not', web.call(boss, a, { do: 'import', yes: true, said: '', list: '0520007009' })[1]['error'] == 'said')
n = sends.call.size
chat.messages.create!(account_id: a.id, inbox_id: box.id, message_type: :incoming, content: ' إيقاف ', sender: guest)
40.times { fresh.call; break if sends.call.size > n; sleep 0.5 }
ok.call('the guest writes "stop": taken off and told', MidyafLog.find('smsok', '966520001111', a.id)['data']['yes'] == false && sends.call.size == n + 1 && sends.call.last[:body].to_s.include?('الدعائية'))
ok.call('an import does not bring the guest back', web.call(boss, a, { do: 'import', yes: true, said: 'نموذج الاستقبال', list: '0520001111' })[1]['got']['stopped'] == 1)
ok.call('the search finds a name and a number', [web.call(boss, a, nil, "?view=people&find=#{CGI.escape('سارة')}"), web.call(boss, a, nil, '?view=people&find=0520007001')].all? { |_, y| y['list'].size == 1 })
ok.call('the other hotel sees nobody', web.call(other, b, nil, '?view=people')[1].values_at('yes', 'no', 'list') == [0, 0, []])

# ---- a campaign
zone = ActiveSupport::TimeZone['Asia/Riyadh']
good_time = (zone.now.beginning_of_day + 2.days + 17.hours).to_i
ok.call('3 am is refused', web.call(boss, a, { do: 'ad', title: 'عرض', text: 'خصم على الأجنحة هذا الأسبوع', at: (zone.now.beginning_of_day + 2.days + 3.hours).to_i })[1]['error'] == 'hours')
ok.call('Ramadan has other hours', [[2027, 2, 10, 10, false], [2027, 2, 10, 13, true], [2027, 2, 11, 0, true], [2027, 2, 11, 2, false], [2027, 3, 20, 23, false], [2027, 3, 20, 21, true]].all? { |y, m, dd, h, want| MidyafSms.allowed?(zone.local(y, m, dd, h, 30)) == want })
n = LAST.size
c, d = web.call(boss, a, { do: 'ad', title: 'عرض', text: 'فندق الواحة: خصم على الأجنحة هذا الأسبوع', at: good_time })
ad = d['list'].first
ok.call('a campaign counts people and cost', ad['people'] == 2 && ad['cost'] == (2 * 0.106).round(2), ad.to_s)
ok.call('no result before the list', web.call(boss, a, { do: 'ad_result', id: ad['id'], sent: 2, delivered: 2, cost: 1 })[1]['error'] == 'list')
c, d = web.call(boss, a, { do: 'ad_list', id: ad['id'] })
ok.call('the list has only those who agreed', d['csv'].lines.size == 3 && !d['csv'].include?('966520001111'), d['csv'])
ok.call('the download is in the record', MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? ORDER BY id DESC LIMIT 5", a.id).any? { |y| y['data']['what'] == 'SmsList' })
ok.call('more delivered than sent is refused', web.call(boss, a, { do: 'ad_result', id: ad['id'], sent: 2, delivered: 3, cost: 1 })[1]['error'] == 'result')
ok.call('the result is kept', web.call(boss, a, { do: 'ad_result', id: ad['id'], sent: 2, delivered: 2, cost: 0.2 })[1]['list'].first.dig('result', 'delivered') == 2)
ok.call('nothing of a campaign went to the company', LAST.size == n)
ok.call('the agent makes no campaign', web.call(clerk, a, { do: 'ad', title: 'x', text: 'x' * 20, at: good_time })[0] == 403)
ok.call('the other hotel cannot take the list', web.call(other, b, { do: 'ad_list', id: ad['id'] })[1]['error'] == 'gone')

# ---- the hotel changes to Corbit
c, d = web.call(boss, a, { do: 'connect', provider: 'corbit', key: GOOD })
ok.call('Corbit: balance and names; old names and texts are gone, sending is off', c == 200 && d.dig('live', 'balance') == 900 && d['sender'].nil? && !d['on'] && d['hook'].nil? && d['texts'].none? { |t| t['ref'] }, d.to_s[0, 400])
web.call(boss, a, { do: 'save', sender: 'OASIS' })
web.call(boss, a, { do: 'switch', on: true })
web.call(boss, a, { do: 'send', to: '0520008001', booking: '81', arrival: arrive })
x = sends.call.last
ok.call('Corbit gets the message', x[:port] == 9702 && x[:body].values_at('senderName', 'number') == %w[OASIS 966520008001] && x[:body]['messageBody'].include?('81'), x.to_s)
one = MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND data->>'state' = 'sent' AND data->>'provider' = 'corbit' ORDER BY id DESC LIMIT 1", a.id).first
due = -> { MidyafLog.run('UPDATE midyaf_log SET data = data || ? WHERE id = ? RETURNING id, data', { next: 1 }.to_json, one['id']); MidyafAccount.with(a) { MidyafSms.round(a) }; fresh.call; line.call(one['id'])['data'] }
ok.call('no report yet: asked again later', due.call.values_at('state', 'asked') == ['sent', 1])
ACT[:report] = 'DELIVRD'
ok.call('the report says "delivered"', due.call['state'] == 'delivered')
MidyafAccount.with(a) { MidyafSms.write_text('confirm', 'ar', 'حجزك رقم {booking} مؤكد والوصول {arrival} بإذن الله', '4711') }
web.call(boss, a, { do: 'send', to: '0520008002', booking: '82', arrival: arrive })
x = sends.call.last[:body]
ok.call('Corbit gets its own names for the values', x['templateId'] == '4711' && x['vars']['number'] == '82' && x['vars']['day'].to_s.include?((MidyafSms.today + 10).year.to_s), x.to_s)
{ [402, { code: 'INSUFFICIENT_BALANCE' }] => 'balance', [422, { code: 'C-15006' }] => 'text', [400, { code: 'C-04001' }] => 'sender', [403, { code: 'C-02004' }] => 'rights' }.each_with_index do |(act, word), i|
  ACT[:next] = act
  ok.call("Corbit refuses: #{word}", web.call(boss, a, { do: 'send', what: 'remind', to: "05200099#{10 + i}", booking: '7', arrival: arrive })[1]['error'] == word, newest.call['data'].to_s)
end

# ---- the sign-in code of the staff through the same account
C = MidyafCodes
MidyafAccount.with(a) do
  code = { 'account' => a.id, 'to' => '966520001111', 'lang' => 'ar', 'code' => '123456' }
  C.sms(a.id, { provider: 'corbit', sender: 'OASIS', key: '' })
  sms = C.settings(a.id)['sms'].to_h
  if sms['key']
    ACT[:codes] = true
    C.by_sms(code) rescue puts("     #{$ERROR_INFO.class} #{$ERROR_INFO.message}")
    ok.call('Corbit code service, the text for signing in', sends.call.last.then { |y| y[:path] == '/api/v1/otp/send' && y[:body].values_at('templateId', 'code') == %w[9 123456] }, sends.call.last.to_s)
    ACT.delete(:codes)
    C.by_sms(code) rescue puts("     #{$ERROR_INFO.class} #{$ERROR_INFO.message}")
    ok.call('without that service an ordinary message', sends.call.last.then { |y| y[:path] == '/api/v1/send' && y[:body]['messageBody'].include?('123456') && y[:head]['x-allow-duplicate'] == 'true' }, sends.call.last.to_s)
  else
    ok.call('the code page uses the key of this page', false, sms.keys.to_s)
  end
end
text = C.words({ 'to' => 'x', 'lang' => 'ar', 'code' => '123456' }, registered: true)
ok.call('the code text fits the rule: one message, the code once, not last', MidyafSms.parts(text) == 1 && text.scan('123456').size == 1 && !text.strip.end_with?('123456'), text)

# ---- the hotel changes to 4jawaly: two keys, no reports
ok.call('4jawaly: one key alone is not enough', web.call(boss, a, { do: 'connect', provider: 'jawaly', key: PAIR[0] })[1]['error'] == 'key')
ok.call('4jawaly: a wrong pair is refused', web.call(boss, a, { do: 'connect', provider: 'jawaly', key: PAIR[0], secret: 'not-the-secret' })[1]['error'] == 'key')
ok.call('Corbit is still connected after that', web.call(boss, a, nil, '?view=set')[1]['provider'] == 'corbit')
c, d = web.call(boss, a, { do: 'connect', provider: 'jawaly', key: PAIR[0], secret: PAIR[1] })
ok.call('4jawaly: balance and names; the old names are gone, sending is off', c == 200 && d.dig('live', 'balance') == 640 && d.dig('live', 'senders') == [{ 'name' => 'OASIS', 'ok' => true }] && d['sender'].nil? && !d['on'] && d['hook'].nil? && d['price'] == 0.14, d.to_s[0, 400])
ok.call('neither key is ever shown', PAIR.none? { |k| d.to_s.include?(k) || MidyafAccount.row('MIDYAF_SMS', a).value.to_s.include?(k) })
web.call(boss, a, { do: 'save', sender: 'OASIS' })
web.call(boss, a, { do: 'switch', on: true })
MidyafAccount.with(a) { MidyafSms.write_text('confirm', 'ar', 'حجزك رقم {booking} مؤكد والوصول {arrival} بإذن الله', '55') }
web.call(boss, a, { do: 'send', to: '0520009001', booking: '91', arrival: arrive })
x = sends.call.last
one = newest.call
ok.call('4jawaly gets the whole text', x[:port] == 9703 && x[:body]['messages'][0].then { |m| m['numbers'] == ['966520009001'] && m['sender'] == 'OASIS' && m['text'].start_with?('حجزك رقم 91 مؤكد') }, x.to_s)
one = MidyafLog.run("SELECT * FROM midyaf_log WHERE account_id = ? AND kind = 'sms' AND data->>'to' = '966520009001' AND data->>'what' = 'confirm' ORDER BY id DESC LIMIT 1", a.id).first
ok.call('it shows as sent, and nobody is asked for a report', one['data']['state'] == 'sent' && one['ref'].to_s.length > 5 && !one['data'].key?('next'), one.to_s)
n = LAST.size
MidyafAccount.with(a) { MidyafSms.round(a) }
ok.call('the minute round asks 4jawaly nothing', LAST[n..].none? { |y| y[:path].include?('report') })
{ { code: 400, message: 'الرصيد غير كافي' } => 'balance', { code: 400, message: 'اسم المرسل غير مفعل' } => 'sender', { code: 200, job_id: 'x', messages: [{ err_text: 'النص غير مسجل' }] } => 'text',
  { code: 200, job_id: 'x', messages: [{ error_numbers: [{ number: '9665', error: 'x' }] }] } => 'number', { code: 400, message: 'xyz' } => 'refused', { code: 400, message: 'x', is_token_expired: true } => 'key' }.each_with_index do |(said, word), i|
  ACT[:next] = [said[:code], said]
  ok.call("4jawaly refuses: #{word}", web.call(boss, a, { do: 'send', what: 'remind', to: "05200098#{10 + i}", booking: '7', arrival: arrive })[1]['error'] == word, newest.call['data'].to_s)
end
MidyafAccount.with(a) do
  C.sms(a.id, { provider: 'jawaly', sender: 'OASIS', id: '', key: '' })
  C.by_sms({ 'account' => a.id, 'to' => '966520001111', 'lang' => 'ar', 'code' => '654321' })
  ok.call('the sign-in code goes through 4jawaly with the keys of this page', sends.call.last.then { |y| y[:port] == 9703 && y[:body]['messages'][0]['text'].include?('654321') }, sends.call.last.to_s)
  ACT[:next] = [200, { code: 200, messages: [{ err_text: 'x' }] }]
  got = begin; C.by_sms({ 'account' => a.id, 'to' => '966520001111', 'lang' => 'ar', 'code' => '654321' }); 'sent'; rescue C::Failed => e; e.message; end
  ok.call('a refused code is not called sent', got == 'refused', got)
end

ok.call('disconnected', web.call(boss, a, { do: 'forget' })[1]['saved'] == false && !MidyafSms.ready?(MidyafSms.settings(a)))
puts BAD.empty? ? 'ALL GOOD' : "#{BAD.size} WRONG: #{BAD.join('; ')}"
exit!(BAD.empty? ? 0 : 1)
