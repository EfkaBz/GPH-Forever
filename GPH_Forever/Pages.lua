-- GPH (Forever): Sell, Dungeons and Graph pages of the main window
local _, ns = ...
local L, S = ns.L, ns.Skin

local function itemCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local n = f and f(id)
  return (type(n) == "number" and ns.readable(n)) and n or 0
end

-- a thin gold rule under a header
local function rule(parent, anchor)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  t:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
  t:SetHeight(1)
  t:SetColorTexture(0.6, 0.5, 0.2, 0.6)
  return t
end

-- Sell: what to do with what you looted ------------------------------------------
local sell = { rows = {}, heads = {} }
local SELL_COLS = { -100, -4 }
local GROUPS = {
  { key = "ah", label = "SELL_AH", color = "|cff40ff40" },
  { key = "de", label = "SELL_DE", color = "|cffc080ff" },
  { key = "vendor", label = "SELL_VENDOR", color = "|cffffd100" },
  { key = "box", label = "SELL_BOX", color = "|cff80c0ff" },
}

local function buildSell(page)
  local head = CreateFrame("Frame", nil, page)
  head:SetPoint("TOPLEFT", 8, -6)
  head:SetPoint("TOPRIGHT", -30, -6)
  head:SetHeight(18)
  local n = S.Text(head, "GameFontNormal")
  n:SetPoint("LEFT", 24, 0)
  n:SetText(L.COL_ITEM)
  local each = S.Text(head, "GameFontNormal", "RIGHT")
  each:SetPoint("RIGHT", SELL_COLS[1], 0)
  each:SetText(L.COL_EACH)
  local tot = S.Text(head, "GameFontNormal", "RIGHT")
  tot:SetPoint("RIGHT", SELL_COLS[2], 0)
  tot:SetText(L.COL_TOTAL)
  rule(head, head)

  local sf, content = S.Scroll(page)
  sf:SetPoint("TOPLEFT", 8, -30)
  sf:SetPoint("BOTTOMRIGHT", -30, 28)
  sell.content = content
  sell.total = S.Text(page, "GameFontNormalLarge", "RIGHT")
  sell.total:SetPoint("BOTTOMRIGHT", -34, 8)
  sell.totalL = S.Text(page, "GameFontNormal")
  sell.totalL:SetPoint("BOTTOMLEFT", 12, 8)
  sell.totalL:SetText(L.SELL_TOTAL)
  sell.empty = S.Text(page, "GameFontDisable", "CENTER")
  sell.empty:SetPoint("CENTER")
  sell.empty:SetText(L.SELL_EMPTY)
end

local function paintSell()
  local groups = { ah = {}, de = {}, vendor = {}, box = {} }
  local sums = { ah = 0, de = 0, vendor = 0, box = 0 }
  for _, e in ipairs(ns.LootList()) do
    local n = e.n
    if ns.db.sellBagsOnly then n = math.min(n, itemCount(e.id)) end
    local key = e.box and "box" or e.bestKind
    local each = e.box and (ns.BoxAverage(e.id) or e.best) or e.best
    if n > 0 and key and groups[key] then
      local copy = {}
      for k, v in pairs(e) do copy[k] = v end
      copy.n, copy.sellEach, copy.sellValue = n, each, each and each * n or nil
      table.insert(groups[key], copy)
      sums[key] = sums[key] + (copy.sellValue or 0)
    end
  end
  local y, ri, hi, grand, any = 0, 0, 0, 0, false
  for _, g in ipairs(GROUPS) do
    local list = groups[g.key]
    if #list > 0 then
      any = true
      hi = hi + 1
      local h = sell.heads[hi]
      if not h then
        h = CreateFrame("Frame", nil, sell.content)
        h:SetHeight(22)
        h.label = S.Text(h, "GameFontNormal")
        h.label:SetPoint("LEFT", 2, 0)
        h.value = S.Text(h, "GameFontHighlight", "RIGHT")
        h.value:SetPoint("RIGHT", SELL_COLS[2], 0)
        local line = h:CreateTexture(nil, "ARTWORK")
        line:SetPoint("BOTTOMLEFT"); line:SetPoint("BOTTOMRIGHT"); line:SetHeight(1)
        line:SetColorTexture(0.6, 0.5, 0.2, 0.35)
        sell.heads[hi] = h
      end
      h:ClearAllPoints()
      h:SetPoint("TOPLEFT", 0, -y)
      h:SetPoint("RIGHT", sell.content, "RIGHT")
      h.label:SetText(g.color .. L[g.label] .. "|r  |cffa0a0a0(" .. #list .. ")|r")
      h.value:SetText(ns.Coins(sums[g.key], true))
      h:Show()
      y = y + 24
      grand = grand + sums[g.key]
      for _, e in ipairs(list) do
        ri = ri + 1
        local row = sell.rows[ri]
        if not row then
          row = ns.LootRow(sell.content, 18, SELL_COLS)
          sell.rows[ri] = row
        end
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 6, -y)
        row:SetPoint("RIGHT", sell.content, "RIGHT")
        row:Set(e, { e.sellEach and ns.Coins(e.sellEach, true) or "-", e.sellValue and ns.Coins(e.sellValue, true) or "-" })
        y = y + 18
      end
      y = y + 6
    end
  end
  for i = hi + 1, #sell.heads do sell.heads[i]:Hide() end
  for i = ri + 1, #sell.rows do sell.rows[i]:Hide() end
  sell.content:SetHeight(math.max(1, y))
  sell.empty:SetShown(not any)
  sell.total:SetText(ns.Coins(grand, true, 14))
