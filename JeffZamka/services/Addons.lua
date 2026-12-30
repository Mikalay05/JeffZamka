-- Only packaged, known modules. No network loader, external installers or dynamic source.
local A={}
function A.open(app)
 local result={}
 for key,path in pairs({chat='JeffZamka.services.AddonChat',piar='JeffZamka.services.AddonPiar'}) do
  local ok,m=pcall(require,path)
  if ok and type(m)=='table' and type(m.open)=='function' then
   local success,v=pcall(m.open,app);if success then result[key]=v end
  end
 end
 return result
end
function A.draw(w)
 local I=require 'mimgui';local U=require 'JeffZamka.core.Util';local V=require 'JeffZamka.ui.Views'
 w:heading('Дополнения')
 for _,k in ipairs({'chat','piar'}) do
  local v=w.app.desk.addons[k]
  if v and (V.visible(w,k) or (k=='chat' and V.show(w,'extra'))) then
   w.theme:text(U.utf(v.name),'accent')
   I.TextUnformatted(U.utf(v.about))
   if k=='chat' then
    if I.Button(U.utf(w.settings.chatOff and 'Включить чат' or 'Выключить чат'),I.ImVec2(156,28)) then w.app.desk:push('prefs',{key='off'}) end
    if not w.settings.chatOff then I.SameLine() end
   end
   if V.visible(w,k) and I.Button(U.utf('Открыть##mod'..k),I.ImVec2(156,28)) then w.page=k end
   I.Separator()
  end
 end
end
return A
