local R=require 'JeffZamka.services.GitRelease'
local U=require 'JeffZamka.core.Util'
local C={};C.__index=C
local messages={
 current='У вас уже актуальная версия.',
 tag='У выпуска должен быть тег вида v15.0.6.',
 metadata='Нет подходящего стабильного релиза.',
 source='Источник файла не совпадает с указанным репозиторием.',
 digest='GitHub не вернул SHA-256. Установка отменена.',
 asset='Не найден клиентский ZIP с номером версии. Проверьте Assets.',
 size='Размер ZIP за пределами лимита в 4 МБ.',
 package='Неверная сборка. Нужен клиентский ZIP без сжатия с полным набором модулей.',
 prepare='Не удалось сохранить резервную копию. Проверьте права и место на диске.',
 rolled_back='Не удалось заменить файлы. Прежняя версия восстановлена.',
 recovery='Не закрывайте файлы вручную. Проверьте доступ к папке и перезапустите игру для восстановления.',
 [-1]='Нет соединения с GitHub. Проверьте сеть и системное время Windows.',
 [-2]='Размер ответа не совпал с ожидаемым.',
 [-3]='SHA-256 не совпал. Установка отменена.',
 [404]='Репозиторий или релиз не найден. Проверьте адрес и публичный доступ.',
 [403]='GitHub ограничил доступ или число запросов. Повторите позже.',
 [429]='Лимит GitHub. Повторите проверку позже.',
}
local function say(s) sampAddChatMessage('[Jeff] '..s,0x80EFD5) end
function C.new(app)
 local path=app.storage.root..'github_repo.txt'
 local repo=R.repository(app.storage:read(path)) or R.repository(app.defaultRepo) or ''
 return setmetatable({app=app,path=path,repo=repo,status='Проверка и установка только по кнопке.'},C)
end
function C:fail(code)
 self.ready=nil;self.job=nil
 self.status=messages[code] or ('Не удалось выполнить запрос. Код '..tostring(code))
 if code=='recovery' then self.blocked=true end
 if not self.app.window.open[0] then say(self.status) end
end
function C:busy()
 local a=self.app
 local d=a.logger.details
 return (a.desk and (a.desk.reports.export or a.desk.binder.pending or a.desk.binder.job or a.desk.binder.form))
  or (a.access and (a.access.busy or a.access.lookup or a.access.form)) or a.sales.job or a.sales.after or a.sales.watching or a.ledger.busy or a.ledger.shots[1]
  or a.dialogs.job or a.family.task or d.pending or (d.waiting and d.waiting[1])
  or a.reference.job or a.reference.checking or a.reference.queue[1] or a.window.panel.open[0]
  or a.window.panel.deferred or a.reload or (a.piar and (next(a.piar.running) or a.piar.number or (a.piar.sync and a.piar.sync.busy)))
  or a.window.piarEdit and a.window.piarEdit.ad
  or not isSampAvailable() or sampGetGamestate()~=3 or sampIsDialogActive()
end
function C:launch(release)
 local repo=self.repo
 local function start()
  local spawn=require('effil').thread(R.fetch)
  if release then return spawn('github.com',release.path,release.size,release.hash) end
  return spawn('api.github.com','/repos/'..repo..'/releases/latest',1048576,'')
 end
 local ok,worker=pcall(start)
 if not ok or not worker then return self:fail(-1) end
 self.job={worker=worker,release=release,started=os.time(),gen=self.app.auth.generation}
 self.status=release and 'Загрузка архива и проверка SHA-256...' or 'Запрашиваю последний релиз GitHub...'
end
function C:command(x)
 local a=self.app.auth
 if self.blocked or self.job or self.ready or not a.ok or not a.connected or x.gen~=a.generation then return end
 local repo=R.repository(x.repo)
 if x.action=='save' or x.action=='check' then
  self.release=nil
  if not repo then self.status='Укажите владельца и проект, например owner/JeffZamka.';return end
  if not self.app.storage:write(self.path,repo) then self.status='Не удалось сохранить адрес.';return end
  self.repo=repo
  if x.action=='save' then self.status='Адрес сохранён. Для проверки нажмите «Проверить обновления».';return end
  self:launch()
 elseif x.action=='install' then
  local r=self.release
  if not r or not repo or repo~=r.repo or x.hash~=r.hash or os.time()-r.checked>1800 then
   self.release=nil;self.status='Сначала проверьте текущий адрес и версию.';return
  end
  if self:busy() then self.status='Завершите операции и редактирование, остановите автопиар.';return end
  self:launch(r)
 end
end
function C:result(j,code,raw)
 self.job=nil
 if code~=200 then return self:fail(code) end
 if not j.release then
  local r,why=R.latest(self.repo,U.decode(raw),self.app.version)
  self.release=r
  if not r then return self:fail(why) end
  r.checked=os.time()
  self.status='Доступна версия '..r.version..'. Для установки нажмите «Обновить».'
  return
 end
 local r=j.release
 if r~=self.release or r.repo~=self.repo or #raw~=r.size then return self:fail(-2) end
 local files,why=require('JeffZamka.services.UpdatePackage').read(raw,r.version)
 if not files then return self:fail(why) end
 self.ready={files=files,gen=j.gen,untilTime=os.time()+12}
 self.status='Проверка пройдена. Жду завершения текущих запросов...'
end
function C:apply(item)
 local app=self.app
 if self:busy() or os.time()>item.untilTime then
  self.ready=nil;self.status='Игра занята. Завершите операции и нажмите «Обновить» ещё раз.';return
 end
 if not app.http:idle() or #app.intents>0 then return end
 self.ready=nil
 app.ledger:flush();app.queue:flush()
 if app.ledger.dirty or app.queue.dirty or (app.activity and not app.activity:save()) then
  self.status='Не удалось сохранить локальные данные. Установка отменена.';return
 end
 local ok,why=app.updateDisk:install(item.files,app.version)
 if not ok then return self:fail(why) end
 self.status='Установлено. Перезагружаю Jeff Zamka...'
 self.blocked=true;app.reload=true;app.justUpdated=true
end
function C:update()
 local j=self.job
 local current=j or self.ready
 if not current then return end
 local a=self.app.auth
 if not a.ok or not a.connected or current.gen~=a.generation or j and os.time()-j.started>65 then
  if j then pcall(function() j.worker:cancel(0) end) end
  self.job=nil;self.ready=nil;self.status='Запрос остановлен. Повторите после подключения.';return
 end
 if self.ready then return self:apply(self.ready) end
 local ok,state=pcall(function() return j.worker:status() end)
 if not ok or state=='failed' or state=='canceled' or state=='cancelled' then return self:fail(-1) end
 if state=='completed' then
  local got,code,data=pcall(function() return j.worker:get(0) end)
  if not got or type(data)~='string' then return self:fail(-1) end
  self:result(j,code,data)
 end
end
return C
