-- GPH (Forever): texts. English here (the default), the other languages in their own files.
-- The language is the game's ("auto") or the one picked in the window's language menu.
local _, ns = ...

-- game locale, button text, native name (menu order)
ns.LANGS = {
  { "enUS", "EN", "English" },
  { "frFR", "FR", "Français" },
  { "deDE", "DE", "Deutsch" },
  { "esES", "ES", "Español" },
  { "itIT", "IT", "Italiano" },
  { "ptBR", "PT", "Português" },
  { "ruRU", "RU", "Русский" },
  { "koKR", "KO", "한국어" },
  { "zhCN", "ZH", "简体中文" },
  { "zhTW", "TW", "繁體中文" },
}
ns.LOCALES = {}
for _, l in ipairs(ns.LANGS) do ns.LOCALES[l[1]] = {} end

-- client locales without their own texts use the closest language
local CLIENT = { enGB = "enUS", esMX = "esES", ptPT = "ptBR" }
function ns.ClientLang()
  local locale = GetLocale()
  locale = CLIENT[locale] or locale
  return ns.LOCALES[locale] and locale or "enUS"
end

-- fonts of the alphabets the Latin font hasn't got
local FONTS = {
  ruRU = "Fonts\\FRIZQT___CYR.TTF",
  koKR = "Fonts\\2002.TTF",
  zhCN = "Fonts\\ARKai_T.ttf",
  zhTW = "Fonts\\bLEI00D.ttf",
}
-- the font a language needs, or nil when the game's fonts already write it (every client's
-- font has the Latin letters)
function ns.FontFor(lang)
  if lang == ns.ClientLang() then return nil end
  return FONTS[lang]
end

-- active language: set at ADDON_LOADED from the saved choice
ns.LANG = ns.ClientLang()
function ns.ApplyLanguage(lang)
  ns.LANG = ns.LOCALES[lang] and lang or ns.ClientLang()
  ns.FONT = ns.FontFor(ns.LANG)
end

-- a text missing in the active language falls back to English, then to its key
local en = ns.LOCALES.enUS
ns.L = setmetatable({}, { __index = function(_, k) return ns.LOCALES[ns.LANG][k] or en[k] or k end })

-- a text shown in the game's own fonts (chat, popups): in the client's language when the chosen
-- one needs another alphabet, which those fonts can't write
function ns.R(k)
  if not ns.FONT then return ns.L[k] end
  return ns.LOCALES[ns.ClientLang()][k] or en[k] or k
end

local L = en

-- English ------------------------------------------------------------------
L.TITLE = "GPH (Forever)"
L.TAB_SUMMARY = "Summary"
L.TAB_LOOT = "Loot"
L.TAB_HISTORY = "History"
L.TAB_OPTIONS = "Options"
L.PAUSE = "Pause"
L.RESUME = "Resume"
L.RESET = "New session"
L.MINI = "Mini window"

L.SEC_SESSION = "Session"
L.SEC_RATE = "Gold per hour"
L.SEC_FORECAST = "Forecasts"
L.SEC_PRICES = "Item prices"
L.PLAYTIME = "Play time"
L.RUNNING = "running"
L.PAUSED = "paused"
L.AFK = "AFK (clock stopped)"
L.GOLD_LOOTED = "Gold looted"
L.ITEMS_VALUE = "Items value"
L.ITEMS_COUNT = "%d items"
L.SPENT = "Spent"
L.SPENT_OFF = "%s (not deducted)"
L.TOTAL = "Total"
L.GPH_NOW = "Current GPH (last %d min)"
L.GPH_AVG = "Average GPH (session)"
L.WAITING = "waiting..."
L.HOUR_NOW = "Current hour (hour %d)"
L.HOUR_FMT = "%s  ->  %s expected"
L.SESSION_END = "End of session (%s)"
L.SESSION_FMT = "%s expected"
L.SESSION_OVER = "%s (target reached)"
L.TARGET = "Planned session length"
L.VENDOR_VALUE = "At vendor price"
L.AH_VALUE = "At auction price"
L.AH_PRICED = "%d of %d items priced"
L.AUCTIONATOR = "Auctionator"
L.AUCTIONATOR_ON = "found"
L.AUCTIONATOR_OFF = "not found (vendor prices only)"
L.FORECAST_NOTE = "Forecasts use the current GPH (or the average when there isn't one yet)."

