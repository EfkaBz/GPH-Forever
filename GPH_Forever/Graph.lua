-- GPH (Forever): Graph page. A line chart of the session in two modes: the GPH over time (a moving
-- average over the rate window) or the gold earned so far. Gradient area under the curve, round
-- scale with a dotted grid, time axis, dashed session average, peak marker, four key figures on
-- top, and a crosshair that follows the mouse with the figures of that moment. The curve sweeps in
-- from the left when the page opens or the mode changes.
local _, ns = ...
local L, S = ns.L, ns.Skin

local WHITE = "Interface\\Buttons\\WHITE8x8"
local CHART_H = 300
local MAX_POINTS = 120
local GOLD = { 1, 0.82, 0.1 }
local AMBER = { 1, 0.55, 0.15 }

local G = { lines = {}, areas = {}, gridDots = {}, avgDashes = {}, xLabels = {}, yLabels = {}, tiles = {} }
G.mode = "gph"

-- data -------------------------------------------------------------------------
-- the session's total at a moment of play, from the minute samples
local function valueAt(samples, t)
  local v = 0
  for _, p in ipairs(samples) do
    if p.t <= t then v = p.v else break end
  end
  return v
end

-- { {t, v}, ... }: GPH (moving average) or total earned, at most MAX_POINTS points
local function series(mode, st, samples)
  if not samples then
    local s = ns.Session()
    samples = s and s.samples or {}
  end
  local raw = {}
  for _, p in ipairs(samples) do raw[#raw + 1] = p end
  raw[#raw + 1] = { t = st.secs, v = st.total }
  local out = {}
  if mode == "total" then
    out[1] = { t = 0, v = 0 }
    for _, p in ipairs(raw) do out[#out + 1] = { t = p.t, v = p.v } end
  else
    local win = (ns.db.rateWindow or 10) * 60
    for _, p in ipairs(raw) do
      if p.t >= 120 then
        local span = math.min(win, p.t)
        local g = (p.v - valueAt(raw, p.t - span)) / span * 3600
        out[#out + 1] = { t = p.t, v = math.max(0, g) }
      end
    end
  end
  -- fewer points for long sessions (always keeping the last one)
  if #out > MAX_POINTS then
    local k = math.ceil(#out / MAX_POINTS)
    local thin = {}
    for i = 1, #out, k do thin[#thin + 1] = out[i] end
    if thin[#thin] ~= out[#out] then thin[#thin + 1] = out[#out] end
    out = thin
  end
  return out
end

-- the best GPH reached in a session (s: the session, st: its Stats())
function ns.PeakRate(s, st)
  local peak
  for _, p in ipairs(series("gph", st, s.samples or {})) do if not peak or p.v > peak.v then peak = p end end
  return peak and { v = peak.v, t = peak.t } or nil
end

-- a round top for the scale (in copper), above the highest value
local function niceTop(max)
  if max <= 0 then return 10000 end
  local g = max / 10000
  for _, v in ipairs({ 0.5, 1, 2, 2.5, 5, 10, 15, 20, 25, 30, 40, 50, 75, 100, 150, 200, 250, 300, 400, 500,
    750, 1000, 1500, 2000, 2500, 5000, 10000, 20000, 50000 }) do
    if v >= g * 1.08 then return v * 10000 end
  end
  return math.ceil(g * 1.1) * 10000
end

ns.NiceTop = niceTop

-- pools ------------------------------------------------------------------------
local function texture(parent, layer, sub)
  local t = parent:CreateTexture(nil, layer, nil, sub)
  t:SetTexture(WHITE)
  return t
end
local function pooled(pool, i, make)
  local o = pool[i]
  if not o then o = make(); pool[i] = o end
  return o
end
local function hideFrom(pool, i)
  for k = i, #pool do pool[k]:Hide() end
end

-- a diamond-shaped point (a small square turned by 45 degrees, with a dark rim)
local function diamond(parent, size, r, g, b)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(size + 4, size + 4)
  local rim = texture(f, "OVERLAY", 1)
  rim:SetSize(size + 3, size + 3)
  rim:SetPoint("CENTER")
  rim:SetVertexColor(0, 0, 0, 0.9)
  rim:SetRotation(math.rad(45))
  local core = texture(f, "OVERLAY", 2)
  core:SetSize(size, size)
  core:SetPoint("CENTER")
  core:SetVertexColor(r, g, b, 1)
  core:SetRotation(math.rad(45))
  f.core = core
  return f
end

-- build --------------------------------------------------------------------------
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

local function setMode(mode)
  G.mode = mode
  for k, b in pairs(G.modeButtons) do if k == mode then b:LockHighlight() else b:UnlockHighlight() end end
  G.reveal()
  ns.Refresh()
end

local function buildGraph(page)
  G.page = page

  -- key figures
  local names = { L.KPI_NOW, L.KPI_PEAK, L.KPI_AVG, L.KPI_TREND }
  for i = 1, 4 do
    local t = tile(page, names[i])
    G.tiles[i] = t
  end
  page:HookScript("OnSizeChanged", function(self, w)
    local tw = (w - 12 - 3 * 6) / 4
    for i, t in ipairs(G.tiles) do
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", 6 + (i - 1) * (tw + 6), -4)
      t:SetWidth(tw)
    end
  end)

  -- title and mode buttons
  G.title = S.Text(page, "GameFontNormal")
  G.title:SetPoint("TOPLEFT", 10, -64)
  G.modeButtons = {}
  local total = S.Button(page, L.GRAPH_MODE_TOTAL, 110, 20, function() setMode("total") end)
  total:SetPoint("TOPRIGHT", -8, -60)
  local gph = S.Button(page, L.GRAPH_MODE_GPH, 110, 20, function() setMode("gph") end)
  gph:SetPoint("RIGHT", total, "LEFT", -4, 0)
  G.modeButtons = { gph = gph, total = total }

  -- the chart box
  local box = CreateFrame("Frame", nil, page)
  box:SetPoint("TOPLEFT", 58, -88)
  box:SetPoint("TOPRIGHT", -12, -88)
  box:SetHeight(CHART_H + 8)
  S.Panel(box)
  local chart = CreateFrame("Frame", nil, box)
  chart:SetPoint("TOPLEFT", 4, -4)
  chart:SetPoint("BOTTOMRIGHT", -4, 4)
  G.chart = chart
  local shade = chart:CreateTexture(nil, "BACKGROUND")
  shade:SetAllPoints()
  shade:SetTexture(WHITE)
  if shade.SetGradient and CreateColor then
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.55), CreateColor(0.12, 0.09, 0.03, 0.35))
  else
    shade:SetVertexColor(0, 0, 0, 0.45)
  end

  -- the curve is drawn in a canvas inside a clipping frame, so it can sweep in from the left
  local clip = CreateFrame("Frame", nil, chart)
  clip:SetPoint("BOTTOMLEFT")
  clip:SetHeight(1)
  if clip.SetClipsChildren then clip:SetClipsChildren(true) end
  G.clip = clip
  local canvas = CreateFrame("Frame", nil, clip)
  canvas:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT")
  canvas:SetPoint("TOPRIGHT", chart, "TOPRIGHT")
  G.canvas = canvas

  -- the session average (dashed) and the peak marker
  G.avgLabel = S.Text(chart, "GameFontNormalSmall", "RIGHT")
  G.peak = diamond(canvas, 7, 1, 0.95, 0.6)
  G.peakLabel = S.Text(canvas, "GameFontHighlightSmall", "CENTER")
  G.last = diamond(canvas, 6, GOLD[1], GOLD[2], GOLD[3])
  local glow = texture(G.last, "BACKGROUND")
  glow:SetSize(18, 18)
  glow:SetPoint("CENTER")
  glow:SetTexture("Interface\\Cooldown\\star4")
  glow:SetBlendMode("ADD")
  glow:SetVertexColor(1, 0.8, 0.3, 0.7)
  local pulse = G.last:CreateAnimationGroup()
  pulse:SetLooping("BOUNCE")
  local a = pulse:CreateAnimation("Alpha")
  a:SetFromAlpha(1)
  a:SetToAlpha(0.45)
  a:SetDuration(0.9)
  a:SetSmoothing("IN_OUT")
  pulse:Play()

  -- the crosshair
  local hover = CreateFrame("Frame", nil, chart)
  hover:SetAllPoints()
  hover:EnableMouse(true)
  hover:SetFrameLevel(chart:GetFrameLevel() + 10)
  G.vline = texture(hover, "OVERLAY")
  G.vline:SetWidth(1)
  G.vline:SetVertexColor(1, 0.9, 0.6, 0.45)
  G.dot = diamond(hover, 8, 1, 1, 1)
  local tip = CreateFrame("Frame", nil, hover)
  tip:SetSize(170, 52)
  tip:SetFrameLevel(hover:GetFrameLevel() + 5)
  S.Panel(tip)
  tip.time = S.Text(tip, "GameFontNormalSmall")
  tip.time:SetPoint("TOPLEFT", 10, -9)
  tip.value = S.Text(tip, "GameFontHighlight")
  tip.value:SetPoint("TOPLEFT", 10, -23)
  tip.sub = S.Text(tip, "GameFontDisableSmall")
  tip.sub:SetPoint("TOPLEFT", 10, -37)
  G.tip = tip
  local function hideHover()
    G.vline:Hide(); G.dot:Hide(); tip:Hide()
  end
  hideHover()
  hover:SetScript("OnEnter", function(self)
    self:SetScript("OnUpdate", function()
      local pts = G.points
      if not pts or #pts == 0 then hideHover() return end
      local x = GetCursorPosition() / self:GetEffectiveScale() - self:GetLeft()
      local best, bd
      for _, p in ipairs(pts) do
        local d = math.abs(p.x - x)
        if not bd or d < bd then best, bd = p, d end
      end
      if not best then return end
      G.vline:ClearAllPoints()
      G.vline:SetPoint("TOPLEFT", self, "TOPLEFT", best.x, 0)
      G.vline:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", best.x, 0)
      G.vline:Show()
      G.dot:ClearAllPoints()
      G.dot:SetPoint("CENTER", self, "BOTTOMLEFT", best.x, best.y)
      G.dot:Show()
      tip.time:SetText(L.GRAPH_AT:format(ns.Clock(best.t, true)))
      tip.value:SetText(G.mode == "total" and ns.Coins(best.v) or (ns.Coins(best.v, true) .. " |cffa0a0a0/h|r"))
      tip.sub:SetText(G.mode == "total" and L.GRAPH_TIP_TOTAL or L.GRAPH_TIP_GPH:format(ns.db.rateWindow))
      local w = self:GetWidth()
      tip:ClearAllPoints()
      local tx = best.x + 12
      if tx + tip:GetWidth() > w then tx = best.x - 12 - tip:GetWidth() end
      local ty = math.min(CHART_H - 6, math.max(tip:GetHeight() + 6, best.y + 30))
      tip:SetPoint("TOPLEFT", self, "BOTTOMLEFT", tx, ty)
      tip:Show()
    end)
  end)
  hover:SetScript("OnLeave", function(self) self:SetScript("OnUpdate", nil); hideHover() end)

  G.empty = S.Text(chart, "GameFontDisable", "CENTER")
  G.empty:SetPoint("CENTER")
  G.empty:SetText(L.GRAPH_EMPTY)

  -- legend
  local y = -88 - CHART_H - 8 - 24
  local sw1 = texture(page, "ARTWORK")
  sw1:SetSize(18, 3)
  sw1:SetPoint("TOPLEFT", 60, y - 6)
  sw1:SetVertexColor(GOLD[1], GOLD[2], GOLD[3])
  G.legend1 = S.Text(page, "GameFontHighlightSmall")
  G.legend1:SetPoint("LEFT", sw1, "RIGHT", 6, 0)
  G.legendDash = {}
  for i = 1, 3 do
    local d = texture(page, "ARTWORK")
    d:SetSize(4, 2)
    d:SetPoint("LEFT", G.legend1, "RIGHT", 24 + (i - 1) * 7, 0)
    d:SetVertexColor(AMBER[1], AMBER[2], AMBER[3])
    G.legendDash[i] = d
  end
  G.legend2 = S.Text(page, "GameFontHighlightSmall")
  G.legend2:SetPoint("LEFT", G.legendDash[3], "RIGHT", 6, 0)
  G.legend2:SetText(L.GRAPH_LEGEND_AVG)

  -- sweep in when the page opens
  local progress = 1
  function G.reveal()
    S.Tween(G.clip, { dur = 0.7, from = 0, to = 1, set = function(v)
      progress = v
      G.clip:SetWidth(math.max(1, G.chart:GetWidth() * v))
    end })
  end
  G.progress = function() return progress end
  page:HookScript("OnShow", function() G.reveal() end)
  chart:HookScript("OnSizeChanged", function(self, w, h)
    G.clip:SetHeight(h)
    G.clip:SetWidth(math.max(1, w * progress))
  end)
  setMode("gph")
end

-- paint ----------------------------------------------------------------------------
local function paintGraph()
  local st = ns.Stats()
  local mode = G.mode
  local pts = series(mode, st)
  local chart = G.chart
  local w, h = chart:GetWidth(), chart:GetHeight()
  if w <= 1 or h <= 1 then return end

  -- key figures
  local peak
  local gphPts = mode == "gph" and pts or series("gph", st)
  for _, p in ipairs(gphPts) do if not peak or p.v > peak.v then peak = p end end
  G.tiles[1].value:SetText(st.now and ns.Coins(st.now, true, 14) or ("|cffa0a0a0" .. L.WAITING .. "|r"))
  G.tiles[1].sub:SetText(L.MINUTES:format(ns.db.rateWindow))
  G.tiles[2].value:SetText(peak and ns.Coins(peak.v, true, 14) or "-")
  G.tiles[2].sub:SetText(peak and ns.Clock(peak.t) or "")
  G.tiles[3].value:SetText(st.avg and ns.Coins(st.avg, true, 14) or "-")
  G.tiles[3].sub:SetText(ns.Clock(st.secs))
  if st.now and st.avg and st.avg > 0 then
    local pct = (st.now - st.avg) / st.avg * 100
    local col = pct >= 0 and "|cff40ff40+" or "|cffff5050"
    G.tiles[4].value:SetText(("%s%d%%|r"):format(col, math.floor(pct + (pct >= 0 and 0.5 or -0.5))))
    G.tiles[4].sub:SetText(pct >= 0 and L.KPI_UP or L.KPI_DOWN)
  else
    G.tiles[4].value:SetText("-")
    G.tiles[4].sub:SetText("")
  end

  G.title:SetText(mode == "total" and L.GRAPH_TITLE_TOTAL or L.GRAPH_TITLE_GPH:format(ns.db.rateWindow))
  G.legend1:SetText(mode == "total" and L.GRAPH_LEGEND_TOTAL or L.GRAPH_LEGEND_GPH:format(ns.db.rateWindow))

  local has = #pts >= 2 and st.secs >= 120
  G.empty:SetShown(not has)

  -- scales
  local maxV = 0
  for _, p in ipairs(pts) do if p.v > maxV then maxV = p.v end end
  if mode == "gph" and st.avg and st.avg > maxV then maxV = st.avg end
  local top = niceTop(maxV)
  local span = math.max(st.secs, 600)
  local function X(t) return t / span * w end
  local function Y(v) return math.min(1, math.max(0, v / top)) * (h - 4) end

  -- grid: dotted lines and the scale on the left
  local di = 0
  for i = 0, 4 do
    local gy = (h - 4) * i / 4
    local lbl = pooled(G.yLabels, i + 1, function() return S.Text(G.page, "GameFontHighlightSmall", "RIGHT") end)
    lbl:ClearAllPoints()
    lbl:SetPoint("RIGHT", chart, "BOTTOMLEFT", -8, gy)
    lbl:SetText(ns.Coins(top * i / 4, true, 10))
    lbl:Show()
    if i > 0 then
      for x = 0, w, 8 do
        di = di + 1
        local d = pooled(G.gridDots, di, function()
          local t = texture(chart, "BORDER")
          t:SetSize(3, 1)
          return t
        end)
        d:ClearAllPoints()
        d:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, gy)
        d:SetVertexColor(0.85, 0.7, 0.3, i == 4 and 0.12 or 0.22)
        d:Show()
      end
    end
  end
  hideFrom(G.gridDots, di + 1)

  -- time axis: a round step giving at most 7 labels
  local stepM = 5
  for _, m in ipairs({ 5, 10, 15, 30, 60, 120, 180, 240 }) do
    stepM = m
    if span / (m * 60) <= 7 then break end
  end
  local xi = 0
  for t = 0, span, stepM * 60 do
    xi = xi + 1
    local lbl = pooled(G.xLabels, xi, function() return S.Text(G.page, "GameFontHighlightSmall", "CENTER") end)
    lbl:ClearAllPoints()
    lbl:SetPoint("TOP", chart, "BOTTOMLEFT", X(t), -8)
    lbl:SetText(ns.Clock(t))
    lbl:Show()
  end
  hideFrom(G.xLabels, xi + 1)

  -- the curve: gradient area under it and a line on top
  local canvas = G.canvas
  local pos = {}
  if has then
    for i, p in ipairs(pts) do pos[i] = { x = X(p.t), y = Y(p.v), t = p.t, v = p.v } end
  end
  G.points = pos
  local lc = mode == "total" and AMBER or GOLD
  local li, ai = 0, 0
  for i = 2, #pos do
    local a, b = pos[i - 1], pos[i]
    if b.x - a.x >= 0.5 then
      -- area: a column whose top corners follow the curve
      ai = ai + 1
      local tex = pooled(G.areas, ai, function() return texture(canvas, "ARTWORK", 0) end)
      local hi = math.max(a.y, b.y, 1)
      tex:ClearAllPoints()
      tex:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", a.x, 0)
      tex:SetSize(b.x - a.x + 0.5, hi)
      if tex.SetGradient and CreateColor then
        tex:SetGradient("VERTICAL", CreateColor(lc[1], lc[2], lc[3], 0.02), CreateColor(lc[1], lc[2], lc[3], 0.38))
      else
        tex:SetVertexColor(lc[1], lc[2], lc[3], 0.2)
      end
      if tex.SetVertexOffset then
        tex:SetVertexOffset(1, 0, -(hi - a.y)) -- upper left
        tex:SetVertexOffset(3, 0, -(hi - b.y)) -- upper right
      end
      tex:Show()
      -- line: a soft wide glow under a crisp line
      if canvas.CreateLine then
        for pass = 1, 2 do
          li = li + 1
          local ln = pooled(G.lines, li, function() return canvas:CreateLine(nil, "OVERLAY") end)
          ln:SetTexture(WHITE)
          if pass == 1 then
            ln:SetThickness(6)
            ln:SetVertexColor(lc[1], lc[2], lc[3], 0.16)
          else
            ln:SetThickness(2)
            ln:SetVertexColor(lc[1], lc[2], lc[3], 1)
          end
          ln:SetStartPoint("BOTTOMLEFT", canvas, a.x, a.y)
          ln:SetEndPoint("BOTTOMLEFT", canvas, b.x, b.y)
          ln:Show()
        end
      end
    end
  end
  hideFrom(G.areas, ai + 1)
  hideFrom(G.lines, li + 1)

  -- the session average, dashed (GPH mode)
  local dash = 0
  if has and mode == "gph" and st.avg then
    local ay = Y(st.avg)
    for x = 0, w - 8, 12 do
      dash = dash + 1
      local d = pooled(G.avgDashes, dash, function()
        local t = texture(chart, "ARTWORK", 2)
        t:SetSize(7, 2)
        return t
      end)
      d:ClearAllPoints()
      d:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", x, ay - 1)
      d:SetVertexColor(AMBER[1], AMBER[2], AMBER[3], 0.85)
      d:Show()
    end
    G.avgLabel:ClearAllPoints()
    G.avgLabel:SetPoint("BOTTOMLEFT", chart, "BOTTOMLEFT", 6, ay + 4)
    G.avgLabel:SetText("|cffff9933" .. L.GRAPH_AVG_LINE:format(ns.Coins(st.avg, true, 10)) .. "|r")
    G.avgLabel:Show()
  else
    G.avgLabel:Hide()
  end
  hideFrom(G.avgDashes, dash + 1)

  -- the highest point and the latest one
  local pk, pi
  for i, p in ipairs(pos) do if not pk or p.v > pk.v then pk, pi = p, i end end
  if has and pk and pk.v > 0 then
    G.peak:ClearAllPoints()
    G.peak:SetPoint("CENTER", canvas, "BOTTOMLEFT", pk.x, pk.y)
    G.peak:Show()
    G.peakLabel:ClearAllPoints()
    G.peakLabel:SetPoint("BOTTOM", canvas, "BOTTOMLEFT", math.max(40, math.min(w - 40, pk.x)), math.min(h - 14, pk.y + 8))
    G.peakLabel:SetText(L.GRAPH_PEAK:format(ns.Coins(pk.v, true, 10)))
    G.peakLabel:Show()
  else
    G.peak:Hide()
    G.peakLabel:Hide()
  end
  local last = pos[#pos]
  if has and last then
    G.last:ClearAllPoints()
    G.last:SetPoint("CENTER", canvas, "BOTTOMLEFT", last.x, last.y)
    G.last:Show()
  else
    G.last:Hide()
  end
end

ns.AddPage("graph", buildGraph, paintGraph)

-- compact graph (mini window) ------------------------------------------------------
-- The GPH curve of the session in a small dark panel: gradient area, line, dashed session
-- average, the latest point, the scale top in a corner. Hovering shows the figure of that moment;
-- a click opens the Graph page.
-- opts (optional): { source = function() return samples, st end, title = text, noClick = true }
-- st: { secs, total, avg } (default: the current session)
function ns.CreateMiniGraph(parent, height, opts)
  opts = opts or {}
  local f = CreateFrame("Button", nil, parent)
  f:SetHeight(height)
  f:EnableMouse(true)
  f:RegisterForClicks("LeftButtonUp")
  S.Panel(f)
  local box = CreateFrame("Frame", nil, f)
  box:SetPoint("TOPLEFT", 6, -16)
  box:SetPoint("BOTTOMRIGHT", -6, 5)
  local shade = texture(box, "BACKGROUND")
  shade:SetAllPoints()
  if shade.SetGradient and CreateColor then
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.45), CreateColor(0.12, 0.09, 0.02, 0.35))
  else
    shade:SetVertexColor(0, 0, 0, 0.4)
  end
  f.title = S.Text(f, "GameFontNormalSmall")
  f.title:SetPoint("TOPLEFT", 8, -4)
  f.scale = S.Text(f, "GameFontDisableSmall", "RIGHT")
  f.scale:SetPoint("TOPRIGHT", -8, -4)
  f.empty = S.Text(box, "GameFontDisableSmall", "CENTER")
  f.empty:SetPoint("CENTER")
  f.empty:SetText(L.GRAPH_EMPTY)
  f.last = diamond(box, 5, GOLD[1], GOLD[2], GOLD[3])
  local P = { areas = {}, lines = {}, dashes = {}, grid = {} }
  -- base lines of the grid (a quarter, half and three quarters of the scale)
  for i = 1, 3 do
    local g = texture(box, "BORDER")
    g:SetHeight(1)
    g:SetVertexColor(0.85, 0.7, 0.3, 0.12)
    P.grid[i] = g
  end
  local hover = texture(box, "OVERLAY", 3)
  hover:SetWidth(1)
  hover:SetVertexColor(1, 1, 1, 0.35)
  hover:Hide()

  function f:Paint()
    local samples, st
    if opts.source then samples, st = opts.source() else st = ns.Stats() end
    if not st then return end
    local pts = series("gph", st, samples)
    local w, h = box:GetWidth(), box:GetHeight()
    if w <= 1 or h <= 1 then return end
    local has = #pts >= 2 and st.secs >= 120
    self.empty:SetShown(not has)
    self.empty:SetText(self.emptyText or L.GRAPH_EMPTY)
    self.title:SetText(opts.title or L.MINI_GRAPH_TITLE:format(ns.db.rateWindow))
    local maxV = 0
    for _, p in ipairs(pts) do if p.v > maxV then maxV = p.v end end
    if st.avg and st.avg > maxV then maxV = st.avg end
    local top = niceTop(maxV)
    self.scale:SetText(has and ("max " .. ns.Coins(top, true, 9)) or "")
    for i, g in ipairs(P.grid) do
      g:ClearAllPoints()
      g:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", 0, (h - 2) * i / 4)
      g:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", 0, (h - 2) * i / 4)
      g:SetShown(has)
    end
    local span = math.max(st.secs, 600)
    local function X(t) return t / span * w end
    local function Y(v) return math.min(1, math.max(0, v / top)) * (h - 2) end
    local pos = {}
    if has then for i, p in ipairs(pts) do pos[i] = { x = X(p.t), y = Y(p.v), t = p.t, v = p.v } end end
    self.points = pos
    local ai, li = 0, 0
    for i = 2, #pos do
      local a, b = pos[i - 1], pos[i]
      if b.x - a.x >= 0.5 then
        ai = ai + 1
        local tex = pooled(P.areas, ai, function() return texture(box, "ARTWORK", 0) end)
        local hi = math.max(a.y, b.y, 1)
        tex:ClearAllPoints()
        tex:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", a.x, 0)
        tex:SetSize(b.x - a.x + 0.5, hi)
        if tex.SetGradient and CreateColor then
          tex:SetGradient("VERTICAL", CreateColor(GOLD[1], GOLD[2], GOLD[3], 0.03), CreateColor(GOLD[1], GOLD[2], GOLD[3], 0.4))
        else
          tex:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.2)
        end
        if tex.SetVertexOffset then
          tex:SetVertexOffset(1, 0, -(hi - a.y))
          tex:SetVertexOffset(3, 0, -(hi - b.y))
        end
        tex:Show()
        if box.CreateLine then
          for pass = 1, 2 do
            li = li + 1
            local ln = pooled(P.lines, li, function() return box:CreateLine(nil, "OVERLAY") end)
            ln:SetTexture(WHITE)
            ln:SetThickness(pass == 1 and 4 or 1.5)
            ln:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], pass == 1 and 0.15 or 1)
            ln:SetStartPoint("BOTTOMLEFT", box, a.x, a.y)
            ln:SetEndPoint("BOTTOMLEFT", box, b.x, b.y)
            ln:Show()
          end
        end
      end
    end
    hideFrom(P.areas, ai + 1)
    hideFrom(P.lines, li + 1)
    -- the session average, dashed
    local di = 0
    if has and st.avg then
      local ay = Y(st.avg)
      for x = 0, w - 6, 9 do
        di = di + 1
        local d = pooled(P.dashes, di, function()
          local t = texture(box, "ARTWORK", 2)
          t:SetSize(5, 1)
          return t
        end)
        d:ClearAllPoints()
        d:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", x, ay)
        d:SetVertexColor(AMBER[1], AMBER[2], AMBER[3], 0.8)
        d:Show()
      end
    end
    hideFrom(P.dashes, di + 1)
    local lp = pos[#pos]
    if has and lp then
      self.last:ClearAllPoints()
      self.last:SetPoint("CENTER", box, "BOTTOMLEFT", lp.x, lp.y)
      self.last:Show()
    else
      self.last:Hide()
    end
  end

  -- hover: the figure of the moment under the mouse
  local function nearest(x)
    local best
    for _, p in ipairs(f.points or {}) do
      if not best or math.abs(p.x - x) < math.abs(best.x - x) then best = p end
    end
    return best
  end
  f:SetScript("OnUpdate", function(self)
    if not self:IsMouseOver() or not self.points or #self.points < 2 then
      if hover:IsShown() then hover:Hide(); GameTooltip:Hide() end
      return
    end
    local cx = GetCursorPosition() / box:GetEffectiveScale() - box:GetLeft()
    local p = nearest(cx)
    if not p then return end
    hover:ClearAllPoints()
    hover:SetPoint("TOPLEFT", box, "TOPLEFT", p.x, 0)
    hover:SetPoint("BOTTOMLEFT", box, "BOTTOMLEFT", p.x, 0)
    hover:Show()
    if self.tipAt ~= p then
      self.tipAt = p
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:AddLine(L.GRAPH_AT:format(ns.Clock(p.t)), 1, 0.82, 0)
      GameTooltip:AddDoubleLine(L.GRAPH_MODE_GPH, ns.Coins(p.v, true), 1, 1, 1, 1, 1, 1)
      GameTooltip:AddLine(L.GRAPH_TIP_GPH:format(ns.db.rateWindow), 0.6, 0.6, 0.6)
      if not opts.noClick then GameTooltip:AddLine(L.MINI_GRAPH_CLICK, 0.5, 0.8, 1) end
      GameTooltip:Show()
    end
  end)
  f:SetScript("OnLeave", function(self) self.tipAt = nil; hover:Hide(); GameTooltip:Hide() end)
  f:SetScript("OnClick", function() if opts.noClick then return end if ns.OpenTab then ns.OpenTab("graph") else ns.ToggleMain() end end)
  return f
end