end

ns.AddPage("sell", buildSell, paintSell)

-- Dungeons: each dungeon's runs, and the one you're in ---------------------------
local dun = { rows = {} }
local DUN_COLS = { -380, -290, -190, -96, -4 }

local function runTooltip(row)
  local d = row.entry
  if not d then return end
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:AddLine(d.name, 1, 0.82, 0)
  GameTooltip:AddDoubleLine(L.DUN_TOTAL, ns.Coins(d.value, true), 1, 1, 1, 1, 1, 1)
  GameTooltip:AddDoubleLine(L.DUN_TIME_TOTAL, ns.Clock(d.secs), 1, 1, 1, 1, 1, 1)
  if (d.picks or 0) > 0 then GameTooltip:AddDoubleLine(L.PICKS, tostring(d.picks), 1, 1, 1, 1, 1, 1) end
  local runs = ns.RunsOf(d.name, 8)
  if #runs > 0 then
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L.DUN_LAST_RUNS, 1, 0.82, 0)
    for _, r in ipairs(runs) do
      local f = ns.RunFigures(r)
      GameTooltip:AddDoubleLine(date("%d/%m %H:%M", r.started or 0) .. "  " .. ns.Clock(f.secs),
        ns.Coins(f.total, true) .. (f.gph and ("  |cffa0a0a0" .. ns.Coins(f.gph, true) .. "/h|r") or ""), 0.8, 0.8, 0.8, 1, 1, 1)
    end
  end
  GameTooltip:Show()
end

local function buildDungeons(page)
  -- the run you're in
  local cur = CreateFrame("Frame", nil, page)
  cur:SetPoint("TOPLEFT", 6, -4)
  cur:SetPoint("TOPRIGHT", -6, -4)
  cur:SetHeight(86)
  S.Panel(cur)
  dun.curTitle = S.Text(cur, "GameFontNormal")
  dun.curTitle:SetPoint("TOPLEFT", 12, -10)
  dun.curName = S.Text(cur, "GameFontHighlightLarge", "RIGHT")
  dun.curName:SetPoint("TOPRIGHT", -12, -9)
  local function pair(y, label)
    local l = S.Text(cur, "GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", 12, y)
    l:SetText(label)
    local v = S.Text(cur, "GameFontHighlight", "RIGHT")
    v:SetPoint("TOPRIGHT", -12, y)
    return v
  end
  dun.curTime = pair(-32, L.PLAYTIME)
  dun.curTotal = pair(-48, L.TOTAL)
  dun.curRate = pair(-64, L.GPH_AVG)

  local head = CreateFrame("Frame", nil, page)
  head:SetPoint("TOPLEFT", 8, -98)
  head:SetPoint("TOPRIGHT", -30, -98)
  head:SetHeight(18)
  local n = S.Text(head, "GameFontNormal")
  n:SetPoint("LEFT", 4, 0)
  n:SetText(L.DUN_NAME)
  for i, txt in ipairs({ L.DUN_RUNS, L.DUN_AVG_TIME, L.DUN_AVG_VALUE, L.DUN_BEST, L.HIST_GPH }) do
    local t = S.Text(head, "GameFontNormal", "RIGHT")
    t:SetPoint("RIGHT", DUN_COLS[i], 0)
    t:SetText(txt)
  end
  rule(head, head)

  local sf, content = S.Scroll(page)
  sf:SetPoint("TOPLEFT", 8, -122)
  sf:SetPoint("BOTTOMRIGHT", -30, 8)
  dun.content = content
  dun.empty = S.Text(page, "GameFontDisable", "CENTER")
  dun.empty:SetPoint("TOPLEFT", 30, -160)
  dun.empty:SetPoint("TOPRIGHT", -30, -160)
  dun.empty:SetWordWrap(true)
  dun.empty:SetText(L.DUN_EMPTY)
