local W={}
local U=require 'JeffZamka.core.Util'
local errors={conflict='Данные изменены другим пользователем. Обновите карточку.',missing='Не найдено или нет доступа. Проверьте полный ID.',forbidden='Недостаточно прав.',proof='Нет такого подтверждения.',payment='Проверьте внесённую сумму и плательщика.',link='Подходит только ссылка https на i.ibb.co или ibb.co.',values='Проверьте суммы, ранг, срок и остаток.',id='Введите первые 8 символов или полный ID.',archived='Запись удалена.'}
function W.request(d,q)
 local a=d.app.auth
 if not a.ok or not a.connected then return end
 local key=q.action
 local s=d[key]
 if not s or s.busy then return end
 if key=='receipt' and not q.op then
  if d.app.window.page~='receipt' then s.origin=d.app.window.page end
  d:open('receipt')
  s.pendingPNG=nil;s.data=nil;s.form=nil;s.confirm=nil;s.query=nil;s.code=q.id
 end
 s.busy=true;s.note='Получаю данные...';s.next=os.time()+30
 local generation=a.generation
 d.app.http:request(a.token,q,function(code,r)
  if d[key]~=s or a.generation~=generation then return end
  s.busy=false
  if code~=200 or not r.success then
   s.note=errors[r.error] or 'HTTP '..code..' / '..U.present(r.error)
   if code==401 then a:observe(code,r) end
   if code==403 or r.error=='missing' then s.data=nil;s.form=nil end
   return
  end
  s.note=nil;s.data=r;s.form=nil;s.confirm=nil
  if key=='team' then s.member=q.member;s.days=q.days;s.next=os.time()+30
  else
   s.code=r.card.id;s.query=nil
   if q.op and q.op~='read' then
    s.note='Изменения сохранены. Обновите открытые отчёты.'
    d.reports.page=nil;d.profile.page=nil;d.app.ledger.page=nil
   end
  end
 end)
end
function W.tick(d)
 local w=d.app.window
 local s=d.team
 if w.open[0] and w.page=='team' and not s.busy and not s.confirm and os.time()>=(s.next or 0) and d.app.http:idle() then
  W.request(d,{action='team',days=s.days,member=s.member})
 end
end
return W
