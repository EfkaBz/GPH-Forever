-- GPH (Forever): the detail of a past session, opened by clicking it in the history. Four key
-- figures, where the money came from, pickpocketing, lockboxes, the dungeons done during the
-- session, and everything that was looted (priced at today's vendor and auction prices).
local _, ns = ...
local L, S = ns.L, ns.Skin

local LOOT_COLS = { -350, -266, -182, -94, -4 }
local RUN_COLS = { -250, -150, -4 }
local SRC_COLS = { -250, -120, -4 }
local GAINS = { { "loot", "GAIN_LOOT" }, { "quest", "GAIN_QUEST" }, { "pickpocket", "GAIN_PICK" }, { "box", "GAIN_BOX" },
  { "other", "GAIN_OTHER" } }

local function tile(parent, label)
  local t = CreateFrame("Frame", nil, parent)
  t:SetHeight(48)
  S.Panel(t)
  t.label = S.Text(t, "GameFontNormalSmall")
  t.label:SetPoint("TOPLEFT", 10, -9)
  t.label:SetText(label)
  t.value = S.Text(t, "GameFontHighlightLarge")
  t.value:SetPoint("BOTTOMLEFT", 10, 8)
  t.sub = S.Text(t, "GameFontDisableSmall", "RIGHT")
  t.sub:SetPoint("BOTTOMRIGHT", -10, 10)
  return t
end

local function runsDuring(h)
  local out = {}
  for _, r in ipairs(ns.char and ns.char.runs or {}) do
    if r.started and h.started and h.ended and r.started >= h.started and r.started <= h.ended then
      out[#out + 1] = r
    end
  end
  table.sort(out, function(a, b) return a.started < b.started end)
  return out
end

function ns.BuildHistoryDetail(tab, onBack)
  local d = CreateFrame("Frame", nil, tab)
  d:SetAllPoints()
  d:Hide()

  -- top bar: back, date of the session
  local back = S.Button(d, L.HIST_BACK, 96, 22, onBack)
  back:SetPoint("TOPLEFT", 6, -4)
  d.title = S.Text(d, "GameFontNormalLarge")
  d.title:SetPoint("LEFT", back, "RIGHT", 12, 0)
  d.title:SetPoint("RIGHT", d, "RIGHT", -12, 0)

  local sf, c = S.Scroll(d)
  sf:SetPoint("TOPLEFT", 0, -32)
  sf:SetPoint("BOTTOMRIGHT", -24, 4)
  d.content = c

  -- key figures
  d.tiles = {}
  for i, k in ipairs({ "TOTAL", "GPH_AVG_SHORT", "KPI_PEAK", "PLAYTIME" }) do d.tiles[i] = tile(c, L[k]) end
  c:HookScript("OnSizeChanged", function(_, w)
    local tw = (w - 12 - 3 * 6) / 4
    for i, t in ipairs(d.tiles) do
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", 6 + (i - 1) * (tw + 6), -4)
      t:SetWidth(tw)
    end
  end)

  -- the GPH curve of that session
  local CURVE_H = 120
  d.curve = ns.CreateMiniGraph(c, CURVE_H, { noClick = true, title = L.HIST_CURVE, source = function()
    local h = d.entry
    if not h then return nil end
    return h.curve or {}, { secs = h.secs or 0, total = h.total or 0, avg = h.gph }
  end })
  d.curve:SetPoint("TOPLEFT", 6, -58)
  d.curve:SetPoint("TOPRIGHT", -6, -58)

  -- pools, filled again at each paint
  local pools = { sec = {}, line = {}, src = {}, run = {}, lhead = {}, loot = {} }
  local used
  local function take(kind, make)
    used[kind] = used[kind] + 1
    local w = pools[kind][used[kind]]
    if not w then w = make(); pools[kind][used[kind]] = w end
    return w
  end
  local function section(y, text)
    local h = take("sec", function() return S.Section(c, "") end)
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 6, y)
    h:SetPoint("TOPRIGHT", -6, y)
    h.label:SetText(text)
    h:Show()
    return y - 26
  end
  local function line(y, label, value)
    local p = take("line", function()
      local f = CreateFrame("Frame", nil, c)
      f:SetHeight(16)
      f.l = S.Text(f, "GameFontHighlight")
      f.l:SetPoint("LEFT", 12, 0)
      f.v = S.Text(f, "GameFontHighlight", "RIGHT")
      f.v:SetPoint("RIGHT", -12, 0)
      return f
    end)
    p:ClearAllPoints()
    p:SetPoint("TOPLEFT", 0, y)
    p:SetPoint("RIGHT", c, "RIGHT")
    p.l:SetText(label)
    p.v:SetText(value)
    p:Show()
    return y - 18
  end
  local function cols(y, kind, colsX, font, texts)
    local r = take(kind, function()
      local f = CreateFrame("Frame", nil, c)
      f:SetHeight(18)
      f.name = S.Text(f, font)
      f.name:SetPoint("LEFT", 12, 0)
      f.cells = {}
      for i, x in ipairs(colsX) do
        f.cells[i] = S.Text(f, font, "RIGHT")
        f.cells[i]:SetPoint("RIGHT", x - 6, 0)
      end
      return f
    end)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, y)
    r:SetPoint("RIGHT", c, "RIGHT")
    r.name:SetText(texts[1])
    for i, fs in ipairs(r.cells) do fs:SetText(texts[i + 1] or "") end
    r:Show()
    return y - 18
  end

  d.note = S.Text(c, "GameFontDisableSmall")
  d.note:SetWordWrap(true)

  function d:Paint()
    local h = self.entry
    if not h then return end
    used = { sec = 0, line = 0, src = 0, run = 0, lhead = 0, loot = 0 }
    local dayFmt = date("%d/%m/%Y %H:%M", h.started or 0)
    local sameDay = date("%d%m%Y", h.started or 0) == date("%d%m%Y", h.ended or 0)
    self.title:SetText(L.HIST_DETAIL_TITLE:format(dayFmt, date(sameDay and "%H:%M" or "%d/%m %H:%M", h.ended or 0)))

    -- key figures
    local t = self.tiles
    t[1].value:SetText(ns.Coins(h.total, true, 14))
    t[1].sub:SetText(L.ITEMS_COUNT:format(h.count or 0))
    t[2].value:SetText(h.gph and ns.Coins(h.gph, true, 14) or "-")
    t[2].sub:SetText("")
    t[3].value:SetText(h.peak and ns.Coins(h.peak.v, true, 14) or "-")
    t[3].sub:SetText(h.peak and ns.Clock(h.peak.t) or "")
    t[4].value:SetText(ns.Clock(h.secs))
    t[4].sub:SetText("")

    self.curve.emptyText = h.curve and L.HIST_CURVE_SHORT or L.HIST_NO_CURVE
    self.curve:Paint()
    local y = -58 - CURVE_H - 8
    -- where the money came from
    y = section(y, L.HIST_SEC_INCOME)
    if h.gains then
      for _, g in ipairs(GAINS) do
        local v = h.gains[g[1]]
        if v and v > 0 then y = line(y, L[g[2]], ns.Coins(v)) end
      end
    else
      y = line(y, L.GOLD_LOOTED, ns.Coins(h.earned))
    end
    y = line(y, L.ITEMS_VALUE, ns.Coins(h.items, true) .. "  |cffa0a0a0(" .. L.ITEMS_COUNT:format(h.count or 0) .. ")|r")
    if h.vendor then y = line(y, L.HIST_AT_VENDOR, ns.Coins(h.vendor, true)) end
    if h.auction and h.auction > 0 then y = line(y, L.HIST_AT_AH, ns.Coins(h.auction, true)) end
    if (h.spent or 0) > 0 then y = line(y, L.SPENT, ns.Coins(h.spent)) end
    y = line(y, "|cffffd100" .. L.TOTAL .. "|r", ns.Coins(h.total))
    y = y - 6

    -- each source's part
    local sources = ns.SourceList(h.sources, h.secs)
    if #sources > 0 then
      y = section(y, L.SEC_SOURCES)
      for _, e in ipairs(sources) do
        y = cols(y, "src", SRC_COLS, "GameFontHighlight", { e.label, ("%d%%"):format(math.floor(e.share * 100 + 0.5)),
          ns.Coins(e.value, true), e.gph and ns.Coins(e.gph, true) or "-" })
      end
      y = y - 6
    end

    -- spending
    local spends = ns.SpendList(h.spends)
    if #spends > 0 then
      y = section(y, L.SEC_SPENDS)
      for _, e in ipairs(spends) do y = line(y, e.label, ns.Coins(e.value)) end
      y = y - 6
    end

    -- pickpocketing
    if (h.picks or 0) > 0 then
      y = section(y, L.SEC_PICK)
      y = line(y, L.PICKS, tostring(h.picks))
      y = line(y, L.PICK_GOLD, ns.Coins(h.pickGold or 0))
      y = line(y, L.PICK_ITEMS, ns.Coins(h.pickItems or 0, true) .. "  |cffa0a0a0(" .. L.ITEMS_COUNT:format(h.pickCount or 0) .. ")|r")
      y = line(y, L.PICK_AVG, ns.Coins(((h.pickGold or 0) + (h.pickItems or 0)) / h.picks))
      y = y - 6
    end

    -- lockboxes
    if (h.boxLooted or 0) > 0 or (h.boxOpened or 0) > 0 then
      y = section(y, L.SEC_BOXES)
      y = line(y, L.BOX_LOOTED, tostring(h.boxLooted or 0))
      y = line(y, L.BOX_OPENED, tostring(h.boxOpened or 0))
      local got = (h.boxGold or 0) + (h.boxItems or 0)
      y = line(y, L.BOX_GOT, ns.Coins(got, true))
      if (h.boxOpened or 0) > 0 then y = line(y, L.BOX_AVG, ns.Coins(got / h.boxOpened)) end
      y = y - 6
    end

    -- dungeons done during the session
    local runs = runsDuring(h)
    if #runs > 0 then
      y = section(y, L.HIST_SEC_RUNS:format(#runs))
      y = cols(y, "run", RUN_COLS, "GameFontNormalSmall", { L.DUN_NAME, L.HIST_TIME, L.TOTAL, L.HIST_GPH })
      for _, r in ipairs(runs) do
        local f = ns.RunFigures(r)
        y = cols(y, "run", RUN_COLS, "GameFontHighlight", { (r.name or "?") .. "  |cffa0a0a0" .. date("%H:%M", r.started) .. "|r",
          ns.Clock(f.secs), ns.Coins(f.total, true), f.gph and ns.Coins(f.gph, true) or "-" })
      end
      y = y - 6
    end

    -- the loot
    local list = h.loot and ns.LootList(h.loot) or {}
    local n = 0
    for _, e in ipairs(list) do n = n + e.n end
    y = section(y, L.HIST_SEC_LOOT:format(n))
    if not h.loot then
      self.note:ClearAllPoints()
      self.note:SetPoint("TOPLEFT", 12, y)
      self.note:SetPoint("RIGHT", c, "RIGHT", -12, 0)
      self.note:SetText(L.HIST_NO_DETAIL)
      self.note:Show()
      y = y - 30
    else
      self.note:Hide()
      y = cols(y, "lhead", LOOT_COLS, "GameFontNormalSmall", { L.COL_ITEM, L.COL_VENDOR, L.COL_AH, L.COL_DE, L.COL_BEST, L.COL_TOTAL })
      for _, e in ipairs(list) do
        local row = take("loot", function() return ns.LootRow(c, 20, LOOT_COLS) end)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 6, y)
        row:SetPoint("RIGHT", c, "RIGHT", -6, 0)
        row:Set(e, { ns.PriceText(e.vendor, "vendor", e), ns.PriceText(e.ahNet, "ah", e), ns.PriceText(e.de, "de", e),
          ns.ChoiceText(e.bestKind), e.value and ns.Coins(e.value, true) or "|cff606060-|r" })
        y = y - 20
      end
      if #list == 0 then y = line(y, "|cffa0a0a0" .. L.NO_LOOT .. "|r", "") end
      y = line(y - 4, "|cff808080" .. L.HIST_PRICES_NOW .. "|r", "")
    end

    for kind, pool in pairs(pools) do
      for i = used[kind] + 1, #pool do pool[i]:Hide() end
    end
    c:SetHeight(-y + 10)
  end

  function d:Open(entry)
    self.entry = entry
    sf:SetVerticalScroll(0)
    self:Show()
    self:SetAlpha(0)
    -- (the curve needs its size: paint once more on the next frame)
    C_Timer.After(0, function() if self:IsShown() then self:Paint() end end)
    S.Tween(self, { dur = 0.25, from = 0, to = 1, set = function(v) self:SetAlpha(v) end })
    self:Paint()
  end

  return d
end

-- chart of the past sessions (top of the history list) ---------------------------------
-- One bar per session (oldest on the left) for its average GPH, the best one brighter, a dashed
-- line for the average across them. Hovering a bar shows that session; a click opens its detail.
local WHITE = "Interface\\Buttons\\WHITE8x8"
local MAX_BARS = 30
local GOLD = { 1, 0.82, 0.1 }
local BRONZE = { 0.85, 0.62, 0.2 }
local AMBER = { 1, 0.55, 0.15 }

local function tex(parent, layer, sub)
  local t = parent:CreateTexture(nil, layer, nil, sub)
  t:SetTexture(WHITE)
  return t
end
local function gradient(t, c, a1, a2)
  if t.SetGradient and CreateColor then
    t:SetGradient("VERTICAL", CreateColor(c[1] * 0.55, c[2] * 0.55, c[3] * 0.55, a1), CreateColor(c[1], c[2], c[3], a2))
  else
    t:SetVertexColor(c[1], c[2], c[3], a2)
  end
end

function ns.CreateHistoryChart(parent, height, onPick)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(height)
  S.Panel(f)
  f.title = S.Text(f, "GameFontNormalSmall")
  f.title:SetPoint("TOPLEFT", 8, -5)
  f.title:SetText(L.HIST_CHART_TITLE)
  f.scale = S.Text(f, "GameFontDisableSmall", "RIGHT")
  f.scale:SetPoint("TOPRIGHT", -8, -5)
  local box = CreateFrame("Frame", nil, f)
  box:SetPoint("TOPLEFT", 8, -20)
  box:SetPoint("BOTTOMRIGHT", -8, 16)
  local shade = tex(box, "BACKGROUND")
  shade:SetAllPoints()
  if shade.SetGradient and CreateColor then
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.45), CreateColor(0.12, 0.09, 0.02, 0.35))
  else
    shade:SetVertexColor(0, 0, 0, 0.4)
  end
  f.first = S.Text(f, "GameFontDisableSmall")
  f.first:SetPoint("BOTTOMLEFT", 8, 3)
  f.last = S.Text(f, "GameFontDisableSmall", "RIGHT")
  f.last:SetPoint("BOTTOMRIGHT", -8, 3)
  f.empty = S.Text(box, "GameFontDisableSmall", "CENTER")
  f.empty:SetPoint("CENTER")
  f.empty:SetText(L.HIST_CHART_EMPTY)
  local grid = {}
  for i = 1, 3 do
    local g = tex(box, "BORDER")
    g:SetHeight(1)
    g:SetVertexColor(0.85, 0.7, 0.3, 0.12)
    grid[i] = g
  end
  local bars, dashes = {}, {}
  local avgLabel = S.Text(box, "GameFontHighlightSmall")

  local function bar(i)
    local b = bars[i]
    if b then return b end
    b = CreateFrame("Button", nil, box)
    b.glow = tex(b, "BACKGROUND")
    b.glow:SetAllPoints()
    b.glow:SetVertexColor(1, 0.85, 0.4, 0.14)
    b.glow:SetAlpha(0)
    b.fill = tex(b, "ARTWORK")
    b.fill:SetPoint("BOTTOMLEFT")
    b.fill:SetPoint("BOTTOMRIGHT")
    b.cap = tex(b, "OVERLAY")
    b.cap:SetHeight(1)
    b.cap:SetPoint("TOPLEFT", b.fill, "TOPLEFT")
    b.cap:SetPoint("TOPRIGHT", b.fill, "TOPRIGHT")
    b:SetScript("OnEnter", function(self)
      S.Tween(self.glow, { dur = 0.12, from = self.glow:GetAlpha(), to = 1, set = function(v) self.glow:SetAlpha(v) end })
      local e = self.entry
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(date("%d/%m/%Y %H:%M", e.started or 0), 1, 0.82, 0)
      GameTooltip:AddDoubleLine(L.GPH_AVG_SHORT, e.gph and ns.Coins(e.gph, true) or "-", 1, 1, 1, 1, 1, 1)
      GameTooltip:AddDoubleLine(L.TOTAL, ns.Coins(e.total, true), 1, 1, 1, 1, 1, 1)
      GameTooltip:AddDoubleLine(L.PLAYTIME, ns.Clock(e.secs), 1, 1, 1, 1, 1, 1)
      GameTooltip:AddLine(L.HIST_CLICK, 0.5, 0.8, 1)
      S.ShowTip()
    end)
    b:SetScript("OnLeave", function(self)
      S.Tween(self.glow, { dur = 0.25, from = self.glow:GetAlpha(), to = 0, set = function(v) self.glow:SetAlpha(v) end })
      GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self)
      GameTooltip:Hide()
      if onPick and self.entry then onPick(self.entry) end
    end)
    bars[i] = b
    return b
  end

  -- list: the history, newest first
  function f:Paint(list)
    local w, h = box:GetWidth(), box:GetHeight()
    if w <= 1 or h <= 1 then return end
    local shown = {}
    for i = math.min(#list, MAX_BARS), 1, -1 do shown[#shown + 1] = list[i] end -- oldest first
    local n = #shown
    self.empty:SetShown(n == 0)
    local maxV, sum, cnt, best = 0, 0, 0, nil
    for _, e in ipairs(shown) do
      local v = e.gph or 0
      if v > maxV then maxV = v; best = e end
      if e.gph then sum = sum + e.gph; cnt = cnt + 1 end
    end
    local top = ns.NiceTop(maxV)
    self.scale:SetText(n > 0 and ("max " .. ns.Coins(top, true, 9)) or "")
    for i, g in ipairs(grid) do
      g:ClearAllPoints()
      g:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, (h - 2) * i / 4)
      g:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, (h - 2) * i / 4)
      g:SetShown(n > 0)
    end
    local slot = w / math.max(n, 8)
    local bw = math.max(2, slot * 0.68)
    for i, e in ipairs(shown) do
      local b = bar(i)
      b.entry = e
      b:ClearAllPoints()
      b:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", (i - 1) * slot + (slot - bw) / 2, 0)
      b:SetSize(bw, h)
      b.fill:SetHeight(math.max(1, math.min(1, (e.gph or 0) / top) * (h - 2)))
      local isBest = e == best
      gradient(b.fill, isBest and GOLD or BRONZE, 0.55, isBest and 1 or 0.85)
      b.cap:SetVertexColor(1, 0.95, 0.7, isBest and 1 or 0.6)
      b:Show()
    end
    for i = n + 1, #bars do bars[i]:Hide() end
    -- the average across the sessions, dashed
    local di = 0
    if cnt > 0 then
      local avg = sum / cnt
      local ay = math.min(1, avg / top) * (h - 2)
      for x = 0, w - 6, 9 do
        di = di + 1
        local dsh = dashes[di]
        if not dsh then
          dsh = tex(box, "OVERLAY", 2)
          dsh:SetSize(5, 1)
          dashes[di] = dsh
        end
        dsh:ClearAllPoints()
        dsh:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", x, ay)
        dsh:SetVertexColor(AMBER[1], AMBER[2], AMBER[3], 0.85)
        dsh:Show()
      end
      avgLabel:ClearAllPoints()
      avgLabel:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -4, math.min(h - 12, ay + 3))
      avgLabel:SetText("|cffff9933" .. L.GRAPH_AVG_LINE:format(ns.Coins(avg, true, 9)) .. "|r")
      avgLabel:Show()
    else
      avgLabel:Hide()
    end
    for i = di + 1, #dashes do dashes[i]:Hide() end
    self.first:SetText(n > 0 and date("%d/%m", shown[1].started or 0) or "")
    self.last:SetText(n > 1 and date("%d/%m", shown[n].started or 0) or "")
  end

  return f
end
