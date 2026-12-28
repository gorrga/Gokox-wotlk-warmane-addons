--[[
  Gokox AH shopping list import / export.
  Accepts newline names, comma/semicolon names, and Auctionator-style strings.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

AH.STARTER_LISTS = {
    {
        name = "Classic Week 1 Mats",
        items = {
            "Linen Cloth", "Wool Cloth", "Silk Cloth", "Mageweave Cloth",
            "Copper Ore", "Tin Ore", "Iron Ore", "Mithril Ore",
            "Copper Bar", "Tin Bar", "Iron Bar", "Mithril Bar",
            "Peacebloom", "Silverleaf", "Earthroot", "Mageroyal", "Briarthorn", "Bruiseweed",
            "Light Leather", "Medium Leather", "Heavy Leather",
            "Rough Stone", "Coarse Stone", "Heavy Stone", "Solid Stone",
        },
    },
    {
        name = "WotLK Raid Consumes",
        items = {
            "Flask of the Frost Wyrm", "Flask of Endless Rage", "Flask of Pure Mojo", "Flask of Stoneblood",
            "Potion of Speed", "Potion of Wild Magic", "Indestructible Potion", "Crazy Alchemist's Potion",
            "Icy Mana Potion", "Runic Mana Potion", "Runic Healing Potion", "Potion of Nightmares",
            "Fish Feast", "Great Feast",
            "Scroll of Agility VIII", "Scroll of Strength VIII", "Scroll of Intellect VIII", "Scroll of Spirit VIII",
            "Scroll of Stamina VIII",
        },
    },
}

local function Trim(s)
    if AH.Trim then return AH.Trim(s) end
    s = tostring(s or "")
    s = s:gsub("^%s+", "")
    s = s:gsub("%s+$", "")
    return s
end

local function UniquePush(list, seen, name)
    name = Trim(name)
    name = name:gsub('^"+', ""):gsub('"+$', "")
    name = Trim(name)
    if name == "" then return end
    local key = string.lower(name)
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = name
end

-- Parse Auctionator `^List^"Item A"^"Item B"` (also allows unquoted tokens).
local function ParseCaret(text)
    local parts = {}
    for token in string.gmatch(text, "%^([^%^]*)") do
        parts[#parts + 1] = token
    end
    if #parts == 0 then return nil end
    local name = Trim(parts[1] or "")
    name = name:gsub('^"+', ""):gsub('"+$', "")
    local items, seen = {}, {}
    for i = 2, #parts do
        UniquePush(items, seen, parts[i])
    end
    if name == "" then name = "Imported" end
    return name, items
end

local function SplitLines(text)
    local lines = {}
    text = tostring(text or ""):gsub("\r\n", "\n"):gsub("\r", "\n")
    for line in string.gmatch(text .. "\n", "(.-)\n") do
        lines[#lines + 1] = line
    end
    return lines
end

local function SplitSep(text, sep)
    local out = {}
    text = tostring(text or "")
    local pattern = "([^" .. sep .. "]+)"
    for token in string.gmatch(text, pattern) do
        out[#out + 1] = token
    end
    return out
end

-- Returns listName, itemsArray
function AH.ParseShoppingImport(text, defaultName)
    text = Trim(text or "")
    defaultName = defaultName or "Imported"
    if text == "" then
        return defaultName, {}
    end

    -- Auctionator caret form: ^ListName^"Item A"^"Item B"
    if string.sub(text, 1, 1) == "^" or string.find(text, "%^\"") or string.find(text, "%^") then
        if string.find(text, "%^") then
            local name, items = ParseCaret(text)
            if name and items and #items > 0 then
                return name, items
            end
        end
    end

    local lines = SplitLines(text)
    -- Single-line semicolon Auctionator / generic: ListName;Item A;Item B
    if #lines == 1 and string.find(text, ";", 1, true) then
        local tokens = SplitSep(text, ";")
        local items, seen = {}, {}
        local name = defaultName
        if #tokens >= 2 then
            name = Trim(tokens[1])
            if name == "" then name = defaultName end
            for i = 2, #tokens do
                UniquePush(items, seen, tokens[i])
            end
        end
        return name, items
    end

    -- Comma-separated on one line, or mixed lines that themselves contain commas.
    local items, seen = {}, {}
    local name = defaultName
    if #lines == 1 and string.find(text, ",", 1, true) then
        local tokens = SplitSep(text, ",")
        for i = 1, #tokens do
            UniquePush(items, seen, tokens[i])
        end
        return name, items
    end

    for i = 1, #lines do
        local line = Trim(lines[i])
        if line ~= "" then
            if string.find(line, ",", 1, true) then
                local tokens = SplitSep(line, ",")
                for t = 1, #tokens do
                    UniquePush(items, seen, tokens[t])
                end
            elseif string.find(line, ";", 1, true) then
                local tokens = SplitSep(line, ";")
                for t = 1, #tokens do
                    UniquePush(items, seen, tokens[t])
                end
            else
                UniquePush(items, seen, line)
            end
        end
    end
    return name, items
end

function AH.ExportShoppingList(list)
    if type(list) ~= "table" then return "" end
    local name = list.name or "List"
    local parts = { "^" .. name }
    for _, item in ipairs(list.items or {}) do
        parts[#parts + 1] = "\"" .. tostring(item) .. "\""
    end
    return table.concat(parts, "^")
end

function AH.EnsureShoppingLists()
    if not AH.InitDB then return end
    AH.InitDB()
    local lists = GokoxAHDB.shoppingLists
    if #lists == 0 then
        for _, starter in ipairs(AH.STARTER_LISTS) do
            local copy = { name = starter.name, items = {} }
            for i, item in ipairs(starter.items) do
                copy.items[i] = item
            end
            lists[#lists + 1] = copy
        end
    end
    return lists
end

function AH.FindShoppingList(name)
    local lists = AH.EnsureShoppingLists()
    if not lists then return nil, nil end
    for i, list in ipairs(lists) do
        if list.name == name then
            return list, i
        end
    end
    return nil, nil
end
