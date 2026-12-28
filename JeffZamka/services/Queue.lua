local json=require 'dkjson'
local U=require 'JeffZamka.core.Util'
local Queue={};Queue.__index=Queue


function Queue.new(storage,http,auth)
 local self=setmetatable({storage=storage,http=http,auth=auth,debug=storage.debug,items={},nextSend=0,busy=false},Queue)
 self:load();return self
end
function Queue:load()
 self.debug:trace('Queue.load','Читаем очередь с диска')
 local data=self.storage:read(self.storage.queue) or ''
 for line in data:gmatch('[^\r\n]+') do local item=U.decode(line);if item and type(item.event_id)=='string' then if item._waiting then item._waiting=nil;item.status='interrupted' end;if item._lookup_until then item._lookup_until=nil;if item.invite_details then item.invite_details.level_lookup_status='interrupted' end end;self.items[#self.items+1]=item else self.debug:error('Queue.load','Некорректная строка очереди; файл сохранён для проверки');self.corrupt=true end end
end
function Queue:save()
 if self.corrupt then return false end
 local rows={}
 self.encoded=self.encoded or setmetatable({},{__mode='k'})
 for _,item in ipairs(self.items) do
  local line=self.encoded[item]
  if not line then
   line=json.encode(item)
   if not item._waiting and not item._lookup_until then self.encoded[item]=line end
  end
  rows[#rows+1]=line
 end
 return self.storage:write(self.storage.queue,table.concat(rows,'\n')..(#rows>0 and '\n' or ''))
end
function Queue:append(item)
 if not self.auth.ok or not self.auth.canLog then return end
 item._owner=self.auth.id;self.items[#self.items+1]=item
 self.dirty=true
end
function Queue:unownedCount()
 local n=0;for _,q in ipairs(self.items) do if q._owner==nil then n=n+1 end end;return n
end
function Queue:find()
 for i,q in ipairs(self.items) do if tostring(q._owner or '')==self.auth.id and not q._lookup_until and not q._waiting then return i,q end end
end
function Queue:flush()
 if not self.dirty or os.time()<(self.retrySave or 0) then return end
 if self:save() then self.dirty=nil
 else self.retrySave=os.time()+10;self.debug:error('Queue','Сохранение не удалось') end
end
function Queue:update()
 self:flush()
 if #self.items==0 then return end
 local a=self.auth;if not a.ok or not a.connected or not a.canLog or a.checking or self.busy or not self.http:idle() or os.time()<self.nextSend then return end
 local index,item=self:find();if not item then self.nextSend=os.time()+1;return end
 local body={};for k,v in pairs(item) do if k:sub(1,1)~='_' and k~='operation_id' then body[k]=v end end
 body.action=item._field and 'field_log' or item._level and 'invite_level' or 'event';self.busy=true;self.nextSend=os.time()+15;local token=a.token;local generation=a.generation
 self.http:request(token,body,function(code,data)
  self.busy=false;if generation==a.generation then a:observe(code,data) end
  if item._level and self.levelCallback then pcall(self.levelCallback,item,code,data) end
  if code>=200 and code<300 and data.success==true then table.remove(self.items,index);self.dirty=true;self.nextSend=0
  elseif code==400 or code==422 or (code==403 and (item._field or item._level or data.error=='family_access_denied' or data.error=='organization_access_denied')) then
   local f=io.open(self.storage.failed,'ab');if f then local ok=f:write(json.encode({event=item,error=data.error}),'\n');local closed=f:close();if ok and closed then table.remove(self.items,index);self.dirty=true end end
  end
 end)
end
return Queue
