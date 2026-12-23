local ffi=require 'ffi'
local imgui=require 'mimgui'
local U=require 'JeffZamka.core.Util'
local Theme={};Theme.__index=Theme
Theme.fields={
 {'accent','Акцент / заголовки',{'CheckMark','SliderGrab'}},
 {'background','Фон окна',{'WindowBg','ChildBg','PopupBg','TitleBg','TitleBgCollapsed'}},
 {'panel','Фон полей',{'FrameBg'}},
 {'text','Основной текст',{'Text'}},
 {'muted','Вторичный текст',{'TextDisabled'}},
 {'button','Кнопки',{'Button','Header'}},
 {'hover','Наведение',{'ButtonHovered','HeaderHovered','FrameBgHovered'}},
 {'active','Нажатие',{'ButtonActive','HeaderActive','FrameBgActive','TitleBgActive'}},
 {'border','Разделители / границы',{'Border','Separator'}},
 {'positive','Приём / пополнение',{}},
 {'negative','Увольнение / снятие',{}},
 {'warning','Предупреждения',{}}
}
Theme.presets={
 {'Ночь',{'#49DACA','#101723','#1C2B3E','#EDF4FA','#95A9BD','#20334A','#2B4661','#185B61','#2D4057','#60DBAB','#FF8890','#F4C975'}},
 {'Графит',{'#60A5FA','#14181F','#252D39','#E8EDF5','#9BA8BA','#29384C','#395575','#2463A0','#3B4656','#4ADE80','#F87171','#FBBF24'}},
 {'Изумруд',{'#34D399','#111D1B','#23352F','#E9F5EF','#9CB8AD','#284A3E','#396753','#207852','#40574E','#4ADE80','#FB7185','#FBBF24'}},
 {'Фиолетовый',{'#B197FC','#1B1725','#30283D','#F3EDF9','#B3A5C6','#423458','#614A7C','#7443AF','#514361','#6EE7A0','#FB7185','#FACC15'}},
 {'Светлая',{'#1759A8','#F2F5FA','#FFFFFF','#202A39','#59687D','#D3E2F6','#B7D1F2','#A1C2E9','#BAC7D8','#127842','#B42336','#925900'}}
}
local function valid(s) return type(s)=='string' and s:match('^#%x%x%x%x%x%x$')~=nil end
local palette={}
local function color(s) if palette[s] then return palette[s] end;local v=imgui.ImVec4(tonumber(s:sub(2,3),16)/255,tonumber(s:sub(4,5),16)/255,tonumber(s:sub(6,7),16)/255,1);palette[s]=v;return v end
local function preset(i)
 local out={};for n,f in ipairs(Theme.fields) do out[f[1]]=Theme.presets[i][2][n] end;return out
end
local function buffer(s) local b=imgui.new.char[8]();ffi.copy(b,s,#s);return b end
function Theme.new(settings)
 local colors=preset(1);local saved=settings.theme
 if type(saved)=='table' then for _,f in ipairs(Theme.fields) do if valid(saved[f[1]]) then colors[f[1]]=saved[f[1]]:upper() end end
 elseif type(settings.accent)=='table' then
  local a=settings.accent;local function rgb(v)return math.floor(math.min(1,math.max(0,tonumber(v) or .5))*255+.5) end
  colors.accent=string.format('#%02X%02X%02X',rgb(a[1]),rgb(a[2]),rgb(a[3]))
 end
 local self=setmetatable({colors=colors,buffers={},status=''},Theme);self:edit(colors);return self
end
function Theme:edit(colors)
 for _,f in ipairs(Theme.fields) do self.buffers[f[1]]=buffer(colors[f[1]]) end
 self.status=''
end
function Theme:apply(colors) self.colors=colors;self:edit(colors) end
function Theme:pick(key) return color(self.colors[key]) end
function Theme:push()
 local n=0
 if not (imgui.PushStyleColor and imgui.PopStyleColor and imgui.Col) then return n end
 for _,f in ipairs(Theme.fields) do
  for _,key in ipairs(f[3]) do
   local id=imgui.Col[key];if id~=nil then imgui.PushStyleColor(id,color(self.colors[f[1]]));n=n+1 end
  end
 end
 return n
end
function Theme:pop(n) if n>0 then imgui.PopStyleColor(n) end end
function Theme:text(s,key,custom)
 local v=custom or self.colors[key]
 if valid(v) and imgui.Col and imgui.Col.Text~=nil and imgui.PushStyleColor and imgui.PopStyleColor then
  imgui.PushStyleColor(imgui.Col.Text,color(v));imgui.TextUnformatted(s);imgui.PopStyleColor(1)
 else imgui.TextUnformatted(s) end
end
function Theme:collect()
 local out={};for _,f in ipairs(Theme.fields) do
  local v=U.trim(ffi.string(self.buffers[f[1]]));if not valid(v) then self.status='Неверный HEX: '..f[2];return nil end
  out[f[1]]=v:upper()
 end;return out
end
function Theme:draw(onSave)
 imgui.TextUnformatted(U.utf('Выберите тему или задайте собственные HEX-цвета (#RRGGBB).'))
 for i,p in ipairs(Theme.presets) do
  if i>1 then imgui.SameLine() end
  if imgui.Button(U.utf(p[1]),imgui.ImVec2(130,26)) then self:edit(preset(i)) end
 end
 for _,f in ipairs(Theme.fields) do
  imgui.PushItemWidth(120);imgui.InputText('##theme_'..f[1],self.buffers[f[1]],ffi.sizeof(self.buffers[f[1]]));imgui.PopItemWidth();imgui.SameLine()
  local v=ffi.string(self.buffers[f[1]]);self:text(U.utf(f[2]),f[1],valid(v) and v or self.colors[f[1]])
 end
 if imgui.Button(U.utf('Применить и сохранить'),imgui.ImVec2(220,28)) then local c=self:collect();if c then onSave(c) end end
 imgui.SameLine();if imgui.Button(U.utf('Отменить изменения'),imgui.ImVec2(180,28)) then self:edit(self.colors) end
 imgui.SameLine();if imgui.Button(U.utf('Сбросить к ночной'),imgui.ImVec2(180,28)) then self:edit(preset(1)) end
 imgui.TextUnformatted(U.utf(self.status))
end
return Theme
