-- Inputs contain only local measurements and hashes. A changed endpoint must build new history.
local json=require("luci.jsonc")
local function load(p)
  local f=io.open(p)
  if not f then return nil end
  local d=json.parse(f:read("*a"));f:close();return d
end
local now=os.time()
local function stamp(s)
  local y,m,d,H,M,S=s:match("^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)")
  if not S then return 0 end
  return os.time{year=y,month=m,day=d,hour=H,min=M,sec=S}
end
local members=assert(load("members.json"))
local ids={}
for line in io.lines("ids.txt") do
  local d,n=line:match("^(%x+) (.*)$");ids[n]=d
end
local old=load("identity.json")
local state={}
local obs={}
local session={}
for n,m in pairs(members) do
  local digest=assert(ids[n],"member missing from active file")
  local prior=old and old[n]
  state[n]={id=digest,since=prior and prior.id==digest and prior.since or (old and now or 0)}
  obs[n]={};session[n]={}
end
local times={}
local target="https://chatgpt.com/cdn-cgi/trace"
local latest=0
for line in io.lines() do
  if line:find("cdn-cgi",1,true) or line:find("session",1,true) then
    local r=json.parse(line)
    local m=r and members[r.node]
    if m and r.group==m.region and r.target=="https://chatgpt.com/api/auth/session" then
      local t=times[r.timestamp] or stamp(r.timestamp)
      if t>=now-3900 and t<=now+15 and t>=state[r.node].since then
        session[r.node][math.floor((t+60)/300)]=r.success==true and 1 or 0
      end
    end
    if m and r.target==target and (r.group==m.region or r.group=="💬 OpenAi") then
      local t=times[r.timestamp] or stamp(r.timestamp)
      times[r.timestamp]=t
      if t>now-74*3600 and t<=now+15 and t>=state[r.node].since then
        local slot=math.floor((t+60)/300)
        local p=obs[r.node][slot]
        if not p or r.group=="💬 OpenAi" then
          obs[r.node][slot]={ok=r.success==true and (tonumber(r.delay_ms) or 0)>0,t=t}
        end
        latest=math.max(latest,slot)
      end
    end
  end
end
assert(latest>0,"missing monitor data")
local data={ts=now,slot=latest*300,rows={}}
local count=0
for name,m in pairs(members) do
  local n,f,n24,f24,streak,maxrun,ts=0,0,0,0,0,0,0
  for i=latest-863,latest do
    local p=obs[name][i]
    if p then
      n=n+1;ts=p.t
      if not p.ok then f=f+1 end
      if i>latest-288 then
        n24=n24+1
        if not p.ok then
          f24=f24+1;streak=streak+1;maxrun=math.max(streak,maxrun)
        else streak=0 end
      end
    else streak=0 end
  end
  local t=stamp(m.latest)
  local fresh=ts>=now-900 and m.total>=10 and m.alive and t>=now-900 and t<=now+15 and stamp(m.first)>=now-4200
  -- Prefer the same rolling ten scheduled probes for both admitted and excluded nodes.
  local total,hits=0,0
  for i=latest,latest-11,-1 do
    local v=session[name][i]
    if v~=nil and total<10 then
      if total==0 then fresh=ts>=now-900 and i*300>=now-900 and v==1 end
      hits=hits+v;total=total+1
    end
  end
  if total==10 then m.hits=hits
  elseif total>0 then fresh=ts>=now-900 and m.total>=10 and m.alive and t>=now-900 and t<=now+15 and stamp(m.first)>=now-4200 end
  data.rows[state[name].id]={n24,f24,maxrun,n,f,fresh and m.hits or -1}
  count=count+1
end
local f=assert(io.open("identity.new","w"));f:write(json.stringify(state));f:close()
assert(os.rename("identity.new","identity.json"))
io.stderr:write("monitored="..count.." latest="..os.date("%Y-%m-%d %H:%M",data.slot).."\n")
print(json.stringify(data))
