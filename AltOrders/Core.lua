-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- AltOrders: work orders between your own characters (user 2026-12-25: "send work orders to other characters, for them to
-- make with their professions ... automatically check if we have the mats on any character, send the work orders accordingly").
-- Core: namespace, saved data, events, small helpers, the slash command.
--   Data   what an item is, how it's made, where it comes from          Scan   what each character has and can make
--   Plan   who does what: orders, and the orders they need              Craft / Post   crafting, mail, bank, vendor
--   Steps  what this character should do next, how every order stands   Window, Pages, Panel   what you see
local ADDON = ...
local A = {}
_G.AltOrders = A
A.name = ADDON or "AltOrders"
A.version = "0.7.0"
A.REV = 11
A.MEDIA = "Interface\\AddOns\\AltOrders\\Media\\"
-- (Theme.lua and Kit.lua are Questicus' and ask for a translation: English for now)
A.L = setmetatable({}, { __index = function(_, s) return s end, __call = function(_, s, ...) return select("#", ...) > 0 and s:format(...) or s end })
if _G.CommandCenter and _G.CommandCenter.ModuleRev then pcall(_G.CommandCenter.ModuleRev, _G.CommandCenter, "AltOrders", A.REV) end

-- values the game hides from addons at times: never used
function A.Secret(v) return v ~= nil and issecretvalue ~= nil and issecretvalue(v) or false end

-- ------------------------------------------------------------------ events
local ev, handlers = CreateFrame("Frame"), {}
local function report(e) if geterrorhandler then geterrorhandler()(e) end end
function A:On(event, fn)
  local l = handlers[event]
  if not l then l = {}; handlers[event] = l; pcall(ev.RegisterEvent, ev, event) end
  l[#l + 1] = fn
end
function A:Send(event, ...)
  local l = handlers[event]
  for i = 1, l and #l or 0 do
    local ok, e = pcall(l[i], ...)
    if not ok then report(e) end
  end
end
ev:SetScript("OnEvent", function(_, event, ...) A:Send(event, ...) end)
-- (this client doesn't send MAIL_CLOSED any more when you close the mailbox, only that you stopped dealing with it; the same is listened to
-- for the others, and for opening them. What hears "closed" can hear it twice; "opened" is only passed on where it hasn't been heard.)
do
  local k, kinds = Enum and Enum.PlayerInteractionType or {}, {}
  kinds[k.MailInfo or 17] = { "atMail", "MAIL_SHOW", "MAIL_CLOSED" }
  kinds[k.Merchant or 5] = { "atVendor", "MERCHANT_SHOW", "MERCHANT_CLOSED" }
  kinds[k.Auctioneer or 21] = { "atAH", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }
  local bank = { "atBank", "BANKFRAME_OPENED", "BANKFRAME_CLOSED" }
  kinds[k.Banker or 8], kinds[k.CharacterBanker or 67], kinds[k.AccountBanker or 68] = bank, bank, bank
  A:On("PLAYER_INTERACTION_MANAGER_FRAME_HIDE", function(n) if kinds[n] then A:Send(kinds[n][3]) end end)
  A:On("PLAYER_INTERACTION_MANAGER_FRAME_SHOW", function(n) if kinds[n] and not A.Scan[kinds[n][1]] then A:Send(kinds[n][2]) end end)
end
-- the strata over a window's own: a window that was clicked is lifted over everything in its strata, and GetFrameLevel doesn't tell by how much
local OVER = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN", FULLSCREEN = "FULLSCREEN_DIALOG" }
function A.Over(f) return OVER[f:GetFrameStrata() or "MEDIUM"] or "FULLSCREEN_DIALOG" end
-- how far a game window reaches to the left and right, in UIParent's measure, with what hangs on its sides: its own side tabs, and those
-- others by name (frames that stand beside it without being part of it)
function A.Edges(f, others)
  local u = UIParent:GetEffectiveScale() or 1
  local function reach(c)
    local l, r = c:GetLeft(), c:GetRight()
    if type(l) ~= "number" or type(r) ~= "number" or A.Secret(l) or A.Secret(r) then return end
    local k = (c:GetEffectiveScale() or 1) / u
    return l * k, r * k
  end
  local x0, x1 = reach(f)
  if not x0 then return end
  local a, b = x0, x1
  local function more(c)
    if not c or (c.IsForbidden and c:IsForbidden()) or not c:IsVisible() then return end
    local l, r = reach(c)
    if not l then return end
    if r > b and l >= x1 - 12 and l < b + 60 then b = r end
    if l < a and r <= x0 + 12 and r > a - 60 then a = l end
  end
  for _, c in ipairs({ f:GetChildren() }) do more(c) end
  for _, n in ipairs(others or {}) do more(_G[n]) end
  return a, b
end

-- ------------------------------------------------------------------ helpers
function A.After(sec, fn) C_Timer.After(sec, fn) end
local waiting = {}
-- fn once, sec from now, however often it's asked for meanwhile
function A.Throttle(key, sec, fn)
  if waiting[key] then return end
  waiting[key] = true
  A.After(sec, function() waiting[key] = nil; local ok, e = pcall(fn); if not ok then report(e) end end)
end
-- fn once, sec after the last time it was asked for
local late = {}
function A.Settle(key, sec, fn)
  local n = (late[key] or 0) + 1
  late[key] = n
  A.After(sec, function() if late[key] == n then local ok, e = pcall(fn); if not ok then report(e) end end end)
end
function A.Now() return GetServerTime and GetServerTime() or time() end
function A.Copy(t)
  if type(t) ~= "table" then return t end
  local o = {}
  for k, v in pairs(t) do o[k] = A.Copy(v) end
  return o
end
function A.Color(hex, s) return "|cff" .. hex .. tostring(s) .. "|r" end
function A:Print(s) DEFAULT_CHAT_FRAME:AddMessage(A.Color(A.T and A.T.HEX.accent or "e0a87f", "AltOrders") .. ": " .. tostring(s)) end
-- "3 min ago"
function A.Ago(t)
  if not t then return "never" end
  local s = math.max(0, A.Now() - t)
  if s < 90 then return "just now" end
  if s < 5400 then return ("%d min ago"):format(math.floor(s / 60 + 0.5)) end
  if s < 129600 then return ("%d h ago"):format(math.floor(s / 3600 + 0.5)) end
  return ("%d days ago"):format(math.floor(s / 86400 + 0.5))
end
function A.Lasts(s)
  if s < 3600 then return ("%d min"):format(math.ceil(s / 60)) end
  if s < 172800 then return ("%d h"):format(math.ceil(s / 3600)) end
  return ("%d days"):format(math.ceil(s / 86400))
end
function A.Money(c)
  c = math.floor(c or 0)
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local o = {}
  if g > 0 then o[#o + 1] = g .. "g" end
  if s > 0 then o[#o + 1] = s .. "s" end
  if k > 0 or #o == 0 then o[#o + 1] = k .. "c" end
  return table.concat(o, " ")
end
function A.InCombat() return InCombatLockdown and InCombatLockdown() or false end

-- ------------------------------------------------------------------ saved data (one file for the whole account)
local DEFAULT = {
  chars = {},          -- [guid] = a character: Scan.lua
  recipes = {},        -- [spell] = { s, m, y, re, n, e }: read from the profession window
  items = {},          -- [item] = { name, quality, icon }: so another character's things have a name here
  reqs = {},           -- [id] = what you asked for: Plan.lua
  orders = {},         -- [id] = who does what for it
  parcels = {},        -- [id] = mail on its way
  nextId = 1,
  opt = { panel = true, login = true, minimap = true, scale = 1, fx = true, vendor = true },
  minimap = { angle = 160 },
  win = {}, panel = {},
  hide = {},           -- [group] = true: left out on the New order page, in every profession
}
local function fill(d, s)
  for k, v in pairs(s) do
    if type(v) == "table" then if type(d[k]) ~= "table" then d[k] = {} end fill(d[k], v) elseif d[k] == nil then d[k] = v end
  end
  return d
end
-- rows that lost a part (a crash while the game was saving, say) go: one of them would stop everything else
local function mend(db)
  local function keep(t, ok) for k, v in pairs(t) do if type(v) ~= "table" or not ok(v, k) then t[k] = nil end end end
  local function num(...) for i = 1, select("#", ...) do if type((select(i, ...))) ~= "number" then return false end end return true end
  keep(db.chars, function(c, id)
    if type(id) ~= "string" or type(c.name) ~= "string" then return false end
    c.short = type(c.short) == "string" and c.short or c.name:match("^%S+")
    for _, k in ipairs({ "profs", "known", "cd", "bag", "bagB", "bank", "bankB", "mail" }) do if type(c[k]) ~= "table" then c[k] = {} end end
    keep(c.profs, function(p) p.rank = tonumber(p.rank) or 1 return true end)
    for _, k in ipairs({ "cd", "bag", "bagB", "bank", "bankB", "mail" }) do for i, n in pairs(c[k]) do if type(n) ~= "number" then c[k][i] = nil end end end
    return true
  end)
  keep(db.recipes, function(r) r.y = num(r.y) and r.y > 0 and r.y or 1 return num(r.s) and type(r.re) == "table" end)
  keep(db.reqs, function(r, id) return num(id, r.id, r.n, r.item) and (num(r.spell) or r.fetch == true) and type(r.who) == "string" and type(r.to) == "string" end)
  keep(db.orders, function(o, id) o.sent, o.got = tonumber(o.sent) or 0, tonumber(o.got) or 0 return num(id, o.id, o.n, o.item, o.req) and type(o.who) == "string" and type(o.to) == "string" end)
  keep(db.parcels, function(p, id)
    if not num(id, p.id) or type(p.items) ~= "table" or type(p.from) ~= "string" or type(p.to) ~= "string" then return false end
    for i = #p.items, 1, -1 do local x = p.items[i]; if type(x) ~= "table" or not num(x.item, x.n) then table.remove(p.items, i) end end
    return true
  end)
  -- (a route holds any number of orders; up to 0.4 it was one)
  local r = db.run
  if type(r) == "table" then
    if type(r.reqs) ~= "table" then r.reqs = {} end
    if num(r.req) then r.reqs[r.req] = true end
    r.req = nil
    for id in pairs(r.reqs) do if not db.reqs[id] then r.reqs[id] = nil end end
  end
  if type(r) ~= "table" or not (next(r.reqs) or r.all) then db.run = nil end
  local top = 0
  for _, t in ipairs({ db.reqs, db.orders, db.parcels }) do for id in pairs(t) do top = math.max(top, id) end end
  if not num(db.nextId) or db.nextId <= top then db.nextId = top + 1 end
  -- (stands in every letter's subject beside its number: numbers alone start over with new saved data, or in somebody else's AltOrders)
  if type(db.tag) ~= "string" or not db.tag:find("^%w%w%w%w$") then
    db.tag = ""
    for _ = 1, 4 do local k = math.random(0, 35); db.tag = db.tag .. string.char(k < 10 and 48 + k or 87 + k) end
  end
end
A:On("ADDON_LOADED", function(name)
  if name ~= A.name then return end
  _G.AltOrdersDB = fill(type(_G.AltOrdersDB) == "table" and _G.AltOrdersDB or {}, DEFAULT)
  A.db = _G.AltOrdersDB
  mend(A.db)
end)
function A.NewId() local n = A.db.nextId; A.db.nextId = n + 1; return n end

-- ------------------------------------------------------------------ /altorders, /ao
A.commands = {}
function A:Command(word, help, fn) A.commands[#A.commands + 1] = { word, help, fn } end
_G.SLASH_ALTORDERS1, _G.SLASH_ALTORDERS2 = "/altorders", "/ao"
SlashCmdList.ALTORDERS = function(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = cmd:lower()
  if cmd == "" then A.Window.Toggle() return end
  for _, c in ipairs(A.commands) do if c[1] == cmd then c[3](rest) return end end
  A:Print("commands:")
  for _, c in ipairs(A.commands) do A:Print("  /ao " .. c[1] .. " - " .. c[2]) end
end
