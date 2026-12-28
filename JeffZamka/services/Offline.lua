-- The only selections allowed in the offline dismissal table are its explicit navigation rows.
local P=require 'JeffZamka.services.OrgParser'
local O={};O.__index=O
local function lines(s)
 local v={}
 for l in (s:gsub('\r','')..'\n'):gmatch('([^\n]*)\n') do local z=P.clean(l);if z~='' then v[#v+1]=z end end
 return v
end
function O.now()
 if type(getGameTimer)=='function' then return getGameTimer()/1000 end
 return os.time()
end
function O.read(style,title,body,id)
 if style~=5 then return end
 local v=lines(body)
 local h=P.lower(v[1] or ''):gsub('%s+',' ')
 local t=P.lower(P.clean(title))
 if not (t:find('увольнен',1,true) and (t:match('офф?лайн') or t:find('offline',1,true))) then return end
 if not (h:find('ник',1,true) and h:find('ранг',1,true) and (h:find('вход',1,true) or h:find('онлайн',1,true))) then return end
 local page={rows={}}
 for i=2,#v do
  local l=v[i]:gsub(':[uU]%x+:','')
  local s=P.lower(l):gsub('[%s%[%]«»<>%-]+','')
  if s:match('^впер[её]д$') or s=='следующаястраница' then
   if i~=#v or page.next then return end
   page.next=i-2
  elseif s=='назад' or s=='предыдущаястраница' then
   if i<#v-1 or page.back then return end
   page.back=i-2
  elseif l~='' and not page.back then
   local line=P.clean(l):gsub('^%[[^%]]+%]%s*','')
   local who,last,rank,avg=line:match('^([%w_]+)%s*\t+%s*([^\t]+)\t+%s*([^\t]+)\t+%s*(.+)$')
   if not who then who,last,rank,avg=line:match('^([%w_]+)%s+(.+)%s+(%[%d+%].-)%s+(%[.+%])$') end
   if not who or #who>24 or not avg:find('%d') or not rank:find('%[%d+%]') then return end
   local n,rest=rank:match('^%[(%d+)%]%s*(.+)')
   page.rows[#page.rows+1]={nick=who,last=P.clean(last),rank=P.clean(rank),no=tonumber(n),days=tonumber((rest or ''):match('%((%d+)%s+')),avg=P.clean(avg)}
  else return end
 end
 if page.next and page.next~=#page.rows+(page.back and 1 or 0) then return end
 if page.rows[1] then return page end
end
function O.new(app) return setmetatable({app=app,pages={},index=1},O) end
function O:start()
 local a=self.app
 if a.sales.job or a.sales.after or a.dialogs.job or a.family.task or (a.piar and a.piar.vr)
  or not a.auth.ok or not a.auth.connected or not a.auth.roles.org or sampIsDialogActive() or sampIsChatInputActive()
  or not sampIsLocalPlayerSpawned() then self.note='Закройте диалог или дождитесь завершения команды.';return end
 self.pages={};self.index=1;self.all={};self.note='Читаю /lmenu...'
 a.dialogs.job={kind='offline',probe=self,phase='launch',deadline=os.time()+10,gen=a.auth.generation,seen={}}
end
function O:stopScan(j,reason)
 if self.app.dialogs.job==j then self.app.dialogs.job=nil end
 self.note=reason or ('Прочитано '..#self.all..' человек. Страниц '..#self.pages)
end
function O:active(j)
 local a=self.app.auth
 return a.ok and a.connected and a.roles.org and a.generation==j.gen and os.time()<j.deadline and sampIsLocalPlayerSpawned()
end
function O:dialog(j,id,style,title,body)
 if not self:active(j) then return self:stopScan(j,'Чтение прервано') end
 local v=lines(body);local k=style==5 and 2 or 1
 local choice,nextPhase
 if (style==2 or style==4 or style==5) and j.phase=='root' and P.balance(title)
  and P.lower(v[k] or ''):match('^%[1%]%s*пригласить в организацию')
  and P.lower(v[k+1] or ''):match('^%[2%]%s*управление членами организации') then
  choice,nextPhase=1,'mode'
 elseif (style==2 or style==4 or style==5) and j.phase=='mode' and #v==k+1
  and P.lower(v[k] or ''):match('^%[?1[%]%.]?%s*игроки онлайн$')
  and P.lower(v[k+1] or ''):match('^%[?2[%]%.]?%s*игроки офф?лайн$') then
  choice,nextPhase=1,'page'
 elseif j.phase=='page' then
  local p=O.read(style,title,body,id)
  if not p and id==567 and style==5 then
   local s=self.app.storage
   if s and s.write then pcall(function()s:write(s.root..'offline_debug.txt',require('JeffZamka.core.Util').utf(title..'\n'..body))end) end
  end
  if p then
   if j.seen[p.rows[1].nick] or #self.pages>=50 then return self:stopScan(j,'Повтор страницы. Проверьте список.') end
   j.seen[p.rows[1].nick]=true;self.pages[#self.pages+1]=p
   for _,r in ipairs(p.rows) do self.all[#self.all+1]=r end
   self.note='Загружено страниц '..#self.pages
   choice,nextPhase=p.next,'page'
   if not choice then
    -- No response with button 1 on the last page. The game dialog remains hidden.
    self:stopScan(j);return false
   end
  end
 end
 if not choice then return self:stopScan(j,'Незнакомое окно '..id..' / '..style..'. Ничего не нажато.') end
 j.reply={id=id,row=choice,phase=nextPhase}
 j.phase='reply';j.dueAt=O.now()+0.23
 return false
end
function O:step(j)
 if not self:active(j) then return self:stopScan(j,'Нет ответа или сессия изменилась.') end
 if not self.app.window.open[0] or self.app.window.page~='offline' then return self:stopScan(j,'Остановлено') end
 if sampIsChatInputActive() or sampIsDialogActive() then return self:stopScan(j,'Появился диалог. Чтение остановлено.') end
 if j.phase=='launch' then j.phase='root';sampSendChat('/lmenu')
 elseif j.phase=='reply' and O.now()>=j.dueAt then
  local r=j.reply;j.reply=nil;j.phase=r.phase;j.deadline=os.time()+10
  sampSendDialogResponse(r.id,1,r.row,'')
 end
end
return O
