# Update a single scalar in both files. Never import proxy settings from the HTTP response.
require 'yaml'
def read_config(path)
  YAML.safe_load(File.read(path), aliases: false)
end
def group(d)
  items=d.fetch("proxy-groups").select{|g|g["name"]=="💬 OpenAi"}
  abort "unexpected OpenAi group" unless items.size==1 && items.first["type"]=="smart" && items.first["include-all"]==true
  items.first
end
profile=read_config("incoming")
g=group(profile)
filter=g.fetch("filter")
abort "bad filter format" unless filter.start_with?("^(") && filter.end_with?(")$") && filter.bytesize<50000 && !filter.match?(/[[:cntrl:]]/)
# Parse literal tokens. Reject regex operators or malformed escapes from a remote feed.
names=[""]
escape=false
meta='\\.^$|?*+(){}[]'
filter[2...-2].each_char do |c|
  if escape
    abort "invalid escape" unless meta.include?(c)
    names.last << c
    escape=false
  elsif c=="\\"
    escape=true
  elsif c=="|"
    names << ""
  else
    abort "non-literal pattern" if meta.include?(c)
    names.last << c
  end
end
regions=File.readlines("regions",chomp:true)
abort "not enough independent names" unless !escape && (4..200).include?(names.size) &&
  names.uniq==names && (names-regions).empty? && names.none?{|n|n.empty?||n.include?("备用")}
def endpoints(d,names)
  found={}
  d.fetch("proxies").each do |p|
    n=p["name"]
    next unless names.include?(n)
    abort "duplicate member" if found.key?(n)
    found[n]=%w[type server port].map{|k|p.fetch(k).to_s}
  end
  abort "missing candidate" unless found.size==names.size
  found
end
mapping=endpoints(profile,names)
File.write("expected",names.join("\n")+"\n")
%w[source active].each do |role|
  text=File.read("before-"+role)
  before=read_config("before-"+role)
  old=group(before)
  abort "node no longer matches" unless endpoints(before,names)==mapping
  abort "different OpenAi settings" unless g.all?{|k,v| k=="filter" || old[k]==v}
  if old["filter"]==filter
    File.write("next-"+role,text)
    next
  end
  lines=text.lines
  idx=lines.index{|l|l.match?(/^\s*- name: .*OpenAi"?\s*$/)}
  abort "group absent" unless idx
  i=idx+1
  i+=1 while i<lines.size && !lines[i].match?(/^\s*(filter: |- name: )/)
  abort "filter not found" unless lines[i] && lines[i].match?(/^\s*filter: /)
  indent=lines[i][/^ */]
  j=i+1
  j+=1 while j<lines.size && lines[j].start_with?(indent+" ")
  lines[i...j]=[indent+"filter: '"+filter.gsub("'","''")+"'\n"]
  File.write("next-"+role,lines.join)
  old["filter"]=filter
  abort "unexpected changes" unless before==read_config("next-"+role)
end
puts "selected=#{names.size}, filter-only diff verified"
