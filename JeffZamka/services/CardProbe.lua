-- One read per stable selection. All sends happen on game ticks, outside render and dialog callbacks.
local P=require 'JeffZamka.services.OrgParser'
local I=require 'JeffZamka.services.InviteDetails'
local H=require 'JeffZamka.services.CardHistory'
local C={};C.__index=C
function C.now()
 if type(getGameTimer)=='function' then return getGameTimer() end
 return os.time()*1000
end
local function valid(app,v)
 local a=app.auth
 return v and a.generation==v.gen and a.ok and a.connected and (a.roles.org or a.roles.family)
  and sampGetGamestate()==3 and sampIsLocalPlayerSpawned() and sampIsPlayerConnected(v.id)
  and sampGetPlayerNickname(v.id)==v.nick
end
function C.new(app)
 return setmetatable({app=app,history=H.new(app),nextScan=0},C)
end
function C:trace(text)
 -- Bounded stage trace. No nicknames, tokens, command arguments or raw server text.
 local root=self.app.storage.root
 if not root or self.traceOff then return end
 local f=io.open(root..'card_stages.log','ab')
 if not f then self.traceOff=true;return end
 local bytes=f:seek('end')
 if bytes and bytes>32768 then f:close();f=io.open(root..'card_stages.log','wb') end
 if f then f:write(os.date('!%Y-%m-%d %H:%M:%S'),' UTC  ',text,'\r\n');f:close() end
end
function C:drop()
 if self.v then
  self.v=nil;self.history:bind(nil)
  self:trace('card.close')
 end
 self.level=nil
 local j=self.app.dialogs and self.app.dialogs.job
 if j and j.probe==self and not j.aborted then
  j.aborted=true;j.deadline=math.min(j.deadline,C.now()+2000)
  if j.phase=='select' then j.phase='dismiss' end
 end
end
function C:bind(id,nick,tab,force)
 if not nick or tab=='pay' then return self:drop() end
 local v=self.v
 local a=self.app.auth
 if v and v.id==id and v.nick==nick and v.gen==a.generation and not force then return end
 self:drop()
 local s=self.app.window.settings
 local now=C.now()
 v={id=id,nick=nick,gen=a.generation,at=now+680,finishBy=now+20000,
  org=a.roles.org and s.cardMembers~=false and 'wait' or 'off',
  lvl=a.canLog and s.cardLevel~=false and 'wait' or 'off'}
 self.v=v
 self.history:bind(v,tab=='family' and 'family_invite' or 'employment_history')
 self:trace('card.bind')
end
function C:stopScan(j,status)
 if self.app.dialogs.job==j then self.app.dialogs.job=nil end
 if j.view==self.v then
  self.v.org=status or 'error';self.v.idAfter=C.now()+700
 end
 self:trace('members.'..(status or 'error'))
end
function C:startScan(v)
 local now=C.now()
 local j={probe=self,view=v,phase='read',page=1,seen={},deadline=now+4000,untilTime=now+14000}
 self.app.dialogs.job=j;v.org='reading';self.nextScan=now+5000
 self:trace('members.start')
 if sampSendChat('/members')==false then self:stopScan(j,'error') end
end
function C:dialog(j,id,style,title,body)
 if j.phase~='read' or C.now()>=j.deadline or not P.online(title)
    or (style~=5 and style~=4 and style~=2) then
  self:stopScan(j,'interrupted');return
 end
 local v=j.view
 local index,why,row,signature=P.member(style,title,body,v.id,v.nick)
 j.dialogId=id;j.phase='dismiss';j.result='error';j.due=C.now()+60
 if j.aborted or v~=self.v or not valid(self.app,v) then j.result='interrupted'
 elseif why=='found' and row then
  row.page=j.page
  v.member=row;j.result='found'
 elseif why=='absent' or why=='empty' then j.result='absent'
 elseif why=='next' and index and signature and not j.seen[signature] and j.page<50 then
  j.seen[signature]=true;j.index=index;j.phase='select';j.due=C.now()+240
 end
 self:trace('members.page '..j.page..' '..why)
 return false
end
function C:step(j)
 local now=C.now()
 local a=self.app.auth
 if j.view.gen~=a.generation or not a.roles.org or not a.connected then return self:stopScan(j,'interrupted') end
 if now>=j.deadline or now>=j.untilTime then return self:stopScan(j,'timeout') end
 if j.phase=='read' or now<j.due then return end
 if sampIsDialogActive() then return self:stopScan(j,'interrupted') end
 if j.phase=='dismiss' or j.aborted or self.v~=j.view or not valid(self.app,j.view) then
  self:stopScan(j,j.result or 'interrupted')
  sampSendDialogResponse(j.dialogId,0,-1,'')
  return
 end
 if sampIsChatInputActive() or (isPauseMenuActive and isPauseMenuActive()) then return end
 j.page=j.page+1;j.phase='read';j.deadline=now+4000
 if sampSendDialogResponse(j.dialogId,1,j.index,'')==false then self:stopScan(j,'error') end
end
function C:message(line)
 local v=self.level
 if not v or v~=self.v or C.now()>=v.levelDeadline or self.app.logger.details.pending then return end
 local s=P.clean(line)
 local id,nick=s:match('^%[(%d+)%]%s+([%w_]+)%s*|')
 if not nick or tonumber(id)~=v.id or nick:lower()~=v.nick:lower() then return end
 local n=I.parseLevel(s,v.nick,v.id)
 if not n or not valid(self.app,v) or not self.app.auth.canLog then return end
 self.level=nil;v.level=n;v.lvl='found'
 self:trace('level.found')
 return true
end
function C:tick()
 local v=self.v
 if not v then return end
 local app=self.app
 local a=app.auth
 local now=C.now()
 if a.generation~=v.gen or not a.ok or not a.connected then return self:drop() end
 if now<v.at then return end
 if app.window.settings.cardLogs~=false or v.manualLogs then self.history:tick(v) end
 if self.level then
  if now>=v.levelDeadline then self.level=nil;v.lvl='timeout';self:trace('level.timeout') end
  return
 end
 if app.desk and app.desk.call then return end
 if v.lvl~='wait' and v.org~='wait' then return end
 if now>=v.finishBy then
  if v.org=='wait' then v.org='busy' end
  if v.lvl=='wait' then v.lvl='busy' end
  return
 end
 local details=app.logger.details
 if app.sales.job or app.sales.after or app.dialogs.job or details.pending or (details.waiting and details.waiting[1])
   or (app.family and app.family.task) or sampIsChatInputActive() or sampIsDialogActive()
   or (isPauseMenuActive and isPauseMenuActive()) then return end
 if v.org=='wait' then
  if now<self.nextScan then return end
  if a.roles.org and valid(app,v) then self:startScan(v) else self:drop() end
  return
 end
 if v.lvl~='wait' or now<(v.idAfter or 0) or os.time()-(details.lastSend or 0)<5 then return end
 if not a.canLog or not valid(app,v) then return self:drop() end
 self.level=v;v.lvl='reading';v.levelDeadline=now+6000;details.lastSend=os.time()
 self:trace('level.start')
 if sampSendChat('/id '..v.id)==false then self.level=nil;v.lvl='error' end
end
return C
