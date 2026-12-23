local U=require 'JeffZamka.core.Util'
local Journals={};Journals.__index=Journals
Journals.combined={employment_history={'member_joined','organization_dismissal','member_left','rank_purchase','visa_issued','rank_promoted','rank_demoted','reprimand_given','reprimand_removed','org_mute','org_unmute'},family_cashflow={'family_deposit','family_withdrawal'}}
Journals.leaderTypes={
 {'organization_deposit','Пополнение организации'},{'organization_dismissal','Увольнение замом'},{'member_joined','Приём в организацию'},{'member_left','ПСЖ'},{'rank_purchase','Покупка ранга'},{'visa_issued','Выдача визы'},{'rank_promoted','Повышение'},{'rank_demoted','Понижение'},{'reprimand_given','Выдача выговора'},{'reprimand_removed','Снятие выговора'},{'org_mute','Мут'},{'org_unmute','Снятие мута'}
}
Journals.labels={member_joined='Принятие',organization_dismissal='Увольнение замом',member_left='ПСЖ',family_deposit='Пополнение',family_withdrawal='Снятие'}
Journals.catalog={
 {'employment_history','Трудовая книжка'},{'family_cashflow','Семейный склад (общий)'},
 {'family_deposit','Пополнения семьи'},{'family_withdrawal','Снятия семьи'},{'family_invite','Приглашения в семью'},
 {'organization_deposit','Пополнения организации'},{'organization_dismissal','Увольнения заместителем'},{'member_left','Увольнения ПСЖ'},
 {'member_joined','Приём в организацию'},{'rank_purchase','Продажи рангов'},{'visa_issued','Выдача виз'},
 {'rank_promoted','Повышения'},{'rank_demoted','Понижения'},{'reprimand_given','Выдача выговоров'},
 {'reprimand_removed','Снятие выговоров'},{'org_mute','Муты'},{'org_unmute','Снятие мутов'},{'access_audit','Аудит запросов'}
}
for _,j in ipairs(Journals.leaderTypes) do if not Journals.labels[j[1]] then Journals.labels[j[1]]=j[2] end end
function Journals.new(auth,http,debug) return setmetatable({auth=auth,http=http,debug=debug,states={}},Journals) end
function Journals:clear() self.states={} end
function Journals:load(id,filters,offset)
 if not self.auth:allows(id) then return end
 self.debug:trace('Journals.load','Запрос журнала',id)
 local state={loading=true,items={},offset=offset or 0,filters=filters};self.states[id]=state
 local gen=self.auth.generation
 local b={action='journal',journal=id,date_from=filters.from,date_to=filters.to,nick_query=filters.nick or '',actor_query=filters.actor or '',token_query=filters.token or '',report_query=filters.report or '',offset=state.offset,limit=25,event_filter=filters.event_filter or 'all',sort=filters.sort or 'date_desc'}
 self.http:request(self.auth.token,b,function(code,data)
  if gen~=self.auth.generation then return end
  self.auth:observe(code,data,'journal')
  if self.states[id]~=state then return end;state.loading=false
  if code==200 and data.success==true and data.journal==id and type(data.items)=='table' then state.items=data.items;state.count=tonumber(data.count) or 0;state.summary=type(data.summary)=='table' and data.summary or {};state.components=data.components or {}
  else
   state.hint=data._hint
   state.error='HTTP '..code..': '..U.present(data.error)
   self.debug:error('Journals.load','Ошибка получения журнала',id..' | '..state.error)
   if code==403 and data.error=='journal_access_denied' then self.auth.permissions[id]=nil end
  end
 end)
end
return Journals
