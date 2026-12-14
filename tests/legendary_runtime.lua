-- Small runtime fixture. Game data used here deliberately differs from vanilla.
-- This file is never included in the distributable archive.
package.path="legendary-rates/?.lua;"..package.path
local checks=0
local function eq(got,want)
  checks=checks+1
  assert(math.abs(got-want)<1e-8,tostring(got).." != "..tostring(want))
end
defines={inventory={crafter_modules=1,mining_drill_modules=2,beacon_modules=3},events={}}
local names={"normal","uncommon","rare","epic","legendary"}
local qs={}
for i,name in ipairs(names) do
  qs[name]={name=name,level=i-1,localised_name=name,get_roll_chances=function(q,f)
    local n=f and f.max or #names
    if i>=n then return {[name]=1} end
    local row={[name]=1-q}
    for j=i+1,n-1 do row[names[j]]=q*.9 q=q*.1 end
    row[names[n]]=q
    return row
  end}
  if i>1 then qs[names[i-1]].next=qs[name] end
end
local force={recipes={},max=5}
force.is_quality_unlocked=function(id) return qs[id].level<force.max end
local p={force=force,index=1,surface={},display_scale=1,display_resolution={width=1440,height=900}}
local P={quality=qs,entity={},item={},recipe={},fluid={}}
prototypes=P
P.get_entity_filtered=function()
  return {["electromagnetic-plant"]=P.entity["electromagnetic-plant"],recycler=P.entity.recycler}
end
for _,m in ipairs({{"quality", {speed=-.05,quality=.025}},{"speed",{speed=.5,quality=-.025}},
    {"productivity",{productivity=.1,speed=-.15}}}) do
  P.item[m[1].."-module-3"]={type="module",category=m[1],localised_name=m[1],
    get_module_effects=function(grade)
      if grade=="legendary" and m[1]=="quality" then return {quality=.071,speed=-.05} end
      return m[2]
    end}
end
local function machine(name,cat,speed,slots,prod)
  local p={name=name,type="assembling-machine",localised_name=name,
    crafting_categories={[cat]=true},get_crafting_speed=function(q) return speed end,
    effect_receiver={uses_module_effects=true,uses_beacon_effects=true,uses_surface_effects=true,
      base_effect={productivity=prod},speed_limits={low=-.8,high=50},quality_limits={low=0,high=1}},
    get_inventory_size=function(kind,q) return slots end}
  P.entity[name]=p
  return p
end
machine("electromagnetic-plant","electronics",2,5,.5)
machine("recycler","recycling",.5,4,0)
local b=machine("beacon","beacon",0,2,0)
b.type="beacon"
b.profile={1,.672,.55,.5}
b.distribution_effectivity=1.5
b.distribution_effectivity_bonus_per_quality_level=.1
local function item(name,amount,kind)
  kind=kind or "item"
  P[kind][name]={localised_name=name}
  return {type=kind,name=name,amount=amount}
end
local function recipe(name,cat,time,inputs,outputs)
  local r={name=name,localised_name=name,energy=time,can_set_quality=true,
    categories={cat},ingredients=inputs,products=outputs,maximum_productivity=3,
    get_product_amount=function(i,prod) return outputs[i].amount*(1+prod) end}
  P.recipe[name]=r
  force.recipes[name]={enabled=true,productivity_bonus=0}
  return r
end
local blue=recipe("processing-unit","electronics",10,
 {item("green",20),item("red",2),item("acid",5,"fluid")},{item("processing-unit",1)})
local rr=recipe("processing-unit-recycling","recycling",.625,
 {item("processing-unit",1)},{item("green",5),item("red",.5)})
