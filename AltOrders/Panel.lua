-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- The small panel beside the game: on a route the step you're on, what comes after it and Pause / End; else what there is to do on this
-- character, with Start order. It's there while there is something to do or to wait for.
local A = AltOrders
local T, X, W, G = A.T, A.Steps, A.Window, A.Route
local Q = {}
A.Panel = Q
local WIDTH, MOST = 300, 3
local f, hidden

local function build()
  f = T.Window("AltOrdersPanel", WIDTH, 100, "AltOrders", A.db.panel)
  if not A.db.panel.at then f:ClearAllPoints(); f:SetPoint("RIGHT", UIParent, "RIGHT", -60, 120) end
  f.close:SetScript("OnClick", function()
    hidden = true; f:Hide()
    -- (its stop button goes with it)
    if A.Post.Chain() then A.Post.StopAll() end
  end)
  f.open = T.Button(f.bar, "Board", 50, 18)
  f.open:SetPoint("RIGHT", f.close, "LEFT", -4, 0)
  f.open:SetScript("OnClick", function() W.Toggle("board") end)
  f.bar:HookScript("OnDragStart", function() Q.Dragged(true) end)
  f.bar:HookScript("OnDragStop", function() Q.Dragged(false) end)
  f.board = T.Kit.New(f, WIDTH - 16)
  f.board.nobar = true
  f.board.scroll:SetPoint("TOPLEFT", 8, -32); f.board.scroll:SetPoint("BOTTOMRIGHT", -8, 8)
end
-- a step: picture, words, its buttons on the right; returns its height
-- (the first one's card and the last button of the step that moves: Fx.lua draws on them)
local card1, mover
local function step(c, y, w, o, sel)
  local card, bw = c:Card(0, y, w, 10, { sel = sel, item = o.item }), 0
  local mine = o.key == "send" and (not A.Fx.road or A.Fx.road.to == o.to)
  if sel or mine then card1 = card end
  for i, b in ipairs(o.buttons or {}) do
    local n, k = c:Button(w - 8 - bw, y + 9, 0, 24, b[1], b[2], { right = true, dim = b[4] })
    bw = bw + n + 5
    if i == 1 and mine then mover = k end
  end
  c:Icon(9, y + 9, 26, W.Icon(o), true)
  local room = w - 44 - bw - 10
  -- (two buttons leave too little room for the words: those go under them)
  local dy, x = 0, 44
  if room < 110 then dy, x, room = 32, 9, w - 18 end
  local _, h1 = c:Text(x, y + 8 + dy, room, o.title, 12, sel and "text" or "gold", { wrap = true, lines = 3 })
  local sub, h2 = o.off or o.sub, 0
  if sub and sub ~= "" then _, h2 = c:Text(x, y + 11 + dy + h1, room, sub, 11, "dim", { wrap = true, lines = 3 }) end
  local h = math.max(44, h1 + h2 + 19 + dy)
  card:SetHeight(h)
  return h
end
local function small(c, y, w, item, text)
  if item then c:Icon(4, y + 2, 14, item, true) end
  local x = item and 24 or 4
  local _, h = c:Text(x, y + 2, w - x - 4, text, 11, "dim", { wrap = true, lines = 2 })
  return math.max(18, h + 6)
end
-- ------------------------------------------------------------------ beside the mail window while there's mail to do, and back again
-- the author, 2026-12-25: "anchor the panel to the mailbox so the animation lines up with it, then after mail box is close move it back, animate
-- the panel move". Where you had it (A.db.panel.at) is never written here.
local GAP, LONG = 12, 0.55
local dock                               -- { home = on its way back, from = { x, y }, t, off, side, loose = you dragged it this time }
local gliding = false
local dragging                           -- { visit = it was beside a mailbox, at = its own place then }
local function scale() return (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1) end
-- its top left corner, in UIParent's measure
local function corner()
  local l, t, k = f:GetLeft(), f:GetTop(), scale()
  if l and t then return l * k, t * k end
end
local function put(x, y)
  local k = scale()
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / k, y / k)
end
local FX = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local FY = { TOP = 1, TOPLEFT = 1, TOPRIGHT = 1, BOTTOM = 0, BOTTOMLEFT = 0, BOTTOMRIGHT = 0 }
-- (kept on the screen, as the window itself is)
local function inside(x, y)
  local k = scale()
  local w, h = f:GetWidth() * k, f:GetHeight() * k
  return math.max(0, math.min(UIParent:GetWidth() - w, x)), math.max(math.min(h, UIParent:GetHeight()), math.min(UIParent:GetHeight(), y))
