-- GPH (Forever): sells the grey items when a merchant opens (option, off at first). Holding Shift
-- while opening the merchant skips it. The sales don't change the session: what was looted is
-- already counted.
local _, ns = ...
local readable = ns.readable

local STEP = 0.15 -- seconds between two sales (the server refuses them when they come too fast)
local open = false
local running = false

local function numSlots(bag)
  local f = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  return f and f(bag) or 0
end
-- id, quality, count, locked, no value
local function slotInfo(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local t = C_Container.GetContainerItemInfo(bag, slot)
    if t then return t.itemID, t.quality, t.stackCount, t.isLocked, t.hasNoValue end
  elseif GetContainerItemInfo then
    local _, count, locked, quality, _, _, _, _, noValue, id = GetContainerItemInfo(bag, slot)
    return id, quality, count, locked, noValue
  end
end

local function grey(bag, slot)
  local id, quality, count, locked, noValue = slotInfo(bag, slot)
  if not (readable(id) and readable(quality) and readable(count)) then return nil end
  if not id or quality ~= 0 or locked or noValue then return nil end
  local price = ns.VendorPrice(id)
  if not price then return nil end
  return { bag = bag, slot = slot, id = id, count = count or 1, price = price }
end

-- only what really left the bags is announced
local function report(tried)
  local n, total = 0, 0
  for _, e in ipairs(tried) do
    if slotInfo(e.bag, e.slot) ~= e.id then
      n = n + e.count
      total = total + e.count * e.price
    end
  end
  if n > 0 then ns.Print(ns.R("JUNK_SOLD"):format(n, ns.Coins(total))) end
end

local function sell()
  local use = (C_Container and C_Container.UseContainerItem) or UseContainerItem
  if running or not open or not use then return end
  local list = {}
  for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
    for slot = 1, numSlots(bag) do
      local e = grey(bag, slot)
      if e then list[#list + 1] = e end
    end
  end
  if #list == 0 then return end
  running = true
  local i, tried = 0, {}
  local function step()
    i = i + 1
    local e = list[i]
    -- (without a merchant the same call would use the item: never go on once it's closed)
    if not open or not e then
      C_Timer.After(0.6, function() running = false; report(tried) end)
      return
    end
    local now = grey(e.bag, e.slot) -- (the bags may have moved since)
    if now and now.id == e.id then
      tried[#tried + 1] = now
      use(e.bag, e.slot)
    end
    C_Timer.After(STEP, step)
  end
  step()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
  open = event == "MERCHANT_SHOW"
  if open and ns.db and ns.db.sellJunk and not IsShiftKeyDown() then
    C_Timer.After(0.2, sell)
  end
end)
ev:RegisterEvent("MERCHANT_SHOW")
ev:RegisterEvent("MERCHANT_CLOSED")
