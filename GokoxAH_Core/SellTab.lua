--[[
  Gokox AH v3 Sell tab  –  bag list, competing auctions, auto-undercut buyout (Gold/Silver/Copper), Post.
  Also owns the shared sellable-bag helpers used by the Post All tab.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local selected
local bagItems = {}
local liveAuctions = {}
local sellRows, compRows = {}, {}
local sellScanPending = false
local fillingMoney = false
local RefreshBagList

function AH.CopperToGSC(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper < 0 then copper = 0 end
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    return gold, silver, cop
end

function AH.GSCToCopper(gold, silver, copper)
    gold = tonumber(gold) or 0
    silver = tonumber(silver) or 0
    copper = tonumber(copper) or 0
    if gold < 0 then gold = 0 end
    if silver < 0 then silver = 0 end
    if copper < 0 then copper = 0 end
    return math.floor(gold * 10000 + silver * 100 + copper + 0.5)
end

local function Options()
    AH.InitDB()
    return GokoxAHDB.options
end

-- v3 always undercuts by exactly 1 copper.
local function UndercutOptions()
    local opt = Options()
    return {
        undercutMode = "copper",
        undercutCopper = 1,
        undercutPct = 0,
        vendorFloor = opt.vendorFloor,
        baitPct = opt.baitPct,
        crashPct = opt.crashPct,
    }
end

---------------------------------------------------------------------------
-- Shared bag helpers
---------------------------------------------------------------------------
local bagScanTip

local function BagTip()
    if bagScanTip then return bagScanTip end
    if not CreateFrame then return nil end
    bagScanTip = CreateFrame("GameTooltip", "GokoxAHBagScanTip", nil, "GameTooltipTemplate")
    bagScanTip:SetOwner(UIParent or bagScanTip, "ANCHOR_NONE")
    return bagScanTip
end

local function SlotTooltipLines(bag, slot)
    local tip = BagTip()
    if not tip or not tip.SetBagItem then return {} end
    tip:ClearLines()
    tip:SetOwner(UIParent or tip, "ANCHOR_NONE")
    tip:SetBagItem(bag, slot)
    return AH.ReadBagTooltipLines(tip, "GokoxAHBagScanTip")
end

local function SlotDamaged(bag, slot)
    if not GetContainerItemDurability then return false end
    local cur, max = GetContainerItemDurability(bag, slot)
    if max and max > 0 and cur and cur < max then
        return true
    end
    return false
end

-- Every auctionable bag item, grouped by itemId, sorted by name.
-- Skips soulbound, quest, conjured, account-bound, damaged and locked items.
function AH.SellableBagItems()
    local grouped = {}
    local order = {}
    if not GetContainerNumSlots then return order end
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
            if link then
                local texture, count, locked = GetContainerItemInfo(bag, slot)
                count = count or 1
                local itemId = AH.ItemIdFromLink(link)
                local name = AH.ItemNameFromLink(link)
                local lines = SlotTooltipLines(bag, slot)
                local itemType, itemSubType, rarity, vendorPrice, maxStack
                if GetItemInfo then
                    local infoName, _, quality, _, _, class, subclass, stack, _, _, vendor = GetItemInfo(link)
                    name = infoName or name
                    itemType = class
                    itemSubType = subclass
                    rarity = quality
                    vendorPrice = vendor
                    maxStack = stack
                end
                local ok = AH.IsAuctionableBagItem({
                    link = link,
                    locked = locked,
                    count = count,
                    damaged = SlotDamaged(bag, slot),
                    tooltipLines = lines,
                    itemType = itemType,
                    rarity = rarity,
                })
                if itemId and ok then
                    local rec = grouped[itemId]
                    if not rec then
                        rec = {
                            itemId = itemId,
                            name = name,
                            link = link,
                            count = 0,
                            bag = bag,
                            slot = slot,
                            texture = texture,
                            itemType = itemType,
                            itemSubType = itemSubType,
                            rarity = rarity,
                            vendorPrice = vendorPrice or 0,
                            maxStack = maxStack or 1,
                            tooltipLines = lines,
                        }
                        grouped[itemId] = rec
                        order[#order + 1] = rec
                    end
                    rec.count = rec.count + count
                    rec.texture = texture or rec.texture
                end
            end
        end
    end
    table.sort(order, function(a, b)
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)
    return order
end

function AH.FindSellBagSlot(itemId)
    if not GetContainerNumSlots then return nil end
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
            if link and AH.ItemIdFromLink(link) == itemId then
                local _, count, locked = GetContainerItemInfo(bag, slot)
                local lines = SlotTooltipLines(bag, slot)
                if not locked and (count or 0) >= 1 and not SlotDamaged(bag, slot) and not AH.TooltipLinesAreBound(lines) then
                    return bag, slot, count or 1
                end
            end
        end
    end
    return nil
end

local function MaxStack(itemId, link)
    if GetItemInfo then
        local stack = select(8, GetItemInfo(link or itemId))
        if stack and stack > 0 then return stack end
    end
    return 1
end

-- Kept from v2 for the vendor-safe queue math (used by tests and Post All pricing checks).
function AH.IsEligibleNonConsumable(item)
    if type(item) ~= "table" then return false end
    local itemType = item.itemType or item.class
    local rarity = item.rarity
    if rarity == nil then rarity = item.quality end
    if itemType == "Consumable" then return false end
    if itemType == "Quest" or item.quest then return false end
    if rarity == 0 then return false end
    if item.soulbound then return false end
    if not item.itemId and not item.name then return false end
    return true
end

function AH.SafeSellUnit(marketUnit, vendorPrice, options)
    options = options or {}
    marketUnit = tonumber(marketUnit) or 0
    local unit = 0
    if marketUnit > 0 and AH.UndercutPrice then
        unit = AH.UndercutPrice(marketUnit, options.undercutMode, options.undercutCopper, options.undercutPct)
    elseif marketUnit > 0 then
        unit = marketUnit - 1
        if unit < 1 then unit = 1 end
    end
    local floor = AH.VendorSafeFloor(vendorPrice)
    if unit < floor then unit = floor end
    return unit
end

function AH.VendorSafeFloor(vendorPrice)
    if AH.VendorFloorPrice then
        return AH.VendorFloorPrice(vendorPrice)
    end
    vendorPrice = tonumber(vendorPrice) or 0
    if vendorPrice <= 0 then return 1 end
    return math.ceil(vendorPrice / 0.95)
end

---------------------------------------------------------------------------
-- Money boxes
---------------------------------------------------------------------------
local function SetMoneyBoxes(gBox, sBox, cBox, copper)
    if not gBox or not sBox or not cBox then return end
    copper = math.floor(tonumber(copper) or 0)
    fillingMoney = true
    if copper > 0 then
        local g, s, c = AH.CopperToGSC(copper)
        gBox:SetText(tostring(g))
        sBox:SetText(tostring(s))
        cBox:SetText(tostring(c))
    else
        gBox:SetText("")
        sBox:SetText("")
        cBox:SetText("")
    end
    fillingMoney = false
end

local function SellBuyoutCopper()
    local s = AH.ui and AH.ui.sell
    if not s or not s.buyoutG then return 0 end
    return AH.GSCToCopper(s.buyoutG:GetText(), s.buyoutS:GetText(), s.buyoutC:GetText())
end

local function SetSellBuyout(copper)
    local s = AH.ui and AH.ui.sell
    if not s then return end
    SetMoneyBoxes(s.buyoutG, s.buyoutS, s.buyoutC, copper)
end

---------------------------------------------------------------------------
-- Pricing the selected item
---------------------------------------------------------------------------
local function FillPostFields()
    local s = AH.ui and AH.ui.sell
    if not s or not selected then return end
    local rec = AH.GetItemRecord(selected.itemId)
    local vendor = selected.vendorPrice or (rec and rec.vendorPrice)
    local quote = AH.ApplySellGuardrails(liveAuctions, rec and rec.avgPrice, vendor, rec and rec.currentMin, UndercutOptions())
    local unit = quote.unit or 0
    selected._guard = quote
    if s.guardText then
        local bits = {}
        if sellScanPending then
            bits[#bits + 1] = "|cff8ec4eaScanning " .. (selected.name or "item") .. "...|r"
        elseif quote.noPrice or quote.source == "none" or (quote.market or 0) <= 0 then
            bits[#bits + 1] = "|cffff5555No AH price found - enter price manually|r"
        else
            if quote.source == "saved" then bits[#bits + 1] = "|cff8ec4eaSaved price (" .. AH.FormatAge(rec and rec.lastScanTime) .. ")|r" end
            if quote.betterVendored then bits[#bits + 1] = "|cffff5555Better vendored|r" end
            if quote.baitSkipped then bits[#bits + 1] = "|cffe0c56eBait skipped|r" end
            if quote.crash then bits[#bits + 1] = "|cffff555535%+ below avg|r" end
        end
        s.guardText:SetText(table.concat(bits, "   "))
    end
    local maxStack = selected.maxStack or MaxStack(selected.itemId, selected.link)
    if maxStack < 1 then maxStack = 1 end
    local stack, stacks
    if s.keepStacks then
        stack = tonumber(s.stackBox:GetText()) or 1
        stacks = tonumber(s.stacksBox:GetText()) or 1
    else
        stack = math.min(selected.count or 1, maxStack)
        stacks = math.max(1, math.floor((selected.count or 1) / stack))
        s.stackBox:SetText(tostring(stack))
        s.stacksBox:SetText(tostring(stacks))
    end
    if stack < 1 then stack = 1 end
    if stack > maxStack then stack = maxStack end
    selected._lastStack = stack
    if sellScanPending or quote.noPrice or quote.source == "none" or unit <= 0 then
        SetSellBuyout(0)
    else
        SetSellBuyout(math.floor(unit * stack + 0.5))
    end
    AH.SellTab_UpdateMoney()
end

function AH.SellTab_UpdateMoney()
    local s = AH.ui and AH.ui.sell
    if not s then return end
    local stack = tonumber(s.stackBox:GetText()) or 1
    local stacks = tonumber(s.stacksBox:GetText()) or 1
    if stack < 1 then stack = 1 end
    local buyout = SellBuyoutCopper()
    local duration = Options().duration or 2
    local deposit = 0
    if CalculateAuctionDeposit then
        deposit = CalculateAuctionDeposit(duration) or 0
        if stacks > 1 then deposit = deposit * stacks end
    end
    local gross = buyout * stacks
    local net = AH.NetAfterCut(gross)
    s.depositText:SetText("Deposit  " .. AH.FormatMoney(deposit))
    s.netText:SetText("If sold (after cut)  " .. AH.FormatMoney(math.max(0, net)))
    if s.priceSummary then
        if buyout > 0 then
            local unit = math.floor(buyout / stack + 0.5)
            s.priceSummary:SetText("Unit: " .. AH.FormatMoney(unit) .. "    Stack (" .. tostring(stack) .. "): " .. AH.FormatMoney(buyout))
        else
            s.priceSummary:SetText("Unit: -    Stack: -")
        end
    end
end

function AH.SellTab_SelectItem(item, keepStacks)
    if not item then return end
    selected = item
    selected._crashArmed = false
    liveAuctions = {}
    sellScanPending = false
    if AH.ui and AH.ui.sell then
        AH.ui.sell.keepStacks = keepStacks and true or false
    end
    RefreshBagList()
    AH.SellTab_RefreshCompeting()
    if selected.name and AH.IsAuctionHouseOpen and AH.IsAuctionHouseOpen() and not (AH.IsScanning and AH.IsScanning()) then
        sellScanPending = true
        SetSellBuyout(0)
        local s = AH.ui and AH.ui.sell
        if s and s.guardText then
            s.guardText:SetText("|cff8ec4eaScanning " .. selected.name .. "...|r")
        end
        AH.SellTab_UpdateMoney()
        local wantId = selected.itemId
        local started = AH.StartItemScan(selected.name, function(_, auctions)
            if not selected or selected.itemId ~= wantId then return end
            sellScanPending = false
            liveAuctions = auctions or {}
            AH.SellTab_RefreshCompeting()
            FillPostFields()
        end)
        if not started then
            sellScanPending = false
            FillPostFields()
        end
    else
        FillPostFields()
    end
end

function AH.SellTab_IsScanPending()
    return sellScanPending and true or false
end

function AH.SellTab_GetSelected()
    return selected
end

RefreshBagList = function()
    local s = AH.ui and AH.ui.sell
    if not s then return end
    local order = AH.SellableBagItems()
    bagItems = order
    local parent = s.bagChild
    local rowH = 25
    for i, item in ipairs(order) do
        local row = sellRows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.sellBag)
            sellRows[i] = row
        end
        AH.LayoutRow(row, AH.COL.sellBag)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, selected and selected.itemId == item.itemId)
        local rec = AH.GetItemRecord(item.itemId)
        row.icon:SetTexture(item.texture or (GetItemIcon and GetItemIcon(item.itemId)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.cols[1]:SetText(item.link or item.name or "?")
        row.cols[2]:SetText(tostring(item.count or 0))
        if rec and rec.currentMin then
            row.cols[3]:SetText(AH.FormatMoney(rec.currentMin))
            local delta = AH.FormatDelta(rec.deltaPct, rec.prevMin == nil)
            if AH.IsStaleScan and AH.IsStaleScan(rec.lastScanTime) then
                delta = "|cffe0c56eStale|r"
            elseif AH.IsBetterVendored and AH.IsBetterVendored(rec.currentMin, item.vendorPrice or rec.vendorPrice, Options()) then
                delta = "|cffff5555Vend|r"
            end
            row.cols[4]:SetText(delta)
        else
            row.cols[3]:SetText("|cff8b93a3-|r")
            row.cols[4]:SetText("|cff8b93a3-|r")
        end
        row.item = item
        row:SetScript("OnClick", function(self)
            AH.SellTab_SelectItem(self.item)
        end)
        row:SetScript("OnEnter", function(self)
            if self.item and self.item.link and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.item.link)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #order + 1, #sellRows do
        sellRows[i]:Hide()
    end
    parent:SetHeight(math.max(#order * rowH, 1))
end

function AH.SellTab_RefreshCompeting()
    local s = AH.ui and AH.ui.sell
    if not s then return end
    local parent = s.compChild
    local rowH = 23
    local grouped = AH.GroupCompetition(liveAuctions, AH.PlayerName and AH.PlayerName())
    for i, a in ipairs(grouped) do
        local row = compRows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.sellComp)
            compRows[i] = row
        end
        AH.LayoutRow(row, AH.COL.sellComp)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, a.yours)
        row.cols[1]:SetText(tostring(a.count or 0))
        row.cols[2]:SetText(tostring(a.available or 0))
        row.cols[3]:SetText(AH.FormatMoney(a.unit or 0))
        local seller = a.owner or ""
        if a.yours then seller = "|cff7ddea8" .. seller .. " (you)|r" end
        row.cols[4]:SetText(seller)
    end
    for i = #grouped + 1, #compRows do
        compRows[i]:Hide()
    end
    parent:SetHeight(math.max(#grouped * rowH, 1))
    if s.compEmpty then
        if #grouped == 0 then s.compEmpty:Show() else s.compEmpty:Hide() end
    end
end

---------------------------------------------------------------------------
-- Posting
---------------------------------------------------------------------------
-- Returns true when the auction was started.
function AH.PostBagItem(itemId, stack, stacks, buyout, duration)
    local bag, slot, have = AH.FindSellBagSlot(itemId)
    if not bag then return false end
    stack = math.floor(tonumber(stack) or 1)
    stacks = math.floor(tonumber(stacks) or 1)
    if stack < 1 then stack = 1 end
    if stacks < 1 then stacks = 1 end
    if have < stack then stack = have end
    ClearCursor()
    PickupContainerItem(bag, slot)
    ClickAuctionSellItemButton()
    StartAuction(buyout, buyout, duration or 2, stack, stacks)
    ClearCursor()
    if AH.PostedRecordPost then AH.PostedRecordPost(stack, stacks, buyout) end
    return true
end

local function PostCurrent()
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to post.")
        return false
    end
    if not selected then
        AH.Print("Click a bag item to sell.")
        return false
    end
    if sellScanPending then
        AH.Print("Wait for the scan to finish before posting.")
        return false
    end
    local s = AH.ui.sell
    local stack = tonumber(s.stackBox:GetText()) or 1
    local stacks = tonumber(s.stacksBox:GetText()) or 1
    if stack < 1 then stack = 1 end
    if stacks < 1 then stacks = 1 end
    local buyout = SellBuyoutCopper()
    local quote = selected._guard
    if buyout <= 0 then
        if quote and (quote.noPrice or quote.source == "none") then
            AH.Print("No AH price found - enter a price manually.")
        else
            AH.Print("Set a buyout price first.")
        end
        return false
    end
    local rec = AH.GetItemRecord(selected.itemId)
    local unit = buyout / math.max(stack, 1)
    if rec and AH.IsCrashPrice and AH.IsCrashPrice(unit, rec.avgPrice, Options()) then
        if not selected._crashArmed then
            selected._crashArmed = true
            AH.Print("Price is 35%+ below average. Click Post again to confirm.")
            if s.guardText then s.guardText:SetText("|cffff555535%+ below avg - click Post again|r") end
            return false
        end
    end
    selected._crashArmed = false
    local duration = Options().duration or 2
    if not AH.PostBagItem(selected.itemId, stack, stacks, buyout, duration) then
        AH.Print("Could not find " .. (selected.name or "item") .. " in your bags.")
        return false
    end
    AH.Print("Posted " .. (selected.link or selected.name) .. " x" .. tostring(stack * stacks))
    local waiter = s.waiter
    local elapsed = 0
    waiter:SetScript("OnUpdate", function(self, e)
        elapsed = elapsed + e
        if elapsed < 0.45 then return end
        self:SetScript("OnUpdate", nil)
        RefreshBagList()
    end)
    return true
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
function AH.SellTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local left = CreateFrame("Frame", nil, pane)
    left:SetPoint("TOPLEFT", 0, 0)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetWidth(360)
    AH.Paint(left, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

    local leftHead = AH.MakeHeader(left, { "Item", "Qty", "Unit", "%" }, AH.COL.sellBag.header)
    leftHead:SetPoint("TOPLEFT", 0, 0)
    leftHead:SetPoint("TOPRIGHT", 0, 0)

    local bagScroll = CreateFrame("ScrollFrame", "GokoxAHSellBagScroll", left, "UIPanelScrollFrameTemplate")
    bagScroll:SetPoint("TOPLEFT", 0, -20)
    bagScroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local bagChild = CreateFrame("Frame", nil, bagScroll)
    bagChild:SetSize(330, 1)
    bagScroll:SetScrollChild(bagChild)

    local right = CreateFrame("Frame", nil, pane)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 0)
    right:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(right, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

    local compHead = AH.MakeHeader(right, { "Stack", "Avail", "Unit", "Seller" }, AH.COL.sellComp.header)
    compHead:SetPoint("TOPLEFT", 0, 0)
    compHead:SetPoint("TOPRIGHT", 0, 0)

    local compScroll = CreateFrame("ScrollFrame", "GokoxAHSellCompScroll", right, "UIPanelScrollFrameTemplate")
    compScroll:SetPoint("TOPLEFT", 0, -20)
    compScroll:SetPoint("BOTTOMRIGHT", -22, 150)
    local compChild = CreateFrame("Frame", nil, compScroll)
    compChild:SetSize(500, 1)
    compScroll:SetScrollChild(compChild)

    local empty = compScroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetText("|cff8b93a3Click a bag item (here or in your bags) to scan competing auctions.|r")

    local controls = CreateFrame("Frame", nil, right)
    controls:SetPoint("BOTTOMLEFT", 6, 6)
    controls:SetPoint("BOTTOMRIGHT", -6, 6)
    controls:SetHeight(142)

    local function Label(text, x, y)
        local fs = controls:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(text)
        return fs
    end
    local function CoinLabel(text, box)
        local fs = controls:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetPoint("LEFT", box, "RIGHT", 2, 0)
        fs:SetText(text)
        return fs
    end
    Label("Stack", 0, 0)
    Label("Stacks", 70, 0)
    Label("Duration", 140, 0)
    Label("Buyout", 0, -42)

    local stackBox = AH.MakeEdit(controls, 56)
    stackBox:SetPoint("TOPLEFT", 0, -16)
    stackBox:SetNumeric(true)
    local stacksBox = AH.MakeEdit(controls, 56)
    stacksBox:SetPoint("TOPLEFT", 70, -16)
    stacksBox:SetNumeric(true)

    local buyoutG = AH.MakeEdit(controls, 52)
    buyoutG:SetPoint("TOPLEFT", 52, -40)
    buyoutG:SetNumeric(true)
    CoinLabel("|cffffd700g|r", buyoutG)
    local buyoutS = AH.MakeEdit(controls, 32)
    buyoutS:SetPoint("LEFT", buyoutG, "RIGHT", 16, 0)
    buyoutS:SetNumeric(true)
    CoinLabel("|cffc7c7cfs|r", buyoutS)
    local buyoutC = AH.MakeEdit(controls, 32)
    buyoutC:SetPoint("LEFT", buyoutS, "RIGHT", 16, 0)
    buyoutC:SetNumeric(true)
    CoinLabel("|cffeda55fc|r", buyoutC)

    local durBtn = AH.MakeButton(controls, "24h", 56)
    durBtn:SetPoint("TOPLEFT", 140, -16)
    durBtn:SetScript("OnClick", function(self)
        local opt = Options()
        local d = (opt.duration or 2) + 1
        if d > 3 then d = 1 end
        opt.duration = d
        self.label:SetText(({ "12h", "24h", "48h" })[d])
        AH.SellTab_UpdateMoney()
    end)

    local priceSummary = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    priceSummary:SetPoint("TOPLEFT", 0, -68)
    priceSummary:SetJustifyH("LEFT")
    priceSummary:SetText("Unit: -    Stack: -")

    local depositText = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    depositText:SetPoint("TOPLEFT", 0, -88)
    local netText = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    netText:SetPoint("TOPLEFT", 170, -88)
    local guardText = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    guardText:SetPoint("TOPLEFT", 340, -88)
    guardText:SetPoint("RIGHT", controls, "RIGHT", 0, 0)
    guardText:SetJustifyH("LEFT")
    guardText:SetText("")

    local postBtn = AH.MakeButton(controls, "Post", 90)
    postBtn:SetPoint("TOPLEFT", 0, -112)
    postBtn:SetScript("OnClick", function()
        PostCurrent()
    end)
    local refreshBtn = AH.MakeButton(controls, "Refresh bags", 100)
    refreshBtn:SetPoint("LEFT", postBtn, "RIGHT", 6, 0)
    refreshBtn:SetScript("OnClick", function() AH.SellTab_Refresh() end)

    local function RecalcStackPrice()
        if fillingMoney then return end
        local s = AH.ui and AH.ui.sell
        if not selected or not s then
            AH.SellTab_UpdateMoney()
            return
        end
        s.keepStacks = true
        local stack = tonumber(stackBox:GetText()) or 1
        if stack < 1 then stack = 1 end
        local unitBuyout = SellBuyoutCopper()
        local prevStack = selected._lastStack or stack
        if prevStack > 0 and unitBuyout > 0 and prevStack ~= stack then
            local unit = math.floor(unitBuyout / prevStack + 0.5)
            SetSellBuyout(unit * stack)
        end
        selected._lastStack = stack
        AH.SellTab_UpdateMoney()
    end
    stackBox:SetScript("OnTextChanged", RecalcStackPrice)
    stacksBox:SetScript("OnTextChanged", function() AH.SellTab_UpdateMoney() end)
    local function OnBuyoutChanged()
        if fillingMoney then return end
        if selected then selected._crashArmed = false end
        AH.SellTab_UpdateMoney()
    end
    buyoutG:SetScript("OnTextChanged", OnBuyoutChanged)
    buyoutS:SetScript("OnTextChanged", OnBuyoutChanged)
    buyoutC:SetScript("OnTextChanged", OnBuyoutChanged)

    local waiter = CreateFrame("Frame", nil, pane)

    AH.ui = AH.ui or {}
    AH.ui.sell = {
        pane = pane,
        bagChild = bagChild,
        compChild = compChild,
        compEmpty = empty,
        stackBox = stackBox,
        stacksBox = stacksBox,
        buyoutG = buyoutG,
        buyoutS = buyoutS,
        buyoutC = buyoutC,
        priceSummary = priceSummary,
        guardText = guardText,
        depositText = depositText,
        netText = netText,
        durBtn = durBtn,
        waiter = waiter,
    }
    AH.SellTab_HookBags()
    return pane
end

-- Clicking a bag item while the Auction House is open selects it on the Sell tab.
-- Putting an item into the AH sell slot does the same (NEW_AUCTION_UPDATE).
local function SelectBagSlot(self)
    if not AH.IsAuctionHouseOpen or not AH.IsAuctionHouseOpen() then return end
    local parent = self and self.GetParent and self:GetParent()
    local bag = parent and parent.GetID and parent:GetID()
    local slot = self and self.GetID and self:GetID()
    if not bag or not slot or bag < 0 or bag > 4 then return end
    local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
    if not link then return end
    local itemId = AH.ItemIdFromLink(link)
    if not itemId then return end
    if AH.LoadCore and not AH.LoadCore() then return end
    if not AH.SellTab_SelectItem then return end
    for _, item in ipairs(AH.SellableBagItems()) do
        if item.itemId == itemId then
            if AH.ShowUI then AH.ShowUI() end
            if AH.ShowTab then AH.ShowTab("sell") end
            AH.SellTab_SelectItem(item)
            return
        end
    end
end

function AH.SellTab_HookBags()
    if AH._sellBagsHooked then return end
    AH._sellBagsHooked = true
    if hooksecurefunc and ContainerFrameItemButton_OnClick then
        hooksecurefunc("ContainerFrameItemButton_OnClick", function(self, button)
            SelectBagSlot(self)
        end)
    end
    local hook = CreateFrame("Frame")
    hook:RegisterEvent("NEW_AUCTION_UPDATE")
    hook:SetScript("OnEvent", function()
        if not GetAuctionSellItemInfo then return end
        local name, _, count = GetAuctionSellItemInfo()
        if not name then return end
        for _, item in ipairs(AH.SellableBagItems()) do
            if item.name == name then
                if count and count > 0 then item.count = math.max(item.count or 0, count) end
                if AH.ShowTab then AH.ShowTab("sell") end
                AH.SellTab_SelectItem(item)
                return
            end
        end
    end)
end

function AH.SellTab_RefreshLabels()
    local s = AH.ui and AH.ui.sell
    if not s then return end
    s.durBtn.label:SetText(({ "12h", "24h", "48h" })[Options().duration or 2] or "24h")
end

function AH.SellTab_Refresh()
    if not AH.ui or not AH.ui.sell then return end
    RefreshBagList()
    AH.SellTab_RefreshCompeting()
    AH.SellTab_RefreshLabels()
    AH.SellTab_UpdateMoney()
end

function AH.SellTab_Show()
    if AH.ui and AH.ui.sell then
        AH.ui.sell.pane:Show()
        AH.SellTab_Refresh()
    end
end

function AH.SellTab_Hide()
    if AH.ui and AH.ui.sell then AH.ui.sell.pane:Hide() end
end
