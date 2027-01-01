local I=require 'mimgui'
local U=require 'JeffZamka.core.Util'
local V={}
local profiles={{'org','Зам. организации'},{'family','Зам. семьи'},{'extra','Дополнения'},{'leader','Лидер'},{'accessAdmin','Админ БД'},{'admin','Админ / аудит'}}
function V.get(w)
 local s=w.settings;local id=tostring(w.app.auth.id or 'guest')
 if type(s.profiles)~='table' then s.profiles={} end
 if type(s.profiles[id])~='table' then s.profiles[id]={} end
 local p=s.profiles[id]
 if p.layoutVersion~=4 then p.layout=4;p.layoutVersion=4 end
 return p
end
local function has(w,k)
 local r=w.app.auth.roles or {}
 if k=='extra' then return r.org or r.family or r.leader or r.accessAdmin or r.admin end
 if k=='admin' then return r.admin and w.app.auth.permissions.access_audit end
 return r[k]
end
function V.show(w,k) return has(w,k) and V.get(w)[k]~=false end
local gates={places='family',people='leader accessAdmin',admin='admin',leader='leader',sales='org admin leader accessAdmin',
 receipt='org family admin leader accessAdmin',binder='org leader accessAdmin',reference='org leader accessAdmin',
 roster='org',offline='org',profile='org family leader accessAdmin admin',team='org family leader accessAdmin admin',
 journals='org family leader accessAdmin admin',report='org family admin leader accessAdmin',
 prices='org family leader accessAdmin',chat='extra',piar='extra',addons='extra'}
function V.visible(w,id)
 if id=='office' then return has(w,'org') or has(w,'family') or has(w,'leader') or has(w,'accessAdmin') end
 if id=='chat' and w.settings.chatOff then return false end
 if id=='leader' and not w.app.auth.permissions.leader_actions then return false end
 if id=='piar' and not (has(w,'org') or has(w,'family') or has(w,'leader')) then return false end
 if not gates[id] then return true end
 for k in gates[id]:gmatch('%a+') do if V.show(w,k) then return true end end
 return false
end
local function save(w)
 if w.app.storage and not w.app.storage:saveJson(w.app.storage.settings,w.settings) then w.profileNote=true end
end
function V.header(w)
 local s=V.get(w)
 if I.Button(U.utf('JEFF  '..(w.app.version or '15.6.12')..'  v'),I.ImVec2(148,29)) then w.profilesOpen=not w.profilesOpen end
 if w.profilesOpen then
  for _,p in ipairs(profiles) do
   if has(w,p[1]) then
    if I.Button(U.utf((s[p[1]]~=false and '[x] ' or '[ ] ')..p[2]),I.ImVec2(148,26)) then
     s[p[1]]=s[p[1]]==false;save(w)
     if not V.visible(w,w.page) then w.page='today' end
    end
   end
  end
  if w.profileNote then w.theme:text(U.utf('Не сохранено'),'warning') end
  I.Separator()
 end
end
function V.layout(w)
 local s=V.get(w)
 if I.Button(U.utf('Вид карточки  '..(s.layout or 4)..'  v')) then w.layoutOpen=not w.layoutOpen end
 if w.layoutOpen then
  for k,v in ipairs({'Обычный','Витрина','По темам','Компактный'}) do
   I.SameLine()
   if I.Button(U.utf(v)) then s.layout=k;save(w);w.layoutOpen=false end
  end
 end
 return s.layout or 4
end
return V
