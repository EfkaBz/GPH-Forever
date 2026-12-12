-- GPH (Forever): skin. The Forever theme only: the game's own interface (as in Dungeon Quests
-- Forever and Books on map's Forever theme): a portrait window with the addon icon in the round,
-- title and version in the top strip, red close cross, a row of controls under the title, a
-- parchment page with a dark gold-bordered box for the content, small panels on a dark
-- background with a thin gold border, and the game's buttons and check boxes.
local ADDON, ns = ...

local S = {}
ns.Skin = S

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\adds\\UI\\"
S.GOLD = { 1, 0.82, 0, 1 }
S.MUTED = { 0.66, 0.62, 0.52, 1 }
S.RULE = { 0.6, 0.5, 0.2, 1 }

local SMALL = { -- small panels: dark dialog, thin gold border
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
  tile = true, tileSize = 32, edgeSize = 16,
  insets = { left = 4, right = 4, top = 4, bottom = 4 },
}
local DIALOG = {
  bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
  edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
  tile = true, tileSize = 32, edgeSize = 24,
  insets = { left = 6, right = 6, top = 6, bottom = 6 },
}

-- sets a game backdrop on any frame (the backdrop mixin is added when the frame has none)
local function backdrop(f, def, bg, border)
  if not f.SetBackdrop then
    if not (Mixin and BackdropTemplateMixin) then return end
    Mixin(f, BackdropTemplateMixin)
    f:HookScript("OnSizeChanged", f.OnBackdropSizeChanged)
  end
  f:SetBackdrop(def)
  f:SetBackdropColor(unpack(bg or { 1, 1, 1, 1 }))
  f:SetBackdropBorderColor(unpack(border or { 1, 1, 1, 1 }))
end
function S.Panel(f) backdrop(f, SMALL, { 1, 1, 1, 0.95 }) end

-- animations ---------------------------------------------------------------
local tweens = {}
local driver = CreateFrame("Frame")
local function outCubic(p) p = 1 - p return 1 - p * p * p end
driver:SetScript("OnUpdate", function(_, dt)
  local any = false
  for key, t in pairs(tweens) do
    any = true
    t.el = t.el + dt
    local p = math.min(1, t.el / t.dur)
    t.set(t.from + (t.to - t.from) * outCubic(p), p)
    if p >= 1 then
      tweens[key] = nil
      if t.done then t.done() end
    end
  end
  if not any then driver:Hide() end
end)
function S.Tween(key, t)
  t.el = 0
  tweens[key] = t
  driver:Show()
end
function S.StopTween(key) tweens[key] = nil end

-- opening: fade in with a short rise
function S.AnimateOpen(f)
  local p, rel, rp, x, y = f:GetPoint(1)
  if not p then return end
  f:SetAlpha(0)
  S.Tween(f, { dur = 0.25, from = 0, to = 1, set = function(v)
    f:SetAlpha(v)
    f:ClearAllPoints()
    f:SetPoint(p, rel, rp, x, y - 10 * (1 - v))
  end })
end
-- closing: quick fade, then hide
function S.Close(f)
  if not f:IsShown() then return end
  local p, rel, rp, x, y = f:GetPoint(1)
  S.Tween(f, { dur = 0.15, from = f:GetAlpha(), to = 0, set = function(v) f:SetAlpha(v) end,
    done = function()
      f:Hide()
      f:SetAlpha(1)
      if p then f:ClearAllPoints(); f:SetPoint(p, rel, rp, x, y) end
    end })
end
-- a region fades towards an alpha on hover
function S.HoverFade(frame, region, alpha)
  region:SetAlpha(0)
  frame:HookScript("OnEnter", function() S.Tween(region, { dur = 0.15, from = region:GetAlpha(), to = alpha or 1, set = function(v) region:SetAlpha(v) end }) end)
  frame:HookScript("OnLeave", function() S.Tween(region, { dur = 0.25, from = region:GetAlpha(), to = 0, set = function(v) region:SetAlpha(v) end }) end)
end

