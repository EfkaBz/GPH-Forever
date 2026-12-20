-- GPH (Forever): tracking. Counts the gold and the items you loot while you play (time logged
-- out, paused or AFK isn't counted), values the items at the vendor price and at the auction
-- price from Auctionator's scans, and works out the gold per hour and the forecasts.
local ADDON, ns = ...
local L = ns.L

ns.ADDON_ICON = "Interface\\Icons\\INV_Misc_Coin_01" -- (minimap button, window portrait)
ns.LOGO = "Interface\\AddOns\\" .. ADDON .. "\\adds\\icon" -- (addons list, addons menu, game options)
ns.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata)(ADDON, "Version") or ""
local CALLER = "GPH Forever" -- (Auctionator's API wants the caller's name)

local HISTORY_KEPT = 30
local KEEP_EVENTS = 3600 + 600 -- loot older than this (play time) isn't needed for the rates

local DEFAULTS = {
  valueMode = "best",   -- "best", "ah", "vendor"
  disenchant = true,    -- work out what disenchanting is worth
  countDE = false,      -- count an item at its disenchant value when that's worth more
  ahCut = true,
  deductSpent = false,
  questGold = true,
  afkPause = true,
  newOnLogin = false,
  showMini = true,
  autoMini = true,      -- open the mini window when entering a dungeon or raid
  pickMark = true,      -- rogues: a red X on targets already pickpocketed
  sellJunk = false,     -- sell the grey items when a merchant opens
  staleDays = 3,        -- auction prices older than this are flagged
  sellBagsOnly = true,  -- the sell list only shows what's still in the bags
  graphBlock = 0,       -- graph bars: minutes per bar (0: automatic)
  miniLocked = false,
  miniRows = 8,
  miniGraph = true,     -- the GPH curve in the mini window
  rateWindow = 10,      -- minutes
  target = 7200,        -- planned session length (seconds)
  minimap = { angle = 215, hide = false },
}

-- helpers ------------------------------------------------------------------
local function readable(v) return not (issecretvalue and issecretvalue(v)) end
ns.readable = readable

local function money()
  local m = GetMoney and GetMoney()
  if type(m) ~= "number" or not readable(m) then return nil end
  return m
end

function ns.Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cffffd100" .. L.TITLE .. "|r " .. tostring(msg))
end

-- coins: "1,234g 56s" with the game's coin icons (short drops the copper, and the silver from 100g)
local COIN = { g = "UI-GoldIcon", s = "UI-SilverIcon", c = "UI-CopperIcon" }
local function icon(k, size) return ("|TInterface\\MoneyFrame\\%s:%d:%d:2:0|t"):format(COIN[k], size, size) end
local function group3(n)
  local out = tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end
