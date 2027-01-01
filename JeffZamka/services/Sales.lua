local U=require 'JeffZamka.core.Util'
local P=require 'JeffZamka.services.OrgParser'
local T=require 'JeffZamka.services.TradeParser'
local S={};S.__index=S
local say=require('JeffZamka.services.Notices').say
local function needsTag(j) return j.rank==6 and (j.kind=='discount' or j.kind=='loyal') end
local function player(id)
 if id and id>=0 and id<=1003 and sampIsPlayerConnected(id) then return sampGetPlayerNickname(id) end
end
local function me()
 local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if ok then return sampGetPlayerNickname(id),id end
end
local function valid(n,a,b) return n and n>=a and n<=b and n%1==0 end
function S.new(app)
 local self=setmetatable({app=app,d=app.dialogs,cfg=app.window.settings,ledger=app.ledger},S)
 self.payments=require('JeffZamka.services.Payments').new(self)
 return self
end
function S:tag()
 local v=self.cfg.discountTag
 if type(v)=='string' then
  local t=require('encoding').UTF8:decode(v,'CP1251')
  if #t>0 and #t<=24 and t:match('^[%w_ А-Яа-яЁё%-]+$') then return t end
 end
 return 'Вечная скидка'
end
function S:stop(msg)
 local j=self.job
 if j then P.trace('stop','%s/%s %s',tostring(j.kind),tostring(j.phase),msg or 'отменено') end
 if j and j.payment and msg then
  self.ledger:noticeFor(j.payment,j.submitted and 'Проверьте зачисление перед повтором' or 'Операция остановлена')
 end
 self.job=nil
 if not (j and j.payment and not msg) then self.explain=nil end
 if msg then say(msg) end
end
function S:valid(j)
 local a=self.app.auth
 if not (a.ok and a.connected and a.roles.org and sampGetGamestate()==3 and sampIsLocalPlayerSpawned()) then return false end
 local name,myId=me()
 if not name or name~=j.me or myId~=j.myId or name:lower()~=(a.gameNick or ''):lower() then return false end
 if j.id and (not j.nick or j.id==myId or j.nick:lower()==name:lower()) then return false end
 return a.generation==j.gen and a.id==j.owner and (not j.id or player(j.id)==j.nick)
end
-- A recognised sale dialog with conflicting details must not remain clickable.
function S:reject(j,reason)
 self:stop()
 P.trace('reject','%s/%s %s',tostring(j.kind),tostring(j.phase),reason)
 sampAddChatMessage('[Jeff] '..reason:sub(1,112),0xFF9977)
 return false
end
function S:selfOffer(title,raw)
 if not P.lower(P.clean(title)):find('подтверждение указанных данных',1,true) then return end
 local n,id=me()
 if T.toSelf(title,raw,n,id) then
  self:stop()
  P.trace('reject','Предложение самому себе: %s (%s)',n,tostring(id))
  sampAddChatMessage('[Jeff] Предложение самому себе заблокировано. Проверьте список игроков.',0xFF9977)
  return true
 end
end
function S:response(id,button,index)
 local j=self.job
 P.trace('response','окно=%s кнопка=%s индекс=%s',tostring(id),tostring(button),tostring(index))
 local pending=self.confirmation
 if pending and pending.confirmId==id then
  self.confirmation=nil
  if pending~=j then
   if button==1 then
    sampAddChatMessage('[Jeff] Предложение устарело. Отправка отменена.',0xFF9977)
    return false
   end
   return
  end
 end
 if not j or j.phase~='offer' or id~=j.confirmId then return end
 if button==0 then return self:stop('Предложение отменено.') end
 if button~=1 or not j.checked or j.submittedOffer or os.time()>=j.deadline or not self:valid(j) then
  return self:reject(j,'Подтверждение заблокировано. Сменился игрок, сессия или предложение.')
 end
 j.submittedOffer=true
 if j.explain then self:describe(j) end
end
function S:command(j,phase,cmd)
 self.job=j;j.phase=phase;j.command=cmd;j.deadline=os.time()+60
end
function S:answer(j,id,index,input,phase)
 if not self:valid(j) then return self:stop('Сменился игрок или аккаунт.') end
 P.trace('reply','%s -> %s, окно=%d индекс=%s ввод=%s',tostring(j.phase),phase,id,tostring(index),tostring(input or '-'))
 self.job=j;j.phase=phase;j.reply={id,1,index or 0,input or ''};j.deadline=os.time()+18
 return false
