-- GPH (Forever): lockboxes and junkboxes. Counts the boxes you loot and open, and what comes out
-- of them (gold and items). An opened box stops counting as an item (its contents count instead),
-- and a box not opened yet is worth what that kind of box has given on average so far.
local _, ns = ...

local BOXES = {
  [4632] = true, [4633] = true, [4634] = true, [4636] = true, [4637] = true, [4638] = true, -- lockboxes
  [5758] = true, [5759] = true, [5760] = true,                                              -- mithril, thorium, eternium
  [6354] = true, [6355] = true, [13875] = true, [13918] = true,                             -- locked chests
  [16882] = true, [16883] = true, [16884] = true, [16885] = true,                           -- junkboxes
  [12033] = true,                                                                            -- Thaurissan family jewels
}
function ns.IsBox(id) return BOXES[id] == true end

-- the average a kind of box has given (copper), across every session and character on the account
function ns.BoxAverage(id)
  local a = ns.db and ns.db.boxAvg and ns.db.boxAvg[id]
  if not a or (a.n or 0) == 0 then return nil end
  return math.floor(a.value / a.n)
end

local usedId, usedAt -- the last box used from the bags
local current         -- the box being looted: { id, gold, items }

local function containerItemID(bag, slot)
  if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
  return GetContainerItemID and GetContainerItemID(bag, slot) or nil
end
local function onUse(bag, slot)
  local id = containerItemID(bag, slot)
  if type(id) == "number" and BOXES[id] then usedId, usedAt = id, GetTime() end
end
-- a box opened through the mini window's secure button (a macro /use skips the hooks below)
function ns.NoteBoxUse(id) if BOXES[id] then usedId, usedAt = id, GetTime() end end
if hooksecurefunc then
  if C_Container and C_Container.UseContainerItem then hooksecurefunc(C_Container, "UseContainerItem", onUse) end
  if UseContainerItem then hooksecurefunc("UseContainerItem", onUse) end
end

-- a box thrown away: it no longer counts in the session's (and the dungeon run's) loot
function ns.OnBoxDeleted(id)
  local s = ns.Session()
  if s and (s.items[id] or 0) > 0 then
    ns.DropSource(id)
    s.items[id] = s.items[id] - 1
    if s.items[id] <= 0 then s.items[id] = nil end
  end
  local r = ns.char and ns.char.run
  if r and r.items and (r.items[id] or 0) > 0 then
    r.items[id] = r.items[id] - 1
    if r.items[id] <= 0 then r.items[id] = nil end
  end
  if s and s.boxes then s.boxes.deleted = (s.boxes.deleted or 0) + 1 end
  ns.Refresh()
end

-- gold or items that came out of the box being looted (called by Core)
function ns.OnBoxGain(copper, id, qty)
  if not current then return end
  current.gold = current.gold + (copper or 0)
  if id then current.items[id] = (current.items[id] or 0) + qty end
end

local function finish()
  if not current then return end
  local b = current
  current = nil
  local value = b.gold
  for id, n in pairs(b.items) do value = value + (ns.ItemValue(id) or 0) * n end
  ns.db.boxAvg = ns.db.boxAvg or {}
  local a = ns.db.boxAvg[b.id] or { n = 0, value = 0 }
  a.n = a.n + 1
  a.value = a.value + value
  ns.db.boxAvg[b.id] = a
  ns.Refresh()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event)
  if event == "LOOT_OPENED" then
    if not (usedId and usedAt and GetTime() - usedAt < 3) then return end
    local s = ns.Session()
    if not s or s.paused then return end
    finish()
    current = { id = usedId, gold = 0, items = {} }
    usedId, usedAt = nil, nil
    ns.SetLootContext("box")
    s.boxes.opened = s.boxes.opened + 1
    -- the box itself no longer counts as an item: what comes out of it does
    if (s.items[current.id] or 0) > 0 then
      ns.DropSource(current.id)
      s.items[current.id] = s.items[current.id] - 1
      if s.items[current.id] <= 0 then s.items[current.id] = nil end
    end
    local r = ns.char.run
    if r and (r.items[current.id] or 0) > 0 then
      r.items[current.id] = r.items[current.id] - 1
      if r.items[current.id] <= 0 then r.items[current.id] = nil end
    end
    ns.Refresh()
  elseif event == "LOOT_CLOSED" then
    if current then
      ns.EndLootContext()
      -- (the last gold and loot messages can arrive just after the window closes)
      local b = current
      C_Timer.After(1.6, function() if current == b then finish() end end)
    end
  end
end)
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_CLOSED")
