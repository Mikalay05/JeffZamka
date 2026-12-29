local imgui=require 'mimgui'
local U=require 'JeffZamka.core.Util'
local D={}
local function btn(s,w) return imgui.Button(U.utf(s),imgui.ImVec2(w,30)) end
local function amount(x)
 return (string.format('%.0f',x):reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ',''))
end
local rowAt=require('JeffZamka.services.Binder').rowAt
local function stamp(r)
 if not r then return '-' end
 if U.present(r.received_msk)~='' then return U.present(r.received_msk)..' МСК' end
 if U.present(r.received_at)=='' then return '-' end
 local s=U.present(r.received_at)
 return s:sub(1,10)..' '..s:sub(12,19)..' UTC'
end
function D.draw(w)
 local a=w.app.auth;local r=w.app.reference
 if not a.connected or not (a.roles.org or a.roles.leader or a.roles.accessAdmin) or not r then return end
 local desk=w.app.desk
 local b=desk and desk.binder or {}
 w:heading('Справочник Jefferson')
 local function show(s,c) w.theme:text(U.utf(s),c or 'text') end
 local function update(title,k,width)
  if btn(title,width) and not r.job and #r.queue==0 and not r.checking then
   if k=='status' then w.refSource='db' end
   w.app:push('reference',k)
  end
 end
 if btn('Загрузить из БД',150) then
  w.refSource='db'
  if desk and desk.binder and not b.busy then desk:push('sync') end
 end
 imgui.SameLine();update('Записать слоты','slots',145)
 if a.roles.leader or a.roles.accessAdmin then imgui.SameLine();update('Записать ЗП','salary',126) end
 imgui.SameLine();update('Проверить Telegram','status',171)
 show('Последние сведения загружаются из БД при входе и каждые 5 минут.','muted')
 show('Кнопки записи читают /lmenu и передают данные на сервер. ЗП меняют лидер и админ БД.','muted')
 if b.busy then show('Загружаю справочник из БД...','accent')
 elseif b.failed then show(b.failed..(b.data and '   Показаны предыдущие данные.' or ''),'warning') end
 imgui.Spacing()
 if r.status.slots then show('Слоты   '..r.status.slots) end
 if r.status.salary then show('Зарплаты   '..r.status.salary) end
 if r.note then show(r.note,'muted') end
 local source=w.refSource or 'db'
 if w:tab('В базе','db',source,135) then w.refSource='db';source='db' end
 imgui.SameLine()
 if w:tab('В игре','local',source,135) then w.refSource='local';source='local' end
 local data=r.localRows
 if source=='db' then
  data={}
  for k,item in pairs(r.remote) do if type(item.snapshot)=='table' then data[k]=item.snapshot end end
 end
 local slots,salary=data.slots,data.salary
 if not slots and not salary then
  if source=='local' then show('Данные из игры появятся после ручного чтения /lmenu.','muted')
  elseif not b.busy and not b.failed then
   show(b.data and 'В БД пока нет записей. Используйте кнопки записи из игры.' or 'Ожидаю загрузки из БД...','muted')
  end
  return
 end
 if slots and tonumber(slots.total) then imgui.SameLine(325);show('Всего в организации   '..slots.total,'positive') end
 local function date(k)
  if source=='db' then return stamp(r.remote[k]) end
  return data[k] and data[k].time..' МСК' or '-'
 end
 show('Слоты   '..date('slots')..'     /     ЗП   '..date('salary'),'muted')
 if source=='db' and not slots then show('В БД нет слотов. Нажмите «Записать слоты», чтобы отправить их из игры.','warning') end
 if source=='db' and not salary then show('В БД нет зарплат. Записать их может лидер или администратор БД.','warning') end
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
