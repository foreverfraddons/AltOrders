-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- An order as a route: mailbox, bank, vendors, farming, crafting, mailing it on - one step after the other, on every character it takes
-- (user 2026-12-25). It holds one order, several, or all there are (user 06:46: "gather all mats for all orders, craft all at once, send them all
-- off at once"): what they need is fetched on one trip, then everything is crafted, then mailed.
-- Two ways to follow it, A.db.run = { reqs = { [order] = true }, all = new ones join by themselves, mode, paused, done = how many are finished }:
--   "start"  EverArrow leads, over whatever Questicus is doing: that route stays as it is and goes on afterwards
--   "route"  the steps go into Questicus' own route planner (its P.AddTasks), first and in this order
-- A step is over when what it was for is there, never because you arrived; the list is made anew from Steps.lua after every change.
local A = AltOrders
local D, S, P, X, M, C, L = A.Data, A.Scan, A.Plan, A.Steps, A.Post, A.Craft, A.Places
local max = math.max
local G = { list = {} }
A.Route = G
local SOURCE = "AltOrders"
-- (EverArrow: a guide's step 60, your own /way 90, your map pin 100)
local PRIO, LOOP_PRIO, EYE_PRIO = 70, 75, 60

local function arrow() local e = _G.EverArrow; return type(e) == "table" and e.SetTarget and e or nil end
G.Arrow = arrow
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
-- the route, its order when it's a single one, all of its orders (the open ones, as P.Groups has them)
function G.Run()
  local r = A.db and A.db.run
  if not r then return nil, nil, {} end
  local list = P.Groups(function(q) return not q.state and r.reqs[q.id] == true end)
  if #list == 0 then return nil, nil, list end
  return r, #list == 1 and list[1] or nil, list
end
function G.Has(id) local r = A.db and A.db.run; return r ~= nil and r.reqs[id] == true end
-- the open orders that aren't on it
function G.Rest() return P.Groups(function(q) return not q.state and not G.Has(q.id) end) end
-- everything that goes with "all" or with one request: { [id] = true }
local function set(what)
  if what ~= "all" then local g = P.Group(what); return g and g.set or {} end
  local out = {}
  for id, q in pairs(A.db.reqs) do if not q.state then out[id] = true end end
  return out
end

-- ------------------------------------------------------------------ Questicus
local function quest() local q = _G.Questicus; return type(q) == "table" and type(q.Planner) == "table" and q.Planner.AddTasks and q or nil end
-- can its route take steps right now? else why not
function G.CanRoute()
  local q = quest()
  if not q then return false, "Questicus isn't installed." end
  local p = q.Planner
  local function on(f) if type(f) ~= "function" then return false end local ok, v = pcall(f); return ok and v and true or false end
  if not (q.char and q.char.surveyDone) then return false, "Questicus isn't set up on this character." end
  if on(p.Paused) then return false, "Questicus' route is paused." end
  if on(p.Syncing) then return false, "Questicus follows your party leader's route." end
  if on(p.Unguided) or on(p.Idle) then return false, "Questicus isn't guiding a route right now." end
  if p.dset then return false, "Questicus is in dungeon mode." end
  return true
end
-- how the route is led on this character at this moment
function G.Mode()
  local r = G.Run()
  if not r then return nil end
  return r.mode == "route" and G.CanRoute() and "route" or "start"
end

-- ------------------------------------------------------------------ the steps, in order, with their places
-- { { key, kind, title, sub, e = the step from Steps.lua, place, leg = a farming loop }, ... }
-- (by order, or by the set of a route)
local function empty() return setmetatable({}, { __mode = "k" }) end
local cache = empty()
local function near(list, from)
  local bi, bt
  for i, s in ipairs(list) do
    local t = s.place and L.Trip(from, s.place.pt) or 1e8
    if not bt or t < bt then bi, bt = i, t end
  end
  return bi
end
-- only: just that one step (a button on it), by itself
function G.Make(req, only)
  local steps, get, last, made = only and { only } or X.Build(req), {}, {}, not only and cache[req or 0] or {}
  if req then for _, e in ipairs(X.Soon(req, steps)) do steps[#steps + 1] = e end end
  -- (the same things to do as a moment ago: the order stays, only the words are new)
  local sig = { type(req) == "table" and "route" or req or 0, A.me }
  for _, e in ipairs(steps) do
    sig[#sig + 1] = X.Id(e) .. (e.soon and "+" or "") .. (e.off and "-" or "")
    for _, w in ipairs(e.list or {}) do sig[#sig + 1] = w.item end
  end
  sig = table.concat(sig, ",") .. (L.Loops() and "" or "?")
  local from = L.Here()
  if made.sig == sig and made.placed == (from ~= nil and L.Ready()) then
    local by = {}
    for _, e in ipairs(steps) do by[X.Id(e)] = e end
    for _, s in ipairs(made.list) do
      s.e = by[s.from] or s.e
      s.title = s.items and s.title or s.e.title
      s.sub = s.items and s.sub or s.e.sub
      -- (how many are still missing)
      if s.leg then for _, g in ipairs(s.leg.goals) do for _, w in ipairs(s.e.list or {}) do if w.item == g[1] then g[2] = w.n end end end s.sub = X.Words(G.Goals(s.leg)) end
      if s.kind == "vendor" and s.items then for _, i in ipairs(s.items) do for _, w in ipairs(s.e.list or {}) do if w.item == i.item then i.n = w.n end end end s.sub = X.Words(s.items) end
    end
    return made.list
  end
  local function add(to, e, key, place, o)
    local s = { key = key, kind = e.key, from = X.Id(e), title = e.title, sub = e.sub, e = e, place = place }
    for k, v in pairs(o or {}) do s[k] = v end
    to[#to + 1] = s
  end
  for _, e in ipairs(steps) do
    if e.key == "collect" then if not e.later then add(get, e, "collect", L.Find("mail", from)) end
    elseif e.key == "inbox" then add(get, e, "inbox", L.Find("mail", from))
    elseif e.key == "bank" then add(get, e, "bank", L.Find("bank", from))
    elseif e.key == "shop" then add(get, e, "shop", L.Find("auction", from))
    elseif e.key == "vendor" then
      local rest = A.Copy(e.list)
      while rest[1] do
        local p, items = L.Vendor(rest, from)
        if not p then items = { rest[1] } end
        add(get, e, "vendor" .. (p and p.id or rest[1].item), p, { items = items, sub = X.Words(items), title = p and p.name and "Buy from " .. p.name or e.title })
        for _, i in ipairs(items) do for k = #rest, 1, -1 do if rest[k].item == i.item then table.remove(rest, k) end end end
      end
    elseif e.key == "farm" and not L.Loops() then
      -- (its loop is looked up when it's its turn)
      add(get, e, "farm", nil, { items = true, item = e.list[1].item, lazy = true })
    elseif e.key == "farm" then
      local legs, none = L.Farm(e.list, from or { i = -1, x = 0, y = 0 })
      for _, leg in ipairs(legs) do
        add(get, e, "farm" .. leg.route.id, leg.place, { leg = leg, items = true, item = leg.goals[1][1], sub = X.Words(G.Goals(leg)),
          title = "Farm" .. (leg.route.zone and " in " .. leg.route.zone or "") })
      end
      for _, w in ipairs(none) do add(get, e, "farmitem" .. w.item, nil, { items = true, item = w.item, sub = X.Words({ w }) .. ": no loop is known for it", title = "Farm" }) end
    elseif e.key == "craft" then if not e.off then add(last, e, X.Id(e), G.Bench(e.spell, from)) end
    elseif e.key == "send" then add(last, e, "send" .. e.to, L.Find("mail", from)) end
  end
  -- fetching: the nearest next, but the one you're on your way to stays first; then crafting, then the mail
  local out, pos = {}, from
  local was = made.list and made.list[1] and made.list[1].key
  for i, s in ipairs(get) do if s.key == was then table.insert(out, table.remove(get, i)); pos = s.place and s.place.pt or pos break end end
  while get[1] do local s = table.remove(get, pos and near(get, pos) or 1); out[#out + 1] = s; pos = s.place and s.place.pt or pos end
  -- (parts before what they're for)
  for _, k in ipairs({ "part", "craft", "send" }) do for _, s in ipairs(last) do if (s.e.part and "part" or s.kind) == k then out[#out + 1] = s end end end
  -- (nothing to do now that would lead to those: they wait for something else)
  while out[1] and out[1].e.soon do table.remove(out, 1) end
  if not only then cache[req or 0] = { sig = sig, list = out, placed = from ~= nil and L.Ready() } end
  return out
end
function G.Goals(leg) local o = {}; for _, g in ipairs(leg.goals) do o[#o + 1] = { item = g[1], n = g[2] } end return o end
-- what a recipe has to stand next to: smelting a forge, smithing an anvil
function G.Bench(spell, from)
  local r = D.Recipe(spell)
  return r and (r.s == 186 and L.Find("forge", from) or r.s == 164 and L.Find("anvil", from)) or nil
end

-- ------------------------------------------------------------------ farming: EyeKneed runs the loop, EverArrow shows it
local ours, ended = nil, {}
local function raise(on) local e = arrow(); if e and e.RegisterProvider then pcall(e.RegisterProvider, e, "EyeKneed", on and LOOP_PRIO or EYE_PRIO) end end
local function loopEnd(quiet)
  local U = L.Eye("Run")
  local r = ours
  ours = nil
  if r then
    raise(false)
    if quiet and not r.yours and U and U.Current and U.Current() == r.run then pcall(U.Finish, "ended", true) end
  end
end
-- fn: started by a click (a loop of your own ends then)
function G.Farm(s, click)
  local U = L.Eye("Run")
  if not U or not s.leg then return false end
  local now = U.Current and U.Current()
  if ours and now == ours.run then return true end
  -- (one of yours for the same thing: it does, and it isn't ended with the order's route)
  if now and now.route and now.route.item == s.leg.route.item then ours = { run = now, key = s.key, yours = true }; raise(true) return true end
  if not click and (now or ended[s.key]) then return false end
  ended[s.key] = nil
  local e = arrow()
  if e then pcall(e.ClearTarget, e, SOURCE, true) end
  raise(true)
  local ok = pcall(U.Start, s.leg.route, A.Copy(s.leg.goals))
  now = ok and U.Current and U.Current()
  if not now then raise(false) return false end
  ours = { run = now, key = s.key }
  return true
end

-- ------------------------------------------------------------------ leading
local led, once
local function clear()
  led = nil
  local e = arrow()
  if e then pcall(e.ClearTarget, e, SOURCE, true) end
end
local function lead(s, stay)
  local e = arrow()
  if not e or not s.place then clear() return false end
  local id = s.key .. ":" .. math.floor(s.place.pt.x) .. ":" .. math.floor(s.place.pt.y)
  if led == id then return true end
  clear()
  local ok, done = pcall(e.SetTarget, e, { source = SOURCE, pt = A.Copy(s.place.pt), title = plain(s.title), key = s.place.key,
    npcName = s.place.key and s.place.key:sub(1, 1) == "c" and s.place.name or nil, icon = A.Window.Icon(s.e) , priority = PRIO, stay = stay, quiet = true })
  led = ok and done and id or nil
  return led ~= nil
end
-- one step on its own, without a route: the button on it
function G.LeadTo(s)
  if s.leg then
    if G.Farm(s, true) and ours then ours.solo = true end
    return
  end
  once = lead(s, false) and s.key or nil
  if not once then A:Print(arrow() and "no way there is known." or "EverArrow leads the way: it isn't loaded.") end
end
-- not to there after all
function G.Unlead() if once then once = nil; clear() end end
-- the step of that name with its place (for the button)
function G.StepFor(e)
  if e.key == "farm" then L.Allow() end
  return G.Make(nil, e)[1]
end

local sent
-- what's finished or cancelled leaves the route; on a route for all of them new ones join
local function tidy()
  local r = A.db and A.db.run
  if not r then return end
  local n, on, over = 0, {}, {}
  for id in pairs(r.reqs) do
    local q = A.db.reqs[id]
    if not q or q.state then
      r.reqs[id] = nil
      if q and q.state == "done" then over[P.Key(q)] = true end
    else n = n + 1; on[P.Key(q)] = true end
  end
  for k in pairs(over) do if not on[k] then r.done = (r.done or 0) + 1 end end
  -- (what's asked for later from the same one for the same one is part of its order)
  for id, q in pairs(A.db.reqs) do if not q.state and not r.reqs[id] and (r.all or on[P.Key(q)]) then r.reqs[id] = true; n = n + 1 end end
  if n > 0 then return end
  local done = r.done or 0
  G.Stop(true)
  if done > 0 then A:Print(done == 1 and "the whole order is done." or ("all %d orders are done."):format(done)) end
end
function G.Update()
  tidy()
  local r = G.Run()
  if not r or r.paused then
    G.list = {}
    -- (a loop from the button on a step, without a route: goes on until there's nothing of it left to farm)
    if ours and ours.solo and not r then
      local U, more = L.Eye("Run"), false
      for _, e in ipairs(X.Build()) do if e.key == "farm" then more = true end end
      if U and U.Current and U.Current() ~= ours.run then ours = nil; raise(false) elseif not more then loopEnd(true) end
    elseif ours then loopEnd(true) end
    if led and not once then clear() end
    if once then local on = false; for _, e in ipairs(X.Build()) do if once:find(e.key, 1, true) == 1 then on = true end end if not on then once = nil; clear() end end
    if sent then G.Tell() end
    return
  end
  once = nil
  -- the loop isn't running any more and EyeKneed didn't say so (stopped on the way to it): that was you, so the route waits
  if ours then
    local U = L.Eye("Run")
    if U and U.Current and U.Current() ~= ours.run then
      local key = ours.key
      ours = nil
      raise(false)
      if G.Mode() == "start" then A:Print("the route waits. /ao pause goes on.") G.Pause(true) return end
      ended[key] = true
    end
  end
  -- (Questicus plans with the places)
  if G.Mode() == "route" and not A.InCombat() then L.Allow() end
  G.list = G.Make(r.reqs)
  local s = G.list[1]
  if s and s.lazy and not A.InCombat() then L.Allow(); G.list = G.Make(r.reqs); s = G.list[1] end
  if ours and (not s or s.key ~= ours.key) then loopEnd(true) end
  -- (other orders on it than when the loop began: it takes the new amounts)
  local on = {}
  for id in pairs(r.reqs) do local q = A.db.reqs[id]; on[#on + 1] = id .. ":" .. (q and q.n or 0) end
  table.sort(on)
  on = table.concat(on, ",")
  if ours and s and s.leg and not ours.yours and ours.on and ours.on ~= on then
    local g, bag = ours.run.goals or {}, (S.Me() or {}).bag or {}
    local by, sum, same = {}, 0, #g == #s.leg.goals
    for _, x in ipairs(s.leg.goals) do by[x[1]] = x[2] end
    for _, x in ipairs(g) do if not by[x.item] then same = false end end
    if same then
      for _, x in ipairs(g) do x.n = by[x.item] + (x.bag0 and max(0, (bag[x.item] or 0) - x.bag0) or 0); sum = sum + x.n end
      ours.run.goal = sum
    else loopEnd(true) end
  end
  if ours then ours.on = on end
  if G.Mode() == "route" then
    clear()
    G.Tell()
    -- (Questicus leads to the loop; there EyeKneed takes over)
    if s and s.leg and s.place and L.Dist(L.Here(), s.place.pt) < 250 then G.Farm(s) end
    return
  end
  if sent then G.Tell() end
  if not s then clear() return end
  if s.leg then if not G.Farm(s) then if ended[s.key] then clear() else lead(s, true) end end return end
  lead(s, true)
end

-- ------------------------------------------------------------------ Questicus' planner
-- it makes its route anew when what we have for it changed
function G.Tell()
  local q = quest()
  local keys = {}
  if G.Mode() == "route" then for _, s in ipairs(G.list) do keys[#keys + 1] = s.key .. plain(s.title) .. plain(s.sub) end keys[#keys + 1] = tostring(#select(3, G.Run())) end
  local now = #keys > 0 and table.concat(keys, "|") or nil
  if now == sent then return end
  sent = now
  if q then pcall(q.Planner.Replan, q.Planner, 0.3) end
end
local WORK = { collect = 20, inbox = 20, bank = 25, vendor = 20, shop = 60, farm = 600, craft = 30, send = 25 }
local hooked
local function hook()
  local q = quest()
  if hooked or not q then return end
  hooked = true
  q.Planner.AddTasks(function(st, lv, add, travel)
    if not sent or not st.pos then return end
    local later, never = q.Planner.later or {}, q.char and q.char.noTask or {}
    for i, s in ipairs(G.list) do
      local key = "altorders:route:" .. s.key
      -- (taken off the route there: the order goes on waiting here)
      if never[key] then never[key] = nil; A.After(0, function() G.Stop() end) return end
      -- (left for later there: what comes after it waits with it)
      if later["task" .. key] then return end
      if not st.tasks[key] then
        local pt = s.place and s.place.pt or st.pos
        local t = travel(st.pos, pt, lv) + (WORK[s.kind] or 30)
        local _, req, orders = G.Run()
        -- (far above any quest: you asked for it. The planner's own shortest-order pass still puts what's on the way in between)
        add({ key = key, text = plain(s.title), short = plain(s.title), tex = A.Window.Icon(s) or A.Window.Icon(s.e), lines = s.sub and { "  " .. s.sub } or nil,
          why = { req and ("AltOrders: %s, step %d of %d."):format(plain(X.Words(req.items)), i, #G.list) or ("AltOrders: your %d orders, step %d of %d."):format(#orders, i, #G.list) } }, pt, t, (t + 5) * 1e6)
        return
      end
    end
  end)
end
A:On("PLAYER_LOGIN", hook)

-- ------------------------------------------------------------------ the buttons
-- what = one order, or "all": also those still to come
function G.Start(what, mode)
  local reqs = set(what)
  if not next(reqs) then return end
  if mode == "route" then
    local ok, why = G.CanRoute()
    if not ok then A:Print(why .. " Use Start order instead: EverArrow leads you, and that route stays as it is.") return end
  elseif not arrow() then A:Print("EverArrow leads the way: without it you only see the steps.") end
  if not L.Ready() then A:Print("EyeKneed knows where mailboxes, vendors and farming spots are: without it there's no way to them.") end
  loopEnd(true)
  clear()
  ended, once = {}, nil
  A.db.run = { reqs = reqs, all = what == "all" or nil, mode = mode }
  cache = empty()
  -- (Questicus plans with the places: the loops have to be known)
  if mode == "route" then L.Allow() end
  A.Panel.Wake()
  G.Update()
  A:Send("AO_CHANGED")
end
-- one more (or all the others) onto the route that's running
function G.Add(what)
  local r = A.db.run
  if not r then return G.Start(what, "start") end
  if what == "all" then r.all = true end
  for id in pairs(set(what)) do r.reqs[id] = true end
  G.Update()
  local _, _, list = G.Run()
  A:Print((#list == 1 and "one order is on the route now." or ("%d orders are on the route now."):format(#list)) .. (r.paused and " It's paused: /ao pause goes on." or ""))
  A:Send("AO_CHANGED")
end
function G.Take(id)
  local r = A.db.run
  if not r or not r.reqs[id] then return end
  r.all = nil
  for k in pairs(set(id)) do r.reqs[k] = nil end
  if not next(r.reqs) then return G.Stop() end
  G.Update()
  A:Send("AO_CHANGED")
end
function G.Stop(quiet)
  if not A.db.run then return end
  A.db.run = nil
  G.list = {}
  loopEnd(true)
  clear()
  G.Tell()
  if not quiet then A:Print("the route has ended. The orders themselves go on waiting.") end
  A:Send("AO_CHANGED")
end
function G.Pause(on)
  local r = G.Run()
  if not r then return end
  r.paused = on or nil
  if not on then ended = {} end
  G.Update()
  A:Send("AO_CHANGED")
end
-- the loop was ended by hand: once more
function G.Again() local s = G.list[1]; if s and s.leg then ended[s.key] = nil; G.Farm(s, true); A:Send("AO_CHANGED") end end
function G.Ended(s) return s and ended[s.key] or false end

A:On("AO_CHANGED", function() A.Throttle("route", 0.15, G.Update) end)
A:On("AO_READY", function()
  local e = arrow()
  if e and e.RegisterCallback then
    -- (you stopped the arrow yourself: the route waits until you say so)
    pcall(e.RegisterCallback, e, "STOPPED", function(t, why)
      if type(t) ~= "table" or t.source ~= SOURCE then return end
      led = nil
      if why == "you" then if once then once = nil else G.Pause(true) end elseif why == "arrived" then once = nil end
    end)
  end
  local E = _G.EyeKneed
  if type(E) == "table" and E.On then
    pcall(E.On, E, "IN_RUN_DONE", function(why, run)
      if not ours or run ~= ours.run then return end
      local key = ours.key
      ours = nil
      raise(false)
      -- (enough of it: the orders are worked out with what's in the bags now, before the next look finds the same loop still to do)
      if why == "goal" then S.ReadBags(); P.Run() else ended[key] = true end
      A:Send("AO_CHANGED")
    end)
    pcall(E.On, E, "IN_READY", function() cache = empty(); A:Send("AO_CHANGED") end)
  end
  tidy()
  local r, q, list = G.Run()
  if r and #X.Build(r.reqs) > 0 then A:Print(q and ("going on with your order: %s."):format(plain(X.Words(q.items))) or ("going on with your %d orders."):format(#list)) end
  G.Update()
  -- (coming close to a loop on Questicus' route; a place that wasn't known yet)
  local function look() if G.Run() and not A.InCombat() then G.Update() end A.After(3, look) end
  A.After(3, look)
end)
A:Command("stop", "end the route of the order you're on", function() G.Stop() end)
A:Command("pause", "the route waits / goes on", function() local r = G.Run(); if r then G.Pause(not r.paused) end end)
