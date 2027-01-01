-- Local outbox. Each acceptance and each payment has a stable proof ID.
local U=require 'JeffZamka.core.Util'
local T=require 'JeffZamka.services.TradeParser'
local L={};L.__index=L
local say=require('JeffZamka.services.Notices').say
local function key(s) return s.body.id:sub(1,8) end
function L.new(app)
 local path=app.storage.root..'sales15.json'
 local raw=app.storage:read(path)
 local data=U.decode(raw)
 local broken=raw and (not data or type(data.items)~='table')
 if not broken and data then
  for _,s in ipairs(data.items) do
   s.capturing=nil
   for _,pay in ipairs(s.payments) do pay.capturing=nil end
  end
 end
 if broken then say('Ошибка sales15.json. Журнал заблокирован, сохраните файл для проверки.') end
 return setmetatable({app=app,path=path,items=not broken and data and data.items or {},broken=broken,nextTry=0,shots={}},L)
end
function L:flush()
 if self.broken or not self.dirty then return end
 if self.app.storage:saveJson(self.path,{items=self.items}) then self.dirty=false
 else self.defer=os.time()+10;say('Не удалось записать sales15.json. Проверьте диск.') end
end
function L:find(prefix)
 local a=self.app.auth
 local id=prefix or self.selected
 local found
 for _,s in ipairs(self.items) do
  if s.owner==a.id and (not id or s.body.id:sub(1,#id)==id) then
   if not id then return s end
   if found then return nil end
   found=s
  end
 end
 return found
end
function L.balance(s)
 local b=s.body
 local share=b.visa_deposit and b.agreed or math.floor(b.system_paid*b.percent/100)
 local extra=b.kind=='visa' and 0 or b.agreed-b.system_paid
 -- Old receipts have no allocation. Use the payer for buyer-first payments.
 for _,p in ipairs(s.payments) do
  local n=p.body.amount
  local e=p.extraApplied
  if not e then
   if p.body.payer:lower()==b.player:lower() then e=math.min(extra,n)
   else e=math.max(0,n-share) end
  end
  e=math.max(0,n-share,math.min(e,n,extra))
  extra=extra-e;share=share-(n-e)
 end
 -- Read old receipts without changing already transmitted amounts or allocated payments.
 if not s.roundingChecked and extra>0 and (b.kind=='discount' or b.kind=='rent' or b.kind=='renew')
   and T.rounding(b.agreed,b.system_paid,b.days) and b.system_paid/b.days<5000000 then extra=0 end
 return share+extra,share,extra
end
function L:noticeFor(s,state)
 local left,share,extra=L.balance(s)
 self.notice={owner=s.owner,sale=s,id=s.body.id,nick=s.body.player,share=share,extra=extra,
  left=left,buyer=s.buyer or 0,state=state,expires=os.time()+(left>0 and 40 or 6)}
end
function L:lockPayment(s,n,extra)
 if s.pendingPay then return false end
 s.pendingPay={amount=n,extra=extra}
 self.dirty=true
 self:flush()
 if self.dirty then s.pendingPay=nil;return false end
 self:noticeFor(s,'Ожидаю подтверждение в чате')
 return true
end
function L:select(arg)
 if arg=="" then return say("/jpick код") end
 local s=self:find(arg)
 if not s then return say('Нужен уникальный код своей сделки из раздела Продажи.') end
 if self.app.sales and self.selected~=s.body.id then self.app.sales.watching=nil end
 self.selected=s.body.id
 self:noticeFor(s)
 say('#'..key(s)..' '..s.body.player..' | Осталось на склад: '..string.format('%.0f',L.balance(s)))
end
-- Keep unsynced data and unpaid operations. Old, fully synced receipts remain in the DB.
local function done(p,required)
 return p.sent and (p.url or (not required and not p.file and not p.capturing))
end
function L:trim()
 for i=#self.items,101,-1 do
  local s=self.items[i]
  local paid=s.body.system_paid>0 or s.body.kind=='visa'
  if s.owner==self.app.auth.id and done(s,paid) and L.balance(s)==0 then
   local all=true
   for _,p in ipairs(s.payments) do if not done(p,true) then all=false end end
   if all then table.remove(self.items,i) end
  end
 end
end
function L:record(j)
 local b={id=U.uuid(),action='sale_save',deputy=j.me,kind=j.kind,player=j.nick,player_id=j.id,rank_no=j.rank,
  rule_rev=j.rule_rev,upgraded=j.upgraded,credit=j.credit,left_days=j.left_days,
  previous_rank=j.previous_rank,recovery=j.recovery,agreed=j.total or 0,system_paid=j.system or 0,percent=j.percent or 0,days=j.days,visa_deposit=j.deposit or false,
  epoch=U.serverTime and U.serverTime() or os.time()}
 local s={owner=j.owner,body=b,payments={},roundingChecked=true}
 table.insert(self.items,1,s)
 if #self.items>100 then self:trim() end
 self.selected=b.id;self.dirty=true;self.nextTry=0
 say('#'..key(s)..' '..j.nick..' | '..j.kind..' | Запись в очереди')
 local due,share,extra=L.balance(s)
 self.notice=nil
 if due>0 then
  self:noticeFor(s)
  say('Склад: ваш взнос '..share..' | Доплата '..extra..' | /jp - расчёт')
 end
 if j.system or j.kind=='visa' or j.kind=='free' or j.kind=='reissue' then self:capture(s,s) end
 return s
end
function L:addPayment(s,n,payer,via,extraApplied)
 local left,share,extra=L.balance(s)
 if not n or n<1 or n%1~=0 or n>left or not payer or not payer:match('^[%w_]+$') or #payer>24 then
  return say('Проверьте сумму, плательщика и остаток по сделке.')
 end
 local buyer=payer:lower()==s.body.player:lower()
 local e=extraApplied or (buyer and math.min(extra,n) or math.max(0,n-share))
 if e<0 or e>n or e>extra or n-e>share or (buyer and e~=n) then
  return say('Проверьте долю зама и размер доплаты.')
 end
 local p={extraApplied=e,body={id=U.uuid(),action='deposit_save',sale_id=s.body.id,amount=n,payer=payer,via=via}}
 s.payments[#s.payments+1]=p
 if buyer then s.buyer=math.max(0,(s.buyer or 0)-e) end
 s.buyer=math.min(s.buyer or 0,extra-e)
 self.dirty=true;self.nextTry=0
 self:capture(s,p)
 self:noticeFor(s,payer..'  +'..string.format('%.0f',n))
 say('Склад #'..key(s)..' | '..payer..' +'..n..' | Осталось: '..L.balance(s))
 return true
end
function L:capture(s,p)
 if p.url or p.capturing or self.uploading==p then return say('Снимок уже передан или занят.') end
 p.manualURL=nil;p.capturing=true
 self.shots[#self.shots+1]={owner=s.owner,gen=self.app.auth.generation,target=p,sale=s,requested=os.time(),time=os.time()+1}
end
function L:photoPath(id)
 return self.app.storage.root..'screens\\'..id..'.png'
end
local function completePNG(path)
 local f=io.open(path,'rb')
 if not f then return false end
 local pos=f:seek('end',-8)
 local tail=pos and f:read(4)
 f:close()
 return tail=='IEND'
end
function L:makeShot(t)
 if not self.lib then self.lib=require 'lib.screenshot' end
 local folder=self.app.storage.root..'screens'
 if not doesDirectoryExist(folder) then createDirectory(folder) end
 if not doesDirectoryExist(folder) then error('screens folder') end
 local b=t.sale.body
 local who=t.target.body.payer
 local event=who and ('deposit_'..who..'_'..string.format('%.0f',t.target.body.amount)) or ('invite_'..b.kind)
 local stamp=os.date('!%Y%m%d-%H%M%S',(U.serverTime and U.serverTime() or os.time())+10800)
 t.file=(stamp..'_'..b.player..'_r'..(b.rank_no or 0)..'_'..event..'_'..b.id:sub(1,8)..'_'..U.uuid():sub(1,8)):gsub('[^%w_%-]','_')
 self.lib.requestEx(folder..'\\',t.file)
 t.expires=os.time()+10
end
function L:tickShot(now)
 local t=self.shots[1]
 if not t or now<t.time then return end
 local p=t.target
 local a=self.app.auth
 if t.owner~=a.id or t.gen~=a.generation or not a.ok or not a.roles.org or sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() then
  p.shotError='session'
 elseif not t.file then
  local app=self.app;local w=app.window
  local cursor=false
  if type(sampIsCursorActive)=='function' then local ok,on=pcall(sampIsCursorActive);cursor=ok and on end
  if w.open[0] or (w.panel and w.panel.open[0]) or (app.desk and app.desk.side and app.desk.side[0])
   or cursor or (app.sales and app.sales.job) or (app.dialogs and app.dialogs.job)
   or sampIsDialogActive() or sampIsChatInputActive() or (isPauseMenuActive and isPauseMenuActive()) then
   if not t.waiting then say('Снимок в очереди. Закройте меню и чат, затем скрипт вызовет /time.');t.waiting=true end
   t.marked=nil;t.time=now+1;return
  elseif not t.marked then
   if app.timeSent and now-app.timeSent<3 then return end
   app.timeSent=now;app.timePending=nil
   if sampSendChat('/time')==false then t.time=now+4;return end
   t.marked=now;t.time=now+2;return
  else
   local ok=pcall(self.makeShot,self,t)
   if ok then t.time=now+1;return end
   p.shotError='screenshot_lib'
  end
 elseif completePNG(self:photoPath(t.file)) then
  p.file=t.file;p.shotError=nil;p.uploadError=nil
  p.permitted=self.app.window.settings.autoUpload==true
  say('Снимок сохранён. '..(p.permitted and 'Ожидается загрузка.' or 'Для загрузки на ImgBB: /jupload'))
 elseif now<t.expires then t.time=now+1;return
 else p.shotError='png_timeout' end
 if p.shotError then say('Снимок: '..p.shotError..'. Закройте окна и повторите /jshot [номер].') end
 p.capturing=nil;table.remove(self.shots,1);self.dirty=true;self.nextTry=0
end
function L:link(arg)
 local s=self:find()
 local idx,url=arg:match('^(%d+)%s+(https://%S+)$')
 if not s or not idx or not (url:match('^https://i%.ibb%.co/[%w_/%.%-]+$') or url:match('^https://ibb%.co/[%w_/%.%-]+$')) then
  return say('/jlink номер https://ibb.co/...  |  0 - приём')
 end
 local p=tonumber(idx)==0 and s or s.payments[tonumber(idx)]
 if not p or p.url or p.capturing or self.uploading==p then return say('Проверьте номер и статус снимка.') end
 p.manualURL=url;p.permitted=true;p.uploadError=nil;p.shotError=nil;self.nextTry=0;self.dirty=true
 say('Ссылка в очереди для '..s.body.player..' #'..key(s))
end
function L:manual(mode,arg)
 local s=self:find()
 if not s then return say('Сначала выберите сделку через /jpick код.') end
 if arg=='' and mode=='upload' then
  local found=0
  local function permit(p)
   if (p.file or p.manualURL) and not p.url then p.permitted=true;p.uploadError=nil;found=found+1 end
  end
  permit(s)
  for _,p in ipairs(s.payments) do permit(p) end
  self.nextTry=0;self.dirty=true
  return say('Выбрано для ImgBB: '..found)
 end
 local i=tonumber(arg~='' and arg or 0)
 if not i or i<0 or i%1~=0 then return say('0 - приём, 1 и далее - пополнения.') end
 if mode=='retry' then
  s.error=nil
  for _,p in ipairs(s.payments) do p.error=nil end
  self.nextTry=0;self.dirty=true;return
 end
 local p=i==0 and s or s.payments[i]
 if not p then return say('Нет такого пополнения.') end
 if mode=='shot' then return self:capture(s,p) end
 if (not p.file and not p.manualURL) or p.url then return say('Нет локального снимка или ссылка уже сохранена.') end
 p.permitted=true;p.uploadError=nil;self.nextTry=0;self.dirty=true
 say('Загрузка выбранного снимка на ImgBB.')
end
local function ready(p,now)
 if not p.sent and not p.error and (p.retry or 0)<=now then return 'data' end
 if p.sent and (p.file or p.manualURL) and p.permitted and not p.url and not p.uploadError and not p.capturing then return 'image' end
end
function L:nextTask(now)
 local image,owner
 for _,s in ipairs(self.items) do
  if s.owner==self.app.auth.id then
   local k=ready(s,now)
   if k=='data' then return s,s,k end
   if k then image,owner=s,s end
   if s.sent then
    for _,p in ipairs(s.payments) do
     k=ready(p,now)
     if k=='data' then return s,p,k end
     if k then image,owner=p,s end
    end
   end
  end
 end
 if image then return owner,image,'image' end
end
function L:update()
 local now=os.time()
 if self.shots[1] then self:tickShot(now) end
 if self.dirty and (self.defer or 0)<=now then self:flush() end
 local a=self.app.auth
 if self.busy or self.broken or self.dirty or now<self.nextTry or not a.ok or not a.connected or not a.roles.org or not self.app.http:idle() then return end
 self.nextTry=now+5
 local s,p,k=self:nextTask(now)
 if not p then return end
 local b=p.body
 if k=='image' then
  b={action='photo',id=p.body.id,sale_id=s.body.id}
  if p.manualURL then b.url=p.manualURL
  elseif #p.file<=155 and p.file:match('^[%w_%-]+$') then b._file=self:photoPath(p.file)
  else p.uploadError='bad_file';return end
  self.uploading=p
 end
 self.busy=true
 self.app.http:request(a.token,b,function(code,data)
  self.busy=false;self.uploading=nil;self.nextTry=0;self.dirty=true
  local msg=tostring(code)..' '..U.present(data.error):sub(1,60)
  if code==200 and data.success then
   if k=='image' then p.url=data.url else p.sent=true end
   if a.id==s.owner then say('#'..key(s)..(k=='image' and ' Ссылка в БД' or ' Записано в БД')) end
  else
   if k=='image' then p.uploadError=msg
   elseif code>=400 and code<500 and code~=429 then p.error=msg
   else p.retry=os.time()+60 end
   if a.id==s.owner then say('#'..key(s)..' '..msg..(k=='image' and ' /jupload [номер]' or ' /jretry')) end
  end
 end)
end
function L:list(filters)
 local a=self.app.auth
 if not a.ok or not a.connected or self.loading then return end
 local gen=a.generation
 self.loading=true;self.page=nil;self.status='Загрузка...'
 filters.action='sales_list'
 self.app.http:request(a.token,filters,function(code,data)
  self.loading=false
  if gen~=a.generation then return end
  if code~=200 or not data.success then self.status='HTTP '..code..' '..U.present(data.error);return end
  self.page=data;self.status=data.all and 'Все заместители' or 'Мои операции'
 end)
end
return L
