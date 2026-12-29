local I=require 'mimgui'
local ffi=require 'ffi'
local U=require 'JeffZamka.core.Util'
local R=require 'JeffZamka.services.Reports'
local M={}
local function btn(v,width) return I.Button(U.utf(v),I.ImVec2(width or 136,26)) end
local function text(s) I.TextUnformatted(U.utf(s)) end
local function raw(s) I.TextUnformatted(s) end
local function tone(w,s,k) w.theme:text(U.utf(s),k or 'muted') end
local function input(n,v)
 local b=I.new.char[n]()
 local s=U.present(v)
 ffi.copy(b,s,math.min(n-1,#s));return b
end
local function val(b) return U.trim(ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')) end
local function field(key,b,width)
 I.PushItemWidth(width);I.InputText(U.utf(key),b,ffi.sizeof(b),0);I.PopItemWidth()
end
local function duration(t)
 return string.format('%dч %02dм',math.floor(t/3600),math.floor(t/60)%60)
end
local function confirm(w,s)
 if s.note then tone(w,s.note,'warning') end
 if not s.confirm then return false end
 tone(w,s.confirm.line,'warning')
 if btn('Подтвердить',160) and not s.busy then w.app.desk:push('work',s.confirm.body);s.confirm=nil end
 I.SameLine();if btn('Отмена',97) then s.confirm=nil end
 return true
end
function M.team(w,s)
 local function request(id,n) if not s.busy then w.app.desk:push('work',{action='team',member=id,days=n or s.days}) end end
 w:heading('Активность заместителей')
 for i,pair in ipairs({{1,'Сегодня'},{7,'7 дней'},{30,'30 дней'}}) do
  if i>1 then I.SameLine() end
  if w:tab(pair[2],tostring(pair[1]),tostring(s.days),114) then request(s.member,pair[1]) end
 end
 I.SameLine();if btn('Обновить') then request(s.member) end
 if confirm(w,s) or not s.data then return end
 local data=s.data
 tone(w,data.date..'   '..data.time..' МСК    /    Обновление каждые 30 секунд. Последний пакет виден у каждого зама.')
 local cur,top,total=nil,1,0
 for _,r in ipairs(data.items) do
  if r.id==s.member then cur=r end
  if r.tracking then top=math.max(top,r.playing);total=total+r.playing end
 end
 if cur then
  if btn('< Все замы') then request(nil) end
  I.SameLine();raw(U.present(cur.nick)..'   /   '..U.present(cur.name))
  local percent=math.floor(100*cur.afk/math.max(1,cur.online))
  tone(w,'В игре без АФК   '..duration(cur.playing)..'     Онлайн   '..duration(cur.online)..'     АФК   '..duration(cur.afk)..'   ('..percent..'%)','positive')
  text('Дней в игре   '..cur.playdays..' из '..s.days..'     Рация   '..cur.radio..'     VR   '..cur.vr..'     Семья   '..cur.fam)
  text('В среднем за игровой день без АФК   '..duration(cur.playing/math.max(1,cur.playdays)))
  tone(w,not cur.tracking and 'Учёт выключен. Показана история до отключения.' or 'Последний пакет   '..(tonumber(cur.age) and U.present(cur.seen)..' МСК' or 'нет данных'))
  local function flag(label,k)
   if btn(label..(cur[k] and '   Вкл' or '   Выкл')..'##'..k,206) then
    s.confirm={line=(cur[k] and 'Выключить' or 'Включить')..' «'..label..'» для '..U.present(cur.nick)..'?',body={action='team',op=k,value=not cur[k],rev=cur.rev,days=s.days,member=cur.id}}
   end
  end
  if cur.trackable then flag('Учёт активности','tracking') end
  if cur.manage then I.SameLine();flag('Правка своих','edit');I.SameLine();flag('Удаление своих','remove') end
  I.Separator()
  text('День                  Активность                      Онлайн         АФК             Рация         VR          Семья')
  top=1
  for _,v in ipairs(data.rows) do top=math.max(top,v.online-v.afk) end
  for _,v in ipairs(data.rows) do
   text(v.day);I.SameLine(115);I.ProgressBar((v.online-v.afk)/top,I.ImVec2(152,21),U.utf(duration(v.online-v.afk)))
   I.SameLine(282);text(duration(v.online));I.SameLine(380);text(duration(v.afk))
   I.SameLine(484);text(tostring(v.radio));I.SameLine(562);text(tostring(v.vr));I.SameLine(637);text(tostring(v.fam))
  end
  return
 end
 text('Всего без АФК   '..duration(total)..'     Полосы показывают время относительно лидера за период.')
 text('Заместитель                     Без АФК                        АФК       Рация / VR / Семья     Данные')
 for _,r in ipairs(data.items) do
  if btn((U.present(r.nick)~='' and U.present(r.nick) or '#'..r.id)..'##m'..r.id,180) then request(r.id) end
  I.SameLine(191);I.ProgressBar(r.tracking and r.playing/top or 0,I.ImVec2(146,23),U.utf(r.tracking and duration(r.playing) or 'Учёт выключен'))
  I.SameLine(350);text(math.floor(100*r.afk/math.max(1,r.online))..'%')
  I.SameLine(411);text(r.radio..'  /  '..r.vr..'  /  '..r.fam)
  local age=tonumber(r.age)
  I.SameLine(560);tone(w,not r.enabled and 'Нет доступа' or not r.tracking and 'Пауза' or (age and U.present(r.seen) or 'Нет пакетов'),r.enabled and r.tracking and age and age<150 and 'positive' or 'muted')
 end
end
local function editor(w,s,c)
 local f=s.form
 if not f then return false end
 local q={action='receipt',id=c.id,op=f.op,proof=f.proof,rev=c.proof_rev}
 local good=true
 for _,k in ipairs(f.keys) do
  field(k[2],k.b,k[3]=='url' and 410 or 210)
  local v=val(k.b)
  if k[3]=='int' then
   if v~='' and not v:match('^%d+$') then good=false end
   q[k[1]]=tonumber(v)
  else q[k[1]]=v end
 end
 if btn('Сохранить') then
  if not good or q.url=='' then s.note='Проверьте числа и ссылку.'
  else s.confirm={body=q,line='Сохранить изменения в сделке #'..c.id:sub(1,8)..'?'} end
 end
 I.SameLine();if btn('Отменить правку',174) then s.form=nil;s.note=nil end
 return true
end
local function form(s,op,c,keys)
 for _,k in ipairs(keys) do k.b=input(k[3]=='url' and 514 or 260,c[k[1]]) end
 s.form={op=op,proof=op~='edit' and c.id or nil,keys=keys}
end
function M.receipt(w,s)
 local d=w.app.desk
 w:heading('Карточка сделки')
 if btn('< Назад',100) then w.page=s.origin or 'report' end
 I.SameLine();s.query=s.query or input(48,s.code);field('##saleCode',s.query,322)
 I.SameLine()
 if btn('Открыть по ID',148) and not s.busy then d:push('work',{action='receipt',id=val(s.query)}) end
 if confirm(w,s) then return end
 local a=s.data
 if not a then return tone(w,'Введите первые восемь символов или полный ID из отчёта.') end
 local c=a.card
 local family=c.kind:sub(1,7)=='family_'
 tone(w,c.stamp..' МСК    /    '..R.kind(c.kind)..(c.archived and '    /    Удалена' or ''),'accent')
 if btn('Копировать ID',143) then w.app:push('copy',c.id) end
 I.SameLine();text(c.id)
 text(U.present(c.deputy)..'    >    '..U.present(c.player)..'   '..(tonumber(c.player_id) and '['..c.player_id..']' or '')..'     Ранг '..U.present(c.rank_no)..'     Дней '..U.present(c.days))
 if tonumber(c.previous_rank) then text('Прежний ранг   '..c.previous_rank) end
 if type(c.recovery)=='string' and c.recovery~='' then raw(U.utf('Восстановление   ')..c.recovery) end
 if c.upgraded then
  tone(w,'Повышение    /    зачёт '..R.amount(c.credit or 0)..(tonumber(c.left_days) and ('    /    остаток '..c.left_days..' дн.') or ''),'accent')
 end
 if c.kind=='visa' then text(c.visa_deposit and 'Виза с перечислением на склад' or 'Виза без перечисления на склад') end
 if tonumber(c.days) and tonumber(c.system_paid) then text('За сутки по системе   '..R.amount(c.system_paid/c.days)) end
 if family then raw(U.utf('Ранее   ')..U.present(c.old_rank)..'   '..U.present(c.title)) end
 text('Стоимость    '..R.amount(c.agreed)..'      Через систему    '..R.amount(c.system_paid or 0))
 if not family then
  local due=c.share+c.extra-c.paid
  text('На склад   '..R.amount(c.share)..'   ('..c.percent..'%)     Доплата   '..R.amount(c.extra)..'     Внесено   '..R.amount(c.paid))
  tone(w,'Осталось   '..R.amount(due)..'      Telegram   '..U.present(c.tg_state),due>0 and 'warning' or 'positive')
 end
 if editor(w,s,c) then return end
 if a.edit and not c.archived and btn('Изменить сделку',187) then
  local keys={{'player','Ник игрока'},{'agreed','Цена целиком','int'}}
  if c.kind~='visa' then keys[#keys+1]={'rank_no','Ранг','int'} end
  if not family then
   if tonumber(c.days) then
    keys[#keys+1]={'days','Дней','int'};keys[#keys+1]={'system_paid','Через систему','int'};keys[#keys+1]={'percent','На склад, %','int'}
   end
   keys[#keys+1]={'previous_rank','Прошлый ранг','int'};keys[#keys+1]={'recovery','Причина восстановления'}
  end
  form(s,'edit',c,keys)
 end
 if a.remove then
  if not c.archived and a.edit then I.SameLine() end
  local label=c.archived and 'Восстановить' or 'Удалить из отчёта'
  if btn(label,190) then s.confirm={body={action='receipt',id=c.id,rev=c.proof_rev,op=c.archived and 'restore' or 'archive'},line=label..' #'..c.id:sub(1,8)..'? В игре ничего не изменится.'} end
 end
 local x=s.pendingPNG
 if x and x.id==c.id and a.own and not c.archived and not s.uploading then
  tone(w,'Публикация на ImgBB    /    '..(x.proof==c.id and 'Приём' or 'Взнос #'..x.proof:sub(1,8)),'warning')
  text((x.path:match('[^\\/]+$') or 'PNG')..'    '..math.ceil(x.size/1024)..' КБ')
  if btn('Отправить снимок',175) then d:push('uploadPNG',x) end
  I.SameLine();if btn('Отмена##pick',112) then s.pendingPNG=nil end
 end
 local function shot(p,url)
  url=U.present(url)
  if url~='' then
   if btn('Открыть##'..p.id,105) then d:push('link',url) end
   I.SameLine();if btn('Копировать##'..p.id,123) then w.app:push('copy',url) end
   I.SameLine()
  else tone(w,'Нет снимка','warning');I.SameLine() end
  if not c.archived and ((url~='' and a.edit) or (url=='' and (a.own or a.manager))) then
   if btn((url=='' and 'Добавить ссылку' or 'Заменить')..'##'..p.id,157) then form(s,'proof',{id=p.id,url=url},{{'url','Ссылка ImgBB','url'}}) end
   if url~='' and a.remove then I.SameLine() end
  end
  if not c.archived and a.remove and url~='' and btn('Убрать##'..p.id,99) then
   s.confirm={line='Убрать ссылку на снимок из этой сделки?',body={action='receipt',op='proof',id=c.id,rev=c.proof_rev,proof=p.id,url=''}}
  end
  if a.own and not c.archived and not s.uploading and not w.app.chooser then
   if btn((url=='' and 'Выбрать PNG' or '+ Ещё снимок')..'##file'..p.id,162) then
    d:push('pickPNG',{id=c.id,rev=c.proof_rev,proof=p.id,extra=url~=''})
   end
   I.SameLine()
   if btn('Путь из буфера##clip'..p.id,150) then
    d:push('pastePNG',{id=c.id,rev=c.proof_rev,proof=p.id,extra=url~=''})
   end
  end
  local n=0
  for _,extra in ipairs(c.attachments or {}) do
   if extra.proof==p.id then
    n=n+1
    if btn('Доп. снимок '..n..'##'..extra.id,152) then d:push('link',extra.url) end
    I.SameLine();if btn('Скопировать##attach'..extra.id,129) then w.app:push('copy',extra.url) end
   end
  end
 end
 if not family then
  I.Separator();text('Подтверждение операции');shot(c,c.shot)
  for i,p in ipairs(c.deposits) do
   I.Separator();text('Взнос '..i..'     '..p.stamp..'     '..p.payer..'   +'..R.amount(p.amount)..'    '..(p.via=='chat' and 'Чат' or 'Вручную'))
   shot(p,p.url)
   if a.edit and not c.archived then
    if btn('Правка взноса##'..p.id,156) then form(s,'payment',p,{{'payer','Плательщик'},{'amount','Сумма','int'}}) end
   end
  end
 end
 if a.manager then
  I.Separator();tone(w,'Последние изменения')
  local actions={edit='изменение',proof='снимок',archive='удаление',restore='возврат',payment='взнос'}
  for _,h in ipairs(a.changes or {}) do text(h.changed..'   '..U.present(h.who)..'   '..(actions[h.operation] or h.operation)) end
 end
end
function M.draw(w)
 local d=w.app.desk
 if w.page=='team' then M.team(w,d.team) else M.receipt(w,d.receipt) end
end
return M
