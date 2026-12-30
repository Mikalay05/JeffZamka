-- Amounts reserved for a buyer are never charged by the deputy shortcut.
local T=require 'JeffZamka.services.TradeParser'
local Menu=require 'JeffZamka.services.FamilyMenu'
local Pay={};Pay.__index=Pay
local say=require('JeffZamka.services.Notices').say
local function fmt(n)
 return (string.format('%.0f',n):reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ',''))
end
function Pay.new(sales)
 return setmetatable({sales=sales,l=sales.ledger},Pay)
end
local function samePlayer(s)
 local id=s.body.player_id
 return id and sampIsPlayerConnected(id) and sampGetPlayerNickname(id)==s.body.player
end
function Pay:watch(j,arg)
 local s=self.l:find()
 if not s or s.body.deputy~=j.me then return say('Выберите свою сделку в /jsales.') end
 if s.pendingPay and s.pendingPay.extra>0 then return say('Сначала проверьте перевод доплаты в /jp.') end
 if arg=='0' then
  self.sales.watching=nil;s.buyer=0;self.l.dirty=true
  self.l:noticeFor(s,'Ожидание покупателя снято')
  return say('Резерв снят. Деньги не перечислялись.')
 end
 local _,_,extra=self.l.balance(s)
 local n=arg=='' and ((s.buyer or 0)>0 and s.buyer or extra) or T.money(arg,false)
 if not n or n<=0 or n>extra or n>2147483647 then return say('Доплата покупателя до '..fmt(extra)..'. Пример: /jbuyer 200кк') end
 -- Reserve first, even if the buyer has left. Do not match a recycled ID.
 self.l.selected=s.body.id
 s.buyer=n;self.l.dirty=true;self.sales.watching=nil
 if not samePlayer(s) then
  self.l:noticeFor(s,'Проверьте ник и ID. Ожидание выключено.')
  return say('ID покупателя изменился. Резерв сохранён. После зачисления: /jproof сумма Ник.')
 end
 self.sales.watching={s=s,gen=j.gen,me=j.me,id=s.body.player_id,nick=s.body.player,n=n,untilTime=os.time()+120}
 self.l:noticeFor(s,'Ожидаю взнос игрока в чате 2 мин.')
 say('Жду '..fmt(n)..' от '..s.body.player..' (2 мин.). Запись только после строки семьи.')
end
function Pay:recordSale(j,s)
 self.sales.watching=nil
 if j.buyerPlan and j.system and j.total>j.system then
  self:watch(j,j.buyerPlan=='all' and '' or tostring(j.buyerPlan))
 end
end
function Pay:active(w)
 local a=self.sales.app.auth
 return a.ok and a.connected and a.roles.org and a.id==w.s.owner and a.generation==w.gen
  and self.l.selected==w.s.body.id and w.s.buyer==w.n and os.time()<w.untilTime
  and sampGetGamestate()==3 and sampIsLocalPlayerSpawned()
end
-- Never charge a buyer more than the outstanding reservation.
function Pay:matchAmount(w,n,more)
 if n<w.n then
  self.review={watch=w,actual=n,more=more or {}}
  w.untilTime=os.time()+300
  return say('Частичный взнос. Получено '..fmt(n)..', ожидалось '..fmt(w.n)..'. Проверьте зачёт в /jm.')
 end
 local used=w.n
 if self.l:addPayment(w.s,used,w.nick,'chat',used) then
  self.sales.watching=nil
  if n>used then
   w.s.payments[#w.s.payments].actual=n
   say('Взнос '..fmt(n)..'. Зачтено '..fmt(used)..'. Вне сделки '..fmt(n-used)..'.')
  end
 end
end
function Pay:resolve(x)
 local r=self.review
 if not r or r~=x.review then return end
 local w=r.watch
 if self.sales.watching~=w or not self:active(w) or not samePlayer(w.s) then
  self.review=nil;return say('Условия изменились. Сверьте чат и сделку в /jp.')
 end
 local n=x.n
 if n and (n<1 or n%1~=0 or n>math.min(w.n,r.actual)) then return say('Укажите сумму в пределах взноса и остатка.') end
 if n then
  if not self.l:addPayment(w.s,n,w.nick,'chat',n) then return end
  w.s.payments[#w.s.payments].actual=r.actual
  if n<r.actual then say('Вне сделки осталось '..fmt(r.actual-n)..'.') end
 end
 self.review=nil
 if r.opened then self.sales.app.window.open[0]=false end
 w.n=w.s.buyer;w.untilTime=os.time()+120
 if w.n<=0 then self.sales.watching=nil
 elseif r.more[1] then
  self:matchAmount(w,table.remove(r.more,1),r.more)
 else say('Осталось от покупателя '..fmt(w.n)..'. Изменить резерв можно в /jp.') end
end
function Pay:buyerEvent(text)
 local w=self.sales.watching
 if not w or not self:active(w) then return end
 local who,id,n=self:parse(text)
 if who~=w.nick or id~=w.id or not n or n<=0 or not samePlayer(w.s) then return end
 local ok,myId=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if not ok or sampGetPlayerNickname(myId)~=w.me then return end
 if self.review and self.review.watch==w then
  self.review.more[#self.review.more+1]=n
  return
 end
 self:matchAmount(w,n)
end
function Pay:parse(text)
 local nick,id,v=text:match('^%[Семья %(Новости%)%]%s+([%w_]+)%[(%d+)%]:%s+Пополнил склад семьи на%s+:CASH:([%d%., ]+)[!]?%s*$')
 if nick then return nick,tonumber(id),T.amount(v) end
end
function Pay:receipt(j,text)
 local who,id,n=self:parse(text)
 if who~=j.me or id~=j.myId or n~=j.amount or not j.submitted then return end
 self.sales:stop()
 local s=j.payment
 if not s then return say('Склад пополнен на '..fmt(n)) end
 if self.l:addPayment(s,n,who,'chat',j.extra) then s.pendingPay=nil end
end
function Pay:proof(j,arg)
 local raw,payer=arg:match('^(%S+)%s+([%w_]+)$')
 local n=T.money(raw,false)
 local s=self.l:find()
 if not s or not payer or not n or s.body.deputy~=j.me then return say('/jproof 200кк Ник_Плательщика после пополнения. Проверьте /jpick.') end
 local pending=s.pendingPay
 if pending and (n~=pending.amount or payer~=j.me) then return say('Сначала проверьте свой последний перевод: '..fmt(pending.amount)) end
 local _,share,extra=self.l.balance(s)
 if not pending and payer:lower()~=s.body.player:lower() and n>share+extra-(s.buyer or 0) then
  return say('Часть доплаты ожидается от покупателя. Для отмены резерва: /jbuyer 0')
 end
 local buyer=payer:lower()==s.body.player:lower()
 local actual=n
 if buyer then
  if self.review and self.review.watch.s==s then return say('Сначала проверьте частичный взнос в /jm.') end
  local limit=(s.buyer or 0)>0 and math.min(extra,s.buyer) or extra
  if limit<=0 then return say('Доплата уже внесена.') end
  n=math.min(n,limit)
 end
 if self.l:addPayment(s,n,payer,'manual',pending and pending.extra) then
  s.pendingPay=nil
  if buyer then
   self.sales.watching=nil
   if actual>n then
    s.payments[#s.payments].actual=actual
    say('Зачтено '..fmt(n)..'. Вне сделки '..fmt(actual-n)..'.')
   end
  end
 end
end
function Pay:unlock(j,arg)
 local s=self.l:find()
 if not s or not s.pendingPay or s.body.deputy~=j.me then return say('Нет неподтверждённого перевода.') end
 if arg~=s.body.id:sub(1,8) then return say('Только если перевода НЕ было: /junlock '..s.body.id:sub(1,8)) end
 s.pendingPay=nil;self.l.dirty=true;self.l:noticeFor(s,'Блокировка снята')
 say('Блокировка снята. Повторный перевод не запущен.')
end
function Pay:begin(j,key,arg)
 local n=T.money(arg,false)
 local s
 if key~='famdep' then
  s=self.l:find()
  if not s or s.body.deputy~=j.me then return say('Сначала выберите свою сделку в /jsales.') end
  if s.pendingPay then return say('Перевод уже отправлялся. Проверьте чат. /jp - расчёт по сделке.') end
  local left,share,extra=self.l.balance(s)
  local available=extra-(s.buyer or 0)
  if left<=0 then return say('Платёж не требуется.') end
  if key=='jextra' then
   if arg=='' then n=available end
   if not n or n<=0 or n>available then return say('Доступная доплата: '..fmt(available)) end
   j.extra=n
  else
   if arg=='' then n=share end
   if n==0 then return say('Ваша доля внесена. /jbuyer - платит игрок, /jextra - доплатить самому.') end
   if n and n>share+available then return say('Ваш остаток с учётом резерва: '..fmt(share+available)) end
   if n then j.extra=math.max(0,n-share) end
  end
 end
 if not n or n<=0 or n>2147483647 then return say('Укажите сумму до 2147483647 полностью или с кк.') end
 j.payment=s;j.amount=n
 if s then self.l:noticeFor(s,'Вношу '..fmt(n)..'   /jcancel - отмена') end
 if self.sales.after then self.sales.after.manualStarted=true end
 say('Пополнение '..fmt(n)..'. Открываю /fammenu. /jcancel - остановить.')
 self.sales:command(j,'pay','/fammenu')
 j.deadline=os.time()+20
end
function Pay:tickMenu(j)
 if not j.sentAt then return end
 if j.menuReady and not sampIsChatInputActive() and not sampIsDialogActive() and not j.clicked then
  if Menu.click(j) then j.clickedAt=os.time() end
 end
 if not j.hinted and os.time()-(j.clickedAt or j.sentAt)>=4 then
  j.hinted=true
  say('Если меню открыто, нажмите «Пополнить». Сумма будет отправлена автоматически.')
 end
end
function Pay:prepare(j)
 if not j.payment then j.submitted=true;return true end
 local s=j.payment
 local _,share,extra=self.l.balance(s)
 if self.l:find()~=s or j.amount-j.extra>share or j.extra>extra-(s.buyer or 0) then return false end
 if not self.l:lockPayment(s,j.amount,j.extra) then return false end
 j.submitted=true
 return true
end
function Pay:tick()
 local sales=self.sales
 local w=sales.watching
 if w and not self:active(w) then
  sales.watching=nil
  if self.l.selected==w.s.body.id and w.s.buyer>0 and w.s.owner==sales.app.auth.id then
   self.l:noticeFor(w.s,'Резерв сохранён. /jbuyer - снова ждать')
  end
 end
 if self.review then
  local app=sales.app;local win=app.window
  if self.review.watch~=sales.watching then self.review=nil
  elseif not self.review.shown and not sales.job and not sales.after and not sales.d.job and not win.panel.open[0]
    and not sampIsDialogActive() and not sampIsChatInputActive() and not (isPauseMenuActive and isPauseMenuActive())
    and not (app.desk and app.desk.side[0]) and not (app.terms and app.terms.locked) then
   self.review.opened=not win.open[0];self.review.shown=true;win.open[0]=true
  end
 end
 if not self.keyError then
  local ok,err=pcall(self.shortcut,self)
  if not ok then
   self.keyError=true
   self.sales.app.debug:error('Payments','Клавиша отключена. Доступно /jpay',err)
  end
 end
end
function Pay:shortcut()
 local sales=self.sales
 local n=self.l.notice
 if not n or n.expires<=os.time() then self.l.notice=nil;self.keyDown=nil;self.keyNotice=nil;return end
 if type(isKeyDown)~='function' or n.share<=0 then return end
 local desk=self.sales.app.desk;if desk and desk.side and desk.side[0] then self.keyDown=nil;self.keyNotice=nil;return end
 local down=isKeyDown(0x12) and isKeyDown(0x50)
 local pressed=down and self.keyDown==false and self.keyNotice==n
 self.keyDown=not not down;self.keyNotice=n
 if not pressed or n.sale.pendingPay or sales.job or sales.d.job or sales.d.details.pending then return end
 if n.owner~=sales.app.auth.id or not sales.app.auth.connected or self.l:find()~=n.sale or sales.app.window.open[0] or
  (sales.app.window.panel and sales.app.window.panel.open[0]) or sampIsChatInputActive() or sampIsDialogActive() then return end
 if type(isPauseMenuActive)=='function' and isPauseMenuActive() then return end
 local ok,clock=pcall(require,'JeffZamka.services.ActivityClock')
 if ok and clock.afk(3600) then return end
 sales:start('jpay','')
end
return Pay
