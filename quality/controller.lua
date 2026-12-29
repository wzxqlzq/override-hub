-- Only endpoints on the local OpenClash controller are used.
local json=require("luci.jsonc")
local function read(cmd)
  local p=assert(io.popen(cmd))
  local r=p:read("*a");p:close()
  return r
end
local secret=read("uci -q get openclash.config.dashboard_password"):gsub("%s+$","")
assert(#secret>0 and not secret:find('[\r\n"]'))
local function request(path,opts)
  local cmd="curl -fsS --noproxy '*' --connect-timeout 3 --max-time 26 -H 'Authorization: Bearer " ..
    secret:gsub("'","'\\''").."' "..(opts or "").." 'http://127.0.0.1:9090/"..path.."'"
  return read(cmd)
end
if arg[1]=="reload" then
  local f=assert(io.open("payload.json","w"))
  f:write(json.stringify({path=arg[2]}));f:close()
  local status=request("configs?force=true","-o reload.reply -w '%{http_code}' -X PUT -H 'Content-Type: application/json' --data-binary @payload.json")
  assert(status=="204" or status=="200","reload failed")
  return
end
local ps=assert(json.parse(request("proxies"))).proxies
local key="💬 OpenAi"
local g=assert(ps[key])
local sg="🇸🇬 狮城节点"
local us="🇺🇲 美国节点"
local target="https://chatgpt.com/api/auth/session"
assert(g.type=="Smart" and g.testUrl==target and tostring(g.expectedStatus)=="200")
local function fingerprint(list)
  local copy={}
  for _,n in ipairs(list) do table.insert(copy,n) end
  table.sort(copy);return table.concat(copy,"\n")
end
local function snapshot()
  local other={}
  for name,p in pairs(ps) do
    if name~=key and p.all then
      other[name]={kind=p.type,members=fingerprint(p.all),selected=p.type=="Selector" and p.now or ""}
    end
  end
  return other
end
if arg[1]=="snapshot" then
  print(json.stringify({groups=snapshot(),members=fingerprint(g.all)})); return
elseif arg[1]=="verify" then
  local prev=json.parse(read("cat snapshot.json"))
  local seen=snapshot()
  local n=0
  for k,v in pairs(prev.groups) do
    local p=seen[k]
    assert(p and p.kind==v.kind and p.members==v.members and p.selected==v.selected,"other group changed")
    seen[k]=nil;n=n+1
  end
  assert(not next(seen))
  local want={}
  for line in io.lines("expected") do table.insert(want,line) end
  assert(#want>=4 and fingerprint(g.all)==fingerprint(want),"candidate mismatch")
  print("Smart count="..#g.all.." unchanged groups="..n.." expected-status="..g.expectedStatus)
  return
end
assert(arg[1]=="members")
local info={}
for _,region in ipairs({sg,us}) do
  for _,name in ipairs(assert(ps[region]).all) do
    local p=assert(ps[name])
    if not p.all and name~="REJECT" and name~="DIRECT" and not name:find("备用",1,true) then
      local s=(p.extra or {})[target] or {}
      local history=s.history or {}
      local ok=0
      for i=math.max(1,#history-9),#history do
        if (tonumber(history[i].delay) or 0)>0 then ok=ok+1 end
      end
      info[name]={region=region,hits=ok,total=#history,latest=(history[#history] or {}).time or "",first=(history[1] or {}).time or "",alive=s.alive==true}
    end
  end
end
print(json.stringify(info))
