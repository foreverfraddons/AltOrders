-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- The big window, drawn like Questicus': the order board (the layout the author picked, 2026-12-25) and the pages behind the buttons at the top
-- right; what to do next at the bottom of all of them.
--   W.Page{ key, title, tab = its button at the top (none: opened from elsewhere), draw, left(c, w) = what stands at the top left instead of the title, split = a list of its own on the left, right = one on the right, head = height of the board over all three }
--   draw(c, w, h, b): c = the main board, b = { side, top, right } with their widths b.sw, b.tw, b.rw; returns the heights of c, side, right
local A = AltOrders
local T, K = A.T, A.T.Kit
local X = A.Steps
local W = { pages = {}, by = {}, page = "board", st = {} }
A.Window = W
local floor, max, min = math.floor, math.max, math.min
W.W, W.H, W.HEAD = 976, 612, 50
local win, foot

-- (before = the page whose button it stands in front of)
function W.Page(p)
  local at = #W.pages + 1
  for i, q in ipairs(W.pages) do if p.before and q.key == p.before then at = i end end
  table.insert(W.pages, at, p)
  W.by[p.key] = p
end
-- what a page remembers while you play
function W.St(key) local s = W.st[key]; if not s then s = {}; W.st[key] = s end return s end
function W.Shown(key) return win ~= nil and win:IsShown() and (key == nil or W.page == key) end

local function drawHead(p)
  local c = win.head
  c:Begin()
  local x = win.pageW
  for i = #W.pages, 1, -1 do
    local t = W.pages[i]
    if t.tab then x = x - c:Button(x, 6, 0, 26, t.tab, function() W.Show(t.key) end, { sel = t.key == p.key, right = true }) - 5 end
  end
  if p.left then p.left(c, x - 8) else c:Text(0, 8, x - 8, type(p.title) == "function" and p.title() or p.title, 18, "accent") end
  c:Finish(W.HEAD)
end
local function icon(e) return e.item and select(3, A.Data.Item(e.item)) or e.icon end
W.Icon = icon
local function drawFoot(steps)
  local e = steps[1]
  foot.now:SetText(e and "Now" or "")
  local nw = e and (foot.now:GetStringWidth() or 24) + 10 or 0
  foot.icon:SetTexture(e and icon(e) or A.MEDIA .. "i_altorders")
  foot.text:ClearAllPoints()
  foot.text:SetPoint("LEFT", 36 + nw, 0)
  local on = e and e.button and e.fn and not (e.off)
  foot.go:SetShown(on and true or false)
  local x = W.W - 12
  if on then
    foot.go:SetText(e.button)
    foot.go.fn = e.fn
    local w = max(56, floor((foot.go.label:GetStringWidth() or 40) + 20))
    foot.go:SetWidth(w)
    x = x - w - 10
  end
  foot.text:SetText(e and e.title .. (e.sub and e.key ~= "craft" and ":  " .. e.sub or "") or "Nothing to do on this character.")
  foot.text:SetWidth(max(40, x - 36 - nw))
end

