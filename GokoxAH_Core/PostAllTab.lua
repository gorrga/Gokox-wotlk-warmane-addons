--[[
  Gokox AH v3.1 Post All tab  -  every sellable bag item with a checkbox and its post price.
  "Scan prices" scans the list. Untick an item to keep it. "Post All" posts the ticked items.
  v3.1: sortable column headers, name / Note category / min-max price filters,
  "Tick shown / Untick shown", and a category in the Note column.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local entries = {}
local shown = {}
local rows = {}
local forced = {}     -- itemId -> true (risky price, ticked by you this session)
local liveMins = {}   -- itemId/name -> live unit price from the last list scan
local scanning = false
local posting = false
local RefreshList

local SORT_KEYS = { "item", "qty", "stacks", "unit", "total", "note" }

local function Options()
    AH.InitDB()
    return GokoxAHDB.options
end

local function ViewState()
    local opt = Options()
    if type(opt.postAllView) ~= "table" then opt.postAllView = {} end
    local v = opt.postAllView
    if type(v.sortKey) ~= "string" then v.sortKey = "item" end
    if v.sortDesc == nil then v.sortDesc = false end
    if type(v.name) ~= "string" then v.name = "" end
    if type(v.categories) ~= "table" then
        v.categories = {}   -- ticked Note categories; none ticked means all
        if type(v.category) == "string" and v.category ~= "All" then v.categories[v.category] = true end
        v.category = nil
    end
    if type(v.minGold) ~= "string" then v.minGold = "" end
    if type(v.maxGold) ~= "string" then v.maxGold = "" end
    return v
end

-- Items you keep are saved account-wide, so every character and later scan sees them.
local function Kept()
    AH.InitDB()
    if type(GokoxAHDB.postKeep) ~= "table" then GokoxAHDB.postKeep = {} end
    return GokoxAHDB.postKeep
end

local function Remember(itemId, checked)
    if not itemId then return end
    if checked then
        Kept()[itemId], forced[itemId] = nil, true
    else
        Kept()[itemId], forced[itemId] = true, nil
    end
end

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

local function Status(text)
    local ui = AH.ui and AH.ui.postall
    if ui and ui.status then ui.status:SetText(text or "") end
end

local function MarketFor(item)
    if item.itemId and liveMins[item.itemId] then return liveMins[item.itemId] end
    if item.name and liveMins[item.name] then return liveMins[item.name] end
    local rec = item.itemId and AH.GetItemRecord(item.itemId)
    if rec and rec.currentMin and rec.currentMin > 0 then return rec.currentMin end
    return 0
end

-- Gold text -> copper. Empty or invalid -> nil.
function AH.ParseGoldBox(text)
    text = AH.Trim and AH.Trim(text or "") or tostring(text or "")
    text = string.gsub(text, ",", ".")
    if text == "" then return nil end
    local n = tonumber(text)
    if not n or n < 0 then return nil end
    return math.floor(n * 10000 + 0.5)
end

---------------------------------------------------------------------------
-- Sorting and filtering (pure, tested)
---------------------------------------------------------------------------
local function SortValue(e, key)
    if key == "qty" then return tonumber(e.count) or 0 end
    if key == "stacks" then return (tonumber(e.stacks) or 1) end
    if key == "unit" then return tonumber(e.unitPrice) or 0 end
    if key == "total" then return (tonumber(e.unitPrice) or 0) * (tonumber(e.stack) or 1) * (tonumber(e.stacks) or 1) end
    if key == "note" then return string.lower(e.category or "Other") end
    return string.lower(e.name or "")
end

function AH.SortPostAllEntries(list, key, desc)
    key = key or "item"
    table.sort(list, function(a, b)
        local va, vb = SortValue(a, key), SortValue(b, key)
        if va ~= vb then
            if desc then return va > vb end
            return va < vb
        end
        -- tie-breakers: note sorts by warning after category, then name
        if key == "note" then
            local wa = (a.betterVendored or a.crash) and 1 or 0
            local wb = (b.betterVendored or b.crash) and 1 or 0
            if wa ~= wb then
                if desc then return wa > wb end
                return wa < wb
            end
        end
        local na, nb = string.lower(a.name or ""), string.lower(b.name or "")
        if na ~= nb then return na < nb end
        return (tonumber(a.itemId) or 0) < (tonumber(b.itemId) or 0)
    end)
    return list
end

-- filter: { name = "", categories = { Mats = true }, minCopper = nil, maxCopper = nil }
function AH.PostAllEntryMatches(e, filter)
    filter = filter or {}
    local want = string.lower(AH.Trim and AH.Trim(filter.name or "") or (filter.name or ""))
    if want ~= "" then
        if not string.find(string.lower(e.name or ""), want, 1, true) then return false end
    end
    local cats = filter.categories
    if cats and next(cats) and not cats[e.category or "Other"] then return false end
    local unit = tonumber(e.unitPrice) or 0
    if filter.minCopper and unit < filter.minCopper then return false end
    if filter.maxCopper and unit > filter.maxCopper then return false end
    return true
end

function AH.FilterPostAllEntries(list, filter)
    local out = {}
    for _, e in ipairs(list or {}) do
        if AH.PostAllEntryMatches(e, filter) then out[#out + 1] = e end
    end
    return out
end

-- Post All posts every ticked entry, including ones hidden by the filter.
-- Returns queue, tickedHiddenCount
function AH.PostAllQueue(list, filter)
    local queue, hidden = {}, 0
    for _, e in ipairs(list or {}) do
        if e.checked and (e.buyout or 0) > 0 then
            queue[#queue + 1] = e
            if not AH.PostAllEntryMatches(e, filter) then hidden = hidden + 1 end
        end
    end
    return queue, hidden
end

-- The total includes every selected entry, even those hidden by the filter.
function AH.PostAllSummary(list, filter)
    local selected, hidden = AH.PostAllQueue(list, filter)
    local gross = 0
    for _, e in ipairs(selected) do gross = gross + e.buyout * (tonumber(e.stacks) or 1) end
    return #selected, hidden, gross, math.floor(AH.NetAfterCut(gross))
end

local function CurrentFilter()
    local v = ViewState()
    return {
        name = v.name,
        categories = v.categories,
        minCopper = AH.ParseGoldBox(v.minGold),
        maxCopper = AH.ParseGoldBox(v.maxGold),
    }
end

---------------------------------------------------------------------------
-- Build entries
---------------------------------------------------------------------------
local function MarketFor(item)
    if item.itemId and liveMins[item.itemId] then return liveMins[item.itemId] end
    if item.name and liveMins[item.name] then return liveMins[item.name] end
    local rec = item.itemId and AH.GetItemRecord(item.itemId)
    if rec and rec.currentMin and rec.currentMin > 0 then return rec.currentMin end
    return 0
end

-- items: sellable bag rows. Returns post entries for items that have an AH price.
-- Items with no AH price are left out (never priced from vendor value).
function AH.BuildPostAllList(items, marketFor, options)
    local list = {}
    options = options or {}
    marketFor = marketFor or MarketFor
    for _, item in ipairs(items or {}) do
        local market
        if type(marketFor) == "table" then
            market = marketFor[item.itemId] or marketFor[item.name]
        else
            market = marketFor(item)
        end
        market = tonumber(market) or 0
        if market <= 0 then
            options._skippedUnpriced = (options._skippedUnpriced or 0) + 1
        else
            local rec = item.itemId and AH.GetItemRecord and AH.GetItemRecord(item.itemId)
            local vendor = tonumber(item.vendorPrice) or 0
            local avg = rec and rec.avgPrice
            local guard = AH.ApplySellGuardrails({ { unit = market, count = 1 } }, avg, vendor, market, options)
            if guard and not guard.noPrice and (guard.unit or 0) > 0 then
                local maxStack = tonumber(item.maxStack) or 1
                if maxStack < 1 then maxStack = 1 end
                local count = tonumber(item.count) or 1
                local stack = math.min(count, maxStack)
                if stack < 1 then stack = 1 end
                local stacks = math.max(1, math.floor(count / stack))
                list[#list + 1] = {
                    itemId = item.itemId,
                    name = item.name,
                    link = item.link,
                    texture = item.texture,
                    count = count,
                    marketUnit = market,
                    unitPrice = guard.unit,
                    stack = stack,
                    stacks = stacks,
                    buyout = math.floor(guard.unit * stack + 0.5),
                    betterVendored = guard.betterVendored and true or false,
                    crash = guard.crash and true or false,
                    category = AH.CategorizeItem and AH.CategorizeItem(item) or "Other",
                }
            end
        end
    end
    return list
end

local function Rebuild()
    local items = AH.SellableBagItems()
    entries = AH.BuildPostAllList(items, MarketFor, UndercutOptions())
    for _, e in ipairs(entries) do
        if Kept()[e.itemId] then
            e.checked = false
        elseif forced[e.itemId] then
            e.checked = true
        else
            -- Risky prices start unticked; tick them yourself to post anyway.
            e.checked = not (e.betterVendored or e.crash)
        end
    end
    local v = ViewState()
    AH.SortPostAllEntries(entries, v.sortKey, v.sortDesc)
    shown = AH.FilterPostAllEntries(entries, CurrentFilter())
end

local function UpdateHeaderArrows()
    local ui = AH.ui and AH.ui.postall
    if not ui or not ui.headerButtons then return end
    local v = ViewState()
    for i, btn in ipairs(ui.headerButtons) do
        local label = btn.baseLabel
        if SORT_KEYS[i] == v.sortKey then
            label = label .. (v.sortDesc and " |cffffffffv|r" or " |cffffffff^|r")
        end
        btn.label:SetText("|cffe0b45a" .. label .. "|r")
    end
end

local function UpdateTickShownLabel()
    local ui = AH.ui and AH.ui.postall
    if not ui or not ui.tickShownBtn then return end
    local anyUnticked = false
    for _, e in ipairs(shown) do
        if not e.checked then anyUnticked = true; break end
    end
    ui.tickShownBtn.label:SetText(anyUnticked and "Tick shown" or "Untick shown")
end

RefreshList = function()
    local ui = AH.ui and AH.ui.postall
    if not ui then return end
    Rebuild()
    local parent = ui.child
    local rowH = 25
    local ticked, hidden, gross, net = AH.PostAllSummary(entries, CurrentFilter())
    for i, e in ipairs(shown) do
        local row = rows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.postAll)
            local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            box:SetSize(20, 20)
            box:SetPoint("LEFT", 2, 0)
            row.check = box
            row.iconBorder:ClearAllPoints()
            row.iconBorder:SetPoint("LEFT", 24, 0)
            rows[i] = row
        end
        AH.LayoutRow(row, AH.COL.postAll)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        row.icon:SetTexture(e.texture or (GetItemIcon and GetItemIcon(e.itemId)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.cols[1]:SetText(e.link or e.name or "?")
        row.cols[2]:SetText(tostring(e.count or 0))
        row.cols[3]:SetText(tostring(e.stack or 1) .. " x " .. tostring(e.stacks or 1))
        row.cols[4]:SetText(AH.FormatMoney(e.unitPrice or 0))
        row.cols[5]:SetText(AH.FormatMoney((e.unitPrice or 0) * (e.stack or 1) * (e.stacks or 1)))
        row.cols[6]:SetText(AH.PostAllNoteText(e))
        row.check:SetChecked(e.checked and true or false)
        row.entry = e
        row.check.entry = e
        row.check:SetScript("OnClick", function(self)
            local entry = self.entry
            if not entry then return end
            entry.checked = self:GetChecked() and true or false
            Remember(entry.itemId, entry.checked)
            RefreshList()
        end)
        local function Toggle(self)
            local entry = self.entry
            if not entry or posting then return end
            entry.checked = not entry.checked
            Remember(entry.itemId, entry.checked)
            RefreshList()
        end
        row:SetScript("OnClick", Toggle)
        row:SetScript("OnEnter", function(self)
            if self.entry and self.entry.link and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.entry.link)
                GameTooltip:AddLine("Untick to keep this item", 0.6, 0.8, 0.7)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #shown + 1, #rows do rows[i]:Hide() end
    parent:SetHeight(math.max(#shown * rowH, 1))
    if ui.empty then
        if #shown == 0 then
            ui.empty:SetText(#entries == 0 and "|cff8b93a3No priced sellable items yet. Click Scan prices.|r" or "|cff8b93a3No items match the filter.|r")
            ui.empty:Show()
        else
            ui.empty:Hide()
        end
    end
    if ui.count then
        local txt = ticked .. " selected / " .. #entries .. " priced"
        if hidden > 0 then txt = txt .. " (" .. hidden .. " hidden)" end
        ui.count:SetText(txt .. "\nIf sold: " .. AH.FormatMoney(net) .. " after cut")
    end
    UpdateHeaderArrows()
    UpdateTickShownLabel()
end

function AH.PostAllTab_ToggleShown()
    if posting then return end
    Rebuild()
    local anyUnticked = false
    for _, e in ipairs(shown) do
        if not e.checked then anyUnticked = true; break end
    end
    for _, e in ipairs(shown) do
        e.checked = anyUnticked
        Remember(e.itemId, anyUnticked)
    end
    RefreshList()
end

-- exceptShown = false: tick only what the filter shows, untick the rest.
-- exceptShown = true:  tick everything the filter hides, untick what it shows.
function AH.PostAllTab_SelectAll(exceptShown)
    if posting then return end
    Rebuild()
    local filter = CurrentFilter()
    if #shown == #entries and exceptShown then
        Status("Set a filter first, then use All but shown.")
        return
    end
    for _, e in ipairs(entries) do
        local tick = AH.PostAllEntryMatches(e, filter) ~= exceptShown
        Remember(e.itemId, tick)
    end
    RefreshList()
end

function AH.PostAllTab_Scan()
    if scanning or posting then return end
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to scan prices.")
        return
    end
    if AH.IsScanning() then
        AH.Print("A scan is already running.")
        return
    end
    local items = AH.SellableBagItems()
    local names, seen = {}, {}
    for _, item in ipairs(items) do
        if item.name and not seen[item.name] then
            seen[item.name] = true
            names[#names + 1] = item.name
        end
    end
    if #names == 0 then
        Status("No sellable items in your bags.")
        RefreshList()
        return
    end
    scanning = true
    liveMins = {}
    Status("|cff8ec4eaScanning prices for " .. #names .. " items...|r")
    local started = AH.StartQueueScan(names, function(name, auctions)
        local best
        for _, a in ipairs(auctions or {}) do
            local unit = tonumber(a.unit) or 0
            if unit > 0 and (not best or unit < best) then best = unit end
        end
        if best then
            liveMins[name] = best
            for _, item in ipairs(items) do
                if item.name == name then liveMins[item.itemId] = best end
            end
        end
    end, function(ok)
        scanning = false
        RefreshList()
        if ok then
            Status("Price scan finished. " .. #entries .. " items have an AH price.")
        else
            Status("Price scan stopped.")
        end
    end)
    if not started then
        scanning = false
        Status("")
    end
end

local queue = {}
local StepPost

StepPost = function()
    if not posting then return end
    local ui = AH.ui and AH.ui.postall
    if not AH.IsAuctionHouseOpen() then
        posting = false
        AH.Print("Auction House closed. Post All stopped.")
        return
    end
    local entry = table.remove(queue, 1)
    if not entry then
        posting = false
        Status("Post All finished.")
        AH.Print("Post All finished.")
        if GetOwnerAuctionItems then GetOwnerAuctionItems() end
        RefreshList()
        return
    end
    local duration = Options().duration or 2
    if AH.PostBagItem(entry.itemId, entry.stack, entry.stacks, entry.buyout, duration) then
        AH.Print("Posted " .. (entry.link or entry.name or "item") .. " x" .. tostring(entry.stack * entry.stacks) .. " @ " .. AH.FormatMoney(entry.unitPrice or 0) .. " each")
    else
        AH.Print("Could not find " .. (entry.name or "item") .. " in your bags.")
    end
    Status("Posting... " .. #queue .. " left")
    local waiter = ui and ui.waiter
    if waiter then
        local elapsed = 0
        waiter:SetScript("OnUpdate", function(self, e)
            elapsed = elapsed + e
            if elapsed >= 0.6 then
                self:SetScript("OnUpdate", nil)
                StepPost()
            end
        end)
    end
end

function AH.PostAllTab_Post()
    if posting or scanning then return end
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to post.")
        return
    end
    Rebuild()
    local hidden
    queue, hidden = AH.PostAllQueue(entries, CurrentFilter())
    if #queue == 0 then
        AH.Print("No ticked items to post. Use Scan prices first.")
        return
    end
    local msg = "Posting " .. #queue .. " ticked"
    if hidden > 0 then msg = msg .. " (" .. hidden .. " hidden by filter)" end
    Status(msg .. "...")
    AH.Print(msg .. ".")
    posting = true
    StepPost()
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
local function MakeSortHeader(list, labels, xs, layout, onClick)
    local header = CreateFrame("Frame", nil, list)
    header:SetHeight(22)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    AH.Paint(header, 0.11, 0.12, 0.16, 0.96, 0.22, 0.25, 0.32, 0.7)
    local buttons = {}
    for i, text in ipairs(labels) do
        local b = CreateFrame("Button", nil, header)
        local x = xs[i] or 8
        local nextX = xs[i + 1]
        b:SetPoint("TOPLEFT", x - 2, 0)
        b:SetHeight(22)
        if nextX then
            b:SetWidth(math.max(10, nextX - x - 4))
        else
            b:SetPoint("RIGHT", header, "RIGHT", -2, 0)
        end
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 2, 0)
        fs:SetJustifyH("LEFT")
        fs:SetText("|cffe0b45a" .. text .. "|r")
        b.label = fs
        b.baseLabel = text
        b.index = i
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetTexture(0.22, 0.55, 0.48, 0.16)
        b:SetScript("OnClick", function(self) onClick(self.index) end)
        buttons[i] = b
        if nextX then
            local rail = header:CreateTexture(nil, "ARTWORK")
            rail:SetWidth(1)
            rail:SetPoint("TOP", header, "TOPLEFT", nextX - 6, 0)
            rail:SetPoint("BOTTOM", header, "BOTTOMLEFT", nextX - 6, 0)
            rail:SetTexture(0.85, 0.72, 0.38, 0.45)
        end
    end
    header.buttons = buttons
    return header
end
AH.MakeSortHeader = MakeSortHeader

local function OnHeaderClick(index)
    local v = ViewState()
    local key = SORT_KEYS[index]
    if not key then return end
    if v.sortKey == key then
        v.sortDesc = not v.sortDesc
    else
        v.sortKey = key
        v.sortDesc = false
    end
    RefreshList()
end

function AH.PostAllTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()
    local v = ViewState()

    local scanBtn = AH.MakeButton(pane, "Scan prices", 100)
    scanBtn:SetPoint("TOPLEFT", 0, 0)
    scanBtn:SetScript("OnClick", function() AH.PostAllTab_Scan() end)
    local postBtn = AH.MakeButton(pane, "POST ALL", 100)
    postBtn:SetPoint("LEFT", scanBtn, "RIGHT", 8, 0)
    AH.Paint(postBtn, 0.10, 0.24, 0.19, 1, 0.30, 0.68, 0.48, 1)
    postBtn:SetScript("OnClick", function() AH.PostAllTab_Post() end)
    local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("LEFT", postBtn, "RIGHT", 10, 0)
    status:SetJustifyH("LEFT")
    local onlyBtn = AH.MakeButton(pane, "Only shown", 90)
    onlyBtn:SetPoint("LEFT", postBtn, "RIGHT", 16, 0)
    onlyBtn:SetScript("OnClick", function() AH.PostAllTab_SelectAll(false) end)
    local exceptBtn = AH.MakeButton(pane, "All but shown", 100)
    exceptBtn:SetPoint("LEFT", onlyBtn, "RIGHT", 6, 0)
    exceptBtn:SetScript("OnClick", function() AH.PostAllTab_SelectAll(true) end)
    status:ClearAllPoints()
    status:SetPoint("LEFT", exceptBtn, "RIGHT", 10, 0)
    status:SetPoint("RIGHT", pane, "RIGHT", -240, 0)
    status:SetText("|cff8b93a3Scan prices, review the list, untick items to keep, then Post All.|r")
    local count = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    count:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    count:SetPoint("TOP", scanBtn, "TOP", 0, -1)
    count:SetWidth(232)
    count:SetJustifyH("RIGHT")
    count:SetText("")

    -- Filter row
    local filter = CreateFrame("Frame", nil, pane)
    filter:SetPoint("TOPLEFT", 0, -31)
    filter:SetPoint("TOPRIGHT", 0, -31)
    filter:SetHeight(22)

    local function SmallLabel(text, anchorTo, x)
        local fs = filter:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        if anchorTo then
            fs:SetPoint("LEFT", anchorTo, "RIGHT", x or 8, 0)
        else
            fs:SetPoint("LEFT", filter, "LEFT", x or 0, 0)
        end
        fs:SetText(text)
        return fs
    end

    local nameLabel = SmallLabel("Name", nil, 0)
    local nameBox = AH.MakeEdit(filter, 150)
    nameBox:SetPoint("LEFT", nameLabel, "RIGHT", 4, 0)
    nameBox:SetText(v.name)
    nameBox:SetScript("OnTextChanged", function(self)
        ViewState().name = self:GetText() or ""
        RefreshList()
    end)
    nameBox:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)

    local function CategoryText()
        local picked = {}
        for _, c in ipairs(AH.POSTALL_CATEGORIES or {}) do
            if ViewState().categories[c] then picked[#picked + 1] = c end
        end
        if #picked == 0 then return "All  v" end
        if #picked == 1 then return picked[1] .. "  v" end
        return #picked .. " types  v"
    end

    local noteLabel = SmallLabel("Note", nameBox, 10)
    local catBtn = AH.MakeButton(filter, CategoryText(), 170)
    catBtn:SetPoint("LEFT", noteLabel, "RIGHT", 4, 0)

    local minLabel = SmallLabel("Min g", catBtn, 10)
    local minBox = AH.MakeEdit(filter, 56)
    minBox:SetPoint("LEFT", minLabel, "RIGHT", 4, 0)
    minBox:SetText(v.minGold)
    local maxLabel = SmallLabel("Max g", minBox, 8)
    local maxBox = AH.MakeEdit(filter, 56)
    maxBox:SetPoint("LEFT", maxLabel, "RIGHT", 4, 0)
    maxBox:SetText(v.maxGold)
    minBox:SetScript("OnTextChanged", function(self) ViewState().minGold = self:GetText() or ""; RefreshList() end)
    maxBox:SetScript("OnTextChanged", function(self) ViewState().maxGold = self:GetText() or ""; RefreshList() end)

    local tickShownBtn = AH.MakeButton(filter, "Tick shown", 100)
    tickShownBtn:SetPoint("LEFT", maxBox, "RIGHT", 10, 0)
    tickShownBtn:SetScript("OnClick", function() AH.PostAllTab_ToggleShown() end)

    local clearBtn = AH.MakeButton(filter, "Clear", 56)
    clearBtn:SetPoint("LEFT", tickShownBtn, "RIGHT", 6, 0)
    clearBtn:SetScript("OnClick", function()
        local vs = ViewState()
        vs.name, vs.categories, vs.minGold, vs.maxGold = "", {}, "", ""
        nameBox:SetText("")
        minBox:SetText("")
        maxBox:SetText("")
        catBtn.label:SetText(CategoryText())
        if AH.ui.postall.drop then AH.ui.postall.drop:Hide() end
        RefreshList()
    end)

    -- Category dropdown list
    local cats = { "All" }
    for _, c in ipairs(AH.POSTALL_CATEGORIES or {}) do cats[#cats + 1] = c end
    local drop = CreateFrame("Frame", nil, pane)
    drop:SetPoint("TOPLEFT", catBtn, "BOTTOMLEFT", 0, -2)
    drop:SetSize(170, #cats * 18 + 4)
    drop:SetFrameStrata("DIALOG")
    drop:SetFrameLevel((pane:GetFrameLevel() or 1) + 30)
    AH.Paint(drop, 0.05, 0.06, 0.09, 0.98, 0.28, 0.32, 0.42, 1)
    drop:EnableMouse(true)
    drop:Hide()
    local boxes = {}
    local function SyncBoxes()
        local picked = ViewState().categories
        for i, c in ipairs(cats) do
            local on = picked[c]
            if c == "All" then on = not next(picked) end
            boxes[i]:SetText(on and "|cff3ddc6a[x]|r " .. c or "|cff8b93a3[  ]|r " .. c)
        end
        catBtn.label:SetText(CategoryText())
    end
    for i, c in ipairs(cats) do
        local b = CreateFrame("Button", nil, drop)
        b:SetPoint("TOPLEFT", 2, -2 - (i - 1) * 18)
        b:SetPoint("TOPRIGHT", -2, -2 - (i - 1) * 18)
        b:SetHeight(18)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 6, 0)
        boxes[i] = fs
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetTexture(0.22, 0.55, 0.48, 0.2)
        b:SetScript("OnClick", function()
            local vs = ViewState()
            if c == "All" then
                vs.categories = {}
            else
                vs.categories[c] = (not vs.categories[c]) or nil
            end
            SyncBoxes()
            RefreshList()
        end)
    end
    SyncBoxes()
    catBtn:SetScript("OnClick", function()
        if drop:IsShown() then drop:Hide() else SyncBoxes(); drop:Show() end
    end)

    local list = CreateFrame("Frame", nil, pane)
    list:SetPoint("TOPLEFT", 0, -59)
    list:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(list, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)
    local header = MakeSortHeader(list, { "Item", "Qty", "Stacks", "Price per item", "Total", "Note" }, AH.COL.postAll.header, AH.COL.postAll, OnHeaderClick)
    local scroll = CreateFrame("ScrollFrame", "GokoxAHPostAllScroll", list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -22)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(900, 1)
    scroll:SetScrollChild(child)
    local empty = scroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetText("|cff8b93a3No priced sellable items yet. Click Scan prices.|r")

    local waiter = CreateFrame("Frame", nil, pane)

    AH.ui = AH.ui or {}
    AH.ui.postall = {
        pane = pane,
        child = child,
        empty = empty,
        status = status,
        count = count,
        waiter = waiter,
        headerButtons = header.buttons,
        tickShownBtn = tickShownBtn,
        drop = drop,
    }
    return pane
end

function AH.PostAllTab_Refresh()
    if not AH.ui or not AH.ui.postall then return end
    if posting then return end
    RefreshList()
end

function AH.PostAllTab_Show()
    if AH.ui and AH.ui.postall then
        AH.ui.postall.pane:Show()
        AH.PostAllTab_Refresh()
    end
end

function AH.PostAllTab_Hide()
    if AH.ui and AH.ui.postall then AH.ui.postall.pane:Hide() end
end
