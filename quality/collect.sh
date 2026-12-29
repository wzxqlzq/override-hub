#!/bin/sh
set -eu
umask 077
cd "$(dirname "$0")"
. ./site.env
exec 9>collect.lock
flock -n 9
lua controller.lua members >members.json
ruby -ryaml -rdigest -e '
 h={}
 YAML.load_file(ARGV[0]).fetch("proxies").each{|p|
  n=p.fetch("name")
  abort if h.key?(n)
  h[n]=Digest::SHA256.hexdigest(%w[name type server port].map{|k|p[k].to_s}.join("\0"))[0,32]
 }
 h.each{|k,v|abort if k.match?(/[[:cntrl:]]/);puts v+" "+k}
' "$ACTIVE" >ids.txt
bytes=$(wc -c <"$SAMPLES")
skip=$((bytes/1048576-40))
[ "$skip" -ge 0 ] || skip=0
dd if="$SAMPLES" bs=1048576 skip="$skip" 2>/dev/null | lua measure.lua >stats.new
mv stats.new stats.json
openssl dgst -sha256 -sign signer.pem -out signature stats.json
if [ "${1:-}" = send ]; then
 lua - "$DEST" "$PORT" <<'LUA'
local function bytes(path) local f=assert(io.open(path,"rb"));local d=f:read("*a");f:close();return d end
local s=assert(require("nixio").socket("inet","dgram"))
local sig=bytes("signature")
local packet=string.char(#sig)..sig..bytes("stats.json")
assert(#packet<24576)
for i=1,2 do assert(s:sendto(packet,arg[1],tonumber(arg[2]))==#packet) end
s:close()
LUA
fi
