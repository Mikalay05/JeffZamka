-- No SA-MP calls inside ImGui. Commands enter the main loop through Application:push().
local U=require 'JeffZamka.core.Util'
local secret=require 'JeffZamka.core.Secret'
local json=require 'dkjson'
local A={};A.__index=A
local errors={
 token='Токен больше не действует.',forbidden='Недостаточно прав на эту запись.',
 duplicate='UID, ник или псевдоним уже занят. Найдите запись в списке.',
 identity='Укажите ник, псевдоним и постоянный игровой UID из /id.',
 stale='Данные уже изменились или срок истёк. Обновите список.',
 code='Сверьте код из 8 символов. После 5 ошибок заявка отклоняется.',
 locked='Пять ошибок. Заявка отклонена.',rate='Слишком частые запросы. Подождите.',
 invalid='Проверьте заполнение полей.',journals='Ошибка списка журналов.',
 field='Недопустимые поля. Проверьте версии клиента и сервера.',
 users_schema='Проверьте обязательные поля users через 00_CHECK.sql.',
 access_db='Проверьте установку 02_ACCESS.sql и лог jeff-access.',
}
local function problem(code,data)
 return errors[data.error] or (code==404 and 'Функция jeff-access не установлена.' or 'Ошибка HTTP '..code..'. Проверьте статус снова.')
end
local function me()
 if not isSampAvailable() or sampGetGamestate()~=3 then return end
 local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if ok then
  local name=sampGetPlayerNickname(id)
  if type(name)=='string' and name:match('^[A-Za-z0-9_]+$') and #name<=24 then return name,id end
 end
end
function A.new(app)
 local a=setmetatable({app=app,path=app.storage.root..'access_request.dat',tab='list',items={},history={},cursor='0'},A)
 local old=U.decode(secret.open(app.storage:read(a.path)))
 if old and type(old.secret)=='string' and #old.secret==64 and type(old.code)=='string' and type(old.id)=='string'
    and type(old.nick)=='string' and type(old.uid)=='string' and tonumber(old.expires) and tonumber(old.expires)>os.time() then a.ticket=old end
 return a
end
function A:forget(msg)
 self.ticket=nil;self.lookup=nil;self.message=msg
 for _,suffix in ipairs({'','.bak','.tmp'}) do os.remove(self.path..suffix) end
end
function A:keep(r)
 local data=secret.seal(json.encode(r))
 if not data or not self.app.storage:write(self.path,data) then return false end
 local check=U.decode(secret.open(self.app.storage:read(self.path)))
 return check and check.secret==r.secret
end
function A:call(body,private,cb)
 if self.busy then return end
 body.action='access';if not private then body.version=self.app.version end
 local a=self.app.auth
 local gen=a.generation
 local key=private and a.token or ''
 self.busy=body
 self.app.http:request(key,body,function(code,data)
  if self.busy~=body then return end
  if body.code then body.code=nil end
  self.busy=nil
  if private and gen~=a.generation then return end
  if code~=200 or not data.success then
   if private and code==401 and data.error=='token' then a:observe(code,data) end
   if private then self.note=problem(code,data) else self.message=problem(code,data) end
   return
  end
  cb(data)
 end)
end
function A:lookupSelf()
 if self.ticket or self.lookup or self.busy then return end
 local nick,id=me()
 if not nick then self.message='Войдите в игру и дождитесь появления персонажа.';return end
 if self.app.logger.details.pending or self.app.dialogs.job or self.app.sales.job or sampIsDialogActive() then
  self.message='Завершите текущий диалог или проверку /id.';return
 end
 self.lookup={nick=nick,id=id,untilTime=os.time()+9}
 self.message='Сверяю ваш ник и постоянный UID через /id...'
 sampSendChat('/id '..id)
end
function A:onMessage(text)
 local j=self.lookup
 if not j or os.time()>=j.untilTime then return end
 local id,name,uid=U.clean(text):match('^%[(%d+)%]%s*([a-zA-Z0-9_]+)%s*|.-|%s*UID%s*:%s*(%d+)%s*|')
 if not uid or #uid>15 or name:lower()~=j.nick:lower() or tonumber(id)~=j.id then return end
 j.uid=uid
end
function A:tick()
 local j=self.lookup
 if j and (j.uid or os.time()>=j.untilTime) then
  self.lookup=nil
  if j.uid then self:request(j.nick,j.uid)
  else self.message='Нет ответа /id. Введите постоянный UID вручную.' end
 end
 if self.ticket and not self.busy and os.time()>=self.ticket.expires then self:forget('Срок заявки истёк. Запросите новую.') end
