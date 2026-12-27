--[[
  Gokox AH Buy tab  –  search, 1-click buy, shopping lists.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local results = {}
local resultRows, listRows, itemRows = {}, {}, {}
local selectedList = 1
local pendingBuy = nil

local function SafetyMult()
    AH.InitDB()
    return tonumber(GokoxAHDB.options.buySafetyMult) or 1.25
end

local function RefreshResults()
    local ui = AH.ui and AH.ui.buy
    if not ui then return end
    local parent = ui.resultChild
    local rowH = 22
    for i, a in ipairs(results) do
        local row = resultRows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.buyResults)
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
        row.cols[3]:SetText(AH.FormatMoney(a.unit or 0))
        row.cols[4]:SetText(AH.FormatMoney(a.buyout or 0))
        row.cols[5]:SetText(a.owner or "")
        local rec = a.itemId and AH.GetItemRecord(a.itemId)
        if rec then
            row.cols[6]:SetText(AH.FormatDelta(rec.deltaPct, rec.prevMin == nil))
        else
            row.cols[6]:SetText("|cff8b93a3—|r")
        end
        row.auction = a
        row:SetScript("OnClick", function(self)
            AH.BuyTab_Buy(self.auction)
        end)
        row:SetScript("OnEnter", function(self)
            if self.auction and self.auction.link and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.auction.link)
                GameTooltip:AddLine("Click to buy this auction", 0.6, 0.8, 0.7)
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

function AH.BuyTab_Buy(auction)
    if not auction then return end
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to buy.")
        return
    end
    local rec = auction.itemId and AH.GetItemRecord(auction.itemId)
    local avg = rec and rec.avgPrice
    local unit = auction.unit or 0
    local mult = SafetyMult()
    if avg and avg > 0 and unit > avg * mult then
        if pendingBuy ~= auction.index then
            pendingBuy = auction.index
            AH.Print(string.format("Safety: unit price is above %.0f%% of market average. Click Buy again to confirm.", (mult - 1) * 100 + 100))
            if AH.ui and AH.ui.buy and AH.ui.buy.warn then
                AH.ui.buy.warn:SetText("|cffff5555Above market — click Buy again to confirm|r")
            end
            return
        end
    end
    pendingBuy = nil
    if AH.ui and AH.ui.buy and AH.ui.buy.warn then
        AH.ui.buy.warn:SetText("")
    end
    PlaceAuctionBid("list", auction.index, auction.buyout)
    AH.Print("Bought " .. (auction.link or auction.name or "item") .. " for " .. AH.FormatMoney(auction.buyout or 0))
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
    AH.StartItemScan(text, function(_, auctions)
        results = auctions or {}
        RefreshResults()
        AH.BuyTab_RefreshDepth()
    end)
end

local function CurrentScanItem()
    if results[1] then
        return results[1].itemId, results[1].name
    end
    local ui = AH.ui and AH.ui.buy
    local name = ui and ui.searchBox and AH.Trim(ui.searchBox:GetText() or "")
    if name and name ~= "" then
        local rec, id = AH.LookupByName(name)
        return id, name, rec
    end
    return nil
end

function AH.BuyTab_RefreshDepth()
    local ui = AH.ui and AH.ui.buy
    if not ui or not ui.depthSupply then return end
    local itemId, name = CurrentScanItem()
    local snap = itemId and AH.GetDepth(itemId)
    if not snap and results[1] and AH.BuildDepthFromListings then
        local built = AH.BuildDepthFromListings(results)
        snap = itemId and built[itemId]
    end
    if not snap then
        ui.depthSupply:SetText("|cff8b93a3Supply: scan an item to see market depth|r")
        ui.depthReset:SetText("")
        return
    end
    ui.depthSupply:SetText(string.format("Supply: %d units, %d sellers", snap.totalQty or 0, snap.sellers or 0))
    local rec = itemId and AH.GetItemRecord(itemId)
    local custom = ui.depthTarget and AH.ParseMoney(ui.depthTarget:GetText() or "")
    local calc
    if custom and custom > 0 then
        calc = AH.CalcReset(snap.tiers, custom)
    else
        calc = AH.FindBestReset(snap.tiers, rec and rec.avgPrice)
    end
    if not calc or (calc.unitsToBuy or 0) <= 0 then
        ui.depthReset:SetText("|cff8b93a3No reset below that target.|r")
        return
    end
    local profitColor = (calc.netProfit or 0) >= 0 and "|cff3ddc6a" or "|cffff5555"
    ui.depthReset:SetText(string.format(
        "Reset -> %s: buy %d for %s | Est. net %s%s|r (%+.0f%%)",
        AH.FormatMoney(calc.newFloor or calc.targetPrice or 0),
        calc.unitsToBuy or 0,
        AH.FormatMoney(calc.totalCost or 0),
        profitColor,
        AH.FormatMoney(math.abs(calc.netProfit or 0)),
        calc.roiPct or 0
    ))
end

local function CurrentList()
    local lists = AH.EnsureShoppingLists()
    if not lists or #lists == 0 then return nil end
    if selectedList < 1 then selectedList = 1 end
    if selectedList > #lists then selectedList = #lists end
    return lists[selectedList], selectedList, lists
end

local function RefreshLists()
    local ui = AH.ui and AH.ui.buy
    if not ui then return end
    local list, _, lists = CurrentList()
    local parent = ui.listChild
    local rowH = 20
    for i, entry in ipairs(lists or {}) do
        local row = listRows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.buyLists)
            listRows[i] = row
        end
        AH.LayoutRow(row, AH.COL.buyLists)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, i == selectedList)
        row.cols[1]:SetText(entry.name or "List")
        row.listIndex = i
        row:SetScript("OnClick", function(self)
            selectedList = self.listIndex
            RefreshLists()
            AH.BuyTab_RefreshItems()
        end)
    end
    for i = #(lists or {}) + 1, #listRows do listRows[i]:Hide() end
    parent:SetHeight(math.max(#(lists or {}) * rowH, 1))
    if ui.listName and list then
        ui.listName:SetText(list.name or "")
    end
end

function AH.BuyTab_RefreshItems()
    local ui = AH.ui and AH.ui.buy
    if not ui then return end
    local list = CurrentList()
    local items = (list and list.items) or {}
    local parent = ui.itemChild
    local rowH = 20
    for i, name in ipairs(items) do
        local row = itemRows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.buyItems)
            itemRows[i] = row
        end
        AH.LayoutRow(row, AH.COL.buyItems)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        row.cols[1]:SetText(name)
        local rec = AH.LookupByName(name)
        if rec and rec.currentMin then
            row.cols[2]:SetText(AH.FormatMoney(rec.currentMin))
            if AH.IsStaleScan and AH.IsStaleScan(rec.lastScanTime) then
                row.cols[3]:SetText("|cffe0c56eStale|r")
            else
                row.cols[3]:SetText(AH.FormatDelta(rec.deltaPct, rec.prevMin == nil))
            end
        else
            row.cols[2]:SetText("|cff8b93a3—|r")
            row.cols[3]:SetText("|cff8b93a3—|r")
        end
        row.itemName = name
        row.itemIndex = i
        row:SetScript("OnClick", function(self)
            AH.BuyTab_Search(self.itemName)
        end)
        row:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(self.itemName or "")
                GameTooltip:AddLine("Click to search the AH", 0.7, 0.74, 0.82)
                GameTooltip:AddLine("Right-click to remove", 0.7, 0.74, 0.82)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                local cur = CurrentList()
                if cur then
                    table.remove(cur.items, self.itemIndex)
                    AH.BuyTab_RefreshItems()
                end
            else
                AH.BuyTab_Search(self.itemName)
            end
        end)
    end
    for i = #items + 1, #itemRows do itemRows[i]:Hide() end
    parent:SetHeight(math.max(#items * rowH, 1))
end

local function ShowImportPopup(exportMode)
    local ui = AH.ui and AH.ui.buy
    if not ui then return end
    local pop = ui.importPopup
    pop:Show()
    pop.edit:SetText("")
    if exportMode then
        local list = CurrentList()
        pop.title:SetText("Export shopping list")
        pop.edit:SetText(AH.ExportShoppingList(list or { name = "List", items = {} }))
        pop.edit:HighlightText()
        pop.mode = "export"
    else
        pop.title:SetText("Import shopping list")
        pop.mode = "import"
        pop.edit:SetFocus()
    end
end

function AH.BuyTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local searchBox = AH.MakeEdit(pane, 260)
    searchBox:SetPoint("TOPLEFT", 0, 0)
    searchBox:SetHeight(22)
    local searchBtn = AH.MakeButton(pane, "Search", 70)
    searchBtn:SetPoint("LEFT", searchBox, "RIGHT", 6, 0)
    searchBtn:SetScript("OnClick", function()
        AH.BuyTab_Search(searchBox:GetText())
    end)
    searchBox:SetScript("OnEnterPressed", function(self)
        AH.BuyTab_Search(self:GetText())
        self:ClearFocus()
    end)

    local buyBtn = AH.MakeButton(pane, "Buy selected", 100)
    buyBtn:SetPoint("LEFT", searchBtn, "RIGHT", 6, 0)
    buyBtn:SetScript("OnClick", function()
        if results[1] then AH.BuyTab_Buy(results[1]) end
    end)

    local warn = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    warn:SetPoint("LEFT", buyBtn, "RIGHT", 10, 0)

    local depth = CreateFrame("Frame", nil, pane)
    depth:SetPoint("TOPLEFT", 0, -28)
    depth:SetPoint("TOPRIGHT", pane, "TOPRIGHT", -280, -28)
    depth:SetHeight(50)
    AH.Paint(depth, 0.07, 0.08, 0.12, 0.92, 0.22, 0.25, 0.32, 0.9)
    local depthSupply = depth:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    depthSupply:SetPoint("TOPLEFT", 8, -6)
    depthSupply:SetText("|cff8b93a3Supply: scan an item to see market depth|r")
    local depthReset = depth:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    depthReset:SetPoint("TOPLEFT", 8, -26)
    depthReset:SetPoint("RIGHT", depth, "RIGHT", -150, 0)
    depthReset:SetJustifyH("LEFT")
    local targetLabel = depth:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    targetLabel:SetPoint("TOPRIGHT", -118, -8)
    targetLabel:SetText("Target")
    local depthTarget = AH.MakeEdit(depth, 100)
    depthTarget:SetPoint("TOPRIGHT", -8, -22)
    depthTarget:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        AH.BuyTab_RefreshDepth()
    end)
    depthTarget:SetScript("OnEditFocusLost", function()
        AH.BuyTab_RefreshDepth()
    end)

    local left = CreateFrame("Frame", nil, pane)
    left:SetPoint("TOPLEFT", 0, -84)
    left:SetPoint("BOTTOMLEFT", 0, 0)
    left:SetPoint("RIGHT", pane, "RIGHT", -280, 0)
    AH.Paint(left, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

    AH.MakeHeader(left, { "Item", "Qty", "Unit", "Buyout", "Seller", "%" }, AH.COL.buyResults.header)
    local resultScroll = CreateFrame("ScrollFrame", "GokoxAHBuyResultScroll", left, "UIPanelScrollFrameTemplate")
    resultScroll:SetPoint("TOPLEFT", 0, -20)
    resultScroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local resultChild = CreateFrame("Frame", nil, resultScroll)
    resultChild:SetSize(640, 1)
    resultScroll:SetScrollChild(resultChild)
    local resultEmpty = resultScroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    resultEmpty:SetPoint("TOPLEFT", 10, -10)
    resultEmpty:SetText("|cff8b93a3Search an item. Results sort by unit buyout.|r")

    local right = CreateFrame("Frame", nil, pane)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 8, 54)
    right:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(right, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

    local listsTitle = right:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    listsTitle:SetPoint("TOPLEFT", 8, -6)
    listsTitle:SetText("|cffe0b45aShopping lists|r")

    local listScroll = CreateFrame("ScrollFrame", "GokoxAHBuyListScroll", right, "UIPanelScrollFrameTemplate")
    listScroll:SetPoint("TOPLEFT", 4, -24)
    listScroll:SetPoint("TOPRIGHT", -22, -24)
    listScroll:SetHeight(90)
    local listChild = CreateFrame("Frame", nil, listScroll)
    listChild:SetSize(230, 1)
    listScroll:SetScrollChild(listChild)

    local newBtn = AH.MakeButton(right, "New", 48)
    newBtn:SetPoint("TOPLEFT", 6, -118)
    newBtn:SetScript("OnClick", function()
        local lists = AH.EnsureShoppingLists()
        lists[#lists + 1] = { name = "List " .. tostring(#lists + 1), items = {} }
        selectedList = #lists
        RefreshLists()
        AH.BuyTab_RefreshItems()
    end)
    local renameBtn = AH.MakeButton(right, "Rename", 64)
    renameBtn:SetPoint("LEFT", newBtn, "RIGHT", 4, 0)
    renameBtn:SetScript("OnClick", function()
        local list = CurrentList()
        local box = AH.ui.buy.renameBox
        if list and box then
            local name = AH.Trim(box:GetText())
            if name ~= "" then
                list.name = name
                RefreshLists()
            end
        end
    end)
    local delBtn = AH.MakeButton(right, "Delete", 56)
    delBtn:SetPoint("LEFT", renameBtn, "RIGHT", 4, 0)
    delBtn:SetScript("OnClick", function()
        local _, idx, lists = CurrentList()
        if lists and idx then
            table.remove(lists, idx)
            selectedList = 1
            RefreshLists()
            AH.BuyTab_RefreshItems()
        end
    end)

    local renameBox = AH.MakeEdit(right, 160)
    renameBox:SetPoint("TOPLEFT", 6, -144)
    local addBox = AH.MakeEdit(right, 160)
    addBox:SetPoint("TOPLEFT", 6, -170)
    local addBtn = AH.MakeButton(right, "Add", 48)
    addBtn:SetPoint("LEFT", addBox, "RIGHT", 4, 0)
    addBtn:SetScript("OnClick", function()
        local list = CurrentList()
        local name = AH.Trim(addBox:GetText())
        if list and name ~= "" then
            list.items[#list.items + 1] = name
            addBox:SetText("")
            AH.BuyTab_RefreshItems()
        end
    end)

    local scanBtn = AH.MakeButton(right, "Scan List", 80)
    scanBtn:SetPoint("TOPLEFT", 6, -196)
    scanBtn:SetScript("OnClick", function()
        local list = CurrentList()
        if not list then return end
        local opt = GokoxAHDB and GokoxAHDB.options or {}
        local now = AH.Now and AH.Now() or 0
        local toScan, skipped = {}, 0
        for _, name in ipairs(list.items) do
            local rec = AH.LookupByName(name)
            if opt.skipFresh ~= false and rec and AH.IsFreshScan and AH.IsFreshScan(rec.lastScanTime, now, opt.freshSec or 300) then
                skipped = skipped + 1
            else
                toScan[#toScan + 1] = name
            end
        end
        if skipped > 0 then
            AH.Print("Skipped " .. skipped .. " fresh shopping-list item(s).")
        end
        if #toScan == 0 then
            AH.BuyTab_RefreshItems()
            AH.Print("Shopping list scan finished.")
            return
        end
        AH.StartQueueScan(toScan, function()
            AH.BuyTab_RefreshItems()
        end, function()
            AH.BuyTab_RefreshItems()
            AH.Print("Shopping list scan finished.")
        end)
    end)
    local impBtn = AH.MakeButton(right, "Import", 64)
    impBtn:SetPoint("LEFT", scanBtn, "RIGHT", 4, 0)
    impBtn:SetScript("OnClick", function() ShowImportPopup(false) end)
    local expBtn = AH.MakeButton(right, "Export", 64)
    expBtn:SetPoint("LEFT", impBtn, "RIGHT", 4, 0)
    expBtn:SetScript("OnClick", function() ShowImportPopup(true) end)

    local itemHead = AH.MakeHeader(right, { "Item", "Min", "%" }, AH.COL.buyItems.header)
    itemHead:SetPoint("TOPLEFT", 0, -222)
    itemHead:SetPoint("TOPRIGHT", 0, -222)

    local itemScroll = CreateFrame("ScrollFrame", "GokoxAHBuyItemScroll", right, "UIPanelScrollFrameTemplate")
    itemScroll:SetPoint("TOPLEFT", 0, -242)
    itemScroll:SetPoint("BOTTOMRIGHT", -22, 4)
    local itemChild = CreateFrame("Frame", nil, itemScroll)
    itemChild:SetSize(230, 1)
    itemScroll:SetScrollChild(itemChild)

    -- Import / export popup
    local pop = CreateFrame("Frame", "GokoxAHImportPopup", UIParent)
    pop:SetSize(420, 280)
    pop:SetPoint("CENTER")
    pop:SetFrameStrata("DIALOG")
    pop:SetToplevel(true)
    pop:EnableMouse(true)
    pop:SetMovable(true)
    pop:RegisterForDrag("LeftButton")
    pop:SetScript("OnDragStart", pop.StartMoving)
    pop:SetScript("OnDragStop", pop.StopMovingOrSizing)
    pop:Hide()
    AH.Paint(pop, 0.05, 0.06, 0.09, 0.96, 0.22, 0.25, 0.32, 0.95)
    local popTitle = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    popTitle:SetPoint("TOPLEFT", 12, -10)
    popTitle:SetText("Import shopping list")
    local hint = pop:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 12, -28)
    hint:SetText("Newline, comma, semicolon, or Auctionator  ^List^\"Item\"")
    local scroll = CreateFrame("ScrollFrame", "GokoxAHImportScroll", pop, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -48)
    scroll:SetPoint("BOTTOMRIGHT", -32, 40)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(GameFontHighlightSmall)
    edit:SetWidth(360)
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", function() pop:Hide() end)
    scroll:SetScrollChild(edit)
    local ok = AH.MakeButton(pop, "OK", 70)
    ok:SetPoint("BOTTOMRIGHT", -12, 10)
    ok:SetScript("OnClick", function()
        if pop.mode == "import" then
            local name, items = AH.ParseShoppingImport(edit:GetText(), "Imported")
            local lists = AH.EnsureShoppingLists()
            lists[#lists + 1] = { name = name, items = items }
            selectedList = #lists
            RefreshLists()
            AH.BuyTab_RefreshItems()
            AH.Print("Imported " .. tostring(#items) .. " items into " .. name)
        end
        pop:Hide()
    end)
    local cancel = AH.MakeButton(pop, "Close", 70)
    cancel:SetPoint("RIGHT", ok, "LEFT", -6, 0)
    cancel:SetScript("OnClick", function() pop:Hide() end)
    pop.title = popTitle
    pop.edit = edit

    AH.ui = AH.ui or {}
    AH.ui.buy = {
        pane = pane,
        searchBox = searchBox,
        depthSupply = depthSupply,
        depthReset = depthReset,
        depthTarget = depthTarget,
        resultChild = resultChild,
        resultEmpty = resultEmpty,
        listChild = listChild,
        itemChild = itemChild,
        listName = renameBox,
        renameBox = renameBox,
        warn = warn,
        importPopup = pop,
        left = left,
        right = right,
    }
    return pane
end

function AH.BuyTab_Prefill(name)
    if AH.ui and AH.ui.buy and name then
        AH.ui.buy.searchBox:SetText(name)
        if AH.IsAuctionHouseOpen() then
            AH.BuyTab_Search(name)
        else
            AH.BuyTab_RefreshDepth()
        end
    end
end

function AH.BuyTab_Refresh()
    if not AH.ui or not AH.ui.buy then return end
    AH.EnsureShoppingLists()
    RefreshResults()
    RefreshLists()
    AH.BuyTab_RefreshItems()
    AH.BuyTab_RefreshDepth()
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
