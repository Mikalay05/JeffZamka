local U=require 'JeffZamka.core.Util'
local Auth={};Auth.__index=Auth
function Auth.new(storage,http)
 return setmetatable({storage=storage,http=http,debug=storage.debug,token='',initial=storage:loadToken(),name='',permissions={},roles={},ok=false,connected=false,canLog=false,checking=false,nextCheck=0,generation=0,status='Введите токен'},Auth)
end
function Auth:allows(id) return self.ok and self.connected and self.permissions[id]==true end
function Auth:observe(code,data,context)
 if code==401 or (code==403 and data.error=='no_permissions') then
  self.ok=false;self.connected=false;self.permissions={};self.roles={};self.initial='';self.token='';self.canLog=false;self.generation=self.generation+1;self.status='Токен отозван или права сняты. Запросите доступ.'
 elseif code==503 and self.ok and self.connected then
  -- No permission change is implied by a failed API worker. All calls still require the server token.
  self.status='HTTP 503 / '..U.present(data.error)..' / подробности в настройках'
 elseif (code==0 or code>=500) and context=='journal' then
  -- Ошибка отдельного отчёта не отменяет ранее подтверждённую сессию.
  -- Каждая следующая операция всё равно проходит серверную проверку токена.
  self.debug:error('Auth.observe','Ошибка журнала; сессия сохранена',tostring(code)..' '..U.present(data.error))
  self.status='Ошибка запроса журнала. Можно повторить поиск.'
 elseif code==0 or code>=500 then self.connected=false;self.status='Нет связи с сервером'
 elseif code>=200 and code<300 then self.connected=true;self.status='Подключено' end
end
function Auth:accept(token,data)
 local ok,clock=pcall(require,'JeffZamka.services.ActivityClock')
 if ok and tonumber(data.server_epoch) then
  self.clockBase=tonumber(data.server_epoch)-clock.now()
  U.serverTime=function() return self.clockBase+clock.now() end
 end
 local id=tostring(data.user_id);local previous=self.permissions;local permissions={}
 for _,j in ipairs(data.journals) do permissions[j]=true end
 local changed=self.id~=id or self.token~=token or self.gameNick~=U.present(data.game_nick) or self.roles.org~=(data.roles or {}).org or self.roles.family~=(data.roles or {}).family or self.roles.leader~=(data.roles or {}).leader
 for _,role in ipairs({'admin','accessAdmin','salary','tracking','trackRev'}) do
  if self.roles[role]~=(data.roles or {})[role] then changed=true end
 end
 for j in pairs(previous) do if not permissions[j] then changed=true end end
 for j in pairs(permissions) do if not previous[j] then changed=true end end
 if changed then self.generation=self.generation+1 end
 self.gameNick=U.present(data.game_nick);self.id=id;self.token=token;self.name=data.user_name;self.permissions=permissions;self.roles=data.roles or {};self.canLog=data.can_log==true
 self.ok=true;self.connected=true;self.status='Подключено'
 if self.storage:loadToken()~=token and not self.storage:saveToken(token) then self.status='Подключено, токен не сохранён' end
end
function Auth:login(token,renew)
 self.debug:trace('Auth.login','Проверка токена (без вывода секрета)')
 if self.checking then return end;token=U.trim(token)
 if #token<32 or #token>256 then self.status='Некорректная длина токена';return end
 if not renew or not self.session or self.token~=token then self.session=U.uuid() end
 self.checking=true;self.status='Проверка соединения...'
 self.http:request(token,{action='ping',version=self.version,session=self.session},function(code,data)
  self.checking=false;self.nextCheck=os.time()+60
  if code==200 and data.success==true and type(data.journals)=='table' and type(data.user_name)=='string' and U.present(data.user_id)~='' then self:accept(token,data)
  else
   if token==self.token or not self.ok then self:observe(code,data) end
   self.status='Проверка не прошла: HTTP '..code..' '..U.present(data.error)
  end
 end)
end
function Auth:update()
 if self.checking or not self.http:idle() or os.time()<self.nextCheck then return end
 local token=self.ok and self.token or self.initial
 self.nextCheck=os.time()+60;if token~='' then self:login(token,true) end
end
return Auth