end
function S:register()
 for _,name in ipairs({'sr','sellrank','srank','sell','jrent','jrenew','jdiscount','freeinv','rrank','svc','collect_vize','uninvsr','uninvrent','jpay','jextra','jbuyer','jdue','junlock','famdep','jproof','jlink','jshot','ss','jupload','jretry','jpick','jcancel','jsales','avtopayfam','togglefreerank','joffer','jexplain','jeff_config','jeff.rl'}) do
  local key=name
  sampRegisterChatCommand(key,function(arg)
   local ok,err=pcall(self.start,self,key,U.trim(arg))
   if not ok then self.app.debug:error('Sales.command','Ошибка',err);self:stop('Команда отменена. См. журнал.') end
  end)
 end
end
function S:access()
 local a=self.app.auth
 if not a.ok or not a.connected or not a.roles.org or sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() then
  return say('Нужна авторизация зама организации и вход в игру.')
 end
 if self.ledger.broken then return say('Ошибка файла sales15.json.') end
 local name,id=me()
 if not name or name:lower()~=(a.gameNick or ''):lower() then return say('Проверьте привязку игрового ника в /famdb.') end
 return {me=name,myId=id,gen=a.generation,owner=a.id}
end
local function cash(n)
 if n%1000000==0 then return string.format('%.0fкк',n/1000000) end
 return string.format('%.0f',n):reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ','')
