local I=require 'mimgui'
local ffi=require 'ffi'
local U=require 'JeffZamka.core.Util'
local V=require 'JeffZamka.ui.Views'
local X={}
local function text(s) I.TextUnformatted(U.utf(s)) end
local function tint(w,s,k) w.theme:text(U.utf(s),k or 'muted') end
local function btn(s,x) return I.Button(U.utf(s),I.ImVec2(x or 132,26)) end
local function buf(n,s)
 local b=I.new.char[n]();s=tostring(s or ''):sub(1,n-1);ffi.copy(b,s,#s);return b
end
local function get(b) return U.trim(ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')) end
local function field(id,b,size)
 I.PushItemWidth(size or 120);I.InputText('##'..id,b,ffi.sizeof(b));I.PopItemWidth()
end
local function send(t,q)
 if t.queued or t.busy then t.note='Дождитесь ответа сервера.';return end
 t.note=nil;t.queued=true;t.app.desk:push('terms',q)
end
local function wrap(s)
 if I.PushTextWrapPos then I.PushTextWrapPos(0);I.TextUnformatted(s);I.PopTextWrapPos() else I.TextUnformatted(s) end
end
function X.help(w,k)
 local t=w.app.terms
 if not t or not k or not V.visible(w,'office') then return end
 local v=t.videos[k]
 if btn('?##learn'..k,28) then
  if v then w.app.desk:push('link','https://www.youtube.com/watch?v='..v) else t.tip=t.tip~=k and k or nil end
 end
 if V.show(w,'accessAdmin') then
  I.SameLine()
  if btn('Видео##edit'..k,69) then
   if t.videoBox and t.videoBox.k==k then t.videoBox=nil else t.videoBox={k=k,id=buf(256,v)} end
  end
  local f=t.videoBox
  if f and f.k==k then
   text('YouTube   /   ссылка или ID, пустое поле удалит видео');field('video',f.id,325);I.SameLine()
   if btn('Сохранить##vid') then
    local s=get(f.id)
    local id=s:match('^https://[%w%.]*youtube%.com/watch%?v=([%w_%-]+)') or s:match('^https://youtu%.be/([%w_%-]+)') or s
    if id=='' or (#id==11 and id:match('^[%w_%-]+$')) then send(t,{op='video',topic=k,video=id})
    else f.bad=true end
   end
   if f.bad then tint(w,'Проверьте ссылку на ролик.','warning') end
  end
 end
 if t.tip==k and not v then I.SameLine();tint(w,'Для этого раздела ролик ещё не добавлен.') end
end
local audiences={all='Всем',only='Выбранным',except='Всем, кроме'}
local function targets(w,t,f)
 f.aud=f.aud or 'all';f.list=f.list or {}
 for i,k in ipairs({'all','only','except'}) do
  if i>1 then I.SameLine() end
  if w:tab(audiences[k],k,f.aud,142) then
   f.aud=k;f.list={}
   if k~='all' then send(t,{op='roster'}) end
  end
 end
 if f.aud=='all' then tint(w,'Всем действующим сотрудникам, кроме автора и служебных аккаунтов.');return end
 if btn('Обновить список',163) then send(t,{op='roster'}) end
 if not t.roster then return end
 for i,r in ipairs(t.roster.items) do
  if i%3~=1 then I.SameLine() end
  if btn((f.list[r.id] and '[x] ' or '[ ] ')..r.nick..'##who'..r.id,194) then f.list[r.id]=not f.list[r.id] end
 end
end
local function broadcast(t,f,q)
 q.audience=f.aud or 'all'
 if q.audience~='all' and q.announce~=false then
  q.selected={}
  for id,on in pairs(f.list) do if on then table.insert(q.selected,tostring(id)) end end
  if #q.selected==0 then t.note='Выберите хотя бы одного человека.';return end
 else q.audience='all' end
 send(t,q)
end
local function prices(w,t)
 w:heading('Цены рангов    /    редакция '..(t.rev or '-'))
 local p=t.policy
 if btn('Обновить из БД',167) then t.edit=nil;send(t,{op='get'}) end
 if not p then return end
 if not V.show(w,'accessAdmin') then
  for i=1,8 do text(t:line(i)) end
  text('Доля на склад   '..p.pct..'%');return
 end
 if not t.edit then
  local f={rev=t.rev,rows={},announce=I.new.bool(true),pct=buf(5,p.pct),min_family=buf(4,p.min_family),free_rank=buf(3,p.free_rank),inactive_days=buf(6,p.inactive_days or 60)}
  for i,v in ipairs(p.ranks) do
   f.rows[i]={buy=buf(16,v.buy),rent=buf(16,v.rent),buy_on=I.new.bool(v.buy_on),rent_on=I.new.bool(v.rent_on),diff=I.new.bool(v.diff)}
  end
  t.edit=f
 end
 local f=t.edit
 if t.rev~=f.rev then tint(w,'Есть новая редакция. Обновление из БД сбросит ваши правки.','warning') end
 tint(w,'Суммы целиком. Аренда за 30 дней. Зачёт прежней цены относится к выкупу.')
 for i,r in ipairs(f.rows) do
  text('['..i..']');I.SameLine();I.Checkbox(U.utf('Выкуп##b'..i),r.buy_on);I.SameLine();field('bprice'..i,r.buy)
  I.SameLine();I.Checkbox(U.utf('Аренда##r'..i),r.rent_on);I.SameLine();field('rprice'..i,r.rent)
  I.SameLine();I.Checkbox(U.utf('Зачёт##d'..i),r.diff)
 end
 I.Separator()
 text('На склад, %');I.SameLine();field('pct',f.pct,52);I.SameLine()
 text('Семья от');I.SameLine();field('minimum',f.min_family,43);I.SameLine()
 text('Бесплатный ранг');I.SameLine();field('free',f.free_rank,43)
 text('Неактив от, дней');I.SameLine();field('inactive_days',f.inactive_days,64)
 I.SameLine();tint(w,'Порог для фильтра «Офлайн» от 1 до 3650 дней.')
 I.Checkbox(U.utf('Сделать объявление'),f.announce)
 if f.announce[0] then targets(w,t,f) end
 if btn('Сохранить условия##admin',208) then
  local days=get(f.inactive_days)
  if not days:match('^%d+$') or tonumber(days)<1 or tonumber(days)>3650 then t.note='Введите целое число дней от 1 до 3650.';return end
  local a={inactive_days=tonumber(days),pct=tonumber(get(f.pct)),min_family=tonumber(get(f.min_family)),free_rank=tonumber(get(f.free_rank)),ranks={}}
  for i,r in ipairs(f.rows) do
   a.ranks[i]={buy=tonumber(get(r.buy)),rent=tonumber(get(r.rent)),buy_on=r.buy_on[0],rent_on=r.rent_on[0],diff=r.diff[0]}
  end
  broadcast(t,f,{op='save',policy=a,rev=f.rev,announce=f.announce[0]})
 end
end
local function card(w,t,m,history)
 I.Separator()
 require('JeffZamka.ui.Avatar').draw(m.author_id)
 tint(w,(m.author_nick or '-')..'    /    '..m.stamp..'    /    '..(audiences[m.audience] or 'Входящие'),'accent')
 if I.PushTextWrapPos then I.PushTextWrapPos(0) end
 w.theme:text(m.headline,'accent')
 if I.PopTextWrapPos then I.PopTextWrapPos() end
 wrap(m.body)
 if history then
  local n,read=0,0
  for _,z in ipairs(m.readers) do
   if not z.cancelled then n=n+1;if z.read~='' then read=read+1 end end
  end
  if btn('Кому    '..read..' / '..n..'##who'..m.id,164) then t.expanded=t.expanded~=m.id and m.id or nil end
  I.SameLine();tint(w,'Не прочитали '..(n-read))
  if t.expanded==m.id then
   for _,z in ipairs(m.readers) do
    tint(w,z.nick..'    /    '..(z.cancelled and 'Снято' or z.read~='' and z.read or 'Не прочитано'),z.read~='' and 'accent' or 'muted')
   end
  end
 elseif U.present(m.read)=='' then
  if btn('Ознакомлен##ack'..m.id,145) then send(t,{op='ack',id=m.id}) end
 else tint(w,'Ознакомлен    '..m.read) end
 I.Spacing()
end
function X.required(w)
 local t=w.app.terms
 w:heading('Новые объявления   /   Осталось прочитать '..t.remaining)
 tint(w,'Подтвердите прочтение каждой новости. Весь список хранится в разделе «Новости».','accent')
 if t.busy or t.queued then tint(w,'Обновление...') elseif t.note then tint(w,t.note) end
 for _,m in ipairs(t.unread) do card(w,t,m,false) end
 I.Separator()
 tint(w,'Если надо срочно вернуться в игру, введите «отложить новости». Они появятся через 5 минут.')
 t.deferInput=t.deferInput or buf(80)
 field('snooze',t.deferInput,280)
 if get(t.deferInput)==U.utf('отложить новости') then
  I.SameLine()
  if btn('Отложить на 5 минут',206) then
   t.locked=false;t.snooze=os.time()+300;t.deferInput=nil;w.open[0]=false;w.page=t.previousPage or 'today'
  end
 end
end
function X.draw(w)
 local t=w.app.terms
 if not t then return end
 if t.busy or t.queued or t.reload then tint(w,'Обновление...') elseif t.note then tint(w,t.note,'accent') end
 if w.page=='prices' then return prices(w,t) end
 local manager=V.show(w,'accessAdmin') or V.show(w,'leader')
 if not manager and (t.tab=='history' or t.tab=='publish') then t.tab='inbox' end
 w:heading('Новости    /    Минск')
 local function tab(s,k)
  if k~='inbox' then I.SameLine() end
  if w:tab(s,k,t.tab,144) then
   t.tab=k
   if k~='publish' then t.tried=true;send(t,{op=k=='inbox' and 'get' or k,offset=0}) end
  end
 end
 tab('Новые   '..t.remaining,'inbox');tab('Мои новости','archive')
 if manager then tab('Написать','publish');tab('Рассылки','history') end
 if t.tab=='publish' then
  t.post=t.post or {headline=buf(330),body=buf(2810)}
  local f=t.post
  text('Заголовок до 80 знаков');field('headline',f.headline,-1)
  text('Текст до 700 знаков')
  if I.InputTextMultiline then I.InputTextMultiline('##post',f.body,ffi.sizeof(f.body),I.ImVec2(-1,100)) else field('post',f.body,-1) end
  targets(w,t,f)
  if btn('Опубликовать',180) then broadcast(t,f,{op='publish',headline=get(f.headline),text=get(f.body):gsub('[%c]+',' ')}) end
  return
 end
 local hist=t.tab=='history'
 local rows=t.unread
 if t.tab~='inbox' then
  local data=t[t.tab]
  if not data then
   if not t.busy and not t.queued and not t.tried and not t.reload and not t.note then t.tried=true;send(t,{op=t.tab,offset=0}) end
   if btn('Загрузить') then send(t,{op=t.tab,offset=0}) end
   return
  end
  t.tried=nil
  local pos=data.offset
  rows=hist and data.history or data.items
  tint(w,'Всего '..data.total..(hist and '' or '    /    Прочитано '..data.acknowledged..'    /    Новых '..t.remaining))
  if btn('< Назад',100) then send(t,{op=t.tab,offset=math.max(0,pos-10)}) end
  I.SameLine();text((1+math.floor(pos/10))..' / '..math.max(1,math.ceil(data.total/10)))
  I.SameLine();if btn('Далее >',100) and pos+10<data.total then send(t,{op=t.tab,offset=pos+10}) end
 elseif t.remaining>#rows then tint(w,'Показаны первые '..#rows..' из '..t.remaining) end
 if #rows==0 then tint(w,'На этой странице сообщений нет.') end
 for _,m in ipairs(rows) do card(w,t,m,hist) end
end
return X
