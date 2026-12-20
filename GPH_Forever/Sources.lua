-- GPH (Forever): where the gold comes from and where it goes. Every gain (gold or item) is filed
-- under a source: creatures, chests, each gathering profession, pickpocketing, lockboxes, quests.
-- Each source's GPH is its part of the session's average GPH (they add up to it).
local _, ns = ...
local readable = ns.readable

-- the gathering casts, by name (each rank has its own id)
local GATHER = { [2575] = "mining", [2366] = "herb", [8613] = "skin" }
local gatherNames
local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  return GetSpellInfo and GetSpellInfo(id) or nil
end
local function gatherKind(id)
  if not readable(id) or type(id) ~= "number" then return nil end
  if GATHER[id] then return GATHER[id] end
  if not gatherNames then
    gatherNames = {}
    for spell, kind in pairs(GATHER) do
      local n = spellName(spell)
      if readable(n) and n then gatherNames[n] = kind end
    end
  end
  local n = spellName(id)
  if not readable(n) or not n then return nil end
  return gatherNames[n]
end

-- the source of the open loot window; it lasts a moment after it closes, like the loot context
local src, srcAt, srcEnd
local cast, castAt

local function classify()
  -- (the window announces itself twice: the second time mustn't forget the cast used the first time)
  if src and not srcEnd and GetTime() - srcAt < 1 then return end
  local kind
  if IsFishingLoot then
    local f = IsFishingLoot()
    if readable(f) and f then kind = "fish" end
  end
  if not kind and cast and GetTime() - castAt < 3 then kind = cast end
  cast = nil
  if not kind and GetLootSourceInfo and GetNumLootItems then
    local n = GetNumLootItems()
    local guid = readable(n) and type(n) == "number" and n > 0 and GetLootSourceInfo(1) or nil
    if readable(guid) and type(guid) == "string" then
      if guid:find("^GameObject") then kind = "chest" elseif guid:find("^Item") then kind = "other" end
    end
  end
  src, srcAt, srcEnd = kind or "mob", GetTime(), nil
end

local function lootSource()
  local ctx = ns.LootContext()
  if ctx then return ctx end
  if src and srcEnd and GetTime() - srcEnd > 1.5 then src, srcEnd = nil, nil end
  return src or "mob" -- (no window: the group's shares and rolls)
end

-- files a gain: kind is Core's kind of money gain, or "loot"
local KINDS = { quest = "quest", other = "other", pickpocket = "pick", box = "box" }
function ns.AddSource(kind, copper, id, qty)
  local s = ns.Session()
  if not s then return end
  local key = KINDS[kind] or lootSource()
  local e = s.sources[key]
  if not e then e = { gold = 0, items = {} }; s.sources[key] = e end
  e.gold = e.gold + (copper or 0)
  if id then ns.AddCount(e.items, id, qty) end
end

-- an item that no longer counts (a box opened or thrown away)
local DROP = { "pick", "chest", "mob", "fish", "box", "other", "mining", "herb", "skin", "quest" }
function ns.DropSource(id)
  local s = ns.Session()
  for _, key in ipairs(DROP) do
    local e = s and s.sources and s.sources[key]
    local n = e and e.items[id]
    if n and n > 0 then
      e.items[id] = n > 1 and n - 1 or nil
      return
    end
  end
end

-- { [source] = copper } at today's prices. What isn't filed (a session started before this
-- existed) goes to "other", so that the sources always add up to the gold and the items.
function ns.SourceValues(st)
  local s = ns.Session()
  local out, sum = {}, 0
  for key, e in pairs(s and s.sources or {}) do
    local v = e.gold or 0
    for id, n in pairs(e.items or {}) do v = v + (ns.ItemValue(id) or 0) * n end
    if v > 0 then out[key] = v; sum = sum + v end
  end
  local rest = st.earned + st.items - sum
  if rest > 0 then out.other = (out.other or 0) + rest end
  return out
end

-- lists for the windows, biggest first: { label, value, share, gph }
local SRC_TEXT = { mob = "SRC_MOB", chest = "SRC_CHEST", mining = "SRC_MINING", herb = "SRC_HERB", skin = "SRC_SKIN",
  fish = "SRC_FISH", pick = "SRC_PICK", box = "SRC_BOX", quest = "SRC_QUEST", other = "SRC_OTHER" }
local SPEND_TEXT = { repair = "SPEND_REPAIR", buy = "SPEND_BUY", training = "SPEND_TRAINING", flight = "SPEND_FLIGHT",
  auction = "SPEND_AUCTION", mail = "SPEND_MAIL", other = "SPEND_OTHER" }
local function figures(values, texts, secs)
  local list, sum = {}, 0
  for key, v in pairs(values or {}) do
    if v > 0 then
      sum = sum + v
      list[#list + 1] = { key = key, label = ns.L[texts[key] or texts.other], value = v }
    end
  end
  for _, e in ipairs(list) do
    e.share = e.value / sum
    e.gph = (secs or 0) >= 60 and e.value / secs * 3600 or nil
  end
  table.sort(list, function(a, b)
    if a.value ~= b.value then return a.value > b.value end
    return a.key < b.key
  end)
  return list
end
function ns.SourceList(values, secs) return figures(values, SRC_TEXT, secs) end
function ns.SpendList(spends) return figures(spends, SPEND_TEXT) end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    if not readable(unit) or unit ~= "player" then return end
    local kind = gatherKind(spellID)
    if not kind then return end
    -- (the window can open just before the cast is announced)
    if src and not srcEnd and GetTime() - srcAt < 1 then src = kind else cast, castAt = kind, GetTime() end
  elseif event == "LOOT_CLOSED" then
    if src and not srcEnd then srcEnd = GetTime() end
  else
    classify()
  end
end)
for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
