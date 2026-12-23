-- Only the family CEF view opened by our outstanding /fammenu.
-- Never modify the observed data or send another event inside the callback.
local M={}
local function readView(bs)
 local size=raknetBitStreamGetNumberOfBitsUsed(bs)
 if size<32 then return false end
 raknetBitStreamSetReadOffset(bs,0)
 if raknetBitStreamReadInt8(bs)%256~=220 then return false end
 local typ=raknetBitStreamReadInt8(bs)%256
 local n=raknetBitStreamReadInt16(bs)
 if typ<2 or n<1 or n>512 or 32+n*8>size then return false end
 local v=raknetBitStreamReadString(bs,n)
 if type(v)~='string' then return false end
 local name=v:match('onActiveViewChanged|([%a%d_]+)')
 if name and name:match('^Family') then return true end
 if name then return false,'other' end
end
function M.observe(j,id,bs)
 if id~=220 or not j or j.phase~='pay' or j.command or j.clicked or j.disabled then return end
 if type(raknetBitStreamGetReadOffset)~='function' or type(raknetBitStreamSetReadOffset)~='function' then return end
 local ok,offset=pcall(raknetBitStreamGetReadOffset,bs)
 if not ok or type(offset)~='number' then return end
 local done,open,reason=pcall(readView,bs)
 local restored=pcall(raknetBitStreamSetReadOffset,bs,offset)
 if not (done and restored) then return end
 if open then j.menuReady=true
 elseif reason=='other' and j.menuReady then j.menuReady=nil;j.disabled=true end
end
local function send(event)
 local bs=raknetNewBitStream()
 if not bs or bs==0 then return false end
 local ok,result=pcall(function()
  raknetBitStreamWriteInt8(bs,220)
  raknetBitStreamWriteInt8(bs,18)
  raknetBitStreamWriteInt16(bs,#event)
  raknetBitStreamWriteString(bs,event)
  raknetBitStreamWriteInt32(bs,0)
  return raknetSendBitStream(bs)
 end)
 raknetDeleteBitStream(bs)
 return ok and result~=false
end
function M.click(j)
 if j.phase~='pay' or j.clicked or not j.menuReady or j.disabled then return false end
 j.clicked=true;j.menuReady=nil
 local ok,result=pcall(send,'familyMenu.main.addMoney')
 if not (ok and result) then return false end
 pcall(send,'familyMenu.exit')
 return true
end
return M
