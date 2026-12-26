-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- What each of your characters is, can make and has. Read while you play it, kept for when you're on another one:
--   A.db.chars[guid] = { name, short, realm, server, side, class, level, seen, profs = { [line] = { rank, max, read } }, known = { [spell] = true },
--     cd = { [spell] = when it's ready }, bag / bank / mail = { [item] = n }, bagB / bankB = the bound ones among them, bankAt, mailAt,
--     share = false: its things aren't handed out, mailName = the name mail goes to, when you typed one }
local A = AltOrders
local D = A.Data
local S = {}
A.Scan = S
S.ready = false                          -- the bags have been read since you logged in: nothing is planned before that

local function clean(v) return type(v) == "string" and not A.Secret(v) and v ~= "" and v or nil end
-- WoW Forever: a name and a surname. The game gives the second in different places; never the realm
local function fullName()
  local main, second = UnitName("player")
  main = clean(main)
  if not main then return nil end
  if main:find(" ", 1, true) then return main end
  local realm = (clean(GetRealmName and GetRealmName()) or ""):gsub("%s", "")
  local function good(v)
    v = clean(v)
    return v and v ~= main and v:gsub("%s", "") ~= realm and not v:find("[%d%-]") and v or nil
  end
  local list = { good(second) or false }
  for _, n in ipairs({ "UnitSecondaryName", "UnitSurname", "UnitLastName" }) do
    if type(_G[n]) == "function" then local ok, v = pcall(_G[n], "player"); list[#list + 1] = ok and good(v) or false end
  end
  if C_PlayerInfo and type(C_PlayerInfo.GetSecondaryName) == "function" then
    local ok, v = pcall(C_PlayerInfo.GetSecondaryName, "player"); list[#list + 1] = ok and good(v) or false
  end
  for _, v in ipairs(list) do if v then return main .. " " .. v end end
  if GetUnitName then
    local ok, g = pcall(GetUnitName, "player", true)
    g = ok and clean(g)
    if g and g:sub(1, #main + 1) == main .. " " and not g:find("[%d%-]") then return g end
  end
  return main
end

function S.Me() return A.me and A.db.chars[A.me] end
function S.Char(id) return A.db.chars[id] end
-- the name on screen, in the class' colour; plain: without
function S.Name(id, plain)
  local c = A.db.chars[id]
  if not c then return "a character that's gone" end
  local n = c.short or c.name or "?"
  -- (two with the same first name: both in full)
  for k, o in pairs(A.db.chars) do if k ~= id and o.short == c.short then n = c.name break end end
  if plain then return n end
  local k = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class or ""]
  return k and A.Color(A.T.ToHex({ k.r, k.g, k.b }), n) or n
end
function S.MailName(id)
  local c, me = A.db.chars[id], S.Me()
  if not c then return nil end
  if c.mailName then return c.mailName end
  -- (on another of the realms that belong together: without the realm it would go to a namesake here)
  if me and c.realm and me.realm and c.realm ~= me.realm then return c.name .. "-" .. c.realm:gsub("[%s%-]", "") end
  return c.name
end
-- can these two send each other mail
function S.Mates(a, b)
  local x, y = A.db.chars[a], A.db.chars[b]
  return x and y and x.side == y.side and (x.server == y.server or x.realm == y.realm) and true or false
end
-- the ones a character works with, itself among them: you first, then by name
function S.List(with)
  local out = {}
  for id in pairs(A.db.chars) do if not with or S.Mates(with, id) then out[#out + 1] = id end end
  table.sort(out, function(x, y)
    if (x == A.me) ~= (y == A.me) then return x == A.me end
    return (A.db.chars[x].name or "") < (A.db.chars[y].name or "")
  end)
  return out
end
function S.Forget(id)
  if id == A.me then return end
  A.db.chars[id] = nil
  A.Plan.Gone(id)
end

-- ------------------------------------------------------------------ who
local function who()
  local id = UnitGUID("player")
  if not clean(id) then return end
  A.me = id
  local c = A.db.chars[id] or {}
  A.db.chars[id] = c
  local n = fullName()
  -- (the first name alone: the rest isn't known yet, the full one from before stays)
  if n and not (c.name and c.name:sub(1, #n + 1) == n .. " ") then
    if c.name and c.name ~= n then c.mailName = nil end
    c.name = n; c.short = n:match("^%S+")
  end
  c.realm = clean(GetRealmName and GetRealmName()) or c.realm
  c.server = id:match("^%a+%-(%d+)%-") or c.server
  c.side = clean((UnitFactionGroup("player"))) or c.side
  c.class = clean((select(2, UnitClass("player")))) or c.class
  local lv = UnitLevel("player")
  if type(lv) == "number" and not A.Secret(lv) then c.level = lv end
  c.seen = A.Now()
  for _, k in ipairs({ "profs", "known", "cd", "bag", "bagB", "bank", "bankB", "mail" }) do if type(c[k]) ~= "table" then c[k] = {} end end
end

-- ------------------------------------------------------------------ professions and recipes
local function professions()
  local c = S.Me()
  if not c or not GetProfessions then return end
  local a = { GetProfessions() }
  local now, any = {}, false
  for _, i in pairs(a) do
    local ok, _, _, rank, most, _, _, line = pcall(GetProfessionInfo, i)
    if ok and type(line) == "number" and not A.Secret(line) and D.PROF[line] then
      local o = c.profs[line] or {}
      now[line] = { rank = tonumber(rank) or o.rank or 1, max = tonumber(most) or o.max or 75, read = o.read }
      any = true
    end
  end
  -- (nothing at all: more likely too early than all of them given up)
  if not any then return end
  c.profs = now
  for spell in pairs(c.known) do
    local r = D.Recipe(spell)
    if r and r.s and not now[r.s] then c.known[spell] = nil end
  end
  -- (recipes count as spells you know: no window needed for those the database has)
  if IsPlayerSpell and D.DB() then
    for line in pairs(now) do
      for _, spell in ipairs(D.AllOf(line)) do
        if not c.known[spell] then
          local ok, v = pcall(IsPlayerSpell, spell)
          if ok and v and not A.Secret(v) then c.known[spell] = true end
        end
      end
    end
  end
end

-- your own profession window: which one, or nil
function S.OpenLine()
  local C = C_TradeSkillUI
  if not (S.window and C and C.GetBaseProfessionInfo) then return nil end
  for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
    if C[f] then local ok, v = pcall(C[f]); if not ok or A.Secret(v) or v then return nil end end
  end
  local ok, info = pcall(C.GetBaseProfessionInfo)
  local line = ok and type(info) == "table" and info.professionID
  return type(line) == "number" and not A.Secret(line) and line > 0 and line or nil
end
-- what the game says about a recipe
local function schematic(spell, line)
  local ok, s = pcall(C_TradeSkillUI.GetRecipeSchematic, spell, false)
  if not ok or type(s) ~= "table" then return end
  local re, any = {}, false
  for _, slot in ipairs(s.reagentSlotSchematics or {}) do
    local g = slot.required ~= false and slot.reagents and slot.reagents[1]
    local it, n = g and g.itemID, slot.quantityRequired
    if type(it) == "number" and type(n) == "number" and n > 0 then re[it] = (re[it] or 0) + n; any = true end
  end
  if not any then return end
  local kind = Enum and Enum.TradeskillRecipeType
  local m = type(s.outputItemID) == "number" and s.outputItemID > 0 and s.outputItemID or nil
  local e = kind and s.recipeType == kind.Enchant or nil
  if not m then local d = D.Recipe(spell); m = d and d.m end
  A.db.recipes[spell] = { s = line, m = m, y = math.max(1, tonumber(s.quantityMin) or 1), re = re, n = clean(s.name), e = e }
end
local function recipes()
  local C, c, line = C_TradeSkillUI, S.Me(), S.OpenLine()
  if not c or not line or not C.GetRecipeInfo then return end
  local ids
  for _, f in ipairs({ "GetAllRecipeIDs", "GetFilteredRecipeIDs" }) do
    if not ids and C[f] then local ok, l = pcall(C[f]); if ok and type(l) == "table" and #l > 0 then ids = l end end
  end
  if not ids then return end
  local seen, n = {}, 0
  for _, id in ipairs(ids) do
    local ok, info = pcall(C.GetRecipeInfo, id)
    if ok and type(info) == "table" and not A.Secret(info.learned) and info.learned then
      seen[id] = true
      n = n + 1
      schematic(id, line)
      if C.GetRecipeCooldown then
        local ok2, left = pcall(C.GetRecipeCooldown, id)
        left = ok2 and type(left) == "number" and not A.Secret(left) and left or 0
        c.cd[id] = left > 0 and A.Now() + left or nil
      end
    end
  end
  -- (the list can still be on its way)
  if n == 0 then return end
  for spell in pairs(c.known) do
    local r = D.Recipe(spell)
    if r and r.s == line and not seen[spell] then c.known[spell] = nil end
  end
  for spell in pairs(seen) do c.known[spell] = true end
  local p = c.profs[line] or { rank = 1, max = 75 }
  p.read = A.Now()
  c.profs[line] = p
  A.Changed()
end
A:On("TRADE_SKILL_SHOW", function() S.window = true; A.Throttle("recipes", 0.6, recipes) end)
A:On("TRADE_SKILL_CLOSE", function() S.window = false; A:Send("AO_CHANGED") end)
A:On("TRADE_SKILL_LIST_UPDATE", function() A.Throttle("recipes", 0.6, recipes) end)
A:On("NEW_RECIPE_LEARNED", function() A.Throttle("profs", 1, function() professions(); A.Changed() end) end)
A:On("SKILL_LINES_CHANGED", function() A.Throttle("profs", 1, function() professions(); A:Send("AO_CHANGED") end) end)

-- ------------------------------------------------------------------ things
local function bagIndex(prefix, most)
  local out, B = {}, Enum and Enum.BagIndex or {}
  for i = 1, most do local b = B[prefix .. i]; if b then out[#out + 1] = b end end
  return out
end
function S.Bags()
  local out = { 0, 1, 2, 3, 4 }
  local r = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
  if r then out[#out + 1] = r end
  return out
end
-- (the bank's own tabs: what the whole account shares isn't anyone's stock)
function S.BankBags() return bagIndex("CharacterBankTab_", 12) end
-- fn(bag, slot, info) for every stack
function S.Each(bags, fn)
  for _, b in ipairs(bags) do
    for s = 1, C_Container.GetContainerNumSlots(b) or 0 do
      local i = C_Container.GetContainerItemInfo(b, s)
      if i and i.itemID then if fn(b, s, i) then return end end
    end
  end
end
local function count(bags)
  local all, bound, slots = {}, {}, 0
  for _, b in ipairs(bags) do slots = slots + (C_Container.GetContainerNumSlots(b) or 0) end
  S.Each(bags, function(_, _, i)
    local id, n = i.itemID, i.stackCount or 1
    all[id] = (all[id] or 0) + n
    if i.isBound then bound[id] = (bound[id] or 0) + n end
  end)
  return all, bound, slots
end
local function same(a, b)
  for k, v in pairs(a) do if b[k] ~= v then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
-- Taken out of the mailbox and not in the bags yet: the game tells of the one before the other (either first), and in between nobody would
-- have it. moving[item] = { n, t }: left the mailbox, not arrived; early[item] = arrived before the mailbox said so
S.atMail = false
local moving, early, HOLD = {}, {}, 15
local function onWay(item)
  local e = moving[item]
  if e and (e.n <= 0 or GetTime() - e.t > HOLD) then moving[item] = nil; e = nil end
  return e and e.n or 0
end
local function arrived(old, now)
  if not S.atMail and not next(moving) then return end
  for id, n in pairs(now) do
    local r = n - (old[id] or 0)
    if r > 0 then
      local k = math.min(r, onWay(id))
      if k > 0 then moving[id].n = moving[id].n - k end
      if S.atMail and r > k then early[id] = (early[id] or 0) + r - k end
    end
  end
end
local function left(old, now)
  local any = false
  local function change(id, gone)
    local n = onWay(id) + gone
    if gone > 0 then
      local k = math.min(n, early[id] or 0)
      if k > 0 then early[id] = early[id] - k; n = n - k end
    end
    moving[id] = n > 0 and { n = n, t = GetTime() } or nil
    any = any or n > 0
  end
  for id, n in pairs(old) do if n ~= (now[id] or 0) then change(id, n - (now[id] or 0)) end end
  for id, n in pairs(now) do if not old[id] then change(id, -n) end end
  -- (deleted, sent back: then it isn't yours after all)
  if any then A.After(HOLD + 0.5, A.Changed) end
end
function S.ReadBags()
  local c = S.Me()
  if not c then return end
  local all, bound, slots = count(S.Bags())
  if slots == 0 then return end
  local moved = not same(all, c.bag) or not same(bound, c.bagB)
  arrived(c.bag, all)
  c.bag, c.bagB, c.seen = all, bound, A.Now()
  if moved then A.Changed() end
end
S.atBank = false
local function readBank()
  local c = S.Me()
  if not c or not S.atBank then return end
  local all, bound, slots = count(S.BankBags())
  if slots == 0 then return end
  c.bank, c.bankB, c.bankAt = all, bound, A.Now()
  A.Changed()
end
-- what waits in the mailbox; Post.lua looks for our own parcels in the same go
local opened, inside, insideAt, look = 0, {}, 0, nil
local function readMail()
  local c = S.Me()
  if not c or not S.atMail then return end
  local n, total = GetInboxNumItems()
  local all, list, things = {}, {}, {}
  for i = 1, n or 0 do
    local _, _, from, subject, _, cod, _, _, _, back = GetInboxHeaderInfo(i)
    local many = 0
    things[i] = {}
    for k = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
      local _, id, _, num = GetInboxItem(i, k)
      if type(id) == "number" then
        many = many + 1
        if (cod or 0) == 0 then all[id] = (all[id] or 0) + (num or 1); things[i][id] = (things[i][id] or 0) + (num or 1) end
      end
    end
    list[i] = { from = clean(from), subject = clean(subject), back = back, things = many }
  end
  left(c.mail, all)
  c.mail, c.mailAt = all, A.Now()
  inside, insideAt = { things, inside[1] }, GetTime()
  -- our own letters: a moment later. Just opened, the mailbox can say it's empty before its letters come
  look = { list, (total or n or 0) <= (n or 0), empty = #list == 0 }
  A.Changed()
end
local function letters()
  local l = look
  look = nil
  if l then A.Post.Inbox(l[1], l[2]); A.Changed() end
end
local function readAll() readMail(); letters() end
-- a letter sent back or deleted: what was in it isn't on its way to the bags (the mailbox can have said so already, or says so next)
local function thrown(i)
  local now = insideAt == GetTime() and inside[2] and inside[2] or inside[1]
  for id, n in pairs(now and now[i] or {}) do
    local k = math.min(n, onWay(id))
    if now == inside[2] and k > 0 then moving[id].n = moving[id].n - k; n = n - k end
    if n > 0 then early[id] = (early[id] or 0) + n end
  end
end
if hooksecurefunc then
  for _, f in ipairs({ "ReturnInboxItem", "DeleteInboxItem" }) do if _G[f] then hooksecurefunc(f, thrown) end end
end
S.ReadMail = readAll

local function bags() A.Settle("bags", 0.4, S.ReadBags) end
A:On("BAG_UPDATE_DELAYED", function() if S.ready then bags(); if S.atBank then A.Throttle("bank", 0.5, readBank) end end end)
A:On("BANKFRAME_OPENED", function() S.atBank = true; A.Throttle("bank", 0.5, readBank); A.After(2, readBank) end)
A:On("BANKFRAME_CLOSED", function() S.atBank = false; A:Send("AO_CHANGED") end)
A:On("PLAYERBANKSLOTS_CHANGED", function() if S.atBank then A.Throttle("bank", 0.5, readBank) end end)
A:On("MAIL_SHOW", function() S.atMail = true; early = {}; opened = GetTime(); A:Send("AO_CHANGED") end)
A:On("MAIL_CLOSED", function() if look and not (look.empty and GetTime() - opened < 1.5) then letters() end look = nil; S.atMail = false; A:Send("AO_CHANGED") end)
-- (at once: closed right after taking something, a late look would miss it; and once more when it's quiet, then for our letters too)
local reading
local function quiet()
  local again = reading == 2
  reading = nil
  if again then readMail() end
  if look and look.empty and GetTime() - opened < 1.5 then reading = 1; A.After(0.5, quiet) return end
  letters()
end
A:On("MAIL_INBOX_UPDATE", function()
  if reading then reading = 2 return end
  reading = 1
  A.After(0.2, quiet)
  readMail()
end)
A:On("PLAYER_LEVEL_UP", function(lv) local c = S.Me(); if c and type(lv) == "number" then c.level = lv; A:Send("AO_CHANGED") end end)

-- how many of an item: everywhere it's known to be (post = only what can be mailed), and where
function S.Has(id, item, post)
  local c = A.db.chars[id]
  if not c then return 0, 0, 0, 0 end
  local function at(all, bound) return (all and all[item] or 0) - (post and bound and bound[item] or 0) end
  local b, k, m = at(c.bag, c.bagB), at(c.bank, c.bankB), at(c.mail)
  return b + k + m + (id == A.me and onWay(item) or 0), b, k, m
end

-- something changed: orders are worked out again a moment later, when things have come to rest
-- (once things have come to rest; two seconds at the latest: something can keep changing all the time)
local since
function A.Changed()
  if not S.ready then return end
  since = since or GetTime()
  A.Settle("plan", math.max(0, math.min(0.8, since + 2 - GetTime())), function() since = nil; A.Plan.Run() end)
end

A:On("PLAYER_LOGIN", function()
  D.Load()
  who()
  professions()
end)
A:On("PLAYER_ENTERING_WORLD", function()
  A.After(2, function()
    if not A.me then who() end
    if S.ready or not A.me then return end
    D.Load()
    professions()
    S.ready = true
    S.ReadBags()
    A.Plan.Merge(); A.Plan.Run()
    A:Send("AO_READY")
  end)
end)
-- (the database never loads in a fight: after it, then)
A:On("PLAYER_REGEN_ENABLED", function() if A.me and not D.DB() then D.Load(); professions(); A.Changed() end end)
A:On("PLAYER_LOGOUT", function() local c = S.Me(); if c then c.seen = A.Now() end end)
