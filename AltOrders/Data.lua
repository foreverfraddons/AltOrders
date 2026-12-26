-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- What an item is, which recipe makes it and what that takes, where it comes from. Recipes: what the profession window said on any of
-- your characters (the game is right), else ForeverDB. Sources: ForeverDB; without it, from the kind of item.
local A = AltOrders
local D = {}
A.Data = D
local max, min = math.max, math.min

D.PROF = { [171] = "Alchemy", [164] = "Blacksmithing", [333] = "Enchanting", [202] = "Engineering", [182] = "Herbalism", [165] = "Leatherworking",
  [186] = "Mining", [393] = "Skinning", [197] = "Tailoring", [185] = "Cooking", [129] = "First Aid", [356] = "Fishing", [773] = "Inscription", [755] = "Jewelcrafting" }
D.PICON = { [171] = "Trade_Alchemy", [164] = "Trade_BlackSmithing", [333] = "Trade_Engraving", [202] = "Trade_Engineering", [182] = "Spell_Nature_NatureTouchGrow",
  [165] = "INV_Misc_ArmorKit_17", [186] = "Trade_Mining", [393] = "INV_Misc_Pelt_Wolf_01", [197] = "Trade_Tailoring", [185] = "INV_Misc_Food_15",
  [129] = "Spell_Holy_SealOfSacrifice", [356] = "Trade_Fishing", [773] = "INV_Inscription_Tradeskill01", [755] = "INV_Misc_Gem_01" }
function D.ProfIcon(line) return "Interface\\Icons\\" .. (D.PICON[line] or "INV_Misc_QuestionMark") end

-- the database, once it's loaded (Questicus loads it at login; else we ask for it, never in combat)
function D.DB()
  local db = rawget(_G, "ForeverDB")
  return type(db) == "table" and type(db.item) == "table" and db or nil
end
function D.Load()
  if D.DB() or A.InCombat() then return end
  local f = C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
  if f then pcall(f, "ForeverDB") end
end
local function row(name, id) local db = D.DB(); local t = db and db[name]; return type(t) == "table" and t[id] or nil end

-- ------------------------------------------------------------------ items
local asked = {}
-- name, quality, icon, whether the name is known
function D.Item(id)
  local f = C_Item and C_Item.GetItemInfo or GetItemInfo
  local name, _, q, _, _, _, _, _, _, icon = f(id)
  if type(name) == "string" and not A.Secret(name) then
    local s = A.db.items[id]
    if not s then s = {}; A.db.items[id] = s end
    s[1], s[2], s[3] = name, q, icon
    return name, q or 1, icon, true
  end
  if not asked[id] and C_Item and C_Item.RequestLoadItemDataByID then asked[id] = true; pcall(C_Item.RequestLoadItemDataByID, id) end
  local s, r = A.db.items[id], row("item", id)
  icon = s and s[3] or r and r[8] ~= 0 and r[8] or C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or 134400
  if s then return s[1], s[2] or 1, icon, true end
  if r and r[1] then return r[1], r[2] or 1, icon, true end
  return "Item " .. id, 1, icon, false
end
function D.Name(id) return (D.Item(id)) end
-- the name in its quality's colour
function D.Link(id)
  local n, q = D.Item(id)
  local c = A.T.Kit.Qual(q)
  return A.Color(A.T.ToHex(c), n)
end
function D.Class(id)
  local r = row("item", id)
  if r then return r[5], r[6], r[4] end
  local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  if f then local _, _, _, _, _, c, s = f(id); return c, s, nil end
end
-- the level it takes to use it; true after it: not known yet
function D.UseLevel(id)
  local r = row("item", id)
  local lv = select(5, (C_Item and C_Item.GetItemInfo or GetItemInfo)(id))
  if type(lv) == "number" and not A.Secret(lv) then return lv end
  return r and tonumber(r[3]) or 0, not r
end
-- where it's worn, as the game counts the slots (5 and 20 are both chests); 0: nowhere
local EQUIP = { INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_BODY = 4, INVTYPE_CHEST = 5, INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8,
  INVTYPE_WRIST = 9, INVTYPE_HAND = 10, INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12, INVTYPE_CLOAK = 16, INVTYPE_BAG = 18, INVTYPE_TABARD = 19, INVTYPE_ROBE = 20,
  INVTYPE_SHIELD = 14, INVTYPE_HOLDABLE = 23, INVTYPE_QUIVER = 18 }
function D.Slot(id)
  local r = row("item", id)
  if r and tonumber(r[7]) then return tonumber(r[7]) end
  local f = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
  local loc = f and select(4, f(id))
  return type(loc) == "string" and not A.Secret(loc) and EQUIP[loc] or 0
