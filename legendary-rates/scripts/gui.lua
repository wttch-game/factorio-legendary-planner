local model=require("scripts.model")
local routes=require("scripts.routes")
local mod_gui=require("__core__/lualib/mod-gui")
local M={}
local win="legendary_rates_window"
local action="legendary_rates_open"
local modes={"direct","loop","strip","self","salvage"}
local mode_names={"直产 · 全部分级","只拆低品质并重制","全拆 · 留最高级原料","非最高级自回收","全拆 · 全部出库"}
local gold={r=1,g=0.80,b=0.38}
local green={r=0.49,g=0.94,b=0.73}
local muted={r=0.73,g=0.78,b=0.84}
local red={r=1,g=0.55,b=0.42}
local function fmt(v)
  if v==0 then return "0" end
  if math.abs(v)<0.0001 then return string.format("%.3g",v) end
  return (string.format("%.5f",v):gsub("0+$",""):gsub("%.$",""))
end
local function pct(v) return fmt(v*100).."%" end
local function label(parent,caption,color,width)
  local obj=parent.add{type="label",caption=caption}
  if width then obj.style.width=width end
  if color then obj.style.font_color=color end
  return obj
end
local function line(parent)
  local row=parent.add{type="flow",direction="horizontal"}
  row.style.vertical_align="center"
  return row
end
local function tags(key,side,no)
  return {lr_key=key,side=side or "",no=no or 0}
end
local function button(parent,text,key,side)
  local obj=parent.add{type="button",caption=text,tags=tags(key,side)}
  obj.style.minimal_width=28
  return obj
end
local function field(parent,value,key,side,no,decimal,width)
  local obj=parent.add{type="textfield",text=tostring(value),numeric=true,
    allow_decimal=decimal or false,allow_negative=false,tags=tags(key,side,no)}
  obj.style.width=width or 55
  return obj
end
local function list(parent,items,index,width,key,side,no)
  local obj=parent.add{type="drop-down",items=items,selected_index=index,tags=tags(key,side,no)}
  obj.style.width=width
  return obj
end
local function quality(parent,id,width,key,side,no)
  local items,ix={},1
  for i,q in ipairs(model.qualities()) do
    items[i]={"","[quality="..q.name.."] ",q.localised_name}
    if id==q.name then ix=i end
  end
  return list(parent,items,ix,width,key,side,no)
end
local function select_item(parent,id,key,side,no)
  local obj=parent.add{type="choose-elem-button",elem_type="item",tags=tags(key,side,no)}
  obj.elem_filters={{filter="type",type="module"}}
  if prototypes.item[id] then obj.elem_value=id end
  obj.style.width=32
  obj.style.height=32
end

function M.install(player)
  local old=player.gui.top[action]
  if old then old.destroy() end
  local flow=mod_gui.get_button_flow(player)
  if not flow[action] then
    flow.add{type="sprite-button",name=action,style=mod_gui.button_style,
      sprite="item/quality-module-3",tooltip="传奇产线 · 计算产出、原料和回收负载\nAlt + Shift + L 绑定指向的机器"}
  end
end

local function state(player)
  local s=storage.lr_players[player.index]
  if not s then
    s={route=1,variant=1,builds={},variants={},preview=false}
    storage.lr_players[player.index]=s
  end
  local id=s.route.."/"..s.variant
  if not s.builds[id] then s.builds[id]=model.new(routes[s.route].variants[s.variant]) end
  local c=s.builds[id]
  c.preview=s.preview
  return s,c
end

