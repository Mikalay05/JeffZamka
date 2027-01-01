-- This window edits local fields only. Resolve IDs and run actions on game ticks.
local ffi=require 'ffi'
local imgui=require 'mimgui'
local U=require 'JeffZamka.core.Util'
local T=require 'JeffZamka.services.TradeParser'
local Probe=require 'JeffZamka.services.CardProbe'
local V=require 'JeffZamka.ui.Views'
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
 local flags=(s=='ID' or s=='Ранг' or s=='Дней' or s=='Цена' or s=='Прошлый ранг') and imgui.InputTextFlags and imgui.InputTextFlags.AutoSelectAll or 0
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
function Panel.new(app,settings)
 local p=setmetatable({app=app,prefs=settings,probe=Probe.new(app),open=imgui.new.bool(false),
  id=buffer(7),rank=buffer(4),days=buffer(6),price=buffer(24),part=buffer(24),split=buffer(24),
  frank=buffer(4),familyPrice=buffer(24),vault=imgui.new.bool(false),explain=imgui.new.bool(true),pays=imgui.new.bool(false)},Panel)
 p:reset()
 return p
end
function Panel:fields()
 self.prev=buffer(4);self.cause=nil;self.why=buffer(242);self.restore=imgui.new.bool(false);self.upgrade=imgui.new.bool(false);self.mode=nil;self.scope='sale'
 self.dayTier=nil;self.discountOnly=false;self.showHistory=false
 self.renewDays=buffer(6,'30');self.renewPrice=buffer(24)
 self.priceKey=nil;self.seenRank=nil;self.hadRules=false;self.referencePrice=nil;self.priceEdited=false
 set(self.rank,'2');set(self.days,'30');set(self.price)
 set(self.familyPrice);set(self.frank);set(self.part);set(self.split)
 self.vault[0]=false;self.pays[0]=false;self.explain[0]=(self.prefs or (self.app.window and self.app.window.settings) or {}).explainSale~=false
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
 if self.app.desk and self.app.desk.side and self.app.desk.side[0] then return end
 if not edge or sampIsChatInputActive() or sampIsDialogActive() or self.app.window.open[0] then return end
 if type(isPauseMenuActive)=='function' and isPauseMenuActive() then return end
 if not session(self.app) then return end
 local ok,clock=pcall(require,'JeffZamka.services.ActivityClock')
 if ok and clock.afk(3600) then return end
 if self.open[0] then self.open[0]=false;return end
 local id
 if self.app.desk then
  local ok,aim=pcall(self.app.desk.target,self.app.desk)
  if ok then id=aim end
 end
 if isKeyDown(2) and not id then
  self:reset();self:show('');if self.app.desk then self.app.desk:push('near') end;return
 end
 self:show(id or '')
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
 local t=self.app.terms
 local v=self.probe.v;local m=v and v.member
 if t and m and m.rankNumber and v.id==self.bound and v.nick==self.nick and v.gen==self.app.auth.generation and self.lastSeen~=m then
  local r=m.rankNumber;local lower=require('JeffZamka.services.OrgParser').lower
  local config=t.policy and t.policy.ranks[r]
  local tagged=m.discount or (m.tag and lower(m.tag)==lower(self.app.sales:tag()))
  local source=tagged and 'buy' or (config and config.rent_on and (not config.buy_on or m.days or m.hours)) and 'rent' or 'buy'
  t.previous={id=v.id,nick=v.nick,source=source,rank=r,days=m.days,untilTime=os.time()+180}
  self.lastSeen=m
 end
