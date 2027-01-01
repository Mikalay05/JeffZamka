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
     local role=pay.payer==row.player and 'Покупатель ' or pay.payer==row.deputy and 'Зам. ' or 'Взнос '
     text(pay.stamp..'   '..role..pay.payer..'   +'..amount(pay.amount)..(pay.via=='chat' and '   /   Чат' or '   /   Вручную'))
     evidence(w,pay.url,key..n,'Взнос '..n)
     for _,e in ipairs(row.extra_shots or {}) do if e.proof==pay.id then evidence(w,e.url,e.id,'Доп. снимок') end end
    end
    for _,e in ipairs(row.extra_shots or {}) do if e.proof==row.id then evidence(w,e.url,e.id,'Доп. снимок') end end
   end
   I.Separator()
  end
 end
end
local function setPeriod(s,n)
 local from,to=R.range(n);s.from=buf(12,from);s.to=buf(12,to)
end
function UI.confirmDeposit(w)
 local r=w.app.sales.payments.review
 local q=r.watch
 local limit=math.min(r.actual,q.n)
 w:heading('Зачёт взноса   /   '..q.nick..'   /   #'..q.s.body.id:sub(1,8))
 text('По договорённости   '..R.amount(q.n)..'    |    В чате семьи   '..R.amount(r.actual))
 tone(w,'Сумма отличается. Сколько зачесть по этой сделке?','warning')
 r.input=r.input or buf(24,tostring(limit))
 text('Зачесть');I.SameLine();field('credit',r.input,196)
 local n=require('JeffZamka.services.TradeParser').money(require('encoding').UTF8:decode(read(r.input),'CP1251'),false)
 if n and n>0 and n<=limit then
  text('Остаток покупателя   '..R.amount(q.n-n)..'    |    Вне сделки   '..R.amount(r.actual-n))
  if btn('Подтвердить '..R.amount(n),248) then w.app.desk:push('review',{review=r,n=n}) end
  I.SameLine()
 else tone(w,'Введите целую сумму от 1 до '..R.amount(limit)..'.','warning') end
 if btn('Не учитывать взнос',218) then w.app.desk:push('review',{review=r}) end
 tone(w,'Деньги не переводятся. Изменится только учёт платежей. Если пропустить, резерв сохранится.')
end
local labels={new='Новая',written='Загружено',exists='Уже в таблице',changed='Изменена после выгрузки',
 stale='Есть новые данные. Сформируйте отчёт заново',legacy='Похожа на старую',inactive='Зам неактивен',unmapped='Нет зама',missing_sheet='Нет листа',ambiguous='Проверьте лист',conflict='Проверьте ID'}