L.COL_ITEM = "Item"
L.COL_VENDOR = "Vendor"
L.COL_AH = "Auction"
L.COL_TOTAL = "Total"
L.NO_LOOT = "Nothing looted yet."
L.TIP_VENDOR = "Vendor price"
L.TIP_AH = "Auction price (Auctionator)"
L.TIP_AH_NET = "Auction price after the 5% cut"
L.TIP_AGE = "Seen at the auction house %d day(s) ago"
L.TIP_AGE0 = "Seen at the auction house today"
L.TIP_COUNTED = "Counted"
L.TIP_LOOTED = "Looted: %d"

L.HIST_DATE = "Date"
L.HIST_TIME = "Length"
L.HIST_TOTAL = "Total"
L.HIST_GPH = "GPH"
L.NO_HISTORY = "No finished session yet. Each \"New session\" saves the current one here."
L.CLEAR_HISTORY = "Clear history"

L.OPT_VALUE = "Item value"
L.VALUE_BEST = "Best price (auction or vendor)"
L.VALUE_AH = "Auction price (vendor if none)"
L.VALUE_VENDOR = "Vendor price only"
L.OPT_CUT = "Deduct the auction house cut (5%)"
L.OPT_SPENT = "Deduct spending (repairs, purchases...) from the total"
L.OPT_QUEST = "Count gold from quests"
L.OPT_AFK = "Stop the clock while AFK"
L.OPT_LOGIN = "Start a new session at each login"
L.OPT_MINI = "Show the mini window"
L.OPT_MINI_LOCK = "Lock the mini window"
L.OPT_MINIMAP = "Show the minimap button"
L.OPT_ROWS = "Items listed in the mini window"
L.OPT_WINDOW = "Rate window (current GPH)"
L.MINUTES = "%d min"

L.MM_LEFT = "Left-click: main window"
L.MM_RIGHT = "Right-click: mini window"
L.MM_DRAG = "Drag: move the button"
L.MM_CLICK = "Click: main window"
L.SETTINGS_HINT = "All settings are in the addon window. You can also open it with /gph."
L.SETTINGS_OPEN = "Open GPH (Forever)"
L.NEW_VERSION = "a new version is available on CurseForge (v%s, you have v%s)."
L.VERSION_STATE = "version %s - new version alert: %s"
L.ON = "|cff00ff00on|r"
L.OFF = "|cffff5555off|r"
L.LOADED = "loaded. /gph to open, /gph mini, /gph pause, /gph reset, /gph goal 100, /gph version [on|off]."
L.RESET_DONE = "new session started."
L.CONFIRM_RESET = "Start a new session? The current one goes to the history."

L.COL_DE = "Disench."
L.COL_BEST = "Advice"
L.CHOICE_DE = "Disenchant"
L.CHOICE_AH = "Auction"
L.CHOICE_VENDOR = "Vendor"
L.TIP_DE = "Disenchant (estimate)"
L.TIP_DE_INCOMPLETE = "* some materials have no price yet (scan the auction house)"
L.TIP_BEST = "Most profitable"
L.TIP_GAIN = "Gain over the next best choice"
L.DE_VALUE = "If disenchanted"
L.DE_COUNT = "%d items can be disenchanted"
L.BEST_VALUE = "With the best choice for each item"
L.BEST_DE = "%d to disenchant"
L.LEGEND = "Green: the most profitable price. Disenchant values are estimates from the usual results."
L.TIP_GREY = "Grey item: always sold to a vendor (auction listings ignored)"
L.RESET_INST = "Reset dungeons"
L.RESET_INST_TIP = "Resets your dungeons. Works alone or as group leader, from outside the dungeon."
L.CONFIRM_RESET_INST = "Reset all your dungeons?\n\nEveryone inside will be sent out and the monsters will come back."
L.LOCK_DELETE = "Delete (%d)"
L.LOCK_OPEN = "Open (%d)"
L.LOCK_TIP = "Lockboxes"
L.LOCK_TIP_DELETE = "Click to delete (no confirmation): %s"
L.LOCK_TIP_OPEN = "Click to open: %s"
L.LOCK_TIP_LEFT = "%d to open, %d locked to delete"
L.LOCK_TIP_COMBAT = "Not during combat."
L.OPT_AUTO_MINI = "Open the mini window when entering a dungeon"
L.OPT_PICK = "Rogue: red X on targets already pickpocketed"
L.OPT_DE = "Work out what disenchanting is worth"
L.OPT_COUNT_DE = "Count items at their disenchant value when it's higher"

