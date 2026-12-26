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

dofile("GokoxAH_Core/Pricing.lua")
dofile("GokoxAH_Core/ShoppingImport.lua")

local AH = GokoxAH
ok(AH ~= nil, "GokoxAH table exists")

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
    "GokoxAH_Core/Pricing.lua",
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
