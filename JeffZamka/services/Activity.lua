local U=require 'JeffZamka.core.Util'
local Clock=require 'JeffZamka.services.ActivityClock'
local Parser=require 'JeffZamka.services.ActivityParser'
local A={};A.__index=A
local function day(epoch) return os.date('!%Y-%m-%d',epoch+10800) end
local function player()
 if not isSampAvailable() or sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() then return end
 local found,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if found then return sampGetPlayerNickname(id),id end
end
function A.new(app)
 local path=app.storage.root..'activity_v14.json'
 local raw=app.storage:read(path)
 local state=raw and U.decode(raw) or nil
 if raw and (not state or type(state.rows)~='table') then error('activity_v14.json invalid') end
 return setmetatable({app=app,path=path,rows=state and state.rows or {},nextSave=0,nextSend=0,status='Ожидание авторизации'},A)
end
function A:save()
 if not self.dirty then return true end
 if self.app.storage:saveJson(self.path,{rows=self.rows}) then self.dirty=false;return true end
 self.status='Ошибка сохранения activity_v14.json'
 return false
end
function A:row(nick,date)
 local owner=self.app.auth.id
 local ver=(self.app.auth.roles or {}).trackRev or 0
 local key=owner..'/'..date..'/'..nick:lower()..(ver==0 and '' or '/'..ver)
 if not self.rows[key] then
  self.rows[key]={trackRev=ver,owner=owner,day=date,nick=nick,stream=U.uuid(),online=0,afk=0,radio=0,fam=0,vr=0,rev=0,ack=0}
 end
 return self.rows[key]
end
function A:time(now)
 local a=self.app.auth
 if (a.roles and a.roles.tracking==false) or not a.ok or not a.canLog or not a.clockBase then return end
 return a.clockBase+now
end
function A:onMessage(text)
 local epoch=self:time(Clock.now())
 if not epoch or type(text)~='string' then return end
 local prev=self.last
 local nick,id
 if prev and prev.owner==self.app.auth.id then nick,id=prev.nick,prev.id else nick,id=player() end
 if not nick or not text:lower():find(nick:lower(),1,true) then return end
 local kind=Parser.classify(text,nick,id)
 if not kind then return end
 local r=self:row(nick,day(epoch))
 r[kind]=r[kind]+1;r.rev=r.rev+1;self.dirty=true
 self.app.debug:trace('Activity.onMessage',kind,tostring(r[kind]))
end
function A:sample(now,epoch)
 local nick,id=player()
 local prev=self.last
 self.last=nil;self.current=nil
 if not nick then return end
 local r=self:row(nick,day(epoch))
 self.current=r
 local idle=Clock.afk(self.app.window.settings.afkSeconds or 60)
 if idle==nil then self.status='Не удалось определить АФК';return end
 self.last={at=now,nick=nick,id=id,owner=r.owner,afk=idle}
 if not prev or prev.owner~=r.owner or prev.nick~=nick or prev.id~=id or now-prev.at>10 then return end
 -- Charge each completed second to its Moscow date, including 23:59:59.
 for delta=now-prev.at,1,-1 do
  local target=self:row(nick,day(epoch-delta))
  target.online=target.online+1
  if prev.afk then target.afk=target.afk+1 end
  target.rev=target.rev+1;self.dirty=true
 end
end
function A:send(now,date)
 local a=self.app.auth
 if self.busy or now<self.nextSend or not a.connected or not self.app.http:idle() then return end
 local batch,refs={},{}
 for key,r in pairs(self.rows) do
  if r.owner==a.id and (r.trackRev or 0)~= ((a.roles or {}).trackRev or 0) then self.rows[key]=nil;self.dirty=true
  elseif r.owner==a.id and r.day<date and r.ack==r.rev then self.rows[key]=nil;self.dirty=true
  elseif r.owner==a.id and r.rev>r.ack and #batch<20 then
   batch[#batch+1]={day=r.day,stream=r.stream,nick=r.nick,online=r.online,afk=r.afk,fam=r.fam,radio=r.radio,vr=r.vr}
   refs[#refs+1]={row=r,rev=r.rev}
  end
 end
 if #batch==0 or not self:save() then self.nextSend=now+5;return end
 self.nextSend=now+(self.app.window.settings.syncSeconds or 60)
 self.busy=true
 self.app.http:request(a.token,{action='activity',track_rev=(a.roles or {}).trackRev or 0,rows=batch},function(code,data)
  self.busy=false
  if code==409 then a.nextCheck=0;self.last=nil end
  if code==200 and data.success then
   for _,ref in ipairs(refs) do ref.row.ack=ref.rev end
   self.dirty=true
   self.status='Отправлено '..os.date('!%H:%M:%S',(self:time(Clock.now()) or os.time())+10800)..' МСК'
  else
   self.status='HTTP '..code..' '..U.present(data.error)
   if code==401 and self.app.auth.id==refs[1].row.owner then a:observe(code,data) end
  end
 end)
end
function A:update()
 local now=Clock.now()
 if self.tick==now then return end
 self.tick=now
 local epoch=self:time(now)
 if not epoch then
  self.last=nil;self.current=nil
  local a=self.app.auth
  self.started=nil
  if a.roles and a.roles.tracking==false then self.status='Сбор активности отключён';self.goalBar=nil;self.congrats=nil
  elseif a.ok and a.canLog and not a.clockBase then self.status='Нет времени сервера. Обновите fam-events.'
  else self.status='Ожидание права записи' end
  return
 end
 if not self.started then self.started=true;self.status='Сбор активности' end
 self:sample(now,epoch)
 require('JeffZamka.services.DailyGoal').update(self,now)
 if now>=self.nextSave then self.nextSave=now+30;self:save() end
 self:send(now,day(epoch))
end
return A
