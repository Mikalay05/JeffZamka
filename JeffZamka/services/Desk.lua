local U=require 'JeffZamka.core.Util'
local N=require 'JeffZamka.services.Notices'
local Reports=require 'JeffZamka.services.Reports'
local Binder=require 'JeffZamka.services.Binder'
local Channels=require 'JeffZamka.services.Channels'
local Offline=require 'JeffZamka.services.Offline'
local D={};D.__index=D
function D.new(app)
 local d=setmetatable({app=app},D)
 d:reset();return d
end
function D:reset()
 self.app.timePending=nil
 if self.app.csv then self.app.csv:abort() end
 self.app.terms=require('JeffZamka.services.Terms').new(self.app)
 self.app.csv=require('JeffZamka.services.TableCsv').new(self.app)
 self.addons=require('JeffZamka.services.Addons').open(self.app)
 if self.binder then self.binder:stop();self.reports:cancel() end
 self.reports=Reports.new(self.app);self.profile=Reports.new(self.app)
 self.binder=Binder.new(self.app);self.chat=Channels.new(self.app)
 self.side=require('mimgui').new.bool(false);self.team={days=1};self.receipt={}
 self.layout=nil;self.tabHeld=nil;self.held_keys={};self.capture=nil;self.captureReady=false;self.keyNote=nil
 self.offline=Offline.new(self.app);self.near=nil;self.dossier=nil
 self.app.window.workspace=nil
 self.names={};self.lastFamily=nil;self.app.window.reportOwner=nil;self.app.window.leaderArea=nil;N.reset(self.app)
end
local function selfNick()
 local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if ok then return sampGetPlayerNickname(id) end
end
function D:field(e)
 e.event_id=U.uuid();e._field=true
 e.epoch=math.floor(U.serverTime and U.serverTime() or os.time())
 if e.title then e.title=U.utf(e.title) end
 self.app.queue:append(e)
end
local function sum(s)
 local n=s:gsub(':[uU]%x+:',''):match('(%d[%d%. ]*)%s*%.?$')
 return n and tonumber((n:gsub('[%. ]','')))
end
function D:observe(msg)
 local a=self.app.auth
 if not a.ok or not a.connected or type(msg)~='string' then return end
 if not self.app.window.settings.chatOff then self.chat:add(msg) end
 local line=U.clean(msg)
 if self.offline.batch and self.offline.batch.running and line:match('^%[Ошибка%]') then self.offline:cancel('Ошибка сервера') end
 if self.binder.job then self.binder:observe(line) end
 if a.roles.family then
  local left=line:match('^%[Семья %(Новости%)%]%s+([%w_]+)%[%d+%]:%s*самостоятельно покинул семью!%s*$')
  if left then return self:field({kind='family_exit',player=left}) end
  local name,r,title,old=line:match('^%[Family Rank%]%s+Вы изменили ранг игроку%s+([%w_]+)%s+на%s+%[(%d+)%]%s*(.-)%s*%(был:%s*%[(%d+)%].-%)%.?$')
  if name then
   local t=self.app.family.task
   local me=selfNick()
   if not me or me:lower()~=(a.gameNick or ''):lower() then return end
   local sale=t and t.price and not t.ready and os.time()<t.deadline and t.rank==tonumber(r) and t.nick:lower()==name:lower() and self.app.family:valid(t)
   if self.lastFamily==line and (self.lastFamilyTime or 0)+3>os.time() then return end
   self.lastFamily=line;self.lastFamilyTime=os.time()
   self:field({kind=sale and 'family_sale' or 'family_rank',player=name,deputy=me,
    rank=tonumber(r),old_rank=tonumber(old),title=title,amount=sale and t.price or nil})
   if sale then N.say('Семейный ранг '..r..' выдан. Продажа в очереди.') end
  end
 end
 if a.roles.org or a.roles.leader then
  local n,name,old,new=line:match('^%[Организация%]%s+Лидер фракции изменил зарплату должности%s+%[(%d+)%]%s*(.-)%s+с%s+(.+)%s+на%s+(.+)$')
  if n and sum(old) and sum(new) then
   self:field({kind='salary_change',rank=tonumber(n),old_salary=sum(old),amount=sum(new),title=name})
   N.say('Изменена ЗП ['..n..'] '..name..'. '..(a.roles.salary and 'Обновите Telegram через /jupdate salary' or 'Напомните лидеру обновить справочник.'),true)
  end
 end
