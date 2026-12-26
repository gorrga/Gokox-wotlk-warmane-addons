--[[
  Market depth snapshots and reset calculator.
  Pure table math so a Lua 5.1 harness can load this file without the client.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

AH.DEPTH_TIER_CAP = AH.DEPTH_TIER_CAP or 25
AH.RESET_MIN_ROI = AH.RESET_MIN_ROI or 15
AH.RESET_MAX_UNITS = AH.RESET_MAX_UNITS or 50
AH.AH_CUT = AH.AH_CUT or 0.05

local function TierCap()
    return AH.DEPTH_TIER_CAP or 25
end

function AH.NewDepthAcc()
    return {}
end

-- listing: { itemId, name, unit, count, buyout, owner }
function AH.AccumulateDepth(acc, listing)
    acc = acc or {}
    listing = listing or {}
    local itemId = tonumber(listing.itemId)
    local count = tonumber(listing.count) or 0
    local buyout = tonumber(listing.buyout) or 0
    if not itemId or count <= 0 or buyout <= 0 then
        return acc
    end
    local unit = listing.unit
    if not unit or unit <= 0 then
        unit = buyout / count
    end
    unit = math.floor(unit + 0.5)
    if unit < 1 then unit = 1 end

    local rec = acc[itemId]
    if not rec then
        rec = {
            name = listing.name,
            byUnit = {},
            sellers = {},
            totalQty = 0,
        }
        acc[itemId] = rec
    end
    if listing.name and not rec.name then rec.name = listing.name end
    rec.totalQty = rec.totalQty + count
    if listing.owner and listing.owner ~= "" then
        rec.sellers[listing.owner] = true
    end
    local tier = rec.byUnit[unit]
    if not tier then
        tier = { unit = unit, qty = 0, count = 0, cost = 0 }
        rec.byUnit[unit] = tier
    end
    tier.qty = tier.qty + count
    tier.count = tier.count + 1
    tier.cost = tier.cost + buyout
    return acc
end

function AH.FinalizeDepth(acc)
    local out = {}
    for itemId, rec in pairs(acc or {}) do
        local tiers = {}
        for _, tier in pairs(rec.byUnit or {}) do
            tiers[#tiers + 1] = {
                unit = tier.unit,
                qty = tier.qty,
                count = tier.count,
                cost = tier.cost,
            }
        end
        table.sort(tiers, function(a, b) return (a.unit or 0) < (b.unit or 0) end)
        while #tiers > TierCap() do
            table.remove(tiers)
        end
        local sellers = 0
        for _ in pairs(rec.sellers or {}) do
            sellers = sellers + 1
        end
        out[itemId] = {
            name = rec.name,
            tiers = tiers,
            totalQty = rec.totalQty or 0,
            sellers = sellers,
        }
    end
    return out
end

function AH.BuildDepthFromListings(listings)
    local acc = AH.NewDepthAcc()
    for _, listing in ipairs(listings or {}) do
        AH.AccumulateDepth(acc, listing)
    end
    return AH.FinalizeDepth(acc)
end

function AH.CommitDepthMap(depthMap, scanTime)
    if not AH.GetRealmDB then return 0 end
    local realm = AH.GetRealmDB()
    if type(realm.depth) ~= "table" then realm.depth = {} end
    local n = 0
    scanTime = scanTime or (AH.Now and AH.Now()) or 0
    for itemId, snap in pairs(depthMap or {}) do
        local key = tostring(itemId)
        snap.time = scanTime
        realm.depth[key] = snap
        n = n + 1
    end
    return n
end

function AH.GetDepth(itemId)
    itemId = tonumber(itemId)
    if not itemId or not AH.GetRealmDB then return nil end
    local realm = AH.GetRealmDB()
    if type(realm.depth) ~= "table" then return nil end
    return realm.depth[tostring(itemId)] or realm.depth[itemId]
end

function AH.CalcReset(tiers, targetPriceCopper)
    tiers = tiers or {}
    local target = tonumber(targetPriceCopper) or 0
    local unitsToBuy, totalCost = 0, 0
    local newFloor = target
    local foundWall = false
    for i = 1, #tiers do
        local tier = tiers[i]
        local unit = tonumber(tier.unit) or 0
        local qty = tonumber(tier.qty) or 0
        if unit > 0 and unit < target then
            unitsToBuy = unitsToBuy + qty
            if tier.cost and tier.cost > 0 then
                totalCost = totalCost + tier.cost
            else
                totalCost = totalCost + unit * qty
            end
        elseif unit >= target and not foundWall then
            newFloor = unit
            foundWall = true
        end
    end
    if not foundWall then
        newFloor = target
    end
    local cut = 1 - (AH.AH_CUT or 0.05)
    local netRevenue = math.floor(unitsToBuy * newFloor * cut)
    local netProfit = netRevenue - totalCost
    local roiPct = 0
    if totalCost > 0 then
        roiPct = (netProfit / totalCost) * 100
    end
    return {
        targetPrice = target,
        unitsToBuy = unitsToBuy,
        totalCost = totalCost,
        newFloor = newFloor,
        netRevenue = netRevenue,
        netProfit = netProfit,
        roiPct = roiPct,
    }
end

local function RealisticReset(calc, totalQty, maxBudgetCopper)
    if not calc then return false end
    if (calc.unitsToBuy or 0) <= 0 then return false end
    if (calc.netProfit or 0) <= 0 then return false end
    if (calc.roiPct or 0) < (AH.RESET_MIN_ROI or 15) then return false end
    if calc.unitsToBuy > (AH.RESET_MAX_UNITS or 50) then return false end
    if totalQty and totalQty > 0 and calc.unitsToBuy > math.max(20, math.floor(totalQty * 0.35)) then
        return false
    end
    if maxBudgetCopper and maxBudgetCopper > 0 and calc.totalCost > maxBudgetCopper then
        return false
    end
    return true
end

function AH.FindBestReset(tiers, marketAvgCopper, maxBudgetCopper)
    tiers = tiers or {}
    local totalQty = 0
    for i = 1, #tiers do
        totalQty = totalQty + (tonumber(tiers[i].qty) or 0)
    end
    local targets, seen = {}, {}
    local function addTarget(price)
        price = tonumber(price)
        if not price or price <= 0 then return end
        price = math.floor(price + 0.5)
        if seen[price] then return end
        seen[price] = true
        targets[#targets + 1] = price
    end
    for i = 2, #tiers do
        addTarget(tiers[i].unit)
    end
    addTarget(marketAvgCopper)

    local best
    for i = 1, #targets do
        local calc = AH.CalcReset(tiers, targets[i])
        if RealisticReset(calc, totalQty, maxBudgetCopper) then
            if not best
                or calc.netProfit > best.netProfit
                or (calc.netProfit == best.netProfit and calc.roiPct > best.roiPct) then
                best = calc
            end
        end
    end
    return best
end

function AH.CollectResets(depthMap, items, maxBudgetCopper)
    local out = {}
    depthMap = depthMap or {}
    items = items or {}
    for key, snap in pairs(depthMap) do
        if type(snap) == "table" and type(snap.tiers) == "table" then
            local rec = items[key] or items[tonumber(key)]
            local avg = rec and rec.avgPrice
            local best = AH.FindBestReset(snap.tiers, avg, maxBudgetCopper)
            if best then
                out[#out + 1] = {
                    id = tonumber(key) or key,
                    itemKey = tostring(key),
                    name = snap.name or (rec and rec.name),
                    unitsToBuy = best.unitsToBuy,
                    totalCost = best.totalCost,
                    newFloor = best.newFloor,
                    netProfit = best.netProfit,
                    roiPct = best.roiPct,
                    targetPrice = best.targetPrice,
                    totalQty = snap.totalQty,
                    sellers = snap.sellers,
                }
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.netProfit or 0) == (b.netProfit or 0) then
            return (a.roiPct or 0) > (b.roiPct or 0)
        end
        return (a.netProfit or 0) > (b.netProfit or 0)
    end)
    return out
end

-- Accepts "8g 50s 0c", "8g50s", "8.5" (gold), "85000c", or a bare gold amount.
function AH.ParseMoney(text)
    text = tostring(text or "")
    text = text:gsub(",", "")
    text = text:gsub("^%s+", ""):gsub("%s+$", "")
    if text == "" then return nil end
    local gold = tonumber(text:match("(%d+%.?%d*)%s*g"))
    local silver = tonumber(text:match("(%d+)%s*s"))
    local copper = tonumber(text:match("(%d+)%s*c"))
    if gold or silver or copper then
        return math.floor((gold or 0) * 10000 + (silver or 0) * 100 + (copper or 0) + 0.5)
    end
    local n = tonumber(text)
    if not n then return nil end
    if text:find("%.") then
        return math.floor(n * 10000 + 0.5)
    end
    -- Bare integers are treated as gold so Week 1 reset targets stay readable.
    return math.floor(n * 10000 + 0.5)
end
