-- GPH (Forever): the mini window's lockbox button. One click handles one box from the bags:
-- an unlocked box is opened, a locked one is deleted at once (picking locks isn't worth the time).
-- It's a secure button running a macro ("/use bag slot"), so it only changes out of combat.
local _, ns = ...
local L, S = ns.L, ns.Skin

local btn
local target -- { bag, slot, id, action = "open" | "delete" }

local function readable(v) return not (issecretvalue and issecretvalue(v)) end

local function numSlots(bag)
  if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function itemID(bag, slot)
  if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
  return GetContainerItemID and GetContainerItemID(bag, slot) or nil
end

-- the tooltip lines of a bag item: { text, red }
local scan
local function lines(bag, slot)
  local out = {}
  if C_TooltipInfo and C_TooltipInfo.GetBagItem then
    local data = C_TooltipInfo.GetBagItem(bag, slot)
    for _, ln in ipairs(data and data.lines or {}) do
      local t, c = ln.leftText, ln.leftColor
      if readable(t) and type(t) == "string" then
        local red = c and readable(c.r) and c.r > 0.9 and c.g < 0.3 and c.b < 0.3
        out[#out + 1] = { t, red }
      end
    end
    return out
  end
  if not scan then
    scan = CreateFrame("GameTooltip", "GPHForeverLockScan", nil, "GameTooltipTemplate")
  end
  scan:SetOwner(WorldFrame, "ANCHOR_NONE")
  scan:ClearLines()
  scan:SetBagItem(bag, slot)
  for i = 1, scan:NumLines() do
    local fs = _G["GPHForeverLockScanTextLeft" .. i]
    local t = fs and fs:GetText()
    if readable(t) and type(t) == "string" then
      local r, g, b = fs:GetTextColor()
      out[#out + 1] = { t, r > 0.9 and g < 0.3 and b < 0.3 }
    end
  end
  scan:Hide()
  return out
end

-- whether a bag item is still locked
local function isLocked(bag, slot)
  for _, ln in ipairs(lines(bag, slot)) do
    if LOCKED and ln[1] == LOCKED then return true end
  end
  return false
end

-- unlocked boxes are opened, locked ones are deleted (picking them isn't worth the time)
local function scanBags()
  local open, dels = {}, {}
  for bag = 0, (NUM_BAG_SLOTS or 4) do
    for slot = 1, numSlots(bag) do
      local id = itemID(bag, slot)
      if type(id) == "number" and ns.IsBox(id) then
        if isLocked(bag, slot) then
          dels[#dels + 1] = { bag = bag, slot = slot, id = id, action = "delete" }
        else
          open[#open + 1] = { bag = bag, slot = slot, id = id, action = "open" }
        end
      end
    end
  end
  return open, dels
end

local nOpen, nDel = 0, 0
local function update()
  if not btn or InCombatLockdown() then return end
  local open, dels = scanBags()
  nOpen, nDel = #open, #dels
  target = open[1] or dels[1]
  if not target then
    btn:SetAttribute("macrotext", nil)
    btn:Hide()
  elseif target.action == "delete" then
    -- (deleting isn't a secure action: done in PreClick, the macro does nothing)
    btn:SetAttribute("macrotext", nil)
    btn:SetText("|cffff6060" .. L.LOCK_DELETE:format(nDel) .. "|r")
    btn:Show()
  else
    btn:SetAttribute("macrotext", ("/use %d %d"):format(target.bag, target.slot))
    btn:SetText(L.LOCK_OPEN:format(nOpen))
    btn:Show()
  end
end

local pending
local function later(delay)
  if pending then return end
  pending = true
  C_Timer.After(delay or 0.3, function() pending = false; update() end)
end

local function pickup(bag, slot)
  if C_Container and C_Container.PickupContainerItem then return C_Container.PickupContainerItem(bag, slot) end
  if PickupContainerItem then return PickupContainerItem(bag, slot) end
end

-- deletes the targeted box, no confirmation (checked again: still that box, still locked)
local function deleteTarget()
  local t = target
  if not t or t.action ~= "delete" or InCombatLockdown() then return end
  if itemID(t.bag, t.slot) ~= t.id or not isLocked(t.bag, t.slot) then return end
  if CursorHasItem and CursorHasItem() then ClearCursor() end
  pickup(t.bag, t.slot)
  if CursorHasItem and not CursorHasItem() then return end
  DeleteCursorItem()
  target = nil
  if ns.OnBoxDeleted then ns.OnBoxDeleted(t.id) end
end

function ns.InitLockButton(mini)
  btn = CreateFrame("Button", "GPHForeverLockButton", mini.head, "SecureActionButtonTemplate, UIPanelButtonTemplate")
  btn:SetSize(92, 18)
  btn:SetPoint("RIGHT", mini.resetBtn, "LEFT", -2, 0)
  btn:RegisterForClicks("AnyUp", "AnyDown")
  btn:SetAttribute("type", "macro")
  btn.fitWidth = 84
  local setText = btn.SetText
  function btn:SetText(t)
    self:SetNormalFontObject(GameFontNormal)
    setText(self, t or "")
    local fs = self:GetFontString()
    local small = fs and fs:GetStringWidth() > self.fitWidth
    self:SetNormalFontObject(small and GameFontNormalSmall or GameFontNormal)
    self:SetHighlightFontObject(small and GameFontHighlightSmall or GameFontHighlight)
  end
  -- (the button gets both the press and the release: act once, on the release)
  btn:HookScript("PreClick", function(_, _, down)
    if down then return end
    if target and target.action == "delete" then deleteTarget() end
  end)
  btn:HookScript("PostClick", function(_, _, down)
    if down then return end
    if target and target.action == "open" and ns.NoteBoxUse then ns.NoteBoxUse(target.id) end
    later(0.5)
  end)
  btn:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L.LOCK_TIP, 1, 0.82, 0)
    if target then
      local name = (ns.ItemInfo and ns.ItemInfo(target.id)) or ("item:" .. target.id)
      GameTooltip:AddLine((target.action == "delete" and L.LOCK_TIP_DELETE or L.LOCK_TIP_OPEN):format(name), 1, 1, 1, true)
      GameTooltip:AddLine(L.LOCK_TIP_LEFT:format(nOpen, nDel), 0.7, 0.7, 0.7)
    end
    if InCombatLockdown() then GameTooltip:AddLine(L.LOCK_TIP_COMBAT, 1, 0.3, 0.3) end
    GameTooltip:Show()
  end)
  btn:HookScript("OnLeave", function() GameTooltip:Hide() end)
  btn:Hide()
  update()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("ITEM_LOCK_CHANGED")
ev:SetScript("OnEvent", function(_, event) later(0.3) end)
