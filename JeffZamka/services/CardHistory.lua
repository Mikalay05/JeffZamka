-- A card owns its pages. Never overwrite a query on the main Journals screen.
local U=require 'JeffZamka.core.Util'
local Journals=require 'JeffZamka.services.Journals'
local H={};H.__index=H
local limit=15
local keys={'employment_history','family_invite','family_cashflow'}
local function same(n,nick) return U.present(n):lower()==nick:lower() end
local function formatMoney(x)
 return (string.format('%.0f',x):reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ',''))
end
local function formatRow(row,id,nick)
 local target=same(row.player_nick,nick)
 local actor=U.present(row.actor_nick)
 local kind=U.present(row.journal)
 local title=Journals.labels[kind] or kind
 if id=='family_invite' then
  if target then title='Принят в семью'
  elseif same(actor,nick) then title='Пригласил в семью';actor=U.present(row.player_nick)
  else return end
 elseif not target then return end
 local stamp=U.present(row.moscow_time)
 local y,m,d,t=stamp:match('^(%d%d%d%d)%-(%d%d)%-(%d%d) (%d%d:%d%d)')
 if y then stamp=d..'.'..m..'.'..y..'  '..t else stamp=stamp:sub(1,16) end
 local n=tonumber(row.signed_amount) or tonumber(row.amount)
 local rank=tonumber(row.rank_after)
 if type(row.deal)=='table' then
  local d=row.deal;rank=d.rank;actor=d.deputy;n=d.agreed
  title=require('JeffZamka.services.Reports').kind(d.kind)..' / '..d.days..' дн.'
  actor=actor..' | Система '..formatMoney(d.system_paid)
 end
 if rank then title=title..'  ['..rank..']' end
 if n then title=title..'  '..formatMoney(n) end
 local reason=U.present(row.reason):gsub('[%c]',' ')
 local sub=actor
 if reason~='' then sub=sub..(sub~='' and '   /   ' or '')..reason end
 local bad=kind=='family_withdrawal' or kind=='organization_dismissal' or kind=='member_left' or kind=='rank_demoted' or kind=='reprimand_given'
 return {stamp=stamp,title=U.utf(title),sub=sub,color=bad and 'negative' or 'positive'}
end
function H.new(app) return setmetatable({app=app},H) end
function H:bind(v,preferred)
 self.v=v
 if not v then return end
 v.pages={};v.keys={}
 local a=self.app.auth
 for _,id in ipairs(keys) do
  if a.allows and a:allows(id) then
   v.keys[#v.keys+1]=id
   if preferred==id then v.key=id end
  end
 end
 v.key=v.key or v.keys[1]
 self:period(30)
end
function H:period(days)
 local v=self.v
 if not v or (days~=7 and days~=30 and days~=365) then return end
 local now=(U.serverTime and U.serverTime() or os.time())+10800
 v.days=days;v.pages={}
 v.to=os.date('!%Y-%m-%d',now);v.from=os.date('!%Y-%m-%d',now-(days-1)*86400)
end
function H:select(id)
 local v=self.v
 if not v then return end
 for _,k in ipairs(v.keys) do if id==k then v.key=id end end
end
function H:move(delta)
 local v=self.v
 local page=v and v.pages[v.key]
 if not page or page.loading or not page.rows or page.denied then return end
 local i=page.index+delta*3
 if delta~=0 and i>=1 and i<=#page.rows then page.index=i;return end
 local offset=delta==0 and page.offset or page.offset+delta*limit
 if offset<0 or (delta>0 and offset>=page.count) then return end
 v.pages[v.key]={offset=offset,back=delta<0}
end
function H:tick(v)
 if self.v~=v or not v.key or self.busy then return end
 local a=self.app.auth
 local id=v.key
 if not a:allows(id) or a.generation~=v.gen then
  if not v.pages[id] or not v.pages[id].denied then v.pages[id]={denied=true,error='Нет доступа',rows={},index=1,count=0,offset=0} end
  return
 end
 local p=v.pages[id]
 if p and p.rows then return end
 if not self.app.http:idle() or a.checking or (self.retryAt or 0)>os.time() then return end
 p=p or {offset=0}
 p.loading=true;p.rows={};p.count=0;p.index=1
 v.pages[id]=p;self.busy=p
 local body={action='journal',journal=id,date_from=v.from,date_to=v.to,nick_query=v.nick,
  limit=limit,offset=p.offset,event_filter='all',sort='date_desc'}
 self.app.http:request(a.token,body,function(code,data)
  self.busy=nil
  if v.gen~=a.generation then return end
  if code==401 or code==403 then a:observe(code,data,'journal') end
  if self.v~=v or v.pages[id]~=p then return end
  p.loading=false
  if code~=200 or data.success~=true or data.journal~=id or type(data.items)~='table' then
   p.error='HTTP '..tostring(code)..' / '..(data._hint or 'Не удалось загрузить журнал')
   if code==403 then a.permissions[id]=nil;p.error='Нет доступа' end
   self.retryAt=os.time()+2;return
  end
  if not a:allows(id) then p.error='Нет доступа';return end
  p.count=tonumber(data.count) or 0
  for i,row in ipairs(data.items) do
   if i>limit then break end
   if type(row)=='table' then
    local item=formatRow(row,id,v.nick)
    if item then p.rows[#p.rows+1]=item end
   end
  end
  if p.back and #p.rows>0 then p.index=math.floor((#p.rows-1)/3)*3+1 end
 end)
end
return H
