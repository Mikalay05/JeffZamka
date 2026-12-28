local C={};C.__index=C
local names={'Разговор','Семья','Рация'}
local keys={'talk','fam','r'}
function C.open(app)
 return setmetatable({name='Доп. чат',about='Активные беседы, быстрые вкладки и ранги семьи.',last={},held={}},C)
end
function C:observe(k)
 if k=='talk' or k=='fam' or k=='r' then self.last[k]=os.time() end
end
function C:rank(r)
 if r.cat~='fam' then return '' end
 local prefix=r.line:match('^(.-)[%w_]+%[%d+%]%s*:')
 if not prefix then return '' end
 local rank,name=prefix:match('%[(%d+)%]%s*(.-)%s*$')
 return rank and ('['..rank..'] '..name..'  /  ') or ''
end
function C:keys(d,busy,alt)
 local w=d.app.window
 local opened=d.side[0] or (w.open[0] and w.page=='chat')
 if not opened or busy or w.settings.chatOff or not alt then self.down=nil;return end
 for i,k in ipairs(keys) do
  if isKeyDown(0x30+i) then
   if self.down~=i then d.chat:select(k);self:observe(k) end
   self.down=i;return
  end
 end
 self.down=nil
end
function C:draw(w,d)
 local I=require 'mimgui';local U=require 'JeffZamka.core.Util'
 local first=true
 for i,k in ipairs(keys) do
  if self.last[k] and os.time()-self.last[k]<120 and not d.chat:muted(k) then
   if first then w.theme:text(U.utf('Активные беседы'),'muted');first=false else I.SameLine() end
   local n=d.chat.unread[k] or 0
   if I.Button(U.utf('Alt+'..i..' '..names[i]..(n>0 and ' ('..n..')' or ''))) then d.chat:select(k);self:observe(k) end
  end
 end
end
return C
