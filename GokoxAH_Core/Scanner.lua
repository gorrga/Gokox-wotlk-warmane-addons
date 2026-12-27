--[[
  Gokox AH scanner v2  –  3.3.5a QueryAuctionItems, throttle queue, ETA, retries.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local PAGE_SIZE = 50
local QUERY_TIMEOUT = 10
local GETALL_TIMEOUT = 20
local RETRY_LIMIT = 8
local RETRY_WAIT = 0.25

local scanner = {
    mode = nil,
    running = false,
    waiting = false,
    sentAt = 0,
    page = 0,
    pages = 0,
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
    startedAt = 0,
    queryTimes = {},
    retries = 0,
    pendingRows = nil,
    label = "",
}

AH.Scanner = scanner

local frame = CreateFrame("Frame", "GokoxAHScannerFrame")
scanner.frame = frame

local function NowClock()
    if GetTime then return GetTime() end
    return 0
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
    if AH.GetVendorPrice then return AH.GetVendorPrice(itemId, link) end
    if GetItemInfo then return select(11, GetItemInfo(link or itemId)) end
    return nil
end

local function AvgQueryTime()
    local t = scanner.queryTimes
    if not t or #t == 0 then return 0.6 end
    local sum = 0
    for i = 1, #t do sum = sum + t[i] end
    return sum / #t
end

local function RecordQueryTime()
    local dt = NowClock() - (scanner.sentAt or NowClock())
    if dt < 0 then dt = 0 end
    scanner.queryTimes[#scanner.queryTimes + 1] = dt
    while #scanner.queryTimes > 8 do table.remove(scanner.queryTimes, 1) end
end

local function ProgressState()
    local kind = scanner.mode or "idle"
    local done, total = 0, 0
    if kind == "page" then
        done = scanner.page or 0
        total = scanner.pages or 0
    elseif kind == "full" then
        done = 0
        total = 1
    elseif kind == "queue" then
        done = math.max(0, (scanner.queueIndex or 1) - 1)
        total = #(scanner.queue or {})
    elseif kind == "item" then
        done = 0
        total = 1
    end
    local eta = AH.ScanETA(done, math.max(total, 1), AvgQueryTime())
    local pct = 0
    if total > 0 then pct = math.min(1, done / total) end
    if kind == "full" and scanner.waiting then pct = 0.15 end
    return {
        running = scanner.running,
        kind = kind,
        label = scanner.label or "Scanning",
        page = (scanner.page or 0) + 1,
        pages = scanner.pages or 0,
        index = scanner.queueIndex or 0,
        total = total,
        eta = eta,
        pct = pct,
    }
end

local function EmitProgress()
    local state = ProgressState()
    local text = AH.ScanStatusText(state)
    if AH.OnScanProgress then
        AH.OnScanProgress(state.pct or 0, text, state)
    end
end

local function ReadPageRows()
    local rows = {}
    if not GetNumAuctionItems then return rows, 0, 0 end
    local batch, total = GetNumAuctionItems("list")
    batch = batch or 0
    total = total or batch
    for i = 1, batch do
        local info = AH.ReadAuctionItemInfo and AH.ReadAuctionItemInfo("list", i) or {}
        local link = GetAuctionItemLink and GetAuctionItemLink("list", i)
        rows[#rows + 1] = {
            index = i,
            name = info.name,
            texture = info.texture,
            count = info.count,
            quality = info.quality,
            buyout = info.buyout,
            minBid = info.minBid,
            bidAmount = info.bidAmount,
            owner = info.owner,
            link = link,
            itemId = ItemIdFromLink(link) or info.itemId,
        }
    end
    return rows, batch, total
end

local function HarvestRows(rows, intoMap, intoAuctions)
    local exactName = nil
    if scanner.exact and scanner.currentName and (scanner.mode == "item" or scanner.mode == "queue") then
        exactName = scanner.currentName
    end
    local n = 0
    for _, row in ipairs(rows or {}) do
        local name = row.name
        if exactName and name and not AH.NamesEqual(name, exactName) then
            -- partial match from 3.3.5a name search
        elseif name then
            local count = tonumber(row.count) or 0
            local buyout = tonumber(row.buyout) or 0
            local itemId = row.itemId
            local unit = (count > 0 and buyout > 0) and (buyout / count) or 0
            if itemId and count > 0 and buyout > 0 then
                n = n + 1
                if AH.AccumulateDepth then
                    AH.AccumulateDepth(scanner.depthAcc, {
                        itemId = itemId, name = name, unit = unit, count = count, buyout = buyout, owner = row.owner,
                    })
                end
                if intoMap then
                    local rec = intoMap[itemId]
                    if not rec then
                        intoMap[itemId] = {
                            name = name, currentMin = unit, numAuctions = 1, vendorPrice = VendorOf(itemId, row.link),
                        }
                    else
                        rec.numAuctions = (rec.numAuctions or 0) + 1
                        if unit < rec.currentMin then rec.currentMin = unit end
                        if name and not rec.name then rec.name = name end
                    end
                end
            end
            if intoAuctions then
                intoAuctions[#intoAuctions + 1] = {
                    index = row.index,
                    name = name,
                    texture = row.texture,
                    count = count,
                    quality = row.quality,
                    buyout = buyout,
                    unit = unit,
                    minBid = row.minBid,
                    bidAmount = row.bidAmount,
                    owner = row.owner,
                    link = row.link,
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
    return n
end

local function Finish(ok, err)
    local finishedMode = scanner.mode
    scanner.running = false
    scanner.waiting = false
    scanner.mode = nil
    scanner.pendingRows = nil
    frame:SetScript("OnUpdate", nil)
    if ok and scanner.map and next(scanner.map) and AH.CommitScanMap then
        local t = AH.Now and AH.Now() or 0
        AH.CommitScanMap(scanner.map, t, finishedMode == "full" or finishedMode == "page")
    end
    if ok and scanner.depthAcc and AH.FinalizeDepth and AH.CommitDepthMap then
        AH.CommitDepthMap(AH.FinalizeDepth(scanner.depthAcc), AH.Now and AH.Now() or 0)
    end
    local cb = scanner.onDone
    scanner.onDone = nil
    if AH.OnScanComplete then AH.OnScanComplete(ok, err, scanner) end
    if cb then cb(ok, err, scanner) end
end

function AH.StopScan()
    if scanner.running then
        Finish(false, "stopped")
        return true
    end
    return false
end

local function SendQuery(name, page, getAll, exact)
    scanner.exact = exact and true or false
    scanner.retries = 0
    scanner.pendingRows = nil
    if AH.SendAuctionQuery then
        if not AH.SendAuctionQuery(name, page, getAll) then return false end
    else
        return false
    end
    scanner.waiting = true
    scanner.sentAt = NowClock()
    EmitProgress()
    return true
end

local function StartPaged()
    scanner.mode = "page"
    scanner.page = 0
    scanner.pages = 0
    scanner.getAllTried = true
    scanner.label = "Full scan"
    EmitProgress()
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
    scanner.label = "Scanning " .. name
    EmitProgress()
    SendQuery(name, 0, false, true)
end

local function AcceptPage(rows, batch, total)
    RecordQueryTime()
    scanner.waiting = false

    if scanner.mode == "full" then
        HarvestRows(rows, scanner.map, nil)
        scanner.collected = total or batch or 0
        if (not total or total == 0) and (not batch or batch == 0) then
            StartPaged()
            return
        end
        scanner.label = "Full scan complete (" .. tostring(scanner.collected) .. " auctions)"
        EmitProgress()
        Finish(true)
        return
    end

    if scanner.mode == "page" then
        HarvestRows(rows, scanner.map, nil)
        scanner.total = total or 0
        scanner.pages = 1
        if scanner.total > 0 then scanner.pages = math.ceil(scanner.total / PAGE_SIZE) end
        scanner.collected = (scanner.page * PAGE_SIZE) + (batch or 0)
        scanner.label = "Full scan"
        EmitProgress()
        if scanner.total > 0 and (scanner.page + 1) * PAGE_SIZE < scanner.total then
            scanner.page = scanner.page + 1
            scanner.needSend = true
            return
        end
        Finish(true)
        return
    end

    if scanner.mode == "item" or scanner.mode == "queue" then
        scanner.auctions = {}
        HarvestRows(rows, scanner.map, scanner.auctions)
        if scanner.onItem then scanner.onItem(scanner.currentName, scanner.auctions) end
        if AH.OnItemScanComplete then AH.OnItemScanComplete(scanner.currentName, scanner.auctions) end
        if scanner.mode == "item" then
            Finish(true)
        else
            scanner.needNext = true
        end
    end
end

local function OnListUpdate()
    if not scanner.running or not scanner.waiting then return end
    local rows, batch, total = ReadPageRows()
    local needOwner = scanner.mode == "item" or scanner.mode == "queue"
    if AH.PageNeedsRetry(rows, needOwner) and scanner.retries < RETRY_LIMIT then
        scanner.pendingRows = { rows = rows, batch = batch, total = total, at = NowClock() }
        return
    end
    AcceptPage(rows, batch, total)
end

local function Pump()
    if not scanner.running then return end

    if scanner.pendingRows then
        if NowClock() - scanner.pendingRows.at >= RETRY_WAIT then
            scanner.retries = scanner.retries + 1
            local rows, batch, total = ReadPageRows()
            local needOwner = scanner.mode == "item" or scanner.mode == "queue"
            if AH.PageNeedsRetry(rows, needOwner) and scanner.retries < RETRY_LIMIT then
                scanner.pendingRows = { rows = rows, batch = batch, total = total, at = NowClock() }
                EmitProgress()
                return
            end
            scanner.pendingRows = nil
            AcceptPage(rows, batch, total)
        end
        return
    end

    if scanner.waiting then
        local limit = (scanner.mode == "full") and GETALL_TIMEOUT or QUERY_TIMEOUT
        if NowClock() - scanner.sentAt > limit then
            scanner.waiting = false
            if scanner.mode == "full" then
                StartPaged()
                return
            end
            Finish(false, "timeout")
        else
            EmitProgress()
        end
        return
    end

    local canQuery, canAll = AH.CanQueryAuction(false)
    if scanner.kickFull then
        if not canQuery then return end
        scanner.kickFull = nil
        if canAll then
            scanner.mode = "full"
            scanner.getAllTried = true
            scanner.label = "Full scan (getAll)"
            if AH.GetRealmDB and AH.MarkGetAllScan then
                AH.MarkGetAllScan(AH.GetRealmDB(), AH.Now and AH.Now() or 0)
            end
            SendQuery("", 0, true, false)
        else
            StartPaged()
        end
        return
    end
    if scanner.kickItem then
        if not canQuery then return end
        local name = scanner.kickItem
        scanner.kickItem = nil
        SendQuery(name, 0, false, true)
        return
    end
    if not canQuery then return end
    if scanner.needSend then
        scanner.needSend = false
        SendQuery("", scanner.page, false, false)
        return
    end
    if scanner.needNext then
        scanner.needNext = false
        NextQueueItem()
    end
end

frame:RegisterEvent("AUCTION_ITEM_LIST_UPDATE")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
frame:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_ITEM_LIST_UPDATE" then
        OnListUpdate()
    elseif event == "AUCTION_HOUSE_CLOSED" then
        if scanner.running then Finish(false, "closed") end
    end
end)

local function Begin(mode, onDone)
    if scanner.running then
        AH.Print("A scan is already running. Stop it first.")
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
    scanner.queryTimes = {}
    scanner.startedAt = NowClock()
    scanner.retries = 0
    scanner.pendingRows = nil
    scanner.kickFull = nil
    scanner.kickItem = nil
    frame:SetScript("OnUpdate", function() Pump() end)
    return true
end

function AH.StartFullScan(onDone)
    if not Begin("full", onDone) then return false end
    scanner.label = "Waiting to query"
    scanner.kickFull = true
    EmitProgress()
    return true
end

function AH.StartItemScan(itemName, onItem, onDone)
    itemName = AH.Trim and AH.Trim(itemName) or itemName
    if not itemName or itemName == "" then return false end
    if not Begin("item", onDone) then return false end
    scanner.currentName = itemName
    scanner.onItem = onItem
    scanner.label = "Scanning " .. itemName
    scanner.kickItem = itemName
    EmitProgress()
    return true
end

function AH.StartQueueScan(names, onItem, onDone)
    local queue = {}
    for i = 1, #(names or {}) do
        local n = AH.Trim and AH.Trim(names[i]) or names[i]
        if n and n ~= "" then queue[#queue + 1] = n end
    end
    if #queue == 0 then return false end
    if not Begin("queue", onDone) then return false end
    scanner.queue = queue
    scanner.queueIndex = 0
    scanner.onItem = onItem
    scanner.needNext = true
    scanner.label = "Scanning queue"
    EmitProgress()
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
