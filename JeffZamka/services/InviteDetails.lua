local U=require 'JeffZamka.core.Util'
local Details={};Details.__index=Details
-- One optional /id per own invite. Set false for passive mode.
local ENABLE_ID_LOOKUP=true
local TIMEOUT=12
local COOLDOWN=5
function Details.new(queue,debug)
 local self=setmetatable({queue=queue,debug=debug,lastSend=0,waiting={},notices={}},Details)
 queue.levelCallback=function(item,code,data)
  if tostring(item._owner)~=tostring(queue.auth.id) then return end
  local n=self.notices[item.event_id]
  if not n then return end
  if code==200 and data.success then if n.level then n.state='Сохранено' end
  elseif code==400 or code==403 or code==422 then n.state='Не сохранено: '..U.present(data.error)
  else n.state='В очереди, HTTP '..tostring(code) end
 end
 return self
end
function Details:notify(id,nick,level,state)
 local now=os.time()
 for key,n in pairs(self.notices) do if n.expires<=now then self.notices[key]=nil end end
 local n={nick=nick,level=level,state=state,expires=now+(level and 6 or 8),owner=self.queue.auth.id}
 if self.notices[id] then n.picture=self.notices[id].picture end
 self.notices[id]=n;self.notice=n
end
local function ownId()
 local ok,found,id=pcall(sampGetPlayerIdByCharHandle,PLAYER_PED)
 if ok and found then return id end
end
local function nickMatches(id,nick)
 if not id or id<0 or id>1003 or (ownId()~=id and not sampIsPlayerConnected(id)) then return false end
 local ok,name=pcall(sampGetPlayerNickname,id)
 return ok and type(name)=='string' and name:lower()==nick:lower()
end
function Details.location(id,nick,bound)
 if not nickMatches(id,nick) and not (ownId()==id and bound and bound:lower()==nick:lower()) then return end
 local ped,source
 if ownId()==id then ped=PLAYER_PED;source='inviter_self'
 else
  local ok,found,handle=pcall(sampGetCharHandleBySampPlayerId,id)
  if ok and found then ped=handle;source='inviter_streamed' end
 end
 if not ped or not doesCharExist(ped) then return nil end
 local found,x,y,z=pcall(getCharCoordinates,ped)
 if not found then return nil end
 x,y,z=tonumber(x),tonumber(y),tonumber(z)
 if type(x)~='number' or type(y)~='number' or type(z)~='number' or x~=x or y~=y or z~=z then return nil end
 if math.abs(x)>100000 or math.abs(y)>100000 or math.abs(z)>100000 or (x==0 and y==0 and z==0) then return end
 local result={x=x,y=y,z=z,position_source=source}
 if source=='inviter_self' then
  if type(getActiveInterior)=='function' then
   local ok,i=pcall(getActiveInterior)
   if ok and type(i)=='number' then result.interior=i end
  end
  if type(sampGetPlayerVirtualWorld)=='function' then
   local ok,w=pcall(sampGetPlayerVirtualWorld,id)
   if ok and type(w)=='number' then result.world=w end
  end
 end
 local ok,key=pcall(getNameOfInfoZone,x,y,z)
 if not ok or type(key)~='string' or key=='' then
  ok,key=pcall(getNameOfInfoZone,x,y,0.0)
 end
 if ok and type(key)=='string' and key~='' then
  if key:match('^[%w_%- ]+$') then result.zone_key=key end
  -- Server resolves the area by coordinates. Never transcode GXT glyphs.
  if key:match('^[%w_%- ]+$') then result.zone=key end
 end
 pcall(function()require('JeffZamka.services.Places').apply(result)end)
 return result
