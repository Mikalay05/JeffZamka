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
