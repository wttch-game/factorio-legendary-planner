-- Ordered like the workbook. These are UI presets only: all rates, recipe
-- ingredients, effects, qualities and machine limits come from the active game.
local emp, asm, foundry = "electromagnetic-plant", "assembling-machine-3", "foundry"
local bio, cryo, chem = "biochamber", "cryogenic-plant", "chemical-plant"

local function route(name, ...)
  return {name = name, variants = {...}}
end

local function variant(recipe, machine, mode, load, top, label)
  return {recipe = recipe, machine = machine, mode = mode, load = load, top = top, label = label}
end

local function upgrade(recipe, machine, mode, label)
  return variant(recipe, machine, mode, "Q", false, label)
end

local function direct(recipe, machine, load, label)
  return variant(recipe, machine, "direct", load, true, label or "传奇直产")
end

local function mining(resource, mode, label)
  return upgrade("mine:" .. resource, "big-mining-drill", mode, label)
end

local function breakdown(item, label)
  return variant("feed:" .. item, false, "salvage", "S", true, label)
end

local function circuits(title, recipe, primary)
  local loop = upgrade(recipe, emp, "loop", "同级回收重制")
  local full = direct(recipe, emp, primary)
  if primary == "S" then return route(title, loop, full) end
  return route(title, full, loop)
end

local function biological(title, recipe)
  return route(title, upgrade(recipe, bio, "direct", "品质分级"), direct(recipe, bio, "P"))
end

local function lds(title)
  return route(title,
    variant("casting-low-density-structure", foundry, "salvage", "P", true, "铸造轻质框架后拆解"),
    breakdown("low-density-structure", "外供传奇轻质框架"))
end

local function crushing(title, kind)
  local recipe = kind .. "-asteroid-crushing"
  return route(title,
    upgrade("advanced-" .. recipe, "crusher", "direct", "高级破碎"),
    upgrade(recipe, "crusher", "direct", "普通破碎"),
    direct("advanced-" .. recipe, "crusher", "P", "传奇星块高级破碎"))
end

