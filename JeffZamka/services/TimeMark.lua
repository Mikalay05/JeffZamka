local U=require 'JeffZamka.core.Util'
local T={}
function T.schedule(app)
 local a=app.auth;local now=os.time()
 if a and a.ok and a.connected and (not app.timeSent or now-app.timeSent>=2) then
  app.timePending={untilTime=now+7,gen=a.generation}
 end
end
function T.observe(app,msg)
 if not app.auth or not app.auth.ok or type(msg)~='string' then return end
 local s=U.clean(msg)
 if s:match('^%[Информация%]%s+[%w_]+%s+принял ваше предложение вступить к вам в организацию%.?$') then return T.schedule(app) end
 local nick,id,body=s:match('^%[Семья %(Новости%)%]%s+([%w_]+)%[(%d+)%]:%s+(.+)$')
 if nick then
  if not (body:match('^Пополнил склад семьи на%s+:CASH:[%d%., ]+!?$') or body:match('^пригласил в семью нового члена:%s+[%w_]+%[%d+%]')) then return end
 else
  nick,id=s:match('^Приветствуем нового члена нашей организации%s+[%w_]+,%s*которого пригласил:%s*([%w_]+)%[(%d+)%]')
 end
 if not nick then return end
 local ok,myId=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if ok and myId==tonumber(id) and sampGetPlayerNickname(myId)==nick then T.schedule(app) end
end
function T.tick(app)
 local p=app.timePending
 if p.gen~=app.auth.generation or not app.auth.connected or os.time()>p.untilTime then app.timePending=nil;return end
 if app.ledger and app.ledger.shots and app.ledger.shots[1] and not app.ledger.shots[1].file then return end
 if sampIsDialogActive() or sampIsChatInputActive() or not sampIsLocalPlayerSpawned() or (isPauseMenuActive and isPauseMenuActive())
  or (app.sales and app.sales.job) or (app.dialogs and app.dialogs.job) then return end
 app.timePending=nil;app.timeSent=os.time();sampSendChat('/time')
end
return T
