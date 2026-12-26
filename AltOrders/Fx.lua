-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- What moves (the courier line, picked by the author 2026-12-25):
--   sending    things fly from the small panel onto a packing list over the mail window, the list folds up when you send it and, once the game
--              has taken the letter, runs along a line on the panel from you to the one who gets it
--   receiving  the same the other way round: the letter runs along the line to you, the list opens, and what's on it flies to your bags
--   finished   the order you asked for is here: a letter opens, the thing comes out of it, and under it everybody who worked on it
-- It only ever follows what really happens (Post.lua and Plan.lua tell it by A:Send); nothing waits for it. Options: Animations.
-- All frames here are our own; the game's mail window is only looked at, for where it is.
local A = AltOrders
local T, D, S = A.T, A.Data, A.Scan
local F = {}
A.Fx = F
local abs, floor, max, min, sin = math.abs, math.floor, math.max, math.min, math.sin
local MEDIA = A.MEDIA
local GOLD, GREEN, INK, PAPER = { 0.94, 0.75, 0.38 }, { 0.5, 0.88, 0.54 }, { 0.23, 0.17, 0.09 }, { 0.9, 0.82, 0.64 }
local ROWS = 6
function F.On() return A.db and A.db.opt.fx ~= false end

-- ------------------------------------------------------------------ moving things: fn(0 to 1) over so many seconds, after a while
local moves, driver = {}, nil
local function out(p) return 1 - (1 - p) ^ 3 end
local function both(p) return p < 0.5 and 4 * p ^ 3 or 1 - (2 - 2 * p) ^ 3 / 2 end
local function jump(p) local q = p - 1; return 1 + 2.7 * q ^ 3 + 1.7 * q ^ 2 end     -- (a little too far, and back)
local function tick(_, dt)
  local any = false
  -- (one that ends may start others: those run from the next frame on)
  local now = {}
  for k, m in pairs(moves) do now[k] = m end
  for k, m in pairs(now) do
    if moves[k] == m then
      m.t = m.t + dt
      local p = m.t < m.wait and -1 or m.long <= 0 and 1 or min(1, (m.t - m.wait) / m.long)
      if p >= 0 then
        if p >= 1 then moves[k] = nil end
        local ok, e = pcall(m.fn, p)
        if ok and p >= 1 and m.done then ok, e = pcall(m.done) end
        if not ok then moves[k] = nil; if geterrorhandler then geterrorhandler()(e) end end
      end
    end
  end
  for _ in pairs(moves) do any = true break end
  if not any then driver:Hide() end
end
local function move(key, wait, long, fn, done)
  if not driver then driver = CreateFrame("Frame"); driver:SetScript("OnUpdate", tick) end
  moves[key] = { wait = wait or 0, long = long or 0, fn = fn, done = done, t = 0 }
  driver:Show()
