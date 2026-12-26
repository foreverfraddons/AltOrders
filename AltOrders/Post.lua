-- Copyright (c) 2026 Fatedfr. All rights reserved. See LICENSE.txt: no copying or reuse without permission.
-- Moving things: letters between your characters (parcels), out of the bank, from a vendor, onto a shopping or farm list.
--   parcel { id, from, to, items = { { o = order, item, n } }, t, st = "sent" (on its way) / "seen" (in the mailbox) / "taken" / "back" }
-- Its number stands in the letter's subject, so it's recognised at the other end whoever opens it.
-- Every step is started by your click; nothing is mailed or bought by itself.
local A = AltOrders
local D, S = A.Data, A.Scan
local M = {}
A.Post = M
local floor, ceil, max, min = math.floor, math.ceil, math.max, math.min
local MOST = 12                          -- things in one letter

-- one job at a time: fn every so often, until it says it's done
local job
local function stop(why)
  local j = job
  job = nil
  if j and j.over then j.over() end
  if j and why then A:Print(why) end
  A:Send("AO_CHANGED")
end
-- over: called when it ends, however it ends
local function start(name, every, fn, over)
  local j = { name = name, n = 0, over = over }
  job = j
  local function tick()
    if job ~= j then return end
    j.n = j.n + 1
    local ok, done, why = pcall(fn, j)
    if not ok then if geterrorhandler then geterrorhandler()(done) end stop() return end
    if done then stop(why) return end
    if j.n > 200 then stop("that took too long, please try again.") return end
    A.After(every, tick)
  end
  tick()
  A:Send("AO_CHANGED")
end
function M.Busy() return job and job.name end

-- the first empty place in a plain bag
local function empty(skip)
  for _, b in ipairs({ 0, 1, 2, 3, 4 }) do
    local _, family = nil, 0
    if C_Container.GetContainerNumFreeSlots then _, family = C_Container.GetContainerNumFreeSlots(b) end
    if (family or 0) == 0 then
      for s = 1, C_Container.GetContainerNumSlots(b) or 0 do
        if not C_Container.GetContainerItemInfo(b, s) and not (skip and skip[b * 100 + s]) then return b, s end
      end
    end
  end
end
local function bagCount(item, free)
  local n = 0
  S.Each(S.Bags(), function(_, _, i) if i.itemID == item and not (free and i.isBound) then n = n + (i.stackCount or 1) end end)
  return n
end

