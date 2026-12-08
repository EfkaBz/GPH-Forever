-- GPH (Forever): what disenchanting an item is worth. Classic disenchant results (by quality,
-- item level, and armor or weapon), each material valued at its auction price (the vendor
-- price when the scan hasn't seen it): an estimate from the usual drop chances.
local _, ns = ...

-- materials
local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local LMAGIC, GMAGIC, LASTRAL, GASTRAL, LMYSTIC, GMYSTIC = 10938, 10939, 10998, 11082, 11134, 11135
local LNETHER, GNETHER, LETERNAL, GETERNAL = 11174, 11175, 16202, 16203
local SGLIMMER, LGLIMMER, SGLOW, LGLOW, SRADIANT, LRADIANT, SBRILLIANT, LBRILLIANT = 10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344
local NEXUS = 20725
ns.DE_MATS = { STRANGE, SOUL, VISION, DREAM, ILLUSION, LMAGIC, GMAGIC, LASTRAL, GASTRAL, LMYSTIC, GMYSTIC,
  LNETHER, GNETHER, LETERNAL, GETERNAL, SGLIMMER, LGLIMMER, SGLOW, LGLOW, SRADIANT, LRADIANT, SBRILLIANT, LBRILLIANT, NEXUS }

-- uncommon items: { max item level, dust, dust qty, essence, essence qty, shard, shard chance }
-- armor gives mostly dust (75%) and some essence (20%); weapons the other way round
local UNCOMMON = {
  { 15, STRANGE, 1.5, LMAGIC, 1.5, nil, 0 },
  { 20, STRANGE, 2.5, GMAGIC, 1.5, SGLIMMER, 0.05 },
  { 25, STRANGE, 5, LASTRAL, 1.5, SGLIMMER, 0.10 },
  { 30, SOUL, 1.5, GASTRAL, 1.5, LGLIMMER, 0.05 },
  { 35, SOUL, 3.5, LMYSTIC, 1.5, SGLOW, 0.05 },
  { 40, VISION, 1.5, GMYSTIC, 1.5, LGLOW, 0.05 },
  { 45, VISION, 3.5, LNETHER, 1.5, SRADIANT, 0.05 },
  { 50, DREAM, 1.5, GNETHER, 1.5, LRADIANT, 0.05 },
  { 55, DREAM, 3.5, LETERNAL, 1.5, SBRILLIANT, 0.05 },
  { 60, ILLUSION, 1.5, GETERNAL, 1.5, LBRILLIANT, 0.05 },
  { 999, ILLUSION, 3.5, GETERNAL, 2.5, LBRILLIANT, 0.05 },
}
-- rare items: { max item level, shard } (and a few Nexus Crystals from level 56)
local RARE = {
  { 25, SGLIMMER }, { 30, LGLIMMER }, { 35, SGLOW }, { 40, LGLOW }, { 45, SRADIANT },
  { 50, LRADIANT }, { 55, SBRILLIANT }, { 999, LBRILLIANT },
}
-- epic items: { max item level, material, qty }
local EPIC = {
  { 45, SRADIANT, 3 }, { 50, LRADIANT, 3 }, { 55, SBRILLIANT, 3 }, { 60, NEXUS, 1 }, { 999, NEXUS, 1.5 },
}

local function row(t, ilvl)
  for _, r in ipairs(t) do if ilvl <= r[1] then return r end end
  return t[#t]
end

local NOT_DE = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true, INVTYPE_AMMO = true }
local itemInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local itemInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

-- what an item gives when disenchanted: { { mat, chance, qty }, ... }, or nil when it can't be
function ns.DisenchantResults(id)
  local name, _, quality, ilvl = itemInfo(id)
  if not (ns.readable(name) and ns.readable(quality) and ns.readable(ilvl)) then return nil end
  if not name or type(quality) ~= "number" or quality < 2 or quality > 4 or type(ilvl) ~= "number" then return nil end
  local _, _, _, equipLoc, _, classID = itemInstant(id)
  if classID ~= 2 and classID ~= 4 then return nil end -- weapons and armor only
  if not equipLoc or equipLoc == "" or NOT_DE[equipLoc] then return nil end
  if quality == 2 then
    local r = row(UNCOMMON, ilvl)
    local weapon = classID == 2
    local shard = r[7]
    local dust = (weapon and 0.20 or 0.75) * (1 - shard) / 0.95
    local ess = (weapon and 0.75 or 0.20) * (1 - shard) / 0.95
    if not r[6] then dust, ess = weapon and 0.2 or 0.8, weapon and 0.8 or 0.2 end
    local out = { { r[2], dust, r[3] }, { r[4], ess, r[5] } }
    if r[6] then out[3] = { r[6], shard, 1 } end
    return out
  elseif quality == 3 then
    local r = row(RARE, ilvl)
    if ilvl >= 56 then return { { r[2], 0.995, 1 }, { NEXUS, 0.005, 1 } } end
    return { { r[2], 1, 1 } }
  else
    local r = row(EPIC, ilvl)
    return { { r[2], 1, r[3] } }
  end
end

-- a material's worth: auction price (after the cut when on), else what a vendor pays
function ns.MatPrice(id)
  return ns.AuctionNet(id) or ns.VendorPrice(id)
end

-- the expected value of disenchanting one of the item (nil when it can't be disenchanted);
-- complete is false when a material has no price at all
function ns.DisenchantValue(id)
  if not ns.db.disenchant then return nil end
  local res = ns.DisenchantResults(id)
  if not res then return nil end
  local total, complete = 0, true
  for _, m in ipairs(res) do
    local p = ns.MatPrice(m[1])
    if p then total = total + p * m[2] * m[3] else complete = false end
  end
  if total <= 0 then return nil end
  return math.floor(total), complete, res
end

-- the most profitable way to get rid of an item: "de", "ah" or "vendor", and its value for one
function ns.BestChoice(id)
  local vendor, ah, de = ns.VendorPrice(id), ns.AuctionNet(id), ns.DisenchantValue(id)
  local best, kind = vendor or 0, vendor and "vendor" or nil
  if ah and ah > best then best, kind = ah, "ah" end
  if de and de > best then best, kind = de, "de" end
  return kind and best or nil, kind
end
