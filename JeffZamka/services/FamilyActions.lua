-- Only a matching success from the game can authorize a family announcement.
local U=require 'JeffZamka.core.Util'
local F={};F.__index=F
local function say(s) sampAddChatMessage('[Jeff] '..s,0x80EFD5) end
function F.new(app) return setmetatable({app=app},F) end
local function me()
 local ok,id=sampGetPlayerIdByCharHandle(PLAYER_PED)
 if ok then return sampGetPlayerNickname(id) end
end
function F:valid(t)
 local a=self.app.auth
 return a.ok and a.connected and a.roles.family and t.gen==a.generation and t.owner==a.id
  and sampGetGamestate()==3 and sampIsLocalPlayerSpawned() and t.me==me()
  and sampIsPlayerConnected(t.id) and sampGetPlayerNickname(t.id)==t.nick
end
function F:stop(reason)
 self.task=nil
 if reason then say(reason) end
end
function F:start(r)
 local a=self.app.auth
 if self.task or self.app.sales.job or self.app.sales.after or self.app.dialogs.job or
    sampIsChatInputActive() or sampIsDialogActive() then return say('Дождитесь завершения другой команды.') end
 if not a.roles.family or not a.connected or not a.ok or a.generation~=r.gen then return say('Нужны права семьи.') end
 local name=me()
 if not name or (a.gameNick or ''):lower()~=name:lower() then return say('Проверьте привязку игрового ника в /famdb.') end
 local t={owner=a.id,me=name,gen=r.gen,id=r.id,nick=r.nick,deadline=os.time()+12}
 if not self:valid(t) or t.nick==name or not t.nick:match('^[%w_]+$') then return say('Проверьте выбранного игрока.') end
 if r.key=='faminvite' then
  if sampSendChat('/faminvite '..t.id)==false then return say('Не удалось отправить приглашение.') end
  return say('Запрошено приглашение в семью для '..t.nick..'.')
 end
 local n=tonumber(r.arg)
 if r.key~='setfrank' or not n or n<1 or n>99 or n%1~=0 then return say('Проверьте номер ранга.') end
 t.rank=n;t.price=r.plan and r.plan.familyPrice;self.task=t
 if sampSendChat('/setfrank '..t.id..' '..n)==false then return self:stop('Команда не отправлена.') end
end
function F:onMessage(raw)
 local t=self.task
 if not t or t.ready or os.time()>=t.deadline then return end
 local line=U.clean(raw)
 if line:match('^%[Ошибка%]') then return self:stop('Выдача не подтверждена. Сообщение в семью отменено.') end
 local nick,n,title=line:match('^%[Family Rank%]%s+Вы изменили ранг игроку%s+([%w_]+)%s+на%s+%[(%d+)%]%s*(.-)%s*%(был:%s*%[%d+%].-%)%.?$')
 if not nick or nick:lower()~=t.nick:lower() or tonumber(n)~=t.rank then return end
 if not self:valid(t) then return self:stop() end
 title=U.trim(title)
 if #title>32 or not title:match('^[a-zA-ZА-Яа-яЁё%d ._%-]+$') then title='' end
 t.message='/fam '..t.nick..' получил ранг ['..t.rank..']'..(title~='' and ' '..title or '')..'.'
 t.ready=os.time()+1;t.deadline=t.ready+8
end
function F:update()
 local t=self.task
 if not t then return end
 if os.time()>=t.deadline or not self:valid(t) then
  return self:stop('Сообщение в /fam не отправлено. Сверьте результат в чате.')
 end
 if not t.ready or os.time()<t.ready or sampIsChatInputActive() or sampIsDialogActive()
  or self.app.dialogs.job or self.app.sales.job or (isPauseMenuActive and isPauseMenuActive()) then return end
 self.task=nil
 self.app.botSend=true
 local ok=sampSendChat(t.message)
 self.app.botSend=nil
 if ok==false then say('Не удалось отправить сообщение в /fam.') end
end
return F
