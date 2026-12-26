--[[
  Gokox AH Sell tab  –  bag list, live competing auctions, undercut, 1-click post.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local selected
local bagItems = {}
local liveAuctions = {}
local postQueue = {}
local postingAll = false
local sellRows, compRows = {}, {}
local nonConsQueue = {}
local nonConsReady = false
local nonConsScanning = false
local sellScanTip

local function Options()
    AH.InitDB()
    return GokoxAHDB.options
end

local function BagSnapshot()
    local grouped = {}
    local order = {}
    if not GetContainerNumSlots then return grouped, order end
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
            if link then
                local _, count = GetContainerItemInfo(bag, slot)
                count = count or 1
                local itemId = AH.ItemIdFromLink(link)
                local name = AH.ItemNameFromLink(link)
                if itemId then
                    local rec = grouped[itemId]
                    if not rec then
                        rec = {
                            itemId = itemId,
                            name = name,
                            link = link,
                            count = 0,
                            bag = bag,
                            slot = slot,
                            texture = nil,
                        }
                        grouped[itemId] = rec
                        order[#order + 1] = rec
                    end
                    rec.count = rec.count + count
                    if GetContainerItemInfo then
                        local tex = GetContainerItemInfo(bag, slot)
                        rec.texture = tex or rec.texture
                    end
                end
            end
        end
    end
    table.sort(order, function(a, b)
        return string.lower(a.name or "") < string.lower(b.name or "")
    end)
    return grouped, order
end

local function FindBagSlot(itemId, need)
    need = need or 1
    for bag = 0, 4 do
        local slots = GetContainerNumSlots(bag) or 0
        for slot = 1, slots do
            local link = GetContainerItemLink and GetContainerItemLink(bag, slot)
            if link and AH.ItemIdFromLink(link) == itemId then
                local _, count, locked = GetContainerItemInfo(bag, slot)
                if not locked and (count or 0) >= 1 then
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

function AH.VendorSafeFloor(vendorPrice)
    vendorPrice = tonumber(vendorPrice) or 0
    if vendorPrice <= 0 then return 1 end
    return math.ceil(vendorPrice / 0.95)
end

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

-- items: bag rows with itemType/rarity/soulbound/vendorPrice/count
-- priceFor(item) returns live or saved unit buyout
function AH.BuildNonConsumablePostQueue(items, priceFor, options)
    local queue = {}
    options = options or {}
    for _, item in ipairs(items or {}) do
        if AH.IsEligibleNonConsumable(item) then
            local market = 0
            if type(priceFor) == "function" then
                market = tonumber(priceFor(item)) or 0
            elseif type(priceFor) == "table" then
                market = tonumber(priceFor[item.itemId] or priceFor[item.name]) or 0
            end
            local vendor = tonumber(item.vendorPrice) or 0
            if market > 0 or vendor > 0 then
                local unit = AH.SafeSellUnit(market, vendor, options)
                local maxStack = tonumber(item.maxStack) or 1
                if maxStack < 1 then maxStack = 1 end
                local count = tonumber(item.count) or 1
                local stack = math.min(count, maxStack)
                if stack < 1 then stack = 1 end
                local stacks = math.max(1, math.floor(count / stack))
                queue[#queue + 1] = {
                    itemId = item.itemId,
                    name = item.name,
                    link = item.link,
                    count = count,
                    vendorPrice = vendor,
                    marketUnit = market,
                    unitPrice = unit,
                    stack = stack,
                    stacks = stacks,
                    buyout = math.floor(unit * stack + 0.5),
                }
            end
        end
    end
    return queue
end

local function ScanTip()
    if sellScanTip then return sellScanTip end
    if not CreateFrame then return nil end
    sellScanTip = CreateFrame("GameTooltip", "GokoxAHSellScanTip", nil, "GameTooltipTemplate")
    sellScanTip:SetOwner(UIParent or sellScanTip, "ANCHOR_NONE")
    return sellScanTip
end

local function BagItemSoulbound(bag, slot)
    local tip = ScanTip()
    if not tip or not tip.SetBagItem then return false end
    tip:ClearLines()
    tip:SetOwner(UIParent or tip, "ANCHOR_NONE")
    tip:SetBagItem(bag, slot)
    local bound = ITEM_SOULBOUND or "Soulbound"
    for i = 1, (tip.NumLines and tip:NumLines() or 0) do
        local fs = _G["GokoxAHSellScanTipTextLeft" .. i]
        local text = fs and fs.GetText and fs:GetText()
        if text == bound or text == "Soulbound" then
            return true
        end
    end
    return false
end

local function EnrichBagItem(item)
    if not item then return item end
    if GetItemInfo then
        local name, _, quality, _, _, class, _, maxStack, _, _, vendorPrice = GetItemInfo(item.link or item.itemId)
        item.name = item.name or name
        item.rarity = quality
        item.itemType = class
        item.maxStack = maxStack or item.maxStack or 1
        item.vendorPrice = vendorPrice or item.vendorPrice or 0
        if class == "Quest" then item.quest = true end
    end
    if item.bag and item.slot then
        item.soulbound = BagItemSoulbound(item.bag, item.slot)
    end
    return item
end

local function CollectEligibleNonCons()
    local _, order = BagSnapshot()
    local items = {}
    for _, item in ipairs(order) do
        EnrichBagItem(item)
        if AH.IsEligibleNonConsumable(item) then
            items[#items + 1] = item
        end
    end
    return items
end

local function PriceForItem(item, liveMins)
    if liveMins and item.itemId and liveMins[item.itemId] then
        return liveMins[item.itemId]
    end
    if liveMins and item.name and liveMins[item.name] then
        return liveMins[item.name]
    end
    local rec = item.itemId and AH.GetItemRecord and AH.GetItemRecord(item.itemId)
    if rec and rec.currentMin and rec.currentMin > 0 then
        return rec.currentMin
    end
    return 0
end

local function UpdateNonConsStatus()
    local ui = AH.ui and AH.ui.sell
    if not ui or not ui.nonConsStatus then return end
    if nonConsScanning then
        ui.nonConsStatus:SetText("|cff8ec4eaScanning non-consumables...|r")
        return
    end
    if not nonConsReady or #nonConsQueue == 0 then
        ui.nonConsStatus:SetText("")
        return
    end
    local nextItem = nonConsQueue[1]
    local qty = (nextItem.stack or 1) * (nextItem.stacks or 1)
    ui.nonConsStatus:SetText(string.format(
        "Non-Cons Queue: %d left — Next: %s x%d @ %s",
        #nonConsQueue,
        nextItem.name or "item",
        qty,
        AH.FormatMoney(nextItem.unitPrice or 0)
    ))
end

local function LowestUnit(auctions)
    local best
    for _, a in ipairs(auctions or {}) do
        if a.unit and a.unit > 0 then
            if not best or a.unit < best then best = a.unit end
        end
    end
    return best
end

local function FillPostFields()
    local ui = AH.ui
    if not ui or not ui.sell then return end
    local s = ui.sell
    if not selected then return end
    local opt = Options()
    local rec = AH.GetItemRecord(selected.itemId)
    local lowest = LowestUnit(liveAuctions) or (rec and rec.currentMin)
    local unit = lowest
    if unit and unit > 0 then
        unit = AH.UndercutPrice(unit, opt.undercutMode, opt.undercutCopper, opt.undercutPct)
    else
        unit = (rec and rec.currentMin) or 0
    end
    local maxStack = MaxStack(selected.itemId, selected.link)
    local stack = math.min(selected.count or 1, maxStack)
    if stack < 1 then stack = 1 end
    local stacks = math.max(1, math.floor((selected.count or 1) / stack))
    s.stackBox:SetText(tostring(stack))
    s.stacksBox:SetText(tostring(stacks))
    local buyout = math.floor((unit or 0) * stack + 0.5)
    s.buyoutBox:SetText(tostring(buyout))
    AH.SellTab_UpdateMoney()
end

function AH.SellTab_UpdateMoney()
    local ui = AH.ui
    if not ui or not ui.sell then return end
    local s = ui.sell
    local stack = tonumber(s.stackBox:GetText()) or 1
    local stacks = tonumber(s.stacksBox:GetText()) or 1
    local buyout = tonumber(s.buyoutBox:GetText()) or 0
    local duration = Options().duration or 2
    local deposit = 0
    if CalculateAuctionDeposit then
        deposit = CalculateAuctionDeposit(duration) or 0
        if stacks > 1 then deposit = deposit * stacks end
    end
    local gross = buyout * stacks
    local net = AH.NetAfterCut(gross) - deposit
    s.depositText:SetText("Deposit  " .. AH.FormatMoney(deposit))
    s.netText:SetText("Net after 5%  " .. AH.FormatMoney(math.max(0, net)))
end

local function RefreshBagList()
    local ui = AH.ui
    if not ui or not ui.sell then return end
    local _, order = BagSnapshot()
    bagItems = order
    local parent = ui.sell.bagChild
    local rowH = 22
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
            row.cols[4]:SetText(AH.FormatDelta(rec.deltaPct, rec.prevMin == nil))
        else
            row.cols[3]:SetText("|cff8b93a3—|r")
            row.cols[4]:SetText("|cff8b93a3—|r")
        end
        row.item = item
        row:SetScript("OnClick", function(self)
            selected = self.item
            liveAuctions = {}
            RefreshBagList()
            AH.SellTab_RefreshCompeting()
            if selected and selected.name then
                AH.StartItemScan(selected.name, function(_, auctions)
                    liveAuctions = auctions or {}
                    AH.SellTab_RefreshCompeting()
                    FillPostFields()
                end)
            end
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
    local ui = AH.ui
    if not ui or not ui.sell then return end
    local parent = ui.sell.compChild
    local rowH = 20
    for i, a in ipairs(liveAuctions) do
        local row = compRows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.sellComp)
            compRows[i] = row
        end
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        AH.LayoutRow(row, AH.COL.sellComp)
        row.cols[1]:SetText(tostring(a.count or 0))
        row.cols[2]:SetText(AH.FormatMoney(a.unit or 0))
        row.cols[3]:SetText(AH.FormatMoney(a.buyout or 0))
        row.cols[4]:SetText(a.owner or "")
        row:SetScript("OnClick", nil)
    end
    for i = #liveAuctions + 1, #compRows do
        compRows[i]:Hide()
    end
    parent:SetHeight(math.max(#liveAuctions * rowH, 1))
    if ui.sell.compEmpty then
        if #liveAuctions == 0 then ui.sell.compEmpty:Show() else ui.sell.compEmpty:Hide() end
    end
end

local function PostCurrent()
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to post.")
        return false
    end
    if not selected then
        AH.Print("Select a bag item to sell.")
        return false
    end
    local ui = AH.ui.sell
    local stack = tonumber(ui.stackBox:GetText()) or 1
    local stacks = tonumber(ui.stacksBox:GetText()) or 1
    local buyout = tonumber(ui.buyoutBox:GetText()) or 0
    local duration = Options().duration or 2
    if buyout <= 0 then
        AH.Print("Set a buyout price first.")
        return false
    end
    local bag, slot, have = FindBagSlot(selected.itemId, stack)
    if not bag then
        AH.Print("Could not find " .. (selected.name or "item") .. " in your bags.")
        return false
    end
    if have < stack then stack = have end
    ClearCursor()
    PickupContainerItem(bag, slot)
    ClickAuctionSellItemButton()
    StartAuction(buyout, buyout, duration, stack, stacks)
    ClearCursor()
    AH.Print("Posted " .. (selected.link or selected.name) .. " x" .. tostring(stack * stacks))
    return true
end

local function StepPostAll()
    if not postingAll then return end
    if #postQueue == 0 then
        postingAll = false
        AH.Print("Post All finished.")
        AH.SellTab_Refresh()
        return
    end
    selected = table.remove(postQueue, 1)
    liveAuctions = {}
    FillPostFields()
    PostCurrent()
    -- Continue after a short OnUpdate delay so the AH can accept the next post.
    local waiter = AH.ui.sell.waiter
    local elapsed = 0
    waiter:SetScript("OnUpdate", function(self, e)
        elapsed = elapsed + e
        if elapsed >= 0.6 then
            self:SetScript("OnUpdate", nil)
            StepPostAll()
        end
    end)
end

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

    local compHead = AH.MakeHeader(right, { "Qty", "Unit", "Buyout", "Seller" }, AH.COL.sellComp.header)
    compHead:SetPoint("TOPLEFT", 0, 0)
    compHead:SetPoint("TOPRIGHT", 0, 0)

    local compScroll = CreateFrame("ScrollFrame", "GokoxAHSellCompScroll", right, "UIPanelScrollFrameTemplate")
    compScroll:SetPoint("TOPLEFT", 0, -20)
    compScroll:SetPoint("BOTTOMRIGHT", -22, 138)
    local compChild = CreateFrame("Frame", nil, compScroll)
    compChild:SetSize(500, 1)
    compScroll:SetScrollChild(compChild)

    local empty = compScroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetText("|cff8b93a3Click a bag item to scan competing auctions.|r")

    local controls = CreateFrame("Frame", nil, right)
    controls:SetPoint("BOTTOMLEFT", 6, 6)
    controls:SetPoint("BOTTOMRIGHT", -6, 6)
    controls:SetHeight(128)

    local function Label(text, x, y)
        local fs = controls:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        fs:SetPoint("TOPLEFT", x, y)
        fs:SetText(text)
        return fs
    end
    Label("Stack", 0, 0)
    Label("Stacks", 70, 0)
    Label("Buyout (copper)", 140, 0)
    Label("Duration", 280, 0)

    local stackBox = AH.MakeEdit(controls, 56)
    stackBox:SetPoint("TOPLEFT", 0, -16)
    local stacksBox = AH.MakeEdit(controls, 56)
    stacksBox:SetPoint("TOPLEFT", 70, -16)
    local buyoutBox = AH.MakeEdit(controls, 120)
    buyoutBox:SetPoint("TOPLEFT", 140, -16)

    local durBtn = AH.MakeButton(controls, "24h", 56)
    durBtn:SetPoint("TOPLEFT", 280, -16)
    durBtn:SetScript("OnClick", function(self)
        local opt = Options()
        local d = opt.duration or 2
        d = d + 1
        if d > 3 then d = 1 end
        opt.duration = d
        local labels = { "12h", "24h", "48h" }
        self.label:SetText(labels[d])
        AH.SellTab_UpdateMoney()
    end)

    local underBtn = AH.MakeButton(controls, "Undercut 1c", 110)
    underBtn:SetPoint("TOPLEFT", 344, -16)
    underBtn:SetScript("OnClick", function()
        local opt = Options()
        if opt.undercutMode == "copper" then
            opt.undercutMode = "pct"
            if not opt.undercutPct or opt.undercutPct <= 0 then opt.undercutPct = 1 end
        else
            opt.undercutMode = "copper"
        end
        AH.SellTab_RefreshLabels()
        FillPostFields()
    end)

    local depositText = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    depositText:SetPoint("TOPLEFT", 0, -46)
    local netText = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    netText:SetPoint("TOPLEFT", 200, -46)

    local postBtn = AH.MakeButton(controls, "Post", 80)
    postBtn:SetPoint("TOPLEFT", 0, -72)
    postBtn:SetScript("OnClick", function()
        PostCurrent()
        AH.SellTab_Refresh()
    end)
    local postAllBtn = AH.MakeButton(controls, "Post All", 80)
    postAllBtn:SetPoint("LEFT", postBtn, "RIGHT", 6, 0)
    postAllBtn:SetScript("OnClick", function()
        postingAll = true
        postQueue = {}
        for _, item in ipairs(bagItems) do
            postQueue[#postQueue + 1] = item
        end
        StepPostAll()
    end)
    local refreshBtn = AH.MakeButton(controls, "Refresh bags", 100)
    refreshBtn:SetPoint("LEFT", postAllBtn, "RIGHT", 6, 0)
    refreshBtn:SetScript("OnClick", function() AH.SellTab_Refresh() end)
    local nonConsBtn = AH.MakeButton(controls, "Post Non-Cons", 120)
    nonConsBtn:SetPoint("LEFT", refreshBtn, "RIGHT", 6, 0)
    nonConsBtn:SetScript("OnClick", function()
        AH.SellTab_PostNonCons()
    end)
    local nonConsStatus = controls:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    nonConsStatus:SetPoint("TOPLEFT", 0, -96)
    nonConsStatus:SetPoint("RIGHT", controls, "RIGHT", 0, 0)
    nonConsStatus:SetJustifyH("LEFT")
    nonConsStatus:SetText("")

    stackBox:SetScript("OnTextChanged", function() AH.SellTab_UpdateMoney() end)
    stacksBox:SetScript("OnTextChanged", function() AH.SellTab_UpdateMoney() end)
    buyoutBox:SetScript("OnTextChanged", function() AH.SellTab_UpdateMoney() end)

    local waiter = CreateFrame("Frame", nil, pane)

    AH.ui = AH.ui or {}
    AH.ui.sell = {
        pane = pane,
        bagChild = bagChild,
        compChild = compChild,
        compEmpty = empty,
        stackBox = stackBox,
        stacksBox = stacksBox,
        buyoutBox = buyoutBox,
        depositText = depositText,
        netText = netText,
        durBtn = durBtn,
        underBtn = underBtn,
        nonConsBtn = nonConsBtn,
        nonConsStatus = nonConsStatus,
        waiter = waiter,
        left = left,
        right = right,
    }
    AH.SellTab_RefreshLabels()
    return pane
end

function AH.SellTab_RefreshLabels()
    local s = AH.ui and AH.ui.sell
    if not s then return end
    local opt = Options()
    local labels = { "12h", "24h", "48h" }
    s.durBtn.label:SetText(labels[opt.duration or 2] or "24h")
    if opt.undercutMode == "pct" then
        s.underBtn.label:SetText("Undercut " .. tostring(opt.undercutPct or 1) .. "%")
    else
        s.underBtn.label:SetText("Undercut " .. tostring(opt.undercutCopper or 1) .. "c")
    end
end

function AH.SellTab_PostNonCons()
    if not AH.IsAuctionHouseOpen or not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to post non-consumables.")
        return
    end
    if nonConsScanning then
        AH.Print("Still scanning non-consumable prices.")
        return
    end
    if nonConsReady and #nonConsQueue > 0 then
        local entry = table.remove(nonConsQueue, 1)
        local bag, slot, have = FindBagSlot(entry.itemId, entry.stack)
        if not bag then
            AH.Print("Could not find " .. (entry.name or "item") .. " in your bags.")
            UpdateNonConsStatus()
            return
        end
        local stack = entry.stack or 1
        if have < stack then stack = have end
        local duration = Options().duration or 2
        local buyout = entry.buyout or math.floor((entry.unitPrice or 0) * stack + 0.5)
        ClearCursor()
        PickupContainerItem(bag, slot)
        ClickAuctionSellItemButton()
        StartAuction(buyout, buyout, duration, stack, entry.stacks or 1)
        ClearCursor()
        AH.Print("Posted " .. (entry.link or entry.name or "item") .. " x" .. tostring(stack * (entry.stacks or 1)) .. " @ " .. AH.FormatMoney(entry.unitPrice or 0))
        if #nonConsQueue == 0 then
            nonConsReady = false
            AH.Print("Non-consumable queue finished.")
        end
        UpdateNonConsStatus()
        AH.SellTab_Refresh()
        return
    end

    local eligible = CollectEligibleNonCons()
    if #eligible == 0 then
        AH.Print("No sellable non-consumable items in your bags.")
        return
    end
    local names = {}
    for _, item in ipairs(eligible) do
        names[#names + 1] = item.name
    end
    nonConsScanning = true
    nonConsReady = false
    nonConsQueue = {}
    UpdateNonConsStatus()
    local liveMins = {}
    AH.StartQueueScan(names, function(name, auctions)
        local best = LowestUnit(auctions)
        if best and best > 0 then
            liveMins[name] = best
            for _, item in ipairs(eligible) do
                if item.name == name then
                    liveMins[item.itemId] = best
                end
            end
        end
    end, function()
        nonConsScanning = false
        nonConsQueue = AH.BuildNonConsumablePostQueue(eligible, function(item)
            return PriceForItem(item, liveMins)
        end, Options())
        nonConsReady = #nonConsQueue > 0
        if nonConsReady then
            AH.Print("Non-consumable queue ready. Click Post Non-Cons to post the next item.")
        else
            AH.Print("No priced non-consumables to post.")
        end
        UpdateNonConsStatus()
    end)
end

function AH.SellTab_Refresh()
    if not AH.ui or not AH.ui.sell then return end
    RefreshBagList()
    AH.SellTab_RefreshCompeting()
    AH.SellTab_RefreshLabels()
    AH.SellTab_UpdateMoney()
    UpdateNonConsStatus()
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