local M=require("scripts.model")
local routes=require("scripts.routes")
assert(#routes==56)
local variants=0
for _,route in ipairs(routes) do
  assert(#route.variants>0)
  for _,v in ipairs(route.variants) do
    assert(v.label and v.recipe and v.mode and v.load)
    variants=variants+1
  end
end
local c=M.new(routes[1].variants[1])
local function calc() return M.calculate(p,c) end
local res=calc()
eq(res.flow.total_crafts,9)
eq(res.flow.total_recycled,13.5)
eq(res.outputs[1].values[5],.178823087844242)
eq(res.outputs[2].values[5],.0178823087844242)
eq(res.inputs[3].net,45)
eq(res.inputs[1].net,112.678823087844)
c.caps.acid=5
eq(calc().flow.total_crafts,1)
c.caps={red=1}
eq(calc().inputs[1].net,10)
c.caps={}
force.max=3
eq(calc().outputs[1].values[5],0)
c.preview=true
eq(calc().outputs[1].values[5],.178823087844242)
force.max=5
c.a.modules[1].grade="legendary"
eq(calc().a.quality,.355)
c.a.modules[1].grade="normal"
c.a.beacon.count=2
eq(calc().a.speed,2*(.75+2*2*.5*.672*1.5))
c.a.beacon.count=4
c.r.beacon.count=4
eq(calc().outputs[1].values[5],0)
c.a.beacon.count=0
c.r.beacon.count=0
c.r.count=0
eq(calc().flow.total_crafts,0)
c.r.count=1
c.a.count=20
eq(calc().flow.total_recycled,38.4)
c.a.count=1
blue.energy=20
eq(calc().flow.total_crafts,4.5)
blue.energy=10
rr.products[1].amount=4
eq(calc().b.rate,.2)
rr.products[1].amount=5
force.recipes[blue.name].productivity_bonus=.4
eq(calc().a.prod,.9)
force.recipes[blue.name].productivity_bonus=0
c.a.modules[2].count=1
assert(not pcall(calc))
c.a.modules[2].count=0
c.a.bound={valid=true,get_recipe=function() return blue end,force=force,effects={quality=.123},productivity_bonus=1,crafting_speed=2.75}
eq(calc().a.prod,1)
eq(calc().a.quality,.123)
eq(calc().a.speed,2.75)
c.a.bound=nil
-- Feed and mining presets use the game-derived recycling rate and drill bonus.
local feed=recipe("spoilage-recycling","recycling",.1,
  {item("spoilage",1)},{item("spoilage",.31)})
local f=M.new(routes[31].variants[1])
f.feed=15
local input=M.calculate(p,f)
eq(input.b.rate,.31)
eq(input.flow.total_crafts,15)
assert(input.outputs[1].values[5]>0)
local drill=machine("big-mining-drill","basic-solid",1,4,0)
drill.type="mining-drill"
drill.resource_categories={["basic-solid"]=true}
drill.mining_speed=2
drill.uses_force_mining_productivity_bonus=true
force.mining_drill_productivity_bonus=.5
P.entity.coal={localised_name="coal",resource_category="basic-solid",
  mineable_properties={mining_time=3,products={item("coal",1)}}}
local ore=M.new(routes[4].variants[2])
local mined=M.calculate(p,ore)
eq(mined.flow.total_crafts,32)
eq(mined.a.prod,.5)
local direct=M.new(routes[1].variants[1])
direct.mode="direct"
direct.start="legendary"
eq(M.calculate(p,direct).outputs[1].values[5],13.5)
local function gui(opts)
  local g=opts or {}
  g.tags=g.tags or {}
  g.children={}
  g.valid=true
  g.style={}
  g.add=function(def)
    local el=gui(def)
    el.parent=g
    table.insert(g.children,el)
    if def.name then assert(not g[def.name]) g[def.name]=el end
    return el
  end
  g.clear=function()
    for _,el in ipairs(g.children) do el.destroy() end
    g.children={}
  end
  g.destroy=function()
    g.clear()
    g.valid=false
    if g.parent and g.name then g.parent[g.name]=nil end
  end
  return g
end
local function locate(root,key,side)
  if root.tags.lr_key==key and (not side or root.tags.side==side) then return root end
  for _,child in ipairs(root.children) do
    local obj=locate(child,key,side)
    if obj then return obj end
  end
end
p.gui={top=gui(),screen=gui()}
local mod_buttons=gui()
package.preload["__core__/lualib/mod-gui"]=function()
  return {button_style="mod_gui_button",get_button_flow=function() return mod_buttons end}
end
p.print=function(msg) error(msg) end
game={get_player=function() return p end,players={p}}
storage={lr_players={}}
log=print
local ui=require("scripts.gui")
p.gui.top.add{type="button",name="legendary_rates_open"}
ui.install(p)
assert(not p.gui.top.legendary_rates_open)
ui.install(p)
local function click(el) ui.event{player_index=1,element=assert(el)} end
click(mod_buttons.legendary_rates_open)
local frame=assert(p.gui.screen.legendary_rates_window)
local count=locate(frame,"count","a")
count.text="8"
click(count)
local cfg=storage.lr_players[1].builds["1/1"]
eq(cfg.a.count,8)
local choice=locate(frame,"mode")
choice.selected_index=1
click(choice)
assert(cfg.mode=="direct")
click(locate(frame,"reset"))
assert(storage.lr_players[1].builds["1/1"].mode=="strip")
p.selected={get_recipe=function() return blue,qs.normal end,name="electromagnetic-plant",type="assembling-machine",valid=true,force=force,
  prototype=P.entity["electromagnetic-plant"],quality=qs.normal,effects={},productivity_bonus=0,crafting_speed=2}
ui.bind{player_index=1}
assert(storage.lr_players[1].builds["1/1"].a.bound==p.selected)
click(locate(frame,"detach","a"))
click(locate(frame,"close"))
assert(not p.gui.screen.legendary_rates_window)
print("Runtime and GUI fixtures OK",checks,"numeric checks",#routes,"routes",variants,"variants")
