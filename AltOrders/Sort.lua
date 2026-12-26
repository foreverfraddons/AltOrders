-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- How the things that can be made are sorted for the New order page (the author, 2026-12-25: groups like in the profession windows; "for cooking sort
-- it by stat benefits and for alchemy sort it by type ... one of each without overlapping the buffs, enchanting is good by slot").
local A = AltOrders
local D = A.Data
local O = {}
A.Sort = O
local min, max = math.min, math.max

-- ------------------------------------------------------------------ what a food or an elixir gives: from the game's own tooltip
-- { label, words in small letters, ... }: the order is the order of the groups. Words that hold other ones come first
local STATS = {
  { "Strength", "strength" }, { "Agility", "agility" }, { "Intellect", "intellect" }, { "Stamina", "stamina" }, { "Spirit", "spirit" },
  { "Attack power", "attack power" }, { "Physical damage", "physical damage" },
  { "Spell power", "damage and healing done", "spell damage", "spell power", "damage done by magical spells", "damage done by spells" }, { "Healing power", "healing done", "healing power" },
  { "Fire damage", "fire spell damage", "fire damage", "damage done by fire" }, { "Frost damage", "frost spell damage", "frost damage", "damage done by frost" },
  { "Shadow damage", "shadow spell damage", "shadow damage", "damage done by shadow" }, { "Nature damage", "nature spell damage", "nature damage", "damage done by nature" },
  { "Holy damage", "holy spell damage", "holy damage", "damage done by holy" }, { "Arcane damage", "arcane spell damage", "arcane damage", "damage done by arcane" },
  { "Critical strike", "critically hit", "critical hit", "critical strike", "crit chance" }, { "Hit", "hit chance", "chance to hit" }, { "Haste", "haste", "attack speed" },
  { "Health", "maximum health" }, { "Mana", "maximum mana" }, { "Armor", "armor" }, { "Defense", "defense" }, { "Dodge", "dodge" }, { "Resistances", "resistance", "resistances" },
  { "Health regeneration", "health" }, { "Mana regeneration", "mana" }, { "Fishing", "fishing" }, { "Movement speed", "movement speed", "run speed" },
}
local RANK = {}
for i, s in ipairs(STATS) do RANK[s[1]] = i end
-- the number that goes with the words from i to j: "strength and agility by 18", "25 strength and 10 stamina", "agility and intellect"
-- (never past another verb: "gain 25 agility and increase your chance to ... by 2")
local function verb(s) s = s:gsub("is increased", ""); return s:find("increas") or s:find("reduc") or s:find("restor") or s:find("gain") or s:find("regenerat") or s:find("decreas") end
local function number(t, i, j)
  local before = t:sub(1, i - 1)
  local n = before:match("(%d+)%%?%s+$")
  if n then return tonumber(n) end
  local between, m = t:sub(j + 1):match("^([%a%s]-) by %+?(%d+)")
  if m and not verb(between) then return tonumber(m) end
  n, between = before:match("(%d+)%%?([%a%s]*)$")
  return n and not verb(between) and tonumber(n) or nil
end
-- t = the text; food: only what being well fed gives. Returns { { label, n, at }, ... }, the first is what it's for
function O.Read(t, food)
  t = t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower():gsub("up to ", ""):gsub("(%d),(%d%d%d)", "%1%2")
  if food then
    local i = t:find("well fed", 1, true)
    if not i then return {} end
    t, food = t:sub(i), "fed"
  end
  local every = t:match("every %d+ sec") or t:match("per %d+ sec") or t:match("every second")
  local out, taken = {}, {}
  for pass = 1, 2 do
    for _, s in ipairs(STATS) do
      local over = s[1] == "Health regeneration" or s[1] == "Mana regeneration"
      local school = s[1]:find(" damage$") and s[1] ~= "Physical damage"
      -- ("nature spell damage" is not spell damage, "maximum health" not health: the longer words first)
      if (pass == 1) == (school or s[1] == "Health" or s[1] == "Mana") and (not over or every) then
        for k = 2, #s do
          local i, j = t:find(s[k], 1, true)
          if i and not taken[i] and not taken[j] and not (out[s[1]]) then
            local n = number(t, i, j)
            if n then
              for x = i, j do taken[x] = true end
              out[s[1]] = true
              out[#out + 1] = { s[1], n, i, s[1] == "Critical strike" or s[1] == "Hit" or s[1] == "Haste" or s[1] == "Dodge" }
            end
          end
        end
      end
    end
  end
  table.sort(out, function(a, b) return a[3] < b[3] end)
  out.fed = food == "fed" or nil
  return out
end
-- the words of an item's tooltip, without its name; second: whether that's sure
local texts, tries = {}, {}
function O.Text(item)
  if texts[item] then return texts[item], true end
  local f = C_TooltipInfo and C_TooltipInfo.GetItemByID
  local _, _, _, here = D.Item(item)
  local ok, d = pcall(f or error, item)
  local t, use = {}, false
  for i, l in ipairs(ok and type(d) == "table" and type(d.lines) == "table" and d.lines or {}) do
    local s = l.leftText
    if i > 1 and type(s) == "string" and not A.Secret(s) then t[#t + 1] = s; if #s > 24 then use = true end end
  end
  t = table.concat(t, ". ")
  -- (the words of its spell can come later than the item: looked at again once a second, for a while)
  local x, now = tries[item], GetTime()
  if not x then x = { 0, 0 }; tries[item] = x end
  if now - x[2] >= 0.9 then x[1], x[2] = x[1] + 1, now end
  if here and use or x[1] > 15 then texts[item] = t return t, true end
  A.Throttle("buffs", 1, function() if A.Window.Shown("new") then A.Window.Refresh() end end)
  return t, false
end
-- what an item gives; second: whether that's sure
local known = {}
function O.Buffs(item, food)
  if known[item] then return known[item], true end
  local t, sure = O.Text(item)
  local out = O.Read(t, food)
  if sure then known[item] = out end
  return out, sure
end
function O.Words(list)
  local t = {}
  for i = 1, min(2, #list) do t[i] = ("+%d%s %s"):format(list[i][2], list[i][4] and "%" or "", list[i][1]) end
  return table.concat(t, ", ")
end

-- ------------------------------------------------------------------ the groups
local SLOTS = { [1] = "Head", [2] = "Neck", [3] = "Shoulders", [16] = "Cloaks", [5] = "Chest and robes", [20] = "Chest and robes", [4] = "Shirts", [19] = "Tabards", [9] = "Wrist",
  [10] = "Hands", [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Rings", [12] = "Trinkets", [14] = "Shields", [23] = "Off-hand", [18] = "Bags and quivers" }
local ORDER = {}
for i, n in ipairs({ "Flasks", "Elixirs", "Potions", "Bandages", "Remedies",
  "Head", "Neck", "Necklace", "Shoulders", "Cloak", "Cloaks", "Chest", "Chest and robes", "Shirts", "Tabards", "Bracer", "Wrist", "Gloves", "Hands", "Waist", "Legs", "Boots", "Feet", "Rings", "Trinkets",
  "Weapon", "2H Weapon", "Weapons", "Wands", "Shield", "Shields", "Off-Hand", "Off-hand", "Relics", "Weapon oils", "Stones", "Bags and quivers", "Ammunition", "Explosives", "Scopes", "Devices", "Fireworks and rockets", "Armor kits", "Attachments", "Keys",
  "Cloth", "Leather", "Bars", "Parts", "Transmutes", "Rods and materials", "Materials", "Other food", "Other", "Camping" }) do ORDER[n] = 100 + i end
local CAMP = { "camp", "mana well", "incense candle", "first aid kit", "iron oven", "alchemy laboratory", "fermenter", "faction banner", "^anvil", "master forge", "sharpening wheel",
  "^loom", "spinning wheel", "sewing machine", "tanning rack", "arcane forge", "greenhouse", "fishing hut", "workbench" }
local function has(n, list) for _, w in ipairs(list) do if n:find(w) then return true end end return false end
-- e = { spell, r = its recipe, name }: the group, the name to show there, its buffs, whether that's sure
function O.Group(e)
  local r, name = e.r, e.name
  local c, s = D.Class(r.m)
  local slot = D.Slot(r.m)
  local n = D.Name(r.m):lower()
  if c == 0 and s == 8 and (has(n, CAMP) or (O.Text(r.m)):lower():find("camping", 1, true)) then return "Camping", name, {}, true end
  if r.s == 185 then
    local b, sure = O.Buffs(r.m, true)
    return b[1] and b[1][1] or "Other food", name, b, sure
  end
  if r.s == 171 then
    local g = c == 0 and (s == 2 and "Elixirs" or s == 1 and "Potions" or s == 3 and "Flasks")
    if g == "Elixirs" or g == "Flasks" then return g, name, O.Buffs(r.m) end
    if g then return g, name, {}, true end
    if name:find("^Transmute") or c == 7 and (s == 7 or s == 10) then return "Transmutes", name, {}, true end
    return c == 4 and "Trinkets" or c == 0 and n:find(" oil$") and "Weapon oils" or c == 7 and "Materials" or "Other", name, {}, true
  end
  if r.s == 333 then
    local on, what = name:match("^Enchant (.-) %- (.+)$")
    if on then return on, what, {}, true end
    if c == 2 then return s == 19 and "Wands" or "Weapons", name, {}, true end
    if n:find(" oil$") then return "Weapon oils", name, {}, true end
    if c == 7 then return "Rods and materials", name, {}, true end
  end
  if r.s == 129 then return n:find("bandage", 1, true) and "Bandages" or c == 0 and s == 1 and "Potions" or "Remedies", name, {}, true end
  if r.s == 202 then
    if has(n, { "scope" }) then return "Scopes", name, {}, true end
    if has(n, { "firework", "rocket", "launcher" }) and c ~= 2 and c ~= 4 then return "Fireworks and rockets", name, {}, true end
    if c == 0 and s == 0 or c == 7 and s == 2 then return "Explosives", name, {}, true end
    if c == 0 and s == 14 or c == 7 and s == 3 or has(n, { "dummy", "deflector" }) then return "Devices", name, {}, true end
  end
  if has(n, { "sharpening stone", "weightstone", "grinding stone" }) then return "Stones", name, {}, true end
  if has(n, { "skeleton key" }) then return "Keys", name, {}, true end
  if c == 2 then return s == 19 and "Wands" or "Weapons", name, {}, true end
  if c == 1 or c == 11 then return "Bags and quivers", name, {}, true end
  if c == 6 then return "Ammunition", name, {}, true end
  if c == 4 and (slot == 28 or s and s >= 7 and s <= 10) then return "Relics", name, {}, true end
  if c == 0 and s == 6 then return has(n, { "armor kit" }) and "Armor kits" or "Attachments", name, {}, true end
  if c == 7 then return s == 5 and "Cloth" or s == 6 and "Leather" or s == 7 and "Bars" or s == 1 and "Parts" or s == 2 and "Explosives" or s == 3 and "Devices" or "Materials", name, {}, true end
  return SLOTS[slot] or "Other", name, {}, true
end
function O.Rank(g) return ORDER[g] or RANK[g] or 99 end
function O.Stat(l) return RANK[l] or 99 end
