-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- Where to go for a step: the nearest mailbox, banker, auction house, the vendor who has the most of what's needed, an anvil, and the
-- best farming loop. EyeKneed knows all of these (user 2026-12-25: "eyekneed provide farming routes and npc locations").
local A = AltOrders
local D, S = A.Data, A.Scan
local L = {}
A.Places = L
local max, min = math.max, math.min

-- (its data is loaded on demand: asked before that, it would answer "nothing" and remember that)
local function eye(part)
  local e = _G.EyeKneed
  if type(e) ~= "table" or not e.ready or type(e[part]) ~= "table" then return nil end
  if type(e.Data) == "table" and e.Data.Load then local ok, there = pcall(e.Data.Load, e.Data); if not ok or not there then return nil end end
  return e[part]
end
L.Eye = eye
function L.Ready() return eye("Catalog") ~= nil end
-- where you stand: { i = continent, x, y } in the world's yards
function L.Here()
  for _, n in ipairs({ "EverArrow", "EyeKneed" }) do
    local e = _G[n]
    if type(e) == "table" and type(e.Data) == "table" and e.Data.PlayerPos then
      local ok, p = pcall(e.Data.PlayerPos, e.Data)
      if ok and type(p) == "table" and p.i and p.x then return p end
    end
  end
end
function L.Dist(a, b) if not a or not b or a.i ~= b.i then return 1e9 end return math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) end
-- about how long the trip takes, in seconds
local function trip(from, to)
  local d = L.Dist(from, to)
  if d < 400 then return d / 7 end
  local t = eye("Travel")
  if t and t.Estimate then local ok, v = pcall(t.Estimate, t, from, to); if ok and type(v) == "number" then return v end end
  return d < 1e9 and d / 7 or 3600
end
L.Trip = trip
local function find(q, from)
  if type(q) ~= "table" or not q.find then return {} end
  local ok, l = pcall(q.find, from)
  return ok and type(l) == "table" and l or {}
end
local function place(c)
  local key = c.id and "c" .. c.id or type(c.key) == "string" and c.key:match("^[co]%d+$") or nil
  local d = eye("Data")
  local ok, zone = pcall(d.ZoneName, d, c.pt)
  return { pt = c.pt, name = c.name, zone = ok and zone or nil, key = key, id = c.id }
end
-- the one of a list that's quickest to get to (the first few: it comes sorted by distance)
local function quickest(list, from, worth)
  local best, bt
  for i = 1, min(5, #list) do
    local c = list[i]
    if c.pt and not c.repBlock then
      local t = trip(from, c.pt) / (worth and worth(c) or 1)
      if not bt or t < bt then best, bt = c, t end
    end
  end
  return best and place(best) or nil
end
-- kind: "mail", "bank", "auction", "anvil", "forge"
function L.Find(kind, from)
  local c = eye("Catalog")
  if not c or not from then return nil end
  local ok, q = pcall(c.Get, c, kind)
  return ok and quickest(find(q, from), from) or nil
end
-- the vendor for a list { { item, n } }: { place, items = what of the list that one has }
function L.Vendor(list, from)
  local c = eye("Catalog")
  if not c or not from or not list[1] then return nil end
  local db = D.DB()
  local function has(npc) local out = {}; for _, w in ipairs(list) do for _, v in ipairs(db and db.vend[w.item] or {}) do if v == npc then out[#out + 1] = w break end end end return out end
  local ok, q = pcall(c.BuyQuery, list[1].item)
  local p = ok and quickest(find(q, from), from, function(x) return max(1, #has(x.id)) end)
  if not p then return nil end
  local items = has(p.id)
  return p, #items > 0 and items or { list[1] }
end

-- ------------------------------------------------------------------ farming loops
-- (EyeKneed loads ForeverDB's full data for them, 38 MB: only once you're really going to farm)
local allowed = false
function L.Allow() allowed = true end
function L.Loops() return allowed or rawget(_G, "ForeverDBFull") ~= nil end
local best = {}                          -- [item] = its loop (none isn't kept: a skill you learn opens some)
local function loop(item, from)
  if best[item] then return best[item] end
  local R = eye("Routes")
  if not R or not R.Build then return nil end
  local ok, list = pcall(R.Build, item)
  local top
  for _, r in ipairs(ok and type(list) == "table" and list or {}) do
    if not r.dungeon and r.stops and r.stops[1] and (not R.Need or R.Need(r)) then
      local miss = R.LevelMiss and R.LevelMiss(r, S.Me().level or 1) or 0
      local _, d = R.Entry(r, from)
      -- (as EyeKneed's farm list weighs them: what it gives, whether it fits your level, how far it is)
      local v = (r.score or 0) / (1 + miss) / (1 + (d or 20000) / 2500)
      if not top or v > top then top = v; best[item] = r end
    end
  end
  return best[item]
end
function L.Forget() best = {} end
A:On("PLAYER_LEVEL_UP", L.Forget)
-- the loops for a list { { item, n } }: { { route, goals = { { item, n } }, place }, ... }, none = what no loop is known for
function L.Farm(list, from)
  local R, legs, none, left = eye("Routes"), {}, {}, {}
  for _, w in ipairs(list) do left[#left + 1] = w end
  while left[1] do
    local w = table.remove(left, 1)
    local r = loop(w.item, from)
    if not r then none[#none + 1] = w
    else
      local goals, more = { { w.item, w.n } }, {}
      -- (herbs and ore of the same zone: one loop through all of them)
      if R.GATHER_KINDS and R.GATHER_KINDS[r.kind] then
        for i = #left, 1, -1 do
          local o = loop(left[i].item, from)
          if o and R.GATHER_KINDS[o.kind] and o.area == r.area then more[#more + 1] = left[i] end
        end
        if #more > 0 and R.Nearest then
          local ids = {}
          for i, m in ipairs(more) do ids[i] = m.item end
          local ok, l = pcall(R.Build, w.item, ids)
          local both = ok and type(l) == "table" and R.Nearest(l, r)
          if both then
            r = both
            for _, m in ipairs(more) do
              goals[#goals + 1] = { m.item, m.n }
              for i = #left, 1, -1 do if left[i] == m then table.remove(left, i) end end
            end
          end
        end
      end
      local k = R.Entry(r, from)
      legs[#legs + 1] = { route = r, goals = goals, place = { pt = R.Pt(r, k or 1), name = r.zone or "the loop", zone = r.zone } }
    end
  end
  return legs, none
end
