local U=require 'JeffZamka.core.Util'
local Debug={}; Debug.__index=Debug
local DEBUG_MODE=false -- false: only errors
function Debug.new(path) return setmetatable({path=path},Debug) end
function Debug:write(name,text,detail,force)
    if not DEBUG_MODE and not force then return end
    if force then
     self.throttle=self.throttle or {}
     if os.time()<(self.throttle[name] or 0) then return end
     self.throttle[name]=os.time()+15
    end
    local msg=os.date('!%Y-%m-%d %H:%M:%S')..' UTC ['..name..'] '..text
    if detail~=nil then msg=msg..' | '..tostring(detail) end
    local f=io.open(self.path,'ab'); if f then f:write(U.utf(msg),'\n'); f:close() end
    print('[JEFF] '..msg)
end
function Debug:trace(name,text,detail) self:write(name,text,detail,false) end
function Debug:error(name,text,detail) self:write(name,text,detail,true) end
return Debug
