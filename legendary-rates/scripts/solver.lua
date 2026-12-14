-- Rates are expected values per minute. Row i of a roll matrix describes the
-- quality of one output from input tier i, including the chance of staying at i.
local M = {}

local modes = {direct = true, loop = true, strip = true, self = true, salvage = true}
local function amount(x)
  return type(x) == "number" and x >= 0 and x < math.huge
end

-- Normal use supplies the engine's get_roll_chances matrices. The optional
-- fraction + jump form is useful for callers with a simple linear quality chain.
local function matrix(n, given, q, jump)
  if not given then
    q = q or 0
    if not amount(q) or q > 1 then return nil end
    given = {}
    for i = 1, n do
      local left = q
      local row = {[i] = 1 - q}
      for j = i + 1, n - 1 do
        local onward = jump and jump[j] or 0
        if not amount(onward) or onward > 1 then return nil end
        row[j], left = left * (1 - onward), left * onward
      end
      row[n] = i == n and 1 or left
      given[i] = row
    end
  end

  local rows = {}
  for i = 1, n do
    if type(given[i]) ~= "table" then return nil end
    local row, sum = {}, 0
    for j = 1, n do
      local p = given[i][j] or 0
      if not amount(p) or (j < i and p > 0) then return nil end
      row[j], sum = p, sum + p
    end
    if math.abs(sum - 1) > 1e-6 then return nil end
    for j = i, n do row[j] = row[j] / sum end
    rows[i] = row
  end
  return rows
end

local arrays = {"crafts", "made", "recycled", "returned", "kept"}

-- solve returns a flow table, or nil plus invalid / unstable / unbounded.
-- fresh counts batches of new solid inputs, not all crafts (fluids are separate).
-- returned counts rolls *before* the per-item recycling output is applied.
function M.solve(s)
  local n, start, mode = s.n, s.start or 1, s.mode
  local y, back = s.yield, s.return_rate or 0
  if not modes[mode] or not amount(y) or not amount(back)
      or not amount(n) or n % 1 ~= 0 or not amount(start)
      or start % 1 ~= 0 or start < 1 or start > n then
    return nil, "invalid"
  end
  local C = matrix(n, s.craft_matrix, s.q, s.jump)
  local R = matrix(n, s.recycle_matrix, s.rq, s.jump)
  if not C or not R then return nil, "invalid" end

  local out = {fresh = 1, total_crafts = 0, total_recycled = 0}
  for _, field in ipairs(arrays) do out[field] = {} end

  -- Qualities never fall. In ascending order every inflow is already known
  -- except returns staying at the same tier. Sum that geometric series exactly.
  for i = 1, n do
    local craft_in, recycle_in = 0, 0
    for j = 1, i - 1 do
      craft_in = craft_in + out.crafts[j] * y * C[j][i]
      recycle_in = recycle_in + out.recycled[j] * R[j][i]
    end

    local recycle = mode == "strip" or mode == "salvage"
        or (i < n and (mode == "loop" or mode == "self"))
    local remake = mode == "loop" or (mode == "strip" and i < n)
    local to_craft = remake and back or 0
    local to_item = mode == "self" and back or 0
    local same = y * C[i][i]
    local fresh = i == start and 1 or 0
    local feed = craft_in + same * fresh + (same * to_craft + to_item) * recycle_in
    local gain = (same * to_craft + to_item) * R[i][i]
    local recycled = 0
    if recycle and feed > 0 then
      if i == start and R[i][i] == 1 and (mode == "self" or C[i][i] == 1)
          and math.abs(gain - 1) < 1e-12 then
        -- With existing inventory a perfect closed cycle consumes no fresh
        -- batches. Normalize to one recycled item instead of one fresh batch.
        recycled, fresh, out.fresh, out.closed = 1, 0, 0, true
      elseif gain >= 1 then
        return nil, "unstable"
      else
        recycled = feed / (1 - gain)
      end
    end

    local returned = recycle_in + recycled * R[i][i]
    local crafts = fresh + to_craft * returned
    local made = craft_in + same * crafts
    out.crafts[i], out.made[i] = crafts, made
    out.recycled[i], out.returned[i] = recycled, returned
    out.kept[i] = recycle and 0 or (made + to_item * returned)
    out.total_crafts = out.total_crafts + crafts
    out.total_recycled = out.total_recycled + recycled
  end

  -- The capacities apply across all tiers together, never once per quality.
  local scale = math.huge
  local loads = {craft_cap = out.total_crafts, craft_limit = out.total_crafts,
                 recycle_cap = out.total_recycled, feed_cap = out.fresh}
  for key, load in pairs(loads) do
    local cap = s[key]
    if not amount(load) or (cap ~= nil and cap ~= math.huge and not amount(cap)) then return nil, "invalid" end
    if cap and load > 0 then scale = math.min(scale, cap / load) end
  end
  if scale == math.huge then return nil, "unbounded" end
  out.fresh = out.fresh * scale
  out.total_crafts = out.total_crafts * scale
  out.total_recycled = out.total_recycled * scale
  for _, field in ipairs(arrays) do
    for i = 1, n do out[field][i] = out[field][i] * scale end
  end
  return out
end

return M