L.TAB_SELL = "Sell"
L.TAB_DUNGEONS = "Dungeons"
L.TAB_GRAPH = "Graph"
L.STALE_LINE = "Auction prices"
L.STALE_COUNT = "%d older than %d days: scan again"
L.STALE_NONE = "up to date"
L.TIP_STALE = "This auction price is more than %d days old: scan the auction house again."
L.TIP_BOX_AVG = "This box gives on average"
L.TIP_BOX_NONE = "not opened yet"
L.SEC_PICK = "Pickpocketing"
L.PICKS = "Pockets picked"
L.PICKS_N = "%d pockets"
L.PICK_GOLD = "Gold stolen"
L.PICK_ITEMS = "Items stolen"
L.PICK_AVG = "Average per pocket"
L.SEC_BOXES = "Lockboxes"
L.BOX_LOOTED = "Boxes looted"
L.BOX_OPENED = "Boxes opened"
L.BOX_GOT = "Found inside"
L.BOX_AVG = "Average per box"
L.OPT_SELL_BAGS = "Sell list: only what's still in my bags"
L.OPT_STALE = "Auction price too old after"
L.DAYS = "%d days"
L.SEC_DATA = "Data"
L.CLEAR_DUNGEONS = "Clear the dungeon statistics"
L.CONFIRM_CLEAR_DUNGEONS = "Clear every dungeon's statistics for this character?"
L.COL_EACH = "Each"
L.SELL_AH = "Sell at the auction house"
L.SELL_DE = "Disenchant"
L.SELL_VENDOR = "Sell to a vendor"
L.SELL_BOX = "Boxes to open"
L.SELL_TOTAL = "Expected from it all"
L.SELL_EMPTY = "Nothing to sell."
L.DUN_TOTAL = "Total earned"
L.DUN_TIME_TOTAL = "Total time"
L.DUN_LAST_RUNS = "Last runs"
L.DUN_NAME = "Dungeon"
L.DUN_RUNS = "Runs"
L.DUN_AVG_TIME = "Avg. time"
L.DUN_AVG_VALUE = "Avg. gain"
L.DUN_BEST = "Best"
L.DUN_EMPTY = "No finished run yet. Each visit to a dungeon or raid is recorded when you leave it."
L.DUN_CURRENT = "Current run"
L.DUN_OUTSIDE = "not in a dungeon"
L.GRAPH_GAINED = "Earned"
L.GRAPH_PARTIAL = "(slice in progress)"
L.GRAPH_STEP = "Slice"
L.GRAPH_AUTO = "auto"
L.GRAPH_EMPTY = "The graph fills in after two minutes of play."
L.GRAPH_BEST = "Best slice"
L.GRAPH_WORST = "Weakest slice"
L.GRAPH_TITLE = "GPH per %d-minute slice"
L.GRAPH_AVG_LINE = "average %s"

L.KPI_NOW = "Current GPH"
L.KPI_PEAK = "Peak"
L.KPI_AVG = "Session average"
L.KPI_TREND = "Trend"
L.KPI_UP = "above average"
L.KPI_DOWN = "below average"
L.GRAPH_MODE_GPH = "Gold per hour"
L.GRAPH_MODE_TOTAL = "Total earned"
L.GRAPH_AT = "At %s of play"
L.GRAPH_TIP_GPH = "average over %d min"
L.GRAPH_TIP_TOTAL = "earned since the start"
L.GRAPH_TITLE_GPH = "Gold per hour over the session (moving average, %d min)"
L.GRAPH_TITLE_TOTAL = "Gold earned over the session"
L.GRAPH_LEGEND_GPH = "GPH (moving average, %d min)"
L.GRAPH_LEGEND_TOTAL = "Total earned (gold and items)"
L.GRAPH_LEGEND_AVG = "Session average"
L.GRAPH_PEAK = "peak %s"

