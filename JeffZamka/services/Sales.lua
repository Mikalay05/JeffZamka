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
 if j and j.payment and msg then
  self.ledger:noticeFor(j.payment,j.submitted and 'Проверьте зачисление перед повтором' or 'Операция остановлена')
 end
 self.job=nil
 if msg then say(msg) end
end
function S:valid(j)
 local a=self.app.auth
 return a.ok and a.connected and a.roles.org and a.generation==j.gen and a.id==j.owner and sampGetGamestate()==3
  and sampIsLocalPlayerSpawned() and me()==j.me and (not j.id or player(j.id)==j.nick)
end
function S:command(j,phase,cmd)
 self.job=j;j.phase=phase;j.command=cmd;j.deadline=os.time()+60
end
function S:answer(j,id,index,input,phase)
 if not self:valid(j) then return self:stop('Сменился игрок или аккаунт.') end
 self.job=j;j.phase=phase;j.reply={id,1,index or 0,input or ''};j.deadline=os.time()+18
 return false
end
function S:register()
 for _,name in ipairs({'sr','sellrank','srank','sell','jrent','jrenew','jdiscount','freeinv','rrank','svc','collect_vize','uninvsr','uninvrent','jpay','jextra','jbuyer','jdue','junlock','famdep','jproof','jlink','jshot','ss','jupload','jretry','jpick','jcancel','jsales','avtopayfam','togglefreerank','joffer','jeff_config','jeff.rl'}) do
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
function S:start(key,arg,buyerPlan,restore)
 if key=='sellrank' or key=='srank' or key=='sell' then key='sr' end
 local a=self.app.auth
 if key=='jcancel' then
  if self.app.family then self.app.family:stop() end
  if self.app.window.panel then self.app.window.panel.deferred=nil end
  if self.d.job and self.d.job.renew then self.d:stop() end
  self.after=nil;self.watching=nil;self.ledger.notice=nil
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
 if not j.nick or j.id==j.myId then return say('Укажите ID другого игрока в сети.') end
 local rank=tonumber(args[2])
 if key=='joffer' then return sampSendChat('/n '..j.nick..' | Введите /offer для покупки ранга!') end
 if key=='uninvsr' or key=='uninvrent' then
  if #args>2 or (#args==2 and (key=='uninvsr' or not valid(rank,1,10))) then return say('Проверьте аргументы увольнения.') end
  local reason=key=='uninvsr' and 'Покупка ранга' or 'Аренда'..(rank and ' (Возврат на '..rank..')' or '')
  return sampSendChat('/uninvite '..j.id..' '..reason)
 end
 if key=='jrestore' then
  if not j.previous_rank or not j.recovery or not valid(rank,1,10) then return say('Укажите ранг и причину восстановления.') end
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
  if self.d.job then self.d.job.renew=j end
  return
 end
 j.kind=key=='jrent' and 'rent' or 'discount'
 j.days=args[4] and tonumber(args[4]) or 30
 j.rank=rank;j.total=T.money(args[3],true)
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
   if not q or q.days~=j.days or q.total~=j.total then return say(why or 'Изменились условия. Пересчитайте стоимость.') end
   j.upgraded=restore.upgrade;j.quoted=true;j.credit=q.credit;j.left_days=q.left
  end
 end
 self:command(j,'root','/lmenu')
end
function S:card(j,row,id,style,title,body)
 local name=P.clean(title):match('^([%w_]+)%s*|')
 if not name or name:lower()~=j.nick:lower() or not row.rankNumber or not self:valid(j) then return say('Проверьте карточку игрока.') end
 if j.kind=='loyal' then
  if row.rankNumber>6 or row.rankNumber<1 then return say('Льготное продление доступно для рангов 1-6.') end
  if row.rankNumber==6 and P.lower(row.tag or '')~=P.lower(self:tag()) then return say('У 6-го ранга нет тега вечной скидки. Продление отменено.') end
 end
 j.rank=row.rankNumber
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
 if (j.kind=='renew' or j.kind=='loyal' or body:find('выбранный игрок',1,true)) and not T.target(body,j) then
  return self:stop('Ник или ID не совпал.')
 end
 if j.phase=='days' and title:find('количество дней',1,true) then
  local a,b=T.bounds(body,true)
  if not a or b>3660 then return self:stop('Не найдены границы дней.') end
  if j.kind=='loyal' then j.days=b end
  if not valid(j.days,a,b) then return self:stop('Доступно дней: '..a..' - '..b..'. Повторите с нужным сроком.') end
  return self:answer(j,id,0,tostring(j.days),'price')
 elseif j.phase=='price' and title:find('стоимость за день',1,true) then
  local rate=T.plan(j,T.bounds(body,false))
  if not rate then return self:stop('Проверьте стоимость и лимит за день.') end
  local extra=j.total-j.system
  if j.buyerPlan and j.buyerPlan~='all' and (j.buyerPlan<1 or j.buyerPlan>extra or j.buyerPlan>2147483647) then
   return self:stop('Указана слишком большая доплата игрока. Доступно: '..extra..'. Сделка остановлена.')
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
local function playerLine(line,j)
 local person=line:gsub('^%[%s*%d+%s*%]%s*','')
 local name,id=person:match('^([%w_]+)%s*%(%s*(%d+)%s*%)')
 if not name then name,id=person:match('^([%w_]+)%s*%[%s*(%d+)%s*%]') end
 return name==j.nick:lower() and tonumber(id)==j.id
