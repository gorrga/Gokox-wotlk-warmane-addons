-- Smart Craft Profit: targeted market scan of a curated shortlist by default.
-- Optional Deep scan is getAll-only; no character requirements or crafting.
GokoxAH = GokoxAH or {}
local AH = GokoxAH
local rows, entries, filtered = {}, {}, {}
local selected
local profitableOnly = false
local running, drawing = false, false
local mode = "smart"
local ROW_H = 25
local STALE = 24 * 60 * 60
-- Seven compact proportional columns within a resizable Excel-like pane.
local BASE_X = {28, 205, 325, 421, 516, 611, 688}
local BASE_WIDTH = {172, 115, 91, 90, 90, 73, 85}
local HEADERS = {"Item", "Prof / skill", "Mat cost", "Resale", "Net profit", "Margin", "Quotes"}
local LAYOUT = {header={},row={},widths={}}
local Build, Filter, Draw
local function Status(message)
    local ui = AH.ui and AH.ui.craft
    if ui then ui.status:SetText(message or "") end
end

local function Age(now, stamp)
    stamp = tonumber(stamp)
    if not stamp or stamp <= 0 then return nil end
    return math.max(0, now - stamp)
end

-- Save only catalog prices from the just-completed FULL scan. An omitted
-- entry remains absent even when an older per-item cache has a price for it.
-- This runs once per successful full scan, including an empty market result.
local catalogIds, catalogRef
local function CatalogIds()
    local source = AH.CRAFT_CATALOG or {}
    if catalogRef ~= source then
        catalogRef, catalogIds = source, {}
        for _, recipe in ipairs(source) do
            if tonumber(recipe.id) then catalogIds[tonumber(recipe.id)] = true end
            for _, material in ipairs(recipe.reagents or {}) do
                if tonumber(material.id) then catalogIds[tonumber(material.id)] = true end
            end
        end
    end
    return catalogIds
end

function AH.CraftMarketCommit(scanMap, stamp)
    local realm = AH.GetRealmDB()
    local prices, n = {}, 0
    local ids = CatalogIds()
    for rawId, rec in pairs(scanMap or {}) do
        local id = tonumber(rawId)
        local price = rec and tonumber(rec.currentMin)
        if id and ids[id] and price and price > 0 then
            prices[tostring(id)] = { price = price, name = rec.name, numAuctions = rec.numAuctions, available = rec.available }
            n = n + 1
        end
    end
    realm.craftMarket = { time = tonumber(stamp) or AH.Now(), prices = prices, count = n }
    return n
end

-- Market snapshot cannot be backfilled by later targeted or older AH scans.
-- A genuinely observed NPC price can replace a material cost (never output
-- resale); prefer a fresh AH quote over an old NPC quote if both available.
local function Snapshot(realm, marketMode)
    if marketMode == "smart" then return realm.craftSmart end
    return realm.craftMarket
end

