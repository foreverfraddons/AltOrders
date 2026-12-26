-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- The profession window beside an open mailbox (the author, 2026-12-25, with a picture): it stands under the small panel, both of them go where the
-- mail window goes, never the other way round. Its own place, and what MoveAny or EllesmereUI remember of it, isn't touched: they listen to
-- SetPoint on the window itself, this goes past them, and it's back where it was once the mailbox closes.
local A = AltOrders
local P = {}
A.Profs = P
local max, min, abs = math.max, math.min, math.abs
local GAP, LEAST, SIDE, LONG = 38, 8, 12, 0.5  -- (38: room for what Questicus hangs over it)
local raw = CreateFrame("Frame")
local st                                 -- { f, was = its points before, from, t, x, y, right = no room under the panel, loose, home }
local mail                               -- { x, y, k }: where the mail window stands, its scale
local opened, hold, wide                 -- the profession window was open a moment ago; until when the mail window is held in its place; its width

local function scale(f) return (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1) end
local function corner(f)
  local l, t = f:GetLeft(), f:GetTop()
  if type(l) ~= "number" or type(t) ~= "number" or A.Secret(l) then return end
  local k = scale(f)
  return l * k, t * k
end
local function put(f, x, y)
  local k = scale(f)
  raw.ClearAllPoints(f)
  raw.SetPoint(f, "TOPLEFT", UIParent, "BOTTOMLEFT", x / k, y / k)