local function build()
  win = T.Window("AltOrdersWindow", W.W, W.H, "AltOrders", A.db.win)
  win:SetFrameStrata("MEDIUM")
  if win.SetToplevel then win:SetToplevel(true) end
  T.Scale(win, A.db.opt.scale or 1)
  if UISpecialFrames then table.insert(UISpecialFrames, "AltOrdersWindow") end
  win.who = T.Text(win.bar, 12, T.c.dim)
  win.who:SetPoint("RIGHT", win.close, "LEFT", -8, 0)
  local function rule(parent)
    local l = parent:CreateTexture(nil, "BORDER")
    l:SetTexture("Interface\\Buttons\\WHITE8x8"); l:SetVertexColor(T.c.line[1], T.c.line[2], T.c.line[3], 1); T.Skin(l, T.c.line)
    return l
  end
  win.host = CreateFrame("Frame", nil, win)
  win.host:SetPoint("TOPLEFT", 18, -36); win.host:SetPoint("BOTTOMRIGHT", -18, 46)
  win.pageW, win.pageH = W.W - 36, W.H - 36 - 46 - W.HEAD
  win.main, win.side, win.top, win.right = K.New(win.host, win.pageW), K.New(win.host, 200), K.New(win.host, win.pageW), K.New(win.host, 200)
  win.head = K.New(win.host, win.pageW)
  win.head.nobar = true
  win.head.scroll:SetPoint("TOPLEFT"); win.head.scroll:SetPoint("TOPRIGHT"); win.head.scroll:SetHeight(W.HEAD)
  foot = CreateFrame("Frame", nil, win)
  foot:SetPoint("BOTTOMLEFT", 2, 2); foot:SetPoint("BOTTOMRIGHT", -2, 2); foot:SetHeight(36)
  T.RFill(foot, { 0, 0, 0, 0.3 }, 6, "BACKGROUND", 0)
  local fl = rule(foot)
  fl:SetPoint("TOPLEFT"); fl:SetPoint("TOPRIGHT"); fl:SetHeight(1)
  foot.icon = foot:CreateTexture(nil, "ARTWORK"); foot.icon:SetSize(18, 18); foot.icon:SetPoint("LEFT", 10, 0)
  foot.now = T.Text(foot, 12, T.c.dim); foot.now:SetPoint("LEFT", 36, 0)
  foot.text = T.Text(foot, 12, T.c.text); foot.text:SetWordWrap(false)
  foot.go = T.Button(foot, "", 60, 22)
  foot.go:SetPoint("RIGHT", -10, 0)
  foot.go:SetScript("OnClick", function(s) GameTooltip:Hide(); if s.fn then s.fn() end end)
  win:SetScript("OnHide", function() GameTooltip:Hide() end)
end

local function place(b, on, l, t, r, bt, w)
  b.scroll:SetShown(on)
  b.scroll:ClearAllPoints()
  b.scroll:SetPoint("TOPLEFT", l, -t - W.HEAD); b.scroll:SetPoint("BOTTOMRIGHT", win.host, "BOTTOMRIGHT", -r, bt)
  b.w = w
  b.body:SetWidth(w)
end
function W.Refresh()
  if not W.Shown() or not A.me then return end
  local p = W.by[W.page] or W.pages[1]
  local steps = X.Build()
  win.title:SetText(A.Color(T.HEX.accent, "AltOrders"))
  local c = A.db.chars[A.me]
  win.who:SetText(A.Scan.Name(A.me) .. ", level " .. (c.level or "?"))
  drawHead(p)
  drawFoot(steps)
  local head, l, r = p.head or 0, p.split and p.split + 14 or 0, p.right and p.right + 14 or 0
  local w, h = win.pageW, win.pageH
  local boards = { win.main, win.side, win.top, win.right }
  for _, b in ipairs(boards) do
    if b.page ~= p.key then b.page = p.key; b.scroll:SetVerticalScroll(0) end
    b:Begin()
  end
  place(win.top, head > 0, 0, 0, 0, h - head, w)
  place(win.side, p.split ~= nil, 0, head, w - (p.split or 0), 0, p.split or 1)
  place(win.right, p.right ~= nil, w - (p.right or 0), head, 0, 0, p.right or 1)
  place(win.main, true, l, head, r, 0, w - l - r)
  local ok, a, b, d = pcall(p.draw, win.main, w - l - r, h - head, { side = win.side, top = win.top, right = win.right, sw = p.split, tw = w, rw = p.right, steps = steps })
  if not ok then
    if geterrorhandler then geterrorhandler()(a) end
    for _, x in ipairs(boards) do x:Begin() end
    win.main:Text(0, 4, w - l - r, "This page couldn't be drawn. Please report it with /bug.", 13, "bad", { wrap = true })
    a, b, d = 40, 1, 1
  end
  win.main:Finish(a or 1); win.side:Finish(b or 1); win.right:Finish(d or 1); win.top:Finish(max(1, head))
end
function W.Show(key, arg)
  if not A.db then return end
  if not win then build() end
  if key and W.by[key] then W.page = key end
  local p = W.by[W.page]
  if p.enter then p.enter(arg) end
  win:Show()
  if win.Raise then win:Raise() end
  W.Refresh()
end
function W.Hide() if win then win:Hide() end end
function W.Toggle(key) if W.Shown(key) then W.Hide() else W.Show(key) end end
function W.Scale(v) A.db.opt.scale = v; if win then T.Scale(win, v) end end
A:On("AO_CHANGED", function() if W.Shown() then A.Throttle("window", 0.1, W.Refresh) end end)

