local U=require 'JeffZamka.core.Util'
local R={}; R.__index=R
local function say(s) sampAddChatMessage('[Jeff TG] '..s,0x80EFD5) end
local messages={
 forum_ok='Бот видит группу и темы включены',forum_disabled='В группе выключены темы',
 bot_unreachable='Нет ответа Telegram',
 published='Telegram подтвердил обновление',queued='ожидает отправки',unchanged='изменений нет',
 busy='бот обновляет карточку',empty='в базе ещё нет данных',check_status='нужно проверить статус',
 verify_first_send='проверьте первую отправку в теме',edit_retry='повтор при следующей проверке',
 verify_save='проверьте сообщение и запись в БД',database_error='проверьте jeff_card_next',
 telegram_error='Telegram отклонил запрос',worker_401='401: проверьте JWT у jeff-reference',
 worker_403='403: проверьте секрет и версию jeff-reference',worker_404='функция jeff-reference не найдена',
 worker_secret='нет секрета обработчика',bot_config='проверьте токен бота',topic='нет темы 49844 или она закрыта',
 bot_access='нет прав бота в группе',message_missing='старое сообщение недоступно',
 rate_limit='лимит Telegram, дождитесь повтора', invalid_snapshot='неполная таблица',
}
local function apiError(code,data)
 local err=U.present(data.error)
 if code==401 and err~='token' then return 'HTTP 401: проверьте JWT и apikey jeff-sales' end
 if code==404 then return 'Не найдена функция jeff-sales' end
 if code==403 and err=='salary_only' then return 'ЗП обновляют лидер и администратор БД.' end
 if code==403 then return 'Нужны права организации' end
 if code==400 and err=='invalid_snapshot' then return 'Проверьте названия и число рангов.' end
 if code==400 then return 'Обновите jeff-sales на сервере.' end
 if code==0 then return 'Нет ответа API. Проверьте /jtg перед повтором.' end
 return 'HTTP '..code..' '..err:sub(1,40)
end
function R.message(k) return messages[k] or tostring(k or 'нет данных'):sub(1,40) end
local function stamp() return os.date('!%H:%M:%S',(U.serverTime and U.serverTime() or os.time())+10800) end
local labels={slots='Слоты',salary='Зарплаты'}
function R.new(d)
 return setmetatable({d=d,a=d.auth,queue={},ready=0,localRows={},status={},remote={}},R)
end
function R:chief() return self.a.roles.leader or self.a.roles.accessAdmin end
function R:allowed()
 return self.a.ok and self.a.connected and (self.a.roles.org or self:chief()) and sampGetGamestate()==3 and sampIsLocalPlayerSpawned()
end
function R:register()
 sampRegisterChatCommand('jupdate',function(arg) self:start(arg) end)
 sampRegisterChatCommand('jref',function()
  if not self:allowed() then return say('Нужны права зама организации.') end
  local w=self.d.sales.app.window
  w.panel.open[0]=false;w.page='reference';w.open[0]=true
 end)
 sampRegisterChatCommand('jtg',function() self:check() end)
end
function R:start(arg)
  local k=(arg or ''):lower():match('^%s*(.-)%s*$')
  if k=='' then k='slots' end
  if (k=='salary' or k=='all') and not self:chief() then return say('ЗП обновляют только лидер и администратор БД. Для слотов /jupdate slots.') end
  if not labels[k] and k~='all' then return say('/jupdate [slots | salary | all]') end
  if self.d.sales and self.d.sales.job then return say('Сначала завершите сделку.') end
  if not self:allowed() then return say('Нужна авторизация зама организации и вход в игру.') end
  if self.checking or #self.queue>0 or (self.job and self.job.manual) then return say('Обновление уже выполняется.') end
  if k~='salary' then self.saleDue=nil end
  self.queue=k=='all' and {'slots','salary'} or {k}
  self.generation=self.a.generation
  self.expires=os.time()+105
  for _,kind in ipairs(self.queue) do self.status[kind]='Ожидает открытия /lmenu' end
  say('Запрос принят. Дождитесь завершения.')
end
function R:clear()
 self.saleDue=nil;self.lastPurchase=nil
 self.queue={};self.job=nil;self.remote={};self.status={};self.localRows={};self.checking=nil;self.note=nil;self.ready=0
end
function R:check()
 if not self:allowed() then return say('Нет доступа.') end
 if self.job or self.checking or #self.queue>0 then return say('Дождитесь текущего запроса.') end
 local gen=self.a.generation
 self.checking=gen;self.note='Запрашиваю статус...'
 self.a.http:request(self.a.token,{action='reference_status'},function(code,data)
  if self.checking~=gen or gen~=self.a.generation then return end
  self.checking=nil
  if code~=200 or type(data.items)~='table' or not data.success then
   self.note=apiError(code,data)
   if code==401 and data.error=='token' then self.a:observe(code,data) end
   return say(self.note)
  end
  self.remote={}
  for _,item in ipairs(data.items) do
   if labels[item.kind] then
    self.remote[item.kind]=item
    self.status[item.kind]=R.message(item.state)..(tonumber(item.message_id) and '  #'..item.message_id or '')
    say(labels[item.kind]..' | '..self.status[item.kind])
   end
  end
  self.note=stamp()..' МСК  /  '..(data.check and R.message(data.check) or 'Нет диагностики группы. Обновите jeff-sales.')
  say(self.note)
 end)
