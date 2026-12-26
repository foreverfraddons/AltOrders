-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- Crafting by a click, as many as the order still takes: the profession's window has to be open for it (the game's rule), so the first
-- click opens it. A batch only ever starts with your click, and never while something else is being cast.
local A = AltOrders
local D, S = A.Data, A.Scan
local C = {}
A.Craft = C
local floor, min = math.floor, math.min

local function casting() return UnitCastingInfo ~= nil and UnitCastingInfo("player") ~= nil end
-- what runs now: { spell, left, t }
local run
function C.Running()
  -- (nothing being cast any more and nobody said so - no anvil near, say: over)
  if run and GetTime() - run.t > 3 and not casting() then run = nil end
  return run
end
-- how many the bags are good for; most = no more than that; what's there for one line of an order only
function C.Can(spell, most)
  local r, c = D.Recipe(spell), S.Me()
  if not r or not c then return 0 end
  local n = most or 9999
  for it, k in pairs(r.re) do n = min(n, floor((c.bag[it] or 0) / k)) end
  return n
end
-- seconds until it can be made again; nil: now
function C.Wait(char, spell)
  local c = A.db.chars[char]
  local at = c and c.cd and c.cd[spell]
  return at and at > A.Now() and at - A.Now() or nil
end
-- an anvil, a fire, a tool it takes and you don't have here
local function unmet(spell)
  local f = C_TradeSkillUI.GetRecipeRequirements
  local ok, list = pcall(f or error, spell)
  for _, q in ipairs(ok and type(list) == "table" and list or {}) do
    if type(q) == "table" and not A.Secret(q.met) and q.met == false and type(q.name) == "string" then return q.name end
  end
end
-- the button's text for it
function C.Label(spell, n)
  local r = C.Running()
  if r and r.spell == spell then return ("%d left"):format(r.left) end
  local q = D.Recipe(spell)
  if S.OpenLine() ~= q.s then return "Open " .. (D.PROF[q.s] or "it") end
  return q.e and "Pick its item" or "Craft " .. n
end
-- for_ = the order it's for, false = a part for one, { { order, how many }, ... } = several, one after the other
function C.Do(spell, n, for_)
  local r, T = D.Recipe(spell), C_TradeSkillUI
  if not r or not T then return end
  if A.InCombat() then A:Print("not in combat.") return end
  if C.Running() then return end
  if casting() then A:Print("once you're done with what you're casting.") return end
  if S.OpenLine() ~= r.s then
    if T.OpenTradeSkill then pcall(T.OpenTradeSkill, r.s) end
    -- (an enchant: the game wants to know what it goes on, so its own window takes over)
    if r.e and T.OpenRecipe then A.After(0.5, function() pcall(T.OpenRecipe, spell) end) end
    return
  end
  if r.e then if T.OpenRecipe then pcall(T.OpenRecipe, spell) end return end
  n = C.Can(spell, n)
  if n < 1 then A:Print("the materials aren't in your bags yet.") return end
  local miss = unmet(spell)
  if miss then A:Print("you need this near you first: " .. miss) return end
  run = { spell = spell, left = n, t = GetTime(), order = for_ }
  local ok, e = pcall(T.CraftRecipe, spell, n)
  if not ok then run = nil; if geterrorhandler then geterrorhandler()(e) end end
  A:Send("AO_CHANGED")
  A.After(3.5, function() A:Send("AO_CHANGED") end)
end
local function stop() if run then run = nil; A:Send("AO_CHANGED") end end
A:On("TRADE_SKILL_CLOSE", stop)
A:On("UPDATE_TRADESKILL_CAST_STOPPED", function(scrap) if not scrap then stop() end end)
-- the last of it made: the profession window closes by itself (the author, 2026-12-25), unless the same profession has more to make here
local function crafts(line, spell)
  for _, e in ipairs(A.Steps.Build()) do
    local r = e.key == "craft" and e.here and D.Recipe(e.spell)
    if r and (spell and e.spell == spell or not spell and r.s == line) then return true end
  end
  return false
end
local function atWork()
  local ok, n = pcall(C_TradeSkillUI and C_TradeSkillUI.GetRemainingRecasts or error)
  return run ~= nil or casting() or ok and type(n) == "number" and not A.Secret(n) and n > 0
end
local function shut(line, view, tries)
  A.Settle("profclose", 1.5, function()
    -- (still at it, or already closed, or turned to another profession by you)
    if atWork() or S.OpenLine() ~= line then return end
    -- (what's left is only known once the orders have been worked out again)
    if A.Plan.view == view then if tries < 5 then shut(line, view, tries + 1) end return end
    if crafts(line) or A.InCombat() then return end
    -- (between two casts of a batch of your own nothing is being cast either: a second look)
    A.After(0.35, function()
      if atWork() or S.OpenLine() ~= line or A.InCombat() then return end
      if C_TradeSkillUI and C_TradeSkillUI.CloseTradeSkill then pcall(C_TradeSkillUI.CloseTradeSkill) end
    end)
  end)
end
A:On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
  if unit ~= "player" or A.Secret(spell) or type(spell) ~= "number" or not A.db then return end
  local for_
  local known = D.Recipe(spell)
  -- (made for an order, by our button or in the window itself; not something of your own)
  if known and S.OpenLine() == known.s and (run and run.spell == spell or crafts(known.s, spell)) then shut(known.s, A.Plan.view, 0) end
  if run and run.spell == spell then
    for_ = run.order
    if type(for_) == "table" then
      local now
      for _, q in ipairs(for_) do if q[2] > 0 then now = q break end end
      if now then now[2] = now[2] - 1 end
      for_ = now and now[1] or nil
    end
    run.left, run.t = run.left - 1, GetTime()
    if run.left < 1 then run = nil end
  end
  local c = S.Me()
  if c and c.known[spell] and D.Recipe(spell) then A.Plan.Crafted(spell, for_); A:Send("AO_CHANGED") end
end)
A:On("UNIT_SPELLCAST_INTERRUPTED", function(unit, _, spell) if unit == "player" and run and not A.Secret(spell) and spell == run.spell then stop() end end)
