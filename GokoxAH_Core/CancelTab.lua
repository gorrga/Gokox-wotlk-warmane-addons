--[[
  Gokox AH Cancel-Scan  –  compare owned auctions to live lowest buyout.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local owned = {}
local rows = {}
local nextUndercut = nil

local function ReadOwned()
    owned = {}
    if not GetNumAuctionItems or not GetAuctionItemInfo then return owned end
    local n = GetNumAuctionItems("owner") or 0
    for i = 1, n do
        local info = AH.ReadAuctionItemInfo and AH.ReadAuctionItemInfo("owner", i)
        local name, texture, count, buyout
        if info then
            name, texture, count, buyout = info.name, info.texture, info.count, info.buyout
        else
            name, texture, count, _, _, _, _, _, buyout = GetAuctionItemInfo("owner", i)
        end
        local link = GetAuctionItemLink and GetAuctionItemLink("owner", i)
        local itemId = AH.ItemIdFromLink(link)
        count = tonumber(count) or 0
        buyout = tonumber(buyout) or 0
        local unit = (count > 0 and buyout > 0) and (buyout / count) or 0
        owned[#owned + 1] = {
            index = i,
            name = name,
            texture = texture,
            count = count,
            buyout = buyout,
            unit = unit,
            link = link,
            itemId = itemId,
            undercut = false,
            lowest = nil,
            competitor = nil,
            undercutBy = 0,
        }
    end
    return owned
end

local function ApplyMarket()
    nextUndercut = nil
    for _, row in ipairs(owned) do
        local rec = row.itemId and AH.GetItemRecord(row.itemId)
        local lowest = rec and rec.currentMin
        row.lowest = lowest
        row.undercut = false
        row.competitor = nil
        row.undercutBy = 0
        if lowest and row.unit > 0 and lowest + 0.0001 < row.unit then
            row.undercut = true
            row.undercutBy = row.unit - lowest
            if not nextUndercut then nextUndercut = row end
        end
    end
end

local function DistinctNames()
    local seen, names = {}, {}
    for _, row in ipairs(owned) do
        local n = row.name
        if n and not seen[n] then
            seen[n] = true
            names[#names + 1] = n
        end
    end
    return names
end

function AH.CancelTab_Refresh()
    local ui = AH.ui and AH.ui.cancel
    if not ui then return end
    ApplyMarket()
    local parent = ui.child
    local rowH = 22
    for i, a in ipairs(owned) do
        local row = rows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.cancel)
            rows[i] = row
        end
        AH.LayoutRow(row, AH.COL.cancel)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        if a.undercut then
            row.shade:SetTexture(0.32, 0.08, 0.08, 0.55)
        end
        row.icon:SetTexture(a.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.cols[1]:SetText(a.link or a.name or "?")
        row.cols[2]:SetText(tostring(a.count or 0))
        row.cols[3]:SetText(AH.FormatMoney(a.unit or 0))
        if a.lowest then
            row.cols[4]:SetText(AH.FormatMoney(a.lowest))
        else
            row.cols[4]:SetText("|cff8b93a3—|r")
        end
        if a.undercut then
            row.cols[5]:SetText("|cffff5555-" .. AH.FormatMoney(a.undercutBy) .. "|r")
            row.cols[6]:SetText(a.competitor or "undercut")
        else
            row.cols[5]:SetText("|cff3ddc6aok|r")
            row.cols[6]:SetText("")
        end
        row:SetScript("OnEnter", function(self)
            if a.link and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(a.link)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #owned + 1, #rows do rows[i]:Hide() end
    parent:SetHeight(math.max(#owned * rowH, 1))
    if ui.status then
        local n = 0
        for _, a in ipairs(owned) do if a.undercut then n = n + 1 end end
        ui.status:SetText(string.format("%d listed  ·  %d undercut", #owned, n))
    end
end

function AH.CancelTab_Scan()
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to cancel-scan.")
        return
    end
    if GetOwnerAuctionItems then
        GetOwnerAuctionItems()
    end
    ReadOwned()
    AH.CancelTab_Refresh()
    local names = DistinctNames()
    if #names == 0 then
        -- Owned list can arrive a moment after GetOwnerAuctionItems().
        local waiter = AH.ui and AH.ui.cancel and AH.ui.cancel.waiter
        if waiter then
            local elapsed = 0
            waiter:SetScript("OnUpdate", function(self, e)
                elapsed = elapsed + e
                if elapsed < 0.4 then return end
                self:SetScript("OnUpdate", nil)
                ReadOwned()
                AH.CancelTab_Refresh()
                local delayed = DistinctNames()
                if #delayed == 0 then
                    AH.Print("You have no auctions listed.")
                    return
                end
                AH.CancelTab_ScanNames(delayed)
            end)
            return
        end
        AH.Print("You have no auctions listed.")
        return
    end
    AH.CancelTab_ScanNames(names)
end

function AH.CancelTab_ScanNames(names)
    names = names or DistinctNames()
    -- Live scan each distinct item, then re-read competitor names from last item scan.
    local lastAuctions = {}
    AH.StartQueueScan(names, function(name, auctions)
        lastAuctions[name] = auctions or {}
        -- Capture competitor on the cheapest auction.
        local cheapest
        for _, a in ipairs(auctions or {}) do
            if a.unit and a.unit > 0 then
                if not cheapest or a.unit < cheapest.unit then cheapest = a end
            end
        end
        if cheapest then
            for _, row in ipairs(owned) do
                if row.name == name then
                    row.competitor = cheapest.owner
                    row.lowest = cheapest.unit
                end
            end
        end
        AH.CancelTab_Refresh()
    end, function()
        if GetOwnerAuctionItems then GetOwnerAuctionItems() end
        ReadOwned()
        -- Re-apply competitor names from the live scans.
        for name, auctions in pairs(lastAuctions) do
            local cheapest
            for _, a in ipairs(auctions) do
                if a.unit and a.unit > 0 then
                    if not cheapest or a.unit < cheapest.unit then cheapest = a end
                end
            end
            if cheapest then
                for _, row in ipairs(owned) do
                    if row.name == name then
                        row.competitor = cheapest.owner
                    end
                end
            end
        end
        AH.CancelTab_Refresh()
        AH.Print("Cancel-scan finished.")
    end)
end

function AH.CancelTab_CancelNext()
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to cancel.")
        return
    end
    ApplyMarket()
    local target = nextUndercut
    if not target then
        AH.Print("No undercut auctions found. Run Cancel-Scan first.")
        return
    end
    CancelAuction(target.index)
    AH.Print("Cancelled " .. (target.link or target.name or "auction"))
    ReadOwned()
    AH.CancelTab_Refresh()
end

function AH.CancelTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local scanBtn = AH.MakeButton(pane, "Cancel-Scan", 110)
    scanBtn:SetPoint("TOPLEFT", 0, 0)
    scanBtn:SetScript("OnClick", function() AH.CancelTab_Scan() end)
    local cancelBtn = AH.MakeButton(pane, "Cancel Next", 110)
    cancelBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
    cancelBtn:SetScript("OnClick", function() AH.CancelTab_CancelNext() end)
    local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("LEFT", cancelBtn, "RIGHT", 12, 0)
    status:SetText("")

    local body = CreateFrame("Frame", nil, pane)
    body:SetPoint("TOPLEFT", 0, -30)
    body:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(body, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)
    AH.MakeHeader(body, { "Item", "Qty", "Your unit", "Lowest", "Undercut", "Competitor" }, AH.COL.cancel.header)

    local scroll = CreateFrame("ScrollFrame", "GokoxAHCancelScroll", body, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(800, 1)
    scroll:SetScrollChild(child)

    AH.ui = AH.ui or {}
    local waiter = CreateFrame("Frame", nil, pane)
    AH.ui.cancel = { pane = pane, child = child, status = status, waiter = waiter }
    return pane
end

function AH.CancelTab_Show()
    if AH.ui and AH.ui.cancel then
        AH.ui.cancel.pane:Show()
        if AH.IsAuctionHouseOpen() then
            if GetOwnerAuctionItems then GetOwnerAuctionItems() end
            ReadOwned()
        end
        AH.CancelTab_Refresh()
    end
end

function AH.CancelTab_Hide()
    if AH.ui and AH.ui.cancel then AH.ui.cancel.pane:Hide() end
end