-- ------------------------------------------------------------------ a letter
-- packed = { to, items = { { o, item, n } }, more = not all of it fitted } lies in the send window until you send it
local packed
function M.Packed() return packed end
-- (just sent: what's still to send is only known once the plan has been worked out again)
local gone = {}
function M.Gone(to) local g = gone[to]; return g ~= nil and g.view == A.Plan.view and GetTime() - g.t < 6 end
-- (the game takes things for a letter while its send page is up)
-- (back to how the mail window itself has it: its own send page may be the one that's open)
local function page(on)
  if not on and SendMailFrame and SendMailFrame:IsVisible() then on = true end
  if SetSendMailShowing then pcall(SetSendMailShowing, on) end
end
-- everything out of the letter
local function clear()
  if ClearSendMail then ClearSendMail() return end
  for i = 1, MOST do if HasSendMailItem(i) then ClickSendMailItemButton(i, true) end end
end
-- are you writing one yourself? (packing would take its things out, sending empties the page)
local function drafting()
  for i = 1, MOST do if HasSendMailItem(i) then return true end end
  for _, n in ipairs({ "SendMailNameEditBox", "SendMailSubjectEditBox", "SendMailBodyEditBox" }) do
    local e = _G[n]
    local t = e and e.GetText and e:GetText()
    if type(t) == "string" and not A.Secret(t) and t:find("%S") then return true end
  end
  return MoneyInputFrame_GetCopper and SendMailMoney and (MoneyInputFrame_GetCopper(SendMailMoney) or 0) > 0 or false
end
-- the game's own send page (the author, 2026-12-25: "it is also not switching to the send mail tab and showing me it populating the boxes"):
-- it's turned to while a letter is packed, To and Subject get filled in, and it goes back to the inbox when there's nothing more to send
local turned                             -- it was us who turned to it
local typed = {}                         -- [edit box] = what we wrote there
local BOX = { "SendMailNameEditBox", "SendMailSubjectEditBox" }
-- (the keyboard stays yours: the game puts the cursor in there after a letter)
local function calm() for _, n in ipairs(BOX) do local e = _G[n]; if e and e.HasFocus and e:HasFocus() then e:ClearFocus() end end end
local function sendPage()
  local f, tab = _G.MailFrame, _G.MailFrameTab2
  if not (f and f:IsVisible() and SendMailFrame and tab and tab:IsShown()) or type(MailFrameTab_OnClick) ~= "function" then return end
  -- (an answer to a letter was being written there: ours isn't one)
  if SendMailFrame:IsVisible() and SendMailFrame.sendMode == "reply" then pcall(MailFrameTab_OnClick, nil, 2); calm() return end
  if SendMailFrame:IsVisible() or (InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()) then return end
  turned = true
  pcall(MailFrameTab_OnClick, nil, 2)
  calm()
end
local function write(name, subject)
  for i, t in ipairs({ name or "", subject }) do
    local e = _G[BOX[i]]
    if e and e.SetText then typed[BOX[i]] = t; e:SetText(t); if e.SetCursorPosition then e:SetCursorPosition(0) end end
  end
end
local function wipe()
  -- (also where you changed them: they stood there for our letter)
  for n in pairs(typed) do local e = _G[n]; if e then e:SetText("") end end
  typed = {}
end
local function busy()
  if CursorHasItem and CursorHasItem() then return true end
  for _, n in ipairs({ "SendMailNameEditBox", "SendMailSubjectEditBox", "SendMailBodyEditBox", "SendMailMoneyGold", "SendMailMoneySilver", "SendMailMoneyCopper" }) do
    local e = _G[n]
    if e and e.HasFocus and e:HasFocus() then return true end
  end
end
-- how many letters are ready to go from this character, the packed one included; also when no mailbox is open yet
function M.Waiting()
  local n, packedFor = 0, packed and packed.to
  for _, e in ipairs(A.Steps.Build()) do
    if e.key == "send" and not e.off and not M.Gone(e.to) then n = n + 1; if e.to == packedFor then n = n + (packed.more and 1 or 0); packedFor = nil end end
  end
  return n + (packedFor and 1 or 0)
end
-- how many orders that is
function M.Finished()
  local seen, n = {}, 0
  for _, e in ipairs(A.Steps.Build()) do
    if e.key == "send" and not M.Gone(e.to) then
      for _, o in ipairs(e.orders or {}) do local r = A.db.reqs[o.req]
        local k = r and A.Plan.Key(r) or o.req
        if not seen[k] then seen[k] = true; n = n + 1 end
      end
    end
  end
  return n
end
local function letters(n) return n == 1 and "1 letter" or n .. " letters" end
local chain                              -- "Send all finished orders": { of, done, view, t }
function M.Chain() return chain end
-- the inbox, at once (the window can't be seen just now), when it was us who turned away from it
function M.ToInbox()
  if not turned or packed or job or not S.atMail then return end
  if not SendMailFrame:IsVisible() then turned = nil return end
  if busy() or drafting() then turned = nil return end
  turned = nil
  pcall(MailFrameTab_OnClick, nil, 1)
end
-- is there anything left to do here that needs the mailbox
local function rest()
  for _, e in ipairs(A.Steps.Build()) do if e.here and (e.key == "collect" or e.key == "inbox" or e.key == "craft") then return true end end
  return false
end
-- after "Send all": away from the mailbox, the game closes its own window then. Not when you stopped it, are doing something there yourself, or
-- something came in meanwhile. True: it's closing
local leaving
function M.Leave()
  if not S.atMail or not leaving or rest() or busy() or drafting() or (OpenMailFrame and OpenMailFrame:IsShown()) then return false end
  leaving = nil
  turned = nil
  if CloseMail then CloseMail()
  elseif C_PlayerInteractionManager then C_PlayerInteractionManager.ClearInteraction(Enum.PlayerInteractionType.MailInfo) end
  return true
end
local function turnBack(wait, all, again)
  if not turned then return end
  A.After(wait, function()
    if not turned or packed or job or M.Sending() or not S.atMail then return end
    -- (you turned the page yourself, or write a letter of your own by now)
    if not SendMailFrame:IsVisible() then turned = nil return end
    if busy() or drafting() then turned = nil return end
    if not all then
      for _, e in ipairs(A.Steps.Build()) do
        -- (one more to send, or the bags haven't told yet)
        if e.key == "send" and e.here then if (again or 0) < 3 then turnBack(1.5, nil, (again or 0) + 1) end return end
      end
    end
    turned = nil
    pcall(MailFrameTab_OnClick, nil, 1)
  end)
end
local function forget() packed = nil; wipe(); page(false); turnBack(0.1, true); A:Send("AO_UNPACK"); A:Send("AO_CHANGED") end
local function subjectOf(id, items)
  local names = {}
  for _, x in ipairs(items) do names[#names + 1] = x.n .. " " .. D.Name(x.item) end
  return ("AltOrders %d-%s: %s"):format(id, A.db.tag, table.concat(names, ", ")):sub(1, 60)
end
-- what an order has lying in the bags right now, to be sent
function M.Ready(o)
  local v = A.Plan.view[o.id]
  if not v or o.who ~= A.me or o.to == A.me then return 0 end
  local c = S.Me()
  return max(0, min(v.have, (c.bag[o.item] or 0) - (c.bagB[o.item] or 0)))
end
-- put it together: orders = those that go to one character
local sending
local WAIT = 20                          -- seconds the game gets to answer
local function pending() return sending ~= nil and GetTime() - sending.t < WAIT end
M.Sending = pending
function M.Pack(to, orders)
  if job or packed then return end
  if pending() then A:Print("the last letter is still being sent.") return end
  if not S.atMail then A:Print("open a mailbox first.") return end
  local want = {}
  for _, o in ipairs(orders) do local n = M.Ready(o); if n > 0 then want[#want + 1] = { o = o.id, item = o.item, n = n } end end
  if M.Gone(to) then return end
  if #want == 0 then A:Print("nothing for " .. S.Name(to, true) .. " is in your bags.") return end
  if drafting() then A:Print("there's a letter of yours on the mail window's send page: send it or empty it first.") return end
  sendPage()
  page(true)
  ClearCursor()
  local used, slot, items, k, stuck = {}, 1, {}, 1, 0
  local full
  local p = { to = to, items = items, id = A.NewId() }
  p.subject = subjectOf(p.id, want)
  write(S.MailName(to), p.subject)
  -- (Fx.lua shows what happens; it gets told, nothing here waits for it)
  M.packing = to
  A:Send("AO_PACK", to, want)
  start("pack", 0.25, function()
    if not S.atMail then return true, "the mailbox was closed." end
    if CursorHasItem and CursorHasItem() then
      ClearCursor()
      stuck = stuck + 1
      if stuck > 12 then return true, "something on the mouse is in the way." end
      return
    end
    while want[k] and want[k].n <= 0 do k = k + 1 end
    local w = want[k]
    if not w or slot > MOST or full then
      if #items == 0 then return true, "nothing could be put in the letter." end
      p.more = w ~= nil
      packed = p
      p.subject = subjectOf(p.id, items)
      write(S.MailName(to), p.subject)
      A:Send("AO_PACKED", p)
      return true
    end
    -- a stack that goes in whole; the biggest first
    local best, big
    S.Each(S.Bags(), function(b, s, i)
      if i.itemID == w.item and not i.isBound and not i.isLocked and not used[b * 100 + s] then
        local n = i.stackCount or 1
        if n <= w.n then if not best or n > best[3] then best = { b, s, n } end
        elseif not big or n < big[3] then big = { b, s, n } end
      end
    end)
    if best then
      -- (you may have turned to the inbox meanwhile)
      page(true)
      C_Container.PickupContainerItem(best[1], best[2])
      ClickSendMailItemButton(slot)
      if CursorHasItem and CursorHasItem() then
        -- (it wouldn't go in: bound after all, or something the mail doesn't take)
        ClearCursor()
        used[best[1] * 100 + best[2]] = true
        return
      end
      used[best[1] * 100 + best[2]] = true
      A:Send("AO_PUT", slot, w.item, best[3])
      slot = slot + 1
      w.n = w.n - best[3]
      local e
      for _, x in ipairs(items) do if x.o == w.o then e = x end end
      if e then e.n = e.n + best[3] else items[#items + 1] = { o = w.o, item = w.item, n = best[3] } end
      return
    end
    if big then
      -- only a part of a stack: split off first, then it goes in like any other
      local b, s = empty()
      if not b then
        if #items == 0 then return true, "you need an empty place in your bags to split a stack." end
        full = true
        return
      end
      C_Container.SplitContainerItem(big[1], big[2], w.n)
      C_Container.PickupContainerItem(b, s)
      stuck = stuck + 1
      if stuck > 20 then return true, "a stack couldn't be split." end
      return
    end
    -- (still locked from the last move, or gone)
    stuck = stuck + 1
    if stuck > 20 then k = k + 1; stuck = 0 end
  end, function()
    -- (not finished: what's in it already comes out, or it would look like a letter of your own)
    if not packed then ClearCursor(); clear(); wipe(); page(false); turnBack(0.1, true); A:Send("AO_UNPACK") end
  end)
end
-- what lies in the letter has to be what it's meant to be
local function fits()
  local inside, want = {}, {}
  for i = 1, MOST do
    if HasSendMailItem(i) then local _, id, _, n = GetSendMailItem(i); if id then inside[id] = (inside[id] or 0) + (n or 1) end end
  end
  for _, x in ipairs(packed.items) do want[x.item] = (want[x.item] or 0) + x.n end
  local fits = true
  for id, n in pairs(want) do if inside[id] ~= n then fits = false end end
  for id in pairs(inside) do if not want[id] then fits = false end end
  return fits
end
local lost                               -- sent, and never heard of again: { p, id, t }
local function off()
  lost = nil
  sending = { p = packed, t = GetTime(), id = packed.id }
  -- (no answer at all: it can be tried again)
  -- (more letters after this one? Fx.lua closes the last one with the whole window)
  sending.more = M.Waiting() > 1
  sending.leave = chain ~= nil and not sending.more
  if sending.leave then leaving = true end
  -- (how many the bags have now, those in the letter too: they're gone from there a moment after it's sent)
  sending.bags = {}
  for _, x in ipairs(packed.items) do sending.bags[x.item] = (sending.bags[x.item] or bagCount(x.item)) - x.n end
  local mine = sending
  A.After(WAIT + 0.2, function() if sending == mine then lost = mine; sending = nil; if SendMailFrame_CanSend then pcall(SendMailFrame_CanSend) end A:Send("AO_NOANSWER"); A:Send("AO_CHANGED") end end)
end
function M.Send()
  if not packed or pending() or job then return end
  if not S.atMail then forget() return end
  local name = S.MailName(packed.to)
  if not fits() then M.Unpack(); A:Print("the letter was changed: please pack it again.") return end
  if GetSendMailPrice and GetSendMailPrice() > GetMoney() then A:Print("you can't pay the postage.") return end
  off()
  if SetSendMailMoney then SetSendMailMoney(0) end
  if SetSendMailCOD then SetSendMailCOD(0) end
  -- (a few words you wrote go along)
  local note = _G.SendMailBodyEditBox and SendMailBodyEditBox:GetText()
  if type(note) ~= "string" or A.Secret(note) then note = "" end
  SendMail(name, packed.subject, note)
  -- (the game's own button would send it a second time)
  if SendMailMailButton then SendMailMailButton:Disable() end
  -- (the answer can't be here already)
  A:Send("AO_SENDING", packed, sending and sending.more, sending and sending.leave)
  A:Send("AO_CHANGED")
end
-- the game's own Send button, pressed on the letter we packed: the same letter
if type(SendMail) == "function" and hooksecurefunc then
  hooksecurefunc("SendMail", function(to, subject)
    if not packed or pending() or A.Secret(to) or A.Secret(subject) then return end
    if to ~= S.MailName(packed.to) or subject ~= packed.subject or not fits() then return end
    -- (to be paid for: that's a letter of your own)
    if SendMailCODButton and SendMailCODButton:GetChecked() and MoneyInputFrame_GetCopper and (MoneyInputFrame_GetCopper(SendMailMoney) or 0) > 0 then return end
    off()
    A:Send("AO_SENDING", packed, sending.more, sending.leave)
    A:Send("AO_CHANGED")
  end)
end
function M.Unpack()
  if pending() then return end
  clear()
  forget()
end
-- the parcel a subject belongs to
local function parcel(subject)
  if type(subject) ~= "string" or A.Secret(subject) then return nil end
  local id, tag = subject:match("AltOrders (%d+)%-(%w+):")
  return tag == A.db.tag and A.db.parcels[tonumber(id)] or nil
end
A:On("MAIL_SEND_SUCCESS", function()
  local s = pending() and sending
  if not s and lost and packed == lost.p and GetTime() - lost.t < 300 then
    -- (a very late answer)
    local empty = true
    for i = 1, MOST do if HasSendMailItem(i) then empty = false end end
    if empty then s = lost end
  end
  lost = nil
  if not s then
    -- (you sent it with the game's own button: nothing of it lies there any more)
    A.After(0.2, function()
      if not packed or pending() then return end
      for i = 1, MOST do if HasSendMailItem(i) then return end end
      forget()
    end)
    return
  end
  if packed == s.p then packed = nil end
  wipe()
  A.After(0, calm)
  -- (with the animation the page is turned while the window is folded away)
  if not s.leave then turnBack(A.Fx.On() and 4 or 1.6) end
  sending = nil
  gone[s.p.to] = { view = A.Plan.view, t = GetTime() }
  page(false)
  local p = { id = s.id, from = A.me, to = s.p.to, items = s.p.items, t = A.Now(), st = "sent" }
  A.db.parcels[p.id] = p
  for _, x in ipairs(p.items) do local o = A.db.orders[x.o]; if o then o.sent = o.sent + x.n end end
  A:Print("sent to " .. S.Name(p.to) .. ".")
  if chain then
    chain.bags = s.bags
    for _, x in ipairs(p.items) do chain.sent[x.o] = not s.p.more end
  end
  A:Send("AO_SENT", p)
  A.Changed()
  A:Send("AO_CHANGED")
end)
A:On("MAIL_FAILED", function()
  local s = pending() and sending
  if not s then return end
  sending = nil
  A:Send("AO_FAILED")
  A:Print(("the game didn't take the letter to \"%s\". If that isn't the name mail goes to, set it on the Characters page."):format(S.MailName(s.p.to) or "?"))
  M.Unpack()
end)
A:On("MAIL_CLOSED", function()
  -- (a letter on its way out stays in mind: the game's answer can come after you closed the window)
  if job and (job.name == "pack" or job.name == "collect" or job.name == "inbox") then stop() end
  if packed then forget() end
  turned, leaving = nil, nil
  if chain then
    local c = chain
    chain = nil
    A:Print(c.done >= c.of and ("all sent: %s."):format(letters(c.done)) or ("the mailbox was closed: %d of %d sent."):format(c.done, c.of))
  end
end)
-- ------------------------------------------------------------------ all of them, one after the other (one click for the lot, as asked)
local function halted(text)
  local c = chain
  chain = nil
  if c and text then A:Print(text) end
  A:Send("AO_CHANGED")
end
function M.StopAll() leaving = nil; halted(chain and ("stopped after %d of %d."):format(chain.done, chain.of)) end
-- you're doing something here yourself: it doesn't go on over that
local function yours(c)
  if busy() then return "you're busy with the letter" end
  if A.InCombat() then return "you're in a fight" end
  local f = _G.MailFrame
  if c.page and f and f:IsVisible() and not SendMailFrame:IsVisible() then return "you turned the page" end
end
local function step()
  local c = chain
  if not c then return end
  if not S.atMail then return end
  A.After(0.15, function() if chain == c then step() end end)
  local now = GetTime()
  if job or pending() then c.t = now return end
  local function wait(why) halted(c.done >= c.of and ("all sent: %s."):format(letters(c.done)) or ("%s: %d of %d sent, the rest waits."):format(why, c.done, c.of)) end
  if packed then
    if not c.ready then c.ready = now; c.page = SendMailFrame ~= nil and SendMailFrame:IsVisible() end
    -- (long enough to see it's packed)
    if now - c.ready < (A.Fx.On() and 1.1 or 0.2) then return end
    local y = yours(c)
    if y then wait(y) return end
    c.ready = nil
    M.Send()
    if not pending() then halted() end
    return
  end
  -- the plan has to know of the last one first, its things have to be out of the bags, and its letter gone from the screen. Never on without
  -- that: the same letter could go twice
  local late = now - c.t
  if c.view == A.Plan.view then
    if late > 3 and not c.pushed then c.pushed = true; pcall(A.Plan.Run)
    elseif late > 8 then wait("the orders couldn't be worked out") end
    return
  end
  for item, n in pairs(c.bags or {}) do
    if bagCount(item) > n then if late > 10 then wait("your bags still show what was sent") end return end
  end
  if not A.Fx.Free() and late < 8 then return end
  local y = yours(c)
  if y then wait(y) return end
  local more
  for _, e in ipairs(A.Steps.Build()) do
    if e.key == "send" and e.here and e.orders then
      -- (each order once, unless its letter was full)
      local list = {}
      for _, o in ipairs(e.orders) do if not c.sent[o.id] then list[#list + 1] = o end end
      if #list > 0 then
        if M.Gone(e.to) then more = true
        elseif c.done >= 40 then wait("that's a lot of letters") return
        else
          c.pushed = nil
          M.Pack(e.to, list)
          if not job then wait("stopped") else c.t = now end
          return
        end
      end
    end
  end
  if more and late < 8 then return end
  -- (with the animation the last letter closed it already, unless there was no window to do it with)
  if not M.Leave() then
    halted(("all sent: %s."):format(letters(c.done)))
    leaving = nil
    turnBack(0.1)
  end
end
-- pressed away from a mailbox: they go when you open the next one. The button says so until then; it's over after half an hour, when there's
-- nothing left to send, and when the panel that says so is closed
local armed                              -- when
function M.Disarm(quiet)
  if not armed then return end
  armed = nil
  A.Route.Unlead()
  if not quiet then A:Send("AO_CHANGED") end
end
local function waits()
  if armed and GetTime() - armed > 1800 then armed = nil end
  return armed ~= nil
end
A:On("AO_CHANGED", function() if armed then A.Settle("armed", 3, function() if armed and not chain and not job and M.Waiting() == 0 then M.Disarm() end end) end end)
function M.SendAll()
  if chain or job and job.name ~= "pack" then return end
  local n = M.Waiting()
  if n == 0 then armed = nil return end
  if not S.atMail then
    armed = GetTime()
    A:Print(("open a mailbox and %s."):format(n == 1 and "the letter goes" or "all " .. letters(n) .. " go"))
    -- (a route that's running leads already)
    if not A.Route.Run() and A.Places.Ready() and A.Route.Arrow() then
      for _, e in ipairs(A.Steps.Build()) do
        if e.key == "send" then local s = A.Route.StepFor(e); if s and s.place then A.Route.LeadTo(s) end break end
      end
    end
    A:Send("AO_CHANGED")
    return
  end
  armed = nil
  leaving = nil
  chain = { of = n, done = 0, t = GetTime(), sent = {} }
  A:Send("AO_CHANGED")
  step()
end
local visit = 0
A:On("MAIL_SHOW", function()
  visit = visit + 1
  if not waits() then return end
  local mine = visit
  -- (the window has to be there, and the mailbox read; and you may be taking something out just now)
  local function go(tries)
    if mine ~= visit or not armed or not S.atMail then return end
    if (job or pending()) and tries < 60 then A.After(0.5, function() go(tries + 1) end) return end
    A:Print("sending your finished orders. The button on the panel stops it.")
    M.SendAll()
  end
  A.After(1.2, function() go(0) end)
end)
A:On("MAIL_CLOSED", function() visit = visit + 1 end)
-- the button for it, wherever it stands: text, what it does, how it looks; nil: nothing to send in one go
function M.Batch()
  if chain then return ("Sending %d of %d  -  stop"):format(min(chain.of, chain.done + 1), chain.of), M.StopAll, { dim = true } end
  local n = M.Finished()
  if waits() and n > 0 then return (n == 1 and "It goes at the next mailbox  -  cancel" or ("All %d go at the next mailbox  -  cancel"):format(n)), function() M.Disarm() end, { dim = true, tip = "Open any mailbox: they're packed and sent, one after the other." } end
  if n < 2 then return end
  return ("Send all finished orders (%d)"):format(n), M.SendAll, { sel = true, tip = S.atMail and "Packs and sends every letter that's ready, one after the other." or "They go one after the other as soon as you open a mailbox." }
end
A:On("AO_SENT", function() if chain then chain.done = chain.done + 1; chain.of = max(chain.of, chain.done); chain.view = A.Plan.view; chain.t = GetTime() end end)
local function broken() if chain and not pending() then halted(("stopped: %d of %d sent."):format(chain.done, chain.of)) end end
A:On("AO_FAILED", broken); A:On("AO_NOANSWER", broken); A:On("AO_UNPACK", broken)
-- (should the game want a click of yours for every letter)
for _, ev in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do
  A:On(ev, function(addon, what)
    if addon ~= "AltOrders" or type(what) ~= "string" or not what:find("SendMail") or not sending or GetTime() - sending.t > 1 then return end
    sending = nil
    A:Send("AO_NOANSWER"); A:Send("AO_CHANGED")
    A:Print("the game wants a click for this letter: press Send it.")
  end)
end

-- ------------------------------------------------------------------ what came in (Scan.lua reads the mailbox)
local at = {}                            -- [parcel] = its line in the mailbox
function M.Took(p)
  p.st, p.took = "taken", A.Now()
  for _, x in ipairs(p.items) do local o = A.db.orders[x.o]; if o then o.got = o.got + x.n end end
  A:Send("AO_TOOK", p)
end
function M.Inbox(list, whole)
  at = {}
  for i, m in ipairs(list) do
    local p = parcel(m.subject)
    local id = p and p.id
    if p then
      if m.back and p.from == A.me then
        -- it came back: it was never sent, so to speak
        -- ("taken": it was sent back from the other mailbox, which looks like having been taken out there)
        if p.st ~= "back" then
          if p.st == "taken" then
            for _, x in ipairs(p.items) do
              local o = A.db.orders[x.o]
              local r = o and A.db.reqs[o.req]
              if o then o.got, o.done = max(0, o.got - x.n), nil end
              if r and r.state == "done" then r.state, r.ended = nil, nil end
            end
          end
          p.st = "back"
          for _, x in ipairs(p.items) do local o = A.db.orders[x.o]; if o then o.sent = max(0, o.sent - x.n) end end
        end
      elseif p.to == A.me and (p.st == "sent" or p.st == "seen") then
        if m.things > 0 then p.st = "seen"; at[id] = i else M.Took(p) end
      end
    end
  end
  if not whole then return end
  -- (it lay there, and doesn't any more: you took it; or it isn't here yet)
  for id, p in pairs(A.db.parcels) do
    if p.to == A.me and not at[id] then if p.st == "seen" then M.Took(p) elseif p.st == "sent" then p.miss = A.Now() end end
  end
end
-- you send one back unopened: then it didn't arrive
if ReturnInboxItem and hooksecurefunc then
  hooksecurefunc("ReturnInboxItem", function(i)
    for id, k in pairs(at) do
      local p = A.db.parcels[id]
      if k == i and p and p.st == "seen" then
        p.st = "back"
        for _, x in ipairs(p.items) do local o = A.db.orders[x.o]; if o then o.sent = max(0, o.sent - x.n) end end
        A.Changed()
      end
    end
  end)
end
-- the letters for you: all, and how many lie here
-- (req = one order, a set of them { [id] = true }, or nil: all; items = { [item] = true }: also those with one of these in them, whoever they
-- were mailed for: the plan has given it to one of these orders)
function M.Incoming(req, items)
  local out, here = {}, 0
  for _, p in pairs(A.db.parcels) do
    local mine = not req
    for _, x in ipairs(p.items) do local o = A.db.orders[x.o]; if items and items[x.item] or o and A.Steps.Among(req, o.req) then mine = true end end
    if mine and p.to == A.me and (p.st == "sent" or p.st == "seen") then out[#out + 1] = p; if at[p.id] then here = here + 1 end end
  end
  table.sort(out, function(a, b) return a.id < b.id end)
  return out, here
end
function M.Collect()
  if job then return end
  if not S.atMail then A:Print("open a mailbox first.") return end
  local last, tries, all
  do
    local list = {}
    for _, p in ipairs((M.Incoming())) do if at[p.id] then list[#list + 1] = p end end
    A:Send("AO_COLLECT", list)
  end
  start("collect", 0.4, function()
    if not S.atMail then return true end
    if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then return end
    if not empty() then return true, "your bags are full." end
    for i = 1, GetInboxNumItems() or 0 do
      local _, _, _, subject, _, cod = GetInboxHeaderInfo(i)
      local p = parcel(subject)
      if p and p.to == A.me and (cod or 0) == 0 then
        for k = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
          local _, it = GetInboxItem(i, k)
          if it then
            local key = i .. ":" .. k .. ":" .. it .. ":" .. (GetInboxNumItems() or 0) .. ":" .. tostring((select(8, GetInboxHeaderInfo(i))))
            tries = key == last and tries + 1 or 0
            last = key
            if tries > 8 then return true, "the mailbox doesn't answer, please try again." end
            if tries % 3 == 0 then TakeInboxItem(i, k) end
            if tries == 0 then A:Send("AO_TAKE", it) end
            return
          end
        end
      end
    end
    all = true
    S.ReadMail()
    return true
  end, function() A:Send("AO_COLLECTED", all) end)
end

-- things an order needs that lie in your mailbox without being a letter of ours (bought at the auction house, sent back): only so many as
-- needed; list = { { item, n } }
function M.TakeOut(list)
  if job then return end
  if not S.atMail then A:Print("open a mailbox first.") return end
  local base, last, tries = {}, nil, 0
  for _, w in ipairs(list) do base[w.item] = bagCount(w.item) end
  start("inbox", 0.4, function()
    if not S.atMail then return true end
    if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then return end
    if not empty() then return true, "your bags are full." end
    for i = 1, GetInboxNumItems() or 0 do
      local _, _, _, subject, _, cod = GetInboxHeaderInfo(i)
      local p = parcel(subject)
      if (cod or 0) == 0 and not (p and p.to == A.me and (p.st == "sent" or p.st == "seen")) then
        for k = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
          local _, it = GetInboxItem(i, k)
          for _, w in ipairs(list) do
            if it == w.item and bagCount(it) - base[it] < w.n then
              local key = i .. ":" .. k .. ":" .. bagCount(it)
              tries = key == last and tries + 1 or 0
              last = key
              if tries > 8 then return true, "the mailbox doesn't answer, please try again." end
              if tries % 3 == 0 then TakeInboxItem(i, k) end
              return
            end
          end
        end
      end
    end
    S.ReadMail()
    return true
  end)
end

-- ------------------------------------------------------------------ out of the bank: list = { { item, n = so many should be in the bags } }
function M.Withdraw(list)
  if job then return end
  if not S.atBank then A:Print("open your bank first.") return end
  local k, tries = 1, 0
  start("bank", 0.35, function()
    if not S.atBank then return true end
    if CursorHasItem and CursorHasItem() then ClearCursor() return end
    local w = list[k]
    if not w then return true end
    local miss = w.n - bagCount(w.item)
    if miss <= 0 or tries > 12 then k, tries = k + 1, 0 return end
    tries = tries + 1
    local best, held
    S.Each(S.BankBags(), function(b, s, i)
      if i.itemID == w.item then
        if i.isLocked then held = true
        elseif not best or (i.stackCount or 1) > best[3] then best = { b, s, i.stackCount or 1 } end
      end
    end)
    if held then return end
    if not best then k, tries = k + 1, 0 return end
    local b, s = empty()
    if not b then return true, "your bags are full." end
    if best[3] > miss then C_Container.SplitContainerItem(best[1], best[2], miss) else C_Container.PickupContainerItem(best[1], best[2]) end
    C_Container.PickupContainerItem(b, s)
  end)
end

-- ------------------------------------------------------------------ from a vendor
S.atVendor = false
A:On("MERCHANT_SHOW", function() S.atVendor = true; A:Send("AO_CHANGED") end)
A:On("MERCHANT_CLOSED", function() S.atVendor = false; A:Send("AO_CHANGED") end)
-- what this vendor has of a list { { item, n } }: { { item, n = how many you'd get, slot, cost } }, cost of it all
-- (what was bought a moment ago counts at once: the orders are only worked out again when the bags have come to rest)
local coming = {}                        -- [item] = { base = in the bags before, n, t }
function M.Offer(list)
  local out, sum, rest = {}, 0, {}
  if not S.atVendor then return out, 0 end
  local was = A.Plan.bag
  for _, w in ipairs(list) do
    local now, e = bagCount(w.item), coming[w.item]
    if e and (GetTime() - e.t > 15 or now - e.base >= e.n) then coming[w.item] = nil; e = nil end
    rest[w.item] = w.n - (now - (was and (was[w.item] or 0) or now)) - (e and max(0, e.n - (now - e.base)) or 0)
  end
  for i = 1, GetMerchantNumItems() or 0 do
    local id = GetMerchantItemID(i)
    for _, w in ipairs(list) do
      if w.item == id and rest[id] > 0 then
        local f = C_MerchantFrame.GetItemInfo(i)
        if f and not f.hasExtendedCost and f.isPurchasable ~= false then
          local lot = max(1, f.stackCount or 1)
          local need = rest[id]
          local n = ceil(need / lot) * lot
          if (f.numAvailable or -1) >= 0 then n = min(n, f.numAvailable * lot) end
          local cost = floor((f.price or 0) * n / lot + 0.5)
          -- (it can stand there twice)
          rest[id] = rest[id] - n
          if n > 0 then out[#out + 1] = { item = id, n = n, slot = i, cost = cost, lot = lot, need = need }; sum = sum + cost end
        end
      end
    end
  end
  return out, sum
end
-- (a button can stand there a moment longer than what it's for: only what's needed now)
local function still(list)
  local now, out = {}, {}
  for _, e in ipairs(A.Steps.Build()) do
    if (e.key == "vendor" or e.key == "shop") and e.list then for _, w in ipairs(e.list) do now[w.item] = (now[w.item] or 0) + w.n end end
  end
  for _, w in ipairs(list) do local n = min(w.n, now[w.item] or 0); if n > 0 then out[#out + 1] = { item = w.item, n = n } end end
  return out
end
local bought = 0
function M.Buy(list)
  list = still(list)
  local offer, sum = M.Offer(list)
  if #offer == 0 then return end
  if sum > GetMoney() then A:Print("that costs " .. A.Money(sum) .. ": more than you have.") return end
  for _, o in ipairs(offer) do if not empty() and bagCount(o.item) == 0 then A:Print("your bags are full.") return end end
  bought = GetTime()
  for _, o in ipairs(offer) do
    local most = GetMerchantItemMaxStack and GetMerchantItemMaxStack(o.slot) or o.lot
    most = max(o.lot, floor(max(1, most or 1) / o.lot) * o.lot)
    local n, e = o.n, coming[o.item]
    if e then e.n, e.t = e.n + n, GetTime() else coming[o.item] = { base = bagCount(o.item), n = n, t = GetTime() } end
    while n > 0 do
      local k = min(n, most)
      BuyMerchantItem(o.slot, k)
      n = n - k
    end
  end
  A:Print("buying for " .. A.Money(sum) .. ".")
  -- (the game may refuse without a word: then it can be bought again)
  A.After(15.5, function() A:Send("AO_CHANGED") end)
  A:Send("AO_CHANGED")
end
A:On("UI_ERROR_MESSAGE", function(_, text)
  if GetTime() - bought > 3 or type(text) ~= "string" or A.Secret(text) then return end
  if text == ERR_INV_FULL or text == ERR_NOT_ENOUGH_MONEY or text == ERR_VENDOR_SOLD_OUT or text == ERR_ITEM_MAX_COUNT then coming = {}; bought = 0; A:Send("AO_CHANGED") end
end)

-- ------------------------------------------------------------------ the auction house: Auctionator searches it, EyeKneed keeps a list
local function eye(part) local e = _G.EyeKneed; return type(e) == "table" and type(e[part]) == "table" and e[part] or nil end
function M.CanShop()
  local x = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  if S.atAH and x and x.MultiSearchExact then return "Search the auction house" end
  if eye("Shop") and eye("Shop").Add then return "Put on shopping list" end
end
function M.Shop(list)
  local x = _G.Auctionator and _G.Auctionator.API and _G.Auctionator.API.v1
  if S.atAH and x and x.MultiSearchExact then
    local names = {}
    for _, w in ipairs(list) do names[#names + 1] = D.Name(w.item) end
    local ok = pcall(x.MultiSearchExact, "AltOrders", names)
    if ok then return end
  end
  local s = eye("Shop")
  if not (s and s.Add) then return end
  for _, w in ipairs(list) do
    local ok, e = pcall(s.Find or error, w.item)
    if ok and type(e) == "table" and s.SetWant then pcall(s.SetWant, w.item, (e.got or 0) + w.n) else pcall(s.Add, w.item, w.n, true) end
  end
  A:Print("on your shopping list (EyeKneed).")
end
S.atAH = false
A:On("AUCTION_HOUSE_SHOW", function() S.atAH = true; A:Send("AO_CHANGED") end)
A:On("AUCTION_HOUSE_CLOSED", function() S.atAH = false; A:Send("AO_CHANGED") end)
