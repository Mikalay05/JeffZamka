local I=require 'mimgui'
local ffi=require 'ffi'
local U=require 'JeffZamka.core.Util'
local J=require 'JeffZamka.services.Journals'
local P={}
local function buf(n,s)
 local b=I.new.char[n]();s=U.present(s)
 ffi.copy(b,s,math.min(#s,n-1));return b
end
local function read(b) return U.trim(ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')) end
local function txt(s) I.TextUnformatted(U.utf(s)) end
local function badge(w,s,c) w.theme:text(U.utf(s),c or 'muted') end
local function raw(s) I.TextUnformatted(U.present(s)) end
local function btn(s,x) return I.Button(U.utf(s),I.ImVec2(x or 150,28)) end
local function input(id,b,x)
 I.PushItemWidth(x);I.InputText('##people'..id,b,ffi.sizeof(b),0);I.PopItemWidth()
end
local function send(w,op,data)
 w.app:push('access',{op=op,gen=w.app.auth.generation,data=data})
end
function P.request(w)
 local a=w.app.access;if not a then return end
 I.Spacing();w:heading('Получить доступ в игре')
 if a.message then badge(w,a.message,'accent') end
 local r=a.ticket
 if r then
  txt(r.nick..'    /    UID '..r.uid..'    /    заявка '..r.id:sub(1,8))
  badge(w,'Код подтверждения     '..r.code:sub(1,4)..' '..r.code:sub(5)..'     /     осталось '..math.max(0,r.expires-os.time())..' с','positive')
  txt('Сообщите код и номер заявки руководителю лично. Не публикуйте их в чате.')
  txt('После выдачи токена старый ключ этой учётной записи перестанет работать.')
  if a.busy then return txt('Проверяю...') end
  if btn('Проверить и получить токен',277) then send(w,'check') end
  I.SameLine();if btn('Отозвать заявку',171) then send(w,'cancel') end
 else
  if a.busy or a.lookup then return end
  if btn('Запросить токен',206) then send(w,'request') end
  I.SameLine();badge(w,'Скрипт прочитает ваш ник и UID через /id.')
  if btn(w.handUid and 'Скрыть ввод UID' or 'Ввести UID вручную',206) then w.handUid=not w.handUid end
  if w.handUid then
   w.ownUid=w.ownUid or buf(16)
   I.SameLine();input('ownuid',w.ownUid,148)
   I.SameLine();if btn('Отправить',130) then w.app:push('access',{op='request',uid=read(w.ownUid)}) end
  end
 end
end
local roles={{'org','Организация'},{'family','Семья'},{'leader','Лидер организации'},{'audit','Аудит запросов'},
 {'editor','Редактор пиара'},{'sales','Все продажи'},{'bot','Бот / служебный аккаунт'}}
local function form(w,r)
 local a=w.app.access
 r=r or {org=true,identity=true}
 local f={r=r,appointed=buf(12,r.appointed),tg=buf(17,r.tg),nick=buf(25,r.nick),name=buf(166,r.name),uid=buf(16,r.uid),flags={},allow={}}
 for _,pair in ipairs(roles) do f.flags[pair[1]]=I.new.bool(r[pair[1]]==true) end
 local denied={}
 if type(r.disabled)=='table' then for _,k in ipairs(r.disabled) do denied[k]=true end end
 for _,j in ipairs(J.catalog) do f.allow[j[1]]=I.new.bool(not denied[j[1]]) end
 a.form=f;a.note=nil;a.confirm=nil
end
local function journals(admin)
 local arr={}
 for _,j in ipairs(J.catalog) do
  local k=j[1]
  if k~='employment_history' and k~='family_cashflow' and k~='access_audit' and
    (admin or k:sub(1,7)~='family_') then arr[#arr+1]=j end
 end
 return arr
end
local function values(f,admin)
 local r=f.r
 local b={op=r.id and 'edit' or 'add',id=r.id,rev=r.rev,disabled=setmetatable({},{__jsontype='array'})}
 if admin then b.tg=read(f.tg) end
 if r.identity then b.appointed=read(f.appointed);b.nick=read(f.nick);b.name=read(f.name);b.uid=read(f.uid) end
 for _,pair in ipairs(roles) do local k=pair[1];if admin or k=='org' then b[k]=f.flags[k][0] end end
 for _,j in ipairs(journals(admin)) do if not f.allow[j[1]][0] then b.disabled[#b.disabled+1]=j[1] end end
 return b
end
local function profile(w,a,admin)
 local f=a.form;local r=f.r
 if btn('< К списку',134) then a.form=nil;a.confirm=nil;a.note=nil;return end
 I.SameLine();badge(w,r.id and ('Участник #'..r.id) or 'Новый заместитель','accent')
 if r.identity then
  txt('Игровой ник');I.SameLine(195);input('nick',f.nick,260)
  txt('Псевдоним');I.SameLine(195);input('alias',f.name,260)
  txt('Игровой UID из /id');I.SameLine(195);input('uid',f.uid,145)
  txt('Назначен');I.SameLine(195);input('appointed',f.appointed,145);I.SameLine();badge(w,'ГГГГ-ММ-ДД')
  if admin then
   txt('Telegram ID');I.SameLine(195);input('telegram',f.tg,202)
   badge(w,'Числовой ID из /start. Вводите после сверки личности. Пусто - снять привязку.','warning')
  end
  if r.id then badge(w,'Смена ника или ранее привязанного UID отзывает старый токен.','warning') end
  if not r.id and admin then badge(w,'Назначение лидера или аудит дают расширенные права. Сверьте игровой UID.') end
 else raw(U.present(r.nick)..'  /  '..U.present(r.name));badge(w,'Доступны только права организации.') end
 I.Separator()
 for i,pair in ipairs(roles) do
  if admin or i==1 then
   if i%2==0 then I.SameLine(290) end
   I.Checkbox(U.utf(pair[2])..'##flags'..i,f.flags[pair[1]])
  end
 end
 if admin and r.manager then badge(w,'Администратор БД. Полномочия администратора назначаются через SQL.','warning') end
 if btn(f.more and '- Свернуть журналы' or '+ Доступ к журналам',219) then f.more=not f.more end
 if f.more then
  badge(w,'Журналы работают в пределах роли. Трудовая и склад учитывают выбранные источники.')
  for i,j in ipairs(journals(admin)) do
   if i%2==0 then I.SameLine(314) end
   I.Checkbox(U.utf(j[2])..'##journal'..i,f.allow[j[1]])
  end
 end
 I.Separator()
 if a.confirm then
  local question={revoke='Отозвать токен и незакрытые заявки?',block='Заблокировать вход и отозвать токен?',
   unblock='Разблокировать запись без восстановления старого токена?',edit='Сохранить изменения и отменить открытые заявки?',add='Создать запись без активного токена?'}
  badge(w,question[a.confirm],'warning')
  if btn('Подтвердить',163) then
   local op=a.confirm;a.confirm=nil
   send(w,'apply',(op=='edit' or op=='add') and values(f,admin) or {op=op,id=r.id,rev=r.rev})
  end
  I.SameLine();if btn('Отмена',110) then a.confirm=nil end
  return
 end
 if btn(r.id and 'Сохранить' or 'Создать',160) then a.confirm=r.id and 'edit' or 'add' end
 if admin and r.id then
  if r.active then I.SameLine();if btn('Отозвать токен',166) then a.confirm='revoke' end end
  I.SameLine();if btn(r.blocked and 'Разблокировать' or 'Заблокировать',166) then a.confirm=r.blocked and 'unblock' or 'block' end
 end
end
local function browse(w,tab,step)
 local a=w.app.access
 local q=read(w.peopleFields.q)
 if tab~=a.tab then w.peopleFields.q=buf(128);q='' end
 if step then q=a.query or '' end
 w.app:push('access',{op='browse',gen=w.app.auth.generation,tab=tab,query=q,step=step})
end
local function requestRow(w,a,r)
 txt('Заявка '..r.id:sub(1,8)..'    /    '..r.stamp..'    /    до '..r.until_msk..' МСК')
 raw(r.nick..'   /   UID '..r.uid..'   /   '..r.name)
 if a.selected~=r then
  if btn('Рассмотреть##'..r.id,174) then a.selected=r;a.note=nil;a.code=buf(16);a.reason=buf(202) end
  return
 end
 if r.active then badge(w,'Получение нового токена отключит прежний.','warning') end
 txt('Сверьте игрока по UID и запросите у него лично код этой заявки.')
 txt('Код');I.SameLine(138);input('code',a.code,165)
 I.SameLine();if btn('Одобрить',148) then
  send(w,'apply',{op='approve',request=r.id,member=r.member,code=(read(a.code):gsub('%s',''))})
 end
 txt('Причина');I.SameLine(138);input('reason',a.reason,243)
 I.SameLine();if btn('Отклонить',140) then send(w,'apply',{op='deny',request=r.id,member=r.member,reason=read(a.reason)}) end
end
local verbs={requested='Запрос токена',checked='Проверка статуса',unmatched='Нет совпадения',
 issued='Выдан токен',approved='Одобрено',denied='Отказ',forbidden='Нет права',expired='Истёк срок',
 invalidated='Права изменились',cancelled='Заявка отменена',bad_code='Ошибка кода',add='Создан профиль',
 edit='Изменён профиль',revoke='Отзыв токена',block='Блокировка',unblock='Разблокировка',
 bootstrap='Назначен администратор',list='Просмотр состава',inbox='Просмотр заявок',log='Просмотр аудита'}
local function detail(w,x,caption)
 if type(x)~='table' then return end
 badge(w,caption,'accent')
 raw(U.present(x.nick)..'   /   '..U.present(x.name)..'   /   UID '..U.present(x.uid))
 local arr={}
 for _,k in ipairs(roles) do if x[k[1]] then arr[#arr+1]=k[2] end end
 txt('Включено    '..table.concat(arr,', '))
 if type(x.disabled)=='table' and #x.disabled>0 then
  local names={}
  for _,k in ipairs(x.disabled) do for _,j in ipairs(J.catalog) do if j[1]==k then names[#names+1]=j[2] end end end
  txt('Закрыты журналы    '..table.concat(names,', '))
 end
end
local function audit(w,a,r)
 if btn(r.stamp..'##event'..r.id,200) then a.selected=a.selected~=r and r or nil end
 I.SameLine();badge(w,verbs[r.event] or r.event,'accent')
 raw((U.present(r.actor_name)~='' and U.present(r.actor_name)..' #'..U.present(r.actor) or U.utf('Система / заявитель'))..
  (U.present(r.target)~='' and '   >   '..U.present(r.target_name)..' #'..U.present(r.target) or ''))
 if a.selected~=r then return end
 local d=r.detail or {}
 if U.present(r.request_id)~='' then raw(U.present(r.request_id)) end
 if d.nick then raw(U.present(d.nick)..'   UID '..U.present(d.uid)) end
 if d.reason then raw(d.reason) end
 if d.state then raw(d.state) end
 if d.fingerprint then txt('Отпечаток токена    '..d.fingerprint) end
 if d.op then txt('Операция    '..(verbs[d.op] or d.op)) end
 if d.replaced then txt('Заменён предыдущий токен') end
 if d.revoked then txt('Старый токен отозван') end
 if d.cancelled then txt('Закрыто заявок    '..d.cancelled) end
 if d.count then txt('Получено записей    '..d.count) end
 if type(d.ids)=='table' then
  local ids={}
  for _,v in ipairs(d.ids) do ids[#ids+1]=tostring(v):sub(1,8) end
  if #ids>0 then raw('ID    '..table.concat(ids,', ')) end
 end
 detail(w,d.before,'До');detail(w,d.after,'После')
end
function P.draw(w)
 local a=w.app.access
 if not a or not a:may() then return txt('Нет доступа') end
 local admin=w.app.auth.roles.accessAdmin
 if not w.peopleFields then w.peopleFields={q=buf(128)} end
 w:heading(admin and 'Пользователи   /   Администратор БД' or 'Пользователи   /   Лидер организации')
 if a.busy then return badge(w,'Запрос к серверу...','accent') end
 if a.flash and os.time()<a.flashUntil then badge(w,a.flash,'positive') end
 local tabs={{'list','Состав'},{'inbox','Заявки'},{'log','Аудит доступа'}}
 if admin then tabs[4]={'missed','Без привязки'} end
 for i,pair in ipairs(tabs) do
  if i>1 then I.SameLine() end
  if w:tab(pair[2],pair[1]..'##people',a.tab..'##people',172) then browse(w,pair[1]) end
 end
 if a.note then badge(w,a.note,'warning') end
 if a.form then return profile(w,a,admin) end
 if a.tab~='inbox' then
  input('query',w.peopleFields.q,237);I.SameLine()
 end
 if btn(a.tab=='inbox' and 'Обновить заявки' or 'Найти / обновить',176) then browse(w,a.tab) end
 if a.tab=='list' then I.SameLine();if btn('+ Новый зам',156) then form(w) end end
 if a.tab=='inbox' and admin then badge(w,'Нет запроса? Сверьте ник, игровой UID и роль на вкладке «Без привязки».') end
 if a.tab=='missed' then
  badge(w,'Попытки входа без совпадения. Сначала сверьте UID через /id. После правки нужен новый запрос.','warning')
 end
 if a.tab=='log' then badge(w,'Время МСК. Нажмите на дату для подробностей.') end
 if not admin and a.tab=='inbox' then badge(w,'Общие и привилегированные учётные записи подтверждает администратор.') end
 for _,r in ipairs(a.items) do
  I.Separator()
  if a.tab=='list' then badge(w,(r.bot and 'Служебный / ' or '')..(U.present(r.version)~='' and ('v'..r.version..'    вход '..U.present(r.last_auth)) or 'Версия ещё не зарегистрирована'),'accent') end
  if a.tab=='inbox' then requestRow(w,a,r)
  elseif a.tab=='missed' then
   raw(r.stamp..'    '..r.nick..'    UID '..r.uid..'      '..r.reason)
   if U.present(r.member)=='' then
    if btn('Создать после проверки##miss'..r.id,240) then form(w,{identity=true,nick=r.nick,uid=r.uid,org=true}) end
   else
    if btn('Найти запись #'..r.member..'##miss'..r.id,217) then
     w.peopleFields.q=buf(128,'#'..r.member)
     w.app:push('access',{op='browse',gen=w.app.auth.generation,tab='list',query='#'..r.member}) end
   end
  elseif a.tab=='log' then audit(w,a,r)
  else
   if r.editable then
    if btn('Изменить##user'..r.id,115) then form(w,r) end
   else badge(w,r.self and 'Вы' or 'Просмотр') end
   I.SameLine(130);raw('#'..r.id..'   '..r.name..'   /   '..U.present(r.nick)..'    UID '..U.present(r.uid))
   if U.present(r.appointed)~='' then badge(w,'Назначен '..r.appointed..'    /    Стаж '..tostring(r.tenure)..' дн.') end
   if admin and U.present(r.tg)~='' then
    if btn('Telegram  '..r.tg..'##tg'..r.id,217) then w.app.desk:push('link','tg://user?id='..r.tg) end
   end
   local state=r.blocked and 'Блокировка' or (r.active==true and 'Токен активен' or (r.active==false and 'Без токена' or ''))
   badge(w,(r.org and 'Организация' or 'Организация выкл.')..(r.family and '   /   Семья' or '')..
     (r.leader and '   /   Лидер' or '')..(r.manager and '   /   Админ БД' or '')..'    '..state,r.active and 'positive' or 'muted')
  end
 end
 if #a.history>0 then if btn('< Назад',118) then browse(w,a.tab,'prev') end end
 if #a.items==12 then if #a.history>0 then I.SameLine() end;if btn('Далее >',118) then browse(w,a.tab,'next') end end
end
return P
