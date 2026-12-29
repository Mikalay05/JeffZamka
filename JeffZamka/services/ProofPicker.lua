-- The file dialog runs in a separate Windows process. Only a fixed command is
-- executed. No filename, game data, tokens or chat input are part of it.
local P={}
local function choose()
 local ps=table.concat({
  "$ErrorActionPreference='Stop';",
  "try { Add-Type -AssemblyName System.Windows.Forms;",
  "$d=New-Object System.Windows.Forms.OpenFileDialog;",
  "$d.Title='Jeff - PNG'; $d.Filter='PNG (*.png)|*.png';",
  "$d.CheckFileExists=$true; $d.Multiselect=$false; $d.RestoreDirectory=$true;",
  "if($d.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK){",
  "$enc=[System.Text.Encoding]::GetEncoding(1251); $p=$enc.GetBytes($d.FileName);",
  "if($enc.GetString($p) -cne $d.FileName){ [Console]::Write('UNICODE') }",
  "else { [Console]::Write('PATH'+[BitConverter]::ToString($p).Replace('-','')) }",
  "} else { [Console]::Write('CANCEL') }",
  "} catch { [Console]::Write('FAILED') } finally { if($d){$d.Dispose()} }"
 },' ')
 local cmd=[[%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe -NoProfile -NonInteractive -STA -Command "]]..ps..'"'
 local pipe=io.popen(cmd,'r')
 if not pipe then return '',1 end
 local data=pipe:read('*a') or ''
 pipe:close()
 if data=='CANCEL' then return '',0 end
 if data=='UNICODE' then return '',2 end
 local hex=data:match('^PATH(%x+)$')
 if not hex or #hex>8192 or #hex%2~=0 then return '',1 end
 local path=hex:gsub('%x%x',function(c)return string.char(tonumber(c,16))end)
 if not path:match('^%a:[/\\]') or path:find('[%c]') then return '',1 end
 return path,0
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
local function prepare(s,x,path)
 x.size=inspect(path)
 if not x.size then s.note='Нужен доступный локальный PNG до 6 МБ.';return end
 x.path=path;x.attachment=x.extra and require('JeffZamka.core.Util').uuid() or nil
 s.pendingPNG=x;s.note=nil
end
function P.paste(app,x)
 local s=app.desk.receipt
 x.gen=app.auth.generation
 if app.chooser or s.uploading or not valid(app,x) then return end
 s.pendingPNG=nil
 local ok,path=pcall(getClipboardText)
 if not ok or type(path)~='string' then
  ok,path=pcall(function()
   local value=require('mimgui').GetClipboardText()
   if type(value)=='string' then return require('encoding').UTF8:decode(value,'CP1251') end
  end)
 end
 if ok and type(path)=='string' then
  path=path:match('^%s*"?([^"]-)"?%s*$')
  if path and #path<4096 and path:match('^%a:[/\\]') and not path:find('[%c]') and not path:sub(3):find(':',1,true) then
   return prepare(s,x,path)
  end
 end
 s.note='Скопируйте путь к PNG в Проводнике (Shift + ПКМ).'
end
function P.pick(app,x)
 local s=app.desk.receipt
 x.gen=app.auth.generation
 if app.chooser or s.uploading or not valid(app,x) then return end
 s.pendingPNG=nil
 local ok,worker=pcall(function()return require('effil').thread(choose)()end)
 if not ok or not worker then s.note='Проводник недоступен. Используйте «Путь из буфера».';return end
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
 if err==2 then s.note='Скопируйте PNG в папку без эмодзи в пути.';return end
 if not done or err~=0 then s.note='Выбор недоступен. Используйте «Путь из буфера».';return end
 if path=='' then s.note='Отменено.';return end
 prepare(s,x,path)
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
