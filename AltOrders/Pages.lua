-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- The pages of the big window: the board, how to get each piece, New order, Orders, Characters, Options.
local A = AltOrders
local T = A.T
local D, S, P, C, X, W = A.Data, A.Scan, A.Plan, A.Craft, A.Steps, A.Window
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local ICON = "Interface\\Icons\\"

-- ------------------------------------------------------------------ the board: do now, waiting on others, in the mail, finished
local B = W.St("board")
B.open = {}
local function involved(r, id)
  if r.to == id then return true end
  for _, o in pairs(A.db.orders) do if o.req == r.id and o.who == id then return true end end
  return false
end
-- how much a character has to do: a number, words
local function busy(id)
  if id == A.me then local n = #X.Build(); return n, n > 0 and n .. " to do" or "nothing to do" end
  for _, e in ipairs(X.Others()) do if e.id == id then return #e.texts, #e.texts .. " to do" end end
  for _, r in pairs(A.db.reqs) do if not r.state and involved(r, id) then return 0, "waiting" end end
  return 0, "nothing to do"
end
local function pick(id) return function() B.who = id; W.Refresh() end end
W.Page({ key = "board", title = "Order board", tab = "Board", enter = function() B.who = nil end, left = function(c, w)
  local ids, n = S.List(A.me), {}
  for _, id in ipairs(ids) do n[id] = { busy(id) } end
  table.sort(ids, function(p, q)
    if (p == A.me) ~= (q == A.me) then return p == A.me end
    if n[p][1] ~= n[q][1] then return n[p][1] > n[q][1] end
    return (A.db.chars[p].name or "") < (A.db.chars[q].name or "")
  end)
  local x, room = 0, max(1, floor((w + 6) / 112))
  if #ids > room then room = max(1, floor((w - 44) / 112)) end
  for i, id in ipairs(ids) do
    if i > room then c:Button(x, 0, 38, 40, "+" .. #ids - room, function() W.Show("chars") end, { tip = "All your characters" }) break end
    c:Card(x, 0, 106, 40, { sel = id == (B.who or A.me), fn = pick(id) })
    c:Text(x + 9, 6, 92, S.Name(id), 13, "text")
    c:Text(x + 9, 22, 92, id == A.me and (n[id][1] > 0 and "you, " .. n[id][2] or "you") or n[id][2], 11, "dim")
    x = x + 112
  end
end, draw = function(c, w)
  local st, me = P.Live(), B.who or A.me
  if not A.db.chars[me] then B.who = nil; me = A.me end
  local cw = floor((w - 3 * 14) / 4)
  local cols, deep = {}, 0
  local function column(i, title, n)
    local x = (i - 1) * (cw + 14)
    c:Text(x, 2, cw - 30, title, 14, "accent")
    c:Text(x + cw - 2, 3, 30, tostring(n), 13, "dim", { right = true })
    c:Rect(x, 22, cw, 1, "line")
    cols[i] = 31
    return x
  end
  local function tile(i, x, o) cols[i] = cols[i] + W.Tile(c, x, cols[i], cw, o) + 8 end
  -- do now: one order after the other
  local groups, total = {}, 0
  if me == A.me then
    for _, g in ipairs(P.Groups(function(r) return not r.state and involved(r, me) end)) do
      local l = X.Build(g.set)
      if #l > 0 or g.to == A.me or A.Route.Has(g.id) then groups[#groups + 1] = { g, l, #groups }; if #l > 0 then total = total + 1 end end
    end
    -- (those you can do something for come first)
    table.sort(groups, function(p, q) if (#p[2] > 0) ~= (#q[2] > 0) then return #p[2] > 0 end return p[3] < q[3] end)
  end
  local mine
  for _, e in ipairs(X.Others()) do if e.id == me then mine = e.texts; total = #mine end end
  local x = column(1, me == A.me and "Do now" or "To do there", total)
  local first = true
  local text, fn, how = A.Post.Batch()
  if me == A.me then
    if text then c:Button(x, cols[1], cw, 28, text, fn, how); cols[1] = cols[1] + 32 end
    local top = W.AllButtons()
    for _, b in ipairs(top) do c:Button(x, cols[1], cw, 28, b[1], b[2], { sel = b[3], dim = b[4] }); cols[1] = cols[1] + 32 end
    if text or top[1] then cols[1] = cols[1] + 6 end
  end
  -- (each order in a box of its own: who it's for, what it is, what to do for it, its buttons)
  for _, g in ipairs(groups) do
    local r = g[1]
    local done = W.Box(c, x, cols[1], cw, { on = A.Route.Has(r.id), title = r.to == A.me and "For you" or "For " .. S.Name(r.to), sub = (r.fetch and "sent by " or "made by ") .. X.Who(r.who), items = r.items, fn = function() W.Show("orders", r.id) end })
    local y = done.y
    for _, e in ipairs(g[2]) do
      y = y + W.Tile(c, x + 7, y, cw - 14, { title = e.title, sub = e.sub, off = e.off, item = e.item, icon = e.icon, sel = first, buttons = W.StepButtons(e) }) + 6
      first = false
    end
    local gone = 0
    for _, q in ipairs(r.list) do if q.fetch and q.bad then gone = gone + q.bad; local _, th = c:Text(x + 11, y, cw - 22, ("Nobody has %d x %s any more."):format(q.bad, D.Link(q.item)), 11, "bad", { wrap = true }); y = y + th + 8 end end
    if #g[2] == 0 and gone == 0 then local _, th = c:Text(x + 11, y, cw - 22, "Nothing to do here for it right now.", 11, "dim", { wrap = true }); y = y + th + 8 end
    for _, b in ipairs(W.StartButtons(r)) do c:Button(x + 7, y, cw - 14, 24, b[1], b[2], { sel = b[3], dim = b[4] }); y = y + 28 end
    cols[1] = done.close(y + 3) + 12
  end
  for _, t in ipairs(mine or {}) do tile(1, x, { title = (t:gsub("^%l", string.upper)), sub = "Log in to " .. S.Name(me) .. " for it.", icon = ICON .. "INV_Misc_Note_01" }) end
  if total == 0 and #groups == 0 then
    local _, h = c:Text(x, cols[1], cw, me == A.me and "Nothing to do on this character." or "Nothing to do there.", 12, "dim", { wrap = true })
    cols[1] = cols[1] + h + 10
    if #P.ById(A.db.reqs, function(r) return not r.state end) == 0 then c:Button(x, cols[1], cw, 26, "New order", function() W.Show("new") end, { sel = true }); cols[1] = cols[1] + 34 end
  end
  -- waiting on others
  local wait = P.ById(A.db.orders, function(o) local r = A.db.reqs[o.req]; return o.to == me and o.who ~= me and r and not r.state and not o.done and o.n > o.sent end)
  -- (one box for each character it comes from; the same thing for several orders is one line)
  local from = {}
  for _, o in ipairs(wait) do
    local g = from[o.who]
    if not g then g = { who = o.who }; from[o.who] = g; from[#from + 1] = g end
    local v, up = st.view[o.id] or {}, o.up and A.db.orders[o.up]
    local k = up and o.how ~= "craft" and o.how .. o.item or o.id
    local e = g[k]
    if e then
      e.o.n = e.o.n + o.n - o.sent
      e.v.rem, e.v.have = e.v.rem + (v.rem or o.n - o.sent), e.v.have + (v.have or 0)
      if up then e.ups[#e.ups + 1] = up end
    else
      e = { id = o.id, req = o.req, o = A.Copy(o), v = A.Copy(v), ups = { up } }
      if k ~= o.id then e.o.n, e.o.sent = o.n - o.sent, 0; e.v.rem, e.v.have = v.rem or e.o.n, v.have or 0 end
      g[k] = e
      g[#g + 1] = e
    end
  end
  local lines = 0
  for _, g in ipairs(from) do lines = lines + #g end
  x = column(2, "Waiting on others", lines)
  for _, g in ipairs(from) do
    local box = W.Box(c, x, cols[2], cw, { title = "From " .. S.Name(g.who) })
    local y = box.y
    for _, e in ipairs(g) do
      local o, v, up = e.o, e.v, e.ups[1]
      local b = {}
      if up then b[1] = { "Get it another way", function() B.open[e.id] = not B.open[e.id] or nil; W.Refresh() end, B.open[e.id] } end
      y = y + W.Tile(c, x + 7, y, cw - 14, { title = ("%d %s"):format(o.n - o.sent, D.Link(o.item)), sub = X.State({ view = { [o.id] = v } }, o), item = o.item, buttons = b, fn = function() W.Show("orders", e.req) end,
        bar = o.how ~= "stock" and (v.rem or 0) > 0 and (v.have or 0) / v.rem or nil }) + 6
      if up and B.open[e.id] then
        local more = {}
        for i = 2, #e.ups do more[#more + 1] = e.ups[i] end
        y = W.Choices(c, x + 7, y, cw - 14, up, o.item, function() B.open[e.id] = nil end, more) + 4
      end
    end
    cols[2] = box.close(y + 1) + 12
  end
  -- in the mail
  local post = P.ById(A.db.parcels, function(p) return (p.st == "sent" or p.st == "seen") and (p.to == me or p.from == me) end)
  x = column(3, "In the mail", #post)
  for _, p in ipairs(post) do
    tile(3, x, { title = X.Words(p.items, 4), sub = ("%s to %s, sent %s.%s"):format(S.Name(p.from), S.Name(p.to), A.Ago(p.t), p.to == A.me and " Check your mailbox." or ""), icon = ICON .. "INV_Letter_15" })
  end
  -- finished
  local done = P.Groups(function(r) return r.state == "done" and involved(r, me) end)
  x = column(4, "Finished", #done)
  for i = #done, max(1, #done - 7), -1 do
    local r = done[i]
    tile(4, x, { title = X.Words(r.items, 4), sub = (r.fetch and "%s sent it to %s, %s" or "%s made it for %s, %s"):format(S.Name(r.who), X.Who(r.to), A.Ago(r.ended)), item = r.items[1].item, fn = function() W.Show("orders", r.id) end })
  end
  for i = 1, 4 do deep = max(deep, cols[i]) end
  return deep
end })

-- ------------------------------------------------------------------ before an order starts: how do you want to get each piece
local F = W.St("plan")
-- the orders it's about: one, or all of them together with what's on the route already
local function chosen(req)
  local set = req ~= "all" and A.Copy((P.Group(req) or {}).set or {}) or {}
  for id, q in pairs(A.db.reqs) do if not q.state and (req == "all" or A.Route.Run() and A.Route.Has(id)) then set[id] = true end end
  return set
end
-- the pieces you can still choose for, on every character that works on it: { { order, line, more = the same in other orders, need, have }, ... }
local function pieces(req)
  local own = req ~= "all" and (P.Group(req) or {}).set or {}
  local out, by = {}, {}
  for _, o in ipairs(P.ById(A.db.orders, function(o) local q = A.db.reqs[o.req]; return (req == "all" and q and not q.state and not A.Route.Has(o.req) or own[o.req]) and o.how == "craft" and not o.done end)) do
    for _, l in ipairs((P.view[o.id] or {}).lines or {}) do
      if l.have < l.need then
        local k = o.who .. ":" .. l.item
        local e = by[k]
        if e then e.more[#e.more + 1] = o; e.need = e.need + l.need; e.have = e.have + l.have
        else e = { o, l, more = {}, need = l.need, have = l.have }; by[k] = e; out[#out + 1] = e end
      end
    end
  end
  return out
end
function W.Plan(req)
  if #pieces(req) > 0 then W.Show("plan", req)
  elseif A.Route.Run() then A.Route.Add(req)
  else A.Route.Start(req, "start") end
end
W.Page({ key = "plan", title = function()
  local run = A.Route.Run()
  if F.req == "all" then return run and "Add all orders to the route" or "Start all orders" end
  local g = P.Group(F.req)
  return g and ("%s for %s: %s"):format(run and "Add to the route" or "Start order", X.Who(g.to), X.Words(g.items, 2)) or "Start order"
end, right = 330, enter = function(id) F.req = id or F.req end, draw = function(c, w, h, b)
  local all, run = F.req == "all", A.Route.Run()
  local r = not all and A.db.reqs[F.req] or nil
  local set, sig = chosen(F.req), {}
  for id in pairs(set) do sig[#sig + 1] = id end
  table.sort(sig)
  sig = table.concat(sig, ",")
  if sig == "" or not all and (not r or r.state) then c:Text(0, 0, w, all and "There are no open orders." or "This order is over.", 13, "dim"); return 30 end
  -- (the same set as long as it's the same orders: the steps are kept by it)
  if F.sig ~= sig then F.sig, F.set = sig, set end
  set = F.set
  local st, y = P.Live(), W.Part(c, 0, 0, w, "How do you want to get each piece?")
  local list = pieces(F.req)
  if #list == 0 then c:Text(0, y, w, "Everything is here or on its way.", 12, "dim"); y = y + 24 end
  for _, e in ipairs(list) do
    local o, l = e[1], e[2]
    local top = y
    local card = c:Card(0, y, w, 10, { under = true })
    c:Icon(10, y + 9, 28, select(3, D.Item(l.item)), true)
    c:Text(48, y + 8, w - 60, ("%s  (%s / %d)%s%s"):format(D.Link(l.item), A.Color(T.HEX.bad, min(e.have, e.need)), e.need, o.who ~= A.me and "  for " .. S.Name(o.who) or "",
      #e.more > 0 and (", for %d things"):format(#e.more + 1) or ""), 13, "text")
    local t = {}
    for _, q in ipairs(X.Line(st, o, l)) do t[#t + 1] = q[1] end
    if #e.more > 0 then
      local function way(k) local x = k.way and k.way[l.item]; return x and x.how .. tostring(x.who) .. tostring(x.spell) or "" end
      local same = true
      for _, k in ipairs(e.more) do if way(k) ~= way(o) then same = false end end
      t = { same and "Your choice counts for all of them" or "Not the same for each of them: a click sets all" }
    end
    local _, th = c:Text(48, y + 25, w - 60, table.concat(t, ".  "), 12, "dim", { wrap = true })
    y = W.Choices(c, 48, y + 33 + th, w - 58, o, l.item, nil, e.more) + 4
    card:SetHeight(y - top)
    y = y + 7
  end
  -- the way that makes
  local R = b.right
  local ry = W.Part(R, 6, 0, b.rw - 12, "Your route")
  local steps = A.Route.Make(set)
  for i, s in ipairs(steps) do
    R:Text(8, ry + 5, 18, tostring(i), 13, "accent")
    R:Icon(28, ry + 3, 22, W.Icon(s) or W.Icon(s.e), true)
    local _, h1 = R:Text(58, ry + 1, b.rw - 66, s.title, 12, "text", { wrap = true, lines = 2 })
    local sub = s.sub
    if s.place and s.place.zone and not s.leg then sub = (sub and sub .. "  -  " or "") .. s.place.zone end
    local _, h2 = R:Text(58, ry + 3 + h1, b.rw - 66, sub or "", 11, "dim", { wrap = true, lines = 2 })
    ry = ry + max(30, h1 + h2 + 11)
  end
  if #steps == 0 then local _, th = R:Text(8, ry, b.rw - 16, "Nothing to do on this character yet.", 12, "dim", { wrap = true }); ry = ry + th + 8 end
  local others = {}
  for _, k in ipairs(P.ById(A.db.orders, function(k) return set[k.req] and k.who ~= A.me and not k.done and k.n > k.sent end)) do
    local how = k.how == "stock" and "mail" or k.how == "farm" and X.Verb(k.kind) or "craft"
    local id = k.who .. how .. k.item
    if not others[id] then others[id] = { k.who, how, 0, k.item }; others[#others + 1] = others[id] end
    others[id][3] = others[id][3] + k.n - k.sent
  end
  if #others > 0 then
    ry = W.Part(R, 6, ry + 6, b.rw - 12, "On your other characters")
    for _, t in ipairs(others) do local _, th = R:Text(8, ry, b.rw - 16, ("%s: %s %d %s"):format(S.Name(t[1]), t[2], t[3], D.Link(t[4])), 12, "text", { wrap = true }); ry = ry + th + 5 end
    local _, th = R:Text(8, ry, b.rw - 16, "The route goes on there when you log in to them.", 11, "dim", { wrap = true })
    ry = ry + th + 6
  end
  if not A.Places.Ready() then local _, th = R:Text(8, ry, b.rw - 16, "EyeKneed isn't running: it knows the mailboxes, vendors and farming spots. Without it these steps have no way to them.", 11, "bad", { wrap = true }); ry = ry + th + 6 end
  if run then
    R:Button(6, ry + 6, b.rw - 12, 30, "Add to the route", function() A.Route.Add(F.req); W.Show("board") end, { sel = true, tip = "What it needs is fetched on the same trip, then everything is crafted and mailed together." })
    return y, 1, ry + 42
  end
  R:Button(6, ry + 6, b.rw - 12, 30, all and "Start all orders" or "Start order", function() A.Route.Start(F.req, "start"); W.Show("board") end, { sel = true, tip = "EverArrow leads you from step to step. Questicus' route stays as it is and goes on afterwards." })
  ry = ry + 42
  if _G.Questicus and #steps > 0 then
    local ok, why = A.Route.CanRoute()
    R:Button(6, ry, b.rw - 12, 26, "Send to Questicus route", function() A.Route.Start(F.req, "route"); W.Show("board") end, { dim = not ok, tip = ok and "The same steps, as part of the route Questicus guides." or why })
    ry = ry + 34
  end
  return y, 1, ry
end })

-- ------------------------------------------------------------------ Orders
local O = W.St("orders")
O.open = {}
W.Page({ key = "orders", title = "Orders", tab = "Orders", split = 270, enter = function(id) if id then O.pick = id end end, draw = function(c, w, h, b)
  local list = P.Groups()
  table.sort(list, function(p, q) if (p.state == nil) ~= (q.state == nil) then return p.state == nil end return p.id > q.id end)
  local r
  for _, g in ipairs(list) do if O.pick and g.set[O.pick] then r = g end end
  r = r or list[1]
  local y = 0
  for _, g in ipairs(list) do
    local h0 = 24 + 17 * #g.items
    b.side:Card(0, y, b.sw, h0 + 5, { sel = g == r, fn = function() O.pick = g.id; W.Refresh() end })
    b.side:Text(9, y + 6, b.sw - 18, ("%s for %s"):format(S.Name(g.who), X.Who(g.to)), 12, "text")
    if g.state then b.side:Text(b.sw - 8, y + 7, 110, g.state == "done" and "Done " .. A.Ago(g.ended) or "Cancelled", 11, g.state == "done" and "good" or "dim", { right = true }) end
    for i, k in ipairs(g.items) do
      b.side:Icon(9, y + 7 + 17 * i, 14, select(3, D.Item(k.item)), true, { grey = g.state ~= nil })
      b.side:Text(29, y + 7 + 17 * i, b.sw - 38, ("%d x %s"):format(k.n, D.Link(k.item)), 12, "dim")
    end
    y = y + h0 + 10
  end
  if not r then
    c:Text(0, 4, w, "No orders yet.", 13, "dim")
    c:Button(0, 28, 0, 24, "New order", function() W.Show("new") end)
    return 60, y
  end
  c:Icon(0, 2, 34, select(3, D.Item(r.items[1].item)), true)
  c:Text(44, 3, w - 150, r.to == A.me and "Order for you" or "Order for " .. S.Name(r.to), 15, "text")
  c:Text(44, 23, w - 150, (r.fetch and "sent by %s, ordered %s" or "made by %s, ordered %s"):format(X.Who(r.who), A.Ago(r.t)), 12, "dim")
  local cy = 50
  if not r.state then
    local sure = O.sure == r.id
    c:Button(w - 4, 6, 0, 22, sure and "Really cancel?" or "Cancel order", function()
      if sure then O.sure = nil; for _, q in ipairs(r.list) do P.Cancel(q.id) end else O.sure = r.id; W.Refresh() end
    end, { right = true, dim = true, tip = "Ends it for all your characters. What's been mailed or crafted stays where it is." })
  end
  if r.state then
    c:Text(0, cy, w, r.state == "done" and "Done: everything arrived." or "Cancelled.", 13, r.state == "done" and "good" or "dim")
    return cy + 24, y
  end
  do
    local bx = 44
    for _, k in ipairs(W.StartButtons(r)) do bx = bx + c:Button(bx, cy, 0, 24, k[1], k[2], { sel = k[3], dim = k[4] }) + 6 end
    cy = cy + 34
  end
  local st = P.Live()
  -- (one box for each thing that was ordered)
  for _, q in ipairs(r.list) do
    local box = W.Box(c, 0, cy, w - 4, { items = { q }, right = #r.list > 1 and 96 or nil })
    if #r.list > 1 then
      local sure = O.sure == "i" .. q.id
      c:Button(w - 12, cy + 5, 0, 20, sure and "Really?" or "Cancel this", function()
        if sure then O.sure = nil; P.Cancel(q.id) else O.sure = "i" .. q.id; W.Refresh() end
      end, { right = true, dim = true, tip = "Only this part of the order." })
    end
    local ty = box.y
    if q.bad then local _, th = c:Text(10, ty, w - 24, q.fetch and ("Nobody has %s any more."):format(q.bad == q.n and "it" or ("the other %d"):format(q.bad)) or "None of your characters can make this at the moment.", 12, "bad", { wrap = true }); ty = ty + th + 8 end
    for _, o in ipairs(P.Kids(st, q.id)) do ty = W.Tree(c, 10, ty, w - 24, st, o, O.open) + 4 end
    cy = box.close(ty) + 12
  end
  return cy, y
end })

-- ------------------------------------------------------------------ Characters
local H = W.St("chars")
W.Page({ key = "chars", title = "Characters", tab = "Characters", draw = function(c, w)
  local _, y = c:Text(0, 0, w, "Known since you logged in to them with AltOrders on. Bags are read all the time, the bank and the mailbox when you open them, recipes when you open the profession's window.", 12, "dim", { wrap = true })
  y = y + 12
  for _, id in ipairs(S.List()) do
    local ch = A.db.chars[id]
    local card = c:Card(0, y, w, 10, { under = true })
    c:Text(12, y + 9, 260, S.Name(id) .. (id == A.me and "  (you)" or ""), 14, "text")
    c:Text(12, y + 28, 260, ("Level %d, %s, %s"):format(ch.level or 1, ch.side or "?", id == A.me and "here now" or "seen " .. A.Ago(ch.seen)), 11, "dim")
    c:Text(w - 12, y + 10, 330, ("Bank read: %s.  Mailbox read: %s."):format(A.Ago(ch.bankAt), A.Ago(ch.mailAt)), 11, "dim", { right = true })
    -- professions
    local lines, px, py = {}, 12, y + 50
    for line in pairs(ch.profs) do lines[#lines + 1] = line end
    table.sort(lines, function(p, q) return D.PROF[p] < D.PROF[q] end)
    for _, line in ipairs(lines) do
      local p, n = ch.profs[line], 0
      for spell in pairs(ch.known) do local r = D.Recipe(spell); if r and r.s == line then n = n + 1 end end
      if px + 225 > w then px = 12; py = py + 24 end
      c:Icon(px, py, 18, D.ProfIcon(line), true)
      local none = line ~= 182 and line ~= 393 and line ~= 356
      c:Text(px + 25, py + 2, 196, ("%s %d%s"):format(D.PROF[line], p.rank, none and (p.read and (", %d recipes"):format(n) or ", window not read") or ""), 11, none and not p.read and "gold" or "text")
      px = px + 227
    end
    if #lines == 0 then c:Text(12, py + 2, w - 24, "No professions.", 11, "dim") end
    py = py + 28
    c:Switch(12, py + 3, ch.share ~= false, function() ch.share = ch.share == false; P.Run(); W.Refresh() end)
    c:Text(52, py + 4, 260, "Its things may be used for orders", 12, "text")
    c:Text(w - 330, py + 4, 100, "Mail goes to", 12, "dim", { })
    c:Input(w - 245, py, 160, 22, S.MailName(id) or "", function(t)
      t = t:gsub("^%s+", ""):gsub("%s+$", "")
      ch.mailName = t ~= "" and t ~= ch.name and t or nil
      W.Refresh()
    end, { tip = "The name letters to this character are sent to. Empty: its own." })
    if id ~= A.me then
      local sure = H.sure == id
      c:Button(w - 12, py, 64, 22, sure and "Really?" or "Forget", function()
        if sure then H.sure = nil; S.Forget(id) else H.sure = id end
        W.Refresh()
      end, { right = true, dim = true, tip = "Takes it off the list with everything known about it. It comes back when you log in to it." })
    end
    card:SetHeight(py + 32 - y)
    y = py + 40
  end
  return y
end })

-- ------------------------------------------------------------------ Options
W.Page({ key = "options", title = "Options", tab = "Options", draw = function(c, w)
  local o = A.db.opt
  local y = 0
  if _G.Questicus then c:Text(0, 0, w, "The look (theme, colors, corners, font) follows Questicus: change it there.", 12, "dim"); y = 26 end
  local function switch(text, note, on, fn)
    c:Switch(0, y + 2, on, function() fn(); W.Refresh() end)
    c:Text(42, y + 2, w - 42, text, 13, "text")
    c:Text(42, y + 19, w - 42, note, 11, "dim")
    y = y + 42
  end
  switch("Small panel", "The next steps beside your game while there is something to do on this character.", o.panel, function() o.panel = not o.panel; A.Panel.Refresh() end)
  switch("Tell me at login", "A line in chat when orders wait for the character you log in to.", o.login, function() o.login = not o.login end)
  switch("Animations", "Letters you pack, send and get, and an order that's finished.", o.fx, function() o.fx = not o.fx; if not o.fx then A.Fx.Stop(); A.Panel.Refresh() end end)
  switch("Point at the vendor", "What your orders need glows in a vendor's window, with a button that buys it.", o.vendor, function() o.vendor = not o.vendor; A.Vendor.Refresh() end)
  switch("Minimap button", "Left-click: this window. Right-click: a new order.", o.minimap, function() o.minimap = not o.minimap; A.Host.Minimap() end)
  c:Text(0, y + 6, 140, "Size of this window", 13, "text")
  local s = o.scale or 1
  c:Button(150, y + 1, 26, 24, "-", function() W.Scale(max(0.6, s - 0.05)); W.Refresh() end)
  c:Text(184, y + 6, 50, ("%d%%"):format(floor(s * 100 + 0.5)), 13, "gold")
  c:Button(230, y + 1, 26, 24, "+", function() W.Scale(min(1.6, s + 0.05)); W.Refresh() end)
  y = W.Part(c, 0, y + 46, w, "Good to know")
  for _, t in ipairs({
    "Orders go to characters of the same account, realm and side: that's who the game lets you mail.",
    "Another character's bags are as you left them. If it used something up since, the order looks for it elsewhere by itself.",
    "Nothing is mailed, bought or crafted without your click.",
    "EverArrow leads the way, EyeKneed knows the mailboxes, vendors and farming routes. Start order uses both and leaves Questicus' route alone; Send to Questicus route makes the steps part of it.",
  }) do
    local _, h = c:Text(0, y, w, t, 12, "dim", { wrap = true })
    y = y + h + 7
  end
  return y
end })
