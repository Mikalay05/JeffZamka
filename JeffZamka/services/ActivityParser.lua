-- Input is SA-MP CP1251. Never keep chat bodies in the activity file.
local P={}
local ALLOW_GENERIC_HOSPITAL=false
local function lower(s)
 return (s:lower():gsub('[А-Я]',function(c) return string.char(c:byte()+32) end):gsub('Ё','ё'))
end
local function topical(body)
 local s=' '..lower(body):gsub('[^a-zа-яё0-9]+',' ')..' '
 for _,word in ipairs({' jeff ',' jefferson ',' джефф ',' джеф ',' джефферсон',' джеферсон',' cappello ',' capello ',' каппелло ',' капелло ',' каппело ',' капело '}) do
  if s:find(word,1,true) then return true end
 end
 local offer=s:find(' продаем ранг',1,true) or s:find(' продаём ранг',1,true) or s:find(' продам ранг',1,true) or s:find(' аренда ранг',1,true)
 if offer and (s:find(' зп ',1,true) or s:find(' зарплат',1,true) or s:find(' больниц',1,true)) then return true end
 -- A bare "5 ранг" also appears in unrelated factions.
 return ALLOW_GENERIC_HOSPITAL and s:find(' больниц') and (s:find(' 5 ранг') or s:find(' ранг 5 ')) and
   (s:find(' инвайт') or s:find(' набор') or s:find(' приму') or s:find(' продам'))
end
local function adHeader(prefix,suffix)
 local p=lower(prefix):gsub('%s','')
 if p=='[vr]' or p=='[/vr]' or p=='[вр]' then return true end
 -- The two server glyphs can arrive as single client-specific bytes.
 return p~='' and #p<=5 and not p:find('[%w%[%]:]') and
  suffix~='' and #suffix<=5 and not suffix:find('[%w%[%]:]')
end
function P.classify(line,nick,id)
 local s=line:gsub('{%x+}',''):match('^%s*(.-)%s*$')
 s=s:gsub('^%[%d%d:%d%d:%d%d%]%s*','')
 local adNick,adId,adBody=s:match('^:[uU]1[fF][cC]2[bB]:%s*([%w_]+)%[(%d+)%]%s*:[uU]%x%x%x%x:?%s*:%s*(.+)$')
 if adNick then
  if adNick:lower()==nick:lower() and tonumber(adId)==id and topical(adBody) then return 'vr' end
  return
 end
 local header,body=s:match('^([^:]+):%s*(.+)$')
 if not header or not body:find('%S') then return end
 local prefix,author,number,tail=header:match('^(.-)([A-Za-z0-9_]+)%[(%d+)%]%s*(.-)%s*$')
 if not author or author:lower()~=nick:lower() or tonumber(number)~=id then return end
 if tail=='' then
  if prefix:match('^%[R%]%s+%[%d+%]%s+[^%[%]]*$') then return 'radio' end
  if prefix:match('^%[Семья%]%s+%[/fam%]%s+%[%d+%]%s+[^%[%]]*$') then return 'fam' end
 end
 if adHeader(prefix,tail) and topical(body) then return 'vr' end
end
P.topical=topical
return P
