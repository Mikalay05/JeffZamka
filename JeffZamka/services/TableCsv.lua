local U=require 'JeffZamka.core.Util'
local C={}; C.__index=C
function C.new(app) return setmetatable({app=app},C) end
local function row(a)
 local cells={}
 for k,x in ipairs(a) do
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
 q.action='sheet';q.offset=0;q.export=nil;q.kk=nil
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
function C:tick()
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
  local head=row(d.columns)
  if self.header and (head~=self.header or d.cutoff~=q.cutoff) then return self:abort('Данные изменились. Повторите выгрузку.') end
  if not self.header and not self.file:write('\239\187\191'..head) then return self:abort('Ошибка записи CSV.') end
  self.header=head;q.cutoff=d.cutoff
  for _,v in ipairs(d.items) do
   if type(v)~='table' or #v~=#d.columns or not self.file:write(row(v)) then return self:abort('Не удалось записать строку.') end
   self.num=self.num+1
  end
  if U.present(d.next)=='' then return self:finish() end
  if tonumber(d.next)~=self.num or self.num<=q.offset then return self:abort('Ошибка номера страницы.') end
  q.sent=nil;q.offset=self.num;self.status='Записано '..self.num
 end)
end
return C
