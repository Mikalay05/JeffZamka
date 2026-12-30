local U=require 'JeffZamka.core.Util'
local encoding=require 'encoding'
local N=require 'JeffZamka.services.Notices'
local P=require 'JeffZamka.services.OrgParser'
local B={};B.__index=B
local BACKGROUND,ACTIVE,RETRY=300,90,30
local function money(n)
 if not n then return 'нет данных' end
 if n%1000~=0 then return string.format('%.0f',n) end
 if n<1000000 then return n/1000 ..'к' end
 return string.format('%.3f',n/1000000):gsub('0+$',''):gsub('%.$','')..'кк'
end
function B.new(app)
 return setmetatable({app=app,gen=app.auth.generation,number=0},B)
end
function B:may()
 local a=self.app.auth
 return a.ok and a.connected and (a.roles.org or a.roles.leader or a.roles.accessAdmin)
end
function B.rowAt(source,n)
 local rows=type(source)=='table' and source.rows
 if type(rows)~='table' or not n then return end
 local r=rows[n]
 if type(r)=='table' and tonumber(r.rank or n)==n then return r end
 for _,v in ipairs(rows) do if type(v)=='table' and tonumber(v.rank)==n then return v end end
end
function B:recentSlots()
 local s=self.data and self.data.ref and self.data.ref.slots
 local age=type(s)=='table' and tonumber(s.age)
 return age and self.at and age+math.max(0,os.time()-self.at)<=1800
end
-- Use the last recorded roster for quotes. Unattended ads still need a fresh roster.
function B:free(n,forAd)
 if forAd and not self:recentSlots() then return end
 local r=B.rowAt(self.data and self.data.ref and self.data.ref.slots,n)
 if not r then return end
 if r.unlimited==true then return true end
 if tonumber(r.used) and tonumber(r.limit) then return tonumber(r.used)<tonumber(r.limit) end
end
function B:expand(text,n,legacy)
 local lower=P.lower
 local ref=self.data.ref
 local function slot(r)
  if not r or r>9 then return 'слоты не указаны' end
  local free=self:free(r)
  if free==nil then return 'слоты уточняются' end
  return free and ':u1f7e2:' or ':u1f534: мест нет'
 end
 local function salary(r)
  local x=B.rowAt(ref.salary,r)
  return x and tonumber(x.amount) and money(tonumber(x.amount)) or 'уточняется'
 end
 local used=false
 local line=text:gsub('%{([^{}]+)%}',function(key)
  local label,idx=lower(key):match('^(%D+)(%d*)$')
  local k=tonumber(idx) or n
  if k and k>0 and k<=10 then
   if self.app.terms and (label=='цена' or label=='аренда' or label=='выкуп') then used=true;return self.app.terms:line(k,label) end
   if label=='зп' then used=true;return salary(k) end
   if label=='слот' then used=true;return slot(k) end
  end
  return '{'..key..'}'
 end)
 if legacy and not used then
  return (n==10 and '' or slot(n)..' | ')..line..' | зарплата '..salary(n)..'/час'
 end
 return line
end
function B:price(n)
 if not self.data then return end
 local phrase=n<=8 and self.data.phrases[n]
 local raw=phrase and encoding.UTF8:decode(phrase,'CP1251') or n..' ранг'
 if self.app.terms and raw:match('^%s*%d+%s+ранг') and (raw:match('%d+кк') or raw:match('%d+kk')) and not raw:find('{',1,true) then raw='{Слот} | {Цена} | ЗП {ЗП}/час' end
 return self:expand(raw,n,true)
end
function B:stop(note)
 self.number=self.number+1;self.pending=nil;self.job=nil
 if note then self.note=note;N.say(note) end
end
function B:execute(request)
 if request.number~=self.number then return end
 local a=self.app.auth
 if not self:may() or request.gen~=a.generation then return end
 local lines={}
 if request.rank then lines[1]=self:price(request.rank)
 else
  for i=1,8 do lines[i]=self:price(i) end
  for i=9,#self.data.phrases do lines[i]=self:expand(encoding.UTF8:decode(self.data.phrases[i],'CP1251')) end
 end
 for _,s in ipairs(lines) do
  if s:find("[{}]") or #s>144 or s:find('%c') or s:match('^%s*[/.!@]') then return self:stop('Проверьте длину фраз и символы.') end
 end
 self.job={lines=lines,target=request.target,gen=a.generation,next=0,index=1,expires=os.time()+210}
 self.note='Расценки готовы. Остановка /zpstop'
