#!/bin/sh
set -eu
umask 077
cd "$(dirname "$0")"
. ./site.env
exec 8>apply.lock
flock -n 8
[ "$(uci -q get openclash.config.config_path)" = "$SOURCE" ]
[ "$(uci -q get 'openclash.@config_subscribe[0].address')" = "$SUB" ]
[ "$(uci -q get openclash.config.smart_enable)" = 1 ]
test ! -f pending
lua controller.lua snapshot >snapshot.json
lua controller.lua members | lua -e 'for n in pairs(require("luci.jsonc").parse(io.read("*a"))) do print(n) end' >regions
cp "$SOURCE" before-source
cp "$ACTIVE" before-active
curl --noproxy '*' -fsS --max-time 55 --max-filesize 2097152 "$SUB" -o incoming
ruby patch.rb
if cmp -s before-active next-active && cmp -s before-source next-source; then
  lua controller.lua verify
  echo "no change";exit 0
fi
SAFE_PATHS=/usr/share/openclash:/etc/ssl /etc/openclash/clash -d /etc/openclash -t -f "$PWD/next-active" >validation.log 2>&1
cmp before-source "$SOURCE"
cmp before-active "$ACTIVE"
[ "$1" = apply ] || exit 0
swap() { cp "$1" "$2.quality-new"; mv "$2.quality-new" "$2"; }
rollback(){
  trap - EXIT HUP INT TERM
  echo "restoring previous filter after failed activation"
  if cmp -s next-source "$SOURCE";then swap before-source "$SOURCE";fi
  if cmp -s next-active "$ACTIVE";then swap before-active "$ACTIVE";lua controller.lua reload "$ACTIVE";fi
  mv pending failed
  exit 1
}
date >pending
trap rollback EXIT HUP INT TERM
swap next-source "$SOURCE"
swap next-active "$ACTIVE"
lua controller.lua reload "$ACTIVE"
sleep 3
lua controller.lua verify
for i in 1 2 3; do
  status=$(curl --connect-timeout 6 --max-time 15 -sS --proxy "$PROXY" --noproxy '' -o /dev/null -w '%{http_code}' https://chatgpt.com/api/auth/session || :)
  echo "session HTTP $status"
  [ "$status" = 200 ] && break
  sleep 3
done
[ "$status" = 200 ]
cp before-source previous-source
cp before-active previous-active
mv pending success
trap - EXIT HUP INT TERM
echo "OpenAi quality list active"
