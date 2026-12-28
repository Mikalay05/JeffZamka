-- A local target for the current account. The server counters stay cumulative.
local G={}
function G.read(r,s)
 local goal=math.max(0,math.min(1440,tonumber(s.goalMinutes) or 120))
 local seconds=math.max(0,r.online-(s.activeOnly and r.afk or 0))
 local fraction=goal>0 and seconds/(goal*60) or 0
 return fraction,string.format('%s   %d / %d мин    %d%%',s.activeOnly and 'Активно' or 'В игре',
  math.floor(seconds/60),goal,math.floor(fraction*100)),goal
end
local function notice(a,r,now,title,s)
 local pct,text=G.read(r,s)
 a.congrats={owner=r.owner,nick=r.nick,title=title,day=r.day,expires=now+15,ratio=pct,text=text,
  result=string.format('Онлайн %d мин    АФК %d мин    Активно %d мин',math.floor(r.online/60),
   math.floor(r.afk/60),math.floor((r.online-r.afk)/60)),
  chats=string.format('Семья %d     Рация %d     Реклама %d',r.fam,r.radio,r.vr)}
end
function G.update(a,now)
 local s=a.app.window.settings
 local r=a.current
 a.hideGoal=not r or sampIsDialogActive() or (isPauseMenuActive and isPauseMenuActive())
 local last=a.goalRow
 a.goalRow=r
 if a.congrats and now>=a.congrats.expires then a.congrats=nil end
 if not r then a.goalBar=nil;return end
 local pct,text,goal=G.read(r,s)
 a.goalBar=goal>0 and {ratio=pct,text=text,owner=r.owner,nick=r.nick} or nil
 if goal==0 then a.congrats=nil;return end
 if last and last.owner==r.owner and last.nick==r.nick and last.day<r.day and last.online>0 then
  local ratio=G.read(last,s)
  notice(a,last,now,ratio>=1 and 'Поздравляем! Итоги дня' or 'Итоги дня',s)
 end
 if pct>=1 and not r.goalClaimed then
  r.goalClaimed=true;a.dirty=true;a:save()
  notice(a,r,now,'Поздравляем! Цель выполнена',s)
 end
end
function G.visible(w)
 local a=w.app.activity
 local user=w.app.auth
 local r=a and a.current
 if not r or not user.ok or not user.connected or r.owner~=user.id or w.settings.goalOverlay==false
    or w.open[0] or w.panel.open[0] or not a.goalBar or a.goalBar.owner~=r.owner or a.goalBar.nick~=r.nick then return false end
 if w.app.ledger.notice and w.app.ledger.notice.expires>os.time() then return false end
 return not a.hideGoal
end
function G.draw(w)
 local i=require 'mimgui'
 local U=require 'JeffZamka.core.Util'
 local a=w.app.activity
 local n=a.congrats
 local row=a.current
 if not row or not a.goalBar then return end
 if n and (n.owner~=row.owner or n.nick~=row.nick) then n=nil end
 local data=n or a.goalBar
 local width,height=getScreenResolution()
 local f=i.WindowFlags
 local ww=n and 425 or 275
 local s=w.settings
 local x=math.max(0,width-ww);local y=math.max(0,height-(n and 128 or 41))
 local function at(v,space,margin)
  return tonumber(v) and math.floor(math.max(0,math.min(100,tonumber(v)))*space/100) or math.max(0,space-margin)
 end
 i.SetNextWindowPos(i.ImVec2(at(s.goalX,x,18),at(s.goalY,y,66)),i.Cond.Always)
 i.SetNextWindowSize(i.ImVec2(ww,n and 128 or 41),i.Cond.Always)
 local visible=i.Begin('##JeffGoal',nil,f.NoTitleBar+f.NoResize+f.NoMove+f.NoInputs+f.NoSavedSettings+f.NoFocusOnAppearing)
 local ok,err=pcall(function()
  if not visible then return end
  if n then w.theme:text(U.utf(n.title..'   '..n.day),'positive') end
  i.ProgressBar(math.min(data.ratio,1),i.ImVec2(-1,21),U.utf(data.text))
  if n then i.TextUnformatted(U.utf(n.result));i.TextUnformatted(U.utf(n.chats)) end
 end)
 i.End()
 if not ok then w.settings.goalOverlay=false;w.app.debug:error('DailyGoal','Ошибка отображения',err) end
end
return G
