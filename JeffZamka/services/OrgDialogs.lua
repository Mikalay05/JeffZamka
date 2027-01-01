local P=require 'JeffZamka.services.OrgParser'
local D={};D.__index=D
local function say(line) sampAddChatMessage('[Jeff] '..line,0x80EFD5) end
local function fmt(n)
 local s=string.format('%.0f',n)
 return (s:reverse():gsub('(%d%d%d)','%1.'):reverse():gsub('^%.',''))
end
function D.new(auth,details)
 return setmetatable({auth=auth,details=details,values={}},D)
end
function D:stop(reason)
 if self.job and self.job.kind=='roster' and self.roster then
  self.roster.pending=false
  if not self.roster.complete then self.roster.note=reason or 'Чтение прервано. Обновите состав.' end
 end
 self.job=nil
 if reason then say(reason) end
end
function D:start(kind,player,nick)
 if self.sales and self.sales.job then return say('Завершите сделку или /jcancel.') end
 if self.job or self.details.pending then return say('Дождитесь завершения запроса.') end
 local roles=self.auth.roles
 local chief=roles.leader or roles.accessAdmin
 if kind=='salary' and not chief then return say('Обновлять зарплаты могут лидер и администратор БД.') end
 if not self.auth.ok or not self.auth.connected or not (roles.org or (chief and (kind=='salary' or kind=='slots'))) then return say('Нужна авторизация зама организации.') end
 if sampIsDialogActive() then return say('Сначала закройте текущий диалог.') end
 if kind=='member' then self.values.member=nil end
 if kind=='roster' then
  self.roster={pending=true,note='Читаю первую страницу...',rows={},seen={},lines={},gen=self.auth.generation}
 end
 self.job={kind=kind,page=1,seen={},player=player,nick=nick,phase='start',deadline=os.time()+10,generation=self.auth.generation}
end
local function nickname(id)
 if not sampIsPlayerConnected(id) then return end
 local ok,name=pcall(sampGetPlayerNickname,id)
 if ok and type(name)=='string' and name~='' then return name end
end
function D:member(arg)
 local id=tonumber((arg or ''):match('^%s*(%d+)%s*$') or '')
 if not id or id>1003 then return say('Пример: /jmember 100') end
 local name=nickname(id)
 if not name then return say('Игрок не в сети или ID недоступен.') end
 self:start('member',id,name)
end
function D:register()
 sampRegisterChatCommand('jmember',function(arg) self:member(arg) end)
 local function bind(command,kind)
  sampRegisterChatCommand(command,function() self:start(kind) end)
 end
 bind('jbank','bank');bind('jonline','online');bind('jslots','slots');bind('jsalary','salary')
 sampRegisterChatCommand('jid',function(arg)
  if self.job or self.sales and self.sales.job then return say('Сначала завершите запрос меню.') end
  if not self.auth.ok or not self.auth.connected or not self.auth.canLog then return say('Нужна авторизация.') end
  self.details:test(arg)
 end)
end
function D:display(kind,value,total)
 self.values[kind]=value
 if kind=='bank' then return say('Казна: $'..fmt(value)) end
 if kind=='online' then return say('В сети: '..value) end
 if kind=='slots' then say('Занято / лимит'..(total and ' | Всего игроков: '..total or '')) end
 for _,r in ipairs(value) do
  local prefix='['..r.rank..'] '..r.name..': '
  if kind=='salary' then say(prefix..'$'..fmt(r.amount))
  else say(prefix..r.used..' / '..(r.limit or r.limitText or '-')..(r.free and ' | Свободно: '..r.free or '')..(r.over and r.over>0 and ' | Сверх лимита: '..r.over or '')) end
 end
end
function D:showMember(r)
 self.values.member=r
 say(r.nick..' ['..r.id..'] | Страница '..r.page..' | Тег: '..(r.tag or 'нет'))
 say('Ранг: '..(r.rankText~='' and r.rankText or 'не указан'))
 if r.discount then say('Вечная скидка: продление по минимальной цене') end
 if r.warningsText~='' then
  say('Выговоры [спец/АФК] / прочее: '..r.warningsText..' | Заданий: '..(r.tasks or '-'))
 end
end
local function memberDebug(j,id,style,title,body,reason)
 if not P.online(title) then return end
 local path=getWorkingDirectory()..'\\JeffZamka\\members_debug.txt'
 local f=io.open(path,'wb')
 if not f then return end
 local content=(body or ''):sub(1,16384):gsub('\r','<CR>'):gsub('\t','<TAB>'):gsub('\n','<LF>\r\n')
 f:write('ID '..id..' style '..style..' page '..j.page..' result '..reason..'\r\n',title,'\r\n',content)
 f:close()
 say('Диагностика: JeffZamka/members_debug.txt')
