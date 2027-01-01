local ffi=require 'ffi'
local imgui=require 'mimgui'
local json=require 'dkjson'
local U=require 'JeffZamka.core.Util'
local Journals=require 'JeffZamka.services.Journals'
local Theme=require 'JeffZamka.ui.Theme'
local Goal=require 'JeffZamka.services.DailyGoal'
local Panel=require 'JeffZamka.ui.PlayerPanel'
local V=require 'JeffZamka.ui.Views'
local Window={};Window.__index=Window
local function buffer(n,s) local b=imgui.new.char[n]();s=tostring(s or ''):sub(1,n-1);ffi.copy(b,s,#s);return b end
local function value(b) return U.trim(ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')) end
local function text(s) imgui.TextUnformatted(U.present(s)) end
local function label(s) text(U.utf(s)) end
local function button(s,w) return imgui.Button(U.utf(s),imgui.ImVec2(w or -1,28)) end
local function field(s,b,w,flags)
 label(s);imgui.SameLine();imgui.PushItemWidth(w or 220);imgui.InputText(U.utf('##'..s),b,ffi.sizeof(b),flags or 0);imgui.PopItemWidth()
end
function Window.new(app)
 local settings=U.decode(app.storage:read(app.storage.settings)) or {}
 if settings.explainSale==nil then settings.explainSale=true end
 if settings.tableEnabled==nil then settings.tableEnabled=true end
 if settings.chatOff==nil then settings.chatOff=true end
 if settings.autoPayConfirmed==nil then settings.autoPayConfirmed=true end
 local policy=app.storage:read(app.storage.root..'README.txt') or U.utf('Файл JeffZamka/README.txt не найден')
 local now=os.time()+10800
 return setmetatable({app=app,panel=Panel.new(app,settings),explainSale=imgui.new.bool(settings.explainSale~=false),
  tableEnabled=imgui.new.bool(settings.tableEnabled~=false),autopay=imgui.new.bool(settings.autoPayConfirmed==true),policy=policy,
  tag=buffer(80,settings.discountTag or U.utf('Вечная скидка')),upload=imgui.new.bool(settings.autoUpload==true),
  source='db',searchTrade=buffer(28,''),tradeDay=buffer(14,''),tradeKind='all',byDeputy=imgui.new.bool(false),tradeOffset=0,localOffset=0,
  goal=buffer(6,settings.goalMinutes or 120),activeOnly=imgui.new.bool(settings.activeOnly==true),goalOverlay=imgui.new.bool(settings.goalOverlay~=false),
  cardMembers=imgui.new.bool(settings.cardMembers~=false),cardLevel=imgui.new.bool(settings.cardLevel~=false),cardLogs=imgui.new.bool(settings.cardLogs~=false),
  sync=buffer(8,settings.syncSeconds or 60),idle=buffer(8,settings.afkSeconds or 60),open=imgui.new.bool(app.auth.initial==''),token=buffer(257,''),nick=buffer(257,''),actorNick=buffer(257,''),leaderNick=buffer(257,''),auditNick=buffer(257,''),auditToken=buffer(17,''),auditReport=buffer(257,''),auditExpanded={},leaderFilter='all',from=buffer(16,os.date('!%Y-%m-01',now)),to=buffer(16,os.date('!%Y-%m-%d',now)),page='today',settings=settings,theme=Theme.new(settings),selected=nil,eventFilter='all',sort='date_desc'},Window)
end
function Window:heading(s)
 self.theme:text(U.utf(s),'accent')
 imgui.Separator()
end
function Window:clearTokenField()
 ffi.fill(self.token,ffi.sizeof(self.token),0)
end
function Window:tryLogin()
 local input=value(self.token)
 if input=='' then input=self.app.auth.ok and self.app.auth.token or self.app.auth.initial end
 self.app:push('login',input)
 self:clearTokenField()
end
function Window:login()
 self:heading('JEFF ZAMKA | Авторизация')
 field('Токен',self.token,320,(imgui.InputTextFlags and imgui.InputTextFlags.Password or 0))
 if button('Подключиться',220) then self:tryLogin() end
 text(U.utf(self.app.auth.status))
 if self.app.updates and self:group('github_login','Обновления GitHub') then require('JeffZamka.ui.Updates').draw(self,true) end
 require('JeffZamka.ui.People').request(self)
end
function Window:group(id,title)
 self.groups=self.groups or {}
 local shown=self.groups[id]
 if button((shown and '-   ' or '+   ')..title..'##section'..id,-1) then self.groups[id]=not shown end
 return self.groups[id]
end
function Window:settingsPage()
 local a=self.app.auth
 self:heading('Настройки')
 if self.app.desk and self:group('alerts','Чат, уведомления и горячие клавиши') then require('JeffZamka.ui.Desk').settings(self) end
 text(a.name);imgui.SameLine();label(a.status)
 if self:group('account','Вход и запрос токена') then
 field('Токен',self.token,320,(imgui.InputTextFlags and imgui.InputTextFlags.Password or 0))
 if button('Проверить и сохранить',220) then self:tryLogin() end
 label('Оставьте поле пустым, чтобы проверить текущий токен.')
  require('JeffZamka.ui.People').request(self)
 end
 if self:group('rights','Права и журналы') then
 label('Заместитель семьи: '..(a.roles.family and 'Да' or 'Нет'))
 label('Заместитель организации: '..(a.roles.org and 'Да' or 'Нет'))
 label('Лидер организации: '..(a.roles.leader and 'Да' or 'Нет'))
 label('Просмотр аудита: '..(a.roles.admin and 'Да' or 'Нет'))
 label('Регистрация событий: '..(a.canLog and 'Обязательная' or 'Нет права записи'))
 local lookup=self.app.logger.details.lastLookup
 if lookup then label('Последняя проверка /id: '..lookup) end
 label('Привязка ника: '..((a.gameNick or '')~='' and a.gameNick or 'нет'))
 label('Очередь: '..#self.app.queue.items)
 label('Старые записи без владельца: '..self.app.queue:unownedCount())
  label('Управление БД: '..(a.roles.accessAdmin and 'Да' or 'Нет'))
 for _,j in ipairs(Journals.catalog) do label((a.permissions[j[1]] and '[+] ' or '[-] ')..j[2]) end
 end
 if self.app.piar and (a.roles.org or a.roles.family or a.roles.leader) and self:group('adv','Автопиар') then
  require('JeffZamka.ui.Piar').settings(self)
 end
 if a.roles.org and self:group('sales','Продажи, склад и снимки') then self:tradeSettings() end
 if (a.roles.org or a.roles.leader or a.roles.accessAdmin) and self:group('table','Итоговый отчёт и Google Таблицы') then
  if imgui.Checkbox(U.utf('Разрешить загрузку выбранных сделок в Google Таблицы'),self.tableEnabled) then
   self.app:push('tableSetting',self.tableEnabled[0])
  end
  label('Сверка открывается по кнопке. Запись только после подтверждения списка.')
  label('Excel и CSV доступны независимо от этой настройки.')
  if self.tableNote then label(self.tableNote) end
 end
 if self:group('day','Активность и карточка игрока') then
 field('Отправка, сек.',self.sync,80);imgui.SameLine();field('АФК без ввода, сек.',self.idle,80)
 field('Цель за день, мин. (0 отключает)',self.goal,70)
 imgui.Checkbox(U.utf('Считать только без АФК'),self.activeOnly);imgui.SameLine()
 imgui.Checkbox(U.utf('Показывать прогресс и итоги в игре'),self.goalOverlay)
 self:heading('При открытии карточки')
 if a.roles.org then imgui.Checkbox(U.utf('Искать в /members'),self.cardMembers);imgui.SameLine() end
 imgui.Checkbox(U.utf('Узнать уровень'),self.cardLevel);imgui.SameLine()
 imgui.Checkbox(U.utf('Загрузить журнал'),self.cardLogs)
 if button('Сохранить настройки дня и карточки',350) then
  self.app:push('activity',{sync=value(self.sync),idle=value(self.idle),goal=value(self.goal),
    activeOnly=self.activeOnly[0],goalOverlay=self.goalOverlay[0],cardMembers=self.cardMembers[0],cardLevel=self.cardLevel[0],cardLogs=self.cardLogs[0]})
 end
 if self.activityStatus then label(self.activityStatus) end
 local tracker=self.app.activity
 if tracker then
  label(tracker.status)
  local r=tracker.current
  if r and r.owner==a.id then
   label(string.format('%s | Онлайн %d мин | АФК %d мин | Активно %d мин',r.nick,math.floor(r.online/60),math.floor(r.afk/60),math.floor((r.online-r.afk)/60)))
   label(string.format('/fam %d    /r %d    /vr %d',r.fam,r.radio,r.vr))
  end
 else label('Сбор отключен, см. debug') end
 end
 if self:group('theme','Оформление и цвета') then
 self.theme:draw(function(colors) self.app:push('theme',colors) end)
 end
 if self.app.updates and self:group('github','Обновления GitHub') then require('JeffZamka.ui.Updates').draw(self,true) end
 if self:group('debug','Диагностика и соединение') then
 local http=self.app.http
 if http and http.lastIssue then
  self:heading('Последний сбой API   /   '..http.lastIssue.time)
  label(http.lastIssue.info)
  label(http.lastIssue.hint)
  if http.lastIssue.id~='' then label('sb-request-id   '..http.lastIssue.id) end
 end
  label('Лог   JeffZamka/jeff_v11_debug.log')
  label('/jm   /famlog   /famdb   /jgithub')
 end
end
function Window:filters(id)
 id=id or self.selected
 local f={from=value(self.from),to=value(self.to),nick=value(self.nick),actor='',token='',report='',event_filter=self.eventFilter,sort=self.sort}
 if id=='organization_dismissal' or id=='employment_history' then f.actor=value(self.actorNick) end
 if id=='leader_actions' then f.nick=value(self.leaderNick);f.event_filter=self.leaderFilter;f.sort='date_desc' end
 if id=='access_audit' then f.nick=value(self.auditNick);f.token=value(self.auditToken);f.report=value(self.auditReport);f.event_filter='all';f.sort='date_desc' end
 return f
end
local function money(v)
 local s=U.present(v);local sign,digits=s:match('^([+-]?)(%d+)$');if not digits then return s end
 return sign..digits:reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ','')
end
local titles={discount='Вечная скидка',rent='Аренда',renew='Продление',loyal='По скидке',visa='Виза',free='Бесплатно',reissue='Перевыдача'}
local kinds={'all','discount','rent','renew','loyal','free','visa','reissue'}
local function compact(n)
 n=tonumber(n) or 0
 if n>=1000000 and n%10000==0 then return string.format('%.2f',n/1000000):gsub('0+$',''):gsub('[.,]$','')..'кк' end
 return money(string.format('%.0f',n))
end
local function short(v) return tostring(v):sub(1,8) end
function Window:tab(name,id,current,w)
 local chosen=id==current
 if chosen then imgui.PushStyleColor(imgui.Col.Button,self.theme:pick('active')) end
 local ok=button(name..'##'..id,w)
 if chosen then imgui.PopStyleColor(1) end
 return ok
end
function Window:tradeSettings()
 self:heading('Условия продаж')
 local p=self.app.terms and self.app.terms.policy
 if p then label('По правилам БД    '..p.pct..'% на склад    /    бесплатный ранг '..p.free_rank) end
 field('Тег скидки',self.tag,235)
 label('Процент берётся с системной суммы. Доплата учитывается отдельно.')
 imgui.Checkbox(U.utf('Автоматически вносить мою долю после продажи'),self.autopay)
 if imgui.Checkbox(U.utf('Объяснять покупателю оплату в /n после подтверждения'),self.explainSale) then
  self.app:push('explainSetting',self.explainSale[0])
 end
 label('Сохраняется сразу. Для одной сделки измените в карточке. Остановить — F12.')
 imgui.Checkbox(U.utf('Отправлять новые снимки на ImgBB автоматически'),self.upload)
 self.theme:text(U.utf('Весь экран игры будет доступен по ссылке. Проверьте, что видно в чате.'),'warning')
 if button('Сохранить условия',195) then
  self.app:push('salesSettings',{tag=value(self.tag),upload=self.upload[0],autopay=self.autopay[0],explainSale=self.explainSale[0]})
 end
 if self.tradeStatus then label(self.tradeStatus) end
 label('Автовзнос вашей доли: '..(self.settings.autoPayConfirmed and 'вкл.' or 'выкл.')..'   /avtopayfam')
 label('Alt+P или /jpay вносит только вашу долю. Доплата - отдельно.')
end
function Window:salesSearch(offset)
 local q={offset=offset,byDeputy=self.byDeputy[0]}
 if self.tradeKind~='all' then q.kind=self.tradeKind end
 if value(self.searchTrade)~='' then q.search=value(self.searchTrade) end
 if value(self.tradeDay)~='' then q.day=value(self.tradeDay) end
 self.tradeOffset=offset
 self.app:push('salesList',q)
end
function Window:localSales(l)
 local i=0
 for _,s in ipairs(l.items) do
  if s.owner==self.app.auth.id then
   i=i+1
   if i>self.localOffset and i<=self.localOffset+12 then
    local b=s.body
    local selected=l.selected==b.id or (not l.selected and i==1)
    if self:tab('#'..short(b.id),b.id,selected and b.id or '',108) then self.app:push('pickSale',b.id) end
    imgui.SameLine()
    label(b.player..'    '..(titles[b.kind] or '')..'    '..compact(b.agreed)..'    На склад осталось '..compact(l.balance(s)))
    local function detail(p,title)
     local state=p.sent and 'БД' or p.error or 'в очереди'
     local shot=p.url and 'ссылка в БД' or p.uploadError or p.shotError or (p.file and 'файл на ПК' or 'нет снимка')
     self.theme:text(U.utf('    '..title..'   /   '..state..'   /   '..shot),p.url and 'positive' or 'muted')
    end
    detail(s,'0   Принятие')
    for n,p in ipairs(s.payments) do detail(p,n..'   '..p.body.payer..'   '..compact(p.body.amount)) end
    imgui.Separator()
   end
  end
 end
 if i==0 then label('Локальных операций пока нет.') end
 if self.localOffset>0 and button('Назад##local',130) then self.localOffset=self.localOffset-12 end
 if i>self.localOffset+12 and button('Далее##local',130) then self.localOffset=self.localOffset+12 end
end
function Window:saleRow(r)
 local links={}
 for _,shot in ipairs(r.jeff_screenshots) do links[shot.id]=shot.url end
 local deposits=r.jeff_deposits_proof
 local due=r.share+r.extra
 local optional=r.kind=='free' or r.kind=='reissue'
 local stamp=r.msk:gsub('%.%d%d%d%d,?',''):gsub(':%d%d$','')
 local rank=U.present(r.rank_no)
 local function cell(x,v,key)
  imgui.SameLine(x)
  self.theme:text(U.utf(v),key or 'text')
 end
 local paid=0
 for _,p in ipairs(deposits) do if links[p.id] then paid=paid+1 end end
 if button((self.expand==r.id and '-' or '+')..'##'..r.id,23) then self.expand=self.expand~=r.id and r.id or nil;self.link=nil end
 imgui.SameLine();if button(short(r.id)..'##id'..r.id,75) and self.app.desk then self.app.desk:push('work',{action='receipt',id=r.id}) end
 cell(115,stamp)
 if self.app.desk then
  imgui.SameLine(222);require('JeffZamka.ui.Desk').name(self,r.deputy,'ds'..r.id,131)
  imgui.SameLine(360);require('JeffZamka.ui.Desk').name(self,r.player,'ps'..r.id,131)
 else cell(222,r.deputy:sub(1,15),'accent');cell(360,r.player:sub(1,15)) end
 cell(498,rank~='' and rank or '-')
 cell(543,compact(r.agreed))
 cell(638,links[r.id] and 'Есть' or (optional and '-' or 'Нет'),links[r.id] and 'positive' or 'muted')
 cell(697,due==0 and '-' or (paid..'/'..#deposits),due==0 and 'muted' or (paid==#deposits and r.paid==due and 'positive' or 'warning'))
 if self.expand~=r.id then return end
 if button('Карточка #'..short(r.id)..'##show'..r.id,201) then self.app.desk:push('work',{action='receipt',id=r.id}) end
 label(r.msk..'   |   '..r.deputy..'  >  '..r.player..'   |   '..(titles[r.kind] or r.kind)..(tonumber(r.days) and '   '..r.days..' дн.' or ''))
 label('Цена '..money(r.agreed)..'   /   Система '..money(r.system_paid)..'   /   На склад '..money(r.share)..' + '..money(r.extra))
 self.theme:text(U.utf('Внесено по отчёту '..money(r.paid)..'   /   Осталось '..money(due-r.paid)),r.paid==due and 'positive' or 'warning')
 local function proof(id,title)
  if links[id] then
   if self.app.desk then if button('Открыть##proof'..id,100) then self.app.desk:push('link',links[id]) end;imgui.SameLine() end
   if button('Копировать ссылку##'..id,174) then self.app:push('copy',links[id]);self.link=links[id] end
   imgui.SameLine()
  end
  label(title..(links[id] and '' or '   /   Нет ссылки'))
 end
 if not optional or links[r.id] then proof(r.id,'Принятие') end
 for _,p in ipairs(deposits) do proof(p.id,p.payer..'   '..money(p.amount)..(p.via=='chat' and '   /   Чат' or '   /   Вручную')) end
 if self.link then text(self.link) end
 imgui.Separator()
end
function Window:salesPage()
 local a=self.app.auth
 if not a.connected or not (a.roles.org or a.roles.leader or a.roles.admin) then return label('Нет доступа') end
 local l=self.app.ledger
 self:heading('Операции заместителей')
 if self:tab('На сервере','db',self.source,145) then self.source='db';self:salesSearch(0) end
 imgui.SameLine()
 if self:tab('На компьютере','pc',self.source,145) then self.source='pc' end
 imgui.SameLine()
 if self:tab('Команды','help',self.source,145) then self.source='help' end
 imgui.Spacing()
 if self.source=='help' then
  for _,v in ipairs({
   'Alt+J или /jp [ID]   -   окно игрока, действия и расчёт',
   '/sr ID ранг цена [дни]   -   выкуп, тег только на 6-м',
   '/jrent ID ранг цена [дни]   -   обычная аренда',
   '/jrenew ID дни цена   -   платное продление',
   '/jdiscount ID   -   ранги 1-5 и вечный 6-й, максимум дней по минимуму',
   '/freeinv ID   -   приглашение и выдача бесплатного ранга',
   '/svc ID [0-1]   -   разрешение Vice City, 1 включает пополнение',
   '/jpick код   -   выбрать сделку с этого ПК',
   'Alt+P или /jpay   -   внести свою долю. /jdue - показать остаток',
   '/jbuyer [сумма]   -   доплатит покупатель. /jbuyer 0 - снять резерв',
   '/jextra [сумма]   -   внести доплату самому',
   '/jproof сумма Ник   -   записать уже сделанное пополнение и снять экран',
   '/jshot 0   -   снимок принятия, /jshot 1 и далее - снимки пополнений',
   '/jlink номер URL   -   прикрепить готовую ссылку ImgBB',
   '/jupload [номер]   -   загрузка на ImgBB, без номера - вся сделка',
   '/jcancel   -   остановить текущую цепочку команд',
   'Цена 350 = 350кк. Для пополнений пишите 200кк или 200000000.',
   'Не держите окно открытым в момент создания снимка.'
  }) do label(v) end
  return
 end
 if self.source=='pc' then
  if a.roles.org and button('Расчёт по выбранной сделке',286) then self.app:push('playerWindow',true) end
  label('Выберите код операции. Номер слева в строке снимка нужен для /jshot.')
  return self:localSales(l)
 end
 field('Ник',self.searchTrade,154);imgui.SameLine()
 imgui.Checkbox(U.utf('Искать зама'),self.byDeputy);imgui.SameLine()
 field('День МСК',self.tradeDay,108);imgui.SameLine()
 if button('Обновить',120) and not l.loading then self:salesSearch(0) end
 self.theme:text(U.utf('Дата ГГГГ-ММ-ДД или пусто для всех дней. Фильтры применяются по кнопке.'),'muted')
 for i,k in ipairs(kinds) do
  if i%4~=1 then imgui.SameLine() end
  if self:tab(titles[k] or 'Все',k,self.tradeKind,164) then self.tradeKind=k end
 end
 if l.status then label(l.status) end
 local page=l.page
 if not page then return end
 label('Найдено '..page.count..'   /   Страница '..(math.floor(self.tradeOffset/15)+1))
 if self.tradeOffset>0 then imgui.SameLine();if button('< Назад',100) then self:salesSearch(self.tradeOffset-15) end end
 if self.tradeOffset+15<page.count then imgui.SameLine();if button('Далее >',100) then self:salesSearch(self.tradeOffset+15) end end
 imgui.Separator()
 for _,v in ipairs({{0,'Операция'},{115,'Дата'},{222,'Заместитель'},{360,'Игрок'},{498,'Ранг'},{543,'Сумма'},{638,'Приём'},{697,'Склад'}}) do
  if v[1]>0 then imgui.SameLine(v[1]) end
  self.theme:text(U.utf(v[2]),'muted')
 end
 imgui.Separator()
 for _,r in ipairs(page.items) do self:saleRow(r) end
end
function Window:activityPage()
 self:heading('Мой день   /   Москва')
 local a=self.app.activity
 local r=a and a.current
 if not r or r.owner~=self.app.auth.id then return label('Ожидаем данные активности.') end
 local function time(n) return string.format('%02d:%02d:%02d',math.floor(n/3600),math.floor(n/60)%60,n%60) end
 local active=r.online-r.afk
 local pct=r.online>0 and active/r.online or 0
 label(r.nick..'    /    '..r.day)
 local ratio,goal,minutes=Goal.read(r,self.settings)
 if minutes>0 then
  imgui.Spacing();self.theme:text(U.utf(ratio>=1 and 'Поздравляем! Цель выполнена' or 'Цель дня'),'accent')
  imgui.ProgressBar(math.min(1,ratio),imgui.ImVec2(-1,25),U.utf(goal))
 end
 imgui.Spacing()
 self.theme:text(U.utf('В игре    '..time(r.online)..'      Активно    '..time(active)..'      АФК    '..time(r.afk)),'positive')
 imgui.ProgressBar(pct,imgui.ImVec2(-1,18),U.utf('Активность '..math.floor(pct*100)..'%'))
 imgui.Spacing()
 for _,v in ipairs({{'Семья','/fam',r.fam},{'Рация','/r',r.radio},{'Реклама','/vr',r.vr}}) do
  imgui.Separator();label(v[1]);imgui.SameLine(185);self.theme:text(v[2],'muted');imgui.SameLine(280);self.theme:text(tostring(v[3]),'accent')
 end
 imgui.Separator();imgui.Spacing()
 label(a.status)
 self.theme:text(U.utf('Интервал отправки и порог АФК меняются в настройках.'),'muted')
end
function Window:renderCombined(row,id)
 local kind=row.journal;local positive=kind=='member_joined' or kind=='family_deposit'
 local color=positive and 'positive' or ((kind=='organization_dismissal' or kind=='member_left' or kind=='family_withdrawal' or kind=='rank_demoted' or kind=='reprimand_given' or kind=='org_mute') and 'negative' or 'accent')
 local title=Journals.labels[kind] or kind
 local line=U.present(row.moscow_time)..' | '..U.present(row.player_nick)..' | '..U.utf(title)
 if id=='family_cashflow' then local amount=money(row.signed_amount);line=line..' | '..(positive and '+' or '')..amount end
 self.theme:text(line,color)
 if id=='employment_history' then
  if U.present(row.amount)~='' and type(row.deal)~='table' then text(U.utf(kind=='rank_purchase' and 'По системе   ' or 'Сумма   ')..money(row.amount)) end
  if U.present(row.rank_after)~='' then text(U.utf('Ранг: ')..U.present(row.rank_after)) end
  if kind=='rank_purchase' and type(row.deal)~='table' and U.present(row.actor_nick)=='' then label('Продавец не указан сервером') end
  if U.present(row.actor_nick)~='' then text(U.utf('Кто: ')..U.present(row.actor_nick)) end
  if U.present(row.reason)~='' then text(U.utf('Причина: ')..U.present(row.reason)) end
 end
 self.theme:text('By: '..U.present(row.reporter_names)..' | '..U.utf('Сообщений: ')..U.present(row.reports_count),'muted')
 imgui.Separator()
end
function Window:renderRow(row,id)
 if self.app.desk and id~='access_audit' and U.present(row.player_nick)~='' then
  local key=self.lineKey or tostring(row.source_id)
  require('JeffZamka.ui.Desk').name(self,row.player_nick,'j'..key,183)
  if U.present(row.actor_nick)~='' then imgui.SameLine();require('JeffZamka.ui.Desk').name(self,row.actor_nick,'ja'..key,183) end
  require('JeffZamka.ui.Desk').deal(self,row)
 end
 if Journals.combined[id] then self:renderCombined(row,id);return end
 text(U.present(row.moscow_time)..' MSK')
 if id=='access_audit' then
  self:renderAudit(row)
 else
  if id=='leader_actions' then self.theme:text(U.utf(Journals.labels[row.journal] or row.journal),'accent') end
  text(U.utf(id=='organization_dismissal' and 'Уволенный сотрудник: ' or 'Игрок: ')..U.present(row.player_nick)..(U.present(row.player_samp_id)~='' and ' ('..U.present(row.player_samp_id)..')' or ''))
  local actor=U.present(id=='leader_actions' and row.effective_actor or row.actor_nick)
  if actor~='' then text(U.utf(id=='organization_dismissal' and 'Уволил заместитель: ' or 'Кто выполнил: ')..actor)
  elseif id=='leader_actions' then label('Исполнитель не указан игровым сервером') end
  if U.present(row.amount)~='' and type(row.deal)~='table' then text(U.utf(id=='rank_purchase' and 'По системе   ' or 'Сумма   ')..U.present(row.amount)) end
  if U.present(row.rank_after)~='' then text(U.utf('Ранг: ')..U.present(row.rank_after)) end
  if U.present(row.reason)~='' then text(U.utf('Причина: ')..U.present(row.reason)) end
  text('By: '..U.present(row.reporter_names)..' | '..U.utf('Сообщений: ')..U.present(row.reports_count))
  text(row.message)
 end
 imgui.Separator()
end
function Window:renderAudit(row)
 local mark=U.present(row.token_fingerprint)
 text(U.present(row.reporter_name)..' | UID '..U.present(row.requested_by_user_id)..' | '..U.present(row.token_scope))
 text(U.utf('Отпечаток токена: ')..(mark~='' and mark or U.utf('Не сохранён (старый запрос)')))
 local params=type(row.parameters)=='table' and row.parameters or {}
 text(U.utf('Метод: ')..U.present(row.action)..' | '..U.present(params.journal))
 text(U.utf('HTTP: ')..U.present(row.response_status)..U.utf(' | Найдено: ')..U.present(row.matching_count)..U.utf(' | Выдано: ')..U.present(row.returned_count))
 for _,k in ipairs({'date_from','date_to','nick_query','actor_query','deputy_nick','event_filter','sort','offset','limit','token_query','report_query'}) do
  if U.present(params[k])~='' then text(k..': '..U.present(params[k])) end
 end
 if type(params.components)=='table' then text('components: '..json.encode(params.components)) end
 local key=U.present(row.id)
 if button((self.auditExpanded[key] and 'Скрыть результат' or 'Показать результат')..'##audit'..key,220) then self.auditExpanded[key]=not self.auditExpanded[key] end
 if self.auditExpanded[key] then
  local summary=type(row.result_summary)=='table' and row.result_summary or {}
  for k,v in pairs(summary) do
   if k~='returned_sources' then text(k..': '..(type(v)=='table' and json.encode(v) or U.present(v))) end
  end
  if type(summary.returned_sources)=='table' then
   label('Идентификаторы выданных записей:')
   for _,v in ipairs(summary.returned_sources) do text(U.present(v.table)..' #'..U.present(v.id)) end
  end
 end
end
function Window:sameFilters(a,b)
 for _,k in ipairs({'from','to','nick','actor','token','report','event_filter','sort'}) do if (a[k] or '')~=(b[k] or '') then return false end end
 return true
end
function Window:results(id)
 local state=self.app.journals.states[id]
 if not state then label('Укажите период и нажмите Найти.');return end
 local f=self:filters(id)
 if not self:sameFilters(state.filters,f) then
  label('Фильтры изменились. Нажмите Найти / обновить.');return
 end
 if state.loading then label('Загрузка...');return end
 if state.error then text(U.present(state.error));if state.hint then label(state.hint) end;return end
 if Journals.combined[id] and state.summary then
  local x=state.summary
  label('Итоги по всему результату, с учётом фильтра:')
  local function included(k) for _,v in ipairs(state.components or {}) do if v==k and (state.filters.event_filter=='all' or state.filters.event_filter==k) then return true end end end
  if id=='family_cashflow' then
   if included('family_deposit') then self.theme:text(U.utf('Пополнения: +')..money(x.deposits),'positive') end
   if included('family_withdrawal') then self.theme:text(U.utf('Снятия: -')..money(x.withdrawals),'negative') end
   if included('family_deposit') and included('family_withdrawal') then text(U.utf('Чистое движение: ')..money(x.net)) end
  else
   local counts=type(x.by_type)=='table' and x.by_type or {}
   for _,k in ipairs(Journals.combined.employment_history) do
    if included(k) then
     local n=tonumber(counts[k]) or 0
     if n>0 then
      local color=k=='member_joined' and 'positive' or ((k=='organization_dismissal' or k=='member_left') and 'negative' or 'accent')
      self.theme:text(U.utf(Journals.labels[k]..': ')..tostring(n),color)
     end
    end
   end
  end
 end
 if id=='leader_actions' and state.summary then
  label('Всего по выбранному фильтру: '..tostring(state.count))
  local counts=state.summary.by_type or {}
  for _,j in ipairs(Journals.leaderTypes) do if tonumber(counts[j[1]] or 0)>0 then label(j[2]..': '..tostring(counts[j[1]])) end end
  label('Без установленного исполнителя: '..tostring(state.summary.unknown_actor or 0))
 end
 label('Всего событий: '..tostring(state.count)..' | Страница: '..(math.floor(state.offset/25)+1))
 if state.offset>0 and button('Предыдущая',140) then self.app:push('search',{id=id,filters=state.filters,offset=math.max(0,state.offset-25)}) end
 if state.offset+#state.items<state.count and button('Следующая',140) then self.app:push('search',{id=id,filters=state.filters,offset=state.offset+25}) end
 for i,row in ipairs(state.items) do self.lineKey=id..i;self:renderRow(row,id) end
end
function Window:journalPage()
 local a=self.app.auth
 self:heading('Журналы | Москва (UTC+3)')
 if not a.connected then label('Нет подтверждённого соединения. Данные скрыты; повторная проверка автоматически.');return end
 if self.selected and not a:allows(self.selected) then self.selected=nil end
 local selectedLabel;local shown=0
 for _,j in ipairs(Journals.catalog) do
  if j[1]~='access_audit' and a:allows(j[1]) then
   if not self.selected then self.selected=j[1];self.eventFilter='all';self.sort='date_desc' end
   if shown%2==1 then imgui.SameLine() end
   if self:tab(j[2],j[1],self.selected,334) then self.selected=j[1];self.eventFilter='all';self.sort='date_desc' end
   shown=shown+1
   if self.selected==j[1] then selectedLabel=j[2] end
  end
 end
 if not self.selected then label('Нет доступных журналов. Обратитесь к администратору.');return end
 self:heading(selectedLabel or 'Выбранный журнал')
 if self.selected=='organization_dismissal' then
  field('Кого уволили (ник)',self.nick,220);field('Кто уволил (заместитель)',self.actorNick,220)
 elseif self.selected=='employment_history' then
  field('Ник сотрудника',self.nick,220);field('Ник заместителя',self.actorNick,220)
 else field('Ник или часть ника',self.nick,220) end
 field('С (ГГГГ-ММ-ДД)',self.from,140);field('По (включительно)',self.to,140)
 if Journals.combined[self.selected] then
  if self.eventFilter~='all' and not a:allows(self.eventFilter) then self.eventFilter='all' end
  label('Тип события:')
  if button((self.eventFilter=='all' and '> ' or '')..'Все доступные',150) then self.eventFilter='all' end
  local filterShown=1
  for _,k in ipairs(Journals.combined[self.selected]) do if a:allows(k) then
   if filterShown%3~=0 then imgui.SameLine() end
   if button((self.eventFilter==k and '> ' or '')..Journals.labels[k],170) then self.eventFilter=k end
   filterShown=filterShown+1
  end end
  label('Сортировка:')
  for i,v in ipairs(self.selected=='family_cashflow' and {{'date_desc','Новые'},{'date_asc','Старые'},{'amount_desc','Сумма убыв.'},{'amount_asc','Сумма возр.'}} or {{'date_desc','Новые'},{'date_asc','Старые'}}) do
   if i>1 then imgui.SameLine() end
   if button((self.sort==v[1] and '> ' or '')..v[2],150) then self.sort=v[1] end
  end
  label('После изменения фильтра нажмите Найти / обновить.')
 end
 if button('Найти / обновить',200) then self.app:push('search',{id=self.selected,filters=self:filters(),offset=0}) end
 self:results(self.selected)
end
function Window:managementPage(id)
 local a=self.app.auth
 if not a:allows(id) then label('Нет подтверждённого доступа. Проверьте соединение и права.');return end
 if id=='leader_actions' then
  self:heading('Лидерское меню | Действия заместителей организации')
  field('Ник заместителя (часть ника)',self.leaderNick,240)
  label('Пустой ник: все события, включая события без установленного исполнителя.')
  label('By - источник записи, а не исполнитель действия.')
  if button((self.leaderFilter=='all' and '> ' or '')..'Все действия',330) then self.leaderFilter='all' end
  for i,j in ipairs(Journals.leaderTypes) do
   if i%2==0 then imgui.SameLine() end
   if button((self.leaderFilter==j[1] and '> ' or '')..j[2],330) then self.leaderFilter=j[1] end
  end
 else
  self:heading('Админ БД | Аудит запросов')
  field('Владелец токена',self.auditNick,240)
  field('Отпечаток токена (HEX)',self.auditToken,180)
  field('Метод или код журнала',self.auditReport,220)
  label('Только успешные запросы данных. Секретные токены не показываются.')
 end
 field('С (ГГГГ-ММ-ДД)',self.from,140);field('По (включительно)',self.to,140)
 if button('Найти / обновить',200) then self.app:push('search',{id=id,filters=self:filters(id),offset=0}) end
 self:results(id)
end
function Window:policyPage()
 if not self.policyLines then
  self.policyLines={}
  for line in (self.policy..'\n'):gmatch('(.-)\n') do self.policyLines[#self.policyLines+1]=line:gsub('\r','') end
 end
 for _,line in ipairs(self.policyLines) do
  if line=='' then imgui.Spacing() else text(line) end
 end
end
local function area(self,id,width,height,draw)
 local flags=imgui.WindowFlags.HorizontalScrollbar or 0
 local show=imgui.BeginChild(id,imgui.ImVec2(width,height),false,flags)
 local ok,err=true,nil
 if show~=false then ok,err=pcall(draw,self) end
 imgui.EndChild()
 if not ok then error(err) end
end
local function navigation(w)
 local a=w.app.auth
 V.header(w)
 imgui.Spacing()
 local group
 local function section(title) group=title end
 local function showGroup()
  if not group then return end
  imgui.Spacing();w.theme:text(U.utf(group),'muted');group=nil
 end
 local function item(id,name)
  if not V.visible(w,id) then return end
  showGroup()
  if w:tab(name,id,w.page,148) then
   w.page=id;w.link=nil
   if id=='sales' and w.source=='db' then w:salesSearch(0) end
   if id=='people' and w.app.access and not w.app.access.busy then w.app:push('access',{op='browse',tab='list',gen=a.generation}) end
  end
 end
 if (V.show(w,'org') or V.show(w,'family')) and button('Игрок   Alt+J',148) then w.app:push('playerWindow',false) end
 section('Мой день')
 if w.app.terms then item('office','Новости   '..w.app.terms.remaining) end
 item('today','Моя активность')
 section('Игроки и состав')
 if w.app.desk then
  item('profile','История игрока');item('roster','Онлайн /members');item('offline','Офлайн');item('team','Активность замов')
 end
 section('Сделки и отчёты')
 item('sales','Продажи')
 if w.app.desk then item('receipt','Карточка сделки');item('report','Итоговый отчёт') end
 item('journals','Журналы')
 section('Работа с игроками')
 item('reference','Слоты и зарплаты')
 if w.app.terms then item('prices','Цены рангов') end
 if w.app.desk then item('binder','Биндер ЗП');item('places','Интерьеры');item('chat','Чат') end
 item('piar','Автопиар')
 section('Управление')
 item('leader','Лидер');item('people','Пользователи');item('admin','Аудит БД')
 section('Система')
 if w.app.desk and w.app.desk.addons then item('addons','Дополнения') end
 item('settings','Настройки');item('updates','Обновления');item('policy','Политика')
 imgui.Spacing()
 w.theme:text(U.utf(a.connected and 'В сети' or 'Нет связи'),a.connected and 'positive' or 'warning')
 text(a.name)
 w.theme:text(U.utf('Очередь  '..#w.app.queue.items),'muted')
end
function Window:content()
 if not V.visible(self,self.page) then self.page='today' end
 local office=require 'JeffZamka.ui.Office'
 office.help(self,self.page)
 if self.page=='office' or self.page=='prices' then return office.draw(self) end
 if self.page=='places' then return require('JeffZamka.services.Places').gallery(self) end
 if self.page=='addons' then return require('JeffZamka.services.Addons').draw(self) end
 if self.app.desk and (self.page=='team' or self.page=='receipt') then require('JeffZamka.ui.Work').draw(self)
 elseif self.app.desk and ({profile=true,roster=true,offline=true,chat=true,binder=true,report=true})[self.page] then require('JeffZamka.ui.Desk').draw(self,self.page)
 elseif self.page=='people' then require('JeffZamka.ui.People').draw(self)
 elseif self.page=='sales' then self:salesPage()
 elseif self.page=='reference' then require('JeffZamka.ui.Directory').draw(self)
 elseif self.page=='piar' then require('JeffZamka.ui.Piar').draw(self)
 elseif self.page=='updates' then require('JeffZamka.ui.Updates').draw(self)
 elseif self.page=='today' then self:activityPage()
 elseif self.page=='policy' then self:policyPage()
 elseif self.page=='settings' then self:settingsPage()
 elseif self.page=='leader' then
  if self.app.desk then
   if self:tab('Фракция','totals',self.leaderArea or 'totals',172) then self.leaderArea='totals';self.workspace=nil end
   imgui.SameLine();if self:tab('Все действия','log',self.leaderArea or 'totals',165) then self.leaderArea='log' end
   if self.leaderArea~='log' then return require('JeffZamka.ui.Desk').draw(self,'report') end
  end
  self:managementPage('leader_actions')
 elseif self.page=='admin' then self:managementPage('access_audit')
 else self:journalPage() end
end
function Window:layout()
 if not self.app.auth.ok then
  self:login()
  if button('Учётная политика',220) then self.showPolicy=not self.showPolicy end
  if self.showPolicy then self:policyPage() end
  return
 end
 if self.app.terms and self.app.terms.locked then
  return area(self,'##mustread',0,0,require('JeffZamka.ui.Office').required)
 end
 if self.app.sales and self.app.sales.payments and self.app.sales.payments.review then
  return area(self,'##review',0,0,require('JeffZamka.ui.Desk').confirmDeposit)
 end
 area(self,'##nav',160,0,navigation)
 imgui.SameLine()
 area(self,'##mainpage'..self.page,0,0,Window.content)
end
function Window:draw()
 local x,y=getScreenResolution()
 imgui.SetNextWindowSize(imgui.ImVec2(math.min(996,x-32),math.min(688,y-52)),imgui.Cond.FirstUseEver)
 local pushed=self.theme:push()
 local rounded=imgui.StyleVar and imgui.StyleVar.FrameRounding and imgui.PushStyleVarFloat and imgui.PopStyleVar
 if rounded then imgui.PushStyleVarFloat(imgui.StyleVar.FrameRounding,5) end
 local title='JEFFERSON     /     v'..(self.app.version or '15.6.12')..'###jeff15'
 local visible
 if self.app.terms and self.app.terms.locked then
  if imgui.SetNextWindowCollapsed then imgui.SetNextWindowCollapsed(false,imgui.Cond.Always) end
  visible=imgui.Begin(title,nil,imgui.WindowFlags.NoCollapse or 0)
 else visible=imgui.Begin(title,self.open) end
 local ok,err=true,nil
 if visible then ok,err=pcall(self.layout,self) end
 imgui.End()
 if rounded then imgui.PopStyleVar(1) end
 self.theme:pop(pushed)
 if not ok then
  self.open[0]=false
  self.app.debug:error('Window','Ошибка страницы '..self.page,err)
  self.page='journals'
 end
end
function Window:paymentText(n)
 local pending=n.sale.pendingPay
 local title=n.left==0 and 'СКЛАД  /  ВНЕСЕНО' or 'НА СКЛАД   '..money(n.left)
 self.theme:text(U.utf(title),n.left==0 and 'positive' or 'warning')
 imgui.SameLine();label('   '..n.nick)
 imgui.Separator()
 if n.left>0 then
  label('Ваш взнос    '..money(n.share)..'     Доплата    '..money(n.extra))
  if n.buyer>0 then self.theme:text(U.utf('Из доплаты за игроком    '..money(n.buyer)),'accent') end
  if pending then
   label('Проверка зачисления    '..money(pending.amount))
  elseif self.app.sales.after and self.app.sales.after.waitPay then
   label('Подготовка пополнения   /jcancel - остановить')
  elseif self.app.sales.job and self.app.sales.job.payment then
   label('Пополнение запущено    /jcancel - остановить')
  elseif n.share>0 then
   self.theme:text(U.utf('Alt+P   Внести '..money(n.share)..'       /jp   Расчёт'),'positive')
  else
   self.theme:text(U.utf('/jp   Выбрать, кто доплатит'),'accent')
  end
 end
 if n.state then self.theme:text(U.utf(n.state),'muted') end
end
local function inviteBg(w)
 local opacity=math.min(100,math.max(0,tonumber(w.settings.inviteOpacity) or 25))
 return require('JeffZamka.services.Notices').backdrop(imgui,opacity/100)
end
function Window:drawPayment()
 local n=self.app.ledger.notice
 if not n then return end
 local f=imgui.WindowFlags
 local x,y=getScreenResolution()
 local z=self.app.logger.details.notice
 local top=math.floor(y*0.22)+(z and z.expires>os.time() and 109 or 0)
 local height=69+(n.left>0 and 44 or 0)+(n.buyer>0 and 22 or 0)+(n.state and 20 or 0)
 local width=math.min(456,x-20)
 imgui.SetNextWindowPos(imgui.ImVec2(x-width-16,math.max(0,math.min(top,y-height-12))),imgui.Cond.Always)
 imgui.SetNextWindowSize(imgui.ImVec2(width,height),imgui.Cond.Always)
 local colors=self.theme:push()
 local bg=inviteBg(self)
 local visible=imgui.Begin('##JeffPaymentToast',nil,f.NoTitleBar+f.NoResize+f.NoMove+f.NoInputs+f.NoSavedSettings+f.NoFocusOnAppearing)
 local ok,err=true,nil
 if visible then ok,err=pcall(self.paymentText,self,n) end
 imgui.End();if bg>0 then imgui.PopStyleColor(bg) end;self.theme:pop(colors)
 if not ok then self.app.ledger.notice=nil;self.app.debug:error('Toast','Ошибка уведомления',err) end
end
function Window:register()
 require('JeffZamka.ui.Conversation').register(self)
 local frame=imgui.OnFrame(function()
  local n=self.app.logger.details.notice
  return n~=nil and n.owner==self.app.auth.id and n.expires>os.time() and self.app.auth.ok
 end,function()
  local n=self.app.logger.details.notice
  local w,h=getScreenResolution()
  local f=imgui.WindowFlags
  imgui.SetNextWindowPos(imgui.ImVec2(math.max(0,w-370),math.floor(h*0.22)),imgui.Cond.Always)
  imgui.SetNextWindowSize(imgui.ImVec2(350,100),imgui.Cond.Always)
  local bg=inviteBg(self)
  local visible=imgui.Begin('##JeffInviteToast',nil,f.NoTitleBar+f.NoResize+f.NoMove+f.NoInputs+f.NoSavedSettings+f.NoFocusOnAppearing)
  if visible then
   local group=n.picture and imgui.BeginGroup and imgui.EndGroup and require('JeffZamka.services.Places').tile(imgui,n.picture,76)
   if group then imgui.SameLine();imgui.BeginGroup() end
   self.theme:text(U.utf('+ ФАМ ИНВАЙТ'),'positive')
   imgui.Separator()
   label(n.nick..(n.level and ('  |  Уровень '..n.level) or ''))
   label(n.state)
   if group then imgui.EndGroup() end
  end
  imgui.End();if bg>0 then imgui.PopStyleColor(bg) end
 end)
 frame.HideCursor=true
 local N=require 'JeffZamka.services.Notices'
 local feed=imgui.OnFrame(function() return N.visible() end,function() N.draw() end)
 feed.HideCursor=true
 local toast=imgui.OnFrame(function()
  if N.mode()~='overlay' then return false end
  local a=self.app.auth
  local n=self.app.ledger.notice
  return n~=nil and n.owner==a.id and a.ok and a.connected and a.roles.org and
   not self.open[0] and not self.panel.open[0] and os.time()<n.expires
 end,function() self:drawPayment() end)
 toast.HideCursor=true
 local goalFrame=imgui.OnFrame(function() return Goal.visible(self) end,function() Goal.draw(self) end)
 goalFrame.HideCursor=true
 imgui.OnFrame(function()
  local a=self.app.auth
  return self.panel.open[0] and a.ok and (a.roles.org or a.roles.family) and a.connected
 end,function() self.panel:draw() end)
 imgui.OnFrame(function() return self.open[0] end,function() self:draw() end)
end
return Window
