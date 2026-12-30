--[[
  Gokox AH v3.3 Flips tab (v3.5).
  "Scan Vendor Flips": things NPC vendors sell that fetch more on the AH.
  "Scan Resets": checks 20 popular items for a cheap slice you can buy out and relist.
  Buying is always one auction per click, checked against the live list first.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

-- 50 things Alliance can buy from NPC vendors:
-- name, vendor and place, rough price in copper, route from Dalaran.
-- Your real price is saved when you open that vendor, and replaces any estimate.
AH.FLIP_SHOP_ITEMS = {
    { "Schematic: Gnomish Universal Remote", "Gearcutter Cogspinner, Ironforge", 0, "Ironforge portal" },
    { "Schematic: Lovingly Crafted Boomstick", "Fradd Swiftgear, Wetlands", 0, "Ironforge portal, then fly" },
    { "Schematic: Minor Recombobulator", "Fradd Swiftgear, Wetlands", 0, "Ironforge portal, then fly" },
    { "Schematic: Goblin Jumper Cables", "Kzixx, Darkshire (Duskwood)", 0, "Stormwind portal, then fly" },
    { "Schematic: Accurate Scope", "Mazk Snipeshot, Booty Bay", 0, "Stormwind portal, then fly" },
    { "Schematic: Gnomish Cloaking Device", "Zan Shivsproket, Ravenholdt (Alterac)", 0, "Ironforge portal, fly to Southshore, ride" },
    { "Schematic: Mechanical Dragonling", "Gnaz Blunderflame, Stranglethorn", 0, "Stormwind portal, then fly" },
    { "Schematic: Deadly Scope", "Knaz Blunderflame, Stranglethorn", 0, "Stormwind portal, then fly" },
    { "Schematic: Mithril Mechanical Dragonling", "Ruppo Zipcoil, Hinterlands", 0, "Ironforge portal, then fly" },
    { "Schematic: Gyrofreeze Ice Reflector", "Xizzer Fizzbolt, Everlook (Winterspring)", 0, "Darnassus portal, then fly" },
    { "Schematic: Delicate Arcanite Converter", "Xizzer Fizzbolt, Everlook (Winterspring)", 0, "Darnassus portal, then fly" },
    { "Schematic: Adamantite Scope", "Daggle Ironshaper, Shadowmoon Valley", 0, "Shattrath portal, then fly" },
    { "Recipe: Rage Potion", "Ranik, Ratchet (Barrens)", 0, "Stormwind portal, fly to Booty Bay, boat" },
    { "Recipe: Holy Protection Potion", "Xandar Goodbeard, Loch Modan", 0, "Ironforge portal, then fly" },
    { "Recipe: Free Action Potion", "Soolie Berryfizz, Ironforge", 0, "Ironforge portal" },
    { "Recipe: Nature Protection Potion", "Alchemist Pestlezugg, Gadgetzan", 0, "Darnassus portal, then fly" },
    { "Recipe: Transmute Mithril to Truesilver", "Alchemist Pestlezugg, Gadgetzan", 0, "Darnassus portal, then fly" },
    { "Recipe: Ghost Dye", "Logannas, Feathermoon (Feralas)", 0, "Darnassus portal, then fly" },
    { "Pattern: Red Linen Bag", "Valdaron, Auberdine (Darkshore)", 0, "Darnassus portal, then fly" },
    { "Pattern: Red Woolen Bag", "Valdaron, Auberdine (Darkshore)", 0, "Darnassus portal, then fly" },
    { "Pattern: Blue Overalls", "Alexandra Bolero, Stormwind", 0, "Stormwind portal" },
    { "Pattern: Greater Adept's Robe", "Jennabink Powerseam, Menethil Harbor", 0, "Ironforge portal, then fly" },
    { "Pattern: Azure Silk Cloak", "Brienna Starglow, Thalanaar (Feralas)", 0, "Darnassus portal, then fly" },
    { "Pattern: Icy Cloak", "Micha Yance, Southshore", 0, "Ironforge portal, then fly" },
    { "Pattern: Crimson Silk Robe", "Vizzklick, Gadgetzan", 0, "Darnassus portal, then fly" },
    { "Pattern: Lavender Mageweave Shirt", "Outfitter Eric, Ironforge", 0, "Ironforge portal" },
    { "Pattern: Pink Mageweave Shirt", "Outfitter Eric, Ironforge", 0, "Ironforge portal" },
    { "Pattern: Tuxedo Shirt", "Outfitter Eric, Ironforge", 0, "Ironforge portal" },
    { "Pattern: Tuxedo Pants", "Outfitter Eric, Ironforge", 0, "Ironforge portal" },
    { "Pattern: Tuxedo Jacket", "Outfitter Eric, Ironforge", 0, "Ironforge portal" },
    { "Pattern: White Wedding Dress", "Alexandra Bolero, Stormwind", 0, "Stormwind portal" },
    { "Pattern: Runecloth Bag", "Qia, Everlook (Winterspring)", 0, "Darnassus portal, then fly" },
    { "Pattern: Murloc Scale Belt", "Mavralyn, Auberdine (Darkshore)", 0, "Darnassus portal, then fly" },
    { "Pattern: Thick Murloc Armor", "Micha Yance, Southshore", 0, "Ironforge portal, then fly" },
    { "Pattern: Green Leather Armor", "Wenna Silkbeard, Wetlands", 0, "Ironforge portal, then fly" },
    { "Pattern: Red Whelp Gloves", "Wenna Silkbeard, Wetlands", 0, "Ironforge portal, then fly" },
    { "Pattern: Barbaric Leggings", "Hammon Karwn, Arathi Highlands", 0, "Ironforge portal, then fly" },
    { "Pattern: Shadowskin Gloves", "Rikqiz, Booty Bay", 0, "Stormwind portal, then fly" },
    { "Pattern: Gem-studded Leather Belt", "Rikqiz, Booty Bay", 0, "Stormwind portal, then fly" },
    { "Formula: Enchant 2H Weapon - Lesser Intellect", "Tilli Thistlefuzz, Ironforge", 0, "Ironforge portal" },
    { "Formula: Enchant Chest - Major Health", "Qia, Everlook (Winterspring)", 0, "Darnassus portal, then fly" },
    { "Formula: Enchant Weapon - Agility", "Meilosh, Timbermaw Hold (Felwood)", 0, "Darnassus portal, then fly (may need rep)" },
    { "Plans: Hardened Iron Shortsword", "Kaita Deepforge, Stormwind", 0, "Stormwind portal" },
    { "Plans: Moonsteel Broadsword", "Zarena Cromwind, Booty Bay", 0, "Stormwind portal, then fly" },
    { "Plans: Golden Scale Coif", "Krinkle Goodsteel, Gadgetzan", 0, "Darnassus portal, then fly" },
    { "Plans: Mithril Scale Bracers", "Harggan, Aerie Peak (Hinterlands)", 0, "Ironforge portal, then fly" },
    { "Crimson Snake", "Dealer Rashaad, Netherstorm", 5000, "Shattrath portal, then fly" },
    { "Albino Snake", "Breanni, Dalaran", 500000, "you are there" },
    { "Cat Carrier (Siamese)", "Dealer Rashaad, Netherstorm", 0, "Shattrath portal, then fly" },
    { "Parrot Cage (Senegal)", "Dealer Rashaad, Netherstorm", 0, "Shattrath portal, then fly" },
}

-- The catalog adds exact vendor metadata and costs, without changing the
-- existing name-based saved watchlist. Verified exclusions never appear.
local shopByName={}
do
    local original=AH.FLIP_SHOP_ITEMS
    local metadata, excluded={},{}
    for _,m in ipairs(AH.VENDOR_EXPANSION or {}) do
        if m.name and m.id and m.vendor then metadata[string.lower(m.name)]=m end
    end
    for k,v in pairs(AH.VENDOR_EXCLUDED or {}) do
        local name=type(k)=="number" and v or k
        if type(name)=="string" then excluded[string.lower(name)]=true end
    end
    AH.FLIP_SHOP_ITEMS={}
    local function put(name,m,old)
        local key=string.lower(name)
        if shopByName[key] or excluded[key] then return end
        local entry
        if m then
            entry={m.name,m.vendor..", "..(m.zone or "?"),m.cost,m.route or (old and old[4]) or "",meta=m}
        else
            entry=old -- retain a legacy/custom reference, visibly unverified
        end
        if not entry then return end
        shopByName[key]=entry;AH.FLIP_SHOP_ITEMS[#AH.FLIP_SHOP_ITEMS+1]=entry
    end
    for _,old in ipairs(original) do put(old[1],metadata[string.lower(old[1])],old) end
    for _,m in ipairs(AH.VENDOR_EXPANSION or {}) do put(m.name,m,nil) end
end
function AH.FlipVendorEntry(name) return shopByName[string.lower(tostring(name or ""))] end

-- Build a known-zone waypoint from verified dataset coordinates. On Wrath,
-- TomTom's own slash parser handles localized map selection. It is optional.
function AH.FlipWaypoint(entry)
    local m=entry and entry.meta
    local x,y=m and tonumber(m.x),m and tonumber(m.y)
    if not m or not m.zone or m.zone=="" or not x or not y or x<0 or x>100 or y<0 or y>100 then return nil end
    local location=m.zone
    local command=string.format("%s %.1f %.1f %s - %s",location,x,y,m.vendor,m.name)
    return "/way "..command,command
end
function AH.FlipVendorAccess(entry)
    local m=entry and entry.meta
    if not m then return "Access unverified" end
    local faction=m.faction
    local note=m.restriction
    if not note or note=="" then note="Access unverified"
    elseif note=="None" or note=="none" then note="No rep gate" end
    if faction and faction~="Neutral" and faction~="Both" then note=faction.." · "..note end
    return note
end
local function CanUseVendor(entry)
    local m=entry and entry.meta;local faction=m and m.faction
    local player=UnitFactionGroup and UnitFactionGroup("player")
    return not player or not faction or faction=="Neutral" or faction=="Both" or faction==player
end

-- 20 popular WotLK markets (enchant scrolls are Warmane best sellers).
AH.FLIP_RESET_STARTER = {
    "Frost Lotus", "Titanium Bar", "Titansteel Bar", "Eternal Fire", "Eternal Earth",
    "Infinite Dust", "Dream Shard", "Abyss Crystal", "Cardinal Ruby", "Runed Orb",
    "Primordial Saronite", "Flask of the Frost Wyrm", "Flask of Endless Rage", "Potion of Speed",
    "Scroll of Enchant Weapon - Berserking", "Scroll of Enchant Chest - Powerful Stats",
    "Scroll of Enchant Gloves - Crusher", "Scroll of Enchant Bracer - Superior Spellpower",
    "Scroll of Enchant Boots - Tuskarr's Vitality", "Scroll of Enchant Cloak - Superior Agility",
}

local SHOP_MIN_PROFIT = 10000       -- 1g each, and at least 50% on top of the price
local SHOP_CROWDED = 10             -- this many listings already up
local RESET_MIN_PROFIT = 100000     -- 10g
local RESET_MIN_ROI = 25            -- percent
local RESET_MAX_AUCTIONS = 20
local DEFAULT_BUDGET_GOLD = 500

local mode = "vendor"
local results = { vendor = {}, reset = {} }
local rows = {}
local job = nil      -- live search for the next listing to buy
local armed = nil    -- listing found and waiting for the Buy click
local RefreshList

---------------------------------------------------------------------------
-- Pure helpers
---------------------------------------------------------------------------
local function IsMine(a, player)
    return player ~= nil and player ~= "" and a.owner ~= nil
        and string.lower(a.owner) == string.lower(player)
end

local function Sorted(listings, player)
    local out = {}
    for _, a in ipairs(listings or {}) do
        if (tonumber(a.unit) or 0) > 0 and (tonumber(a.buyout) or 0) > 0
            and (tonumber(a.count) or 0) > 0 and not IsMine(a, player) then
            out[#out + 1] = a
        end
    end
    table.sort(out, function(x, y) return x.unit < y.unit end)
    return out
end

function AH.MedianPrice(history)
    local v = {}
    for _, p in ipairs(history or {}) do
        if (tonumber(p) or 0) > 0 then v[#v + 1] = tonumber(p) end
    end
    if #v == 0 then return nil, 0 end
    table.sort(v)
    local mid = math.floor((#v + 1) / 2)
    if #v % 2 == 1 then return v[mid], #v end
    return (v[mid] + v[mid + 1]) / 2, #v
end

-- Try every price step: buy everything below it, relist 1c under it (5% cut).
-- The relist price is capped at 1.5x your usual price, or 2x today's lowest.
function AH.AnalyzeReset(listings, opts)
    opts = opts or {}
    local sorted = Sorted(listings, opts.player)
    if #sorted == 0 then return nil end
    local budget = tonumber(opts.budget) or (DEFAULT_BUDGET_GOLD * 10000)
    local median, samples = tonumber(opts.median), tonumber(opts.samples) or 0
    local known = median ~= nil and samples >= 3
    local cap = known and median * 1.5 or sorted[1].unit * 2
    local best, bestQualified
    local qty, cost = 0, 0
    for i = 1, #sorted - 1 do
        local a, nextUnit = sorted[i], sorted[i + 1].unit
        qty, cost = qty + a.count, cost + a.buyout
        if cost > budget then break end
        local relist = math.ceil(nextUnit) - 1
        if nextUnit > a.unit and relist <= cap then
            local profit = math.floor(qty * relist * 0.95 - cost)
            if profit > 0 then
                local candidate = { qty = qty, cost = cost, profit = profit, auctions = i,
                    price = relist, limit = nextUnit, roi = profit / cost * 100 }
                if not best or profit > best.profit then best = candidate end
                if candidate.profit >= RESET_MIN_PROFIT and candidate.roi >= RESET_MIN_ROI
                    and candidate.auctions <= RESET_MAX_AUCTIONS
                    and (not bestQualified or profit > bestQualified.profit) then
                    bestQualified = candidate
                end
            end
        end
    end
    best = bestQualified or best
    if not best then return nil end
    if best.profit >= RESET_MIN_PROFIT and best.roi >= RESET_MIN_ROI
        and best.auctions <= RESET_MAX_AUCTIONS then
        best.verdict = known and "EASY" or "No history"
    elseif best.roi >= 10 then
        best.verdict = "Maybe"
    else
        best.verdict = "Thin"
    end
    return best
end

-- What one vendor item costs: seen at the vendor, else listed here,
-- else 4x what a vendor pays for it (the usual ratio).
function AH.ShopCost(learned, known, sellPrice)
    if (tonumber(learned) or 0) > 0 then return learned, true end
    if (tonumber(known) or 0) > 0 then return known, false end
    if (tonumber(sellPrice) or 0) > 0 then return sellPrice * 4, false end
    return nil, false
end

-- Buy from the vendor, list 1c under the cheapest seller (5% AH cut).
function AH.AnalyzeShopFlip(listings, cost, exact, opts)
    opts = opts or {}
    local sorted = Sorted(listings, opts.player)
    local r = { qty = #sorted, cost = cost, exact = exact, price = nil, profit = nil }
    if #sorted == 0 then
        r.verdict = "No sellers"
        return r
    end
    local price = math.max(1, math.ceil(sorted[1].unit) - 1)
    -- One silly-high listing should not look like the market price.
    local median = tonumber(opts.median)
    if median and (tonumber(opts.samples) or 0) >= 3 and price > median * 1.5 then
        price = math.floor(median)
    end
    r.price = price
    if not cost then
        r.verdict = "No price"
        return r
    end
    r.profit = math.floor(price * 0.95 - cost)
    r.roi = r.profit / cost * 100
    if r.profit <= 0 then
        r.verdict = "No"
    elseif r.profit < SHOP_MIN_PROFIT or r.profit < cost * 0.5 then
        r.verdict = "Small"
    elseif #sorted >= SHOP_CROWDED then
        r.verdict = "Crowded"
    else
        r.verdict = exact and "SELL" or "SELL?"
    end
    return r
end

-- Your own additions first, then the built-in list, minus removed names.
function AH.FlipNames(starter, extra, hidden)
    local out, seen = {}, {}
    hidden = hidden or {}
    local function add(name)
        if type(name) == "table" then name = name[1] end
        if name and name ~= "" and not seen[string.lower(name)] and not hidden[string.lower(name)] then
            seen[string.lower(name)] = true
            out[#out + 1] = name
        end
    end
    for _, name in ipairs(extra or {}) do add(name) end
    for _, name in ipairs(starter or {}) do add(name) end
    return out
end

---------------------------------------------------------------------------
-- Settings and watchlists
---------------------------------------------------------------------------
local function Options()
    AH.InitDB()
    local opt = GokoxAHDB.options
    if type(opt.flips) ~= "table" then opt.flips = {} end
    local f = opt.flips
    if type(f.vendorExtra) ~= "table" then f.vendorExtra = {} end
    if type(f.resetExtra) ~= "table" then f.resetExtra = {} end
    if type(f.vendorHidden) ~= "table" then f.vendorHidden = {} end
    if type(f.resetHidden) ~= "table" then f.resetHidden = {} end
    if type(f.columnWidths)~="table" then f.columnWidths={} end
    if type(f.columnWidths.vendor)~="table" then f.columnWidths.vendor={} end
    if type(f.columnWidths.reset)~="table" then f.columnWidths.reset={} end
    f.budgetGold = tonumber(f.budgetGold) or DEFAULT_BUDGET_GOLD
    return f
end

local function WatchList(which)
    local f = Options()
    if which == "vendor" then
        -- Put profession-guide and recipe-shortage candidates near the
        -- beginning of the scan; user additions still have first priority.
        local starter={}
        for _,e in ipairs(AH.FLIP_SHOP_ITEMS) do if e.meta and e.meta.guidePriority then starter[#starter+1]=e end end
        for _,e in ipairs(AH.FLIP_SHOP_ITEMS) do if not (e.meta and e.meta.guidePriority) then starter[#starter+1]=e end end
        local out={}
        for _,name in ipairs(AH.FlipNames(starter, f.vendorExtra, f.vendorHidden)) do
            if CanUseVendor(AH.FlipVendorEntry(name)) then out[#out+1]=name end
        end
        return out
    end
    return AH.FlipNames(AH.FLIP_RESET_STARTER, f.resetExtra, f.resetHidden)
end

local function ShopResult(name, listings, player)
    local entry=AH.FlipVendorEntry(name)
    local meta=entry and entry.meta
    -- Search by name via the existing Wrath scanner, but use only the exact
    -- catalog item ID, including when another item has a matching name.
    local valid={}
    for _,listing in ipairs(listings or {}) do
        if not meta or tonumber(listing.itemId)==meta.id then valid[#valid+1]=listing end
    end
    local first=valid[1]
    local itemId=meta and meta.id or (first and first.itemId)
    local rec=itemId and AH.GetItemRecord(itemId)
    local info=first and first.link or itemId or name
    local itemName,itemLink,_,_,_,_,_,_,_,icon,sell
    if GetItemInfo then itemName,itemLink,_,_,_,_,_,_,_,icon,sell=GetItemInfo(info) end
    local learned=(GokoxAHDB.vendorBuy or {})[string.lower(name)]
    local cost,exact=AH.ShopCost(learned,entry and entry[3],sell)
    local median,samples=AH.MedianPrice(rec and rec.history)
    local r=AH.AnalyzeShopFlip(valid,cost,exact,{player=player,median=median,samples=samples})
    r.name,r.itemId,r.link,r.texture=name,itemId,first and first.link or itemLink,first and first.texture or icon
    r.entry=entry
    r.where=entry and entry[2] or "Added by you (no vendor saved)"
    r.route=entry and entry[4] or ""
    r.access=AH.FlipVendorAccess(entry)
    r.waypoint=AH.FlipWaypoint(entry)
    return r
end
AH.FlipShopResult=ShopResult

local function Status(text)
    local ui = AH.ui and AH.ui.flips
    if ui and ui.status then ui.status:SetText(text or "") end
end

local function VendorDetails(r,addWaypoint)
    if not r then return end
    local cmd,arg=AH.FlipWaypoint(r.entry)
    local details=r.where.." · "..(r.access or "Access unverified")
    Status(details..(cmd and (" · "..cmd) or ""))
    AH.Print(r.name.." - "..details..(r.route and r.route~="" and (" · "..r.route) or ""))
    if cmd then
        if addWaypoint and type(TomTom)=="table" and SlashCmdList and type(SlashCmdList.TOMTOM_WAY)=="function" then
            local ok=pcall(SlashCmdList.TOMTOM_WAY,arg)
            if not ok then AH.Print("TomTom could not add the point; paste: "..cmd) end
        end
        AH.Print(cmd)
    else
        AH.Print("No verified coordinates available.")
    end
end
AH.FlipVendorDetails=VendorDetails

local function SetBuyEnabled()
    local ui = AH.ui and AH.ui.flips
    if not ui then return end
    local pop = ui.confirm
    if not armed then
        pop:Hide()
        return
    end
    local r = armed.r
    pop.title:SetText("Buy " .. armed.count .. "x " .. r.name .. "?")
    pop.text:SetText("Price: " .. AH.FormatMoney(armed.buyout)
        .. "\nProfit about: " .. AH.FormatMoney(r.price * 0.95 * armed.count - armed.buyout)
        .. "\nRelist at: " .. AH.FormatMoney(r.price) .. " each"
        .. "\nSpent on this reset: " .. AH.FormatMoney(r.spent or 0))
    pop:Show()
end

local function Disarm()
    job, armed = nil, nil
    local ui = AH.ui and AH.ui.flips
    if ui and ui.finder then ui.finder:SetScript("OnUpdate", nil) end
    SetBuyEnabled()
end

---------------------------------------------------------------------------
-- Scanning
---------------------------------------------------------------------------
function AH.SortFlipResults(list)
    -- Verified vendor prices / qualified historical resets first; estimates
    -- and crowded or thin markets rank below them.
    local order = {
        SELL = 1, EASY = 1, ["SELL?"] = 2, ["No history"] = 3, Crowded = 4, Maybe = 4,
        ["No sellers"] = 5, Small = 6, Thin = 6, ["No price"] = 7, No = 8,
    }
    table.sort(list, function(a, b)
        local oa, ob = order[a.verdict] or 9, order[b.verdict] or 9
        if oa ~= ob then return oa < ob end
        local pa, pb = a.profit or -1e12, b.profit or -1e12
        if pa ~= pb then return pa > pb end
        local ra, rb = a.roi or -1e12, b.roi or -1e12
        if ra ~= rb then return ra > rb end
        return (a.name or "") < (b.name or "")
    end)
end

function AH.FlipsTab_Scan(which)
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to scan for flips.")
        return
    end
    if AH.IsScanning() then
        AH.Print("A scan is already running.")
        return
    end
    Disarm()
    if mode~=which and AH.ui and AH.ui.flips then AH.ui.flips.hscroll:SetValue(0) end
    mode=which
    results[which]={}
    local names = WatchList(which)
    local player = AH.PlayerName()
    local budget = Options().budgetGold * 10000
    local done = 0
    RefreshList()
    Status("|cff8ec4eaScanning " .. #names .. " items...|r")
    if #names==0 then Status("No vendor items available for this faction.");return end
    AH.StartQueueScan(names, function(name, listings)
        done = done + 1
        local first = listings and listings[1]
        local r
        if which == "vendor" then
            r = ShopResult(name, listings, player)
        else
            if not first or not first.itemId then return end
            local itemId = first.itemId
            -- History is read before this scan is saved, so it is the older price.
            local rec = AH.GetItemRecord(itemId)
            local median, samples = AH.MedianPrice(rec and rec.history)
            r = AH.AnalyzeReset(listings, { player = player, budget = budget, median = median, samples = samples })
            if not r then return end
            r.name, r.itemId, r.link, r.texture = name, itemId, first.link, first.texture
        end
        results[which][#results[which] + 1] = r
        AH.SortFlipResults(results[which])
        RefreshList()
        Status(string.format("Scanning %d / %d items...",done,#names))
    end, function(ok)
        RefreshList()
        local head = (ok and "Done. " or "Stopped. ") .. done .. " of " .. #names .. " checked, "
        if which == "reset" then
            Status(head .. #results[which] .. " with a flip. Click a row to buy.")
        else
            local good = 0
            for _, r in ipairs(results[which]) do
                if r.verdict == "SELL" or r.verdict == "SELL?" then good = good + 1 end
            end
            Status(head .. good .. " worth buying. Click Vendor to set a waypoint. ~ = reference price.")
        end
    end)
end

---------------------------------------------------------------------------
-- Buying: find the listing on the live page, then buy it on your click.
---------------------------------------------------------------------------
function AH.ResetWithinPlan(count, buyout, r)
    return count > 0 and buyout > 0 and count <= r.qty - (r.bought or 0)
        and buyout <= r.cost - (r.spent or 0)
end

local function Matches(info, link, r)
    if not info then return false end
    local itemId = (link and AH.ItemIdFromLink(link)) or info.itemId
    local count, buyout = tonumber(info.count) or 0, tonumber(info.buyout) or 0
    return itemId == r.itemId and AH.ResetWithinPlan(count, buyout, r)
        and buyout / count < r.limit and not IsMine(info, AH.PlayerName())
end

local function Query()
    job.sent, job.sentAt, job.update = false, GetTime(), nil
end

local function ReadPage()
    local r = job.r
    local batch, total = GetNumAuctionItems("list")
    local best, missing
    for i = 1, batch or 0 do
        local info = AH.ReadAuctionItemInfo("list", i)
        if AH.AuctionRowIncomplete(info, true) then missing = true end
        if Matches(info, GetAuctionItemLink("list", i), r) then
            if not best or info.buyout / info.count < best.unit then
                best = { index = i, count = info.count, buyout = info.buyout, unit = info.buyout / info.count, r = r }
            end
        end
    end
    -- Names and sellers can arrive late; give the client a moment.
    if missing and GetTime() - job.update < 2 then return end
    if best then
        armed, job = best, nil
        AH.ui.flips.finder:SetScript("OnUpdate", nil)
        SetBuyEnabled()
        local each = r.price * 0.95
        Status("Found " .. best.count .. "x " .. r.name .. " for " .. AH.FormatMoney(best.buyout)
            .. " (profit about " .. AH.FormatMoney(each * best.count - best.buyout) .. "). Confirm to buy.")
    elseif (job.page + 1) * 50 < (total or 0) then
        job.page = job.page + 1
        Query()
    else
        Status("No listing of " .. r.name .. " left under " .. AH.FormatMoney(r.limit) .. ".")
        Disarm()
    end
end

local function FinderUpdate()
    if not job then return end
    if not AH.IsAuctionHouseOpen() or AH.IsScanning() then
        Status("Buy search stopped.")
        Disarm()
        return
    end
    if not job.sent then
        if GetTime() >= (job.notBefore or 0) and AH.CanQueryAuction(false) then
            job.sent, job.sentAt = true, GetTime()
            AH.SendAuctionQuery(job.r.name, job.page, false)
        elseif GetTime() - job.sentAt > 10 then
            Status("The server did not accept the search. Click the row again.")
            Disarm()
        end
    elseif job.update then
        ReadPage()
    elseif GetTime() - job.sentAt > 10 then
        Status("Search timed out. Click the row again.")
        Disarm()
    end
end

local function Find(r)
    if (r.bought or 0) >= r.qty or (r.spent or 0) >= r.cost then
        Disarm()
        Status("Reset quote finished. Rescan before buying more.")
        return
    end
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to buy.")
        return
    end
    if AH.IsScanning() then
        AH.Print("Wait for the scan to finish, or press Stop.")
        return
    end
    Disarm()
    job = { r = r, page = 0 }
    Query()
    Status("|cff8ec4eaLooking for the next " .. r.name .. " listing...|r")
    AH.ui.flips.finder:SetScript("OnUpdate", FinderUpdate)
end

function AH.FlipsTab_Buy()
    local a = armed
    if not a or not AH.IsAuctionHouseOpen() or AH.IsScanning() then return end
    -- Re-check the exact row right before spending gold.
    local info = AH.ReadAuctionItemInfo("list", a.index)
    if not Matches(info, GetAuctionItemLink("list", a.index), a.r)
        or info.buyout ~= a.buyout or info.count ~= a.count then
        Status("That listing changed. Searching again...")
        Find(a.r)
        return
    end
    if GetMoney and GetMoney() < a.buyout then
        Status("|cffff5555Not enough gold.|r")
        return
    end
    if (a.r.spent or 0) + a.buyout > Options().budgetGold * 10000 then
        Status("|cffff5555That would pass your max gold per reset.|r")
        return
    end
    a.r.spent = (a.r.spent or 0) + a.buyout
    a.r.bought = (a.r.bought or 0) + a.count
    PlaceAuctionBid("list", a.index, a.buyout)
    AH.Print("Buying " .. a.count .. "x " .. a.r.name .. " for " .. AH.FormatMoney(a.buyout))
    if a.r.bought >= a.r.qty or a.r.spent >= a.r.cost then
        Disarm()
        Status("Reset quote finished. Rescan before buying more.")
        return
    end
    Find(a.r)
    -- Give the server time to remove the bought auction before searching again.
    if job then job.sentAt = GetTime(); job.notBefore = GetTime() + 0.8 end
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
local VERDICT_COLOR = {
    SELL = "ff3ddc6a", ["SELL?"] = "ffe0b45a", Crowded = "ffe0b45a", No = "ffff5555",
    ["No sellers"] = "ffe0b45a", ["No price"] = "ff8b93a3", EASY = "ff3ddc6a", ["No history"] = "ffe0b45a",
    Maybe = "ffe0b45a", Small = "ff8b93a3", Thin = "ff8b93a3",
}

-- Vendor and reset tables remember independent widths. Expand a single
-- column without squeezing its neighbors; horizontal scrolling appears only
-- when the table is wider than the pane. The header always scrolls with it.
local DEFINITIONS={
    vendor={labels={"Item","Vendor / Location","Listed","Vendor price","Profit each","AH price","Verdict"},
        defaults={205,205,48,100,105,105,74},minimum={125,135,42,76,76,76,57}},
    reset={labels={"Item","Qty","Cost","Profit","Relist at","Verdict"},
        defaults={218,48,108,108,108,110},minimum={125,42,76,76,76,57}},
}
local MAX_COLUMN=600
local START_X,GAP=28,6
function AH.FlipColumnLayout(which,available,saved)
    local def=DEFINITIONS[which] or DEFINITIONS.vendor
    local n=#def.labels
    available=math.max(1,tonumber(available) or 800)
    local fixed,flexMin,flexExtra=START_X+GAP*n,0,0
    local actual={}
    for i=1,n do
        local width=tonumber(saved and saved[i])
        if width then
            actual[i]=math.max(def.minimum[i],math.min(MAX_COLUMN,width));fixed=fixed+actual[i]
        else
            flexMin=flexMin+def.minimum[i]
            flexExtra=flexExtra+def.defaults[i]-def.minimum[i]
        end
    end
    local factor=flexExtra>0 and math.max(0,math.min(1,(available-fixed-flexMin)/flexExtra)) or 0
    local x=START_X
    local layout={header={},row={},widths={},hideIcon=false,labels=def.labels}
    for i=1,n do
        local width=actual[i] or math.floor(def.minimum[i]+(def.defaults[i]-def.minimum[i])*factor+.5)
        layout.header[i]=x;layout.row[i]=x;layout.widths[i]=width
        x=x+width+GAP
    end
    layout.contentWidth=math.max(available,x);layout.clipRight=layout.contentWidth
    return layout
end

local function RowLayout(row,layout)
    AH.LayoutRow(row,layout)
    local vendor=mode=="vendor"
    if vendor then
        local fs=row.cols[2]
        fs:ClearAllPoints();fs:SetPoint("LEFT",layout.row[2],7)
        row.vendorMore:ClearAllPoints();row.vendorMore:SetPoint("LEFT",layout.row[2],-8)
        row.vendorMore:SetWidth(layout.widths[2]);row.vendorMore:Show()
        row.vendorHit:ClearAllPoints();row.vendorHit:SetPoint("TOPLEFT",layout.row[2]-2,0)
        row.vendorHit:SetSize(layout.widths[2]+4,row:GetHeight());row.vendorHit:Show()
    else
        row.vendorMore:Hide();row.vendorHit:Hide()
    end
end
local function ScrollHorizontal(ui,value)
    local x=math.max(0,tonumber(value) or 0)
    ui.headerScroll:SetHorizontalScroll(x)
    ui.scroll:SetHorizontalScroll(x)
end
local resizing=false
local function LayoutColumns(ui)
    if not ui or resizing then return end
    resizing=true
    local available=math.max(1,(ui.list:GetWidth() or 822)-22)
    local saved=Options().columnWidths[mode]
    local layout=AH.FlipColumnLayout(mode,available,saved)
    ui.layout=layout
    ui.header:SetWidth(layout.contentWidth);ui.child:SetWidth(layout.contentWidth)
    for i=1,7 do
        local fs,handle=ui.titles[i],ui.handles[i]
        local x=layout.header[i]
        if x then
            fs:ClearAllPoints();fs:SetPoint("LEFT",x,0);fs:SetWidth(layout.widths[i])
            fs:SetText("|cffe0b45a"..layout.labels[i].."|r");fs:Show()
            handle:ClearAllPoints();handle:SetPoint("TOPLEFT",x+layout.widths[i]-2,0);handle:Show()
        else fs:Hide();handle:Hide() end
    end
    local maxScroll=math.max(0,layout.contentWidth-available)
    ui.hscroll:SetMinMaxValues(0,maxScroll)
    local value=math.min(maxScroll,tonumber(ui.hscroll:GetValue()) or 0)
    ui.hscroll:SetValue(value)
    ui.scroll:ClearAllPoints();ui.scroll:SetPoint("TOPLEFT",0,-20)
    ui.scroll:SetPoint("BOTTOMRIGHT",-22,maxScroll>0 and 14 or 0)
    if maxScroll>0 then ui.hscroll:Show() else ui.hscroll:Hide() end
    ScrollHorizontal(ui,value)
    for _,row in ipairs(rows) do if row:IsShown() then RowLayout(row,layout) end end
    resizing=false
end

local function RemoveRow(self)
    if not self.result then return end
    local f,key=Options(),string.lower(self.result.name)
    f[mode.."Hidden"][key]=true
    for j=#results[mode],1,-1 do
        if results[mode][j]==self.result then table.remove(results[mode],j) end
    end
    Disarm();Status(self.result.name.." removed from this scan list.");RefreshList()
end

local function RowTooltip(self,row)
    local r=row.result
    if not GameTooltip or not r then return end
    GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
    if r.link then GameTooltip:SetHyperlink(r.link) else GameTooltip:AddLine(r.name) end
    if r.roi then GameTooltip:AddLine(string.format("Estimated ROI: %.0f%%",r.roi),.7,.8,.7) end
    GameTooltip:AddLine("Profit assumes resale at shown price, after AH cut; deposits and unsold risk not included.",.65,.7,.75,true)
    if mode=="vendor" then
        local m=r.entry and r.entry.meta
        if not r.exact then GameTooltip:AddLine("Reference vendor price; verify current price and availability.",1,.75,.35,true) end
        GameTooltip:AddLine("Vendor: "..r.where,.6,.8,.7,true)
        GameTooltip:AddLine("Access: "..(r.access or "Unknown"),.8,.8,.7,true)
        if m and m.stock and tonumber(m.stock)>0 then
            GameTooltip:AddLine("Limited stock: "..m.stock.." at a time; can sell out.",1,.75,.35,true)
            local restock=tonumber(m.restockSeconds or m.restock)
            if restock and restock>0 then GameTooltip:AddLine("Reference restock: "..math.ceil(restock/60).." min (server may differ).",.7,.75,.8) end
        elseif m and (m.stock==0 or m.stock==false) then GameTooltip:AddLine("Reference stock: unlimited.",.7,.75,.8) end
        if m and tonumber(m.skill) and tonumber(m.skill)>0 then GameTooltip:AddLine("Recipe skill: "..tostring(m.skill)..(m.profession and (" "..m.profession) or "").." (to learn, not necessarily to buy).",.65,.7,.75,true) end
        if r.waypoint then GameTooltip:AddLine(r.waypoint,.6,.85,.85,true) end
        if r.route and r.route~="" then GameTooltip:AddLine(r.route,.65,.7,.75,true) end
        GameTooltip:AddLine("Click vendor: TomTom waypoint · right-click: hide item",.6,.8,.7,true)
    else
        GameTooltip:AddLine(tostring(r.auctions or "?").." auctions to buy",.6,.8,.7)
        GameTooltip:AddLine("Click: find a listing · right-click: hide item",.6,.8,.7)
    end
    GameTooltip:Show()
end

RefreshList=function()
    local ui=AH.ui and AH.ui.flips
    if not ui then return end
    local list=results[mode]
    local rowH=mode=="vendor" and 36 or 25
    LayoutColumns(ui)
    local layout=ui.layout
    for i,r in ipairs(list) do
        local row=rows[i]
        if not row then
            row=AH.MakeRow(ui.child,rowH,layout);rows[i]=row
            row.vendorMore=row:CreateFontString(nil,"OVERLAY","GameFontDisableSmall")
            row.vendorMore:SetJustifyH("LEFT")
            if row.vendorMore.SetWordWrap then row.vendorMore:SetWordWrap(false) end
            row.vendorHit=CreateFrame("Button",nil,row);row.vendorHit:RegisterForClicks("LeftButtonUp","RightButtonUp")
            row.vendorHit:SetScript("OnClick",function(_,button)
                if button=="RightButton" then RemoveRow(row) else VendorDetails(row.result,true) end
            end)
            row.vendorHit:SetScript("OnEnter",function(self) RowTooltip(self,row) end)
            row.vendorHit:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
            for _,fs in ipairs(row.cols) do if fs.SetWordWrap then fs:SetWordWrap(false) end end
            row:SetScript("OnClick",function(self,button)
                if button=="RightButton" then RemoveRow(self)
                elseif mode=="vendor" then VendorDetails(self.result,false)
                else Find(self.result) end
            end)
            row:SetScript("OnEnter",function(self) RowTooltip(self,self) end)
            row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        end
        row:SetHeight(rowH);row:ClearAllPoints()
        row:SetPoint("TOPLEFT",0,-(i-1)*rowH);row:SetPoint("TOPRIGHT",0,-(i-1)*rowH)
        row.result=r;RowLayout(row,layout);row:Show();AH.PaintRow(row,i,false)
        row.icon:SetTexture(r.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        local cost=r.cost and AH.FormatMoney(r.cost) or "?"
        if mode=="vendor" and r.cost and not r.exact then cost="~"..cost end
        local profit="-"
        if r.profit then profit=r.profit<0 and "|cffff5555-|r"..AH.FormatMoney(-r.profit) or AH.FormatMoney(r.profit) end
        local verdict="|c"..(VERDICT_COLOR[r.verdict] or "ffffffff")..r.verdict.."|r"
        local values
        if mode=="vendor" then
            local m=r.entry and r.entry.meta
            local coords=m and tonumber(m.x) and tonumber(m.y) and string.format("%.1f, %.1f · ",tonumber(m.x),tonumber(m.y)) or ""
            local stock=m and tonumber(m.stock) and tonumber(m.stock)>0 and (" · Stock "..m.stock) or ""
            row.vendorMore:SetText(coords..(r.access or "Access unverified")..stock)
            values={r.link or r.name,r.where,tostring(r.qty),cost,profit,r.price and AH.FormatMoney(r.price) or "-",verdict}
        else
            row.vendorMore:SetText("")
            values={r.link or r.name,tostring(r.qty),cost,profit,r.price and AH.FormatMoney(r.price) or "-",verdict}
        end
        for c=1,#values do row.cols[c]:SetText(values[c]) end
    end
    for i=#list+1,#rows do rows[i].result=nil;rows[i]:Hide() end
    ui.child:SetHeight(math.max(#list*rowH,1))
    if ui.scroll.UpdateScrollChildRect then ui.scroll:UpdateScrollChildRect() end
    if #list==0 then ui.empty:Show() else ui.empty:Hide() end
end

function AH.FlipsTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local vendorBtn = AH.MakeButton(pane, "Scan Vendor Flips", 130)
    vendorBtn:SetPoint("TOPLEFT", 0, 0)
    vendorBtn:SetScript("OnClick", function() AH.FlipsTab_Scan("vendor") end)
    local resetBtn = AH.MakeButton(pane, "Scan Resets", 100)
    resetBtn:SetPoint("LEFT", vendorBtn, "RIGHT", 6, 0)
    resetBtn:SetScript("OnClick", function() AH.FlipsTab_Scan("reset") end)
    local function Label(text, anchor)
        local fs = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", anchor, "RIGHT", 12, 0)
        fs:SetText("|cff8b93a3" .. text .. "|r")
        return fs
    end
    local budgetLabel = Label("Max gold per reset", resetBtn)
    local budget = AH.MakeEdit(pane, 60)
    budget:SetPoint("LEFT", budgetLabel, "RIGHT", 6, 0)
    budget:SetNumeric(true)
    budget:SetText(tostring(Options().budgetGold))
    budget:SetScript("OnTextChanged", function(self)
        local v = tonumber(self:GetText())
        if v and v > 0 then Options().budgetGold = v end
    end)
    budget:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local addLabel = Label("Add item", budget)
    local addBox = AH.MakeEdit(pane, 160)
    addBox:SetPoint("LEFT", addLabel, "RIGHT", 6, 0)
    addBox:SetScript("OnEnterPressed", function(self)
        local name = AH.Trim(self:GetText())
        if name ~= "" then
            local f = Options()
            f[mode .. "Hidden"][string.lower(name)] = nil
            table.insert(f[mode .. "Extra"], name)
            Status(name .. " added to the " .. (mode == "vendor" and "vendor" or "reset") .. " scan list.")
        end
        self:SetText("")
        self:ClearFocus()
    end)

    local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("TOPLEFT", 2, -28)
    status:SetPoint("RIGHT", pane, "RIGHT", 0, 0)
    status:SetJustifyH("LEFT")
    status:SetText("|cff8b93a3Vendor Flips: things to buy from NPC vendors and sell here. Resets: cheap slices to buy out and relist.|r")

    local list = CreateFrame("Frame", nil, pane)
    list:SetPoint("TOPLEFT", 0, -46)
    list:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(list, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

    local headerScroll=CreateFrame("ScrollFrame",nil,list)
    headerScroll:SetPoint("TOPLEFT",0,0);headerScroll:SetPoint("TOPRIGHT",-22,0);headerScroll:SetHeight(20)
    local header=CreateFrame("Frame",nil,headerScroll);header:SetSize(900,20)
    AH.Paint(header,.11,.12,.16,.96,.22,.25,.32,.7);headerScroll:SetScrollChild(header)
    local titles,handles={},{}
    for i=1,7 do
        local col=i
        local fs=header:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
        fs:SetJustifyH("LEFT");if fs.SetWordWrap then fs:SetWordWrap(false) end;titles[i]=fs
        local handle=CreateFrame("Button",nil,header);handle:SetSize(10,20);handle:EnableMouse(true)
        local rail=handle:CreateTexture(nil,"ARTWORK");rail:SetSize(1,18);rail:SetPoint("LEFT",3,0);rail:SetTexture(.85,.72,.38,.50)
        handle:RegisterForClicks("LeftButtonUp","RightButtonUp")
        handle:SetScript("OnEnter",function(self)
            if GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:AddLine("Drag to resize column");GameTooltip:AddLine("Right-click to reset width",.7,.75,.8);GameTooltip:Show() end
        end)
        handle:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        handle:SetScript("OnMouseDown",function(self,button)
            if button~="LeftButton" then return end
            local ui=AH.ui and AH.ui.flips
            if not ui or not ui.layout or not ui.layout.widths[col] then return end
            local scale=ui.header:GetEffectiveScale() or 1
            local before={}
            for j,w in ipairs(ui.layout.widths) do before[j]=w end
            self.drag={mode=mode,x=(GetCursorPosition() or 0)/math.max(.01,scale),width=ui.layout.widths[col],scale=scale,before=before}
            self:SetScript("OnUpdate",function(h)
                local d=h.drag
                if not d or d.mode~=mode then h.drag=nil;h:SetScript("OnUpdate",nil);return end
                if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then h.drag=nil;h:SetScript("OnUpdate",nil);return end
                local width=math.max(DEFINITIONS[mode].minimum[col],math.min(MAX_COLUMN,math.floor(d.width+(GetCursorPosition() or 0)/math.max(.01,d.scale)-d.x+.5)))
                local saved=Options().columnWidths[mode]
                if width~=d.width and not d.started then
                    -- Freeze the current visual widths when resizing starts;
                    -- adjusting one column must not shrink the other columns.
                    for j,w in ipairs(d.before) do saved[j]=w end
                    d.started=true
                end
                if d.started and saved[col]~=width then saved[col]=width;LayoutColumns(ui) end
            end)
        end)
        handle:SetScript("OnMouseUp",function(self,button)
            self.drag=nil;self:SetScript("OnUpdate",nil)
            if button=="RightButton" then Options().columnWidths[mode][col]=nil;LayoutColumns(AH.ui and AH.ui.flips) end
        end)
        handles[i]=handle
    end

    local scroll=CreateFrame("ScrollFrame","GokoxAHFlipsScroll",list,"UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT",0,-20);scroll:SetPoint("BOTTOMRIGHT",-22,0)
    local child=CreateFrame("Frame",nil,scroll);child:SetSize(900,1);scroll:SetScrollChild(child)
    local hscroll=CreateFrame("Slider",nil,list)
    hscroll:SetOrientation("HORIZONTAL");hscroll:SetPoint("BOTTOMLEFT",4,2);hscroll:SetPoint("BOTTOMRIGHT",-24,2);hscroll:SetHeight(10)
    AH.Paint(hscroll,.08,.10,.13,.95,.22,.25,.32,.95)
    local thumb=hscroll:CreateTexture(nil,"ARTWORK");thumb:SetSize(28,10);thumb:SetTexture(.50,.54,.60,.9);hscroll:SetThumbTexture(thumb)
    hscroll:SetMinMaxValues(0,0);hscroll:SetValueStep(1);hscroll:SetValue(0);hscroll:Hide()
    hscroll:SetScript("OnValueChanged",function(_,value)
        local ui=AH.ui and AH.ui.flips;if ui then ScrollHorizontal(ui,value) end
    end)
    local empty=scroll:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    empty:SetPoint("TOPLEFT",10,-10);empty:SetText("|cff8b93a3No flips to show.|r")

    local finder = CreateFrame("Frame", nil, pane)
    finder:RegisterEvent("AUCTION_ITEM_LIST_UPDATE")
    finder:RegisterEvent("AUCTION_HOUSE_CLOSED")
    finder:SetScript("OnEvent", function(_, event)
        if event == "AUCTION_HOUSE_CLOSED" then
            Disarm()
        elseif job and job.sent and not job.update then
            job.update = GetTime()
        end
    end)

    -- Nothing is bought until you press Buy here.
    local pop = CreateFrame("Frame", "GokoxAHFlipsConfirm", pane)
    pop:SetSize(340, 140)
    pop:SetPoint("CENTER", pane, "CENTER", 0, 30)
    pop:SetFrameStrata("DIALOG")
    pop:SetFrameLevel((pane:GetFrameLevel() or 1) + 30)
    pop:EnableMouse(true)
    pop:Hide()
    AH.Paint(pop, 0.05, 0.06, 0.09, 0.98, 0.28, 0.32, 0.42, 1)
    pop.title = pop:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    pop.title:SetPoint("TOPLEFT", 12, -10)
    pop.title:SetPoint("TOPRIGHT", -12, -10)
    pop.text = pop:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pop.text:SetPoint("TOPLEFT", 12, -42)
    pop.text:SetJustifyH("LEFT")
    local okBtn = AH.MakeButton(pop, "Buy", 80)
    okBtn:SetPoint("BOTTOMRIGHT", -12, 10)
    okBtn:SetScript("OnClick", function() AH.FlipsTab_Buy() end)
    local cancelBtn = AH.MakeButton(pop, "Cancel", 80)
    cancelBtn:SetPoint("BOTTOMLEFT", 12, 10)
    cancelBtn:SetScript("OnClick", function()
        Disarm()
        Status("Cancelled. Nothing more will be bought.")
    end)
    pop.ok, pop.cancel = okBtn, cancelBtn

    AH.ui = AH.ui or {}
    AH.ui.flips = {
        pane=pane,child=child,empty=empty,status=status,list=list,
        confirm=pop,finder=finder,titles=titles,handles=handles,
        header=header,headerScroll=headerScroll,scroll=scroll,hscroll=hscroll,
    }
    list:SetScript("OnSizeChanged",function() LayoutColumns(AH.ui and AH.ui.flips) end)
    LayoutColumns(AH.ui.flips)
    SetBuyEnabled()
    return pane
end

function AH.FlipsTab_Refresh() RefreshList() end

function AH.FlipsTab_Show()
    if AH.ui and AH.ui.flips then
        AH.ui.flips.pane:Show()
        RefreshList()
    end
end

function AH.FlipsTab_Hide()
    if AH.ui and AH.ui.flips then
        Disarm()
        AH.ui.flips.pane:Hide()
    end
end
