-- GPH (Forever): mini window. A small dark panel with a thin gold border: the GPH, the totals,
-- the forecasts and what you've looted with its vendor and auction prices.
local _, ns = ...
local L, S = ns.L, ns.Skin

local WIDTH = 390
local ROW = 16
local COLS = { -140, -72, -4 } -- vendor, auction, disenchant (right edges)
local mini
local rows = {}
local GRAPH_H = 78
local FOOT_H = 26 -- the session buttons at the bottom

local function pair(parent, y, label, big)
  local l = S.Text(parent, "GameFontNormalSmall")
  l:SetPoint("TOPLEFT", 10, y)
  l:SetText(label or "")
  local v = S.Text(parent, big and "GameFontHighlight" or "GameFontHighlightSmall", "RIGHT")
  v:SetPoint("TOPRIGHT", -10, y)
  return l, v
end

function ns.InitMini()
  mini = CreateFrame("Frame", "GPHForeverMini", UIParent)
  mini:SetSize(WIDTH, 120)
  mini:SetFrameStrata("MEDIUM")
  mini:SetClampedToScreen(true)
  mini:EnableMouse(true)
  S.Panel(mini)
  mini:Hide()
  S.LoadPosition(mini, "mini", "RIGHT", UIParent, "RIGHT", -60, 80)

  -- header: icon, title, play clock, pause, close
  local head = CreateFrame("Frame", nil, mini)
  head:SetPoint("TOPLEFT", 6, -5)
  head:SetPoint("TOPRIGHT", -6, -5)
  head:SetHeight(20)
  local ic = head:CreateTexture(nil, "ARTWORK")
  ic:SetSize(16, 16)
  ic:SetPoint("LEFT", 2, 0)
  ic:SetTexture(ns.ADDON_ICON)
  ic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local title = S.Text(head, "GameFontNormal")
  title:SetPoint("LEFT", ic, "RIGHT", 5, 0)
  title:SetText("GPH")

  local close = CreateFrame("Button", nil, head, "UIPanelCloseButton")
  close:SetSize(22, 22)
  close:SetPoint("RIGHT", 4, 0)
  close:SetScript("OnClick", function()
    ns.SetOpt("showMini", false)
    ns.ApplyMini()
  end)
  local open = S.Button(head, "+", 22, 18, function() ns.ToggleMain() end)
  open:SetPoint("RIGHT", close, "LEFT", -2, 0)

  -- reset the dungeons (alone or as group leader, from outside: the game says if it can't)
  StaticPopupDialogs["GPH_FOREVER_RESET_INST"] = {
    text = ns.R("CONFIRM_RESET_INST"), button1 = YES, button2 = NO,
    OnAccept = function() if ResetInstances then ResetInstances() end end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
  local reset = S.Button(head, L.RESET_INST, 96, 18, function()
    StaticPopup_Show("GPH_FOREVER_RESET_INST")
  end)
  reset:SetPoint("RIGHT", open, "LEFT", -2, 0)
  reset:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L.RESET_INST, 1, 0.82, 0)
    GameTooltip:AddLine(L.RESET_INST_TIP, 1, 1, 1, true)
    S.ShowTip()
  end)
  reset:HookScript("OnLeave", function() GameTooltip:Hide() end)

  S.Draggable(mini, { head, mini }, function(f) S.SavePosition(f, "mini") end)

  local y = -28
  mini.clockL, mini.clock = pair(mini, y, L.PLAYTIME); y = y - 14
  mini.nowL, mini.now = pair(mini, y, "", true); y = y - 16
  mini.avgL, mini.avg = pair(mini, y, L.GPH_AVG); y = y - 14
  mini.totalL, mini.total = pair(mini, y, L.TOTAL); y = y - 14
  mini.hourL, mini.hour = pair(mini, y, ""); y = y - 14
  mini.sessL, mini.sess = pair(mini, y, ""); y = y - 18

  -- the gold goal (when there's one): a line and a thin bar, the rest moves down under it
  mini.goalL, mini.goal = pair(mini, y + 4, "")
  mini.goalBar = ns.CreateGoalBar(mini, 6)
  mini.goalBar:SetPoint("TOPLEFT", 10, y - 10)
  mini.goalBar:SetPoint("TOPRIGHT", -10, y - 10)

  -- the GPH curve (optional): the loot list moves down under it
  mini.graph = ns.CreateMiniGraph(mini, GRAPH_H)
  mini.baseTop = y

  -- loot list
  local rule = mini:CreateTexture(nil, "ARTWORK")
  rule:SetHeight(1)
  rule:SetColorTexture(0.6, 0.5, 0.2, 0.7)
  mini.rule = rule
  local list = CreateFrame("Frame", nil, mini)
  list:SetHeight(1)
  mini.list = list

  local hd = S.Text(list, "GameFontNormalSmall")
  hd:SetPoint("TOPLEFT", 2, 0)
  hd:SetText(L.COL_ITEM)
  local hv = S.Text(list, "GameFontNormalSmall", "RIGHT")
  hv:SetPoint("TOPRIGHT", COLS[1], 0)
  hv:SetText(L.COL_VENDOR)
  local ha = S.Text(list, "GameFontNormalSmall", "RIGHT")
  ha:SetPoint("TOPRIGHT", COLS[2], 0)
  ha:SetText(L.COL_AH)
  local hde = S.Text(list, "GameFontNormalSmall", "RIGHT")
  hde:SetPoint("TOPRIGHT", COLS[3], 0)
  hde:SetText(L.COL_DE)
  mini.header = { hd, hv, ha, hde }
  mini.more = S.Text(list, "GameFontDisableSmall")
  mini.empty = S.Text(list, "GameFontDisableSmall")
  mini.empty:SetText(L.NO_LOOT)

  local foot = CreateFrame("Frame", nil, mini)
  foot:SetPoint("BOTTOMLEFT", 8, 6)
  foot:SetPoint("BOTTOMRIGHT", -8, 6)
  foot:SetHeight(20)
  local newS = S.Button(foot, L.NEW_SESSION_SHORT, 150, 20, function()
    if StaticPopup_Show and StaticPopupDialogs["GPH_FOREVER_RESET"] then StaticPopup_Show("GPH_FOREVER_RESET") else ns.Reset() end
  end)
  newS:SetPoint("LEFT")
  mini.pause = S.Button(foot, L.START, 150, 20, function() ns.TogglePause() end)
  mini.pause:SetPoint("RIGHT")
  mini.pause:HookScript("OnEnter", function(self)
    if not ns.IsWaiting() then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L.START, 1, 0.82, 0)
    GameTooltip:AddLine(L.START_TIP, 1, 1, 1, true)
    S.ShowTip()
  end)
  mini.pause:HookScript("OnLeave", function() GameTooltip:Hide() end)
  -- a glow on the Start button while the session waits
  local glow = mini.pause:CreateTexture(nil, "OVERLAY")
  glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Glow")
  glow:SetTexCoord(0, 0.75, 0, 0.609375)
  glow:SetBlendMode("ADD")
  glow:SetPoint("TOPLEFT", -10, 8)
  glow:SetPoint("BOTTOMRIGHT", 10, -8)
  glow:SetAlpha(0)
  mini.startGlow = glow
  local t = 0
  foot:SetScript("OnUpdate", function(_, dt)
    if not ns.IsWaiting() then
      if glow:GetAlpha() > 0 then glow:SetAlpha(0) end
      return
    end
    t = t + dt
    glow:SetAlpha(0.35 + 0.35 * math.sin(t * 3))
  end)

  mini.head, mini.resetBtn = head, reset
  if ns.InitLockButton then ns.InitLockButton(mini) end

  -- the lockbox button is a secure button: while in combat the window can't move, resize, show
  -- or hide, so those wait for the end of the fight
  local cev = CreateFrame("Frame")
  cev:RegisterEvent("PLAYER_REGEN_DISABLED")
  cev:RegisterEvent("PLAYER_REGEN_ENABLED")
  cev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
      mini.locked = true
      mini:StopMovingOrSizing()
    else
      ns.ApplyMini()
    end
  end)

  ns.ApplyMini()