end
function Panel:tint(s,k) self.app.window.theme:text(U.utf(s),k) end
function Panel:request(key,arg,plan,confirm,pay,quote)
 local r={id=self.bound,nick=self.nick,gen=self.app.auth.generation,key=key,arg=arg or '',plan=plan,
  sale=pay and self.sale.body.id or nil,confirm=confirm,explain=self.explain[0]}
 if key=='jrestore' or (self.restore[0] and (key=='rrank' or key=='sr' or key=='jrent' or key=='freeinv')) then
  local reason=self.cause and (self.cause=='Другое' and value(self.why) or U.utf(self.cause))
  if not reason or not reason:find('%S') or reason:find('[%c<>]') or #reason:gsub('[\128-\191]','')>120 then
   self.status='Укажите причину восстановления до 120 знаков.';return
  end
  r.restore={reason=reason}
 end
 if self.app.terms and (key=='sr' or key=='jrent' or key=='freeinv') then
  local b=r.restore or {};r.restore=b;b.rev=self.app.terms.rev
  if quote then
   b.quoted=true;b.suggested=quote.total;b.manual=quote.manual==true
   if self.upgrade[0] then b.upgrade=true;b.rank=quote.prior;b.left=quote.left;b.source=quote.mode end
  end
 end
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
 if not r.sale and tonumber(tostring(r.arg):match('^%d+'))~=r.id then return say('ID команды не совпал с карточкой.') end
 return app.sales:start(r.key,r.arg,r.plan,r.restore,r.explain)
end
function Panel:estimate(mode)
 local t=self.app.terms
 if not t then return end
 local prior=number(self.prev)
 local v=t.previous
 if v and (v.untilTime<os.time() or v.id~=self.bound or v.nick~=self.nick) then v=nil end
 local source='buy'
 if self.upgrade[0] then
  if not prior or prior<1 or prior>8 then return nil,'Для повышения укажите прошлый ранг.' end
  if v and v.rank~=prior then return nil,'Прошлый ранг отличается от /members.' end
  if v then source=v.source end
  if mode=='rent' and not v then return nil,'Обновите данные /members до увольнения игрока.' end
  if source~=mode then return nil,'При смене типа снимите «Повышение». Зачёта нет.' end
 end
 local q,why=t:quote(mode,number(self.rank),number(self.days),self.upgrade[0],prior,source,v and v.days)
 if q then q.prior=prior end
 return q,why
end
-- Keyed on the terms of this quote, not the editable amount or the render frame.
function Panel:syncDays()
 local long=self.mode=='buy' and T.buyDays(number(self.rank),amount(self.price,true))==60
 if long~=self.dayTier then
  if long or self.dayTier then set(self.days,long and '60' or '30') end
  self.dayTier=long
 end
end
function Panel:syncPrice(force)
 local t=self.app.terms;local rank=number(self.rank)
 local r=t and t.policy and t.policy.ranks[rank]
 if self.seenRank~=rank or (r and (not self.hadRules or not r[(self.mode or "buy").."_on"])) then
  if r and r.rent_on~=r.buy_on then self.mode=r.rent_on and 'rent' or 'buy' end
  self.seenRank=rank
 end
 self.hadRules=not not r
 self.mode=self.mode or 'buy'
 local q,why=self:estimate(self.mode)
 local key=table.concat({self.mode,value(self.rank),self.mode=='rent' and value(self.days) or '',self.upgrade[0] and ('+'..value(self.prev)) or '-',
  tostring(t and t.rev),tostring(q and q.left),tostring(q and q.total)},'|')
 if force or self.priceKey~=key then
  self.priceKey=key;self.referencePrice=q and q.total;self.priceEdited=false
  set(self.price,q and q.total>=1000 and string.format('%.0f',q.total))
 end
 self:syncDays()
 if q and self.mode=='buy' then q.days=number(self.days) or 30 end
 return q,why
end
function Panel:trade(key)
 local id=self.bound
 if self.dirtyId or number(self.id)~=id or not self.nick then
  self.status='Дождитесь загрузки выбранного игрока.';return
 end
 if self.app.terms and key~="jrenew" then self:syncPrice() end
 local rank,days,total=number(self.rank),number(self.days),amount(self.price,true)
 local quote,why,confirm
 if key=='jrenew' then days=number(self.renewDays);total=amount(self.renewPrice,true) end
 if key~='jrenew' and self.upgrade[0] and not self.app.terms then self.status='Для повышения нужен прайс БД.';return end
 if key~='jrenew' and self.app.terms and (self.mode or self.upgrade[0] or value(self.price)=='') then
  local mode=key=='jrent' and 'rent' or 'buy'
  if self.mode and self.mode~=mode then self.status='Выбран другой вид продажи. Смените вариант в прайсе.';return end
  quote,why=self:estimate(mode)
  if not quote then self.status=why;return end
  if self.referencePrice and self.referencePrice~=quote.total then self.status='Расчёт изменился. Сверьте сумму.';return end
  if value(self.price)=='' and not self.priceEdited and quote.total>=1000 then total=quote.total end
  if not total or total<1000 then self.status='Укажите положительную цену от 1 000.';return end
  quote.manual=total~=quote.total;days=quote.days
 end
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
 if key=='jrent' or key=='jrenew' or key=='sr' then
  local action=key=='jrent' and 'Аренда' or key=='jrenew' and 'Платное продление' or 'Выкуп'
  confirm=action..'   /   '..self.nick..' ['..id..']'..(key=='jrenew' and '' or '   /   ранг '..rank)..'   /   '..days..' дн.   /   '..money(total)
 end
 local arg=key=='jrenew' and (id..' '..days..' '..total) or (id..' '..rank..' '..total..' '..days)
 if quote and quote.manual then
  confirm=confirm..'  (вручную)'
 end
 self:request(key,arg,plan,confirm,nil,quote)
