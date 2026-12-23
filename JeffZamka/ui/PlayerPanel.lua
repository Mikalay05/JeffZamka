-- This window edits local fields only. Resolve IDs and run actions on game ticks.
local ffi=require 'ffi'
local imgui=require 'mimgui'
local U=require 'JeffZamka.core.Util'
local T=require 'JeffZamka.services.TradeParser'
local Probe=require 'JeffZamka.services.CardProbe'
local Panel={};Panel.__index=Panel
local function say(s) sampAddChatMessage('[Jeff] '..s,0x80EFD5) end
local function buffer(n,s)
 local b=imgui.new.char[n]()
 if s then ffi.copy(b,s,math.min(n-1,#s)) end
 return b
end
local function set(b,s)
 ffi.fill(b,ffi.sizeof(b),0)
 if s then ffi.copy(b,s,math.min(#s,ffi.sizeof(b)-1)) end
end
local function value(b) return U.trim(ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')) end
local function number(b)
 local s=value(b)
 if s:match('^%d+$') then return tonumber(s) end
end
local function money(n)
 return (string.format('%.0f',n):reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ',''))
end
local function amount(b,short)
 local v=value(b):gsub(U.utf('к'),'k'):gsub(U.utf('К'),'k'):gsub(' ','')
 return T.money(v,short)
end
local function label(s) imgui.TextUnformatted(U.utf(s)) end
local function btn(s,w) return imgui.Button(U.utf(s),imgui.ImVec2(w or -1,30)) end
local function field(s,b,w)
 label(s);imgui.SameLine();imgui.PushItemWidth(w)
 local flags=s=='ID' and imgui.InputTextFlags and imgui.InputTextFlags.AutoSelectAll or 0
 local changed=imgui.InputText(U.utf('##'..s),b,ffi.sizeof(b),flags)
 imgui.PopItemWidth()
 return changed
end
local function session(app)
 local a=app.auth
 return a.ok and a.connected and (a.roles.org or a.roles.family) and sampGetGamestate()==3 and sampIsLocalPlayerSpawned()
end
local function identity(id)
 if not id or id<0 or id>1003 or not sampIsPlayerConnected(id) then return end
 local ok,mine=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if not ok or id==mine then return end
 local nick=sampGetPlayerNickname(id)
 if nick and nick~='' then return nick end
end
function Panel.new(app)
 local p=setmetatable({app=app,probe=Probe.new(app),open=imgui.new.bool(false),
  id=buffer(7),rank=buffer(4),days=buffer(6),price=buffer(24),part=buffer(24),split=buffer(24),
  frank=buffer(4),vault=imgui.new.bool(false),pays=imgui.new.bool(false)},Panel)
 p:reset()
 return p
end
function Panel:fields()
 set(self.rank,'2');set(self.days,'30');set(self.price)
 set(self.frank);set(self.part);set(self.split)
 self.vault[0]=false;self.pays[0]=false
 self.status=nil;self.confirm=nil;self.more=false
end
function Panel:reset()
 self.probe:drop()
 self.open[0]=false;set(self.id);self.nick=nil;self.bound=nil;self.deferred=nil
 self.sale=nil;self.tab='player';self.receipt=nil;self:fields()
end
function Panel:remember(s)
 self:reset()
 set(self.id,tostring(s.body.player_id))
 self.tab=self.app.ledger.balance(s)>0 and 'pay' or 'player'
 if self.tab=='pay' then self.receipt=s.body.id end
end
function Panel:show(arg,pay)
 if not session(self.app) then return say('Нужна авторизация зама организации или семьи.') end
 if self.deferred then return say('Завершаю предыдущий запрос.') end
 local v=U.trim(arg)
 if v~='' then
  if not v:match('^%d+$') or tonumber(v)>1003 then return say('Укажите ID от 0 до 1003. Пример: /jp 153') end
  if tonumber(v)~=number(self.id) then self:reset();set(self.id,v) end
  self.tab='player';self.receipt=nil
 end
 if pay then
  local s=self.app.ledger:find()
  if not s or not s.body.player_id then return say('Сначала выберите сделку.') end
  self:remember(s);self.tab='pay';self.receipt=s.body.id
 end
 if not self.app.auth.roles.org then self.tab='family';self.receipt=nil end
 self.app.window.open[0]=false
 self.confirm=nil;self.status=nil;self.open[0]=true;self.focus=v=='' and self.tab~='pay'
 self:resolve()
end
function Panel:hotkey()
 if type(isKeyDown)~='function' then return end
 local down=isKeyDown(0x12) and isKeyDown(0x4A)
 local edge=down and self.held==false
 self.held=not not down
 if not edge or sampIsChatInputActive() or sampIsDialogActive() or self.app.window.open[0] then return end
 if type(isPauseMenuActive)=='function' and isPauseMenuActive() then return end
 if not session(self.app) then return end
 local ok,clock=pcall(require,'JeffZamka.services.ActivityClock')
 if ok and clock.afk(3600) then return end
 if self.open[0] then self.open[0]=false;return end
 self:show('')
end
function Panel:resolve()
 if not self.open[0] then return end
 if not session(self.app) then return self:reset() end
 local id=number(self.id)
 local nick=identity(id)
 local s=self.app.ledger:find()
 if self.receipt and s and self.receipt==s.body.id and self.tab=='pay' and s.body.player_id==id and nick~=s.body.player then nick=nil end
 if self.bound~=id or self.nick~=nick then
  self:fields();self.bound=id;self.nick=nick
 end
 if not s or s.body.player_id~=id or (nick and s.body.player~=nick) then s=nil end
 if self.sale~=s then self.confirm=nil;set(self.split) end
 self.sale=s
 if not s and self.tab=='pay' then self.tab='player';self.receipt=nil end
 if not self.app.auth.roles.org then self.tab='family';self.sale=nil
 elseif self.tab=='family' and not self.app.auth.roles.family then self.tab='player' end
 self.checkAt=Probe.now()+1500;self.dirtyId=nil
 self.probe:bind(id,nick,self.tab,self.refresh)
 self.refresh=nil
end
function Panel:update()
 if self.deferred then
  local r=self.deferred
  if Probe.now()>=r.untilTime then self.deferred=nil;return say('Повторите действие. Истекло время проверки.') end
  if not self.app.dialogs.job then self.deferred=nil;self:run(r) end
 end
 if not self.open[0] then self.probe:drop();return end
 if not self.app.auth.connected then return self:reset() end
 if self.dirtyId or self.refresh or Probe.now()>=(self.checkAt or 0) then self:resolve() end
 self.probe:tick()
end
function Panel:tint(s,k) self.app.window.theme:text(U.utf(s),k) end
function Panel:request(key,arg,plan,confirm,pay)
 local r={id=self.bound,nick=self.nick,gen=self.app.auth.generation,key=key,arg=arg or '',plan=plan,
  sale=pay and self.sale.body.id or nil,confirm=confirm}
 if pay then
  r.snapshot=self.app.ledger.balance(self.sale)
  r.reserved=self.sale.buyer or 0
 end
 self.status=nil
 if confirm then self.confirm=r else self:send(r) end
end
function Panel:send(r)
 self.open[0]=false;self.confirm=nil
 self.app:push('playerAction',r)
end
function Panel:run(r)
 local app=self.app
 self.probe:drop()
 if app.dialogs.job and app.dialogs.job.probe then
  r.untilTime=Probe.now()+3000;self.deferred=r;return
 end
 if not session(app) or app.auth.generation~=r.gen then return say('Сеанс изменился. Действие отменено.') end
 if r.sale then
  local s=app.ledger:find()
  if not s or s.body.id~=r.sale or s.body.player_id~=r.id then return say('Выбранная сделка изменилась.') end
  if r.snapshot and (r.snapshot~=app.ledger.balance(s) or r.reserved~=(s.buyer or 0)) then
   return say('Расчёт изменился. Заново проверьте сделку.')
  end
  if r.expected then
   local _,share,extra=app.ledger.balance(s)
   local now=r.key=='jpay' and share or extra-(s.buyer or 0)
   if now~=r.expected then return say('Остаток изменился. Сверьте сумму в /jp.') end
  end
 elseif not r.nick or identity(r.id)~=r.nick then return say('Ник или ID изменился. Действие отменено.') end
 if r.key=='faminvite' or r.key=='setfrank' then return app.family:start(r) end
 if not app.auth.roles.org then return say('Нужны права организации.') end
 if r.key=='jmember' then return app.dialogs:member(tostring(r.id)) end
 if r.key=='jid' then
  if not app.auth.canLog or app.sales.job or app.dialogs.job or sampIsDialogActive() then return say('Нет доступа или меню занято.') end
  return app.logger.details:test(tostring(r.id))
 end
 return app.sales:start(r.key,r.arg,r.plan)
end
function Panel:trade(key)
 local id=self.bound
 local rank,days,total=number(self.rank),number(self.days),amount(self.price,true)
 if key~='jrenew' and (not rank or rank<1 or rank>10) then self.status='Укажите ранг от 1 до 10.';return end
 if not days or days<1 or days>3660 then self.status='Укажите число дней.';return end
 if not total then self.status='Введите цену, например 350 или 350000000.';return end
 local plan
 if self.pays[0] then
  plan=value(self.part)=='' and 'all' or amount(self.part,false)
  if not plan or (plan~='all' and (plan>total or plan>2147483647)) then
   self.status='Проверьте сумму покупателя. Пример: 200кк.';return
  end
 end
 local arg=key=='jrenew' and (id..' '..days..' '..total) or (id..' '..rank..' '..total..' '..days)
 self:request(key,arg,plan)
end
function Panel:actions()
 if not self.nick then
  self:tint(value(self.id)=='' and 'Введите ID игрока, чтобы увидеть действия.' or 'Игрок недоступен. Нужен ID другого игрока.','muted')
  return
 end
 local id=tostring(self.bound)
 self:tint('УСЛОВИЯ СДЕЛКИ','accent')
 field('Ранг',self.rank,47);imgui.SameLine();field('Дней',self.days,62);imgui.SameLine();field('Цена',self.price,146)
 local total=amount(self.price,true)
 self:tint(total and ('Итого   '..money(total)..'   |   за весь срок') or 'Цена за весь срок. 350 = 350 000 000, 100к = 100 000.','muted')
 imgui.Checkbox(U.utf('Покупатель сам внесёт доплату на склад'),self.pays)
 if self.pays[0] then
  field('Его часть',self.part,124);imgui.SameLine();self:tint('Пусто = вся доплата','muted')
  self:tint('Укажите полную сумму или 200кк. Лимит проверит игра.','muted')
 end
 if btn('Продать с тегом',211) then self:trade('sr') end
 imgui.SameLine();if btn('Сдать в аренду',211) then self:trade('jrent') end
 imgui.SameLine();if btn('Карточка /members',211) then self:request('jmember') end
 if btn('Продлить за плату',211) then self:trade('jrenew') end
 imgui.SameLine();if btn('Продлить по скидке',211) then self:request('jdiscount',id) end
 imgui.SameLine();if btn('Напомнить про /offer',211) then self:request('joffer',id) end
 imgui.Separator()
 local cfg=self.app.window.settings
 imgui.Checkbox(U.utf('После выдачи визы внести 10 000 000 на склад'),self.vault)
 if btn('Бесплатный ранг '..(cfg.freeRank or 2),211) then
  if cfg.noFree then self.status='Бесплатный приём отключён. /togglefreerank'
  else self:request('freeinv',id,nil,'Принять и выдать ранг '..(cfg.freeRank or 2)..'?') end
 end
 imgui.SameLine()
 if btn('Выдать визу',211) then self:request('svc',id..(self.vault[0] and ' 1' or ' 0'),nil,self.vault[0] and 'Выдать визу и внести 10 000 000?' or 'Выдать визу без пополнения?') end
 imgui.SameLine();if btn(self.more and 'Скрыть' or 'Другие действия',211) then self.more=not self.more end
 if self.more then
  if btn('Перевыдать ранг',233) then
   local k=number(self.rank)
   if not k or k<1 or k>6 then self.status='Для перевыдачи укажите ранг 1-6.'
   else self:request('rrank',id..' '..k,nil,'Уволить и заново принять на ранг '..k..'?') end
  end
  imgui.SameLine();if btn('Отозвать визу',233) then self:request('collect_vize',id,nil,'Открыть отзыв визы?') end
  if btn('Уволить по покупке',233) then self:request('uninvsr',id,nil,'Уволить по причине покупки ранга?') end
  imgui.SameLine();if btn('Уволить по аренде',233) then self:request('uninvrent',id,nil,'Уволить по причине аренды?') end
 end
end
function Panel:payButton(key,title,n)
 if btn(title..'   '..money(n)) then
  self:send({id=self.bound,nick=self.nick,gen=self.app.auth.generation,key=key,arg='',sale=self.sale.body.id,expected=n})
 end
end
function Panel:payments()
 local s=self.sale
 if not s then return end
 local b=s.body
 local left,share,extra=self.app.ledger.balance(s)
 local buyer=s.buyer or 0
 self:tint('СДЕЛКА  #'..b.id:sub(1,8)..'   /   '..b.player,'accent')
 label('Цена    '..money(b.agreed)..'      По системе    '..money(b.system_paid))
 imgui.Spacing()
 self:tint('Осталось на склад    '..money(left),left>0 and 'warning' or 'positive')
 label('Ваш взнос    '..money(share)..'      Доплата    '..money(extra))
 imgui.Separator()
 if (self.app.sales.job and self.app.sales.job.payment==s) or
    (self.app.sales.after and self.app.sales.after.waitPay and self.app.sales.after.sale==s) then
  self:tint('Пополнение уже запущено. Дождитесь ответа игры.','warning')
  return
 end
 if s.pendingPay then
  self:tint('Сверьте в игровом чате перевод '..money(s.pendingPay.amount),'warning')
  if btn('Перевод прошёл. Сделать снимок') then
   self:request('jproof',s.pendingPay.amount..' '..b.deputy,nil,'Записать вручную подтверждённый перевод?',true)
  end
  if btn('Деньги не списаны. Снять блокировку') then
   self:request('junlock',b.id:sub(1,8),nil,'Проверили чат и баланс? Перевода точно не было?',true)
  end
  return
 end
 if left>0 then
  if share>0 then self:payButton('jpay','Внести свой взнос',share) end
  if extra>0 then
   imgui.Spacing();self:tint('КТО ВНОСИТ ДОПЛАТУ','accent')
   if buyer>0 then
    local w=self.app.sales.watching
    self:tint((w and w.s==s and 'Ожидаю от игрока    ' or 'За игроком закреплено    ')..money(buyer),'warning')
   end
   field('Сумма',self.split,135);imgui.SameLine();self:tint(buyer>0 and 'Пусто = по расчёту' or 'Пусто = вся доплата','muted')
   self:tint('Введите 200кк или 200000000. Без суффикса - полная сумма.','muted')
   local v=value(self.split)
   local x=v=='' and (buyer>0 and buyer or extra) or amount(self.split,false)
   if btn('Внесёт покупатель',233) then
    if not x or x>extra then self.status='Сумма превышает доплату или не распознана.'
    else self:request('jbuyer',tostring(x),nil,nil,true) end
   end
   imgui.SameLine()
   if btn('Игрок уже внёс',233) then
    if v=='' and buyer>0 then x=buyer end
    if not x or x>extra then self.status='Проверьте сумму.'
    else self:request('jproof',x..' '..b.player,nil,'Зачесть вручную '..money(x)..' от игрока?',true) end
   end
   if buyer>0 and btn('Отменить ожидание и снять резерв') then self:request('jbuyer','0',nil,nil,true) end
   if extra>buyer then
    local myPart=extra-buyer
    if v~='' and x and x<=myPart then myPart=x end
    if btn('Доплатить самому   '..money(myPart)) then
     if v~='' and (not x or x>extra-buyer) then self.status='Сумма превышает доступную доплату.'
     else self:request('jextra',tostring(myPart),nil,'Списать с вас '..money(myPart)..' на склад?',true) end
    end
   end
  end
  if btn('Показать напоминание') then self:request('jdue','',nil,nil,true) end
 else self:tint('Все взносы учтены','positive') end
 imgui.Separator()
 for i,p in ipairs(s.payments) do
  label(i..'    '..p.body.payer..'    +'..money(p.body.amount)..'    '..(p.url and 'ссылка в БД' or p.file and 'снимок на ПК' or 'нет ссылки'))
 end
end
local stateText={wait='ожидание',reading='проверяю...',timeout='нет ответа',off='отключено',error='ошибка чтения',busy='занято',interrupted='прервано'}
function Panel:header(v)
 self:tint('ID','muted')
 imgui.SameLine()
 if self.focus and imgui.SetKeyboardFocusHere then imgui.SetKeyboardFocusHere();self.focus=false end
 imgui.PushItemWidth(72)
 local edit=imgui.InputText('##JeffPlayerID',self.id,ffi.sizeof(self.id),imgui.InputTextFlags and imgui.InputTextFlags.AutoSelectAll or 0)
 imgui.PopItemWidth()
 if edit then
  self.nick=nil;self.bound=nil;self.sale=nil;self.confirm=nil;self.status=nil;self.receipt=nil
  if self.tab=='pay' then self.tab='player' end
  self.dirtyId=true;v=nil
 end
 imgui.SameLine(125)
 if imgui.SetWindowFontScale then imgui.SetWindowFontScale(1.27) end
 local name=self.nick or (self.sale and self.sale.body.player) or 'Выберите игрока'
 self:tint(name,self.nick and 'positive' or 'muted')
 if imgui.SetWindowFontScale then imgui.SetWindowFontScale(1.0) end
 if not v then return end
 imgui.SameLine(438)
 self:tint('Уровень   '..(v.level or stateText[v.lvl] or '-'),v.level and 'accent' or 'muted')
 if self.app.auth.roles.org then
  local r=v.member
  if r then
   self:tint('['..(r.rankNumber or '-')..'] '..r.rankName,'accent')
   imgui.SameLine(267)
   self:tint(r.days and ('Осталось '..r.days..' дн.') or 'Срок не указан',r.days and r.days<=3 and 'warning' or 'text')
   imgui.SameLine(455);self:tint('Тег   '..(r.tag or 'нет'),r.tag and 'positive' or 'muted')
   self:tint('Выговоры   '..(r.warningsText~='' and r.warningsText or '-')..'       Задания   '..(r.tasks or '-')..'       Страница   '..r.page,'muted')
  else
   self:tint(v.org=='absent' and 'Игрок не в сети или отсутствует в организации' or ('Состав Jefferson    '..(stateText[v.org] or '-')),'muted')
  end
 end
end
function Panel:familyPage()
 if not self.nick then return self:tint('Введите ID игрока для приглашения или смены ранга.','muted') end
 local id=tostring(self.bound)
 self:tint('СОСТАВ СЕМЬИ','accent')
 if btn('Пригласить в семью',260) then self:request('faminvite',id,nil,'Пригласить '..self.nick..' в семью?') end
 imgui.Spacing();imgui.Separator();imgui.Spacing()
 field('Новый ранг семьи',self.frank,76);imgui.SameLine()
 if btn('Установить ранг',213) then
  local n=number(self.frank)
  if not n or n<1 or n>99 then self.status='Введите номер ранга от 1 до 99.'
  else self:request('setfrank',tostring(n),nil,'Выдать '..self.nick..' ранг '..n..' и объявить в /fam?') end
 end
 self:tint('Сообщение в /fam уйдёт только после ответа [Family Rank].','muted')
end
local historyNames={employment_history='Трудовая',family_invite='Инвайты семьи',family_cashflow='Склад семьи'}
function Panel:history(v)
 if not v then return end
 local h=self.probe.history
 imgui.Spacing();imgui.Separator()
 self:tint('ИСТОРИЯ   /   '..v.nick,'accent')
 imgui.SameLine(330);self:tint('Дни, МСК','muted')
 for _,n in ipairs({7,30,365}) do
  imgui.SameLine()
  if self.app.window:tab(tostring(n)..'##histDays',n,v.days,62) and n~=v.days then
   h:period(n);v.manualLogs=true
  end
 end
 if not v.key then self:tint('Нет доступа к журналам.','muted');return end
 for i,key in ipairs(v.keys) do
  if i>1 then imgui.SameLine() end
  if self.app.window:tab(historyNames[key],key,v.key,145) then h:select(key);v.manualLogs=true end
 end
 if not self.app.window.settings.cardLogs and self.app.window.settings.cardLogs~=nil and not v.manualLogs then
  imgui.SameLine();if btn('Загрузить',125) then v.manualLogs=true end;return
 end
 local p=v.pages[v.key]
 if not p or p.loading or not p.rows then self:tint('Загрузка...','muted');return end
 imgui.SameLine();if btn('Обновить##history',130) then h:move(0) end
 if p.error then self:tint(p.error,'warning');return end
 if #p.rows==0 then self:tint(p.count==0 and 'За этот период записей нет.' or 'На этой странице нет точных совпадений.','muted') end
 for i=p.index,math.min(#p.rows,p.index+2) do
  local r=p.rows[i]
  self:tint(r.stamp,'muted');imgui.SameLine(162)
  self.app.window.theme:text(r.title,r.color)
  if r.sub~='' then imgui.SameLine(410);imgui.TextUnformatted(r.sub) end
 end
 if p.index>1 or p.offset>0 then
  if btn('< Назад##history',125) then h:move(-1) end
  imgui.SameLine()
 end
 if p.index+2<#p.rows or p.offset+15<p.count then
  if btn('Далее >##history',125) then h:move(1) end
 end
end
function Panel:content()
 local v=self.probe.v
 if not v or v.nick~=self.nick or v.id~=self.bound or v.gen~=self.app.auth.generation then v=nil end
 self:header(v)
 if self.confirm then
  imgui.Separator()
  if self.confirm.sale then label('Сделка #'..self.confirm.sale:sub(1,8)..'   '..(self.sale and self.sale.body.player or '')) end
  self:tint(self.confirm.confirm,'warning')
  if btn('Подтвердить',233) then self:send(self.confirm) end
  imgui.SameLine();if btn('Назад',233) then self.confirm=nil end
  return
 end
 local a=self.app.auth
 local first=true
 local function tab(s,id)
  if not first then imgui.SameLine() end
  first=false
  if self.app.window:tab(s,id,self.tab,147) then
   self.tab=id;self.status=nil;self.checkAt=0
   if id~='pay' then
    self.receipt=nil;self.probe.history:select(id=='family' and 'family_invite' or 'employment_history')
   end
  end
 end
 if a.roles.org then tab('Больница','player') end
 if a.roles.family then tab('Семья','family') end
 if self.sale and a.roles.org then tab('Расчёт','pay') end
 if self.nick and self.tab~='pay' then
  imgui.SameLine()
  if btn('Обновить данные',167) then self.refresh=true end
 end
 imgui.Separator()
 if self.status then self:tint(self.status,'warning') end
 if self.tab=='pay' and a.roles.org then self:payments()
 elseif self.tab=='family' and a.roles.family then self:familyPage()
 elseif a.roles.org then self:actions() end
 if self.nick and self.tab~='pay' then self:history(v) end
 if self.app.sales.job or self.app.sales.after or self.app.sales.watching or (self.app.family and self.app.family.task) then
  if btn('Остановить автоматизацию') then self.open[0]=false;self.app:push('stopSales') end
 end
end
function Panel:draw()
 local theme=self.app.window.theme
 local colors=theme:push()
 local x,y=getScreenResolution()
 imgui.SetNextWindowSize(imgui.ImVec2(math.min(712,x-24),math.min(666,y-40)),imgui.Cond.FirstUseEver)
 local visible=imgui.Begin(U.utf('JEFF    /    Игрок##JeffPlayer154'),self.open,imgui.WindowFlags.HorizontalScrollbar or 0)
 local ok,err=true,nil
 if visible then ok,err=pcall(self.content,self) end
 imgui.End();theme:pop(colors)
 if not ok then self.open[0]=false;self.app.debug:error('PlayerPanel','Ошибка окна',err) end
end
return Panel
