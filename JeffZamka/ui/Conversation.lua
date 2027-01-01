local I=require 'mimgui'
local ffi=require 'ffi'
local U=require 'JeffZamka.core.Util'
local H={}
local function btn(s,width) return I.Button(U.utf(s),I.ImVec2(width,24)) end
local function read(b) return U.trim(ffi.string(b,ffi.sizeof(b)):match('^[^%z]*')) end
local function edit(k,b,width,flags)
 I.PushItemWidth(width);local v=I.InputText('##'..k,b,ffi.sizeof(b),flags or 0);I.PopItemWidth();return v
end
local function tint(w,s,key) w.theme:text(U.utf(s),key or 'muted') end
local function draft(c,key)
 if not c.drafts[key] then
  if #c.keys>=22 then c.drafts[table.remove(c.keys,1)]=nil end
  c.keys[#c.keys+1]=key;c.drafts[key]=I.new.char[440]()
 end
 return c.drafts[key]
end
local names={fstock='Фам склад',fcar='Фам авто',ad='Объявления',vip='VIP чат',vr='VIP рекл.',r='Рация',fam='Семья',al='Альянс',talk='Беседа',fnews='Новости семьи',items='Предметы',snews='Новости штата',donor='День донорства',loot='Пункт выдачи',hint='Подсказки',shop='Реклама сервера',d='Департамент',luck='Удача',all='Все',other='Игра'}
local function split(s,px)
 local rows={}
 while #s>0 do
  local lo,hi=1,#s
  while lo<hi do
   local mid=math.ceil((lo+hi)/2)
   if I.CalcTextSize(U.utf(s:sub(1,mid))).x<=px then lo=mid else hi=mid-1 end
  end
  if lo<#s then lo=s:sub(1,lo):match('.*()%s') or lo end
  rows[#rows+1]=s:sub(1,lo);s=s:sub(lo+1)
 end
 return rows
end
local function bubble(w,d,r,i,width,passive)
 local who=r.mine and 'Вы' or r.who or names[r.cat]
 local addon=d.addons and d.addons.chat
 local head=(addon and addon:rank(r) or '')..who..(r.id and ' ['..r.id..']' or '')..'  ·  '..r.stamp
 if who~=names[r.cat] then head=head..'  ·  '..names[r.cat] end
 local msg=r.line
 if r.who and r.id and r.cat~='other' then
  local prefix=r.who..'%['..r.id..'%]'
  local trimmed=msg:match('^.-'..prefix..'%s*говорит:%s*(.+)') or msg:match('^.-'..prefix..'%s*:%s*(.+)')
  msg=trimmed or msg
 end
 local limit=math.max(185,math.floor(width*.81))
 if not r.render or r.render.limit~=limit then
  local lines=split(msg,limit-22)
  local bw=I.CalcTextSize(U.utf(head)).x+24
  for _,v in ipairs(lines) do bw=math.max(bw,I.CalcTextSize(U.utf(v)).x+22) end
  r.render={limit=limit,lines=lines,width=math.min(limit,bw)}
 end
 local b=r.render
 local hex=r.cat~='other' and w.app.desk.chat:color(r.cat) or nil
 if r.who then hex=w.app.desk.chat:personColor(r.who) end
 if r.mine then hex='#FFFFFF' end
 if r.mine then I.SetCursorPosX(math.max(6,width-b.width)) end
 local f=I.WindowFlags
 I.PushStyleColor(I.Col.ChildBg,w.theme:pick(r.mine and 'active' or 'panel'))
 local round=I.PushStyleVarFloat and I.StyleVar and I.StyleVar.ChildRounding
 if round then I.PushStyleVarFloat(I.StyleVar.ChildRounding,9) end
 local visible=I.BeginChild('##msg'..i,I.ImVec2(b.width,17+(#b.lines+1)*I.GetTextLineHeightWithSpacing()),true,f.NoScrollbar+f.NoScrollWithMouse+(passive and f.NoInputs or 0))
 if visible then
  w.theme:text(U.utf(head),r.mine and 'text' or 'accent',hex)
  for _,v in ipairs(b.lines) do I.TextUnformatted(U.utf(v)) end
 end
 I.EndChild()
 if round then I.PopStyleVar(1) end
 I.PopStyleColor(1)
 if not passive and r.who and I.IsItemClicked(1) then d.chat.colorNick=r.who end
 if not passive and r.cat=='talk' and r.id and r.who and not r.mine and I.IsItemClicked(0) then d:push('target',{nick=r.who,id=r.id}) end
end
local function history(w,d,c,passive,reserve)
 local f=I.WindowFlags
 local visible=I.BeginChild('##feed'..c.tab,I.ImVec2(0,-reserve),false,passive and f.NoInputs+f.NoScrollbar or 0)
 local ok,err=pcall(function()
  if not visible then return end
  local list={}
  for i=#c.items,1,-1 do if c:matches(c.items[i]) then list[#list+1]=c.items[i] end end
  c.offset=math.min(c.offset,math.max(0,#list-1))
  local offset=passive and 0 or c.offset
  local width=I.GetContentRegionAvail().x
  if #list==0 then tint(w,'В этой беседе пока нет сообщений.') end
  local newest=list[offset+1]
  local bottom=I.GetScrollY()>=I.GetScrollMaxY()-16
  for i=math.min(offset+18,#list),offset+1,-1 do bubble(w,d,list[i],i,width,passive) end
  if passive then I.SetScrollHereY(1);return end
  if c.jump or (c.offset==0 and newest~=c.last and bottom) then I.SetScrollHereY(1) end
  c.jump=false;c.last=newest;c.more=c.offset+18<#list
 end)
 I.EndChild()
 if not ok then error(err) end
end
local short={fstock='Склад',fcar='Авто',all='Все',ad='Объяв',vip='VIP',vr='VIP рек',r='Рация',fam='Семья',al='Альянс',talk='Чат',fnews='Нов.сем',items='Вещи',snews='Штат',donor='Донор',loot='Выдача',hint='Подск.',shop='Магазин',d='Деп',luck='Удача'}
local function muteName(l) return l=='full' and 'Фулл' or l=='smart' and 'Полу+знач.' or l=='half' and 'Полу' or 'Без глуш.' end
local CHIP,GAP=24,4
-- Раскладка значков по строкам под ширину окна
local function chips(c,width,plus,keep)
 local list,x,rows={},0,1
 local function add(k,label)
  local cw=math.ceil(I.CalcTextSize(U.utf(label)).x)+14
  if x>0 and x+cw>width then x=0;rows=rows+1 end
  list[#list+1]={key=k,label=label,width=cw,first=x==0}
  x=x+cw+GAP
 end
 local grouped=width>1
 local max=plus and 3 or 2
 if grouped then
  for g=1,max do
   if g>1 then x=0;rows=rows+1 end
   local group=c:row(g)
   if #group==0 then add('label'..g,g==2 and 'Полу: нет' or 'Фулл: нет') end
   for _,k in ipairs(group) do
    local n=c.unread[k] or 0
    add(k,short[k]..(n>0 and ' '..math.min(n,99) or ''))
   end
  end
 else
  for _,k in ipairs(c:shown(keep)) do add(k,short[k]..((c.unread[k] or 0)>0 and ' '..math.min(c.unread[k],99) or '')) end
 end
 return list,rows
end
local function barHeight(rows) return rows*(CHIP+GAP) end
local vectors={}
local function vec(hex,shade)
 local key=hex..shade
 if not vectors[key] then
  local function part(i) return tonumber(hex:sub(i,i+1),16)/255*shade end
  vectors[key]=I.ImVec4(part(2),part(4),part(6),1)
 end
 return vectors[key]
end
local function light(hex)
 return tonumber(hex:sub(2,3),16)*.3+tonumber(hex:sub(4,5),16)*.6+tonumber(hex:sub(6,7),16)*.1>160
end
-- Кнопка в цвете чата: яркая у выбранного, приглушённая у остальных
local function colorButton(label,hex,width,height,on)
 local can=I.PushStyleColor and I.PopStyleColor and I.Col.Button and I.Col.Text and I.Col.ButtonHovered
 local shade=on and 1 or .62
 if can then
  I.PushStyleColor(I.Col.Button,vec(hex,shade))
  I.PushStyleColor(I.Col.ButtonHovered,vec(hex,.85))
  I.PushStyleColor(I.Col.Text,vec(on and light(hex) and '#15151C' or '#FFFFFF',1))
 end
 local hit=I.Button(U.utf(label),I.ImVec2(width,height))
 if can then I.PopStyleColor(3) end
 return hit
end
-- Рамка окна в цвете открытого чата
local function border(c,k)
 if not (I.PushStyleColor and I.PopStyleColor and I.Col.Border) then return false end
 I.PushStyleColor(I.Col.Border,vec(c:color(k),1));return true
end
local function chip(w,d,c,v,clickable)
 local hit
 if v.key:match('^label') then tint(w,v.label);return end
 if v.key=='+' then hit=I.Button(U.utf(v.label)..'##chip+',I.ImVec2(v.width,CHIP))
 else hit=colorButton(v.label..'##chip'..v.key,c:color(v.key),v.width,CHIP,v.key==c.tab) end
 if not clickable then return end
 if v.key=='+' then
  if hit then c.adding=not c.adding end
 elseif hit then
  c:select(v.key);d:push('prefs',{key='tab'})
 elseif I.IsItemClicked(1) then d:push('prefs',{key='pin',tab=v.key}) end
end
local function bar(w,d,c,list,clickable)
 for _,v in ipairs(list) do
  if not v.first then I.SameLine(0,GAP) end
  chip(w,d,c,v,clickable)
 end
end
function H.draw(w,side)
 local d=w.app.desk;local c=d.chat
 if w.settings.chatOff then return tint(w,'Чат выключен в настройках.') end
 if d.addons and d.addons.chat then d.addons.chat:draw(w,d) end
 if not side then
  if btn('Открыть окно   '..d:keyName('keyActive'),223) then d:push('side') end
  I.SameLine();tint(w,'Нажмите на сообщение игрока, чтобы ответить через @ID.')
 end
 local width=I.GetContentRegionAvail().x
 w.theme:text(U.utf(names[c.tab]),'accent',c:color(c.tab))
 if c.tab~='all' then
  I.SameLine()
  local level=c:level(c.tab)
  if btn(muteName(level),96) then d:push('prefs',{key='mute',tab=c.tab}) end
 end
 I.SameLine();if btn('Двигать',76) then d:push('layout') end
 if c.offset>0 then I.SameLine();if btn('К новым',76) then c.offset=0;c.jump=true end
 elseif c.more then I.SameLine();if btn('Ранее',70) then c.offset=c.offset+18;c.jump=true end end
 if c.tab~='all' then c.unread[c.tab]=nil end
 if c.tab=='talk' then
  c.targetId=c.targetId or I.new.char[6]()
  edit('targetID',c.targetId,52);I.SameLine()
  if btn('Выбрать ID',96) then d:push('target',tonumber(read(c.targetId))) end
  I.SameLine();if btn('Все',45) then c.nick=nil;c.id=nil;c.offset=0;c.jump=true end
  I.SameLine();tint(w,c.nick and c.nick..' @'..c.id or 'Общий чат','accent')
 end
 local list,rows=chips(c,width,true,c.tab)
 local hidden={}
 for _,t in ipairs(c.tabs) do if not c:pinned(t[1]) then hidden[#hidden+1]=t[1] end end
 local reserve=72+(c.colorNick and 55 or 0)+barHeight(rows)+(c.note and 18 or 0)+(c.adding and 30*math.ceil(math.max(1,#hidden)/4) or 0)
 history(w,d,c,false,reserve)
 if c.colorNick then
  tint(w,'Цвет: '..c.colorNick)
  for i,hex in ipairs({'#80CBC4','#FFB74D','#90CAF9','#CE93D8','#AED581','#F48FB1'}) do
   if i>1 then I.SameLine() end
   if colorButton('##person'..i,hex,24,24,true) then d:push('prefs',{key='personColor',nick=c.colorNick,value=hex});c.colorNick=nil end
  end
  I.SameLine();if btn('X',24) then c.colorNick=nil end
 end
 if c.app and c.system[c.tab] then tint(w,'Системные уведомления: только чтение.') else
 local k=c.tab..(c.tab=='talk' and c.nick and c.nick..c.id or '')
 local b=draft(c,k)
 if c.focus and I.SetKeyboardFocusHere then I.SetKeyboardFocusHere();c.focus=false end
 local enter=edit('message'..k,b,width-123,I.InputTextFlags.EnterReturnsTrue)
 I.SameLine()
 local line=read(b);local paid=c.tab=='ad' or c.tab=='vr'
 local yes=c.confirm and c.confirm.line==line and c.confirm.key==k
 if btn(yes and 'Подтвердить' or 'Отправить',114) or (enter and not paid) then
  if paid and not yes then c.confirm={key=k,line=line};c.note='Публикация может стоить денег. Подтвердите отправку.'
  else
   d:push('post',{line=line,key=k,tab=c.tab,id=c.id,nick=c.nick,confirmed=yes})
   c.confirm=nil;c.focus=true
  end
 end
 if c.tab=='all' or c.tab=='talk' then tint(w,'Увидят все рядом. @ID: публичное упоминание.','warning')
 elseif c.tab=='vip' then tint(w,'/vr без оплаты: на окно рекламы ответ «Нет».')
 elseif c.tab=='vr' then
  local limit=w.app.piar and w.app.piar:paymentLimit() or 0
  tint(w,limit>0 and 'Реклама /vr: автооплата до $'..limit or 'Реклама /vr: автооплата выключена.','warning')
 elseif c.tab=='ad' then tint(w,'Платный канал. Проверьте цену в окне игры.','warning')
 else tint(w,d:keyName('keyPrev')..' / '..d:keyName('keyNext')..': чаты. ПКМ: убрать.') end
 end
 if c.note then tint(w,c.note) end
 bar(w,d,c,list,true)
 if c.adding then
  if #hidden==0 then tint(w,'Все чаты уже закреплены.') end
  for i,key in ipairs(hidden) do
   if i%4~=1 then I.SameLine() end
   if btn('+ '..short[key]..'##pin'..key,90) then d:push('prefs',{key='pin',tab=key}) end
  end
 end
end
local function screen(v,space,def)
 return math.floor(math.max(0,space)*math.max(0,math.min(100,tonumber(v) or def))/100+.5)
end
-- Размер и положение окна; положение хранится в процентах свободного места
function H.rect(s)
 local x,y=getScreenResolution()
 local width=math.floor(math.min(x-20,math.max(360,tonumber(s.chatW) or 420)))
 local height=math.floor(math.min(y-20,math.max(260,tonumber(s.chatH) or 430)))
 return screen(s.chatX,x-width,99),screen(s.chatY,y-height,8),width,height
end
function H.settings(w)
 local d=w.app.desk;local s=w.settings;local c=d.chat
 if btn(s.chatOff and 'Чат ВЫКЛЮЧЕН. Включить' or 'Чат включён. Отключить',245) then d:push('prefs',{key='off'}) end
 if not s.chatOff then
  for _,v in ipairs({{'keyActive','Окно с мышкой: открыть / закрыть'},{'keyHide','Скрыть чат: сообщения / значки'},
     {'keyPrev','Предыдущий чат'},{'keyNext','Следующий чат'}}) do
   if btn((d.capture==v[1] and 'Жду клавиши...' or d:keyName(v[1]))..'##'..v[1],170) then
    d.capture=v[1];d.captureReady=false;d.keyNote=nil
   end
   I.SameLine();tint(w,v[2])
  end
  if btn('Клавиши по умолчанию',200) then d:push('prefs',{key='keys'}) end
  if d.keyNote then I.SameLine();tint(w,d.keyNote,'warning') end
  if btn('Передвинуть и изменить размер',245) then d:push('layout') end
  I.SameLine()
  local popup=s.chatPopup~=false
  if btn(popup and 'Уведомления: вкл' or 'Уведомления: выкл',180) then d:push('prefs',{key='popup',value=not popup}) end
  local half=s.popupHalf~=false
  if btn(half and 'Уведомления у «Полу»: вкл' or 'Уведомления у «Полу»: выкл',260) then d:push('prefs',{key='popupHalf',value=not half}) end
  if btn('Сохранить цвета',160) then d:push('prefs',{key='layout'}) end
  I.SameLine();if btn('Цвета по умолчанию',180) then s.chatColor=nil;w.chatColors=nil;d:push('prefs',{key='colorsReset'}) end
  tint(w,'Квадратик слева от строки: выбор цвета чата.')
  tint(w,'Авто: после вашего сообщения чат сам откроется без ввода на 20 секунд.')
  tint(w,'Полу: нет в чате игры. Полу+знач.: значок всегда доступен в открытом чате. Фулл: отдельная строка.')
  for _,t in ipairs(c.tabs) do
   local k=t[1]
   if k=='fnews' then tint(w,'Системные уведомления','accent') end
   if I.ColorEdit3 then
    w.chatColors=w.chatColors or {}
    local rgb=w.chatColors[k]
    if not rgb then
     local hex=c:color(k)
     rgb=I.new.float[3](tonumber(hex:sub(2,3),16)/255,tonumber(hex:sub(4,5),16)/255,tonumber(hex:sub(6,7),16)/255)
     w.chatColors[k]=rgb
    end
    if I.ColorEdit3('##color'..k,rgb,I.ColorEditFlags and I.ColorEditFlags.NoInputs or 0) then
     s.chatColor=s.chatColor or {}
     s.chatColor[k]=string.format('#%02X%02X%02X',math.floor(rgb[0]*255+.5),math.floor(rgb[1]*255+.5),math.floor(rgb[2]*255+.5))
    end
    I.SameLine()
   end
   if btn((c:pinned(k) and 'В закрепе' or 'Убран')..'##pinset'..k,100) then d:push('prefs',{key='pin',tab=k}) end
   if k~='all' then
    I.SameLine()
    local level=c:level(k)
    if btn(muteName(level)..'##mute'..k,110) then d:push('prefs',{key='mute',tab=k}) end
   end
   for _,a in ipairs(c.autoable) do
    if a==k then
     I.SameLine()
     if btn((c:autoOn(k) and 'Авто: да' or 'Авто: нет')..'##auto'..k,90) then d:push('prefs',{key='auto',tab=k}) end
    end
   end
   I.SameLine();tint(w,names[k],'text')
  end
 end
 I.Separator()
 tint(w,'Метка активности · положение в процентах от свободного места')
 w.posX=w.posX or I.new.int(w.settings.goalX or 98);w.posY=w.posY or I.new.int(w.settings.goalY or 92)
 I.SliderInt(U.utf('По горизонтали'),w.posX,0,100)
 I.SliderInt(U.utf('По вертикали'),w.posY,0,100)
 if btn('Применить положение',218) then d:push('prefs',{key='goal',x=w.posX[0],y=w.posY[0]}) end
 I.SameLine();if btn('Сбросить',115) then d:push('prefs',{key='goal'});w.posX=nil;w.posY=nil end
 I.Separator()
end
local function ready(w)
 local a=w.app.auth;local d=w.app.desk
 return d and a.ok and a.connected and not w.settings.chatOff and not w.open[0] and not w.panel.open[0]
end
-- Можно ли рисовать чат без мышки
local function overlay(w,view)
 local d=w.app.desk
 if not ready(w) or d.side[0] or d.layout then return false end
 local now=(w.settings.chatView=='passive' or d.chat:autoActive()) and 'passive' or 'icons'
 if now~=view then return false end
 return not sampIsDialogActive() and not (isPauseMenuActive and isPauseMenuActive())
end
local function passiveFlags()
 local f=I.WindowFlags
 return f.NoTitleBar+f.NoResize+f.NoMove+f.NoInputs+f.NoSavedSettings+f.NoFocusOnAppearing+f.NoScrollbar
end
local TAG=72
-- Свежие уведомления (не больше трёх) с высотой под ширину
local function notices(w,c,width)
 local r={}
 for _,t in ipairs(c.tabs) do
  local k=t[1];local p=c.popups[k]
  if p and (os.time()>=p.untilTime or c:level(k)=='full' or ((c:level(k)=='smart' or c:level(k)=='half') and w.settings.popupHalf==false)) then c.popups[k]=nil;p=nil end
  if p and w.settings.chatPopup~=false and #r<3 then
   if p.width~=width then
    p.rows=split(p.line,width-TAG-28);p.width=width
    if #p.rows>3 then p.rows={p.rows[1],p.rows[2],p.rows[3]..'...'} end
   end
   r[#r+1]={key=k,rows=p.rows,height=14+math.max(CHIP,#p.rows*I.GetTextLineHeightWithSpacing())}
  end
 end
 return r
end
-- Одно уведомление: цветной значок чата и рядом текст
local function toast(c,v,x,y,width)
 I.SetNextWindowPos(I.ImVec2(x,y),I.Cond.Always)
 I.SetNextWindowSize(I.ImVec2(width,v.height),I.Cond.Always)
 local framed=border(c,v.key)
 if I.Begin('##jeffPop'..v.key,nil,passiveFlags()) then
  colorButton(short[v.key]..'##tag',c:color(v.key),TAG,CHIP,true)
  I.SameLine();I.BeginGroup()
  for _,line in ipairs(v.rows) do I.TextUnformatted(U.utf(line)) end
  I.EndGroup()
 end
 I.End()
 if framed then I.PopStyleColor(1) end
end
-- Чат открыт без ввода: лента, значки горизонтально, уведомления ПОД окном
local function passive(w)
 local d=w.app.desk;local c=d.chat
 local x,y,width,height=H.rect(w.settings)
 local _,sh=getScreenResolution()
 if c.tab~='all' then c.unread[c.tab]=nil end
 local list,rows=chips(c,width-16,false)
 local framed=border(c,c.tab)
 I.SetNextWindowPos(I.ImVec2(x,y),I.Cond.Always)
 I.SetNextWindowSize(I.ImVec2(width,height),I.Cond.Always)
 if I.Begin('##jeffTalkView',nil,passiveFlags()) then
  w.theme:text(U.utf(names[c.tab]..'   ·   '..d:keyName('keyActive')..': писать'),'accent',c:color(c.tab))
  history(w,d,c,true,barHeight(rows))
  bar(w,d,c,list,false)
 end
 I.End()
 if framed then I.PopStyleColor(1) end
 local pop=notices(w,c,width)
 local total=0
 for _,v in ipairs(pop) do total=total+v.height+GAP end
 local py=y+height+GAP
 if py+total>sh then py=math.max(0,y-total) end
 for _,v in ipairs(pop) do toast(c,v,x,py,width);py=py+v.height+GAP end
end
-- Всё скрыто: значки столбиком у ближнего края экрана, уведомления сбоку
local function column(w)
 local d=w.app.desk;local c=d.chat
 local x,y,width=H.rect(w.settings)
 local sw,sh=getScreenResolution()
 local list=chips(c,1,false)
 local wide=44
 for _,v in ipairs(list) do wide=math.max(wide,v.width) end
 local right=x+width/2>sw/2
 local cw,ch=wide+16,#list*(CHIP+GAP)+14
 local cx=right and x+width-cw or x
 local cy=math.max(0,math.min(y,sh-ch))
 if #list>0 then
  I.SetNextWindowPos(I.ImVec2(cx,cy),I.Cond.Always)
  I.SetNextWindowSize(I.ImVec2(cw,ch),I.Cond.Always)
  if I.Begin('##jeffBar',nil,passiveFlags()) then
   for _,v in ipairs(list) do v.width=wide;chip(w,d,c,v,false) end
  end
  I.End()
 end
 local pw=math.min(340,sw-cw-12)
 local px=right and cx-pw-GAP or cx+cw+GAP
 local py=cy
 for _,v in ipairs(notices(w,c,pw)) do
  for n,item in ipairs(list) do
   if item.key==v.key then py=math.max(py,cy+(n-1)*(CHIP+GAP)) end
  end
  toast(c,v,px,py,pw);py=py+v.height+GAP
 end
end
local function quiet(w,feed)
 local c=w.app.desk.chat
 local n=w.theme:push()
 local ok,err=pcall(feed and passive or column,w)
 w.theme:pop(n)
 if not ok then c.popups={};w.app.debug:error('Conversation','Ошибка просмотра',err) end
end
-- Режим перемещения: тянуть за окно, размер за правый нижний угол
local function layout(w)
 local d=w.app.desk;local l=d.layout;local f=I.WindowFlags
 if l.fresh then
  local x,y,width,height=H.rect(w.settings)
  I.SetNextWindowPos(I.ImVec2(x,y),I.Cond.Always)
  I.SetNextWindowSize(I.ImVec2(width,height),I.Cond.Always)
  l.fresh=false
 end
 local sw,sh=getScreenResolution()
 I.SetNextWindowSizeConstraints(I.ImVec2(360,260),I.ImVec2(sw-20,sh-20))
 local n=w.theme:push()
 local open=I.Begin(U.utf('Настройка окна чата###jeffLayout'),nil,f.NoSavedSettings+f.NoCollapse)
 local ok,err=true,nil
 if open then ok,err=pcall(function()
  local p,s=I.GetWindowPos(),I.GetWindowSize()
  l.x,l.y,l.w,l.h=p.x,p.y,s.x,s.y
  tint(w,'Перетащите окно мышкой за заголовок.','text')
  tint(w,'Размер: потяните за правый нижний угол.','text')
  tint(w,math.floor(s.x)..' x '..math.floor(s.y),'accent')
  if btn('Сохранить',110) then d:endLayout(true) end
  I.SameLine();if btn('Отмена',90) then d:endLayout(false) end
  I.SameLine();if btn('Стандарт',100) then
   local cfg=w.settings;cfg.chatW,cfg.chatH,cfg.chatX,cfg.chatY=nil,nil,nil,nil;l.fresh=true
  end
 end) end
 I.End();w.theme:pop(n)
 if not ok then d.layout=nil;w.app.debug:error('Conversation','Ошибка перемещения',err) end
end
function H.register(w)
 local view=I.OnFrame(function() return overlay(w,'passive') end,function() quiet(w,true) end)
 view.HideCursor=true
 local badge=I.OnFrame(function() return overlay(w,'icons') end,function() quiet(w,false) end)
 badge.HideCursor=true
 I.OnFrame(function() return ready(w) and w.app.desk.layout~=nil end,function() layout(w) end)
 I.OnFrame(function()
  local a=w.app.auth;local d=w.app.desk
  return d and d.side[0] and a.ok and a.connected and not w.settings.chatOff and not w.open[0] and not w.panel.open[0]
 end,function()
  local x,y,width,height=H.rect(w.settings)
  I.SetNextWindowPos(I.ImVec2(x,y),I.Cond.Always)
  I.SetNextWindowSize(I.ImVec2(width,height),I.Cond.Always)
  local n=w.theme:push()
  local framed=border(w.app.desk.chat,w.app.desk.chat.tab)
  local open=I.Begin(U.utf('Разговоры   /   Jeff '..(w.app.version or '15.6.12')..'###jeffTalk'),w.app.desk.side,I.WindowFlags.NoResize+I.WindowFlags.NoMove+I.WindowFlags.NoSavedSettings)
  local ok,err=true,nil
  if open then ok,err=pcall(H.draw,w,true) end
  I.End();if framed then I.PopStyleColor(1) end;w.theme:pop(n)
  if not ok then w.app.desk.side[0]=false;w.app.debug:error('Conversation','Ошибка окна',err) end
 end)
end
return H