end
function B:sync(edited)
 if not self:may() or self.busy then return end
 local a=self.app.auth;local gen=a.generation
 local b={action='binder'}
 if edited then
  if not self.data or not self.data.editable or self.data.rev~=edited.rev then self.note='Версия изменилась. Обновите список.';return end
  b.phrases=edited.rows;b.rev=edited.rev
 end
 self.busy=true;self.session=a.session
 local session=self.session
 P.trace('binder','БД: %s',edited and 'сохранение фраз' or 'загрузка цен, слотов и ЗП')
 self.app.http:request(a.token,b,function(status,d)
  self.busy=false
  if gen~=a.generation or gen~=self.gen or session~=a.session or
   (self.app.desk and self.app.desk.binder~=self) or not self:may() then return end
  if type(d)~='table' then d={} end
  if status==401 and d.error=='token' then a:observe(status,d) end
  if status~=200 or d.success==false or type(d.phrases)~='table' or #d.phrases<8 or type(d.ref)~='table' then
   P.trace('binder','БД: отказ HTTP %s',tostring(status))
   self.note=status==409 and 'Версия изменилась. Отмените правку и обновите список.' or status==400 and 'Проверьте длину и символы фраз.' or 'Биндер / HTTP '..status..' '..U.present(d.error)
   self.failed=self.note;self.nextSync=os.time()+(edited and BACKGROUND or RETRY)
   if self.pending then return self:stop(self.note) end
   return
  end
  self.data=d;self.at=os.time();self.failed=nil;self.nextSync=self.at+BACKGROUND
  if self.app.terms and d.terms then self.app.terms:apply(d.terms) end
  local r=self.app.reference
  if r and r.fromBinder then r:fromBinder(d.ref) end
  P.trace('binder','БД: слоты %s, ЗП %s',U.present(d.ref.slots and d.ref.slots.at),U.present(d.ref.salary and d.ref.salary.at))
  self.note=edited and 'Общие фразы сохранены.' or 'Сводка обновлена.'
  if edited then self.form=nil end
  local j=self.pending;self.pending=nil
  if j and os.time()<j.expires then self:execute(j) end
 end)
end
function B:start(n,target)
 if not self:may() or self.job or self.pending then return N.say('Проверьте права и остановите предыдущий бинд.') end
 self.pending={rank=n,target=target,gen=self.app.auth.generation,number=self.number,expires=os.time()+16}
 self:sync()
end
function B:observe(line)
 local j=self.job
 if not j or not j.last or os.time()-j.last>2 or not P.lower(line):match('^%[ошибка%]%s*не флуди[!%.]*%s*$') then return end
 local i=j.index-1
 if j.retried==i then return self:stop('Сервер повторно отклонил строку '..i..'. Биндер остановлен.') end
 j.index=i;j.last=nil;j.retried=i;j.next=os.time()+7
 self.note='Антифлуд. Повтор строки '..i..' через 7 секунд.'
end
function B:tick()
 if not self:may() then
  self.nextSync=0
  if self.job or self.pending then self:stop() end
  return
 end
 local app=self.app;local now=os.time()
 local j=self.job
 if not j then
  if self.pending and now>=self.pending.expires then self:stop('Справочник не ответил.') end
  if self.busy then return end
  -- Http serializes requests. Enqueue once even when the login or news queue is busy.
  if now>=(self.nextSync or 0) or self.session~=app.auth.session then return self:sync() end
  if self.at and not self.failed and now-self.at>=ACTIVE then
   local w=app.window
   if w.open[0] and (w.page=='binder' or w.page=='reference') then return self:sync() end
   if app.piar and app.piar.running and next(app.piar.running) and now>=(self.checkAds or 0) then
    self.checkAds=now+5
    for _,r in pairs(app.piar.running) do
     for _,p in ipairs(r.pool) do if p:find('{slot',1,true) then return self:sync() end end
    end
   end
  end
  return
 end
 if now>=j.expires or j.gen~=app.auth.generation or j.target and
  (not sampIsPlayerConnected(j.target.id) or sampGetPlayerNickname(j.target.id)~=j.target.nick) then return self:stop('Бинд прерван. Проверьте собеседника.') end
 if j.index>#j.lines then
  if now>=j.last+3 then self:stop('Расценки отправлены.') end
  return
 end
 if now<j.next or sampIsChatInputActive() or sampIsDialogActive() or not sampIsLocalPlayerSpawned() or app.dialogs.job
  or app.sales.job or app.sales.after or app.sales.explain or app.family.task or (isPauseMenuActive and isPauseMenuActive()) then return end
 if sampSendChat(j.lines[j.index])==false then return self:stop('Фраза отклонена игрой.') end
 j.index=j.index+1;j.last=now;j.next=now+4
end
return B
