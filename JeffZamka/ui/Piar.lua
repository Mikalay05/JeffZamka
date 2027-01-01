local ffi=require 'ffi'
local I=require 'mimgui'
local U=require 'JeffZamka.core.Util'
local P={}
local function buffer(len,text)
 local b=I.new.char[len]()
 local s=tostring(text or '')
 ffi.copy(b,s,math.min(#s,len-1))
 return b
end
local function read(b)
 return ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')
end
local function btn(s,w) return I.Button(U.utf(s),I.ImVec2(w or 120,27)) end
local function label(s) I.TextUnformatted(U.utf(s)) end
local function field(id,b,width)
 I.PushItemWidth(width)
 I.InputText(id,b,ffi.sizeof(b),0);I.PopItemWidth()
end
local function check(s,b) I.Checkbox(U.utf(s),b) end
local function fresh(a)
 local opt=a:settings()
 local e={chats={},phone=buffer(14,a:phone()),limit=buffer(12,opt.maxCost or a.cfg.limit),
  onLogin=I.new.bool(opt.onLogin==true),autoPay=I.new.bool(opt.autoPay==true)}
 for _,k in ipairs(a.names) do
  local c=a.cfg.chats[k]
  e.chats[k]={enabled=I.new.bool(c.enabled),delay=buffer(8,c.delay),start=buffer(8,c.start_delay)}
 end
 return e
end
local function open(e,a,index)
 local v=a:rows()[index] or {text='',actual=true,selected_chats={}}
 e.ad={text=buffer(512,v.text),active=I.new.bool(v.actual),keys={},index=index}
 for _,k in ipairs(a.names) do e.ad.keys[k]=I.new.bool(false) end
 for _,k in ipairs(v.selected_chats) do e.ad.keys[k][0]=true end
end
local function editor(w,a,e)
 local d=e.ad
 local function send(x) x.op='edit';w.app:push('piar',x) end
 w:heading(d.index and 'Фраза '..d.index or 'Новая фраза')
 label('Одна строка. Вставьте {phone} на месте номера телефона.')
 label('Показывать, только если свободен ранг. Без свежих данных фраза пропускается.')
 label('При одном свободном месте после номера ранга появится (ласт слот).')
 local mark=read(d.text):match('^%s*{slot([1-9])}')
 for n=0,9 do
  if n>0 then I.SameLine() end
  if w:tab(n==0 and 'Всегда' or tostring(n),'mask'..n,'mask'..(mark or '0'),n==0 and 85 or 49) then
   local clean=read(d.text):gsub('^%s*{slot[1-9]}%s*','')
   if #clean<496 then d.text=buffer(512,(n==0 and '' or '{slot'..n..'} ')..clean) end
  end
 end
 field('##adtext',d.text,-1)
 local text=read(d.text)
 if d.previous~=text or d.phone~=a:phone() or d.previewAt~=os.time() then
  d.previewAt=os.time()
  d.previous=text;d.phone=a:phone()
  d.cmd,d.why=a:line('fam',text,true)
 end
 local cmd,why=d.cmd,d.why
 if cmd then
  label('Предпросмотр    /    '..#cmd..' из 144 байт с /fam')
  local raw=cmd:sub(6)
  for i=1,#raw,64 do label(raw:sub(i,i+63)) end
  if a:phone()=='' and text:find('{phone}',1,true) then label('Нули в примере. Укажите номер на вкладке «Настройки».') end
 else label(why) end
 I.Spacing();check('Активна',d.active)
 for _,k in ipairs(a.names) do I.SameLine();check('/'..k,d.keys[k]) end
 I.Spacing()
 if btn('Сохранить',144) then
  local keys={}
  for _,k in ipairs(a.names) do if d.keys[k][0] then keys[#keys+1]=k end end
  send({index=d.index,text=text,actual=d.active[0],selected_chats=keys})
 end
 I.SameLine();if btn('Отмена') then e.ad=nil end
 if d.index then
  I.SameLine()
  if btn(d.confirm and 'Точно удалить?' or 'Удалить',150) then
   if d.confirm then send({what='remove',index=d.index}) else d.confirm=true end
  end
 end
end
local function options(w,a,e)
 if e.phoneReload then e.phone=buffer(14,a:phone());e.phoneReload=nil end
 check('Запускать автопиар при входе в игру',e.onLogin)
 check('Автоматически оплачивать свои объявления /vr',e.autoPay)
 label('Телефон');I.SameLine(146);field('##phone',e.phone,136);I.SameLine()
 if btn('Узнать /number',174) then w.app:push('piar',{op='number'}) end
 label('Лимит /vr за одно сообщение, $');I.SameLine();field('##limit',e.limit,128)
 label('Для автооплаты нужен лимит больше нуля. Дороже лимита подтверждаете вручную.')
 I.Spacing();I.Separator()
 label('Включён');I.SameLine(145);label('Пауза, сек.');I.SameLine(275);label('Старт, сек.');I.SameLine(406);label('Очередь')
 for _,k in ipairs(a.names) do
  local c=e.chats[k]
  check('/'..k,c.enabled);I.SameLine(145);field('##d'..k,c.delay,98);I.SameLine(275);field('##s'..k,c.start,98)
  I.SameLine(406);label(a:statusLine(k))
 end
 I.Spacing()
 if btn('Сохранить настройки',218) then
  local x={op='edit',what='options',phone=U.trim(read(e.phone)),limit=read(e.limit),chats={},onLogin=e.onLogin[0],autoPay=e.autoPay[0]}
  for k,c in pairs(e.chats) do x.chats[k]={delay=read(c.delay),start_delay=read(c.start),enabled=c.enabled[0]} end
  w.app:push('piar',x)
 end
end
local function cloud(w,a,e)
 local s=a.sync
 if not s then return end
 local function push(op,key) w.app:push('piar',{op=op,key=key,revision=s.version}) end
 local function confirm(op,title,repeated,width)
  if btn((e.confirm==op and repeated or title)..'##confirm'..op,width or 190) then
   if e.confirm==op and e.rev==s.version then
    e.confirm=nil;push(op)
   else e.confirm=op;e.rev=s.version end
  end
 end
 if not s.busy then
  if w:tab('Общий  v'..s.version,'team',s.mode,135) then push('mode','team') end
  I.SameLine()
  if w:tab('Мои фразы','personal',s.mode,131) then push('mode','personal') end
  if s.draft then
   I.SameLine()
   if w:tab('Черновик  v'..s.draft.base,'draft',s.mode,148) then push('mode','draft') end
  end
  I.SameLine()
  if btn('Синхронизировать',186) then e.confirm=nil;push('sync') end
 end
 w.theme:text(U.utf(s.status or 'Ожидаем доступ к общему списку...'),s.busy and 'muted' or 'accent')
 if s.busy then return end
 if s.mode=='draft' and s.draft then
  if s.canEdit then
   if s.draft.base==s.version then
    confirm('publish','Опубликовать для всех','Подтвердить публикацию',238)
   else
    confirm('rebase','Сверил с версией '..s.version,'Оставить мой список',220)
   end
   I.SameLine()
  end
  confirm('discard','Удалить черновик','Точно удалить?',184)
 elseif s.mode=='personal' and s.canEdit and not s.draft then
  if btn('Сделать общим черновиком',258) then push('stage') end
 elseif s.mode=='team' and s.draft then
  label('Есть черновик. Для редактирования откройте его.')
 end
 if e.confirm then
  I.SameLine();if btn('Отмена##cloud',97) then e.confirm=nil end
  if e.confirm~='discard' then label('Публикация заменит весь общий список. Сверьте активные фразы и чаты.') end
 end
end

local function library(w,a,e)
 local ads=a:rows()
 local editable=not e.confirm and (not a.sync or a.sync:editable())
 if editable then
  if btn('+ Новая фраза',171) then open(e,a,nil) end
 else label('Просмотр') end
 local page=math.max(1,math.min(w.piarPage or 1,math.ceil(#ads/5)))
 I.SameLine();if btn('<##pr',40) then w.piarPage=math.max(page-1,1) end
 I.SameLine();label('Стр. '..page..' / '..math.max(1,math.ceil(#ads/5))..'     Фраз: '..#ads)
 I.SameLine();if btn('>##pr',40) then w.piarPage=math.min(page+1,math.ceil(#ads/5)) end
 for i=(page-1)*5+1,math.min(page*5,#ads) do
  local v=ads[i]
  I.Separator()
  if editable then
   if btn('Изменить##ad'..i,110) then open(e,a,i) end
  else label('Фраза '..i) end
  I.SameLine(136);w.theme:text(U.utf(i..(v.actual and '   Вкл.' or '   Выкл.')),v.actual and 'positive' or 'muted')
  I.SameLine(254);label(table.concat(v.selected_chats,'   /   '))
  if editable then
  I.SameLine(480)
  if btn('Копия##dup'..i,90) then open(e,a,i);e.ad.index=nil end

  I.SameLine(581)
  if btn((v.actual and 'Выкл.' or 'Вкл.')..'##toggle'..i,83) then
   w.app:push('piar',{op='edit',index=i,text=v.text,actual=not v.actual,selected_chats=v.selected_chats})
  end
  end
  if I.PushTextWrapPos and I.PopTextWrapPos then
   I.PushTextWrapPos(670);I.TextUnformatted(v.text);I.PopTextWrapPos()
  else I.TextUnformatted(v.text) end
 end
end
function P.settings(w)
 local a=w.app.piar
 if not a or not w.app.auth.connected then return label('Подключитесь к серверу') end
 if not w.piarEdit then w.piarEdit=fresh(a) end
 if w.piarEdit.ad then return label('Завершите редактирование фразы в Автопиаре.') end
 if a.status then label(a.status) end
 options(w,a,w.piarEdit)
end
function P.draw(w)
 local a=w.app.piar
 w:heading('Автопиар')
 local auth=w.app.auth
 if not (auth.roles.org or auth.roles.family or auth.roles.leader) or not auth.connected then return label('Нет доступа') end
 if not a then return label('Проверьте файлы автопиара. Подробности в журнале загрузки.') end
 if not w.piarEdit then w.piarEdit=fresh(a) end
 local e=w.piarEdit
 if btn('Запустить',135) then w.app:push('piar',{op='start'}) end
 I.SameLine();if btn('Остановить',143) then w.app:push('piar',{op='stop'}) end
 I.SameLine();w.theme:text(U.utf(next(a.running) and 'Пауза до закрытия окна' or 'Рассылка выключена'),'accent')
 if a.status then label(a.status) else label('После сохранения рассылка остановится. Запустите её снова вручную.') end
 local prefs=a:settings()
 label('Автозапуск   '..(prefs.onLogin and 'вкл.' or 'выкл.')..'     /     Оплата /vr   '..(a:paymentLimit()>0 and ('до $'..a:paymentLimit()) or 'вручную'))
 I.Spacing()
 if e.ad then return editor(w,a,e) end
 local current=w.piarPageMode or 'ads'
 if w:tab('Фразы','ads',current,150) then w.piarPageMode='ads' end
 I.SameLine()
 if w:tab('Настройки','options',current,180) then w.piarPageMode='options' end
 I.Separator()
 if current=='ads' then
  cloud(w,a,e)
  if not a.sync or not a.sync.busy then library(w,a,e) end
 else options(w,a,e) end
end
return P
