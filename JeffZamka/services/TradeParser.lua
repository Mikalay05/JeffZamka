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
function T.index(style,body,match)
 if style~=2 and style~=4 and style~=5 then return end

 local i=style==5 and -1 or 0
 local result=nil

 for raw in ((body or '')..'\n'):gmatch('([^\n]*)\n') do
  local s=P.clean(raw)

  if i>=0 and s~='' and match(P.lower(s)) then
   if result~=nil then return end
   result=i
  end

  i=i+1
 end

 return result
end
function T.target(s,j)
 local n,id=P.lower(s):match('выбранный игрок%s*:%s*([%w_]+)%s*%((%d+)%)')
 return n==j.nick:lower() and tonumber(id)==j.id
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
function T.plan(j,low,high)
 if not low or high>999999999 then return end
 if j.kind~='loyal' and j.total>high*j.days and j.total-high*j.days>2147483647 then return end
 local rate=j.kind=='loyal' and low or math.min(math.floor(j.total/j.days),high)
 if rate<low then return end
 j.system=rate*j.days
 if j.kind=='loyal' or (not j.upgraded and not j.quoted and j.total-j.system<j.days) then j.total=j.system end
 return rate
end
function T.confirm(s,j)
 s=P.lower(s)
 local rank=tonumber(s:match('ранг игрока%s*:%s*%[(%d+)%]'))
 local days=tonumber(s:match('выбранное кол%-во дней%s*:%s*(%d+)'))
 local amount=T.amount(s:match('общая стоимость%s*:%s*([^\n]+)'))
 return T.target(s,j) and (not rank or rank==j.rank) and (not days or days==j.days) and amount==j.system
end
function T.accepted(s,j)
 local n,id,verb,v=s:match('^%[Информация%]%s+Игрок%s+([%w_]+)%((%d+)%)%s+принял%s+(.+)%s+за%s+(.+)$')
 if not n or n:lower()~=j.nick:lower() or tonumber(id)~=j.id then return end
 if verb~='покупку ранга' and verb~='продление ранга' and verb~='продление купленного ранга' then return end
 if not v:match('^:CASH:[%d., ]+[!.]?$') and not v:match('^%$[%d., ]+[!.]?$') then return end
 return T.amount(v)==j.system
end
return T
