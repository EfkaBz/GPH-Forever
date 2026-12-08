-- GPH (Forever): the addon's entries in the game's menus
-- • the addons menu (button at the top right of the minimap), there even when the minimap button is hidden
-- • its page in the game's options (Esc > Options > AddOns): icon, name, version, where the settings
--   are, and a button that closes the game's options and opens the addon window
local ADDON, ns = ...
local L, S = ns.L, ns.Skin

-- the addons menu -----------------------------------------------------------
function ns.InitCompartment()
  if not (AddonCompartmentFrame and AddonCompartmentFrame.RegisterAddon) then return end
  AddonCompartmentFrame:RegisterAddon({
    text = L.TITLE,
    icon = ns.LOGO,
    notCheckable = true,
    func = function() ns.ToggleMain() end,
    funcOnEnter = function(menuButton)
      GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
      GameTooltip:AddLine(L.TITLE, 1, 0.82, 0)
      local st = ns.Stats()
      GameTooltip:AddDoubleLine(L.GPH_NOW:format(ns.db.rateWindow), st.now and ns.Coins(st.now, true) or L.WAITING, 1, 1, 1, 1, 1, 1)
      GameTooltip:AddDoubleLine(L.TOTAL, ns.Coins(st.total, true), 1, 1, 1, 1, 1, 1)
      GameTooltip:AddLine(" ")
      GameTooltip:AddLine(L.MM_CLICK, 0.7, 0.7, 0.7)
      GameTooltip:Show()
    end,
    funcOnLeave = function() GameTooltip:Hide() end,
  })
end

-- the game's options ----------------------------------------------------------
local function closeGameSettings()
  if SettingsPanel and SettingsPanel:IsShown() then
    if SettingsPanel.Close then SettingsPanel:Close(true) else HideUIPanel(SettingsPanel) end
  end
  if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
  if GameMenuFrame and GameMenuFrame:IsShown() then HideUIPanel(GameMenuFrame) end
end

local function buildSettingsPanel(panel)
  local icon = panel:CreateTexture(nil, "ARTWORK")
  icon:SetSize(48, 48)
  icon:SetPoint("TOPLEFT", 16, -16)
  icon:SetTexture(ns.LOGO)

  local title = S.Text(panel, "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -6)
  title:SetText(L.TITLE)
  local version = S.Text(panel, "GameFontDisableSmall")
  version:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
  version:SetText("v" .. ns.VERSION)

  local hint = S.Text(panel, "GameFontHighlight")
  hint:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -18)
  hint:SetPoint("RIGHT", panel, "RIGHT", -16, 0)
  hint:SetWordWrap(true)
  hint:SetText(L.SETTINGS_HINT)

  local open = S.Button(panel, L.SETTINGS_OPEN, 200, 26, function()
    closeGameSettings()
    ns.OpenTab("options")
  end)
  open:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", 0, -14)
end

local panel = CreateFrame("Frame")
panel.name = L.TITLE
panel:SetScript("OnShow", function(self)
  if not self.built then self.built = true; buildSettingsPanel(self) end -- built late: the addon is loaded
end)
if Settings and Settings.RegisterCanvasLayoutCategory then
  local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
  Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
  InterfaceOptions_AddCategory(panel)
end