local function setup_machine(parent,c,side)
  local s=c[side]
  local box=parent.add{type="frame",direction="vertical"}
  box.style.width=402
  local h=line(box)
  if not s then
    label(h,"外部供料  / 分",gold)
    field(h,c.feed,"feed",nil,nil,true,100)
    label(box,"从外部输入成品，仅计算回收工序。",muted)
    return
  end
  local title=side=="a" and "生产" or "回收"
  label(h,title,gold)
  local p=prototypes.entity[s.machine]
  label(h,p and p.localised_name or s.machine,nil,116)
  label(h,"台数",muted)
  field(h,s.count,"count",side)
  if s.bound then
    button(h,"解除绑定","detach",side)
    label(box,"按绑定实体的实际效果与台数折算。",green)
    label(box,"点击刷新可重新读取机器与信标。",muted)
    if not s.bound.valid then label(box,"设备已被移除。",red) end
    return
  end
  quality(h,s.grade,103,"grade",side)
  local row=line(box)
  label(row,"插件",muted,40)
  label(row,"数量",muted,50)
  label(row,"插件品质",muted,103)
  label(row,"可用槽位  "..model.slots(s.machine,s.grade),gold)
  for i,m in ipairs(s.modules) do
    row=line(box)
    select_item(row,m.id,"module",side,i)
    field(row,m.count,"qty",side,i)
    quality(row,m.grade,108,"modgrade",side,i)
    local item=prototypes.item[m.id]
    label(row,item and item.localised_name or m.id,nil,142)
  end
  local b=s.beacon
  row=line(box)
  label(row,"覆盖信标",muted)
  field(row,b.count,"towers",side)
  quality(row,b.grade,108,"towergrade",side)
  label(row,"座 / 台",muted)
  row=line(box)
  select_item(row,b.id,"broadcast",side)
  field(row,b.slots,"slots",side)
  quality(row,b.module_grade,108,"signalgrade",side)
  label(row,"每座插件",muted)
end

local function item_name(v)
  local obj=prototypes[v.type][v.name]
  return {"","["..v.type.."="..v.name.."] ",obj.localised_name}
end
local function status(parent,title,s,used,unit)
  local row=line(parent)
  label(row,title,gold,78)
  label(row,fmt(used).." / "..fmt(s.cap).." "..unit,green,230)
  label(row,"负载 "..(s.cap==0 and "—" or pct(used/s.cap)),muted,132)
  if s.speed>0 then
    label(row,"速度 "..fmt(s.speed),nil,115)
    label(row,"产能 +"..pct(s.prod),nil,111)
    label(row,"品质 "..pct(s.quality),s.quality>0 and green or muted)
  end
end

