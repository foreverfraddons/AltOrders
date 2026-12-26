-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- The New order page: every profession your characters have, once; what all of them can make, in groups that open and close; and a list you fill,
-- boxed by who makes it (design 2, picked by the author 2026-12-25). Sending it makes one order for each of them.
local A = AltOrders
local T = A.T
local D, S, P, C, X, W, O = A.Data, A.Scan, A.Plan, A.Craft, A.Steps, A.Window, A.Sort
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local N = W.St("new")
N.stock, N.find, N.shut, N.list, N.how = true, "", {}, {}, {}
-- what's left out: the levels from .. to; the groups in A.db.hide; the order in the groups: nil = by buff and name, "cheap", "worth"
local function money(v) return A.Money(v >= 10000 and floor(v / 100 + 0.5) * 100 or v >= 1 and floor(v + 0.5) or 1) end
-- a profit in words, and its colour
local function gain(v) if v > -0.5 and v < 0.5 then return "0c", "dim" end return (v < 0 and "-" or "+") .. money(math.abs(v)), v < 0 and "bad" or "good" end
-- under the item's tooltip: how the profit comes about
local function sums(e)
  local cost, miss = D.Cost(e.spell)
  local ah, v = D.Sells(e.r.m)
  local worth, how = D.Worth(e.r.m)
  local function line(name, t, best) return name .. ": " .. t .. (best and A.Color(T.HEX.gold, "  (the higher one)") or "") end
  local both = ah and v
  local p, c
  if cost and worth then p, c = gain(worth - cost) end
  return { "For one:", line("Materials", cost and money(cost) or ("no price for %d of them"):format(miss or 1)),
    line("Auction house", ah and money(ah) or D.Binds(e.r.m) and "can't be sold there, it's soulbound" or "no price", both and how == "ah"), line("Vendor", v and money(v) or "nothing", both and how == "vendor"),
    p and ("Profit: " .. A.Color(T.HEX[c], p)) or "Profit: not known",
    -- (arrows, bullets: the cost is for the whole batch until the window has told how many that is)
    e.r.guess and A.Color(T.HEX.dim, "Counted as one per craft. Open the profession window once if it makes several.") or nil }
end
local function fits(e)
  if not N.from and not N.to then return true end
  local lv, unknown = D.UseLevel(e.r.m)
  if unknown then return true end
  lv = max(1, lv)
  return lv >= (N.from or 1) and lv <= (N.to or 999)
end
local MOST = 160                         -- recipes open at once: past that a group starts closed

