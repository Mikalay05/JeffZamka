-- Single game instance. Never intercept other scripts or packets.
local N={}
function N.reset(app) N.app=app;N.messages={} end
function N.mode()
 return N.app and N.app.window.settings.alertStyle or 'overlay'
end
function N.say(s,important)
 local app=N.app
 if not app or N.mode()=='chat' and not important then return sampAddChatMessage('[Jeff] '..s,0x80EFD5) end
 if not important and N.mode()=='quiet' then return end
 local list=N.messages
 if list[1] and list[1].s==s and list[1].expires>os.time() then return end
 table.insert(list,1,{s=s,expires=os.time()+8,important=important})
 list[4]=nil
end
function N.visible()
 local a=N.app
 return a and a.auth.ok and a.auth.connected and not a.window.open[0] and not a.window.panel.open[0] and
  N.messages[1]~=nil and N.messages[1].expires>os.time()
end
function N.draw()
 local i=require 'mimgui'
 local u=require 'JeffZamka.core.Util'
 local f=i.WindowFlags
 local x,y=getScreenResolution()
 local h=30
 for _,v in ipairs(N.messages) do if os.time()<v.expires then h=h+22*math.ceil(#v.s/52) end end
 i.SetNextWindowPos(i.ImVec2(math.max(0,x-492),math.max(0,y-h-134)),i.Cond.Always)
 i.SetNextWindowSize(i.ImVec2(math.min(476,x-8),h+12),i.Cond.Always)
 local theme=N.app.window.theme
 local pushed=theme:push()
 local show=i.Begin('##JeffFeed',nil,f.NoTitleBar+f.NoResize+f.NoMove+f.NoInputs+f.NoSavedSettings+f.NoFocusOnAppearing)
 if show then pcall(function()
  theme:text('JEFFERSON    /    '..os.date('%H:%M'),'accent')
  for _,v in ipairs(N.messages) do if os.time()<v.expires then
   for k=1,#v.s,52 do theme:text(u.utf(v.s:sub(k,k+51)),v.important and 'warning' or 'text') end
  end end
 end) end
 i.End();theme:pop(pushed)
end
return N