local function report(parent,player,c)
  parent.clear()
  local ok,res=pcall(model.calculate,player,c)
  if not ok then
    local msg=label(parent,"无法计算   "..tostring(res):gsub("^.*%.lua:%d+: ",""),red,776)
    msg.style.single_line=false
    return
  end
  local f,qs=res.flow,res.qs
  local head=line(parent)
  label(head,"产物出库  / 分",gold)
  label(head,"  最高品质",muted)
  label(head,qs[#qs].localised_name,green)
  if not c.preview and player.force.is_quality_unlocked(qs[#qs].name)==false then
    label(head,"  尚未解锁，最高品质产出为 0",red)
  end
  local t=parent.add{type="table",column_count=#qs+2}
  label(t,"物品",muted,176)
  for i,q in ipairs(qs) do label(t,q.localised_name,i==#qs and gold or muted,90) end
  label(t,"合计",muted,98)
  for _,v in ipairs(res.outputs) do
    label(t,item_name(v),nil,176)
    local sum=0
    for i=1,#qs do
      local val=v.values[i] or 0
      sum=sum+val
      label(t,v.type=="fluid" and "—" or fmt(val),i==#qs and gold or nil,90)
    end
    label(t,fmt(sum),green,98)
  end
  parent.add{type="line"}
  status(parent,res.src.feed and "投料" or "生产",res.a,f.total_crafts,res.src.feed and "件/分" or "次/分")
  if res.b then status(parent,"回收",res.b,f.total_recycled,"件/分") end
  if res.a.quality==0 and c.a and not c.a.bound and c.a.modules[1].count>0 and c.a.modules[1].id=="quality-module-3" then
    label(parent,"生产端升品率为 0，请检查速度插件及信标的品质惩罚。",red)
  end
  if res.b and res.b.quality==0 and not c.r.bound and c.r.modules[1].count>0 and c.r.modules[1].id=="quality-module-3" then
    label(parent,"回收端升品率为 0，请检查速度插件及信标的品质惩罚。",red)
  end
  if f.closed then label(parent,"等量闭环按已有启动库存计算。",gold) end
  if f.total_crafts==0 then label(parent,"没有流量，请检查机器台数与外部供料。",red) end
  for _,r in ipairs({res.src.recipe or false,res.b and res.b.recipe or false}) do
    if r and player.force.recipes[r.name] and not player.force.recipes[r.name].enabled then
      label(parent,{"","配方尚未解锁，按规划值显示   ",r.localised_name},gold)
    end
  end
  if #res.inputs>0 then
    label(parent,"原料  / 分     ·     已扣除自动重制消耗的返料，其他副产物分列",gold)
    t=parent.add{type="table",column_count=5}
    for _,title in ipairs({"原料","单次需求","工序总需","内部回流","外部需求"}) do label(t,title,muted,148) end
    for _,v in ipairs(res.inputs) do
      label(t,item_name(v),nil,148)
      label(t,fmt(v.amount))
      label(t,fmt(v.gross))
      label(t,fmt(v.gross-v.net))
      label(t,fmt(v.net),green)
    end
  end
  if res.b then
    label(parent,"按进料品质拆分  / 分     ·     各品质共用设备产能",gold)
    t=parent.add{type="table",column_count=5}
    for _,title in ipairs({"品质","生产次数","主产物毛产","送入回收机","主产物留存"}) do label(t,title,muted,148) end
    for i,q in ipairs(qs) do
      label(t,q.localised_name)
      for _,arr in ipairs({f.crafts,f.made,f.recycled,f.kept}) do label(t,fmt(arr[i])) end
    end
  end
  label(parent,"长期期望值，假定满电、持续供料、无物流与腐败损耗。配方切换时间未计入。",muted)
end
local function render(player)
  local s,c=state(player)
  local frame=player.gui.screen[win]
  if not frame then
    frame=player.gui.screen.add{type="frame",name=win,direction="vertical"}
    frame.auto_center=true
    player.opened=frame
  else frame.clear() end
  local w=math.min(866,math.floor(player.display_resolution.width/player.display_scale)-42)
  local h=math.min(785,math.floor(player.display_resolution.height/player.display_scale)-56)
  local title=line(frame)
  label(title,"传奇产线   /   每分钟速率",gold)
  title.add{type="empty-widget"}.style.horizontally_stretchable=true
  title.style.width=w
  title.add{type="checkbox",caption="全品质预览",state=s.preview,tags=tags("preview"),
    tooltip="只放开品质限制，配方科技加成仍来自当前阵营。"}
  button(title,"刷新","refresh")
  button(title,"重置","reset")
  button(title,"关闭","close")
  local pane=frame.add{type="scroll-pane",name="body"}
  pane.style.width=w
  pane.style.height=h-50
  local body=pane.add{type="flow",name="content",direction="vertical"}
  local header=line(body)
  local names,variants={},{}
  for i,r in ipairs(routes) do names[i]=string.format("%02d   %s",i-1,r.name) end
  for i,v in ipairs(routes[s.route].variants) do variants[i]=v.label end
  list(header,names,s.route,235,"route")
  list(header,variants,s.variant,280,"variant")
  local index=1
  for j,key in ipairs(modes) do if c.mode==key then index=j end end
  list(header,mode_names,index,226,"mode")
  local ok,src=pcall(model.source,c)
  local row=line(body)
  label(row,"配方",muted)
  local picker=row.add{type="choose-elem-button",elem_type="recipe",tags=tags("recipe"),
    tooltip="选择游戏内任意已显示配方，改为直产。重置可恢复当前路线。"}
  if ok and src.recipe then picker.elem_value=c.recipe end
  label(row,ok and src.name or c.recipe,nil,160)
  if ok and src.recipe then
    local ids=model.machines(src.recipe)
    local items,ix={},0
    for j,id in ipairs(ids) do
      items[j]=prototypes.entity[id].localised_name
      if id==c.a.machine then ix=j end
    end
    if #ids>0 then list(row,items,ix,180,"machine") end
  end
  if ok and src.time then label(row,fmt(src.time).." 秒/次",muted) end
  label(row,"进料",muted)
  quality(row,c.start,116,"start")
  local boxes=line(body)
  boxes.style.vertical_align="top"
  setup_machine(boxes,c,"a")
  if c.mode~="direct" then setup_machine(boxes,c,"r") end
  if ok and not src.feed and #src.inputs>0 then
    label(body,"外部供料上限  / 分     ·     0 表示不限",muted)
    local fields=body.add{type="table",column_count=math.min(3,#src.inputs)}
    for i,v in ipairs(src.inputs) do
      row=line(fields)
      label(row,item_name(v),nil,145)
      field(row,c.caps[v.name] or 0,"cap",nil,i,true,100)
    end
  end
  body.add{type="line"}
  report(body.add{type="flow",name="results",direction="vertical"},player,c)
  label(body,"Alt + Shift + L 绑定鼠标指向的设备。刷新时读取其插件与信标的实际效果。",muted)
end

function M.close(player)
  local frame=player.gui.screen[win]
  if frame then frame.destroy() end
end

local function change(player,el)
  if el.name==action then
    if player.gui.screen[win] then M.close(player) else render(player) end
    return
  end
  local t=el.tags
  local key=t.lr_key
  local frame=player.gui.screen[win]
  if not key or not frame then return end
  if key=="close" then M.close(player) return end
  local s,c=state(player)
  local side=c[t.side]
  if el.type=="textfield" then
    local v=tonumber(el.text)
    if el.text=="" then v=0 end
    if not v or v<0 or v>1e12 then
      local results=frame.body.content.results
      results.clear()
      label(results,"请输入有效非负数（不超过 10¹²）。",red)
      return
    end
    if key=="cap" then c.caps[model.source(c).inputs[t.no].name]=v
    elseif key=="feed" then c.feed=v
    elseif key=="count" then side.count=v
    elseif key=="qty" then side.modules[t.no].count=v
    elseif key=="slots" then side.beacon.slots=v
    elseif key=="towers" then side.beacon.count=v end
    report(frame.body.content.results,player,c)
    return
  end
  local ix=el.type=="drop-down" and el.selected_index or 0
  local q=model.qualities()[ix]
  if key=="route" then
    s.route=ix
    s.variant=s.variants[ix] or 1
  elseif key=="variant" then
    s.variant=ix
    s.variants[s.route]=ix
  elseif key=="mode" then c.mode=modes[ix]
  elseif key=="reset" then s.builds[s.route.."/"..s.variant]=nil
  elseif key=="preview" then s.preview=el.state
  elseif key=="recipe" and el.elem_value then
    local id=el.elem_value
    local r=prototypes.recipe[id]
    local machines=model.machines(r)
    if #machines==0 then player.print("没有可执行该配方的制造机。")
    else
      local v={recipe=id,machine=machines[1],mode="direct",load=""}
      s.builds[s.route.."/"..s.variant]=model.new(v)
    end
  elseif key=="machine" then
    c.a.machine=model.machines(prototypes.recipe[c.recipe])[ix]
    c.a.bound=nil
  elseif key=="start" then c.start=q.name
  elseif key=="grade" then side.grade=q.name
  elseif key=="modgrade" then side.modules[t.no].grade=q.name
  elseif key=="towergrade" then side.beacon.grade=q.name
  elseif key=="signalgrade" then side.beacon.module_grade=q.name
  elseif key=="module" then
    if el.elem_value then side.modules[t.no].id=el.elem_value else side.modules[t.no].count=0 end
  elseif key=="broadcast" then
    if el.elem_value then side.beacon.id=el.elem_value else side.beacon.count=0 end
  elseif key=="detach" then side.bound=nil end
  render(player)
end

local function bind(player)
  local _,c=state(player)
  local e=player.selected
  if not e or not e.valid or e.force~=player.force then
    player.print("请将鼠标指向本阵营的生产设备或回收机，再按 Alt + Shift + L。")
    return
  end
  local a
  if e.name=="recycler" and c.mode~="direct" then a=c.r
  elseif c.a then
    local src=model.source(c)
    if src.recipe and (e.type=="assembling-machine" or e.type=="furnace")
        and model.compatible(e.prototype,src.recipe) then
      a=c.a
    elseif src.mine and e.type=="mining-drill" and e.prototype.resource_categories[src.mine.resource_category] then
      a=c.a
    end
  end
  if not a then player.print("设备不适用于当前工序，请先选择对应路线。") return end
  if e.type=="assembling-machine" or e.type=="furnace" then
    local current,grade=e.get_recipe()
    if current and a==c.a and current.name==c.recipe and grade and c.mode=="direct" then c.start=grade.name end
  end
  a.bound=e
  a.machine=e.name
  a.grade=e.quality.name
  render(player)
end

local function guard(player,fn,...)
  local ok,err=pcall(fn,player,...)
  if not ok then
    log("[legendary-rates] "..tostring(err))
    player.print("传奇产线 · "..tostring(err))
    M.close(player)
  end
end

function M.event(event)
  local el=event.element
  if el and el.valid and (el.name==action or el.tags.lr_key) then
    guard(game.get_player(event.player_index),change,el)
  end
end
function M.closed(event)
  local el=event.element
  if el and el.valid and el.name==win then el.destroy() end
end
function M.bind(event) guard(game.get_player(event.player_index),bind) end
return M
