-- Windows DPAPI. No UI from the render thread, no machine-wide key and no external process.
local S={}
local function convert(value,decode)
 local ffi=require 'ffi'
 if not ffi.os or ffi.os~='Windows' then return end
 if not S.dll then
  ffi.cdef[[
   typedef struct { unsigned long size; unsigned char *bytes; } JeffAccessBlob;
   int __stdcall CryptProtectData(JeffAccessBlob*,const unsigned short*,JeffAccessBlob*,void*,void*,unsigned long,JeffAccessBlob*);
   int __stdcall CryptUnprotectData(JeffAccessBlob*,unsigned short**,JeffAccessBlob*,void*,void*,unsigned long,JeffAccessBlob*);
   void* __stdcall LocalFree(void*);
  ]]
  S.dll=ffi.load('crypt32')
  S.kernel=ffi.load('kernel32')
 end
 local src=ffi.new('JeffAccessBlob[1]')
 local dst=ffi.new('JeffAccessBlob[1]')
 src[0].size=#value
 src[0].bytes=ffi.cast('unsigned char*',value)
 local f=decode and S.dll.CryptUnprotectData or S.dll.CryptProtectData
 if f(src,nil,nil,nil,nil,1,dst)==0 then return end
 local out=ffi.string(dst[0].bytes,dst[0].size)
 ffi.fill(dst[0].bytes,dst[0].size,0)
 S.kernel.LocalFree(dst[0].bytes)
 return out
end
function S.seal(s)
 if type(s)~='string' or #s<1 or #s>4096 then return end
 local ok,v=pcall(convert,s,false)
 if ok and v then return 'dp1:'..(v:gsub('.',function(c)return string.format('%02x',c:byte()) end)) end
end
function S.open(s)
 if type(s)~='string' or #s>16384 or #s%2~=0 or not s:match('^dp1:%x+$') then return end
 local raw=s:sub(5):gsub('..',function(p)return string.char(tonumber(p,16)) end)
 local ok,v=pcall(convert,raw,true)
 if ok then return v end
end
return S