-- 9-slice texture around a region ------------------------------------------
local POINTS = {
  { "TOPLEFT" }, { "TOP" }, { "TOPRIGHT" }, { "LEFT" }, { "CENTER" }, { "RIGHT" },
  { "BOTTOMLEFT" }, { "BOTTOM" }, { "BOTTOMRIGHT" },
}
local function slice9(f, file, size, margin, cs, layer, sub, rel)
  local m = margin / size
  local u = { 0, m, 1 - m, 1 }
  local tex = {}
  for i, p in ipairs(POINTS) do
    local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
    local t = f:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(file)
    t:SetTexCoord(u[col + 1], u[col + 2], u[row + 1], u[row + 2])
    tex[p[1]] = t
  end
  for _, k in ipairs({ "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }) do
    tex[k]:SetSize(cs, cs); tex[k]:SetPoint(k, rel or f, k)
  end
  tex.TOP:SetPoint("TOPLEFT", tex.TOPLEFT, "TOPRIGHT"); tex.TOP:SetPoint("BOTTOMRIGHT", tex.TOPRIGHT, "BOTTOMLEFT")
  tex.BOTTOM:SetPoint("TOPLEFT", tex.BOTTOMLEFT, "TOPRIGHT"); tex.BOTTOM:SetPoint("BOTTOMRIGHT", tex.BOTTOMRIGHT, "BOTTOMLEFT")
  tex.LEFT:SetPoint("TOPLEFT", tex.TOPLEFT, "BOTTOMLEFT"); tex.LEFT:SetPoint("BOTTOMRIGHT", tex.BOTTOMLEFT, "TOPRIGHT")
  tex.RIGHT:SetPoint("TOPLEFT", tex.TOPRIGHT, "BOTTOMLEFT"); tex.RIGHT:SetPoint("BOTTOMRIGHT", tex.BOTTOMRIGHT, "TOPRIGHT")
  tex.CENTER:SetPoint("TOPLEFT", tex.TOPLEFT, "BOTTOMRIGHT"); tex.CENTER:SetPoint("BOTTOMRIGHT", tex.BOTTOMRIGHT, "TOPLEFT")
  return tex
end

-- window -------------------------------------------------------------------
local HEADER = 60

local function atlasExists(name)
  return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- spellbook page behind the window, from `top` px under its top edge
local function parchment(f, top)
  local page = f:CreateTexture(nil, "BACKGROUND", nil, 2)
  page:SetPoint("TOPLEFT", 6, -top)
  page:SetPoint("BOTTOMRIGHT", -6, 6)
  if atlasExists("spellbook-background-evergreen-left") then
    page:SetAtlas("spellbook-background-evergreen-left")
  else
    page:SetTexture("Interface\\Spellbook\\Spellbook-Page-1")
    page:SetTexCoord(0, 0.86, 0, 0.9)
  end
  return page
end

function S.Window(name, width, height, title)
  local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "PortraitFrameTemplate")
  if not ok or not f then -- (template missing: the gold-bordered dialog box)
    f = CreateFrame("Frame", name, UIParent)
    backdrop(f, DIALOG)
    f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    f.CloseButton:SetPoint("TOPRIGHT", -4, -4)
  end
  f:SetSize(width, height)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:SetFrameStrata("MEDIUM")
  f:SetToplevel(true)

  -- portrait: the addon icon, cut round
  local tex = (f.PortraitContainer and f.PortraitContainer.portrait) or f.portrait
  if not tex then
    tex = f:CreateTexture(nil, "OVERLAY")
    tex:SetSize(58, 58)
    tex:SetPoint("TOPLEFT", -5, 7)
  end
  tex:SetTexture(ns.ADDON_ICON)
  if tex.SetMask then pcall(tex.SetMask, tex, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end

  -- title and version in the strip along the top
  f.title = f.TitleText or (f.TitleContainer and f.TitleContainer.TitleText)
  if not f.title then
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOP", 0, -5)
  end
  f.title:SetText(title or "")

  f.dragStrip = CreateFrame("Frame", nil, f)
  f.dragStrip:SetPoint("TOPLEFT", 58, 0)
  f.dragStrip:SetPoint("TOPRIGHT", -28, 0)
  f.dragStrip:SetHeight(22)

  -- parchment page and the dark gold-bordered box the content sits in
  parchment(f, HEADER)
  f.inset = CreateFrame("Frame", nil, f)
  f.inset:SetPoint("TOPLEFT", 8, -(HEADER + 2))
  f.inset:SetPoint("BOTTOMRIGHT", -8, 8)
  for _, t in pairs(slice9(f, MEDIA .. "RoundFill", 64, 16, 8, "BACKGROUND", 3, f.inset)) do
    t:SetVertexColor(0.03, 0.025, 0.02, 0.88)
  end
  for _, t in pairs(slice9(f, MEDIA .. "RoundEdge", 64, 16, 8, "BACKGROUND", 4, f.inset)) do
    t:SetVertexColor(0.6, 0.5, 0.2, 0.9)
  end

  -- row of controls under the title, right of the portrait
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT", 58, -22)
  bar:SetPoint("TOPRIGHT", -6, -22)
  bar:SetHeight(HEADER - 24)
  f.titleBar = bar

  -- the template's close button goes through HideUIPanel (blocked in combat)
  f.close = f.CloseButton
  f.close:SetScript("OnClick", function() S.Close(f) end)
  f:HookScript("OnShow", function(self) S.AnimateOpen(self) end)
  return f
end

-- moves a frame by its handles; onStop(f) after moving
function S.Draggable(f, handles, onStop)
  f:SetMovable(true)
  for _, h in ipairs(handles) do
    h:EnableMouse(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", function()
      if f.locked then return end
      S.StopTween(f); f:SetAlpha(1); f:StartMoving()
    end)
    h:SetScript("OnDragStop", function()
      f:StopMovingOrSizing()
      if onStop then onStop(f) end
    end)
  end
end

function S.SavePosition(f, key)
  local p, _, rp, x, y = f:GetPoint(1)
  ns.db.pos = ns.db.pos or {}
  ns.db.pos[key] = { p, rp, x, y }
end
function S.LoadPosition(f, key, ...)
  local pos = ns.db.pos and ns.db.pos[key]
  f:ClearAllPoints()
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint(...) end
end

-- fonts --------------------------------------------------------------------
-- the game's font object, or a copy of it in the font of the chosen language when the client's
-- fonts can't write that language (a Russian, Korean or Chinese language on another client)
local fontCopies = {}
local function fontIn(template, path)
  local base = _G[template] or GameFontHighlight
  if not path then return base end
  local key = template .. path
  if not fontCopies[key] then
    local f = CreateFont("GPHForeverFont" .. (#fontCopies + 1) .. template)
    fontCopies[#fontCopies + 1] = f
    f:CopyFontObject(base)
    local _, size, flags = base:GetFont()
    f:SetFont(path, size or 12, flags or "")
    fontCopies[key] = f
  end
  return fontCopies[key]
end
function S.Font(template) return fontIn(template, ns.FONT) end

-- shows the game tooltip; its lines take the chosen language's font when the game's can't write
-- it, and get their own font back when the tooltip is cleared or hidden
local tipFonts = {}
local function restoreTip()
  for fs, f in pairs(tipFonts) do fs:SetFontObject(f) end
  wipe(tipFonts)
end
function S.ShowTip(tip)
  tip = tip or GameTooltip
  tip:Show()
  local name = tip:GetName()
  if not (ns.FONT and name) then return end
  if not tip.gphTipHooked then
    tip.gphTipHooked = true
    tip:HookScript("OnHide", restoreTip)
    if tip:HasScript("OnTooltipCleared") then tip:HookScript("OnTooltipCleared", restoreTip) end
  end
  for i = 1, tip:NumLines() do
    for _, side in ipairs({ "Left", "Right" }) do
      local fs = _G[name .. "Text" .. side .. i]
      if fs then
        local obj = fs:GetFontObject()
        if obj and not tipFonts[fs] then tipFonts[fs] = obj end
        local _, size, flags = fs:GetFont()
        fs:SetFont(ns.FONT, size or 12, flags or "")
      end
    end
  end
  tip:Show() -- re-measures the lines in the new font
end

-- widgets ------------------------------------------------------------------
function S.Text(parent, template, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fs:SetFontObject(S.Font(template or "GameFontHighlight"))
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

-- section header: gold label with a gold line fading to the right
function S.Section(parent, text)
  local h = CreateFrame("Frame", nil, parent)
  h:SetHeight(20)
  h.label = S.Text(h, "GameFontNormal")
  h.label:SetPoint("LEFT", 2, 1)
  h.label:SetText(text or "")
  local line = h:CreateTexture(nil, "ARTWORK")
  line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
  line:SetColorTexture(1, 1, 1, 1)
  if line.SetGradient and CreateColor then
    line:SetGradient("HORIZONTAL", CreateColor(0.8, 0.65, 0.2, 0.8), CreateColor(0.8, 0.65, 0.2, 0))
  else
    line:SetVertexColor(0.8, 0.65, 0.2, 0.5)
  end
  return h
end

-- the game's red panel button; a text too wide for it takes the small font
function S.Button(parent, text, width, height, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width or 120, height or 22)
  b.fitWidth = (width or 120) - 8
  local setText = b.SetText
  function b:SetText(t)
    self:SetNormalFontObject(S.Font("GameFontNormal"))
    setText(self, t or "")
    local fs = self:GetFontString()
    local small = fs and fs:GetStringWidth() > self.fitWidth
    self:SetNormalFontObject(S.Font(small and "GameFontNormalSmall" or "GameFontNormal"))
    self:SetHighlightFontObject(S.Font(small and "GameFontHighlightSmall" or "GameFontHighlight"))
    self:SetDisabledFontObject(S.Font(small and "GameFontDisableSmall" or "GameFontDisable"))
  end
  b:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

-- the game's check box with its label; get() / set(v)
function S.Check(parent, label, get, set)
  local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
  c:SetSize(26, 26)
  local fs = c.Text or c.text
  if not fs then
    fs = c:CreateFontString(nil, "OVERLAY")
    fs:SetPoint("LEFT", c, "RIGHT", 2, 1)
  end
  fs:SetFontObject(S.Font("GameFontHighlight"))
  fs:SetText(label)
  c.label = fs
  c.Sync = function(self) self:SetChecked(get() and true or false) end
  c:SetScript("OnClick", function(self)
    if PlaySound and SOUNDKIT then PlaySound(self:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF) end
    set(self:GetChecked() and true or false)
  end)
  c:Sync()
  return c
end

-- a value with - and + buttons (the game's small arrow buttons)
function S.Stepper(parent, label, getText, onStep)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(24)
  f.label = S.Text(f, "GameFontHighlight")
  f.label:SetPoint("LEFT", 4, 0)
  f.label:SetText(label)
  local plus = CreateFrame("Button", nil, f)
  plus:SetSize(24, 24)
  plus:SetPoint("RIGHT", 0, 0)
  plus:SetNormalTexture("Interface\\Buttons\\UI-PlusButton-Up")
  plus:SetPushedTexture("Interface\\Buttons\\UI-PlusButton-Down")
  plus:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
  local minus = CreateFrame("Button", nil, f)
  minus:SetSize(24, 24)
  minus:SetNormalTexture("Interface\\Buttons\\UI-MinusButton-Up")
  minus:SetPushedTexture("Interface\\Buttons\\UI-MinusButton-Down")
  minus:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight", "ADD")
  f.value = S.Text(f, "GameFontNormal", "CENTER")
  f.value:SetWidth(70)
  f.value:SetPoint("RIGHT", plus, "LEFT", -2, 0)
  minus:SetPoint("RIGHT", f.value, "LEFT", -2, 0)
  f.Sync = function() f.value:SetText(getText()) end
  plus:SetScript("OnClick", function() onStep(1); f.Sync() end)
  minus:SetScript("OnClick", function() onStep(-1); f.Sync() end)
  f.Sync()
  return f
end

-- scroll frame with the game's scroll bar; returns the frame and its content
function S.Scroll(parent)
  local ok, sf = pcall(CreateFrame, "ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
  if not ok or not sf then
    sf = CreateFrame("ScrollFrame", nil, parent)
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(self, d)
      local v = math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - d * 40))
      self:SetVerticalScroll(v)
    end)
  end
  local content = CreateFrame("Frame", nil, sf)
  content:SetSize(1, 1)
  sf:SetScrollChild(content)
  sf:HookScript("OnSizeChanged", function(self, w) content:SetWidth(w) end)
  return sf, content
end

-- a thin highlight behind a hovered row, fading in and out
function S.RowHighlight(row)
  local hl = row:CreateTexture(nil, "BACKGROUND")
  hl:SetAllPoints()
  hl:SetColorTexture(1, 0.82, 0, 0.12)
  S.HoverFade(row, hl, 1)
end

-- language menu -------------------------------------------------------------
-- a small game button with the active language ("FR"...); its menu lists Auto and every
-- language, each written in its own alphabet. Picking another one asks to reload the interface
-- (texts and windows are made at load).
local function langFont(code)
  if code == "auto" then return GameFontHighlightSmall end
  return fontIn("GameFontHighlightSmall", ns.FontFor(code))
end

-- a text the game's own fonts can write (popup, menu title, tooltip): in the client's language
-- when the chosen one needs another alphabet
local function readable(k) return ns.R(k) end

local function pickLanguage(value)
  if (ns.db.lang or "auto") == value then return end
  StaticPopupDialogs.GPH_FOREVER_RELOAD = {
    text = readable("RELOAD_LANG"), button1 = OKAY, button2 = CANCEL,
    OnAccept = function() ns.db.lang = value ~= "auto" and value or nil; ReloadUI() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
  StaticPopup_Show("GPH_FOREVER_RELOAD")
end

local function menuEntries()
  local list = { { "auto", readable("LANG_AUTO_LONG") } }
  for _, l in ipairs(ns.LANGS) do list[#list + 1] = { l[1], l[3] } end
  return list
end

local dropdown
local function openMenu(anchor)
  local current = ns.db.lang or "auto"
  if UIDropDownMenu_Initialize and ToggleDropDownMenu then
    dropdown = dropdown or CreateFrame("Frame", "GPHForeverLangMenu", UIParent, "UIDropDownMenuTemplate")
    UIDropDownMenu_Initialize(dropdown, function(_, level)
      local title = UIDropDownMenu_CreateInfo()
      title.text, title.isTitle, title.notCheckable = readable("LANGUAGE"), true, true
      UIDropDownMenu_AddButton(title, level)
      for _, e in ipairs(menuEntries()) do
        local info = UIDropDownMenu_CreateInfo()
        info.text = e[2]
        info.fontObject = langFont(e[1])
        info.checked = current == e[1]
        info.func = function() CloseDropDownMenus(); pickLanguage(e[1]) end
        UIDropDownMenu_AddButton(info, level)
      end
    end, "MENU")
    ToggleDropDownMenu(1, nil, dropdown, anchor, 0, 0)
  elseif MenuUtil and MenuUtil.CreateContextMenu then
    MenuUtil.CreateContextMenu(anchor, function(_, root)
      root:CreateTitle(readable("LANGUAGE"))
      for _, e in ipairs(menuEntries()) do
        local radio = root:CreateRadio(e[2], function() return current == e[1] end, function() pickLanguage(e[1]) end)
        local path = e[1] ~= "auto" and ns.FontFor(e[1])
        if path and radio.AddInitializer then
          radio:AddInitializer(function(button)
            local fs = button.fontString or (button.GetFontString and button:GetFontString())
            if fs then local _, size, flags = fs:GetFont(); fs:SetFont(path, size or 12, flags or "") end
          end)
        end
      end
    end)
  end
end

function S.LanguageButton(parent)
  local code, name
  for _, l in ipairs(ns.LANGS) do if l[1] == ns.LANG then code, name = l[2], l[3] end end
  local b = S.Button(parent, code or "EN", 40, 18, function(self) openMenu(self) end)
  b:SetFrameLevel(parent:GetFrameLevel() + 10)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(readable("LANGUAGE"), 1, 0.82, 0)
    if ns.db.lang then
      -- (the tooltip's font is the game's: a language in another alphabet shows its code)
      GameTooltip:AddLine(ns.FontFor(ns.LANG) and code or name or "", 1, 1, 1)
    else
      GameTooltip:AddLine(readable("LANG_AUTO_LONG"), 0.8, 0.8, 0.8)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
