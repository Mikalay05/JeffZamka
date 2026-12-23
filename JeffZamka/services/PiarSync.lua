-- The shared cache and unpublished drafts belong to the authenticated user.
-- Personal settings stay in autopiar.json, even if the server is upgraded later.
local U=require 'JeffZamka.core.Util'
local S={};S.__index=S
local INTERVAL=90
local function say(s) sampAddChatMessage('[Jeff PR] '..s,0x80EFD5) end
local function eligible(a)
 return a.ok and a.connected and a.id and (a.roles.org or a.roles.family or a.roles.leader)
end
local function validRows(rows)
 if type(rows)~='table' or #rows>60 then return false end
 for _,row in ipairs(rows) do
  if type(row)~='table' or type(row.text)~='string' or type(row.actual)~='boolean'
   or type(row.selected_chats)~='table' then return false end
  for _,k in ipairs(row.selected_chats) do
   if k~='vr' and k~='rb' and k~='fam' and k~='al' then return false end
  end
 end
 return true
end
function S.new(pr)
 return setmetatable({pr=pr,app=pr.app,mode='team',nextAt=0,version=0,team={}},S)
end
function S:reset()
 self.owner=nil;self.gen=nil;self.team={};self.version=0;self.mode='team';self.draft=nil
 self.canEdit=false;self.busy=nil;self.nextAt=0;self.status=nil;self.path=nil;self.checked=nil;self.failed=nil
 self.app.window.piarEdit=nil;self.app.window.piarPage=1
end
function S:bind()
 local a=self.app.auth
 if not eligible(a) then return false end
 if self.gen==a.generation and self.owner==a.id then return true end
 self:reset()
 if not tostring(a.id):match('^%d+$') then return false end
 self.owner=a.id;self.gen=a.generation
 self.path=self.app.storage.root..'piar_team_'..self.owner..'.json'
 local raw=self.app.storage:read(self.path)
 local old=raw and U.decode(raw)
 if old and type(old.revision)=='number' and validRows(old.ads) then
  self.team=old.ads;self.version=old.revision
  self.mode=old.personal and 'personal' or 'team'
  if type(old.draft)=='table' and type(old.draft.base)=='number' and validRows(old.draft.ads) then self.draft=old.draft end
 elseif raw then
  self.path=nil;self.status='Проверьте файл piar_team_'..self.owner..'.json'
 end
 return true
end
function S:cache()
 if self.path and self.app.storage:saveJson(self.path,{revision=self.version,ads=self.team,
    personal=self.mode=='personal',draft=self.draft}) then return true end
 self.status='Локальная копия не записана. Проверьте piar_team_'..self.owner..'.json'
 return false
end
function S:rows()
 if self.mode=='personal' then return self.pr.cfg.ads end
 if self.mode=='draft' and self.draft then return self.draft.ads end
 return self.team
end
function S:switch(k)
 if self.busy or (k=='draft' and not self.draft) then return end
 if k~='team' and k~='personal' and k~='draft' then return end
 if self.mode~=k then self.pr:stop();self.pr.status=nil end
 self.app.window.piarEdit=nil;self.app.window.piarPage=1
 self.mode=k;self:cache()
end
function S:editable()
 return self.mode=='personal' or (self.canEdit and not self.busy and self.version>0 and
  (self.mode=='draft' or not self.draft))
end
function S:stage(rows)
 if self.busy or not self.canEdit or self.version<1 or (self.draft and self.mode~='draft') then
  self.status='Проверьте права редактора и существующий черновик.';return false
 end
 if not validRows(rows) then self.status='В общем списке до 60 фраз.';return false end
 local prev,mode=self.draft,self.mode
 self.draft={base=prev and prev.base or self.version,ads=rows}
 self.mode='draft'
 if not self:cache() then self.draft=prev;self.mode=mode;return false end
 self.status='Черновик сохранён на ПК. Проверьте фразы перед публикацией.'
 self.pr:stop();self.app.window.piarEdit=nil
 return true
end
function S:replaceDraft(draft)
 local prev,mode=self.draft,self.mode
 self.draft=draft
 if not draft then self.mode='team' end
 if not self:cache() then self.draft=prev;self.mode=mode;return end
 self.app.window.piarEdit=nil
 self.status=draft and 'Новую версию учли. Проверьте список и опубликуйте.' or 'Черновик удалён.'
end
local errors={editor_only='Публиковать могут лидер и редакторы',no_access='Нет доступа',
 piar_install='Нужно выполнить 06_SHARED_PIAR.sql',piar_db='Ошибка БД списка',
 invalid_ads='Проверьте длину, символы и каналы фраз',audit_failed='Не удалось записать аудит',
 invalid_id='Обновите jeff-sales',invalid_version='Обновите список'}