local function rank(id, line) local c = A.db.chars[id]; local p = c and c.profs[line]; return p and p.rank or 0 end
-- everything your characters can make: { { spell, r, name, who = the most skilled one first }, ... }; the professions: { { line, rank, best, n }, ... }
local function catalogue()
  local out, at, lines, by = {}, {}, {}, {}
  for _, id in ipairs(S.List(A.me)) do
    for line, p in pairs(A.db.chars[id].profs) do
      local l = by[line]
      if not l then l = { line = line, rank = 0, n = 0 }; by[line] = l end
      if (p.rank or 0) > l.rank then l.rank, l.best = p.rank or 0, id end
    end
    for spell in pairs(A.db.chars[id].known) do
      local r = D.Recipe(spell)
      if r and r.m then
        local e = at[spell]
        if not e then
          e = { spell = spell, who = {}, name = D.RecipeName(spell), r = r }
          at[spell] = e; out[#out + 1] = e
          if not by[r.s] then by[r.s] = { line = r.s, rank = 0, n = 0, best = id } end
          by[r.s].n = by[r.s].n + 1
        end
        e.who[#e.who + 1] = id
      end
    end
  end
  for _, e in ipairs(out) do
    local s = e.r.s
    table.sort(e.who, function(a, b) local x, y = rank(a, s), rank(b, s); if x ~= y then return x > y end return a < b end)
  end
  -- (gathering: only with something it can make)
  for line, l in pairs(by) do if D.PROF[line] and (l.n > 0 or line ~= 182 and line ~= 393 and line ~= 356 and line ~= 186) then lines[#lines + 1] = l end end
  table.sort(lines, function(a, b)
    local x, y = a.line == 182 or a.line == 393 or a.line == 356 or a.line == 186, b.line == 182 or b.line == 393 or b.line == 356 or b.line == 186
    if x ~= y then return y end
    return D.PROF[a.line] < D.PROF[b.line]
  end)
  return out, lines
end
-- the ones to show, in their groups: { { name, key, elixirs, list = { { e, name, buffs, v = what it costs or is worth }, ... } }, ... };
-- the groups there are before anything is left out: { { name, rank, n }, ... }; how many the levels leave out, how many the groups
local function grouped(all)
  local q, by, out = N.find:lower():match("^%s*(.-)%s*$"), {}, {}
  local kinds, low, away = {}, 0, 0
  local sort = A.db.sort
  for _, e in ipairs(all) do
    if q ~= "" or e.r.s == N.line then
      local g, name, b = O.Group(e)
      local hit = q == ""
      if not hit then
        local t = { e.name, D.Name(e.r.m), g, D.PROF[e.r.s] or "", O.Words(b) }
        for _, id in ipairs(e.who) do t[#t + 1] = S.Name(id, true) end
        hit = table.concat(t, " / "):lower():find(q, 1, true) ~= nil
      end
      if hit then
        local k = kinds[g]
        if not k then k = { name = g, rank = O.Rank(g), n = 0 }; kinds[g] = k; kinds[#kinds + 1] = k end
        k.n = k.n + 1
        if A.db.hide[g] then away = away + 1; hit = false elseif not fits(e) then low = low + 1; hit = false end
      end
      if hit then
        local key = e.r.s .. g
        local x = by[key]
        if not x then
          x = { key = key, name = q ~= "" and (D.PROF[e.r.s] or "") .. ": " .. g or g, line = e.r.s, rank = O.Rank(g), kind = g, list = {} }
          by[key] = x; out[#out + 1] = x
        end
        local z = { e = e, name = name, b = b }
        if sort == "cheap" then z.v = D.Cost(e.spell) elseif sort == "worth" then z.v, z.how = D.Worth(e.r.m)
        elseif sort == "profit" then
          local cost = D.Cost(e.spell)
          local worth, how = D.Worth(e.r.m)
          if cost and worth then z.v, z.how = worth - cost, how end
        end
        -- (the group with the best one comes first)
        if z.v and (not x.v or sort == "cheap" and z.v < x.v or sort ~= "cheap" and z.v > x.v) then x.v = z.v end
        x.list[#x.list + 1] = z
      end
    end
  end
  local function before(a, b) if sort == "cheap" then return a < b end return a > b end
  table.sort(kinds, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.name < b.name end)
  table.sort(out, function(a, b)
    if (a.v ~= nil) ~= (b.v ~= nil) then return a.v ~= nil end
    if a.v and a.v ~= b.v then return before(a.v, b.v) end
    if a.line ~= b.line then return (D.PROF[a.line] or "") < (D.PROF[b.line] or "") end if a.rank ~= b.rank then return a.rank < b.rank end return a.name < b.name end)
  for _, g in ipairs(out) do
    table.sort(g.list, function(a, b)
      if (a.v ~= nil) ~= (b.v ~= nil) then return a.v ~= nil end
      if a.v and a.v ~= b.v then return before(a.v, b.v) end
      local x, y = a.b[1], b.b[1]
      if (x ~= nil) ~= (y ~= nil) then return x ~= nil end
      if x and x[1] ~= y[1] then return O.Stat(x[1]) < O.Stat(y[1]) end
      if x and x[2] ~= y[2] then return x[2] > y[2] end
      if a.name ~= b.name then return a.name < b.name end
      return a.e.spell < b.e.spell
    end)
  end
  return out, q ~= "", kinds, low, away
end

-- ------------------------------------------------------------------ the list
local function find(spell) for i, l in ipairs(N.list) do if l.spell == spell then return l, i end end end
local function put(e)
  if find(e.spell) then return end
  local who = e.who[1]
  -- (it can't be mailed: only one you make yourself)
  if D.Binds(e.r.m) then for _, id in ipairs(e.who) do if id == A.me then who = id end end end
  N.list[#N.list + 1] = { spell = e.spell, who = who, n = max(1, e.r.y or 1) }
  N.sent = nil
end
local function toggle(e) local l, i = find(e.spell); if l then table.remove(N.list, i) else put(e) end W.Refresh() end
local function kindOf(l) local r = D.Recipe(l.spell); local kind, name, b = O.Group({ r = r, name = D.RecipeName(l.spell) }); return kind, name, b, r end
-- one elixir for each buff you haven't on the list yet: the strongest you can use; one that gives two of them takes the place of both
local function oneOfEach(g)
  local taken, can, order, why = {}, {}, 0, nil
  local function take(b) for _, k in ipairs(b) do taken[k[1]] = true end end
  for _, l in ipairs(N.list) do local kind, _, b = kindOf(l); if kind == "Elixirs" then take(b) end end
  local lv = S.Me() and S.Me().level or 1
  for _, x in ipairs(g.list) do
    if x.b[1] then
      if D.UseLevel(x.e.r.m) > lv then why = not taken[x.b[1][1]] and "the other buffs are for a higher level." or why
      elseif not (D.Binds(x.e.r.m) and not P.Knows(A.me, x.e.spell)) then can[#can + 1] = x end
    end
  end
  -- first without any overlap, then those whose main buff is still missing
  for pass = 1, 2 do
    for _, x in ipairs(can) do
      local label, best = x.b[1][1], nil
      if not taken[label] then
        for _, y in ipairs(can) do
          local free = y.b[1][1] == label
          if pass == 1 then for _, k in ipairs(y.b) do if taken[k[1]] then free = false end end end
          if free and (not best or y.b[1][2] > best.b[1][2] or y.b[1][2] == best.b[1][2] and #y.b > #best.b) then best = y end
        end
      end
      if best then put(best.e); take(best.b); order = order + 1 end
    end
  end
  if order == 0 then A:Print(why or "every buff is on your list already.") end
  W.Refresh()
end
-- what can go out: { d = for P.Request, l = its line }, ...; why = what's wrong with a line
local function drafts()
  local out = {}
  for i = #N.list, 1, -1 do
    local l = N.list[i]
    local r = D.Recipe(l.spell)
    if not r or not r.m then table.remove(N.list, i)
    elseif not (A.db.chars[l.who] and P.Knows(l.who, l.spell)) then
      l.who = nil
      for _, id in ipairs(S.List(A.me)) do if P.Knows(id, l.spell) and (not l.who or rank(id, r.s) > rank(l.who, r.s)) then l.who = id end end
      if not l.who then table.remove(N.list, i) end
    end
  end
  for _, l in ipairs(N.list) do
    local r = D.Recipe(l.spell)
    l.why = l.who ~= A.me and D.Binds(r.m) and "It binds to whoever makes it, so it can't be mailed to you." or nil
    if not l.why then out[#out + 1] = { l = l, d = { item = r.m, spell = l.spell, n = l.n, to = A.me, who = l.who, stock = N.stock and nil } } end
  end
  return out
end
local function send()
  local list, who, set = drafts(), {}, {}
  for _, x in ipairs(list) do
    x.d.n = min(9999, x.d.n)
    -- (off the list first: whatever happens, it isn't sent twice)
    local _, i = find(x.l.spell)
    table.remove(N.list, i)
    P.Request(x.d)
    local n = x.d.who == A.me and "yourself" or S.Name(x.d.who, true)
    if not set[n] then set[n] = true; who[#who + 1] = n end
  end
  if #list == 0 then return end
  A:Print((#who == 1 and "order sent to %s." or #who .. " orders sent: %s."):format(table.concat(who, ", ")))
  N.sent = { A.me, #who, list[1].d.who }
  W.Refresh()
end
-- how it stands with the materials for one line, in a few words: text, colour
local function state(st, id)
  local r = st.reqs[id]
  if not r or r.bad then return "Nobody can make this at the moment.", "bad" end
  local short, mails, farms, has = {}, {}, {}, 0
  local function look(o)
    local v = st.view[o.id] or {}
    if o.how == "stock" then if o.up then mails[o.who] = true else has = has + o.n end
    elseif o.how == "farm" then farms[#farms + 1] = o end
    for _, l in ipairs(v.lines or {}) do if l.short > 0 and not (l.way and l.way.how == "make") then X.Sum(short, l.item, l.short) end end
    for _, k in ipairs(P.Kids(st, o.req, o.id)) do look(k) end
  end
  for _, o in ipairs(P.Kids(st, id)) do look(o) end
  if #short > 0 then return "Still to get: " .. (#short == 1 and X.Words(short) or #short .. " materials"), "gold" end
  if farms[1] then return #farms == 1 and ("%s: %s %d %s"):format(S.Name(farms[1].who), X.Verb(farms[1].kind), farms[1].n, D.Name(farms[1].item)) or #farms .. " materials to gather", "gold" end
  local t = {}
  for w in pairs(mails) do t[#t + 1] = S.Name(w) end
  table.sort(t)
  if #t > 0 then return table.concat(t, ", ") .. (#t == 1 and " mails" or " mail") .. " the materials", "good" end
  if has >= r.n then return "They're made already", "good" end
  return "All materials are there", "good"
end
-- what will happen, in a few words for each part
local function plan(c, y, w, st, o, depth)
  local v = st.view[o.id] or {}
  local x = depth * 12
  local who = S.Name(o.who)
  local function line(text, color, item)
    if item then c:Icon(x + 4, y + 1, 16, select(3, D.Item(item)), true) end
    local _, h = c:Text(x + (item and 27 or 4), y + 2, w - x - (item and 27 or 4), text, 12, color or "text", { wrap = true })
    y = y + max(item and 22 or 18, h + 6)
  end
  if o.how == "stock" then line(("%s mails %d %s"):format(who, o.n, D.Link(o.item)), nil, o.item) return y end
  if o.how == "farm" then line(("%s: %s %d %s"):format(who, X.Verb(o.kind), o.n, D.Link(o.item)), nil, o.item) return y end
  local made = (v.todo or 0) * (D.Recipe(o.spell) or { y = 1 }).y
  if v.have and v.have > 0 then line(("%s has %d %s already"):format(who, v.have, D.Link(o.item)), nil, o.item) end
  if made > 0 then line(("%s crafts %d %s"):format(who, made, D.Link(o.item)), "gold", o.item) end
  x = x + 12
  for _, l in ipairs(v.lines or {}) do
    if l.have > 0 then line(("has %d of %d %s"):format(l.have, l.need, D.Link(l.item)), "good", l.item) end
    if l.short > 0 and l.way then
      local h = l.way.how
      if h == "buy" then line(("buys %d %s %s"):format(l.short, D.Link(l.item), l.way.vendor and "from a vendor" or "at the auction house"), nil, l.item)
      elseif h == "farm" then local _, g = P.CanGather(o.who, l.item); line(("%s %d %s"):format(X.Verb(g), l.short, D.Link(l.item)), nil, l.item)
      else line(("makes %d %s"):format(l.short, D.Link(l.item)), nil, l.item) end
    end
  end
  for _, k in ipairs(P.Kids(st, o.req, o.id)) do y = plan(c, y, w, st, k, depth + 1) end
  return y
end

-- buffs on the list that get in each other's way: { text, ... }
local function overlaps()
  local out, elixir, food, flask = {}, {}, 0, 0
  for _, l in ipairs(N.list) do
    local kind, _, b, r = kindOf(l)
    if r.s == 185 and b.fed then food = food + 1
    elseif kind == "Flasks" then flask = flask + 1
    elseif kind == "Elixirs" then
      local name, told = D.RecipeName(l.spell), {}
      for _, k in ipairs(b) do
        local other = elixir[k[1]]
        if other and not told[other] then told[other] = true; out[#out + 1] = ("%s and %s both give %s: only the stronger one counts."):format(other, name, k[1])
        elseif not other then elixir[k[1]] = name end
      end
    end
  end
  if food > 1 then out[#out + 1] = ("Only one food buff works at a time: you have %d different ones here."):format(food) end
  if flask > 1 then out[#out + 1] = "Only one flask works at a time." end
  return out
end

-- ------------------------------------------------------------------ the page
-- the level it takes to use something, in words, and its colour: red while the one you're on is below it
local function level(item)
  local lv, unknown = D.UseLevel(item)
  if lv <= 1 then return unknown and "Level ?" or "Any level", "dim" end
  local me = S.Me()
  return "Level " .. lv, me and me.level and me.level < lv and "bad" or "gold"
end
local function step(l) return max(1, (D.Recipe(l.spell) or {}).y or 1) end
W.Page({ key = "new", before = "orders", title = "New order", tab = "New order", right = 306, head = 132, draw = function(c, w, h, b)
  local top, right, rw = b.top, b.right, b.rw
  local all, lines = catalogue()
  local on
  for _, l in ipairs(lines) do if l.line == N.line then on = l end end
  if not on then on = lines[1]; for _, l in ipairs(lines) do if l.n > 0 and on.n == 0 then on = l end end N.line = on and on.line end
  local groups, looking, kinds, low, away = grouped(all)
  -- the professions
  local many = max(1, #lines)
  local tw = min(116, floor((b.tw - (many - 1) * 5) / many))
  for i, l in ipairs(lines) do
    local x = (i - 1) * (tw + 5)
    top:Card(x, 0, tw, 56, { sel = not looking and l == on, fn = function() N.line, N.find = l.line, ""; W.Refresh() end,
      tip = { D.PROF[l.line], l.best and ("Highest: %s, %d"):format(S.Name(l.best), l.rank), l.n == 1 and "1 recipe" or l.n .. " recipes" } })
    top:Icon(x + floor(tw / 2) - 28, 8, 22, D.ProfIcon(l.line), true)
    top:Text(x + floor(tw / 2) + 3, 11, 40, tostring(l.rank), 13, "gold")
    top:Text(x + 2, 36, tw - 4, D.PROF[l.line], many > 10 and 10 or 11, "text", { center = true })
  end
  -- the search, open / close all, and what's done with the list
  local mw = w
  local box = top:Input(0, 68, mw - 96, 24, N.find, function(t) N.find = t; W.Refresh() end, { hint = "Search everything: strength, bag, a character ..." })
  if not box.live then
    box.live = true
    box:SetScript("OnEscapePressed", function(s) if W.Shown("new") then N.find = s.was end s:SetText(s.was); s:ClearFocus(); W.Refresh() end)
    box:SetScript("OnTextChanged", function(s) if s.typing and W.Shown("new") then N.find = s:GetText() or ""; A.Throttle("window", 0.15, W.Refresh) end end)
  end
  -- what's left out, and what comes first
  local fy = 98
  local function field(x, key, tip)
    local f = top:Input(x, fy, 34, 24, N[key] and tostring(N[key]) or "", function(t) local n = tonumber(t:match("%d+") or ""); N[key] = n and n > 0 and min(99, floor(n)) or nil; W.Refresh() end, { hint = "-", tip = tip })
    if not f.lives then
      f.lives = true
      f:SetScript("OnTextChanged", function(s)
        if not s.typing or not W.Shown("new") or not s.key then return end
        local n = tonumber((s:GetText() or ""):match("%d+") or "")
        N[s.key] = n and n > 0 and min(99, floor(n)) or nil
        A.Throttle("window", 0.3, W.Refresh)
      end)
      f:SetScript("OnEscapePressed", function(s) if s.key then local n = tonumber(s.was:match("%d+") or ""); N[s.key] = n and n > 0 and min(99, n) or nil end s:SetText(s.was); s:ClearFocus(); W.Refresh() end)
    end
    f.key = key
  end
  local my = S.Me() and S.Me().level or 1
  top:Text(0, fy + 6, 34, "Level", 12, "dim")
  field(35, "from", { "From level", "Leaves out what takes a lower level. Empty: from the first." })
  top:Text(72, fy + 6, 14, "to", 12, "dim")
  field(87, "to", { "Up to level", "Leaves out what takes a higher level. Empty: up to the highest." })
  local usable = not N.from and N.to == my
  top:Button(126, fy, 70, 24, "I can use", function() N.from, N.to = nil, not usable and my or nil; W.Refresh() end, { sel = usable, tip = { "I can use", ("Only what the character you're on can use now: up to level %d."):format(my) } })
  local bx = 208
  local ah = D.Auctions()
  local src = ah and "Prices: Auctionator's last scan, and vendors." or "Without Auctionator only vendor prices are known."
  -- (none of them lit: by what they give and by name)
  for _, k in ipairs({ { "cheap", "Cheapest", 70, { "Cheapest first", "What the materials for one cost to buy, the cheapest first. What you have already isn't taken off. " .. src } },
    { "worth", "Worth most", 90, { "Worth most first", "What one sells for, the most first. " .. src } },
    { "profit", "Profit", 56, { "Most profit first", "What one sells for at the auction house or to a vendor, whichever is higher, less what its materials cost. The auction house's own cut isn't taken off. " .. src } } }) do
    local on = A.db.sort == k[1]
    if on then k[4][3] = "Press again for the usual order, by name." end
    top:Button(bx, fy, k[3], 24, k[2], function() A.db.sort = not on and k[1] or nil; N.at = nil; W.Refresh() end, { sel = on, tip = k[4] })
    bx = bx + k[3] + 6
  end
  local gone = 0
  for _ in pairs(A.db.hide) do gone = gone + 1 end
  top:Button(mw, fy, 0, 24, gone > 0 and ("Categories (%d hidden)"):format(gone) or "Categories", function() N.pick = not N.pick or nil; W.Refresh() end, { right = true, sel = N.pick, tip = { "Categories", "Pick which ones are shown. It counts for every profession and is remembered." } })
  local open, sum = false, 0
  for _, g in ipairs(groups) do
    -- (hundreds of recipes: what comes after the first ones starts closed, until you open it)
    g.shut = N.shut[g.key]
    if g.shut == nil then g.shut = sum >= MOST end
    if not g.shut then open = true; sum = sum + #g.list end
  end
  -- (something else to look at: from its beginning)
  local at = (N.line or 0) .. N.find
  if N.at ~= at then N.at = at; c.scroll:SetVerticalScroll(0) end
  top:Button(mw - 88, 68, 88, 24, open and "Close all" or "Open all", function() for _, g in ipairs(groups) do N.shut[g.key] = open end W.Refresh() end, { dim = looking })
  local ready = drafts()
  local makers, who = 0, {}
  for _, x in ipairs(ready) do if not who[x.d.who] then who[x.d.who] = true; makers = makers + 1 end end
  local rx = b.tw - rw
  if #N.list > 0 then
    top:Button(rx, 98, 60, 24, "Clear", function() N.list, N.how = {}, {}; W.Refresh() end, { dim = true })
    if #ready > 0 then top:Button(rx + 66, 98, rw - 66, 24, makers == 1 and "Send order" or ("Send %d orders"):format(makers), send, { sel = true }) end
  else top:Text(rx + 2, 103, rw, "Your list", 14, "accent") end

  -- what there is, in its groups
  local y, drawn, left = 0, 0, 0
  if N.pick then
    local card = c:Card(0, 0, w, 10, { under = true, line = "accent" })
    c:Text(9, 7, w - 130, "Press a category to hide it or show it again.", 12, "dim")
    if gone > 0 then c:Button(w - 6, 4, 0, 20, "Show all", function() A.db.hide = {}; W.Refresh() end, { right = true, dim = true }) end
    local kx, ky = 8, 28
    local function chip(name, n)
      local on = not A.db.hide[name]
      local kw, kb = c:Button(kx, ky, 0, 22, name .. (n and " " .. n or ""), function() A.db.hide[name] = on or nil; W.Refresh() end, { sel = on, dim = not on, tip = on and "Shown. Press to hide it." or "Hidden. Press to show it." })
      if kx + kw > w - 8 and kx > 8 then kx, ky = 8, ky + 26; kb:ClearAllPoints(); kb:SetPoint("TOPLEFT", c.body, "TOPLEFT", kx, -ky) end
      kx = kx + kw + 5
    end
    local here = {}
    for _, k in ipairs(kinds) do here[k.name] = true; chip(k.name, k.n) end
    -- (hidden, but not in this profession)
    local rest = {}
    for name in pairs(A.db.hide) do if not here[name] then rest[#rest + 1] = name end end
    table.sort(rest)
    for _, name in ipairs(rest) do chip(name) end
    card:SetHeight(ky + 30)
    y = ky + 38
  end
  local cw = floor((w - 6) / 2)
  for _, g in ipairs(groups) do
    local shut = not looking and g.shut
    do
      c:Card(0, y, w, 26, { fill = "bg", alpha = 1, fn = function() if not looking then N.shut[g.key] = not shut; W.Refresh() end end })
      c:Rect(2, y + 2, w - 4, 22, "accent", 0.1)
      c:Icon(7, y + 6, 14, "Interface\\Buttons\\UI-" .. (shut and "Plus" or "Minus") .. "Button-Up")
      c:Text(26, y + 6, w - 240, g.name .. A.Color(T.HEX.dim, "  " .. #g.list), 13, "accent")
      local hw = c:Button(w - 4, y + 3, 0, 20, "Hide", function() A.db.hide[g.kind] = true; W.Refresh() end, { right = true, dim = true, tip = { "Hide " .. g.kind, "Leaves it out in every profession. \"Categories\" above brings it back." } })
      local buffs = 0
      for _, x in ipairs(g.list) do if x.b[1] then buffs = buffs + 1 end end
      if g.kind == "Elixirs" and buffs > 1 then
        c:Button(w - 9 - hw, y + 3, 0, 20, "One of each buff", function() oneOfEach(g) end, { right = true, tip = { "One of each buff", "Puts one elixir on your list for each buff that isn't there yet: the strongest one this character can use." } })
      end
      y = y + 30
      if not shut then
        local rows = looking and min(#g.list, max(0, MOST - drawn)) or #g.list
        left = left + #g.list - rows
        drawn = drawn + rows
        for i = 1, rows do
          local x = g.list[i]
          local e = x.e
          local cx, cy = (i - 1) % 2 * (cw + 6), y + floor((i - 1) / 2) * 44
          local _, q, icon = D.Item(e.r.m)
          local has = find(e.spell) ~= nil
          c:Card(cx, cy, cw, 40, { sel = has, item = e.r.m, fn = function() toggle(e) end, tip = A.db.sort == "profit" and function() return sums(e) end or nil })
          c:Icon(cx + 7, cy + 7, 26, icon, T.Kit.Qual(q))
          local lv, lc = level(e.r.m)
          c:Text(cx + cw - 7, cy + 5, 62, lv, 12, lc, { right = true })
          c:Text(cx + 42, cy + 5, cw - 115, x.name, 12, T.Kit.Qual(q))
          local pw = 0
          if A.db.sort then
            local t, tc = x.v and money(x.v) or "no price", x.v and "gold" or "dim"
            if A.db.sort == "profit" and x.v then t, tc = gain(x.v); t = t .. (x.how == "ah" and "  AH" or "  vendor")
            elseif x.v then t = (A.db.sort == "cheap" and "costs " or x.how == "ah" and "worth " or "vendor ") .. t end
            c:Text(cx + cw - 24, cy + 21, 112, t, 11, tc, { right = true })
            pw = 100
          end
          c:Text(cx + 42, cy + 21, cw - 64 - pw, S.Name(e.who[1]) .. (#e.who > 1 and A.Color(T.HEX.dim, " +" .. #e.who - 1) or "") .. (x.b[1] and "   " .. A.Color(T.HEX.gold, O.Words(x.b)) or ""), 11, "dim")
          c:Text(cx + cw - 8, cy + 20, 14, has and "-" or "+", 14, "gold", { right = true })
        end
        y = y + ceil(rows / 2) * 44 + 2
      end
    end
  end
  if left > 0 then c:Text(4, y, w, ("and %d more: type a little more of the name."):format(left), 12, "dim"); y = y + 20 end
  if #groups == 0 and low + away > 0 then
    local t = away == 0 and ("The levels you picked leave out all %d."):format(low) or low == 0 and ("All %d are in categories you've hidden."):format(away) or ("Nothing left to show: %d are in hidden categories, %d don't fit the levels."):format(away, low)
    local _, th = c:Text(2, y + 4, w - 4, t, 12, "dim", { wrap = true })
    y = y + th + 12
    if low > 0 then c:Button(0, y, 0, 24, "Any level", function() N.from, N.to = nil, nil; W.Refresh() end); end
    if away > 0 then c:Button(low > 0 and 84 or 0, y, 0, 24, "Show all categories", function() A.db.hide = {}; W.Refresh() end) end
    y = y + 34
  elseif #groups == 0 then
    local t = looking and "Nothing your characters can make has that in it."
      or on and ("No recipes known yet. Log in to %s and open the profession window once: AltOrders reads the recipes there."):format(on.best and S.Name(on.best) or "that character")
      or "No recipes known yet. Log in to each of your characters once and open their profession windows: AltOrders reads what they can make and what they have."
    local _, th = c:Text(2, y + 4, w - 4, t, 12, "dim", { wrap = true })
    y = y + th + 10
  end
  if #groups > 0 and low + away > 0 then
    local t = {}
    if low > 0 then t[1] = low .. " by level" end
    if away > 0 then t[#t + 1] = away .. " in hidden categories" end
    c:Text(4, y + 2, w - 8, "Left out: " .. table.concat(t, ", ") .. ".", 11, "dim")
    y = y + 20
  end

  -- the list
  local ry = 0
  if #N.list == 0 then
    local s = N.sent and N.sent[1] == A.me and N.sent
    local _, th = right:Text(2, ry, rw - 8, s and (s[2] == 1 and "Order sent." or s[2] .. " orders sent.") .. " Pick the next things, or start with them." or "Press anything on the left to put it here. It goes to the character that can make it.", 12, s and "good" or "dim", { wrap = true })
    ry = th + 12
    if s then
      local g
      for _, k in ipairs(P.Groups(P.Open)) do if k.who == s[3] and k.to == A.me then g = k end end
      local bs = s[2] == 1 and (g and W.StartButtons(g) or {}) or #P.Groups(P.Open) > 0 and (not A.Route.Run() or #A.Route.Rest() > 0) and { { A.Route.Run() and "Add all to the route" or "Start all orders", function() W.Plan("all") end, true } } or {}
      for _, k in ipairs(bs) do right:Button(2, ry, rw - 8, 26, k[1], k[2], { sel = k[3], dim = k[4] }); ry = ry + 31 end
      right:Button(2, ry, rw - 8, 26, "Show the orders", function() W.Show("orders", g and g.id) end)
      ry = ry + 34
    end
    return max(y, 1), 1, ry
  end
  for _, t in ipairs(overlaps()) do
    local card = right:Card(0, ry, rw - 6, 10, { line = "gold" })
    local _, th = right:Text(9, ry + 6, rw - 24, t, 11, "gold", { wrap = true })
    card:SetHeight(th + 13)
    ry = ry + th + 19
  end
  local ask, ids = {}, {}
  for i, x in ipairs(ready) do ask[i] = x.d end
  local st, got = P.PreviewAll(ask)
  for i, x in ipairs(ready) do ids[x.l] = got[i] end
  local order, by = {}, {}
  for _, l in ipairs(N.list) do if not by[l.who] then by[l.who] = {}; order[#order + 1] = l.who end table.insert(by[l.who], l) end
  local iw = rw - 6
  for _, id in ipairs(order) do
    local part = W.Box(right, 0, ry, iw, { title = id == A.me and "You make these yourself" or "Made by " .. S.Name(id) })
    local ly = part.y - 3
    for k, l in ipairs(by[id]) do
      local r = D.Recipe(l.spell)
      local on, short = O.Group({ r = r, name = D.RecipeName(l.spell) })
      local name, q, icon = short == D.RecipeName(l.spell) and short or on .. ": " .. short, select(2, D.Item(r.m)), select(3, D.Item(r.m))
      if k > 1 then right:Rect(8, ly - 4, iw - 16, 1, "line") end
      right:Icon(9, ly + 3, 20, icon, T.Kit.Qual(q))
      right:Card(5, ly, iw - 118, 27, { flat = true, item = r.m })
      local _, nh = right:Text(36, ly + 6, iw - 36 - 112, name, 12, T.Kit.Qual(q), { wrap = true, lines = 2 })
      local function set(n) n = floor(n); if n < 1 and l.n > 1 then n = 1 end if n < 1 then local _, i = find(l.spell); table.remove(N.list, i) else l.n = min(9999, n) end W.Refresh() end
      local s = step(l)
      right:Button(iw - 108, ly + 2, 22, 22, "-", function() set(l.n - (IsShiftKeyDown() and 5 or 1) * s) end, { tip = "Shift: five at a time" })
      right:Input(iw - 83, ly + 2, 46, 22, tostring(l.n), function(t) set(max(1, tonumber(t) or l.n)) end)
      right:Button(iw - 34, ly + 2, 22, 22, "+", function() set(l.n + (IsShiftKeyDown() and 5 or 1) * s) end, { tip = "Shift: five at a time" })
      ly = ly + max(28, nh + 11)
      local lv, lc = level(r.m)
      if lc ~= "dim" then right:Text(36, ly - 3, iw - 46, lv, 11, lc); ly = ly + 13 end
      if l.why then local _, th = right:Text(36, ly, iw - 46, l.why, 11, "bad", { wrap = true }); ly = ly + th + 6
      else
        local text, color = state(st, ids[l])
        local wait = C.Wait(id, l.spell)
        if wait then text, color = "On cooldown for " .. A.Lasts(wait), "gold" end
        local bw = right:Button(iw - 12, ly - 1, 0, 18, N.how[l.spell] and "Less" or "How", function() N.how[l.spell] = not N.how[l.spell] or nil; W.Refresh() end, { right = true, dim = true, tip = "Who does what for it" })
        local _, th = right:Text(36, ly + 1, iw - 54 - bw, text, 11, color, { wrap = true, lines = 2 })
        ly = ly + max(20, th + 5)
      end
      if r.e then local _, th = right:Text(36, ly, iw - 46, "Goes on an item, picked in the profession window: it can only be mailed if that makes something for the bags.", 11, "dim", { wrap = true }); ly = ly + th + 6 end
      -- somebody else can make it too
      local others = {}
      for _, o in ipairs(S.List(A.me)) do if o ~= l.who and P.Knows(o, l.spell) and (o == A.me or not D.Binds(r.m)) then others[#others + 1] = o end end
      if #others > 0 then
        local bx = 36
        for _, o in ipairs(others) do
          local label = o == A.me and "Make it yourself" or ("Ask %s (%d)"):format(S.Name(o, true), rank(o, r.s))
          local bw, bt = right:Button(bx, ly, 0, 18, label, function() l.who = o; W.Refresh() end, { dim = true })
          if bx + bw > iw - 10 and bx > 36 then ly = ly + 21; bx = 36; bt:ClearAllPoints(); bt:SetPoint("TOPLEFT", right.body, "TOPLEFT", bx, -ly) end
          bx = bx + bw + 4
        end
        ly = ly + 23
      end
      if N.how[l.spell] and ids[l] then
        for _, o in ipairs(P.Kids(st, ids[l])) do ly = plan(right, ly, iw - 8, st, o, 1) end
        if r.guess and not r.e then local _, th = right:Text(16, ly, iw - 26, "How many one craft makes isn't known until " .. S.Name(id, true) .. " opens its profession window once.", 11, "dim", { wrap = true }); ly = ly + th + 6 end
      end
      ly = ly + 5
    end
    ry = part.close(ly) + 10
  end
  right:Switch(2, ry + 2, N.stock, function() N.stock = not N.stock; W.Refresh() end)
  right:Text(42, ry + 3, rw - 50, "Finished ones they already have count", 12, "text")
  return max(y, 1), 1, ry + 28
end })
