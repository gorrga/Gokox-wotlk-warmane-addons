-- Gokox BiS Tracker v2.11 (WoW 3.3.5a / Warmane)
-- Shows a BiS panel next to Inspect and Character (C) windows.
-- Lightweight: nothing runs until the panel is shown; events are only registered while it is open.

local ADDON_NAME = "GokoxBiSTracker"
local MAX_ROWS = 18
local BASE_ROW_H = 22
local RETRY_INTERVAL = 0.5
local MAX_RETRIES = 20

-- Column layout (Excel-like)
-- Slot | Item I have now | Status | BiS Item | Source
local PANEL_W = 660
local PANEL_MIN_W = 500
local PANEL_MAX_W = 920
local HEADER_H = 136  -- summary card + boxes + progress bar

-- Equipment slot ids for each slot group in Data.lua
local SLOT_IDS = {
    Head = {1}, Neck = {2}, Shoulder = {3}, Back = {15}, Chest = {5}, Wrist = {9},
    Hands = {10}, Waist = {6}, Legs = {7}, Feet = {8}, Finger = {11, 12}, Trinket = {13, 14},
    MainHand = {16}, OffHand = {17}, Ranged = {18},
}
local SLOT_LABEL = {
    Head = "Head", Neck = "Neck", Shoulder = "Shoulder", Back = "Back", Chest = "Chest", Wrist = "Wrist",
    Hands = "Hands", Waist = "Waist", Legs = "Legs", Feet = "Feet", Finger = "Ring", Trinket = "Trinket",
    MainHand = "Main Hand", OffHand = "Off Hand", Ranged = "Ranged",
}
local TREE_SPECS = {
    DEATHKNIGHT = { "Blood Tank", "Frost", "Unholy" },
    DRUID       = { "Balance", "Feral DPS", "Restoration" },
    HUNTER      = { "Beast Mastery", "Marksmanship", "Survival" },
    MAGE        = { "Arcane", "Fire", "Frost" },
    PALADIN     = { "Holy", "Protection", "Retribution" },
    PRIEST      = { "Discipline", "Holy", "Shadow" },
    ROGUE       = { "Assassination", "Combat", "Combat" },
    SHAMAN      = { "Elemental", "Enhancement", "Restoration" },
    WARLOCK     = { "Affliction", "Demonology", "Destruction" },
    WARRIOR     = { "Arms", "Fury", "Protection" },
}
local AVG_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

-- Exact GearScoreLite tables / formula (Mirrikat45)
local GS_ItemTypes = {
    ["INVTYPE_RELIC"]          = { SlotMOD = 0.3164 },
    ["INVTYPE_TRINKET"]        = { SlotMOD = 0.5625 },
    ["INVTYPE_2HWEAPON"]       = { SlotMOD = 2.0000 },
    ["INVTYPE_WEAPONMAINHAND"] = { SlotMOD = 1.0000 },
    ["INVTYPE_WEAPONOFFHAND"]  = { SlotMOD = 1.0000 },
    ["INVTYPE_RANGED"]         = { SlotMOD = 0.3164 },
    ["INVTYPE_THROWN"]         = { SlotMOD = 0.3164 },
    ["INVTYPE_RANGEDRIGHT"]    = { SlotMOD = 0.3164 },
    ["INVTYPE_SHIELD"]         = { SlotMOD = 1.0000 },
    ["INVTYPE_WEAPON"]         = { SlotMOD = 1.0000 },
    ["INVTYPE_HOLDABLE"]       = { SlotMOD = 1.0000 },
    ["INVTYPE_HEAD"]           = { SlotMOD = 1.0000 },
    ["INVTYPE_NECK"]           = { SlotMOD = 0.5625 },
    ["INVTYPE_SHOULDER"]       = { SlotMOD = 0.7500 },
    ["INVTYPE_CHEST"]          = { SlotMOD = 1.0000 },
    ["INVTYPE_ROBE"]           = { SlotMOD = 1.0000 },
    ["INVTYPE_WAIST"]          = { SlotMOD = 0.7500 },
    ["INVTYPE_LEGS"]           = { SlotMOD = 1.0000 },
    ["INVTYPE_FEET"]           = { SlotMOD = 0.7500 },
    ["INVTYPE_WRIST"]          = { SlotMOD = 0.5625 },
    ["INVTYPE_HAND"]           = { SlotMOD = 0.7500 },
    ["INVTYPE_FINGER"]         = { SlotMOD = 0.5625 },
    ["INVTYPE_CLOAK"]          = { SlotMOD = 0.5625 },
    ["INVTYPE_BODY"]           = { SlotMOD = 0 },
}

local GS_Formula = {
    ["A"] = { -- ItemLevel > 120
        [4] = { A = 91.4500, B = 0.6500 }, -- Epic
        [3] = { A = 81.3750, B = 0.8125 }, -- Rare
        [2] = { A = 73.0000, B = 1.0000 }, -- Uncommon
    },
    ["B"] = { -- ItemLevel <= 120
        [4] = { A = 26.0000, B = 1.2000 },
        [3] = { A =  0.7500, B = 1.8000 },
        [2] = { A =  8.0000, B = 2.0000 },
        [1] = { A =  0.0000, B = 2.2500 },
    },
}

-- Which equip locations can be enchanted (GearScoreLite)
local GS_ENCHANTABLE = {
    ["INVTYPE_2HWEAPON"] = true, ["INVTYPE_WEAPONMAINHAND"] = true, ["INVTYPE_WEAPONOFFHAND"] = true,
    ["INVTYPE_RANGED"] = true, ["INVTYPE_SHIELD"] = true, ["INVTYPE_WEAPON"] = true,
    ["INVTYPE_HEAD"] = true, ["INVTYPE_SHOULDER"] = true, ["INVTYPE_CHEST"] = true,
    ["INVTYPE_ROBE"] = true, ["INVTYPE_LEGS"] = true, ["INVTYPE_FEET"] = true,
    ["INVTYPE_WRIST"] = true, ["INVTYPE_HAND"] = true, ["INVTYPE_CLOAK"] = true,
}

local gemScanTip = CreateFrame("GameTooltip", "GokoxBiSGemTip", nil, "GameTooltipTemplate")
gemScanTip:SetOwner(WorldFrame, "ANCHOR_NONE")

-- Parse enchant + gem ids from an item link
-- link format: item:itemId:enchantId:gem1:gem2:gem3:gem4:...
local function ParseLinkIds(link)
    if not link then return 0, 0, 0, 0, 0 end
    local itemString = link:match("item:([%-?%d:]+)")
    if not itemString then return 0, 0, 0, 0, 0 end
    local itemId, enchantId, g1, g2, g3, g4 = strsplit(":", itemString)
    return tonumber(enchantId) or 0,
           tonumber(g1) or 0,
           tonumber(g2) or 0,
           tonumber(g3) or 0,
           tonumber(g4) or 0
