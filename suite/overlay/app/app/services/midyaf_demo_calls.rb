# frozen_string_literal: true

# The invented phone calls of a demo hotel, for the call centre page (config/initializers/midyaf_demo.rb). The same day always gives the same calls;
# nothing is stored, and no telephone company is asked. The shape of every row and report is the one config/initializers/midyaf_bevatel.rb passes on.
class MidyafDemoCalls
  QUEUES = { 'nakheel' => '801', 'yasmin' => '802', 'murjan' => '803', 'fayrouz' => '804' }.freeze
  LINES = { '101' => %w[nakheel salma], '102' => %w[nakheel ahmed], '103' => %w[yasmin fahd], '104' => %w[murjan marwan], '105' => %w[fayrouz mohsen], '106' => %w[fayrouz moustafa] }.freeze
  MAIN = '0520009999' # in the range nobody has
  HOURS = [2, 1, 1, 0, 0, 1, 2, 4, 7, 10, 12, 12, 10, 9, 8, 9, 11, 13, 13, 12, 10, 8, 6, 4].each_with_index.flat_map { |n, h| [h] * n }.freeze
  SAID = [['سأل الضيف عن سعر الجناح لليلتين وتم الحجز.', 'positive'], ['طلب تمديد الإقامة ليلة واحدة، وتم التمديد.', 'positive'], ['استفسار عن موعد الدخول ومواقف السيارات.', 'neutral'],
          ['شكوى من ضعف التكييف، وأُرسل الفني إلى الغرفة.', 'negative'], ['سأل عن التوصيل من المطار وحدد موعد الوصول.', 'neutral'], ['طلب فاتورة باسم شركته، وأُرسلت إلى بريده.', 'positive']].freeze

  # what the phone settings page of the demo hotel shows; no line opens anywhere
  def self.phone(now, staff)
    now['provider'].merge!('host' => 'phone.example.com', 'url' => 'wss://phone.example.com:8089/ws', 'main' => MAIN)
    now['queues'] = MidyafDemoHotel::BRANCHES.map { |key, ar, _, _, en, _| { 'id' => QUEUES[key], 'ar' => ar, 'en' => en } }
    now['lines'] = LINES.to_h { |ext, (branch, who)| [ext, { 'queue' => QUEUES[branch], 'user' => staff[who].id, 'mode' => 'web', 'realm' => 'asterisk', 'ha1' => 'demo' }] }
  end

  def initialize(account)
    @account = account
  end

  def calls(from, to)
    now = Time.current.in_time_zone(MidyafDemoHotel::ZONE).strftime('%F %T')
    (from..to).flat_map { |d| day(d) }.select { |c| c[1] <= now }.sort_by { |c| c[1] }.reverse
  end

  def report(name, from, to, queue, page)
    all = calls(from, to)
    all = all.select { |c| (c[2] || LINES[c[3]].then { |b, _| QUEUES[b] }) == queue } if queue
    @in, @out = all.partition { |c| c[2] }
    @got = @in.select { |c| c[5].start_with?('COMPLETE') }
    @lost = @in - @got
    rows = send("see_#{name}")
    return { rows: rows, meta: {} } unless MidyafBevatel::PAGED.include?(name)

    { rows: rows.slice((page - 1) * 25, 25) || [], meta: { 'current_page' => page, 'last_page' => [(rows.size / 25.0).ceil, 1].max, 'total' => rows.size } }
  end

  private

  def day(date)
    rng = Random.new((@account.id * 1_000_000) + date.jd)
    many = 46 + rng.rand(16) + (date.thursday? || date.friday? ? 14 : 0)
    Array.new(many) do |i|
      at = "#{date.iso8601} #{format('%02d:%02d:%02d', HOURS[rng.rand(HOURS.size)], rng.rand(60), rng.rand(60))}"
      ext = LINES.keys[rng.rand(LINES.size)]
      guest = format('96652000%04d', 1 + rng.rand(900))
      id = "demo-#{date.jd}-#{i}"
      talk = 35 + rng.rand(90) + (rng.rand(4).zero? ? rng.rand(260) : 0)
      dice = rng.rand
      next [id, at, nil, ext, guest, dice < 0.74 ? 'COMPLETEAGENT' : %w[NOANSWER NOANSWER BUSY CANCEL][rng.rand(4)], 4 + rng.rand(14), dice < 0.74 ? talk : 0] if rng.rand < 0.2

      line = QUEUES[LINES[ext][0]]
      next [id, at, line, ext, guest, dice < 0.62 ? 'COMPLETECALLER' : 'COMPLETEAGENT', 3 + rng.rand(17) + (rng.rand(6).zero? ? 20 : 0), talk] if dice < 0.91

      [id, at, line, 'NONE', guest, dice < 0.975 ? 'ABANDON' : 'EXITWITHTIMEOUT', 14 + rng.rand(50), 0]
    end
  end

  def sum(list, at)
    list.sum { |c| c[at] }
  end

  def mean(list, at)
    list.empty? ? 0 : (sum(list, at).to_f / list.size).round
  end

  def share(part, all)
    all.zero? ? 0 : (part * 100.0 / all).round(1)
  end

  def by_line(list)
    LINES.keys.filter_map { |ext| list.select { |c| c[3] == ext }.then { |mine| [ext, mine] if mine.any? } }
  end

  def reasons(list, count)
    list.group_by { |c| c[5] }.sort_by { |_, l| -l.size }.map { |why, l| { 'name' => why, count => l.size, 'calls_percentage' => share(l.size, list.size) } }
  end

  def within(list)
    [10, 20, 30, 40, 50, 60].map { |s| list.count { |c| c[6] <= s }.then { |n| { 'threshold' => s, 'counts' => n, 'percentage' => share(n, list.size) } } }
  end

  def see_agents
    by_line(@got).map { |ext, l| { 'agent' => ext, 'answered' => l.size, 'failed' => (l.size * 0.06).round, 'talk_time' => sum(l, 7), 'aht' => mean(l, 7), 'sessions' => 0 } }
  end

  def see_dispositions
    by_line(@got).map { |ext, l| { 'agent' => ext, 'complete_by_caller' => l.count { |c| c[5] == 'COMPLETECALLER' }, 'complete_by_agent' => l.count { |c| c[5] == 'COMPLETEAGENT' }, 'transferred' => 0 } }
  end

  def see_pauses
    []
  end

  def see_answered_agents
    by_line(@got).map { |ext, l| { 'name' => ext, 'received' => l.size, 'calls_percentage' => share(l.size, @got.size), 'avg_talk' => mean(l, 7), 'avg_wait' => mean(l, 6), 'max_wait' => l.map { |c| c[6] }.max } }
  end

  def see_answered_length
    @got.group_by { |c| [(c[7] / 15.0).ceil * 15, 15].max }.sort.map { |top, l| { 'name' => top.to_s, 'received' => l.size, 'calls_percentage' => share(l.size, @got.size), 'talk_time' => sum(l, 7) } }
  end

  def see_answered_causes
    reasons(@got, 'received')
  end

  def see_answered_speed
    within(@got)
  end

  def see_missed_summary
    [{ 'incompleted' => @lost.size, 'abandoned' => @lost.count { |c| c[5] == 'ABANDON' }, 'unanswered' => @lost.count { |c| c[5] != 'ABANDON' }, 'avg_wait_seconds' => mean(@lost, 6) }]
  end

  def see_missed_causes
    reasons(@lost, 'incompleted')
  end

  def see_missed_speed
    within(@lost)
  end

  def see_numbers
    @in.empty? ? [] : [{ 'name' => MAIN, 'received' => @in.size, 'answered' => @got.size, 'answered_percentage' => share(@got.size, @in.size), 'avg_wait' => mean(@in, 6), 'max_callers' => 3 }]
  end

  def see_queues
    @in.group_by { |c| c[2] }.sort.map do |q, l|
      left, none = %w[ABANDON EXITWITHTIMEOUT].map { |why| l.count { |c| c[5] == why } }
      { 'queue_number' => q, 'received' => l.size, 'abandoned' => left, 'unanswered' => none, 'abandoned_percentage' => share(left, l.size), 'unanswered_percentage' => share(none, l.size) }
    end
  end

  def see_outgoing_agents
    by_line(@out).map { |ext, l| { 'name' => ext, 'received' => l.size, 'talk_time' => sum(l, 7), 'avg_talk' => mean(l.select { |c| c[7].positive? }, 7) } }
  end

  def see_outgoing_causes
    reasons(@out.reject { |c| c[5].start_with?('COMPLETE') }, 'total')
  end

  def see_recordings
    @got.map { |c| SAID[c[0].sum % SAID.size].then { |text, mood| { 'date' => c[1], 'number' => c[4], 'queue_number' => c[2], 'talk_time' => c[7], 'summary' => text, 'sentiment' => mood, 'call_recording' => nil } } }
  end

  def see_steps
    @in.map do |c|
      took = c[3] != 'NONE'
      steps = [{ 'event' => 'DID', 'info_1' => MAIN }, { 'event' => 'ENTERQUEUE', 'info_2' => c[4] }, ({ 'event' => 'CONNECT', 'seconds' => c[6] } if took), { 'event' => c[5], 'seconds' => took ? c[7] : c[6] }].compact
      { 'date' => c[1], 'number' => c[4], 'queue_number' => c[2], 'agent' => c[3], 'details' => steps }
    end
  end
end
