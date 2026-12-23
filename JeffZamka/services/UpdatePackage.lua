-- Small, bounded reader for our own ZIP_STORED releases. Never extract arbitrary archives.
local D=require 'JeffZamka.core.UpdateDisk'
local inventory=require 'JeffZamka.core.ClientFiles'
local M={}
local function u16(data,start)
 local a,b=data:byte(start,start+1)
 return a+b*256
end
local function u32(data,start) return u16(data,start)+u16(data,start+2)*65536 end
local function parse(b,v)
 local e=#b-21
 assert(e>=1 and #b<=4194304 and b:sub(e,e+3)=='PK\005\006')
 assert(u32(b,e+4)==0 and u16(b,e+20)==0)
 local count=u16(b,e+10)
 local center=u32(b,e+16)+1
 assert(count<=160 and count==u16(b,e+8) and center+u32(b,e+12)==e)
 local p,l=1,center
 local files,seen,have={},{},{}
 for i=1,count do
  assert(b:sub(p,p+3)=='PK\003\004' and b:sub(l,l+3)=='PK\001\002')
  local size=u32(b,p+18)
  local length=u16(b,p+26)
  local start=p+30+length
  local path=b:sub(p+30,start-1)
  assert(length<=128 and size>0 and size<=1048576 and start+size<=center)
  assert(u32(b,p+6)==0 and u32(b,p+22)==size and u16(b,p+28)==0)
  assert(u32(b,l+42)==p-1 and u16(b,l+28)==length and u32(b,l+30)==0 and u16(b,l+34)==0)
  assert(b:sub(l+8,l+27)==b:sub(p+6,p+25) and b:sub(l+46,l+45+length)==path)
  assert(not seen[path:lower()]);seen[path:lower()]=true
  if path~='INSTALL.txt' then
   local name=path:match('^moonloader/(.+)$')
   assert(name and D.nameOK(name))
   local data=b:sub(start,start+size-1)
   if name:sub(-4)=='.lua' then
    assert(not data:find('\0',1,true) and data:byte(1)~=27)
    assert(loadstring(data,'@'..name))
   elseif name:sub(-5)=='.json' then
    assert(type(require('dkjson').decode(data))=='table')
   end
   if name=='JeffZamka.lua' then
    assert(data:match("local VERSION='([%d%.]+)'")==v)
   end
   have[name]=true
   files[#files+1]={name=name,data=data}
  end
  p=start+size;l=l+46+length
 end
 assert(l==e and p==center)
 for _,name in ipairs(inventory) do assert(have[name]) end
 assert(have['JeffZamka.lua'])
 table.sort(files,function(a,c)
  if a.name=='JeffZamka.lua' then return false end
  return c.name=='JeffZamka.lua' or a.name<c.name
 end)
 return files
end
function M.read(data,v)
 local ok,files=pcall(parse,data,v)
 if ok then return files end
 return nil,'package'
end
return M
