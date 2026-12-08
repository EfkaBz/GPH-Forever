-- GPH (Forever): rogues. A red X (drawn by the addon, not a raid marker) on the target's portrait
-- and above its nameplate when that creature has already been pickpocketed: after your own
-- successful Pick Pocket, or when the game says it has already been robbed / has no pockets.
-- Each creature has its own GUID (a respawn gets a new one), remembered for an hour.
local _, ns = ...

local PICK_POCKET = 921
local KEEP = 3600
local robbed = {} -- GUID -> GetTime() when it was seen robbed

local function readable(v) return not (issecretvalue and issecretvalue(v)) end
local function guidOf(unit)
  local g = UnitGUID and UnitGUID(unit)
  if type(g) ~= "string" or not readable(g) then return nil end
  return g
end
local function isRogue()
  local _, class = UnitClass("player")
  return readable(class) and class == "ROGUE"
end
local function enabled() return ns.db and ns.db.pickMark and isRogue() end

-- nameplates of robbed creatures (for when no GUID can be read: the plate stays with its creature
-- while it's on screen)
local robbedPlates = {}
local function plateOf(unit)
  if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
  local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, unit)
  if ok and p and not (p.IsForbidden and p:IsForbidden()) then return p end
  return nil
end
ns.PlateOf = plateOf

local function same(a, b)
  if a == b then return true end
  local ok, r = pcall(UnitIsUnit, a, b)
  return ok and readable(r) and r and true or false
end

-- Inside dungeons the target's GUID is secret, but a GUID read elsewhere (the loot window's source)
-- still leads back to the creature: the game gives the unit that has it (target, nameplate...)
function ns.IsRobbed(unit)
  local now = GetTime()
  for g, t in pairs(robbed) do
    if now - t > KEEP then robbed[g] = nil end
  end
  local g = guidOf(unit)
  if g then return robbed[g] ~= nil end
  if UnitTokenFromGUID then
    for rg in pairs(robbed) do
      local ok, tok = pcall(UnitTokenFromGUID, rg)
      if ok and type(tok) == "string" and readable(tok) and same(tok, unit) then return true end
    end
  end
  local plate = plateOf(unit)
  return plate ~= nil and robbedPlates[plate] ~= nil
end

-- the X: two crossed red bars over dark outlines, popping in ----------------
local WHITE = "Interface\\Buttons\\WHITE8x8"
local function makeX(size)
  local f = CreateFrame("Frame", nil, UIParent)
  f:SetSize(size, size)
  f:SetFrameStrata("HIGH")
  f:Hide()
  local thick = math.max(3, math.floor(size / 6))
  local function bar(angle, w, h, r, g, b, a, layer, sub)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(WHITE)
    t:SetSize(w, h)
    t:SetPoint("CENTER")
    t:SetVertexColor(r, g, b, a)
    t:SetRotation(math.rad(angle))
    return t
  end
  local len = size * 1.25
  -- soft glow, outline, then the red bars with a lighter core
  for _, a in ipairs({ 45, -45 }) do
    local glow = bar(a, len + 6, thick + 8, 1, 0.15, 0.05, 0.25, "BACKGROUND", 0)
    glow:SetBlendMode("ADD")
    bar(a, len + 2, thick + 3, 0, 0, 0, 0.85, "BORDER", 0)
    bar(a, len, thick, 0.85, 0.08, 0.05, 1, "ARTWORK", 0)
    bar(a, len - 4, math.max(1, thick - 3), 1, 0.45, 0.35, 0.9, "ARTWORK", 1)
  end
  -- pop in: grows from small with a short overshoot while fading in
  local ag = f:CreateAnimationGroup()
  local scale = ag:CreateAnimation("Scale")
  if scale.SetScaleFrom then
    scale:SetScaleFrom(0.3, 0.3)
    scale:SetScaleTo(1, 1)
  else
    scale:SetScale(1, 1)
  end
  scale:SetDuration(0.22)
  scale:SetSmoothing("OUT")
  local fade = ag:CreateAnimation("Alpha")
  fade:SetFromAlpha(0)
  fade:SetToAlpha(1)
  fade:SetDuration(0.18)
  f.pop = ag
  return f