return {
  -- 00 · Starter, followed by the 55 workbook rows.
  route("入门 · 传奇绿板和红板",
    upgrade("processing-unit", emp, "strip", "电磁工厂合成蓝板 · 全拆重制"),
    upgrade("processing-unit", asm, "strip", "组装机合成蓝板 · 全拆重制")),
  -- 01–05
  circuits("产能插件3", "productivity-module-3", "S"),
  circuits("品质插件3", "quality-module-3", "S"),
  route("煤炭", mining("coal", "self", "品质采矿及自回收"), mining("coal", "direct", "仅采矿")),
  route("塑料", direct("plastic-bar", cryo, "P", "低温工厂直产"), direct("plastic-bar", chem, "P", "化工厂直产")),
  route("方解石", mining("calcite", "self", "品质采矿及自回收"), mining("calcite", "direct", "仅采矿")),
  -- 06–10
  route("铁板", upgrade("casting-iron-gear-wheel", foundry, "salvage", "铸造齿轮后拆解"),
    breakdown("iron-gear-wheel", "外供传奇齿轮"), upgrade("casting-iron", foundry, "direct", "直接铸铁")),
  route("铁齿轮", upgrade("casting-iron-gear-wheel", foundry, "direct", "品质铸造"), direct("iron-gear-wheel", asm, "P")),
  route("轻质框架 LDS", direct("casting-low-density-structure", foundry, "P", "铸造直产"),
    direct("low-density-structure", asm, "P", "组装直产")),
  lds("铜板"),
  lds("钢板"),
  -- 11–15
  route("碳", direct("carbon", cryo, "P", "低温工厂直产"), direct("carbon", chem, "P", "化工厂直产")),
  route("钨矿石", mining("tungsten-ore", "self", "品质采矿及自回收"), mining("tungsten-ore", "direct", "仅采矿")),
  route("碳化钨", upgrade("tungsten-carbide", asm, "self", "品质制造及自回收"), direct("tungsten-carbide", asm, "P")),
  route("铸造厂", direct("foundry", foundry, "S")),
  route("大型采矿机", direct("big-mining-drill", foundry, "S")),
  -- 16–20
  circuits("铜线", "copper-cable", "P"),
  circuits("绿板", "electronic-circuit", "P"),
  circuits("红板", "advanced-circuit", "P"),
  circuits("蓝板", "processing-unit", "P"),
  circuits("速度插件3", "speed-module-3", "S"),
  -- 21–25
  route("传奇 HUB", direct("assembling-machine-3", asm, "S", "自选配方 · 示例组装机3")),
  route("钬板", upgrade("holmium-plate", asm, "self", "组装机生产及自回收"),
    upgrade("holmium-plate", foundry, "self", "铸造厂生产及自回收")),
  route("超导体", upgrade("superconductor", emp, "self", "品质制造及自回收"), direct("superconductor", emp, "P")),
  circuits("超级电容", "supercapacitor", "P"),
  route("电磁工厂", direct("electromagnetic-plant", emp, "S")),
  -- 26–30
  route("果肉 / 果冻",
    upgrade("yumako-processing", bio, "direct", "果肉分级"), upgrade("jellynut-processing", bio, "direct", "果冻分级"),
    direct("yumako-processing", bio, "P", "传奇果肉"), direct("jellynut-processing", bio, "P", "传奇果冻")),
  biological("生物通量", "bioflux"),
  biological("塑料（再生路线）", "bioplastic"),
  biological("硫磺", "biosulfur"),
  route("变质物", upgrade("feed:spoilage", false, "self", "变质物流入及自回收")),
  -- 31–35
  biological("碳（再生路线）", "burnt-spoilage"),
  route("碳纤维", upgrade("carbon-fiber", bio, "self", "品质制造及自回收"), direct("carbon-fiber", bio, "P")),
  biological("五足虫卵", "pentapod-egg"),
  route("堆叠机械臂", direct("stack-inserter", asm, "S"), upgrade("stack-inserter", asm, "loop", "同级回收重制")),
  route("钨板", direct("tungsten-plate", foundry, "P")),
  -- 36–40
  route("锂", direct("lithium", cryo, "P")),
  route("锂板", direct("lithium-plate", "electric-furnace", "P")),
  route("量子处理器", direct("quantum-processor", emp, "P")),
  route("电池", direct("battery", cryo, "P", "低温工厂直产"), direct("battery", chem, "P", "化工厂直产"),
    upgrade("battery", cryo, "loop", "同级回收重制")),
  route("电机", direct("engine-unit", asm, "P"), upgrade("engine-unit", asm, "loop", "同级回收重制")),
  -- 41–45
  route("电动机", direct("electric-engine-unit", asm, "P"), upgrade("electric-engine-unit", asm, "loop", "同级回收重制")),
  route("撕咬虫卵", upgrade("feed:biter-egg", false, "self", "外供虫卵自回收")),
  route("铀矿 / 铀同位素", upgrade("uranium-processing", "centrifuge", "direct", "铀矿离心分级"),
    mining("uranium-ore", "direct", "铀矿开采"), direct("uranium-processing", "centrifuge", "P", "传奇铀矿离心")),
  route("废料副产物", upgrade("scrap-recycling", "recycler", "direct", "废料回收分级"),
    mining("scrap", "direct", "废料开采"), direct("scrap-recycling", "recycler", "S", "传奇废料回收")),
  route("机甲护甲", direct("mech-armor", asm, "S")),
  -- 46–50
  route("生物室", direct("biochamber", bio, "S", "生物室直产"), direct("biochamber", asm, "S", "组装机直产")),
  biological("火箭燃料", "rocket-fuel-from-jelly"),
  route("铁矿 / 铜矿（细菌）", upgrade("iron-bacteria-cultivation", bio, "direct", "铁细菌培养"),
    upgrade("copper-bacteria-cultivation", bio, "direct", "铜细菌培养"),
    direct("iron-bacteria-cultivation", bio, "P", "传奇铁细菌"), direct("copper-bacteria-cultivation", bio, "P", "传奇铜细菌")),
  route("绿色传送带", direct("turbo-transport-belt", foundry, "S")),
  route("低温工厂", direct("cryogenic-plant", asm, "S", "组装机直产"), direct("cryogenic-plant", cryo, "S", "低温工厂直产")),
  -- 51–55
  route("聚变设备", direct("fusion-reactor", cryo, "S", "聚变反应堆"), direct("fusion-generator", cryo, "S", "聚变发电机")),
  route("电磁炮 / 炮塔", direct("railgun", cryo, "S", "电磁炮"), direct("railgun-turret", cryo, "S", "电磁炮塔")),
  crushing("铁矿 / 铜矿（太空）", "metallic"),
  crushing("碳 / 硫磺（太空）", "carbonic"),
  crushing("冰 / 方解石（太空）", "oxide")
}