end
function Panel:catalog()
 local t=self.app.terms
 if not t or not t.policy then return self:tint('Ожидаем прайс из БД.','muted') end
 for _,mode in ipairs({'buy','rent'}) do
  local n=0
  for rank,r in ipairs(t.policy.ranks) do
   if r[mode..'_on'] then
    if n%3~=0 then imgui.SameLine() end
    n=n+1
    local caption=(mode=='buy' and 'Выкуп ' or 'Аренда ')..rank..'  /  '..require('JeffZamka.services.Reports').amount(r[mode],true)
    if btn((self.mode==mode and number(self.rank)==rank and '* ' or '')..caption,201) then
     self.mode=mode;set(self.rank,tostring(rank));set(self.days,'30');self.priceKey=nil
    end
   end
  end
 end
end
function Panel:compactTabs(policy)
 local w=self.app.window
 local current=self.scope=='sale' and (self.mode or 'buy') or self.scope
 for i,v in ipairs({{'buy','Выкуп'},{'rent','Аренда'},{'extend','Продление'},{'other','Визы и приём'}}) do
  if i>1 then imgui.SameLine() end
  local k=v[1]
  if w:tab(v[2],k,current,155) and current~=k then
   self.confirm=nil
   if k=='buy' or k=='rent' then
    self.scope='sale'
    if self.mode~=k then
     self.mode=k;self.priceKey=nil;self.dayTier=nil;set(self.days,'30')
     local rule=policy and policy.ranks[number(self.rank)]
     if policy and not (rule and rule[k..'_on']) then
      for rank,r in ipairs(policy.ranks) do if r[k..'_on'] then set(self.rank,tostring(rank));break end end
     end
    end
   else self.scope=k end
  end
 end
 if self.scope=='sale' and policy then
  local mode=self.mode or 'buy'
  local n=0
  for rank,r in ipairs(policy.ranks) do
   if r[mode..'_on'] then
    if n%6~=0 then imgui.SameLine() end
    n=n+1
    local label=rank..' / '..require('JeffZamka.services.Reports').amount(r[mode],true)
    if w:tab(label,rank,number(self.rank),101) and number(self.rank)~=rank then
     set(self.rank,tostring(rank));self.priceKey=nil
    end
   end
  end
 elseif self.scope=='extend' then
  local active=self.discountOnly and 'discount' or 'paid'
  if w:tab('Платное','paid',active,200) then self.discountOnly=false end
  imgui.SameLine()
  if w:tab('По скидке','discount',active,200) then self.discountOnly=true end
 end
 return self.scope