end

local onPortrait, onPlate

local function portrait()
  local tf = TargetFrame
  if not tf then return nil end
  return (tf.TargetFrameContainer and tf.TargetFrameContainer.Portrait) or tf.portrait or _G.TargetFramePortrait or tf
end

local function showOn(x, anchor, point, rel, dx, dy)
  if not anchor then x:Hide() return end
  local ok = pcall(function()
    x:ClearAllPoints()
    x:SetPoint(point, anchor, rel, dx, dy)
  end)
  if not ok then x:Hide() return end
  if not x:IsShown() then
    x:Show()
    x.pop:Stop()
    x.pop:Play()
  end
end

function ns.UpdatePickMark()
  if not onPortrait then return end
  if not (enabled() and UnitExists("target") and ns.IsRobbed("target")) then
    onPortrait:Hide()
    onPlate:Hide()
    return
  end
  showOn(onPortrait, portrait(), "CENTER", "CENTER", 0, 0)
  -- the nameplate, when the game lets addons use it
  local plate
  if C_NamePlate and C_NamePlate.GetNamePlateForUnit then
    local ok, p = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if ok and p and not (p.IsForbidden and p:IsForbidden()) then plate = p end
  end
  showOn(onPlate, plate, "BOTTOM", "TOP", 0, 2)
end

-- /gph pick: prints what the detection sees, to find out what's missing
local debugOn = false
local function debug(msg) if debugOn then ns.Print("|cff80c0ff[pick]|r " .. msg) end end
function ns.PickDebug()
  debugOn = not debugOn
  local _, class = UnitClass("player")
  local g = UnitGUID and UnitGUID("target")
  local n = 0
  for _ in pairs(robbed) do n = n + 1 end
  ns.Print(("pick debug %s | class %s | option %s | target GUID %s | robbed %d | X shown %s"):format(
    debugOn and "ON" or "OFF", readable(class) and tostring(class) or "secret", tostring(ns.db.pickMark),
    g == nil and "none" or (readable(g) and g or "SECRET"), n, tostring(onPortrait and onPortrait:IsShown())))
  ns.Print(("token from GUID: %s | target nameplate: %s | target robbed: %s"):format(
    UnitTokenFromGUID and "yes" or "NO", plateOf("target") and "yes" or "no",
    UnitExists("target") and tostring(ns.IsRobbed("target")) or "no target"))
  -- each remembered creature: which unit the game says has it now
  for rg in pairs(robbed) do
    local tok = "no API"
    if UnitTokenFromGUID then
      local ok, t = pcall(UnitTokenFromGUID, rg)
      tok = not ok and ("error: " .. tostring(t)) or t == nil and "nil" or (readable(t) and tostring(t) or "SECRET")
    end
    ns.Print("  " .. rg:sub(-20) .. " -> " .. tok)
  end
end

local function mark(unit, guid)
  -- the target's nameplate too, whatever the GUID gives
  local plate = unit and plateOf(unit)
  if plate then robbedPlates[plate] = GetTime(); debug("marked the target's nameplate") end
  local g = guid or (unit and guidOf(unit))
  if g then
    robbed[g] = GetTime()
    debug("marked " .. g)
  elseif not plate then
    debug("no readable GUID and no nameplate: waiting for the loot window")
  end
  ns.UpdatePickMark()
end

-- Pick Pocket, by id or by name (the id can be another one on some servers)
local pickName
local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  return GetSpellInfo and GetSpellInfo(id) or nil
end
local function isPickPocket(id)
  if not readable(id) or type(id) ~= "number" then return false end
  if id == PICK_POCKET then return true end
  pickName = pickName or spellName(PICK_POCKET)
  local n = spellName(id)
  return pickName ~= nil and n ~= nil and readable(n) and n == pickName