end
function R:finish(j,msg,delay)
 if self.job~=j then return end
 self.job=nil
 self.ready=os.time()+3

 self.status[j.kind]=msg
 if j.manual then say(labels[j.kind]..': '..msg) end
end
function R:request(j,body,callback)
 j.phase='http'; j.deadline=os.time()+48
 self.a.http:request(self.a.token,body,function(code,data)
  if self.job~=j or self.a.generation~=j.generation then return end
  if code~=200 or type(data)~='table' or not data.success then
   if code==401 and data and data.error=='token' then self.a:observe(code,data) end
   return self:finish(j,apiError(code,data or {}))
  end
  callback(data)
 end)
end
function R:send(j)
 local rows={}
 for i,r in ipairs(j.rows) do
  local row={rank=r.rank,name=U.utf(r.name)}
  if j.kind=='salary' then row.amount=r.amount
  else row.used=r.used;row.limit=r.limit;row.unlimited=r.limit==nil end
  rows[i]=row
 end
 self.localRows[j.kind]={rows=rows,total=j.total,time=stamp()}
 self.status[j.kind]='Сохранение в БД...'
 self:request(j,{action='reference_save',id=U.uuid(),kind=j.kind,rows=rows,total=j.total},function(data)
  self.remote[j.kind]=nil
  if self.d.sales and self.d.sales.app and self.d.sales.app.desk then self.d.sales.app.desk.binder.nextSync=0 end
  self:finish(j,'БД: сохранено. '..(data.tg and R.message(data.tg) or 'TG: нет статуса, обновите сервер'))
 end)
end
function R:free()
 return not (self.d.sales and self.d.sales.job) and not self.d.job and not self.d.details.pending and not sampIsDialogActive() and not sampIsChatInputActive() and self.a.http:idle()
end
-- Only an accepted purchase visible to this deputy triggers a new snapshot.
function R:saleMessage(text)
 if type(text)~='string' or not self.a.ok or not self.a.connected or not self.a.roles.org then return end
 if not text:find('принял покупку ранга',1,true) then return end
 local line=U.clean(text):gsub(':[Cc][Aa][Ss][Hh]:','$')
 if not line:match('^%[Информация%]%s*Игрок%s+[%w_]+%(%d+%)%s+принял покупку ранга за%s+%$%s*[%d., ]+[!.]?$') then return end
 local now=os.time()
 if self.lastPurchase==line and now<(self.lastAt or 0)+8 then return end
 self.lastPurchase=line;self.lastAt=now
 self.saleDue={at=now+5,expires=now+150,gen=self.a.generation}
 self.status.slots='После продажи проверю слоты, когда меню освободится.'
end
function R:afterPurchase(now)
 local d=self.saleDue
 if not d or now<d.at then return end
 if now>d.expires or d.gen~=self.a.generation or not self.a.roles.org then
  self.saleDue=nil;self.status.slots='Проверка пропущена. Повторите /jupdate slots.';return
 end
 if self.job or #self.queue>0 or self.checking or not self:allowed() or not self:free() then return end
 local s=self.d.sales
 if s and s.after then return end
 local app=s and s.app
 if app and (app.window.open[0] or app.window.panel.open[0] or app.family and app.family.task
  or app.piar and (app.piar.vr or app.piar.payment or app.piar.number) or app.ledger and app.ledger.shots and app.ledger.shots[1]) then return end
 if isPauseMenuActive and isPauseMenuActive() then return end
 self.saleDue=nil;self.generation=d.gen;self.expires=now+25;self.queue={'slots'}
 say('Покупка подтверждена. Обновляю слоты.')
end
function R:update()
 if self.saleDue then self:afterPurchase(os.time()) end
 if not self.job and #self.queue==0 then return end
 local now=os.time()
 local j=self.job
 if not self:allowed() or (j and j.generation~=self.a.generation) or (#self.queue>0 and self.generation~=self.a.generation) then
  if self.d.job and self.d.job.publish then self.d:stop() end
  self.job=nil;self.queue={};return
 end
 if not j then
  if #self.queue>0 and now>=self.expires then
   for _,k in ipairs(self.queue) do self.status[k]='Меню занято. Повторите запрос.' end
   self.queue={};say('Истекло время ожидания меню.')
  end
  if now<self.ready or #self.queue==0 or not self:free() then return end
  self.job={kind=table.remove(self.queue,1),generation=self.a.generation,manual=true,phase='open',deadline=now+12}
  return
 end
 if j.kind=='salary' and not self:chief() then return self:finish(j,'Нет прав на ЗП.') end
 if now>=j.deadline then return self:finish(j,'время ожидания истекло') end
 if j.phase=='open' and self:free() then
  self.d:start(j.kind)
  if not self.d.job then return self:finish(j,'меню занято') end
  self.status[j.kind]='Читаю /lmenu...'
  self.d.job.publish=j;j.phase='reading';j.deadline=now+26
 elseif j.phase=='reading' and (not self.d.job or self.d.job.publish~=j) then
  if not j.rows then return self:finish(j,j.issue or 'нет полных данных, публикация отменена') end
  self:send(j)
 end
end
return R
