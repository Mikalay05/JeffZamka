-- Raw SA-MP text, Windows-1251. Preserve tabs until columns are split.
local TRACE_DIALOGS = false -- true = подробный локальный вывод [Jeff DBG] в чат.
local P={}
function P.trace(area,fmt,...)
 if not TRACE_DIALOGS or type(sampAddChatMessage)~='function' then return end
 local ok,msg=pcall(string.format,fmt,...)
 if not ok then return end
 local line=('[Jeff DBG] '..area..' '..msg):gsub('[%c{}]',' ')
 for i=1,math.min(#line,354),118 do pcall(sampAddChatMessage,line:sub(i,i+117),0xFFD47A) end
end
function P.clean(s)
 return ((s or ''):gsub('{%x+}',''):gsub('\r',''):gsub('\160',' '):gsub('^%s+',''):gsub('%s+$',''))
end
local function lower(s)
 return (s:lower():gsub('[А-Я]',function(c)return string.char(c:byte()+32)end):gsub('Ё','ё'))
end
local function money(s)
 local n=P.clean(s):gsub(':[Cc][Aa][Ss][Hh]:',''):gsub('[$%s%.,]','')
 if n:match('^%d+$') then return tonumber(n) end
end
function P.balance(title)
 local value=lower(P.clean(title)):match('^банк%s*:%s*(.+)$')
 if value then return money(value) end
end
function P.online(title)
 local s=lower(P.clean(title))
 if not s:find('jefferson',1,true) then return end
 local n=s:match('в%s+сети%s*:%s*(%d+)')
 return tonumber(n)
end
-- /lmenu: patterns describe the first column after normalizing case and shortcuts.
-- Add a variant here if a server renames a button. Labels [1], [2] are not row IDs.
local menuLabels={
 slots={'^посмотреть свободные вакансии$','^просмотреть свободные вакансии$','^свободные вакансии$'},
 salary={'^изменить зарплаты$','^изменить зарплату$','^изменить зарплаты должностей$'},
 members={'^управление членами организации$'},
 sale={'^продать ранг$','^продать ранг .+$'},
 visa={'^управление разрешениями на .-vice city$','^управление разрешениями vice city$','^управление разрешениями в vice city$'},
 offline={'^игроки офф?лайн$'}
}
local function menuLabel(raw)
 local cell=raw:match('^[^\t]*') or ''
 local s=lower(P.clean(cell)):gsub('^:u%x+:%s*','')
 s=s:gsub('^%[%s*%d+%s*%]%s*',''):gsub('^%d+[%.%)]%s*','')
 return (s:gsub('%s+',' '):gsub('%s*[:%.]+$',''):gsub('%s+%[[%d /]+%]$',''))
end
function P.menuIndex(style,title,body,kind)
 local patterns=menuLabels[kind]
 if not patterns or type(body)~='string' or type(title)~='string' or (style~=2 and style~=4 and style~=5) then return end
 if kind=='offline' then
  local h=lower(P.clean(title)):gsub('%s+',' ')
  if h~='информация' and h~='управление членами организации' then return end
 elseif not P.balance(title) then return end

 -- A visible spacer occupies one position even if it contains only spaces or colour codes.
 -- Only the column headings of DIALOG_STYLE_TABLIST_HEADERS are outside the list.
 local index,found=style==5 and -1 or 0,nil
 local blank=0
 local rows=body:gsub('\r\n','\n'):gsub('\r','\n')
 for raw in (rows..'\n'):gmatch('([^\n]*)\n') do
  if index>=0 then
   local label=menuLabel(raw)
   if label=='' then blank=blank+1 end
   for _,pattern in ipairs(patterns) do
    if label:match(pattern) then
     if found~=nil then P.trace('menu','%s: дубликат, стоп',kind);return nil,'duplicate' end
     found=index
     P.trace('menu','%s [%d] %s',kind,index,label:sub(1,62))
     break
    end
   end
  end
  index=index+1
 end
 P.trace('menu','style=%d строк=%d пропусков=%d запрос=%s индекс=%s',style,index,blank,kind,tostring(found))
 if found==nil then return nil,'missing' end
 return found
end

local function rank(line)
 local num,rest=line:match('^%[(%d+)%]%s*(.+)$')
 if not num then return end
 local second,name=rest:match('^%[(%d+)%]%s*(.+)$')
 if second and second~=num then return end
 return tonumber(num),name or rest
end
local function vacancy(line)
 -- Use the numeric pair as an anchor, independent of the server's brackets.
 local start,_,n,cap=line:find('(%d+)%s*/%s*(%d+)')
 if not start then start,_,n,cap=line:find('(%d+)%s*/%s*([%~-])') end
 if not start then return end
 local left=P.clean(line:sub(1,start-1):gsub('[%s%[%(%|]+$',''))
 local id,rest=left:match('^%[%s*(%d+)%s*%]%s*(.+)$')
 if not id then id,rest=left:match('^(%d+)[%.%)]%s*(.+)$') end
 if not id then id,rest=left:match('^(%d+)%s+(.+)$') end
 if not id then return end
 local second,name=rest:match('^%[%s*(%d+)%s*%]%s*(.+)$')
 local used,limit=tonumber(n),tonumber(cap)
 local label=P.clean(name or rest)
 if label=='' then return end
 return {rank=tonumber(second or id),name=label,used=used,limit=limit,limitText=cap,
  free=limit and math.max(0,limit-used),over=limit and math.max(0,used-limit)}
end
local function slots(title,body,id,style)
 local t=lower(P.clean(title)):gsub('%s+',' ')
 local known=id==25633 and style==5
 if not known and not t:find('ваканс',1,true) then return end
 local rows,seen,missed,sum={},{},0,0
 local raw=(body or ''):gsub('\r\n','\n'):gsub('\r','\n')
 for line in raw:gmatch('[^\n]+') do
  line=P.clean(line):gsub('[\150\151]','-')
  if line:find('%d+%s*/') or line:find('^%[%s*%d') then
   local r=vacancy(line)
   if r and not seen[r.rank] then
    rows[#rows+1]=r;seen[r.rank]=true;sum=sum+r.used
   else missed=missed+1 end
  end
 end
 if #rows==0 then return end
 table.sort(rows,function(a,b)return a.rank<b.rank end)
 local total=tonumber(t:match('всего%s*:%s*(%d+)'))
 local note
 if missed>0 or (known and #rows<9) then
  note='Проверьте строки: пропущено '..missed..', сумма по рангам '..sum
 end
 return rows,total,note
end
local function salary(line)
 local id,rest=rank(line)
 if not id then return end
 local name,raw=rest:match('^(.-)%s*%$%s*([%d%.,%s]+)$')
 if not raw then name,raw=rest:match('^(.-)\t+(.+)$') end
 if not raw or not money(raw) then return end
 return {rank=id,name=P.clean(name),amount=money(raw)}
end
function P.read(kind,title,body,id,style)
 if kind=='slots' then return slots(title,body,id,style) end
 if kind=='online' then return P.online(title) end
 if kind=='bank' then return P.balance(title) end
 local t=lower(P.clean(title))
 if kind=='salary' and not P.balance(title) then return end
 local parse=salary
 local rows,seen={},{}
 for line in (body or ''):gmatch('[^\n]+') do
  line=P.clean(line):gsub(':[Cc][Aa][Ss][Hh]:','$')
  if line:match('^%[%d+%]') then
   local row=parse(line)
   if not row or seen[row.rank] then return end
   rows[#rows+1]=row;seen[row.rank]=true
  end
 end
 if #rows==0 then return end
 table.sort(rows,function(a,b)return a.rank<b.rank end)
 local total=t:match('всего%s*:%s*(%d+)')
 return rows,tonumber(total)
end
-- Columns belong to the same dialog row. Never look for an ID in the rank.
local function memberRow(line)
 local cells={}
 for cell in (line..'\t'):gmatch('([^\t]*)\t') do cells[#cells+1]=P.clean(cell) end
 local first=cells[1]
 local tag,person=first:match('^%[([^%]]+)%]%s*(.+)$')
 person=person or first
 local nick,id=person:match('^([%w_]+)%s*%(%s*(%d+)%s*%)')
 if not nick then nick,id=person:match('^([%w_]+)%s*%[%s*(%d+)%s*%]') end
 if not nick then return end
 local rank=cells[2] or ''
 local number,name=rank:match('^%[%s*(%d+)%s*%]%s*(.*)$')
 local days,hours=P.duration(rank)
 local warnings=cells[3] or ''
 local count,afk,other=warnings:match('(%d+)%s*%[(%d+)%]%s*/%s*(%d+)')
 local tasks=(cells[4] or ''):match('%d+')
 tag=tag and P.clean(tag) or nil
 return {id=tonumber(id),nick=nick,tag=tag,discount=lower(tag or '')=='вечная скидка',
  rankNumber=tonumber(number),rankName=P.clean((name or rank):gsub('%s*%(%d+%)%s*',' '):gsub('%s*%(%d+%s+[^%)]+%)','')),
  rankText=rank,days=days,hours=hours,warningsText=warnings,warnings=tonumber(count),
  afkWarnings=tonumber(afk),other=tonumber(other),tasks=tonumber(tasks)}
end
local function navigation(first)
 local s=lower(first):gsub('^%[[^%]]*%]%s*',''):gsub('%s+',' ')
 if s:match('^следующая страница') then return 'next' end
 if s:match('^предыдущая страница') then return 'prev' end
end
function P.member(style,title,body,target,nick)
 if not P.online(title) or (style~=5 and style~=4 and style~=2) then return nil,'dialog' end
 local index=0
 local found,row,nextIndex
 local signature={}
 local raw=(body or ''):gsub('\r\n','\n'):gsub('\r','\n')
 local header=style==5
 for rawLine in raw:gmatch('[^\n]+') do
  -- Strip colours and layout padding before splitting into columns.
  local line=P.clean(rawLine)
  if line~='' then
   local first=P.clean(line:match('^[^\t]*'))
   local nav=navigation(first)
   local r=not nav and memberRow(line) or nil
   if header and not r and not nav then
    header=false
   else
    header=false
    if nav=='next' then
     if nextIndex then return nil,'navigation' end
     nextIndex=index
    elseif r then
     signature[#signature+1]=tostring(r.id)
     if r.id==target then
      if found or r.nick:lower()~=nick:lower() then return nil,'mismatch' end
      found=index;row=r
     end
    elseif not nav then
     return nil,'format'
    end
    index=index+1
   end
  end
 end
 if found then return found,'found',row end
 if nextIndex and #signature>0 then return nextIndex,'next',nil,table.concat(signature,',') end
 if #signature==0 then return nil,'empty' end
 return nil,'absent'
end
function P.duration(text)
 local s=lower(P.clean(text))
 local days=tonumber(s:match('(%d+)%s*д[не]') or s:match('(%d+)%s*д%.') or '')
 local hours=tonumber(s:match('(%d+)%s*час') or s:match('(%d+)%s*ч[%.%)]') or '')
 return days,hours
end
function P.remaining(row)
 local a=row.days and (row.days..' дн.') or ''
 if row.hours then a=a..(a~='' and ' ' or '')..row.hours..' ч.' end
 return a~='' and ('Осталось '..a) or 'Срок не указан'
end
P.lower=lower
return P