end

-- Count empty sockets by scanning tooltip textures (reliable on 3.3.5)
local EMPTY_SOCKET_TEX = {
    ["Interface\\ItemSocketingFrame\\UI-EmptySocket-Meta"] = true,
    ["Interface\\ItemSocketingFrame\\UI-EmptySocket-Red"] = true,
    ["Interface\\ItemSocketingFrame\\UI-EmptySocket-Yellow"] = true,
    ["Interface\\ItemSocketingFrame\\UI-EmptySocket-Blue"] = true,
    ["Interface\\ItemSocketingFrame\\UI-EmptySocket"] = true,
    ["Interface\\ItemSocketingFrame\\UI-EmptySocket-Prismatic"] = true,
}

local function HasEmptySocket(link)
    if not link then return false end
    gemScanTip:ClearLines()
    gemScanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    gemScanTip:SetHyperlink(link)
    -- Texture regions on the tooltip indicate empty sockets
    for i = 1, 10 do
        local tex = _G["GokoxBiSGemTipTexture" .. i]
        if tex and tex:IsShown() then
            local path = tex:GetTexture()
            if path and EMPTY_SOCKET_TEX[path] then
                return true
            end
            -- Some clients return path without exact case / with different slash
            if type(path) == "string" and path:lower():find("emptysocket") then
                return true
            end
        end
    end
    return false
end

-- Returns missingEnchant, missingGem
local function ItemMissingFlags(link, equipLoc)
    if not link then return false, false end

    local enchantId = ParseLinkIds(link)

    local missingEnchant = false
    -- Only flag if this slot CAN be enchanted AND enchant id is 0
    if equipLoc and GS_ENCHANTABLE[equipLoc] then
        if enchantId == 0 then
            missingEnchant = true
        end
    end

    local missingGem = HasEmptySocket(link)
    return missingEnchant, missingGem
end

local function MissingMark(link, equipLoc)
    local me, mg = ItemMissingFlags(link, equipLoc)
    if me or mg then
        return " |cffff2020*|r"
    end
    return ""
end