-- ------------------------------------------------------------------ pieces the pages share
-- a card: picture, words, buttons under them; o = { title, sub, item / icon, sel, bar = 0-1, buttons = { { text, fn, main }, ... }, off, fn }; returns its height
function W.Tile(c, x, y, w, o)
  local card = c:Card(x, y, w, 10, { sel = o.sel, item = o.item, fn = o.fn })
  c:Icon(x + 9, y + 9, 30, icon(o), true)
  local tx, tw = x + 49, w - 58
  local _, h1 = c:Text(tx, y + 8, tw, o.title, 13, "text", { wrap = true, lines = 3 })
  local h2, sub = 0, o.off or o.sub
  if sub then _, h2 = c:Text(tx, y + 11 + h1, tw, sub, 12, "dim", { wrap = true, lines = 4 }) end
  local h = max(48, h1 + h2 + 19)
  if o.bar then c:Bar(x + 9, y + h, w - 18, o.bar, 6); h = h + 14 end
  for _, b in ipairs(o.buttons or {}) do c:Button(x + 9, y + h, w - 18, 24, b[1], b[2], { sel = b[3], dim = b[4] }); h = h + 28 end
  if o.buttons and o.buttons[1] then h = h + 4 end
  card:SetHeight(h)
  return h
end
-- a box round everything that belongs to one order: o = { title, sub, items = { { item, n } }, on = it's on the route, right = room kept free, fn }
-- returns { y = where its inside begins, close(y) = the box ends there, returns that }
function W.Box(c, x, y, w, o)
  local card = c:Card(x, y, w, 10, { under = true, fill = "bg", alpha = 1, line = o.on and "accent" or "dim", fn = o.fn })
  local top, h = y, 0
  if o.title then
    c:Text(x + 10, y + 7, w - 20, o.title, 13, "accent")
    h = 25
    if o.sub then c:Text(x + 10, y + 23, w - 20, o.sub, 11, "dim"); h = 40 end
  else h = 5 end
  for _, i in ipairs(o.items or {}) do
    c:Icon(x + 9, y + h, 20, select(3, A.Data.Item(i.item)), true)
    c:Text(x + 36, y + h + 3, w - 46 - (o.right or 0), ("%d x %s"):format(i.n, A.Data.Link(i.item)), 13, "text")
    h = h + 24
  end
  h = h + (o.title and 1 or 3)
  c:Rect(x + 2, y + 2, w - 4, h - 2, "accent", 0.1)
  c:Rect(x + 1, y + h, w - 2, 1, o.on and "accent" or "dim", 0.6)
  return { y = y + h + 8, close = function(to) card:SetHeight(to - top + 5) return to + 5 end }
end
-- the buttons a step from Steps.lua has
function W.StepButtons(e)
  local t = {}
  if e.button and e.fn and not e.off then t[1] = { e.button, e.fn } end
  if e.second then t[#t + 1] = { e.second[1], e.second[2], nil, true } end
  return t
end
-- starting an order: led by EverArrow, or as steps of Questicus' route
-- (r = an order as P.Groups has it, or one of its requests)
function W.StartButtons(r)
  local run, only = A.Route.Run()
  if run then
    if only and only.set[r.id] then return W.RunButtons(run) end
    if A.Route.Has(r.id) then return { { "Take off the route", function() A.Route.Take(r.id) end, nil, true } } end
    return { { "Add to the route", function() W.Plan(r.id) end, true } }
  end
  local t = { { "Start order", function() W.Plan(r.id) end, true } }
  if _G.Questicus and #X.Build(r.set or (A.Plan.Group(r.id) or {}).set or r.id) > 0 then t[2] = { "Send to Questicus route", function() A.Route.Start(r.id, "route") end } end
  return t
end
function W.RunButtons(run)
  return { { run.paused and "Go on" or "Pause", function() A.Route.Pause(not run.paused) end, run.paused }, { "End the route", function() A.Route.Stop() end, nil, true } }
end
-- what goes for all orders together: one route for the lot
function W.AllButtons()
  local run, only = A.Route.Run()
  if run then
    local t, rest = not only and W.RunButtons(run) or {}, #A.Route.Rest()
    if rest > 0 then table.insert(t, 1, { rest == 1 and only and "Add the other order to the route" or ("Add all to the route (%d)"):format(rest), function() W.Plan("all") end, true }) end
    return t
  end
  local n = #A.Route.Rest()
  if n < 2 or #X.Build() == 0 then return {} end
  local t = { { ("Start all orders (%d)"):format(n), function() W.Plan("all") end, true } }
  if _G.Questicus then t[2] = { "Send all to Questicus route", function() A.Route.Start("all", "route") end } end
  return t
end
-- the choices for one material as buttons, in rows; returns y under them
-- (more = the same thing in other orders of the same character: set along)
function W.Choices(c, x, y, w, o, item, fn, more)
  local bx = x
  -- (chosen only when all of them have it that way)
  local set = {}
  for _, k in ipairs(more or {}) do for _, ch in ipairs(A.Plan.Choices(k, item)) do if ch.on then set[ch[1]] = (set[ch[1]] or 0) + 1 end end end
  for _, ch in ipairs(A.Plan.Choices(o, item)) do
    local bw, b = c:Button(bx, y, 0, 22, ch[1], function() if fn then fn() end for _, k in ipairs(more or {}) do A.Plan.SetWay(k, item, A.Copy(ch[2])) end A.Plan.SetWay(o, item, ch[2]) end, { sel = ch.on and (set[ch[1]] or 0) == #(more or {}) })
    -- (no room left in this row: into the next one)
    if bx + bw > x + w and bx > x then y = y + 26; bx = x; b:ClearAllPoints(); b:SetPoint("TOPLEFT", c.body, "TOPLEFT", bx, -y) end
    if bw > w then b:SetWidth(w) end
    bx = bx + bw + 5
  end
  return y + 26
end
-- a small head over a part of a page
function W.Part(c, x, y, w, text)
  c:Text(x, y, w, text, 13, "accent")
  c:Rect(x, y + 19, w, 1, "line")
  return y + 27
end
-- an order and everything it hangs on, line by line; st = P.Live(); returns y under it. open = { [key] = true }: the lines whose choices are shown
function W.Tree(c, x, y, w, st, o, open, depth)
  local D, S, P = A.Data, A.Scan, A.Plan
  local v = st.view[o.id] or {}
  depth = depth or 0
  local text, color = X.State(st, o)
  local what = o.how == "stock" and "mail" or o.how == "farm" and X.Verb(o.kind) or "craft"
  c:Icon(x, y + 1, 20, select(3, D.Item(o.item)), true)
  c:Text(x + 28, y, w - 28, ("%s: %s %d x %s"):format(S.Name(o.who), what, o.n, D.Link(o.item)), 12, "text")
  c:Text(x + 28, y + 15, w - 28, text, 11, color)
  y = y + 36
  if o.how ~= "craft" or o.done then return y end
  for _, l in ipairs(v.lines or {}) do
    local key = o.id .. ":" .. l.item
    local ok = l.have >= l.need
    local top = y
    local lx = x + 14
    c:Icon(lx + 8, y + 4, 18, select(3, D.Item(l.item)), true, { grey = not ok and l.wait == 0 })
    c:Text(lx + 34, y + 6, w * 0.36, ("%s / %d %s"):format(A.Color(ok and T.HEX.good or T.HEX.bad, min(l.have, l.need)), l.need, D.Link(l.item)), 12, "text")
    local sx, sw = lx + 34 + w * 0.36 + 8, w - (34 + 14 + w * 0.36 + 8) - (depth == 0 and 76 or 8)
    local sy, deeper = y + 6, {}
    for _, e in ipairs(X.Line(st, o, l)) do
      local _, eh = c:Text(sx, sy, sw, e[1], 12, e[2], { wrap = true, lines = 2 })
      sy = sy + eh + 3
      if e.order and e.order.how == "craft" then deeper[#deeper + 1] = e.order end
    end
    if not ok and o.who then
      c:Button(x + w - 6, y + 3, 62, 20, "Change", function() open[key] = not open[key] or nil; W.Refresh() end, { right = true, dim = true, sel = open[key], tip = "Where this comes from: farm it, buy it, or ask somebody else." })
    end
    y = max(sy, y + 26)
    if open[key] then
      y = W.Choices(c, lx + 34, y, w - 56, o, l.item, function() open[key] = nil end) + 2
    end
    for _, k in ipairs(deeper) do y = W.Tree(c, lx + 34, y + 2, w - 48, st, k, open, depth + 1) end
    y = y + 3
    c:Rect(lx, y - 2, w - 14, 1, "line", 0.5)
    c:Rect(lx, top, 1, y - top - 3, "line", 0.8)
  end
  return y + 6
end
