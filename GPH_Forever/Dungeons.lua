-- GPH (Forever): dungeon runs. A run starts when you enter a dungeon or raid and ends when you
-- leave (a /reload inside carries on, a fresh login starts a new one). Its clock is play time
-- (paused and AFK time don't count). Finished runs are kept, and each dungeon gets its totals.
local _, ns = ...

local RUNS_KEPT = 100

local function readable(v) return not (issecretvalue and issecretvalue(v)) end

-- what a list of items is worth now
local function itemsValue(items)
  local total = 0
  for id, n in pairs(items or {}) do total = total + (ns.ItemValue(id) or 0) * n end
  return total
end
ns.ItemsValue = itemsValue

-- a run's figures: { name, secs, earned, items, total, gph, picks, pickGold, pickValue, count }
function ns.RunFigures(r)
  if not r then return nil end
  local items = r.value and r.itemsValue or itemsValue(r.items)
  local count = 0
  for _, n in pairs(r.items or {}) do count = count + n end
  local total = r.value or ((r.earned or 0) + items)
  return { name = r.name, secs = r.secs or 0, earned = r.earned or 0, items = items, total = total, count = count,
    gph = (r.secs or 0) >= 60 and total / r.secs * 3600 or nil, picks = r.picks or 0, pickGold = r.pickGold or 0,
    pickValue = (r.pickGold or 0) + itemsValue(r.pickItems), started = r.started, ended = r.ended }
end

function ns.CurrentRun() return ns.char and ns.char.run end

local function closeRun()
  local r = ns.char.run
  if not r then return end
  ns.char.run = nil
  r.ended = time()
  -- what it brought, kept as it was when it ended (prices change)
  r.itemsValue = itemsValue(r.items)
  r.value = (r.earned or 0) + r.itemsValue
  if (r.secs or 0) < 60 and r.value <= 0 then return end
  ns.char.runs = ns.char.runs or {}
  table.insert(ns.char.runs, 1, r)
  for i = #ns.char.runs, RUNS_KEPT + 1, -1 do ns.char.runs[i] = nil end
  -- the item lists only for the newest runs: the rest keep their totals
  for i = 21, #ns.char.runs do ns.char.runs[i].items, ns.char.runs[i].pickItems = nil, nil end
  local d = ns.char.dungeons[r.name] or { runs = 0, secs = 0, value = 0, picks = 0 }
  d.runs = d.runs + 1
  d.secs = d.secs + (r.secs or 0)
  d.value = d.value + r.value
  d.picks = d.picks + (r.picks or 0)
  d.best = math.max(d.best or 0, r.value)
  d.last = r.ended
  ns.char.dungeons[r.name] = d
  ns.Refresh()
end

local function check(fresh)
  if not ns.char then return end
  ns.char.dungeons = ns.char.dungeons or {}
  local inside, kind = false, nil
  if IsInInstance then inside, kind = IsInInstance() end
  if not (readable(inside) and readable(kind)) then return end
  if fresh then closeRun() end
  if inside and (kind == "party" or kind == "raid") then
    local name = GetInstanceInfo and GetInstanceInfo()
    if not readable(name) or type(name) ~= "string" then name = "?" end
    local r = ns.char.run
    if r and r.name == name then return end
    closeRun()
    ns.char.run = { name = name, started = time(), secs = 0, earned = 0, items = {}, picks = 0, pickGold = 0 }
  else
    closeRun()
  end
  ns.Refresh()
end

-- the per-dungeon totals, best GPH first: { name, runs, secs, value, avgTime, avgValue, gph, best, picks }
function ns.DungeonList()
  local out = {}
  for name, d in pairs(ns.char and ns.char.dungeons or {}) do
    out[#out + 1] = { name = name, runs = d.runs, secs = d.secs, value = d.value, best = d.best, picks = d.picks,
      avgTime = d.secs / math.max(1, d.runs), avgValue = d.value / math.max(1, d.runs),
      gph = d.secs >= 60 and d.value / d.secs * 3600 or nil, last = d.last }
  end
  table.sort(out, function(a, b) return (a.gph or 0) > (b.gph or 0) end)
  return out
end

-- the last runs of a dungeon (newest first)
function ns.RunsOf(name, limit)
  local out = {}
  for _, r in ipairs(ns.char and ns.char.runs or {}) do
    if r.name == name then
      out[#out + 1] = r
      if #out >= (limit or 5) then break end
    end
  end
  return out
end

function ns.ClearDungeons()
  ns.char.dungeons = {}
  ns.char.runs = {}
  ns.Refresh()
end

local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_ENTERING_WORLD" then
    local login, reload = ...
    check(login and not reload)
  elseif event == "PLAYER_LOGOUT" then
    -- (a logout inside is closed at the next login)
  else
    check(false)
  end
end)
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