function ns.Coins(c, short, size)
  if not c then return "|cff808080-|r" end
  size = size or 12
  local neg = c < 0
  c = math.floor(math.abs(c) + 0.5)
  local g, s, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local out = {}
  if g > 0 then out[#out + 1] = group3(g) .. icon("g", size) end
  if s > 0 and not (short and g >= 100) then out[#out + 1] = s .. icon("s", size) end
  if (cp > 0 and not (short and g > 0)) or #out == 0 then out[#out + 1] = cp .. icon("c", size) end
  return (neg and "-" or "") .. table.concat(out, " ")
end

function ns.Clock(sec, withSeconds)
  sec = math.max(0, math.floor(sec or 0))
  local h, m, s = math.floor(sec / 3600), math.floor(sec % 3600 / 60), sec % 60
  if withSeconds then return ("%dh %02dm %02ds"):format(h, m, s) end
  return ("%dh%02d"):format(h, m)
end

-- saved data ---------------------------------------------------------------
local function fill(t, def)
  for k, v in pairs(def) do
    if t[k] == nil then
      if type(v) == "table" then t[k] = {}; fill(t[k], v) else t[k] = v end
    elseif type(v) == "table" and type(t[k]) == "table" then
      fill(t[k], v)
    end
  end
end

local function newSession()
  return { started = time(), secs = 0, earned = 0, spent = 0, gains = {}, spends = {}, items = {}, events = {},
    samples = {},                               -- { t = play time, v = total } every minute, for the graph
    picks = 0, pickGold = 0, pickItems = {},    -- pickpocketing
    sources = {},                               -- { [source] = { gold, items } }, see Sources.lua
    boxes = { looted = 0, opened = 0, gold = 0, items = {} }, -- lockboxes and junkboxes
  }
end

-- what the open loot window is: "pick" (a creature's pockets), "box" (a lockbox) or nil. It lasts
-- a moment after the window closes: the gold and the loot messages can come just after.
local lootCtx, lootCtxEnd
function ns.SetLootContext(kind) lootCtx, lootCtxEnd = kind, nil end
function ns.EndLootContext() if lootCtx then lootCtxEnd = GetTime() end end
function ns.LootContext()
  if lootCtx and lootCtxEnd and GetTime() - lootCtxEnd > 1.5 then lootCtx, lootCtxEnd = nil, nil end
  return lootCtx
end
local function add(t, k, v) t[k] = (t[k] or 0) + v end
ns.AddCount = add

function ns.Opt(k) return ns.db and ns.db[k] end
function ns.SetOpt(k, v)
  ns.db[k] = v
  ns.Refresh()
end

local function session() return ns.char and ns.char.session end
ns.Session = session

-- play clock ---------------------------------------------------------------
-- the clock runs while you're logged in, not paused and (if wanted) not AFK
local since -- GetTime() when the clock last started, nil while it's stopped

-- UnitIsAFK can return a secret value (it can't even be tested): then the AFK state comes from
-- the system messages "You are now AFK" / "You are no longer AFK" (see CHAT_MSG_SYSTEM below)
local afkFlag = false
local function afk()
  if not (ns.db and ns.db.afkPause) then return false end
  if UnitIsAFK then
    local v = UnitIsAFK("player")
    if readable(v) then return v and true or false end
  end
  return afkFlag
end
local function prefixOf(fmt) return type(fmt) == "string" and (fmt:gsub("%%.*$", "")) or nil end
local AFK_ON = { prefixOf(MARKED_AFK), prefixOf(MARKED_AFK_MESSAGE) }
local AFK_OFF = prefixOf(CLEARED_AFK)
function ns.SystemMessage(msg)
  if type(msg) ~= "string" or not readable(msg) then return false end
  if AFK_OFF and AFK_OFF ~= "" and msg:find(AFK_OFF, 1, true) == 1 then afkFlag = false return true end
  for _, p in ipairs(AFK_ON) do
    if p and p ~= "" and msg:find(p, 1, true) == 1 then afkFlag = true return true end
  end
  return false
end
function ns.IsAFK() return afk() end
function ns.IsPaused() local s = session() return s and s.paused and true or false end
-- a new session waits for the Start button: nothing counts and the clock stands still until then
function ns.IsWaiting() local s = session() return s and s.waiting and true or false end

local function bank()
  local s = session()
  if s and since then
    s.secs = s.secs + (GetTime() - since)
    since = GetTime()
  end
end

local function syncClock()
  bank()
  local s = session()
  local run = s and not s.paused and not afk()
  if run and not since then since = GetTime() elseif not run then since = nil end
end
ns.SyncClock = syncClock

function ns.PlayTime()
  local s = session()
  if not s then return 0 end
  return s.secs + (since and (GetTime() - since) or 0)
end

function ns.TogglePause()
  local s = session()
  if not s then return end
  if s.waiting then return ns.StartSession() end
  bank()
  s.paused = not s.paused
  syncClock()
  ns.Refresh()
end

function ns.StartSession()
  local s = session()
  if not s or not s.waiting then return end
  s.waiting = nil
  s.paused = false
  s.started = time()
  s.secs = 0
  since = nil
  syncClock()
  ns.Print(ns.R("SESSION_STARTED"))
  ns.Refresh()
end

-- item prices --------------------------------------------------------------
local itemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local itemInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- name, quality, icon, vendor price (nil until the game has the item)
function ns.ItemInfo(id)
  local name, _, quality, _, _, _, _, _, _, tex, sell = itemInfo(id)
  if not readable(name) then name = nil end
  if not readable(quality) then quality = nil end
  if not readable(tex) then tex = nil end
  if not name then
    if C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    tex = itemInstant and select(5, itemInstant(id))
  end
  return name, quality, tex, (type(sell) == "number" and readable(sell) and sell > 0) and sell or nil
end

function ns.VendorPrice(id) return select(4, ns.ItemInfo(id)) end

function ns.HasAuctionator()
  return Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.GetAuctionPriceByItemID and true or false
end

-- Auctionator's price (copper, before the cut) and how many days ago it was seen
function ns.AuctionPrice(id)
  if not ns.HasAuctionator() then return nil end
  local ok, p = pcall(Auctionator.API.v1.GetAuctionPriceByItemID, CALLER, id)
  if not ok or type(p) ~= "number" or p <= 0 then return nil end
  local age
  if Auctionator.API.v1.GetAuctionAgeByItemID then
    local ok2, a = pcall(Auctionator.API.v1.GetAuctionAgeByItemID, CALLER, id)
    if ok2 and type(a) == "number" then age = a end
  end
  return p, age
end

-- an auction price too old to trust: seen more than staleDays days ago (Auctionator gives no age
-- past 21 days)
function ns.IsStale(id)
  local p, age = ns.AuctionPrice(id)
  if not p then return false end
  return age == nil or age > (ns.db.staleDays or 3)
end

-- the auction price as counted (after the cut when it's on)
-- grey (poor) items are never valued at the auction price: nobody really buys them there,
-- their listings are just trolls, so they always go to the vendor
function ns.AuctionNet(id)
  if select(2, ns.ItemInfo(id)) == 0 then return nil end
  local p = ns.AuctionPrice(id)
  if not p then return nil end
  return ns.db.ahCut and math.floor(p * 0.95) or p
end

-- what one of an item counts for, and where the price comes from ("ah", "vendor" or "de")
local function baseValue(id)
  local mode = ns.db.valueMode
  local vendor = ns.VendorPrice(id)
  if mode == "vendor" then return vendor, vendor and "vendor" end
  local ah = ns.AuctionNet(id)
  if mode == "ah" then
    if ah then return ah, "ah" end
    return vendor, vendor and "vendor"
  end
  if ah and (not vendor or ah > vendor) then return ah, "ah" end
  return vendor, vendor and "vendor"
end
function ns.ItemValue(id)
  local v, kind = baseValue(id)
  -- a box not opened yet: what that kind of box gives on average (when it's more)
  if ns.IsBox and ns.IsBox(id) then
    local avg = ns.BoxAverage(id)
    if avg and avg > (v or 0) then return avg, "box" end
  end
  -- disenchanting counted when it's worth more (option)
  if ns.db.countDE and ns.DisenchantValue then
    local de = ns.DisenchantValue(id)
    if de and de > (v or 0) then return de, "de" end
  end
  return v, kind
end

-- totals -------------------------------------------------------------------
-- { earned, spent, items, vendor, auction, priced, kinds, count, total, secs, avg, now, ... }
function ns.Stats()
  local s = session()
  local out = { earned = 0, spent = 0, items = 0, vendor = 0, auction = 0, priced = 0, kinds = 0, count = 0, secs = ns.PlayTime() }
  if not s then return out end
  out.earned, out.spent = s.earned, s.spent
  for id, n in pairs(s.items) do
    out.kinds = out.kinds + 1
    out.count = out.count + n
    local v = ns.ItemValue(id)
    if v then out.items = out.items + v * n end
    local vp = ns.VendorPrice(id)
    if vp then out.vendor = out.vendor + vp * n end
    local ap = ns.AuctionNet(id)
    if ap then out.auction = out.auction + ap * n; out.priced = out.priced + 1 end
    if ap and ns.IsStale(id) then out.stale = (out.stale or 0) + 1 end
    -- disenchanting, and the most profitable choice for each item
    local de = ns.DisenchantValue and ns.DisenchantValue(id)
    if de then out.de = (out.de or 0) + de * n; out.deCount = (out.deCount or 0) + n end
    local best, kind = ns.BestChoice and ns.BestChoice(id)
    if best then
      out.best = (out.best or 0) + best * n
      if kind == "de" then out.bestDE = (out.bestDE or 0) + n end
    end
  end
  -- pickpocketing and boxes
  local function value(items)
    local v, c = 0, 0
    for id, n in pairs(items or {}) do v = v + (ns.ItemValue(id) or 0) * n; c = c + n end
    return v, c
  end
  out.picks, out.pickGold = s.picks or 0, s.pickGold or 0
  out.pickItems, out.pickCount = value(s.pickItems)
  local b = s.boxes or {}
  out.boxLooted, out.boxOpened, out.boxGold = b.looted or 0, b.opened or 0, b.gold or 0
  out.boxItems, out.boxCount = value(b.items)
  out.total = out.earned + out.items - (ns.db.deductSpent and out.spent or 0)
  local secs = out.secs
  out.avg = secs >= 60 and out.total / secs * 3600 or nil

  -- what came in recently: the last rateWindow minutes of play
  local win = (ns.db.rateWindow or 10) * 60
  local from = secs - win
  local hourIndex = math.floor(secs / 3600)
  local hourStart = hourIndex * 3600
  local recent, thisHour = 0, 0
  for _, e in ipairs(s.events) do
    local v = e.c or 0
    if e.id then v = (ns.ItemValue(e.id) or 0) * (e.n or 1) end
    if e.t >= from then recent = recent + v end
    if e.t >= hourStart then thisHour = thisHour + v end
  end
  if ns.db.deductSpent then
    for _, e in ipairs(s.events) do
      if e.spent then
        if e.t >= from then recent = recent - e.spent end
        if e.t >= hourStart then thisHour = thisHour - e.spent end
      end
    end
  end
  if secs >= 60 then out.now = recent / math.min(win, secs) * 3600 end

  -- forecasts, at the current rate (the average while there isn't one yet)
  local rate = out.now or out.avg
  out.rate = rate
  out.hourIndex = hourIndex + 1
  out.hourSoFar = thisHour
  out.hourLeft = hourStart + 3600 - secs
  out.hourForecast = rate and (thisHour + rate * out.hourLeft / 3600) or nil
  local target = ns.db.target or 7200
  out.target = target
  if secs >= target then
    out.sessionOver = true
    out.sessionForecast = out.total
  elseif rate then
    out.sessionForecast = out.total + rate * (target - secs) / 3600
  end
  return out
end

-- the looted items, most valuable first: { id, n, vendor, ah, age, each, kind, value }
-- items: { [id] = count } (default: the current session's loot)
function ns.LootList(items)
  local list = {}
  if not items then
    local s = session()
    if not s then return list end
    items = s.items
  end
  for id, n in pairs(items) do
    local each, kind = ns.ItemValue(id)
    local ah, age = ns.AuctionPrice(id)
    local de, deComplete, deRes = ns.DisenchantValue(id)
    local best, bestKind = ns.BestChoice(id)
    list[#list + 1] = { id = id, n = n, vendor = ns.VendorPrice(id), ah = ah, ahNet = ns.AuctionNet(id), age = age,
      de = de, deComplete = deComplete, deRes = deRes, best = best, bestKind = bestKind,
      stale = ah and ns.IsStale(id) or false, box = ns.IsBox and ns.IsBox(id) or false,
      each = each, kind = kind, value = each and each * n or nil }
  end
  table.sort(list, function(a, b)
    if (a.value ~= nil) ~= (b.value ~= nil) then return a.value ~= nil end
    if a.value and b.value and a.value ~= b.value then return a.value > b.value end
    return a.id < b.id
  end)
  return list
end

-- sessions -----------------------------------------------------------------
local function prune(s)
  local cut = ns.PlayTime() - KEEP_EVENTS
  local keep = {}
  for _, e in ipairs(s.events) do if e.t >= cut then keep[#keep + 1] = e end end
  s.events = keep
end

local function addEvent(e)
  local s = session()
  e.t = ns.PlayTime()
  s.events[#s.events + 1] = e
  if #s.events % 50 == 0 then prune(s) end
end

function ns.Reset(silent)
  local s = session()
  if s then
    bank()
    local st = ns.Stats()
    if st.secs >= 60 or st.total ~= 0 then
      local top = ns.LootList()[1]
      table.insert(ns.char.history, 1, { started = s.started, ended = time(), secs = st.secs, earned = st.earned,
        items = st.items, spent = st.spent, total = st.total, gph = st.avg, count = st.count, top = top and top.id,
        -- the detail shown when the session is clicked in the history
        loot = CopyTable(s.items), gains = CopyTable(s.gains), vendor = st.vendor, auction = st.auction,
        picks = st.picks, pickGold = st.pickGold, pickItems = st.pickItems, pickCount = st.pickCount,
        boxLooted = st.boxLooted, boxOpened = st.boxOpened, boxGold = st.boxGold, boxItems = st.boxItems,
        peak = ns.PeakRate and ns.PeakRate(s, st) or nil, curve = CopyTable(s.samples or {}),
        spends = CopyTable(s.spends), sources = ns.SourceValues(st) })
      for i = #ns.char.history, HISTORY_KEPT + 1, -1 do ns.char.history[i] = nil end
    end
  end
  ns.char.session = newSession()
  ns.char.session.paused, ns.char.session.waiting = true, true
  since = nil
  syncClock()
  if not silent then ns.Print(ns.R("RESET_DONE")) end
  ns.Refresh()
end

function ns.ClearHistory()
  ns.char.history = {}
  ns.Refresh()
end

-- where money comes from ---------------------------------------------------
local recent = {}
local looting = false
local function just(key, secs) return recent[key] and GetTime() - recent[key] <= (secs or 2) end
local function shown(name) local f = _G[name] return f and f.IsShown and f:IsShown() end

-- money moved by hand, or from selling (the looted items are already counted): not income
local function ignoredGain()
  if shown("TradeFrame") or shown("GuildBankFrame") then return true end
  if shown("MerchantFrame") or shown("MailFrame") then return true end
  if just("merchant", 1) and not looting then return true end -- (the last sale, paid as the window closes)
  if shown("AuctionHouseFrame") or shown("AuctionFrame") then return true end
  return false
end
local function gainKind()
  if looting or just("money", 1.5) or just("lootclosed", 1.5) then return "loot" end
  if just("quest", 3) or shown("QuestFrame") then return "quest" end
  return "other"
end
local function spendKind()
  if just("repair", 2) then return "repair" end
  if shown("MerchantFrame") then return "buy" end
  if shown("ClassTrainerFrame") or just("trainer", 2) then return "training" end
  if shown("TaxiFrame") or shown("FlightMapFrame") or just("taxi", 3) then return "flight" end
  if shown("AuctionHouseFrame") or shown("AuctionFrame") then return "auction" end
  if shown("MailFrame") then return "mail" end
  return "other"
end
if hooksecurefunc then
  if RepairAllItems then hooksecurefunc("RepairAllItems", function() recent.repair = GetTime() end) end
  if TakeTaxiNode then hooksecurefunc("TakeTaxiNode", function() recent.taxi = GetTime() end) end
  if BuyTrainerService then hooksecurefunc("BuyTrainerService", function() recent.trainer = GetTime() end) end
end

-- "You receive loot: [item]x3." (not items bought, made or given by quests)
local function prefix(fmt) return fmt and (fmt:gsub("%%.*$", "")) or nil end
local LOOT1, LOOTN = prefix(LOOT_ITEM_SELF), prefix(LOOT_ITEM_SELF_MULTIPLE)
local function parseLoot(msg)
  if type(msg) ~= "string" or not readable(msg) then return nil end
  local one = LOOT1 and LOOT1 ~= "" and msg:find(LOOT1, 1, true) == 1
  local many = LOOTN and LOOTN ~= "" and msg:find(LOOTN, 1, true) == 1
  if not (one or many) then return nil end
  local id = tonumber(msg:match("item:(%d+)"))
  if not id then return nil end
  local qty = tonumber(msg:match("|h|r%s*[xX](%d+)")) or tonumber(msg:match("[xX](%d+)%.?%s*$")) or 1
  return id, qty
end

-- entering a dungeon or raid opens the mini window (once per visit: closing it inside keeps it closed)
local wasInside = false
local function checkDungeon()
  local inside, kind = false, nil
  if IsInInstance then inside, kind = IsInInstance() end
  if not (readable(inside) and readable(kind)) then return end
  local now = inside and (kind == "party" or kind == "raid") or false
  if now and not wasInside and ns.db.autoMini and not ns.db.showMini then
    ns.db.showMini = true
    if ns.ApplyMini then ns.ApplyMini() end
  end
  wasInside = now
end

-- events -------------------------------------------------------------------
local last -- money the last time it changed
local ev = CreateFrame("Frame")

local function onMoney()
  local m = money()
  local s = session()
  if not (m and s) then return end
  if last and not s.paused then
    local d = m - last
    if d > 0 and not ignoredGain() then
      local k = gainKind()
      local ctx = ns.LootContext()
      if ctx == "pick" then
        k = "pickpocket"
        s.pickGold = s.pickGold + d
      elseif ctx == "box" then
        k = "box"
        s.boxes.gold = s.boxes.gold + d
        if ns.OnBoxGain then ns.OnBoxGain(d, nil, 0) end
      end
      if k ~= "quest" or ns.db.questGold then
        s.earned = s.earned + d
        s.gains[k] = (s.gains[k] or 0) + d
        addEvent({ c = d })
        ns.AddSource(k, d)
        local r = ns.char.run
        if r then
          r.earned = r.earned + d
          if k == "pickpocket" then r.pickGold = (r.pickGold or 0) + d end
        end
      end
    elseif d < 0 and not (shown("TradeFrame") or shown("GuildBankFrame")) then
      local k = spendKind()
      s.spent = s.spent - d
      s.spends[k] = (s.spends[k] or 0) - d
      addEvent({ spent = -d })
    end
  end
  last = m
  ns.CheckGoal()
  ns.Refresh()
end

ev:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    GPHForeverDB = GPHForeverDB or {}
    GPHForeverCharDB = GPHForeverCharDB or {}
    fill(GPHForeverDB, DEFAULTS)
    ns.db = GPHForeverDB
    ns.ApplyLanguage(ns.db.lang)
    ns.char = GPHForeverCharDB
    ns.char.history = ns.char.history or {}
    if type(ns.char.session) ~= "table" then
      ns.char.session = newSession()
      ns.char.session.paused, ns.char.session.waiting = true, true
    end
    fill(ns.char.session, newSession())
  elseif event == "PLAYER_LOGIN" then
    last = money()
    syncClock()
    if ns.InitUI then ns.InitUI() end
    if ns.InitMini then ns.InitMini() end
    if ns.InitMinimap then ns.InitMinimap() end
    if ns.InitCompartment then ns.InitCompartment() end
    if ns.InitVersion then ns.InitVersion() end
    if ns.HasAuctionator() and Auctionator.API.v1.RegisterForDBUpdate then
      pcall(Auctionator.API.v1.RegisterForDBUpdate, CALLER, function() ns.Refresh() end)
    end
    ns.WatchAuctionator()
    ns.Print(ns.R("LOADED"))
    ns.CheckGoal()
  elseif event == "PLAYER_ENTERING_WORLD" then
    local login, reload = ...
    if login and not reload and ns.db.newOnLogin then ns.Reset(true) end
    last = money()
    syncClock()
    checkDungeon()
    ns.Refresh()
  elseif event == "ZONE_CHANGED_NEW_AREA" then
    checkDungeon()
  elseif event == "PLAYER_MONEY" then
    onMoney()
  elseif event == "CHAT_MSG_LOOT" then
    local s = session()
    if not s or s.paused then return end
    local id, qty = parseLoot(...)
    if not id then return end
    s.items[id] = (s.items[id] or 0) + qty
    addEvent({ id = id, n = qty })
    ns.AddSource("loot", 0, id, qty)
    local ctx = ns.LootContext()
    if ctx == "pick" then add(s.pickItems, id, qty)
    elseif ctx == "box" then
      add(s.boxes.items, id, qty)
      if ns.OnBoxGain then ns.OnBoxGain(0, id, qty) end
    end
    if ns.IsBox and ns.IsBox(id) then s.boxes.looted = s.boxes.looted + qty end
    local r = ns.char.run
    if r then
      add(r.items, id, qty)
      if ctx == "pick" then r.pickItems = r.pickItems or {}; add(r.pickItems, id, qty) end
    end
    ns.ItemInfo(id) -- (asks the game for the item if it doesn't have it yet)
    ns.Refresh()
  elseif event == "CHAT_MSG_MONEY" then
    recent.money = GetTime()
  elseif event == "LOOT_OPENED" or event == "LOOT_READY" then
    looting = true
  elseif event == "LOOT_CLOSED" then
    looting = false
    recent.lootclosed = GetTime()
  elseif event == "MERCHANT_CLOSED" then
    recent.merchant = GetTime()
  elseif event == "QUEST_TURNED_IN" then
    recent.quest = GetTime()
  elseif event == "CHAT_MSG_SYSTEM" then
    if ns.SystemMessage(...) then
      syncClock()
      ns.Refresh()
    end
  elseif event == "PLAYER_FLAGS_CHANGED" then
    syncClock()
    ns.Refresh()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    ns.Refresh()
  elseif event == "PLAYER_LOGOUT" then
    bank()
    local s = session()
    if s then prune(s) end
  end
end)

ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_MONEY", "CHAT_MSG_LOOT", "PLAYER_LOGOUT", "PLAYER_FLAGS_CHANGED",
  "GET_ITEM_INFO_RECEIVED", "CHAT_MSG_MONEY", "CHAT_MSG_SYSTEM", "LOOT_OPENED", "LOOT_READY", "LOOT_CLOSED", "QUEST_TURNED_IN",
  "MERCHANT_CLOSED" }) do
  pcall(ev.RegisterEvent, ev, e)
end

-- refreshing the windows: at most once per frame, plus every second while one is open
local dirty = false
function ns.Refresh() dirty = true end

-- Auctionator only announces some of its scans, and not every client loads the same scan code:
-- watch its price database directly (each price written refreshes the figures), and refresh
-- while the auction house is open and when it closes
local hookedDB
function ns.WatchAuctionator()
  if not ns.HasAuctionator() then return end
  local db = Auctionator.Database
  if type(db) ~= "table" or db == hookedDB or type(db.SetPrice) ~= "function" then return end
  hookedDB = db
  hooksecurefunc(db, "SetPrice", function() dirty = true end)
end
local ahOpen = false
local ahFrame = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do pcall(ahFrame.RegisterEvent, ahFrame, e) end
ahFrame:SetScript("OnEvent", function(_, event)
  ahOpen = event == "AUCTION_HOUSE_SHOW"
  ns.WatchAuctionator()
  dirty = true
  if not ahOpen then C_Timer.After(3, function() dirty = true end) end
end)
local ahAcc = 0
ahFrame:SetScript("OnUpdate", function(_, dt)
  if not ahOpen then return end
  ahAcc = ahAcc + dt
  if ahAcc >= 2 then ahAcc = 0; ns.WatchAuctionator(); dirty = true end
end)
local tickFrame = CreateFrame("Frame")
local acc = 0
-- every second: the dungeon run's clock, and a point for the graph each minute of play
local function everySecond(dt)
  local s = session()
  if not s then return end
  local r = ns.char.run
  if r and since then r.secs = r.secs + dt end
  local t = ns.PlayTime()
  local prev = s.samples[#s.samples]
  if t >= ((prev and prev.t) or 0) + 60 then
    s.samples[#s.samples + 1] = { t = math.floor(t), v = math.floor(ns.Stats().total) }
    for i = 1, #s.samples - 720 do table.remove(s.samples, 1) end -- (12 hours kept)
  end
end
tickFrame:SetScript("OnUpdate", function(_, dt)
  acc = acc + dt
  if not dirty and acc < 1 then return end
  if acc >= 1 then
    everySecond(acc)
    acc = 0
  end
  dirty = false
  if ns.PaintMain then ns.PaintMain() end
  if ns.PaintMini then ns.PaintMini() end
end)

-- slash commands -----------------------------------------------------------
SLASH_GPHFOREVER1 = "/gph"
SLASH_GPHFOREVER2 = "/gphforever"
SlashCmdList.GPHFOREVER = function(msg)
  local arg
  msg, arg = (msg or ""):lower():match("^%s*(%S*)%s*(%S*)")
  if msg == "version" then
    ns.VersionCommand(arg)
  elseif msg == "mini" then
    ns.SetOpt("showMini", not ns.db.showMini)
    if ns.ApplyMini then ns.ApplyMini() end
  elseif msg == "pick" then
    if ns.PickDebug then ns.PickDebug() end
  elseif msg == "pause" then
    ns.TogglePause()
  elseif msg == "goal" then
    local gold = tonumber(arg)
    if gold then ns.SetGoal(gold * 10000) elseif ns.OpenTab then ns.OpenTab("summary") end
  elseif msg == "reset" then
    ns.Reset()
  else
    if ns.ToggleMain then ns.ToggleMain() end
  end
end