end
function D:onDialog(id,style,title,body)
 local j=self.job
 if not j or j.phase=='start' then return end
 P.trace('org','%s/%s id=%s style=%s стр=%s',j.kind or 'probe',j.phase,tostring(id),tostring(style),tostring(j.page))
 if j.probe then return j.probe:dialog(j,id,style,title,body) end
 if os.time()>=j.deadline or j.generation~=self.auth.generation then return self:stop() end
 if j.kind=='roster' then
  if j.phase~='read' or not self.roster then return self:stop('Чтение отменено. Окно изменилось.') end
  local pg,why=P.roster(style,title,body)
  if not pg then
   if P.online(title) and type(body)=='string' then
    for raw in body:gmatch('[^\r\n]+') do
     self.roster.lines[#self.roster.lines+1]=P.clean(raw):gsub('\t','   |   ')
    end
   end
   return self:stop(why..'. Ничего не выбрано.')
  end
  local v=self.roster
  if j.page>100 or #v.rows+#pg.rows>1004 then return self:stop('Слишком много страниц.') end
  for _,r in ipairs(pg.rows) do
   if v.seen[r.id] then return self:stop('Повтор ID. Обновите состав.') end
   v.seen[r.id]=true;v.rows[#v.rows+1]=r
  end
  v.lines[#v.lines+1]=P.clean(title)..'   /   стр. '..j.page
  for _,line in ipairs(pg.lines) do v.lines[#v.lines+1]=line end
  if not pg.next then
   v.complete=true;v.at=os.time()
   v.note=os.date('%H:%M:%S')..'   /   '..#v.rows..' игроков, стр. '..j.page
   if #v.rows~=pg.total then v.note=v.note..'   /   в заголовке '..pg.total end
   self:stop()
  else
   v.note='Читаю стр. '..(j.page+1)..'...'
   j.page=j.page+1;j.phase='select';j.id=id;j.index=pg.next
  end
  return false
 end
 if j.kind=='member' and j.phase=='card' then
  self:stop()
  if j.renew then return self.sales:card(j.renew,j.row,id,style,title,body) end
  local name=P.clean(title):match('^%s*([%w_]+)%s*|')
  if not name or name:lower()~=j.nick:lower() then
   say('Ожидался '..j.nick..'. Проверьте ник в открытом окне!')
  end
  return
 end
 if j.kind=='member' and j.phase=='read' then
  local index,reason,row,key=P.member(style,title,body,j.player,j.nick)
  P.trace('members','%s(%s) результат=%s индекс=%s',j.nick,tostring(j.player),tostring(reason),tostring(index))
  if not index then
   if reason~='absent' then memberDebug(j,id,style,title,body,reason) end
   if reason=='absent' then return self:stop(j.nick..': игрок не в сети или отсутствует в списке организации.') end
   return self:stop('Не удалось подтвердить строку '..j.nick..' ('..reason..'). Выбор отменён.')
  end
  if reason=='next' then
   if j.seen[key] or j.page>=100 then memberDebug(j,id,style,title,body,'loop');return self:stop('Листание остановлено: повтор страницы или превышен лимит.') end
   j.seen[key]=true
  end
  j.turn=reason=='next';j.row=row
  j.id=id;j.index=index;j.phase='select'
  return false
 end
 if j.phase=='menu' then
  local index=P.menuIndex(style,title,body,j.kind)
  if not index then return self:stop('Меню не распознано. Ничего не выбрано. ID '..id..', стиль '..style) end
  j.id=id;j.index=index;j.phase='select'
  return false -- hide only the verified root menu; reply on next game tick
 end
 if j.phase~='read' then return self:stop('Появился другой диалог. Запрос отменён.') end
 local result,total,note=P.read(j.kind,title,body,id,style)
 if j.publish then
  self:stop()
  local wanted=j.kind=='slots' and 9 or 10
  if not result or note or #result~=wanted then
   j.publish.issue='Распознано '..(result and #result or 0)..'/'..wanted..' строк. ID окна '..id
   return
  end
  if j.kind=='slots' and not total then j.publish.issue='Не найдено число игроков.';return end
  j.publish.rows=result;j.publish.total=total
  self.values[j.kind]=result
  return false
 end
 if j.kind=='slots' and id==25633 and style==5 and (not result or note) then
  local path=getWorkingDirectory()..'\\JeffZamka\\slots_debug.txt'
  local file=io.open(path,'wb')
  if file then
   file:write('ID 25633 / style 5\r\n',tostring(title),'\r\n',tostring(body):sub(1,8192))
   file:close()
   say('Данные диалога: JeffZamka/slots_debug.txt')
  end
 end
 self:stop()
 if result==nil then return say('Не распознан ответ '..j.kind..' (ID '..id..', стиль '..style..').') end
 self:display(j.kind,result,total)
 if note then say(note) end
 -- Keep the final dialog visible for manual verification. No salary response.
end
function D:update()
 local j=self.job;if not j then return end
 if j.probe then return j.probe:step(j) end
 if not self.auth.connected or j.generation~=self.auth.generation then return self:stop('Сессия изменилась.') end
 if os.time()>=j.deadline then return self:stop('Нет ответа '..j.kind..' ('..j.phase..').') end
 if j.phase=='start' then
  if sampIsChatInputActive() then return end
  if sampIsDialogActive() then return self:stop('Закройте диалог.') end
  j.phase=(j.kind=='slots' or j.kind=='salary') and 'menu' or 'read'
  if sampSendChat((j.kind=='online' or j.kind=='member' or j.kind=='roster') and '/members' or '/lmenu')==false then self:stop('Ошибка отправки команды.') end
 elseif j.phase=='select' then
  if sampIsDialogActive() then return self:stop('Меню уже открыто. Выбор отменён.') end
  if j.kind=='roster' and (not self.roster or not self.auth.roles.org) then return self:stop() end
  if j.kind=='member' then
   if nickname(j.player)~=j.nick then return self:stop('Игрок вышел или ID изменился.') end
   if j.turn then
    j.phase='read';j.page=j.page+1
   else
    j.row.page=j.page;j.row.nick=j.nick
    if self.sales then j.row.discount=P.lower(j.row.tag or '')==P.lower(self.sales:tag()) end
    self:showMember(j.row)
    j.phase='card'
   end
  else j.phase='read' end
  j.deadline=os.time()+10
  P.trace('org','dialog=%d индекс=%d ожидание=%s',j.id,j.index,j.phase)
  if sampSendDialogResponse(j.id,1,j.index,'')==false then self:stop('Ошибка отправки ответа.') end
 end
end
return D
