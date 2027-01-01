local encoding=require 'encoding'
encoding.default='CP1251'
local u8=encoding.UTF8
local json=require 'dkjson'
local U={}
function U.trim(s) return tostring(s or ''):match('^%s*(.-)%s*$') end
function U.clean(s) return U.trim(tostring(s or ''):gsub('{[%x]+}',''):gsub('\r','')) end
-- The /number reply is a whole service line. Never extract digits from ads or chat.
function U.numberReply(line,id,nick)
 local text=U.clean(line):gsub('\160',' '):gsub('^%s*%[%d%d:%d%d:%d%d%]%s*','')
 text=text:gsub(':[uU]1[fF]4[dD][eE]:',''):gsub(':call(%d+):%s*$','%1')
 local who,player,phone=text:match('^%s*([%w_]+)%s*%[(%d+)%]%s*:%s*(%d+)%s*$')
 if who and tonumber(player)==id and who:lower()==nick:lower() and #phone<=12 and phone:find('[1-9]') then
  return phone
 end
end
local labels,count={},0
function U.utf(s)
 s=tostring(s or '')
 if #s>96 then return u8:encode(s,'CP1251') end
 if labels[s] then return labels[s] end
 if count>=512 then labels={};count=0 end
 local v=u8:encode(s,'CP1251')
 labels[s]=v;count=count+1;return v
end
function U.present(v) if v==nil or v==json.null then return '' end; return tostring(v) end
function U.decode(s) local ok,v=pcall(json.decode,s or '',1,json.null); if ok and type(v)=='table' then return v end end
function U.uuid() local function p(n) local a={}; for i=1,n do a[i]=string.format('%x',math.random(0,15)) end; return table.concat(a) end; return p(8)..'-'..p(4)..'-4'..p(3)..'-'..string.format('%x',math.random(8,11))..p(3)..'-'..p(12) end
function U.stamp(message)
    -- UTC from OS epoch; no local offset calculation and no hard-coded Moscow clock.
    local n=U.serverTime and U.serverTime() or os.time()
    return {event_id=U.uuid(),date=os.date('!%Y-%m-%d',n),time=os.date('!%H:%M:%S',n),timezone_offset='+00:00',message=U.utf(message)}
end
return U
