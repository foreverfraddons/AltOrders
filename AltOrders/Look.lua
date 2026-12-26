-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- Which colours and font: Questicus' own when it's installed; else EllesmereUI's, when that is; else the same theme with its built-in
-- colours. (Theme.lua asks here, under the names it knows from Questicus.)
local A = AltOrders
local EM = {}
A.Ellesmere = EM
local function theirs() local q = _G.Questicus; return type(q) == "table" and type(q.Ellesmere) == "table" and q.Ellesmere or nil end
local function get(name)
  local ok, fn = pcall(function() return EM.skin[name] end)
  if not ok or type(fn) ~= "function" then return end
  local ok2, a, b, c, d = pcall(fn)
  if ok2 then return a, b, c, d end
end
function EM.Look()
  local q = theirs()
  if q and q.Look then local ok, v = pcall(q.Look); return ok and v and true or false end
  return EM.skin ~= nil
end
function EM.Font()
  local q = theirs()
  if q and q.Font then local ok, v = pcall(q.Font); if ok then return v end end
  local p = EM.skin and get("GetFont")
  return type(p) == "string" and p ~= "" and p or nil
end
function EM.Colors()
  local q = theirs()
  if q and q.Colors then local ok, v = pcall(q.Colors); if ok and type(v) == "table" then return v end end
  local r, g, b = get("GetAccentColor")
  if type(r) ~= "number" then r, g, b = 12 / 255, 210 / 255, 157 / 255 end
  local pr, pg, pb, pa = get("GetPanelColor")
  if type(pr) ~= "number" then pr, pg, pb, pa = 0.08, 0.08, 0.08, 0.92 end
  local function k(f) return { math.min(1, pr * f), math.min(1, pg * f), math.min(1, pb * f) } end
  local bg2 = k(1.4); bg2[4] = 0.95
  return { bg = { pr, pg, pb, math.max(0.8, pa or 0.92) }, bg2 = bg2, line = { 0.2, 0.2, 0.2, 1 }, accent = { r, g, b },
    gold = { 1, 0.91, 0.471 }, text = { 1, 1, 1 }, dim = { 0.6, 0.6, 0.6 }, good = { 0.251, 1, 0.349 }, head1 = k(0.6), head2 = k(0.5) }
end
local function again() A.After(0, function() if A.T then A.T.Apply(); A:Send("AO_CHANGED") end end) end
A:On("PLAYER_LOGIN", function()
  local q = _G.Questicus
  if theirs() then
    -- (its look changes: ours with it)
    if q.On then pcall(q.On, q, "QC_LOOK", again) end
  else
    local e = _G.EllesmereUI
    if type(e) == "table" and e.RegisterSkin then
      pcall(e.RegisterSkin, "AltOrders", function(s)
        EM.skin = s
        if s.OnLooksChanged then pcall(s.OnLooksChanged, again) end
        again()
      end)
    end
  end
  again()
  A.After(2, again)
end)
