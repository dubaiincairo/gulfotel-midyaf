# every method our modules put in front of Chatwoot's: is the original still there, with the same parameters and the same body?
Rails.application.eager_load!
require 'digest'
ours = ->(m) { m.is_a?(Module) && !m.is_a?(Class) && (m.name.to_s =~ /\A(Midyaf|Gulfotel)/ || m.name.nil?) }
ObjectSpace.each_object(Module).select { |k| k.name && k.name !~ /\A(Midyaf|Gulfotel)/ rescue false }.sort_by(&:name).each do |k|
  [[k, k.name], [k.singleton_class, "#{k.name}."]].each do |t, label|
    anc = t.ancestors; i = anc.index(t) or next
    anc[0...i].select(&ours).each do |p|
      (p.instance_methods(false) + p.private_instance_methods(false)).sort.each do |m|
        o = t.instance_method(m) rescue next
        o = o.super_method while o && (ours.(o.owner) || o.owner.name.nil?)
        body = o&.source_location ? (File.readlines(o.source_location[0])[(o.source_location[1] - 1)..].take_while.with_index { |l, n| n.zero? || l !~ /\A\s*end\s*\z/ || l[/\A\s*/].size > File.readlines(o.source_location[0])[o.source_location[1] - 1][/\A\s*/].size }.join) : ''
        puts "HOOK\t#{label}##{m}\t#{p.name}\t#{o ? "#{o.owner}#{o.parameters.inspect}" : 'NO ORIGINAL'}\t#{Digest::MD5.hexdigest(body)[0, 8]}"
      end
    end
  end
end
