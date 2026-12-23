local imgui=require 'mimgui'
local U=require 'JeffZamka.core.Util'
local D={}
local function btn(s,w) return imgui.Button(U.utf(s),imgui.ImVec2(w,30)) end
local function amount(x)
 return (string.format('%.0f',x):reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ',''))
end
local function rowAt(source,i)
 if type(source)~='table' or type(source.rows)~='table' then return end
 local r=source.rows[i]
 if type(r)=='table' and r.rank==i then return r end
end
local function stamp(r)
 if not r or not r.received_at then return '-' end
 if r.received_msk then return U.present(r.received_msk)..' МСК' end
 local s=U.present(r.received_at)
 return s:sub(1,10)..' '..s:sub(12,19)..' UTC'
end
function D.draw(w)
 local a=w.app.auth;local r=w.app.reference
 if not a.connected or not (a.roles.org or a.roles.leader or a.roles.accessAdmin) or not r then return end
 w:heading('Справочник Jefferson')
 local function show(s,c) w.theme:text(U.utf(s),c or 'text') end
 local function update(title,k,width)
  if btn(title,width) and not r.job and #r.queue==0 and not r.checking then
   w.refSource=k=='status' and 'db' or 'local'
   w.app:push('reference',k)
  end
 end
 update('Обновить слоты','slots',164)
 if a.roles.leader or a.roles.accessAdmin then imgui.SameLine();update('Обновить ЗП','salary',150) end
 imgui.SameLine();update('Проверить Telegram','status',184)
 show('После продажи обновляются слоты. Зарплаты обновляют вручную лидер и администратор БД.','muted')
 show('Обновление читает /lmenu и отправляет данные в БД. Проверка читает БД и проверяет бота.','muted')
 imgui.Spacing()
 for i,k in ipairs({'slots','salary'}) do
  show(i==1 and 'СЛОТЫ' or 'ЗАРПЛАТЫ','accent');imgui.SameLine(125)
  show(r.status[k] or 'Пока нет запроса',r.status[k] and 'text' or 'muted')
 end
 if r.note then show(r.note,'muted') end
 imgui.Spacing()
 local source=w.refSource or 'local'
 if w:tab('В игре','local',source,135) then w.refSource='local' end
 imgui.SameLine()
 if w:tab('В базе','db',source,135) then w.refSource='db';w.app:push('reference','status') end
 local data=r.localRows
 if source=='db' then
  data={}
  for k,item in pairs(r.remote) do if type(item.snapshot)=='table' then data[k]=item.snapshot end end
 end
 local slots,salary=data.slots,data.salary
 if not slots and not salary then
  show(source=='db' and 'Проверьте статус или запишите данные из игры.' or 'Нажмите «Обновить всё», чтобы получить данные из игры.','muted')
  return
 end
 if slots and slots.total then imgui.SameLine(325);show('Всего в организации   '..slots.total,'positive') end
 local function date(k)
  if source=='db' then return stamp(r.remote[k]) end
  return data[k] and data[k].time..' МСК' or '-'
 end
 show('Слоты   '..date('slots')..'     /     ЗП   '..date('salary'),'muted')
 imgui.Separator()
 local function col(x,text,c) imgui.SameLine(x);show(text,c) end
 show('Ранг','muted');col(247,'Занято / лимит','muted');col(413,'Свободно','muted');col(542,'Зарплата','muted')
 for i=1,10 do
  local s,y=rowAt(slots,i),rowAt(salary,i)
  if s or y then
   imgui.Separator()
   imgui.TextUnformatted('['..i..']  '..U.present((s or y).name))
   local used=s and tonumber(s.used)
   local cap=s and tonumber(s.limit)
   col(247,used and (used..' / '..(cap or '~')) or '-')
   if used and cap then
    local n=cap-used
    col(413,n<0 and ('Сверх   '..-n) or tostring(n),n>0 and 'positive' or 'negative')
   else col(413,used and 'Без лимита' or '-','muted') end
   col(542,y and tonumber(y.amount) and ('$ '..amount(y.amount)) or '-','accent')
  end
 end
 imgui.Separator()
 show('Две карточки в теме 49844. При обновлении меняется текст прежних сообщений.','muted')
end
return D
