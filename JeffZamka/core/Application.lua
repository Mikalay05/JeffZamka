-- JEFF_MODULES_V2
local Storage=require 'JeffZamka.core.Storage'
local Http=require 'JeffZamka.services.Http'
local Auth=require 'JeffZamka.services.Auth'
local Queue=require 'JeffZamka.services.Queue'
local EventLogger=require 'JeffZamka.services.EventLogger'
local Journals=require 'JeffZamka.services.Journals'
local Window=require 'JeffZamka.ui.Window'
local sampev=require 'samp.events'
local FamilyMenu=require 'JeffZamka.services.FamilyMenu'
local Application={};Application.__index=Application
function Application.new() return setmetatable({intents={}},Application) end
function Application:initialize()
 self.storage=Storage.new();local ok,err=self.storage:initialize();if not ok then print('[JEFF] Storage: '..tostring(err));return false end
 self.debug=self.storage.debug;self.debug:trace('Application.initialize','Запуск пассивного логгера и журналов V13')
 math.randomseed(os.time()+math.floor(os.clock()*1000000))
 self.http=Http.new(self.storage);self.auth=Auth.new(self.storage,self.http);self.auth.version=self.version;self.queue=Queue.new(self.storage,self.http,self.auth)
 self.logger=EventLogger.new(self.queue,self.debug);self.journals=Journals.new(self.auth,self.http,self.debug);self.window=Window.new(self)
 local loaded,obj=pcall(function() return require('JeffZamka.services.Activity').new(self) end)
 if loaded then self.activity=obj else self.debug:error('Activity.new','Ошибка',obj) end
 self.dialogs=require('JeffZamka.services.OrgDialogs').new(self.auth,self.logger.details)
 self.ledger=require('JeffZamka.services.Ledger').new(self)
 self.sales=require('JeffZamka.services.Sales').new(self);self.dialogs.sales=self.sales
 self.family=require('JeffZamka.services.FamilyActions').new(self)
 local good,service=pcall(function() return require('JeffZamka.services.AutoPiar').new(self) end)
 if good then self.piar=service;service.sync=require('JeffZamka.services.PiarSync').new(service) else self.debug:error('Piar.new','Ошибка',service) end
 self.desk=require('JeffZamka.services.Desk').new(self)
 self.access=require('JeffZamka.services.Access').new(self)
 self.updates=require('JeffZamka.services.ClientUpdates').new(self)
 self.generation=self.auth.generation;self:registerEvents();self:registerCommands();self.window:register();return true
