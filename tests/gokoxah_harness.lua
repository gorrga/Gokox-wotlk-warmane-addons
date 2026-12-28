--[[
  Lua 5.1 harness for GokoxAH pricing, shopping import, craft profit, invest detection.
  Run from repo root: lua5.1 tests/gokoxah_harness.lua
]]

local failed = 0
local passed = 0

local function ok(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
    end
end

local function almost(a, b, eps)
    eps = eps or 0.0001
    return math.abs((a or 0) - (b or 0)) <= eps
end

-- Minimal stub so Pricing / ShoppingImport can InitDB if they want to.
GokoxAHDB = { realms = {}, crafts = {}, shoppingLists = {}, options = {} }
function GetRealmName() return "Icecrown" end
function UnitFactionGroup() return "Alliance" end
function time() return 1700000000 end

dofile("GokoxAH/AutoOpen.lua")
dofile("GokoxAH_Core/Pricing.lua")
dofile("GokoxAH_Core/Guardrails.lua")
dofile("GokoxAH_Core/Depth.lua")
dofile("GokoxAH_Core/AuctionAPI.lua")
dofile("GokoxAH_Core/BagFilter.lua")
dofile("GokoxAH_Core/Columns.lua")
dofile("GokoxAH_Core/ShoppingImport.lua")
dofile("GokoxAH_Core/SellTab.lua")

local AH = GokoxAH
ok(AH ~= nil, "GokoxAH table exists")

function AH.GetRealmDB()
    GokoxAHDB.realms = GokoxAHDB.realms or {}
    local key = "Icecrown-Alliance"
    local realm = GokoxAHDB.realms[key]
    if type(realm) ~= "table" then
        realm = { items = {}, lastFullScan = 0, lastGetAll = 0, changeLog = {}, depth = {} }
        GokoxAHDB.realms[key] = realm
    end
    realm.items = realm.items or {}
    realm.changeLog = realm.changeLog or {}
    realm.depth = realm.depth or {}
    return realm, key
end

---------------------------------------------------------------------------
-- Price snapshot, deltaPct, rolling average
---------------------------------------------------------------------------
local item = {}
AH.ApplyItemSnapshot(item, { currentMin = 10000, numAuctions = 4, lastScanTime = 100, name = "Linen Cloth", vendorPrice = 13 })
ok(item.currentMin == 10000, "first snapshot stores currentMin")
ok(item.prevMin == nil, "first snapshot has no prevMin")
ok(item.deltaPct == nil, "first snapshot deltaPct is nil (new)")
ok(item.avgPrice == 10000, "first snapshot avg is the price")
ok(item.minSeen == 10000 and item.maxSeen == 10000, "min/max seen start at first price")
ok(#item.history == 1, "history has one snapshot")

AH.ApplyItemSnapshot(item, { currentMin = 11200, numAuctions = 3, lastScanTime = 200 })
ok(item.prevMin == 10000, "second snapshot stores prevMin")
ok(almost(item.deltaPct, 12), "deltaPct +12% from last scan")
ok(almost(item.avgPrice, 10600), "rolling average of 10000 and 11200")

AH.ApplyItemSnapshot(item, { currentMin = 9184, numAuctions = 5, lastScanTime = 300 })
ok(almost(item.deltaPct, ((9184 - 11200) / 11200) * 100), "deltaPct drop from last scan")
ok(item.minSeen == 9184, "minSeen updates on a new low")
ok(item.maxSeen == 11200, "maxSeen keeps the high")

-- Fill history past 14 and confirm the window rolls.
local roll = {}
for i = 1, 16 do
    AH.ApplyItemSnapshot(roll, { currentMin = 1000 + i, lastScanTime = i })
end
ok(#roll.history == 14, "history keeps the last 14 snapshots")
ok(roll.history[1] == 1003, "oldest kept snapshot is scan 3")
ok(roll.history[14] == 1016, "newest snapshot is scan 16")
local expectAvg = 0
for i = 3, 16 do expectAvg = expectAvg + (1000 + i) end
expectAvg = expectAvg / 14
ok(almost(roll.avgPrice, expectAvg), "rolling average uses the last 14 snapshots")

ok(AH.DeltaPct(80, 100) == -20, "DeltaPct helper -20%")
ok(AH.RollingAverage({ 10, 20, 30 }) == 20, "RollingAverage helper")

---------------------------------------------------------------------------
-- Shopping list importer
---------------------------------------------------------------------------
local name, items = AH.ParseShoppingImport("Linen Cloth\nWool Cloth\nSilk Cloth")
ok(#items == 3, "newline import count")
ok(items[1] == "Linen Cloth" and items[3] == "Silk Cloth", "newline import names")

name, items = AH.ParseShoppingImport("Linen Cloth, Wool Cloth, Silk Cloth")
ok(#items == 3, "comma import count")
ok(items[2] == "Wool Cloth", "comma import names")

name, items = AH.ParseShoppingImport('^Raid Mats^"Linen Cloth"^"Wool Cloth"^"Silk Cloth"')
ok(name == "Raid Mats", "Auctionator caret list name")
ok(#items == 3 and items[1] == "Linen Cloth", "Auctionator caret items")

name, items = AH.ParseShoppingImport("Raid Mats;Linen Cloth;Wool Cloth;Silk Cloth")
ok(name == "Raid Mats", "semicolon list name")
ok(#items == 3 and items[3] == "Silk Cloth", "semicolon items")

local exported = AH.ExportShoppingList({ name = "Raid Mats", items = { "Linen Cloth", "Wool Cloth" } })
ok(exported == '^Raid Mats^"Linen Cloth"^"Wool Cloth"', "export Auctionator string")

ok(AH.STARTER_LISTS[1].name == "Classic Week 1 Mats", "starter list Classic Week 1 Mats")
ok(AH.STARTER_LISTS[2].name == "WotLK Raid Consumes", "starter list WotLK Raid Consumes")

---------------------------------------------------------------------------
-- Mats vs Craft profit after 5% AH cut
---------------------------------------------------------------------------
-- 10 linen at 100c = 1000c mats. Crafted bolt sells for 2000c, 1 made.
-- Net after 5% = 1900. Profit = 900. Margin = 90%.
local craft = AH.ComputeCraftProfit(1000, 2000, 1)
ok(craft.matsCost == 1000, "craft mats cost")
ok(almost(craft.netSale, 1900), "craft net sale after 5% AH cut")
ok(almost(craft.profit, 900), "craft net profit")
ok(almost(craft.margin, 90), "craft margin %")
ok(almost(craft.profitPerCraft, 900), "profit per craft")

-- Recipe that makes 2: unit buyout 500, mats 400
-- gross 1000, net 950, profit 550
local craft2 = AH.ComputeCraftProfit(400, 500, 2)
ok(almost(craft2.gross, 1000), "multi-make gross")
ok(almost(craft2.netSale, 950), "multi-make net after cut")
ok(almost(craft2.profit, 550), "multi-make profit")

---------------------------------------------------------------------------
-- Invest opportunities
---------------------------------------------------------------------------
local itemsDb = {
    ["2589"] = { name = "Linen Cloth", currentMin = 70, prevMin = 100, avgPrice = 100, deltaPct = -30, vendorPrice = 13 },
    ["2592"] = { name = "Wool Cloth", currentMin = 50, prevMin = 50, avgPrice = 52, deltaPct = 0, vendorPrice = 80 },
    ["4306"] = { name = "Silk Cloth", currentMin = 200, prevMin = 100, avgPrice = 120, deltaPct = 100, vendorPrice = 150 },
    ["14047"] = { name = "Runecloth", currentMin = 90, prevMin = 100, avgPrice = 95, deltaPct = -10, vendorPrice = 40 },
}
local found = AH.DetectInvestOpportunities(itemsDb, { dipThreshold = 20 })
ok(#found.dips == 1 and found.dips[1].name == "Linen Cloth", "dip detected at -30% / 30% below avg")
ok(#found.vendorFlips == 1 and found.vendorFlips[1].name == "Wool Cloth", "vendor flip when AH < vendor")
ok(found.vendorFlips[1].profit == 30, "vendor flip profit")
ok(#found.movers >= 2, "biggest movers include items with deltaPct")
ok(found.movers[1].name == "Silk Cloth", "largest mover is +100% silk")

-- Threshold is configurable: -10% runecloth is not a dip at 20, but is at 10.
local found10 = AH.DetectInvestOpportunities(itemsDb, { dipThreshold = 10 })
local sawRune = false
for _, d in ipairs(found10.dips) do
    if d.name == "Runecloth" then sawRune = true end
end
ok(sawRune, "configurable dip threshold catches -10%")

local gearDb = {
    ["2592"] = { name = "Wool Cloth", currentMin = 50, vendorPrice = 80, itemClass = "Trade Goods" },
    ["1710"] = { name = "Greater Healing Potion", currentMin = 40, vendorPrice = 90, itemClass = "Consumable" },
    ["6349"] = { name = "Formula: Enchant", currentMin = 100, vendorPrice = 250, itemClass = "Recipe" },
    ["19019"] = { name = "Thunderfury", currentMin = 1000, vendorPrice = 5000, itemClass = "Weapon" },
    ["12640"] = { name = "Lionheart Helm", currentMin = 800, vendorPrice = 2000, itemClass = "Armor" },
}
local gearFound = AH.DetectInvestOpportunities(gearDb, { dipThreshold = 20 })
local flipNames = {}
for _, flip in ipairs(gearFound.vendorFlips) do
    flipNames[flip.name] = true
end
ok(flipNames["Wool Cloth"] and flipNames["Greater Healing Potion"] and flipNames["Formula: Enchant"], "vendor flips keep Trade Goods, Consumables, and Recipes")
ok(not flipNames["Thunderfury"] and not flipNames["Lionheart Helm"], "vendor flips exclude Weapon and Armor BoEs")
ok(#gearFound.vendorFlips == 3, "vendor flips list contains only non-gear items")

---------------------------------------------------------------------------
-- Price change log, snapshot cap, biggest changes ranking
---------------------------------------------------------------------------
local realm = AH.GetRealmDB()
realm.items = {}
realm.changeLog = {}

AH.CommitItemSnapshot(2589, { currentMin = 10000, numAuctions = 4, lastScanTime = 1000, name = "Linen Cloth" })
ok(#realm.changeLog == 0, "first scan does not log a change")
ok(realm.items["2589"].snapshots and #realm.items["2589"].snapshots == 1, "first snapshot stored")

AH.CommitItemSnapshot(2589, { currentMin = 10000, numAuctions = 4, lastScanTime = 1100, name = "Linen Cloth" })
ok(#realm.changeLog == 0, "unchanged price is not logged")

AH.CommitItemSnapshot(2589, { currentMin = 8000, numAuctions = 6, lastScanTime = 1200, name = "Linen Cloth" })
ok(#realm.changeLog == 1, "real min-buyout change is logged")
local entry = realm.changeLog[1]
ok(entry.itemKey == "2589", "change log stores itemKey")
ok(entry.name == "Linen Cloth", "change log stores name")
ok(entry.oldPrice == 10000 and entry.newPrice == 8000, "change log stores old/new price")
ok(entry.deltaCopper == -2000, "change log stores deltaCopper")
ok(almost(entry.deltaPct, -20), "change log stores deltaPct")
ok(entry.time == 1200, "change log stores timestamp")
ok(entry.numAuctions == 6, "change log stores numAuctions")

AH.CommitItemSnapshot(4306, { currentMin = 5000, numAuctions = 2, lastScanTime = 1300, name = "Silk Cloth" })
AH.CommitItemSnapshot(4306, { currentMin = 7500, numAuctions = 2, lastScanTime = 1400, name = "Silk Cloth" })
ok(#realm.changeLog == 2, "second item change appended")

-- Cap at 500 newest entries.
realm.changeLog = {}
for i = 1, 520 do
    AH.RecordPriceChange(realm, "1", "Test", 100, 100 + i, 1, i)
end
ok(#realm.changeLog == 500, "changeLog caps at 500")
ok(realm.changeLog[1].time == 21, "changeLog drops the oldest entries")
ok(realm.changeLog[500].time == 520, "changeLog keeps the newest entry")

local newest = AH.ChangeLogNewestFirst(realm.changeLog)
ok(newest[1].time == 520 and newest[#newest].time == 21, "price log displays newest first")

AH.ClearChangeLog(realm)
ok(#realm.changeLog == 0, "ClearChangeLog empties the log")

-- Per-item timestamped snapshots cap at 30; rolling price history stays at 14.
local snapItem = {}
for i = 1, 35 do
    AH.ApplyItemSnapshot(snapItem, { currentMin = 2000 + i, lastScanTime = 2000 + i, numAuctions = i })
end
ok(#snapItem.snapshots == 30, "per-item snapshots cap at 30")
ok(snapItem.snapshots[1].price == 2006, "oldest kept snapshot is scan 6")
ok(snapItem.snapshots[30].price == 2035, "newest snapshot is scan 35")
ok(#snapItem.history == 14, "rolling average history stays at 14")

local rankItems = {
    ["1"] = { name = "Drop A", prevMin = 100, currentMin = 50, deltaPct = -50, lastScanTime = 10 },
    ["2"] = { name = "Drop B", prevMin = 100, currentMin = 80, deltaPct = -20, lastScanTime = 11 },
    ["3"] = { name = "Spike A", prevMin = 100, currentMin = 180, deltaPct = 80, lastScanTime = 12 },
    ["4"] = { name = "Spike B", prevMin = 100, currentMin = 110, deltaPct = 10, lastScanTime = 13 },
    ["5"] = { name = "Flat", prevMin = 100, currentMin = 100, deltaPct = 0, lastScanTime = 14 },
}
local drops = AH.RankBiggestChanges(rankItems, "drops")
ok(#drops == 2 and drops[1].name == "Drop A" and drops[2].name == "Drop B", "biggest drops ranked by largest % drop")
local spikes = AH.RankBiggestChanges(rankItems, "spikes")
ok(#spikes == 2 and spikes[1].name == "Spike A" and spikes[2].name == "Spike B", "biggest spikes ranked by largest % spike")
local allMoves = AH.RankBiggestChanges(rankItems, "all")
ok(#allMoves == 4, "all moves excludes unchanged items")
ok(allMoves[1].name == "Spike A", "all moves ranks by largest absolute % change")
ok(allMoves[2].name == "Drop A", "all moves second is the -50% drop")

---------------------------------------------------------------------------
-- Column alignment: headers and rows share x offsets, no overlap/clip
---------------------------------------------------------------------------
ok(AH.COL ~= nil, "column layouts exist")
for name, layout in pairs(AH.COL) do
    local aligned, err = AH.ColumnLayoutsAligned(layout)
    ok(aligned, "layout " .. name .. " aligned (" .. tostring(err) .. ")")
end
ok(AH.COL.sellComp.row[3] == AH.COL.sellComp.header[3], "competing Unit row matches header")
ok(AH.COL.sellComp.row[4] == AH.COL.sellComp.header[4], "competing Seller row matches header")
ok(AH.COL.sellComp.widths[3] >= 110, "competing Unit column has room for gold strings")
ok(AH.COL.sellBag.row[4] + AH.COL.sellBag.widths[4] <= AH.COL.sellBag.clipRight, "bag % column fits in the scroll area")
ok(AH.COL.sellBag.header[4] == 300, "bag % header sits inside the pane")
ok(AH.COL.investResets ~= nil, "invest reset layout exists")
ok(AH.COL.investResets.header[1] == AH.COL.investResets.row[1], "reset Item header matches row")

---------------------------------------------------------------------------
-- Market depth aggregation and reset calculator
---------------------------------------------------------------------------
local listings = {
    { itemId = 2589, name = "Linen Cloth", unit = 100, count = 5, buyout = 500, owner = "Ann" },
    { itemId = 2589, name = "Linen Cloth", unit = 100, count = 3, buyout = 300, owner = "Bob" },
    { itemId = 2589, name = "Linen Cloth", unit = 150, count = 10, buyout = 1500, owner = "Ann" },
    { itemId = 2589, name = "Linen Cloth", unit = 200, count = 4, buyout = 800, owner = "Cara" },
}
local depthBuilt = AH.BuildDepthFromListings(listings)
local linen = depthBuilt[2589]
ok(linen ~= nil, "depth snapshot built for linen")
ok(#linen.tiers == 3, "depth aggregates three price tiers")
ok(linen.tiers[1].unit == 100 and linen.tiers[1].qty == 8 and linen.tiers[1].count == 2, "lowest tier sums qty and auction count")
ok(linen.tiers[2].unit == 150 and linen.tiers[2].qty == 10, "second tier qty")
ok(linen.totalQty == 22, "totalQty sums all listed units")
ok(linen.sellers == 3, "distinct seller count")

-- Cap tiers at 25.
local many = {}
for i = 1, 30 do
    many[#many + 1] = { itemId = 1, name = "Ore", unit = 100 + i, count = 1, buyout = 100 + i, owner = "A" }
end
local capped = AH.BuildDepthFromListings(many)[1]
ok(#capped.tiers == 25, "depth tiers cap at 25")
ok(capped.tiers[1].unit == 101, "capped tiers keep the cheapest walls")

local reset = AH.CalcReset(linen.tiers, 150)
ok(reset.unitsToBuy == 8, "CalcReset buys units strictly below target")
ok(reset.totalCost == 800, "CalcReset totalCost is exact copper")
ok(reset.newFloor == 150, "CalcReset newFloor is the next tier")
ok(reset.netRevenue == math.floor(8 * 150 * 0.95), "CalcReset netRevenue applies 5% AH cut")
ok(reset.netProfit == reset.netRevenue - 800, "CalcReset netProfit")
ok(almost(reset.roiPct, (reset.netProfit / 800) * 100), "CalcReset roiPct")

local best = AH.FindBestReset(linen.tiers, 180)
ok(best ~= nil, "FindBestReset detects a natural wall")
ok(best.unitsToBuy > 0 and best.netProfit > 0, "best reset is profitable")
ok(best.roiPct >= 15, "best reset meets 15% ROI floor")
ok(best.newFloor == 150 or best.newFloor == 180 or best.newFloor == 200, "best reset lands on a wall or average")

-- Unprofitable / thick walls should be rejected.
local thick = {
    { unit = 100, qty = 80, count = 8, cost = 8000 },
    { unit = 110, qty = 80, count = 8, cost = 8800 },
}
ok(AH.FindBestReset(thick, 110) == nil, "FindBestReset skips thick unattractive walls")

local depthMap = {
    ["2589"] = linen,
    ["2592"] = {
        name = "Wool Cloth",
        totalQty = 6,
        sellers = 1,
        tiers = {
            { unit = 200000, qty = 2, count = 1, cost = 400000 },
            { unit = 400000, qty = 4, count = 1, cost = 1600000 },
        },
    },
}
local allResets = AH.CollectResets(depthMap, {}, nil)
ok(#allResets >= 1, "CollectResets finds at least one reset")
local cheap = AH.CollectResets(depthMap, {}, 1000000) -- 100g
for _, row in ipairs(cheap) do
    ok(row.totalCost <= 1000000, "max-budget filter keeps only affordable resets")
end

-- Wool reset: buy 2 at 20g = 40g, floor 40g, revenue floor(2*400000*0.95)=760000, profit 360000, ROI 90%.
local woolReset = AH.CalcReset(depthMap["2592"].tiers, 400000)
ok(woolReset.totalCost == 400000, "wool reset cost is 40g")
local under40g = AH.CollectResets({ ["2592"] = depthMap["2592"] }, {}, 300000)
ok(#under40g == 0, "budget below reset cost filters the wool reset out")
local over40g = AH.CollectResets({ ["2592"] = depthMap["2592"] }, {}, 500000)
ok(#over40g == 1 and over40g[1].name == "Wool Cloth", "budget above reset cost keeps the wool reset")

ok(AH.ParseMoney("8g 50s") == 85000, "ParseMoney gold/silver")
ok(AH.ParseMoney("8.5") == 85000, "ParseMoney decimal gold")

---------------------------------------------------------------------------
-- Non-consumable sell queue: filters + vendor-safe undercut
---------------------------------------------------------------------------
ok(AH.IsEligibleNonConsumable({ itemId = 1, name = "Dreamfoil", itemType = "Trade Goods", rarity = 1 }) == true, "trade goods are eligible")
ok(AH.IsEligibleNonConsumable({ itemId = 2, name = "Flask", itemType = "Consumable", rarity = 1 }) == false, "consumables are excluded")
ok(AH.IsEligibleNonConsumable({ itemId = 3, name = "Broken Fang", itemType = "Miscellaneous", rarity = 0 }) == false, "grey items are excluded")
ok(AH.IsEligibleNonConsumable({ itemId = 4, name = "Quest Note", itemType = "Quest", rarity = 1 }) == false, "quest items are excluded")
ok(AH.IsEligibleNonConsumable({ itemId = 5, name = "Bound Helm", itemType = "Armor", rarity = 3, soulbound = true }) == false, "soulbound items are excluded")
ok(AH.IsEligibleNonConsumable({ itemId = 6, name = "BoE Chest", itemType = "Armor", rarity = 2 }) == true, "BoE gear is eligible")

ok(AH.VendorSafeFloor(95) == 100, "vendor floor ceil(95/0.95) = 100")
ok(AH.VendorSafeFloor(100) == math.ceil(100 / 0.95), "vendor floor uses ceil(vendor/0.95)")

local safe = AH.SafeSellUnit(10000, 50, { undercutMode = "copper", undercutCopper = 1 })
ok(safe == 9999, "undercut 1c from 1g market")
local floored = AH.SafeSellUnit(80, 100, { undercutMode = "copper", undercutCopper = 1 })
ok(floored == math.ceil(100 / 0.95), "never posts below vendor-safe floor")
ok(floored * 0.95 >= 100, "floor still beats vendor after 5% AH cut")

local bag = {
    { itemId = 13463, name = "Dreamfoil", itemType = "Trade Goods", rarity = 1, count = 20, maxStack = 20, vendorPrice = 50 },
    { itemId = 13446, name = "Major Healing Potion", itemType = "Consumable", rarity = 1, count = 5, maxStack = 5, vendorPrice = 100 },
    { itemId = 7073, name = "Broken Fang", itemType = "Miscellaneous", rarity = 0, count = 8, maxStack = 10, vendorPrice = 12 },
    { itemId = 1234, name = "Soulbound Blade", itemType = "Weapon", rarity = 3, soulbound = true, count = 1, maxStack = 1, vendorPrice = 2000 },
    { itemId = 43102, name = "Frozen Orb", itemType = "Trade Goods", rarity = 3, count = 2, maxStack = 20, vendorPrice = 0 },
}
local prices = { [13463] = 12000, ["Frozen Orb"] = 500000 }
local queue = AH.BuildNonConsumablePostQueue(bag, prices, { undercutMode = "copper", undercutCopper = 1 })
ok(#queue == 2, "queue keeps only eligible priced non-consumables")
ok(queue[1].name == "Dreamfoil" and queue[1].stack == 20 and queue[1].stacks == 1, "Dreamfoil posts as one stack of 20")
ok(queue[1].unitPrice == 11999, "Dreamfoil undercuts live/saved min by 1c")
ok(queue[1].buyout == 11999 * 20, "Dreamfoil stack buyout")
ok(queue[2].name == "Frozen Orb" and queue[2].unitPrice == 499999, "Frozen Orb uses name price lookup and undercut")

---------------------------------------------------------------------------
-- Auto-open with the Auction House
---------------------------------------------------------------------------
GokoxAHDB.options = GokoxAHDB.options or {}
GokoxAHDB.options.autoOpen = true
ok(AH.AutoOpenEnabled() == true, "autoOpen defaults on")

local ui = { shown = false, loaded = false, raised = false }
function ui.LoadCore() ui.loaded = true; return true end
function ui.IsUIShown() return ui.shown end
function ui.ShowUI() ui.shown = true end
function ui.HideUI() ui.shown = false end
function ui.RaiseAboveAuctionFrame() ui.raised = true end

AH.autoOpened = false
ok(AH.HandleAuctionHouseShow(ui) == true, "AUCTION_HOUSE_SHOW auto-opens")
ok(ui.loaded and ui.shown and ui.raised, "auto-open loads core, shows, and raises the window")
ok(AH.autoOpened == true, "auto-open marks the window as auto-opened")
ok(AH.HandleAuctionHouseClosed(ui) == true, "AUCTION_HOUSE_CLOSED hides an auto-opened window")
ok(ui.shown == false, "auto-opened window is hidden after AH close")

ui.shown = true
AH.autoOpened = false
ok(AH.HandleAuctionHouseShow(ui) == true, "AH show keeps an already open /gah window")
ok(AH.autoOpened == false, "pre-opened window is not marked auto-opened")
ok(AH.HandleAuctionHouseClosed(ui) == false, "AH close leaves a /gah window open")
ok(ui.shown == true, "/gah window stays open after AH close")

GokoxAHDB.options.autoOpen = false
ui.shown = false
ok(AH.HandleAuctionHouseShow(ui) == false, "autoOpen=false skips automatic show")
ok(ui.shown == false, "window stays closed when auto-open is disabled")
ui.ShowUI()
ok(ui.shown == true, "AuctionFrame button / ShowUI can still reopen at the AH")

---------------------------------------------------------------------------
-- WotLK 3.3.5a QueryAuctionItems argument order + exact-name filter
---------------------------------------------------------------------------
local paged = AH.AuctionQueryArgs("", 2, false)
ok(#paged == 10, "paged query uses 10 arguments")
ok(paged[1] == "", "paged query name is arg 1")
ok(paged[7] == 2, "paged query page is arg 7")
ok(paged[8] == nil, "paged query isUsable is nil (arg 8)")
ok(paged[9] == nil, "paged query qualityIndex is nil, not 0 (arg 9)")
ok(paged[4] == nil and paged[5] == nil and paged[6] == nil, "unused class/slot filters are nil")
ok(paged[10] == false, "paged query getAll is arg 10")

local getAll = AH.AuctionQueryArgs("", 0, true)
ok(#getAll == 10, "getAll query uses 10 arguments")
ok(getAll[7] == 0, "getAll query page is arg 7")
ok(getAll[10] == true, "getAll query getAll is arg 10")

local itemQ = AH.AuctionQueryArgs("Dreamfoil", 0, false)
ok(itemQ[1] == "Dreamfoil" and itemQ[7] == 0 and itemQ[10] == false, "item query keeps 3.3.5a arg order")

local classQ = AH.AuctionQueryArgs("", 0, false, 6)
ok(classQ[5] == 6, "category query puts classIndex 6 in arg 5")
ok(classQ[2] == nil and classQ[3] == nil and classQ[4] == nil, "category query leaves level/slot filters nil")
ok(classQ[6] == nil and classQ[8] == nil and classQ[9] == nil, "category query leaves unused filters nil")
ok(classQ[7] == 0 and classQ[10] == false, "category query stays on page 0 without getAll")

local vendorClasses = AH.VendorFlipClassIndices()
local vendorSet = {}
for _, idx in ipairs(vendorClasses) do vendorSet[idx] = true end
ok(not vendorSet[1] and not vendorSet[2] and not vendorSet[12], "VendorFlipClassIndices excludes Weapon, Armor, and Quest")
ok(vendorSet[3] and vendorSet[4] and vendorSet[5] and vendorSet[6], "VendorFlipClassIndices includes Container, Consumable, Glyph, Trade Goods")
ok(vendorSet[7] and vendorSet[8] and vendorSet[9] and vendorSet[10] and vendorSet[11], "VendorFlipClassIndices includes Projectile, Quiver, Recipe, Gem, Miscellaneous")
ok(#vendorClasses == 9, "VendorFlipClassIndices returns the 9 vendor-item categories")

local mixed = {
    { name = "Dreamfoil" },
    { name = "Dreamfoil Blade" },
    { name = "dreamfoil" },
    { name = "Icecap" },
}
local exact = AH.FilterExactName(mixed, "Dreamfoil")
ok(#exact == 2, "exact-name filter keeps only Dreamfoil rows")
ok(exact[1].name == "Dreamfoil" and exact[2].name == "dreamfoil", "exact-name filter is case-insensitive")

local scannerSrc = io.open("GokoxAH_Core/Scanner.lua", "r"):read("*a")
ok(not scannerSrc:find("page or 0, nil, nil, getAll", 1, true), "Scanner.lua does not use the post-7.0.3 QueryAuctionItems signature")
ok(scannerSrc:find("SendAuctionQuery", 1, true) ~= nil, "Scanner.lua sends queries through the 3.3.5a helper")
ok(scannerSrc:find("CanQueryAuction", 1, true) ~= nil, "Scanner.lua throttles with CanSendAuctionQuery")
ok(scannerSrc:find("StopScan", 1, true) ~= nil, "Scanner.lua exposes StopScan")
ok(scannerSrc:find("PageNeedsRetry", 1, true) ~= nil, "Scanner.lua retries incomplete pages")

---------------------------------------------------------------------------
-- Soulbound tooltip filter, ETA state, auto-undercut sell quote
---------------------------------------------------------------------------
ok(AH.TooltipLineIsBound("Soulbound") == true, "Soulbound line is bound")
ok(AH.TooltipLineIsBound("Quest Item") == true, "Quest Item line is bound")
ok(AH.TooltipLineIsBound("Conjured Item") == true, "Conjured Item line is bound")
ok(AH.TooltipLineIsBound("Binds to account") == true, "Bind to Account line is bound")
ok(AH.TooltipLineIsBound("Binds when equipped") == false, "BoE line stays sellable")
ok(AH.TooltipLinesAreBound({ "Dreamfoil", "Binds when equipped" }) == false, "BoE tooltip is not bound")
ok(AH.TooltipLinesAreBound({ "Hearthstone", "Soulbound" }) == true, "soulbound tooltip is bound")

ok(AH.IsAuctionableBagItem({ link = "item:1", count = 1, tooltipLines = { "Binds when equipped" } }) == true, "unbound BoE is auctionable")
ok(AH.IsAuctionableBagItem({ link = "item:1", count = 1, tooltipLines = { "Soulbound" } }) == false, "soulbound bag item is rejected")
ok(AH.IsAuctionableBagItem({ link = "item:1", count = 1, damaged = true, tooltipLines = {} }) == false, "damaged item is rejected")
ok(AH.IsAuctionableBagItem({ link = "item:1", count = 1, locked = true, tooltipLines = {} }) == false, "locked slot is rejected")
ok(AH.IsAuctionableBagItem({ count = 0 }) == false, "empty slot is rejected")

ok(AH.FormatETA(12) == "12s", "ETA formats seconds")
ok(AH.FormatETA(75) == "1m 15s", "ETA formats minutes")
ok(AH.ScanETA(2, 10, 1.5) == 12, "ETA uses remaining queries times average")
local status = AH.ScanStatusText({ running = true, kind = "page", label = "Full scan", page = 3, pages = 12, eta = 18 })
ok(status:find("Page 3 / 12", 1, true) ~= nil, "status shows Page X / Y")
ok(status:find("18s", 1, true) ~= nil, "status shows ETA")
local itemStatus = AH.ScanStatusText({ running = true, kind = "item", label = "Scanning Dreamfoil", eta = 2 })
ok(itemStatus:find("Scanning Dreamfoil", 1, true) ~= nil, "item scan status names the item")
local itemPages = AH.ScanStatusText({ running = true, kind = "item", label = "Scanning Potion of Speed", page = 2, pages = 5, eta = 2 })
ok(itemPages:find("Page 2 / 5", 1, true) ~= nil, "item scan status shows page progress")
local queuePages = AH.ScanStatusText({ running = true, kind = "queue", label = "Scanning Potion of Speed", index = 1, total = 3, page = 2, pages = 4, eta = 3 })
ok(queuePages:find("Page 2 / 4", 1, true) ~= nil, "queue scan status shows page progress")

local grouped = AH.GroupCompetition({
    { name = "Dreamfoil", count = 20, unit = 1000, buyout = 20000, owner = "Ann" },
    { name = "Dreamfoil", count = 20, unit = 1000, buyout = 20000, owner = "Bob" },
    { name = "Dreamfoil", count = 5, unit = 900, buyout = 4500, owner = "Gokox" },
}, "Gokox")
ok(#grouped == 2, "competition groups by unit and stack")
ok(grouped[1].unit == 900 and grouped[1].yours == true, "own cheapest group is highlighted")
ok(grouped[2].available == 40, "grouped available count sums stacks")

local quote = AH.ComputeSellQuote(10000, 12000, 50, { undercutMode = "copper", undercutCopper = 1 })
ok(quote.unit == 9999 and quote.source == "live", "live lowest undercuts by 1c")
local fallback = AH.ComputeSellQuote(0, 8000, 50, { undercutMode = "copper", undercutCopper = 1 })
ok(fallback.source == "saved" and fallback.unit == 7999, "zero auctions fall back to saved market")
local vendorQuote = AH.ComputeSellQuote(0, 0, 100, { undercutMode = "copper", undercutCopper = 1, vendorMultiplier = 4 })
ok(vendorQuote.source == "none" and vendorQuote.unit == 0 and vendorQuote.market == 0, "no market never invents a 4x vendor price")
ok(vendorQuote.noPrice == true, "no-market quote is marked noPrice")

ok(AH.PageNeedsRetry({ { name = nil } }, false) == true, "nil item name needs retry")
ok(AH.PageNeedsRetry({ { name = "Dreamfoil", owner = nil } }, true) == true, "nil owner needs retry on item scans")
ok(AH.PageNeedsRetry({ { name = "Dreamfoil", owner = "Ann" } }, true) == false, "complete row does not retry")

---------------------------------------------------------------------------
-- Price guardrails and smart scans
---------------------------------------------------------------------------
ok(AH.VendorFloorPrice(95) == 100, "vendor floor ceil(vendor / 0.95)")
ok(AH.IsBetterVendored(100, 95, { vendorFloor = true }) == true, "live min at vendor floor is better vendored")
ok(AH.IsBetterVendored(200, 95, { vendorFloor = true }) == false, "live min above vendor floor is sellable")
ok(AH.IsBetterVendored(100, 95, { vendorFloor = false }) == false, "vendor floor can be disabled")

local baitAuctions = {
    { unit = 1000, count = 1 },
    { unit = 10000, count = 20 },
    { unit = 10100, count = 20 },
}
local normal, skipped = AH.DetectBait(baitAuctions, 10000, { baitPct = 50 })
ok(skipped == true, "bait detector skips a 1000c listing under 50% of avg")
ok(normal == 10000, "bait detector undercuts the first normal listing")

local crashGuard = AH.ApplySellGuardrails({ { unit = 5000, count = 1 } }, 10000, 50, 5000, { crashPct = 35, undercutMode = "copper", undercutCopper = 1 })
ok(crashGuard.crash == true, "35%+ below avg is flagged as a crash")
local safeGuard = AH.ApplySellGuardrails({ { unit = 9000, count = 1 } }, 10000, 50, 9000, { crashPct = 35, undercutMode = "copper", undercutCopper = 1 })
ok(safeGuard.crash == false, "price near average is not a crash")

local vendQueue = AH.BuildNonConsumablePostQueue({
    { itemId = 1, name = "Grey Ore", itemType = "Trade Goods", rarity = 1, count = 5, maxStack = 20, vendorPrice = 1000 },
}, { [1] = 900 }, { vendorFloor = true, undercutMode = "copper", undercutCopper = 1 })
ok(#vendQueue == 0, "Post Non-Cons skips items at or below vendor floor")

ok(AH.GetAllCooldownLeft(1000, 1000 + 166, false, 900) == 734, "getAll cooldown counts down from persisted stamp")
ok(AH.FormatGetAllStatus(0) == "Full Scan Ready", "ready status when cooldown is done")
ok(AH.FormatGetAllStatus(734) == "Full Scan (12m 14s)", "cooldown status shows minutes and seconds")
ok(AH.GetAllCooldownLeft(1000, 2000, true, 900) == 0, "CanSendAuctionQuery canQueryAll clears the cooldown")

ok(AH.IsStaleScan(1000, 1000 + 24 * 60 * 60 + 1) == true, "scan older than 24h is stale")
ok(AH.IsStaleScan(1000, 1000 + 60) == false, "recent scan is not stale")

---------------------------------------------------------------------------
-- v2.2.0: never post from 4x vendor, skip unpriced items, G/S/C money
---------------------------------------------------------------------------
local potionGuard = AH.ApplySellGuardrails({}, nil, 2500, nil, { undercutMode = "copper", undercutCopper = 1, vendorFloor = true })
ok(potionGuard.unit == 0 and potionGuard.market == 0 and potionGuard.source == "none", "ApplySellGuardrails returns none when Potion of Speed has no AH price")
ok(potionGuard.noPrice == true, "ApplySellGuardrails marks missing AH price as noPrice")
ok(potionGuard.unit ~= 10000, "ApplySellGuardrails never falls back to 4x vendor (1g)")

local potionQuote = AH.ComputeSellQuote(0, 0, 2500, { undercutMode = "copper", undercutCopper = 1, vendorMultiplier = 4 })
ok(potionQuote.unit == 0 and potionQuote.source == "none" and potionQuote.market == 0, "ComputeSellQuote returns none instead of 4x vendor")

local unpricedQueueOpt = { undercutMode = "copper", undercutCopper = 1, vendorFloor = true, _skippedUnpriced = 0 }
local unpricedQueue = AH.BuildNonConsumablePostQueue({
    { itemId = 13463, name = "Dreamfoil", itemType = "Trade Goods", rarity = 1, count = 20, maxStack = 20, vendorPrice = 50 },
    { itemId = 43102, name = "Frozen Orb", itemType = "Trade Goods", rarity = 3, count = 2, maxStack = 20, vendorPrice = 0 },
}, { [13463] = 12000 }, unpricedQueueOpt)
ok(#unpricedQueue == 1 and unpricedQueue[1].name == "Dreamfoil", "BuildNonConsumablePostQueue skips unpriced items")
ok(unpricedQueueOpt._skippedUnpriced == 1, "BuildNonConsumablePostQueue reports skipped unpriced items")
ok(unpricedQueue[1].unitPrice ~= 200, "unpriced Frozen Orb is not posted at a vendor guess")

local g, s, c = AH.CopperToGSC(479999)
ok(g == 47 and s == 99 and c == 99, "CopperToGSC splits 479999 into 47g 99s 99c")
ok(AH.GSCToCopper(47, 99, 99) == 479999, "GSCToCopper joins 47g 99s 99c into 479999")
ok(AH.GSCToCopper(AH.CopperToGSC(9599980)) == 9599980, "G/S/C helpers round-trip a stack buyout")
local zg, zs, zc = AH.CopperToGSC(0)
ok(zg == 0 and zs == 0 and zc == 0, "zero copper stays 0g 0s 0c")

local freshEntries = {
    { name = "Dreamfoil", lastScanTime = 10000 },
    { name = "Icecap", lastScanTime = 10000 - 400 },
}
local toScan, fresh = AH.SplitFreshBatch(freshEntries, 10000, { skipFresh = true, freshSec = 300 })
ok(#fresh == 1 and fresh[1].name == "Dreamfoil", "skip-fresh keeps items scanned within 5 minutes")
ok(#toScan == 1 and toScan[1].name == "Icecap", "skip-fresh still scans stale batch items")
local allScan = AH.SplitFreshBatch(freshEntries, 10000, { skipFresh = false, freshSec = 300 })
ok(#allScan == 2, "skip-fresh can be disabled")

---------------------------------------------------------------------------
-- SellTab_SelectItem must call the local RefreshBagList, not a nil global
---------------------------------------------------------------------------
function AH.InitDB()
    GokoxAHDB.options = GokoxAHDB.options or {}
    return GokoxAHDB
end
function GetContainerNumSlots() return 0 end
AH.IsAuctionHouseOpen = function() return false end
AH.GetItemRecord = function() return nil end
AH.FormatMoney = AH.FormatMoney or function(c) return tostring(c or 0) end
AH.NetAfterCut = AH.NetAfterCut or function(g) return (g or 0) * 0.95 end

local function DummyBox()
    local text = "1"
    return {
        GetText = function() return text end,
        SetText = function(_, v) text = tostring(v) end,
    }
end
local function DummyFS()
    return { SetText = function() end }
end
AH.ui = AH.ui or {}
AH.ui.sell = {
    bagChild = { SetHeight = function() end },
    compChild = { SetHeight = function() end },
    stackBox = DummyBox(),
    stacksBox = DummyBox(),
    buyoutBox = DummyBox(),
    bidBox = DummyBox(),
    depositText = DummyFS(),
    netText = DummyFS(),
    guardText = DummyFS(),
    scanStatus = DummyFS(),
}
local selectOk, selectErr = pcall(AH.SellTab_SelectItem, {
    itemId = 13463,
    name = "Dreamfoil",
    link = "item:13463",
    count = 20,
    maxStack = 20,
    vendorPrice = 50,
})
ok(selectOk, "SellTab_SelectItem runs without nil RefreshBagList (" .. tostring(selectErr) .. ")")

---------------------------------------------------------------------------
-- Scanner pagination and Warmane full-scan handling
---------------------------------------------------------------------------
local clock = 0
function GetTime() return clock end
function AH.Print() end
function AH.Trim(s)
    s = tostring(s or "")
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local frames = {}
function CreateFrame()
    local f = { scripts = {}, events = {} }
    function f:RegisterEvent(ev) self.events[ev] = true end
    function f:SetScript(kind, fn) self.scripts[kind] = fn end
    function f:GetScript(kind) return self.scripts[kind] end
    frames[#frames + 1] = f
    return f
end

AuctionFrame = { IsShown = function() return true end }

local world = {
    canQuery = true,
    canAll = true,
    query = nil,
    listings = {},
    pageRows = {},
    batch = 0,
    total = 0,
}

function CanSendAuctionQuery()
    return world.canQuery, world.canAll
end

local function SlicePage(rows, page)
    local out = {}
    local startIndex = (page or 0) * 50 + 1
    for i = startIndex, math.min(startIndex + 49, #rows) do
        out[#out + 1] = rows[i]
    end
    return out, #rows
end

function QueryAuctionItems(name, _, _, _, classIndex, _, page, _, _, getAll)
    world.query = { name = name or "", page = page or 0, getAll = getAll and true or false, classIndex = classIndex }
    world.queries = world.queries or {}
    world.queries[#world.queries + 1] = world.query
    local rows = world.listings
    if name and name ~= "" then
        local filtered = {}
        for _, row in ipairs(world.listings) do
            if row.name == name then filtered[#filtered + 1] = row end
        end
        rows = filtered
    end
    if classIndex then
        local filtered = {}
        for _, row in ipairs(rows) do
            if row.classIndex == classIndex then filtered[#filtered + 1] = row end
        end
        rows = filtered
    end
    if getAll and world.fakeGetAll then
        world.pageRows, world.total = SlicePage(rows, 0)
        world.batch = #world.pageRows
        world.total = #rows
        return
    end
    if getAll and world.bulkGetAll then
        world.pageRows = rows
        world.batch = #rows
        world.total = #rows
        return
    end
    world.pageRows, world.total = SlicePage(rows, page or 0)
    world.batch = #world.pageRows
    world.total = #rows
end

function GetNumAuctionItems()
    return world.batch, world.total
end

function GetAuctionItemInfo(_, index)
    local row = world.pageRows[index]
    if not row then return nil end
    return row.name, row.texture or "icon", row.count, row.quality or 1, true, 1,
        row.minBid or 1, 1, row.buyout, 0, nil, row.owner or "Seller", 0, row.itemId, true
end

function GetAuctionItemLink(_, index)
    local row = world.pageRows[index]
    if not row then return nil end
    return "item:" .. tostring(row.itemId or 1)
end

dofile("GokoxAH_Core/Scanner.lua")

local scannerFrame = AH.Scanner.frame
local function PumpScan()
    local onUpdate = scannerFrame:GetScript("OnUpdate")
    if onUpdate then onUpdate() end
end
local function DeliverPage()
    local onEvent = scannerFrame:GetScript("OnEvent")
    if onEvent then onEvent(scannerFrame, "AUCTION_ITEM_LIST_UPDATE") end
end
local function DriveScan(maxSteps)
    maxSteps = maxSteps or 40
    for _ = 1, maxSteps do
        if not AH.IsScanning() then return true end
        PumpScan()
        if AH.Scanner.waiting then
            DeliverPage()
        elseif AH.Scanner.bulkHarvesting then
            PumpScan()
        end
        clock = clock + 0.3
    end
    return not AH.IsScanning()
end

local function MakePotionPages()
    local rows = {}
    -- Pages 0-1: expensive singles. Page 2: cheap stacks of 20 at 48g/unit.
    for i = 1, 100 do
        rows[#rows + 1] = {
            name = "Potion of Speed", itemId = 40211, count = 1,
            buyout = 530000, owner = "Seller" .. i,
        }
    end
    for i = 1, 20 do
        rows[#rows + 1] = {
            name = "Potion of Speed", itemId = 40211, count = 20,
            buyout = 9600000, owner = "Stacker" .. i,
        }
    end
    return rows
end

world.listings = MakePotionPages()
world.fakeGetAll = false
world.bulkGetAll = false
world.canAll = true
local itemMin, itemCount, itemDone = nil, 0, false
ok(AH.StartItemScan("Potion of Speed", function(_, auctions)
    itemCount = #(auctions or {})
    for _, a in ipairs(auctions or {}) do
        if a.unit and a.unit > 0 and (not itemMin or a.unit < itemMin) then
            itemMin = a.unit
        end
    end
end, function() itemDone = true end), "item scan starts")
ok(DriveScan(30), "multi-page item scan finishes")
ok(itemDone == true, "item scan fires completion after the last page")
ok(itemCount == 120, "item scan accumulates every page")
ok(itemMin == 480000, "item scan finds the 48g stack price on a later page")

world.listings = MakePotionPages()
for i = 1, 60 do
    world.listings[#world.listings + 1] = {
        name = "Dreamfoil", itemId = 13463, count = 20, buyout = 200000, owner = "Herb" .. i,
    }
end
local queueMins = {}
local queueDone = false
ok(AH.StartQueueScan({ "Potion of Speed", "Dreamfoil" }, function(name, auctions)
    local best
    for _, a in ipairs(auctions or {}) do
        if a.unit and a.unit > 0 and (not best or a.unit < best) then best = a.unit end
    end
    queueMins[name] = best
end, function() queueDone = true end), "queue scan starts")
ok(DriveScan(40), "multi-page queue scan finishes")
ok(queueDone == true, "queue scan completes both items")
ok(queueMins["Potion of Speed"] == 480000, "queue scan walks later Potion of Speed pages")
ok(queueMins["Dreamfoil"] == 10000, "queue scan records Dreamfoil unit price")

local fullRows = {}
for i = 1, 200 do
    fullRows[#fullRows + 1] = {
        name = "Linen Cloth", itemId = 2589, count = 20, buyout = 2000 + i, owner = "Cloth" .. i,
    }
end
world.listings = fullRows
world.fakeGetAll = true
world.bulkGetAll = false
world.canAll = true
local fakeDone, fakeOk = false, false
ok(AH.StartFullScan(function(okScan) fakeDone = true; fakeOk = okScan end), "fake getAll full scan starts")
ok(DriveScan(30), "fake getAll scan continues through later pages")
ok(fakeDone and fakeOk, "fake getAll scan finishes successfully")
ok(AH.Scanner.map[2589] and AH.Scanner.map[2589].numAuctions == 200, "fake getAll harvests all 200 auctions")

local bulkRows = {}
for i = 1, 1000 do
    bulkRows[#bulkRows + 1] = {
        name = "Copper Ore", itemId = 2770, count = 20, buyout = 4000, owner = "Miner" .. i,
    }
end
world.listings = bulkRows
world.fakeGetAll = false
world.bulkGetAll = true
world.canAll = true
local bulkDone, bulkOk = false, false
local bulkReads = 0
local origGetInfo = GetAuctionItemInfo
function GetAuctionItemInfo(list, index)
    bulkReads = bulkReads + 1
    return origGetInfo(list, index)
end
ok(AH.StartFullScan(function(okScan) bulkDone = true; bulkOk = okScan end), "bulk getAll scan starts")
PumpScan() -- send getAll
DeliverPage() -- detect bulk dump without reading 1000 rows in the event
ok(AH.Scanner.bulkHarvesting == true, "bulk getAll starts chunked harvest")
ok(bulkReads == 0, "bulk getAll does not read every row in the list-update event")
ok(DriveScan(20), "bulk getAll chunk harvest finishes")
ok(bulkDone and bulkOk, "bulk getAll scan finishes successfully")
ok(AH.Scanner.map[2770] and AH.Scanner.map[2770].numAuctions == 1000, "bulk getAll harvests all 1000 auctions")
ok(bulkReads >= 1000, "bulk getAll eventually reads every auction row")
GetAuctionItemInfo = origGetInfo

world.listings = fullRows
world.fakeGetAll = false
world.bulkGetAll = false
world.canAll = false
local pagedDone, pagedOk = false, false
ok(AH.StartFullScan(function(okScan) pagedDone = true; pagedOk = okScan end), "full scan starts when canQueryAll is false")
ok(DriveScan(30), "paged full scan finishes without getAll")
ok(pagedDone and pagedOk, "paged full scan succeeds when canQueryAll is false")
ok(AH.Scanner.map[2589] and AH.Scanner.map[2589].numAuctions == 200, "paged full scan harvests all 200 auctions")
ok(world.query and world.query.getAll == false, "canQueryAll=false uses paged queries")

local categoryRows = {}
for i = 1, 60 do
    categoryRows[#categoryRows + 1] = {
        name = "Linen Cloth", itemId = 2589, count = 20, buyout = 1400, owner = "Cloth" .. i, classIndex = 6,
    }
end
for i = 1, 20 do
    categoryRows[#categoryRows + 1] = {
        name = "Greater Healing Potion", itemId = 1710, count = 5, buyout = 500, owner = "Alch" .. i, classIndex = 4,
    }
end
for i = 1, 10 do
    categoryRows[#categoryRows + 1] = {
        name = "Lionheart Helm", itemId = 12640, count = 1, buyout = 100000, owner = "Smith" .. i, classIndex = 2,
    }
end
world.listings = categoryRows
world.fakeGetAll = false
world.bulkGetAll = false
world.canAll = false
world.queries = {}
local catDone, catOk = false, false
ok(AH.StartCategoryScan({ 6, 4 }, function(okScan) catDone = true; catOk = okScan end), "category scan starts")
ok(DriveScan(30), "category scan finishes across categories and pages")
ok(catDone and catOk, "category scan completes successfully")
ok(AH.Scanner.map[2589] and AH.Scanner.map[2589].numAuctions == 60, "category scan harvests both Trade Goods pages")
ok(AH.Scanner.map[1710] and AH.Scanner.map[1710].numAuctions == 20, "category scan harvests the Consumable category")
ok(AH.Scanner.map[12640] == nil, "category scan does not harvest Armor when that class is omitted")
local sawTrade, sawConsumable, sawArmor = false, false, false
local tradePages = {}
for _, q in ipairs(world.queries or {}) do
    if q.classIndex == 6 then sawTrade = true; tradePages[q.page or 0] = true end
    if q.classIndex == 4 then sawConsumable = true end
    if q.classIndex == 2 then sawArmor = true end
end
ok(sawTrade and tradePages[0] and tradePages[1], "category scan pages through Trade Goods")
ok(sawConsumable, "category scan queries the Consumable category")
ok(not sawArmor, "category scan never queries Armor")
local realm = AH.GetRealmDB()
ok(realm.items["2589"] and realm.items["2589"].currentMin == 70, "category scan commits Trade Goods prices")
ok(realm.items["1710"] and realm.items["1710"].itemClass == "Consumable", "category scan stores itemClass from the scanned category")

local function localFunctionNames(path)
    local names = {}
    local f = io.open(path, "r")
    local body = f:read("*a")
    f:close()
    for name in string.gmatch(body, "\nlocal function ([%w_]+)") do
        names[name] = true
    end
    for name in string.gmatch(body, "\nlocal ([%w_]+)%s*=") do
        names[name] = true
    end
    return names
end

local addonLua = {
    "GokoxAH/GokoxAH.lua",
    "GokoxAH/AutoOpen.lua",
    "GokoxAH_Core/Pricing.lua",
    "GokoxAH_Core/Guardrails.lua",
    "GokoxAH_Core/AuctionAPI.lua",
    "GokoxAH_Core/BagFilter.lua",
    "GokoxAH_Core/Depth.lua",
    "GokoxAH_Core/Columns.lua",
    "GokoxAH_Core/Scanner.lua",
    "GokoxAH_Core/ShoppingImport.lua",
    "GokoxAH_Core/SellTab.lua",
    "GokoxAH_Core/BuyTab.lua",
    "GokoxAH_Core/CancelTab.lua",
    "GokoxAH_Core/CraftTab.lua",
    "GokoxAH_Core/InvestTab.lua",
    "GokoxAH_Core/UI.lua",
}
for _, path in ipairs(addonLua) do
    local listing = ""
    local pipe = io.popen("luac5.1 -l " .. path)
    if pipe then
        listing = pipe:read("*a") or ""
        pipe:close()
    end
    local locals = localFunctionNames(path)
    local bad = {}
    for g in string.gmatch(listing, "GETGLOBAL%s+%d+%s+%-%d+%s+; ([%w_]+)") do
        if locals[g] then bad[#bad + 1] = g end
    end
    -- Also catch chunk locals referenced before declaration via GETGLOBAL of that name.
    ok(#bad == 0, path .. " has no GETGLOBAL of a local (" .. table.concat(bad, ",") .. ")")
end
ok(rawget(_G, "RefreshBagList") == nil, "RefreshBagList is not an accidental global")
ok(rawget(_G, "liveMins") == nil, "liveMins is not an accidental global")

---------------------------------------------------------------------------
-- Static scan: zero Retail / Cataclysm APIs
---------------------------------------------------------------------------
local forbidden = {
    "C_AuctionHouse",
    "C_TradeSkillUI",
    "C_Timer",
    "SetColorTexture",
    "BackdropTemplate",
}

local function scanFile(path)
    local f = io.open(path, "r")
    if not f then
        ok(false, "could not open " .. path)
        return
    end
    local body = f:read("*a")
    f:close()
    for _, token in ipairs(forbidden) do
        ok(not string.find(body, token, 1, true), path .. " must not use " .. token)
    end
end

local files = {
    "GokoxAH/GokoxAH.lua",
    "GokoxAH/AutoOpen.lua",
    "GokoxAH_Core/Pricing.lua",
    "GokoxAH_Core/Guardrails.lua",
    "GokoxAH_Core/AuctionAPI.lua",
    "GokoxAH_Core/BagFilter.lua",
    "GokoxAH_Core/Depth.lua",
    "GokoxAH_Core/Columns.lua",
    "GokoxAH_Core/Scanner.lua",
    "GokoxAH_Core/ShoppingImport.lua",
    "GokoxAH_Core/SellTab.lua",
    "GokoxAH_Core/BuyTab.lua",
    "GokoxAH_Core/CancelTab.lua",
    "GokoxAH_Core/CraftTab.lua",
    "GokoxAH_Core/InvestTab.lua",
    "GokoxAH_Core/UI.lua",
    "GokoxHub/GokoxHub.lua",
}
for _, path in ipairs(files) do
    scanFile(path)
end

print(string.format("GokoxAH harness: %d passed, %d failed", passed, failed))
if failed > 0 then
    os.exit(1)
end
