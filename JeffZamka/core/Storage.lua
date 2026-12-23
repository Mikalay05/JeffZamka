local U=require 'JeffZamka.core.Util'
local json=require 'dkjson'
local Debug=require 'JeffZamka.core.Debug'
local EMBEDDED_CA=require 'JeffZamka.core.Certificates'
local LEGACY_ROOT=getWorkingDirectory()..'\\'
local DATA_DIR=LEGACY_ROOT..'JeffZamka'
local ROOT=DATA_DIR..'\\'
local TOKEN_FILE,SETTINGS_FILE=ROOT..'fam_events.ini',ROOT..'jeff_v9_settings.json'
local QUEUE,FAILED=ROOT..'fam_events_queue.jsonl',ROOT..'fam_events_failed.jsonl'
local CA_FILE=ROOT..'jeff_ca.pem'
local debug=Debug.new(ROOT..'jeff_v11_debug.log')
local function trace(...) debug:trace(...) end
local function log(s) trace('Storage','Локальные данные',s) end
local trim,decode=U.trim,U.decode
local function writeAtomic(path,data)
    trace("writeAtomic", "Атомарное сохранение файла")
    local f=io.open(path..'.tmp','wb'); if not f then return false end
    local ok=f:write(data); local closed=f:close(); if not ok or not closed then return false end
    os.remove(path..'.bak'); local had=os.rename(path,path..'.bak')
    if not os.rename(path..'.tmp',path) then if had then os.rename(path..'.bak',path) end; return false end
    os.remove(path..'.bak'); return true
end
local function readFile(path) local f=io.open(path,'rb') or io.open(path..'.bak','rb'); if not f then return nil end; local v=f:read('*a'); f:close(); return v end
-- Local storage: create the directory before opening any application data.
local function readExact(path)
    trace("readExact", "Чтение файла без резервной копии")
    local f=io.open(path,'rb'); if not f then return nil end
    local data=f:read('*a'); f:close(); return data
end
local function ensureDataDir()
    trace("ensureDataDir", "Создание каталога JeffZamka")
    -- Native MoonLoader functions first; LuaFileSystem is an existing dependency
    -- in older Jeff builds and is only a fallback here.
    if type(doesDirectoryExist)=='function' and type(createDirectory)=='function' then
        local ok,exists=pcall(doesDirectoryExist,DATA_DIR)
        if ok and exists then return true end
        pcall(createDirectory,DATA_DIR)
        ok,exists=pcall(doesDirectoryExist,DATA_DIR)
        if ok and exists then return true end
    end
    local ok,lfs=pcall(require,'lfs')
    if ok then
        if lfs.attributes(DATA_DIR,'mode')=='directory' then return true end
        lfs.mkdir(DATA_DIR)
        if lfs.attributes(DATA_DIR,'mode')=='directory' then return true end
    end
    return false,'cannot_create_JeffZamka_directory'
end
local function existsFile(path)
    trace("existsFile", "Проверка существования файла")
    local f=io.open(path,'rb'); if not f then return false end
    f:close(); return true
end
local function migrateOne(name)
    trace("migrateOne", "Перенос старого файла")
    local old,newPath=LEGACY_ROOT..name,ROOT..name
    -- Recover a legacy .bak only if there is no primary file.
    local source=existsFile(old) and old or (existsFile(old..'.bak') and old..'.bak' or nil)
    if source then
        if existsFile(newPath) or existsFile(newPath..'.bak') or existsFile(newPath..'.tmp') then
            -- Never merge queues or replace credentials from two installations.
            log('Migration skipped (destination exists): '..name..'; old file retained')
        else
            local ok,err=os.rename(source,newPath)
            if not ok then return false,'migration_failed:'..name..':'..tostring(err) end
            log('Migrated: '..name)
            -- Preserve leftover recovery files without treating them as active state.
            for _,suffix in ipairs({'.bak','.tmp'}) do
                local spare=old..suffix
                if existsFile(spare) then
                    local dest=newPath..'.legacy'..suffix
                    if not existsFile(dest) then
                        local moved=os.rename(spare,dest)
                        if not moved then log('Legacy recovery file retained: '..name..suffix) end
                    else log('Legacy recovery file retained: '..name..suffix) end
                end
            end
        end
    elseif existsFile(old..'.tmp') then
        -- An interrupted write is not necessarily a valid complete file.
        local dest=newPath..'.legacy.tmp'
        if not existsFile(dest) then os.rename(old..'.tmp',dest) end
        log('Unconfirmed temporary file: '..name..'; not restored automatically')
    end
    return true
end
local function initStorage()
    trace("initStorage", "Инициализация хранилища и CA")
    local ok,err=ensureDataDir(); if not ok then return false,err end
    local marker=ROOT..'.migration_v91_done'
    if not existsFile(marker) then
        -- Do not import old unowned queue records under a different saved token.
        local oldToken=trim((readFile(LEGACY_ROOT..'fam_events.ini') or ''):match('token=([^\r\n]*)') or '')
        local newToken=trim((readFile(TOKEN_FILE) or ''):match('token=([^\r\n]*)') or '')
        local credentialConflict=newToken~='' and oldToken~='' and newToken~=oldToken
        -- A new token with no legacy credential is also unsafe for ownerless rows.
        local ambiguousOwner=newToken~='' and oldToken==''
        local names={'jeff_v9_debug.log','jeff_v9_settings.json','fam_events_queue.jsonl',
            'fam_events_failed.jsonl','jeff_v9_inflight.json','jeff_v9_pending_share.json','fam_events.ini'}
        for _,name in ipairs(names) do
            local sensitive=name=='fam_events_queue.jsonl' or name=='jeff_v9_inflight.json' or name=='jeff_v9_pending_share.json'
            if sensitive and (credentialConflict or ambiguousOwner) then
                if existsFile(LEGACY_ROOT..name) or existsFile(LEGACY_ROOT..name..'.bak') then log('Migration skipped (token ownership conflict): '..name) end
            else
                ok,err=migrateOne(name); if not ok then return false,err end
            end
        end
        if not writeAtomic(marker,'done\n') then return false,'cannot_save_migration_marker' end
    end
    -- Recreate/update the cache automatically; never trust a different local bundle.
    if readExact(CA_FILE)~=EMBEDDED_CA then
        if not writeAtomic(CA_FILE,EMBEDDED_CA) or readExact(CA_FILE)~=EMBEDDED_CA then
            return false,'cannot_write_embedded_ca'
        end
    end
    return true
end
local function saveJson(path,t) local ok,b=pcall(json.encode,t); return ok and b and writeAtomic(path,b) or false end

local Storage={};Storage.__index=Storage
function Storage.new() return setmetatable({root=ROOT,token=TOKEN_FILE,settings=SETTINGS_FILE,queue=QUEUE,failed=FAILED,ca=CA_FILE,debug=debug},Storage) end
function Storage:initialize() return initStorage() end
function Storage:read(path) return readFile(path) end
function Storage:write(path,content) return writeAtomic(path,content) end
function Storage:saveJson(path,data) return saveJson(path,data) end
function Storage:loadToken()
 local raw=readFile(self.token) or ''
 local sealed=raw:match('^protected=([^\r\n]+)')
 if sealed then return require('JeffZamka.core.Secret').open(sealed) or '' end
 return trim(raw:match('token=([^\r\n]*)') or '')
end
function Storage:saveToken(token)
 local secret=require 'JeffZamka.core.Secret'
 local sealed=secret.seal(token)
 if not sealed or secret.open(sealed)~=token then return false end
 return writeAtomic(self.token,'protected='..sealed..'\n')
end
return Storage