end
-- bound to whoever makes it or picks it up: it can't be mailed
function D.Binds(id)
  local f = C_Item and C_Item.GetItemInfo or GetItemInfo
  local b = select(14, f(id))
  return b == 1 or b == 4
end
for _, e in ipairs({ "GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
  A:On(e, function(id) if asked[id] then A.Throttle("names", 0.5, function() A:Send("AO_CHANGED") end) end end)
end

-- ------------------------------------------------------------------ recipes
-- { s = skill line, m = item, y = how many, re = { [item] = n }, n = name, e = it's an enchant }
local fromDB = {}
function D.Recipe(spell)
  local r = A.db.recipes[spell]
  if r then return r end
  r = fromDB[spell]
  if r then return r end
  local d = row("recipe", spell)
  if not d or type(d.re) ~= "table" then return nil end
  local c, sub = nil, nil
  if d.m then c, sub = D.Class(d.m) end
  r = { s = d.s, m = d.m, y = 1, re = d.re, e = d.s == 333 and (not d.m or c == 0 and sub == 6) or nil, guess = true }
  fromDB[spell] = r
  return r
end
function D.RecipeName(spell)
  local r = D.Recipe(spell)
  if r and r.n then return r.n end
  if r and r.m then return D.Name(r.m) end
  local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell)
  return type(n) == "string" and not A.Secret(n) and n or "Recipe " .. spell
end
-- every recipe of a profession the database has
function D.AllOf(line)
  local out, db = {}, D.DB()
  for spell, r in pairs(db and db.recipe or {}) do if r.s == line then out[#out + 1] = spell end end
  return out
end
-- the recipes that make an item: { spell, ... }
local made, madeN
function D.Makers(item)
  local n = 0
  for _ in pairs(A.db.recipes) do n = n + 1 end
  if D.DB() then n = n + 100000 end
  if made == nil or madeN ~= n then
    made, madeN = {}, n
    local function add(spell, m) if m then local l = made[m]; if not l then l = {}; made[m] = l end l[#l + 1] = spell end end
    for spell, r in pairs(A.db.recipes) do add(spell, r.m) end
    local db = D.DB()
    for spell, r in pairs(db and db.recipe or {}) do if not A.db.recipes[spell] then add(spell, r.m) end end
    for _, l in pairs(made) do table.sort(l) end
  end
  return made[item] or {}
end

-- ------------------------------------------------------------------ where it comes from
D.GATHER = { herb = { 182, "Herbalism", "gather" }, mine = { 186, "Mining", "mine" }, skin = { 393, "Skinning", "skin" }, fish = { 356, "Fishing", "fish" },
  de = { 333, "Enchanting", "disenchant" } }
local node, dust
local function index()
  local db = D.DB()
  if node or not db then return end
  node, dust = {}, {}
  local kind = { h = "herb", m = "mine", f = "fish" }
  -- (the first thing a node gives is what it's named after; the rest, gems and stones, come along)
  for _, r in pairs(db.gnode or {}) do
    local k = kind[r.k]
    if k then for _, it in ipairs(r.i or {}) do
      local o, sk = node[it], tonumber(r.sk) or 0
      if not o or o[1] == "fish" and k ~= "fish" or k ~= "fish" and sk < o[2] then node[it] = { k, sk } end
    end end
  end
  for _, loot in pairs(db.dloot or {}) do for _, l in ipairs(loot) do if type(l) == "table" and l[1] then dust[l[1]] = true end end end
end
-- how it's gathered: "herb", "mine", "skin", "fish", "de" and the skill that takes; "drop" = from creatures; nil = no way known
-- (the tables hold side finds too: a herb in a fishing pool's crate, cloth on something skinned. The kind of item decides then)
function D.Gather(item)
  index()
  local c, s, lv = D.Class(item)
  local k = node and node[item]
  local trade = c == 7
  if k and k[1] ~= "fish" then return k[1], k[2] end
  if trade and s == 9 then return "herb", max(1, (lv or 1) * 5 - 25) end
  if trade and s == 6 and row("skin", item) or not D.DB() and trade and s == 6 then
    -- (what a creature of that level takes)
    lv = lv or 10
    return "skin", max(1, min(300, lv <= 20 and (lv - 10) * 10 or lv * 5))
  end
  if dust and dust[item] or not D.DB() and trade and s == 12 then return "de", 1 end
  if k and trade and s == 8 then return "fish", 1 end
  if row("drop", item) or row("odrop", item) or row("skin", item) or not D.DB() and trade and s == 5 then return "drop" end
  if k then return "fish", 1 end
end
-- a vendor always has it (never one who sells a few at a time)
local stocked = {}
function D.Vendor(item)
  local v = stocked[item]
  if v == nil then
    if not D.DB() then return false end
    v = false
    -- (herbs, dust and the like: the few a vendor has are gone in no time)
    local g = D.Gather(item)
    if g and g ~= "drop" then stocked[item] = v return v end
    for _, npc in ipairs(row("vend", item) or {}) do
      local lim = row("vlim", npc)
      if not (lim and lim[item]) then
        local fac = row("nfac", npc)
        local n = row("npc", npc)
        if n and not tostring(n[2] or ""):find("Quartermaster", 1, true) then
          v = v or {}
          v[(fac == "A" or fac == "H") and fac or "AH"] = true
        end
      end
    end
    stocked[item] = v
  end
  return v
end
-- ... one who deals with that side
function D.VendorFor(item, side)
  local v = D.Vendor(item)
  return v and (v.AH or v[side == "Alliance" and "A" or "H"]) and true or false
end
-- the level it's found at, about
function D.Level(item) local _, _, lv = D.Class(item); return lv or 1 end

-- ------------------------------------------------------------------ what it's worth, what it takes to make it (in copper, for one)
local function auctionator(what, item)
  local x = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  local f = x and x["Get" .. what .. "PriceByItemID"]
  local ok, p = pcall(f or error, "AltOrders", item)
  return ok and type(p) == "number" and p > 0 and p or nil
end
-- whether there are auction prices at all: they are Auctionator's, from its last scan
function D.Auctions() local x = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1; return type(x and x.GetAuctionPriceByItemID) == "function" end
-- kept for a little while: one look at the page asks for the same materials over and over
local prices, costs, looked, mates = {}, {}, nil, {}
local function fresh() local now = GetTime(); if not looked or now - looked > 15 then prices, costs, looked, mates = {}, {}, now, A.Scan.List(A.me) end end
-- what the auction house gives for one, what a vendor gives; nil: nobody knows, or it can't be sold there
function D.Sells(item)
  local ah = not D.Binds(item) and auctionator("Auction", item) or nil
  local v = select(11, (C_Item and C_Item.GetItemInfo or GetItemInfo)(item))
  if type(v) ~= "number" or A.Secret(v) then v = (row("iprice", item) or {})[2] end
  v = tonumber(v) or 0
  return ah, v > 0 and v or nil
end
-- the higher of the two, and which one it is: "ah" / "vendor"
function D.Worth(item)
  local ah, v = D.Sells(item)
  if ah and ah >= (v or 0) then return ah, "ah" end
  if v then return v, "vendor" end
end
-- what a vendor who always has it takes for one
local function shop(item, side)
  local p = auctionator("Vendor", item)
  if p then return p end
  if not D.VendorFor(item, side) then return nil end
  local r = row("iprice", item)
  local buy, sell = tonumber(r and r[1]) or 0, tonumber(r and r[2]) or 0
  -- (vials, spices and the like: the database has the price of five)
  if sell > 0 and buy >= sell * 8 then buy = buy / 5 end
  return buy > 0 and buy or nil
end
-- the cheapest way to get one: from a vendor, at the auction house, or made by one of your characters; nil: no price known
local function price(item, side, seen, deep)
  local k = side .. item
  if prices[k] ~= nil then return prices[k] or nil end
  local best = shop(item, side)
  local ah = not D.Binds(item) and auctionator("Auction", item)
  if ah and (not best or ah < best) then best = ah end
  local cut = false
  if deep < 4 then
    for _, spell in ipairs(D.Makers(item)) do
      local can = false
      for _, id in ipairs(mates) do if A.Plan.Knows(id, spell) then can = true end end
      if can then
        local c, _, part = D.Cost(spell, side, seen, deep + 1)
        if part then cut = true end
        if c and (not best or c < best) then best = c end
      end
    end
  else cut = true end
  -- (a way that went round in circles or too deep says nothing about the next time)
  if not cut then prices[k] = best or false end
  return best, cut
end
-- what the materials for one cost; nil and how many of them have no price
function D.Cost(spell, side, seen, deep)
  if not deep then fresh() end
  side = side or (A.Scan.Me() or {}).side or "Horde"
  local k = side .. spell
  local e = costs[k]
  if e then return e[1], e[2] end
  local r = D.Recipe(spell)
  if not r then return nil, 1 end
  seen, deep = seen or {}, deep or 0
  if seen[spell] then return nil, 1, true end
  seen[spell] = true
  local sum, miss, cut = 0, 0, false
  for item, n in pairs(r.re) do
    local p, c = price(item, side, seen, deep)
    if c then cut = true end
    if p then sum = sum + p * n else miss = miss + 1 end
  end
  seen[spell] = nil
  sum = miss == 0 and sum / max(1, r.y or 1) or nil
  if not cut or deep == 0 then costs[k] = { sum, miss } end
  return sum, miss, cut
end
