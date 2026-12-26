--[[
  Gokox AH scanner  –  full getAll scan, paged fallback, targeted item scans.
  Uses classic 3.3.5a QueryAuctionItems / CanSendAuctionQuery only.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local PAGE_SIZE = 50
local QUERY_TIMEOUT = 8
local POLL = 0.15

local scanner = {
    mode = nil,          -- full | page | item | queue
    running = false,
    waiting = false,
    sentAt = 0,
    page = 0,
    total = 0,
    collected = 0,
    map = {},
    queue = {},
    depthAcc = {},
    queueIndex = 0,
    currentName = nil,
    exact = true,
    onDone = nil,
    onItem = nil,
    auctions = {},
    getAllTried = false,
}

AH.Scanner = scanner

local frame = CreateFrame("Frame", "GokoxAHScannerFrame")
scanner.frame = frame

local function NowClock()
    if GetTime then return GetTime() end
    return 0
end

local function CanQuery()
    if not CanSendAuctionQuery then return false, false end
    local canQuery, canQueryAll = CanSendAuctionQuery()
    return canQuery and true or false, canQueryAll and true or false
end

local function AHOpen()
    return AuctionFrame and AuctionFrame:IsShown()
end

function AH.IsAuctionHouseOpen()
    return AHOpen() and true or false
end

local function ItemIdFromLink(link)
    if AH.ItemIdFromLink then return AH.ItemIdFromLink(link) end
    if not link then return nil end
    local id = tostring(link):match("item:(%d+)")
    return id and tonumber(id) or nil
end

local function VendorOf(itemId, link)
    if AH.GetVendorPrice then
        return AH.GetVendorPrice(itemId, link)
    end
    if GetItemInfo then
        return select(11, GetItemInfo(link or itemId))
    end
    return nil
end

local function HarvestList(intoMap, intoAuctions)
    if not GetNumAuctionItems or not GetAuctionItemInfo then return 0, 0 end
    local batch, total = GetNumAuctionItems("list")
    batch = batch or 0
    total = total or batch
    local n = 0
    local exactName = nil
    if scanner.exact and scanner.currentName and (scanner.mode == "item" or scanner.mode == "queue") then
        exactName = scanner.currentName
    end
    for i = 1, batch do
        local info = AH.ReadAuctionItemInfo and AH.ReadAuctionItemInfo("list", i)
        local name, texture, count, quality, minBid, buyout, bidAmount, owner
        if info then
            name, texture, count, quality = info.name, info.texture, info.count, info.quality
            minBid, buyout, bidAmount, owner = info.minBid, info.buyout, info.bidAmount, info.owner
        else
            name, texture, count, quality, _, _, minBid, _, buyout, bidAmount, _, owner = GetAuctionItemInfo("list", i)
        end
        if exactName and not AH.NamesEqual(name, exactName) then
            -- 3.3.5a has no exactMatch flag; drop partial-name hits client-side.
        else
        local link = GetAuctionItemLink and GetAuctionItemLink("list", i)
        local itemId = ItemIdFromLink(link)
        count = tonumber(count) or 0
        buyout = tonumber(buyout) or 0
        if itemId and count > 0 and buyout > 0 then
            local unit = buyout / count
            n = n + 1
            if AH.AccumulateDepth then
                AH.AccumulateDepth(scanner.depthAcc, {
                    itemId = itemId,
                    name = name,
                    unit = unit,
                    count = count,
                    buyout = buyout,
                    owner = owner,
                })
            end
            if intoMap then
                local rec = intoMap[itemId]
                if not rec then
                    rec = {
                        name = name,
                        currentMin = unit,
                        numAuctions = 1,
                        vendorPrice = VendorOf(itemId, link),
                    }
                    intoMap[itemId] = rec
                else
                    rec.numAuctions = (rec.numAuctions or 0) + 1
                    if unit < rec.currentMin then
                        rec.currentMin = unit
                    end
                    if name and not rec.name then rec.name = name end
                end
            end
            if intoAuctions then
                intoAuctions[#intoAuctions + 1] = {
                    index = i,
                    name = name,
                    texture = texture,
                    count = count,
                    quality = quality,
                    buyout = buyout,
                    unit = unit,
                    minBid = minBid,
                    bidAmount = bidAmount,
                    owner = owner,
                    link = link,
                    itemId = itemId,
                }
            end
        elseif intoAuctions and name then
            intoAuctions[#intoAuctions + 1] = {
                index = i,
                name = name,
                texture = texture,
                count = count,
                quality = quality,
                buyout = buyout,
                unit = (count > 0 and buyout > 0) and (buyout / count) or 0,
                minBid = minBid,
                bidAmount = bidAmount,
                owner = owner,
                link = link,
                itemId = itemId,
            }
        end
        end
    end
    if intoAuctions then
        table.sort(intoAuctions, function(a, b)
            local ua, ub = a.unit or 0, b.unit or 0
            if ua == 0 then return false end
            if ub == 0 then return true end
            if ua == ub then return (a.buyout or 0) < (b.buyout or 0) end
            return ua < ub
        end)
    end
    return batch, total, n
end

local function Progress(pct, text)
    if AH.OnScanProgress then
        AH.OnScanProgress(pct, text)
    end
end

local function Finish(ok, err)
    local finishedMode = scanner.mode
    scanner.finishedMode = finishedMode
    scanner.running = false
    scanner.waiting = false
    scanner.mode = nil
    frame:SetScript("OnUpdate", nil)
    if ok and scanner.map and next(scanner.map) and AH.CommitScanMap then
        local t = AH.Now and AH.Now() or 0
        local isFull = finishedMode == "full" or finishedMode == "page"
        AH.CommitScanMap(scanner.map, t, isFull)
    end
    if ok and scanner.depthAcc and AH.FinalizeDepth and AH.CommitDepthMap then
        local t = AH.Now and AH.Now() or 0
        AH.CommitDepthMap(AH.FinalizeDepth(scanner.depthAcc), t)
    end
    local cb = scanner.onDone
    scanner.onDone = nil
    scanner.finishedMode = nil
    if AH.OnScanComplete then
        AH.OnScanComplete(ok, err, scanner)
    end
    if cb then cb(ok, err, scanner) end
    return finishedMode
end

local function SendQuery(name, page, getAll, exact)
    scanner.exact = exact and true or false
    if AH.SendAuctionQuery then
        if not AH.SendAuctionQuery(name, page, getAll) then return false end
    elseif QueryAuctionItems then
        -- WotLK 3.3.5a: page is arg 7, getAll is arg 10. exactMatch does not exist.
        QueryAuctionItems(name or "", nil, nil, 0, 0, 0, page or 0, 0, 0, getAll and true or false)
    else
        return false
    end
    scanner.waiting = true
    scanner.sentAt = NowClock()
    return true
end

local function StartPaged()
    scanner.mode = "page"
    scanner.page = 0
    scanner.getAllTried = true
    Progress(0, "Paged scan starting...")
    SendQuery("", 0, false, false)
end

local function NextQueueItem()
    scanner.queueIndex = scanner.queueIndex + 1
    local name = scanner.queue[scanner.queueIndex]
    if not name then
        Finish(true)
        return
    end
    scanner.currentName = name
    scanner.auctions = {}
    local pct = 0
    if #scanner.queue > 0 then
        pct = (scanner.queueIndex - 1) / #scanner.queue
    end
    Progress(pct, "Scanning " .. name)
    SendQuery(name, 0, false, true)
end

local function OnListUpdate()
    if not scanner.running or not scanner.waiting then return end
    scanner.waiting = false

    if scanner.mode == "full" then
        local batch, total = HarvestList(scanner.map, nil)
        scanner.collected = total or batch or 0
        if (not total or total == 0) and (not batch or batch == 0) and not scanner.getAllTried then
            -- getAll returned nothing; fall back to pages.
            StartPaged()
            return
        end
        Progress(1, "Full scan complete (" .. tostring(scanner.collected) .. " auctions)")
        Finish(true)
        return
    end

    if scanner.mode == "page" then
        local batch, total = HarvestList(scanner.map, nil)
        scanner.total = total or 0
        scanner.collected = (scanner.page * PAGE_SIZE) + (batch or 0)
        local pages = 1
        if scanner.total > 0 then
            pages = math.ceil(scanner.total / PAGE_SIZE)
        end
        local pct = 0
        if pages > 0 then pct = math.min(1, (scanner.page + 1) / pages) end
        Progress(pct, string.format("Page %d / %d", scanner.page + 1, pages))
        if scanner.total > 0 and (scanner.page + 1) * PAGE_SIZE < scanner.total then
            scanner.page = scanner.page + 1
            scanner.needSend = true
            return
        end
        Progress(1, "Paged scan complete")
        Finish(true)
        return
    end

    if scanner.mode == "item" then
        scanner.auctions = {}
        HarvestList(scanner.map, scanner.auctions)
        if scanner.onItem then
            scanner.onItem(scanner.currentName, scanner.auctions)
        end
        if AH.OnItemScanComplete then
            AH.OnItemScanComplete(scanner.currentName, scanner.auctions)
        end
        Finish(true)
        return
    end

    if scanner.mode == "queue" then
        scanner.auctions = {}
        HarvestList(scanner.map, scanner.auctions)
        if scanner.onItem then
            scanner.onItem(scanner.currentName, scanner.auctions)
        end
        if AH.OnItemScanComplete then
            AH.OnItemScanComplete(scanner.currentName, scanner.auctions)
        end
        scanner.needNext = true
        return
    end
end

local function Pump()
    if not scanner.running then return end
    if scanner.waiting then
        if NowClock() - scanner.sentAt > QUERY_TIMEOUT then
            scanner.waiting = false
            if scanner.mode == "full" and not scanner.getAllTried then
                StartPaged()
                return
            end
            Finish(false, "timeout")
        end
        return
    end

    local canQuery = CanQuery()
    if not canQuery then return end

    if scanner.needSend then
        scanner.needSend = false
        SendQuery("", scanner.page, false, false)
        return
    end
    if scanner.needNext then
        scanner.needNext = false
        NextQueueItem()
        return
    end
end

frame:RegisterEvent("AUCTION_ITEM_LIST_UPDATE")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
frame:SetScript("OnEvent", function(self, event)
    if event == "AUCTION_ITEM_LIST_UPDATE" then
        OnListUpdate()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if scanner.running then
            Finish(false, "closed")
        end
    end
end)

local function Begin(mode, onDone)
    if scanner.running then
        AH.Print("A scan is already running.")
        return false
    end
    if not AHOpen() then
        AH.Print("Open the Auction House to scan live prices.")
        return false
    end
    scanner.running = true
    scanner.waiting = false
    scanner.mode = mode
    scanner.map = {}
    scanner.depthAcc = {}
    scanner.auctions = {}
    scanner.onDone = onDone
    scanner.needSend = false
    scanner.needNext = false
    scanner.getAllTried = false
    frame:SetScript("OnUpdate", function()
        Pump()
    end)
    return true
end

function AH.StartFullScan(onDone)
    if not Begin("full", onDone) then return false end
    Progress(0, "Waiting to query...")
    local function kick()
        local canQuery, canAll = CanQuery()
        if not canQuery then
            scanner.needKick = true
            return
        end
        scanner.needKick = false
        if canAll then
            scanner.mode = "full"
            scanner.getAllTried = true
            Progress(0.05, "Full scan (getAll)...")
            SendQuery("", 0, true, false)
        else
            StartPaged()
        end
    end
    -- Delay the first query until the throttle allows it.
    scanner.needKick = true
    local oldPump = Pump
    -- Pump already waits on CanSendAuctionQuery; kick from OnUpdate via waiting=false and a flag.
    scanner.kickFull = kick
    frame:SetScript("OnUpdate", function()
        if scanner.kickFull then
            local canQuery = CanQuery()
            if canQuery then
                local fn = scanner.kickFull
                scanner.kickFull = nil
                fn()
            end
            return
        end
        oldPump()
    end)
    return true
end

function AH.StartItemScan(itemName, onItem, onDone)
    itemName = AH.Trim and AH.Trim(itemName) or itemName
    if not itemName or itemName == "" then return false end
    if not Begin("item", onDone) then return false end
    scanner.currentName = itemName
    scanner.onItem = onItem
    Progress(0, "Scanning " .. itemName)
    scanner.kickItem = itemName
    local oldPump = Pump
    frame:SetScript("OnUpdate", function()
        if scanner.kickItem then
            local canQuery = CanQuery()
            if canQuery then
                local name = scanner.kickItem
                scanner.kickItem = nil
                SendQuery(name, 0, false, true)
            end
            return
        end
        oldPump()
    end)
    return true
end

function AH.StartQueueScan(names, onItem, onDone)
    names = names or {}
    local queue = {}
    for i = 1, #names do
        local n = AH.Trim and AH.Trim(names[i]) or names[i]
        if n and n ~= "" then queue[#queue + 1] = n end
    end
    if #queue == 0 then return false end
    if not Begin("queue", onDone) then return false end
    scanner.queue = queue
    scanner.queueIndex = 0
    scanner.onItem = onItem
    scanner.needNext = true
    return true
end

function AH.ScanProgress()
    return scanner
end

function AH.IsScanning()
    return scanner.running and true or false
end

function AH.LastItemAuctions()
    return scanner.auctions or {}
end