end
function A:request(nick,uid)
 if self.ticket or self.lookup or self.busy then return end
 local who=me()
 if not who or who~=nick or not uid or not uid:match('^[1-9]%d*$') or #uid>15 then
  self.message='Войдите в игру и проверьте UID из /id.';return
 end
 local probe=secret.seal('Jeff Windows')
 if not probe or secret.open(probe)~='Jeff Windows' then self.message='Защита Windows недоступна. Заявка не отправлена.';return end
 self.message='Отправляю заявку...'
 self:call({op='request',nick=who,uid=uid},false,function(data)
  if type(data.id)~='string' or type(data.secret)~='string' or #data.secret~=64 or type(data.code)~='string' or #data.code~=8 then
   self.message='Неверный ответ jeff-access.';return
  end
  self.ticket={nick=who,uid=uid,id=data.id,secret=data.secret,code=data.code,expires=os.time()+600}
  self.message=self:keep(self.ticket) and 'Сверьте код с руководителем по личному каналу.' or 'Заявка только в памяти. Не закрывайте игру.'
 end)
end
local statuses={cancelled='Заявка отменена.',denied='Лидер или администратор отклонил заявку.',
 expired='Заявка просрочена.',issued='Токен уже получен. При потере запросите новый.'}
function A:check(cancel)
 local r=self.ticket
 if not r or self.busy then return end
 if not cancel and me()~=r.nick then self.message='Войдите под ником из заявки.';return end
 if os.time()<(self.nextCheck or 0) then self.message='Повторите через 3 секунды.';return end
 local auth=self.app.auth
 if auth.checking then self.message='Дождитесь проверки соединения.';return end
 self.nextCheck=os.time()+3
 self:call({op=cancel and 'cancel' or 'claim',id=r.id,secret=r.secret},false,function(d)
  if self.ticket~=r then return end
  if d.state=='granted' and type(d.token)=='string' and #d.token==64 and d.token:match('^%x+$') then
   local saved=self.app.storage:saveToken(d.token)
   self:forget(saved and 'Токен привязан. Проверяю соединение.' or 'Токен получен. Не удалось записать его на диск.')
   auth.initial=d.token
   if me()==r.nick then auth:login(d.token) end
   return
  end
  if statuses[d.state] or cancel then return self:forget(statuses[d.state] or 'Локальная заявка закрыта.') end
  self.message='Ожидаю решения. Если заявки нет у лидера, сверьте ник и UID.'
 end)
end
function A:clear()
 self.items={};self.history={};self.cursor='0';self.note=nil;self.query=nil
 self.form=nil;self.selected=nil;self.confirm=nil;self.loaded=nil
 self.app.window.peopleFields=nil;self.code=nil;self.reason=nil;self.flash=nil
end
function A:may()
 local a=self.app.auth
 return a.ok and a.connected and (a.roles.leader or a.roles.accessAdmin)
end
function A:browse(tab,query,step)
 local cursor=self.cursor
 if step=='next' and #self.items==12 then
  local e=self.items[#self.items]
  self.history[#self.history+1]=cursor
  cursor=tab=='inbox' and string.format('%.0f',e.seq) or e.id
 elseif step=='prev' then cursor=table.remove(self.history) or '0'
 elseif step~='stay' then self.history={};cursor='0' end
 self.tab=tab;self.query=query or '';self.cursor=cursor;self.items={};self.note='Загрузка...'
 self.form=nil;self.selected=nil;self.confirm=nil;self.loaded=true;self.code=nil;self.reason=nil
 self:call({op=tab,query=self.query,cursor=cursor},true,function(d)
  self.items=type(d.items)=='table' and d.items or {}
  self.note=#self.items==0 and 'Записей на странице нет.' or nil
 end)
end
function A:command(i)
 if self.busy then return end
 if i.op=='request' then
  if i.uid then return self:request(me(),i.uid) end
  return self:lookupSelf()
 end
 if i.op=='check' or i.op=='cancel' then return self:check(i.op=='cancel') end
 if not self:may() or i.gen~=self.app.auth.generation then return end
 if i.op=='browse' then return self:browse(i.tab,i.query,i.step) end
 self.note='Сохранение...'
 local req=i.data
 self:call(req,true,function(d)
  local note=d.revoked and 'Привязка изменена. Старый токен отозван.' or
   (req.op=='approve' and 'Одобрено. Зам может получить токен на своём ПК.' or 'Готово. Изменение записано в аудит.')
  self:browse(self.tab,self.query,'stay')
  self.flash=note;self.flashUntil=os.time()+10
 end)
end
return A
