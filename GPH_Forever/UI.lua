-- GPH (Forever): main window (Summary, Loot, History, Options)
local _, ns = ...
local L, S = ns.L, ns.Skin

local W, H = 640, 642
local main
local tabs, pages = {}, {}
local current = "summary"

-- a loot row (also used by the mini window): icon, name xN, vendor, auction[, total] -----
local function qualityColor(q)
  local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
  return 1, 1, 1
end

local function rowTooltip(row)
  local e = row.entry
  if not e then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  if GameTooltip.SetItemByID then GameTooltip:SetItemByID(e.id) else GameTooltip:SetHyperlink("item:" .. e.id) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddDoubleLine(L.TIP_LOOTED:format(e.n), "", 1, 0.82, 0)
  GameTooltip:AddDoubleLine(L.TIP_VENDOR, ns.Coins(e.vendor), 1, 1, 1, 1, 1, 1)
  GameTooltip:AddDoubleLine(L.TIP_AH, ns.Coins(e.ah), 1, 1, 1, 1, 1, 1)
  if e.ah and not e.ahNet then
    GameTooltip:AddLine(L.TIP_GREY, 0.6, 0.6, 0.6)
  elseif e.ah and ns.db.ahCut then
    GameTooltip:AddDoubleLine(L.TIP_AH_NET, ns.Coins(e.ahNet), 0.7, 0.7, 0.7, 1, 1, 1)
  end
  if e.age then
    GameTooltip:AddLine(e.age == 0 and L.TIP_AGE0 or L.TIP_AGE:format(e.age), 0.6, 0.6, 0.6)
  end
  if e.stale then GameTooltip:AddLine(L.TIP_STALE:format(ns.db.staleDays), 1, 0.6, 0.2, true) end
  if e.box then
    local avg = ns.BoxAverage(e.id)
    GameTooltip:AddDoubleLine(L.TIP_BOX_AVG, avg and ns.Coins(avg) or L.TIP_BOX_NONE, 1, 1, 1, 1, 1, 1)
  end
  if e.deRes then
    GameTooltip:AddDoubleLine(L.TIP_DE, ns.Coins(e.de) .. (e.deComplete and "" or " |cffff9933*|r"), 1, 1, 1, 1, 1, 1)
    for _, m in ipairs(e.deRes) do
      local name = ns.ItemInfo(m[1])
      local qty = (m[3] == math.floor(m[3])) and tostring(m[3]) or ("~" .. m[3])
      GameTooltip:AddDoubleLine(("   %d%%  %s x%s"):format(math.floor(m[2] * 100 + 0.5), name or ("item:" .. m[1]), qty),
        ns.Coins(ns.MatPrice(m[1])), 0.7, 0.7, 0.7, 0.7, 0.7, 0.7)
    end
    if not e.deComplete then GameTooltip:AddLine(L.TIP_DE_INCOMPLETE, 1, 0.6, 0.2) end
  end
  GameTooltip:AddDoubleLine(L.TIP_COUNTED, ns.Coins(e.value), 1, 0.82, 0, 1, 1, 1)
  if e.bestKind then
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L.TIP_BEST, ns.ChoiceText(e.bestKind), 1, 0.82, 0, 1, 1, 1)
    -- how much more than the next best way
    local others = {}
    if e.vendor and e.bestKind ~= "vendor" then others[#others + 1] = e.vendor end
    if e.ahNet and e.bestKind ~= "ah" then others[#others + 1] = e.ahNet end
    if e.de and e.bestKind ~= "de" then others[#others + 1] = e.de end
    table.sort(others, function(a, b) return a > b end)
    if others[1] and e.best > others[1] then
      GameTooltip:AddDoubleLine(L.TIP_GAIN, "+" .. ns.Coins((e.best - others[1]) * e.n), 0.7, 0.7, 0.7, 0.4, 1, 0.4)
    end
  end
  GameTooltip:Show()
end

-- cols: x of the right edge of each price column, from the row's right edge (negative)
function ns.LootRow(parent, height, cols, small)
  local row = CreateFrame("Button", nil, parent)
  row:SetHeight(height)
  S.RowHighlight(row)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(height - 2, height - 2)
  row.icon:SetPoint("LEFT", 2, 0)
  row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local font = small and "GameFontHighlightSmall" or "GameFontHighlight"
  row.cells = {}
  for i, x in ipairs(cols) do
    local fs = S.Text(row, font, "RIGHT")
    fs:SetPoint("RIGHT", x, 0)
    row.cells[i] = fs
  end
  row.name = S.Text(row, font)
  row.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
  row.name:SetPoint("RIGHT", row, "RIGHT", cols[1] - (small and 62 or 84), 0)
  row:SetScript("OnEnter", rowTooltip)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  row:SetScript("OnClick", function(self)
    if self.entry and IsModifiedClick and IsModifiedClick("CHATLINK") then
      local _, link = ((C_Item and C_Item.GetItemInfo) or GetItemInfo)(self.entry.id)
      if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
    end
  end)
  -- values: list of the texts for the columns
  function row:Set(e, values)
    self.entry = e
    local name, quality, tex = ns.ItemInfo(e.id)
    self.icon:SetTexture(tex or 134400)
    self.name:SetText((name or ("item:" .. e.id)) .. (e.n > 1 and ("|cffffffff x" .. e.n .. "|r") or ""))
    self.name:SetTextColor(qualityColor(quality))
    for i, fs in ipairs(self.cells) do fs:SetText(values[i] or "") end
    self:Show()
  end
  return row
end

-- the price shown in a column (col: "vendor", "ah" or "de"): green for the most profitable way,
-- white for the one counted, dimmed otherwise
function ns.PriceText(v, col, e, size)
  if not v then return "|cff606060-|r" end
  local t = ns.Coins(v, true, size)
  -- an auction price too old: flagged with an orange "!"
  local flag = (col == "ah" and e.stale) and " |cffff9933!|r" or ""
  if e.bestKind == col then return "|cff40ff40" .. t .. "|r" .. flag end
  return (e.kind == col and t or ("|cff909090" .. t .. "|r")) .. flag
end

local CHOICE = { de = "CHOICE_DE", ah = "CHOICE_AH", vendor = "CHOICE_VENDOR" }
local CHOICE_COLOR = { de = "|cffc080ff", ah = "|cff40ff40", vendor = "|cffffd100" }
function ns.ChoiceText(kind)
  if not kind then return "|cff606060-|r" end
  return CHOICE_COLOR[kind] .. L[CHOICE[kind]] .. "|r"
end

-- pages --------------------------------------------------------------------
local summary = {}

local function line(parent, y, label)
  local l = S.Text(parent, "GameFontHighlight")
  l:SetPoint("TOPLEFT", 12, y)
  l:SetText(label or "")
  local v = S.Text(parent, "GameFontHighlight", "RIGHT")
  v:SetPoint("TOPRIGHT", -12, y)
  return l, v
end

local function section(parent, y, text)
  local h = S.Section(parent, text)
  h:SetPoint("TOPLEFT", 6, y)
  h:SetPoint("TOPRIGHT", -6, y)
  return h
end

-- a page whose content scrolls: returns the content frame (its height is set by the caller)
local function scrolled(page)
  local sf, content = S.Scroll(page)
  sf:SetPoint("TOPLEFT", 0, 0)
  sf:SetPoint("BOTTOMRIGHT", -24, 0)
  return content
end
ns.ScrolledPage = scrolled
ns.Line = function(...) return line(...) end
ns.SectionAt = function(...) return section(...) end

local function buildSummary(page)
  page = scrolled(page)
  local root = page
  local y = -6
  section(page, y, L.SEC_SESSION); y = y - 26
  summary.timeL, summary.time = line(page, y, L.PLAYTIME); y = y - 20
  summary.earnedL, summary.earned = line(page, y, L.GOLD_LOOTED); y = y - 20
  summary.itemsL, summary.items = line(page, y, L.ITEMS_VALUE); y = y - 20
  summary.spentL, summary.spent = line(page, y, L.SPENT); y = y - 22
  summary.totalL, summary.total = line(page, y, L.TOTAL)
  summary.totalL:SetFontObject(S.Font("GameFontNormalLarge"))
  summary.total:SetFontObject(S.Font("GameFontNormalLarge"))
  y = y - 30

  section(page, y, L.SEC_RATE); y = y - 26
  summary.nowL, summary.now = line(page, y, "")
  summary.nowL:SetFontObject(S.Font("GameFontNormal"))
  summary.now:SetFontObject(S.Font("GameFontNormalLarge"))
  y = y - 22
  summary.avgL, summary.avg = line(page, y, L.GPH_AVG); y = y - 28

  section(page, y, L.SEC_FORECAST); y = y - 26
  summary.hourL, summary.hour = line(page, y, ""); y = y - 20
  summary.sessL, summary.sess = line(page, y, ""); y = y - 18
  local note = S.Text(page, "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", 12, y)
  note:SetPoint("TOPRIGHT", -12, y)
  note:SetText(L.FORECAST_NOTE)
  y = y - 22

  section(page, y, L.SEC_PRICES); y = y - 26
  summary.vendorL, summary.vendor = line(page, y, L.VENDOR_VALUE); y = y - 20
  summary.ahL, summary.ah = line(page, y, L.AH_VALUE); y = y - 20
  summary.deL, summary.de = line(page, y, L.DE_VALUE); y = y - 20
  summary.bestL, summary.best = line(page, y, L.BEST_VALUE); y = y - 20
  summary.staleL, summary.stale = line(page, y, L.STALE_LINE); y = y - 20
  summary.atorL, summary.ator = line(page, y, L.AUCTIONATOR); y = y - 30

  section(page, y, L.SEC_PICK); y = y - 26
  summary.picksL, summary.picks = line(page, y, L.PICKS); y = y - 20
  summary.pickGoldL, summary.pickGold = line(page, y, L.PICK_GOLD); y = y - 20
  summary.pickItemsL, summary.pickItems = line(page, y, L.PICK_ITEMS); y = y - 20
  summary.pickAvgL, summary.pickAvg = line(page, y, L.PICK_AVG); y = y - 30

  section(page, y, L.SEC_BOXES); y = y - 26
  summary.boxLootedL, summary.boxLooted = line(page, y, L.BOX_LOOTED); y = y - 20
  summary.boxOpenedL, summary.boxOpened = line(page, y, L.BOX_OPENED); y = y - 20
  summary.boxGotL, summary.boxGot = line(page, y, L.BOX_GOT); y = y - 20
  summary.boxAvgL, summary.boxAvg = line(page, y, L.BOX_AVG); y = y - 20
  root:SetHeight(-y + 10)
end

local function paintSummary()
  local st = ns.Stats()
  local state = ns.IsWaiting() and ("|cffff9933" .. L.WAITING_START .. "|r")
    or ns.IsPaused() and ("|cffff6060" .. L.PAUSED .. "|r") or ns.IsAFK() and ("|cffff9933" .. L.AFK .. "|r")
    or ("|cff60ff60" .. L.RUNNING .. "|r")
  summary.time:SetText(ns.Clock(st.secs, true) .. "  " .. state)
  summary.earned:SetText(ns.Coins(st.earned))
  summary.items:SetText(ns.Coins(st.items) .. "  |cffa0a0a0(" .. L.ITEMS_COUNT:format(st.count) .. ")|r")
  summary.spent:SetText(ns.db.deductSpent and ("-" .. ns.Coins(st.spent)) or ("|cffa0a0a0" .. L.SPENT_OFF:format(ns.Coins(st.spent)) .. "|r"))
  summary.total:SetText(ns.Coins(st.total, false, 14))
  summary.nowL:SetText(L.GPH_NOW:format(ns.db.rateWindow))
  summary.now:SetText(st.now and ns.Coins(st.now, true, 14) or ("|cffa0a0a0" .. L.WAITING .. "|r"))
  summary.avg:SetText(st.avg and ns.Coins(st.avg, true) or ("|cffa0a0a0" .. L.WAITING .. "|r"))
  summary.hourL:SetText(L.HOUR_NOW:format(st.hourIndex))
  summary.hour:SetText(st.hourForecast and L.HOUR_FMT:format(ns.Coins(st.hourSoFar, true), ns.Coins(st.hourForecast, true))
    or ns.Coins(st.hourSoFar, true))
  summary.sessL:SetText(L.SESSION_END:format(ns.Clock(st.target)))
  if st.sessionOver then
    summary.sess:SetText(L.SESSION_OVER:format(ns.Coins(st.total, true)))
  else
    summary.sess:SetText(st.sessionForecast and L.SESSION_FMT:format(ns.Coins(st.sessionForecast, true)) or ("|cffa0a0a0" .. L.WAITING .. "|r"))
  end
  summary.vendor:SetText(ns.Coins(st.vendor, true))
  summary.ah:SetText(ns.Coins(st.auction, true) .. "  |cffa0a0a0(" .. L.AH_PRICED:format(st.priced, st.kinds) .. ")|r")
  summary.de:SetText(ns.db.disenchant and (ns.Coins(st.de or 0, true) .. "  |cffa0a0a0(" .. L.DE_COUNT:format(st.deCount or 0) .. ")|r")
    or "|cffa0a0a0-|r")
  summary.best:SetText(ns.Coins(st.best or 0, true) .. ((st.bestDE or 0) > 0 and ("  |cffa0a0a0(" .. L.BEST_DE:format(st.bestDE) .. ")|r") or ""))
  summary.ator:SetText(ns.HasAuctionator() and ("|cff60ff60" .. L.AUCTIONATOR_ON .. "|r") or ("|cffff6060" .. L.AUCTIONATOR_OFF .. "|r"))
  summary.stale:SetText((st.stale or 0) > 0 and ("|cffff9933" .. L.STALE_COUNT:format(st.stale, ns.db.staleDays) .. "|r")
    or ("|cff60ff60" .. L.STALE_NONE .. "|r"))

  -- pickpocketing
  summary.picks:SetText(tostring(st.picks))
  summary.pickGold:SetText(ns.Coins(st.pickGold))
  summary.pickItems:SetText(ns.Coins(st.pickItems, true) .. "  |cffa0a0a0(" .. L.ITEMS_COUNT:format(st.pickCount) .. ")|r")
  summary.pickAvg:SetText(st.picks > 0 and ns.Coins((st.pickGold + st.pickItems) / st.picks) or "-")

  -- lockboxes
  summary.boxLooted:SetText(tostring(st.boxLooted))
  summary.boxOpened:SetText(tostring(st.boxOpened))
  summary.boxGot:SetText(ns.Coins(st.boxGold + st.boxItems, true) .. "  |cffa0a0a0(" .. ns.Coins(st.boxGold, true) .. " + "
    .. L.ITEMS_COUNT:format(st.boxCount) .. ")|r")
  summary.boxAvg:SetText(st.boxOpened > 0 and ns.Coins((st.boxGold + st.boxItems) / st.boxOpened) or "-")
end

-- loot page
local loot = { rows = {} }
local LOOT_COLS = { -350, -266, -182, -94, -4 }
local function buildLoot(page)
  local head = CreateFrame("Frame", nil, page)
  head:SetPoint("TOPLEFT", 8, -6)
  head:SetPoint("TOPRIGHT", -30, -6)
  head:SetHeight(18)
  local labels = { L.COL_VENDOR, L.COL_AH, L.COL_DE, L.COL_BEST, L.COL_TOTAL }
  local n = S.Text(head, "GameFontNormal")
  n:SetPoint("LEFT", 24, 0)
  n:SetText(L.COL_ITEM)
  for i, x in ipairs(LOOT_COLS) do
    local t = S.Text(head, "GameFontNormal", "RIGHT")
    t:SetPoint("RIGHT", x, 0)
    t:SetText(labels[i])
  end
  local rule = head:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  rule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
  rule:SetHeight(1)
  rule:SetColorTexture(0.6, 0.5, 0.2, 0.6)

  local sf, content = S.Scroll(page)
  sf:SetPoint("TOPLEFT", 8, -30)
  sf:SetPoint("BOTTOMRIGHT", -30, 24)
  local legend = S.Text(page, "GameFontDisableSmall")
  legend:SetPoint("BOTTOMLEFT", 10, 6)
  legend:SetPoint("BOTTOMRIGHT", -10, 6)
  legend:SetText(L.LEGEND)
  loot.content = content
  loot.empty = S.Text(page, "GameFontDisable", "CENTER")
  loot.empty:SetPoint("CENTER")
  loot.empty:SetText(L.NO_LOOT)
end

local function paintLoot()
  local list = ns.LootList()
  loot.empty:SetShown(#list == 0)
  for i, e in ipairs(list) do
    local row = loot.rows[i]
    if not row then
      row = ns.LootRow(loot.content, 20, LOOT_COLS)
      row:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
      row:SetPoint("RIGHT", loot.content, "RIGHT")
      loot.rows[i] = row
    end
    row:Set(e, { ns.PriceText(e.vendor, "vendor", e), ns.PriceText(e.ahNet, "ah", e), ns.PriceText(e.de, "de", e),
      ns.ChoiceText(e.bestKind), e.value and ns.Coins(e.value, true) or "|cff606060-|r" })
  end
  for i = #list + 1, #loot.rows do loot.rows[i]:Hide() end
  loot.content:SetHeight(math.max(1, #list * 20))
end

-- history page
local hist = { rows = {} }
local HIST_COLS = { -230, -110, -4 }
local function buildHistory(tab)
  -- two views: the list of sessions, and the detail of the one clicked
  local page = CreateFrame("Frame", nil, tab)
  page:SetAllPoints()
  hist.list = page
  hist.detail = ns.BuildHistoryDetail(tab, function()
    hist.detail:Hide()
    page:Show()
    page:SetAlpha(0)
    S.Tween(page, { dur = 0.2, from = 0, to = 1, set = function(v) page:SetAlpha(v) end })
  end)
  tab:HookScript("OnHide", function() hist.detail:Hide(); page:Show(); page:SetAlpha(1) end)
  -- the past sessions at a glance
  local CHART_H = 112
  hist.chart = ns.CreateHistoryChart(page, CHART_H, function(e)
    hist.list:Hide()
    hist.detail:Open(e)
  end)
  hist.chart:SetPoint("TOPLEFT", 6, -4)
  hist.chart:SetPoint("TOPRIGHT", -6, -4)
  hist.chart:HookScript("OnSizeChanged", function() hist.chart:Paint(ns.char.history) end)

  local head = CreateFrame("Frame", nil, page)
  head:SetPoint("TOPLEFT", 8, -CHART_H - 12)
  head:SetPoint("TOPRIGHT", -30, -CHART_H - 12)
  head:SetHeight(18)
  local d = S.Text(head, "GameFontNormal")
  d:SetPoint("LEFT", 4, 0)
  d:SetText(L.HIST_DATE)
  for i, txt in ipairs({ L.HIST_TIME, L.HIST_TOTAL, L.HIST_GPH }) do
    local t = S.Text(head, "GameFontNormal", "RIGHT")
    t:SetPoint("RIGHT", HIST_COLS[i], 0)
    t:SetText(txt)
  end
  local rule = head:CreateTexture(nil, "ARTWORK")
  rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
  rule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
  rule:SetHeight(1)
  rule:SetColorTexture(0.6, 0.5, 0.2, 0.6)

  local sf, content = S.Scroll(page)
  sf:SetPoint("TOPLEFT", 8, -CHART_H - 36)
  sf:SetPoint("BOTTOMRIGHT", -30, 38)
  hist.content = content
  hist.empty = S.Text(page, "GameFontDisable", "CENTER")
  hist.empty:SetPoint("LEFT", 30, 20)
  hist.empty:SetPoint("RIGHT", -30, 20)
  hist.empty:SetWordWrap(true)
  hist.empty:SetText(L.NO_HISTORY)
  local clear = S.Button(page, L.CLEAR_HISTORY, 150, 22, function() ns.ClearHistory() end)
  clear:SetPoint("BOTTOMRIGHT", -10, 8)
end

local function paintHistory()
  if hist.detail:IsShown() then hist.detail:Paint() end
  local list = ns.char.history
  hist.empty:SetShown(#list == 0)
  hist.chart:Paint(list)
  for i, h in ipairs(list) do
    local row = hist.rows[i]
    if not row then
      row = CreateFrame("Frame", nil, hist.content)
      row:SetHeight(20)
      row:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
      row:SetPoint("RIGHT", hist.content, "RIGHT")
      row:EnableMouse(true)
      S.RowHighlight(row)
      row.date = S.Text(row, "GameFontHighlight")
      row.date:SetPoint("LEFT", 4, 0)
      row.cells = {}
      for c, x in ipairs(HIST_COLS) do
        row.cells[c] = S.Text(row, "GameFontHighlight", "RIGHT")
        row.cells[c]:SetPoint("RIGHT", x, 0)
      end
      row:SetScript("OnEnter", function(self)
        local e = self.entry
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(date("%d/%m/%Y %H:%M", e.started) .. " - " .. date("%H:%M", e.ended), 1, 0.82, 0)
        GameTooltip:AddDoubleLine(L.GOLD_LOOTED, ns.Coins(e.earned), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L.ITEMS_VALUE, ns.Coins(e.items) .. " (" .. L.ITEMS_COUNT:format(e.count or 0) .. ")", 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L.SPENT, ns.Coins(e.spent), 1, 1, 1, 1, 1, 1)
        GameTooltip:AddDoubleLine(L.TOTAL, ns.Coins(e.total), 1, 0.82, 0, 1, 1, 1)
        if e.top then
          local name, q = ns.ItemInfo(e.top)
          if name then
            local r, g, b = 1, 1, 1
            local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
            if c then r, g, b = c.r, c.g, c.b end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(name, r, g, b)
          end
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L.HIST_CLICK, 0.5, 0.8, 1)
        GameTooltip:Show()
      end)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
      row:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or not self.entry then return end
        GameTooltip:Hide()
        hist.list:Hide()
        hist.detail:Open(self.entry)
      end)
      hist.rows[i] = row
    end
    row.entry = h
    row.date:SetText(date("%d/%m %H:%M", h.started or 0))
    row.cells[1]:SetText(ns.Clock(h.secs))
    row.cells[2]:SetText(ns.Coins(h.total, true))
    row.cells[3]:SetText(h.gph and ns.Coins(h.gph, true) or "-")
    row:Show()
  end
  for i = #list + 1, #hist.rows do hist.rows[i]:Hide() end
  hist.content:SetHeight(math.max(1, #list * 20))
end

-- options page
local opts = {}
local VALUE_MODES = { "best", "ah", "vendor" }
local VALUE_TEXT = { best = "VALUE_BEST", ah = "VALUE_AH", vendor = "VALUE_VENDOR" }
local function buildOptions(page)
  page = scrolled(page)
  local root = page
  local y = -6
  section(page, y, L.OPT_VALUE); y = y - 26
  local mode = S.Button(page, "", 300, 22)
  mode:SetPoint("TOPLEFT", 12, y)
  local function modeText() mode:SetText(L[VALUE_TEXT[ns.db.valueMode]] or L.VALUE_BEST) end
  mode:SetScript("OnClick", function()
    local i = 1
    for k, v in ipairs(VALUE_MODES) do if v == ns.db.valueMode then i = k end end
    ns.SetOpt("valueMode", VALUE_MODES[i % #VALUE_MODES + 1])
    modeText()
  end)
  modeText()
  y = y - 28

  local function check(label, key, after)
    local c = S.Check(page, label, function() return ns.db[key] end, function(v)
      ns.SetOpt(key, v)
      if after then after(v) end
    end)
    c:SetPoint("TOPLEFT", 8, y)
    opts[#opts + 1] = c
    y = y - 26
    return c
  end
  check(L.OPT_CUT, "ahCut")
  check(L.OPT_DE, "disenchant")
  check(L.OPT_COUNT_DE, "countDE")
  check(L.OPT_SPENT, "deductSpent")
  check(L.OPT_QUEST, "questGold")
  check(L.OPT_AFK, "afkPause", function() ns.SyncClock() end)
  check(L.OPT_PICK, "pickMark", function() if ns.UpdatePickMark then ns.UpdatePickMark() end end)
  check(L.OPT_LOGIN, "newOnLogin")
  check(L.OPT_SELL_BAGS, "sellBagsOnly")
  local stale = S.Stepper(page, L.OPT_STALE, function() return L.DAYS:format(ns.db.staleDays) end, function(d)
    ns.SetOpt("staleDays", math.max(1, math.min(21, ns.db.staleDays + d)))
  end)
  stale:SetPoint("TOPLEFT", 8, y); stale:SetPoint("RIGHT", -12, 0)
  y = y - 30

  section(page, y, L.SEC_FORECAST); y = y - 26
  local target = S.Stepper(page, L.TARGET, function() return ns.Clock(ns.db.target) end, function(d)
    ns.SetOpt("target", math.max(900, math.min(12 * 3600, ns.db.target + d * 900)))
  end)
  target:SetPoint("TOPLEFT", 8, y); target:SetPoint("RIGHT", -12, 0)
  y = y - 26
  local win = S.Stepper(page, L.OPT_WINDOW, function() return L.MINUTES:format(ns.db.rateWindow) end, function(d)
    local steps = { 5, 10, 15, 20, 30, 60 }
    local i = 2
    for k, v in ipairs(steps) do if v == ns.db.rateWindow then i = k end end
    ns.SetOpt("rateWindow", steps[math.max(1, math.min(#steps, i + d))])
  end)
  win:SetPoint("TOPLEFT", 8, y); win:SetPoint("RIGHT", -12, 0)
  y = y - 30

  section(page, y, L.MINI); y = y - 26
  check(L.OPT_MINI, "showMini", function() if ns.ApplyMini then ns.ApplyMini() end end)
  check(L.OPT_MINI_LOCK, "miniLocked", function() if ns.ApplyMini then ns.ApplyMini() end end)
  check(L.OPT_AUTO_MINI, "autoMini")
  check(L.OPT_MINI_GRAPH, "miniGraph", function() ns.Refresh() end)
  local rows = S.Stepper(page, L.OPT_ROWS, function() return tostring(ns.db.miniRows) end, function(d)
    ns.SetOpt("miniRows", math.max(0, math.min(20, ns.db.miniRows + d)))
    if ns.ApplyMini then ns.ApplyMini() end
  end)
  rows:SetPoint("TOPLEFT", 8, y); rows:SetPoint("RIGHT", -12, 0)
  y = y - 28
  local mm = S.Check(page, L.OPT_MINIMAP, function() return not ns.db.minimap.hide end, function(v)
    ns.db.minimap.hide = not v
    if ns.UpdateMinimap then ns.UpdateMinimap() end
  end)
  mm:SetPoint("TOPLEFT", 8, y)
  opts[#opts + 1] = mm
  y = y - 30
  opts.steppers = { target, win, rows, stale }

  section(page, y, L.SEC_DATA); y = y - 30
  local clearD = S.Button(page, L.CLEAR_DUNGEONS, 220, 22, function()
    if StaticPopup_Show then StaticPopup_Show("GPH_FOREVER_CLEAR_DUNGEONS") end
  end)
  clearD:SetPoint("TOPLEFT", 12, y)
  y = y - 30
  root:SetHeight(-y + 10)
end

local function paintOptions()
  for _, c in ipairs(opts) do c:Sync() end
  for _, s in ipairs(opts.steppers or {}) do s.Sync() end
end

local PAINT = { summary = paintSummary, loot = paintLoot, history = paintHistory, options = paintOptions }
local BUILD = { summary = buildSummary, loot = buildLoot, history = buildHistory, options = buildOptions }
local ORDER = { "summary", "loot", "sell", "dungeons", "graph", "history", "options" }
local TAB_TEXT = { summary = "TAB_SUMMARY", loot = "TAB_LOOT", sell = "TAB_SELL", dungeons = "TAB_DUNGEONS",
  graph = "TAB_GRAPH", history = "TAB_HISTORY", options = "TAB_OPTIONS" }
-- pages from other files (Pages.lua): build(page), paint()
function ns.AddPage(key, build, paint)
  BUILD[key], PAINT[key] = build, paint
end

local function selectTab(key)
  current = key
  for k, page in pairs(pages) do page:SetShown(k == key) end
  for k, b in pairs(tabs) do if k == key then b:LockHighlight() else b:UnlockHighlight() end end
  if pages[key] then
    pages[key]:SetAlpha(0)
    S.Tween(pages[key], { dur = 0.2, from = 0, to = 1, set = function(v) pages[key]:SetAlpha(v) end })
  end
  PAINT[key]()
end

-- window -------------------------------------------------------------------
function ns.InitUI()
  main = S.Window("GPHForeverFrame", W, H, L.TITLE .. "  |cffa0a0a0v" .. ns.VERSION .. "|r")
  main:Hide()
  S.LoadPosition(main, "main", "CENTER", UIParent, "CENTER", 0, 40)
  S.Draggable(main, { main.titleBar, main.dragStrip }, function(f) S.SavePosition(f, "main") end)
  tinsert(UISpecialFrames, "GPHForeverFrame")

  -- language menu in the title strip, left of the close cross
  main.lang = S.LanguageButton(main)
  main.lang:SetPoint("RIGHT", main.close, "LEFT", -2, 0)
  -- (above the template's border and title strip, drawn high up: level of the close cross)
  local level = main.close:GetFrameLevel()
  for _, f in ipairs({ main.NineSlice, main.TitleContainer }) do
    if f and f.GetFrameLevel then level = math.max(level, f:GetFrameLevel()) end
  end
  main.lang:SetFrameStrata(main.close:GetFrameStrata())
  main.lang:SetFrameLevel(level + 2)
  main.dragStrip:SetPoint("TOPRIGHT", -(32 + main.lang:GetWidth()), 0)

  -- tabs in the row under the title
  local tw = 80
  local i = 0
  for _, key in ipairs(ORDER) do
    if BUILD[key] then
      local b = S.Button(main.titleBar, L[TAB_TEXT[key]], tw, 22, function() selectTab(key) end)
      b:SetPoint("LEFT", 2 + i * (tw + 2), -2)
      tabs[key] = b
      i = i + 1
    end
  end

  -- the content box leaves room under it for the buttons on the page
  main.inset:ClearAllPoints()
  main.inset:SetPoint("TOPLEFT", 8, -62)
  main.inset:SetPoint("BOTTOMRIGHT", -8, 36)
  for key, build in pairs(BUILD) do
    local page = CreateFrame("Frame", nil, main)
    page:SetPoint("TOPLEFT", main.inset, "TOPLEFT", 4, -4)
    page:SetPoint("BOTTOMRIGHT", main.inset, "BOTTOMRIGHT", -4, 4)
    page:Hide()
    build(page)
    pages[key] = page
  end

  -- buttons along the bottom
  main.pause = S.Button(main, L.PAUSE, 120, 22, function() ns.TogglePause() end)
  main.pause:SetPoint("BOTTOMLEFT", 12, 9)
  local reset = S.Button(main, L.RESET, 140, 22, function()
    if StaticPopup_Show then StaticPopup_Show("GPH_FOREVER_RESET") else ns.Reset() end
  end)
  reset:SetPoint("LEFT", main.pause, "RIGHT", 6, 0)
  local mini = S.Button(main, L.MINI, 130, 22, function()
    ns.SetOpt("showMini", not ns.db.showMini)
    if ns.ApplyMini then ns.ApplyMini() end
  end)
  mini:SetPoint("BOTTOMRIGHT", -12, 9)

  StaticPopupDialogs["GPH_FOREVER_RESET"] = {
    text = L.CONFIRM_RESET, button1 = YES, button2 = NO,
    OnAccept = function() ns.Reset() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
  StaticPopupDialogs["GPH_FOREVER_CLEAR_DUNGEONS"] = {
    text = L.CONFIRM_CLEAR_DUNGEONS, button1 = YES, button2 = NO,
    OnAccept = function() ns.ClearDungeons() end,
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }

  main:HookScript("OnShow", function() selectTab(current) end)
end

function ns.ToggleMain()
  if not main then return end
  if main:IsShown() then S.Close(main) else main:Show() end
end

-- opens the main window on a page
function ns.OpenTab(key)
  if not main then return end
  current = key
  if main:IsShown() then selectTab(key) else main:Show() end
end

function ns.PaintMain()
  if not (main and main:IsShown()) then return end
  main.pause:SetText(ns.IsWaiting() and ("|cff40ff40" .. L.START .. "|r") or ns.IsPaused() and L.RESUME or L.PAUSE)
  -- the options page only needs painting when it's opened
  if current ~= "options" then PAINT[current]() end
end
