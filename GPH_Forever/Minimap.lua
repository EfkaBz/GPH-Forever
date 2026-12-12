-- GPH (Forever): minimap button, the game's own look: the round gold border, nothing else
local _, ns = ...
local L, S = ns.L, ns.Skin

local btn

local function place()
  local a = math.rad(ns.db.minimap.angle or 215)
  local r = (Minimap:GetWidth() / 2) + 10
  btn:ClearAllPoints()
  btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

function ns.UpdateMinimap()
  if not btn then return end
  btn:SetShown(not ns.db.minimap.hide)
end

function ns.InitMinimap()
  if not Minimap then return end
  btn = CreateFrame("Button", "GPHForeverMinimapButton", Minimap)
  btn:SetSize(31, 31)
  btn:SetFrameStrata("MEDIUM")
  btn:SetFrameLevel(8)
  btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  btn:RegisterForDrag("LeftButton")
  btn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  local icon = btn:CreateTexture(nil, "ARTWORK")
  icon:SetSize(20, 20)
  icon:SetPoint("TOPLEFT", 7, -5)
  icon:SetTexture(ns.ADDON_ICON)
  icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)

  local border = btn:CreateTexture(nil, "OVERLAY")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

  btn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then
      ns.SetOpt("showMini", not ns.db.showMini)
      ns.ApplyMini()
    else
      ns.ToggleMain()
    end
  end)
  btn:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local px, py = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      ns.db.minimap.angle = math.deg(math.atan2(py / scale - my, px / scale - mx))
      place()
    end)
  end)
  btn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine(L.TITLE, 1, 0.82, 0)
    local st = ns.Stats()
    GameTooltip:AddDoubleLine(L.GPH_NOW:format(ns.db.rateWindow), st.now and ns.Coins(st.now, true) or L.WAITING, 1, 1, 1, 1, 1, 1)
    GameTooltip:AddDoubleLine(L.TOTAL, ns.Coins(st.total, true), 1, 1, 1, 1, 1, 1)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.MM_LEFT, 0.7, 0.7, 0.7)
    GameTooltip:AddLine(L.MM_RIGHT, 0.7, 0.7, 0.7)
    GameTooltip:AddLine(L.MM_DRAG, 0.7, 0.7, 0.7)
    S.ShowTip()
  end)
  btn:SetScript("OnLeave", function() GameTooltip:Hide() end)

  place()
  ns.UpdateMinimap()
end
