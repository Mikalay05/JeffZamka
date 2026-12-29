local I=require 'mimgui'
local ffi=require 'ffi'
local U=require 'JeffZamka.core.Util'
local R=require 'JeffZamka.services.Reports'
local N=require 'JeffZamka.services.Notices'
local UI={}
local function buf(n,s)
 local b=I.new.char[n]()
 if s then ffi.copy(b,s,math.min(n-1,#s)) end
 return b
end
local function read(b) return U.trim(ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')) end
local function text(s) I.TextUnformatted(U.utf(s)) end
local function raw(s) I.TextUnformatted(U.present(s)) end
local function field(id,b,n)
 I.PushItemWidth(n);I.InputText('##desk'..id,b,ffi.sizeof(b),0);I.PopItemWidth()
end
local function btn(s,x) return I.Button(U.utf(s),I.ImVec2(x or 134,26)) end
local function tone(w,s,c) w.theme:text(U.utf(s),c or 'muted') end
local function copy(q)
 local t={};for k,v in pairs(q) do t[k]=v end
 return t
end
function UI.name(w,n,key,width)
 n=U.present(n)
 if n:match('^[%w_]+$') and #n<=24 then
  if btn(n..'##look'..key,width or 145) then w.app.desk:push('lookup',{nick=n}) end
 else text('-') end
end
local function nav(w,t,id,title,x)
 if w:tab(title,id,t.tab,x) then t.tab=id end
end
local function evidence(w,url,key,title)
 if U.present(url)=='' then tone(w,title..'   /   без снимка','warning')
 else
  if btn('Открыть   '..title..'##shot'..key,240) then w.app.desk:push('link',url) end
  I.SameLine();if btn('Копировать##copyshot'..key,125) then w.app:push('copy',url) end
 end
end
function UI.deal(w,r)
 if type(r.deal)~='table' then return end
 local x=r.deal
 tone(w,R.kind(x.kind)..'   /   '..x.deputy..'   /   ранг '..x.rank..'   /   '..x.days..' дн.','accent')
 text('Цена '..R.amount(x.agreed)..'   |   Система '..R.amount(x.system_paid)..'   |   Склад '..R.amount(x.share+x.extra))
end
local function reportBody(w,s,profile,kk)
 local d=w.app.desk
 local r=profile and d.profile or d.reports
 if r.note then tone(w,r.note,'accent') end
 if r.export then
  if btn('Отменить экспорт',197) then d:push('cancel') end
  return
 end
 local p=r.page
 if not p or r.busy then return end
 local q=r.query
 local function amount(n) return R.amount(n,kk) end
 local function page(delta)
  local b=copy(q);b.offset=math.max(0,(q.offset or 0)+delta);b.asof=p.asof
  d:push(profile and 'profile' or 'report',b)
 end
 I.Separator()
 tone(w,q.from..'   -   '..q.to..' МСК    /    '..p.count..' записей'..(p.all and '    /    Сводка' or q.scope=='org' and '    /    Мои сделки' or ''),'muted')
 if q.scope~='staff' then
  tone(w,'Продано рангов   '..p.sold..'      Сумма   '..amount(p.gross)..'      Продлений   '..p.renewals,'positive')
  text('Все операции   '..amount(p.total)..'    /    Система   '..amount(p.system)..'    /    На склад   '..amount(p.expected))
 end
 if q.offset>0 and btn('< Назад##page') then page(-30) end
 if q.offset>0 and q.offset+30<p.count then I.SameLine() end
 if q.offset+30<p.count and btn('Далее >##page') then page(30) end
 if p.count==0 then return text('За этот период записей нет.') end
 tone(w,'  Дата МСК               Заместитель              Игрок                        Ранг     Операция                 Цена')
 for i,row in ipairs(p.items) do
  local key=tostring(row.id)
  local open=r.open==key
  if btn((open and '- ' or '+ ')..row.stamp:sub(6,16)..'##expand'..key,119) then r.open=not open and key or nil end
  I.SameLine(130);UI.name(w,row.deputy,'a'..key,142)
  I.SameLine(280);UI.name(w,row.player,'p'..key,142)
  I.SameLine(432);text(U.present(row.rank_no))
  I.SameLine(468);tone(w,R.kind(row.kind),'accent')
  I.SameLine(629);text(row.kind=='salary_change' and '-' or amount(row.agreed))
  if row.kind=='salary_change' then
   raw(U.present(row.title)..U.utf('     /    Было  ')..R.amount(row.old_salary)..U.utf('   /   Теперь   ')..R.amount(row.new_salary))
  end
  if row.kind~='salary_change' and row.kind~='family_exit' then
   if btn('#'..key:sub(1,8)..'##detail'..key,119) then w.app.desk:push('work',{action='receipt',id=key}) end
   if not open and not row.kind:find('family_',1,true) then
    local function quick(url,title,id)
     if U.present(url)=='' then tone(w,title..'  -','warning')
     elseif btn(title..'##quick'..key..id,124) then w.app.desk:push('link',url) end
    end
    I.SameLine();quick(row.shot,'Снимок','s')
    for k,p in ipairs(row.deposits or {}) do
     if k%4~=0 then I.SameLine() end
     quick(p.url,'Взнос '..k,k)
    end
   end
   if tonumber(row.previous_rank) then text('Прежний ранг    '..row.previous_rank) end
   if type(row.recovery)=='string' and row.recovery~='' then raw(U.utf('Восстановление    ')..row.recovery) end
  end
  if open then
   tone(w,row.stamp..'    '..U.present(row.deputy)..'  >  '..U.present(row.player)..'    '..R.kind(row.kind),'positive')
   if row.kind:find('family_',1,true) then
    raw(U.utf('Ранг   ')..U.present(row.old_rank)..' > '..U.present(row.rank_no)..' '..U.present(row.title))
   elseif row.kind~='salary_change' then
    text('Дни   '..U.present(row.days)..'    Цена   '..amount(row.agreed)..'    Система   '..amount(row.system_paid))
    text('Склад   '..amount(row.share)..' ('..row.percent..'%)   +   '..amount(row.extra)..'     Внесено   '..amount(row.paid))
    tone(w,'Осталось   '..amount(row.share+row.extra-row.paid),row.share+row.extra==row.paid and 'positive' or 'warning')
    evidence(w,row.shot,key,'Снимок продажи')
    for n,pay in ipairs(row.deposits or {}) do
     text(pay.stamp..'   '..pay.payer..'   +'..amount(pay.amount)..(pay.via=='chat' and '   /   Чат' or '   /   Вручную'))
     evidence(w,pay.url,key..n,'Взнос '..n)
    end
   end
   I.Separator()
  end
 end
end
local function setPeriod(s,n)
 local from,to=R.range(n);s.from=buf(12,from);s.to=buf(12,to)
end
function UI.report(w,s,d)
 local a=w.app.auth.roles
 local r=d.reports
 local org=a.org or a.leader or a.admin or a.accessAdmin
 local family=a.family or a.accessAdmin
 if w.reportOwner~=w.page then
  s.from=nil;s.kind=nil;s.auto=false;s.picking=false;w.reportOwner=w.page
  if not r.export then r:cancel();r.page=nil end
 end
 if not s.from then
  setPeriod(s);s.actor=buf(25);s.who=buf(25);s.tab=org and 'org' or 'family';s.kk=I.new.bool(false);s.asc=I.new.bool(false)
 end
 local function query(export)
  return {from=read(s.from),to=read(s.to),deputy=s.tab~='staff' and read(s.actor) or '',player=s.tab~='staff' and read(s.who) or '',scope=s.tab,sort=s.asc[0] and 'asc' or 'desc',
    export=export,kk=s.kk[0],offset=0,kind=s.kind}
 end
 w:heading('Итоговый отчёт    /    '..((a.leader or a.accessAdmin or a.admin) and 'Сводка' or 'Операции'))
 local was=s.tab
 if org then nav(w,s,'org','Фракция',145);I.SameLine();nav(w,s,'staff','Изменения ЗП',172) end
 if family then if org then I.SameLine() end;nav(w,s,'family','Семья',133) end
 if was~=s.tab then s.kind=nil;r.page=nil;r:cancel();s.auto=false end
 text('С');I.SameLine();field('from',s.from,114);I.SameLine();text('по');I.SameLine();field('to',s.to,114)
 I.SameLine();if btn('Эта неделя',119) then setPeriod(s);s.auto=false end
 I.SameLine();if btn('30 дней',91) then setPeriod(s,30);s.auto=false end
 I.SameLine();I.Checkbox(U.utf('Сначала старые'),s.asc)
 if s.tab~='staff' then
  text('Зам');I.SameLine();field('deputy',s.actor,145);I.SameLine();text('Игрок');I.SameLine();field('player',s.who,142)
  I.SameLine();I.Checkbox(U.utf('Суммы в kk'),s.kk)
  I.SameLine();if btn(s.kind and R.kind(s.kind) or 'Все типы',145) then s.picking=not s.picking end
  if s.picking then
   local types=s.tab=='family' and {'family_sale','family_rank','family_exit'} or {'discount','rent','renew','loyal','visa','free','reissue'}
   if btn('Все##filters',125) then s.kind=nil;s.picking=nil end
   for i,k in ipairs(types) do if i%4~=0 then I.SameLine() end;if btn(R.kind(k)..'##filter'..k,151) then s.kind=k;s.picking=nil end end
  end
 end
 if not s.auto and not r.busy and not r.export then s.auto=true;d:push('report',query(false)) end
 if btn('Сформировать',146) and not r.busy and not r.export then d:push('report',query(false)) end
 I.SameLine();if btn('Экспорт в Excel',164) and not r.busy and not r.export then d:push('report',query(true)) end
 I.SameLine();tone(w,'+ откроет состав платежей и снимки')
 if s.tab=='org' and w.app.csv then
  if btn('Отчет для таблицы  /  CSV',235) then local q=query(false);q.section='sheet';d:push('csv',q) end
  I.SameLine();if btn('Подробный CSV',160) then local q=query(false);q.section='sheet_plus';d:push('csv',q) end
  if w.app.csv.status then tone(w,w.app.csv.status,'accent') end
 end
 reportBody(w,s,false,s.kk[0])
end
function UI.profile(w,s,d)
 w:heading('История игрока    /    по точному нику')
 local v=d.dossier
 s.nick=s.nick or buf(25,v and v.nick)
 field('exactNick',s.nick,220);I.SameLine()
 if btn('Найти',111) then d:push('lookup',{nick=read(s.nick)}) end
 I.SameLine();if btn('Офлайн-состав',178) then w.page='offline' end
 if not v then return tone(w,'Игрок может быть офлайн. Введите полный ник или нажмите на него в отчёте.') end
 v.lo=v.lo or buf(12,v.from);v.hi=v.hi or buf(12,v.to)
 text('С');I.SameLine();field('plfrom',v.lo,113);I.SameLine();text('по');I.SameLine();field('plto',v.hi,113)
 I.SameLine();if btn('Применить период',194) then d:push('lookup',{nick=v.nick,from=read(v.lo),to=read(v.hi)}) end
 tone(w,v.nick..'    /    '..v.from..'  -  '..v.to..' МСК','accent')
 if w:tab('Кадры и семья','history',v.mode,183) then v.mode='history' end
 I.SameLine();if w:tab('Сделки и ранги','trade',v.mode,184) then v.mode='trade' end
 if v.mode=='trade' then return reportBody(w,s,true,false) end
 if v.status then return tone(w,v.status) end
 text('Найдено   '..(v.count or 0))
 if v.offset>0 then I.SameLine();if btn('< Назад') then d:push('lookup',{nick=v.nick,offset=v.offset-30}) end end
 if v.offset+30<(v.count or 0) then I.SameLine();if btn('Далее >') then d:push('lookup',{nick=v.nick,offset=v.offset+30}) end end
 local labels=require('JeffZamka.services.Journals').labels
 for _,r in ipairs(v.rows or {}) do
  I.Separator()
  tone(w,r.moscow_time..'    '..(labels[r.journal] or r.journal),'accent')
  text(U.present(r.actor_nick)..'  >  '..U.present(r.player_nick)..(tonumber(r.rank_after) and '    Ранг '..r.rank_after or '')..(tonumber(r.amount) and type(r.deal)~='table' and '    '..R.amount(r.amount) or ''))
  if U.present(r.reason)~='' then raw(r.reason) end
  UI.deal(w,r)
 end
end

function UI.offline(w,s,d)
 w:heading('Офлайн    /    Состав организации')
 local o=d.offline
 if btn('Прочитать /lmenu',184) then d:push('offline') end
 I.SameLine();tone(w,o.note or 'Только чтение. Выбор игрока откроет историю.')
 local p=w.app.terms and w.app.terms.policy
 local threshold=tonumber(p and p.inactive_days) or 60
 if btn((o.inactive and '[x] ' or '[ ] ')..'Неактивные от '..threshold..' дн.##inactive',234) then
  o.inactive=not o.inactive;o.index=1
 end
 I.SameLine()
 if btn((o.noRent and '[x] ' or '[ ] ')..'Без аренды##norent',166) then o.noRent=not o.noRent;o.index=1 end
 I.SameLine();tone(w,'Без аренды = в ранге нет срока в днях.')
 if not o.all then return end
 s.filter=s.filter or buf(25)
 text('Поиск');I.SameLine();field('filter',s.filter,172)
 local filter=read(s.filter):lower()
 if filter~=s.last then s.last=filter;o.index=1 end
 if o.threshold~=threshold then o.index=1;o.threshold=threshold end
 local rows=o:filtered(filter,threshold)
 local pages=math.max(1,math.ceil(#rows/14))
 o.index=math.min(o.index,pages)
 I.SameLine();if btn('<',54) then o.index=math.max(1,o.index-1) end
 I.SameLine();text(o.index..' / '..pages);I.SameLine();if btn('>',54) then o.index=math.min(pages,o.index+1) end
 I.SameLine();tone(w,'Найдено   '..#rows)
 I.Separator();tone(w,'Ник игрока                           Последний вход            Ранг и срок                                                За неделю')
 for n=(o.index-1)*14+1,math.min(o.index*14,#rows) do
  local r=rows[n]
  UI.name(w,r.nick,'off'..n,181);I.SameLine(199);text(r.last);I.SameLine(352);text(r.rank);I.SameLine(629);text(r.avg)
 end
end
-- The game renders :u...: tokens. ImGui needs its own coloured dots.
local function quote(w,line,colour)
 local pos=1
 while true do
  local first,last,code=line:find('(:u1f%x%x%x:)',pos)
  if not first then break end
  local green=code==':u1f7e2:'
  if not green and code~=':u1f534:' then break end
  if first>pos then tone(w,line:sub(pos,first-1),colour);I.SameLine(0,0) end
  if I.GetWindowDrawList and I.GetCursorScreenPos and I.Dummy and I.GetTextLineHeight then
   local h=I.GetTextLineHeight();local p=I.GetCursorScreenPos()
   I.GetWindowDrawList():AddCircleFilled(I.ImVec2(p.x+h/2,p.y+h/2),h*0.36,green and 0xFF72CF36 or 0xFF5757EB,18)
   I.Dummy(I.ImVec2(h,h))
  else tone(w,'•',green and 'positive' or 'negative') end
  pos=last+1
  if pos>#line then return end
  I.SameLine(0,0)
 end
 tone(w,line:sub(pos),colour)
end
function UI.binder(w,s,d)
 tone(w,'По прайсу БД    {Цена7}    {Выкуп5}    {Аренда7}    {Слот7}    {ЗП7}')
 local b=d.binder
 w:heading('Общий биндер    /    Цены и зарплаты')
 if not b:may() then return tone(w,'Нет доступа к справочнику организации.') end
 if btn('Обновить из БД',171) then d:push('sync') end
 I.SameLine();if btn('Назвать все   /zp',176) then d:push('zp',{}) end
 I.SameLine();if btn('Стоп   /zpstop',154) then d:push('stop') end
 if b.busy then tone(w,'Синхронизация...') end
 if b.note then tone(w,b.note,'accent') end
 local v=b.data
 if not v then return end
 tone(w,'Слоты   '..(v.ref.slots and v.ref.slots.at or '-')..'    /    ЗП   '..(v.ref.salary and v.ref.salary.at or '-')..' МСК    /    Версия '..v.rev)
 if not v.ref.slots or not v.ref.slots.rows or not next(v.ref.slots.rows) then
  tone(w,'В БД нет слотов. В справочнике нажмите «Записать слоты».','warning')
 elseif not b:recentSlots() then
  tone(w,'Слоты по последней записи БД. Для автопиара по рангам нужна свежая проверка.','warning')
 end
 if not v.ref.salary or not v.ref.salary.rows or not next(v.ref.salary.rows) then
  tone(w,'В БД нет зарплат. Записать их может лидер или администратор БД.','warning')
 end
 tone(w,'Обычный чат игры. Строки идут раз в 2 секунды. Отдельный ранг   /zp7')
 local f=b.form
 if v.editable and not f and btn('Изменить общий текст',226) then
  b.form={rows={},rev=v.rev}
  for i,p in ipairs(v.phrases) do b.form.rows[i]=buf(360,p) end
 end
 if f then
  tone(w,'{ЗП7} и {Слот7} в любой строке. Для текущего ранга — {ЗП} и {Слот}.')
  tone(w,'До 140 знаков в шаблоне и 144 байт после замены. Пример для 7 ранга')
  for i,p in ipairs(f.rows) do
   text(tostring(i));I.SameLine(34);field('phrase'..i,p,650)
   if i==7 or (I.IsItemActive and I.IsItemActive()) then
    local ok,preview=pcall(function()return b:expand(require('encoding').UTF8:decode(read(p),'CP1251'),i<=8 and i or nil,i<=8) end)
    if ok then quote(w,preview,#preview>144 and 'warning' or 'positive') end
   end
  end
  if btn('Сохранить для всех',196) and not b.busy then
   local rows={};for i,p in ipairs(f.rows) do rows[i]=read(p) end
   d:push('sync',{rows=rows,rev=f.rev})
  end
  I.SameLine();if btn('Отмена') then b.form=nil end
 else
  for i=1,8 do
   if btn('/zp'..i,75) then d:push('zp',{rank=i}) end
   I.SameLine(91)
   local available=b:free(i)
   quote(w,b:price(i),available==true and 'positive' or available==false and 'negative' or 'muted')
  end
  for i=9,#v.phrases do quote(w,b:expand(require('encoding').UTF8:decode(v.phrases[i],'CP1251')),'text') end
 end
end
function UI.chat(w,s,d)
 require('JeffZamka.ui.Conversation').draw(w,false)
end
function UI.settings(w)
 require('JeffZamka.ui.Conversation').settings(w)
 local m=N.mode()
 tone(w,'Уведомления продаж, взносов и доплат')
 for i,p in ipairs({{'overlay','На экране'},{'chat','В чате'},{'quiet','Отключить'}}) do
  if i>1 then I.SameLine() end
  if w:tab(p[2],p[1],m,166) then w.app.desk:push('alerts',p[1]) end
 end
 tone(w,'Alt+M   меню     /     Alt+J   игрок     /     ПКМ + Alt+J   по прицелу')
 tone(w,'Клавиши чата настраиваются выше.')
 tone(w,'Смена ЗП остаётся важным напоминанием. Состояние платежа доступно в карточке.')
end
function UI.draw(w,page)
 if not w.app.auth.connected then return text('Нет связи') end
 w.workspace=w.workspace or {}
 UI[page](w,w.workspace,w.app.desk)
end
return UI
