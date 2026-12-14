-- Run with Lua 5.2 from the workspace root.
package.path = "legendary-rates/?.lua;" .. package.path
local solve = require("scripts.solver").solve
local checks = 0
local function eq(got, want)
  assert(math.abs(got - want) <= 1e-10 * math.max(1, math.abs(want)),
    string.format("got %.15g; expected %.15g", got, want))
  checks = checks + 1
end

-- Direct production with a nonuniform chance to skip each tier.
local d = assert(solve{mode = "direct", n = 4, q = .2, jump = {[2] = .5, [3] = .25},
  yield = 3, craft_cap = 120, craft_limit = 60, feed_cap = 80, recycle_cap = 0})
eq(d.fresh, 60)
eq(d.total_recycled, 0)
for i, x in ipairs{144, 18, 13.5, 4.5} do eq(d.kept[i], x) end

-- Engine matrices override the simplified roll input. The same set of
-- equipment should yield different results depending on what is recycled.
local s = {mode = "strip", start = 1, n = 2, q = 1, rq = 1,
  craft_matrix = {{.8, .2}, {0, 1}}, recycle_matrix = {{.5, .5}, {0, 1}},
  yield = 2, return_rate = .25, craft_cap = 10, recycle_cap = 100}
local o = assert(solve(s))
eq(o.fresh, 8)
eq(o.total_crafts, 10)
eq(o.total_recycled, 20)
eq(o.made[1], 16)
eq(o.returned[1], 8)
eq(o.returned[2], 12)
eq(o.kept[2], 0)
s.recycle_cap = 10
o = assert(solve(s))
eq(o.total_crafts, 5)
eq(o.returned[2], 6)
s.recycle_cap, s.craft_cap, s.mode = 100, 12, "loop"
o = assert(solve(s))
eq(o.fresh, 8)
eq(o.crafts[1], 10)
eq(o.crafts[2], 2)
eq(o.kept[2], 8)
eq(o.total_recycled, 16)
s.mode, s.craft_cap = "salvage", 10
o = assert(solve(s))
eq(o.fresh, 10)
eq(o.returned[2], 12)
eq(o.kept[2], 0)
s.mode = "self"
o = assert(solve(s))
eq(o.total_recycled, 128 / 7)
eq(o.returned[1], 64 / 7)
eq(o.kept[2], 44 / 7)
eq(o.fresh, 10)
s.start = 2
o = assert(solve(s))
eq(o.total_recycled, 0)
eq(o.kept[2], 20)
s.start, s.recycle_cap = 1, 0
eq(assert(solve(s)).total_crafts, 0)
s.recycle_cap, s.feed_cap = 100, 0
eq(assert(solve(s)).total_crafts, 0)

-- Full return of ingredients is well-defined when the initial inventory
-- simply circulates and no roll can elevate its quality.
local p = {mode = "strip", n = 2, yield = 4, return_rate = .25,
  craft_cap = 10, recycle_cap = 12, feed_cap = 0}
o = assert(solve(p))
assert(o.closed)
eq(o.fresh, 0)
eq(o.total_crafts, 3)
eq(o.total_recycled, 12)
eq(o.returned[2], 0)
p.rq, p.feed_cap = .5, 1
o = assert(solve(p))
eq(o.total_crafts, 2)
eq(o.total_recycled, 8)
eq(o.returned[2], 4)
p.rq, p.yield = 0, 5
local failed, reason = solve(p)
assert(not failed and reason == "unstable")
failed, reason = solve{n = 1, mode = "direct", yield = 1}
assert(not failed and reason == "unbounded")
failed, reason = solve{n = 1, mode = "direct", yield = 1, craft_cap = 1, craft_matrix = {{.4}}}
assert(not failed and reason == "invalid")

-- Regression fixture for the original spreadsheet's starter line.
o = assert(solve{mode = "strip", n = 5, start = 1, q = .125, rq = .1,
  jump = {0, .1, .1, .1}, yield = 1.5, return_rate = .25,
  craft_cap = 9, recycle_cap = 38.4})
eq(o.total_crafts, 9)
eq(o.total_recycled, 13.5)
eq(o.returned[5] * 5, .17882308784424186)
eq(o.returned[5] * .5, .017882308784424186)
eq(o.fresh * 20, 112.67882308784424)

-- Verify the mass balance independently for arbitrary non-geometric rolls.
local C = {{.5,.1,.1,.3},{0,.3,.1,.6},{0,0,.7,.3},{0,0,0,1}}
local R = {{.6,.15,.05,.2},{0,.2,.5,.3},{0,0,.35,.65},{0,0,0,1}}
for _, mode in ipairs{"direct", "strip", "loop", "salvage", "self"} do
  for start = 1, 4 do
    o = assert(solve{mode = mode, n = 4, start = start, craft_matrix = C, recycle_matrix = R,
      yield = 2.7, return_rate = .3, craft_cap = 117, recycle_cap = 98, feed_cap = 60})
    for i = 1, 4 do
      local made, ret = 0, 0
      for j = 1, 4 do
        made = made + o.crafts[j] * 2.7 * C[j][i]
        ret = ret + o.recycled[j] * R[j][i]
      end
      eq(o.made[i], made)
      eq(o.returned[i], ret)
      local remake = mode == "loop" or (mode == "strip" and i < 4)
      eq(o.crafts[i], (start == i and o.fresh or 0) + (remake and .3 * ret or 0))
      eq(o.kept[i] + o.recycled[i], made + (mode == "self" and .3 * ret or 0))
    end
    eq(math.max(o.total_crafts / 117, o.total_recycled / 98, o.fresh / 60), 1)
  end
end
print("solver: " .. checks .. " numerical checks passed")
