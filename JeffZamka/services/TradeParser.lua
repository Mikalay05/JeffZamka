local P=require 'JeffZamka.services.OrgParser'
local T={}
function T.money(s,short)
 local raw=P.lower(P.clean(s)):gsub('к','k')
 local n,k=raw:match('^(%d+)(k*)$')
 n=tonumber(n)
 if not n or n==0 or #k>2 then return end
 if k=='kk' or (short and k=='' and n<1000) then n=n*1000000 elseif k=='k' then n=n*1000 end
 if n<=999999999999 then return n end
end
function T.amount(s)
 return tonumber((P.clean(s):gsub('[^0-9]','')))
end
-- In a player/rank list a blank line after the column headings is padding.
-- Unlike /lmenu, count visible records only. Never compensate with a fixed offset.
function T.index(style,body,match)
 if (style~=2 and style~=4 and style~=5) or type(body)~='string' then return end
 local i,found,blank,hit=style==5 and -1 or 0,nil,0,nil
 local rows=body:gsub('\r\n','\n'):gsub('\r','\n')
 for raw in (rows..'\n'):gmatch('([^\n]*)\n') do
  local line=P.clean(raw)
  if line=='' then blank=blank+1
  else
   local lower=P.lower(line)
   if i==-1 and (lower:match('^%[%s*%d+%s*%]') or lower:match('^[%w_]+%(%d+%)')) then
    P.trace('list','Нет заголовка у style=5, выбор отменён');return
   end
   if i>=0 and match(lower,i) then
    if found~=nil then P.trace('list','Дублируются строки %d и %d',found,i);return end
    found=i;hit=line
   end
   i=i+1
  end
 end
 P.trace('list','style=%d строк=%d пустых=%d индекс=%s %s',style,i,blank,tostring(found),hit and hit:sub(1,54) or '')
 return found
end
function T.playerIndex(style,body,j)
 local invalid,seen,ids=false,{},{}
 local index=T.index(style,body,function(line,i)
  local n,person=line:match('^%[%s*(%d+)%s*%]%s*(.*)$')
  person=person or line
  local nick,id=person:match('^([%w_]+)%s*%(%s*(%d+)%s*%)')
  if not nick then nick,id=person:match('^([%w_]+)%s*%[%s*(%d+)%s*%]') end
  id=tonumber(id)
  P.trace('target','[%d] номер=%s ник=%s ID=%s',i,tostring(n),tostring(nick),tostring(id))
  if not nick or not id or seen[nick] or ids[id] or (n and tonumber(n)~=i+1) then invalid=true;return false end
  seen[nick]=true;ids[id]=true
  if (nick==j.nick:lower())~=(id==j.id) then invalid=true end
  return nick==j.nick:lower() and id==j.id and id~=j.myId
 end)
 if not invalid then return index end
 P.trace('target','Несогласованная нумерация, ник или ID. Выбор отменён.')
end
local function facts(s)
 local f={}
 for raw in P.lower(P.clean(s)):gmatch('[^\n]+') do
  local line=P.clean(raw)
  local n,id=line:match('^выбранный игрок%s*:%s*([%w_]+)%s*%(%s*(%d+)%s*%)')
  if not n then n,id=line:match('^выбранный игрок%s*:%s*([%w_]+)%s*%[%s*(%d+)%s*%]') end
  local rank=line:match('^выбранный ранг%s*:%s*%[%s*(%d+)%s*%]') or line:match('^ранг игрока%s*:%s*%[%s*(%d+)%s*%]')
  local days=line:match('^выбранное кол%-во дней%s*:%s*(%d+)') or line:match('^выбранное количество дней%s*:%s*(%d+)')
  local sum=line:match('^общая стоимость%s*:%s*(.+)')
  local rate=line:match('^выбранная стоимость за день%s*:%s*(.+)')
  if n then if f.nick then f.invalid=true end;f.nick=n;f.id=tonumber(id) end
  if rank then if f.rank then f.invalid=true end;f.rank=tonumber(rank) end
  if days then if f.days then f.invalid=true end;f.days=tonumber(days) end
  if sum then if f.sum then f.invalid=true end;f.sum=T.amount(sum) end
  if rate then if f.rate then f.invalid=true end;f.rate=T.amount(rate) end
  if line:match('^остаток дней%s*:') or line:match('^остаток часов%s*:') or line:match('^остаток времени%s*:') then f.renewal=true end
 end
 return f