end
function Panel:actions()
 if not self.nick then
  self:tint(value(self.id)=='' and 'Введите ID игрока, чтобы увидеть действия.' or 'Игрок недоступен. Нужен ID другого игрока.','muted')
  return
 end
 local id=tostring(self.bound)
 local t=self.app.terms;local policy=t and t.policy
 local scope=self.layout==1 and 'all' or self.tab=='other' and 'other' or self.layout==2 and 'sale' or self.scope
 local compact=self.layout==4
 if compact then scope=self:compactTabs(policy)
 elseif self.layout~=3 and scope~='other' then
  for i,r in ipairs({{'sale','Новая сделка'},{'extend','Продление'}}) do
   if i>1 then imgui.SameLine() end
   if self.app.window:tab(r[2],r[1],self.scope,206) then self.scope=r[1] end
  end
  scope=self.scope=='extend' and 'extend' or 'sale'
 end
 if self.layout==2 and scope=='sale' then self:catalog() end
 if self.layout==3 and self.tab=='player' then
  for i,r in ipairs({{'sale','Покупка'}, {'extend','Продление'}, {'other','Визы и приём'}}) do
   if i>1 then imgui.SameLine() end
   if self.app.window:tab(r[2],r[1],scope,180) then self.scope=r[1];scope=r[1] end
  end
 end
 local discount=compact and scope=='extend' and self.discountOnly
 if scope~='other' then
 imgui.Separator()
 if discount then
  self:tint('Проверим срок и тег через /members.','muted')
 else
 if scope=='extend' then
  self:tint('Продление действующего ранга','accent')
  field('Дней',self.renewDays,72);imgui.SameLine();field('За весь срок',self.renewPrice,162)
  if not compact then self:tint('Для скидки заполнять цену не нужно. Проверим срок и тег через /members.','muted') end
 else
  field('Ранг',self.rank,52)
  local rank=number(self.rank);local rule=policy and policy.ranks[rank]
  self:syncPrice()
  if not compact then
  for _,v in ipairs({{'buy','Выкуп'},{'rent','Аренда'}}) do
   if not rule or rule[v[1]..'_on'] then
    imgui.SameLine()
    if self.app.window:tab(v[2],v[1],self.mode,122) and self.mode~=v[1] then
     self.mode=v[1];self.priceKey=nil;set(self.days,'30')
    end
   end
  end
  end
  if self.mode=='rent' and self.upgrade[0] then imgui.SameLine();label('Новый срок 30 дн.')
  else imgui.SameLine();field('Дней',self.days,64) end
  imgui.Checkbox(U.utf('Восстановление'),self.restore);imgui.SameLine()
  if imgui.Checkbox(U.utf('Повышение'),self.upgrade) and self.upgrade[0] and t and t.previous and t.previous.id==self.bound and t.previous.nick==self.nick and t.previous.untilTime>=os.time() then set(self.prev,tostring(t.previous.rank)) end
  if self.upgrade[0] then imgui.SameLine();field('Прошлый ранг',self.prev,52) end
  local q,why=self:syncPrice()
  if field('Цена',self.price,152) then self.priceEdited=true;self:syncDays() end
  imgui.SameLine()
  if btn('По прайсу',135) then self:syncPrice(true) end
  imgui.SameLine()
  local total=amount(self.price,true)
  self:tint(total and ('Итого '..money(total)..(q and q.total~=total and '  /  вручную' or '')) or 'Введите цену','accent')
  if q and q.total<1000 then self:tint('В прайсе нет положительной доплаты. Укажите цену вручную.','warning')
  elseif q then
   self:tint('По прайсу '..money(q.total)..(self.upgrade[0] and '   /   зачёт '..money(q.credit) or '')..'   /   '..q.days..' дн.','muted')
  else self:tint(why or 'Загрузка прайса...','warning') end
  if not compact then self:tint('Сумму можно изменить. Пример ввода 150 или 150000000.','muted') end
 end
 imgui.Separator()
 imgui.Checkbox(U.utf('Пояснять в /n оплату и отказ из-за жилья'),self.explain)
 imgui.Checkbox(U.utf('Покупатель сам внесёт доплату на склад'),self.pays)
 self:tint(self.pays[0] and 'Пример: из 100кк укажите 80кк. Остальные 20кк покупатель передаст вам.' or 'Сверх лимита /offer покупатель передаёт деньги вам через банк или трейд.','muted')
 if self.pays[0] then
  field('Его часть',self.part,124);imgui.SameLine();self:tint('Пусто = вся доплата','muted')
  self:tint('Укажите полную сумму или 200кк. Лимит проверит игра.','muted')
 end
 end
 if scope~='extend' then
 if self.restore[0] then

  for i,key in ipairs({'ПСЖ','Дом','Неактив','Бан','Варн','С аренды','Другое'}) do
   if (i-1)%4~=0 then imgui.SameLine() end
   if btn((self.cause==key and '* ' or '')..key,120) then self.cause=key end
  end
  if self.cause=='Другое' then field('Причина',self.why,360) end
  if btn('Восстановить без оплаты',240) then
   local k=number(self.rank)
   if not k or k<1 or k>10 then self.status='Выберите ранг для выдачи.'
   else self:request('jrestore',id..' '..k,nil,'Пригласить '..self.nick..' и выдать ранг '..k..' без оплаты?') end
  end
  self:tint('Для восстановления нужна причина. Прошлый ранг нужен для повышения.','muted')
 end
 if btn('Уволить для покупки',211) then self:request('uninvsr',id,nil,'Уволить '..self.nick..' ['..id..'] по причине покупки ранга?') end
 if self.app.desk then
  imgui.SameLine()
  if btn('Назвать расценки',211) then self.app.desk:push('zp',{target={id=self.bound,nick=self.nick}}) end
  imgui.SameLine()
  if btn('Остановить бинд',211) then self.app.desk:push('stop') end
 end
 local opt=policy and policy.ranks[number(self.rank)]
 if t and (not opt or not opt[(self.mode or 'buy')..'_on']) then self:tint('Выберите доступный ранг.','warning')
 elseif self.mode=='buy' and btn('Оформить выкуп',211) then self:trade('sr')
 elseif self.mode=='rent' and btn('Сдать в аренду',211) then self:trade('jrent') end
 imgui.SameLine();if btn('Карточка /members',211) then self:request('jmember') end
 imgui.SameLine();if btn('Напомнить про /offer##sale',211) then self:request('joffer',id) end
 end
 if scope=='extend' then
 if not discount and btn('Продлить за плату',211) then self:trade('jrenew') end
 if not compact then imgui.SameLine() end
 if (not compact or discount) and btn('Продлить по скидке',211) then self:request('jdiscount',id,nil,'Льготное продление для '..self.nick..' ['..id..']?') end
 imgui.SameLine();if btn('Напомнить про /offer',211) then self:request('joffer',id) end
 end
 local pending=self.app.sales.job
 if pending and pending.id==self.bound and pending.nick==self.nick and pending.submittedOffer and pending.system then
  for _,line in ipairs(self.app.sales.explanation(pending)) do self:tint(line,'accent') end
  if btn('Объяснить оплату в /n',230) then self:request('jexplain',id) end
 end
 end
 if self.layout==1 or scope=="other" then
 imgui.Separator()
 local cfg=self.app.window.settings
 if scope=='other' and (not compact or self.more) then field('Ранг',self.rank,54) end
 if compact then imgui.Checkbox(U.utf('Пояснить в /n отказ из-за жилья'),self.explain) end
 if policy then self:tint('Бесплатно с '..policy.min_family..' ранга семьи. Проверьте ранг вручную.','muted') end
 imgui.Checkbox(U.utf('После выдачи визы внести 10 000 000 на склад'),self.vault)
 if btn('Бесплатный ранг '..(policy and policy.free_rank or '?'),211) then
  if cfg.noFree then self.status='Бесплатный приём отключён. /togglefreerank'
  else self:request('freeinv',id,nil,'Принять и выдать ранг '..(policy and policy.free_rank or '?')..'?') end
 end
 imgui.SameLine()
 if btn('Забрать визу',176) then self:request('collect_vize',id,nil,'Забрать визу у '..self.nick..' ['..id..']?') end
 if btn('Выдать визу',211) then self:request('svc',id..(self.vault[0] and ' 1' or ' 0'),nil,self.vault[0] and 'Выдать визу и внести 10 000 000?' or 'Выдать визу без пополнения?') end
 imgui.SameLine();if btn(self.more and 'Скрыть' or 'Другие действия',211) then self.more=not self.more end
 if self.more then
  if btn('Перевыдать ранг',233) then
   local k=number(self.rank)
   if not k or k<1 or k>6 then self.status='Для перевыдачи укажите ранг 1-6.'
   else self:request('rrank',id..' '..k,nil,'Уволить и заново принять на ранг '..k..'?') end
  end
  if btn('Уволить по аренде',233) then self:request('uninvrent',id,nil,'Уволить по причине аренды?') end
 end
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
    if not x or x<=0 then self.status='Проверьте сумму.'
    else
     local credit=math.min(x,buyer>0 and buyer or extra)
     local excess=x>credit and ('    /    Вне сделки '..money(x-credit)) or ''
     self:request('jproof',x..' '..b.player,nil,'Зачесть вручную '..money(credit)..' от игрока?'..excess,true)
    end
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
  if p.actual and p.actual~=p.body.amount then self:tint((p.body.via=='manual' and 'Указано вручную ' or 'Факт по чату ')..money(p.actual)..'    /    Вне сделки '..money(p.actual-p.body.amount),'warning') end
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
   self:tint(require('JeffZamka.services.OrgParser').remaining(r),((r.days or r.hours) and (r.days or 0)<=3) and 'warning' or 'text')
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
 field('Сумма за ранг',self.familyPrice,121);imgui.SameLine()
 if btn('Продать семейный ранг',258) then
  local n=number(self.frank);local price=amount(self.familyPrice,true)
  if not price or price>999999999999 or not n or n<1 or n>99 then self.status='Проверьте ранг и цену. Пример: 30кк.'
  else self:request('setfrank',tostring(n),{familyPrice=price},'Ранг '..n..' для '..self.nick..' за '..money(price)..'? Без приёма денег скриптом.') end
 end
 self:tint('Продажа записывается только после подтверждения игры. Взнос не проверяется.','muted')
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
 local w=self.app.window
 self.layout=V.layout(w)
 require('JeffZamka.ui.Office').help(w,'player')
 if self.layout~=2 and self.tab=='other' then self.tab='player' end
 local org,fam=V.show(w,'org'),V.show(w,'family')
 if not org and not fam then return self:tint('Включите интерфейс зама в /jm.','muted') end
 if not org then self.tab='family' elseif not fam and self.tab=='family' then self.tab='player' end
 if self.confirm then
  imgui.Separator()
  if self.confirm.sale then label('Сделка #'..self.confirm.sale:sub(1,8)..'   '..(self.sale and self.sale.body.player or '')) end
  self:tint(self.confirm.confirm,'warning')
  if btn('Подтвердить',233) then self:send(self.confirm) end
  imgui.SameLine();if btn('Назад',233) then self.confirm=nil end
  return
 end
 local a=self.app.auth
 local d=self.app.desk
 if d then
  if btn('Рядом до 12 м',120) then d:push('near') end
  if self.nick then
   imgui.SameLine()
   if d.call then
    if btn('Отмена  F12',116) then d:push('cancelCall') end
   elseif btn('Позвонить',116) then
    d:push('dial',{source='panel',id=self.bound,nick=self.nick})
   end
   imgui.SameLine();if btn('Вся история',116) then d:push('lookup',{nick=self.nick}) end
   if V.visible(w,'chat') then
    imgui.SameLine();if btn('Чат @'..self.bound,102) then
     d:push('target',{id=self.bound,nick=self.nick});d:open('chat')
    end
   end
  end
  if fam then imgui.SameLine();if btn('/fam Как пополнить',162) then d:push('famtip') end end
  if self.nick and d.callText then
   local msg,color=d:callText(self.bound,self.nick)
   if msg then self:tint(msg,color) end
  end
  if d.near then
   imgui.Separator();self:tint('Игроки поблизости    /    '..#d.near,'muted')
   for i,r in ipairs(d.near) do
    if i%2==0 then imgui.SameLine() end
    if btn(string.format('[%d] %s    %.1f м',r.id,r.nick,r.d),307) then d:push('choose',r) end
   end
   if btn('Скрыть выбор') then d.near=nil end
   return
  end
 end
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
 if org then tab((self.layout==1 or self.layout==4) and 'Больница' or 'Продажа','player') end
 if fam then tab('Семья','family') end
 if org and self.layout==2 then tab('Прочие','other') end
 if self.sale and org then tab('Расчёт','pay') end
 if self.nick and self.tab~='pay' then
  if not (self.layout==2 and self.sale and fam) then imgui.SameLine() end
  if btn('Обновить данные',167) then self.refresh=true end
 end
 imgui.Separator()
 if self.status then self:tint(self.status,'warning') end
 if self.tab=='pay' and org then self:payments()
 elseif self.tab=='family' and fam then self:familyPage()
 elseif org then self:actions() end
 if self.nick and self.tab~='pay' then
  if self.layout==4 and btn(self.showHistory and 'Скрыть историю' or 'Показать историю',211) then self.showHistory=not self.showHistory end
  if self.layout~=4 or self.showHistory then self:history(v) end
 end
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