end
local function hands() return IsMouseButtonDown and (IsMouseButtonDown("LeftButton") or IsMouseButtonDown("RightButton")) or false end
local function free(f) return not (A.InCombat() and f.IsProtected and f:IsProtected()) end
-- where it belongs: under the panel; no room for that: beside it; without the panel beside the mail window. Never over the mail window, and
-- always on the screen: nil when there's no such place
local function place(f, m)
  local k = scale(f)
  local w, h = f:GetWidth() * k, f:GetHeight() * k
  local near, far = A.Edges(m, { "OpenMailFrame", "EllesmereUIMailAltList" })
  local ml, mt = corner(m)
  if not far or not mt then return end
  local W, H, mk = UIParent:GetWidth(), UIParent:GetHeight(), scale(m)
  local mr, mb = ml + m:GetWidth() * mk, mt - m:GetHeight() * mk - 36
  local function fits(x, y)
    if x < -1 or x + w > W + 1 then return end
    y = max(min(h, H), min(H, y))
    if x < mr and x + w > ml and y > mb and y - h < mt then return end
    return x, y
  end
  local p = _G.AltOrdersPanel
  if p and p:IsShown() and A.Panel.Docked() then
    local l, t = corner(p)
    if l then
      local pk = scale(p)
      local pw = p:GetWidth() * pk
      local under = t - p:GetHeight() * pk
      local room = under - LEAST - h >= 0
      if st.right and under - GAP - h >= 0 then st.right = false end
      local y = max(min(under - LEAST, h), under - GAP)
      -- (the panel can stand on the mail window's left as well: then it hangs from its right edge)
      local left = l < ml
      local ux = left and l + pw - w or l
      local sx = left and l - SIDE - w or l + pw + SIDE
      local a, b = fits(ux, y)
      local c, d = fits(sx, t)
      if a and (room and not st.right or not c) then st.right = false; return a, b end
      if c then st.right = true; return c, d end
      if a then return a, b end
    end
  end
  local a, b = fits(far + SIDE, mt)
  if a then return a, b end
  return fits(near - SIDE - w, mt)
end
local function back()
  local f, was = st.f, st.was
  -- (in a fight it may not be touched: afterwards)
  if f and not free(f) then return end
  st = nil
  if not f then return end
  raw.ClearAllPoints(f)
  for _, p in ipairs(was) do raw.SetPoint(f, p[1], p[2], p[3], p[4], p[5]) end
end
-- does AltOrders have anything to do with this visit
local function ours()
  if A.Panel.Docked() then return true end
  for _, e in ipairs(A.Steps.Build()) do if e.here and (e.key == "send" or e.key == "collect" or e.key == "inbox" or e.key == "craft") then return true end end
  return false
end
local function follow_(t)
  local f, m = _G.ProfessionsFrame, _G.MailFrame
  local open = f and f:IsShown() and not (f.IsForbidden and f:IsForbidden())
  local at = A.Scan.atMail and m and m:IsShown()
  if not st then
    if not at then A.Fx.Loop("profs"); mail, hold = nil, nil return end
    if not open then P.asked = nil return end
    -- (once each time it opens; the step to craft may be why it did)
    if P.asked then return end
    P.asked = true
    if not free(f) or f:GetNumPoints() == 0 or not ours() then hold = nil return end
    st = { f = f, was = {} }
    for i = 1, f:GetNumPoints() do st.was[i] = { f:GetPoint(i) } end
    A.Panel.Refresh()
    if A.Fx.On() then st.from = { corner(f) }; st.t = t end
  end
  if not open then P.asked = nil; if st.loose then st = nil else back() end return end
  if not free(f) then return end
  if st.loose then if not at then st = nil end return end
  -- (dragged by you: it's yours for this visit; moved by anything else: put back)
  if st.x and not st.t then
    local x, y = corner(f)
    if x and (abs(x - st.x) > 2 or abs(y - st.y) > 2) then
      if hands() then st.loose = true return end
      st.x = nil
    end
  end
  local x, y
  if not at then
    if not st.home then
      st.home = st.rest
      if not (A.Fx.On() and st.home) then back() return end
      st.from = { corner(f) }; st.t = t
    end
    x, y = st.home[1], st.home[2]
  else
    if st.home then st.home = nil; st.from = { corner(f) }; st.t = t end
    x, y = place(f, m)
    -- (nowhere to put it: in its own place, then)
    if not x then back() return end
    if not st.rest then st.rest = { corner(f) } end
  end
  if st.t then
    local p = min(1, (t - st.t) / LONG)
    if st.from[1] and p < 1 then
      local e = A.Fx.Ease(p)
      put(f, st.from[1] + (x - st.from[1]) * e, st.from[2] + (y - st.from[2]) * e)
      return
    end
    st.t = nil
    if st.home then back() return end
  end
  -- (the panel under which it hangs grows and shrinks: softly)
  if st.x and A.Fx.On() and x == st.gx then
    local d = y - st.y
    if abs(d) > 0.5 then y = st.y + d * min(1, (t - (st.last or t)) * 9) end
  end
  st.last, st.gx = t, x
  if x ~= st.x or y ~= st.y then st.x, st.y = x, y; put(f, x, y) end
end
-- the mail window: the game makes room for a second one by pushing the first aside, just when that opens (or gets wider). It's put back
-- then, and only then: at any other time wherever it goes is right, by your hand or another addon's
local function keep(t)
  local f, m = _G.ProfessionsFrame, _G.MailFrame
  if not (A.Scan.atMail and m and m:IsShown()) then mail, hold = nil, nil return end
  local open = f and f:IsShown() or false
  local w = open and f:GetWidth() or nil
  if open and (not opened or wide and abs(w - wide) > 1) then hold = t + 0.4 end
  opened, wide = open, w
  local x, y = corner(m)
  if not x then return end
  local k = scale(m)
  if mail and open and hold and t < hold and not hands() and abs(k - mail.k) < 0.001 and free(m) and (st and not st.loose or not P.asked and ours()) then
    if abs(x - mail.x) > 2 or abs(y - mail.y) > 2 then put(m, mail.x, mail.y) end
    return
  end
  if hands() then hold = nil end
  mail = { x = x, y = y, k = k }
end
local function follow(t) keep(t); follow_(t) end
A:On("MAIL_SHOW", function() mail, hold = nil, nil; opened = _G.ProfessionsFrame and ProfessionsFrame:IsShown() or false; P.asked = nil; A.Fx.Loop("profs", follow) end)
function P.With() return st ~= nil and not st.loose and not st.home end
