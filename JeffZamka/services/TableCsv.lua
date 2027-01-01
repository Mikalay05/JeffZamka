local U=require 'JeffZamka.core.Util'
local C={}; C.__index=C
function C.new(app) return setmetatable({app=app},C) end
local function row(a,limit)
 local cells={}
 for k,x in ipairs(a) do
  if limit and k>limit then break end
  local s=U.present(x)
  if s:match('^%s*[=+@%-]') then s="'"..s end
  cells[k]='"'..s:gsub('"','""')..'"'
 end
 return table.concat(cells,';')..'\r\n'
end
function C:abort(note)
 if self.file then self.file:close();self.file=nil end
 if self.path then os.remove(self.path..'.part') end
 self.query=nil;self.status=note
end
function C:start(q)
 if self.query then return end
 self.name='Отчет для таблицы'..(q.section=='sheet_plus' and ' - подробно' or '')..'.csv'
 self.path=self.app.storage.root..self.name
 self.file=io.open(self.path..'.part','wb')
 if not self.file then self.status='Не удалось создать файл в папке скрипта.';return end
 -- Use the same per-sale information for both CSV layouts. Output the original column count.
 self.limit=q.section=='sheet_plus' and 22 or 8
 q.section='sheet_plus'
 q.action='sheet';q.sort='asc';q.offset=0;q.export=nil;q.kk=nil
 self.query=q;self.num=0;self.header=nil;self.gen=self.app.auth.generation;self.status='Подготовка CSV...'
end
function C:finish()
 local ok=self.file:close();self.file=nil
 if not ok then return self:abort('Ошибка записи на диск.') end
 local path=self.path
 local old=io.open(path,'rb')
 if old then
  old:close();os.remove(path..'.bak')
  if not os.rename(path,path..'.bak') then return self:abort('Закройте CSV в Excel и повторите.') end
 end
 if not os.rename(path..'.part',path) then
  if old then os.rename(path..'.bak',path) end
  return self:abort('Ошибка сохранения CSV.')
 end
 self.status=self.name..'    /    строк '..self.num
 self.query=nil
end
-- Manual publishing uses a short-lived selection, separate from local CSV export.
local problems={
 configure_table='Настройте адрес и секрет jeff-table.',table_rpc='Проверьте SQL 12 на сервере.',
 period='Проверьте период и ники.', changed='Данные изменились. Вернитесь к отчёту и нажмите «Сформировать».',
 forbidden='Нет доступа к выгрузке.',signature='Проверьте общий ключ Google и сервера.',
 google='Нет ответа Google. Проверьте развёртывание и повторите сверку.',
 config='Проверьте свойства Apps Script.',busy='Таблица занята. Повторите сверку.',
 sheet_error='Проверьте Google Sheets API, права и незанятые ячейки после последней строки.',
 check_receipt='Google принял запись. Обновите сверку перед повтором.'
}
function C:allowed()
 local w=self.app.window
 return not (w and w.settings and w.settings.tableEnabled==false)
end
function C:preview(q)
 if not self:allowed() then return end
 if self.publish and self.publish.busy then return end
 self.publish={q={from=q.from,to=q.to,kind=q.kind,sort='asc',deputy=q.deputy,player=q.player,cutoff=q.cutoff},
  gen=self.app.auth.generation,offset=0,rows={},seen={},mode='preview',page=1,added=0}
