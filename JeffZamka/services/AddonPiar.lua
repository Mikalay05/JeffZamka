-- Optional entry point. The existing AutoPiar owns jobs and the shared list.
return {open=function(app)
 return {name='Автопиар',about='Каналы, расписание и общий список фраз.',service=function()return app.piar end}
end}