end
function Application:registerEvents()
 self.debug:trace('Application.registerEvents','Один обработчик системных сообщений')
 addEventHandler('onSendPacket',function(id,bs)
  if id==220 and self.sales.job then FamilyMenu.observe(self.sales.job,id,bs) end
 end)
 self.desk:register(sampev)
 sampev.onServerMessage=function(color,text)
  pcall(require('JeffZamka.services.TimeMark').observe,self,text)
  local deskOk,deskWhy=pcall(self.desk.observe,self.desk,text)
  if deskOk and deskWhy==false then return false end
  if not deskOk then self.debug:error('Desk.message','Ошибка разбора события',deskWhy) end
  if self.access and self.access.lookup then pcall(self.access.onMessage,self.access,text) end
  if self.piar and self.piar.number then pcall(self.piar.message,self.piar,text) end
  local panel=self.window.panel
  if panel.open[0] and panel.probe.level then
   local ok,matched=pcall(panel.probe.message,panel.probe,text)
   if ok and matched then return false end
   if not ok then panel.probe:drop();self.debug:error('Card.level','Ошибка',matched) end
  end
  if self.family and self.family.task then
   local ok,err=pcall(self.family.onMessage,self.family,text)
   if not ok then self.family:stop();self.debug:error('Family.message','Ошибка',err) end
  end
  if self.sales.job or self.sales.watching then
   local ok,err=pcall(self.sales.onMessage,self.sales,text)
   if not ok then self.sales:stop();self.debug:error('Sales.chat','Ошибка',err) end
  end
  if self.activity then
   local ok,err=pcall(self.activity.onMessage,self.activity,text)
   if not ok then self.debug:error('Activity.onMessage','Ошибка',err) end
  end
  local ok,err=pcall(self.logger.onMessage,self.logger,color,text);if not ok then self.debug:error('EventLogger.onMessage','Ошибка',err) end
  if deskOk and self.auth.ok and self.auth.connected and self.desk.chat:suppress(text) then return false end
 end
 sampev.onSendDialogResponse=function(id,button,index)
  return self.sales:response(id,button,index)
 end
 sampev.onShowDialog=function(id,style,title,b1,b2,text)
  local parser=require 'JeffZamka.services.OrgParser'
  parser.trace('open','окно=%s стиль=%s байт=%s',tostring(id),tostring(style),tostring(#(text or '')))
  if self.desk.call then
   local ok,result=pcall(self.desk.phoneDialog,self.desk,id,style,title,b1,b2,text)
   if not ok then
    self.desk:endCall('Ошибка чтения телефонной книги.')
    self.debug:error('Desk.phone','Проверка телефонной книги',result)
   elseif result==false then return false end
  end
  local offline=self.desk.offline
  if offline and offline.batch and offline.batch.running then
   local ok,result=pcall(offline.dismissDialog,offline,id,style,title,b1,b2,text)
   if not ok then
    offline:cancel('Ошибка проверки окна')
    self.debug:error('Offline.dismiss','Проверка увольнения',result)
   elseif result==false then return false end
  end
  if self.reference and self.reference.observe then
   local ok,err=pcall(self.reference.observe,self.reference,style,title,text)
   if not ok then self.debug:error('Reference.observe','Ошибка чтения',err) end
  end
  -- A new dialog replaces the previous one, including a timed-out confirmation.
  self.sales.confirmation=nil
  if self.sales:selfOffer(title,text) then return false end
  if self.desk.chat.pay then
   local ok,res=pcall(self.desk.chat.dialog,self.desk.chat,id,b1,text,b2,title,style)
   if not ok then self.desk.chat.pay=nil;self.debug:error('Chat.dialog','Ошибка',res)
   elseif res==false then return false end
  end
  if self.piar and self.piar.vr then
   local ok,res=pcall(self.piar.dialog,self.piar,id,b1,text,b2,title,style)
   if not ok then self.piar.vr=nil;self.debug:error('AutoPiar.dialog','Ошибка',res)
   elseif res==false then return false end
  end
  if self.sales.job then
   local good,result=pcall(self.sales.onDialog,self.sales,id,style,title,text)
   if not good then self.sales:stop();self.debug:error('Sales.dialog','Ошибка',result)
   elseif result==false then return false end
   return
  end
  local good,result=pcall(self.dialogs.onDialog,self.dialogs,id,style,title,text)
  if not good then
   local j=self.dialogs.job;if j and j.probe then j.probe:stopScan(j,'error') end
   self.dialogs:stop();self.debug:error('OrgDialogs','Ошибка',result)
  elseif result==false then return false end
  local ok,err=pcall(self.logger.details.onDialog,self.logger.details,title,text);if not ok then self.debug:error('InviteDetails.onDialog','Ошибка',err) end
 end
end
function Application:registerCommands()
 self.sales:register()
 sampRegisterChatCommand('jusers',function()
  if not self.access or not self.access:may() then return end
  self.window.panel.open[0]=false;self.window.open[0]=true;self.window.page='people'
  if not self.access.busy then self.access:browse('list','') end
 end)
sampRegisterChatCommand('jgithub',function()
 self.window.panel.open[0]=false
 self.window.open[0]=true

 if not self.auth.ok then
  self.window.groups=self.window.groups or {}
  self.window.groups.github_login=true
 else
  self.window.page='updates'
 end
end)
 self.dialogs:register()
 sampRegisterChatCommand('jp',function(arg)
  local ok,err=pcall(self.window.panel.show,self.window.panel,arg)
  if not ok then self.debug:error('PlayerPanel','Ошибка открытия',err) end
 end)
 self.reference=require('JeffZamka.services.Reference').new(self.dialogs)
 self.reference:register()
 if self.piar then self.piar:register() end
 local ok,err=pcall(require('JeffZamka.services.Places').register,self)
 if not ok then self.debug:error('Places.register','Ошибка',err) end
 sampRegisterChatCommand('jm',function(arg)
  if (arg or ''):find('%S') then return self.dialogs:member(arg) end
  self.window.panel.open[0]=false
  self.window.open[0]=not self.window.open[0]
 end)
 sampRegisterChatCommand('famlog',function() self.window.panel.open[0]=false;self.window.open[0]=true;self.window.page='journals' end)
 sampRegisterChatCommand('famdb',function() self.window.panel.open[0]=false;self.window.open[0]=true;self.window.page='settings' end)
end
function Application:push(kind,data) self.intents[#self.intents+1]={kind=kind,data=data} end
function Application:processIntent(i)
 self.debug:trace('Application.processIntent','Действие интерфейса',i.kind)
 if i.kind=='desk' then self.desk:dispatch(i.data)
 elseif i.kind=='access' and self.access then self.access:command(i.data)
 elseif i.kind=='clientUpdate' and self.updates then self.updates:command(i.data)
 elseif i.kind=='login' then self.auth:login(i.data)
 elseif i.kind=='search' then self.journals:load(i.data.id,i.data.filters,i.data.offset)
 elseif i.kind=='piar' and self.piar then self.piar:command(i.data)
 elseif i.kind=='activity' then
  local s=self.window.settings
  local sync,idle=tonumber(i.data.sync),tonumber(i.data.idle)
  if not sync or sync%1~=0 or sync<15 or sync>1800 or not idle or idle%1~=0 or idle<5 or idle>3600 then
   self.window.activityStatus='Допустимо 15-1800 и 5-3600 секунд';return
  end
  local goal=tonumber(i.data.goal)
  if not goal or goal%1~=0 or goal<0 or goal>1440 then self.window.activityStatus='Цель от 0 до 1440 минут';return end
  local cfg={}
  for k,v in pairs(s) do cfg[k]=v end
  cfg.syncSeconds=sync;cfg.afkSeconds=idle;cfg.goalMinutes=goal
  for _,k in ipairs({'cardMembers','cardLevel','cardLogs','activeOnly','goalOverlay'}) do cfg[k]=i.data[k]==true end
  if self.storage:saveJson(self.storage.settings,cfg) then
   for k,v in pairs(cfg) do s[k]=v end
   self.window.activityStatus='Настройки сохранены'
   if self.activity then self.activity.nextSend=0 end
  else self.window.activityStatus='Ошибка сохранения' end
 elseif i.kind=='reference' then
  if i.data=='status' then self.reference:check() else self.reference:start(i.data) end
 elseif i.kind=='salesList' then self.ledger:list(i.data)
 elseif i.kind=='pickSale' then self.sales:start('jpick',i.data)
 elseif i.kind=='playerWindow' then self.window.panel:show('',i.data)
 elseif i.kind=='playerAction' then self.window.panel:run(i.data)
 elseif i.kind=='stopSales' then self.sales:start('jcancel','')
 elseif i.kind=='copy' then
  if type(setClipboardText)=='function' then setClipboardText(i.data)
  elseif type(require('mimgui').SetClipboardText)=='function' then require('mimgui').SetClipboardText(i.data) end
 elseif i.kind=='tableSetting' or i.kind=='explainSetting' then
  local w=self.window;local isTable=i.kind=='tableSetting'
  local key=isTable and 'tableEnabled' or 'explainSale'
  local prev=w.settings[key];local enabled=i.data==true
  w.settings[key]=enabled
  local ok=self.storage:saveJson(self.storage.settings,w.settings)
  if not ok then w.settings[key]=prev end
  w[key][0]=w.settings[key]~=false
  if isTable then
   if ok and not enabled and self.csv then self.csv.publish=nil end
   w.tableNote=not ok and 'Ошибка записи' or enabled and 'Кнопка доступна в итоговом отчёте.' or 'Отключено. Уже отправленный запрос может завершиться.'
  else
   if ok then w.panel.explain[0]=enabled end
   w.tradeStatus=not ok and 'Ошибка записи' or enabled and 'Пояснения включены. Сохранено.' or 'Пояснения отключены. Сохранено.'
  end
 elseif i.kind=='salesSettings' then
  local t=i.data

  local tag=require('encoding').UTF8:decode(t.tag,'CP1251')
  if #tag>24 or not tag:match('^[%w_ А-Яа-яЁё%-]+$') then
   self.window.tradeStatus='Проверьте тег (до 24 символов).';return
  end
  local cfg=self.window.settings
  local nextCfg={}
  for k,v in pairs(cfg) do nextCfg[k]=v end
  nextCfg.sharePercent=nil;nextCfg.freeRank=nil;nextCfg.discountTag=t.tag;nextCfg.autoUpload=t.upload;nextCfg.autoPayConfirmed=t.autopay==true;nextCfg.explainSale=t.explainSale~=false
  if self.storage:saveJson(self.storage.settings,nextCfg) then
   cfg.sharePercent=nil;cfg.freeRank=nil
   for k,v in pairs(nextCfg) do cfg[k]=v end
   self.window.explainSale[0]=cfg.explainSale;self.window.panel.explain[0]=cfg.explainSale
   self.window.tradeStatus='Сохранено'
  else self.window.tradeStatus='Ошибка записи' end
 elseif i.kind=='theme' then
  local previous=self.window.settings.theme;self.window.settings.theme=i.data
  if self.storage:saveJson(self.storage.settings,self.window.settings) then self.window.theme:apply(i.data);self.window.theme.status='Тема сохранена'
  else self.window.settings.theme=previous;self.window.theme.status='Не удалось сохранить тему' end
 end
end
function Application:update()
 local i=table.remove(self.intents,1)
 if i then
  local ok,err=pcall(self.processIntent,self,i)
  if not ok then self.debug:error('Intent','Ошибка действия',err) end
 end
 if self.access and (self.access.lookup or self.access.ticket) then
  local ok,err=pcall(self.access.tick,self.access)
  if not ok then self.access.lookup=nil;self.debug:error('Access','Ошибка проверки UID') end
 end
 self.http:update()
 if self.generation~=self.auth.generation then self.generation=self.auth.generation;self.journals:clear();self.desk:reset()
  self.reference:clear();self.window.refSource=nil
  if self.access then self.access:clear() end
  self.window.groups={};self.window.showPolicy=false
  if self.window.clearTokenField then self.window:clearTokenField() end
  if not self.auth.ok then self.window.page='today' end
  if self.piar then self.piar:reset() end
  if self.activity then self.activity.goalRow=nil;self.activity.congrats=nil;self.activity.goalBar=nil;self.activity.current=nil;self.activity.last=nil end
  self.ledger.page=nil;self.ledger.selected=nil;self.ledger.status=nil;self.window.link=nil;self.window.expand=nil
  self.sales:stop();self.sales.after=nil;self.sales.revoke=nil;self.sales.payments.review=nil
  if self.family then self.family:stop() end
  self.sales.watching=nil;self.ledger.notice=nil;self.window.panel:reset();self.dialogs.values.member=nil
 end
 if self.updates and (self.updates.job or self.updates.ready) then
  local ok,err=pcall(self.updates.update,self.updates)
  if not ok then self.updates:fail(-1);self.debug:error('Updates','Ошибка',err) end
  if self.justUpdated then return end
 end
 self.auth:update()
 if not isSampAvailable() or sampGetGamestate()~=3 then
  if not self.desk.away then self.desk:reset();self.desk.away=true end
  if self.sales.job or self.sales.after or self.dialogs.job then self.sales:stop();self.sales.after=nil;self.dialogs:stop() end
  self.sales.watching=nil;self.ledger.notice=nil;self.sales.payments.review=nil;self.sales.explain=nil
  if self.activity then self.activity.last=nil;self.activity.current=nil end
  if self.family then self.family:stop() end
  if self.window.panel.open[0] or self.window.panel.bound or self.window.panel.receipt then self.window.panel:reset() end
  if self.piar then self.piar:stop() end
  self.reference.job=nil
  if self.piar then
   self.piar.entrySeen=nil;self.piar.askedNumber=nil
   if self.piar.sync then self.piar.sync.checked=nil;self.piar.sync.nextAt=0 end
  end
  if #self.reference.queue>0 then self.reference.queue={} end
  for _,t in ipairs(self.ledger.shots) do t.target.capturing=nil end
  if #self.ledger.shots>0 then self.ledger.shots={} end
  self.queue:flush()
  if self.ledger.dirty and (self.ledger.defer or 0)<=os.time() then self.ledger:flush() end
  return
 end
 self.desk.away=nil
 if self.timePending then require('JeffZamka.services.TimeMark').tick(self) end
 local tickOk,tickErr=pcall(self.desk.tick,self.desk)
 if not tickOk then self.debug:error('Desk.update','Ошибка',tickErr);self.desk.binder:stop() end
 local panel=self.window.panel
 if self.auth.ok and self.auth.connected and (self.auth.roles.org or self.auth.roles.family) and not panel.keyError then
  local ok,err=pcall(panel.hotkey,panel)
  if not ok then panel.keyError=true;self.debug:error('PlayerPanel','Клавиша отключена. Доступно /jp',err) end
 end
 if self.family and self.family.task then
  local ok,err=pcall(self.family.update,self.family)
  if not ok then self.family:stop();self.debug:error('Family.update','Ошибка',err) end
 end
 if panel.open[0] or panel.probe.v or panel.deferred then
  local ok,err=pcall(panel.update,panel)
  if not ok then panel:reset();self.debug:error('PlayerPanel','Ошибка выбора',err) end
 end
 if self.sales.job or self.sales.after or self.sales.explain or self.sales.watching or self.sales.payments.review or self.ledger.notice then
  local ok,err=pcall(self.sales.update,self.sales)
  if not ok then self.sales:stop();self.sales.after=nil;self.sales.watching=nil;self.ledger.notice=nil;self.debug:error('Sales.update','Ошибка',err) end
 end
 if self.reference then
  local good,err=pcall(self.reference.update,self.reference)
  if not good then
   self.debug:error('Reference','Ошибка',err)
   self.reference.job=nil;self.reference.queue={};self.reference.ready=os.time()+5
  end
 end
 local success,reason=pcall(self.dialogs.update,self.dialogs)
 if not success then
  local j=self.dialogs.job;if j and j.probe then j.probe:stopScan(j,'error') end
  self.dialogs:stop();self.debug:error('OrgDialogs','Ошибка',reason) end
 local ok,err=true,nil
 if not (self.dialogs.job or self.sales.job) or (self.logger.details.pending and self.logger.details.pending.sent) then ok,err=pcall(self.logger.details.update,self.logger.details) end
 if not ok then self.debug:error('InviteDetails.update','Ошибка',err);self.logger.details:finish('command_error') end
 if self.activity then
  local ok,err=pcall(self.activity.update,self.activity)
  if not ok then self.debug:error('Activity.update','Ошибка',err);self.activity.status='Ошибка сбора, см. debug' end
 end
 if self.piar then
  local ok,err=pcall(self.piar.update,self.piar)
  if not ok then self.piar:stop();self.debug:error('AutoPiar','Ошибка',err) end
 end
 self.queue:update()
 if self.piar and self.piar.sync and not self.piar.sync.failed then
  local ok,err=pcall(self.piar.sync.update,self.piar.sync)
  if not ok then self.piar.sync.failed=true;self.piar:stop();self.debug:error('Piar.sync','Ошибка',err) end
 end
 local saved,why=pcall(self.ledger.update,self.ledger)
 if not saved then self.debug:error('Ledger.update','Ошибка',why) end
end
return Application
