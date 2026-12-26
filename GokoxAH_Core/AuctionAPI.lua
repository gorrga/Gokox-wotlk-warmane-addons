--[[
  WotLK 3.3.5a Auction House API helpers.
  QueryAuctionItems(name, minLevel, maxLevel, invTypeIndex, classIndex, subclassIndex, page, isUsable, qualityIndex, getAll)
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

function AH.AuctionQueryArgs(name, page, getAll)
    return {
        name or "",
        nil, -- minLevel
        nil, -- maxLevel
        0,   -- invTypeIndex
        0,   -- classIndex
        0,   -- subclassIndex
        page or 0,
        0,   -- isUsable (0 = no restriction)
        0,   -- qualityIndex (0 = poor or better)
        getAll and true or false,
    }
end

function AH.SendAuctionQuery(name, page, getAll)
    if not QueryAuctionItems then return false end
    local a = AH.AuctionQueryArgs(name, page, getAll)
    QueryAuctionItems(a[1], a[2], a[3], a[4], a[5], a[6], a[7], a[8], a[9], a[10])
    return true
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
