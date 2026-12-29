--[[
  Gokox AH v3 Buy tab  -  one search box, results cheapest first by unit price.
  Buy/Qty buttons are explicit; Shift-click opens a bounded quantity quote.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local results = {}
local resultRows = {}
local pendingBuy = nil
local searchName = nil
local multi = nil -- { name, itemId, want, got, spent, tries }
local RefreshResults

local function SafetyMult()
    AH.InitDB()
    return tonumber(GokoxAHDB.options.buySafetyMult) or 1.25
end

local function Status(text)
    local ui = AH.ui and AH.ui.buy
    if ui and ui.status then ui.status:SetText(text or "") end
end

local function Buyable(a)
    return a and (tonumber(a.buyout) or 0) > 0 and (tonumber(a.count) or 0) > 0 and (tonumber(a.unit) or 0) > 0 and a.index
end

-- Pure planner: cheapest listings first until at least qty items are covered.
-- Returns the list of listings to buy and the item count they contain.
function AH.PlanQuantityBuy(listings, qty)
    qty = math.floor(tonumber(qty) or 0)
    local sorted = {}
    for _, a in ipairs(listings or {}) do
        if Buyable(a) then sorted[#sorted + 1] = a end
    end
    table.sort(sorted, function(a, b)
        local ua, ub = a.unit or 0, b.unit or 0
        if ua == ub then return (a.buyout or 0) < (b.buyout or 0) end
        return ua < ub
    end)
    local plan, got = {}, 0
    for _, a in ipairs(sorted) do
        if got >= qty then break end
        plan[#plan + 1] = a
        got = got + (tonumber(a.count) or 0)
    end
    return plan, got
end

local function AboveMarket(auction)
    local rec = auction.itemId and AH.GetItemRecord(auction.itemId)
    local avg = rec and rec.avgPrice
    local unit = auction.unit or 0
    return avg and avg > 0 and unit > avg * SafetyMult()
end

---------------------------------------------------------------------------
-- A row index only means something on the page it came from, so find the
-- listing on the live page before spending gold.
---------------------------------------------------------------------------
local locate = nil   -- { want, name, page, done }
local locator        -- no parent, so it keeps running if the window is closed

local function IsOwn(owner)
    local me = AH.PlayerName and AH.PlayerName() or ""
    return owner ~= nil and me ~= "" and string.lower(owner) == string.lower(me)
end

-- Quote only auctions of the selected item, excluding your own.
function AH.QuantityQuote(listings, auction, qty, player)
    qty = math.max(0, math.floor(tonumber(qty) or 0))
    local eligible = {}
    local me = string.lower(tostring(player or ""))
    for _, a in ipairs(listings or {}) do
        local same = auction.itemId and a.itemId == auction.itemId
            or not auction.itemId and a.name == auction.name
        local own = me ~= "" and string.lower(tostring(a.owner or "")) == me
        if same and not own and Buyable(a) then eligible[#eligible + 1] = a end
    end
    local plan, count = AH.PlanQuantityBuy(eligible, qty)
    local _, available = AH.PlanQuantityBuy(eligible, math.huge)
    local total, maxUnit = 0, 0
    for _, a in ipairs(plan) do
        total = total + a.buyout
        maxUnit = math.max(maxUnit, a.unit)
    end
    return { requested = qty, count = count, available = available, total = total,
        maxUnit = maxUnit, itemId = auction.itemId }
end

function AH.QuantityFitsQuote(a, quote, got, spent)
    return Buyable(a) and a.count <= quote.count - got
        and a.buyout <= quote.total - spent and a.unit <= quote.maxUnit + 0.00001
end

local function PriceDelta(a)
    local rec = a.itemId and AH.GetItemRecord(a.itemId)
    if rec and (tonumber(rec.avgPrice) or 0) > 0 and #(rec.history or {}) >= 3 then
        return (a.unit - rec.avgPrice) / rec.avgPrice * 100, rec
    end
end

local function BuyTooltip(a)
    local delta, rec = PriceDelta(a)
    if delta then
        GameTooltip:AddLine("Recorded average: " .. AH.FormatMoney(rec.avgPrice)
            .. string.format(" (%+.0f%% vs avg)", delta), 0.7, 0.8, 0.7)
    else
        GameTooltip:AddLine("Not enough price history for a reliable comparison.", 0.6, 0.65, 0.7)
    end
end

local function FindOnPage(want)
    local batch, total = GetNumAuctionItems("list")
    local missing
    for i = 1, batch or 0 do
        local info = AH.ReadAuctionItemInfo("list", i)
        if AH.AuctionRowIncomplete(info, true) then missing = true end
        if info then
            local link = GetAuctionItemLink("list", i)
            local itemId = (link and AH.ItemIdFromLink(link)) or info.itemId
            if itemId == want.itemId and info.count == want.count
                and info.buyout == want.buyout and not IsOwn(info.owner) then
                return i, total, missing
            end
        end
    end
    return nil, total, missing
end

local function StopLocate(index)
    local job = locate
    locate = nil
    locator:SetScript("OnUpdate", nil)
    if job then job.done(index) end
end

local function LocateUpdate()
    local job = locate
    if not job then return end
    if not AH.IsAuctionHouseOpen() or AH.IsScanning() then
        StopLocate(nil)
    elseif not job.sent then
        if AH.CanQueryAuction(false) then
            job.sent, job.sentAt = true, GetTime()
            AH.SendAuctionQuery(job.name, job.page, false)
        elseif GetTime() - job.sentAt > 10 then
            StopLocate(nil)
        end
    elseif job.update then
        local index, total, missing = FindOnPage(job.want)
        if index then
            StopLocate(index)
        elseif missing and GetTime() - job.update < 2 then
            return -- names and sellers can arrive late
        elseif (job.page + 1) * 50 < (total or 0) then
            job.page, job.sent, job.update, job.sentAt = job.page + 1, false, nil, GetTime()
        else
            StopLocate(nil)
        end
    elseif GetTime() - job.sentAt > 10 then
        StopLocate(nil)
    end
end

-- Calls done(index) with the listing's place on the live page, or done(nil).
local function Locate(auction, done)
    local index = FindOnPage(auction)
    if index then
        done(index)
        return
    end
    if not locator then
        locator = CreateFrame("Frame")
        locator:RegisterEvent("AUCTION_ITEM_LIST_UPDATE")
        locator:SetScript("OnEvent", function()
            if locate and locate.sent and not locate.update then locate.update = GetTime() end
        end)
    end
    locate = { want = auction, name = auction.name or searchName, page = 0, done = done, sentAt = GetTime() }
    Status("|cff8ec4eaFinding that listing...|r")
    locator:SetScript("OnUpdate", LocateUpdate)
end

function AH.BuyTab_Buy(auction)
    if not auction then return end
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to buy.")
        return
    end
    if not Buyable(auction) then
        AH.Print("That auction has no buyout.")
        return
    end
    if AH.IsScanning() or locate or multi and not multi.paused then
        AH.Print("Wait for the current search or purchase to finish.")
        return
    end
    if IsOwn(auction.owner) then
        AH.Print("That is your own auction.")
        return
    end
    if GetMoney and GetMoney() < auction.buyout then
        AH.Print("Not enough gold for that auction.")
        return
    end
    if AboveMarket(auction) then
        local key = tostring(auction.itemId) .. ":" .. tostring(auction.buyout)
        if pendingBuy ~= key then
            pendingBuy = key
            AH.Print("Safety: unit price is well above market average. Click again to confirm.")
            Status("|cffff5555Above market - click again to confirm|r")
            return
        end
    end
    pendingBuy = nil
    Status("")
    Locate(auction, function(index)
    if not index then
        Status("|cffff5555Not bought: that listing is gone. Search again.|r")
        AH.Print("Nothing bought. That listing could not be found anymore.")
        return
    end
    Status("")
    PlaceAuctionBid("list", index, auction.buyout)
    AH.Print("Buying " .. (auction.link or auction.name or "item") .. " x" .. tostring(auction.count or 1) .. " for " .. AH.FormatMoney(auction.buyout or 0))
    local ui = AH.ui and AH.ui.buy
    local waiter = ui and ui.waiter
    if waiter then
        local elapsed = 0
        waiter:SetScript("OnUpdate", function(self, e)
            elapsed = elapsed + e
            if elapsed < 0.6 then return end
            self:SetScript("OnUpdate", nil)
            if searchName and AH.IsAuctionHouseOpen() and not AH.IsScanning() then
                AH.BuyTab_Search(searchName)
            end
        end)
    end
    end)
end

function AH.BuyTab_Search(text)
    text = AH.Trim(text or "")
    if text == "" then
        AH.Print("Type an item name to search.")
        return
    end
    if AH.ui and AH.ui.buy then
        AH.ui.buy.searchBox:SetText(text)
    end
    searchName = text
    Status("|cff8ec4eaSearching " .. text .. "...|r")
    local started = AH.StartItemScan(text, function(_, auctions)
        results = {}
        for _, a in ipairs(auctions or {}) do
            if Buyable(a) then results[#results + 1] = a end
        end
        RefreshResults()
        Status(#results > 0 and (#results .. " listings. Buy or Qty; green = 15%+ below recorded avg.") or "No buyout listings found.")
    end)
    if not started then
        Status("")
    end
end

---------------------------------------------------------------------------
-- Shift-click quantity buying
---------------------------------------------------------------------------
local StepMulti

local function FinishMulti(msg)
    if multi and msg then AH.Print(msg) end
    multi = nil
    if AH.ui and AH.ui.buy and AH.ui.buy.qtyPopup then AH.ui.buy.qtyPopup:Hide() end
end

local function RescanThenStep()
    if not multi then return end
    if not AH.IsAuctionHouseOpen() then
        FinishMulti("Auction House closed. Quantity buy stopped.")
        return
    end
    local name = multi.name
    local started = AH.StartItemScan(name, function(_, auctions)
        results = {}
        for _, a in ipairs(auctions or {}) do
            if Buyable(a) then results[#results + 1] = a end
        end
        RefreshResults()
    end, function(ok)
        if not multi then return end
        if not ok then
            FinishMulti("Quantity buy stopped (scan failed).")
            return
        end
        StepMulti()
    end)
    if not started then
        -- Scanner busy: retry shortly.
        local ui = AH.ui and AH.ui.buy
        if ui and ui.waiter then
            local elapsed = 0
            ui.waiter:SetScript("OnUpdate", function(self, e)
                elapsed = elapsed + e
                if elapsed < 0.5 then return end
                self:SetScript("OnUpdate", nil)
                RescanThenStep()
            end)
        end
    end
end

StepMulti = function()
    if not multi then return end
    if multi.got >= multi.want then
        local m = multi
        FinishMulti("Submitted buyouts for " .. m.got .. " x " .. m.name .. " (up to " .. AH.FormatMoney(m.spent) .. ").")
        Status("")
        return
    end
    local others = {}
    for _, a in ipairs(results) do
        if not IsOwn(a.owner) and (not multi.itemId or a.itemId == multi.itemId)
            and AH.QuantityFitsQuote(a, multi.quote, multi.got, multi.spent) then
            others[#others + 1] = a
        end
    end
    local plan = AH.PlanQuantityBuy(others, 1)
    local pick = plan[1]
    if not pick then
        local m = multi
        FinishMulti("Quantity buy stopped: no listing within the confirmed price/quantity limits. Submitted " .. m.got .. " of " .. m.want .. " x " .. m.name .. ".")
        Status("Quote limit reached. Search again for a new quote.")
        return
    end
    if multi.itemId and pick.itemId and pick.itemId ~= multi.itemId then
        FinishMulti("Quantity buy stopped (different item).")
        return
    end
    if AboveMarket(pick) and not multi.confirmed then
        if not multi.warned then
            multi.warned = true
            AH.Print("Safety: next listing is well above market average. Shift-click it again to continue.")
            Status("|cffff5555Above market - Shift-click again to continue|r")
            multi.paused = true
            return
        end
    end
    multi.paused = false
    if GetMoney and GetMoney() < pick.buyout then
        FinishMulti("Not enough gold. Bought " .. multi.got .. " of " .. multi.want .. " x " .. multi.name .. ".")
        Status("")
        return
    end
    local current = multi
    Locate(pick, function(index)
    if multi ~= current then return end
    if not index then
        multi.tries = (multi.tries or 0) + 1
        if multi.tries > 3 or not AH.IsAuctionHouseOpen() then
            FinishMulti("Quantity buy stopped. Bought " .. multi.got .. " of " .. multi.want .. " x " .. multi.name .. ".")
            Status("")
        else
            RescanThenStep()
        end
        return
    end
    multi.tries = 0
    PlaceAuctionBid("list", index, pick.buyout)
    multi.got = multi.got + (tonumber(pick.count) or 0)
    multi.spent = multi.spent + (tonumber(pick.buyout) or 0)
    Status("|cff8ec4eaBuying " .. multi.got .. " / " .. multi.want .. " ...|r")
    local ui = AH.ui and AH.ui.buy
    if ui and ui.waiter then
        local elapsed = 0
        ui.waiter:SetScript("OnUpdate", function(self, e)
            elapsed = elapsed + e
            if elapsed < 0.6 then return end
            self:SetScript("OnUpdate", nil)
            RescanThenStep()
        end)
    else
        RescanThenStep()
    end
    end)
end

function AH.BuyTab_StartQuantityBuy(auction, qty, quote)
    qty = math.floor(tonumber(qty) or 0)
    if qty < 1 then
        AH.Print("Enter a quantity of 1 or more.")
        return
    end
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to buy.")
        return
    end
    if AH.IsScanning() or locate or multi and not multi.paused then
        AH.Print("Wait for the current search or purchase to finish.")
        return
    end
    quote = quote or AH.QuantityQuote(results, auction, qty, AH.PlayerName())
    if quote.requested ~= qty or quote.itemId ~= auction.itemId or quote.count < qty or quote.total <= 0 then
        Status("Not enough matching items. Search again or reduce the quantity.")
        return
    end
    if GetMoney and GetMoney() < quote.total then
        Status("Not enough gold for this quote.")
        return
    end
    multi = {
        quote = quote,
        name = auction.name or searchName,
        itemId = auction.itemId,
        want = qty,
        got = 0,
        spent = 0,
    }
    -- Only buy listings of the clicked item.
    if auction.itemId then
        local filtered = {}
        for _, a in ipairs(results) do
            if a.itemId == auction.itemId then filtered[#filtered + 1] = a end
        end
        results = filtered
    end
    StepMulti()
end

local function ShowQtyPopup(auction)
    local ui = AH.ui and AH.ui.buy
    if not ui or not ui.qtyPopup then return end
    local pop = ui.qtyPopup
    pop.auction = auction
    pop.title:SetText("Buy how many " .. (auction.name or "items") .. "?")
    local function UpdateQuote(self)
        local wanted = math.max(0, math.floor(tonumber(self:GetText()) or 0))
        local quote = AH.QuantityQuote(results, auction, wanted, AH.PlayerName())
        pop.quote = quote
        local valid = wanted > 0 and quote.count >= wanted and quote.total > 0
        local amount = quote.count ~= wanted and (" (" .. quote.count .. " in whole stacks)") or ""
        if valid then
            pop.hint:SetText("Available: " .. quote.available .. " | Buying: " .. wanted .. amount
                .. "\nMax total: " .. AH.FormatMoney(quote.total)
                .. " | Max/item: " .. AH.FormatMoney(quote.maxUnit))
            pop.ok:Enable()
        else
            pop.hint:SetText("Available: " .. quote.available .. " | Enter a valid quantity.")
            pop.ok:Disable()
        end
    end
    pop.edit:SetScript("OnTextChanged", UpdateQuote)
    pop.edit:SetText(tostring(auction.count or 1))
    UpdateQuote(pop.edit)
    pop:Show()
    pop.edit:SetFocus()
    pop.edit:HighlightText()
end

RefreshResults = function()
    local ui = AH.ui and AH.ui.buy
    if not ui then return end
    local parent = ui.resultChild
    local rowH = 27
    for i, a in ipairs(results) do
        local row = resultRows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.buyResults)
            local buyBtn = AH.MakeButton(row, "Buy", 34)
            buyBtn:SetHeight(19)
            buyBtn:SetPoint("LEFT", row, "LEFT", AH.COL.buyResults.row[6], 0)
            buyBtn:SetScript("OnClick", function(self)
                local auction = self:GetParent().auction
                if auction then AH.BuyTab_Buy(auction) end
            end)
            local qtyBtn = AH.MakeButton(row, "Qty", 32)
            qtyBtn:SetHeight(19)
            qtyBtn:SetPoint("LEFT", buyBtn, "RIGHT", 4, 0)
            qtyBtn:SetScript("OnClick", function(self)
                local auction = self:GetParent().auction
                if auction then ShowQtyPopup(auction) end
            end)
            row.buyBtn, row.qtyBtn = buyBtn, qtyBtn
            resultRows[i] = row
        end
        AH.LayoutRow(row, AH.COL.buyResults)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        row.icon:SetTexture(a.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.cols[1]:SetText(a.link or a.name or "?")
        row.cols[2]:SetText(tostring(a.count or 0))
        local delta = PriceDelta(a)
        local unitText = AH.FormatMoney(a.unit or 0)
        if delta and math.abs(delta) >= 15 then
            local color = delta < 0 and "ff3ddc6a" or "ffffa060"
            unitText = "|c" .. color .. unitText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") .. "|r"
        end
        row.cols[3]:SetText(unitText)
        row.cols[4]:SetText(AH.FormatMoney(a.buyout or 0))
        row.cols[5]:SetText(a.owner or "")
        row.cols[6]:SetText("")
        row.auction = a
        if row.buyBtn then
            row.buyBtn:Show()
            row.qtyBtn:Show()
            if IsOwn(a.owner) then row.buyBtn:Disable(); row.qtyBtn:Disable()
            else row.buyBtn:Enable(); row.qtyBtn:Enable() end
            row.buyBtn:SetScript("OnClick", function(self)
                local auction = self:GetParent().auction
                if auction then AH.BuyTab_Buy(auction) end
            end)
            row.qtyBtn:SetScript("OnClick", function(self)
                local auction = self:GetParent().auction
                if auction then ShowQtyPopup(auction) end
            end)
        end
        row:SetScript("OnClick", function(self)
            if IsShiftKeyDown and IsShiftKeyDown() then
                if multi and multi.paused then
                    multi.confirmed = true
                    multi.warned = false
                    StepMulti()
                    return
                end
                ShowQtyPopup(self.auction)
            else
                -- Rows are selectable; buying is deliberately explicit via the Buy button.
                if self.auction and self.auction.link and GameTooltip then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetHyperlink(self.auction.link)
                    BuyTooltip(self.auction)
                    GameTooltip:AddLine("Use the Buy button to purchase", 0.6, 0.8, 0.7)
                    GameTooltip:AddLine("Shift-click this row to buy a quantity", 0.6, 0.8, 0.7)
                    GameTooltip:Show()
                end
            end
        end)
        row:SetScript("OnEnter", function(self)
            if self.auction and self.auction.link and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.auction.link)
                GameTooltip:AddLine("Use the Buy button to purchase", 0.6, 0.8, 0.7)
                BuyTooltip(self.auction)
                GameTooltip:AddLine("Shift-click to buy a quantity", 0.6, 0.8, 0.7)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #results + 1, #resultRows do resultRows[i]:Hide() end
    parent:SetHeight(math.max(#results * rowH, 1))
    if ui.resultEmpty then
        if #results == 0 then ui.resultEmpty:Show() else ui.resultEmpty:Hide() end
    end
end

function AH.BuyTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local searchBox = AH.MakeEdit(pane, 260)
    searchBox:SetPoint("TOPLEFT", 0, 0)
    searchBox:SetHeight(22)
    local searchBtn = AH.MakeButton(pane, "Search", 76)
    searchBtn:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)
    searchBtn:SetScript("OnClick", function()
        AH.BuyTab_Search(searchBox:GetText())
    end)
    local clearBtn = AH.MakeButton(pane, "Clear", 54)
    clearBtn:SetPoint("LEFT", searchBtn, "RIGHT", 5, 0)
    clearBtn:SetScript("OnClick", function()
        searchBox:SetText("")
        searchName = nil
        results = {}
        RefreshResults()
        Status("Search cleared. Enter an item name to find auctions.")
    end)
    searchBox:SetScript("OnEnterPressed", function(self)
        AH.BuyTab_Search(self:GetText())
        self:ClearFocus()
    end)

    local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("LEFT", clearBtn, "RIGHT", 10, 0)
    status:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    status:SetText("|cff8b93a3Type an item name and press Enter.|r")

    local list = CreateFrame("Frame", nil, pane)
    list:SetPoint("TOPLEFT", 0, -30)
    list:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(list, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

    AH.MakeHeader(list, { "Item", "Qty", "Unit price", "Total buyout", "Seller", "Action" }, AH.COL.buyResults.header)
    local resultScroll = CreateFrame("ScrollFrame", "GokoxAHBuyResultScroll", list, "UIPanelScrollFrameTemplate")
    resultScroll:SetPoint("TOPLEFT", 0, -22)
    resultScroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local resultChild = CreateFrame("Frame", nil, resultScroll)
    resultChild:SetSize(900, 1)
    resultScroll:SetScrollChild(resultChild)
    local resultEmpty = resultScroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    resultEmpty:SetPoint("TOPLEFT", 10, -10)
    resultEmpty:SetText("|cff8b93a3Search an item. Results are sorted cheapest first by price per item.|r")

    -- Quantity popup
    local pop = CreateFrame("Frame", "GokoxAHQtyPopup", pane)
    pop:SetSize(390, 140)
    pop:SetPoint("CENTER", pane, "CENTER", 0, 40)
    pop:SetFrameStrata("DIALOG")
    pop:SetFrameLevel((pane:GetFrameLevel() or 1) + 20)
    pop:EnableMouse(true)
    pop:Hide()
    AH.Paint(pop, 0.05, 0.06, 0.09, 0.98, 0.28, 0.32, 0.42, 1)
    local popTitle = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    popTitle:SetPoint("TOPLEFT", 12, -10)
    popTitle:SetText("Buy how many?")
    local hint = pop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 12, -30)
    hint:SetPoint("TOPRIGHT", pop, "TOPRIGHT", -12, -30)
    hint:SetJustifyH("LEFT")
    hint:SetText("")
    local edit = AH.MakeEdit(pop, 80)
    edit:SetPoint("TOPLEFT", 12, -75)
    edit:SetNumeric(true)
    local function Confirm()
        local auction = pop.auction
        local qty = tonumber(edit:GetText())
        local quote = pop.quote
        if not auction or not qty or not quote or qty < 1 or quote.count < qty or quote.total <= 0 then return end
        pop:Hide()
        AH.BuyTab_StartQuantityBuy(auction, qty, quote)
    end
    edit:SetScript("OnEnterPressed", Confirm)
    edit:SetScript("OnEscapePressed", function() pop:Hide() end)
    local okBtn = AH.MakeButton(pop, "Buy", 70)
    okBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    okBtn:SetScript("OnClick", Confirm)
    local cancelBtn = AH.MakeButton(pop, "Cancel", 70)
    cancelBtn:SetPoint("RIGHT", okBtn, "LEFT", -6, 0)
    cancelBtn:SetScript("OnClick", function() pop:Hide() end)
    pop.title = popTitle
    pop.hint = hint
    pop.edit = edit
    pop.ok = okBtn

    local waiter = CreateFrame("Frame", nil, pane)

    AH.ui = AH.ui or {}
    AH.ui.buy = {
        pane = pane,
        searchBox = searchBox,
        clearBtn = clearBtn,
        status = status,
        resultChild = resultChild,
        resultEmpty = resultEmpty,
        qtyPopup = pop,
        waiter = waiter,
    }
    return pane
end

function AH.BuyTab_Refresh()
    if not AH.ui or not AH.ui.buy then return end
    RefreshResults()
end

function AH.BuyTab_Show()
    if AH.ui and AH.ui.buy then
        AH.ui.buy.pane:Show()
        AH.BuyTab_Refresh()
    end
end

function AH.BuyTab_Hide()
    if AH.ui and AH.ui.buy then AH.ui.buy.pane:Hide() end
end
