-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- At a vendor who has something an order here needs (the author, 2026-12-25: "move to the page in the vendor the item is on and highlight the
-- item with a glow and a tooltip that says buy 3 of these and a button on the tooltip that automatically buys 3").
-- The glow finds the item's button by the number the game gives it, so it also works in EllesmereUI's vendor lists; where the button can't be
-- seen (another page of such a list, scrolled away) the tooltip stands beside the vendor's window instead. It buys on your click only.
local A = AltOrders
local T, D, S, X, M = A.T, A.Data, A.Scan, A.Steps, A.Post
local V = {}
A.Vendor = V
local max, ceil, floor, sin = math.max, math.ceil, math.floor, math.sin
local GOLD = { 0.94, 0.75, 0.38 }
-- what to buy here: { { item, all, need, n, slot, cost, lot } } (all = as the orders have it, need = without what was bought just now)
local list
-- its page may be turned to: just after the vendor opened, or our button bought something: { t, not = that one }. Never at another time:
-- a page that turns under your mouse sells you the wrong thing
local may
local lock = 0                           -- the button changed to another item: not yet (a quick click was meant for the one before)
local shut, glow, tip, watch, was

-- what the orders on this character still need and this vendor has
function V.List()
  local want, by, out, got = {}, {}, {}, {}
  if not S.atVendor then return out end
  for _, e in ipairs(X.Build()) do
    if (e.key == "vendor" or e.key == "shop") and e.list then
      for _, w in ipairs(e.list) do
        if not by[w.item] then by[w.item] = { item = w.item, n = 0 }; want[#want + 1] = by[w.item] end
        by[w.item].n = by[w.item].n + w.n
      end
    end
  end
  if #want == 0 then return out end
  for _, o in ipairs((M.Offer(want))) do
    local e = got[o.item]
    if not e then e = { item = o.item, all = by[o.item].n, need = o.need, n = 0, slot = o.slot, cost = 0, lot = o.lot }; got[o.item] = e; out[#out + 1] = e end
    e.n, e.cost = e.n + o.n, e.cost + o.cost
  end
  -- (as they stand in the vendor's list: one page after the other)
  table.sort(out, function(a, b) return a.slot < b.slot end)
  return out
end
-- which orders it's for
local function purpose(item)
  local t, seen = {}, {}
  for _, o in ipairs(A.Plan.ById(A.db.orders, function(o) return o.who == A.me and not o.done end)) do
    for _, l in ipairs((A.Plan.view[o.id] or {}).lines or {}) do
      if l.item == item and l.short > 0 and not seen[o.id] then seen[o.id] = true; t[#t + 1] = ("%d x %s"):format(o.n, D.Link(o.item)) end
    end
  end
  return #t > 1 and ("for %s and %d more"):format(t[1], #t - 1) or t[1] and "for " .. t[1] or "for your orders"
end

local function open() local f = _G.MerchantFrame; return f and f.IsVisible and f:IsVisible() and f end
-- the vendor's own pages: the one it's on
local function turn(slot)
  local f = open()
  if not f or (f.selectedTab or 1) ~= 1 or type(f.page) ~= "number" or type(MerchantFrame_Update) ~= "function" then return end
  -- (with a gamepad the window belongs to the game's own controls)
  if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return end
  local page = ceil(slot / (MERCHANT_ITEMS_PER_PAGE or 10))
  if f.page == page then return end
  f.page = page
  pcall(MerchantFrame_Update)
end
-- the item's place in the window, when it can be seen: its tile, the button in it
local NAMES = { "MerchantItem", "EUI_MerchantPage", "EUI_MerchantItem" }
local function tile(e)
  local f = open()
  if not f or (f.selectedTab or 1) ~= 1 then return end
  local l, b, w, h = f:GetRect()
  for _, n in ipairs(NAMES) do
    for i = 1, 200 do
      local t = _G[n .. i]
      if not t then break end
      local k = t.ItemButton or _G[n .. i .. "ItemButton"]
      if k and k:IsVisible() and k:GetID() == e.slot and GetMerchantItemID(e.slot) == e.item then
        -- (in a list that scrolls: inside the window)
        local x, y = k:GetCenter()
        if not x or not l then return end
        local q = (k:GetEffectiveScale() or 1) / (f:GetEffectiveScale() or 1)
        x, y = x * q, y * q
        if x > l and x < l + w and y > b + 20 and y < b + h - 20 then return t, k end
        return
      end
    end
  end
end

local function buy()
  local e = tip and tip.e
  if not e or GetTime() < lock then return end
  lock = GetTime() + 0.7
  may = { t = GetTime(), old = e.item }
  M.Buy({ { item = e.item, n = e.all } })
end
local function build()
  glow = CreateFrame("Frame", nil, UIParent)
  glow:EnableMouse(false)
  glow.halo = glow:CreateTexture(nil, "BACKGROUND")
  glow.halo:SetTexture(A.MEDIA .. "glow")
  glow.halo:SetPoint("TOPLEFT", -12, 12); glow.halo:SetPoint("BOTTOMRIGHT", 12, -12)
  glow.halo:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.55)
  glow.line = {}
  for i = 1, 4 do glow.line[i] = glow:CreateTexture(nil, "OVERLAY"); glow.line[i]:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end
  glow.line[1]:SetPoint("TOPLEFT"); glow.line[1]:SetPoint("TOPRIGHT"); glow.line[1]:SetHeight(2)
  glow.line[2]:SetPoint("BOTTOMLEFT"); glow.line[2]:SetPoint("BOTTOMRIGHT"); glow.line[2]:SetHeight(2)
  glow.line[3]:SetPoint("TOPLEFT"); glow.line[3]:SetPoint("BOTTOMLEFT"); glow.line[3]:SetWidth(2)
  glow.line[4]:SetPoint("TOPRIGHT"); glow.line[4]:SetPoint("BOTTOMRIGHT"); glow.line[4]:SetWidth(2)
  glow:Hide()
  tip = CreateFrame("Frame", "AltOrdersVendorTip", UIParent)
  tip:SetSize(236, 112)
  tip:SetFrameStrata("DIALOG")
  tip:SetClampedToScreen(true)
  tip:EnableMouse(true)
  T.RFill(tip, { T.c.bg[1], T.c.bg[2], T.c.bg[3], 0.98 }, 6)
  T.Border(tip, T.c.accent, 6)
  tip.icon = tip:CreateTexture(nil, "ARTWORK"); tip.icon:SetSize(30, 30); tip.icon:SetPoint("TOPLEFT", 10, -10)
  tip.title = T.Text(tip, 14, T.c.accent); tip.title:SetPoint("TOPLEFT", 48, -9); tip.title:SetPoint("RIGHT", -24, 0); tip.title:SetWordWrap(false)
  tip.what = T.Text(tip, 12, T.c.text); tip.what:SetPoint("TOPLEFT", 48, -27); tip.what:SetPoint("RIGHT", -10, 0); tip.what:SetWordWrap(false)
  tip.why = T.Text(tip, 11, T.c.dim); tip.why:SetPoint("TOPLEFT", 10, -47); tip.why:SetWidth(216)
  tip.go = T.Button(tip, "Buy", 216, 26); tip.go:SetPoint("BOTTOM", 0, 10)
  tip.go:SetScript("OnClick", buy)
  tip.x = T.Button(tip, "x", 16, 16); tip.x:SetPoint("TOPRIGHT", -5, -5)
  tip.x:SetScript("OnClick", function() shut = true; V.Draw() end)
  tip:Hide()
end
local function fill(e, seen)
  tip.e = e
  tip.icon:SetTexture(select(3, D.Item(e.item)) or "Interface\\Icons\\INV_Misc_QuestionMark")
  tip.title:SetText(("Buy %d of these"):format(e.n))
  tip.what:SetText(D.Link(e.item))
  local why = purpose(e.item)
  if e.n < e.need then why = ("You need %d, the vendor only has %d now, %s."):format(e.need, e.n, why)
  elseif e.lot > 1 and e.n > e.need then why = ("Sold %d at a time: you need %d, %s."):format(e.lot, e.need, why)
  else why = why:gsub("^f", "F") .. "." end
  if not seen then why = why .. " It's on another page of the vendor's list." end
  if #list > 1 then why = why .. (" Then %d more here."):format(#list - 1) end
  tip.why:SetText(why)
  local poor = e.cost > (GetMoney() or 0)
  tip.go.label:SetText(poor and ("Costs %s: not enough money"):format(A.Money(e.cost)) or ("Buy %d  -  %s"):format(e.n, A.Money(e.cost)))
  tip.go:SetEnabled(not poor and GetTime() >= lock)
  tip.go:SetAlpha(poor and 0.6 or 1)
  tip:SetHeight(47 + max(13, tip.why:GetStringHeight() or 13) + 10 + 26 + 10)
end
-- beside the window, as high as the item; where there's no room, on the window's left; else under (or over) the item
local function put(t, far)
  local f = open()
  if not f then return end
  tip:ClearAllPoints()
  local u = UIParent
  local at = t or f
  local l, b, _, h = at:GetRect()
  if not (l and far) then tip:SetPoint("TOPLEFT", f, "TOPRIGHT", 8, -60) return end
  local k = (at:GetEffectiveScale() or 1) / (u:GetEffectiveScale() or 1)
  local y = t and (b + h / 2) * k or (b + h) * k - 60 - tip:GetHeight() / 2
  local room = tip:GetWidth() + 14
  local left = (f:GetLeft() or 0) * (f:GetEffectiveScale() or 1) / (u:GetEffectiveScale() or 1)
  if far + room <= (u:GetWidth() or 0) then tip:SetPoint("LEFT", u, "BOTTOMLEFT", far + 8, y)
  elseif left - room >= 0 then tip:SetPoint("RIGHT", u, "BOTTOMLEFT", left - 8, y)
  elseif b * k - tip:GetHeight() - 8 > 0 then tip:SetPoint("TOPLEFT", at, "BOTTOMLEFT", 0, -8)
  else tip:SetPoint("BOTTOMLEFT", at, "TOPLEFT", 0, 8) end
end
function V.Draw()
  if shut or not list or #list == 0 or not open() or (open().selectedTab or 1) ~= 1 or A.db.opt.vendor == false then
    was = nil
    if glow then glow:Hide(); tip:Hide() end
    return
  end
  if not glow then build() end
  -- the one you can see comes first; of several the one furthest up
  local e, t, k
  for _, x in ipairs(list) do t, k = tile(x); if t then e = x break end end
  e = e or list[1]
  -- (the window moved, or something opened beside it: the tooltip goes along)
  local _, far = A.Edges(open(), { "KeepOrTossMakeRoom" })
  local y = (t or open()):GetTop()
  if tip:IsShown() and tip.e and tip.e.item ~= e.item then lock = max(lock, GetTime() + 0.7) end
  local key = (GetTime() < lock and "-" or "") .. A.Over(k or open()) .. ":" .. e.item .. ":" .. e.n .. ":" .. e.need .. ":" .. #list .. ":" .. (t and tostring(t) or "-") .. ":" .. (e.cost > (GetMoney() or 0) and "p" or "") .. ":" .. floor((far or 0) + 0.5) .. ":" .. floor((y or 0) + 0.5)
  if key ~= was then
    was = key
    fill(e, t ~= nil)
    put(t, far)
    tip:Show()
    if t then
      glow:ClearAllPoints()
      glow:SetPoint("TOPLEFT", t, "TOPLEFT", -3, 3); glow:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", 3, -3)
      glow:SetFrameStrata(A.Over(k)); glow:SetFrameLevel(10)
      glow:Show()
    else glow:Hide() end
  end
end
-- what to buy, worked out again
function V.Refresh()
  if not S.atVendor or not S.ready then list = nil; V.Draw() return end
  list = V.List()
  was = nil
  local e = list[1]
  local f = open()
  -- (the buyback page isn't the time for it; nor is a purchase you're just splitting)
  if may and f and (f.selectedTab or 1) ~= 1 then may.t = GetTime() end
  if may and GetTime() - may.t > 4 then may = nil end
  local split = _G.StackSplitFrame
  if e and may and e.item ~= may.old and not shut and A.db.opt.vendor ~= false and f and (f.selectedTab or 1) == 1 and not (split and split:IsShown()) then
    may = nil
    -- (another one of them on this page already: that one's glowing)
    local here
    for _, x in ipairs(list) do if tile(x) then here = true end end
    if not here then turn(e.slot) end
  end
  V.Draw()
end
local function start()
  shut, lock, may = nil, 0, { t = GetTime() }
  if not watch then
    watch = CreateFrame("Frame")
    local t, all = 0, 0
    -- (pages turned, lists scrolled or sorted: nobody tells, so it looks, five times a second while a vendor is open)
    watch:SetScript("OnUpdate", function(_, dt)
      t, all = t + dt, all + dt
      if glow and glow:IsShown() then glow:SetAlpha(0.65 + 0.35 * sin(all * 4)) end
      if t > 0.2 then t = 0; V.Draw() end
    end)
  end
  watch:Show()
  A.After(0.1, V.Refresh)
end
A:On("MERCHANT_SHOW", start)
A:On("MERCHANT_CLOSED", function() if watch then watch:Hide() end list = nil; V.Draw() end)
local function soon() if S.atVendor then A.Throttle("vendortip", 0.15, V.Refresh) end end
A:On("MERCHANT_UPDATE", soon)
A:On("MERCHANT_FILTER_ITEM_UPDATE", soon)
A:On("AO_CHANGED", soon)
A:On("PLAYER_MONEY", soon)
function V.Glows() return glow ~= nil and glow:IsShown() end
