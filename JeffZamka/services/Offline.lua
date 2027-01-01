-- The only selections allowed in the offline dismissal table are its explicit navigation rows.
local P=require 'JeffZamka.services.OrgParser'
local O={};O.__index=O
local function lines(s)
 local v={}
 for l in (s:gsub('\r','')..'\n'):gmatch('([^\n]*)\n') do local z=P.clean(l);if z~='' then v[#v+1]=z end end
 return v
end
-- This submenu has two complete labels. Its caption is cosmetic and may
-- contain invisible formatting. A number or tab is not a row identifier.
local function modeLabel(raw)
 local s=P.lower(raw):gsub(':u%x+:',''):gsub('%s+','')
 s=s:gsub('^%[%d+%][%.:%)]?',''):gsub('^%d+[%.:%)]?','')
 s=s:gsub('%[%d+%]$',''):gsub('%(%d+%)$',''):gsub('[:%.]+$','')
 if s=='игрокионлайн' then return 'online' end
 if s=='игрокиофлайн' or s=='игрокиоффлайн' then return 'offline' end
end
local function modeIndex(style,body)
 if (style~=2 and style~=4 and style~=5) or type(body)~='string' then return end
 local v=lines(body:gsub('\r\n','\n'):gsub('\r','\n'))
 local first=style==5 and 2 or 1
 if #v~=first+1 then return end
 local a,b=modeLabel(v[first]),modeLabel(v[first+1])
 if a=='online' and b=='offline' then return 1 end
 if a=='offline' and b=='online' then return 0 end
end
function O.now()
 if type(getGameTimer)=='function' then return getGameTimer()/1000 end
 return os.time()
end
local function lastDays(value)
 local n,unit=P.lower(P.clean(value)):match('^(%d+)%s*([^%s]+)')
 if not n then return end
 if unit:match('^дн') or unit:match('^ден') or unit=='д' or unit=='д.' then return tonumber(n) end
 if unit:match('^час') or unit=='ч' or unit=='ч.' then return math.floor(tonumber(n)/24) end
 if unit:match('^мин') then return math.floor(tonumber(n)/1440) end
end
function O:filtered(filter,threshold)
 local rows={}
 for _,r in ipairs(self.all or {}) do
  if (not self.inactive or (r.absent and r.absent>=threshold))
   and (not self.noRent or (r.days==nil and r.hours==nil)) and r.nick:lower():find(filter,1,true) then rows[#rows+1]=r end
 end
 return rows
end
function O.read(style,title,body,id)
 if style~=5 then return end
 local v=lines(body)
 local h=P.lower(v[1] or ''):gsub('%s+',' ')
 local t=P.lower(P.clean(title))
 if not (t:find('увольнен',1,true) and (t:match('офф?лайн') or t:find('offline',1,true))) then return end
 if not (h:find('ник',1,true) and h:find('ранг',1,true) and (h:find('вход',1,true) or h:find('онлайн',1,true))) then return end
 local page={rows={}}
 for i=2,#v do
  local l=v[i]:gsub(':[uU]%x+:','')
  local s=P.lower(l):gsub('[%s%[%]«»<>%-]+','')
  if s:match('^впер[её]д$') or s=='следующаястраница' then
   if i~=#v or page.next then return end
   page.next=i-2
  elseif s=='назад' or s=='предыдущаястраница' then
   if i<#v-1 or page.back then return end
   page.back=i-2
  elseif l~='' and not page.back then
   local line=P.clean(l):gsub('^%[[^%]]+%]%s*','')
   local who,last,rank,avg=line:match('^([%w_]+)%s*\t+%s*([^\t]+)\t+%s*([^\t]+)\t+%s*(.+)$')
   if not who then who,last,rank,avg=line:match('^([%w_]+)%s+(.+)%s+(%[%d+%].-)%s+(%[.+%])$') end
   if not who or #who>24 or not avg:find('%d') or not rank:find('%[%d+%]') then return end
   local n,rest=rank:match('^%[(%d+)%]%s*(.+)')
   local days,hours=P.duration(rest or '')
   page.rows[#page.rows+1]={nick=who,last=P.clean(last),rank=P.clean(rank),no=tonumber(n),days=days,hours=hours,absent=lastDays(last),avg=P.clean(avg)}
  else return end
 end
 if page.next and page.next~=#page.rows+(page.back and 1 or 0) then return end
 if page.rows[1] then return page end
end
function O.new(app) return setmetatable({app=app,pages={},index=1},O) end
function O:start()
 local a=self.app
 if self.batch then self.note='Завершите список или нажмите F12.';return end
 if a.sales.job or a.sales.after or a.dialogs.job or a.family.task or (a.piar and a.piar.vr)
  or not a.auth.ok or not a.auth.connected or not a.auth.roles.org or sampIsDialogActive() or sampIsChatInputActive()
  or not sampIsLocalPlayerSpawned() then self.note='Закройте диалог или дождитесь завершения команды.';return end
 self.pages={};self.index=1;self.all={};self.completed=nil;self.note='Читаю /lmenu...'
 a.dialogs.job={kind='offline',probe=self,phase='launch',deadline=os.time()+10,gen=a.auth.generation,seen={}}
end
function O:stopScan(j,reason)
 if self.app.dialogs.job==j then self.app.dialogs.job=nil end
 if not reason then self.completed=os.time() end
 self.note=reason or ('Прочитано '..#self.all..' человек. Страниц '..#self.pages)
end
function O:active(j)
 local a=self.app.auth
 return a.ok and a.connected and a.roles.org and a.generation==j.gen and os.time()<j.deadline and sampIsLocalPlayerSpawned()
end
function O:dialog(j,id,style,title,body)
 if not self:active(j) then return self:stopScan(j,'Чтение прервано') end
 local choice,nextPhase
 if j.phase=='root' then choice=P.menuIndex(style,title,body,'members');nextPhase='mode'
 elseif j.phase=='mode' then
  choice,nextPhase=modeIndex(style,body),'page'
  P.trace('offline','mode id=%s стиль=%s байт=%d индекс=%s',tostring(id),tostring(style),#(body or ''),tostring(choice))
  if choice==nil and id==1009 and style==2 then
   -- Leave the dialog to the user. The ID alone never authorizes a click.
   j.phase='manual';j.deadline=os.time()+15
   self.note='Выберите «Игроки оффлайн» вручную. Жду список 15 сек.'
   return
  end
 elseif j.phase=='page' or (j.phase=='manual' and id==567 and style==5) then
  local p=O.read(style,title,body,id)
  if not p and id==567 and style==5 then
   local s=self.app.storage
   if s and s.write then pcall(function()s:write(s.root..'offline_debug.txt',require('JeffZamka.core.Util').utf(title..'\n'..body))end) end
  end
  if p then
   if j.seen[p.rows[1].nick] or #self.pages>=50 then return self:stopScan(j,'Повтор страницы. Проверьте список.') end
   j.seen[p.rows[1].nick]=true;self.pages[#self.pages+1]=p
   for _,r in ipairs(p.rows) do self.all[#self.all+1]=r end
   self.note='Загружено страниц '..#self.pages
   choice,nextPhase=p.next,'page'
   if not choice then
    -- No response with button 1 on the last page. The game dialog remains hidden.
    self:stopScan(j);return false
   end
  end
 end
 if not choice then return self:stopScan(j,'Незнакомое окно '..id..' / '..style..'. Ничего не нажато.') end
 j.reply={id=id,row=choice,phase=nextPhase}
 j.phase='reply';j.dueAt=O.now()+0.23
 return false
end
function O:step(j)
 if not self:active(j) then return self:stopScan(j,'Нет ответа или сессия изменилась.') end
 if not self.app.window.open[0] or self.app.window.page~='offline' then return self:stopScan(j,'Остановлено') end
 if j.phase=='manual' then return end
 if sampIsChatInputActive() or sampIsDialogActive() then return self:stopScan(j,'Появился диалог. Чтение остановлено.') end
 if j.phase=='launch' then j.phase='root';sampSendChat('/lmenu')
 elseif j.phase=='reply' and O.now()>=j.dueAt then
  local r=j.reply;j.reply=nil;j.phase=r.phase;j.deadline=os.time()+10
  P.trace('offline','dialog=%d индекс=%d ожидание=%s',r.id,r.row,r.phase)
  if sampSendDialogResponse(r.id,1,r.row,'')==false then self:stopScan(j,'Не удалось отправить ответ.') end
 end
end
local function leader(app)
 local a=app.auth
 return a.ok and a.connected and a.roles.org and a.roles.leader and a.gameNick and a.gameNick~=''
end
function O:thresholdDays()
 return tonumber(self.app.terms and self.app.terms.policy and self.app.terms.policy.inactive_days) or 60
end
local function policyOK(self)
 local t=self.app.terms
 local n=tonumber(t and t.policy and t.policy.inactive_days)
 return n and n>=1 and n<=3650 and n%1==0 and t:fresh()
end
function O:preview(filter)
 filter=(filter or ''):lower()
 if not policyOK(self) then self.note='Дождитесь загрузки порога неактивности с сервера.';return end
 local a=self.app.auth
 if self.batch or not leader(self.app) or not self.inactive or not self.completed or os.time()-self.completed>300 then
  self.note='Нужен свежий полный список и фильтр неактивных.';return
 end
 local days=self:thresholdDays()
 if days<1 then self.note='Проверьте порог неактивности.';return end
 local targets,seen={},{}
 for _,r in ipairs(self:filtered(filter,days)) do
  local nick=r.nick:lower()
  if not seen[nick] and nick~=a.gameNick:lower() and nick:match('^[a-z0-9_]+$') and #nick<=24 and (r.no or 0)<10 then
   seen[nick]=true;targets[#targets+1]={nick=r.nick,last=r.last,rank=r.no,absent=r.absent}
  end
 end
 if #targets==0 then self.note='Нет подходящих игроков.';return end
 self.note=nil
 self.batch={items=targets,gen=a.generation,owner=a.gameNick,days=days,sent=0,skipped=0,filter=filter,noRent=self.noRent}
end
function O:cancel(reason)
 local q=self.batch
 if not q then return end
 self.batch=nil
 if q.running then self.completed=nil end
 self.note=(reason or 'Отменено')..'. Причин отправлено '..q.sent..', пропущено '..q.skipped
end
function O.reason(prefix,r,limit)
 return ('%s (%d/%d дн. не в сети)'):format(prefix,r.absent,limit)
end
function O:begin(reason)
 local q=self.batch
 if not q or q.running or #q.items==0 or not leader(self.app) then return end
 if not policyOK(self) or not self.completed or os.time()-self.completed>300 then return self:cancel('Обновите состав и настройки') end
 if not reason or #reason<2 or reason:find('[%c{}]') or reason:match('^%s*/') or not reason:find('%S') then
  self.note='Укажите причину увольнения.';return
 end
 for _,r in ipairs(q.items) do
  if not r.absent or r.absent<q.days then return self:cancel('Проверьте срок отсутствия') end
  if #O.reason(reason,r,q.days)>70 then self.note='Сократите причину до 70 символов вместе со сроком.';return end
 end
 for _,r in ipairs(q.items) do r.reason=O.reason(reason,r,q.days) end
 q.reason=reason;q.running=true;q.index=1;q.phase='next';q.next=O.now()+3
 self.note='Старт через 3 секунды. F12 — отмена.'
end
local function online(nick)
 for id=0,1003 do
  if sampIsPlayerConnected(id) then
   local name=sampGetPlayerNickname(id)
   if name and name:lower()==nick:lower() then return true end
  end
 end
end
local function batchValid(self,q)
 local app=self.app;local a=app.auth;local w=app.window
 if not leader(app) or not policyOK(self) or q.gen~=a.generation or q.owner~=a.gameNick or not self.inactive or q.days~=self:thresholdDays()
  or q.noRent~=self.noRent
  or not w.open[0] or w.page~='offline' or not sampIsLocalPlayerSpawned() or sampGetGamestate()~=3
  or not self.completed or os.time()-self.completed>300+(q.running and #q.items*7 or 0) then return false end
 local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 return ok and (sampGetPlayerNickname(id) or ''):lower()==q.owner:lower()
end
local function targetValid(q,r)
 return r and r.absent and r.absent>=q.days and (r.rank or 0)<10 and #r.nick<=24 and r.nick:match('^[%w_]+$')
  and r.nick:lower()~=q.owner:lower() and r.reason==O.reason(q.reason,r,q.days)
end
local function label(s)
 return P.lower(P.clean(s)):gsub('%s+',' '):gsub('[!%.:]+$','')
end
-- /uninviteoff takes only the exact nickname. The server asks for the reason
-- in a separate INPUT dialog. A numeric dialog ID alone is not evidence.
function O:dismissDialog(id,style,title,b1,b2,body)
 local q=self.batch
 if not q or not q.running then return end
 local r=q.items[q.index]
 if q.phase~='prompt' or O.now()>=q.deadline or not batchValid(self,q) or not targetValid(q,r)
    or q.target~=r.nick or style~=1 or type(id)~='number' or id<0
    or P.clean(title):lower()~=r.nick:lower() or label(b1)~='изгнать' or label(b2)~='назад'
    or label(body)~='укажите причину увольнения игрока из фракции' then
  self:cancel('Другое окно. Проверьте вручную');return
 end
 q.phase='answer';q.dialogId=id;q.due=O.now()+0.3
 self.note='Проверен ник '..r.nick..'   /   '..r.reason
 return false
end
function O:tickBatch()
 local q=self.batch;if not q then return end
 if not batchValid(self,q) then return self:cancel('Условия изменились') end
 local now=O.now()
 if not q.running or (q.phase=='next' and now<q.next) then return end
 local app=self.app
 local r=q.items[q.index]
 if not r then return self:cancel('Список обработан') end
 if not targetValid(q,r) then return self:cancel('Строка изменилась') end
 if q.phase~='next' and now>=q.deadline then return self:cancel('Нет ответа для '..r.nick) end
 if app.sales.job or app.sales.after or app.dialogs.job or app.desk.binder.job or app.desk.binder.pending or app.desk.call
  or (app.piar and (app.piar.vr or app.piar.number)) or (app.family and app.family.task)
  or sampIsDialogActive() or sampIsChatInputActive() or (isPauseMenuActive and isPauseMenuActive()) then
  if q.phase~='next' then self:cancel('Увольнение прервано') end
  return
 end
 if q.phase=='prompt' or (q.phase=='answer' and now<q.due) then return end
 if online(r.nick) then
  if q.phase=='answer' then return self:cancel(r.nick..' уже в сети') end
  q.skipped=q.skipped+1;q.index=q.index+1;q.next=now+4
  self.note='В сети, пропущен '..r.nick;return
 end
 if q.phase=='next' then
  q.target=r.nick;q.phase='prompt';q.deadline=now+9
  self.note='Жду окно для '..r.nick
  if sampSendChat('/uninviteoff '..r.nick)==false then self:cancel('Ошибка отправки') end
 elseif q.phase=='answer' then
  if r.nick~=q.target or not q.dialogId then return self:cancel('Игрок изменился') end
  local id=q.dialogId
  q.phase='next';q.next=now+4;q.index=q.index+1;q.dialogId=nil
  if sampSendDialogResponse(id,1,-1,r.reason)==false then return self:cancel('Не удалось отправить причину') end
  q.sent=q.sent+1;self.note=r.nick..'   /   причина отправлена'
 end
end
return O
