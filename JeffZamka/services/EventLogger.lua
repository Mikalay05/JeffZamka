local U=require 'JeffZamka.core.Util'
local InviteDetails=require 'JeffZamka.services.InviteDetails'
local EventLogger={};EventLogger.__index=EventLogger
function EventLogger.new(queue,debug) return setmetatable({queue=queue,debug=debug,details=InviteDetails.new(queue,debug)},EventLogger) end
local function orgCashOut(line)
 local s=line:gsub('^%[Организация%]%s*','')
 local who,rest=s:match('^([A-Za-z0-9_]+)%[%d+%]:?%s+(.+)$')
 if not who then who,rest=s:match('^([A-Za-z0-9_]+):?%s+(.+)$') end
 if not who then return false end
 local body=rest:match('^[Сс]нял%s+(.+)$') or rest:match('^[Вв]зял%s+(.+)$')
 if not body then return false end
 body=body:gsub('[!.]$','')
 if body:match('^с%s+организации%s+:CASH:%d[%d%., ]*$') then return true end
 for _,place in ipairs({'сч[её]та','склада'}) do
  local org='со%s+'..place..' организации'
  local cash=':CASH:%d[%d%., ]*'
  if body:match('^'..cash..'%s+'..org..'$') or body:match('^'..org..'%s+'..cash..'$')
   or body:match('^'..org..'%s+на сумму%s+'..cash..'$') then return true end
 end
 return false
end
function EventLogger.classify(s)
 if s:match('^%[День донорства%]%s+%[%d+%]%s+[^%[%]:]+%s+[A-Za-z0-9_]+%s+запустил[а]? День донорства%.?$') then return 'donor_start' end
 if s:find(':CASH:',1,true) and orgCashOut(s) then return 'org_withdrawal' end
    if s:match('^%[Семья %(Новости%)%]%s+[A-Za-z0-9_]+%[%d+%]:%s+Пополнил склад семьи на%s+:CASH:[%d%.,%s]+$') then return 'deposit' end
    if s:match('^%[Семья %(Новости%)%]%s+[A-Za-z0-9_]+%[%d+%]:%s+Взял%s+:CASH:[%d%.,%s]+%s+со склада семьи!$') then return 'withdrawal' end
    if s:match('^%[Семья %(Новости%)%]%s+[A-Za-z0-9_]+%[%d+%]:%s+пригласил в семью нового члена:%s+[A-Za-z0-9_]+%[%d+%]!$') then return 'family_invite' end
    if s:match('^[A-Za-z0-9_]+%s+пополнил сч[её]т организации на%s+:CASH:[%d%.,%s]+!?$') then return 'org_deposit' end
    if s:match('^%[Организация%]%s+[A-Za-z0-9_]+%s+выгнал%s+[A-Za-z0-9_]+%s+из организации%.%s*Причина:%s*.+$') then return 'dismissal' end
    if s:match('^Приветствуем нового члена нашей организации%s+[A-Za-z0-9_]+,%s*которого пригласил:%s*[A-Za-z0-9_]+%[%d+%]%.$') then return 'joined' end
    if s:match('^%[Важно%]%s*[A-Za-z0-9_]+%[%d+%]%s+покинул организацию по собственному желанию!$') then return 'left' end
    if s:match('^%[Информация%]%s*Игрок%s+[A-Za-z0-9_]+%(%d+%)%s+принял покупку ранга за%s+:CASH:[%d%.,%s]+%.$') then return 'purchase' end
    if s:match('^Вы повысили игрока%s+[A-Za-z0-9_]+%s+до%s+%d+%s+ранга$') then return 'promoted' end
    if s:match('^Вы понизили игрока%s+[A-Za-z0-9_]+%s+до%s+%d+%s+ранга$') then return 'demoted' end
    if s:match('^Вы дали выговор игроку%s+[A-Za-z0-9_]+%s+с причиной%s+.+$') then return 'reprimand' end
    if s:match('^Вы сняли выговор игроку%s+[A-Za-z0-9_]+$') then return 'reprimand_removed' end
    if s:match('^%[R%]%s+%[%d+%]%s+.+%s+заглушил%(а%) игрока%s+[A-Za-z0-9_]+%s+на%s+.+Причина:%s*.+$') or s:match('^%[R%]%s+%[%d+%]%s+.+%s+заглушил игрока%s+[A-Za-z0-9_]+%s+на%s+.+Причина:%s*.+$') then return 'mute' end
    if s:match('^%[R%]%s+%[%d+%]%s+.+%s+разглушил игрока%s+[A-Za-z0-9_]+%.$') then return 'unmute' end
    if s:match('^%[Информация%]%s*Вы выдали разрешение на поездки в Vice City%s+[A-Za-z0-9_]+!$') then return 'visa' end
end

function EventLogger:onMessage(color,text)
 if type(text)~='string' then return end
 local s=U.clean(text):gsub(':[Cc][Aa][Ss][Hh]:',':CASH:')
 if s:find('[Семья (Новости)]',1,true)==1 then
  s=s:gsub('[%s\160]+',' '):gsub(' +%[([0-9]+)%]', '[%1]'):gsub('%] +:',']:'):gsub(' +$','')
  if s:find('пригласил в семью нового члена',1,true) then s=s:gsub('%]%s*[!.]*$',']!') end
 end
 if self.details.pending then
  local ok,err=pcall(self.details.onMessage,self.details,s);if not ok then self.debug:error('InviteDetails.onMessage','Ошибка',err) end
 end
 local kind=EventLogger.classify(s)
 -- Диагностика только системных семейных новостей, без обычного чата.
 if s:match('^%[Семья %(Новости%)%]') then
  self.debug:trace('FamilyDiagnostic','RAW',s)
  self.debug:trace('FamilyDiagnostic','CLASSIFY',kind or 'NOT_RECOGNIZED')
  local a=self.queue.auth
  self.debug:trace('FamilyDiagnostic','SESSION', 'id='..tostring(a.id)..' ok='..tostring(a.ok)..' canLog='..tostring(a.canLog)..' connected='..tostring(a.connected))
 end
 if not kind then return end
 local roles=self.queue.auth.roles
 local family=kind=='family_invite' or kind=='deposit' or kind=='withdrawal'
 if roles and ((family and not roles.family) or (not family and not roles.org)) then return end
 self.debug:trace('EventLogger.onMessage','Распознано событие',kind)
 local item=U.stamp(s)
 if kind=='family_invite' then self.debug:trace('FamilyDiagnostic','EVENT_ID',item.event_id) end
 if kind=='family_invite' and self.queue.auth.ok and self.queue.auth.canLog then
  local ok,err=pcall(self.details.prepare,self.details,item,s)
  if not ok then self.debug:error('InviteDetails.prepare','Ошибка',err) end
 end
 local follow=item._follow;item._follow=nil
 self.queue:append(item)
 if follow then self.queue:append(follow) end
 if kind=='family_invite' then self.debug:trace('FamilyDiagnostic','QUEUE_SIZE',#self.queue.items) end
end
return EventLogger
