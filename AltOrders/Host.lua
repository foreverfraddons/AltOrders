-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- The minimap button, and AltOrders' place in Command Center when that's installed (a gold glyph there, its own picture here).
local A = AltOrders
local W = A.Window
local H = {}
A.Host = H
local btn

local function place()
  local a = math.rad(A.db.minimap.angle or 160)
  local CC, x, y = _G.CommandCenter, nil, nil
  if CC and CC.MinimapEdge then x, y = CC.MinimapEdge(A.db.minimap.angle or 160, 10) end
  if not x then
    local c, s, r = math.cos(a), math.sin(a), (Minimap:GetWidth() or 140) / 2 + 10
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then local m = math.max(math.abs(c), math.abs(s)); c, s = c / m, s / m end
    x, y = c * r, s * r
  end
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", x, y)
end
local function drag()
  local mx, my = Minimap:GetCenter()
  local cx, cy = GetCursorPosition()
  local s = Minimap:GetEffectiveScale()
  A.db.minimap.angle = math.deg((math.atan2 or math.atan)(cy / s - my, cx / s - mx)) % 360
  place()
end
local function build()
  btn = CreateFrame("Button", "AltOrdersMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM"); btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(A.MEDIA .. "icon")
  if loaded and loaded("EllesmereUIMinimap") then
    -- (EllesmereUI's minimap: a flat dark square, as Questicus' button there)
    btn:SetSize(24, 24)
    local bg = btn:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.8)
    icon:SetPoint("TOPLEFT", 3, -3); icon:SetPoint("BOTTOMRIGHT", -3, 3)
  else
    btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    icon:SetSize(20, 20); icon:SetPoint("CENTER", 0, 1)
    local ring = btn:CreateTexture(nil, "OVERLAY")
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetSize(53, 53); ring:SetPoint("TOPLEFT")
  end
  btn:SetScript("OnClick", function(_, b) if b == "RightButton" then W.Show("new") else W.Toggle() end end)
  btn:SetScript("OnDragStart", function(s) s:SetScript("OnUpdate", drag) end)
  btn:SetScript("OnDragStop", function(s) s:SetScript("OnUpdate", nil) end)
  btn:SetScript("OnEnter", function(s)
    GameTooltip:SetOwner(s, "ANCHOR_LEFT")
    GameTooltip:AddLine("AltOrders", 1, 1, 1)
    for _, e in ipairs(A.Steps.Build()) do GameTooltip:AddLine(e.title, 0.9, 0.8, 0.6) end
    GameTooltip:AddLine("Left-click: your orders", 0.8, 0.8, 0.8)
    GameTooltip:AddLine("Right-click: order something", 0.8, 0.8, 0.8)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
  local CC = _G.CommandCenter
  if CC and CC.OnMinimapChange then pcall(CC.OnMinimapChange, CC, place) end
end
function H.Minimap()
  if not A.db.opt.minimap then if btn then btn:Hide() end return end
  if not btn then build() end
  place()
  btn:Show()
end
A:Command("minimap", "the minimap button on / off", function() A.db.opt.minimap = not A.db.opt.minimap; H.Minimap() end)

local tool
local function register()
  local CC = _G.CommandCenter
  if tool or not (type(CC) == "table" and CC.RegisterTool) then return end
  local ok, v = pcall(CC.RegisterTool, CC, {
    label = "AltOrders", desc = "Work orders between your own characters: who crafts, farms and mails what",
    icon = A.MEDIA .. "i_altorders", tint = true, window = "AltOrdersWindow",
    available = function() return true end,
    isOn = function() return W.Shown() end,
    set = function(on) if on then W.Show() else W.Hide() end end,
  })
  tool = ok and v and true or nil
end
A:On("PLAYER_LOGIN", function() register(); H.Minimap() end)
