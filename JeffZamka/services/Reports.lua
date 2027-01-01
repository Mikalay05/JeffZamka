local U=require 'JeffZamka.core.Util'
local X=require 'JeffZamka.services.Workbook'
local R={};R.__index=R
local labels={discount='Вечная скидка',rent='Аренда',renew='Продление',loyal='По скидке',free='Бесплатно',visa='Виза',reissue='Перевыдача',
 family_sale='Продажа в семье',family_rank='Выдача в семье',family_exit='ПСЖ семьи',salary_change='Смена зарплаты'}
function R.kind(k) return labels[k] or tostring(k or '') end
function R.range(days)
 local now=(U.serverTime and U.serverTime() or os.time())+10800
 local n=days and days-1 or (tonumber(os.date('!%w',now))+6)%7
 return os.date('!%Y-%m-%d',now-86400*n),os.date('!%Y-%m-%d',now)
end
function R.amount(n,kk)
 if not tonumber(n) then return '-' end
 if kk then return (string.format('%.6f',n/1000000):gsub('0+$',''):gsub('[%.,]$',''))..'kk' end
 return (string.format('%.0f',n):reverse():gsub('(%d%d%d)','%1 '):reverse():gsub('^ ',''))
end
function R.new(app)
 return setmetatable({app=app,gen=app.auth.generation},R)
end
local function clone(o)
 local b={};for k,v in pairs(o) do b[k]=v end;return b
end
-- Export the same snapshot and filters the deputy actually reviewed.
function R:tableQuery(q)
 local pg,shown=self.page,self.query
 if self.busy or self.export then return nil,'Дождитесь окончания загрузки отчёта.' end
 if not pg or not shown or shown.scope~='org' or type(pg.asof)~='string' or pg.asof=='' then
  return nil,'Для сверки с Google сначала сформируйте отчёт.'
 end
 for _,key in ipairs({'scope','from','to','player','deputy','kind','sort'}) do
  if (q[key] or '')~=(shown[key] or '') then
   return nil,'Фильтры изменились. Для сверки нажмите «Сформировать».'
  end
 end
 local b=clone(shown)
 b.cutoff=pg.asof;b.offset=0
 return b
end
function R:request(q)
 if not self.app.auth.connected or self.busy then return end
 local a=self.app.auth
 if not q.offset then q.asof=nil end
 if q.scope=='player' and not (q.player or ''):match('^[%w_]+$') then self.note='Укажите точный игровой ник.';return end
 if q.export then
  if self.writing or self.export then return end
  q.sort='asc'
  local suffix=os.date('!%Y%m%d_%H%M%S',os.time()+10800)..'_'..U.uuid():sub(1,5)
  self.file='Jeff_'..q.scope..'_'..suffix..'.xlsx'
  self.export=X.new(self.app.storage.root..self.file,q.kk,R.kind,q)
  q.offset=0;q.asof=nil
 end
 q.action='trade_report';q.offset=q.offset or 0
 self:load(q)
end
function R:cancel(err)
 if self.busy and not self.busy.export then self.page=nil;self.query=nil end
 if self.export then X.abort(self.export) end
 self.export=nil;self.writing=nil;self.more=nil;self.busy=nil;self.note=err
end
function R:load(q)
 local a=self.app.auth
 local gen=a.generation
 self.busy=q;self.note=q.export and ('Экспортировано строк '..q.offset) or 'Загрузка...'
 self.app.http:request(a.token,q,function(code,d)
  if self.busy~=q or self.gen~=gen or a.generation~=gen then return end
  self.busy=nil
  if type(d)~='table' then d={error='invalid_response'} end
  if code==401 and d.error=='token' then a:observe(code,d) end
  if code~=200 or not d.success or type(d.items)~='table' or not a.connected then
   if not q.export then self.page=nil;self.query=nil end
   return self:cancel(d.error=='period' and 'Проверьте период до 366 дней и ники.' or 'HTTP '..code..' / '..U.present(d.error))
  end
  if not q.export then self.page=d;self.query=q;self.note=nil;self.open=nil;return end
  if self.export.expected and (self.export.expected~=d.count or q.asof~=d.asof) then
   return self:cancel('Состав отчёта изменился. Запустите выгрузку снова.')
  end
  self.export.expected=d.count
  local ok,err=pcall(function()
   for _,r in ipairs(d.items) do self.export:add(r) end
   local nextAt=q.offset+#d.items
   if nextAt>d.count or (q.offset+#d.items~=self.export.sales.n-1) then
    return self:cancel('Нарушен порядок страниц отчёта.')
   elseif nextAt==d.count then
    self.writing=coroutine.create(function() X.finish(self.export) end)
   elseif #d.items==0 then self:cancel('Экспорт остановлен. Обновите данные.')
   else
    self.more=clone(q);self.more.asof=d.asof;self.more.offset=nextAt
   end
  end)
  if not ok then self:cancel('Ошибка данных Excel');self.app.debug:error('Excel','Строка',err) end
 end)
end
function R:tick()
 if not self.app.auth.connected then if self.export then self:cancel('Связь потеряна') end;return end
 if self.writing then
  local ok=coroutine.resume(self.writing)
  if not ok then return self:cancel('Ошибка записи файла Excel') end
  if coroutine.status(self.writing)=='dead' then
   self.writing=nil;self.export=nil;self.note='Готово   JeffZamka\\'..self.file
  end
 elseif self.more and self.app.http:idle() then local q=self.more;self.more=nil;self:load(q) end
end
return R
