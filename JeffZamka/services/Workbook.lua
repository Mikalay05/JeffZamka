-- Minimal OOXML for MoonLoader without Excel, COM, DLLs or a network exporter.
-- Write ZIP entries in chunks. Numbers stay numeric and text is never a formula.
local bit=require 'bit'
local U=require 'JeffZamka.core.Util'
local X={}
local main='http://schemas.openxmlformats.org/spreadsheetml/2006/main'
local pkg='http://schemas.openxmlformats.org/package/2006/relationships'
local doc='http://schemas.openxmlformats.org/officeDocument/2006/relationships'
local function esc(v)
 return (U.present(v):gsub('[%z\1-\8\11\12\14-\31]',''):gsub('&','&amp;'):gsub('<','&lt;'):gsub('>','&gt;'):gsub('"','&quot;'))
end
local function two(n) return string.char(n%256,math.floor(n/256)%256) end
local function four(n) return two(n)..two(math.floor(n/65536)) end
local function put(z,data)
 assert(z.f:write(data));z.pos=z.pos+#data
end
local table32={}
for i=0,255 do
 local n=i
 for _=1,8 do n=bit.bxor(bit.rshift(n,1),bit.band(n,1)==1 and 0xedb88320 or 0) end
 table32[i]=n
end
local function entry(z,name,data)
 local offset=z.pos;local crc=-1
 for i=1,#data do if i%262144==0 and coroutine.running() then coroutine.yield() end;crc=bit.bxor(table32[bit.band(bit.bxor(crc,data:byte(i)),255)],bit.rshift(crc,8)) end
 local h=two(20)..two(0)..two(0)..two(0)..two(33)..four(bit.bnot(crc))..four(#data)..four(#data)..two(#name)..two(0)
 put(z,'PK\3\4'..h..name..data)
 z.dir[#z.dir+1]='PK\1\2'..two(20)..h..two(0)..two(0)..two(0)..four(0)..four(offset)..name
end
local function rel(i,typ,dst,external)
 return '<Relationship Id="rId'..i..'" Type="'..doc..'/'..typ..'" Target="'..esc(dst)..'"'..(external and ' TargetMode="External"' or '')..'/>'
end
local function rels(list) return '<Relationships xmlns="'..pkg..'">'..table.concat(list)..'</Relationships>' end
local function init(z)
 z.pos=0;z.dir={}
 entry(z,'[Content_Types].xml','<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet2.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/worksheets/sheet3.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>')
 entry(z,'_rels/.rels',rels({rel(1,'officeDocument','xl/workbook.xml')}))
 entry(z,'xl/workbook.xml','<workbook xmlns="'..main..'" xmlns:r="'..doc..'"><sheets><sheet name="'..U.utf('Операции')..'" sheetId="1" r:id="rId1"/><sheet name="'..U.utf('Пополнения')..'" sheetId="2" r:id="rId2"/><sheet name="'..U.utf('Итоги')..'" sheetId="3" r:id="rId3"/></sheets></workbook>')
 entry(z,'xl/_rels/workbook.xml.rels',rels({rel(1,'worksheet','worksheets/sheet1.xml'),rel(2,'worksheet','worksheets/sheet2.xml'),rel(3,'worksheet','worksheets/sheet3.xml'),rel(4,'styles','styles.xml')}))
 entry(z,'xl/styles.xml','<styleSheet xmlns="'..main..[["><numFmts count="2"><numFmt numFmtId="164" formatCode="0,,&quot;kk&quot;"/><numFmt numFmtId="165" formatCode="0.######,,&quot;kk&quot;"/></numFmts><fonts count="3"><font><sz val="11"/><name val="Calibri"/></font><font><b/><color rgb="FFFFFFFF"/></font><font><u/><color rgb="FF12639D"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FF16425A"/><bgColor indexed="64"/></patternFill></fill></fills><borders count="1"><border/></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="6"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" applyFont="1" applyFill="1"/><xf numFmtId="3" fontId="0" fillId="0" borderId="0" applyNumberFormat="1"/><xf numFmtId="164" fontId="0" fillId="0" borderId="0" applyNumberFormat="1"/><xf numFmtId="165" fontId="0" fillId="0" borderId="0" applyNumberFormat="1"/><xf numFmtId="0" fontId="2" fillId="0" borderId="0" applyFont="1"/></cellXfs><cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>]])
end
local function sheet(z,id,names,widths)
 local p={rows={},links={},relations={},cols={},n=0,id=id,kk=z.kk}
 for i,w in ipairs(widths) do p.cols[i]='<col min="'..i..'" max="'..i..'" width="'..w..'" customWidth="1"/>' end
 p.head=names;return p
end
local function col(i)
 local s=''
 repeat i=i-1;s=string.char(65+i%26)..s;i=math.floor(i/26) until i==0
 return s
end
local function row(p,values,mon)
 p.n=p.n+1
 local n=p.n;local line={}
 for i=1,#p.head do
  local v=values[i]
  local addr=col(i)..n
  local style=n==1 and 1 or 0
  if n==1 then v=U.utf(v) end
  if type(v)=='string' and (v:match('^https://i%.ibb%.co/[%w_./%-]+$') or v:match('^https://ibb%.co/[%w_./%-]+$')) then
   local k=#p.links+1
   p.relations[k]=rel(k,'hyperlink',v,true)
   p.links[k]='<hyperlink ref="'..addr..'" r:id="rId'..k..'"/>'
   style=5;v=U.utf('Открыть')
  end
  if type(v)=='number' then
   if mon and mon[i] then style=p.kk and (v%1000000==0 and 3 or 4) or 2 end
   line[i]='<c r="'..addr..'" s="'..style..'"><v>'..string.format('%.0f',v)..'</v></c>'
  else line[i]='<c r="'..addr..'" s="'..style..'" t="inlineStr"><is><t>'..esc(v)..'</t></is></c>' end
 end
 p.rows[n]='<row r="'..n..'">'..table.concat(line)..'</row>'
end
local function collect(t,r)
 local sale=r.kind=='rent' or r.kind=='discount' or r.kind=='family_sale'
 local renew=r.kind=='renew' or r.kind=='loyal'
 local value=tonumber(r.agreed) or 0
 t[1]=t[1]+1
 if sale then t[2]=t[2]+1;t[3]=t[3]+value end
 if renew then t[4]=t[4]+1;t[5]=t[5]+value end
 if r.kind=='free' then t[6]=t[6]+1 end
 t[7]=t[7]+value;t[8]=t[8]+(tonumber(r.system_paid) or 0)
 t[9]=t[9]+(tonumber(r.share) or 0)+(tonumber(r.extra) or 0)
 t[10]=t[10]+(tonumber(r.paid) or 0)
end
local function amounts() return {0,0,0,0,0,0,0,0,0,0} end
local function add(z,r)
 local name=U.present(r.deputy)
 if name=='' then name=U.utf('Без указания зама') end
 if not z.deputies[name] then z.deputies[name]=amounts() end
 collect(z.total,r);collect(z.deputies[name],r)
 local id=tostring(r.id);local deposits=type(r.deposits)=='table' and r.deposits or {}
 local expected=(r.share or 0)+(r.extra or 0)
 local vals={r.deputy,r.stamp,r.player,r.rank_no,U.utf(z.kind(r.kind)),r.days,r.agreed,r.system_paid,r.percent,r.share,r.extra,expected,r.paid,expected-(r.paid or 0),r.shot,#deposits,r.old_rank,r.title,r.old_salary,r.new_salary,id,r.previous_rank,r.recovery}
 local page=z.sales
 for idx,p in ipairs(deposits) do
  local j=23+idx
  if not page.head[j] then
   page.head[j]='Снимок взноса '..idx;page.cols[j]='<col min="'..j..'" max="'..j..'" width="21" customWidth="1"/>'
  end
  vals[j]=U.present(p.url)=='' and U.utf('Нет снимка') or p.url
 end
 row(page,vals,
  {[7]=1,[8]=1,[10]=1,[11]=1,[12]=1,[13]=1,[14]=1,[19]=1,[20]=1})
 for _,e in ipairs(r.extra_shots or {}) do
  local role=U.utf('Инвайт')
  for _,p in ipairs(deposits) do if p.id==e.proof then role=p.payer end end
  row(z.pays,{r.deputy,r.player,role,r.stamp,'',U.utf('Доп. снимок'),e.url,id},{})
 end
 for _,p in ipairs(deposits) do row(z.pays,{r.deputy,r.player,p.payer,p.stamp,p.amount,U.utf(p.via=='chat' and 'Чат' or 'Вручную'),p.url,id},{[5]=1}) end
end
local function closeSheet(z,p)
 if p==z.sales then local n=p.n;p.n=0;row(p,p.head);p.n=n end
 local name='sheet'..p.id..'.xml'
 local links=#p.links>0 and '<hyperlinks>'..table.concat(p.links)..'</hyperlinks>' or ''
 local range='A1:'..col(#p.head)..p.n
 local data='<worksheet xmlns="'..main..'" xmlns:r="'..doc..'"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols>'..table.concat(p.cols)..'</cols><sheetData>'..table.concat(p.rows)..'</sheetData><autoFilter ref="'..range..'"/>'..links..'</worksheet>'
 entry(z,'xl/worksheets/'..name,data)
 if #p.links>0 then entry(z,'xl/worksheets/_rels/'..name..'.rels',rels(p.relations)) end
end
function X.new(file,kk,kind,q)
 local z={file=file,kk=kk,kind=kind,total=amounts(),deputies={},period=q or {}}
 z.sales=sheet(z,1,{'Заместитель','Дата МСК','Игрок','Ранг','Операция','Дней','Цена','По системе','Взнос %','Взнос','Доплата','На склад','Внесено','Осталось','Снимок','Взносов','Был ранг','Детали','Прежняя ЗП','Новая ЗП','Код операции','До восстановления','Причина восстановления'},
 {24,23,24,9,24,9,19,19,12,17,18,18,18,18,15,11,12,33,17,17,40,22,36})
 z.pays=sheet(z,2,{'Заместитель','Игрок','Внёс','Дата МСК','Сумма','Способ','Снимок','Код операции'},{24,24,24,23,19,14,15,40})
 z.summary=sheet(z,3,{'Заместитель','Операций','Продано рангов','Сумма продаж','Продлений','Сумма продлений','Бесплатно','Все операции','По системе','На склад','Внесено','Осталось','С даты МСК','По дату МСК'},
  {26,13,19,21,16,22,15,23,23,23,23,23,17,17})
 row(z.sales,z.sales.head);row(z.pays,z.pays.head);row(z.summary,z.summary.head)
 z.add=add;return z
end
function X.finish(z)
 z.f=assert(io.open(z.file..'.tmp','wb'))
 local function line(name,t)
  row(z.summary,{name,t[1],t[2],t[3],t[4],t[5],t[6],t[7],t[8],t[9],t[10],t[9]-t[10],z.period.from,z.period.to},
   {[4]=1,[6]=1,[8]=1,[9]=1,[10]=1,[11]=1,[12]=1})
 end
 local names={}
 for k in pairs(z.deputies) do names[#names+1]=k end
 table.sort(names)
 line(U.utf('ВСЕГО'),z.total)
 for _,name in ipairs(names) do line(name,z.deputies[name]) end
 init(z);closeSheet(z,z.sales);closeSheet(z,z.pays);closeSheet(z,z.summary)
 local start=z.pos;put(z,table.concat(z.dir))
 put(z,'PK\5\6'..four(0)..two(#z.dir)..two(#z.dir)..four(z.pos-start)..four(start)..two(0))
 assert(z.f:close());z.f=nil
 assert(os.rename(z.file..'.tmp',z.file))
end
function X.abort(z)
 if z.f then pcall(z.f.close,z.f);z.f=nil end
 os.remove(z.file..'.tmp')
end
return X
