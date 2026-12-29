#!/bin/sh
set -eu
umask 077
cd "$(dirname "$0")"
exec 7>monitor.lock
flock -n 7
export OC_GROUP_NAMES='🇺🇲 美国节点;🇸🇬 狮城节点'
export OC_MONITOR_TEST_URLS='https://www.gstatic.com/generate_204 https://chatgpt.com/cdn-cgi/trace https://chatgpt.com/api/auth/session'
exec lua ./monitor.lua sample
