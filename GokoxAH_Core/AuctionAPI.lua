--[[
  WotLK 3.3.5a Auction House API helpers.
  QueryAuctionItems(name, minLevel, maxLevel, invTypeIndex, classIndex, subclassIndex, page, isUsable, qualityIndex, getAll)
  Unused filters MUST be nil. Passing 0 for qualityIndex is treated as Poor-only on 3.3.5a.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

-- Standard WotLK 3.3.5a GetAuctionItemClasses() order.
AH.AUCTION_CLASSES_335 = {
    "Weapon", "Armor", "Container", "Consumable", "Glyph", "Trade Goods",
    "Projectile", "Quiver", "Recipe", "Gem", "Miscellaneous", "Quest",
}

function AH.AuctionQueryArgs(name, page, getAll, classIndex)
    return {
        name or "",
        nil, -- minLevel
        nil, -- maxLevel
        nil, -- invTypeIndex (nil = any; 0 is not "all")
        classIndex, -- classIndex (nil = any category)
        nil, -- subclassIndex
        page or 0,
        nil, -- isUsable (nil = no restriction)
        nil, -- qualityIndex (nil = any quality; 0 = Poor-only on 3.3.5a)
        getAll and true or false,
    }
end

function AH.SendAuctionQuery(name, page, getAll, classIndex)
    if not QueryAuctionItems then return false end
    local a = AH.AuctionQueryArgs(name, page, getAll, classIndex)
    QueryAuctionItems(a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10])
    return true
end

function AH.AuctionClassName(classIndex)
    classIndex = tonumber(classIndex)
    if not classIndex then return nil end
    if GetAuctionItemClasses then
        local names = { GetAuctionItemClasses() }
        if names[classIndex] and names[classIndex] ~= "" then
            return names[classIndex]
        end
    end
    return AH.AUCTION_CLASSES_335[classIndex]
end

local function IsExcludedVendorFlipClass(index, name)
    if index == 1 or index == 2 or index == 12 then return true end
    name = string.lower(tostring(name or ""))
    return name == "weapon" or name == "armor" or name == "quest"
end

-- Category indices that can contain vendorable non-gear items.
-- Excludes Weapon (1), Armor (2), and Quest (12).
function AH.VendorFlipClassIndices()
    local names
    if GetAuctionItemClasses then
        names = { GetAuctionItemClasses() }
        if #names == 0 then names = nil end
    end
    local count = names and #names or #AH.AUCTION_CLASSES_335
    local out = {}
    for i = 1, count do
        local name = names and names[i] or AH.AUCTION_CLASSES_335[i]
        if not IsExcludedVendorFlipClass(i, name) then
            out[#out + 1] = i
        end
    end
    return out
end

function AH.CanQueryAuction(needAll)
    if not CanSendAuctionQuery then return false, false end
    local canQuery, canQueryAll = CanSendAuctionQuery()
    canQuery = canQuery and true or false
    canQueryAll = canQueryAll and true or false
    if needAll then
        return canQuery and canQueryAll, canQueryAll
    end
    return canQuery, canQueryAll
end

function AH.NamesEqual(a, b)
    a = string.lower(tostring(a or ""))
    b = string.lower(tostring(b or ""))
    a = a:gsub("^%s+", ""):gsub("%s+$", "")
    b = b:gsub("^%s+", ""):gsub("%s+$", "")
    return a ~= "" and a == b
end

function AH.FilterExactName(auctions, want)
    local out = {}
    for _, row in ipairs(auctions or {}) do
        if AH.NamesEqual(row.name, want) then
            out[#out + 1] = row
        end
    end
    return out
end

-- 3.3.5a GetAuctionItemInfo: owner is the 12th return (no levelColHeader / full names).
function AH.ReadAuctionItemInfo(list, index)
    if not GetAuctionItemInfo then return nil end
    local name, texture, count, quality, canUse, level, minBid, minIncrement, buyoutPrice, bidAmount, highBidder, owner, saleStatus, itemId, hasAllInfo = GetAuctionItemInfo(list, index)
    return {
        name = name,
        texture = texture,
        count = count,
        quality = quality,
        canUse = canUse,
        level = level,
        minBid = minBid,
        minIncrement = minIncrement,
        buyout = buyoutPrice,
        bidAmount = bidAmount,
        highBidder = highBidder,
        owner = owner,
        saleStatus = saleStatus,
        itemId = itemId,
        hasAllInfo = hasAllInfo,
    }
end

function AH.AuctionRowIncomplete(row, needOwner)
    if not row then return true end
    if not row.name or row.name == "" then return true end
    if needOwner and (not row.owner or row.owner == "") then return true end
    return false
end

function AH.PageNeedsRetry(rows, needOwner)
    for _, row in ipairs(rows or {}) do
        if AH.AuctionRowIncomplete(row, needOwner) then
            return true
        end
    end
    return false
end

function AH.FormatETA(seconds)
    seconds = tonumber(seconds) or 0
    if seconds < 0 then seconds = 0 end
    if seconds < 1 then return "<1s" end
    if seconds < 60 then return tostring(math.floor(seconds + 0.5)) .. "s" end
    local mins = math.floor(seconds / 60)
    local secs = math.floor(seconds % 60)
    return string.format("%dm %02ds", mins, secs)
end

-- done/total are completed query units. avgSec is measured seconds per query.
function AH.ScanETA(done, total, avgSec)
    done = tonumber(done) or 0
    total = tonumber(total) or 0
    avgSec = tonumber(avgSec) or 0
    if total <= 0 or avgSec <= 0 then return nil end
    local left = total - done
    if left < 0 then left = 0 end
    return left * avgSec
end

function AH.ScanStatusText(state)
    state = state or {}
    if not state.running then
        return state.idleText or "Idle"
    end
    local label = state.label or "Scanning"
    local progress = ""
    if state.kind == "full" and state.bulk then
        progress = string.format("Processing %s / %s auctions", tostring(state.collected or 0), tostring(state.bulkTotal or state.total or 0))
    elseif state.kind == "page" or state.kind == "full" or state.kind == "category" then
        if state.pages and state.pages > 0 then
            progress = string.format("Page %d / %d", state.page or 0, state.pages)
        elseif state.kind == "full" then
            progress = "Full scan"
        end
    elseif state.kind == "queue" or state.kind == "item" then
        if state.pages and state.pages > 1 then
            progress = string.format("Page %d / %d", state.page or 0, state.pages)
            if state.kind == "queue" and state.total and state.total > 0 then
                progress = string.format("Item %d / %d  %s", state.index or 0, state.total, progress)
            end
        elseif state.kind == "queue" and state.total and state.total > 0 then
            progress = string.format("Item %d / %d", state.index or 0, state.total)
        end
    end
    local eta = ""
    if state.eta then
        eta = " (~" .. AH.FormatETA(state.eta) .. " left)"
    end
    if progress ~= "" then
        return label .. "  " .. progress .. eta
    end
    return label .. eta
end

function AH.GroupCompetition(auctions, playerName)
    local groups, order = {}, {}
    playerName = playerName and string.lower(playerName) or nil
    for _, a in ipairs(auctions or {}) do
        local unit = tonumber(a.unit) or 0
        local stack = tonumber(a.count) or 0
        if unit > 0 and stack > 0 then
            local key = tostring(unit) .. ":" .. tostring(stack)
            local g = groups[key]
            if not g then
                g = {
                    unit = unit,
                    count = stack,
                    available = 0,
                    buyout = unit * stack,
                    owners = {},
                    yours = false,
                    name = a.name,
                    link = a.link,
                    itemId = a.itemId,
                    index = a.index,
                }
                groups[key] = g
                order[#order + 1] = g
            end
            g.available = g.available + stack
            if a.owner and a.owner ~= "" then
                g.owners[a.owner] = true
                if playerName and string.lower(a.owner) == playerName then
                    g.yours = true
                end
            end
            if a.index and (not g.index or a.index < g.index) then
                g.index = a.index
            end
        end
    end
    table.sort(order, function(a, b)
        if a.unit == b.unit then return a.count < b.count end
        return a.unit < b.unit
    end)
    for _, g in ipairs(order) do
        local names = {}
        for owner in pairs(g.owners) do names[#names + 1] = owner end
        table.sort(names)
        g.owner = table.concat(names, ", ")
    end
    return order
end

function AH.LowestUnitPrice(auctions, skipOwn, playerName)
    local best
    playerName = playerName and string.lower(playerName) or nil
    for _, a in ipairs(auctions or {}) do
        local unit = tonumber(a.unit) or 0
        local mine = skipOwn and playerName and a.owner and string.lower(a.owner) == playerName
        if unit > 0 and not mine then
            if not best or unit < best then best = unit end
        end
    end
    return best
end

-- Auto-undercut quote for the Sell tab.
function AH.ComputeSellQuote(liveLowest, savedMin, vendorPrice, options)
    options = options or {}
    local market = tonumber(liveLowest) or 0
    local source = "live"
    if market <= 0 then
        market = tonumber(savedMin) or 0
        source = market > 0 and "saved" or "none"
    end
    if market <= 0 then
        -- Never invent a 4x vendor price when the AH has no live or saved quote.
        market = 0
        source = "none"
    end
    local unit = 0
    if market > 0 then
        if AH.SafeSellUnit then
            unit = AH.SafeSellUnit(market, vendorPrice, options)
        elseif AH.UndercutPrice then
            unit = AH.UndercutPrice(market, options.undercutMode, options.undercutCopper, options.undercutPct)
        else
            unit = market
        end
    end
    return { unit = unit, market = market, source = source, noPrice = source == "none" }
end
