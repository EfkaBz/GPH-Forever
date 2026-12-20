-- GPH (Forever): the gold goal. An amount to reach with this character's gold: the bar shows the
-- gold owned, then (lighter) what the session's loot still in the bags is worth; the time left is
-- worked out from the current GPH.
local _, ns = ...
local S = ns.Skin
local L = ns.L

local function owned()
  local m = GetMoney and GetMoney()
  return type(m) == "number" and ns.readable(m) and m or nil
end

-- tells once when the goal is reached
function ns.CheckGoal()
  local c = ns.char
  if not (c and c.goal) or c.goalDone then return end
  local m = owned()
  if not m or m < c.goal then return end
  c.goalDone = true
  ns.Print(ns.R("GOAL_REACHED"):format(ns.Coins(c.goal)))
  if PlaySound then pcall(PlaySound, 888) end -- (the level up sound)
end

-- copper; nil or 0 removes the goal
function ns.SetGoal(copper)
  local c = ns.char
  copper = copper and math.floor(copper) or 0
  if copper <= 0 then copper = nil end
  if copper == c.goal then return end
  c.goal, c.goalDone = copper, nil
  if copper then
    ns.Print(ns.R("GOAL_SET_MSG"):format(ns.Coins(copper)))
    ns.CheckGoal()
  else
    ns.Print(ns.R("GOAL_CLEARED"))
  end
  ns.Refresh()
end

local function itemCount(id)
  local f = (C_Item and C_Item.GetItemCount) or GetItemCount
  local n = f and f(id)
  return type(n) == "number" and ns.readable(n) and n or 0
end

-- { goal, money, loot, left, eta, reached }, nil without a goal
function ns.GoalStats(st)
  local goal = ns.char and ns.char.goal
  if not goal then return nil end
  local out = { goal = goal, money = owned() or 0, loot = 0 }
  local s = ns.Session()
  for id, n in pairs(s and s.items or {}) do
    local have = math.min(n, itemCount(id))
    if have > 0 then out.loot = out.loot + (ns.ItemValue(id) or 0) * have end
  end
  out.reached = out.money >= goal
  out.left = math.max(0, goal - out.money - out.loot)
  -- (nothing earned lately: the session's average)
  local rate = st.rate and st.rate > 0 and st.rate or st.avg
  if out.left > 0 and rate and rate > 0 then out.eta = out.left / rate * 3600 end
  return out
end

-- what's left, in a few words
function ns.GoalTime(g)
  if g.reached then return "|cff40ff40" .. L.GOAL_DONE .. "|r" end
  if g.left <= 0 then return "|cff40ff40" .. L.GOAL_SELL .. "|r" end
  if not g.eta then return "|cffa0a0a0" .. L.WAITING .. "|r" end
  if g.eta >= 1000 * 3600 then return "> 999h" end
  return ns.Clock(g.eta)
end

-- the progress bar; it glides to its new value
function ns.CreateGoalBar(parent, height)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(height)
  local edge = f:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(0.6, 0.5, 0.2, 0.8)
  local bg = f:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(0.05, 0.04, 0.03, 1)
  local function part(sub, r, g, b)
    local t = f:CreateTexture(nil, "ARTWORK", nil, sub)
    t:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    t:SetVertexColor(r, g, b)
    t:SetPoint("TOPLEFT", 1, -1)
    t:SetPoint("BOTTOMLEFT", 1, 1)
    t:Hide()
    return t
  end
  local parts = { part(1, 0.55, 0.45, 0.2), part(2, 1, 0.78, 0.1) } -- with the loot, gold owned
  local at, aim = { 0, 0 }, {}
  local function draw(i)
    local w = math.max(0, f:GetWidth() - 2) * at[i]
    parts[i]:SetShown(w >= 1)
    if w >= 1 then
      parts[i]:SetWidth(w)
      parts[i]:SetTexCoord(0, at[i], 0, 1)
    end
  end
  f:SetScript("OnSizeChanged", function() draw(1); draw(2) end)
  function f:Set(g)
    local want = { math.min(1, (g.money + g.loot) / g.goal), math.min(1, g.money / g.goal) }
    for i = 1, 2 do
      if aim[i] ~= want[i] then
        aim[i] = want[i]
        S.Tween(parts[i], { dur = 0.5, from = at[i], to = want[i], set = function(v) at[i] = v; draw(i) end })
      end
    end
  end
  return f
end