local function publishing(w,p,d)
 local csv=w.app.csv
 local q=p.q
 w:heading('Загрузка в Google Таблицы   /   '..q.from..' - '..q.to)
 text('Зам   '..(q.deputy~='' and q.deputy or 'все')..'    /    Игрок   '..(q.player~='' and q.player or 'все')..'    /    '..(q.kind and q.kind~='' and R.kind(q.kind) or 'Все типы'))
 if p.status then tone(w,p.status,p.mode=='error' and 'warning' or 'accent') end
 if p.mode=='write' then
  if not p.stop and btn('Остановить после текущей части',300) then
   if p.busy then p.stop=true else p.mode='ready';p.status='Остановлено. Добавлено '..p.added end
  end
  return
 end
 if btn('К отчёту',128) then csv.publish=nil;return end
 if p.mode=='preview' then return end
 I.SameLine();if btn('Повторить сверку',167) then d:push('preview',copy(q));return end
 if p.mode=='error' then return end
 local count,already,special,stale=0,0,0,0
 for _,v in ipairs(p.rows) do
  if v.state=='stale' then stale=stale+1 end
  if v.keep then count=count+1;if v.due~=0 or v.state=='legacy' then special=special+1 end end
  if v.state=='written' or v.state=='exists' or v.state=='changed' then already=already+1 end
 end
 I.SameLine();text('Всего '..#p.rows..'    Уже в таблице '..already..'    Выбрано '..count)
 if stale>0 then tone(w,'Устарело строк '..stale..'. Нажмите «К отчёту», затем «Сформировать».','warning') end
 if #p.rows==0 then return end
 if p.confirm then
  tone(w,'Добавить в конец листов замов '..count..' записей? Из них с расхождением или совпадением '..special..'.','warning')
  if btn('Да, добавить '..count,188) then d:push('commit',p) end
  I.SameLine();if btn('Назад к выбору',170) then p.confirm=nil end
 else
  if btn('Новые без долга',161) then for _,v in ipairs(p.rows) do v.keep=v.state=='new' and v.due==0 end end
  I.SameLine();if btn('Снять все',129) then for _,v in ipairs(p.rows) do v.keep=false end end
  if count>0 then I.SameLine();if btn('Загрузить выбранные ('..count..')',261) then p.confirm=true end end
 end
 local pages=math.ceil(#p.rows/12)
 if pages>1 then
  if btn('<##sprev',56) then p.page=math.max(1,p.page-1) end
  I.SameLine();text(p.page..' / '..pages);I.SameLine()
  if btn('>##snext',56) then p.page=math.min(pages,p.page+1) end
 end
 for n=(p.page-1)*12+1,math.min(#p.rows,p.page*12) do
  local v=p.rows[n]
  I.Separator()
  if not p.confirm and (v.state=='new' or v.state=='legacy') then
   if btn((v.keep and '[x]' or '[ ]')..'##row'..v.id,43) then v.keep=not v.keep end
  else text(v.keep and '[x]' or ' - ') end
  I.SameLine(52);text(v.date..'   '..v.deputy..'  >  '..v.player)
  I.SameLine(435);text(R.kind(v.kind)..'   '..v.rank..'   /   '..v.amount)
  tone(w,'#'..v.id:sub(1,8)..'   '..(labels[v.state] or 'Проверить')..(tonumber(v.row) and '   /   строка '..v.row or '')..
    (v.due~=0 and '    /    Остаток '..R.amount(v.due) or ''),v.keep and 'positive' or 'muted')
 end
end
function UI.report(w,s,d)
 if w.app.csv and w.app.csv.publish then return publishing(w,w.app.csv.publish,d) end
 local a=w.app.auth.roles
 local r=d.reports
 local org=a.org or a.leader or a.admin or a.accessAdmin
 local family=a.family or a.accessAdmin
 if w.reportOwner~=w.page then
  s.from=nil;s.kind=nil;s.auto=false;s.picking=false;w.reportOwner=w.page
  if not r.export then r:cancel();r.page=nil end
 end
 if not s.from then
  setPeriod(s);s.actor=buf(25);s.who=buf(25);s.tab=org and 'org' or 'family';s.kk=I.new.bool(false);s.asc=I.new.bool(true)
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
  if w.settings.tableEnabled~=false and (a.org or a.leader or a.accessAdmin) then
   local current,hint=r:tableQuery(query(false))
   if current then
    I.SameLine()
    if btn('Загрузить в таблицу',195) then d:push('preview',current) end
   elseif not r.busy and not r.export then tone(w,hint,'warning') end
  end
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

function UI.roster(w,s,d)
 if not w.app.auth.roles.org then return end
 local P=require 'JeffZamka.services.OrgParser'
 w:heading('Состав организации    /    Онлайн')
 local v=w.app.dialogs.roster
 if btn('Обновить /members',181) and not (v and v.pending) then s.rPage=1;d:push('roster') end
 I.SameLine();tone(w,v and v.note or 'Прочитайте состав, чтобы увидеть сроки.')
 if not v or v.gen~=w.app.auth.generation or v.pending then return end
 if not v.complete then
  if #v.lines>0 then
   tone(w,'Список неполный. Показан исходный текст без выбора игроков.','warning')
   for _,line in ipairs(v.lines) do text(line) end
  end
  return
 end
 s.rTab=s.rTab or 'rent'
 for i,k in ipairs({{'rent','Аренда'},{'all','Все онлайн'},{'raw','Текст /members'}}) do
  if i>1 then I.SameLine() end
  if w:tab(k[2],k[1],s.rTab,160) then s.rTab=k[1];s.rPage=1 end
 end
 s.rFilter=s.rFilter or buf(26)
 local filter=read(s.rFilter)
 local rawView=s.rTab=='raw'
 local rows=v.lines
 if not rawView then
  local t=w.app.terms;local ready=t and t:fresh()
  local ranks
  rows,ranks=P.rentalRows(v.rows,ready and t.policy or nil,w.app.sales:tag(),w.app.auth.gameNick,filter,s.rTab=='all')
  tone(w,ready and ('Арендные ранги   '..(ranks~='' and ranks or 'отключены')) or 'Жду актуальный прайс из БД.',ready and 'accent' or 'warning')
  text('Ник или ID');I.SameLine();field('ron',s.rFilter,152);I.SameLine()
  if filter~=s.rLast then s.rPage=1;s.rLast=filter end
 end
 local pages=math.max(1,math.ceil(#rows/13))
 s.rPage=math.min(s.rPage or 1,pages)
 if btn('<',46) then s.rPage=math.max(1,s.rPage-1) end
 I.SameLine();text(s.rPage..' / '..pages);I.SameLine();if btn('>',46) then s.rPage=math.min(pages,s.rPage+1) end
 I.SameLine();tone(w,'Найдено   '..#rows)
 if not rawView then
  tone(w,'До 7 дней','negative');I.SameLine();tone(w,'7-13 дней','warning');I.SameLine();tone(w,'От 14 дней','positive')
  local c=d.call or d.callStatus
  if c and c.source=='roster' then
   local msg,color=d:callText(c.id,c.nick)
   if msg then
    I.SameLine();tone(w,c.nick..'   '..msg,color)
    if d.call then I.SameLine();if btn('Отмена  F12',102) then d:push('cancelCall') end end
   end
  end
  I.Separator();tone(w,'Игрок и ID   /   Alt+J');I.SameLine(210);tone(w,'Ранг')
  I.SameLine(389);tone(w,'Осталось');I.SameLine(502);tone(w,'Тип');I.SameLine(642);tone(w,'Связь')
 end
 for i=(s.rPage-1)*13+1,math.min(#rows,s.rPage*13) do
  if rawView then text(rows[i]) else
   local item=rows[i];local r=item.r
   local name=r.nick..' ['..r.id..']'
   if item.me then text(name)
   elseif btn(name..'##on'..r.id,195) then d:push('fromRoster',{id=r.id,nick=r.nick}) end
   I.SameLine(210);text('['..r.rankNumber..'] '..r.rankName:sub(1,18))
   I.SameLine(389);tone(w,(r.days or r.hours) and P.remaining(r):gsub('^Осталось ','') or '—',item.color)
   I.SameLine(502);tone(w,item.status,item.color)
   if not item.me then
    I.SameLine(642)
    if d.call then tone(w,d.call.id==r.id and 'Ожидание' or '—')
    elseif btn('Позвонить##dial'..r.id,103) then
     d:push('dial',{source='roster',id=r.id,nick=r.nick,list=v})
    end
   end
  end
 end
end
function UI.offline(w,s,d)
 w:heading('Офлайн    /    Состав организации')
 local o=d.offline
 if o.batch then
  local q=o.batch
  w:heading('Увольнение за неактивность   /   F12 — отмена')
  tone(w,'Неактивны от '..q.days..' дн.     '..(q.noRent and 'Без аренды' or 'Все сроки')..'     Поиск   '..(q.filter=='' and 'все' or q.filter),'accent')
  if o.note then tone(w,o.note,'warning') end
  if btn('Отменить   F12',176) then o:cancel();return end
  local reason=q.reason
  if not q.running then
   q.input=q.input or buf(150,U.utf('Неактив'))
   I.SameLine();text('Причина');I.SameLine();field('kickReason',q.input,240)
   reason=require('encoding').UTF8:decode(read(q.input),'CP1251')
   tone(w,'Проверьте все страницы. Нажмите на ник в списке, чтобы исключить его.','warning')
   if #q.items>0 and btn('Подтверждаю увольнение ('..#q.items..')',285) then d:push('dismiss',reason) end
  else
   I.SameLine();text('Причин отправлено '..q.sent..' из '..#q.items..'     Пропущено '..q.skipped)
  end
  for i,r in ipairs(q.items) do
   if not q.running then
    if btn('Исключить  '..r.nick..'##kick'..i,239) then table.remove(q.items,i);break end
   else text((i<q.index and 'Пройдено   ' or '')..r.nick) end
   I.SameLine(253);text('Ранг '..tostring(r.rank or '-'))
   I.SameLine(335);tone(w,r.reason or o.reason(reason,r,q.days),'accent')
  end
  return
 end
 if btn('Прочитать /lmenu',184) then d:push('offline') end
 if o.note and #o.note>70 then tone(w,o.note:gsub('%. Причин отправлено','.\nПричин отправлено'),'warning')
 else I.SameLine();tone(w,o.note or 'Выбор игрока откроет историю.') end
 local p=w.app.terms and w.app.terms.policy
 local threshold=tonumber(p and p.inactive_days) or 60
 if btn((o.inactive and '[x] ' or '[ ] ')..'Неактивные от '..threshold..' дн.##inactive',234) then
  o.inactive=not o.inactive;o.index=1
 end
 I.SameLine()
 if btn((o.noRent and '[x] ' or '[ ] ')..'Без аренды##norent',166) then o.noRent=not o.noRent;o.index=1 end
 I.SameLine();tone(w,'Без срока в днях или часах.')
 if not o.all then return end
 s.filter=s.filter or buf(25)
 text('Поиск');I.SameLine();field('filter',s.filter,172)
 local filter=read(s.filter):lower()
 if filter~=s.last then s.last=filter;o.index=1 end
 if o.threshold~=threshold then o.index=1;o.threshold=threshold end
 local rows=o:filtered(filter,threshold)
 if w.app.auth.roles.leader and w.app.auth.roles.org then
  if o.inactive and #rows>0 then
   if btn('Кик неактивных ('..#rows..')',207) then o:preview(filter) end
   I.SameLine();tone(w,'Сначала откроется список на проверку. F12 — отмена.')
  else tone(w,'Для увольнения по списку включите фильтр «Неактивные».') end
 end
 local pages=math.max(1,math.ceil(#rows/14))
 o.index=math.min(o.index,pages)
 if btn('<',54) then o.index=math.max(1,o.index-1) end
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
  local yellow=code==':u1f7e1:'
  if not green and not yellow and code~=':u1f534:' then break end
  if first>pos then tone(w,line:sub(pos,first-1),colour);I.SameLine(0,0) end
  if I.GetWindowDrawList and I.GetCursorScreenPos and I.Dummy and I.GetTextLineHeight then
   local h=I.GetTextLineHeight();local p=I.GetCursorScreenPos()
   I.GetWindowDrawList():AddCircleFilled(I.ImVec2(p.x+h/2,p.y+h/2),h*0.36,yellow and 0xFF37D6FF or green and 0xFF72CF36 or 0xFF5757EB,18)
   I.Dummy(I.ImVec2(h,h))
  else tone(w,'•',yellow and 'warning' or green and 'positive' or 'negative') end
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
 tone(w,'Интервал 900 мс. Повторы до 10 с на строку. Один ранг — /zp7. Остановка — F12.')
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
 tone(w,'Плотность фона подсказок об инвайте и платеже')
 for k,n in ipairs({0,25,50,75,100}) do
  if k>1 then I.SameLine() end
  if w:tab(n..'%##inviteOpacity',n,w.settings.inviteOpacity or 25,96) then w.app.desk:push('prefs',{key='opacity',value=n}) end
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
