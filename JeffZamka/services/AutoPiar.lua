-- Texts are stored as UTF-8. Only the final, checked chat line is CP1251.
local U=require 'JeffZamka.core.Util'
local utf=require('encoding').UTF8
local A={};A.__index=A
A.names={'vr','rb','fam','al'}
local function say(s) sampAddChatMessage('[Jeff PR] '..s,0x80EFD5) end
local function int(x,lo,hi)
 local n=tonumber(x)
 if n and n%1==0 and n>=lo and n<=hi then return n end
end
local function list(raw)
 if type(raw)~='string' then return end
 return U.decode(raw:gsub('^\239\187\191',''))
end
local function channels(v)
 local t={}
 if type(v)=='table' then
  for _,k in ipairs(A.names) do
   for _,s in ipairs(v) do if s==k then t[#t+1]=k;break end end
  end
 end
 return t
end
local function allowed(a,k)
 if not a.ok or not a.connected then return false end
 return (k=='vr' and (a.roles.org or a.roles.family or a.roles.leader)) or (k=='rb' and (a.roles.org or a.roles.leader))
  or ((k=='fam' or k=='al') and a.roles.family)
end
local function norm(chats,ads,limit)
 local cfg={chats={},ads={},limit=int(limit,0,999999999) or 0}
 for i,k in ipairs(A.names) do
  local c
  for _,v in ipairs(chats) do if type(v)=='table' and v.name==k then c=v;break end end
  c=c or chats[k] or {}
  if type(c)~='table' then c={} end
  cfg.chats[k]={name=k,delay=int(c.delay,30,86400) or 320,
    start_delay=int(c.start_delay,0,86400) or (i-1)*80,enabled=c.enabled~=false}
 end
 for _,v in ipairs(ads) do
  if type(v)=='table' and type(v.text)=='string' then
   cfg.ads[#cfg.ads+1]={actual=v.actual==true,text=v.text,
    selected_chats=channels(v.selected_chats or v['selected_chats '])}
  end
 end
 return cfg
end
function A.new(app)
 local st=app.storage
 local self=setmetatable({app=app,path=st.root..'autopiar.json',running={},due={},tick=0,prefs={}},A)
 local raw=st:read(self.path)
 if raw then
  local old=list(raw)
  if not old or type(old.chats)~='table' or type(old.ads)~='table' then error('autopiar.json invalid') end
  self.cfg=norm(old.chats,old.ads,old.limit)
  if type(old.preferences)=='table' then self.prefs=old.preferences end
  self.phones=type(old.phones)=='table' and old.phones or {}
 else
  local function read(name)
   local custom=st:read(getWorkingDirectory()..'\\config\\AvtoPiar\\'..name)
   local v=list(custom or st:read(st.root..'defaults\\'..name))
   if not v then error(name..' invalid') end
   return v
  end
  self.cfg=norm(read('chatList.json'),read('piarList.json'));self.phones={}
  self:save(self.cfg)
 end
 return self
end
function A:save(cfg)
 cfg.phones=self.phones;cfg.preferences=self.prefs
 if not self.app.storage:saveJson(self.path,cfg) then self.status='Не удалось записать autopiar.json';return false end
 self.cfg=cfg
 return true
end
function A:profileKey()
 local a=self.app.auth
 local nick=(a.gameNick or ''):lower()
 if not a.id or nick=='' then return '' end
 return 'player_'..a.id..'_'..nick
end
function A:settings()
 local pref=self.prefs[self:profileKey()]
 if type(pref)=='table' then return pref end
 return {}
end
function A:paymentLimit()
 local choice=self:settings()
 if choice.autoPay~=true then return 0 end
 return int(choice.maxCost,1,999999999) or 0
end
function A:entry(now)
 if self.checkEntry==now then return end
 self.checkEntry=now
 local key=self:profileKey()
 if key=='' or self.entrySeen==key or not self.app.auth.connected then return end
 if self:settings().onLogin~=true then self.entrySeen=key;return end
 if not self:ready() or self:blocked() or self.number or self.app.auth.checking then return end
 local sync=self.sync
 if sync and (sync.gen~=self.app.auth.generation or sync.busy or sync.failed or sync.mode=='draft'
    or (sync.mode=='team' and not sync.checked)) then return end
 if self:phone()=='' and self.askedNumber~=key then
  for _,row in ipairs(self:rows()) do
   if row.actual and row.text:find('{phone}',1,true) then
    self.askedNumber=key;self:getNumber();return
   end
  end
 end
 self.entrySeen=key
 if not next(self.running) then self:start() end
end
function A:phone()
 local value=self.phones[(self.app.auth.gameNick or ''):lower()]
 return type(value)=='string' and value:match('^%d+$') or ''
end
function A:ready()
 local a=self.app.auth
 if not allowed(a,'vr') or sampGetGamestate()~=3 or not sampIsLocalPlayerSpawned() then return end
 local found,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if found and (a.gameNick or ''):lower()==(sampGetPlayerNickname(id) or ''):lower() then return id end
end
function A:line(k,text,preview)
 if not self.cfg.chats[k] or text=='' or text:find('%c') or #text>500 then return nil,'Проверьте текст фразы' end
 local phone=self:phone()
 if phone=='' and text:find('{phone}',1,true) then
  if not preview then return nil,'Укажите номер телефона' end
  phone='0000000'
 end
 local expanded=text:gsub('{phone}',phone)
 expanded=expanded:gsub('^%s*{slot[1-9]}%s*','')
 if expanded=='' or expanded:find('{slot',1,true) then return nil,'Метка в начале фразы, пример {slot7} Набор на 7 ранг' end
 local ok,raw=pcall(utf.decode,utf,expanded,'CP1251')
 if not ok or not raw or U.utf(raw)~=expanded then return nil,'Игра не поддерживает часть символов' end
 local full='/'..k..' '..raw
 if #full>144 then return nil,'Превышен лимит в 144 байта' end
 local offer=self.app and self.app.desk and self.app.desk.binder
 if offer and offer.lastSlot then
  local lower=require('JeffZamka.services.OrgParser').lower(raw)
  local tag=text:match('^%s*{slot([1-9])}')
  -- Explicit marker wins. Untagged ads must mention a single unambiguous rank.
  local match,finish,ambiguous
  for n,pos in lower:gmatch('%f[%d]([1-9])%s*%-?й?%s+ранг%f[^а-яёa-z0-9_]()') do
   if match and n~=match then ambiguous=true end
   if not match or tag==n then match=n;finish=pos-1 end
  end
  local rank=tag or (not ambiguous and match and not lower:match('в%s+фам') and not lower:match('в%s+семь') and not lower:find('виза',1,true) and match)
  if tag and match and tag~=match then rank=nil end
  local note=' (ласт слот)'
  if rank and offer:lastSlot(tonumber(rank)) and not lower:find('ласт слот',1,true) and #full+#note<=144 then
   local pos=(rank==match and finish) or #raw
   full='/'..k..' '..raw:sub(1,pos)..note..raw:sub(pos+1)
  end
 end
 return full
end
function A:stop(k)
 if k then self.running[k]=nil
 else
  if next(self.running) then self.running={} end
  self.number=nil
 end
 if not k or k=='vr' then self.vr=nil;self.payment=nil end
end
function A:rows()
 return self.sync and self.sync:rows() or self.cfg.ads
end
function A:reset()
 if self.sync then self.sync:reset() end
 self.askedNumber=nil
 self:stop();self.status=nil;self.app.window.piarEdit=nil
end
function A:edit(x)
 local shared=x.what~='options' and self.sync and self.sync.mode~='personal'
 if shared and not self.sync:editable() then self.status='Общий список доступен для чтения.';return end
 local cfg=norm(self.cfg.chats,shared and self:rows() or self.cfg.ads,self.cfg.limit)
 if x.what=='options' then
  local limit=int(x.limit,0,999999999)
  if not limit then self.status='Лимит за одно сообщение от 0 до 999999999';return end
  cfg.limit=limit
  for _,k in ipairs(self.names) do
   local c=x.chats[k]
   local delay,start=int(c.delay,30,86400),int(c.start_delay,0,86400)
   if not delay or not start then self.status='Пауза от 30 до 86400 с, старт от 0 до 86400 с';return end
   cfg.chats[k]={name=k,enabled=c.enabled,delay=delay,start_delay=start}
  end
  local key=self:profileKey()
  if key=='' then self.status='Сначала привяжите ник.';return end
  if x.autoPay and limit<1 then self.status='Укажите положительный лимит для автооплаты.';return end
  local old=self.prefs[key]
  self.prefs[key]={onLogin=x.onLogin==true,autoPay=x.autoPay==true,maxCost=limit}
  if not self:setPhone(x.phone,cfg) then self.prefs[key]=old;return end
  self.entrySeen=key
 elseif x.what=='remove' then
  if not cfg.ads[x.index] then return end
  table.remove(cfg.ads,x.index)
  if shared then
   self.status=nil;return self.sync:stage(cfg.ads)
  end
  if not self:save(cfg) then return end
 else
  local index=x.index or (#cfg.ads+1)
  if x.index and not cfg.ads[x.index] then return end
  local text=U.trim(x.text)
  local dest=channels(x.selected_chats)
  if #dest==0 and x.actual then self.status='Выберите хотя бы один чат';return end
  local line,why=self:line(dest[1] or 'fam',text,true)
  if not line then self.status=why;return end
  cfg.ads[index]={actual=x.actual,text=text,selected_chats=dest}
  if shared then
   self.status=nil;return self.sync:stage(cfg.ads)
  end
  if not self:save(cfg) then return end
 end
 self:stop()
 self.status='Сохранено. Для запуска сейчас нажмите «Запустить».'
 self.app.window.piarEdit=nil
end
function A:setPhone(value,cfg)
 local key=(self.app.auth.gameNick or ''):lower()
 if value~='' and (#value>12 or not value:match('^%d+$') or key=='') then self.status='Проверьте привязку ника и номер';return end
 local previous=self.phones[key]
 self.phones[key]=value
 if self:save(cfg or self.cfg) then return true end
 self.phones[key]=previous
end
function A:getNumber()
 local id=self:ready()
 if self.app.desk and self.app.desk.call then return say('Дождитесь звонка игроку.') end
 if not id or self.number then return say('Проверьте привязку ника или дождитесь ответа.') end
 if self.app.dialogs.job or self.app.sales.job or sampIsDialogActive() then return say('Меню занято.') end
 self.number={id=id,owner=self.app.auth.gameNick,gen=self.app.auth.generation,untilTime=os.time()+8}
 self.status='Ожидаю ответ /number'
 sampSendChat('/number '..id)
end
function A:message(line)
 local n=self.number
 if not n or n.gen~=self.app.auth.generation or os.time()>=n.untilTime then return end
 n.result=U.numberReply(line,n.id,n.owner) or n.result
end
-- Распознаёт окно оплаты рекламы. Возвращает 'ask' (Да/Нет) или 'pay' (Оплатить) и цену.
function A.adDialog(b1,b2,body,id,style,title)
 local P=require 'JeffZamka.services.OrgParser'
 -- значки сервера вида :CASH: или :u1a2b: содержат цифры, убираем их до поиска цены
 local function norm(s) return P.lower(P.clean((s or ''):gsub(':%a[%w_]*:',' '))):gsub('[ \t]+',' ') end
 local low=norm(body)
 local line=low:match('стоимость рекламного сообщения%s*:([^\n]*)')
 local num=line and line:match('^%s*%$?%s*(%d[%d%. ,]*)%s*%$?%s*$')
 local amount=num and tonumber((num:gsub('%D','')))
 local first=norm(b1)
 if first=='да' and norm(b2)=='нет' and low:find('ваше сообщение является рекламой',1,true) and low:find('vip',1,true) then
  -- 25620 shows "Информация" in the game but the actual caption is "{BFBBBA} ".
  -- Never infer payment from an ID, a blank title or generic Yes/No buttons alone.
  if id~=nil then
   local h=norm(title):gsub('%s*[:%.]$','')
   if style~=0 or (h~='информация' and not (id==25620 and h=='')) then return end
  end
  return 'ask',amount
 end
 if first=='оплатить' and line and (style==nil or style==0) then return 'pay',amount end
end
-- Последнее окно оплаты сохраняется для разбора, если что-то пойдёт не так
function A:dump(id,b1,b2,style,title,body)
 local st=self.app.storage
 if st.write and st.root then
  st:write(st.root..'vr_dialog.txt',table.concat({'id='..tostring(id),'style='..tostring(style),
   'title='..tostring(title),'b1='..tostring(b1),'b2='..tostring(b2),tostring(body)},'\n'))
 end
end
function A:dialog(id,b1,body,b2,title,style)
 local vr=self.vr
 if not vr or self.owner~=self.app.auth.generation or not allowed(self.app.auth,'vr') or os.time()>=vr.expires or not self.running.vr then return end
 local kind,amount=A.adDialog(b1,b2,body,id,style,title)
 require('JeffZamka.services.OrgParser').trace('vr','id=%s стиль=%s шаг=%s цена=%s лимит=%s',
  tostring(id),tostring(style),tostring(kind),tostring(amount),tostring(self:paymentLimit()))
 if not kind or (kind=='ask' and vr.asked) then return end
 self.vr=nil
 pcall(self.dump,self,id,b1,b2,style,title,body)
 local a=self.app
 local limit=self:paymentLimit()
 local function manual(why) self.status=why;say(why) end
 if limit==0 then return manual('Автооплата выключена: поставьте галочку, укажите лимит и нажмите «Сохранить».') end
 if not amount or amount<=0 then return manual('Не распознал цену. Пришлите файл JeffZamka/vr_dialog.txt') end
 if vr.asked and vr.amount~=amount then return manual('Цена рекламы изменилась. Проверьте сумму вручную.') end
 if amount>limit then return manual('Цена $'..amount..' выше лимита $'..limit..'.') end
 if a.sales.job or a.dialogs.job or (a.window and (a.window.open[0] or (a.window.panel and a.window.panel.open[0]) or
   (a.desk and a.desk.side and a.desk.side[0]))) or
  (sampIsChatInputActive and sampIsChatInputActive()) or (isPauseMenuActive and isPauseMenuActive()) then
  return manual('Открыто меню или чат: подтвердите оплату вручную.')
 end
 -- Only swallow this incoming dialog after the client actually accepted our response.
 local sent,result=pcall(sampSendDialogResponse,id,1,0,'')
 if sent and result~=false then
  if kind=='ask' then self.vr={expires=os.time()+8,asked=true,amount=amount} end
  say('Реклама подтверждена, цена $'..amount)
  return false
 end
 manual('Ответ не отправлен. Подтвердите оплату в окне игры.')
end
function A:choices(k)
 local choices={}
 for _,ad in ipairs(self:rows()) do
  if ad.actual then
   for _,name in ipairs(ad.selected_chats) do
    if name==k then choices[#choices+1]=ad.text end
   end
  end
 end
 return choices
end
function A:start(only)
 if self.sync and self.sync.mode=='draft' then return say('Выберите общий или личный список для запуска.') end
 if self.sync and self.sync.mode=='team' and (not self.sync.checked or self.sync.busy) then
  return say('Сначала /piar.sync или выберите «Мои фразы».')
 end
 local id=self:ready()
 if not id then return say('Нужен вход в игру и ник, привязанный к токену.') end
 local count,why=0,nil
 local now=os.time()
 for _,k in ipairs(self.names) do
  local c=self.cfg.chats[k]
  if (not only or only==k) and allowed(self.app.auth,k) and c.enabled and not self.running[k] then
   local pool=self:choices(k)
   local good=#pool>0
   for _,t in ipairs(pool) do
    local line,e=self:line(k,t)
    if not line then why=e;good=false;break end
   end
   if good then
    self.running[k]={pool=pool,index=1,when=math.max(now+c.start_delay,self.due[k] or 0)}
    count=count+1
   end
  end
 end
 self.owner=self.app.auth.generation;self.id=id
 self.status='Запущено чатов: '..count..(why and ('. '..why) or (count==0 and '. Проверьте фразы, права и активные чаты.' or ''))
 say(self.status)
end
function A:blocked()
 local a=self.app
 if a.desk and a.desk.call then return true end
 return (a.desk and a.desk.binder and (a.desk.binder.job or a.desk.binder.pending)) or (a.desk and a.desk.side and a.desk.side[0]) or (a.desk and a.desk.chat and a.desk.chat:waiting()) or a.window.open[0] or (a.window.panel and a.window.panel.open[0]) or a.dialogs.job or a.sales.job or a.sales.after
  or a.family.task or a.logger.details.pending or (a.reference and (a.reference.job or #a.reference.queue>0))
  or sampIsChatInputActive() or sampIsDialogActive() or (isPauseMenuActive and isPauseMenuActive())
end
function A:update()
 self:entry(os.time())
 if not next(self.running) and not self.number then return end
 local now=os.time()
 if self.number then
  local n=self.number
  if n.gen~=self.app.auth.generation or not self.app.auth.connected or now>=n.untilTime then
   self.number=nil;self.status='Нет ответа /number. Введите номер вручную.'
  elseif n.result then
   self.number=nil
   if self:ready()==n.id and self:setPhone(n.result) then
    self.status='Номер сохранён для '..n.owner;say(self.status)
    local edit=self.app.window.piarEdit
    if edit then edit.phoneReload=true end
   end
  end
  return
 end
 if self.owner~=self.app.auth.generation or not self.app.auth.ok or not self.app.auth.connected then return self:stop() end
 if now==self.tick and not self.payment then return end
 self.tick=now
 if not self.id or self:ready()~=self.id then return self:stop() end
 if self.vr and now>=self.vr.expires then self.vr=nil end
 if self.vr or now<(self.nextLine or 0) or self:blocked() then return end
 for _,k in ipairs(self.names) do
  local r=self.running[k]
  if r and not allowed(self.app.auth,k) then self:stop(k)
  elseif r and now>=r.when then
   local offer=self.app.desk and self.app.desk.binder
   local valid=false
   for i=1,#r.pool do
    local rank=r.pool[r.index]:match('^%s*{slot([1-9])}')
    if not rank or offer and offer:free(tonumber(rank),true)==true then valid=true;break end
    r.index=r.index%#r.pool+1
   end
   if not valid then r.when=now+30;self.status='Жду свободный слот и свежую сводку.';return end
   local line,why=self:line(k,r.pool[r.index])
   if not line then self.status=why;return self:stop(k) end
   r.index=r.index%#r.pool+1
   self.due[k]=now+self.cfg.chats[k].delay;r.when=self.due[k];self.nextLine=now+5
   if k=='vr' and self:paymentLimit()>0 then self.vr={expires=now+10} end
   self.app.botSend=true
   local ok=sampSendChat(line)
   self.app.botSend=nil
   if ok==false then self:stop(k);self.status='Игра отклонила /'..k end
   return
  end
 end
end
function A:statusLine(k)
 local r=self.running[k]
 return '/'..k..'    '..(r and ('через '..math.max(0,r.when-os.time())..' с') or 'остановлен')
end
function A:command(x)
 if x.op=='stop' or x.op=='start' then self.entrySeen=self:profileKey() end
 if x.op=='stop' then self:stop(x.key);self.status='Остановлено';return end
 if not allowed(self.app.auth,'vr') then return say('Нужна авторизация зама.') end
 if self.sync and (x.op=='mode' or x.op=='publish' or x.op=='discard' or x.op=='sync' or x.op=='rebase' or x.op=='stage') then
  return self.sync:command(x)
 end
 if x.op=='edit' then return self:edit(x) end
 if x.op=='start' then return self:start(x.key) end
 if x.op=='number' then return self:getNumber() end
 if x.op=='menu' then
  local w=self.app.window;w.page='piar';w.panel.open[0]=false;w.open[0]=true
 elseif x.op=='phone' then say('Номер: '..self:phone())
 else
  for _,k in ipairs(self.names) do
   if not x.key or x.key==k then
    local t=self:choices(k)
    if x.op=='preview' then
     if t[1] then local line,err=self:line(k,t[1]);say(line or err) end
    else say(self:statusLine(k)..' | фраз: '..#t) end
   end
  end
 end
end
function A:register()
 for key,op in pairs({sync='sync',menu='menu',enable='start',start='start',stop='stop',status='status',
  info='status',getmynumber='number',mynumber='phone',test='preview'}) do
  local cmd,what=key,op
  sampRegisterChatCommand('piar.'..cmd,function(arg)
   local k=U.trim(arg):lower():gsub('^/','')
   if cmd=='start' and k=='' then return say('/piar.start vr | rb | fam | al') end
   if k~='' and not self.cfg.chats[k] then return say('Укажите vr, rb, fam или al.') end
   self.app:push('piar',{op=what,key=k~='' and k or nil})
  end)
 end
end
return A