function AH.CraftPrice(itemId, realm, allowVendor, now, marketMode, required)
    local id = tonumber(itemId)
    if not id or not realm then return nil, nil, nil, "Unknown item" end
    local snapshot = Snapshot(realm, marketMode)
    local prices = snapshot and snapshot.prices or {}
    local rec = prices[tostring(id)] or prices[id]
    local price = rec and tonumber(rec.price)
    local stamp = rec and tonumber(rec.stamp) or (snapshot and tonumber(snapshot.time))
    local why = snapshot and (rec and "No buyout seen" or (marketMode=="smart" and "Not searched" or "No buyout seen")) or "Scan first"
    if rec and rec.cached and not price then why = why .. " (cached)" end
    if price and price <= 0 then price = nil end
    local weighted
    local count=tonumber(required)
    if allowVendor and price and count and count>0 and rec and tonumber(rec.available) then
        if rec.available<count then
            price=nil
            why="Only "..rec.available.." available on AH"
        elseif marketMode=="smart" then
            weighted=AH.SmartCraftMaterialCost(rec,count)
            if not weighted then price=nil;why="Not enough price depth" end
        end
    end
    local vendors = realm.craftVendorPrices or {}
    local vendor = allowVendor and (vendors[tostring(id)] or vendors[id])
    local vPrice = vendor and tonumber(vendor.price)
    now = tonumber(now) or AH.Now()
    local vendorAge = vendor and Age(now, vendor.time)
    local marketAge = Age(now, stamp)
    local vendorFresh = vendorAge and vendorAge <= STALE
    local marketFresh = marketAge and marketAge <= STALE
    local comparable=price and (weighted and count and weighted/count or price)
    if vPrice and vPrice > 0 and (not comparable or (vPrice < comparable and (vendorFresh or not marketFresh))) then
        return vPrice, tonumber(vendor.time), "NPC",nil,rec
    end
    if price then return price, stamp, rec and rec.cached and "AH cache" or "AH",nil,rec,weighted end
    local estimate = allowVendor and AH.CRAFT_VENDOR_ESTIMATES and tonumber(AH.CRAFT_VENDOR_ESTIMATES[id])
    if estimate and estimate > 0 then return estimate, nil, "NPC est.",nil,rec end
    return nil,nil,nil,why,rec
end

