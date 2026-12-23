-- Only program files are replaceable. User data and the chosen repository stay outside.
local D={};D.__index=D
local function nameOK(s)
 if s=='JeffZamka.lua' or s=='JeffZamka/README.txt' or
  s=='JeffZamka/defaults/piarList.json' or s=='JeffZamka/defaults/chatList.json' then return true end
 local dir,name=s:match('^JeffZamka/([a-z]+)/([a-zA-Z][a-zA-Z0-9_]*)%.lua$')
 if not name or #name>64 or not (dir=='services' or dir=='ui' or dir=='core') then return false end
 name=name:upper()
 return not (name=='CON' or name=='NUL' or name=='PRN' or name=='AUX' or name:match('^COM%d$') or name:match('^LPT%d$'))
end
D.nameOK=nameOK
local function read(p)
 local f=assert(io.open(p,'rb'))
 local v=f:read('*a');f:close()
 return assert(v)
end
local function write(p,v)
 local f=assert(io.open(p,'wb'))
 local ok=f:write(v);local closed=f:close()
 assert(ok and closed and read(p)==v,'write failed')
end
local function windows()
 local ffi=require 'ffi'
 pcall(ffi.cdef,'int __stdcall MoveFileExA(const char*,const char*,unsigned long);')
 pcall(ffi.cdef,'unsigned long __stdcall GetFileAttributesA(const char*);')
 pcall(ffi.cdef,'unsigned long __stdcall GetLastError(void);')
 local lib=ffi.load('kernel32')
 local band=require('bit').band
 local function exists(path,dir)
  local attr=tonumber(lib.GetFileAttributesA(path))
  if attr==4294967295 then
   local code=tonumber(lib.GetLastError())
   if code==2 or code==3 then return false end
   error('attribute error')
  end
  assert(band(attr,1024)==0 and (band(attr,16)~=0)==(dir==true),'invalid path')
  return true
 end
 return {exists=exists,mkdir=function(p) createDirectory(p) end,
  move=function(src,dst) assert(lib.MoveFileExA(src,dst,9)~=0,'replace failed') end}
end
function D.new(root,fs)
 return setmetatable({root=root..'/',fs=fs,base=root..'/JeffZamka/updates/'},D)
end
function D:io()
 if not self.fs then self.fs=windows() end
 return self.fs
end
function D:dir(path)
 local fs=self:io()
 if not fs.exists(path,true) then fs.mkdir(path);assert(fs.exists(path,true)) end
end
function D:path(name)
 assert(nameOK(name))
 local fs=self:io()
 assert(fs.exists(self.root..'JeffZamka',true))
 local sub=name:match('^JeffZamka/([a-z]+)/')
 if sub then assert(fs.exists(self.root..'JeffZamka/'..sub,true)) end
 local path=self.root..name
 fs.exists(path)
 return path
end
function D:journal()
 local v=read(self.base..'pending')
 local key,body=v:match('^(backup%-%d+%-%d+%-%d+%-%d+)\n(.+)$')
 assert(key and #v<24000 and body:sub(-1)=='\n')
 local dir=self.base..key
 assert(self:io().exists(dir,true))
 local rows={}
 for line in body:gmatch('([^\n]*)\n') do
  local had,name=line:match('^([01]) (.+)$')
  assert(had and nameOK(name))
  local path=self:path(name)
  local copy=dir..'/'..name:gsub('/','-')..'.old'
  if had=='1' then assert(self:io().exists(copy)) end
  rows[#rows+1]={had=had=='1',path=path,copy=copy}
 end
 assert(#rows>0)
 return rows
end
function D:rollback()
 local fs=self:io()
 local rows=self:journal()
 -- Recopy backups instead of consuming them, so recovery can itself be interrupted.
 for _,r in ipairs(rows) do
  if r.had then
   local original=read(r.copy)
   if not fs.exists(r.path) or read(r.path)~=original then
    local tmp=r.copy..'.restore'
    fs.exists(tmp);write(tmp,original);fs.move(tmp,r.path)
   end
  elseif fs.exists(r.path) then assert(os.remove(r.path)) end
 end
 assert(os.remove(self.base..'pending'))
end
function D:prepare(files,old)
 local fs=self:io()
 assert(fs.exists(self.root..'JeffZamka',true))
 self:dir(self.base:sub(1,-2))
 assert(not fs.exists(self.base..'pending') and not fs.exists(self.base..'trial'))
 local key='backup-'..old:gsub('%.','-')..'-'..os.time()
 local dir=self.base..key
 assert(not fs.exists(dir,true))
 self:dir(dir)
 local journal={key}
 for _,r in ipairs(files) do
  local path=self:path(r.name)
  local base=dir..'/'..r.name:gsub('/','-')
  local had=fs.exists(path)
  if had then write(base..'.old',read(path)) end
  write(base..'.next',r.data)
  r.path=path;r.source=base..'.next'
  journal[#journal+1]=(had and '1 ' or '0 ')..r.name
 end
 local j=dir..'/files.txt'
 write(j,table.concat(journal,'\n')..'\n')
 write(dir..'/commit.tmp',read(j))
 return dir
end
function D:install(files,old)
 local fs=self:io()
 local ok,dir=pcall(self.prepare,self,files,old)
 if not ok then return nil,'prepare' end
 local pending=self.base..'pending'
 local started=false
 local success=pcall(function()
  fs.move(dir..'/commit.tmp',pending);started=true
  for _,r in ipairs(files) do fs.move(r.source,r.path) end
  fs.move(pending,self.base..'trial')
 end)
 if success then return true end
 if not started then return nil,'prepare' end
 if pcall(self.rollback,self) then return nil,'rolled_back' end
 return nil,'recovery'
end
function D:boot()
 -- No network access. A missing marker is the ordinary, unmodified startup path.
 local function file(p)
  local f=io.open(p,'rb')
  if f then f:close();return true end
 end
 if not file(self.base..'pending') and not file(self.base..'trial') then return 'normal' end
 local fs=self:io()
 assert(fs.exists(self.root..'JeffZamka',true) and fs.exists(self.base:sub(1,-2),true))
 if fs.exists(self.base..'pending') then self:rollback();return 'restored' end
 assert(fs.exists(self.base..'trial'))
 fs.move(self.base..'trial',self.base..'pending')
 return 'trial'
end
function D:accept() return os.remove(self.base..'pending') end
return D
