local U=require 'JeffZamka.core.Util'
local amount=require('JeffZamka.services.Reports').amount
local T={};T.__index=T
function T.new(app)
 return setmetatable({app=app,unread={},remaining=0,tab='inbox',videos={},first=true},T)
end
function T:apply(d)
 if not d or not d.rev or not d.policy or not d.policy.ranks or #d.policy.ranks~=8 or (self.rev and self.rev>d.rev) then return end
 self.policy=d.policy;self.rev=d.rev;self.loaded=os.time()
end
function T:fresh() return self.policy and os.time()-self.loaded<300 end
function T:line(n,kind)
 local p=self.policy;local r=p and p.ranks[n]
 if not r then return 'цена уточняется' end
 if kind=='выкуп' then return r.buy_on and amount(r.buy,true) or 'нет выкупа' end
 if kind=='аренда' then return r.rent_on and amount(r.rent,true) or 'нет аренды' end
 local v={}
 if r.buy_on then v[#v+1]='выкуп '..amount(r.buy,true)..' (+100к/сут.)' end
 if r.rent_on then v[#v+1]='аренда '..amount(r.rent,true)..'/мес' end
 if n==p.free_rank then v[#v+1]='семье с '..p.min_family..' ранга бесплатно' end
 return n..' ранг - '..(#v>0 and table.concat(v,' или ') or 'закрыт')
end
function T:quote(mode,rank,days,upgrade,prior,source,left)
 if not self:fresh() then return nil,'Обновите цены в /jm.' end
 local r=self.policy.ranks[rank]
 if not r or (mode~='rent' and mode~='buy') or not r[mode..'_on'] then return nil,'Этот вариант продажи выключен.' end
 local q={mode=mode,rank=rank,days=days,credit=0,total=r[mode],rev=self.rev}
 if upgrade then
  local old=self.policy.ranks[prior]
  if not old or prior>=rank or source~=mode or old[mode]<=0 then return nil,'Укажите меньший ранг того же типа.' end
  if mode=='rent' then
   if not left or left<1 or left>3660 then return nil,'Обновите остаток дней через /members.' end
   q.days=30;q.left=left;q.credit=math.floor(old.rent*left/30+0.5)
  elseif r.diff then q.credit=old.buy end
  q.total=q.total-q.credit
 elseif mode=='rent' then
  if not days or days<1 then return nil,'Укажите срок аренды.' end
  q.total=math.floor(r.rent*days/30+0.5)
 end
 if q.total<=0 and not upgrade then return nil,'Сумма доплаты должна быть положительной.' end
 return q
end
local errors={conflict='Прайс уже изменили. Сбросьте правки и обновите цены.',forbidden='Нет доступа.',values='Проверьте цены, длину текста и получателей.',audience='Проверьте получателей.'}
function T:send(q)
 local a=self.app.auth;local gen=a.generation
 if self.busy or not a.connected then return end
 self.busy=true;q.action='control';self.next=os.time()+20
 self.app.http:request(a.token,q,function(code,d)
  if self.app.terms~=self or a.generation~=gen then return end
  self.busy=nil
  if code~=200 or not d or not d.success then
   self.note=errors[d and d.error] or ('Не выполнено. HTTP '..code..' '..U.present(d and d.error))
   return
  end
  if q.op=='archive' or q.op=='history' or q.op=='roster' then self[q.op]=d;self.note=q.op=='history' and self.note=='Новость опубликована.' and self.note or nil;return end
  self:apply(d);self.next=os.time()+90;self.videos=d.videos or {}
  self.unread=d.unread or {};self.remaining=d.remaining or 0
  if self.first then self.popup=self.remaining>0;self.first=false end
  if self.remaining==0 then
   self.popup=false
   if self.locked then self.locked=false;self.deferInput=nil;self.app.window.open[0]=self.hadWindow;self.app.window.page=self.previousPage or 'today' end
  end
  if q.op=='publish' then self.post=nil;self.history=nil;self.tried=nil;self.note='Новость опубликована.';self.tab='history';self.reload={op='history',offset=0}
  elseif q.op=='save' then self.edit=nil;self.history=nil;self.note='Цены сохранены.'
  elseif q.op=='ack' then self.note='Прочтение отмечено.';self.archive=nil;self.tried=nil
   if self.tab=='archive' then self.reload={op='archive',offset=0} end
  elseif q.op=='video' then self.videoBox=nil;self.note='Подсказка сохранена.'
  elseif not q.silent then self.note='Данные обновлены.' end
 end)
end
function T:tick()
 local app=self.app;local a=app.auth;local r=a.roles or {};local w=app.window
 if not a.ok or not a.connected or not (r.org or r.family or r.leader or r.accessAdmin) then self.locked=false;return end
 local desk=app.desk
 if self.remaining>0 and self.unread[1] and os.time()>=(self.snooze or 0) and not w.panel.open[0] and not desk.side[0]
  and not (app.sales and (app.sales.job or app.sales.after or (app.sales.payments and app.sales.payments.review)))
  and not (app.dialogs and app.dialogs.job) and not (app.ledger and app.ledger.shots and app.ledger.shots[1])
  and not (desk.offline and desk.offline.batch) and not (desk.binder and desk.binder.job)
  and (not sampIsLocalPlayerSpawned or sampIsLocalPlayerSpawned()) and not sampIsDialogActive()
  and not sampIsChatInputActive() and not (isPauseMenuActive and isPauseMenuActive()) then
  if not self.locked then self.hadWindow=w.open[0];self.previousPage=w.page end
  self.popup=false;self.locked=true;self.tab='inbox';w.page='office';w.open[0]=true
 end
 if self.busy or self.queued or not app.http:idle() then return end
 if self.reload then local nextPage=self.reload;self.reload=nil;self:send(nextPage);return end
 if os.time()>=(self.next or 0) then self:send{op='get',silent=true} end
end
return T
