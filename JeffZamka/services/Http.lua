local effil=require 'effil'
local json=require 'dkjson'
local U=require 'JeffZamka.core.Util'
local Http={};Http.__index=Http
local URL='https://tpiqgkqqdmcqjkbduvoj.supabase.co/functions/v1/fam-events'
local KEY='sb_publishable_FWve-wrDGaXj_eBy5TerFw_BZp3kV3e'
function Http.new(storage) return setmetatable({storage=storage,debug=storage.debug,pending={}},Http) end
function Http:request(token,body,callback)
 self.debug:trace('Http.request','В очередь',body.action or 'event')
 self.pending[#self.pending+1]={token=token,body=body,callback=callback}
end
function Http:createRunner()
    self.debug:trace('Http.createRunner','Создаём HTTPS worker')
    return effil.thread(function(url,key,token,body,ca,file,sale,proof,extra)
    local ok,code,out,err,rid,edge=pcall(function()
        local https=require 'ssl.https'; local ltn12=require 'ltn12'; https.TIMEOUT=url:match('/jeff%-table$') and 30 or 15
        local headers={['apikey']=key,['x-deputy-token']=token,['Content-Type']='application/json; charset=utf-8'}
        local source
        if file then
         local f=io.open(file,'rb')
         if not f then return 0,'','png_missing' end
         local size=f:seek('end');f:seek('set',0)
         if not size or size<40 or size>6291456 then f:close();return 413,'','png_size' end
         headers['Content-Type']='image/png';headers['Content-Length']=tostring(size)
         if extra then headers['x-jeff-attachment']=extra end
         headers['x-jeff-sale']=sale;headers['x-jeff-proof']=proof
         source=ltn12.source.file(f)
        else
         headers['Content-Length']=tostring(#body);source=ltn12.source.string(body)
        end
        local chunks={}; local success,status,response=https.request{url=url,method='POST',redirect=false,verify='peer',cafile=ca,protocol='any',options='all',headers=headers,source=source,sink=ltn12.sink.table(chunks)}
        local h=type(response)=='table' and response or {}
        return tonumber(status) or 0,table.concat(chunks),success and '' or tostring(status),
         tostring(h['sb-request-id'] or ''),tostring(h['sb-error-code'] or '')
    end)
    if not ok then return 0,'',tostring(code) end; return code,out,err,rid,edge
end) end

local reasons={
 report_timeout='Отчёт не успел выполниться. Выберите меньший период.',
 BOOT_ERROR='Функция не запустилась. Проверьте её логи в Supabase.',
 WORKER_LIMIT='Функция исчерпала лимит ресурсов. Проверьте логи Supabase.',
 imgbb_key_missing='Для снимков не задан ключ ImgBB в jeff-sales.',
 PGRST002='REST API не смог загрузить схему БД. Проверьте PostgREST.',
}
local function symbol(v)
 if type(v)=='string' and #v<=48 and v:match('^[a-zA-Z0-9_%-]+$') then return v end
end
function Http:diagnose(req,code,data,rid,edge)
 local why=symbol(data.code) or symbol(edge) or symbol(data.error) or 'unknown'
 if why=='invalid_response' then why='non_json' end
 local hint=reasons[why] or (code==503 and 'Сервис временно недоступен. Проверьте логи функции.' or 'Проверьте логи функции в Supabase.')
 local action=symbol(req.body.action) or 'event'
 local journal=symbol(req.body.journal)
 local id=type(rid)=='string' and #rid<=64 and rid:match('^[%x%-]+$') or ''
 local info=(req.endpoint or 'fam-events')..' / '..action..(journal and '/'..journal or '')..' / HTTP '..code..' / '..why
 self.lastIssue={id=id,time=os.date('!%H:%M:%S UTC'),info=info,hint=hint}
 self.debug:error('API.'..action..'.'..(journal or 'main'),info,'sb-request-id='..id)
 data.success=false;data.error=why;data._hint=hint
end
function Http:complete(req,code,text,err,rid,edge)
 self.debug:trace('Http.complete','HTTP / метод',tostring(code)..' '..(req.body.action or 'event'))
 local data=U.decode(text) or {success=false,error=(err and err~='' and err) or 'invalid_response'}
 if code>=500 then self:diagnose(req,code,data,rid,edge) end
 local good,why=pcall(req.callback,code,data)
 if not good then self.debug:error('Http.callback','Ошибка',why) end
end
function Http:poll()
 local job=self.job;if not job then return end
 local ok,status=pcall(function() return job.worker:status() end)
 if not ok or status=='failed' or status=='canceled' or status=='cancelled' or os.time()-job.started>(job.req.body._file and 75 or 35) then
  pcall(function() job.worker:cancel(0) end);self.job=nil;self:complete(job.req,0,'','worker_failed_or_timeout')
 elseif status=='completed' then
  local got,code,body,err,rid,edge=pcall(function() return job.worker:get(0) end)
  self.job=nil;self:complete(job.req,got and tonumber(code) or 0,got and body or '',got and err or 'worker_result_error',rid,edge)
 end
end
function Http:start()
 if self.job or #self.pending==0 then return end
 local req=table.remove(self.pending,1);local ok,body=pcall(json.encode,req.body._file and {} or req.body)
 if not ok or type(body)~='string' then self:complete(req,0,'','json_encode_failed');return end
 if not self.runner then local made,r=pcall(self.createRunner,self);if not made then self:complete(req,0,'','worker_init_failed');return end;self.runner=r end
 local endpoint=URL
 local b=req.body
 if b.action=='measure' then
  endpoint=URL:gsub('fam%-events$','jeff-directory')
 elseif b.action=='table' then
  endpoint=URL:gsub('fam%-events$','jeff-table')
 elseif b.action=='access' then
  endpoint=URL:gsub('fam%-events$','jeff-access')
 elseif b.action=='control' or b.action=='sheet' or b.action=='team' or b.action=='receipt' or b.action=='binder' or b.action=='trade_report' or b.action=='field_log' or b.action=='piar_sync' or b.action=='piar_save' or b.action=='reference_status' or b.action=='reference_save' or b.action=='sale_save' or b.action=='deposit_save' or b.action=='sales_list' or b.action=='photo' then
  endpoint=URL:gsub('fam%-events$','jeff-sales')
 end
 req.endpoint=endpoint:match('([^/]+)$')
 local made,w=pcall(self.runner,endpoint,KEY,req.token,body,self.storage.ca,b._file,b.sale_id,b.id,b.attachment)
 if made then self.job={req=req,worker=w,started=os.time()} else self:complete(req,0,'','worker_start_failed') end
end
function Http:idle() return not self.job and #self.pending==0 end
function Http:update() self:poll();self:start() end
return Http