end
function Details:prepare(item,s)
 local inviter,inviterId,player,playerId=s:match('^%[Семья %(Новости%)%]%s+([A-Za-z0-9_]+)%[(%d+)%]:%s+пригласил в семью нового члена:%s+([A-Za-z0-9_]+)%[(%d+)%]!$')
 if not inviter then return end
 inviterId,playerId=tonumber(inviterId),tonumber(playerId)
 item.invite_details={level_lookup_status='not_requested'}
 local ok,location=pcall(Details.location,inviterId,inviter,self.queue.auth.gameNick)
 if ok and location then
  for k,v in pairs(location) do item.invite_details[k]=v end
  self.debug:trace('InviteDetails','POSITION',string.format('%s %.2f %.2f %.2f',location.position_source,location.x,location.y,location.z)..' zone='..tostring(location.zone_key))
 else self.debug:trace('InviteDetails','POSITION','Недоступно') end
 local a=self.queue.auth
 if ownId()~=inviterId or not nickMatches(inviterId,inviter) then return end
 if not ENABLE_ID_LOOKUP or not a.ok or not a.canLog or not (a.roles and a.roles.family) then
  self:notify(item.event_id,player,nil,'Нет права семьи');return
 end
 if (a.gameNick or ''):lower()~=inviter:lower() then
  self:notify(item.event_id,player,nil,'Проверьте привязку ника в БД');return
 end
 local now=os.time()
 item.lookup_requested=true
 local follow={_level=true,_waiting=true,event_id=item.event_id,inviter=inviter,
  inviter_id=inviterId,player=player,player_id=playerId}
 item._follow=follow
 local task={item=follow,nick=player,id=playerId,deadline=now+20,
  earliest=now+2,generation=a.generation,sent=false}
 self.waiting[#self.waiting+1]=task
 self.lastLookup='pending'
 self:notify(item.event_id,player,nil,'Проверяю уровень...')
 self.notice.picture=require('JeffZamka.services.Places').picture(item.invite_details)
end
local function say(s) sampAddChatMessage('[Jeff ID] '..s,0x80EFD5) end
function Details:test(arg)
 local id=tonumber((arg or ''):match('^%s*(%d+)%s*$') or '')
 if not id or id>1003 then return say('Пример: /jid 223') end
 if self.pending or #self.waiting>0 or os.time()-self.lastSend<COOLDOWN then return say('Повторите через 5 секунд.') end
 if not sampIsPlayerConnected(id) then return say('Игрок не подключён.') end
 local nick=sampGetPlayerNickname(id)
 if not nick or nick=='' then return say('Не удалось определить ник.') end
 self.pending={manual=true,nick=nick,id=id,deadline=os.time()+TIMEOUT,generation=self.queue.auth.generation,sent=false}
 self.lastLookup='pending'
end
-- Only compare the newest chat lines in memory, never save or transmit them.
local function recent()
 local lines={}
 if type(sampGetChatString)~='function' then return lines end
 for i=99,90,-1 do
  local ok,msg,prefix=pcall(sampGetChatString,i)
  if ok and type(msg)=='string' then
   lines[#lines+1]=U.clean((type(prefix)=='string' and prefix or '')..' '..msg)
  end
 end
 return lines
end
function Details:pollChat(p)
 if p.checked==os.time() then return end
 p.checked=os.time()
 local lines=recent()
 for _,line in ipairs(lines) do
  if not p.old[line] and line:match('^%s*%[%d+%]') then
   p.old[line]=true
   self:onMessage(line)
   if self.pending~=p then return end
  end
 end
end
function Details:finish(status,level)
 local p=self.pending;if not p then return end;self.pending=nil
 self.lastLookup=status..(level and (' LVL '..level) or '')..(status=='timeout' and (p.sawRow and ' (ID/Nick/format)' or ' (no /id row)') or '')
 if p.manual then
  return say(p.nick..' ['..p.id..'] '..(level and 'Уровень: '..level or self.lastLookup))
 end
 p.item.status=status;p.item.player_level=level;p.item._waiting=nil
 if p.item._owner==self.queue.auth.id then
  self:notify(p.item.event_id,p.nick,level,level and 'Отправка в БД' or ('Уровень не получен: '..status))
 end
 self.queue.dirty=true
 self.debug:trace('InviteDetails','RESULT',p.item.event_id..' '..status..' level='..tostring(level))
end
function Details:update()
 if not self.pending and self.waiting[1] then self.pending=table.remove(self.waiting,1) end
 local p=self.pending;if not p then return end
 local a=self.queue.auth
 if not a.ok or not a.canLog or a.generation~=p.generation then self:finish('interrupted');return end
 if os.time()>=p.deadline then self:finish(p.sent and 'timeout' or 'busy');return end
 if p.sent then return self:pollChat(p) end
 if not p.manual then
  if os.time()<p.earliest or os.time()-self.lastSend<COOLDOWN then return end
  if ownId()~=p.item.inviter_id or not nickMatches(p.item.inviter_id,p.item.inviter)
   or (a.gameNick or ''):lower()~=p.item.inviter:lower() then self:finish('interrupted');return end
 end
 if not nickMatches(p.id,p.nick) then self:finish('not_available');return end
 -- Never open/close dialogs or interfere with typing.
 if sampIsChatInputActive() or sampIsDialogActive() then return end
 p.old={}
 for _,line in ipairs(recent()) do p.old[line]=true end
 p.sent=true;self.lastSend=os.time()
 p.deadline=self.lastSend+TIMEOUT

 if p.manual then say('Отправляю /id '..p.id..' для '..p.nick) end
 self.debug:trace('InviteDetails','SEND /id',p.nick..' ['..p.id..'] event='..(p.manual and 'manual' or p.item.event_id))
 local ok,sent=pcall(sampSendChat,'/id '..p.id)
 if not ok or sent==false then self:finish('command_error') end
end
local function hasTarget(s,nick,id)
 local name=nick:lower()
 local prefix,player=s:match('^%s*%[(%d+)%]%s+([A-Za-z0-9_]+)%s*|')
 if prefix then return tonumber(prefix)==id and player:lower()==name end
 local first,who=s:match('%[(%d+)%]%s*([%w_]+)%s*|')
 if first then return tonumber(first)==id and who:lower()==name end
 local t=s:lower()
 local a,b=t:find('%f[%w_]'..name..'%f[^%w_]')
 if not a then return false end
 local suffix=t:sub(b+1)
 local n=suffix:match('^%s*%[(%d+)%]') or suffix:match('^%s*%((%d+)%)') or
  suffix:match('^%s*%(?%s*id%s*[:=]?%s*(%d+)')
 if not n then n=t:match('%f[%a]id%s*[:=]%s*(%d+)') end
 return tonumber(n)==id
end
local function extract(s)
 for _,word in ipairs({'[Уу]ровень','[Уу]р%.','[Лл]вл','[Лл]евел','level','lvl'}) do
  local value=s:lower():match(word..'%s*[:=%-]?%s*%[?(%d+)')
  local n=tonumber(value)
  if n and n>=0 and n<=100000 then return n end
 end
end
function Details.parseLevel(s,nick,id)
 if s:find('[R]',1,true) or s:find('[/fam]',1,true) or s:find('[VR]',1,true) then return end
 if hasTarget(s,nick,id) then return extract(s) end
end
function Details:onMessage(s)
 local p=self.pending;if not p or not p.sent or os.time()>=p.deadline then return end
 if s:match('^%[%d+%]%s+[%w_]+%s*|') then p.sawRow=true end
 if s:find(p.nick,1,true) and s:find('|',1,true) then p.sawRow=true end
 if not p.manual and not s:match('^%s*%[%d+%]%s*[%w_]+%s*|') then return end
 local level=Details.parseLevel(s,p.nick,p.id)
 if level and nickMatches(p.id,p.nick) then self:finish('matched',level) end
end
function Details:onDialog(title,text)
 local p=self.pending;if not p or not p.sent or os.time()>=p.deadline then return end
 if not p.manual then return end
 local head=U.clean(title or '')
 local body=U.clean(text or '')
 local level
 for line in body:gmatch('[^\r\n]+') do
  level=Details.parseLevel(line,p.nick,p.id)
  if level then break end
 end
 -- A personal dialog can put the name and level on separate lines.
 if not level and (hasTarget(head,p.nick,p.id) or hasTarget(head..' '..body,p.nick,p.id)) then
  local count=0
  for _ in body:gmatch('[%w_]+%s*%[%d+%]') do count=count+1 end
  if count<=1 and not body:match('[%w_]+%s*%[%d+%].-[%w_]+%s*%[%d+%]') then
   local other=body:match('([%w_]+)%s*%[%d+%]')
   if not other or other:lower()==p.nick:lower() then level=extract(body) end
  end
 end
 if level and nickMatches(p.id,p.nick) then self:finish('matched',level) end
end
return Details