end
function C:commit(p)
 if not self:allowed() then return end
 if self.publish~=p or p.mode~='ready' or p.busy or not p.confirm then return end
 p.jobs={};p.confirm=nil
 for _,v in ipairs(p.rows) do
  if v.keep and (v.state=='new' or v.state=='legacy') then
   local j=p.jobs[#p.jobs]
   if not j or j.offset~=v.offset or #j.list>=25 then j={offset=v.offset,list={}};p.jobs[#p.jobs+1]=j end
   j.list[#j.list+1]={id=v.id,digest=v.digest,allowLegacy=v.state=='legacy'}
  end
 end
 if #p.jobs>0 then p.mode='write';p.status='Отправка выбранных строк...' end
end
function C:publishTick()
 local p=self.publish
 if p and not self:allowed() then self.publish=nil;return end
 if not p or p.busy or (p.mode~='preview' and p.mode~='write') then return end
 local a=self.app.auth
 if not a.connected or a.generation~=p.gen then self.publish=nil;return end
 if not self.app.http:idle() then return end
 local q={action='table',op=p.mode,offset=p.offset}
 for k,v in pairs(p.q) do q[k]=v end
 if p.mode=='write' then
  local j=p.jobs[1];q.offset=j.offset;q.selected=j.list
 else p.status='Сверка с Google Таблицами... Проверено '..#p.rows end
 p.busy=true
 local function fail(note)
  p.mode='error';p.status=note..' Добавлено ранее '..p.added..'.'
 end
 self.app.http:request(a.token,q,function(code,d)
  if self.publish~=p or a.generation~=p.gen then return end
  p.busy=nil
  if code~=200 or not d or not d.success or type(d.items)~='table' then
   local err=U.present(d and d.error)
   return fail(problems[err] or ('Сверка прервана. HTTP '..code..' '..err:sub(1,36)..'. Повторите сверку.'))
  end
  if type(d.cutoff)~='string' or d.cutoff=='' or (p.q.cutoff and d.cutoff~=p.q.cutoff) then return fail('Срок отчёта изменился.') end
  p.q.cutoff=d.cutoff
  if p.mode=='preview' then
   for _,v in ipairs(d.items) do
    if not v.id or p.seen[v.id] then return fail('Состав отчёта изменился.') end
    v.offset=q.offset;v.keep=v.state=='new' and v.due==0
    p.rows[#p.rows+1]=v;p.seen[v.id]=v
   end
   if U.present(d.next)~='' then
    if d.next~=q.offset+100 then return fail('Нарушен порядок страниц.') end
    p.offset=d.next;return
   end
   p.mode='ready';p.status='Сверка завершена. Новые сделки с долгом и возможные совпадения требуют ручного выбора.'
  else
   if #d.items~=#q.selected then return fail('Проверьте результат повторной сверкой.') end
   local expected={}
   for _,v in ipairs(q.selected) do expected[v.id]=true end
   for _,v in ipairs(d.items) do
    if not expected[v.id] or not p.seen[v.id] or not p.seen[v.id].keep then
     return fail('Состав ответа изменился. Проверьте результат повторной сверкой.')
    end
    expected[v.id]=nil
   end
   for _,v in ipairs(d.items) do
    local item=p.seen[v.id]
    item.state=v.state;item.row=v.row;item.keep=false
    if v.state=='written' then p.added=p.added+1 else p.skipped=(p.skipped or 0)+1 end
   end
   table.remove(p.jobs,1)
   p.status='Добавлено '..p.added..', пропущено '..(p.skipped or 0)..'.'
   if p.stop or #p.jobs==0 then p.mode='ready';p.status=(p.stop and 'Остановлено. ' or 'Готово. ')..p.status;p.stop=nil end
  end
 end)
end
function C:tick()
 self:publishTick()
 local q=self.query;local a=self.app.auth
 if not q or q.sent or not self.app.http:idle() then return end
 if self.gen~=a.generation or not a.connected then return self:abort('Сессия изменилась.') end
 q.sent=true
 local req={};for k,v in pairs(q) do if k~='sent' then req[k]=v end end
 self.app.http:request(a.token,req,function(code,d)
  if self.query~=q then return end
  if self.gen~=a.generation or not a.connected or code~=200 or not d or not d.success or d.section~=q.section or
   type(d.columns)~='table' or type(d.items)~='table' or #d.columns<8 or not d.cutoff then
   return self:abort('Выгрузка остановлена. HTTP '..tostring(code)..' '..U.present(d and d.error))
  end
  local head=row(d.columns,self.limit)
  if self.header and (head~=self.header or d.cutoff~=q.cutoff) then return self:abort('Данные изменились. Повторите выгрузку.') end
  if not self.header and not self.file:write('\239\187\191'..head) then return self:abort('Ошибка записи CSV.') end
  self.header=head;q.cutoff=d.cutoff
  for _,v in ipairs(d.items) do
   if type(v)~='table' or #v~=#d.columns or #v~=22 then return self:abort('Проверьте версию формата отчёта.') end
   if U.present(v[21])~='' then
    v[7]=U.utf('Не требуется (free rank)');v[8]=v[7]
   elseif U.present(v[10])=='' and tonumber(v[18])==0 and tonumber(v[16])==0 and tonumber(v[17])==0 and U.present(v[8])=='' then
    v[8]=U.utf('Не требуется (0%, нет вне системы)')
   end
   if not self.file:write(row(v,self.limit)) then return self:abort('Не удалось записать строку.') end
   self.num=self.num+1
  end
  if U.present(d.next)=='' then return self:finish() end
  if tonumber(d.next)~=self.num or self.num<=q.offset then return self:abort('Ошибка номера страницы.') end
  q.sent=nil;q.offset=self.num;self.status='Записано '..self.num
 end)
end
return C
