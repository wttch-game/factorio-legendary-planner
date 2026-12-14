-- Only ids and layout choices are presets. No production numbers live in the mod.
local solver = require("scripts.solver")
local M = {}

function M.qualities()
  local list, seen, q = {}, {}, prototypes.quality.normal
  while q and not seen[q.name] do
    list[#list + 1], seen[q.name] = q, true
    q = q.next
  end
  assert(#list > 0, "当前游戏没有普通品质。")
  return list
end

local function inv_kind(p)
  local inv = defines.inventory
  if p.type == "mining-drill" then return inv.mining_drill_modules end
  if p.type == "beacon" then return inv.beacon_modules end
  return inv.crafter_modules
end

function M.slots(id, grade)
  local p = prototypes.entity[id]
  if not p then return 0 end
  return p.get_inventory_size(inv_kind(p), grade) or 0
end

local function stage(machine, load)
  local slots = M.slots(machine, "normal")
  local s = {machine=machine, grade="normal", count=1, modules={},
    beacon={machine="beacon", grade="normal", count=0, id="speed-module-3",
      module_grade="normal", slots=M.slots("beacon", "normal")}}
  for i, id in ipairs({"quality-module-3","productivity-module-3","speed-module-3"}) do
    s.modules[i] = {id=id, grade="normal", count=load == ({"Q","P","S"})[i] and slots or 0}
  end
  return s
end

function M.new(v)
  local qs = M.qualities()
  return {recipe=v.recipe, mode=v.mode, start=v.top and qs[#qs].name or "normal",
    a=v.machine and stage(v.machine, v.load) or nil,
    r=stage("recycler", v.top and "S" or "Q"), caps={}, feed=60}
end

function M.compatible(p, recipe)
  local cats = p.crafting_categories or {}
  for _, k in ipairs(recipe.categories) do if cats[k] then return true end end
  return false
end

function M.machines(recipe)
  local found = {}
  for name, p in pairs(prototypes.get_entity_filtered{
      {filter="type",type="assembling-machine"}, {filter="type",type="furnace"}}) do
    if M.compatible(p,recipe) then found[#found+1]=name end
  end
  table.sort(found)
  return found
end

function M.source(c)
  local kind, id = c.recipe:match("^(%a+):(.+)$")
  if kind == "feed" then
    local item = assert(prototypes.item[id], "当前模组组合中找不到外供物品："..id)
    return {feed=true, name=item.localised_name, inputs={{type="item",name=id,amount=1}},
      outputs={{type="item",name=id,amount=1}}}
  elseif kind == "mine" then
    local res = assert(prototypes.entity[id], "当前模组组合中找不到资源："..id)
    local mine, inputs = res.mineable_properties, {}
    if mine.required_fluid and mine.fluid_amount then
      inputs[1]={type="fluid",name=mine.required_fluid,amount=mine.fluid_amount}
    end
    return {mine=res, name=res.localised_name, time=mine.mining_time, inputs=inputs,
      outputs=assert(mine.products, "资源没有采矿产物。")}
  end
  local r = assert(prototypes.recipe[c.recipe], "当前模组组合中找不到配方："..c.recipe)
  return {recipe=r, name=r.localised_name, time=r.energy, inputs=r.ingredients, outputs=r.products}
end

local function limit(x, range)
  if range then return math.min(range.high, math.max(range.low,x)) end
  return x
end

local function apply(total, effect, times)
  for _,k in ipairs({"speed","productivity","quality"}) do
    total[k] = total[k] + ((effect and effect[k]) or 0) * times
  end
end

local function module_effect(id, grade, receiver, recipe)
  local m = assert(prototypes.item[id], "插件不存在："..id)
  assert(m.type=="module","请选择插件物品。")
  local effects = m.get_module_effects(grade)
  local function check(target)
    local cat = target.allowed_module_categories
    assert(not cat or cat[m.category], "该设备或配方不支持所选插件类别："..id)
    local allowed = target.allowed_effects
    for key, bonus in pairs(effects) do
      if bonus>0 and key~="consumption" and key~="pollution" and allowed then
        assert(allowed[key],"该设备或配方不接受此插件效果："..id)
      end
    end
  end
  check(receiver)
  if recipe then check(recipe) end
  return effects
end

local function effects(player, s, p, recipe)
  local receiver = assert(p.effect_receiver,"所选设备没有效果接收器。")
  local e = {speed=0,quality=0,productivity=0}
  apply(e,receiver.base_effect,1)
  if receiver.uses_surface_effects then apply(e,player.surface.global_effect,1) end
  local used = 0
  for _,m in ipairs(s.modules) do
    if m.count>0 then
      assert(receiver.uses_module_effects, "该设备不能使用插件。")
      used = used + m.count
      apply(e,module_effect(m.id,m.grade,p,recipe),m.count)
    end
  end
  assert(used<=M.slots(s.machine,s.grade), "插件数超出槽位，请减少插件数量："..p.name)
  local b=s.beacon
  if b.count>0 and b.slots>0 then
    assert(receiver.uses_beacon_effects, "该设备不接受信标。")
    local beacon=assert(prototypes.entity[b.machine], "找不到信标。")
    assert(b.slots<=M.slots(b.machine,b.grade), "单塔插件数超出信标槽位。")
    local profile=beacon.profile
    local factor=beacon.distribution_effectivity +
      (beacon.distribution_effectivity_bonus_per_quality_level or 0)*prototypes.quality[b.grade].level
    if profile and #profile>0 then factor=factor*profile[math.min(#profile,b.count)] end
    local transmitted=module_effect(b.id,b.module_grade,beacon,recipe)
    apply(e,transmitted,b.count*b.slots*factor)
  end
  e.speed=limit(e.speed,receiver.speed_limits)
  e.quality=limit(e.quality,receiver.quality_limits)
  e.productivity=limit(e.productivity,receiver.productivity_limits)
  return e
end

local function capacity(player,s,src)
  if src.feed then return {quality=0,prod=0,cap=s.feed,speed=0} end
  local p = assert(prototypes.entity[s.machine],"找不到设备："..s.machine)
  local r = src.recipe
  if r then
    assert(M.compatible(p,r),"机器不能执行该配方，请更换设备："..p.name)
  else
    assert(p.type=="mining-drill" and p.resource_categories[src.mine.resource_category],
      "采矿机与矿种不匹配。")
  end
  local tech=0
  if r then
    local f=player.force.recipes[r.name]
    tech=f and f.productivity_bonus or 0
  elseif p.uses_force_mining_productivity_bonus then
    tech=player.force.mining_drill_productivity_bonus
  end
  local sp,prod,q
  if s.bound then
    local entity=s.bound
    assert(entity.valid and entity.force==player.force, "绑定设备已失效，请解除绑定。")
    if r then
      local current=entity.get_recipe()
      assert(not current or current.name==r.name,"绑定设备正在执行其他配方，请更换设备或解除绑定。")
    end
    local fx=entity.effects or {}
    sp=r and entity.crafting_speed or p.mining_speed*(1+(fx.speed or 0))
    prod=entity.productivity_bonus
    q=fx.quality or 0
  else
    local fx=effects(player,s,p,r)
    sp=(r and p.get_crafting_speed(s.grade) or p.mining_speed)*(1+fx.speed)
    prod=fx.productivity+tech
    q=fx.quality
  end
  prod=math.max(0,prod)
  if r then prod=math.min(r.maximum_productivity,prod) end
  assert(src.time>0 and sp>=0,"配方时间或机器速度无效。")
  return {quality=math.max(0,q),prod=prod,speed=sp,cap=s.count*sp*60/src.time,tech=tech}
end

local function matrix(qs, effect, force)
  local rows={}
  for i,q in ipairs(qs) do
    local chances
    if force and force.is_quality_unlocked(q.name)==false then
      chances={[q.name]=1}
    else
      chances=q.get_roll_chances(effect,force)
    end
    rows[i]={}
    for j,dest in ipairs(qs) do rows[i][j]=chances[dest.name] or 0 end
  end
  return rows
end

-- Each product of a modded recipe can have its own fixed quality or offset.
local function product_matrix(src,index,qs,effect,force)
  local v=src.outputs[index]
  local rows=matrix(qs,v.affected_by_quality==false and 0 or effect,force)
  if src.recipe and v.type=="item" and (v.quality_min or v.quality_max or (v.quality_change or 0)~=0) then
    local mapped={}
    for i,q in ipairs(qs) do
      local base=src.recipe.get_product_quality(index,q.name)
      for j,dest in ipairs(qs) do
        if base.name==dest.name then mapped[i]=rows[j] break end
      end
      assert(mapped[i] and mapped[i][i]~=nil,"产物品质不在当前品质链内。")
    end
    return mapped
  end
  return rows
end

local function amount(src,i,prod)
  if src.recipe then return src.recipe.get_product_amount(i,prod) end
  local v=src.outputs[i]
  local base=(v.amount or (v.amount_min+v.amount_max)/2)+(v.extra_count_fraction or 0)
  local probability=v.independent_probability or 1
  local shared=v.shared_probability
  if shared and shared.max and shared.min then probability=probability*(shared.max-shared.min) end
  return (base+math.max(0,base-(v.ignored_by_productivity or 0))*prod)*probability
end

local function recycling(player, c, item, src)
  local id=item.."-recycling"
  local r=assert(prototypes.recipe[id],"找不到该物品的回收配方："..id)
  local input=r.ingredients[1]
  assert(#r.ingredients==1 and input.name==item,"回收配方不是单一输入。")
  local b=capacity(player,c.r,{recipe=r,time=r.energy})
  b.cap=b.cap*input.amount
  b.recipe=r
  local back={}
  for i,v in ipairs(r.products) do
    assert(v.type=="item","暂不支持回收流体。")
    back[v.name]=(back[v.name] or 0)+r.get_product_amount(i,b.prod)/input.amount
  end
  b.amounts=back
  if c.mode=="self" then
    b.rate=assert(back[item],"该物品会拆成其他原料，请改用拆解或重制。")
  elseif c.mode=="strip" or c.mode=="loop" then
    local rate=math.huge
    for _,v in ipairs(src.inputs) do
      if v.type=="item" then rate=math.min(rate,(back[v.name] or 0)/v.amount) end
    end
    assert(rate>0 and rate<math.huge,"返料不能凑齐一批固体原料，请改用自回收或拆解。")
    b.rate=rate
  end
  return b
end

function M.calculate(player,c)
  local qs=M.qualities()
  local src=M.source(c)
  local ix
  for i,q in ipairs(qs) do if q.name==c.start then ix=i end end
  assert(ix,"当前游戏未找到所选品质，请重置预设。")
  local force
  if not c.preview then force=player.force end
  assert(not force or force.is_quality_unlocked(c.start)~=false,"进料品质尚未解锁，请降低进料品质或启用全品质预览。")
  if src.mine then assert(ix==1,"矿物从普通品质开始。") end
  if src.recipe and ix>1 then assert(src.recipe.can_set_quality,"配方不支持指定输入品质。") end
  local a=capacity(player,src.feed and c or c.a,src)
  local primary=1
  if src.recipe and src.recipe.main_product then
    for i,v in ipairs(src.outputs) do if v.name==src.recipe.main_product.name then primary=i end end
  end
  local main=assert(src.outputs[primary],"配方没有产物。")
  local b
  if c.mode~="direct" then
    assert(main.type=="item","流体不能作为回收目标。")
    b=recycling(player,c,main.name,src)
  end
  local spec={n=#qs,start=ix,mode=c.mode,yield=amount(src,primary,a.prod),
    craft_matrix=product_matrix(src,primary,qs,a.quality,force),craft_cap=a.cap,
    recycle_cap=b and b.cap,return_rate=b and b.rate,
    recycle_matrix=b and matrix(qs,b.quality,force)}
  for _,v in ipairs(src.inputs) do
    local cap=c.caps[v.name]
    if cap and cap>0 then
      local key=v.type=="fluid" and "craft_limit" or "feed_cap"
      spec[key]=math.min(spec[key] or math.huge,cap/v.amount)
    end
  end
  local flow,err=solver.solve(spec)
  assert(flow,"无法得到稳定流量，请检查配方、品质链与循环倍率。"..(err or ""))
  local outputs,inputs={},{}
  local function add(v,values)
    outputs[#outputs+1]={name=v.name,type=v.type,values=values}
  end
  for j,v in ipairs(src.outputs) do
    if j~=primary or (c.mode~="strip" and c.mode~="salvage") then
      local values={}
      local per=amount(src,j,a.prod)
      if v.type=="fluid" then values[1]=flow.total_crafts*per
      elseif j==primary then values=flow.kept
      else
        local chances=product_matrix(src,j,qs,a.quality,force)
        for t=1,#qs do
          values[t]=0
          for i=1,t do values[t]=values[t]+flow.crafts[i]*per*chances[i][t] end
        end
      end
      add(v,values)
    end
  end
  local spent={}
  for _,v in ipairs(src.inputs) do
    inputs[#inputs+1]={name=v.name,type=v.type,amount=v.amount,
      gross=v.amount*flow.total_crafts,net=v.amount*(v.type=="fluid" and flow.total_crafts or flow.fresh)}
    if v.type=="item" then spent[v.name]=v.amount end
  end
  if b then
    local seen={}
    for _,v in ipairs(b.recipe.products) do
      if not seen[v.name] and not (c.mode=="self" and v.name==main.name) then
        seen[v.name]=true
        local values,show={},false
        for i,rolls in ipairs(flow.returned) do
          local reuse=(c.mode=="loop" or (c.mode=="strip" and i<#qs))
          local per=b.amounts[v.name]-(reuse and b.rate*(spent[v.name] or 0) or 0)
          values[i]=math.max(0,per)*rolls
          show=show or per>1e-10
        end
        if show then add(v,values) end
      end
    end
  end
  return {a=a,b=b,src=src,outputs=outputs,inputs=inputs,flow=flow,qs=qs,spec=spec}
end

return M
