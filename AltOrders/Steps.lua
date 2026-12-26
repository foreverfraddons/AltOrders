-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- In words: how an order stands, and what the character you're on should do next.
local A = AltOrders
local D, S, P, C, M, L = A.Data, A.Scan, A.Plan, A.Craft, A.Post, A.Places
local X = {}
A.Steps = X
local max, min = math.max, math.min

local function left(o) return max(0, o.n - o.sent) end
local function name(id, plain) return id == A.me and "you" or S.Name(id, plain) end
X.Who = name
local function Name(id) return id == A.me and "You" or S.Name(id) end
local GATHER = { herb = "gather", mine = "mine", skin = "skin", fish = "fish", de = "disenchant for", drop = "farm" }
function X.Verb(kind) return GATHER[kind or "drop"] or "farm" end

-- the letters on their way to somebody with an item in them: { { parcel, n } }
local function letters(to, item)
  local out = {}
  for _, p in ipairs(P.ById(A.db.parcels, function(p) return p.to == to and (p.st == "sent" or p.st == "seen") end)) do
    local n = 0
    for _, i in ipairs(p.items) do if i.item == item then n = n + i.n end end
    if n > 0 then out[#out + 1] = { p, n } end
  end
  return out
end

-- one order for the one that waits for it: text, colour
function X.State(st, o)
  local v, who = st.view[o.id] or {}, o.who
  if o.done then return o.who == o.to and "Made" or "Arrived", "good" end
  if o.who ~= o.to and left(o) == 0 then
    if o.to == A.me then return ("%s sent it, check your mailbox"):format(Name(who)), "good" end
    return ("%s sent it: in %s mailbox"):format(Name(who), o.to == A.me and "your" or S.Name(o.to) .. "'s"), "good"
  end
  local rem, have = v.rem or left(o), v.have or 0
  local me = who == A.me
  if o.how == "stock" then
    return me and ("You have %d: mail them"):format(rem) or ("Waiting on %s to send %d, order sent"):format(S.Name(who), rem), me and "gold" or "text"
  end
  if o.who ~= o.to and have >= rem then
    return me and ("You have all %d: mail them"):format(rem) or ("%s has all %d: waiting on the mail"):format(S.Name(who), rem), "gold"
  end
  if o.how == "farm" then
    local verb = X.Verb(o.kind)
    return me and ("%s %d (%d so far)"):format(verb:gsub("^%l", string.upper), rem, have) or ("Waiting on %s to %s %d (%d so far)"):format(S.Name(who), verb, rem, have), me and "gold" or "text"
  end
  -- crafting: does it have everything?
  local all = v.lines ~= nil
  for _, l in ipairs(v.lines or {}) do if l.have < l.need and not (l.way and l.way.how == "make") then all = false end end
  if v.bad then return "This recipe isn't known any more", "bad" end
  local wait = C.Wait(who, o.spell)
  if all and wait then return ("%s can make it in %s (cooldown)"):format(Name(who), A.Lasts(wait)), "text" end
  if all then return me and "You have the materials: craft it" or ("Waiting on %s to craft %d"):format(S.Name(who), v.todo or 0), me and "gold" or "text" end
  return me and "You need materials first" or ("%s waits for materials"):format(S.Name(who)), "dim"
end

-- one material of an order: { { text, colour, order = the one it's about }, ... }
function X.Line(st, o, l)
  local W, out = o.who, {}
  local mine = W == A.me
  local function add(t, c, k) out[#out + 1] = { t, c, order = k } end
  local n = l.have
  local _, bag, bank, mail = S.Has(W, l.item)
  local function part(k) k = max(0, min(n, k)); n = n - k; return k end
  local k = part(bag)
  if k > 0 then add(("%d in %s bags"):format(k, mine and "your" or "its"), "good") end
  k = part(bank)
  if k > 0 then add(mine and ("%d in your bank: take them out"):format(k) or ("%d in its bank"):format(k), mine and "gold" or "good") end
  for _, e in ipairs(letters(W, l.item)) do
    local p = e[1]
    if p.st == "seen" then mail = mail - e[2] end
    k = part(e[2])
    if k > 0 then add(mine and ("%s sent %d, check your mailbox"):format(Name(p.from), k) or ("%s sent %d: in its mailbox"):format(Name(p.from), k), "good") end
  end
  k = part(mail)
  if k > 0 then add(("%d in %s mailbox"):format(k, mine and "your" or "its"), mine and "gold" or "good") end
  for _, q in ipairs(P.Kids(st, o.req, o.id)) do
    if q.item == l.item and not q.done and left(q) > 0 then local t, c = X.State(st, q); add(t, c, q) end
  end
  if l.short > 0 and l.way then
    local h, me = l.way.how, mine and "gold" or "text"
    if h == "buy" then add(("%s %d %s"):format(mine and "Buy" or "Has to buy", l.short, l.way.vendor and "from a vendor" or "at the auction house"), me)
    elseif h == "farm" then local _, g = P.CanGather(W, l.item); add(("%s %s %d"):format(mine and "You:" or "Has to", X.Verb(g), l.short), me)
    else add(("%s %d of them first"):format(mine and "Make" or "Makes", l.short), me) end
  end
  if #out == 0 then add("Nothing needed any more", "dim") end
  return out
end

-- ------------------------------------------------------------------ what to do next, on this character
-- { { key, title, sub, item (its picture), icon, button, fn, second = { text, fn }, here = it can be done right where you are, off = why it can't
--   be yet, list = { { item, n } } to get, to / spell }, ... }; req: only what's for that request
local function sum(list, item, n)
  for _, w in ipairs(list) do if w.item == item then w.n = w.n + n return end end
  list[#list + 1] = { item = item, n = n }
end
X.Sum = sum
function X.Words(list, most)
  local t = {}
  for i, w in ipairs(list) do
    if i > (most or 3) then t[#t + 1] = ("%d more"):format(#list - i + 1) break end
    t[#t + 1] = ("%d %s"):format(w.n, D.Link(w.item))
  end
  return table.concat(t, ", ")
end
-- req = one order, a set of them { [id] = true }, or nil: all
function X.Among(req, id) if type(req) == "table" then return req[id] == true end return not req or req == id end
-- how often a recipe is made for several orders: list = { { order, crafts by itself, crafts there are materials for, items that can come from
-- anywhere }, ... }; what one craft makes too many goes to the next one. which = 2 or 3; returns that and { { order, times }, ... }
function X.Times(list, y, which)
  local sum, over, each = 0, 0, {}
  for _, k in ipairs(list) do
    local n = k[which]
    if k[4] then
      n = min(n, math.ceil(max(0, k[4] - over) / y))
      over = max(0, over + n * y - k[4])
    end
    if n > 0 then sum = sum + n; each[#each + 1] = { k[1], n } end
  end
  return sum, each
end
-- (its things don't have to be made for it: any that are there will do)
function X.Loose(o) return not o.fresh and o.who ~= o.to end
function X.Build(req)
  local out, c = {}, S.Me()
  if not c or not S.ready then return out end
  local bagLeft, bankLeft = {}, {}
  local function use(pool, from, item, n)
    if pool[item] == nil then pool[item] = from[item] or 0 end
    local k = max(0, min(n, pool[item]))
    pool[item] = pool[item] - k
    return k
  end
  local bank, vendor, shop, farm, sends, crafts, inbox = {}, {}, {}, {}, {}, {}, {}
  -- (in the mailbox: our letters are "collect"; the rest was bought at the auction house, or came back)
  local ours, other = {}, {}
  for item, n in pairs(c.mail) do other[item] = n end
  for _, p in pairs(A.db.parcels) do
    if p.to == A.me and (p.st == "sent" or p.st == "seen") then
      for _, i in ipairs(p.items) do
        ours[i.item] = (ours[i.item] or 0) + i.n
        if p.st == "seen" then other[i.item] = max(0, (other[i.item] or 0) - i.n) end
      end
    end
  end
  local oursLeft, otherLeft = {}, {}
  -- so many of an item are ours, and wanted in the bags
  -- (what's for other requests is set aside, but not listed)
  local want
  local function note(list, item, n, o)
    if not want then return end
    sum(list, item, n)
    if o then
      local t = o.how == "craft" and ("for %d x %s"):format(o.n, D.Name(o.item)) or ("to mail to %s"):format(S.Name(o.to))
      list.what = (not list.what or list.what == t) and t or "for your orders"
    end
  end
  local posted = {}
  local function inBags(item, n, o)
    local bag = use(bagLeft, c.bag, item, n)
    n = n - bag
    local k = use(bankLeft, c.bank, item, n)
    if k > 0 then note(bank, item, k, o) end
    n = n - k
    k = use(oursLeft, ours, item, n)
    if k > 0 and want then posted[item] = true end
    n = n - k
    k = use(otherLeft, other, item, n)
    if k > 0 then note(inbox, item, k, o) end
    return bag
  end
  local along = {}
  for _, o in ipairs(P.ById(A.db.orders, function(o) local r = A.db.reqs[o.req]; return o.who == A.me and r and not r.state and not o.done end)) do
    local v = P.view[o.id]
    want = X.Among(req, o.req)
    if v then
      if o.to ~= A.me and v.rem > 0 and v.have >= v.rem then
        inBags(o.item, v.have, o)
        -- (one letter takes everything there is for a character, also what another order has for it)
        if not want and M.Ready(o) > 0 then along[#along + 1] = o end
        if want and M.Ready(o) > 0 then
          local g
          for _, s in ipairs(sends) do if s.to == o.to then g = s end end
          if not g then g = { to = o.to, orders = {}, items = {} }; sends[#sends + 1] = g end
          g.orders[#g.orders + 1] = o
          sum(g.items, o.item, M.Ready(o))
        end
      elseif o.how == "farm" and v.rem > v.have then
        note(farm, o.item, v.rem - v.have)
      elseif o.how == "craft" then
        -- (only with what's in the bags for this order: the rest there may be another one's, or lie ready for the mail)
        local mine = {}
        for _, l in ipairs(v.lines or {}) do mine[l.item] = inBags(l.item, l.have, o) end
        local function can(spell, n)
          for it, k in pairs((D.Recipe(spell) or { re = {} }).re) do n = min(n, math.floor((mine[it] or 0) / k)) end
          return n
        end
        for _, l in ipairs(v.lines or {}) do
          if l.short > 0 and l.way then
            local h = l.way.how
            if h == "buy" then note(l.way.vendor and vendor or shop, l.item, l.short)
            elseif h == "farm" then note(farm, l.item, l.short)
            elseif h == "make" then
              if want and l.way.n > 0 then crafts[#crafts + 1] = { spell = l.way.spell, n = can(l.way.spell, l.way.n), of = l.way.n, items = l.short, item = l.item, part = true, o = o } end
            end
          end
        end
        if want and (v.todo or 0) > 0 then crafts[#crafts + 1] = { spell = o.spell, n = can(o.spell, v.todo), of = v.todo, items = X.Loose(o) and v.rem - v.have, item = o.item, o = o } end
      end
    end
  end
  for _, o in ipairs(along) do
    for _, g in ipairs(sends) do if g.to == o.to then g.orders[#g.orders + 1] = o; sum(g.items, o.item, M.Ready(o)) end end
  end
  -- (EverArrow leads there; on a route it does that anyway)
  local function way(e) if L.Ready() and A.Route.Arrow() and not A.Route.Run() then return "Lead me", function() local s = A.Route.StepFor(e); if s then A.Route.LeadTo(s) end end end end
  local function add(e) out[#out + 1] = e; e.rank = #out + (e.here and 0 or 100) + (e.off and 1000 or 0) end
  -- mail that came
  local all, here = M.Incoming(req, posted)
  if #all > 0 then
    local items, from = {}, {}
    for _, p in ipairs(all) do
      for _, i in ipairs(p.items) do sum(items, i.item, i.n) end
      if not from[p.from] then from[p.from] = true; from[#from + 1] = S.Name(p.from) end
    end
    local e = { key = "collect", title = ("Check your mailbox: %s sent you something"):format(table.concat(from, ", ")), sub = X.Words(items, 4), icon = "Interface\\Icons\\INV_Letter_15", here = S.atMail and here > 0 }
    -- (looked for, and not there yet: no need to run back at once)
    local late = true
    for _, p in ipairs(all) do if p.st == "seen" or not p.miss or A.Now() - p.miss > 900 then late = false end end
    e.later = late
    if late and not S.atMail then e.sub = e.sub .. "  -  not there yet, looked " .. A.Ago(all[1].miss) end
    if S.atMail then
      if here > 0 then e.button, e.fn = M.Busy() == "collect" and "Taking..." or "Take it out", M.Collect
      else
        e.off = "It hasn't arrived yet."
        e.second = { "I have it already", function() for _, p in ipairs(all) do M.Took(p) end A.Changed() end }
      end
    else e.button, e.fn = way(e) end
    add(e)
  end
  if #inbox > 0 then
    local e = { key = "inbox", title = "Take out of your mailbox", sub = X.Words(inbox, 4) .. (inbox.what and ", " .. inbox.what or ""), icon = "Interface\\Icons\\INV_Letter_15", here = S.atMail, list = inbox }
    if S.atMail then e.button, e.fn = M.Busy() == "inbox" and "Taking..." or "Take it out", function() M.TakeOut(inbox) end
    else e.button, e.fn = way(e) end
    add(e)
  end
  if #bank > 0 then
    local want = {}
    for _, w in ipairs(bank) do want[#want + 1] = { item = w.item, n = w.n + (c.bag[w.item] or 0) } end
    local e = { key = "bank", title = "Take out of your bank", sub = X.Words(bank, 4) .. (bank.what and ", " .. bank.what or ""), icon = "Interface\\Icons\\INV_Misc_Bag_08", here = S.atBank, list = bank }
    if S.atBank then e.button, e.fn = M.Busy() == "bank" and "Taking..." or "Take out", function() M.Withdraw(want) end
    else e.button, e.fn = way(e) end
    add(e)
  end
  -- the same thing for several orders is made in one go, and one profession after the other; parts first
  do
    local by, list, line, lines = {}, {}, {}, 0
    for _, k in ipairs(crafts) do
      local id, s = k.spell .. (k.part and "p" or ""), (D.Recipe(k.spell) or {}).s or 0
      if not line[s] then lines = lines + 1; line[s] = lines end
      local g = by[id]
      if g then g.also[#g.also + 1] = k.o; g.all[#g.all + 1] = { k.o.id, k.of, k.n, k.items }
      else k.also, k.all = { k.o }, { { k.o.id, k.of, k.n, k.items } }; k.at = (k.part and 0 or 1000) + line[s] + #list / 1000; by[id] = k; list[#list + 1] = k end
    end
    for i = #list, 1, -1 do
      local k = list[i]
      local y = (D.Recipe(k.spell) or {}).y or 1
      if #k.also > 1 then k.of, k.n, k.each = X.Times(k.all, y, 2), X.Times(k.all, y, 3) else k.also = nil end
      k.n = C.Can(k.spell, k.n)
      -- (no materials for even one of them)
      if k.n < 1 then table.remove(list, i) end
    end
    table.sort(list, function(a, b) return a.at < b.at end)
    crafts = list
  end
  -- who it's for, when that's several
  local function whom(list)
    local t, seen = {}, {}
    for _, o in ipairs(list) do local n = o.to == A.me and "yourself" or S.Name(o.to); if not seen[n] then seen[n] = true; t[#t + 1] = n end end
    return ("For %s."):format(table.concat(t, ", "))
  end
  local run = C.Running()
  for _, k in ipairs(crafts) do
    local wait = C.Wait(A.me, k.spell)
    local r = D.Recipe(k.spell)
    local to = k.o.to
    local e = { key = "craft", item = k.item, spell = k.spell, part = k.part, n = k.n, here = not wait, button = C.Label(k.spell, k.n), fn = function() C.Do(k.spell, k.n, not k.part and (k.also and A.Copy(k.each) or k.o.id)) end,
      title = ("%s %d x %s"):format(k.part and "First make" or "Craft", (k.n < k.of and k.n or k.of) * r.y, D.Link(k.item)),
      sub = k.n < k.of and ("The materials here are enough for %d of %d."):format(k.n, k.of) or k.part and (k.also and "A part for several things." or ("A part for %s."):format(D.Link(k.o.item)))
        or k.also and whom(k.also) or to == A.me and "For yourself." or ("For %s."):format(S.Name(to)) }
    if r.e then e.sub = "An enchant goes on an item: pick it in the profession window." end
    if wait then e.off = "On cooldown for " .. A.Lasts(wait) .. "."; e.button, e.fn = nil, nil end
    if run and run.spell ~= k.spell then e.button, e.fn = nil, nil end
    add(e)
  end
  local lying = M.Packed()
  -- (what's packed can always be sent or unpacked, also when its order has grown meanwhile)
  if lying then
    local there = false
    for _, g in ipairs(sends) do if g.to == lying.to then there = true end end
    if not there then table.insert(sends, 1, { to = lying.to, orders = {}, items = lying.items }) end
  end
  for _, g in ipairs(sends) do
    local e = { key = "send", title = ("Mail to %s"):format(S.Name(g.to)), sub = X.Words(g.items, 4), icon = "Interface\\Icons\\INV_Letter_02", here = S.atMail, to = g.to, orders = g.orders }
    if not S.atMail then e.button, e.fn = way(e)
    elseif lying and lying.to == g.to then
      e.title = ("The letter to %s is packed"):format(S.Name(g.to))
      e.sub = ("%s  -  to \"%s\"%s"):format(X.Words(lying.items, 3), S.MailName(g.to) or "?", lying.more and ", the rest in another one" or "")
      if M.Sending() then e.button, e.fn = "Sending...", function() end
      else e.button, e.fn, e.second = "Send it", M.Send, { "Unpack", M.Unpack } end
    elseif M.Gone(g.to) then e.button, e.fn = "Sent", function() end
    elseif not lying then e.button, e.fn = M.Busy() == "pack" and M.packing == g.to and "Packing..." or "Pack letter", function() M.Pack(g.to, g.orders) end end
    add(e)
  end
  if #vendor > 0 then
    local offer, cost = M.Offer(vendor)
    local e = { key = "vendor", title = "Buy from a vendor", sub = X.Words(vendor, 4), icon = "Interface\\Icons\\INV_Misc_Coin_01", here = #offer > 0, list = vendor }
    if #offer > 0 then
      e.sub = X.Words(offer, 4) .. "  -  " .. A.Money(cost)
      e.button, e.fn = "Buy", function() M.Buy(vendor) end
    else e.button, e.fn = way(e) end
    add(e)
  end
  if #farm > 0 then
    local e = { key = "farm", title = "Farm", sub = X.Words(farm, 4), item = farm[1].item, here = false, list = farm }
    e.button, e.fn = way(e)
    if e.button then e.button = "Farm it" end
    add(e)
  end
  if #shop > 0 then
    -- (a vendor may have it too, a few at a time)
    local offer, cost = M.Offer(shop)
    local e = { key = "shop", title = "Buy at the auction house", sub = X.Words(shop, 4), icon = "Interface\\Icons\\INV_Misc_Coin_02", here = S.atAH or #offer > 0, list = shop }
    if #offer > 0 then e.title = "This vendor has it"; e.sub = X.Words(offer, 4) .. "  -  " .. A.Money(cost); e.button, e.fn = "Buy", function() M.Buy(shop) end
    else e.button = M.CanShop(); e.fn = e.button and function() M.Shop(shop) end or nil end
    add(e)
  end
  table.sort(out, function(a, b) return a.rank < b.rank end)
  return out
end

-- which step it is, whatever its numbers say
function X.Id(e) return e.key .. (e.spell or e.to or "") .. (e.part and "p" or "") end
-- what comes after those once they're done, without anybody else: the crafting and the mailing still to come (for the route's list)
function X.Soon(req, now)
  local out, send, has = {}, {}, {}
  -- (a letter that's late: what it's for has to wait, the others don't)
  local late = {}
  for _, e in ipairs(now) do
    if e.key == "collect" and e.later then
      for _, p in ipairs((M.Incoming(req))) do for _, i in ipairs(p.items) do local o = A.db.orders[i.o]; if o and o.up then late[o.up] = true end end end
    end
    has[X.Id(e)] = true
  end
  -- (several orders for the same thing: one step, all of them together)
  local by, all = {}, {}
  local function craft(spell, item, n, sub, part, o, items)
    local id = "craft" .. spell .. (part and "p" or "")
    if n <= 0 then return end
    all[id] = all[id] or {}
    table.insert(all[id], { o.id, n, 0, items })
    if has[id] then return end
    local e = by[id]
    if not e then
      e = { key = "craft", spell = spell, item = item, n = 0, sub = sub, part = part, soon = true }
      by[id] = e
      out[#out + 1] = e
    elseif e.sub ~= sub then e.sub = "For all of them." end
    e.n = X.Times(all[id], (D.Recipe(spell) or {}).y or 1, 2)
    e.title = ("Craft %d x %s"):format(e.n * ((D.Recipe(spell) or {}).y or 1), D.Link(item))
  end
  for _, o in ipairs(P.ById(A.db.orders, function(o) local r = A.db.reqs[o.req]; return X.Among(req, o.req) and r and not r.state and o.who == A.me and not o.done end)) do
    local v = P.view[o.id]
    local free = v ~= nil and not v.bad and not late[o.id] and not (o.how == "craft" and (v.todo or 0) > 0 and C.Wait(A.me, o.spell))
    for _, l in ipairs(v and v.lines or {}) do if l.wait > 0 or l.short > 0 and l.way and l.way.how == "make" and C.Wait(A.me, l.way.spell) then free = false end end
    if free then
      if o.how == "craft" then
        for _, l in ipairs(v.lines or {}) do if l.short > 0 and l.way and l.way.how == "make" then craft(l.way.spell, l.item, l.way.n, ("A part for %s."):format(D.Link(o.item)), true, o, l.short) end end
        craft(o.spell, o.item, v.todo or 0, o.to == A.me and "For yourself." or ("For %s."):format(S.Name(o.to)), nil, o, X.Loose(o) and v.rem - v.have)
      end
      if o.to ~= A.me and v.rem > 0 and not has["send" .. o.to] then
        local g = send[o.to]
        if not g then g = { key = "send", to = o.to, title = ("Mail to %s"):format(S.Name(o.to)), icon = "Interface\\Icons\\INV_Letter_02", items = {}, soon = true }; send[o.to] = g; send[#send + 1] = g end
        sum(g.items, o.item, v.rem)
        g.sub = X.Words(g.items, 4)
      end
    end
  end
  -- (there's something to fetch first: by then it's enough for all of them)
  local fetch = false
  for _, e in ipairs(now) do if e.key ~= "craft" and e.key ~= "send" then fetch = true end end
  for _, e in ipairs(now) do
    local n = e.key == "craft" and fetch and all[X.Id(e)] and X.Times(all[X.Id(e)], (D.Recipe(e.spell) or {}).y or 1, 2) or 0
    if e.n and n > e.n then e.title, e.sub = ("%s %d x %s"):format(e.part and "First make" or "Craft", n * ((D.Recipe(e.spell) or {}).y or 1), D.Link(e.item)), ("The materials here are enough for %d so far."):format(e.n) end
  end
  for _, g in ipairs(send) do out[#out + 1] = g end
  return out
end

-- what this character waits for from others: { { text, colour, item, n }, ... }; the same thing from the same one for several orders is one line
function X.Waiting()
  local out, by = {}, {}
  for _, o in ipairs(P.ById(A.db.orders, function(o) local r = A.db.reqs[o.req]; return o.to == A.me and o.who ~= A.me and r and not r.state and not o.done and left(o) > 0 end)) do
    local v, k = P.Live().view[o.id] or {}, o.who .. ":" .. o.item .. ":" .. o.how
    local e = o.how ~= "craft" and by[k]
    if e then
      e.o.n = e.o.n + left(o)
      e.v.rem, e.v.have = e.v.rem + (v.rem or left(o)), e.v.have + (v.have or 0)
    else
      e = { o = o, v = v, item = o.item }
      if o.how ~= "craft" then
        e.o, e.v = { id = o.id, who = o.who, to = o.to, item = o.item, how = o.how, kind = o.kind, n = left(o), sent = 0 }, { rem = v.rem or left(o), have = v.have or 0 }
        by[k] = e
      end
      out[#out + 1] = e
    end
  end
  for _, e in ipairs(out) do e[1], e[2] = X.State({ view = { [e.o.id] = e.v } }, e.o); e.n = left(e.o); e.o, e.v = nil, nil end
  return out
end
-- the other characters that have something to do now: { { id, texts = { ... } }, ... }
function X.Others()
  local by, out = {}, {}
  local function add(id, t) if id ~= A.me then local e = by[id]; if not e then e = { id = id, texts = {} }; by[id] = e; out[#out + 1] = e end -- (the same for several orders: once, together)
    if type(t) == "table" then for _, w in ipairs(e.texts) do if type(w) == "table" and w[1] == t[1] and w[3] == t[3] then w[2] = w[2] + t[2] return end end end
    for _, w in ipairs(e.texts) do if w == t then return end end
    e.texts[#e.texts + 1] = t end end
  for _, p in ipairs(P.ById(A.db.parcels, function(p) return p.st == "sent" or p.st == "seen" end)) do add(p.to, "take mail from " .. S.Name(p.from, true)) end
  for _, o in ipairs(P.ById(A.db.orders, function(o) local r = A.db.reqs[o.req]; return r and not r.state and not o.done end)) do
    local v = P.view[o.id]
    if v and A.db.chars[o.who] then
      local it = D.Name(o.item)
      if o.who ~= o.to and v.rem > 0 and v.have >= v.rem then add(o.who, { "mail", v.rem, it })
      elseif o.how == "farm" and v.rem > 0 then add(o.who, { X.Verb(o.kind), v.rem - v.have, it })
      elseif o.how == "craft" and (v.todo or 0) > 0 then
        local ok = true
        for _, l in ipairs(v.lines or {}) do if l.have + (l.way and l.way.how == "make" and l.short or 0) < l.need then ok = false end end
        if ok then add(o.who, { "craft", 0, it }) end
      end
    end
  end
  for _, e in ipairs(out) do for i, w in ipairs(e.texts) do if type(w) == "table" then e.texts[i] = w[2] > 0 and ("%s %d %s"):format(w[1], w[2], w[3]) or ("%s %s"):format(w[1], w[3]) end end end
  table.sort(out, function(a, b) return (A.db.chars[a.id].name or "") < (A.db.chars[b.id].name or "") end)
  return out
end
