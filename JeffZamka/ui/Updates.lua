local I=require 'mimgui'
local ffi=require 'ffi'
local U=require 'JeffZamka.core.Util'
local R=require 'JeffZamka.services.GitRelease'
local M={}
local function line(w,s,c) w.theme:text(U.utf(s),c or 'text') end
local function button(s,x)
 return I.Button(U.utf(s),I.ImVec2(x,32))
end
function M.draw(w,compact)
 local app=w.app
 local c=app.updates
 w:heading('Обновления   /   GitHub')
 if not c then return end
 line(w,'Установлена версия   '..app.version,'positive')
 I.Spacing()
 line(w,'Публичный репозиторий   /   владелец или организация и название')
 if not w.repoField then
  w.repoField=I.new.char[220]()
  ffi.copy(w.repoField,c.repo,#c.repo)
 end
 local working=c.job or c.ready or c.blocked
 if working then line(w,c.repo,'accent')
 else
  I.PushItemWidth(510)
  I.InputText('##github_project',w.repoField,ffi.sizeof(w.repoField))
  I.PopItemWidth()
 end
 local raw=ffi.string(w.repoField,ffi.sizeof(w.repoField)):match('^[^%z]*')
 local repo=R.repository(raw)
 line(w,'Пример   owner/JeffZamka   или   https://github.com/owner/JeffZamka','muted')
 line(w,'Указывайте только доверенный проект. Его код будет запущен в игре.','warning')
 I.Spacing()
 local function push(k)
  app:push('clientUpdate',{action=k,repo=raw,gen=app.auth.generation,hash=c.release and c.release.hash})
 end
 if not app.auth.connected then return line(w,'Требуется подключение.','warning') end
 if not working then
  if button('Сохранить адрес',172) then push('save') end
  I.SameLine()
  if button('Проверить обновления',206) then push('check') end
 end
 local r=c.release
 if r and repo==r.repo and not working then
  if button('Обновить до '..r.version,223) then push('install') end
 end
 I.Spacing();I.Separator();I.Spacing()
 if r and repo==r.repo then
  line(w,r.name..'    /    '..math.ceil(r.size/1024)..' КБ','accent')
  line(w,'SHA-256   '..r.hash,'muted')
 end
 if not working and repo~=c.repo and c.repo~='' then line(w,'Для смены источника проверьте новый адрес.','warning') end
 line(w,c.status,r and 'positive' or 'text')
 I.Spacing()
 if compact then return end
 line(w,'После установки перезапустится только Jeff Zamka.','muted')
 line(w,'Настройки, очереди, личные фразы и снимки останутся на месте.','muted')
 line(w,'Копия прежних файлов сохраняется в JeffZamka/updates.','muted')
end
return M
