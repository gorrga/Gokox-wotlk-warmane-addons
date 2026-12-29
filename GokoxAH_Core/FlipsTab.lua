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
    f.budgetGold = tonumber(f.budgetGold) or DEFAULT_BUDGET_GOLD
    return f
end

local function WatchList(which)
    local f = Options()
    if which == "vendor" then
        return AH.FlipNames(AH.FLIP_SHOP_ITEMS, f.vendorExtra, f.vendorHidden)
    end
    return AH.FlipNames(AH.FLIP_RESET_STARTER, f.resetExtra, f.resetHidden)
end

local function ShopEntry(name)
    local want = string.lower(name)
    for _, e in ipairs(AH.FLIP_SHOP_ITEMS) do
        if string.lower(e[1]) == want then return e end
    end
    return nil
end

local function ShopResult(name, listings, player)
    local entry = ShopEntry(name)
    local first = listings and listings[1]
    local itemId = first and first.itemId
    local rec = itemId and AH.GetItemRecord(itemId)
    local info = first and first.link or itemId or name
    local sell = GetItemInfo and select(11, GetItemInfo(info))
    local learned = (GokoxAHDB.vendorBuy or {})[string.lower(name)]
    local cost, exact = AH.ShopCost(learned, entry and entry[3], sell)
    local median, samples = AH.MedianPrice(rec and rec.history)
    local r = AH.AnalyzeShopFlip(listings, cost, exact, { player = player, median = median, samples = samples })
    r.name, r.itemId, r.link, r.texture = name, itemId, first and first.link, first and first.texture
    r.where = entry and (entry[2] .. "  -  " .. entry[4]) or "Added by you (no vendor saved)"
    return r
end

local function Status(text)
    local ui = AH.ui and AH.ui.flips
    if ui and ui.status then ui.status:SetText(text or "") end
end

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
    mode = which
    results[which] = {}
    local names = WatchList(which)
    local player = AH.PlayerName()
    local budget = Options().budgetGold * 10000
    local done = 0
    RefreshList()
    Status("|cff8ec4eaScanning " .. #names .. " items...|r")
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
            Status(head .. good .. " worth buying. Click a row to see the vendor. ~ = estimated price.")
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

RefreshList = function()
    local ui = AH.ui and AH.ui.flips
    if not ui then return end
    local list = results[mode]
    local titles = mode == "vendor" and { "Listed", "Vendor price", "Profit each", "AH price" }
        or { "Qty", "Cost", "Profit", "Relist at" }
    for i, fs in ipairs(ui.titles) do fs:SetText("|cffe0b45a" .. titles[i] .. "|r") end
    local rowH = mode == "vendor" and 36 or 25   -- vendor rows have a location line
    for i, r in ipairs(list) do
        local row = rows[i]
        if not row then
            row = AH.MakeRow(ui.child, rowH, AH.COL.flips)
            rows[i] = row
            row.where = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
            row.where:SetPoint("BOTTOMLEFT", 28, 3)
            row.where:SetPoint("BOTTOMRIGHT", -4, 3)
            row.where:SetJustifyH("LEFT")
        end
        row:SetHeight(rowH)
        row:ClearAllPoints()
        -- With a location line, the columns move up to make room.
        for c = 1, 6 do
            row.cols[c]:ClearAllPoints()
            row.cols[c]:SetPoint("LEFT", AH.COL.flips.row[c], mode == "vendor" and 7 or 0)
        end
        row.where:SetText(mode == "vendor" and ("Buy: " .. (r.where or "?")) or "")
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        row.icon:SetTexture(r.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.cols[1]:SetText(r.link or r.name)
        row.cols[2]:SetText(tostring(r.qty))
        local cost = r.cost and AH.FormatMoney(r.cost) or "?"
        if mode == "vendor" and r.cost and not r.exact then cost = "~" .. cost end
        local profit = "-"
        if r.profit then
            profit = r.profit < 0 and "|cffff5555-|r" .. AH.FormatMoney(-r.profit) or AH.FormatMoney(r.profit)
        end
        row.cols[3]:SetText(cost)
        row.cols[4]:SetText(profit)
        row.cols[5]:SetText(r.price and AH.FormatMoney(r.price) or "-")
        row.cols[6]:SetText("|c" .. (VERDICT_COLOR[r.verdict] or "ffffffff") .. r.verdict .. "|r")
        row.result = r
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                local f, key = Options(), string.lower(self.result.name)
                f[mode .. "Hidden"][key] = true
                for j = #results[mode], 1, -1 do
                    if results[mode][j] == self.result then table.remove(results[mode], j) end
                end
                Disarm()
                Status(self.result.name .. " removed from this scan list.")
                RefreshList()
            elseif mode == "vendor" then
                Status(self.result.name .. ": " .. self.result.where)
                AH.Print(self.result.name .. " - buy from " .. self.result.where)
            else
                Find(self.result)
            end
        end)
        row:SetScript("OnEnter", function(self)
            local r2 = self.result
            if not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            if r2.link then GameTooltip:SetHyperlink(r2.link) else GameTooltip:AddLine(r2.name) end
            if r2.roi then GameTooltip:AddLine(string.format("Estimated ROI: %.0f%%", r2.roi), 0.7, 0.8, 0.7) end
            GameTooltip:AddLine("Profit assumes resale at shown price, after AH cut; deposits not included.", 0.65, 0.7, 0.75, true)
            if r2.where then
                if not r2.exact then GameTooltip:AddLine("Vendor cost is estimated; verify at the vendor.", 1, 0.75, 0.35) end
                GameTooltip:AddLine("Vendor: " .. r2.where, 0.6, 0.8, 0.7, true)
                GameTooltip:AddLine("Click: show vendor   Right-click: stop scanning it", 0.6, 0.8, 0.7)
            else
                GameTooltip:AddLine(r2.auctions .. " auctions to buy", 0.6, 0.8, 0.7)
                GameTooltip:AddLine("Click: find a listing   Right-click: stop scanning it", 0.6, 0.8, 0.7)
            end
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #list + 1, #rows do rows[i]:Hide() end
    ui.child:SetHeight(math.max(#list * rowH, 1))
    if #list == 0 then ui.empty:Show() else ui.empty:Hide() end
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

    local header = AH.MakeHeader(list, { "Item", "", "", "", "", "Verdict" }, AH.COL.flips.header)
    local titles = {}
    for i = 1, 4 do
        titles[i] = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        titles[i]:SetPoint("LEFT", AH.COL.flips.header[i + 1], 0)
    end

    local scroll = CreateFrame("ScrollFrame", "GokoxAHFlipsScroll", list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(900, 1)
    scroll:SetScrollChild(child)
    local empty = scroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetText("|cff8b93a3No flips to show.|r")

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
        pane = pane, child = child, empty = empty, status = status,
        confirm = pop, finder = finder, titles = titles,
    }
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