end

local sentGuid, pickedAt
local WATCHED = { "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED", "UI_ERROR_MESSAGE", "LOOT_OPENED", "LOOT_READY", "LOOT_CLOSED",
  "PLAYER_TARGET_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED" }

-- events ---------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    onPortrait = makeX(34)
    onPlate = makeX(22)
    if not isRogue() then
      for _, e in ipairs(WATCHED) do pcall(ev.UnregisterEvent, ev, e) end
      return
    end
  elseif event == "UNIT_SPELLCAST_SENT" then
    -- (unit, target name, castGUID, spellID): the target is remembered now, in case it changes
    local unit, _, _, spellID = ...
    if unit == "player" and isPickPocket(spellID) then
      sentGuid = guidOf("target")
      debug("cast sent, target GUID " .. tostring(sentGuid or "unreadable"))
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, spellID = ...
    if unit ~= "player" then return end
    debug("spell succeeded: " .. (readable(spellID) and tostring(spellID) or "secret id"))
    if isPickPocket(spellID) then
      pickedAt = GetTime()
      mark("target", sentGuid)
      -- counted for the pickpocketing figures
      local s = ns.Session()
      if s and not s.paused then
        s.picks = (s.picks or 0) + 1
        if ns.char.run then ns.char.run.picks = (ns.char.run.picks or 0) + 1 end
        ns.Refresh()
      end
    end
  elseif event == "LOOT_CLOSED" then
    if ns.LootContext() == "pick" then ns.EndLootContext() end
  elseif event == "LOOT_OPENED" or event == "LOOT_READY" then
    -- the pockets' loot window: its source is the creature that was robbed
    if not (pickedAt and GetTime() - pickedAt < 3) then return end
    ns.SetLootContext("pick")
    if GetLootSourceInfo and GetNumLootItems and GetNumLootItems() > 0 then
      local g = GetLootSourceInfo(1)
      if type(g) == "string" and readable(g) then mark(nil, g) end
    end
  elseif event == "UI_ERROR_MESSAGE" then
    local _, msg = ...
    if type(msg) ~= "string" or not readable(msg) then debug("error message unreadable") return end
    if msg == ERR_ALREADY_PICKPOCKETED or msg == SPELL_FAILED_TARGET_NO_POCKETS
      or (ERR_ALREADY_PICKPOCKETED and msg:find(ERR_ALREADY_PICKPOCKETED, 1, true))
      or (SPELL_FAILED_TARGET_NO_POCKETS and msg:find(SPELL_FAILED_TARGET_NO_POCKETS, 1, true)) then
      debug("error: " .. msg)
      mark("target")
    end
  elseif event == "NAME_PLATE_UNIT_ADDED" then
    -- a robbed creature coming back into view gets its (new) plate marked again
    local unit = ...
    local plate = unit and plateOf(unit)
    if plate then
      local g = guidOf(unit)
      if g and robbed[g] then
        robbedPlates[plate] = GetTime()
      elseif not g and UnitTokenFromGUID then
        for rg in pairs(robbed) do
          local ok, tok = pcall(UnitTokenFromGUID, rg)
          if ok and type(tok) == "string" and readable(tok) and same(tok, unit) then
            robbedPlates[plate] = GetTime()
            debug("robbed creature back in view")
            break
          end
        end
      end
    end
    ns.UpdatePickMark()
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    -- the plate goes back to the game, which gives it to another creature later
    local unit = ...
    local plate = unit and plateOf(unit)
    if plate then robbedPlates[plate] = nil end
    ns.UpdatePickMark()
  else -- target or nameplates changed
    ns.UpdatePickMark()
  end
end)
ev:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs(WATCHED) do
  pcall(ev.RegisterEvent, ev, e)
end
