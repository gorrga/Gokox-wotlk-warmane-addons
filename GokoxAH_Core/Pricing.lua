--[[
  Gokox AH pricing  –  snapshot storage, delta %, rolling average.
  Pure table math so a Lua 5.1 harness can load this file without the client.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

AH.HISTORY_LEN = AH.HISTORY_LEN or 14
AH.AH_CUT = 0.05

local function HistoryLen()
    return AH.HISTORY_LEN or 14
end

function AH.DeltaPct(currentMin, prevMin)
    currentMin = tonumber(currentMin)
    prevMin = tonumber(prevMin)
    if not currentMin or not prevMin or prevMin <= 0 then
        return nil
    end
    return ((currentMin - prevMin) / prevMin) * 100
end

function AH.RollingAverage(history)
    if type(history) ~= "table" or #history == 0 then
        return nil
    end
    local sum, n = 0, 0
    for i = 1, #history do
        local v = tonumber(history[i])
        if v and v > 0 then
            sum = sum + v
            n = n + 1
        end
    end
    if n == 0 then return nil end
    return sum / n
end

function AH.PushHistory(history, value, maxLen)
    history = history or {}
    maxLen = maxLen or HistoryLen()
    value = tonumber(value)
    if not value or value <= 0 then
        return history
    end
    history[#history + 1] = value
    while #history > maxLen do
        table.remove(history, 1)
    end
    return history
end

-- Apply one scan snapshot onto an item record. Mutates and returns `item`.
-- snapshot: { currentMin, numAuctions, vendorPrice, name, lastScanTime }
function AH.ApplyItemSnapshot(item, snapshot)
    item = item or {}
    snapshot = snapshot or {}
    local unit = tonumber(snapshot.currentMin)
    if not unit or unit <= 0 then
        return item
    end

    local prev = item.currentMin
    item.prevMin = prev
    item.currentMin = unit
    item.deltaPct = AH.DeltaPct(unit, prev)
    item.history = AH.PushHistory(item.history, unit, HistoryLen())
    item.avgPrice = AH.RollingAverage(item.history)

    if not item.minSeen or unit < item.minSeen then
        item.minSeen = unit
    end
    if not item.maxSeen or unit > item.maxSeen then
        item.maxSeen = unit
    end
    if snapshot.numAuctions ~= nil then
        item.numAuctions = tonumber(snapshot.numAuctions) or 0
    end
    item.lastScanTime = tonumber(snapshot.lastScanTime) or (AH.Now and AH.Now()) or 0
    if snapshot.vendorPrice and snapshot.vendorPrice > 0 then
        item.vendorPrice = snapshot.vendorPrice
    end
    if snapshot.name and snapshot.name ~= "" then
        item.name = snapshot.name
    end
    return item
end

function AH.CommitItemSnapshot(itemId, snapshot)
    itemId = tonumber(itemId)
    if not itemId then return nil end
    if not AH.GetRealmDB then return nil end
    local realm = AH.GetRealmDB()
    local key = tostring(itemId)
    local rec = realm.items[key]
    if type(rec) ~= "table" then
        rec = {}
        realm.items[key] = rec
    end
    snapshot = snapshot or {}
    if (not snapshot.vendorPrice or snapshot.vendorPrice <= 0) and AH.GetVendorPrice then
        snapshot.vendorPrice = AH.GetVendorPrice(itemId)
    end
    AH.ApplyItemSnapshot(rec, snapshot)
    return rec
end

function AH.CommitScanMap(scanMap, scanTime, isFullScan)
    scanMap = scanMap or {}
    scanTime = scanTime or (AH.Now and AH.Now()) or 0
    local n = 0
    for itemId, snap in pairs(scanMap) do
        snap.lastScanTime = scanTime
        if AH.CommitItemSnapshot(itemId, snap) then
            n = n + 1
        end
    end
    if isFullScan and AH.GetRealmDB then
        local realm = AH.GetRealmDB()
        realm.lastFullScan = scanTime
    end
    return n
end

function AH.LookupByName(name)
    if not name or name == "" or not AH.GetRealmDB then return nil, nil end
    local want = string.lower(name)
    local realm = AH.GetRealmDB()
    for id, rec in pairs(realm.items) do
        if rec and rec.name and string.lower(rec.name) == want then
            return rec, tonumber(id)
        end
    end
    return nil, nil
end

function AH.NetAfterCut(gross)
    gross = tonumber(gross) or 0
    return gross * (1 - (AH.AH_CUT or 0.05))
end

-- Mats vs craft: matsCost is total reagent AH cost, craftedUnitBuyout is per crafted item.
function AH.ComputeCraftProfit(matsCost, craftedUnitBuyout, numMade)
    matsCost = tonumber(matsCost) or 0
    craftedUnitBuyout = tonumber(craftedUnitBuyout) or 0
    numMade = tonumber(numMade) or 1
    if numMade < 1 then numMade = 1 end
    local gross = craftedUnitBuyout * numMade
    local netSale = AH.NetAfterCut(gross)
    local profit = netSale - matsCost
    local margin = 0
    if matsCost > 0 then
        margin = (profit / matsCost) * 100
    end
    return {
        matsCost = matsCost,
        numMade = numMade,
        gross = gross,
        netSale = netSale,
        profit = profit,
        margin = margin,
        profitPerCraft = profit,
    }
end

-- Invest detection over a realm item map.
-- options.dipThreshold default 20
function AH.DetectInvestOpportunities(items, options)
    items = items or {}
    options = options or {}
    local threshold = tonumber(options.dipThreshold) or 20
    local dips, vendorFlips, movers = {}, {}, {}

    for id, rec in pairs(items) do
        if type(rec) == "table" and rec.currentMin and rec.currentMin > 0 then
            local current = rec.currentMin
            local avg = rec.avgPrice
            local delta = rec.deltaPct
            local belowAvg = avg and avg > 0 and current <= avg * (1 - threshold / 100)
            local belowPrev = delta ~= nil and delta <= -threshold
            if belowAvg or belowPrev then
                dips[#dips + 1] = {
                    id = tonumber(id) or id,
                    name = rec.name,
                    currentMin = current,
                    avgPrice = avg,
                    deltaPct = delta,
                    prevMin = rec.prevMin,
                    reason = belowAvg and "avg" or "scan",
                }
            end
            local vendor = rec.vendorPrice
            if vendor and vendor > 0 and current < vendor then
                vendorFlips[#vendorFlips + 1] = {
                    id = tonumber(id) or id,
                    name = rec.name,
                    currentMin = current,
                    vendorPrice = vendor,
                    profit = vendor - current,
                    deltaPct = delta,
                }
            end
            if delta ~= nil then
                movers[#movers + 1] = {
                    id = tonumber(id) or id,
                    name = rec.name,
                    currentMin = current,
                    prevMin = rec.prevMin,
                    deltaPct = delta,
                    absDelta = math.abs(delta),
                }
            end
        end
    end

    table.sort(dips, function(a, b)
        local da = a.deltaPct or -999
        local db = b.deltaPct or -999
        if da == db then
            return (a.currentMin or 0) < (b.currentMin or 0)
        end
        return da < db
    end)
    table.sort(vendorFlips, function(a, b)
        return (a.profit or 0) > (b.profit or 0)
    end)
    table.sort(movers, function(a, b)
        return (a.absDelta or 0) > (b.absDelta or 0)
    end)

    return {
        dips = dips,
        vendorFlips = vendorFlips,
        movers = movers,
        threshold = threshold,
    }
end

function AH.UndercutPrice(unitBuyout, mode, copper, pct)
    unitBuyout = tonumber(unitBuyout) or 0
    if unitBuyout <= 0 then return 0 end
    mode = mode or "copper"
    local nextPrice
    if mode == "pct" then
        pct = tonumber(pct) or 0
        nextPrice = math.floor(unitBuyout * (1 - pct / 100) + 0.5)
    else
        copper = tonumber(copper) or 1
        nextPrice = unitBuyout - copper
    end
    if nextPrice < 1 then nextPrice = 1 end
    if nextPrice >= unitBuyout and unitBuyout > 1 then
        nextPrice = unitBuyout - 1
    end
    return nextPrice
end
