local VERSION='15.7.0'
local DEFAULT_REPO='Mikalay05/JeffZamka'
script_name('Jeff Zamka V'..VERSION)
script_author('Jeff')
script_version(VERSION)
local root=getWorkingDirectory()
package.path=root..'\\?.lua;'..root..'\\?\\init.lua;'..package.path
local function embeddedTools()
 local inventory=(function()
return {
 'JeffZamka.lua',
 'JeffZamka/README.txt',
 'JeffZamka/core/Application.lua',
 'JeffZamka/core/Certificates.lua',
 'JeffZamka/core/ClientFiles.lua',
 'JeffZamka/core/Debug.lua',
 'JeffZamka/core/Secret.lua',
 'JeffZamka/core/Storage.lua',
 'JeffZamka/core/UpdateDisk.lua',
 'JeffZamka/core/Util.lua',
 'JeffZamka/defaults/chatList.json',
 'JeffZamka/defaults/piarList.json',
 'JeffZamka/services/Access.lua',
 'JeffZamka/services/Activity.lua',
 'JeffZamka/services/ActivityClock.lua',
 'JeffZamka/services/ActivityParser.lua',
 'JeffZamka/services/AddonChat.lua',
 'JeffZamka/services/AddonPiar.lua',
 'JeffZamka/services/Addons.lua',
 'JeffZamka/services/Auth.lua',
 'JeffZamka/services/AutoPiar.lua',
 'JeffZamka/services/Binder.lua',
 'JeffZamka/services/CardHistory.lua',
 'JeffZamka/services/CardProbe.lua',
 'JeffZamka/services/Channels.lua',
 'JeffZamka/services/ClientUpdates.lua',
 'JeffZamka/services/DailyGoal.lua',
 'JeffZamka/services/Desk.lua',
 'JeffZamka/services/EventLogger.lua',
 'JeffZamka/services/FamilyActions.lua',
 'JeffZamka/services/FamilyMenu.lua',
 'JeffZamka/services/GitRelease.lua',
 'JeffZamka/services/Http.lua',
 'JeffZamka/services/InviteDetails.lua',
 'JeffZamka/services/Journals.lua',
 'JeffZamka/services/Ledger.lua',
 'JeffZamka/services/Notices.lua',
 'JeffZamka/services/Offline.lua',
 'JeffZamka/services/OrgDialogs.lua',
 'JeffZamka/services/OrgParser.lua',
 'JeffZamka/services/Payments.lua',
 'JeffZamka/services/PiarSync.lua',
 'JeffZamka/services/Places.lua',
 'JeffZamka/services/ProofPicker.lua',
 'JeffZamka/services/Queue.lua',
 'JeffZamka/services/Reference.lua',
 'JeffZamka/services/Reports.lua',
 'JeffZamka/services/Sales.lua',
 'JeffZamka/services/TableCsv.lua',
 'JeffZamka/services/Terms.lua',
 'JeffZamka/services/TimeMark.lua',
 'JeffZamka/services/TradeParser.lua',
 'JeffZamka/services/UpdatePackage.lua',
 'JeffZamka/services/Work.lua',
 'JeffZamka/services/Workbook.lua',
 'JeffZamka/ui/Avatar.lua',
 'JeffZamka/ui/Conversation.lua',
 'JeffZamka/ui/Desk.lua',
 'JeffZamka/ui/Directory.lua',
 'JeffZamka/ui/Office.lua',
 'JeffZamka/ui/People.lua',
 'JeffZamka/ui/Piar.lua',
 'JeffZamka/ui/PlayerPanel.lua',
 'JeffZamka/ui/Theme.lua',
 'JeffZamka/ui/Updates.lua',
 'JeffZamka/ui/Views.lua',
 'JeffZamka/ui/Window.lua',
 'JeffZamka/ui/Work.lua',
}

 end)()
 local diskModule=(function()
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

 end)()
 local release=(function()
-- Public GitHub Releases only. No deputy token, cookies or user-selected URL.
local M={}
function M.repository(raw)
 local s=tostring(raw or ''):match('^%s*(.-)%s*$')
 s=s:gsub('^https://github%.com/',''):gsub('/+$',''):gsub('%.git$','')
 local org,project=s:match('^([a-zA-Z0-9%-]+)/([a-zA-Z0-9_%.%-]+)$')
 if not org or #org>39 or #project>100 or org:match('^%-') or org:match('%-$')
    or project=='.' or project=='..' then return end
 return org..'/'..project
end
local function version(tag)
 if type(tag)~='string' then return end
 local major,minor,patch=tag:match('^v?(%d+)%.(%d+)%.(%d+)$')
 if not major then return end
 local n={tonumber(major),tonumber(minor),tonumber(patch)}
 for i,x in ipairs(n) do if x>99999 then return end;n[i]=x end
 if table.concat(n,'.')~=tag:gsub('^v','') then return end
 return n
end
function M.latest(repo,data,current)
 if type(data)~='table' or data.draft~=false or data.prerelease~=false then return nil,'metadata' end
 local n,old=version(data.tag_name),version(current)
 if not n or not old then return nil,'tag' end
 local newer=false
 for i=1,3 do
  if n[i]~=old[i] then newer=n[i]>old[i];break end
 end
 if not newer then return nil,'current' end
 local v=table.concat(n,'.')
 local name='Jeff_'..table.concat(n,'_')..'_Client.zip'
 local found
 if type(data.assets)~='table' then return nil,'asset' end
 for _,asset in ipairs(data.assets) do
  if type(asset)=='table' and asset.name==name then
   if found or asset.state~='uploaded' then return nil,'asset' end
   local hash=tostring(asset.digest or ''):match('^sha256:([a-fA-F0-9]+)$')
   if not hash or #hash~=64 then return nil,'digest' end
   if type(asset.size)~='number' or asset.size%1~=0 or asset.size<1024 or asset.size>4194304 then return nil,'size' end
   local path='/'..repo..'/releases/download/'..data.tag_name..'/'..name
   if type(asset.browser_download_url)~='string' or asset.browser_download_url:lower()~=('https://github.com'..path):lower()
    then return nil,'source' end
   found={repo=repo,version=v,name=name,size=asset.size,hash=hash:lower(),path=asset.browser_download_url:sub(19)}
  end
 end
 if not found then return nil,'asset' end
 return found
end

-- Runs in an isolated effil thread. ASCII GitHub hosts and paths are constructed above.
-- WinHTTP does normal system HTTPS validation. No custom trust overrides.
function M.fetch(host,path,cap,hash)
 local ffi=require 'ffi'
 ffi.cdef[[
 void* __stdcall WinHttpOpen(const unsigned short*,unsigned long,const unsigned short*,const unsigned short*,unsigned long);
 int __stdcall WinHttpSetTimeouts(void*,int,int,int,int);
 int __stdcall WinHttpSetOption(void*,unsigned long,void*,unsigned long);
 void* __stdcall WinHttpConnect(void*,const unsigned short*,unsigned short,unsigned long);
 void* __stdcall WinHttpOpenRequest(void*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short**,unsigned long);
 int __stdcall WinHttpSendRequest(void*,const unsigned short*,unsigned long,void*,unsigned long,unsigned long,uintptr_t);
 int __stdcall WinHttpReceiveResponse(void*,void*);
 int __stdcall WinHttpQueryHeaders(void*,unsigned long,const unsigned short*,void*,unsigned long*,unsigned long*);
 int __stdcall WinHttpReadData(void*,void*,unsigned long,unsigned long*);
 int __stdcall WinHttpCloseHandle(void*);
 int __stdcall CryptHashCertificate2(const unsigned short*,unsigned long,void*,const unsigned char*,unsigned long,unsigned char*,unsigned long*);
 ]]
 local http=ffi.load('winhttp')
 local function wide(s)
  local p=ffi.new('unsigned short[?]',#s+1)
  for i=1,#s do p[i-1]=s:byte(i) end
  return p
 end
 local handles={}
 local function keep(h)
  if h==nil then error('connection') end
  handles[#handles+1]=h;return h
 end
 local function run()
  local session=keep(http.WinHttpOpen(wide('JeffZamka-ManualUpdater'),0,nil,nil,0))
  assert(http.WinHttpSetTimeouts(session,6000,8000,10000,15000)~=0)
  local server=keep(http.WinHttpConnect(session,wide(host),443,0))
  local req=keep(http.WinHttpOpenRequest(server,wide('GET'),wide(path),nil,nil,nil,0x00800000))
  -- Disallow redirects for API metadata. Release assets may redirect over HTTPS.
  local policy=ffi.new('unsigned long[1]',hash~='' and 1 or 0)
  assert(http.WinHttpSetOption(req,88,policy,4)~=0)
  assert(http.WinHttpSendRequest(req,nil,0,nil,0,0,0)~=0)
  assert(http.WinHttpReceiveResponse(req,nil)~=0)
  local code,size=ffi.new('unsigned long[1]'),ffi.new('unsigned long[1]',4)
  assert(http.WinHttpQueryHeaders(req,0x20000013,nil,code,size,nil)~=0)
  local status=tonumber(code[0])
  if status~=200 then return status,'' end
  local buf=ffi.new('unsigned char[32768]')
  local parts,total={},0
  while true do
   assert(http.WinHttpReadData(req,buf,32768,size)~=0)
   local n=tonumber(size[0])
   if n==0 then break end
   total=total+n
   if total>cap then return -2,'' end
   parts[#parts+1]=ffi.string(buf,n)
  end
  local data=table.concat(parts)
  if hash~='' then
   if #data~=cap then return -2,'' end
   local crypto=ffi.load('crypt32')
   local out=ffi.new('unsigned char[32]')
   size[0]=32
   assert(crypto.CryptHashCertificate2(wide('SHA256'),0,nil,ffi.cast('const unsigned char*',data),#data,out,size)~=0)
   local hex={}
   for i=0,31 do hex[i+1]=string.format('%02x',tonumber(out[i])) end
   if size[0]~=32 or table.concat(hex)~=hash then return -3,'' end
  end
  return 200,data
 end
 local ok,code,data=pcall(run)
 for i=#handles,1,-1 do http.WinHttpCloseHandle(handles[i]) end
 if not ok then return -1,'' end
 return code,data
end
return M

 end)()
 local archive=(function()
-- Small, bounded reader for our own ZIP_STORED releases. Never extract arbitrary archives.
local D=diskModule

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

 end)()
 return diskModule,release,archive,inventory
end
-- This block is entered only on a missing/incomplete installation.
local function firstRun()
 local diskModule,release,archive,inventory=embeddedTools()
 local disk=diskModule.new(root)
 local function exists(file)
  local f=io.open(file,'rb')
  if f then f:close();return true end
  return false
 end
 local function say(s) sampAddChatMessage('[Jeff] '..s,0x80EFD5) end
 local function setup()
  disk:dir(root..'/JeffZamka')
  disk:dir(root..'/JeffZamka/updates')
 end
 local marker=disk.base..'postponed'
 local pending,open,job,request,postpone,disabled=false,nil,nil,false,false,false
 local status='Доступ к аккаунту и токен для установки не требуются.'
 local function notify(s)
  status=s
  if not open or not open[0] then say(s) end
 end
 local function fail(s)
  job=nil;pending=false
  notify(s)
 end
 local function fetch(asset)
  local worker=require('effil').thread(release.fetch)
  if asset then
   worker=worker('github.com',asset.path,asset.size,asset.hash)
  else
   worker=worker('api.github.com','/repos/'..DEFAULT_REPO..'/releases/latest',1048576,'')
  end
  assert(worker)
  job={worker=worker,asset=asset,untilTime=os.time()+70}
  status=asset and ('Скачиваю '..asset.name..'. Проверю SHA-256.') or 'Проверяю стабильный выпуск на GitHub...'
 end
 local function install(data,asset)
  if type(data)~='string' or #data~=asset.size then return fail('Размер архива не совпал.') end
  local files=archive.read(data,asset.version)
  if not files then return fail('Состав пакета неверен. Файлы не заменены.') end
  setup()
  for _,dir in ipairs({'core','services','ui','defaults'}) do disk:dir(root..'/JeffZamka/'..dir) end
  local ok,why=disk:install(files,'0.0.0')
  if not ok then
   if why=='recovery' then disabled=true;return fail('Перезапустите игру для восстановления резервной копии.') end
   return fail('Установка отменена. Проверьте доступ к папке. Код '..tostring(why))
  end
  os.remove(marker)
  job=nil;pending=false;disabled=true
  if open then open[0]=false end
  say('Установлена версия '..asset.version..'. Перезапускаю Jeff.')
  thisScript():reload()
 end
 local function tick()
  if postpone then
   postpone=false
   if open then open[0]=false end
   setup()
   local f=io.open(marker,'wb')
   if f then f:write('later');f:close() end
   say('Установка отложена. Вернуться можно через /jinstall.')
  end
  if request and not job and not disabled then
   request=false;pending=true
   for _,name in ipairs({'dkjson','effil','encoding','mimgui','samp.events'}) do
    if not pcall(require,name) then return fail('Установите библиотеку '..name..' и перезагрузите игру.') end
   end
   return fetch()
  end
  local j=job
  if not j then return end
  if os.time()>j.untilTime then
   pcall(function() j.worker:cancel(0) end)
   return fail('GitHub не ответил вовремя. Повторите установку.')
  end
  local state=j.worker:status()
  if state=='running' or state=='pending' or state=='paused' then return end
  if state~='completed' then return fail('Ошибка процесса загрузки. Попробуйте ещё раз.') end
  local code,raw=j.worker:get(0)
  if code~=200 then
   if code==-3 then return fail('SHA-256 не совпал. Установка отменена.') end
   if code==404 then return fail('Нет публичного релиза или файла клиента на GitHub.') end
   return fail('Ошибка загрузки с GitHub. Код '..tostring(code))
  end
  if j.asset then return install(raw,j.asset) end
  local metadata=require('dkjson').decode(raw)
  local asset,why=release.latest(DEFAULT_REPO,metadata,'0.0.0')
  if not asset then return fail('Не найден подходящий архив. Код '..tostring(why)) end
  if asset.version~=VERSION and not release.latest(DEFAULT_REPO,metadata,VERSION) then
   return fail('На GitHub пока версия '..asset.version..'. Нужна '..VERSION..' или новее.')
  end
  fetch(asset)
 end
 local function run()
  while not isSampAvailable() do wait(150) end
  local path=thisScript().path
  if path and path:gsub('\\','/'):lower()~=(root..'/JeffZamka.lua'):gsub('\\','/'):lower() then
   say('Назовите файл JeffZamka.lua и положите его прямо в moonloader.')
   return
  end
  if exists(disk.base..'pending') or exists(disk.base..'trial') then
   local ok=pcall(function()
    if disk:boot()=='trial' then disk:rollback() end
   end)
   if ok then thisScript():reload();return end
   say('Ошибка восстановления. Сохраните папку JeffZamka/updates и установите клиент вручную.')
   return
  end
  local ok,I=pcall(require,'mimgui')
  local good,enc=pcall(require,'encoding')
  if not ok or not good then say('Для установки нужны mimgui и encoding.');return end
  local function u(s) return enc.UTF8:encode(s,'CP1251') end
  open=I.new.bool(false)
  local ask=not exists(marker)
  sampRegisterChatCommand('jinstall',function() ask=false;open[0]=true end)
  I.OnFrame(function() return open[0] end,function()
   I.SetNextWindowSize(I.ImVec2(524,245),I.Cond.FirstUseEver)
   if I.Begin(u('Jeff Zamka    /    Установка###jeffInstall'),nil,I.WindowFlags.NoCollapse) then
    I.TextUnformatted(u('Скачать актуальную версию Jeff Zamka?'))
    I.Spacing()
    I.TextUnformatted('github.com/'..DEFAULT_REPO..'/releases/latest')
    I.TextWrapped(u('Скрипт установит модули в moonloader/JeffZamka и перезапустится. Настройки и личные данные сохранятся.'))
    I.Separator()
    I.TextWrapped(u(status))
    I.Spacing()
    if not pending and not disabled then
     if I.Button(u('Скачать и установить'),I.ImVec2(248,35)) then request=true end
     I.SameLine()
     if I.Button(u('Позже'),I.ImVec2(172,35)) then postpone=true end
    elseif I.Button(u('Скрыть окно'),I.ImVec2(210,34)) then open[0]=false end
   end
   I.End()
  end)
  if not ask then say('Установка отложена. Для продолжения введите /jinstall.') end
  while true do
   wait(100)
   if ask and sampGetGamestate()==3 and not sampIsDialogActive() and not sampIsChatInputActive() then
    ask=false;open[0]=true
   end
   if request or postpone or job then
    local ok=pcall(tick)
    if not ok then request=false;postpone=false;fail('Ошибка установки. Проверьте библиотеки, GitHub и доступ к папке.') end
   end
  end
 end
 return run
end
local function haveClient()
 local f=io.open(root..'/JeffZamka/core/Application.lua','rb')
 if not f then return false end
 local marker=f:read('*l');f:close()
 if not marker or not marker:find('JEFF_MODULES_V2',1,true) then return false end
 for _,name in ipairs({'core/UpdateDisk','core/ClientFiles','services/TradeParser','ui/Window'}) do
  local file=io.open(root..'/JeffZamka/'..name..'.lua','rb')
  if not file then return false end
  file:close()
 end
 return true
end
if not haveClient() then main=firstRun();return end

local disk=require('JeffZamka.core.UpdateDisk').new(root)
local function start()
 local Application=require 'JeffZamka.core.Application'
 local app=Application.new()
 app.version=VERSION;app.defaultRepo=DEFAULT_REPO;app.updateDisk=disk
 assert(app:initialize(),'initialization failed')
 return app
end
function main()
 while not isSampAvailable() do wait(100) end
 local mode=disk:boot()
 if mode=='restored' then
  sampAddChatMessage('[Jeff] Прерванная установка отменена. Возвращаю предыдущую версию.',0xFFAB57)
  thisScript():reload();return
 end
 local ok,app=pcall(start)
 if mode=='trial' and (not ok or not disk:accept()) then
  print('[Jeff] Update failed at startup. Restoring backup.')
  disk:rollback()
  sampAddChatMessage('[Jeff] Запуск обновления не удался. Восстановлена прежняя версия.',0xFFAB57)
  thisScript():reload();return
 end
 if not ok then error(app) end
 if mode=='trial' then sampAddChatMessage('[Jeff] Обновлено до '..VERSION..'.',0x80EFD5) end
 addEventHandler('onScriptTerminate',function(script)
  if script~=thisScript() then return end
  if app.csv then pcall(app.csv.abort,app.csv) end
  if app.activity then pcall(app.activity.save,app.activity) end
  if app.queue then pcall(app.queue.flush,app.queue) end
  if app.ledger then pcall(app.ledger.flush,app.ledger) end
 end)
 local deadline,held=0,0
 local keyFailed=false
 while true do
  wait(0)
  if app.desk then
   local fine,why=pcall(app.desk.keys,app.desk)
   if not fine and not keyFailed then keyFailed=true;app.debug:error('Chat.keys','Ошибка клавиш',why) end
  end
  local now=getGameTimer()
  local keys=0
  if isKeyDown(0x12) then
   keys=(isKeyDown(0x4a) and 1 or 0)+(isKeyDown(0x4d) and 2 or 0)+(isKeyDown(0x50) and 4 or 0)+(isKeyDown(0x43) and 8 or 0)
  end
  if now>=deadline or now+100<deadline or keys~=held then
   deadline=now+50;held=keys
  if app.reload and app.http:idle() then thisScript():reload();return end
  local good,err=pcall(app.update,app)
  if not good then app.debug:error('main','Ошибка',err);wait(500) end
  end
 end
end