local panel, rows, headerRow
local state = { unit = nil, inspect = false, pending = false, tries = 0, elapsed = 0 }
local Refresh
-- The Wrath inspect buffer supplies visible-item links until the inspect
-- reply arrives. INSPECT_TALENT_READY has no GUID on stock 3.3.5a; track
-- NotifyInspect (including Blizzard's calls) and never score another GUID.
local inspectRequest, inspectReady, inspectAt, inspectAmbiguous
local function Guid(unit)
    return unit and UnitExists(unit) and UnitGUID(unit) or nil
end
local function NoteInspect(unit)
    local guid = Guid(unit)
    if not guid then return end
    if inspectRequest and not inspectReady and inspectRequest ~= guid then
        inspectAmbiguous = true -- one old reply may still be in flight
    end
    inspectRequest, inspectReady, inspectAt = guid, nil, nil
    state.tries, state.elapsed = 0, 0
    if state.inspect and panel and panel:IsShown() then
        state.eqCache = nil
        state.pending = true
        Refresh()
    end
end
local function InspectIsReady(unit)
    return inspectReady and inspectReady == Guid(unit) and inspectAt and GetTime() - inspectAt >= 0.4
end
local specOverride = {}

---------------------------------------------------------------------------
-- Item helpers
---------------------------------------------------------------------------
local scanTip = CreateFrame("GameTooltip", "GokoxBiSScanTip", nil, "GameTooltipTemplate")

local function RequestItem(id)
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:SetHyperlink("item:" .. id .. ":0:0:0:0:0:0:0")
    scanTip:Hide()
end

local function ItemInfo(id)
    local name, link, quality, ilvl, _, _, _, _, equipLoc = GetItemInfo(id)
    if not name then
        state.pending = true
        RequestItem(id)
    end
    return name, link, quality, ilvl, equipLoc
end

local function QualityHex(q)
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    return (c and c.hex) or "|cffffffff"
end

local function ClassHex(class)
    local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return "|cffffffff" end
    return string.format("|cff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

-- Do not ask GetItemInfo for an appearance hyperlink. Resolve the actual
-- item ID first, then load its canonical name, quality, level and slot type.
local invTip = CreateFrame("GameTooltip", "GokoxBiSInventoryTip", nil, "GameTooltipTemplate")
local function LinkId(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end
local function PositiveId(value)
    local n = tonumber(value)
    return n and n > 0 and n or nil
end
local function SafeInventoryId(api, unit, slot)
    if type(api) ~= "function" then return nil end
    local ok, id = pcall(api, unit, slot)
    return ok and PositiveId(id) or nil
end
local SLOT_LOCS = {
    [1]={INVTYPE_HEAD=true}, [2]={INVTYPE_NECK=true}, [3]={INVTYPE_SHOULDER=true},
    [5]={INVTYPE_CHEST=true,INVTYPE_ROBE=true}, [6]={INVTYPE_WAIST=true}, [7]={INVTYPE_LEGS=true},
    [8]={INVTYPE_FEET=true}, [9]={INVTYPE_WRIST=true}, [10]={INVTYPE_HAND=true},
    [11]={INVTYPE_FINGER=true}, [12]={INVTYPE_FINGER=true}, [13]={INVTYPE_TRINKET=true},
    [14]={INVTYPE_TRINKET=true}, [15]={INVTYPE_CLOAK=true},
    [16]={INVTYPE_2HWEAPON=true,INVTYPE_WEAPON=true,INVTYPE_WEAPONMAINHAND=true},
    [17]={INVTYPE_2HWEAPON=true,INVTYPE_WEAPON=true,INVTYPE_WEAPONOFFHAND=true,INVTYPE_SHIELD=true,INVTYPE_HOLDABLE=true},
    [18]={INVTYPE_RANGED=true,INVTYPE_RANGEDRIGHT=true,INVTYPE_THROWN=true,INVTYPE_RELIC=true},
}
local function StripColors(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
end
local function LevelPattern()
    local format = ITEM_LEVEL or "Item Level %d"
    local before, after = format:match("^(.-)%%d(.*)$")
    if not before then before, after = "Item Level ", "" end
    local function escape(text) return (text:gsub("([^%w])", "%%%1")) end
    return "^%s*" .. escape(before:lower()) .. "(%d+)" .. escape(after:lower()) .. "%s*$"
end
local function ReadSlotTooltip(unit, slot)
    invTip:ClearLines()
    invTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    local ok, hasItem = pcall(invTip.SetInventoryItem, invTip, unit, slot)
    local tipLink, tipLevel
    if ok and hasItem then
        local okItem, _, link = pcall(invTip.GetItem, invTip)
        if okItem then tipLink = link end
        local pattern = LevelPattern()
        for i = 1, invTip:NumLines() do
            local fs = _G["GokoxBiSInventoryTipTextLeft" .. i]
            local text = fs and fs:GetText()
            if text then
                text = StripColors(text):lower()
                tipLevel = tonumber(text:match(pattern) or text:match("^%s*item level%s+(%d+)%s*$"))
                if tipLevel then break end
            end
        end
    end
    invTip:Hide()
    return tipLink, tipLevel
end
local function ReadCandidate(id, slot, mogId, tipLevel)
    if not id or id == mogId then return nil end
    local name, _, q, ilvl, loc = ItemInfo(id)
    if not name or not ilvl or not loc or q == nil then
        return { id=id, loading=true }
    end
    if not SLOT_LOCS[slot][loc] or (tipLevel and ilvl ~= tipLevel) then return nil end
    return { id=id, name=name, q=q, ilvl=ilvl, loc=loc }
end
local function Unknown(reason, diag)
    state.pending = true
    return { unknown=true, reason=reason, diag=diag }
end
local function ResolveSlot(unit, slot, link, invId, mogId, tipLink, tipLevel)
    local linkId, tipId = LinkId(link), LinkId(tipLink)
    local diag = { link=linkId, inventory=invId, appearance=mogId, tooltip=tipId, level=tipLevel }
    local candidates, count = {}, 0
    local function add(id)
        if not id or candidates[id] or id == mogId then return end
        local c = ReadCandidate(id, slot, mogId, tipLevel)
        if c then candidates[id], count = c, count + 1 end
    end
    add(tipId); add(invId); add(linkId)
    local e
    if state.inspect and not tipId and not tipLevel and not (mogId and count == 1) then
        return Unknown("Waiting for equipped tooltip", diag)
    end
    -- The tooltip built for this actual equipped slot is authoritative when
    -- it differs from the visible link, provided its level/type agree. If
    -- all sources disagree without decisive evidence, do not guess.
    if tipId and candidates[tipId] and (tipId ~= linkId or tipId == invId or not invId or mogId or (tipLevel and count == 1)) then
        e = candidates[tipId]
    elseif count == 1 then
        for _, c in pairs(candidates) do e = c end
    end
    if not e or e.loading then return Unknown(e and "Waiting for item data" or "Actual item not yet confirmed", diag) end
    -- Use only an instance link for exactly this ID. An alternate/appearance
    -- link may carry unrelated enchants, sockets, or suffixes.
    e.link = tipId == e.id and tipLink or (linkId == e.id and link or nil)
    e.diag = diag
    return e
end
local function ReadEquipped(unit)
    local eq = {}
    if state.inspect and not InspectIsReady(unit) then
        for _, slot in ipairs(AVG_SLOTS) do eq[slot] = Unknown("Waiting for this player's inspect data") end
        state.lastEq = eq
        return eq
    end
    local guid = Guid(unit)
    if not state.eqCache or state.eqCache.guid ~= guid then state.eqCache = { guid=guid, slots={} } end
    for _, slot in ipairs(AVG_SLOTS) do
        local link = GetInventoryItemLink(unit, slot)
        local invId = SafeInventoryId(GetInventoryItemID, unit, slot)
        local mogId = SafeInventoryId(GetInventoryItemTransmog, unit, slot)
        local hasTexture = GetInventoryItemTexture(unit, slot)
        if link or invId or hasTexture or mogId then
            local cached = state.eqCache.slots[slot]
            local fingerprint = tostring(link) .. ":" .. tostring(invId) .. ":" .. tostring(mogId) .. ":" .. tostring(hasTexture)
            local tipLink, tipLevel
            if cached and cached.fingerprint == fingerprint and cached.confirmed then
                tipLink, tipLevel = cached.tipLink, cached.tipLevel
            else
                tipLink, tipLevel = ReadSlotTooltip(unit, slot)
            end
            local e = ResolveSlot(unit, slot, link, invId, mogId, tipLink, tipLevel)
            -- Do not re-scan successful slots on every spec/cache refresh.
            state.eqCache.slots[slot] = { fingerprint=fingerprint, tipLink=tipLink, tipLevel=tipLevel,
                confirmed=not e.unknown and (tipLink ~= nil or tipLevel ~= nil or mogId ~= nil) }
            eq[slot] = e
        else
            state.eqCache.slots[slot] = nil
        end
    end
    state.lastEq = eq
    return eq
end

local function AverageItemLevel(eq)
    local total = 0
    for _, s in ipairs(AVG_SLOTS) do
        local e = eq[s]
        if e and e.unknown then return nil end
        if e and e.ilvl then total = total + e.ilvl end
    end
    local div = 17
    if eq[16] and eq[16].loc == "INVTYPE_2HWEAPON" and not eq[17] then div = 16 end
    return total / div
end

-- Exact GearScoreLite item score (no enchant penalty – same as common Lite usage)
local function GearScore_GetItemScore(entry)
    if not entry then return 0, 0 end
    local itemRarity, itemLevel, itemEquipLoc = entry.q, entry.ilvl, entry.loc
    if not itemLevel or not itemEquipLoc or not GS_ItemTypes[itemEquipLoc] then
        return 0, itemLevel or 0
    end

    local scale = 1.8618
    local qualityScale = 1
    local rarity = itemRarity or 0

    if rarity == 5 then
        qualityScale = 1.3
        rarity = 4
    elseif rarity == 1 or rarity == 0 then
        qualityScale = 0.005
        rarity = 2
    elseif rarity == 7 then -- Heirloom
        rarity = 3
        itemLevel = 187.05
    end

    local table = (itemLevel > 120) and GS_Formula["A"] or GS_Formula["B"]
    if rarity >= 2 and rarity <= 4 and table[rarity] then
        local gs = math.floor(((itemLevel - table[rarity].A) / table[rarity].B) * GS_ItemTypes[itemEquipLoc].SlotMOD * scale * qualityScale)
        if gs < 0 then gs = 0 end
        if itemLevel == 187.05 then itemLevel = 0 end
        return gs, itemLevel
    end
    return 0, itemLevel
end

-- Exact GearScoreLite unit score (Titan's Grip + Hunter weapon/ranged weights)
local function CalculateGearScore(unit, eq)
    if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) then return nil end
    for _, slot in ipairs(AVG_SLOTS) do if eq[slot] and eq[slot].unknown then return nil end end
    local _, playerClass = UnitClass(unit)
    local gearScore, titanGrip = 0, 1
    local main, off = eq[16], eq[17]
    if main and off and (main.loc == "INVTYPE_2HWEAPON" or off.loc == "INVTYPE_2HWEAPON") then titanGrip = 0.5 end
    for _, slot in ipairs(AVG_SLOTS) do
        local e = eq[slot]
        if e then
            local score = GearScore_GetItemScore(e)
            if (slot == 16 or slot == 17) and playerClass == "HUNTER" then score = score * 0.3164 end
            if slot == 18 and playerClass == "HUNTER" then score = score * 5.3224 end
            if slot == 16 or slot == 17 then score = score * titanGrip end
            gearScore = gearScore + score
        end
    end
    return math.floor(gearScore)
end

---------------------------------------------------------------------------
-- Spec detection
---------------------------------------------------------------------------
local function HasTalent(tab, talentName, inspect, group)
    local n = GetNumTalents(tab, inspect, false) or 0
    for i = 1, n do
        local name, _, _, _, rank = GetTalentInfo(tab, i, inspect, false, group)
        if name == talentName and (rank or 0) > 0 then return true end
    end
    return false
end

local function DetectSpec(class, inspect)
    if not TREE_SPECS[class] then return nil end
    local group = GetActiveTalentGroup(inspect, false) or 1
    local best, bestPts, total = 1, -1, 0
    local tabs = GetNumTalentTabs(inspect, false) or 3
    for t = 1, tabs do
        local _, _, pts = GetTalentTabInfo(t, inspect, false, group)
        pts = tonumber(pts) or 0
        total = total + pts
        if pts > bestPts then best, bestPts = t, pts end
    end
    if total == 0 then return nil end
    local spec = TREE_SPECS[class][best]
    if class == "DRUID" and best == 2 then
        if HasTalent(2, "Protector of the Pack", inspect, group) or HasTalent(2, "Natural Reaction", inspect, group) then
            spec = "Feral Tank"
        end
    end
    return spec
end

local function SpecList(class)
    local t = {}
    for k in pairs(GBT_BIS[class] or {}) do t[#t + 1] = k end
    table.sort(t)
    return t
end

---------------------------------------------------------------------------
-- Matching equipped gear against the BiS list
---------------------------------------------------------------------------
local function InList(id, list)
    if not list then return false end
    for _, v in ipairs(list) do if v == id then return true end end
    return false
end

local function MatchList(list, eq)
    local used, res = {}, {}
    local function find(entry, pred)
        for _, s in ipairs(SLOT_IDS[entry.slot] or {}) do
            local e = eq[s]
            if e and not used[s] and pred(e) then used[s] = true; return e end
        end
    end
    for i, r in ipairs(list) do
        local e = find(r, function(e) return e.id == r.id end)
        if e then res[i] = { status = "OK", e = e } end
    end
    for i, r in ipairs(list) do
        if not res[i] then
            local _, _, _, bisLevel = ItemInfo(r.id)
            local normalIds = GBT_NORMAL_RANKS and GBT_NORMAL_RANKS[r.id]
            local e = bisLevel and normalIds and find(r, function(e)
                return not e.unknown and InList(e.id, normalIds) and e.ilvl < bisLevel
            end)
            if e then res[i] = { status = "LOW", e = e } end
        end
    end
    for i, r in ipairs(list) do
        if not res[i] then
            local e = find(r, function(e) return InList(e.id, r.alt) end)
            if e then res[i] = { status = "ALT", e = e } end
        end
    end
    for i, r in ipairs(list) do
        if not res[i] then
            local e = find(r, function() return true end)
            res[i] = { status = e and e.unknown and "UNKNOWN" or "NO", e = e }
        end
    end
    return res
end

local STATUS_TEXT = {
    OK  = "|cff00ff00BiS|r",
    LOW = "|cffffd100N|r",
    ALT = "|cff66bbffALT|r",
    NO  = "|cffff4040--|r",
    UNKNOWN = "|cff999999?|r",
}
local STATUS_HELP = {
    OK  = "|cff00ff00Has the BiS item.|r",
    LOW = "|cffffd100Has the same item, but a lower version (normal instead of heroic).|r",
    ALT = "|cff66bbffHas a listed alternative, not the BiS item.|r",
    NO  = "|cffff4040Missing.|r",
    UNKNOWN = "|cffaaaaaaActual equipped item is not confirmed. No BiS credit or missing penalty is guessed.|r",
}

---------------------------------------------------------------------------
-- Column layout (scales with panel width)
---------------------------------------------------------------------------
local function GetCols(width)
    local slotW, statusW = 68, 44
    local left = 6
    local rightPad = 18
    local usable = width - left - rightPad - slotW - statusW
    local nowW = math.floor(usable * 0.34)
    local bisW = math.floor(usable * 0.34)
    local srcW = usable - nowW - bisW
    return {
        SLOT   = { x = left,                              w = slotW },
        NOW    = { x = left + slotW,                      w = nowW },
        STATUS = { x = left + slotW + nowW,               w = statusW },
        BIS    = { x = left + slotW + nowW + statusW,     w = bisW },
        SRC    = { x = left + slotW + nowW + statusW + bisW, w = srcW },
    }
end

local function LayoutColumns()
    if not panel or not rows then return end
    local w = panel:GetWidth()
    local cols = GetCols(w)

    if headerRow then
        headerRow:SetWidth(w - 12)
        if headerRow.slot   then headerRow.slot:SetPoint("LEFT", headerRow, "LEFT", cols.SLOT.x, 0);   headerRow.slot:SetWidth(cols.SLOT.w) end
        if headerRow.now    then headerRow.now:SetPoint("LEFT", headerRow, "LEFT", cols.NOW.x, 0);     headerRow.now:SetWidth(cols.NOW.w) end
        if headerRow.status then headerRow.status:SetPoint("LEFT", headerRow, "LEFT", cols.STATUS.x, 0); headerRow.status:SetWidth(cols.STATUS.w) end
        if headerRow.bis    then headerRow.bis:SetPoint("LEFT", headerRow, "LEFT", cols.BIS.x, 0);     headerRow.bis:SetWidth(cols.BIS.w) end
        if headerRow.src    then headerRow.src:SetPoint("LEFT", headerRow, "LEFT", cols.SRC.x, 0);     headerRow.src:SetWidth(cols.SRC.w) end
    end

    for i = 1, MAX_ROWS do
        local r = rows[i]
        if r then
            r:SetWidth(w - 12)
            r.slot:SetPoint("LEFT", r, "LEFT", cols.SLOT.x, 0);       r.slot:SetWidth(cols.SLOT.w)
            r.now:SetPoint("LEFT", r, "LEFT", cols.NOW.x, 0);         r.now:SetWidth(cols.NOW.w)
            r.statusText:SetPoint("LEFT", r, "LEFT", cols.STATUS.x, 0); r.statusText:SetWidth(cols.STATUS.w)
            r.bis:SetPoint("LEFT", r, "LEFT", cols.BIS.x, 0);         r.bis:SetWidth(cols.BIS.w)
            r.src:SetPoint("LEFT", r, "LEFT", cols.SRC.x, 0);         r.src:SetWidth(cols.SRC.w)
        end
    end
end

---------------------------------------------------------------------------
-- UI
---------------------------------------------------------------------------
local function RowOnEnter(self)
    if not self.bisId then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink("item:" .. self.bisId .. ":0:0:0:0:0:0:0")
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Source: " .. (self.srcText or "?"), 0.8, 0.8, 0.8, true)
    if self.status then GameTooltip:AddLine(STATUS_HELP[self.status], 1, 1, 1, true) end
    if self.wearing then GameTooltip:AddLine("Wearing: " .. self.wearing, 1, 1, 1, true) end
    GameTooltip:AddLine("|cff888888Shift-click to link BiS item.|r")
    GameTooltip:Show()
end

local function RowOnClick(self)
    if self.bisId and IsModifiedClick("CHATLINK") then
        local _, link = GetItemInfo(self.bisId)
        if link then ChatEdit_InsertLink(link) end
    end
end

local function CreateHeaderCell(parent, key, text)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetJustifyH("LEFT")
    fs:SetText("|cffffd100" .. text .. "|r")
    parent[key] = fs
    return fs
end

local function CreatePanel()
    panel = CreateFrame("Frame", "GokoxBiSPanel", UIParent)
    panel:SetWidth(PANEL_W)
    panel:SetHeight(HEADER_H + MAX_ROWS * BASE_ROW_H)
    panel:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    panel:SetBackdropColor(0, 0, 0, 0.94)
    panel:SetToplevel(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:SetResizable(true)
    panel:SetMinResize(PANEL_MIN_W, HEADER_H + 6 * BASE_ROW_H)
    panel:SetMaxResize(PANEL_MAX_W, HEADER_H + MAX_ROWS * BASE_ROW_H + 20)
    panel:SetClampedToScreen(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    panel:Hide()
    tinsert(UISpecialFrames, "GokoxBiSPanel")

    -- Resize grip
    local resize = CreateFrame("Button", nil, panel)
    resize:SetWidth(16)
    resize:SetHeight(16)
    resize:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -2, 2)
    resize:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    resize:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    resize:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    resize:SetScript("OnMouseDown", function() panel:StartSizing("BOTTOMRIGHT") end)
    resize:SetScript("OnMouseUp", function()
        panel:StopMovingOrSizing()
        LayoutColumns()
        if GokoxBiSDB then
            GokoxBiSDB.width = panel:GetWidth()
        end
    end)
    panel:SetScript("OnSizeChanged", LayoutColumns)

    local close = CreateFrame("Button", nil, panel, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)

    ------------------------------------------------------------------
    -- Minimalist summary card (boxy, clear numbers)
    ------------------------------------------------------------------
    panel.headerBg = panel:CreateTexture(nil, "BACKGROUND")
    panel.headerBg:SetPoint("TOPLEFT", 5, -5)
    panel.headerBg:SetPoint("TOPRIGHT", -5, -5)
    panel.headerBg:SetHeight(HEADER_H - 24)
    panel.headerBg:SetTexture(0.06, 0.07, 0.09, 0.98)

    -- Subtle border line under header card
    panel.headerLine = panel:CreateTexture(nil, "ARTWORK")
    panel.headerLine:SetPoint("TOPLEFT", panel.headerBg, "BOTTOMLEFT", 0, 0)
    panel.headerLine:SetPoint("TOPRIGHT", panel.headerBg, "BOTTOMRIGHT", 0, 0)
    panel.headerLine:SetHeight(1)
    panel.headerLine:SetTexture(0.25, 0.28, 0.32, 0.9)

    -- Left: name + class/spec label
    panel.labelClass = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.labelClass:SetPoint("TOPLEFT", 14, -10)
    panel.labelClass:SetText("CLASS / SPEC")

    panel.title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.title:SetPoint("TOPLEFT", 14, -24)
    panel.title:SetWidth(360)
    panel.title:SetJustifyH("LEFT")

    -- Right: GearScore big number
    panel.labelGS = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.labelGS:SetPoint("TOPRIGHT", -14, -10)
    panel.labelGS:SetJustifyH("RIGHT")
    panel.labelGS:SetText("GEARSCORE")

    panel.statGS = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    panel.statGS:SetPoint("TOPRIGHT", -14, -24)
    panel.statGS:SetJustifyH("RIGHT")

    -- Four equal metric boxes: BiS / Normal / Missing / GearScore
    local BOX_W, BOX_H, BOX_GAP = 100, 44, 6
    local metricsX = 14
    local function MakeMetric(x)
        local box = CreateFrame("Frame", nil, panel)
        box:SetSize(BOX_W, BOX_H)
        box:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -52)
        box:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        box:SetBackdropColor(0.10, 0.11, 0.14, 0.95)
        box:SetBackdropBorderColor(0.30, 0.32, 0.38, 0.9)

        box.value = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        box.value:SetPoint("TOP", box, "TOP", 0, -6)
        box.value:SetJustifyH("CENTER")
        box.value:SetWidth(BOX_W - 8)

        box.label = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        box.label:SetPoint("BOTTOM", box, "BOTTOM", 0, 5)
        box.label:SetJustifyH("CENTER")
        box.label:SetWidth(BOX_W - 8)
        return box
    end
    -- Order: GearScore, BiS, Normal/ALT, Missing
    panel.metricGS = MakeMetric(metricsX)
    panel.metricGS.label:SetText("GearScore")
    panel.metricBis = MakeMetric(metricsX + (BOX_W + BOX_GAP))
    panel.metricBis.label:SetText("BiS equipped")
    panel.metricN = MakeMetric(metricsX + 2 * (BOX_W + BOX_GAP))
    panel.metricN.label:SetText("Normal / ALT")
    panel.metricMiss = MakeMetric(metricsX + 3 * (BOX_W + BOX_GAP))
    panel.metricMiss.label:SetText("Missing BiS")

    -- Avg iLvl to the right of the boxes
    panel.statIlvl = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.statIlvl:SetPoint("LEFT", panel.metricMiss, "RIGHT", 12, 0)
    panel.statIlvl:SetJustifyH("LEFT")

    -- Progress bar under the four metric boxes only
    local BOX_W, BOX_GAP = 100, 6
    local boxesWidth = 4 * BOX_W + 3 * BOX_GAP
    panel._boxesWidth = boxesWidth

    panel.barLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.barLabel:SetPoint("TOPLEFT", 14, -102)
    panel.barLabel:SetText("BiS completion")

    panel.barPct = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    panel.barPct:SetPoint("TOPLEFT", 14 + boxesWidth - 36, -102)
    panel.barPct:SetWidth(36)
    panel.barPct:SetJustifyH("RIGHT")

    panel.barBG = panel:CreateTexture(nil, "ARTWORK")
    panel.barBG:SetPoint("TOPLEFT", 14, -116)
    panel.barBG:SetWidth(boxesWidth)
    panel.barBG:SetHeight(7)
    panel.barBG:SetTexture(0.12, 0.13, 0.16, 1)

    panel.barFill = panel:CreateTexture(nil, "OVERLAY")
    panel.barFill:SetPoint("TOPLEFT", panel.barBG, "TOPLEFT", 0, 0)
    panel.barFill:SetHeight(7)
    panel.barFill:SetWidth(1)
    panel.barFill:SetTexture(0.15, 0.75, 0.35, 1)

    -- Modern flat "Change spec" button
    local specBtn = CreateFrame("Button", nil, panel)
    specBtn:SetSize(96, 22)
    specBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -28, -8)
    specBtn:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    specBtn:SetBackdropColor(0.14, 0.45, 0.28, 0.95)
    specBtn:SetBackdropBorderColor(0.25, 0.70, 0.45, 0.95)
    specBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    specBtn:EnableMouse(true)

    local specTxt = specBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    specTxt:SetPoint("CENTER", specBtn, "CENTER", 0, 0)
    specTxt:SetText("Change spec")
    specBtn.text = specTxt

    specBtn:SetScript("OnEnter", function(self)
        self:SetBackdropColor(0.18, 0.55, 0.35, 1)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Left-click: next spec list")
        GameTooltip:AddLine("Right-click: back to auto-detect")
        GameTooltip:Show()
    end)
    specBtn:SetScript("OnLeave", function(self)
        self:SetBackdropColor(0.14, 0.45, 0.28, 0.95)
        GameTooltip:Hide()
    end)
    specBtn:SetScript("OnMouseDown", function(self)
        self:SetBackdropColor(0.10, 0.35, 0.22, 1)
    end)
    specBtn:SetScript("OnMouseUp", function(self)
        self:SetBackdropColor(0.18, 0.55, 0.35, 1)
    end)
    specBtn:SetScript("OnClick", function(_, button)
        local unit = state.unit
        if not unit or not UnitExists(unit) then return end
        local name = UnitName(unit)
        if button == "RightButton" then
            specOverride[name] = nil
        else
            local _, class = UnitClass(unit)
            local list = SpecList(class)
            local cur = panel.currentSpec
            local nextSpec = list[1]
            for i, s in ipairs(list) do
                if s == cur then nextSpec = list[i % #list + 1] break end
            end
            specOverride[name] = nextSpec
        end
        Refresh()
    end)

    -- Top-right GEARSCORE label/number hidden; GS lives in metric box
    panel.labelGS:SetText("")
    panel.statGS:SetText("")
    panel.labelGS:Hide()
    panel.statGS:Hide()

    -- Column header bar
    headerRow = CreateFrame("Frame", nil, panel)
    headerRow:SetHeight(20)
    headerRow:SetWidth(PANEL_W - 12)
    headerRow:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -(HEADER_H - 16))
    headerRow:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = nil, tile = false,
        insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    headerRow:SetBackdropColor(0.18, 0.20, 0.28, 0.95)

    CreateHeaderCell(headerRow, "slot",   "Slot")
    CreateHeaderCell(headerRow, "now",    "Item I have now")
    CreateHeaderCell(headerRow, "status", "Status")
    CreateHeaderCell(headerRow, "bis",    "BiS Item")
    CreateHeaderCell(headerRow, "src",    "Source")

    -- Data rows
    rows = {}
    for i = 1, MAX_ROWS do
        local r = CreateFrame("Button", nil, panel)
        r:SetHeight(BASE_ROW_H)
        r:SetWidth(PANEL_W - 12)
        r:SetPoint("TOPLEFT", panel, "TOPLEFT", 6, -HEADER_H - (i - 1) * BASE_ROW_H)
        r:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

        r.bg = r:CreateTexture(nil, "BACKGROUND")
        r.bg:SetAllPoints(r)
        if i % 2 == 0 then
            r.bg:SetTexture(0.12, 0.12, 0.16, 0.55)
        else
            r.bg:SetTexture(0.08, 0.08, 0.10, 0.35)
        end

        r.slot = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        r.slot:SetJustifyH("LEFT")

        r.now = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.now:SetJustifyH("LEFT")
        r.now:SetWordWrap(false)

        r.statusText = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        r.statusText:SetJustifyH("CENTER")

        r.bis = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.bis:SetJustifyH("LEFT")
        r.bis:SetWordWrap(false)

        r.src = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        r.src:SetJustifyH("LEFT")
        r.src:SetWordWrap(false)

        r:SetScript("OnEnter", RowOnEnter)
        r:SetScript("OnLeave", GameTooltip_Hide)
        r:SetScript("OnClick", RowOnClick)
        rows[i] = r
    end

    LayoutColumns()

    panel:SetScript("OnUpdate", function(self, elapsed)
        if not state.pending then return end
        state.elapsed = state.elapsed + elapsed
        if state.elapsed < RETRY_INTERVAL then return end
        state.elapsed = 0
        state.tries = state.tries + 1
        if state.tries > MAX_RETRIES then state.pending = false return end
        Refresh()
    end)

    panel:SetScript("OnEvent", function(self, event, arg1)
        if event == "PLAYER_TARGET_CHANGED" then
            if state.inspect then state.eqCache = nil; state.tries = 0; Refresh() end
        elseif event == "UNIT_INVENTORY_CHANGED" or event == "PLAYER_EQUIPMENT_CHANGED" then
            if event == "PLAYER_EQUIPMENT_CHANGED" or (state.unit and arg1 and UnitIsUnit(arg1, state.unit)) then
                state.tries = 0
                state.eqCache = nil
                Refresh()
            end
        elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
            if not state.inspect then Refresh() end
        end
    end)
    panel:SetScript("OnShow", function(self)
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("UNIT_INVENTORY_CHANGED")
        self:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
        self:RegisterEvent("PLAYER_TALENT_UPDATE")
        self:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
        if GokoxBiSDB and GokoxBiSDB.width then
            self:SetWidth(math.max(PANEL_MIN_W, math.min(PANEL_MAX_W, GokoxBiSDB.width)))
        end
        LayoutColumns()
    end)
    panel:SetScript("OnHide", function(self)
        self:UnregisterAllEvents()
        state.pending = false
    end)
end

local function ClearRows(from)
    for i = from, MAX_ROWS do
        local r = rows[i]
        r.bisId, r.srcText, r.status, r.wearing = nil, nil, nil, nil
        r:Hide()
    end
end

Refresh = function()
    if not panel or not panel:IsShown() then return end
    if state.inspect and InspectFrame and InspectFrame.unit then state.unit = InspectFrame.unit end
    local unit = state.unit
    if not unit or not UnitExists(unit) or not UnitIsPlayer(unit) then panel:Hide(); return end
    state.pending = false
    local guid = Guid(unit)
    if state.guid ~= guid then state.guid, state.eqCache, state.tries = guid, nil, 0 end

    local name = UnitName(unit) or "?"
    local _, class = UnitClass(unit)
    local classData = GBT_BIS[class]
    if not classData then
        panel.title:SetText(name)
        panel.statIlvl:SetText("")
        if panel.metricBis then
            panel.metricBis.value:SetText("|cff888888—|r")
            panel.metricN.value:SetText("|cff888888—|r")
            panel.metricMiss.value:SetText("|cff888888—|r")
            if panel.metricGS then panel.metricGS.value:SetText("|cff888888—|r") end
            if panel.barPct then
                panel.barPct:SetText("")
                panel.barFill:SetWidth(1)
            end
        end
        ClearRows(1)
        return
    end

    local detected = (not state.inspect or InspectIsReady(unit)) and DetectSpec(class, state.inspect) or nil
    local spec, tag = specOverride[name], "|cffff9900(manual)|r"
    if not spec or not classData[spec] then
        spec, tag = detected, ""
        if not spec then
            spec, tag = SpecList(class)[1], "|cff888888(detecting...)|r"
            if state.inspect then state.pending = true end
        end
    end
    panel.currentSpec = spec
    local list = classData[spec]

    local eq = ReadEquipped(unit)
    local res = MatchList(list, eq)
    local gs = CalculateGearScore(unit, eq)
    local avgIlvl = AverageItemLevel(eq)

    -- Hide off-hand when BiS main hand is 2H
    local mhLoc, ohLoc
    for _, r in ipairs(list) do
        if r.slot == "MainHand" then mhLoc = select(5, ItemInfo(r.id)) end
        if r.slot == "OffHand" then ohLoc = select(5, ItemInfo(r.id)) end
    end
    local hideOH = mhLoc == "INVTYPE_2HWEAPON" and ohLoc and ohLoc ~= "INVTYPE_2HWEAPON"

    local shown, okCount, lowCount, altCount, total, unknownCount = 0, 0, 0, 0, 0, 0
    for i, r in ipairs(list) do
        if not (hideOH and r.slot == "OffHand") and shown < MAX_ROWS then
            shown = shown + 1
            total = total + 1
            local row = rows[shown]
            local m = res[i]
            local bName, _, bQ, bIlvl = ItemInfo(r.id)
            row.bisId = r.id
            row.srcText = r.src or ""
            row.status = m.status

            row.slot:SetText(SLOT_LABEL[r.slot] or r.slot)

            local e = m.e
            if e and e.unknown then
                row.wearing = e.reason
                row.now:SetText("|cffaaaaaa" .. e.reason .. "|r")
            elseif e then
                row.wearing = (e.name or ("item " .. (e.id or "?"))) .. (e.ilvl and (" (" .. e.ilvl .. ")") or "")
                local mark = ""
                if e.link then
                    mark = MissingMark(e.link, e.loc)
                end
                row.now:SetText(QualityHex(e.q) .. (e.name or "?") .. "|r" ..
                    (e.ilvl and (" |cff888888(" .. e.ilvl .. ")|r") or "") .. mark)
            else
                row.wearing = nil
                row.now:SetText("|cffff4040empty|r")
            end

            row.statusText:SetText(STATUS_TEXT[m.status])

            if bName then
                row.bis:SetText(QualityHex(bQ) .. bName .. "|r" .. (bIlvl and (" |cff888888(" .. bIlvl .. ")|r") or ""))
            else
                row.bis:SetText("|cff888888Item " .. r.id .. " (loading...)|r")
            end

            row.src:SetText(r.src or "")

            if m.status == "OK" then okCount = okCount + 1
            elseif m.status == "LOW" then lowCount = lowCount + 1
            elseif m.status == "ALT" then altCount = altCount + 1
            elseif m.status == "UNKNOWN" then unknownCount = unknownCount + 1 end
            row:Show()
        end
    end
    ClearRows(shown + 1)

    panel:SetHeight(HEADER_H + shown * BASE_ROW_H + 10)

    -- Summary card content
    panel.title:SetText(ClassHex(class) .. name .. "|r  ·  " .. (spec or "?") .. " " .. tag)

    local pct = total > 0 and math.floor(okCount / total * 100 + 0.5) or 0
    local missCount = total - okCount - lowCount - altCount - unknownCount
    if missCount < 0 then missCount = 0 end

    -- GearScore color (rough tiers matching GS quality feel)
    local gsColor = "|cff00ff00"
    if not gs then gsColor = "|cff999999"
    elseif gs >= 6000 then gsColor = "|cffff8000"
    elseif gs >= 5500 then gsColor = "|cffa335ee"
    elseif gs >= 5000 then gsColor = "|cff0070dd"
    elseif gs >= 4500 then gsColor = "|cff1eff00"
    else gsColor = "|cffffffff" end

    panel.statIlvl:SetText(avgIlvl and string.format("Avg iLvl  |cffffffff%.1f|r", avgIlvl) or "Avg iLvl  |cff999999?|r")

    panel.metricBis.value:SetText(string.format("|cff00ff00%d/%d|r", okCount, total) .. (unknownCount > 0 and " |cff999999?" .. unknownCount .. "|r" or ""))
    panel.metricN.value:SetText(string.format("|cffff9a3c%d|r", lowCount + altCount))
    panel.metricMiss.value:SetText(string.format("|cffff5050%d|r", missCount))
    if panel.metricGS then
        panel.metricGS.value:SetText(gsColor .. (gs and tostring(gs) or "?") .. "|r")
    end
    if panel.barPct then
        panel.barPct:SetText(unknownCount > 0 and "?" or (pct .. "%"))
        local barW = panel._boxesWidth or 400
        local fill = math.max(1, math.floor(barW * (pct / 100) + 0.5))
        panel.barFill:SetWidth(fill)
        if pct >= 80 then
            panel.barFill:SetTexture(0.15, 0.80, 0.35, 1)
        elseif pct >= 40 then
            panel.barFill:SetTexture(0.90, 0.70, 0.15, 1)
        else
            panel.barFill:SetTexture(0.85, 0.30, 0.25, 1)
        end
    end
end

---------------------------------------------------------------------------
-- Showing the panel
---------------------------------------------------------------------------
local function ShowFor(unit, inspect, anchor)
    if not panel then CreatePanel() end
    state.unit, state.inspect = unit, inspect
    state.eqCache, state.lastEq, state.guid = nil, nil, Guid(unit)
    state.tries, state.elapsed = 0, 0
    panel:ClearAllPoints()
    if anchor then
        panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", -34, -12)
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    panel:Show()
    Refresh()
end

local function HideIfOurs(isInspect)
    if panel and panel:IsShown() and state.inspect == isInspect then
        panel:Hide()
    end
end

---------------------------------------------------------------------------
-- Hooks
---------------------------------------------------------------------------
local inspectHooked, charHooked = false, false

local function HookInspect()
    if inspectHooked or not InspectFrame then return end
    inspectHooked = true
    InspectFrame:HookScript("OnShow", function()
        if GokoxBiSDB.autoInspect then
            ShowFor(InspectFrame.unit or "target", true, InspectFrame)
        end
    end)
    InspectFrame:HookScript("OnHide", function()
        HideIfOurs(true)
    end)
    if InspectFrame:IsShown() and GokoxBiSDB.autoInspect then
        ShowFor(InspectFrame.unit or "target", true, InspectFrame)
    end
end

local function HookCharacter()
    if charHooked or not CharacterFrame then return end
    charHooked = true
    CharacterFrame:HookScript("OnShow", function()
        if GokoxBiSDB.autoCharacter then
            ShowFor("player", false, CharacterFrame)
        end
    end)
    CharacterFrame:HookScript("OnHide", function()
        HideIfOurs(false)
    end)
    if CharacterFrame:IsShown() and GokoxBiSDB.autoCharacter then
        ShowFor("player", false, CharacterFrame)
    end
end

-- Observe inspect replies even if another addon also requests them. Never
-- send a competing inspection request; the Blizzard inspect UI owns it.
if hooksecurefunc and NotifyInspect then hooksecurefunc("NotifyInspect", NoteInspect) end
if hooksecurefunc and ClearInspectPlayer then
    hooksecurefunc("ClearInspectPlayer", function()
        inspectReady, inspectRequest, inspectAt, inspectAmbiguous = nil, nil, nil, nil
        if state.inspect then state.eqCache = nil; state.pending = true end
    end)
end
local inspectObserver = CreateFrame("Frame")
inspectObserver:RegisterEvent("INSPECT_TALENT_READY")
inspectObserver:SetScript("OnEvent", function(self, event, replyGuid)
    if not inspectRequest then return end
    if type(replyGuid) == "string" and replyGuid ~= "" and replyGuid ~= inspectRequest then return end
    if inspectAmbiguous and (not replyGuid or replyGuid == "") then
        inspectAmbiguous = nil
        return -- old anonymous reply; wait for a non-ambiguous one
    end
    inspectAmbiguous = nil
    inspectReady, inspectAt = inspectRequest, GetTime()
    if state.inspect and Guid(state.unit) == inspectReady and panel and panel:IsShown() then
        state.tries, state.elapsed = 0, 0
        state.eqCache, state.pending = nil, true
        -- The panel retries after the settle period (0.5 seconds).
    end
end)

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, name)
    if name == ADDON_NAME then
        GokoxBiSDB = GokoxBiSDB or {}
        if GokoxBiSDB.autoInspect == nil then GokoxBiSDB.autoInspect = true end
        if GokoxBiSDB.autoCharacter == nil then GokoxBiSDB.autoCharacter = true end
        if IsAddOnLoaded("Blizzard_InspectUI") then HookInspect() end
        HookCharacter()
    elseif name == "Blizzard_InspectUI" then
        HookInspect()
    end
    if inspectHooked and charHooked then
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
SLASH_GOKOXBIS1 = "/gokoxbis"
SLASH_GOKOXBIS2 = "/gbis"
SlashCmdList["GOKOXBIS"] = function(msg)
    msg = string.lower(strtrim(msg or ""))
    if msg == "" then
        if panel and panel:IsShown() and not state.inspect then
            panel:Hide()
        else
            local anchor = (CharacterFrame and CharacterFrame:IsShown()) and CharacterFrame or nil
            ShowFor("player", false, anchor)
        end
    elseif msg == "target" then
        if UnitExists("target") and UnitIsPlayer("target") then
            InspectUnit("target")
        else
            print("|cff33ff99Gokox BiS:|r target a player first.")
        end
    elseif msg == "gear" then
        local eq = state.lastEq
        if not eq or not panel or not panel:IsShown() then
            print("Gokox BiS: open your character or Inspect first, then /gbis gear.")
            return
        end
        print("Gokox BiS: " .. (UnitName(state.unit) or "?") .. " actual gear diagnostics")
        for _, slot in ipairs(AVG_SLOTS) do
            local e = eq[slot]
            if e then
                local d = e.diag or {}
                print(string.format("Slot %d: link=%s ID=%s mog=%s tip=%s tipLevel=%s -> %s", slot,
                    tostring(d.link or "-"), tostring(d.inventory or "-"), tostring(d.appearance or "-"),
                    tostring(d.tooltip or "-"), tostring(d.level or "-"), e.unknown and (e.reason or "?") or tostring(e.id)))
            end
        end
    elseif msg == "auto" then
        GokoxBiSDB.autoInspect = not GokoxBiSDB.autoInspect
        print("|cff33ff99Gokox BiS:|r panel on Inspect is now " .. (GokoxBiSDB.autoInspect and "ON" or "OFF"))
    elseif msg == "char" or msg == "character" then
        GokoxBiSDB.autoCharacter = not GokoxBiSDB.autoCharacter
        print("|cff33ff99Gokox BiS:|r panel on Character (C) is now " .. (GokoxBiSDB.autoCharacter and "ON" or "OFF"))
    else
        print("|cff33ff99Gokox BiS|r commands:")
        print("  /gbis          - your own gear")
        print("  /gbis target   - inspect your target")
        print("  /gbis auto     - toggle panel on Inspect")
        print("  /gbis char     - toggle panel on Character (C)")
        print("  /gbis gear     - diagnose real vs transmog equipped IDs")
    end
end
