local VERSION='15.1.0'
local DEFAULT_REPO='Mikalay05/JeffZamka'
script_name('Jeff Zamka V'..VERSION)
script_author('Jeff')
script_version(VERSION)
local root=getWorkingDirectory()
package.path=root..'\\?.lua;'..root..'\\?\\init.lua;'..package.path
local disk=require('JeffZamka.core.UpdateDisk').new(root)
local function start()
 local Application=require 'JeffZamka.core.Application'
 local app=Application.new()
 app.version=VERSION;app.defaultRepo=DEFAULT_REPO;app.updateDisk=disk
 assert(app:initialize(),'initialization failed')
 return app
end
function main()
 while not isSampAvailable() do wait(100) end
 local mode=disk:boot()
 if mode=='restored' then
  sampAddChatMessage('[Jeff] Прерванная установка отменена. Возвращаю предыдущую версию.',0xFFAB57)
  thisScript():reload();return
 end
 local ok,app=pcall(start)
 if mode=='trial' and (not ok or not disk:accept()) then
  print('[Jeff] Update failed at startup. Restoring backup.')
  disk:rollback()
  sampAddChatMessage('[Jeff] Запуск обновления не удался. Восстановлена прежняя версия.',0xFFAB57)
  thisScript():reload();return
 end
 if not ok then error(app) end
 if mode=='trial' then sampAddChatMessage('[Jeff] Обновлено до '..VERSION..'.',0x80EFD5) end
 addEventHandler('onScriptTerminate',function(script)
  if script~=thisScript() then return end
  if app.activity then pcall(app.activity.save,app.activity) end
  if app.queue then pcall(app.queue.flush,app.queue) end
  if app.ledger then pcall(app.ledger.flush,app.ledger) end
 end)
 while true do
  wait(50)
  if app.reload and app.http:idle() then thisScript():reload();return end
  local good,err=pcall(app.update,app)
  if not good then app.debug:error('main','Ошибка',err);wait(500) end
 end
end