end
local function halt(prefix) for k in pairs(moves) do if k:sub(1, #prefix) == prefix then moves[k] = nil end end end
-- on and on: fn(seconds)
local loops, wheel = {}, nil
local function loop(key, fn)
  loops[key] = fn and { fn = fn, t = 0 } or nil
  if not wheel then
    if not fn then return end
    wheel = CreateFrame("Frame")
    wheel:SetScript("OnUpdate", function(s, dt)
      local any = false
      for k, l in pairs(loops) do
        any = true
        l.t = l.t + dt
        local ok, e = pcall(l.fn, l.t)
        if not ok then loops[k] = nil; if geterrorhandler then geterrorhandler()(e) end end
      end
      if not any then s:Hide() end
    end)
  end
  if fn then wheel:Show() end
end
F.Loop = loop
F.Ease = both

-- where something is on the screen, in UIParent's measure
local function spot(r, dx)
  if not r or not r.GetCenter then return end
  local x, y = r:GetCenter()
  if type(x) ~= "number" or type(y) ~= "number" or A.Secret(x) then return end
  local k = (r:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  if dx then x = x - (r:GetWidth() or 0) / 2 + dx end
  return x * k, y * k
end
local function shown(r) return r and r.IsVisible and r:IsVisible() and true or false end
local function picture(p, layer, file, c, sub)
  local t = p:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
  if file then t:SetTexture(MEDIA .. file) end
  if c then t:SetVertexColor(c[1], c[2], c[3], c[4] or 1) end
  return t
end
local function words(p, size, c, how)
  local t = p:CreateFontString(nil, "OVERLAY")
  t.size = size
  t:SetFont(T.FONT, size, "")
  t:SetTextColor(c[1], c[2], c[3])
  t:SetJustifyH(how or "LEFT")
  t:SetWordWrap(false)
  return t
end

-- ------------------------------------------------------------------ things in the air
local air
-- (to = a place, or a function that gives it: where it lands can still be on the move)
local function fly(key, icon, from, to, wait, long, arc, s0, s1, done)
  local x0, y0 = from[1], from[2]
  local goal = type(to) == "function" and to
  if goal then to = { goal() } end
  local x1, y1 = to[1], to[2]
  if not (x0 and x1) then if done then move(key, wait, 0, function() end, done) end return end
  if not air then
    air = CreateFrame("Frame", nil, UIParent)
    air:SetFrameStrata("FULLSCREEN_DIALOG")
    air:SetAllPoints(UIParent)
    air:EnableMouse(false)
    air.free, air.all = {}, {}
  end
  local t = table.remove(air.free)
  if not t then t = air:CreateTexture(nil, "OVERLAY"); air.all[#air.all + 1] = t end
  t:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  t:Hide()
  t.key = key
  move(key, wait, long, function(p)
    local e = both(p)
    if goal then local x, y = goal(); if x then x1, y1 = x, y end end
    t:Show()
    t:SetSize(s0 + (s1 - s0) * e, s0 + (s1 - s0) * e)
    t:ClearAllPoints()
    t:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x0 + (x1 - x0) * e, y0 + (y1 - y0) * e + arc * 4 * p * (1 - p))
    t:SetAlpha(p < 0.12 and p / 0.12 or 1)
  end, function()
    t:Hide()
    if t.key == key then t.key = nil; air.free[#air.free + 1] = t end
    if done then done() end
  end)
end
-- a place of the game's letter is covered until what goes in there has landed, then lights up once
local lids = {}
local function lid(i, own)
  local l = lids[i]
  if not l then
    l = CreateFrame("Frame", nil, UIParent)
    l:EnableMouse(false)
    l.dark = l:CreateTexture(nil, "ARTWORK"); l.dark:SetColorTexture(0.05, 0.045, 0.04, 1); l.dark:SetAllPoints()
    l.glow = l:CreateTexture(nil, "OVERLAY"); l.glow:SetTexture(MEDIA .. "glow"); l.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    l.glow:SetPoint("TOPLEFT", -14, 14); l.glow:SetPoint("BOTTOMRIGHT", 14, -14)
    lids[i] = l
  end
  l:ClearAllPoints(); l:SetPoint("TOPLEFT", own, "TOPLEFT", 1, -1); l:SetPoint("BOTTOMRIGHT", own, "BOTTOMRIGHT", -1, 1)
  l:SetFrameStrata(A.Over(own)); l:SetFrameLevel(30)
  l.own = own
  l:SetAlpha(1); l.dark:Show(); l.glow:Hide()
  l:Show()
  move("lidsafe" .. i, 1.5, 0, function() end, function() l:Hide() end)
  return function()
    l.dark:Hide(); l.glow:Show()
    move("lidsafe" .. i, 0, 0.45, function(p) l:SetAlpha(1 - p) end, function() l:Hide() end)
  end
end
-- all of them gone (a scene broken off)
local function land()
  halt("fly"); halt("lid")
  for _, l in pairs(lids) do l:Hide() end
  if not air then return end
  air.free = {}
  for _, t in ipairs(air.all) do t.key = nil; t:Hide(); air.free[#air.free + 1] = t end
end

-- ------------------------------------------------------------------ the packing list over the mail window, and the window's edge
local sheet, edge
local road                               -- the line on the small panel (further down)
local function build()
  sheet = CreateFrame("Frame", "AltOrdersPackingList", UIParent)
  sheet:EnableMouse(false)
  sheet.paper = picture(sheet, "BACKGROUND", nil)
  sheet.paper:SetColorTexture(PAPER[1], PAPER[2], PAPER[3], 1)
  sheet.paper:SetAllPoints()
  sheet.rim = {}
  for i = 1, 4 do sheet.rim[i] = picture(sheet, "BORDER"); sheet.rim[i]:SetColorTexture(0.42, 0.31, 0.15, 1) end
  sheet.rim[1]:SetPoint("TOPLEFT"); sheet.rim[1]:SetPoint("TOPRIGHT"); sheet.rim[1]:SetHeight(1)
  sheet.rim[2]:SetPoint("BOTTOMLEFT"); sheet.rim[2]:SetPoint("BOTTOMRIGHT"); sheet.rim[2]:SetHeight(1)
  sheet.rim[3]:SetPoint("TOPLEFT"); sheet.rim[3]:SetPoint("BOTTOMLEFT"); sheet.rim[3]:SetWidth(1)
  sheet.rim[4]:SetPoint("TOPRIGHT"); sheet.rim[4]:SetPoint("BOTTOMRIGHT"); sheet.rim[4]:SetWidth(1)
  sheet.shine = picture(sheet, "OVERLAY")
  sheet.shine:SetColorTexture(1, 1, 1, 0.35)
  sheet.shine:Hide()
  sheet.ink = CreateFrame("Frame", nil, sheet)
  sheet.ink:SetAllPoints()
  sheet.ink:EnableMouse(false)
  sheet.head = words(sheet.ink, 14, INK)
  sheet.head:SetPoint("TOPLEFT", 14, -11); sheet.head:SetPoint("RIGHT", -10, 0)
  sheet.foot = words(sheet.ink, 11, { 0.36, 0.28, 0.15 })
  sheet.foot:SetPoint("BOTTOMLEFT", 14, 10); sheet.foot:SetPoint("RIGHT", -10, 0)
  sheet.row = {}
  for i = 1, ROWS do
    local r = CreateFrame("Frame", nil, sheet.ink)
    r:SetSize(176, 22)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT", 14, 0)
    r.text = words(r, 12, INK)
    r.text:SetPoint("LEFT", 38, 0); r.text:SetPoint("RIGHT", -8, 0)
    r.tick = picture(r, "OVERLAY", "fx_check", { 0.2, 0.5, 0.22 })
    r.tick:SetSize(13, 13); r.tick:SetPoint("LEFT", 17, 0)
    sheet.row[i] = r
  end
  sheet:Hide()
  edge = CreateFrame("Frame", nil, UIParent)
  edge:EnableMouse(false)
  edge.line = {}
  for i = 1, 8 do edge.line[i] = picture(edge, "OVERLAY"); edge.line[i]:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end
  edge.line[1]:SetPoint("TOPLEFT"); edge.line[1]:SetPoint("TOPRIGHT"); edge.line[1]:SetHeight(2)
  edge.line[2]:SetPoint("BOTTOMLEFT"); edge.line[2]:SetPoint("BOTTOMRIGHT"); edge.line[2]:SetHeight(2)
  edge.line[3]:SetPoint("TOPLEFT"); edge.line[3]:SetPoint("BOTTOMLEFT"); edge.line[3]:SetWidth(2)
  edge.line[4]:SetPoint("TOPRIGHT"); edge.line[4]:SetPoint("BOTTOMRIGHT"); edge.line[4]:SetWidth(2)
  edge:Hide()
end
local function lift(w)
  local over = A.Over(w)
  if sheet:GetFrameStrata() ~= over then sheet:SetFrameStrata(over) end
  if edge:GetFrameStrata() ~= over then edge:SetFrameStrata(over) end
end
-- the gold line round the window, and round the tabs that hang under it
local function outline(w)
  local l, b, r = w:GetLeft(), w:GetBottom(), w:GetRight()
  local x0, x1, y
  local k = w:GetEffectiveScale() or 1
  for i = 1, 4 do
    local t = _G["MailFrameTab" .. i]
    if shown(t) and l and b and r then
      local q = (t:GetEffectiveScale() or 1) / k
      local a, c, d = t:GetLeft(), t:GetRight(), t:GetBottom()
      -- (only tabs that do hang there)
      if a and c and d and a * q >= l - 4 and c * q <= r + 4 and d * q < b - 6 and (t:GetTop() or 0) * q > b - 8 then
        x0, x1, y = min(x0 or a * q, a * q), max(x1 or c * q, c * q), min(y or d * q, d * q)
      end
    end
  end
  local u = k / (UIParent:GetEffectiveScale() or 1)
  local wide = l and r and (r - l) * u + 6 or 0
  local n = edge.line
  for i = 5, 8 do n[i]:SetShown(x0 ~= nil) end
  n[2]:ClearAllPoints(); n[2]:SetPoint("BOTTOMLEFT")
  if not x0 then n[2]:SetPoint("BOTTOMRIGHT") return end
  -- (from the outline's own lower left corner)
  local a, c, d = max(0, (x0 - l) * u), min(wide, (x1 - l) * u + 6), (b - y) * u
  n[2]:SetWidth(max(1, a + 2))
  n[5]:ClearAllPoints(); n[5]:SetPoint("BOTTOMRIGHT"); n[5]:SetSize(max(1, wide - c + 2), 2)
  n[6]:ClearAllPoints(); n[6]:SetPoint("TOPLEFT", edge, "BOTTOMLEFT", a, 2); n[6]:SetSize(2, d + 2)
  n[7]:ClearAllPoints(); n[7]:SetPoint("TOPLEFT", edge, "BOTTOMLEFT", c - 2, 2); n[7]:SetSize(2, d + 2)
  n[8]:ClearAllPoints(); n[8]:SetPoint("TOPLEFT", edge, "BOTTOMLEFT", a, 2 - d); n[8]:SetSize(c - a, 2)
end
local function rim(on)
  if not edge then return end
  local w = _G.MailFrame
  if not on or not shown(w) then loop("edge"); edge:Hide() return end
  edge:ClearAllPoints()
  edge:SetPoint("TOPLEFT", w, "TOPLEFT", -3, 3); edge:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 3, -3)
  edge:SetFrameLevel(10)
  lift(w); outline(w)
  edge:Show()
  local last = 0
  loop("edge", function(t)
    if t - last > 0.3 then last = t; outline(w) end
    edge:SetAlpha(0.62 + 0.38 * sin(t * 3.7))
  end)
end
-- the list as big as it is at k (1 = open, 0.3 = folded)
local function fold(k)
  sheet:SetHeight(max(8, sheet.full * k))
  local a = max(0, min(1, (k - 0.55) / 0.4))
  sheet.ink:SetAlpha(a)
end
-- how high it lies in the window: level with the letter's line when the panel stands beside it, so it goes straight across
local function level()
  local w, dy = _G.MailFrame, -8
  if road and road:IsVisible() and A.Panel.Docked() then
    local _, y = spot(road.car)
    local _, m = spot(w)
    if y and m then
      local k = (w:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
      local room = max(0, ((w:GetHeight() or 0) * k - sheet.full) / 2 - 34)
      dy = max(-room, min(room, y - m))
    end
  end
  return dy
end
local function place()
  sheet:ClearAllPoints()
  if sheet.page then sheet:SetPoint("CENTER", _G.SendMailScrollFrame, "CENTER", 0, 0)
  else sheet:SetPoint("CENTER", _G.MailFrame, "CENTER", 0, sheet.dy) end
end
-- its lines, as many as there's room for
local function rows(most)
  local list = sheet.items
  sheet.list = {}
  for i = 1, ROWS do
    local r, e = sheet.row[i], i <= most and list[i] or nil
    r:SetShown(e ~= nil)
    if e then
      local more = i == most and #list > most
      r.text:SetFont(T.FONT, 12, "")
      r.icon:SetTexture(select(3, D.Item(e.item)) or "Interface\\Icons\\INV_Misc_QuestionMark")
      r.text:SetText(more and ("and %d more"):format(#list - most + 1) or ("%d %s"):format(e.n, D.Name(e.item)))
      r.icon:SetShown(not more)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -34 - (i - 1) * 24)
      r:SetPoint("RIGHT", -6, 0)
      sheet.list[e.item] = r
      -- (what has landed stands there, also after its lines were laid out anew)
      local there = false
      for k = i, more and #list or i do if sheet.landed[list[k].item] then there = true end end
      r:SetAlpha(there and 1 or 0)
    end
  end
  for i = most + 1, #list do sheet.list[list[i].item] = sheet.row[most] end
end
-- on the send page it takes up the whole letter, else it's a slip in the middle of the window
local function lay()
  local f = _G.SendMailScrollFrame
  local k = f and (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  local w, h = f and (f:GetWidth() or 0) * k or 0, f and (f:GetHeight() or 0) * k or 0
  local n = #sheet.items
  sheet.page = shown(f) and w > 120 and h > 80
  if sheet.page then
    sheet.wide, sheet.full = w, h
    rows(max(1, min(ROWS, floor((h - 60) / 24))))
  else
    sheet.wide, sheet.full = 204, 34 + min(ROWS, n) * 24 + 32
    rows(ROWS)
  end
  sheet.was = h
  sheet:SetWidth(sheet.wide)
  -- (over the letter it takes the clicks: they would put the cursor into the text under it)
  sheet:EnableMouse(sheet.page)
end
-- list = { { item, n } }; ready: they stand there already
local function open(head, foot, list, ready)
  local w = _G.MailFrame
  if not shown(w) then return false end
  if not sheet then build() end
  halt("sheet"); loop("shine")
  sheet.shine:Hide()
  lift(w)
  sheet:SetFrameLevel(20); sheet.ink:SetFrameLevel(21)
  for _, r in ipairs(sheet.row) do r:SetFrameLevel(22) end
  -- (the window's own word on whether it's still open: nothing of this may stay behind without it, whatever the game does or doesn't tell)
  local last = 0
  loop("guard", function(t)
    if w:IsShown() then
      lift(w)
      for _, l in pairs(lids) do if l:IsShown() and not shown(l.own) then l:Hide() end end
      -- (the panel grows and shrinks: the list goes along, softly)
      if sheet.lies and sheet:IsShown() then
        -- (you turned the page, or the letter's page got smaller for a second row of places)
        local f = _G.SendMailScrollFrame
        local high = f and (f:GetHeight() or 0) * (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1) or 0
        if not moves.sheet and (shown(f) ~= sheet.page and high > 80 or sheet.page and abs(high - sheet.was) > 1) then
          lay(); sheet.dy = level(); place(); fold(1)
        end
        local to = level()
        local d = to - sheet.dy
        if abs(d) > 0.3 then sheet.dy = sheet.dy + d * min(1, (t - last) * 9); place() end
      end
      last = t
      return
    end
    loop("guard")
    -- (not from in here: it takes the loops apart)
    A.After(0, function()
      if w:IsShown() then return end
      F.Gone()
      -- (another addon's mail window can hide the game's while the mailbox stays open)
      local m, k = C_PlayerInteractionManager, Enum and Enum.PlayerInteractionType
      local still = m and m.IsInteractingWithNpcOfType and m.IsInteractingWithNpcOfType(k and k.MailInfo or 17)
      if S.atMail and not still then A:Send("MAIL_CLOSED") end
    end)
  end)
  for _, t in ipairs({ sheet.head, sheet.foot }) do t:SetFont(T.FONT, t.size, "") end
  sheet.head:SetText(head); sheet.foot:SetText(foot)
  sheet.items, sheet.landed = list, {}
  if ready then for _, x in ipairs(list) do sheet.landed[x.item] = true end end
  lay()
  for _, r in ipairs(sheet.row) do r.icon:SetAlpha(1); r.tick:Hide() end
  sheet.dy, sheet.lies = level(), true
  place(); fold(1)
  sheet:SetAlpha(1)
  sheet:Show()
  return true
end
local function close(wait)
  if not sheet or not sheet:IsShown() then return end
  loop("shine")
  move("sheet", wait or 0, 0.25, function(p) sheet:SetAlpha(1 - p) end, function() sheet:Hide(); sheet:SetAlpha(1) end)
end

-- ------------------------------------------------------------------ the line on the small panel
-- F.road = { from, to, text }: Panel.lua makes room for it
F.HIGH = 56
local function letterOf(name) return (name or "?"):match("^[%z\1-\127\194-\244][\128-\191]*") or "?" end
local function classColor(id)
  local c = A.db.chars[id]
  local k = RAID_CLASS_COLORS and RAID_CLASS_COLORS[c and c.class or ""]
  return k and { k.r, k.g, k.b } or { 1, 1, 1 }
end
local function badge(p, size)
  local b = CreateFrame("Frame", nil, p)
  b:SetSize(size, size)
  b:EnableMouse(false)
  b.disc = picture(b, "ARTWORK", "fx_disc"); b.disc:SetAllPoints()
  b.ring = picture(b, "OVERLAY", "fx_ring"); b.ring:SetAllPoints()
  b.text = words(b, floor(size * 0.46), { 1, 1, 1 }, "CENTER")
  b.text:SetPoint("CENTER", 0, 0)
  b.name = words(b, 11, { 0.7, 0.7, 0.7 }, "CENTER")
  b.name:SetPoint("TOP", b, "BOTTOM", 0, -3)
  function b:Set(id, on)
    local c, d = classColor(id), T.c.bg2
    self.id = id
    self.text:SetFont(T.FONT, self.text.size, ""); self.name:SetFont(T.FONT, self.name.size, "")
    self.text:SetText(letterOf(S.Name(id, true))); self.text:SetTextColor(c[1], c[2], c[3])
    self.name:SetText(S.Name(id, true)); self.name:SetTextColor(T.c.dim[1], T.c.dim[2], T.c.dim[3])
    self.disc:SetVertexColor(d[1], d[2], d[3], 1)
    self:Lit(on)
  end
  function b:Lit(on) local c = on and GREEN or T.c.line; self.ring:SetVertexColor(c[1], c[2], c[3], 1) end
  function b:Big(k) b:SetSize(size * k, size * k) end
  return b
end
local function pop(key, b, wait)
  move(key, wait or 0, 0.45, function(p) b:Lit(true); b:Big(1 + 0.35 * sin(p * math.pi)) end, function() b:Big(1) end)
end
local function run(p)
  -- (the small panel is switched off: no line then)
  if not road then return end
  local w = road.w - 72
  road.fill:SetWidth(max(1, w * p))
  road.car:ClearAllPoints()
  road.car:SetPoint("CENTER", road, "TOPLEFT", 52 + (road.w - 104) * p, -17)
end
-- Panel.lua: here's the panel, this wide; the line stands at its foot
function F.Road(panel, w)
  if not F.road then if road then road:Hide() end return end
  if not road then
    road = CreateFrame("Frame", nil, panel)
    road:SetHeight(48)
    road.track = picture(road, "BACKGROUND"); road.track:SetHeight(4)
    road.track:SetPoint("TOPLEFT", 36, -15); road.track:SetPoint("TOPRIGHT", -36, -15)
    road.fill = picture(road, "BORDER"); road.fill:SetHeight(4); road.fill:SetPoint("TOPLEFT", 36, -15)
    road.fill:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 1)
    road.a, road.b = badge(road, 30), badge(road, 30)
    road.a:SetPoint("CENTER", road, "TOPLEFT", 17, -17); road.b:SetPoint("CENTER", road, "TOPRIGHT", -17, -17)
    road.a.name:ClearAllPoints(); road.a.name:SetPoint("TOPLEFT", road, "TOPLEFT", 2, -35)
    road.b.name:ClearAllPoints(); road.b.name:SetPoint("TOPRIGHT", road, "TOPRIGHT", -2, -35)
    road.car = picture(road, "OVERLAY", "fx_letter"); road.car:SetSize(30, 20)
    road.text = words(road, 11, GREEN, "CENTER"); road.text:SetPoint("TOP", road, "TOP", 0, -35)
  end
  road.w = w
  road:SetWidth(w)
  road:ClearAllPoints()
  road:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 4)
  road:SetFrameLevel((panel:GetFrameLevel() or 1) + 20)
  local l = T.c.line
  road.track:SetColorTexture(l[1], l[2], l[3], 1)
  if road.shows ~= F.road then
    road.shows = F.road
    road.a:Set(F.road.from, false); road.b:Set(F.road.to, F.road.lit)
    road.a:Big(1); road.b:Big(1)
    road.text:SetFont(T.FONT, 11, "")
    road.text:SetText("")
    run(F.road.at or 0)
    road.car:Show(); road.car:SetAlpha(1)
  end
  road:Show()
end
local function line(from, to, at)
  halt("road"); loop("bob"); loop("wait")
  F.road = { from = from, to = to, at = at or 0 }
  A.Panel.Refresh()
end
local function away(wait)
  local r = F.road
  move("roadend", wait or 0, 0, function() end, function()
    if F.road ~= r then return end
    F.road = nil
    loop("bob")
    if road then road:Hide(); road.shows = nil end
    A.Panel.Refresh()
  end)
end
local function say(text) if road then road.text:SetText(text) end end

-- ------------------------------------------------------------------ the button on the panel: fills up while it packs, calls when it's ready
local over
local mode, part = nil, 0
-- Panel.lua: the button that packs / sends, whenever the panel was drawn anew
function F.Button(b)
  if not mode or not b then if over then over:Hide() end return end
  if not over then
    over = CreateFrame("Frame", nil, b)
    over:EnableMouse(false)
    over.fill = picture(over, "ARTWORK"); over.fill:SetPoint("TOPLEFT", 1, -1); over.fill:SetPoint("BOTTOMLEFT", 1, 1)
    over.halo = picture(over, "BACKGROUND", "glow")
    over.halo:SetPoint("TOPLEFT", -9, 9); over.halo:SetPoint("BOTTOMRIGHT", 9, -9)
  end
  over:SetParent(b)
  over:ClearAllPoints()
  over:SetAllPoints(b)
  over:SetFrameLevel((b:GetFrameLevel() or 1) + 1)
  over:Show()
  local a = T.c.accent
  over.fill:SetColorTexture(a[1], a[2], a[3], 0.32)
  over.halo:SetVertexColor(a[1], a[2], a[3], 0.5)
  over.fill:SetShown(mode == "fill"); over.halo:SetShown(mode == "call")
  over.fill:SetWidth(max(1, ((b:GetWidth() or 60) - 2) * part))
  loop("call", mode == "call" and function(t) over.halo:SetAlpha(0.35 + 0.35 * sin(t * 3.7)) end or nil)
end
local function button(m) mode = m; if not m then loop("call"); if over then over:Hide() end end end

-- ------------------------------------------------------------------ sending
-- pack = { to, sum, got, last = when the last thing lands (seconds from now on the clock below) }
local pack, taking
local scene                              -- the letter being closed: { page, more, shut, sent, close }
local env, folds
-- (the game's own window, faded out while the letter is made of it)
local veils = {}
local function veil(f, a)
  if not f then return end
  veils[f] = true
  f:SetAlpha(a)
end
local function unveil(f) if f and veils[f] then f:SetAlpha(1); veils[f] = nil end end
local shield                             -- nobody clicks on a window that can't be seen
local function clearScene()
  halt("env"); loop("envbob")
  scene = nil
  if shield then shield:Hide() end
  if env then env:Hide(); folds:Hide(); env.name:Hide() end
  for f in pairs(veils) do unveil(f) end
end
local function stopAll()
  land()
  clearScene()
  halt("sheet"); halt("road"); halt("scene")
  loop("bob"); loop("shine"); loop("guard")
  rim(false)
  if sheet then sheet:Hide() end
  button(nil)
  pack, taking = nil, nil
  F.road = nil
  if road then road:Hide(); road.shows = nil end
end
function F.Busy() return F.road ~= nil end
A:On("AO_PACK", function(to, want)
  if not F.On() then return end
  stopAll()
  local sum, list = 0, {}
  for _, w in ipairs(want) do
    sum = sum + w.n
    local e
    for _, x in ipairs(list) do if x.item == w.item then e = x end end
    if e then e.n = e.n + w.n else list[#list + 1] = { item = w.item, n = w.n } end
  end
  pack = { to = to, sum = max(1, sum), got = 0, last = 0 }
  part = 0
  button("fill")
  -- (the line first: it says how high the list lies)
  line(A.me, to)
  open(("For %s"):format(S.Name(to, true)), ("from %s"):format(S.Name(A.me, true)), list)
end)
A:On("AO_PUT", function(slot, item, n)
  if not pack then return end
  pack.got = pack.got + n
  local r = sheet and sheet:IsShown() and sheet.list[item]
  local from = { spot(A.Panel.Card(), 22) }
  -- (the letter's own places, when the game's send page is the one you see)
  local own = _G["SendMailAttachment" .. slot]
  local goal = shown(own) and own or r and r.icon
  local function to() return spot(goal) end
  fly("fly" .. slot, select(3, D.Item(item)), from, to, 0, 0.5, 60, 18, shown(own) and 36 or 20, shown(own) and lid(slot, own) or nil)
  if r then sheet.landed[item] = true; move("sheetrow" .. slot, 0.42, 0.25, function(p) r:SetAlpha(max(r:GetAlpha() or 0, out(p))) end) end
  local a, b = part, min(1, pack.got / pack.sum)
  move("scenefill", 0, 0.4, function(p) part = a + (b - a) * p; if over and over:IsShown() then over.fill:SetWidth(max(1, ((over:GetWidth() or 60) - 2) * part)) end end)
end)
-- it's ready: the window's edge, the button, the letter and the list all call
local function ready()
  button("call")
  rim(true)
  A.Panel.Refresh()
  loop("bob", function(t) if road and F.road then run(0.02 + 0.02 * sin(t * 6)) end end)
  if sheet and sheet:IsShown() then
    loop("shine", function(t)
      local q = (t % 2.2) / 1.1
      sheet.shine:SetShown(q < 1)
      if q >= 1 then return end
      sheet.shine:ClearAllPoints()
      sheet.shine:SetPoint("TOP", sheet, "TOPLEFT", 16 + ((sheet:GetWidth() or 200) - 32) * q, -1)
      sheet.shine:SetSize(22, max(1, (sheet:GetHeight() or 100) - 2))
      sheet.shine:SetAlpha(sin(q * math.pi))
    end)
  end
end
A:On("AO_PACKED", function(p)
  if not pack then return end
  pack.p = p
  move("sceneready", 0.6, 0, function() end, function()
    if not pack or pack.p ~= p or pack.gone then return end
    ready()
  end)
end)
-- taken apart again, or the mailbox closed on it
A:On("AO_UNPACK", function() if pack and not pack.gone then stopAll(); A.Panel.Refresh() end end)
-- ------------------------------------------------------------------ the mail window goes into the letter (the author's pick, 2026-12-25)
-- one letter, or the last of several: paper grows over the whole window, folds in three, becomes a sealed envelope; more to come: the window
-- stays and only what's on it goes into the letter. Either way the envelope waits, closed, until the game says it's sent, then flies to the line.
local ENVW, ENVH, FLAP = 338, 212, 132
local function buildScene()
  folds = CreateFrame("Frame", nil, UIParent)
  folds:EnableMouse(true)
  for _, k in ipairs({ "up", "low", "mid" }) do
    local t = picture(folds, "ARTWORK", nil, nil, k == "mid" and 2 or 1)
    folds[k] = t
    folds[k .. "1"], folds[k .. "2"] = picture(folds, "ARTWORK", nil, nil, 3), picture(folds, "ARTWORK", nil, nil, 3)
    for n = 1, 2 do
      local l = folds[k .. n]
      l:SetColorTexture(0.725, 0.607, 0.384, 1); l:SetHeight(1)
      local p = n == 1 and "TOP" or "BOTTOM"
      l:SetPoint(p .. "LEFT", t, p .. "LEFT"); l:SetPoint(p .. "RIGHT", t, p .. "RIGHT")
    end
  end
  folds:Hide()
  shield = CreateFrame("Frame", nil, UIParent)
  shield:EnableMouse(true)
  shield:Hide()
  env = CreateFrame("Frame", "AltOrdersEnvelope", UIParent)
  env:EnableMouse(true)
  env.body = picture(env, "ARTWORK", "fx_env", nil, 1); env.body:SetAllPoints()
  env.flap = picture(env, "ARTWORK", "fx_flap", nil, 2); env.flap:SetPoint("TOPLEFT"); env.flap:SetPoint("TOPRIGHT")
  env.seal = picture(env, "OVERLAY", "fx_seal")
  env:Hide()
  env.name = words(air or UIParent, 13, { 1, 1, 1 })
  env.name:Hide()
end
-- the envelope round x, y, so wide; flap and seal: 0 to 1
local function envelope(x, y, w, flap, seal)
  local k = w / ENVW
  env:ClearAllPoints()
  env:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
  env:SetSize(w, ENVH * k)
  env.x, env.y, env.w = x, y, w
  env.flap:SetShown(flap > 0); env.flap:SetHeight(max(1, FLAP * k * flap))
  env.seal:SetShown(seal > 0)
  local z = 58 * k * (seal < 0.7 and 2.6 - 1.74 * seal / 0.7 or 0.86 + 0.14 * (seal - 0.7) / 0.3)
  env.seal:SetSize(z, z); env.seal:SetAlpha(min(1, seal / 0.7))
  env.seal:ClearAllPoints(); env.seal:SetPoint("CENTER", env, "TOP", 0, -125 * k)
end
local function rect(f)
  local l, b, w, h = f:GetRect()
  if type(l) ~= "number" or A.Secret(l) then return end
  local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
  return l * k, b * k, w * k, h * k
end
-- the paper from where it lies to a place and size, over so many seconds
local function paper(wait, long, x, y, w, h, done)
  local x0, y0 = spot(sheet)
  local w0, h0 = sheet:GetWidth(), sheet:GetHeight()
  move("envpaper", wait, long, function(p)
    local e = both(p)
    sheet:ClearAllPoints()
    sheet:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x0 + (x - x0) * e, y0 + (y - y0) * e)
    sheet:SetSize(w0 + (w - w0) * e, h0 + (h - h0) * e)
  end, done)
end
local flyOff
-- shut at x, y: flap down, seal on, and it waits there
local function shut(wait, x, y, w)
  move("envon", wait, 0.12, function(p) env:Show(); env:SetAlpha(p); envelope(x, y, w, 0, 0) end, function() sheet:Hide(); folds:Hide() end)
  move("envflap", wait + 0.13, 0.26, function(p) envelope(x, y, w, out(p), 0) end)
  move("envseal", wait + 0.42, 0.26, function(p) envelope(x, y, w, 1, max(0.01, p)) end, function()
    if not scene then return end
    scene.shut = true
    if scene.sent then flyOff() else loop("envbob", function(t) envelope(x, y + 3 * sin(t * 4), w, 1, 1) end) end
  end)
end
-- true: there's a window to do it with
local function begin(more)
  local w = _G.MailFrame
  if not (sheet and sheet:IsShown() and shown(w)) then return end
  local l, b, ww, hh = rect(w)
  if not l then return end
  if not env then buildScene() end
  clearScene()
  scene = { page = sheet.page, more = more }
  halt("sheet")
  sheet.lies = false
  sheet.shine:Hide()
  for _, x in ipairs(sheet.items) do sheet.landed[x.item] = true end
  for _, r in ipairs(sheet.row) do r:SetAlpha(1) end
  local over = A.Over(w)
  for _, f in ipairs({ env, folds, shield }) do f:SetFrameStrata(over) end
  -- (its title bar with the x stays free while the window can be seen)
  shield:SetFrameLevel(12)
  shield:ClearAllPoints(); shield:SetPoint("TOPLEFT", w, "TOPLEFT", 0, more and -26 or 0); shield:SetPoint("BOTTOMRIGHT", w, "BOTTOMRIGHT", 0, -36)
  shield:Show()
  folds:SetFrameLevel(24); env:SetFrameLevel(28)
  local cx, cy = l + ww / 2, b + hh / 2
  if not more then
    move("envink", 0, 0.15, function(p) sheet.ink:SetAlpha(1 - p) end)
    move("envveil", 0.24, 0.1, function(p) veil(w, 1 - p) end)
    local q = hh / 4
    paper(0, 0.34, cx, cy, ww, hh, function()
      if not scene then return end
      folds:ClearAllPoints(); folds:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b); folds:SetSize(ww, hh)
      folds.mid:ClearAllPoints(); folds.mid:SetPoint("LEFT"); folds.mid:SetPoint("RIGHT"); folds.mid:SetHeight(hh / 2)
      folds.mid:SetColorTexture(PAPER[1], PAPER[2], PAPER[3], 1)
      folds.up:ClearAllPoints(); folds.up:SetPoint("BOTTOMLEFT", folds, "LEFT", 0, q); folds.up:SetPoint("BOTTOMRIGHT", folds, "RIGHT", 0, q)
      folds.low:ClearAllPoints(); folds.low:SetPoint("TOPLEFT", folds, "LEFT", 0, -q); folds.low:SetPoint("TOPRIGHT", folds, "RIGHT", 0, -q)
      local function part(k, p)
        local d = 1 - 0.4 * p
        folds[k]:SetHeight(max(1, q * (1 - p * p))); folds[k]:SetColorTexture(PAPER[1] * d, PAPER[2] * d, PAPER[3] * d, 1)
        folds[k]:SetShown(p < 1); folds[k .. "1"]:SetShown(p < 1); folds[k .. "2"]:SetShown(p < 1)
      end
      part("up", 0); part("low", 0)
      folds:Show(); sheet:Hide()
      move("envup", 0.06, 0.34, function(p) part("up", p) end)
      move("envlow", 0.14, 0.34, function(p) part("low", p) end)
      shut(0.46, cx, cy, ww)
    end)
  else
    -- what lies in the places, and who it's for, go into the letter; the rest of the page fades
    local x, y = spot(sheet)
    if sheet.page then
      local n = 0
      for i = 1, 12 do
        local own = _G["SendMailAttachment" .. i]
        local id = HasSendMailItem(i) and select(2, GetSendMailItem(i))
        if id and shown(own) then
          local from = { spot(own) }
          fly("flyin" .. i, select(3, D.Item(id)), from, { x, y - 10 }, n * 0.05, 0.42, 60, 34, 16)
          n = n + 1
        end
      end
      local to = _G.SendMailNameEditBox
      local x1, y1 = spot(to)
      if x1 and shown(to) then
        env.name:SetFont(T.FONT, 13, ""); env.name:SetText(to:GetText() or "")
        move("envname", 0.1, 0.42, function(p)
          env.name:Show(); env.name:ClearAllPoints()
          env.name:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x1 + (x - x1) * both(p), y1 + (y - y1) * both(p))
          env.name:SetAlpha(1 - p * p)
        end, function() env.name:Hide() end)
      end
      move("envveil", 0.12, 0.4, function(p) veil(_G.SendMailFrame, 1 - p) end)
    end
    local h = ww * ENVH / ENVW
    -- (inside the window)
    y = max(b + h / 2, min(b + hh - h / 2, y))
    move("envink", 0.6, 0.25, function(p) sheet.ink:SetAlpha(1 - p) end)
    paper(0.58, 0.3, cx, y, ww, h, function() if scene then shut(0.02, cx, y, ww) end end)
  end
  return true
end
-- the window comes back: the page there is now, or not at all when the mailbox is being closed
local function comeBack(s)
  local w = _G.MailFrame
  if shield then shield:Hide() end
  if s.close and A.Post.Leave() then
    -- (should the game not close it: it must not stay invisible)
    A.After(2, function() unveil(w) end)
    return
  end
  if s.more then
    local page = _G.SendMailFrame
    if page and veils[page] then move("envback", 0, 0.3, function(p) veil(page, p) end, function() unveil(page) end) end
    return
  end
  A.Post.ToInbox()
  if not w or not veils[w] then return end
  move("envback", 0.05, 0.3, function(p) veil(w, p) end, function() unveil(w) end)
end
flyOff = function()
  local s = scene
  if not s or s.off then return end
  s.off = true
  loop("envbob"); halt("envseal")
  local x0, y0, w0 = env.x, env.y, env.w
  local x1, y1 = x0 + 200, y0
  move("envfly", 0, 0.5, function(p)
    -- (the panel can still be moving, and change its height; without it the letter just goes)
    local x, y = spot(road and road:IsVisible() and road.car or nil)
    if x then x1, y1 = x, y elseif not s.far then s.far = true end
    local e = both(p)
    envelope(x0 + (x1 - x0) * e, y0 + (y1 - y0) * e, w0 + (30 - w0) * e, 1, 1)
    env:SetAlpha(s.far and 1 - p or 1)
  end, function()
    env:Hide()
    if scene ~= s then return end
    comeBack(s)
    if road then road.car:SetAlpha(1) end
    move("roadrun", 0, 0.7, function(q) run(both(q)) end, function()
      if road then road.car:SetAlpha(0); pop("roadpop", road.b); say("Sent") end
    end)
    -- (time to see it arrive, then the next letter may start)
    move("envend", 1.1, 0, function() end, function() if scene == s then scene = nil end end)
    away(3.2)
  end)
end
-- nothing's going on that the next letter should wait for
function F.Free() return scene == nil end
local function lineOnly()
  if road then road.car:SetAlpha(1) end
  move("roadrun", 0, 0.8, function(q) run(both(q)) end, function()
    if not road then return end
    road.car:SetAlpha(0)
    pop("roadpop", road.b)
    say("Sent")
  end)
  away(3.2)
end
F.LineOnly = lineOnly
A:On("AO_SENDING", function(_, more, leave)
  if not pack then return end
  pack.gone = true
  halt("sceneready"); land()
  button(nil); rim(false); loop("shine")
  if begin(more) then scene.close = leave
  elseif sheet and sheet:IsShown() then close(0) end
end)
local function failed() if pack or scene then stopAll(); A.Panel.Refresh() end end
A:On("AO_FAILED", failed)
A:On("AO_NOANSWER", failed)
A:On("AO_SENT", function(p)
  if not F.On() then return end
  -- (what was still flying out of the mailbox)
  if taking then taking = nil; halt("scene"); land() end
  -- (the panel shows something else by now)
  if not F.road or F.road.to ~= p.to then line(A.me, p.to) end
  pack = nil
  button(nil)
  loop("bob"); run(0.02)
  A.Panel.Refresh()
  if scene and not scene.off then
    scene.sent = true
    if road then road.car:SetAlpha(0) end
    if scene.shut then flyOff() end
    -- (should anything of it go wrong: the window must not stay away)
    local s = scene
    A.After(4, function() if scene == s and not s.off then clearScene(); lineOnly() end end)
    A.After(8, function() if scene == s then clearScene() end end)
    return
  end
  -- (no mail window to do it with: only the line)
  lineOnly()
end)

-- ------------------------------------------------------------------ receiving what an order needs
A:On("AO_COLLECT", function(list)
  if not F.On() or #list == 0 then return end
  stopAll()
  local things, from, others = {}, list[1].from, false
  for _, p in ipairs(list) do
    if p.from ~= from then others = true end
    for _, x in ipairs(p.items) do
      local e
      for _, t in ipairs(things) do if t.item == x.item then e = t end end
      if e then e.n = e.n + x.n else things[#things + 1] = { item = x.item, n = x.n } end
    end
  end
  taking = { from = from, clock = 1.05, t0 = GetTime(), n = 0 }
  line(from, A.me)
  move("roadrun", 0, 0.6, function(q) run(both(q)) end, function() if road then road.car:SetAlpha(0); pop("roadpop", road.b) end end)
  if open(others and "From your other characters" or ("From %s"):format(S.Name(from, true)), ("for %s"):format(S.Name(A.me, true)), things, true) then
    fold(0.3); sheet:SetAlpha(0)
    move("sheet", 0.5, 0.45, function(q) sheet:SetAlpha(min(1, q * 4)); fold(0.3 + 0.7 * out(q)) end)
  end
end)
-- one thing was asked out of the letter: from its line on the list to the bags, one after the other
local function bags()
  for _, n in ipairs({ "MainMenuBarBackpackButton", "BagsBar", "MicroButtonAndBagsBar" }) do if shown(_G[n]) then return _G[n] end end
end
A:On("AO_TAKE", function(item)
  local k = taking
  if not k then return end
  k.n = k.n + 1
  local now = GetTime() - k.t0
  local at = max(k.clock, now)
  k.clock = at + 0.22
  local r = sheet and sheet:IsShown() and sheet.list[item]
  if not r then return end
  local goal, card = bags(), A.Panel.Card()
  local to = { spot(goal or card, not goal and 22 or nil) }
  -- (where the line is once the list is open)
  move("scenetake" .. k.n, at - now, 0, function() end, function()
    if taking ~= k or not sheet:IsShown() then return end
    fly("flyt" .. k.n, select(3, D.Item(item)), { spot(r.icon) }, to, 0, 0.55, 70, 22, 16)
    r.icon:SetAlpha(0.25); r.tick:Show()
  end)
end)
-- ok: nothing of it lies in the mailbox any more
A:On("AO_COLLECTED", function(ok)
  local k = taking
  if not k then return end
  local rest = max(0, k.clock - (GetTime() - k.t0)) + 0.5
  k.ending = true
  move("sceneend", rest, 0, function() end, function()
    if taking ~= k then return end
    taking = nil
    if ok then say("It's in your bags") end
    close(0.5)
    away(2.6)
    -- (a letter lay ready before that: it still does)
    if A.Post.Packed() then
      move("sceneready", 1.8, 0, function() end, function()
        local p = A.Post.Packed()
        if not p or pack or A.Post.Sending() or not F.On() then return end
        local list = {}
        for _, x in ipairs(p.items) do list[#list + 1] = { item = x.item, n = x.n } end
        pack = { to = p.to, sum = 1, got = 1, last = 0, p = p }
        halt("roadend")
        line(A.me, p.to)
        open(("For %s"):format(S.Name(p.to, true)), ("from %s"):format(S.Name(A.me, true)), list, true)
        ready()
      end)
    end
  end)
end)
-- a letter emptied without our button (by hand, or by another addon): only the line, shortly
A:On("AO_TOOK", function(p)
  if not F.On() or taking or pack or p.to ~= A.me then return end
  line(p.from, A.me)
  move("roadrun", 0, 0.7, function(q) run(both(q)) end, function() if road then road.car:SetAlpha(0); pop("roadpop", road.b); say("It's in your bags") end end)
  away(3.2)
end)

-- ------------------------------------------------------------------ the finished order, on the one who asked for it
local party
local MOST = 5
-- everybody who had a hand in it: who sent or gathered something, who made it, you
function F.Hands(r)
  local out, seen, maker = {}, { [A.me] = true }, nil
  for _, o in ipairs(A.Plan.ById(A.db.orders, function(o) return o.req == r.id end)) do
    if not o.up then maker = maker or o.who end
  end
  if maker then seen[maker] = true end
  for _, o in ipairs(A.Plan.ById(A.db.orders, function(o) return o.req == r.id and o.up ~= nil end)) do
    if not seen[o.who] and A.db.chars[o.who] then seen[o.who] = true; out[#out + 1] = o.who end
  end
  local more = #out - (MOST - 2)
  while #out > MOST - 2 do table.remove(out) end
  if maker and maker ~= A.me then out[#out + 1] = maker end
  out[#out + 1] = A.me
  return out, maker, max(0, more)
end
local function buildParty()
  local f = CreateFrame("Button", "AltOrdersFinished", UIParent)
  party = f
  f:SetSize(430, 232)
  f:SetFrameStrata("HIGH")
  f:SetPoint("TOP", UIParent, "TOP", 0, -130)
  f:SetClampedToScreen(true)
  T.RFill(f, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.95 }, 8)
  T.Border(f, T.c.accent, 8, 2)
  f.rays = picture(f, "BORDER", "fx_rays", GOLD); f.rays:SetSize(210, 210); f.rays:SetPoint("CENTER", f, "TOP", 0, -66)
  f.back = picture(f, "ARTWORK", "fx_open", nil, 1); f.front = picture(f, "OVERLAY", "fx_front", nil, 1)
  f.black = picture(f, "ARTWORK", nil, nil, 2); f.black:SetColorTexture(0, 0, 0, 1)
  f.icon = f:CreateTexture(nil, "ARTWORK", nil, 3)
  f.black:SetPoint("TOPLEFT", f.icon, "TOPLEFT", -2, 2); f.black:SetPoint("BOTTOMRIGHT", f.icon, "BOTTOMRIGHT", 2, -2)
  f.title = T.Text(f, 17, T.c.accent); f.title:SetPoint("TOP", 0, -126); f.title:SetJustifyH("CENTER")
  f.what = T.Text(f, 14, T.c.text); f.what:SetPoint("TOP", 0, -149); f.what:SetJustifyH("CENTER"); f.what:SetWidth(400); f.what:SetWordWrap(false)
  f.track = picture(f, "BACKGROUND"); f.track:SetHeight(4)
  f.fill = picture(f, "BORDER", nil, nil, 1); f.fill:SetHeight(4); f.fill:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 1)
  f.node = {}
  for i = 1, MOST do f.node[i] = badge(f, 28) end
  f.tip = T.Text(f, 10, T.c.dim); f.tip:SetPoint("BOTTOMRIGHT", -8, 6); f.tip:SetText("Click to close")
  f:SetScript("OnClick", function() F.EndParty() end)
  f:SetScript("OnEnter", function(s) s.held = true end)
  f:SetScript("OnLeave", function(s) s.held = false end)
end
function F.EndParty()
  if not party or not party:IsShown() then return end
  halt("party")
  loop("rays"); loop("party")
  move("partyend", 0, 0.35, function(p) party:SetAlpha(1 - p) end, function() party:Hide(); party:SetAlpha(1); F.Next() end)
end
local queue = {}
-- (another one finished in the meantime)
function F.Next()
  if not F.On() then queue = {} return end
  if A.InCombat() then return end
  local r = table.remove(queue, 1)
  if r then F.Party(r) end
end
function F.Party(r)
  -- (not in the middle of a fight: right after it)
  if A.InCombat() or party and party:IsShown() then queue[#queue + 1] = r return end
  if not party then buildParty() end
  local f = party
  local hands, maker, more = F.Hands(r)
  halt("party")
  f.held = false
  f.icon:SetTexture(select(3, D.Item(r.item)) or "Interface\\Icons\\INV_Misc_QuestionMark")
  f.title:SetText("Your order is here")
  local by = maker and maker ~= A.me and (r.fetch and ", sent by %s" or ", made by %s"):format(S.Name(maker)) or ""
  local function counted(n) f.what:SetText(("%d x %s%s%s"):format(n, D.Link(r.item), r.more and (" and %d more"):format(r.more) or "", by)) end
  -- the line of them
  local w = min(330, (#hands - 1) * 100)
  local l = T.c.line
  f.track:SetColorTexture(l[1], l[2], l[3], 1)
  f.track:ClearAllPoints(); f.track:SetPoint("TOP", f, "TOP", 0, -186); f.track:SetWidth(max(1, w)); f.track:SetShown(#hands > 1)
  f.fill:ClearAllPoints(); f.fill:SetPoint("LEFT", f.track, "LEFT"); f.fill:SetWidth(1); f.fill:SetShown(#hands > 1)
  for i, b in ipairs(f.node) do
    local id = #hands > 1 and hands[i]
    b:SetShown(id and true or false)
    if id then
      b:Set(id, false); b:Big(1)
      if i == 1 and more > 0 then b.name:SetText(("%s and %d more"):format(S.Name(id, true), more)) end
      b:ClearAllPoints()
      b:SetPoint("CENTER", f, "TOP", -w / 2 + w * (i - 1) / (#hands - 1), -188)
    end
  end
  f.title:SetAlpha(0); f.what:SetAlpha(0); f.icon:SetAlpha(0); f.black:SetAlpha(0); f.rays:SetAlpha(0)
  f:SetAlpha(1)
  f:Show()
  counted(0)
  -- the letter comes in, opens, and it rises out of it
  local function letter(y, a)
    for _, t in ipairs({ f.back, f.front }) do t:SetSize(104, 104); t:ClearAllPoints(); t:SetPoint("CENTER", f, "TOP", 0, -52 + y); t:SetAlpha(a) end
  end
  letter(70, 0)
  move("partya", 0, 0.45, function(p) letter(70 * (1 - jump(p)), min(1, p * 3)) end)
  move("partyb", 0.5, 0.6, function(p)
    local e, k = jump(p), min(1, p * 4)
    f.icon:SetSize(20 + 40 * e, 20 + 40 * e)
    f.icon:ClearAllPoints(); f.icon:SetPoint("CENTER", f, "TOP", 0, -84 + 22 * e)
    f.icon:SetAlpha(k); f.black:SetAlpha(k)
    f.rays:SetAlpha(0.75 * p)
  end)
  loop("rays", function(t) f.rays:SetRotation(t * 0.35) end)
  move("partyc", 0.95, 0.3, function(p) f.title:SetAlpha(p); f.what:SetAlpha(p); letter(-26 * p, 1 - p) end)
  move("partyd", 0.95, min(1.2, 0.3 + r.n * 0.08), function(p) counted(max(1, floor(r.n * p + 0.5))) end)
  if #hands > 1 then
    local long = 0.45 * (#hands - 1)
    move("partye", 1.3, long, function(p) f.fill:SetWidth(max(1, w * p)) end)
    for i = 1, #hands do pop("partyn" .. i, f.node[i], 1.3 + long * (i - 1) / (#hands - 1)) end
  end
  local left = 9
  local was = 0
  loop("party", function(t)
    if not f.held then left = left - (t - was) end
    was = t
    if left <= 0 then F.EndParty() end
  end)
end
A:On("AO_DONE", function(r)
  if not F.On() then return end
  -- (first what's flying to the bags just now)
  local rest = taking and max(0, taking.clock - (GetTime() - taking.t0)) + 0.4 or 0.1
  A.After(rest, function() if F.On() then F.Party(r) end end)
end)
local function putAway()
  halt("party"); loop("rays"); loop("party")
  if party then party:Hide(); party:SetAlpha(1) end
end
A:On("PLAYER_REGEN_DISABLED", putAway)
A:On("PLAYER_REGEN_ENABLED", function() A.After(1.5, function() if not (party and party:IsShown()) then F.Next() end end) end)
-- all of it off
function F.Stop() stopAll(); putAway(); queue = {} end
-- (nothing of ours stays over a mail window that's gone)
function F.Gone()
  rim(false); loop("guard")
  -- (the mailbox closed on a letter that's still flying: that one lands, the rest is put back)
  if scene and scene.off and moves.envfly then
    local s = scene
    s.close, s.more = nil, true
    for f in pairs(veils) do unveil(f) end
  else
    local left = scene and scene.sent and not scene.off
    clearScene()
    if left and F.road then F.LineOnly() end
  end
  if sheet and sheet:IsShown() then halt("sheet"); loop("shine"); land(); sheet:Hide() end
end
A:On("MAIL_CLOSED", F.Gone)
A:Command("animation", "show the animation of a finished order", function()
  local r
  for _, q in ipairs(A.Plan.ById(A.db.reqs)) do if q.to == A.me then r = q end end
  if r then F.Party(r) else A:Print("no order for this character yet: it shows one of those.") end
end)
