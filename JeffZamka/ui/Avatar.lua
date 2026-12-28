local I=require 'mimgui'
local A={}
function A.draw(userId)
 -- Future textures are indexed by userId. Keep a fixed footprint in the row.
 if not I.GetWindowDrawList or not I.GetCursorScreenPos or not I.Dummy then return end
 pcall(function()
  local p=I.GetCursorScreenPos();local c=I.ImVec2(p.x+12,p.y+12)
  local dl=I.GetWindowDrawList()
  dl:AddCircleFilled(c,11,0x503B3452,24)
  dl:AddCircle(c,11,0xBFD5B2AE,24,1.25)
  I.Dummy(I.ImVec2(24,24));I.SameLine()
 end)
end
return A
