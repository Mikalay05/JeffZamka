-- Only tagged channels can be suppressed, after logging. No local chat archive.
local U=require 'JeffZamka.core.Util'
local P=require 'JeffZamka.services.OrgParser'
local C={};C.__index=C
C.tabs={{'all','Все'},{'ad','Объявления'},{'vip','VIP'},{'vr','VIP реклама'},{'r','Рация'},{'fam','Семья'},{'al','Альянс'},{'talk','Разговор'},{'fnews','Новости семьи'},{'items','Предметы'},{'snews','Новости штата'},{'donor','День донорства'},{'loot','Пункт выдачи'},{'hint','Подсказки'},{'shop','Реклама сервера'},{'d','Департамент'},{'luck','Удача'}}
-- Системные уведомления: только чтение, по умолчанию не в закрепе
C.tabs[#C.tabs+1]={'fstock','Фам склад'}
C.tabs[#C.tabs+1]={'fcar','Фам авто'}
C.system={fstock=true,fcar=true,fnews=true,items=true,snews=true,donor=true,loot=true,hint=true,shop=true,luck=true}
-- Не в закрепе по умолчанию, но писать можно
C.optional={d=true}
-- Цвета по тематике: организация (рация) зелёная, альянс серый
C.colors={all='#4C566A',ad='#E67E22',vip='#D4AC0D',vr='#D6336C',r='#2E9E4F',fam='#8E44AD',al='#9AA0A6',talk='#2D7FD3',
 fnews='#B57EDC',items='#17A589',snews='#C0392B',donor='#FF7B7B',loot='#A0703C',hint='#6FB7E8',shop='#7D7364',d='#3B5BDB',luck='#C77DFF'}
function C.new(app)
 local c=setmetatable({app=app,items={},drafts={},keys={},tab='all',unread={},offset=0,popups={}},C)
 local saved=app and app.window and app.window.settings.chatTab
 for _,t in ipairs(C.tabs) do if t[1]==saved then c.tab=saved end end
 
 return c
end
function C.category(raw)
 local h=P.lower(raw:sub(1,320)):gsub('^%[%d%d:%d%d:%d%d%]%s*','')
 if h:match('^:gift:%s*%[удача%]') or h:match('^[%w_]+%s+открыл тайник ведьмы и получил супер%-приз') then return 'luck' end
 if h:match('^%[family car%]') then return 'fcar' end
 if h:match('^%[семья %(новости%)%]') then
  if h:find('пополнил склад семьи',1,true) or h:find('со склада семьи',1,true) then return 'fstock' end
  return 'fnews'
 end
 if h:match('^:pushpin:') or h:match('^:uf23b:') then return 'ad' end
 if h:match('^:u1fc29:') then return 'vr' end
 if h:find('списанн',1,true) and h:find('бронежилет',1,true) then return 'hint' end
 if h:match('^%[новости семьи%]') then return 'fnews' end
 if h:match('^%[новости штата%]') then return 'snews' end
 if h:match('^%[день донорства%]') then return 'donor' end
 local item=h:find('в инвентарь добавлен предмет',1,true)
 if item and item<=16 then return 'items' end
 if h:match('^%[d%]') then return 'd' end
 if h:match('^%[удача%]') then return 'luck' end
 if h:match('^%[подсказка%]') then return 'hint' end
 if h:match('^%[item market%]') or h:match('^%-%s*в магазине так') or
    h:find('на желаемый тобой',1,true) and not h:find('%[%d+%]') then return 'shop' end
 if h:find('в пункт выдачи',1,true) and not h:find('%[%d+%]') then return 'loot' end
 if h:match('^%[семья') then return 'fam' end
 if h:match('^%[альянс') then return 'al' end
 -- Заголовок до ника: [VIP ADV] это платная реклама, а не обычный VIP чат
 local head=h:match('^(.-)[%w_]+%[%d+%]') or h:sub(1,30)
 if head:find('[vip adv]',1,true) or head:find('[vip реклама]',1,true) then return 'vr' end
 if head:find('[premium]',1,true) or head:find('[forever]',1,true) or head:find('[titan]',1,true) then return 'vip' end
 if h:match('^%[r%]') or h:match('^%[/r%]') then return 'r' end
 if h:match('^:u1fc2b:') or h:match('^%[/?vr%]') or h:match('^%[vip реклама%]') or
    h:match('^[^%w%[%]%s:]+%s+[%w_]+%[%d+%]%s*[^%w%s%[%]:]+:') then return 'vr' end
 if h:match('^%[vip') or h:match('^vip чат') or h:match('^:u%x+:%s*[%w_]+%[%d+%]') then return 'vip' end
 if h:match('^%[объявлен') or h:match('^%[реклама%]') or h:match('^%[/[aA][dD]%]') or h:match('^%[ad%]') or h:match('^реклама%s') or h:find('отправил',1,true) and raw:find('Тел:',1,true) then return 'ad' end
 if h:match('^%[тел%]') or h:match('^%[sms%]') or h:match('^%[смс%]') or h:match('^[%w_]+%[%d+%]%s*говорит') then return 'talk' end
 return 'other'
end
function C:add(raw,id,author,mine,forced)
 if self.app and self.app.window.settings.chatOff then return end
 local line=U.clean(raw):gsub('^%[%d%d:%d%d:%d%d%]%s*',''):gsub('[%c]',' '):sub(1,320)
 if line=='' or line:match('^%[Jeff') or line:match('^%[%d+%]%s+[%w_]+%s*|%s*Уровень') then return end
 local category=forced or C.category(line)
 if not forced and author and category=='other' then category='talk' end
 if not author then
  local n,i=line:match('([a-zA-Z0-9_]+)%[(%d+)%]')
  if not n and category=='ad' then n=line:match('[Оо]тправил:?%s+([%w_]+)') end
  if not n and category=='talk' then n=line:match('^%[[^%]]+%]:?%s*([%w_]+)%s+%-') end
  author=n;id=tonumber(i)
 elseif id then line=author..'['..id..']: '..line end
 local me=self.app and self.app.auth.gameNick
 mine=mine or (author and me and author:lower()==me:lower() and not line:match('^%[Семья %(Новости%)%]'))
 if mine and self.echo and not forced and self.echo.time+4>=os.time() and line:find(self.echo.text,1,true) then self.echo=nil;return end
 if C.system[category] then mine=false end
 local last=self.items[#self.items]
 if last and last.line==line and last.at==os.time() then return end
 local addons=self.app and self.app.desk and self.app.desk.addons
 if addons and addons.chat then addons.chat:observe(category) end
 self.items[#self.items+1]={cat=category,mine=mine,line=line,who=author,id=id,stamp=os.date('%H:%M:%S'),at=os.time()}
 if #self.items>500 then table.remove(self.items,1) end
 self:trigger(category,mine)
 if not mine and not self:muted(category) then self.unread[category]=(self.unread[category] or 0)+1 end
 local level=self:level(category)
 local s=self.app and self.app.window.settings
 local half=(level=='half' or level=='smart') and not (s and s.popupHalf==false)
 if not mine and category~='other' and (not level or half) then self.popups[category]={line=line,untilTime=os.time()+5} end
 if self.offset>0 and (self.tab=='all' or self.tab==category) then self.offset=self.offset+1 end
end
function C:target(id)
 local nick
 if type(id)=='table' then nick=id.nick;id=id.id end
 self.nick=nil;self.id=nil;self.tab='talk';self.offset=0
 if type(id)~='number' or id%1~=0 or id<0 or id>1003 or not sampIsPlayerConnected(id) then self.note='Игрок не найден';return end
 local current=sampGetPlayerNickname(id)
 if not current or (nick and current~=nick) then self.note='Владелец ID сменился. Выберите заново.';return end
 self.id=id;self.nick=current;self.note=nil
end
function C:send(text)
 if not self.id or not sampIsPlayerConnected(self.id) or sampGetPlayerNickname(self.id)~=self.nick then self.note='Выберите игрока заново.';return end
 if text=='' or text:find('%c') then self.note='Введите сообщение';return end
 local cp=require('encoding').UTF8:decode(text,'CP1251')
 local line='@'..self.id..' '..cp
 if U.utf(cp)~=text or #line>144 or sampIsChatInputActive() or sampIsDialogActive() then self.note='Лимит 144 байта, закройте диалог.';return end
 if sampSendChat(line)==false then self.note='Не отправлено.';return end
 self.note='Отправлено в общий игровой чат с упоминанием.';self:add(line,nil,nil,true,'talk');self.echo={time=os.time(),text=line};return true
end
-- nil: без заглушки; 'half': только не показывать в игровом чате; 'full': скрыть везде
function C:level(k)
 local s=self.app and self.app.window.settings
 if not s or s.chatOff or k=='other' or type(s.chatMute)~='table' then return end
 local v=s.chatMute[k]
 if v=='half' or v=='smart' then return v end
 if v==true or v=='full' then return 'full' end
end
function C:muted(k) return self:level(k)=='full' end
-- Команды, после которых чат может открыться сам
local commands={r={'r'},rb={'r'},fam={'fam'},al={'al'},d={'d'},vr={'vip','vr'},ad={'ad'}}
C.autoable={'ad','vip','vr','r','fam','al','d','talk'}
function C:autoOn(k)
 local s=self.app and self.app.window.settings
 local v
 if s and type(s.chatAuto)=='table' then v=s.chatAuto[k] end
 if v~=nil then return v==true end
 return k~='all' and not C.system[k]
end
-- Игрок сам что-то написал: минуту ждём сообщения в этом чате
function C:arm(k)
 self.armed=self.armed or {}
 self.armed[k]=os.time()+60
end
function C:typed(text)
 local name=tostring(text or ''):match('^/(%a+)%s+%S')
 if name then
  for _,k in ipairs(commands[name:lower()] or {}) do self:arm(k) end
 elseif tostring(text or ''):match('%S') and not tostring(text or ''):match('^%s*/') then
  self:arm('talk')
  self:trigger('talk',true)
 end
end
function C:autoActive()
 return self.auto~=nil and os.time()<self.auto.untilTime
end
function C:trigger(k,mine)
 if not (self.armed and self.armed[k] and os.time()<self.armed[k]) then return end
 if not self:autoOn(k) or self:level(k)=='full' then return end
 if self.app.desk and self.app.desk.side and self.app.desk.side[0] then return end
 -- чужое сообщение из другого чата не перебивает уже открытый
 if self:autoActive() and self.auto.cat~=k and not mine then return end
 self.auto={cat=k,untilTime=os.time()+20}
 self.tab=k;self.offset=0
 if k=='talk' then self.nick=nil;self.id=nil end
end
function C:color(k)
 local s=self.app and self.app.window.settings
 local v=s and type(s.chatColor)=='table' and s.chatColor[k]
 if type(v)=='string' and v:match('^#%x%x%x%x%x%x$') then return v end
 return C.colors[k] or C.colors.all
end
function C:pinned(k)
 local s=self.app and self.app.window.settings
 local v
 if s and type(s.chatUnpinned)=='table' then v=s.chatUnpinned[k] end
 if v==true then return false end
 if v==false then return true end
 return not (C.system[k] or C.optional[k])
end
function C:pins()
 local r={}
 for _,t in ipairs(C.tabs) do if self:pinned(t[1]) then r[#r+1]=t[1] end end
 return r
end
-- Какие значки показывать. 'smart': только при непрочитанных; keep: открытый чат не пропадает
function C:group(k)
 local l=self:level(k)
 return l=='full' and 3 or l and 2 or 1
end
function C:row(n)
 local r={}
 for _,t in ipairs(C.tabs) do if self:group(t[1])==n then r[#r+1]=t[1] end end
 return r
end
function C:shown(keep)
 local r={}
 for n=1,3 do for _,k in ipairs(self:row(n)) do
  if (self:pinned(k) and self:level(k)~='full' and (self:level(k)~='smart' or (self.unread[k] or 0)>0)) or k==keep then r[#r+1]=k end
 end end
 return r
end
function C:cycle(step)
 local list=self:row(self:group(self.tab))
 for i,k in ipairs(list) do if k==self.tab then self:select(list[(i-1+step)%#list+1]);return end end
end
function C:vertical(step,full)
 local n=self:group(self.tab);local max=full and 3 or 2
 local old=self:row(n);local pos=1
 for i,k in ipairs(old) do if k==self.tab then pos=i end end
 for i=1,max do
  n=(n-1+step)%max+1;local list=self:row(n)
  if #list>0 then self:select(list[math.min(pos,#list)]);return end
 end
end
function C:personColor(nick)
 local s=self.app.window.settings
 local v=s.chatPeople and s.chatPeople[nick:lower()]
 if type(v)=='string' and v:match('^#%x%x%x%x%x%x$') then return v end
 local palette={'#80CBC4','#FFB74D','#90CAF9','#CE93D8','#AED581','#F48FB1'}
 local h=0;for i=1,#nick do h=(h*31+nick:lower():byte(i))%997 end
 return palette[h%#palette+1]
end
function C:select(k)
 if k=='talk' then self.nick=nil;self.id=nil end
 self.tab=k;self.offset=0;self.jump=true;self.focus=true;self.note=nil;self.confirm=nil
 local s=self.app and self.app.window.settings
 if s then s.chatTab=k end
end
function C:suppress(txt)
 if not self.app or self.app.window.settings.chatOff then return end
 local h=U.clean(txt):gsub('^%[%d%d:%d%d:%d%d%]%s*','')
 return self:level(C.category(h))~=nil
end
function C:post(x)
 local a=self.app
 if a.window.settings.chatOff or self.tab~=x.tab or x.nick~=self.nick or x.id~=self.id then self.note='Адресат изменился.';return end
 if x.tab=='talk' and x.nick then return self:send(x.line) end
 local prefix=({r='/r ',fam='/fam ',al='/al ',d='/d ',ad='/ad ',vip='/vr ',vr='/vr ',all='',talk=''})[x.tab]
 if not prefix or (x.tab=='vr' or x.tab=='ad') and not x.confirmed then return end
 if x.line=='' or x.line:find('%c') or x.line:match('^%s*/') then self.note='Введите текст без команды.';return end
 local cp=require('encoding').UTF8:decode(x.line,'CP1251')
 if #cp+#prefix>144 or U.utf(cp)~=x.line then self.note='Лимит 144 байта с командой. Проверьте символы.';return end
 if sampIsDialogActive() or sampIsChatInputActive() or (isPauseMenuActive and isPauseMenuActive()) then self.note='Закройте диалог или чат игры.';return end
 local vr=x.tab=='vip' or x.tab=='vr'
 if vr then
  if a.piar and a.piar.vr then self.note='Дождитесь завершения автопиара.';return end
  if self:waiting() then self.note='Дождитесь отправки прошлого /vr.';return end
  self.pay={mode=x.tab=='vr' and 'pay' or 'decline',expires=os.time()+6,gen=a.auth.generation}
 end
 if sampSendChat(prefix..cp)==false then self.pay=nil;self.note='Ошибка отправки.';return end
 self:typed(prefix..cp)
 self:add(cp,nil,a.auth.gameNick,true,x.tab=='all' and 'talk' or x.tab)
 self.echo={time=os.time(),text=cp};self.note='Передано в игру.';return true
end
function C:waiting()
 return self.pay~=nil and os.time()<self.pay.expires
end
-- Окно игры после нашего /vr из чата Jeff. false = окно обработано и скрыто.
function C:dialog(id,b1,body,b2,title,style)
 local p=self.pay
 if not p then return end
 local a=self.app
 if os.time()>=p.expires or p.gen~=a.auth.generation or not a.auth.ok or not a.auth.connected then self.pay=nil;return end
 local A=require 'JeffZamka.services.AutoPiar'
 local kind,amount=A.adDialog(b1,b2,body,id,style,title)
 if not kind or (kind=='ask' and p.asked) then return end
 local button=0
 if p.mode=='pay' then
  if a.piar and a.piar.dump then pcall(a.piar.dump,a.piar,id,b1,b2,style,title,body) end
  local limit=a.piar and a.piar:paymentLimit() or 0
  local why=limit==0 and 'Автооплата выключена.' or (not amount or amount<=0) and 'Цена не распознана.' or
    (p.asked and p.amount~=amount) and 'Цена рекламы изменилась.' or
    amount>limit and ('Цена $'..amount..' выше лимита $'..limit..'.')
  if why then self.pay=nil;self.note=why..' Решите в окне игры.';return end
  button=1
 end
 local ok,res=pcall(sampSendDialogResponse,id,button,0,'')
 if not ok or res==false then self.pay=nil;self.note='Ответьте в окне игры вручную.';return end
 if button==1 and kind=='ask' then p.asked=true;p.amount=amount;p.expires=os.time()+8 else self.pay=nil end
 self.note=button==1 and 'Реклама подтверждена.' or 'Отправлено без оплаты.'
 return false
end
function C:matches(r)
 if self.tab=='all' then return not self:muted(r.cat) end
 if self.tab=='talk' and self.nick then
  if r.cat~='talk' then return false end
  return (r.who and r.who:lower()==self.nick:lower() and (not r.id or r.id==self.id)) or
    r.line:match('@'..self.id..'%f[^%d]')~=nil
 end
 return self.tab==r.cat
end
return C