end
-- A sales confirmation addressed to us must not be submitted, even after
-- an expired job. Restrict this check to the known rank purchase dialog.
function T.toSelf(title,raw,nick,id)
 if not nick or not id or not P.lower(P.clean(title)):find('подтверждение указанных данных',1,true) then return false end
 local f=facts(raw)
 return f.rank~=nil and f.sum~=nil and (f.id==id or f.nick==nick:lower())
end
function T.target(s,j)
 local f=facts(s)
 return not f.invalid and f.nick==j.nick:lower() and f.id==j.id
end
function T.check(s,j,step)
 local f=facts(s)
 P.trace('check','%s %s(%s) ранг=%s дн=%s ставка=%s итог=%s',step,tostring(f.nick),tostring(f.id),tostring(f.rank),tostring(f.days),tostring(f.rate),tostring(f.sum))
 if f.invalid or f.nick~=j.nick:lower() or f.id~=j.id or f.id==j.myId or (j.me and f.nick==j.me:lower()) then
  return false,'Ожидался '..j.nick..' ('..j.id..'), в окне '..(f.nick or '?')..' ('..(f.id or '?')..').'
 end
 if not f.rank or f.rank~=j.rank then return false,'Проверьте ранг. Ожидался '..tostring(j.rank)..', в окне '..tostring(f.rank or '?')..'.' end
 if f.renewal and (j.kind=='rent' or j.kind=='discount') then return false,'Открыто продление вместо новой продажи.' end
 if f.days and f.days~=j.days then return false,'Срок в окне не совпадает.' end
 if step=='confirm' and (not f.days or not f.sum or f.sum~=j.system or (f.rate and f.rate*j.days~=j.system)) then
  return false,'Не совпали срок, цена за день или итоговая сумма.'
 end
 return true
end
function T.bounds(body,days)
 local s=P.lower(body)
 local a,b
 if days then
  a=s:match('минимум дней%s*:%s*(%d+)')
  b=s:match('максимум дней%s*:%s*(%d+)')
 else
  a=s:match('минимальная стоимость%s*:%s*([^\n]+)')
  b=s:match('максимальная стоимость%s*:%s*([^\n]+)')
 end
 a,b=T.amount(a),T.amount(b)
 if a and b and a>0 and a<=b then return a,b end
end
function T.buyDays(rank,total)
 return rank==6 and total and total>150000000 and 60 or 30
end
-- Only discard the remainder of whole-dollar daily pricing, never a capped surplus.
function T.rounding(total,system,days)
 return days and days>=1 and system>0 and total>=system and total-system<days and system%days==0
end
function T.plan(j,low,high)
 if not low or high>999999999 then return end
 if j.kind~='loyal' and j.total>high*j.days and j.total-high*j.days>2147483647 then return end
 local rate=j.kind=='loyal' and low or math.min(math.floor(j.total/j.days),high)
 if rate<low then return end
 j.system=rate*j.days
 if j.kind=='loyal' or (j.total<=high*j.days and T.rounding(j.total,j.system,j.days)) then
  j.total=j.system;j.buyerPlan=nil
 end
 return rate
end
function T.confirm(s,j)
 return T.check(s,j,'confirm')
end
function T.accepted(s,j)
 local n,id,verb,v=s:match('^%[Информация%]%s+Игрок%s+([%w_]+)%((%d+)%)%s+принял%s+(.+)%s+за%s+(.+)$')
 if not n or n:lower()~=j.nick:lower() or tonumber(id)~=j.id then return end
 if verb~='покупку ранга' and verb~='продление ранга' and verb~='продление купленного ранга' then return end
 if (j.kind=='rent' or j.kind=='discount') and verb~='покупку ранга' then return end
 if not v:match('^:CASH:[%d., ]+[!.]?$') and not v:match('^%$[%d., ]+[!.]?$') then return end
 return T.amount(v)==j.system
end
return T