end
local function own() local at = A.db.panel.at; if at then return at[1], at[2], at[3] end return "RIGHT", -60, 120 end
local function home()
  local p, x, y = own()
  local fx, fy, k = FX[p] or 0.5, FY[p] or 0.5, scale()
  local w, h = f:GetWidth() * k, f:GetHeight() * k
  return inside(UIParent:GetWidth() * fx + x * k - w * fx, UIParent:GetHeight() * fy + y * k + h * (1 - fy))
end
local function atHome()
  local p, x, y = own()
  f:ClearAllPoints()
  f:SetPoint(p, UIParent, p, x, y)
end
-- beside the mail window: on its right, else on its left; nil: no room, or no such window
local function beside()
  local m = _G.MailFrame
  if not m or not m:IsShown() then return end
  local a, b = A.Edges(m, { "OpenMailFrame", "EllesmereUIMailAltList" })
  local top = m:GetTop()
  if not a or not top then return end
  local k = (m:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  local w = f:GetWidth() * scale()
  if b + GAP + w <= UIParent:GetWidth() then return b + GAP, top * k, b - m:GetRight() * k, "R" end
  if a - GAP - w >= 0 then return a - GAP - w, top * k, a - m:GetLeft() * k, "L" end
end
local function stop() dock = nil; gliding = false; A.Fx.Loop("dock") end
local function glide() dock.from = { corner() }; dock.t = nil; gliding = dock.from[1] ~= nil end
local function follow(t)
  if not dock or not f then stop() return end
  if dragging then return end
  if dock.loose then return end
  local x, y, off, side
  if dock.home then x, y = home()
  else
    x, y, off, side = beside()
    -- (the window is gone or the room beside it: Q.Undock starts another one of these, from the next frame on)
    if not x then A.After(0, function() if dock and not dock.home and not beside() then Q.Undock() end end) return end
    -- (something opened beside the window: round it. The window itself being dragged: right along)
    if dock.side and (side ~= dock.side or math.abs(off - dock.off) > 2) then dock.off, dock.side = off, side; glide() end
    dock.off, dock.side = off, side
    x, y = inside(x, y)
  end
  if gliding then
    dock.t = dock.t or t
    local p = math.min(1, (t - dock.t) / LONG)
    local e = A.Fx.Ease(p)
    x, y = dock.from[1] + (x - dock.from[1]) * e, dock.from[2] + (y - dock.from[2]) * e
    if p >= 1 then
      gliding = false
      if dock.home then stop(); atHome(); A.Throttle("panel", 0.05, Q.Refresh) return end
    end
  elseif dock.home then stop(); atHome() return end
  if x ~= dock.x or y ~= dock.y then dock.x, dock.y = x, y; put(x, y) end
end
local MAIL = { send = true, collect = true, inbox = true }
-- steps = what there is to do; fresh: the panel only just appeared, it does so where it belongs
local function settle(steps, fresh)
  if fresh then dragging = nil end
  if dragging then return end
  if not A.Fx.On() then if dock then stop(); atHome() end return end
  if not A.Scan.atMail then return end
  if dock and not dock.home then if fresh and not dock.loose then gliding = false end return end
  local todo = A.Fx.Busy()
  local prof = _G.ProfessionsFrame and ProfessionsFrame:IsShown()
  for _, e in ipairs(steps) do if e.here and (MAIL[e.key] or e.key == "craft" and prof) then todo = true end end
  if not todo or not beside() then return end
  dock = {}
  if not fresh then glide() end
  A.Fx.Loop("dock", follow)
  if fresh then follow(0) end
end
function Q.Undock()
  if not dock or dock.home or dragging then return end
  if not (f and f:IsShown()) or not A.Fx.On() then stop(); if f then atHome() end return end
  dock = { home = true }
  glide()
  A.Fx.Loop("dock", follow)
end
A:On("MAIL_CLOSED", function() Q.Undock() end)
-- it stands beside the mail window (or is on its way there)
function Q.Docked() return dock ~= nil and not dock.home and not dock.loose end
-- you drag it yourself: nothing else moves it meanwhile. Dropped beside a mailbox it stays there until that closes, and its own place is
-- kept; dropped anywhere else that's its new place, as always
function Q.Dragged(on)
  if on then
    dragging = { visit = dock ~= nil and not dock.home and not dock.new, at = A.db.panel.at }
    gliding = false
    if dock and dock.home then stop() end
    return
  end
  local d = dragging
  dragging = nil
  if not d then return end
  if d.visit then A.db.panel.at = d.at end
  if A.Scan.atMail and beside() then dock = { loose = true, new = not d.visit }
  elseif d.visit then
    dock = { home = true }
    glide()
    A.Fx.Loop("dock", follow)
  else stop() end
end
function Q.Refresh()
  if not A.db or not A.Scan.ready then return end
  local run, req, list = G.Run()
  local steps, wait = X.Build(run and run.reqs), X.Waiting()
  if not run and (not A.db.opt.panel or #steps == 0 and #wait == 0 and not A.Fx.Busy() and not A.Post.Chain()) or hidden then
    -- (what waits for the next mailbox is told here: not without it)
    if hidden or not A.db.opt.panel then A.Post.Disarm(true) end
    -- (nothing left on it: first it goes back to its place)
    if f and f:IsShown() and gliding and not hidden and A.db.opt.panel then return end
    if f then f:Hide() end
    return
  end
  if not f then build() end
  local c, w, y = f.board, WIDTH - 16, 0
  local fresh = not f:IsShown()
  f:Show()
  -- on a route: what there is to do here for the other orders stands there too (the author, 2026-12-25: "I have 3 orders but only one is
  -- showing up in the panel"); the heading names the one order only when it's the only one
  local also, orders = {}, math.max(1, #list)
  if run then
    -- (one letter or one mailbox can be for several orders: it stands there once)
    local seen = {}
    local function new(e)
      if e.key ~= "send" and e.key ~= "collect" then return true end
      local k = e.key .. (e.to or "")
      if seen[k] then return false end
      seen[k] = true
      return true
    end
    for _, e in ipairs(steps) do new(e) end
    for _, q in ipairs(G.Rest()) do
      local todo = X.Build(q.set)
      if #todo > 0 then orders = orders + 1 end
      for _, e in ipairs(todo) do if new(e) then also[#also + 1] = { e, q } end end
    end
  end
  f.title:SetText(orders > 1 and ("%d orders"):format(orders) or run and req and (#req.items == 1 and ("%d x %s"):format(req.items[1].n, A.Data.Name(req.items[1].item)) or "Order for " .. A.Scan.Name(req.to, true)) or "AltOrders")
  c:Begin()
  card1, mover = nil, nil
  if run and not req then
    local t = {}
    for _, q in ipairs(list) do for _, i in ipairs(q.items) do X.Sum(t, i.item, i.n) end end
    y = y + small(c, y, w, "Interface\\Icons\\INV_Misc_Note_01", ("Your route, %d orders: %s"):format(#list, X.Words(t, 3)))
  elseif run and orders > 1 then y = y + small(c, y, w, select(3, A.Data.Item(req.items[1].item)), ("Your route: %s for %s"):format(X.Words(req.items), X.Who(req.to))) end
  if run and run.paused then
    y = y + step(c, y, w, { title = "The route waits.", sub = #steps .. " to do on this character", item = list[1].items[1].item }, true) + 6
  elseif run and #G.list > 0 then
    local s = G.list[1]
    local o = { key = s.e.key, to = s.e.to, title = s.title, sub = s.sub, item = s.item or s.e.item, icon = s.e.icon, buttons = W.StepButtons(s.e) }
    if s.leg then
      o.buttons = G.Ended(s) and { { "Farm on", G.Again } } or {}
    elseif s.place and not s.e.here then o.sub = (s.sub and s.sub .. "\n" or "") .. s.place.name .. (s.place.zone and ", " .. s.place.zone or "") end
    y = y + step(c, y, w, o, true) + 5
    for i = 2, math.min(MOST, #G.list) do y = y + small(c, y, w, W.Icon(G.list[i]) or W.Icon(G.list[i].e), "then: " .. G.list[i].title) end
    if #G.list > MOST then c:Text(24, y, w, ("and %d more"):format(#G.list - MOST), 11, "dim"); y = y + 17 end
  elseif run then
    -- (nothing left here: who is next)
    y = y + step(c, y, w, { title = "Nothing left to do here for now.", item = list[1].items[1].item }, true) + 5
    for _, e in ipairs(X.Others()) do y = y + small(c, y, w, "Interface\\Icons\\INV_Misc_Note_01", ("Log in to %s: %s"):format(A.Scan.Name(e.id), table.concat(e.texts, ", "))) end
  else
    -- (which orders this is about)
    local list = A.Plan.Groups(A.Plan.Open)
    for i = #list, 1, -1 do if #X.Build(list[i].set) == 0 then table.remove(list, i) end end
    for i = 1, math.min(2, #list) do
      local q = list[i]
      y = y + small(c, y, w, select(3, A.Data.Item(q.items[1].item)), ("Work order for %s: %s"):format(X.Who(q.to), X.Words(q.items)))
    end
    if #list > 2 then c:Text(24, y, w, ("and %d more"):format(#list - 2), 11, "dim"); y = y + 17 end
    if #list > 0 then y = y + 3 end
    for i = 1, math.min(MOST, #steps) do
      local e = steps[i]
      y = y + step(c, y, w, { key = e.key, to = e.to, title = e.title, sub = e.sub, off = e.off, item = e.item, icon = e.icon, buttons = W.StepButtons(e) }, i == 1) + 5
    end
    if #steps > MOST then c:Text(4, y, w, ("and %d more"):format(#steps - MOST), 11, "dim"); y = y + 17
    elseif #list == 1 then for _, e in ipairs(X.Soon(list[1].set, X.Build(list[1].set))) do y = y + small(c, y, w, W.Icon(e), "then: " .. e.title) end end
  end
  if not (run and run.paused) then
    for i = 1, math.min(MOST, #wait) do y = y + small(c, y, w, select(3, A.Data.Item(wait[i].item)), wait[i][1]) end
    if #wait > MOST then c:Text(24, y, w, ("and %d more"):format(#wait - MOST), 11, "dim"); y = y + 17 end
  end
  if #also > 0 then
    y = y + small(c, y, w, nil, "Your other orders:")
    local most = #wait > 0 and 2 or MOST
    for i = 1, math.min(most, #also) do
      local e, q = also[i][1], also[i][2]
      -- (a step says itself what it's for, except these)
      local sub = e.off or e.sub
      if e.key ~= "send" and e.key ~= "craft" then sub = (sub and sub .. "\n" or "") .. ("for %s: %s"):format(X.Who(q.to), X.Words(q.items, 2)) end
      y = y + step(c, y, w, { key = e.key, to = e.to, title = e.title, sub = sub, item = e.item, icon = e.icon, buttons = W.StepButtons(e) }) + 5
    end
    if #also > most then c:Text(4, y, w, ("and %d more, see the board"):format(#also - most), 11, "dim"); y = y + 17 end
  end
  if run and #G.Rest() > 0 then
    local b = W.AllButtons()[1]
    c:Button(0, y + 2, w, 24, b[1], b[2], { sel = true, tip = "Everything on one trip: fetch what all of them need, craft it, mail it." })
    y = y + 30
  end
  -- everything that's ready for the mail with one click, on a route and away from a mailbox too
  local text, fn, how = A.Post.Batch()
  if text then c:Button(0, y + 2, w, 24, text, fn, how); y = y + 30 end
  if run then
    y = y + 2
    c:Button(0, y, w / 2 - 3, 24, run.paused and "Go on" or "Pause", function() G.Pause(not run.paused) end, { sel = run.paused })
    c:Button(w / 2 + 3, y, w / 2 - 3, 24, "End the route", function() G.Stop() end, { dim = true })
    y = y + 28
  elseif #steps > 0 then
    local lot = W.AllButtons()
    if lot[1] then
      c:Button(0, y + 2, lot[2] and w / 2 - 3 or w, 24, lot[1][1], lot[1][2], { sel = true, tip = "One route for all of them: fetch what they need, craft it, mail it." })
      if lot[2] then c:Button(w / 2 + 3, y + 2, w / 2 - 3, 24, "All to route", lot[2][2], { tip = "The same steps, as part of the route Questicus guides." }) end
      y = y + 30
    end
    local first
    for _, r in ipairs(A.Plan.Groups(A.Plan.Open)) do if not first and #X.Build(r.set) > 0 then first = r end end
    if first and not lot[1] then
      local b = W.StartButtons(first)
      local bw = b[2] and w / 2 - 3 or w
      c:Button(0, y + 2, bw, 24, "Start order", b[1][2], { sel = true })
      if b[2] then c:Button(w / 2 + 3, y + 2, bw, 24, "Send to route", b[2][2], { tip = "Questicus' route takes the steps in." }) end
      y = y + 30
    end
  end
  local line = A.Fx.Busy() and A.Fx.HIGH or 0
  f:SetHeight(y + 40 + line)
  settle(steps, fresh)
  c:Finish(y)
  A.Fx.Road(f, w)
  A.Fx.Button(mover)
end
-- where things come from and go to: the step you're on
function Q.Card() return f and f:IsShown() and (card1 or f) or nil end
function Q.Wake() hidden = false end
function Q.Show() hidden = false; A.db.opt.panel = true; Q.Refresh() end
A:On("AO_CHANGED", function() A.Throttle("panel", 0.2, Q.Refresh) end)
A:On("AO_READY", function()
  Q.Refresh()
  local n = #X.Build()
  if n > 0 and A.db.opt.login and not G.Run() then 
    local e = X.Build()[1]
    A:Print(("work order on this character: %s%s%s. /ao shows it."):format(e.title, e.sub and " - " .. e.sub or "", n > 1 and (", and %d more"):format(n - 1) or ""))
  end
end)
A:Command("panel", "the small panel on / off", function()
  if A.db.opt.panel and not hidden then A.db.opt.panel = false; Q.Refresh() else Q.Show() end
end)
A:Command("new", "order something", function() W.Show("new") end)
A:Command("orders", "how your orders stand", function() W.Show("orders") end)