L.HIST_BACK = "< Back"
L.HIST_CLICK = "Click to see the detail of this session"
L.HIST_DETAIL_TITLE = "Session of %s - %s"
L.GPH_AVG_SHORT = "Average GPH"
L.GAIN_LOOT = "Gold looted"
L.GAIN_QUEST = "Quest gold"
L.GAIN_PICK = "Gold stolen (pickpocketing)"
L.GAIN_BOX = "Gold from boxes"
L.GAIN_OTHER = "Other gold"
L.HIST_SEC_INCOME = "Income"
L.HIST_AT_VENDOR = "Items sold to a vendor"
L.HIST_AT_AH = "Items sold at the auction house"
L.HIST_SEC_RUNS = "Dungeons (%d)"
L.HIST_SEC_LOOT = "Looted items (%d)"
L.HIST_NO_DETAIL = "The item detail wasn't recorded for this session (it ended before this feature existed)."
L.HIST_PRICES_NOW = "Items are priced at today's vendor and auction prices."

L.OPT_MINI_GRAPH = "Show the GPH curve in the mini window"
L.MINI_GRAPH_TITLE = "GPH (%d min average)"
L.MINI_GRAPH_CLICK = "Click to open the Graph page"

L.HIST_CURVE = "GPH over the session"
L.HIST_CURVE_SHORT = "Session too short for a curve."
L.HIST_NO_CURVE = "No curve recorded for this session (it ended before this feature existed)."
L.HIST_CHART_TITLE = "Average GPH of your last sessions"
L.HIST_CHART_EMPTY = "Your finished sessions will show here."

L.START = "Start"
L.WAITING_START = "not started"
L.SESSION_STARTED = "Session started."
L.NEW_SESSION_SHORT = "New session"
L.START_TIP = "The session doesn't start by itself: click Start when you begin farming."

L.LANGUAGE = "Language"
L.LANG_AUTO = "Auto"
L.LANG_AUTO_LONG = "Automatic (game language)"
L.RELOAD_LANG = "The interface will be reloaded to apply the language."

L.SEC_GOAL = "Gold goal"
L.GOAL_AMOUNT = "Amount to reach"
L.GOAL_HINT = "Type an amount in gold and press Enter (empty: no goal)."
L.GOAL_HAVE = "This character's gold"
L.GOAL_LOOT = "Session loot still to sell"
L.GOAL_LEFT = "Left to earn"
L.GOAL_TIME = "Play time left at the current GPH"
L.GOAL_DONE = "goal reached!"
L.GOAL_SELL = "enough once your loot is sold"
L.GOAL_SHORT = "Goal (%s)"
L.GOAL_REACHED = "gold goal reached: %s!"
L.GOAL_SET_MSG = "gold goal set: %s."
L.GOAL_CLEARED = "gold goal removed."
L.SEC_SOURCES = "GPH by source"
L.COL_SOURCE = "Source"
L.COL_SHARE = "Share"
L.SRC_MOB = "Creatures"
L.SRC_CHEST = "Chests and objects"
L.SRC_MINING = "Mining"
L.SRC_HERB = "Herbalism"
L.SRC_SKIN = "Skinning"
L.SRC_FISH = "Fishing"
L.SRC_PICK = "Pickpocketing"
L.SRC_BOX = "Lockboxes"
L.SRC_QUEST = "Quests"
L.SRC_OTHER = "Other"
L.SEC_SPENDS = "Spending"
L.SPEND_NONE = "Nothing spent yet."
L.SPEND_REPAIR = "Repairs"
L.SPEND_BUY = "Merchant purchases"
L.SPEND_TRAINING = "Training"
L.SPEND_FLIGHT = "Flights"
L.SPEND_AUCTION = "Auction house"
L.SPEND_MAIL = "Mail"
L.SPEND_OTHER = "Other"
L.OPT_JUNK = "Sell grey items when a merchant opens (hold Shift to skip)"
L.JUNK_SOLD = "grey items sold: %d, for %s."