end
local function rankLine(line,j)
 local number,rest=line:match('^%[%s*(%d+)%s*%]%s*(.*)$')
 if not number then return false end
 local rank=rest:match('^%[%s*(%d+)%s*%]')
 return tonumber(rank or number)==j.rank
end
-- Dialogue 27300 is selectable. 25633 is the read-only /jslots report.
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
 if not self:valid(j) or j.command or j.reply or os.time()>=j.deadline then return self:stop('Операция прервана.') end
 local t=P.lower(P.clean(title))
 local b=P.lower(P.clean(raw))
 local phase=j.phase
 if phase=='root' and P.balance(title) then
  if j.kind=='visa' or j.kind=='revoke' then
   return self:choose(j,id,style,raw,function(s)return s:find('управление разрешениями',1,true) and s:find('vice city',1,true) end,'visaMenu')
  end
  return self:choose(j,id,style,raw,function(s)return s:find('продать ранг',1,true) end,'target')
 elseif phase=='target' and saleList(title,phase) then
  return self:choose(j,id,style,raw,function(line) return playerLine(line,j) end,'rank')
 elseif phase=='rank' and id==27300 and style==5 and t:match('^список%s+свободных%s+вакансий') then
  return self:selectRank(j,id,style,raw,true)
 elseif phase=='rank' and id~=25633 and saleList(title,phase) then
  return self:selectRank(j,id,style,raw,false)
 elseif phase=='days' or phase=='price' then return self:prices(j,id,style,t,b)
 elseif phase=='confirm' and t:find('подтверждение',1,true) then
  if not T.confirm(b,j) then return self:stop('Не удалось сверить итог. Отмените предложение и проверьте параметры.') end
  j.phase='offer';j.confirmId=id;j.deadline=os.time()+100
  say('Сверьте сумму и нажмите Далее. Ожидаю подтверждение игрока.')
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
 if j.kind=='free' or j.kind=='reissue' or j.kind=='discount' or j.kind=='rent' then require('JeffZamka.services.TimeMark').schedule(self.app) end
 self.job=nil
 local s=self.ledger:record(j)
 self.payments:recordSale(j,s)
 if self.app.window.panel then self.app.window.panel:remember(s) end
 self.after={job=j,sale=s,at=os.time()+3,untilTime=os.time()+14}
end
function S:onMessage(text)
 local s=U.clean(text)
 if self.watching then self.payments:buyerEvent(s) end
 local j=self.job
 if not j or j.command or j.reply or not self:valid(j) or os.time()>=j.deadline then return end
 if s:find('^%[Ошибка%]') then
  if j.kind=='discount' or j.kind=='rent' then
   local msg=P.lower(s)
   if msg:find('ваканс',1,true) or msg:find('слот',1,true) or msg:find('свободных мест',1,true) then
    return self:stop('Ранг '..j.rank..': сервер отклонил продажу. Проверьте свободные слоты.')
   end
  end
  if j.kind=='visa' and s:find('уже имеется разрешение',1,true) then
   self.revoke={id=j.id,nick=j.nick};say('Виза уже есть. /collect_vize для просмотра отзыва.')
  end
  return self:stop('Сервер сообщил об ошибке. Процесс остановлен.')
 end
 if j.phase=='offer' and T.accepted(s,j) then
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
 if (not task.tagged and needsTag(j) and not self:valid(j)) or os.time()>task.untilTime or self.app.auth.generation~=j.gen then
  self.after=nil
  if task.waitPay then say('Платёж не отправлен. Проверьте сделку и повторите /jpay.') end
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
  if j.phase=='pay' then j.sentAt=os.time() end
  if sampSendChat(cmd)==false then self:stop('Команда не отправлена.') end
 elseif j.reply then
  if sampIsDialogActive() then return self:stop('Открыт другой диалог.') end
  local r=j.reply;j.reply=nil
  if j.phase=='paid' and not self.payments:prepare(j) then return self:stop('Сумма изменилась или не записана. Платёж отменён.') end
  if sampSendDialogResponse(unpack(r))==false then self:stop('Не удалось подтвердить отправку. Проверьте чат.')
  elseif j.phase=='revokeDone' then self:stop('Запрошен отзыв визы у '..j.nick..'. Проверьте ответ игры.') end
 end
end
return S
