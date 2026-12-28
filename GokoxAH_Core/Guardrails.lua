--[[
  Price guardrails and smart-scan helpers. Pure Lua 5.1 table math.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

AH.AH_CUT = AH.AH_CUT or 0.05
AH.GETALL_COOLDOWN = AH.GETALL_COOLDOWN or (15 * 60)
AH.STALE_SEC = AH.STALE_SEC or (24 * 60 * 60)

function AH.GuardrailOptions(options)
    options = options or {}
    return {
        vendorFloor = options.vendorFloor ~= false,
        baitPct = tonumber(options.baitPct) or 50,
        crashPct = tonumber(options.crashPct) or 35,
        skipFresh = options.skipFresh ~= false,
        freshSec = tonumber(options.freshSec) or (5 * 60),
        undercutMode = options.undercutMode,
        undercutCopper = options.undercutCopper,
        undercutPct = options.undercutPct,
        vendorMultiplier = options.vendorMultiplier,
    }
end

function AH.VendorFloorPrice(vendorPrice)
    vendorPrice = tonumber(vendorPrice) or 0
    if vendorPrice <= 0 then return 1 end
    local cut = AH.AH_CUT or 0.05
    return math.ceil(vendorPrice / (1 - cut))
end

function AH.IsBetterVendored(liveLowest, vendorPrice, options)
    options = AH.GuardrailOptions(options)
    if not options.vendorFloor then return false end
    liveLowest = tonumber(liveLowest) or 0
    vendorPrice = tonumber(vendorPrice) or 0
    if liveLowest <= 0 or vendorPrice <= 0 then return false end
    return liveLowest <= AH.VendorFloorPrice(vendorPrice)
end

local function SortedUnits(auctions)
    local units = {}
    for _, a in ipairs(auctions or {}) do
        local unit = tonumber(a.unit) or 0
        if unit > 0 then units[#units + 1] = unit end
    end
    table.sort(units)
    return units
end

function AH.DetectBait(auctions, avgPrice, options)
    options = AH.GuardrailOptions(options)
    local units = SortedUnits(auctions)
    local baitSkipped = false
    local normal
    avgPrice = tonumber(avgPrice) or 0
    local baitCut = options.baitPct / 100

    local i = 1
    while i <= #units do
        local unit = units[i]
        local nextUnit = units[i + 1]
        local isBait = false
        if avgPrice > 0 and unit < avgPrice * baitCut then
            isBait = true
        elseif nextUnit and unit < nextUnit * baitCut then
            -- Tiny lowball far below the next real tier.
            local same = 0
            for j = i, #units do
                if units[j] == unit then same = same + 1 else break end
            end
            if same <= 1 and #units > same then
                isBait = true
            end
        end
        if isBait then
            baitSkipped = true
            i = i + 1
        else
            normal = unit
            break
        end
    end
    if not normal and #units > 0 then
        normal = units[#units]
    end
    return normal, baitSkipped
end

function AH.IsCrashPrice(unit, avgPrice, options)
    options = AH.GuardrailOptions(options)
    unit = tonumber(unit) or 0
    avgPrice = tonumber(avgPrice) or 0
    if unit <= 0 or avgPrice <= 0 then return false end
    return unit < avgPrice * (1 - options.crashPct / 100)
end

function AH.ApplySellGuardrails(auctions, avgPrice, vendorPrice, savedMin, options)
    options = AH.GuardrailOptions(options)
    local liveLowest
    for _, a in ipairs(auctions or {}) do
        local unit = tonumber(a.unit) or 0
        if unit > 0 and (not liveLowest or unit < liveLowest) then
            liveLowest = unit
        end
    end
    local normal, baitSkipped = AH.DetectBait(auctions, avgPrice, options)
    local market = normal or liveLowest or tonumber(savedMin) or 0
    local source = "live"
    if (not normal or normal <= 0) and (not liveLowest or liveLowest <= 0) then
        if savedMin and savedMin > 0 then
            market = savedMin
            source = "saved"
        else
            -- Never invent a 4x vendor price. Unpriced items must be typed by hand.
            market = 0
            source = "none"
        end
    end
    local noPrice = source == "none" or market <= 0
    local unit = 0
    if market > 0 then
        if AH.SafeSellUnit then
            unit = AH.SafeSellUnit(market, vendorPrice, options)
        elseif AH.UndercutPrice then
            unit = AH.UndercutPrice(market, options.undercutMode, options.undercutCopper, options.undercutPct)
        else
            unit = market
        end
        if options.vendorFloor and vendorPrice and vendorPrice > 0 then
            local floor = AH.VendorFloorPrice(vendorPrice)
            if unit < floor then unit = floor end
        end
    end
    local betterVendored = AH.IsBetterVendored(liveLowest or market, vendorPrice, options)
    local crash = AH.IsCrashPrice(unit > 0 and unit or market, avgPrice, options)
    return {
        unit = unit,
        market = market,
        source = source,
        noPrice = noPrice,
        liveLowest = liveLowest,
        baitSkipped = baitSkipped,
        betterVendored = betterVendored,
        crash = crash,
        vendorFloor = vendorPrice and vendorPrice > 0 and AH.VendorFloorPrice(vendorPrice) or 1,
    }
end

function AH.IsStaleScan(lastScanTime, now, staleSec)
    lastScanTime = tonumber(lastScanTime) or 0
    now = tonumber(now) or (AH.Now and AH.Now()) or 0
    staleSec = tonumber(staleSec) or AH.STALE_SEC
    if lastScanTime <= 0 then return true end
    return (now - lastScanTime) > staleSec
end

function AH.IsFreshScan(lastScanTime, now, freshSec)
    lastScanTime = tonumber(lastScanTime) or 0
    now = tonumber(now) or (AH.Now and AH.Now()) or 0
    freshSec = tonumber(freshSec) or (5 * 60)
    if lastScanTime <= 0 then return false end
    return (now - lastScanTime) <= freshSec
end

function AH.SplitFreshBatch(entries, now, options)
    options = AH.GuardrailOptions(options)
    local scan, fresh = {}, {}
    if not options.skipFresh then
        for _, e in ipairs(entries or {}) do scan[#scan + 1] = e end
        return scan, fresh
    end
    for _, e in ipairs(entries or {}) do
        local stamp = e
        if type(e) == "table" then stamp = e.lastScanTime end
        if AH.IsFreshScan(stamp, now, options.freshSec) then
            fresh[#fresh + 1] = e
        else
            scan[#scan + 1] = e
        end
    end
    return scan, fresh
end

function AH.GetAllCooldownLeft(lastGetAll, now, canQueryAll, cooldown)
    cooldown = tonumber(cooldown) or AH.GETALL_COOLDOWN
    lastGetAll = tonumber(lastGetAll) or 0
    now = tonumber(now) or 0
    if canQueryAll then return 0 end
    if lastGetAll <= 0 then
        -- Server says getAll is unavailable but we have no stamp; show a generic wait.
        return cooldown
    end
    local left = cooldown - (now - lastGetAll)
    if left < 0 then left = 0 end
    return left
end

function AH.FormatGetAllStatus(left)
    left = tonumber(left) or 0
    if left <= 0 then return "Full Scan Ready" end
    local mins = math.floor(left / 60)
    local secs = math.floor(left % 60)
    return string.format("Full Scan (%dm %02ds)", mins, secs)
end

function AH.MarkGetAllScan(realm, stamp)
    if type(realm) ~= "table" then return end
    realm.lastGetAll = tonumber(stamp) or (AH.Now and AH.Now()) or 0
end
