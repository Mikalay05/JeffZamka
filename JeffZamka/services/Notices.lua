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
-- Prefer the draw list. Older mimgui builds can draw in a borderless transparent layer.
function N.backdrop(i,alpha)
 local n=0
 if i.PushStyleColor and i.PopStyleColor and i.Col and i.ImVec4 then
  if i.Col.WindowBg~=nil then i.PushStyleColor(i.Col.WindowBg,i.ImVec4(.04,.07,.11,alpha));n=n+1 end
  if i.Col.Border~=nil then i.PushStyleColor(i.Col.Border,i.ImVec4(0,0,0,0));n=n+1 end
 elseif i.SetNextWindowBgAlpha then i.SetNextWindowBgAlpha(alpha) end
 return n
end
function N.draw()
 local i=require 'mimgui'
 local u=require 'JeffZamka.core.Util'
 local f=i.WindowFlags
 local x,y=getScreenResolution()
 local width=math.min(495,x-28)
 local function size(s) return i.CalcTextSize and i.CalcTextSize(u.utf(s)).x or #s*8 end
 local lines={}
 for idx=#N.messages,1,-1 do
  local v=N.messages[idx]
  if os.time()<v.expires then
   local s=v.s:gsub('%s+',' ')
   while s~='' do
    local k=math.min(92,#s)
    while k>1 and size(s:sub(1,k))>width-12 do k=k-1 end
    if k<#s then k=s:sub(1,k):match('.*()%s') or k end
    local line=s:sub(1,k);s=s:sub(k+1)
    lines[#lines+1]={s=u.utf(line),x=x-20-size(line),warn=v.important}
   end
  end
 end
 local step=(i.GetTextLineHeight and i.GetTextLineHeight() or 16)+5
 local h=#lines*step
 local w=N.app.window
 local margin=28
 if require('JeffZamka.services.DailyGoal').visible(w) then margin=w.app.activity.congrats and 208 or 124 end
 local top=math.max(4,y-h-margin)
 local list=i.GetForegroundDrawList or i.GetOverlayDrawList
 if list and pcall(function()
  local dl=list()
  for k,v in ipairs(lines) do
   local ty=top+(k-1)*step
   dl:AddText(i.ImVec2(v.x+1,ty+1),0xF0000000,v.s)
   dl:AddText(i.ImVec2(v.x,ty),v.warn and 0xFF67D8FF or 0xFFFFFFFF,v.s)
  end
 end) then return end
 i.SetNextWindowPos(i.ImVec2(x-width-16,top),i.Cond.Always)
 i.SetNextWindowSize(i.ImVec2(width,h+18),i.Cond.Always)
 local n=N.backdrop(i,0)
 local show=i.Begin('##JeffFeed',nil,f.NoTitleBar+f.NoResize+f.NoMove+f.NoInputs+f.NoSavedSettings+f.NoFocusOnAppearing+(f.NoBackground or 0)+(f.NoScrollbar or 0))
 if show then pcall(function()
  for _,v in ipairs(lines) do
   if i.SetCursorPosX then i.SetCursorPosX(math.max(4,v.x-(x-width-16)-6)) end
   w.theme:text(v.s,'text',v.warn and '#FFDD77' or '#FFFFFF')
  end
 end) end
 i.End();if n>0 then i.PopStyleColor(n) end
end
return N