end

local function paintDungeons()
  local r = ns.CurrentRun()
  if r then
    local f = ns.RunFigures(r)
    dun.curTitle:SetText(L.DUN_CURRENT)
    dun.curName:SetText(r.name)
    dun.curTime:SetText(ns.Clock(f.secs, true))
    dun.curTotal:SetText(ns.Coins(f.total, true) .. "  |cffa0a0a0(" .. L.ITEMS_COUNT:format(f.count)
      .. (f.picks > 0 and (", " .. L.PICKS_N:format(f.picks)) or "") .. ")|r")
    dun.curRate:SetText(f.gph and ns.Coins(f.gph, true) or ("|cffa0a0a0" .. L.WAITING .. "|r"))
  else
    dun.curTitle:SetText(L.DUN_CURRENT)
    dun.curName:SetText("|cffa0a0a0" .. L.DUN_OUTSIDE .. "|r")
    dun.curTime:SetText("-")
    dun.curTotal:SetText("-")
    dun.curRate:SetText("-")
  end

  local list = ns.DungeonList()
  dun.empty:SetShown(#list == 0)
  for i, d in ipairs(list) do
    local row = dun.rows[i]
    if not row then
      row = CreateFrame("Frame", nil, dun.content)
      row:SetHeight(20)
      row:SetPoint("TOPLEFT", 0, -(i - 1) * 20)
      row:SetPoint("RIGHT", dun.content, "RIGHT")
      row:EnableMouse(true)
      S.RowHighlight(row)
      row.rank = S.Text(row, "GameFontNormalSmall", "RIGHT")
      row.rank:SetPoint("LEFT", 0, 0)
      row.rank:SetWidth(18)
      row.name = S.Text(row, "GameFontHighlight")
      row.name:SetPoint("LEFT", 22, 0)
      row.name:SetPoint("RIGHT", row, "RIGHT", DUN_COLS[1] - 50, 0)
      row.cells = {}
      for c, x in ipairs(DUN_COLS) do
        row.cells[c] = S.Text(row, "GameFontHighlight", "RIGHT")
        row.cells[c]:SetPoint("RIGHT", x, 0)
      end
      row:SetScript("OnEnter", runTooltip)
      row:SetScript("OnLeave", function() GameTooltip:Hide() end)
      dun.rows[i] = row
    end
    row.entry = d
    row.rank:SetText(i .. ".")
    row.name:SetText(d.name)
    row.cells[1]:SetText(tostring(d.runs))
    row.cells[2]:SetText(ns.Clock(d.avgTime))
    row.cells[3]:SetText(ns.Coins(d.avgValue, true))
    row.cells[4]:SetText(ns.Coins(d.best or 0, true))
    row.cells[5]:SetText(d.gph and ("|cff40ff40" .. ns.Coins(d.gph, true) .. "|r") or "-")
    row:Show()
  end
  for i = #list + 1, #dun.rows do dun.rows[i]:Hide() end
  dun.content:SetHeight(math.max(1, #list * 20))
end

ns.AddPage("dungeons", buildDungeons, paintDungeons)

