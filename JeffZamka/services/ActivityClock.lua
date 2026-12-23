local ffi=require 'ffi'
-- Private type names, fixed Win32 ABI for 32-bit MoonLoader.
ffi.cdef[[
typedef struct {unsigned int size; unsigned int tick;} JeffLastInput;
unsigned long __stdcall GetTickCount(void);
int __stdcall GetLastInputInfo(JeffLastInput*);
void* __stdcall GetForegroundWindow(void);
unsigned long __stdcall GetWindowThreadProcessId(void*,unsigned long*);
unsigned long __stdcall GetCurrentProcessId(void);
]]
local user=ffi.load('user32')
local info=ffi.new('JeffLastInput[1]')
info[0].size=ffi.sizeof('JeffLastInput')
local pid=ffi.new('unsigned long[1]')
local C={}
local previous,elapsed=nil,0
function C.now()
 local tick=tonumber(ffi.C.GetTickCount())
 if previous then elapsed=elapsed+(tick-previous)%4294967296 end
 previous=tick
 return math.floor(elapsed/1000)
end
function C.afk(timeout)
 if type(isPauseMenuActive)=='function' and isPauseMenuActive() then return true end
 local window=user.GetForegroundWindow()
 if window==nil then return true end
 if user.GetWindowThreadProcessId(window,pid)==0 or pid[0]~=ffi.C.GetCurrentProcessId() then return true end
 if user.GetLastInputInfo(info)==0 then return nil end
 return (tonumber(ffi.C.GetTickCount())-tonumber(info[0].tick))%4294967296>=timeout*1000
end
return C