end

function ns.ApplyMini()
  if not mini then return end
  if InCombatLockdown() then ns.Refresh(); return end
  mini.locked = ns.db.miniLocked
  if ns.db.showMini then
    if not mini:IsShown() then mini:Show(); S.AnimateOpen(mini) end
  elseif mini:IsShown() then
    S.Close(mini)
  end
  ns.Refresh()
end

function ns.PaintMini()
  if not (mini and mini:IsShown()) then return end
  local st = ns.Stats()
  local state = ns.IsWaiting() and (" |cffff9933" .. L.WAITING_START .. "|r")
    or ns.IsPaused() and (" |cffff6060" .. L.PAUSED .. "|r") or ns.IsAFK() and (" |cffff9933AFK|r") or ""
  mini.clock:SetText(ns.Clock(st.secs, true) .. state)
  mini.pause:SetText(ns.IsWaiting() and ("|cff40ff40" .. L.START .. "|r") or ns.IsPaused() and L.RESUME or L.PAUSE)
  mini.nowL:SetText(L.GPH_NOW:format(ns.db.rateWindow))
  mini.now:SetText(st.now and ns.Coins(st.now, true) or ("|cffa0a0a0" .. L.WAITING .. "|r"))
  mini.avg:SetText(st.avg and ns.Coins(st.avg, true, 10) or "-")
  mini.total:SetText(ns.Coins(st.total, true, 10))
  mini.hourL:SetText(L.HOUR_NOW:format(st.hourIndex))
  mini.hour:SetText(st.hourForecast and L.HOUR_FMT:format(ns.Coins(st.hourSoFar, true, 10), ns.Coins(st.hourForecast, true, 10))
    or ns.Coins(st.hourSoFar, true, 10))
  mini.sessL:SetText(L.SESSION_END:format(ns.Clock(st.target)))
  if st.sessionOver then
    mini.sess:SetText(L.SESSION_OVER:format(ns.Coins(st.total, true, 10)))
  else
    mini.sess:SetText(st.sessionForecast and L.SESSION_FMT:format(ns.Coins(st.sessionForecast, true, 10)) or "-")
  end

  -- the curve, then the list under it
  local y = mini.baseTop
  local g = ns.GoalStats(st)
  mini.goalL:SetShown(g ~= nil)
  mini.goal:SetShown(g ~= nil)
  mini.goalBar:SetShown(g ~= nil)
  if g then
    mini.goalL:SetText(L.GOAL_SHORT:format(ns.Coins(g.goal, true, 10)))
    mini.goal:SetText(("%d%%  -  "):format(math.floor(math.min(1, g.money / g.goal) * 100)) .. ns.GoalTime(g))
    mini.goalBar:Set(g)
    y = y - 22
  end
  if mini.graphY ~= y then
    mini.graphY = y
    mini.graph:ClearAllPoints()
    mini.graph:SetPoint("TOPLEFT", 6, y + 2)
    mini.graph:SetPoint("TOPRIGHT", -6, y + 2)
  end
  if ns.db.miniGraph then
    mini.graph:Show()
    mini.graph:Paint()
    y = y - GRAPH_H - 2
  else
    mini.graph:Hide()
  end
  if mini.listY ~= y then
    mini.listY = y
    mini.rule:ClearAllPoints()
    mini.rule:SetPoint("TOPLEFT", 8, y)
    mini.rule:SetPoint("TOPRIGHT", -8, y)
    mini.list:ClearAllPoints()
    mini.list:SetPoint("TOPLEFT", 8, y - 4)
    mini.list:SetPoint("TOPRIGHT", -8, y - 4)
    mini.listTop = y - 4
  end

  -- the most valuable items
  local max = ns.db.miniRows or 8
  local list = max > 0 and ns.LootList() or {}
  local shownN = math.min(#list, max)
  for _, fs in ipairs(mini.header) do fs:SetShown(max > 0) end
  for i = 1, shownN do
    local e = list[i]
    local row = rows[i]
    if not row then
      row = ns.LootRow(mini.list, ROW, COLS, true)
      row:SetPoint("TOPLEFT", 0, -14 - (i - 1) * ROW)
      row:SetPoint("RIGHT", mini.list, "RIGHT")
      rows[i] = row
    end
    row:Set(e, { ns.PriceText(e.vendor, "vendor", e, 10), ns.PriceText(e.ahNet, "ah", e, 10), ns.PriceText(e.de, "de", e, 10) })
  end
  for i = shownN + 1, #rows do rows[i]:Hide() end
  local h = 0
  if max > 0 then
    h = 14 + shownN * ROW
    mini.empty:SetShown(#list == 0)
    mini.empty:ClearAllPoints()
    mini.empty:SetPoint("TOPLEFT", 2, -h)
    if #list == 0 then h = h + 14 end
    local extra = #list - shownN
    mini.more:SetShown(extra > 0)
    if extra > 0 then
      mini.more:ClearAllPoints()
      mini.more:SetPoint("TOPLEFT", 2, -h - 1)
      mini.more:SetText(("+%d ..."):format(extra))
      h = h + 14
    end
  else
    mini.empty:Hide()
    mini.more:Hide()
  end
  if not InCombatLockdown() then mini:SetHeight(-mini.listTop + h + 8 + FOOT_H) end
end