function S:reloadRunning()
 local pr=self.pr
 if self.mode~='team' or not next(pr.running) then return end
 for _,k in ipairs(pr.names) do
  local r=pr.running[k]
  if r then
   local pool=pr:choices(k)
   local good=#pool>0
   for _,text in ipairs(pool) do if not pr:line(k,text) then good=false;break end end
   if good then
    r.pool=pool;r.index=1 -- keep the existing cooldown and the set of active channels
   else pr:stop(k) end
  end
 end
 say('Общий список обновлён до версии '..self.version..'. Проверьте /piar.status.')
end
function S:receive(job,code,data)
 if self.busy~=job then return end
 self.busy=nil;self.nextAt=os.time()+INTERVAL
 local a=self.app.auth
 if not eligible(a) or self.gen~=a.generation or self.owner~=a.id then return end
 data=type(data)=='table' and data or {}
 local conflict=code==409 and data.error=='conflict'
 if (code~=200 or not data.success) and not conflict then
  self.status=errors[data.error] or ('Синхронизация недоступна. HTTP '..tostring(code)..(data._hint and ' / '..U.present(data.error) or ''))
  if code==401 and data.error=='token' then a:observe(code,data) end
  if code==403 then
   self.canEdit=false
   if data.error=='no_access' then self.pr:stop();self.checked=nil;self.team={};self.version=0 end
  end
  if code==400 or code==404 or data.error=='piar_install' then self.nextAt=os.time()+600 end
  if job.manual then say(self.status) end
  return
 end
 local rev=tonumber(data.revision)
 if not rev or rev<1 or (data.state~='current' and not validRows(data.ads)) or
    (data.state=='current' and rev~=self.version) then
  self.status='Ответ не распознан. Проверьте версию jeff-sales.';return
 end
 local changed=rev~=self.version
 self.canEdit=data.can_edit==true;self.checked=os.time()
 if data.state~='current' then self.team=data.ads end
 self.version=rev
 if job.write and data.state=='saved' then
  self.draft=nil;self.mode='team';self.app.window.piarEdit=nil
  self.status='Опубликована общая версия '..rev
 elseif self.draft and self.draft.base~=rev then
  self.status='На сервере новая версия. Ваш черновик сохранён. Сравните списки.'
 else self.status='Проверено в '..os.date('%H:%M:%S')..'   /   '..(self.canEdit and 'Редактор' or 'Чтение') end
 if changed or job.write then
  self:cache();self:reloadRunning()
 end
 if job.manual then say(self.status) end
end
function S:request(write,manual)
 if not self:bind() or self.busy then return end
 local b={action='piar_sync',revision=self.version}
 if write then
  if not self.canEdit or not self.draft or self.mode~='draft' then self.status='Нет доступного черновика';return end
  if self.version~=self.draft.base then self.status='Сначала сверьте общий список с черновиком';return end
  local ads=setmetatable({},{__jsontype='array'})
  for i,row in ipairs(self.draft.ads) do
   local full=self.pr:line('fam',row.text:gsub('{phone}','000000000000'),true)
   if not full or (row.actual and #row.selected_chats==0) then
    self.status='Проверьте фразу '..i..', её длину и выбранные чаты';return
   end
   local tags=setmetatable({},{__jsontype='array'})
   for j,key in ipairs(row.selected_chats) do tags[j]=key end
   ads[i]={text=row.text,actual=row.actual,selected_chats=tags}
  end
  b.action='piar_save';b.revision=self.draft.base;b.ads=ads
 end
 local job={manual=manual,write=write}
 self.busy=job;self.status=write and 'Публикация...' or 'Проверка общей версии...'
 self.app.http:request(self.app.auth.token,b,function(code,data) self:receive(job,code,data) end)
end
function S:command(x)
 if not self:bind() or self.busy then return end
 local w=self.app.window
 if w.piarEdit and w.piarEdit.ad then return say('Завершите редактирование фразы.') end
 if x.op=='sync' then self:request(false,true)
 elseif x.op=='mode' then self:switch(x.key)
 elseif x.op=='stage' and self.mode=='personal' and not self.draft then self:stage(self.pr.cfg.ads)
 elseif x.op=='publish' then self:request(true,true)
 elseif x.op=='discard' and self.mode=='draft' then self:replaceDraft(nil)
 elseif x.op=='rebase' and self.draft and self.canEdit and x.revision==self.version then
  self:replaceDraft({base=self.version,ads=self.draft.ads})
 end
end
function S:update()
 if not self:bind() or self.busy or os.time()<self.nextAt then return end
 local a=self.app
 local e=a.window.piarEdit
 if (e and (e.ad or e.confirm)) or a.dialogs.job or a.sales.job or a.logger.details.pending
  or a.reference.job or #a.reference.queue>0 or not a.http:idle() then return end
 self:request(false,false)
end
return S
