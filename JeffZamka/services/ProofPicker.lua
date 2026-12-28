-- Keep the Windows dialog outside the render thread. No token enters this worker.
local P={}
local function choose()
 local ffi=require 'ffi'
 ffi.cdef[[
 typedef struct {
 unsigned long size; void *owner; void *instance; const char *filter; char *custom;
 unsigned long maxCustom,index; char *file; unsigned long maxFile; char *name; unsigned long maxName;
 const char *dir; const char *title; unsigned long flags; unsigned short offset,ext;
 const char *def; intptr_t data; void *hook; const char *templateName; void *reserved;
 unsigned long reserved2,flagsEx;
 } JEFF_SELECT;
 int __stdcall GetOpenFileNameA(JEFF_SELECT*);
 unsigned long __stdcall CommDlgExtendedError(void);
 ]]
 local api=ffi.load('comdlg32')
 local f=ffi.new('JEFF_SELECT[1]');local b=ffi.new('char[32768]')
 local filter='PNG (*.png)\0*.png\0\0';local title='Jeff - PNG'
 f[0].size=ffi.sizeof(f[0]);f[0].file=b;f[0].maxFile=32768;f[0].filter=filter;f[0].title=title
 f[0].flags=0x8180C
 if api.GetOpenFileNameA(f)==0 then return '',tonumber(api.CommDlgExtendedError()) end
 return ffi.string(b),0
end
local function valid(app,x)
 local s=app.desk.receipt;local a=s.data;local c=a and a.card
 if not app.auth.connected or app.auth.generation~=x.gen or not app.window.open[0] or app.window.page~='receipt'
  or not c or c.id~=x.id or not a.own or c.archived or c.proof_rev~=x.rev or s.busy then return false end
 if x.proof==c.id then return true end
 for _,p in ipairs(c.deposits or {}) do if p.id==x.proof then return true end end
 return false
end
local function inspect(path)
 if type(path)~='string' or not path:lower():match('%.png$') then return end
 local f=io.open(path,'rb');if not f then return end
 local header=f:read(8);local size=f:seek('end');f:close()
 if header=='\137PNG\r\n\26\n' and size and size>=40 and size<=6291456 then return size end
end
function P.pick(app,x)
 local s=app.desk.receipt
 x.gen=app.auth.generation
 if app.chooser or s.uploading or not valid(app,x) then return end
 s.pendingPNG=nil
 local ok,worker=pcall(function()return require('effil').thread(choose)()end)
 if not ok then s.note='Проводник недоступен.';return end
 app.chooser={worker=worker,x=x};s.note='Выберите снимок PNG до 6 МБ.'
end
function P.poll(app)
 local j=app.chooser;local s=app.desk.receipt
 local ok,state=pcall(function()return j.worker:status()end)
 if ok and (state=='running' or state=='paused' or state=='pending') then return end
 app.chooser=nil
 local x=j.x;if not valid(app,x) then return end
 if state~='completed' then s.note='Не удалось открыть окно выбора.';return end
 local done,path,err=pcall(function()return j.worker:get(0)end)
 if not done or err~=0 then s.note='Ошибка Проводника. Укажите локальный PNG.';return end
 if path=='' then s.note='Отменено.';return end
 x.size=inspect(path);if not x.size then s.note='Нужен файл PNG до 6 МБ.';return end
 x.path=path;x.attachment=x.extra and require('JeffZamka.core.Util').uuid() or nil
 s.pendingPNG=x;s.note=nil
end
function P.send(app,x)
 local s=app.desk.receipt
 if s.pendingPNG~=x or s.uploading then return end
 if not valid(app,x) or not x.size or inspect(x.path)~=x.size then s.pendingPNG=nil;s.note='Обновите сделку и выберите снимок заново.';return end
 s.uploading=true;s.note='Отправляем снимок...'
 app.http:request(app.auth.token,{action='photo',_file=x.path,sale_id=x.id,id=x.proof,attachment=x.attachment},function(code,d)
  s.uploading=nil
  if s~=app.desk.receipt then return end
  if not valid(app,x) then s.pendingPNG=nil;s.note='Обновите карточку, чтобы проверить результат.';return end
  if code~=200 or not d or not d.success then s.note='Снимок не отправлен. HTTP '..code;return end
  s.pendingPNG=nil;app.desk.reports.page=nil;app.desk.profile.page=nil
  require('JeffZamka.services.Work').request(app.desk,{action='receipt',id=x.id,op='read'})
 end)
end
return P