end
function D:nearby()
 local x,y,z=getCharCoordinates(PLAYER_PED)
 local r={}
 for _,ped in ipairs(getAllChars()) do
  if ped~=PLAYER_PED and doesCharExist(ped) then
   local ok,id=sampGetPlayerIdByCharHandle(ped)
   if ok and sampIsPlayerConnected(id) then
    local a,b,c=getCharCoordinates(ped)
    local distance=math.sqrt((x-a)^2+(y-b)^2+(z-c)^2)
    if distance<=12 then r[#r+1]={id=id,nick=sampGetPlayerNickname(id),d=distance} end
   end
  end
 end
 table.sort(r,function(a,b)return a.d<b.d end)
 self.near=r
end
function D:target()
 if not isKeyDown(2) or not getCharPlayerIsTargeting then return end
 local ok,ped=getCharPlayerIsTargeting(PLAYER_HANDLE)
 if ok and ped and ped~=PLAYER_PED and doesCharExist(ped) then
  local valid,id=sampGetPlayerIdByCharHandle(ped)
  if valid and sampIsPlayerConnected(id) then return tostring(id) end
 end
end
function D:open(page)
 if not self.app.auth.ok then return end
 if page=='report' and self.app.window.workspace and not self.reports.export then self.app.window.workspace.auto=false end
 local w=self.app.window;w.panel.open[0]=false;w.open[0]=true;w.page=page
end
function D:lookup(nick,page,lo,hi)
 local a=self.app.auth
 if not a.ok or not a.connected or not nick:match('^[%w_]+$') or #nick>24 then return N.say('Введите точный ник.') end
 if not page then
  if lo and (not lo:match('^%d%d%d%d%-%d%d%-%d%d$') or not hi or not hi:match('^%d%d%d%d%-%d%d%-%d%d$') or lo>hi) then
   if self.dossier then self.dossier.status='Проверьте период ГГГГ-ММ-ДД.' end
   return
  end
  self:open('profile')
  self.profile=Reports.new(self.app)
  local f,t=Reports.range(365)
  if lo and hi then f,t=lo,hi end
  self.dossier={nick=nick,from=f,to=t,mode='history'}
  if self.app.window.workspace then self.app.window.workspace.nick=nil end
 end
 local v=self.dossier
 if not v or v.nick~=nick or v.busy then return end
 v.busy=true;v.status='Загрузка...';v.rows={};v.offset=page or 0
 local body={action='journal',journal='dossier',nick_query=nick,limit=30,offset=v.offset,date_from=v.from,date_to=v.to}
 self.app.http:request(a.token,body,function(status,d)
  if self.dossier~=v then return end
  v.busy=false
  if status~=200 or type(d.items)~='table' then
   v.status=status==400 and 'Проверьте дату. Период до 366 дней включительно.' or 'HTTP '..status..' '..U.present(d.error);return
  end
  v.rows=d.items;v.count=d.count;v.status=nil
 end)
 if not page then self.profile:request({scope='player',player=nick,from=v.from,to=v.to}) end
end
local function link(s)
 if type(s)~='string' or #s>512 or not ((s:match('^https://www%.youtube%.com/watch%?v=[%w_%-]+$') and #s==#'https://www.youtube.com/watch?v='+11) or s:match('^https://i%.ibb%.co/[%w_./%-]+$') or s:match('^https://ibb%.co/[%w_./%-]+$') or s:match('^tg://user%?id=%d+$')) then return end
 local ffi=require 'ffi'
 pcall(ffi.cdef,'void* __stdcall ShellExecuteA(void*,const char*,const char*,const char*,const char*,int);')
 local r=ffi.load('shell32').ShellExecuteA(nil,'open',s,nil,nil,1)
 if tonumber(ffi.cast('intptr_t',r))<=32 then
  if setClipboardText then setClipboardText(s) end
  sampAddChatMessage('[Jeff] Не удалось открыть. Ссылка скопирована.',0xFFAA22)
 end
end
function D:dispatch(i)
 local app=self.app;local a=app.auth
 if not a.ok or not a.connected or i.gen~=a.generation then return end
 local op,x=i.op,i.value
 if op=='terms' then app.terms.queued=nil;app.terms:send(x)
 elseif op=='review' then app.sales.payments:resolve(x)
 elseif op=='place' then require('JeffZamka.services.Places').mark(app,x)
 elseif op=='preview' then app.csv:preview(x)
 elseif op=='commit' then app.csv:commit(x)
 elseif op=='csv' then app.csv:start(x)
 elseif op=='pickPNG' then require('JeffZamka.services.ProofPicker').pick(app,x)
 elseif op=='pastePNG' then require('JeffZamka.services.ProofPicker').paste(app,x)
 elseif op=='uploadPNG' then require('JeffZamka.services.ProofPicker').send(app,x)
 elseif op=='work' then require('JeffZamka.services.Work').request(self,x)
 elseif op=='side' then self:sideChat()
 elseif op=='prefs' then
  local cfg=app.window.settings
  if x.key=='off' then
   cfg.chatOff=not cfg.chatOff;self.side[0]=false;self.chat=Channels.new(app)
  elseif x.key=='mute' then
   cfg.chatMute=cfg.chatMute or {}
   local level=self.chat:level(x.tab)
   cfg.chatMute[x.tab]=(not level and 'half') or (level=='half' and 'smart') or (level=='smart' and 'full') or false
   self.chat.unread[x.tab]=nil;self.chat.popups[x.tab]=nil
  elseif x.key=='personColor' then
   cfg.chatPeople=cfg.chatPeople or {};cfg.chatPeople[x.nick:lower()]=x.value
  elseif x.key=='popup' then cfg.chatPopup=x.value
  elseif x.key=='keys' then cfg.keyActive=nil;cfg.keyHide=nil;cfg.keyPrev=nil;cfg.keyNext=nil
  elseif x.key=='popupHalf' then cfg.popupHalf=x.value
  elseif x.key=='auto' then
   cfg.chatAuto=cfg.chatAuto or {};cfg.chatAuto[x.tab]=not self.chat:autoOn(x.tab);self.chat.auto=nil
  elseif x.key=='colorsReset' then cfg.chatColor=nil
  elseif x.key=='pin' then
   local c=self.chat
   cfg.chatUnpinned=cfg.chatUnpinned or {}
   if c:pinned(x.tab) then
    if #c:pins()>1 then cfg.chatUnpinned[x.tab]=true;c.unread[x.tab]=nil;c.popups[x.tab]=nil end
    if not c:pinned(c.tab) then c:select(c:pins()[1]) end
   else cfg.chatUnpinned[x.tab]=false end
  elseif x.key=='goal' then cfg.goalX=x.x;cfg.goalY=x.y end
  -- x.key=='layout': размеры уже изменены ползунками, здесь только сохранение
  if not app.storage:saveJson(app.storage.settings,cfg) then N.say('Настройки не сохранены.',true) end
 elseif op=='layout' then self:startLayout()
 elseif op=='post' then
  local c=self.chat
  if c:post(x) then
   if c.drafts[x.key] then c.drafts[x.key][0]=0 end
   c.offset=0;c.focus=true
  end
 elseif op=='near' then self:nearby()
 elseif op=='choose' then
  self.near=nil
  if sampIsPlayerConnected(x.id) and sampGetPlayerNickname(x.id)==x.nick then app.window.panel:show(tostring(x.id)) end
 elseif op=='lookup' then self:lookup(x.nick,x.offset,x.from,x.to)
 elseif op=='report' then self.reports:request(x)
 elseif op=='profile' then self.profile:request(x)
 elseif op=='cancel' then self.reports:cancel('Экспорт остановлен.')
 elseif op=='target' then self.chat:target(x)
 elseif op=='send' then
  if x.id~=self.chat.id or x.nick~=self.chat.nick then self.chat.note='Собеседник сменился. Проверьте ID.';return end
  local s=app.window.workspace
  if self.chat:send(x.line) and s and s.drafts then
   local b=s.drafts[x.nick..'_'..x.id]
   if b then b[0]=0 end
  end
 elseif op=='sync' then self.binder:sync(x)
 elseif op=='zp' then self.binder:start(x.rank,x.target)
 elseif op=='stop' then self.binder:stop('Бинд остановлен.')
 elseif op=='link' then link(x)
 elseif op=='offline' then self.offline:start()
 elseif op=='dismiss' then self.offline:begin(x)
 elseif op=='alerts' then
  local cfg=app.window.settings;cfg.alertStyle=x
  if not app.storage:saveJson(app.storage.settings,cfg) then N.say('Настройка не сохранена.',true) end
 elseif op=='famtip' and a.roles.family and not sampIsChatInputActive() and not sampIsDialogActive() and os.time()>=(self.tipAgain or 0) then
  self.tipAgain=os.time()+6;sampSendChat('/fam /fammenu - Ячейка "Деньги на склад" - Кнопка "Пополнить"')
 end
end
function D:push(key,v)
 self.app:push('desk',{op=key,value=v,gen=self.app.auth.generation})
end
function D:register(e)
 local d=self
 local function open(k) return function() d:open(k) end end
 sampRegisterChatCommand('jchat',function()d:sideChat()end)
 sampRegisterChatCommand('jact',open('team'))
 sampRegisterChatCommand('jsale',function(v)
  if not d.app.auth.ok then return end
  v=U.trim(v or '')
  if v=='' then d:open('receipt') else d:push('work',{action='receipt',id=v}) end
 end)
 sampRegisterChatCommand('joffline',open('offline'))
 sampRegisterChatCommand('jreport',open('report'))
 sampRegisterChatCommand('jwho',function(n)
  n=U.trim(n);if n=='' then d:open('profile') else d:lookup(n) end
 end)
 sampRegisterChatCommand('zp',function()d.binder:start()end)
 for n=1,10 do local v=n;sampRegisterChatCommand('zp'..v,function() d.binder:start(v) end) end
 sampRegisterChatCommand('zpstop',function()d.binder:stop('Бинд остановлен.')end)
 -- свои сообщения из строки чата игры; автоматические отправки скрипта не считаются
 local function typed(text)
  if d.app.botSend or not d.app.auth.ok or d.app.window.settings.chatOff then return end
  pcall(d.chat.typed,d.chat,text)
 end
 e.onSendCommand=function(cmd) typed(cmd) end
 e.onSendChat=function(msg) typed(msg) end
 e.onChat=function(id,line)
  if d.app.auth.ok and d.app.auth.connected and sampIsPlayerConnected(id) and not d.app.window.settings.chatOff then
   pcall(d.chat.add,d.chat,line,id,sampGetPlayerNickname(id))
   if d.chat:level('talk') then return false end
  end
 end
end
local defaults={keyActive={vk=0x43,alt=true},keyHide={vk=0x58,alt=true},keyPrev={vk=0x64,alt=true},keyNext={vk=0x66,alt=true}}
local keyNames={[8]='Backspace',[9]='Tab',[13]='Enter',[32]='Space',[33]='PgUp',[34]='PgDn',[35]='End',[36]='Home',
 [37]='Left',[38]='Up',[39]='Right',[40]='Down',[45]='Insert',[46]='Delete',[186]=';',[187]='=',[188]=',',[189]='-',
 [190]='.',[191]='/',[192]='~',[219]='[',[220]='\\',[221]=']',[222]="'"}
function D:bind(name)
 local k=self.app.window.settings[name]
 if type(k)=='table' and tonumber(k.vk) then return k end
 return defaults[name]
end
function D:keyName(name)
 local k=self:bind(name)
 local vk=k.vk
 local s=keyNames[vk]
 if not s then
  if vk>=48 and vk<=90 then s=string.char(vk)
  elseif vk>=112 and vk<=123 then s='F'..(vk-111)
  elseif vk>=96 and vk<=105 then s='Num'..(vk-96)
  else s='#'..vk end
 end
 return (k.ctrl and 'Ctrl+' or '')..(k.alt and 'Alt+' or '')..(k.shift and 'Shift+' or '')..s
end
-- /jchat: открыть или закрыть окно с мышкой
function D:sideChat()
 local w=self.app.window
 if w.settings.chatOff or not self.app.auth.ok or not self.app.auth.connected then return end
 if not self.side[0] then
  self.layout=nil;w.open[0]=false;w.panel.open[0]=false;self.chat.focus=true;self.chat.jump=true
 end
 self.side[0]=not self.side[0]
end
-- Сообщения <-> значки. Из окна с мышкой сразу сворачивает в значки.
function D:hideChat()
 local cfg=self.app.window.settings
 if cfg.chatOff or not self.app.auth.ok or not self.app.auth.connected then return end
 if not self.side[0] and cfg.chatView~='passive' and self.chat:autoActive() then
  -- чат открылся сам: клавиша скрытия просто закрывает его
  self.chat.auto=nil;self.chat.armed={};return
 end
 self.chat.auto=nil
 if self.side[0] then self.side[0]=false;cfg.chatView='icons'
 else cfg.chatView=cfg.chatView=='passive' and 'icons' or 'passive' end
 self.chat.popups={}
 if not self.app.storage:saveJson(self.app.storage.settings,cfg) then N.say('Настройки не сохранены.',true) end
end
function D:startLayout()
 local w=self.app.window
 if w.settings.chatOff then return end
 self.layout={fresh=true,back=w.open[0]}
 self.side[0]=false;w.open[0]=false;w.panel.open[0]=false
end
function D:endLayout(save)
 local l=self.layout
 if not l then return end
 local w=self.app.window;local cfg=w.settings
 if save and l.w then
  local x,y=getScreenResolution()
  cfg.chatW,cfg.chatH=l.w,l.h
  cfg.chatX=math.max(0,math.min(100,l.x*100/math.max(1,x-l.w)))
  cfg.chatY=math.max(0,math.min(100,l.y*100/math.max(1,y-l.h)))
  if not self.app.storage:saveJson(self.app.storage.settings,cfg) then N.say('Настройки не сохранены.',true) end
 end
 self.layout=nil
 if l.back then w.open[0]=true end
end
local function modifier(vk) return vk>=16 and vk<=18 or vk>=160 and vk<=165 or vk==91 or vk==92 end
function D:captureKey()
 if not self.app.window.open[0] then self.capture=nil;return end
 local found
 for vk=8,222 do
  if not modifier(vk) and isKeyDown(vk) then found=vk;break end
 end
 if not found then self.captureReady=true;return end
 if not self.captureReady then return end
 local name=self.capture
 if found==123 then self.keyNote='F12 останавливает увольнение и биндер.';return end
 if found==27 then self.capture=nil;self.keyNote='Отменено.';return end
 local k={vk=found,alt=isKeyDown(0x12) or nil,ctrl=isKeyDown(0x11) or nil,shift=isKeyDown(0x10) or nil}
 local alone=found>=112 and found<=123 or found==45 or found>=33 and found<=36
 self.captureReady=false
 if not (k.alt or k.ctrl or alone) then self.keyNote='Добавьте Alt или Ctrl (или выберите F1-F11).';return end
 if k.alt and (found==0x4A or found==0x4D or found==0x50 or found==115) then self.keyNote='Это сочетание уже занято.';return end
 for key in pairs(defaults) do
  local o=self:bind(key)
  if key~=name and o.vk==found and not o.alt==not k.alt and not o.ctrl==not k.ctrl and not o.shift==not k.shift then
   self.keyNote='Это сочетание уже назначено в чате.';return
  end
 end
 local cfg=self.app.window.settings
 cfg[name]=k;self.capture=nil;self.held_keys[name]=true
 self.keyNote=self.app.storage:saveJson(self.app.storage.settings,cfg) and 'Сохранено.' or 'Не удалось сохранить.'
end
function D:pressed(name)
 local k=self:bind(name)
 local down=isKeyDown(k.vk) and (not not isKeyDown(0x12))==(not not k.alt) and
  (not not isKeyDown(0x11))==(not not k.ctrl) and (not not isKeyDown(0x10))==(not not k.shift)
 local edge=down and self.held_keys[name]==false
 self.held_keys[name]=not not down
 return edge
end
-- Вызывается каждый кадр из JeffZamka.lua
function D:keys()
 if type(isKeyDown)~='function' then return end
 if isKeyDown(0x7B) then self.cancelF12=true end
 if self.capture then return self:captureKey() end
 local w=self.app.window
 local busy=sampIsDialogActive() or sampIsChatInputActive() or (isPauseMenuActive and isPauseMenuActive())
 local pressed=self:pressed('keyActive')
 local hide=self:pressed('keyHide')
 local prev=self:pressed('keyPrev')
 local nextKey=self:pressed('keyNext')
 local alt=isKeyDown(0x12) and not isKeyDown(0x11) and not isKeyDown(0x10)
 if self.addons and self.addons.chat then self.addons.chat:keys(self,busy or pressed or hide or prev or nextKey,alt) end
 local up=alt and isKeyDown(0x68);local down=alt and isKeyDown(0x62)
 local vertical=(up and not self.upHeld and -1) or (down and not self.downHeld and 1)
 self.upHeld=up;self.downHeld=down
 local tab=isKeyDown(9)
 local tabEdge=tab and self.tabHeld==false
 self.tabHeld=not not tab
 if self.layout then
  if isKeyDown(0x1b) then self:endLayout(false) end
  return
 end
 if self.side[0] and (w.open[0] or w.panel.open[0] or busy or isKeyDown(0x1b)) then self.side[0]=false;return end
 if busy then return end
 local opened=self.side[0] or (w.settings.chatView=='passive' or self.chat:autoActive()) and not w.open[0] and not w.panel.open[0]
 if vertical and opened and not w.settings.chatOff and self.app.auth.ok then
  self.chat.auto=nil;self.chat.armed={};self.chat:vertical(vertical,self.side[0]);self.app.storage:saveJson(self.app.storage.settings,w.settings)
 elseif (prev or nextKey) and opened and not w.settings.chatOff and self.app.auth.ok then
  self.chat.auto=nil;self.chat.armed={}
  if w.settings.chatView~='passive' and not self.side[0] then w.settings.chatView='passive' end
  self.chat:cycle(prev and -1 or 1)
  self.app.storage:saveJson(self.app.storage.settings,w.settings)
 elseif pressed then self:sideChat()
 elseif hide then self:hideChat()
 elseif tabEdge and self.side[0] and not isKeyDown(0x12) then
  self.chat:cycle(isKeyDown(0x10) and -1 or 1)
  self.app.storage:saveJson(self.app.storage.settings,w.settings)
 end
end
function D:tick()
 local w=self.app.window
 local f12=self.cancelF12 or (type(isKeyDown)=='function' and isKeyDown(0x7B))
 self.cancelF12=nil
 if f12 then
  if self.offline.batch then self.offline:cancel('Остановлено по F12') end
  if self.binder.pending or self.binder.job then self.binder:stop('Биндер остановлен по F12.') end
  if self.app.sales then self.app.sales.explain=nil;if self.app.sales.job then self.app.sales.job.explain=nil end end
 end
 if self.offline.batch then self.offline:tickBatch() end
 if type(isKeyDown)=='function' then
  local pressed=isKeyDown(0x12) and isKeyDown(0x4D)
  if pressed and self.held==false and not sampIsDialogActive() and not sampIsChatInputActive() and not (isPauseMenuActive and isPauseMenuActive()) then
   w.panel.open[0]=false;w.open[0]=not w.open[0]
  end
  self.held=not not pressed
 end
 if not self.app.auth.ok then return end
 self.app.terms:tick();self.app.csv:tick()
 if self.app.chooser then require('JeffZamka.services.ProofPicker').poll(self.app) end
 self.binder:tick();self.reports:tick();require('JeffZamka.services.Work').tick(self)
end
return D