-- Cost and estimated return for one craft using the minimum yield and 5% cut.
-- Unknown product yield or required materials never imply a free input/output.
function AH.EvaluateCraftRecipe(recipe, realm, now, marketMode)
    now = tonumber(now) or AH.Now()
    local r = { recipe = recipe, inputs = {}, missing = {}, oldest = nil, stale = false }
    local total = 0
    local complete = type(recipe.reagents) == "table" and #recipe.reagents > 0 and not recipe.incomplete
    local minMade = tonumber(recipe.minMade)
    local function Track(stamp)
        local age = Age(now, stamp)
        if not age then r.stale, r.ageUnknown = true, true
        else
            if not r.oldest or stamp < r.oldest then r.oldest = stamp end
            if age > STALE then r.stale = true end
        end
    end
    for _, material in ipairs(recipe.reagents or {}) do
        local count = tonumber(material.count)
        local price, stamp, source, why, quote, weighted = AH.CraftPrice(material.id, realm, true, now, marketMode, count)
        local line = { material = material, price = price, stamp = stamp, source = source, why = why, quote=quote }
        if price and count and count > 0 then
            line.total = weighted or math.ceil(price * count - 0.0000001)
            if source=="AH cache" then r.cached=true end
            if (source=="AH" or source=="AH cache") and quote and tonumber(quote.available) then
                local maxCrafts=math.floor(quote.available/count)
                r.maxAHCrafts=r.maxAHCrafts and math.min(r.maxAHCrafts,maxCrafts) or maxCrafts
            end
            total = total + line.total
            Track(stamp)
            if source == "NPC" then r.vendor = true end
            if source == "NPC est." then r.vendorEstimate = true end
        else
            complete = false
            r.missing[#r.missing + 1] = material.name or ("Item #" .. tostring(material.id or "?"))
        end
        r.inputs[#r.inputs + 1] = line
    end
    if complete then r.cost = total end
    r.unit, r.outputStamp, r.outputSource, r.outputWhy, r.outputQuote = AH.CraftPrice(recipe.id, realm, false, now, marketMode)
    if r.outputSource=="AH cache" then r.cached=true end
    if r.unit and minMade and minMade > 0 then
        Track(r.outputStamp)
        r.gross = math.floor(r.unit * minMade + 0.0000001)
        r.net = math.floor(AH.NetAfterCut(r.gross) + 0.0000001)
    else
        r.missing[#r.missing + 1] = recipe.output or recipe.name or ("Item #" .. tostring(recipe.id or "?"))
    end
    if r.net and r.cost and minMade and minMade > 0 then
        r.profit = r.net - r.cost
        if r.gross>0 then r.margin=r.profit / r.gross * 100 end
        if r.cost > 0 then r.roi = r.profit / r.cost * 100 end
    end
    return r
end

local function Money(n)
    if n == nil then return "|cff8b93a3--|r" end
    return AH.FormatMoney(n)
end

local function Profit(n, stale)
    if n == nil then return "|cff8b93a3--|r" end
    local c = stale and "ffe0b45a" or (n > 0 and "ff3ddc6a" or n < 0 and "ffff5555" or "ff8b93a3")
    local amount = AH.FormatMoney(math.abs(n)):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return "|c" .. c .. (n < 0 and "-" or n > 0 and "+" or "") .. amount .. "|r"
end

local function Margin(n,stale)
    if n==nil then return "|cff8b93a3--|r" end
    local c=stale and "ffe0b45a" or (n>0 and "ff3ddc6a" or n<0 and "ffff5555" or "ff8b93a3")
    return "|c"..c..string.format("%.1f%%",n).."|r"
end
local function PriceAge(r)
    if r.profit == nil then
        return r.noMarket and "|cff8b93a3No scan|r" or "|cff8b93a3Missing|r"
    end
    if r.vendorEstimate then return "|cffe0b45aNPC est.|r" end
    if r.ageUnknown then return "|cffe0b45aUnknown|r" end
    if r.cached then return "|cffe0b45aCached|r" end
    if r.oldest then return (r.stale and "|cffe0b45a" or "|cff8b93a3") .. AH.FormatAge(r.oldest) .. "|r" end
    return "|cffe0b45aUnknown|r"
end

local function Rank(r)
    if r.profit ~= nil and r.profit > 0 then return r.stale and 2 or 1 end
    if r.profit ~= nil then return r.stale and 4 or 3 end
    return 5
end

local function ItemName(realm, id, fallback)
    local snapshot=Snapshot(realm,mode)
    local prices = snapshot and snapshot.prices or {}
    local p = prices[tostring(id)] or prices[id]
    if p and p.name and p.name ~= "" then return p.name end
    if fallback and fallback ~= "" then return fallback end
    -- No item-cache requests for thousands of unseen catalog entries.
    return "Item #" .. tostring(id or "?")
end

local function ProfessionText(recipe)
    local required = tonumber(recipe.skillRequired)
    return (recipe.profession or "Unknown") .. " " .. (required and required > 0 and tostring(required) or "?")
end

Build = function()
    entries = {}
    local realm, now = AH.GetRealmDB(), AH.Now()
    local source = mode=="smart" and AH.SmartCraftRecipes() or (AH.CRAFT_CATALOG or {})
    for i, recipe in ipairs(source) do
        if type(recipe) == "table" and tonumber(recipe.id) then
            local r = AH.EvaluateCraftRecipe(recipe, realm, now,mode)
            r.uid = recipe.spellId or i
            r.noMarket = not Snapshot(realm,mode)
            r.label = ItemName(realm, recipe.id, recipe.output or recipe.name)
            r.profession = ProfessionText(recipe)
            r.search = string.lower(table.concat({r.label, recipe.name or "", r.profession, tostring(recipe.id), tostring(recipe.spellId or "")}, " "))
            entries[#entries + 1] = r
        end
    end
    table.sort(entries, function(a, b)
        local ra, rb = Rank(a), Rank(b)
        if ra ~= rb then return ra < rb end
        if (a.profit or 0) ~= (b.profit or 0) then return (a.profit or 0) > (b.profit or 0) end
        if a.label ~= b.label then return a.label < b.label end
        return a.uid < b.uid
    end)
end

local function Tooltip(row, r)
    if not GameTooltip or not r then return end
    local recipe, realm = r.recipe, AH.GetRealmDB()
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    -- SetHyperlink only for visible row hovered by the user.
    if tonumber(recipe.id) and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink("item:" .. recipe.id .. ":0:0:0:0:0:0:0") end
    GameTooltip:AddLine(r.label, 0.88, 0.76, 0.42)
    if recipe.name and recipe.name ~= r.label then GameTooltip:AddLine(recipe.name, 0.75, 0.81, 0.88) end
    GameTooltip:AddLine("Profession / required skill: " .. r.profession, 0.66, 0.73, 0.8, true)
    if recipe.minMade then
        local yield = tostring(recipe.minMade)
        if recipe.maxMade and recipe.maxMade > recipe.minMade then yield = yield .. "-" .. tostring(recipe.maxMade) .. " (min used)" end
        GameTooltip:AddLine("Yield per craft: " .. yield, 0.8, 0.85, 0.9)
    end
    if tonumber(recipe.cooldown) and recipe.cooldown > 0 then
        GameTooltip:AddLine(string.format("Catalog cooldown: %.1f h", recipe.cooldown / 3600), 0.95, 0.74, 0.35)
    end
    GameTooltip:AddLine("Materials (full cost):", 0.88, 0.76, 0.42)
    for _, line in ipairs(r.inputs) do
        local m = line.material
        local name = tostring(m.count or "?") .. "x " .. ItemName(realm, m.id, m.name)
        if line.total then
            GameTooltip:AddDoubleLine(name .. " (" .. line.source .. ")", Money(line.total), 0.8, 0.84, 0.88)
            if (line.source=="AH" or line.source=="AH cache") and line.quote and line.quote.available then
                GameTooltip:AddLine(tostring(line.quote.available).." units / "..tostring(line.quote.numAuctions or "?").." auctions, "..AH.FormatAge(line.stamp),0.64,0.70,0.76)
            end
        else
            GameTooltip:AddDoubleLine(name, line.why or "Missing price", 0.8, 0.84, 0.88, 1, 0.72, 0.35)
        end
    end
    if r.unit then GameTooltip:AddDoubleLine("AH unit resale ("..(r.outputSource or "?")..")", Money(r.unit)) end
    if r.outputQuote and r.outputQuote.available then
        GameTooltip:AddLine(tostring(r.outputQuote.available).." output units / "..tostring(r.outputQuote.numAuctions or "?").." auctions; "..AH.FormatAge(r.outputStamp),0.64,0.70,0.76,true)
    end
    if r.maxAHCrafts then GameTooltip:AddLine("Listed AH materials allow up to "..r.maxAHCrafts.." crafts (at varying prices).",0.64,0.70,0.76,true) end
    if r.cost then GameTooltip:AddDoubleLine("Total material cost", Money(r.cost)) end
    if r.gross then GameTooltip:AddDoubleLine("Gross if minimum yield sold", Money(r.gross)) end
    if r.net then GameTooltip:AddDoubleLine("Net after 5% AH cut", Money(r.net)) end
    if r.profit ~= nil then
        GameTooltip:AddDoubleLine("Estimated profit / craft", Profit(r.profit, r.stale))
        if r.margin then GameTooltip:AddLine(string.format("Profit margin: %.1f%% of gross sale revenue",r.margin),0.78,0.83,0.87) end
        if r.roi then GameTooltip:AddLine(string.format("ROI: %.1f%% of material cost", r.roi), 0.78, 0.83, 0.87) end
    end
    GameTooltip:AddLine(mode=="smart" and "Smart: cheapest listed material units for one craft; lowest listed resale, minimum yield, 5% cut. Whole-stack purchases may cost more; no deposit or unsold-risk allowance." or
        "Deep: lowest per-unit buyouts, minimum yield, 5% AH cut. Whole-stack purchases, deposits and unsold risk are not included.",0.64,0.70,0.76,true)
    if r.cached then GameTooltip:AddLine("Includes exact item quotes reused from the last 10 minutes at scan time.",0.95,0.74,0.35,true) end
    GameTooltip:AddLine("Catalog recipe; confirm recipe learned and other unlock requirements before crafting.", 0.64, 0.70, 0.76, true)
    if r.vendor then GameTooltip:AddLine("NPC prices were observed at merchants; confirm stock and price.", 0.95, 0.74, 0.35, true) end
    if r.vendorEstimate then GameTooltip:AddLine("NPC est. uses reference WotLK vendor cost, not observed Warmane price. Confirm it before crafting.", 0.95, 0.74, 0.35, true) end
    if r.stale then GameTooltip:AddLine("Stale/unknown price age: scan market again.", 0.95, 0.74, 0.35, true) end
    if r.profit == nil then GameTooltip:AddLine("Profit unavailable until all required prices and yield are known.", 0.95, 0.74, 0.35, true) end
    GameTooltip:Show()
end

local function AdaptColumns(ui)
    local w=math.max(1,ui.list:GetWidth()-22)
    local scale=w/778
    for i=1,#HEADERS do
        local x=math.floor(BASE_X[i]*scale)
        LAYOUT.header[i],LAYOUT.row[i],LAYOUT.widths[i]=x,x,math.max(1,math.floor(BASE_WIDTH[i]*scale))
        ui.header.fonts[i]:ClearAllPoints()
        ui.header.fonts[i]:SetPoint("LEFT",x,0)
        ui.header.fonts[i]:SetWidth(LAYOUT.widths[i])
    end
end

Draw = function()
    local ui = AH.ui and AH.ui.craft
    if not ui or drawing then return end
    drawing = true
    AdaptColumns(ui)
    local visible = math.max(1, math.floor((ui.list:GetHeight() - 21) / ROW_H))
    visible = math.min(visible, 40)
    local maxOffset = math.max(0, #filtered - visible)
    ui.scroll:SetMinMaxValues(0, maxOffset)
    ui.scroll:SetValueStep(1)
    local offset = math.floor(ui.scroll:GetValue() or 0)
    if offset > maxOffset then offset = maxOffset; ui.scroll:SetValue(offset) end
    if maxOffset <= 0 then ui.scroll:Hide() else ui.scroll:Show() end
    for i = 1, visible do
        if not rows[i] then
            local row = AH.MakeRow(ui.list, ROW_H, LAYOUT)
            row:SetPoint("TOPLEFT", 0, -21 - (i - 1) * ROW_H)
            row:SetPoint("TOPRIGHT", -22, -21 - (i - 1) * ROW_H)
            row:SetScript("OnClick", function(self) if self.entry then selected = self.entry.uid; Draw() end end)
            row:SetScript("OnEnter", function(self) Tooltip(self, self.entry) end)
            row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            rows[i] = row
        end
        local row = rows[i]
        AH.LayoutRow(row,LAYOUT)
        local r = filtered[offset + i]
        row.entry = r
        if not r then row:Hide()
        else
            local recipe = r.recipe
            local yield = (tonumber(recipe.minMade) or 0) > 1 and (" x" .. recipe.minMade) or ""
            row.cols[1]:SetText(r.label .. yield)
            row.cols[2]:SetText(r.profession)
            row.cols[3]:SetText(Money(r.cost))
            row.cols[4]:SetText(Money(r.gross))
            row.cols[5]:SetText(Profit(r.profit, r.stale))
            row.cols[6]:SetText(Margin(r.margin,r.stale))
            row.cols[7]:SetText(PriceAge(r))
            -- Avoid requesting every catalog item from the client.
            local icon = (r.unit and GetItemIcon and GetItemIcon(recipe.id))
            row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            AH.PaintRow(row, offset + i, selected == r.uid)
            row:Show()
        end
    end
    for i = visible + 1, #rows do rows[i]:Hide() end
    if #filtered == 0 then ui.empty:Show() else ui.empty:Hide() end
    if running=="smart" then ui.scan.label:SetText("Stop Smart");ui.scan:Enable();ui.deep:Disable()
    elseif running=="deep" then ui.deep.label:SetText("Stop Deep");ui.deep:Enable();ui.scan:Disable()
    else ui.scan.label:SetText("Smart Scan");ui.deep.label:SetText("Deep Scan");ui.scan:Enable();ui.deep:Enable() end
    drawing = false
end

Filter = function(resetScroll)
    local ui = AH.ui and AH.ui.craft
    if not ui then return end
    local query = string.lower(AH.Trim(ui.search:GetText() or ""))
    filtered = {}
    for _, r in ipairs(entries) do
        if ((not profitableOnly) or (r.profit and r.profit > 0))
            and (query == "" or string.find(r.search, query, 1, true)) then
            filtered[#filtered + 1] = r
        end
    end
    local found = false
    for _, r in ipairs(filtered) do if r.uid == selected then found = true; break end end
    if not found then selected = nil end
    if resetScroll then ui.scroll:SetValue(0) end
    ui.empty:SetText(#entries == 0 and "|cffffb86bCraft catalog not loaded. Install both folders again.|r"
        or "|cff8b93a3No matching recipes. Clear search or show all.|r")
    if not running then
        local fresh, estimates = 0, 0
        for _, r in ipairs(entries) do
            if r.profit and r.profit > 0 then
                if r.stale then estimates = estimates + 1 else fresh = fresh + 1 end
            end
        end
        local realm = AH.GetRealmDB()
        local snapshot=Snapshot(realm,mode)
        local stamp=snapshot and snapshot.time
        local searches=mode=="smart" and snapshot and (" | "..(snapshot.queries or 0).." searches, "..(snapshot.reused or 0).." cached IDs") or ""
        Status((mode=="smart" and "Smart" or "Deep")..": "..#filtered.." / "..#entries.." recipes | "..fresh.." profitable, "..estimates.." est./stale | "..(stamp and AH.FormatAge(stamp) or "not scanned")..searches)
    end
    Draw()
end

function AH.CraftTab_Refresh()
    if not (AH.ui and AH.ui.craft) then return end
    Build()
    Filter(false)
end

local function Ready()
    if not AH.IsAuctionHouseOpen or not AH.IsAuctionHouseOpen() then
        Status("Open the Auction House to scan crafting prices.")
        return false
    end
    if AH.IsScanning and AH.IsScanning() then
        Status("Wait for or stop the current AH scan.")
        return false
    end
    return true
end

function AH.CraftTab_ScanSmart()
    if running=="smart" then AH.StopSmartCraftScan();return end
    if running then return end
    if not Ready() then return end
    mode="smart"
    running="smart"
    AH.CraftTab_Refresh()
    local started=AH.StartSmartCraftScan(function(s)
        Status("Smart "..s.phase..": "..s.done.." / "..s.total.." new searches | "..s.queries.." completed item searches | "..s.reused.." cached IDs")
    end,function(ok,err)
        running=false
        AH.CraftTab_Refresh()
        if not ok then Status("Smart scan stopped: "..tostring(err or "cancelled")..". Previous smart results retained.") end
    end)
    if not started then running=false;AH.CraftTab_Refresh();Status("Could not start Smart Scan.") end
end

function AH.CraftTab_ScanDeep()
    if running=="deep" then AH.StopScan();return end
    if running then return end
    if not Ready() then return end
    local _,canAll=AH.CanQueryAuction(false)
    if not canAll then
        Status("Deep requires a true getAll scan, unavailable now. Use Smart Scan for a quick scan.")
        return
    end
    local previous=mode
    mode="deep"
    running="deep"
    AH.CraftTab_Refresh()
    Status("Deep: requesting one full-market getAll scan. No paged fallback.")
    local started=AH.StartFullScan(function(ok,err)
        running=false
        if not ok then mode=previous end
        AH.CraftTab_Refresh()
        if not ok then Status("Deep stopped: "..tostring(err or "cancelled")..". Use Smart Scan.") end
    end,{getAllOnly=true})
    if not started then mode=previous;running=false;AH.CraftTab_Refresh();Status("Could not start Deep Scan.") end
end

function AH.CraftTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()
    local scan = AH.MakeButton(pane, "Smart Scan", 105)
    scan:SetPoint("TOPLEFT", 0, 0)
    local deep=AH.MakeButton(pane,"Deep Scan",100)
    deep:SetPoint("LEFT",scan,"RIGHT",6,0)
    local search = AH.MakeEdit(pane, 190)
    search:SetPoint("LEFT", deep, "RIGHT", 8, 0)
    local all = AH.MakeButton(pane, "All / Profit only", 120)
    all:SetPoint("LEFT", search, "RIGHT", 6, 0)
    local searchHint = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    searchHint:SetPoint("LEFT", all, "RIGHT", 10, 0)
    searchHint:SetText("Search item / profession")
    local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("TOPLEFT", 2, -28)
    status:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    local list = CreateFrame("Frame", nil, pane)
    list:SetPoint("TOPLEFT", 0, -46)
    list:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(list, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)
    local header=CreateFrame("Frame",nil,list)
    header:SetHeight(20)
    header:SetPoint("TOPLEFT",0,0)
    header:SetPoint("TOPRIGHT",0,0)
    AH.Paint(header,0.11,0.12,0.16,0.96,0.22,0.25,0.32,0.7)
    header.fonts={}
    for i,label in ipairs(HEADERS) do
        local fs=header:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
        fs:SetText("|cffe0b45a"..label.."|r")
        fs:SetJustifyH("LEFT")
        header.fonts[i]=fs
    end

    local scroll = CreateFrame("Slider", "GokoxAHCraftScrollBar", list)
    scroll:SetOrientation("VERTICAL")
    scroll:SetWidth(12)
    scroll:SetPoint("TOPRIGHT", -5, -24)
    scroll:SetPoint("BOTTOMRIGHT", -5, 6)
    scroll:SetMinMaxValues(0, 1)
    scroll:SetValueStep(1)
    scroll:SetValue(0)
    AH.Paint(scroll, 0.09, 0.11, 0.16, 0.9, 0.22, 0.25, 0.32, 0.9)
    local thumb = scroll:CreateTexture(nil, "ARTWORK")
    thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
    thumb:SetVertexColor(0.30, 0.56, 0.49, 0.95)
    thumb:SetSize(10, 35)
    scroll:SetThumbTexture(thumb)
    list:EnableMouseWheel(true)
    list:SetScript("OnMouseWheel", function(_, delta)
        local lo, hi = scroll:GetMinMaxValues()
        scroll:SetValue(math.max(lo, math.min(hi, scroll:GetValue() - delta * 3)))
    end)

    local empty = list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 10, -34)
    empty:SetPoint("RIGHT", -10, 0)
    empty:SetJustifyH("LEFT")
    AH.ui = AH.ui or {}
    AH.ui.craft = {pane = pane, search = search, all = all, scan = scan, deep=deep,
        status = status, list = list, header=header, scroll = scroll, empty = empty, rows = rows}
    scroll:SetScript("OnValueChanged", function() Draw() end)
    list:SetScript("OnSizeChanged", function() if pane:IsVisible() then Draw() end end)
    search:SetScript("OnTextChanged", function() Filter(true) end)
    search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    all:SetScript("OnClick", function()
        profitableOnly = not profitableOnly
        all.label:SetText(profitableOnly and "Profit only" or "All / Profit only")
        Filter(true)
    end)
    scan:SetScript("OnClick", AH.CraftTab_ScanSmart)
    deep:SetScript("OnClick", AH.CraftTab_ScanDeep)
    return pane
end

function AH.CraftTab_Show()
    local ui = AH.ui and AH.ui.craft
    if not ui then return end
    ui.pane:Show()
    AH.CraftTab_Refresh()
end

function AH.CraftTab_Hide()
    if AH.ui and AH.ui.craft then AH.ui.craft.pane:Hide() end
end
