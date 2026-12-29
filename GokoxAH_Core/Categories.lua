--[[
  Gokox AH v3.1 item categories for the Post All Note column and Note filter.
  Uses GetItemInfo type / subtype (English client strings) plus item IDs.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

AH.POSTALL_CATEGORIES = {
    "Raid consumable",
    "Other consumable",
    "Profession tool",
    "Profession item (not mats)",
    "Mats",
    "Gem",
    "Recipe",
    "Glyph",
    "Gear",
    "Ammo",
    "Other",
}

-- Profession tools (WotLK 3.3.5a item IDs).
local TOOLS = {
    [2901] = true,   -- Mining Pick
    [7005] = true,   -- Skinning Knife
    [5956] = true,   -- Blacksmith Hammer
    [6219] = true,   -- Arclight Spanner
    [10498] = true,  -- Gyromatic Micro-Adjustor
    [40772] = true,  -- Gnomish Army Knife
    [20815] = true,  -- Jeweler's Kit
    [39505] = true,  -- Virtuoso Inking Set
    [23821] = true,  -- Zapthrottle Mote Extractor
    [40892] = true,  -- Hammer Pick
    [40893] = true,  -- Bladed Pickaxe
    [12709] = true,  -- Pip's Skinner
    [19901] = true,  -- Zulian Slicer
    -- Enchanting rods
    [6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true,
    [22461] = true, [22462] = true, [22463] = true, [44452] = true,
}

-- Crafted profession outputs that are Trade Goods but not raw mats.
local PROF_ITEMS = {
    [20817] = true,  -- Bronze Setting
    [20963] = true,  -- Mithril Filigree
    [20816] = true,  -- Delicate Copper Wire
    [25880] = true,  -- Coarse Stone Statue
    [44936] = true,  -- Titanium Plating
    [44943] = true,  -- Icy Prism
    [41611] = true,  -- Eternal Belt Buckle
}

-- Buff food used in raids (subclass Food & Drink also holds plain food/drink).
local RAID_FOOD_NAMES = {
    ["fish feast"] = true, ["great feast"] = true, ["gigantic feast"] = true, ["small feast"] = true,
    ["dalaran clam chowder"] = true, ["dragonfin filet"] = true, ["blackened dragonfin"] = true,
    ["firecracker salmon"] = true, ["hearty rhino"] = true, ["mega mammoth meal"] = true,
    ["rhinolicious wormsteak"] = true, ["spiced worm burger"] = true, ["imperial manta steak"] = true,
    ["mighty rhino dogs"] = true, ["poached northern sculpin"] = true, ["snapper extreme"] = true,
    ["tender shoveltusk steak"] = true, ["smoked rockfin"] = true, ["spicy fried herring"] = true,
    ["spicy blue nettlefish"] = true, ["blackened worg steak"] = true, ["worg tartare"] = true,
    ["cuttle steak"] = true, ["worm delight"] = true, ["rhino dogs"] = true, ["mammoth meal"] = true,
    ["spiced mammoth treats"] = true, ["roasted worg"] = true, ["shoveltusk steak"] = true,
    ["critter bites"] = true, ["dragonbreath chili"] = true, ["hot wolf ribs"] = true,
    ["monster omelet"] = true, ["spicy mammoth treat"] = true, ["poached sunscale salmon"] = true,
    ["nightfin soup"] = true, ["dirge's kickin' chimaerok chops"] = true, ["grilled squid"] = true,
    ["runn tum tuber surprise"] = true, ["smoked desert dumplings"] = true, ["spicy crawdad"] = true,
}

local RAID_CONSUMABLE_SUB = {
    ["potion"] = true, ["elixir"] = true, ["flask"] = true,
}

local PROF_ITEM_SUB = {
    ["devices"] = true, ["explosives"] = true,
    ["armor enchantment"] = true, ["weapon enchantment"] = true,
}

local GEAR_TYPES = {
    ["weapon"] = true, ["armor"] = true, ["container"] = true,
}

local function Lower(s)
    return string.lower(tostring(s or ""))
end

-- info: { itemId, name, itemType, itemSubType }
function AH.CategorizeItem(info)
    info = info or {}
    local id = tonumber(info.itemId)
    local t = Lower(info.itemType)
    local sub = Lower(info.itemSubType)
    local name = Lower(info.name)

    if id and TOOLS[id] then return "Profession tool" end
    if id and PROF_ITEMS[id] then return "Profession item (not mats)" end
    if t == "gem" then return "Gem" end
    if t == "recipe" then return "Recipe" end
    if t == "glyph" then return "Glyph" end
    if t == "projectile" or t == "quiver" then return "Ammo" end
    if GEAR_TYPES[t] then return "Gear" end
    if t == "consumable" then
        if RAID_CONSUMABLE_SUB[sub] then return "Raid consumable" end
        if RAID_FOOD_NAMES[name] or string.find(name, "feast", 1, true) then return "Raid consumable" end
        return "Other consumable"
    end
    if t == "trade goods" then
        if PROF_ITEM_SUB[sub] then return "Profession item (not mats)" end
        if string.find(name, "scroll of enchant", 1, true) then return "Profession item (not mats)" end
        if string.sub(name, -8) == " setting" then return "Profession item (not mats)" end
        return "Mats"
    end
    return "Other"
end

-- Note text: category, plus the existing warning if any.
function AH.PostAllNoteText(entry)
    local cat = entry.category or "Other"
    if entry.betterVendored then
        return cat .. " |cff8b93a3·|r |cffff5555Better vendored|r"
    elseif entry.crash then
        return cat .. " |cff8b93a3·|r |cffff555535%+ below avg|r"
    end
    return cat
end