end
function S.explanation(j)
 local op=j.kind=='rent' and 'Аренда' or j.kind=='discount' and 'Выкуп' or 'Продление'
 local extra=j.total-j.system
 local direct=j.buyerPlan=='all' and extra or tonumber(j.buyerPlan) or 0
 local period=j.kind=='discount' and '' or j.days==30 and ' на месяц' or ' на '..j.days..' дн.'
 local rows={op..' '..tostring(j.rank or '')..' ранга'..period..' за '..cash(j.total)..'. Примите /offer на '..cash(j.system)..'.'}
 if extra>direct then rows[#rows+1]='Передайте мне '..cash(extra-direct)..' через банк или трейд.' end
 if direct>0 then rows[#rows+1]='Внесите '..cash(direct)..' на склад семьи через /fammenu.' end
 return rows
end
function S:describe(j)
 if not j or not j.submittedOffer or not j.system or not j.total or not self:valid(j) then return say('Нет подтверждённого предложения.') end
 self.explain={job=j,lines=S.explanation(j),at=os.time()+1,expires=os.time()+30}
 j.offerAt=nil
end
function S:start(key,arg,buyerPlan,restore,explain)
 if key=='sellrank' or key=='srank' or key=='sell' then key='sr' end
 local a=self.app.auth
 if key=='jcancel' then
  if self.app.family then self.app.family:stop() end
  if self.app.window.panel then self.app.window.panel.deferred=nil end
  if self.d.job and self.d.job.renew then self.d:stop() end
  self.after=nil;self.watching=nil;self.ledger.notice=nil;self.explain=nil;self.payments.review=nil
  if self.app.desk and self.app.desk.offline then self.app.desk.offline:cancel() end
  self:stop()
  return say('Автоматизация остановлена. Уже отправленные игровые команды остаются в силе.')
 end
 if key=='jeff_config' then self.app.window.panel.open[0]=false;self.app.window.open[0]=true;self.app.window.page='settings';return end
 if key=='jeff.rl' then
  if self.app.updates and (self.app.updates.job or self.app.updates.ready) then return say('Дождитесь завершения обновления.') end
  if self.job or self.after or self.d.job or self.ledger.busy or self.ledger.shots[1] or not self.app.http:idle() then return say('Дождитесь завершения операции.') end
  self.ledger:flush();self.app.queue:flush()
  self.app.reload=true;return
 end
 if key=='jsales' and a.ok then
  local w=self.app.window;w.panel.open[0]=false;w.open[0]=true;w.page='sales';w.source='db'
  if a.roles.org or a.roles.leader or a.roles.admin then w:salesSearch(0) end
  return
 end
 local j=self:access();if not j then return end
 if key=='jexplain' then
  if self.explain then return say('Пояснение уже отправляется. Остановить — F12.') end
  if self.job and (arg=='' or tonumber(arg)==self.job.id) then return self:describe(self.job) end
  return say('Откройте действующее предложение.')
 end
 if key=='joffer' and self.job and self.job.phase=='offer' and self:valid(self.job) and tonumber(arg)==self.job.id then
  self.job.offerAt=os.time();return
 end
 if key=='jdue' then
  local s=self.ledger:find()
  if s then return self.ledger:noticeFor(s) end
  return say('Выберите сделку в /jsales.')
 end
 if key=='jbuyer' and (not self.job or self.job.payment) then
  if self.after and self.after.waitPay and self.after.waitPay.key=='jextra' then return say('Сначала завершите перевод доплаты.') end
  if self.job and self.job.extra>0 then return say('Сначала завершите перевод доплаты.') end
  return self.payments:watch(j,arg)
 end
 if self.after and key~='jproof' and key~='jpay' and key~='jextra' and key~='jpick' then return say("Дождитесь завершения обработки сделки.") end
 if self.job or self.d.job or self.d.details.pending or sampIsDialogActive() then return say('Дождитесь завершения запроса или /jcancel.') end
 if key=='jpick' then
  if self.after and self.after.waitPay then return say('Сначала /jcancel или дождитесь платежа.') end
  return self.ledger:select(arg)
 end
 if key=='jshot' or key=='ss' then return self.ledger:manual('shot',arg) end
 if key=='jupload' then return self.ledger:manual('upload',arg) end
 if key=='jretry' then return self.ledger:manual('retry',arg) end
 if key=='jlink' then return self.ledger:link(arg) end
 if key=='jproof' then
  if self.after and self.after.waitPay then return say('Сначала /jcancel или дождитесь платежа.') end
  return self.payments:proof(j,arg)
 end
 if key=='junlock' then return self.payments:unlock(j,arg) end
 if key=='jpay' or key=='jextra' or key=='famdep' then
  local task=self.after
  if task and task.waitPay then return say('Платёж уже ожидает запуска.') end
  if task and not task.manualStarted and key~='famdep' and self.ledger:find()==task.sale then
   local _,share=self.ledger.balance(task.sale)
   if key=='jpay' and arg=='' and share==0 then return say('Ваша доля уже внесена.') end
   task.waitPay={key=key,arg=arg}
   self.ledger:noticeFor(task.sale,'Платёж в очереди. /jcancel - отмена')
   return say('Платёж запущу после обработки сделки. /jcancel - остановить.')
  end
  if task and needsTag(task.job) and not task.tagged then return say('Дождитесь установки тега.') end
  return self.payments:begin(j,key,arg)
 end
 if key=='avtopayfam' or key=='togglefreerank' then
  local field=key=='avtopayfam' and 'autoPayConfirmed' or 'noFree'
  local prev=self.cfg[field]
  self.cfg[field]=not prev
  if not self.app.storage:saveJson(self.app.storage.settings,self.cfg) then
   self.cfg[field]=prev;return say('Не удалось сохранить настройку.')
  end
  if field=='autoPayConfirmed' and self.app.window.autopay then self.app.window.autopay[0]=self.cfg[field] end
  return say(key..' '..((key=='avtopayfam' and self.cfg.autoPayConfirmed or key=='togglefreerank' and not self.cfg.noFree) and 'ВКЛ' or 'ВЫКЛ'))
 end
 local terms=self.app.terms
 if terms and (key=='sr' or key=='jrent' or key=='freeinv' or key=='jrenew' or key=='jdiscount') then
  if not terms:fresh() then terms.next=0;return say('Обновляем прайс из БД. Повторите после загрузки.') end
  if restore and restore.rev and restore.rev~=terms.rev then return say('Цена изменилась. Проверьте новую сумму.') end
  j.rule_rev=terms.rev
 end
 if restore then j.previous_rank=restore.rank;j.recovery=restore.reason end
 local args={}
 for word in arg:gmatch('%S+') do args[#args+1]=word end
 if key=='collect_vize' and #args==0 and self.revoke and player(self.revoke.id)==self.revoke.nick then args[1]=tostring(self.revoke.id) end
 j.id=tonumber((args[1] or ''):match('^%d+$') or '')
 j.nick=player(j.id)
 P.trace('start','/%s цель=%s(%s), мой ID=%s',key,tostring(j.nick),tostring(j.id),tostring(j.myId))
 if not j.nick or j.id==j.myId or j.nick:lower()==j.me:lower() then return say('Укажите ID другого игрока в сети.') end
 local rank=tonumber(args[2])
 if key=='joffer' then return sampSendChat('/n '..j.nick..' | Введите /offer для покупки ранга!') end
 if key=='uninvsr' or key=='uninvrent' then
  if #args>2 or (#args==2 and (key=='uninvsr' or not valid(rank,1,10))) then return say('Проверьте аргументы увольнения.') end
  local reason=key=='uninvsr' and 'Покупка ранга' or 'Аренда'..(rank and ' (Возврат на '..rank..')' or '')
  return sampSendChat('/uninvite '..j.id..' '..reason)
 end
 j.explain=explain==true or (explain==nil and self.cfg.explainSale~=false)
 if key=='jrestore' then
  if not j.recovery or not j.recovery:find('%S') or not valid(rank,1,10) then return say('Укажите ранг и причину восстановления.') end
  j.kind='reissue';j.rank=rank
  return self:command(j,'invite','/invite '..j.id)
 end
 if key=='rrank' then
  if #args~=2 or not valid(rank,1,6) then return say('/rrank ID ранг (1-6)') end
  j.kind='reissue';j.rank=rank
  return self:command(j,'kick','/uninvite '..j.id..' Перевыдача ранга')
 end
 if key=='freeinv' then
  if self.cfg.noFree or #args~=1 then return say('Проверьте /togglefreerank и /freeinv ID') end
  j.kind='free';j.rank=terms and terms.policy.free_rank or 2
  return self:command(j,'invite','/invite '..j.id)
 end
 if key=='svc' or key=='collect_vize' then
  if #args>2 or (args[2] and args[2]~='0' and args[2]~='1') then return say('/svc ID [0-1]') end
  j.kind=key=='svc' and 'visa' or 'revoke'
  j.deposit=args[2]=='1';j.total=10000000
  return self:command(j,'root','/lmenu')
 end
 j.percent=terms and terms.policy.pct or 50
 j.buyerPlan=buyerPlan
 if key=='jrenew' or key=='jdiscount' then
  j.kind=key=='jdiscount' and 'loyal' or 'renew'
  if j.kind=='renew' then
   j.days=tonumber(args[2]);j.total=T.money(args[3],true)
   if #args~=3 or not valid(j.days,1,3660) or not j.total then return say('/jrenew ID дни сумма') end
  elseif #args~=1 then return say('/jdiscount ID') end
  self.d:start('member',j.id,j.nick)
  if self.d.job and self.d.job.kind=='member' and self.d.job.player==j.id and self.d.job.nick==j.nick then self.d.job.renew=j end
  return
 end
 if key~='jrent' and key~='sr' then return say('Неизвестный вид сделки.') end
 j.kind=key=='jrent' and 'rent' or 'discount'
 j.days=args[4] and tonumber(args[4]) or 30
 j.rank=rank;j.total=T.money(args[3],true)
 if key=='sr' and not args[4] then j.days=T.buyDays(j.rank,j.total) end
 if #args>4 or not valid(j.rank,1,10) or not valid(j.days,1,3660) or not j.total or (args[4] and not tonumber(args[4])) then
  return say('/sr ID ранг сумма [дни] или /jrent ID ранг сумма [дни]')
 end
 if terms then
  local mode=j.kind=='rent' and 'rent' or 'buy'
  local v=terms.policy.ranks[rank]
  if not v or not v[mode..'_on'] then return say('Эта продажа отключена в прайсе.') end
  if restore and (restore.upgrade or restore.quoted) then
   if restore.upgrade and mode=='rent' then
    local old=terms.previous
    if not old or old.untilTime<os.time() or old.id~=j.id or old.nick~=j.nick or old.source~=mode or old.rank~=restore.rank or old.days~=restore.left then
     return say('Обновите срок через /members. Условия не подтверждены.')
    end
   end
   local q,why=terms:quote(mode,j.rank,j.days,restore.upgrade,restore.rank,restore.source,restore.left)
   if not q or q.days~=j.days or (restore.manual and q.total~=restore.suggested) or (not restore.manual and q.total~=j.total) then return say(why or 'Изменились условия. Пересчитайте стоимость.') end
   j.upgraded=restore.upgrade;j.quoted=true;j.credit=q.credit;j.left_days=q.left
  end
 end
 P.trace('deal','%s ранг=%d срок=%d сумма=%.0f',j.kind,j.rank,j.days,j.total)
 self:command(j,'root','/lmenu')
end
function S:card(j,row,id,style,title,body)
 local name=P.clean(title):match('^([%w_]+)%s*|')
 if (j.kind~='renew' and j.kind~='loyal') or not row or row.id~=j.id or not row.nick or row.nick:lower()~=j.nick:lower()
  or not name or name:lower()~=j.nick:lower() or not row.rankNumber or not self:valid(j) then
  if name and P.lower(title):find('действие',1,true) then return self:reject(j,'Открылась чужая карточка. Продление остановлено.') end
  return say('Проверьте карточку игрока.')
 end
 P.trace('renew','%s(%d) ранг=%d',j.nick,j.id,row.rankNumber)
 if j.kind=='loyal' then
  if row.rankNumber>6 or row.rankNumber<1 then return say('Льготное продление доступно для рангов 1-6.') end
  if row.rankNumber==6 and P.lower(row.tag or '')~=P.lower(self:tag()) then return say('У 6-го ранга нет тега вечной скидки. Продление отменено.') end
 end
 j.rank=row.rankNumber
 j.remainingHours=row.hours
 local i=T.index(style,body,function(s)return s:find('продлить купленный ранг',1,true)end)
 if not i then return say('Продление недоступно.') end
 return self:answer(j,id,i,nil,'days')
end
function S:choose(j,id,style,body,label,phase)
 local i=T.index(style,body,label)
 if i then return self:answer(j,id,i,nil,phase) end
 return self:stop('Пункт меню не найден однозначно. Выбор отменён.')
end
function S:prices(j,id,style,title,body)
 if style~=1 then return self:stop('Требуется окно ввода.') end
 local validTarget,reason=T.check(body,j,j.phase)
 if not validTarget then
  if title:find('количество дней',1,true) or title:find('стоимость за день',1,true) then return self:reject(j,reason..' Ввод отменён.') end
  return self:stop('Неизвестное окно. Сделка остановлена.')
 end
 if j.phase=='days' and title:find('количество дней',1,true) then
  local a,b=T.bounds(body,true)
  if not a or b>3660 then return self:stop('Не найдены границы дней.') end
  P.trace('days','границы %d..%d',a,b)
  if j.kind=='loyal' then
   local hourly=j.remainingHours or body:match('остаток[^:\n]*:%s*%d+%s*час') or body:find('остаток часов',1,true)
   j.days=hourly and math.min(60,b) or b
  end
  if not valid(j.days,a,b) then return self:stop('Доступно дней: '..a..' - '..b..'. Повторите с нужным сроком.') end
  return self:answer(j,id,0,tostring(j.days),'price')
 elseif j.phase=='price' and title:find('стоимость за день',1,true) then
  local low,high=T.bounds(body,false)
  if low then
   P.trace('price','границы %d..%d, дней %d',low,high,j.days)
   if j.kind~='loyal' and j.total<low*j.days then
    return self:stop(('Минимум на %d дн. = %.0f. Указано %.0f за весь срок.'):format(j.days,low*j.days,j.total))
   end
  end
  local rate=T.plan(j,low,high)
  if not rate then return self:stop('Проверьте стоимость и лимит за день.') end
  local extra=j.total-j.system
  if j.buyerPlan and j.buyerPlan~='all' and (j.buyerPlan<1 or j.buyerPlan>extra or j.buyerPlan>2147483647) then
   return self:stop('Указана слишком большая доплата игрока. Доступно: '..extra..'. Сделка остановлена.')
  end
  if extra>0 then
   local n=j.buyerPlan=='all' and extra or j.buyerPlan or 0
   say('Доплата: через зама '..cash(extra-n)..', на склад от покупателя '..cash(n)..'.')
  end
  say(j.nick..' | '..j.days..' дн. по '..rate..' | Система '..j.system..' | Доплата '..(j.total-j.system))
  return self:answer(j,id,0,string.format('%.0f',rate),'confirm')
 end
 self:stop('Другое окно. Ввод отменён.')
end
-- The main menu has a balance. A sale can open separately titled lists.
local function saleList(title,step)
 if P.balance(title) then return true end
 local name=P.lower(P.clean(title)):gsub('%s+',' '):gsub('[:.]$','')
 if step=='target' then
  return name=='выбор игрока' or name=='выберите игрока'
 end
 return name=='выбор ранга' or name=='выберите ранг' or name=='выбор ранга для продажи'
end
local function rankLine(line,j)
 local number,rest=line:match('^%[%s*(%d+)%s*%]%s*(.*)$')
 if not number then return false end
 local rank=rest:match('^%[%s*(%d+)%s*%]')
 return tonumber(rank or number)==j.rank
end
-- The server can reuse 27300 for the player picker and move the rank
-- chooser to another ID. Only accept a roster at the expected sale step.
local function rankVacancies(j,id,style,title,raw)
 if id==25633 or style~=5 or (j.kind~='rent' and j.kind~='discount') then return false end
 if not title:match('^список%s+свободных%s+вакансий') then return false end
 for line in raw:gmatch('[^\r\n]+') do
  local h=P.lower(P.clean(line)):gsub(':u%x+:',''):gsub('%s+',' ')
  if h~='' then
   local ok=h:match('ранг.-ваканс')~=nil
   P.trace('rank','окно=%d заголовок=%s таблица=%s',id,h:sub(1,54),tostring(ok))
   return ok
  end
 end
 return false
end
-- Use the item's position in the original list, never the sorted report index.
function S:selectRank(j,id,style,raw,vacancies)
 local line
 local index=T.index(style,raw,function(row)
  if not rankLine(row,j) then return false end
  line=row
  return true
 end)
 if not line then
  return self:stop('Ранг '..j.rank..' отсутствует в списке. Продажа остановлена.')
 end
 local warning='Не удалось проверить слоты для ранга '..j.rank..'. Выбор отменён.'
 if not index then return self:stop(warning) end
 P.trace('rank','ожидался=%d индекс=%d %s',j.rank,index,line:sub(1,64))
 if vacancies or line:find('/',1,true) then
  local pair=line:gsub('[\150\151]','-'):match('(%d+%s*/%s*[^%s%]]+)')
  if not pair then return self:stop(warning) end
  local used,cap=pair:match('^(%d+)%s*/%s*(%d+)$')
  if used then
   used,cap=tonumber(used),tonumber(cap)
   if used>=cap then
    return self:stop('Ранг '..j.rank..': нет свободных слотов ('..used..'/'..cap..'). Продажа остановлена.')
   end
  elseif not pair:match('^%d+%s*/%s*[~%-]$') then
   return self:stop(warning)
  end
 end
 return self:answer(j,id,index,nil,'days')
end
function S:onDialog(id,style,title,raw)
 local j=self.job
 if not j then return end
 local t=P.lower(P.clean(title))
 local confirmation=t:find('подтверждение',1,true) and P.lower(P.clean(raw)):find('выбранный игрок',1,true)
 if not self:valid(j) or j.command or j.reply or os.time()>=j.deadline then
  if confirmation and j.rank then return self:reject(j,'Сессия или игрок изменились. Подтверждение заблокировано.') end
  return self:stop('Операция прервана.')
 end
 if confirmation and j.rank and j.phase~='confirm' then return self:reject(j,'Внеочередное подтверждение. Сделка остановлена.') end
 local b=P.lower(P.clean(raw))
 local phase=j.phase
 P.trace('dialog','%s/%s id=%d style=%d цель=%s(%s) ранг=%s',tostring(j.kind),phase,id,style,tostring(j.nick),tostring(j.id),tostring(j.rank))
 if phase=='root' and P.balance(title) then
  local visa=j.kind=='visa' or j.kind=='revoke'
  if not visa and j.kind~='discount' and j.kind~='rent' then return self:stop('Проверьте тип сделки.') end
  local index=P.menuIndex(style,title,raw,visa and 'visa' or 'sale')
  if index==nil then return self:stop('Нет однозначного пункта /lmenu. Выбор отменён.') end
  return self:answer(j,id,index,nil,visa and 'visaMenu' or 'target')
 elseif phase=='target' and saleList(title,phase) then
  local index=T.playerIndex(style,raw,j)
  if index==nil then return self:stop('Не удалось однозначно выбрать '..j.nick..' ('..j.id..').') end
  return self:answer(j,id,index,nil,'rank')
 elseif phase=='rank' and rankVacancies(j,id,style,t,raw) then
  return self:selectRank(j,id,style,raw,true)
 elseif phase=='rank' and id~=25633 and saleList(title,phase) then
  if P.balance(title) and (style~=5 or not P.lower(P.clean(raw:match('[^\r\n]+') or '')):match('^ранг')) then
   return self:stop('Ожидался список рангов. В меню банка ничего не выбрано.')
  end
  return self:selectRank(j,id,style,raw,false)
 elseif phase=='days' or phase=='price' then return self:prices(j,id,style,t,b)
 elseif phase=='confirm' and t:find('подтверждение',1,true) then
  local matches,why=T.confirm(b,j)
  if not matches then
   if confirmation or t:find('подтверждение указанных данных',1,true) then return self:reject(j,why..' Отправка заблокирована.') end
   return self:stop('Другое окно. Сделка остановлена.')
  end
  j.checked=true
  j.phase='offer';j.confirmId=id;j.deadline=os.time()+100;self.confirmation=j
  say(j.nick..' ['..j.id..'] / ранг '..j.rank..' / '..j.days..' дн. / '..j.system..'. Сверьте и нажмите Далее.')
  return
 elseif phase=='visaMenu' and t:find('разрешения на поездки в vice city',1,true) then
  return self:choose(j,id,style,raw,function(s)
   if j.kind=='visa' then return s:find('выдать',1,true) or s:find('выдача',1,true) end
   return s:find('изъя',1,true) or s:find('забра',1,true) or s:find('отозв',1,true) or s:find('отзыв',1,true)
  end,'visaId')
 elseif phase=='visaId' and style==1 and t:find('vice city',1,true) then
  if j.kind=='visa' and t:find('выдач',1,true) then return self:answer(j,id,0,tostring(j.id),'visaDone') end
  if j.kind=='revoke' and (t:find('изъя',1,true) or t:find('отзыв',1,true) or t:find('забра',1,true) or t:find('отозв',1,true)) then
   if not self:valid(j) then return self:stop('Игрок сменился.') end
   return self:answer(j,id,0,tostring(j.id),'revokeDone')
  end
 elseif phase=='pay' and style==1 and t:find('пополнение денег на складе семьи',1,true) then
  if not j.sentAt then return self:stop('Запрос меню не отправлен.') end
  return self:answer(j,id,-1,string.format('%.0f',j.amount),'paid')
 elseif phase=='offer' or phase=='paid' or phase=='visaDone' or phase=='invite' or phase=='promote' or phase=='kick' then return end
 self:stop('Неожиданное окно ('..phase..', ID '..id..', стиль '..style..'): '..P.clean(title):sub(1,54))
end
function S:accepted(j)
 local e=self.explain
 if e and e.job==j and e.lines[1] and e.lines[1]:find('/offer',1,true) then
  table.remove(e.lines,1)
  if #e.lines==0 then self.explain=nil end
 end
 P.trace('success','%s %s(%s) ранг=%s',tostring(j.kind),tostring(j.nick),tostring(j.id),tostring(j.rank))
 if j.kind=='free' or j.kind=='reissue' or j.kind=='discount' or j.kind=='rent' then require('JeffZamka.services.TimeMark').schedule(self.app) end
 self.job=nil
 local s=self.ledger:record(j)
 self.payments:recordSale(j,s)
 if e and e.job==j then e.sale=s end
 if self.app.window.panel then self.app.window.panel:remember(s) end
 self.after={job=j,sale=s,at=os.time()+3,untilTime=os.time()+14}
end
function S:onMessage(text)
 local s=U.clean(text)
 if self.watching then self.payments:buyerEvent(s) end
 local j=self.job
 if not j or j.command or not self:valid(j) or os.time()>=j.deadline then return end
 if s:find('^%[Ошибка%]') then
  P.trace('server','этап=%s %s',j.phase,s:sub(1,96))
  local low=P.lower(s):gsub('ё','е')
  if j.phase=='offer' and j.submittedOffer and j.explainAt and os.time()-j.explainAt<=2
    and low:find('не флуд',1,true) then
   j.explainAt=nil;self.explain=nil
   return say('Сервер остановил пояснение из-за флуда. Жду ответ на предложение.')
  end
  if low:find('отсутствует жилье',1,true) or low:find('нет жилья',1,true) then
   self:stop()
   sampAddChatMessage('[Jeff] '..(j.nick or 'Игрок')..' без жилья. Система отказала в приёме.',0xFF9977)
   sampAddChatMessage('[Jeff] Жильё нужно постоянно. Без него система автоматически исключит игрока.',0xFFCF63)
   if j.nick and j.id and j.explain~=false and (j.explain or self.cfg.explainSale~=false)
      and (j.phase=='invite' or j.kind=='discount' or j.kind=='rent') then
    self.explain={job=j,lines={'Система не даёт принять вас в организацию без жилья.',
     'Жильё нужно иметь постоянно. Если его потерять, система автоматически исключит вас.'},
     at=os.time()+1,expires=os.time()+20}
   end
   return
  end
  if j.kind=='discount' or j.kind=='rent' then
   local msg=P.lower(s)
   if msg:find('игрок состоит в вашей организации',1,true) then
    return self:stop('Сервер сообщает, что игрок уже в организации. Проверьте '..j.nick..' ('..j.id..').')
   end
   if msg:find('ваканс',1,true) or msg:find('слот',1,true) or msg:find('свободных мест',1,true) then
    return self:stop('Ранг '..j.rank..': сервер отклонил продажу. Проверьте свободные слоты.')
   end
  end
  if j.kind=='visa' and s:find('уже имеется разрешение',1,true) then
   self.revoke={id=j.id,nick=j.nick};say('Виза уже есть. /collect_vize для просмотра отзыва.')
  end
  return self:stop('Сервер сообщил об ошибке. Процесс остановлен.')
 end
 if j.reply then return end
 if j.phase=='offer' then
  local n,id=P.lower(s):match('^%[предложение%]%s+вы предложили игроку%s+([%w_]+)%((%d+)%)')
  if n and (n~=j.nick:lower() or tonumber(id)~=j.id or tonumber(id)==j.myId) then
   self:stop()
   return sampAddChatMessage('[Jeff] Сервер назвал другого игрока! Не принимайте предложение. Запись и взнос отменены.',0xFF9977)
  end
 end
 if j.phase=='offer' and j.checked and T.accepted(s,j) then
  return self:accepted(j)
 elseif j.phase=='visaDone' then
  local name=s:match('^%[Информация%]%s+Вы выдали разрешение на поездки в Vice City%s+([%w_]+)!$')
  if name==j.nick then return self:accepted(j) end
 elseif j.phase=='kick' then
  if s:match('^Вы выгнали ([%w_]+)%. Причина: Перевыдача ранга%.?$')==j.nick then
   return self:command(j,'invite','/invite '..j.id)
  end
 elseif j.phase=='invite' then
  if s:match('^%[Информация%]%s+([%w_]+)%s+принял ваше предложение вступить к вам в организацию%.?$')==j.nick then
   if j.rank==1 then return self:accepted(j) end
   return self:command(j,'promote','/giverank '..j.id..' '..j.rank)
  end
 elseif j.phase=='promote' then
  local n,k=s:match('^Вы повысили игрока%s+([%w_]+)%s+до%s+(%d+)%s+ранга%.?$')
  if n==j.nick and tonumber(k)==j.rank then return self:accepted(j) end
 elseif j.phase=='paid' then
  return self.payments:receipt(j,s)
 end
end
function S:afterSale()
 local task=self.after
 if not task or os.time()<task.at then return end
 local j=task.job
 local first=self.ledger.shots and self.ledger.shots[1]
 if first and first.sale==task.sale and not first.file and j.gen==self.app.auth.generation and os.time()<=task.untilTime then return end
 if (not task.tagged and needsTag(j) and not self:valid(j)) or os.time()>task.untilTime or self.app.auth.generation~=j.gen then
  self.after=nil
  if task.waitPay or ((self.cfg.autoPayConfirmed or j.deposit) and not task.manualStarted and select(2,self.ledger.balance(task.sale))>0) then
   say('Автоплатёж не отправлен. Проверьте остаток в /jp перед повтором.',true)
  end
  if needsTag(j) and not task.tagged then say('Тег не отправлен. Проверьте игрока вручную.') end
  return
 end
 if self.job or self.d.job or self.d.details.pending or sampIsChatInputActive() or sampIsDialogActive() or (self.app.desk and self.app.desk.side and self.app.desk.side[0]) then return end
 if needsTag(j) and not task.tagged then
  task.tagged=true;task.at=os.time()+2
  sampSendChat('/settag '..j.id..' '..self:tag())
  say('Запрошена установка тега. Проверьте результат в /members.')
  return
 end
 if (task.waitPay or self.cfg.autoPayConfirmed or j.deposit) and
   (self.app.window.open[0] or (self.app.window.panel and self.app.window.panel.open[0])
    or (type(isPauseMenuActive)=='function' and isPauseMenuActive())) then return end
 self.after=nil
 if task.waitPay then
  if self.ledger:find()~=task.sale then return say('Сделка изменилась. Платёж отменён.') end
  local nextJob=self:access()
  if nextJob then self.payments:begin(nextJob,task.waitPay.key,task.waitPay.arg) end
  return
 end
 local _,share=self.ledger.balance(task.sale)
 if (self.cfg.autoPayConfirmed or j.deposit) and share>0 and self.ledger:find()==task.sale and not task.manualStarted then
  local nextJob=self:access()
  if nextJob then self.payments:begin(nextJob,'jpay','') end
 end
end
function S:update()
 self.payments:tick()
 self:afterSale()
 local e=self.explain
 if e then
  local now=os.time()
  if now>=e.expires or not self:valid(e.job) or (self.job and self.job~=e.job and not self.job.payment)
   or (self.job==e.job and now>=e.job.deadline) then self.explain=nil
  elseif now>=e.at and not sampIsDialogActive() and not sampIsChatInputActive()
   and not (isPauseMenuActive and isPauseMenuActive()) and not (self.job and self.job.payment)
   and not (self.ledger.shots and self.ledger.shots[1]) then
   if e.sale and e.lines[1]:find('/fammenu',1,true) then
    local reserved=e.sale.buyer or 0
    if reserved<=0 or self.payments.review or self.ledger:find()~=e.sale then self.explain=nil;return end
    e.lines[1]='Внесите '..cash(reserved)..' на склад семьи через /fammenu.'
   end
   e.job.explainAt=now
   sampSendChat('/n '..e.job.nick..' | '..table.remove(e.lines,1))
   if #e.lines==0 then self.explain=nil else e.at=now+4 end
  end
 end
 local j=self.job
 if not j then return end
 if os.time()>=j.deadline or not self:valid(j) then return self:stop('Операция прервана ('..j.phase..'). Проверьте игровой чат.') end
 if j.phase=='pay' and not j.command then self.payments:tickMenu(j) end
 if j.offerAt and os.time()>=j.offerAt and not sampIsChatInputActive() and not sampIsDialogActive() then
  j.offerAt=nil
  sampSendChat('/n '..j.nick..' | Введите /offer для подтверждения покупки ранга!')
 end
 if j.command then
  if sampIsDialogActive() or sampIsChatInputActive() then return end
  local cmd=j.command;j.command=nil
  P.trace('send','%s ожидание=%s',cmd:match('^/%w+') or '-',j.phase)
  if j.phase=='pay' then j.sentAt=os.time() end
  if sampSendChat(cmd)==false then self:stop('Команда не отправлена.') end
 elseif j.reply then
  if sampIsDialogActive() then return self:stop('Открыт другой диалог.') end
  local r=j.reply;j.reply=nil
  P.trace('send','dialog=%d button=%d index=%d ожидание=%s',r[1],r[2],r[3],j.phase)
  if j.phase=='paid' and not self.payments:prepare(j) then return self:stop('Сумма изменилась или не записана. Платёж отменён.') end
  if sampSendDialogResponse(unpack(r))==false then self:stop('Не удалось подтвердить отправку. Проверьте чат.')
  elseif j.phase=='revokeDone' then self:stop('Запрошен отзыв визы у '..j.nick..'. Проверьте ответ игры.') end
 end
end
return S
