-- Local aliases are checked only against coordinates measured by the inviter.
local U=require 'JeffZamka.core.Util'
local P={rows={}}
local keys={hospital=true,bank=true,casino=true,store=true,house=true,food=true,showroom=true,clothes=true}
local function say(s) sampAddChatMessage('[Jeff] '..s,0x80EFD5) end
local function distance(p,t)
 if type(t)~='table' or not keys[t.kind] or p.interior~=t.interior or p.world~=t.world
    or type(t.x)~='number' or type(t.y)~='number' or type(t.z)~='number' then return end
 local d=(p.x-t.x)^2+(p.y-t.y)^2
 if d<=40^2 and math.abs(p.z-t.z)<=8 then return d end
end
function P.closest(p)
 if p.position_source~='inviter_self' then return end
 local best,index
 for i,t in ipairs(P.rows) do
  local d=distance(p,t)
  if d and (not best or d<best) then best=d;index=i end
 end
 return index
end
function P.apply(p)
 local i=P.closest(p)
 if i then p.zone_key='JEFF_'..P.rows[i].kind:upper() end
end
function P.mark(app,kind)
 if not keys[kind] and kind~='remove' and kind~='here' then
  say('/jplace hospital | bank | casino | store | house | food | showroom | clothes')
  return say('/jplace here - проверить точку, /jplace remove - убрать')
 end
 local a=app.auth
 if not a.ok or not a.connected or not a.roles.family or not sampIsLocalPlayerSpawned() then return say('Нужны права семьи.') end
 local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if not ok then return end
 local p=require('JeffZamka.services.InviteDetails').location(id,sampGetPlayerNickname(id))
 if not p or p.position_source~='inviter_self' then return say('Нет координат.') end
 local i=P.closest(p)
 if kind=='here' then return say(string.format('%s | Инт. %s, мир %s | %.1f %.1f %.1f',i and P.rows[i].kind or 'Без метки',p.interior or '?',p.world or '?',p.x,p.y,p.z)) end
 if not i and kind=='remove' then return say('Здесь нет привязки.') end
 local out={}
 for j,t in ipairs(P.rows) do if i~=j then out[#out+1]=t end end
 if kind~='remove' then
  if #out>=200 then return say('Лимит локальных мест 200.') end
  out[#out+1]={x=p.x,y=p.y,z=p.z,interior=p.interior,world=p.world,kind=kind}
 end
 if app.storage:saveJson(P.path,{rows=out}) then
  P.rows=out;say(kind=='remove' and 'Метка удалена.' or 'Метка интерьера сохранена: '..kind..'. Радиус 40 м.')
 else say('Не удалось сохранить метку.') end
end
function P.register(app)
 P.path=app.storage.root..'places.json'
 local raw=app.storage:read(P.path)
 local old=U.decode(raw)
 if raw and (not old or type(old.rows)~='table') then error('places.json invalid') end
 P.rows=old and old.rows or {}
 sampRegisterChatCommand('jplace',function(arg)
  local ok,err=pcall(P.mark,app,U.trim(arg):lower())
  if not ok then app.debug:error('Places','Ошибка',err);say('Не удалось определить интерьер.') end
 end)
end
return P
