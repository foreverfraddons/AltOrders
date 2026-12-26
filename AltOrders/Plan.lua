-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- Who does what. You ask for something (a request); from it come orders, each with one character that has to deliver an item to another:
--   request  { id, item, spell, n, to, who = the one asked to make it, stock = false: made new, t, state = nil / "done" / "cancelled", way,
--              fetch = true: nothing to make (no spell), who has it lying there and mails it }
--   order    { id, req, up = the order it's for (nil: for the request), item, n, who, to, how = "craft" / "stock" / "farm", spell, kind,
--              sent, got = mailed / taken out of the mail, made = crafted, way = { [item] = your own choice where to get it }, done }
-- Everything is worked out anew whenever something changed (P.Run): what every character has is handed out to the orders, oldest first;
-- what's missing gets an order of its own - to one who has it, can gather it or can make it - and an order nobody needs any more goes.
-- So nothing written down here can go stale: a character that used up its cloth simply isn't counted on any more.
-- What a run found out isn't saved but kept in `view`: [order id] = { rem = still to send, have = ready for that, todo = crafts left,
--   lines = { { item, need, have, wait = other characters' orders cover it, short, way = { how, vendor, spell, n } }, ... } }
local A = AltOrders
local D, S = A.Data, A.Scan
local P = { view = {} }
A.Plan = P
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min

local function byId(t, keep)
  local out = {}
  for _, o in pairs(t) do if not keep or keep(o) then out[#out + 1] = o end end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out
end
P.ById = byId
-- ------------------------------------------------------------------ one order = everything one character makes for another
-- (the author, 2026-12-25: "orders from the same character crafted by the same character, should be combined in to a single order automatically").
-- What was asked for stays a request each (item, number); everywhere you see them, and on a route, they are one order.
function P.Key(r) return tostring(r.who) .. ">" .. tostring(r.to) end
-- { { id = the oldest request, who, to, state, ended, t, list = its requests, set = { [id] = true }, items = { { item, n } } }, ... }
function P.Groups(keep)
  local out, by = {}, {}
  for _, r in ipairs(byId(A.db.reqs, keep)) do
    -- (finished ones belong together when they came together)
    local k = P.Key(r) .. (r.state and ":" .. r.state .. floor((r.ended or 0) / 300) or "")
    local g = by[k]
    if not g then
      g = { id = r.id, who = r.who, to = r.to, state = r.state, ended = r.ended, t = r.t, list = {}, set = {}, items = {} }
      by[k] = g
      out[#out + 1] = g
    end
    g.list[#g.list + 1] = r
    -- (all of it only has to be sent)
    g.fetch = (#g.list == 1 or g.fetch) and r.fetch or nil
    g.set[r.id] = true
    local i
    for _, x in ipairs(g.items) do if x.item == r.item then i = x end end
    if i then i.n = i.n + r.n else g.items[#g.items + 1] = { item = r.item, n = r.n } end
  end
  return out
end
function P.Open(r) return not r.state end
-- the open order a request belongs to
function P.Group(id) for _, g in ipairs(P.Groups(P.Open)) do if g.set[id] then return g end end end
-- asked for twice from the same one (up to 0.4 that made two requests): one request, as long as nothing has happened for the second
function P.Merge()
  for _, g in ipairs(P.Groups(P.Open)) do
    for i = #g.list, 2, -1 do
      local r, into = g.list[i], nil
      for j = 1, i - 1 do local q = g.list[j]; if not into and P.Same(q, r) then into = q end end
      local begun = false
      for _, o in pairs(A.db.orders) do if o.req == r.id and (o.sent > 0 or (o.made or 0) > 0 or o.done or o.way and next(o.way)) then begun = true end end
      if into and not begun then
        into.n = into.n + r.n
        for id, o in pairs(A.db.orders) do if o.req == r.id then A.db.orders[id] = nil end end
        A.db.reqs[r.id] = nil
      end
    end
  end
end
function P.Same(q, d)
  return not q.state and P.Key(q) == P.Key(d) and q.item == d.item and q.spell == d.spell and (q.fetch == true) == (d.fetch == true) and (q.stock == false) == (d.stock == false)
    and not (q.way and next(q.way)) and not (d.way and next(d.way))
end
function P.Live() return { reqs = A.db.reqs, orders = A.db.orders, view = P.view, id = A.NewId } end
-- the orders for an order (up) or, without one, for the request itself
function P.Kids(st, req, up) return byId(st.orders, function(o) return o.req == req and o.up == up end) end

function P.Knows(c, spell) local x = A.db.chars[c]; return x and x.known and x.known[spell] and true or false end
-- which recipe this character has for an item
local function recipeOf(c, item)
  for _, spell in ipairs(D.Makers(item)) do if P.Knows(c, spell) then return spell end end
end
P.RecipeOf = recipeOf
local function rank(c, line) local x = A.db.chars[c]; local p = x and x.profs and x.profs[line]; return p and p.rank or 0 end
-- can it gather that
function P.CanGather(c, item)
  local g, need = D.Gather(item)
  if not g then return false end
  if g == "drop" then return true, g end
  return rank(c, D.GATHER[g][1]) >= max(1, need or 1), g
end

-- ------------------------------------------------------------------ one run
local function solve(st)
  local F, orders, again
  -- what a character has that no order has claimed yet; what's in the mail to it counts as there
  local function pool(c, item)
    local t = F[c]
    if not t then t = {}; F[c] = t end
    local e = t[item]
    if not e then
      local all, post = (S.Has(c, item)), (S.Has(c, item, true))
      for _, p in pairs(A.db.parcels) do
        if p.to == c and p.st == "sent" then for _, i in ipairs(p.items) do if i.item == item then all, post = all + i.n, post + i.n end end end
      end
      e = { all, post }
      t[item] = e
    end
    return e
  end
  local function take(c, item, n, post)
    local e = pool(c, item)
    local k = max(0, min(n, post and e[2] or e[1]))
    e[1] = e[1] - k
    e[2] = post and e[2] - k or min(e[2], e[1])
    return k
  end
  local function left(o) return max(0, o.n - o.sent) end
  local function drop(o)
    for _, k in ipairs(P.Kids(st, o.req, o.id)) do
      if k.sent == 0 then drop(k) else k.n = k.sent end
    end
    if o.sent == 0 then orders[o.id] = nil; st.view[o.id] = nil else o.n = o.sent end
  end
  local function shares(c) local x = A.db.chars[c]; return x and x.share ~= false end
  -- what's lying ready to be sent for an order
  local function claim(o)
    local v = { rem = left(o), have = 0 }
    st.view[o.id] = v
    if o.who == o.to or v.rem == 0 then return v end
    local most = v.rem
    -- (made new, or by one who keeps its things: only what was crafted for it)
    if o.how == "craft" and (o.fresh or not shares(o.who)) then most = min(most, max(0, (o.made or 0) - o.sent)) end
    v.have = take(o.who, o.item, most, true)
    return v
  end
  local queue
  local function order(req, up, item, n, who, to, how, spell, kind)
    for _, o in ipairs(P.Kids(st, req, up)) do
      if o.item == item and o.who == who and o.how == how and not o.done and o.sent == 0 and o.spell == spell then
        o.n = o.n + n
        local v = st.view[o.id]
        v.rem = v.rem + n
        if how == "stock" then v.have = v.have + n else again = true end
        return o
      end
    end
    local o = { id = st.id(), req = req, up = up, item = item, n = n, who = who, to = to, how = how, spell = spell, kind = kind, sent = 0, got = 0, t = A.Now() }
    orders[o.id] = o
    st.view[o.id] = { rem = n, have = how == "stock" and n or 0 }
    if how == "craft" then queue[#queue + 1] = o end
    return o
  end
  -- the others who have it, those with the most first (one letter is better than three); before them the one who asked, when that one
  -- has all n of it: it's the character you're on, so it can go out right away
  local function holders(item, skip, first, n)
    if first and pool(first, item)[2] < (n or 0) then first = nil end
    local out = {}
    for _, c in ipairs(S.List(skip)) do
      if c ~= skip and shares(c) and pool(c, item)[2] > 0 then out[#out + 1] = c end
    end
    table.sort(out, function(a, b)
      if (a == first) ~= (b == first) then return a == first end
      local x, y = pool(a, item)[2], pool(b, item)[2]
      if x ~= y then return x > y end
      return a < b
    end)
    return out
  end
  local function gatherer(W, item)
    local ok, g = P.CanGather(W, item)
    if g == "drop" then
      local lv, best = D.Level(item), W
      if (A.db.chars[W].level or 1) + 3 >= lv then return W, g end
      for _, c in ipairs(S.List(W)) do if (A.db.chars[c].level or 1) > (A.db.chars[best].level or 1) then best = c end end
      return best, g
    end
    if ok then return W, g end
    local best, br
    for _, c in ipairs(S.List(W)) do
      local ok2, g2 = P.CanGather(c, item)
      local r = ok2 and g2 ~= "drop" and rank(c, D.GATHER[g2][1])
      if r and (not best or r > br) then best, br, g = c, r, g2 end
    end
    return best, g
  end
  -- an order further up already makes this: asking for it again would go round in circles
  local function above(o, item) while o do if o.item == item then return true end o = o.up and orders[o.up] end return false end

  -- nobody has begun with it
  local function idle(k)
    if k.how == "farm" then return true end
    if k.how ~= "craft" or (k.made or 0) > 0 or k.sent > 0 then return false end
    for _, x in ipairs(P.Kids(st, k.req, k.id)) do if x.sent > 0 or x.how ~= "stock" and not idle(x) then return false end end
    return true
  end
  -- to be farmed or made, but by now somebody has it lying there: that one sends it. Only when every order has taken what it needs itself
  local function swap(o)
    for _, k in ipairs(P.Kids(st, o.req, o.id)) do
      local v, w = st.view[k.id], o.way and o.way[k.item]
      if orders[k.id] and v and not k.done and idle(k) and (not w or w.how == "stock") then
        for _, c in ipairs(holders(k.item, o.who, st.reqs[o.req] and st.reqs[o.req].to, left(k))) do
          local n = orders[k.id] and (not w or w.who == c) and left(k) - v.have or 0
          n = n > 0 and take(c, k.item, n, true) or 0
          if n > 0 then
            order(o.req, o.id, k.item, n, c, o.who, "stock")
            k.n = k.n - n
            v.rem = left(k)
            if k.n <= 0 then drop(k) end
            again = true
          end
        end
      end
    end
  end

  -- promised by somebody, but the one who needs it has it over by now: nobody has to mail it
  local function spare(o)
    for _, k in ipairs(P.Kids(st, o.req, o.id)) do
      if orders[k.id] and k.how == "stock" and not k.done and left(k) > 0 then
        local n = take(o.who, k.item, left(k))
        if n > 0 then
          k.n = k.n - n
          if k.n <= 0 then drop(k) end
          again = true
        end
      end
    end
  end

  local function craft(o)
    local v, W, r = st.view[o.id], o.who, D.Recipe(o.spell)
    if not v or not A.db.chars[W] then return end
    v.lines = {}
    if not r then v.bad = true return end
    local self = o.who == o.to
    v.todo = ceil(max(0, (self and o.n - (o.made or 0) or v.rem - v.have)) / r.y)
    local out, by, mail = {}, {}, {}
    local kids = P.Kids(st, o.req, o.id)
    for _, k in ipairs(kids) do if not k.done then
      out[k.item] = (out[k.item] or 0) + left(k)
      if k.how == "stock" then mail[k.item] = (mail[k.item] or 0) + left(k) end
    end end
    local function line(item)
      local l = by[item]
      if not l then l = { item = item, need = 0, have = 0, wait = 0, short = 0 }; by[item] = l; v.lines[#v.lines + 1] = l end
      return l
    end
    local need
    local function make(l, s, spell, seen)
      local m = D.Recipe(spell)
      local n = ceil(s / m.y)
      l.way = { how = "make", spell = spell, n = (l.way and l.way.how == "make" and l.way.n or 0) + n }
      l.short = l.short + s
      seen[l.item] = true
      for it, c in pairs(m.re) do need(it, c * n, seen) end
      seen[l.item] = nil
    end
    need = function(item, n, seen)
      local l = line(item)
      l.need = l.need + n
      -- (what somebody is to mail for it stays promised: what lies here may be for the next order, which nobody mails anything for)
      local k = min(n, mail[item] or 0)
      if k > 0 then mail[item] = mail[item] - k end
      k = take(W, item, n - k)
      l.have = l.have + k
      n = n - k
      k = min(n, out[item] or 0)
      if k > 0 then out[item] = out[item] - k; l.wait = l.wait + k; n = n - k end
      if n <= 0 then return end
      local function ask(who, how, k2, spell, kind)
        order(o.req, o.id, item, k2, who, W, how, spell, kind)
        l.wait = l.wait + k2
        n = n - k2
      end
      local function mine(how, vendor) l.way = { how = how, vendor = vendor }; l.short = l.short + n end
      local function from(c) local k2 = take(c, item, n, true); if k2 > 0 then ask(c, "stock", k2) end end
      -- your own choice first
      local w = o.way and o.way[item]
      if w and (not w.who or w.who == W or S.Mates(W, w.who)) then
        if w.how == "stock" then from(w.who)
        elseif w.how == "buy" then mine("buy", D.VendorFor(item, A.db.chars[W].side)) return
        elseif w.how == "farm" then
          if w.who == W then mine("farm") else ask(w.who, "farm", n, nil, (D.Gather(item))) end
          return
        elseif w.how == "make" and P.Knows(W, w.spell) and not seen[item] then make(l, n, w.spell, seen) return
        elseif w.how == "craft" and P.Knows(w.who, w.spell) and not above(o, item) then ask(w.who, "craft", n, w.spell) return end
        if n <= 0 then return end
      end
      local first = st.reqs[o.req] and st.reqs[o.req].to
      local vendor = D.VendorFor(item, A.db.chars[W].side)
      -- a vendor always has it: only from someone who sends something for this anyway
      for _, c in ipairs(holders(item, W, first, n)) do
        local go = not vendor
        if vendor then for _, k2 in ipairs(P.Kids(st, o.req, o.id)) do if k2.who == c and k2.how == "stock" and left(k2) > 0 then go = true end end end
        if n > 0 and go then from(c) end
      end
      if n <= 0 then return end
      if vendor then mine("buy", true) return end
      local g = D.Gather(item)
      local function gather()
        local c, kind = gatherer(W, item)
        if not c then return false end
        if c == W then mine("farm") else ask(c, "farm", n, nil, kind) end
        return true
      end
      if g and g ~= "drop" and g ~= "de" and gather() then return end
      if not seen[item] and not above(o, item) then
        local function fits(spell) local m = spell and D.Recipe(spell); return m and not (g == "drop" and m.s == 171) end
        local spell = recipeOf(W, item)
        if fits(spell) then make(l, n, spell, seen) return end
        for _, c in ipairs(S.List(W)) do
          spell = recipeOf(c, item)
          if c ~= W and fits(spell) then ask(c, "craft", n, spell) return end
        end
      end
      if g and gather() then return end
      mine("buy")
    end
    if v.todo > 0 then
      -- (what vendors sell last: by then it's known who sends something)
      local side, list = A.db.chars[W].side, {}
      for it, c in pairs(r.re) do list[#list + 1] = { it, c, D.VendorFor(it, side) and 1 or 0 } end
      table.sort(list, function(a, b) if a[3] ~= b[3] then return a[3] < b[3] end return a[1] < b[1] end)
      for _, e in ipairs(list) do need(e[1], e[2] * v.todo, { [o.item] = true }) end
    end
    -- more on its way than it takes: the newest orders shrink
    for item, x in pairs(out) do
      for i = #kids, 1, -1 do
        local k = kids[i]
        if x > 0 and k.item == item and not k.done then
          local cut = min(x, left(k))
          if cut > 0 then
            x = x - cut
            k.n = k.n - cut
            if k.n <= 0 then drop(k) end
            again = true
          end
        end
      end
    end
  end

  for _ = 1, 8 do
    F, again, orders, queue = {}, false, st.orders, {}
    st.view = {}
    local reqs = byId(st.reqs, function(r) return not r.state end)
    local open = byId(orders, function(o) local r = st.reqs[o.req]; return r and not r.state and not o.done end)
    -- a character that is gone, or an order whose own order is gone
    for _, o in ipairs(open) do
      if orders[o.id] and (not A.db.chars[o.who] or not A.db.chars[o.to] or o.up and not orders[o.up]) then drop(o) end
    end
    -- what's promised is set aside first
    for _, o in ipairs(open) do
      if orders[o.id] and not o.done then
        local v = claim(o)
        if o.how == "stock" and v.have < v.rem then
          o.n = o.n - (v.rem - v.have)
          v.rem = v.have
          again = true
          if o.n <= 0 then drop(o) end
        end
      end
    end
    for _, r in ipairs(reqs) do
      local sum = 0
      for _, o in ipairs(P.Kids(st, r.id)) do sum = sum + o.n end
      local x = r.n - sum
      r.bad = nil
      -- (something that only has to be sent: further down)
      if x > 0 and not r.fetch then
        if r.stock ~= false and r.to ~= r.who then
          for _, c in ipairs(holders(r.item, r.to)) do
            if c ~= r.who and x > 0 then local k = take(c, r.item, x, true); if k > 0 then x = x - k; order(r.id, nil, r.item, k, c, r.to, "stock") end end
          end
        end
        if x > 0 then
          local who, spell = r.who, r.spell
          if not P.Knows(who, spell) then
            who = nil
            for _, c in ipairs(S.List(r.to)) do local s = recipeOf(c, r.item); if s and not who then who, spell = c, s end end
          end
          if who then
            local o = order(r.id, nil, r.item, x, who, r.to, "craft", spell)
            o.way, o.fresh = o.way or r.way, r.stock == false or nil
            if o.sent == 0 and st.view[o.id].have == 0 then claim(o) end
          else r.bad = true end
        end
      end
    end
    for _, o in ipairs(open) do if orders[o.id] and o.how == "craft" and left(o) + (o.who == o.to and 1 or 0) > 0 then queue[#queue + 1] = o end end
    table.sort(queue, function(a, b) return a.id < b.id end)
    local i = 0
    while queue[i + 1] and i < 300 do
      i = i + 1
      if orders[queue[i].id] then craft(queue[i]) end
    end
    if not again then
      for _, o in ipairs(byId(orders, function(o) return o.how == "craft" and not o.done and st.view[o.id] ~= nil end)) do if orders[o.id] then spare(o); swap(o) end end
    end
    -- what only has to be sent is never made or bought: from the one who was asked, then from the others who have it. Only what no order that
    -- was there before needs, as a material or finished: else it would have to be mailed straight back
    if not again then
      for _, r in ipairs(reqs) do
        if r.fetch then
          local x = r.n
          for _, o in ipairs(P.Kids(st, r.id)) do x = x - o.n end
          local from = x > 0 and shares(r.who) and r.who ~= r.to and { r.who } or {}
          for _, c in ipairs(x > 0 and holders(r.item, r.to) or {}) do if c ~= r.who then from[#from + 1] = c end end
          for _, c in ipairs(from) do
            local k = x > 0 and S.Mates(r.to, c) and take(c, r.item, x, true) or 0
            if k > 0 then x = x - k; order(r.id, nil, r.item, k, c, r.to, "stock") end
          end
          r.bad = x > 0 and x or nil
        end
      end
      break
    end
  end
  return st
end

-- ------------------------------------------------------------------ done, and tidied up
local KEEP = 40
local function finish()
  local came = {}
  for _, o in pairs(A.db.orders) do
    if not o.done and (o.who == o.to and (o.made or 0) >= o.n or o.who ~= o.to and o.got >= o.n) then o.done = true end
  end
  for _, r in pairs(A.db.reqs) do
    if not r.state then
      local n = 0
      for _, o in pairs(A.db.orders) do if o.req == r.id and not o.up then n = n + (o.who == o.to and min(o.made or 0, o.n) or o.got) end end
      if n >= r.n then
        r.state, r.ended = "done", A.Now()
        if r.to == A.me then came[r.id] = true end
      end
    end
  end
  for _, g in ipairs(next(came) and P.Groups(function(r) return came[r.id] end) or {}) do
    local t, r = {}, A.Copy(g.list[1])
    for i, x in ipairs(g.items) do t[i] = ("%d x %s"):format(x.n, D.Name(x.item)) end
    A:Print(("your order is here: %s."):format(table.concat(t, ", ")))
    r.n, r.fetch, r.more = g.items[1].n, g.fetch, #g.items > 1 and #g.items - 1 or nil
    A:Send("AO_DONE", r)
  end
  local old = byId(A.db.reqs, function(r) return r.state end)
  for i = 1, #old - KEEP do A.db.reqs[old[i].id] = nil end
  for id, o in pairs(A.db.orders) do if not A.db.reqs[o.req] then A.db.orders[id] = nil end end
  for id, p in pairs(A.db.parcels) do
    local use = p.st == "sent" or p.st == "seen"
    for _, i in ipairs(p.items) do if A.db.orders[i.o] then use = true end end
    if not use then A.db.parcels[id] = nil end
  end
end
function P.Run()
  if not S.ready then return end
  finish()
  P.view = solve(P.Live()).view
  -- (the bags it was worked out with)
  P.bag = S.Me() and S.Me().bag
  A:Send("AO_CHANGED")
end

-- ------------------------------------------------------------------ what you do with it
-- d = { item, spell, n, to, who, stock, way }: what would happen; returns a state like P.Live() and the request's id. Nothing is changed.
-- (several at once, so that they don't count on the same materials: the state and the ids, in the same order)
function P.PreviewAll(list)
  local n = 10 ^ 9
  local st = { reqs = A.Copy(A.db.reqs), orders = A.Copy(A.db.orders), id = function() n = n + 1; return n end }
  local ids = {}
  for i, d in ipairs(list) do
    local r = A.Copy(d)
    r.id, r.t = st.id(), A.Now()
    st.reqs[r.id] = r
    ids[i] = r.id
  end
  return solve(st), ids
end
function P.Request(d)
  -- (more of the same from the same one: that order gets bigger)
  for _, q in ipairs(byId(A.db.reqs, function(q) return P.Same(q, d) end)) do
    q.n = q.n + d.n
    P.Run()
    return q
  end
  local r = A.Copy(d)
  r.id, r.t = A.NewId(), A.Now()
  A.db.reqs[r.id] = r
  P.Run()
  return r
end
-- for other addons (B.O.A.B.'s search asks for this): something another of your characters has lying there is mailed to the one you're on.
-- d = { item, n, name = that character's, class }; returns true, or false and why, in a few words
function P.Fetch(d)
  if type(d) ~= "table" then return false, "nothing was asked for" end
  local item, n, name = tonumber(d.item), floor(tonumber(d.n) or 1), type(d.name) == "string" and not A.Secret(d.name) and d.name or nil
  if not item or not name or n < 1 then return false, "it isn't clear what to send" end
  if not S.ready or not S.Me() then return false, "your bags haven't been read yet, try again in a moment" end
  local list, all = {}, 0
  for _, id in ipairs(S.List()) do
    local c = A.db.chars[id]
    if c.name == name or c.short == name then
      all = all + 1
      if not d.class or not c.class or c.class == d.class then list[#list + 1] = id end
    end
  end
  if #list == 0 then return false, all > 0 and "AltOrders knows another character by that name" or ("AltOrders doesn't know %s yet: log in to it once"):format(name) end
  -- (two of that name: the one who can send it)
  local function free(id) return id ~= A.me and S.Mates(A.me, id) and (S.Has(id, item, true)) or -1 end
  table.sort(list, function(a, b) local x, y = free(a), free(b); if x ~= y then return x > y end return a < b end)
  local who = list[1]
  local c = A.db.chars[who]
  if who == A.me then return false, "that's the character you're on" end
  if not S.Mates(A.me, who) then return false, name .. " can't send you mail: another side or realm" end
  if c.share == false then return false, name .. " keeps its things (Characters page)" end
  local has = free(who)
  if has <= 0 then return false, (S.Has(who, item)) > 0 and "it's soulbound there" or name .. " doesn't have it any more" end
  if has < n then return false, ("%s only has %d of them"):format(name, has) end
  local r = { item = item, n = n, to = A.me, who = who, fetch = true }
  local st, ids = P.PreviewAll({ r })
  local got = 0
  for _, o in ipairs(P.Kids(st, ids[1])) do if o.who == who then got = got + o.n end end
  if got < n then return false, got > 0 and ("only %d of them are free, the rest is for another order"):format(got) or "it's meant for another order already" end
  P.Request(r)
  return true
end
A.Fetch = P.Fetch
function P.Cancel(id)
  local r = A.db.reqs[id]
  if not r then return end
  r.state, r.ended = "cancelled", A.Now()
  P.Run()
end
-- where one material of an order comes from: way = { how, who, spell }, nil = AltOrders finds out
function P.SetWay(o, item, way)
  o.way = o.way or {}
  o.way[item] = way
  for _, k in ipairs(P.Kids(P.Live(), o.req, o.id)) do
    if k.item == item and not k.done then k.n = k.sent; if k.sent == 0 then A.db.orders[k.id] = nil end end
  end
  P.Run()
end
-- what there is to choose from for it: { { text, way, on = the one that's set }, ... }
function P.Choices(o, item)
  local W, out, set = o.who, {}, o.way and o.way[item]
  local function add(text, way)
    out[#out + 1] = { text, way, on = way == nil and not set or way and set and set.how == way.how and set.who == way.who and set.spell == way.spell or false }
  end
  add("Automatic", nil)
  local spell = recipeOf(W, item)
  if spell then add("Make it", { how = "make", spell = spell }) end
  local ok, g = P.CanGather(W, item)
  if ok then add(g == "de" and "Disenchant" or "Farm it", { how = "farm", who = W }) end
  add("Buy it", { how = "buy" })
  for _, c in ipairs(S.List(W)) do
    if c ~= W then
      local n = S.Name(c, true)
      local x = S.Has(c, item, true)
      if x > 0 then add(("%s has %d"):format(n, x), { how = "stock", who = c }) end
      local sp = recipeOf(c, item)
      if sp then add(n .. " makes it", { how = "craft", who = c, spell = sp }) end
      local ok2, g2 = P.CanGather(c, item)
      if ok2 and (g2 ~= "drop" or (A.db.chars[c].level or 1) > (A.db.chars[W].level or 1)) then add(n .. (g2 == "de" and " disenchants" or " farms it"), { how = "farm", who = c }) end
    end
  end
  return out
end
-- one craft came off. for_ = the order whose button you pressed, false = only a part for one; else the oldest that still has to make some
-- (one whose things lie there already doesn't count it: the one that needs it would ask for it again)
function P.Crafted(spell, for_)
  local r = D.Recipe(spell)
  local function open(o)
    local q, v = o and A.db.reqs[o.req], o and P.view[o.id]
    return q and not q.state and not o.done and o.who == A.me and o.spell == spell and (o.made or 0) < o.n and v and (v.todo or 0) > 0
  end
  if for_ ~= false then
    local o = for_ and A.db.orders[for_]
    -- (the one you pressed gets it or none does)
    if o then if o.done or o.spell ~= spell then o = nil end else o = byId(A.db.orders, function(x) return x.how == "craft" and open(x) end)[1] end
    if o then o.made = (o.made or 0) + (r and r.y or 1) end
  end
  A.Changed()
end
-- a character was forgotten: what was between it and others ends
function P.Gone(id)
  for _, r in pairs(A.db.reqs) do if not r.state and r.to == id then r.state, r.ended = "cancelled", A.Now() end end
  for pid, p in pairs(A.db.parcels) do if p.to == id then A.db.parcels[pid] = nil end end
  P.Run()
end
