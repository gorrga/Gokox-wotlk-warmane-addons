--[[
  Gokox Loot History 2.5  –  WoW 3.3.5a (WotLK / Warmane)
  Records epic and legendary loot while in a party or raid.
  Uses GBT_BIS from GokoxBiSTracker when that addon is loaded.
  History is kept in SavedVariables and stays viewable after leaving the group.
  Slash: /glh   or   /gokoxloot
]]

local ADDON = "GokoxLootHistory"
local VERSION = "2.5"
local FILTER_ALL = "ALL"
local db
local isActive = false
local currentRaidId = nil
local lastBoss = nil
local lastBossAt = 0
local lastBossZone = nil
local BOSS_STICKY_SEC = 10 * 60
local debugMode = false
local playerClassCache = {}

local mainFrame, lootList, charDrop, raidDrop
local selectedRaidId, selectedLootIdx
local characterFilter -- "ALL" or a played character name
local StampSessionOwner, DisplayZone, RememberPlayerProfile
local SessionOwner, EnsureCharacterFilter, RaidMatchesCharacter, EntryVisible
local RaidDropCount
local CurrentBossName
local statusFilter = "all" -- all | bisalt | bis
local minimapBtn

-- ============================================================
-- Tiny 3.3.5a-safe helpers (no Retail APIs, Lua 5.1 only)
-- ============================================================
local function Trim(s)
    s = tostring(s or "")
    s = s:gsub("^%s+", "")
    s = s:gsub("%s+$", "")
    return s
end

local function Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ccffGokox Loot History|r: " .. tostring(msg))
    end
end

local function Debug(msg)
    if debugMode then
        Print("|cffaaaaaa[debug]|r " .. tostring(msg))
    end
end

local function InGroup()
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    local party = GetNumPartyMembers and GetNumPartyMembers() or 0
    return raid > 0 or party > 0
end

local function GroupSize()
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 then return raid end
    local party = GetNumPartyMembers and GetNumPartyMembers() or 0
    if party > 0 then return party + 1 end
    return 1
end

local function NowString()
    return date("%d/%m/%Y %H:%M")
end

local function NowStamp()
    return time and time() or 0
end

local CITY_ZONES = {
    ["Dalaran"] = true,
    ["Shattrath City"] = true,
    ["Orgrimmar"] = true,
    ["Stormwind City"] = true,
    ["Stormwind"] = true,
    ["Ironforge"] = true,
    ["Undercity"] = true,
    ["Thunder Bluff"] = true,
    ["Silvermoon City"] = true,
    ["The Exodar"] = true,
    ["Exodar"] = true,
}

local function GetZone()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Unknown"
    if zone == "" then zone = "Unknown" end
    return zone
end

local function IsPlaceholderZone(zone)
    return (not zone) or zone == "" or zone == "Unknown" or CITY_ZONES[zone] == true
end

local function InRealInstance()
    if IsInInstance then
        local inside = IsInInstance()
        if inside then return true end
    end
    return not IsPlaceholderZone(GetZone())
end

local function PlayerName()
    return (UnitName and UnitName("player")) or "Unknown"
end

local function RealmName()
    return (GetRealmName and GetRealmName()) or ""
end

local function NormalizeCharName(name)
    if not name or name == "" then return nil end
    name = tostring(name)
    local bare = name:match("^([^%-]+)")
    return bare or name
end

local function CharKey(name)
    name = NormalizeCharName(name or PlayerName()) or "Unknown"
    local realm = RealmName()
    if realm ~= "" then return name .. "-" .. realm end
    return name
end

-- ============================================================
-- Item links, quality, icons
-- ============================================================
local QUALITY_BY_COLOR = {
    ["9d9d9d"] = 0,
    ["ffffff"] = 1,
    ["1eff00"] = 2,
    ["0070dd"] = 3,
    ["a335ee"] = 4,
    ["ff8000"] = 5,
    ["e6cc80"] = 6,
}

local function ExtractItemLink(msg)
    if not msg then return nil end
    local link = msg:match("(|c%x+|Hitem:.-|h%[.-%]|h|r)")
    if link then return link end
    link = msg:match("(|Hitem:.-|h%[.-%]|h)")
    return link
end

local function ItemIdFromLink(link)
    if not link then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

local function QualityFromLinkColor(link)
    if not link then return nil end
    local hex = link:match("|cff(%x%x%x%x%x%x)")
    if not hex then return nil end
    return QUALITY_BY_COLOR[hex:lower()]
end

local function GetItemQuality(link, itemId)
    if link and GetItemInfo then
        local _, _, quality = GetItemInfo(link)
        if quality then return quality end
    end
    if itemId and GetItemInfo then
        local _, _, quality = GetItemInfo(itemId)
        if quality then return quality end
    end
    return QualityFromLinkColor(link)
end

local function IsRecordableQuality(link, itemId)
    local quality = GetItemQuality(link, itemId)
    -- Epic (4) and legendary (5+). Never drop an uncached epic/legendary:
    -- GetItemInfo can return nil, so the hyperlink color is the fallback.
    if quality and quality >= 4 then
        return true, quality
    end
    return false, quality
end

local CURRENCY_IDS = {
    [49426] = true, -- Emblem of Frost
    [47241] = true, -- Emblem of Triumph
    [45624] = true, -- Emblem of Conquest
    [40753] = true, -- Emblem of Valor
    [40752] = true, -- Emblem of Heroism
    [29434] = true, -- Badge of Justice
    [43228] = true, -- Stone Keeper's Shard
}

local function ItemNameFromLink(link)
    if not link then return nil end
    return link:match("%[(.-)%]")
end

local function IsCurrencyItem(itemId, link)
    if itemId and CURRENCY_IDS[itemId] then
        return true
    end
    local name = ItemNameFromLink(link)
    if (not name or name == "") and itemId and GetItemInfo then
        name = GetItemInfo(itemId)
    end
    if name and (name:find("^Emblem of ") or name:find("^Badge of ")) then
        return true
    end
    return false
end

local itemScanTip

local function CacheItemLink(link)
    if not link or not CreateFrame then return end
    if not itemScanTip then
        itemScanTip = CreateFrame("GameTooltip", "GokoxLootHistoryScanTip", nil, "GameTooltipTemplate")
    end
    itemScanTip:SetOwner(UIParent or itemScanTip, "ANCHOR_NONE")
    if itemScanTip.SetHyperlink then
        itemScanTip:SetHyperlink(link)
    end
    itemScanTip:Hide()
end

local function ItemTexture(itemId, link)
    if itemId and GetItemIcon then
        local tex = GetItemIcon(itemId)
        if tex and tex ~= "" then return tex end
    end
    if GetItemInfo then
        local query = link or itemId
        if query then
            local _, _, _, _, _, _, _, _, _, tex = GetItemInfo(query)
            if tex and tex ~= "" then return tex end
        end
    end
    if link then CacheItemLink(link) end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function ShortTime(stamp)
    stamp = tostring(stamp or "")
    local d, m, hm = stamp:match("^(%d+)/(%d+)/%d+%s+(%d+:%d+)")
    if d and m and hm then
        return d .. "/" .. m .. " " .. hm
    end
    return stamp
end

-- ============================================================
-- CHAT_MSG_LOOT parsing (WotLK 3.3.5a English + global strings)
-- ============================================================
local function GlobalPattern(fmt)
    if not fmt or fmt == "" then return nil end
    local pat = fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    pat = pat:gsub("%%s", "(.+)")
    pat = pat:gsub("%%d", "%%d+")
    return "^" .. pat .. "$"
end

local function MatchGlobal(msg, fmt)
    local pat = GlobalPattern(fmt)
    if not pat then return nil end
    return msg:match(pat)
end

local function StripWinner(name)
    name = Trim(name or "")
    name = name:gsub("%-$", "")
    -- Keep the character name; drop a trailing realm if present.
    local short = name:match("^([^%-]+)%-")
    if short and short ~= "" then
        return short
    end
    return name
end

local function ParseLootMessage(msg)
    if not msg or msg == "" then return nil, nil end

    local link = ExtractItemLink(msg)
    if not link then
        Debug("no item link in: " .. msg)
        return nil, nil
    end

    local winner

    -- Self loot / self roll / pushed / created
    if MatchGlobal(msg, LOOT_ITEM_SELF)
        or MatchGlobal(msg, LOOT_ITEM_SELF_MULTIPLE)
        or MatchGlobal(msg, LOOT_ITEM_PUSHED_SELF)
        or MatchGlobal(msg, LOOT_ITEM_PUSHED_SELF_MULTIPLE)
        or MatchGlobal(msg, LOOT_ITEM_CREATED_SELF)
        or msg:find("^You receive loot:")
        or msg:find("^You receive item:")
        or msg:find("^You won:")
        or msg:find("^You create:")
    then
        winner = PlayerName()
    end

    if not winner then
        winner = MatchGlobal(msg, LOOT_ITEM_MULTIPLE)
            or MatchGlobal(msg, LOOT_ITEM)
            or MatchGlobal(msg, LOOT_ITEM_PUSHED_MULTIPLE)
            or MatchGlobal(msg, LOOT_ITEM_PUSHED)
            or MatchGlobal(msg, LOOT_ROLL_WON)
            or MatchGlobal(msg, LOOT_ROLL_YOU_WON)
    end

    -- Fallbacks for Warmane / custom servers and missing globals
    if not winner then
        local a, b
        a, b = msg:match("^You receive loot:%s*(.+)$")
        if a then winner = PlayerName() end
        if not winner then
            a, b = msg:match("^You receive item:%s*(.+)$")
            if a then winner = PlayerName() end
        end
        if not winner then
            a, b = msg:match("^You won:%s*(.+)$")
            if a then winner = PlayerName() end
        end
        if not winner then
            winner = msg:match("^(.+) receives loot:")
                or msg:match("^(.+) receives item:")
                or msg:match("^(.+) won:")
        end
    end

    if winner == true then
        winner = PlayerName()
    end
    if type(winner) ~= "string" or winner == "" then
        -- LOOT_ROLL_YOU_WON match returns the link, not a name
        if msg:find("^You won:") then
            winner = PlayerName()
        else
            Debug("could not parse winner from: " .. msg)
            return nil, nil
        end
    end

    -- If a global pattern captured the item link as "winner", treat as self.
    if winner:find("|Hitem:") or winner:find("^You ") then
        winner = PlayerName()
    end

    winner = StripWinner(winner)
    if winner == "" then return nil, nil end
    return winner, link
end

-- ============================================================
-- Roster / class cache
-- ============================================================
local function RememberUnitClass(unit)
    if not unit or not UnitExists or not UnitExists(unit) then return end
    local name = UnitName(unit)
    local _, class = UnitClass(unit)
    if name and class then
        playerClassCache[name] = class
    end
end

local function RefreshClassCache()
    for k in pairs(playerClassCache) do
        playerClassCache[k] = nil
    end
    RememberUnitClass("player")
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    if raid > 0 then
        for i = 1, raid do
            local name, _, _, _, _, class = GetRaidRosterInfo(i)
            if name and class then
                playerClassCache[name] = class
            end
            RememberUnitClass("raid" .. i)
        end
    else
        local party = GetNumPartyMembers and GetNumPartyMembers() or 0
        for i = 1, party do
            RememberUnitClass("party" .. i)
        end
    end
end

local function ClassColorCode(class)
    if class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class] then
        local c = RAID_CLASS_COLORS[class]
        if c.colorStr then return "|c" .. c.colorStr end
        return string.format("|cff%02x%02x%02x", (c.r or 1) * 255, (c.g or 1) * 255, (c.b or 1) * 255)
    end
    local fallback = {
        DEATHKNIGHT = "|cffc41e3a",
        DRUID       = "|cffff7d0a",
        HUNTER      = "|cffabd473",
        MAGE        = "|cff69ccf0",
        PALADIN     = "|cfff58cba",
        PRIEST      = "|cffffffff",
        ROGUE       = "|cfffff569",
        SHAMAN      = "|cff0070de",
        WARLOCK     = "|cff9482c9",
        WARRIOR     = "|cffc79c6e",
    }
    return fallback[class or ""] or "|cffffffff"
end

local function ColoredName(name, class)
    class = class or playerClassCache[name or ""]
    return ClassColorCode(class) .. (name or "?") .. "|r"
end

-- ============================================================
-- BiS lookup (optional GokoxBiSTracker)
-- ============================================================
local TREE_SPECS = {
    DEATHKNIGHT = { "Blood Tank", "Frost", "Unholy" },
    DRUID       = { "Balance", "Feral DPS", "Restoration" },
    HUNTER      = { "Beast Mastery", "Marksmanship", "Survival" },
    MAGE        = { "Arcane", "Fire", "Frost" },
    PALADIN     = { "Holy", "Protection", "Retribution" },
    PRIEST      = { "Discipline", "Holy", "Shadow" },
    ROGUE       = { "Assassination", "Combat", "Subtlety" },
    SHAMAN      = { "Elemental", "Enhancement", "Restoration" },
    WARLOCK     = { "Affliction", "Demonology", "Destruction" },
    WARRIOR     = { "Arms", "Fury", "Protection" },
}

-- ICC Mark of Sanctification IDs and class masks, checked against the
-- AzerothCore 3.3.5a item_template (normal/heroic are distinct item IDs).
-- Tier 10 264 IDs 51125-51219 and 277 IDs 51220-51314 are the 95
-- contiguous Sanctified armor pieces at each level. Never infer by name.
local TOKEN_FAMILY = {
    WARRIOR="protector", HUNTER="protector", SHAMAN="protector",
    PALADIN="conqueror", PRIEST="conqueror", WARLOCK="conqueror",
    ROGUE="vanquisher", DEATHKNIGHT="vanquisher", MAGE="vanquisher", DRUID="vanquisher",
}
local MARKS = {
    [52025]={family="vanquisher",heroic=false},
    [52026]={family="protector",heroic=false},
    [52027]={family="conqueror",heroic=false},
    [52028]={family="vanquisher",heroic=true},
    [52029]={family="protector",heroic=true},
    [52030]={family="conqueror",heroic=true},
}
local function Tier10Rank(id)
    if type(id)~="number" then return nil end
    if id>=51125 and id<=51219 then return 264 end
    if id>=51220 and id<=51314 then return 277 end
end

-- Marks are relevant only to the active character's class and the actual
-- tier pieces in that spec's BiS/ALT list. Heroic marks can upgrade 264
-- tier into 277 BiS; normal marks are the prerequisite for that upgrade.
local function SpecStatusForItem(itemId, class, spec)
    local list = GBT_BIS and class and spec and GBT_BIS[class] and GBT_BIS[class][spec]
    if not itemId or not list then return nil end
    local token=MARKS[itemId]
    if token and TOKEN_FAMILY[class]~=token.family then return nil end
    local sawAlt = false
    for _, entry in ipairs(list) do
        if entry.id == itemId then return "BiS" end
        if token then
            local rank=Tier10Rank(entry.id)
            if token.heroic and rank==277 or not token.heroic and rank==264 then return "BiS" end
            if not token.heroic and rank==277 then sawAlt=true end
        end
        for _, altId in ipairs(entry.alt or {}) do
            if altId == itemId then sawAlt = true end
            if token then
                local rank=Tier10Rank(altId)
                if rank==277 or not token.heroic and rank==264 then sawAlt=true end
            end
        end
    end
    if sawAlt then return "ALT" end
    return nil
end

local function GetCurrentClass()
    local _, class = UnitClass("player")
    return class
end

local function HasTalent(tab, talentName, group)
    if not GetNumTalents or not GetTalentInfo then return false end
    local n = GetNumTalents(tab, false, false) or 0
    for i = 1, n do
        local name, _, _, _, rank = GetTalentInfo(tab, i, false, false, group)
        if name == talentName and (rank or 0) > 0 then
            return true
        end
    end
    return false
end

local function GetAutoSpec()
    local class = GetCurrentClass()
    local specs = TREE_SPECS[class]
    if not specs then return nil end
    local group = 1
    if GetActiveTalentGroup then
        group = GetActiveTalentGroup(false, false) or 1
    end
    local best, bestPts, total = 1, -1, 0
    local tabs = (GetNumTalentTabs and GetNumTalentTabs(false, false)) or 3
    for t = 1, tabs do
        local pts = 0
        if GetTalentTabInfo then
            -- Same 3.3.5a signature GokoxBiSTracker uses on Warmane.
            local _, _, points = GetTalentTabInfo(t, false, false, group)
            pts = tonumber(points) or 0
        end
        total = total + pts
        if pts > bestPts then
            bestPts = pts
            best = t
        end
    end
    if total == 0 then return nil end
    local spec = specs[best]
    if class == "DRUID" and best == 2 then
        if HasTalent(2, "Protector of the Pack", group) or HasTalent(2, "Natural Reaction", group) then
            spec = "Feral Tank"
        else
            spec = "Feral DPS"
        end
    end
    return spec
end

local function SpecCycleList(class)
    if class == "DRUID" then
        return { "Balance", "Feral DPS", "Feral Tank", "Restoration" }
    end
    return TREE_SPECS[class] or {}
end

local function ClearManualSpec()
    if not db or not db.options then return end
    db.options.manualSpec = nil
    db.options.manualClass = nil
    db.options.manualOwner = nil
end

local function GetDisplayClassSpec()
    local class = GetCurrentClass()
    local spec
    if db and db.options and db.options.manualSpec and db.options.manualOwner == CharKey() and db.options.manualClass == class then
        spec = db.options.manualSpec
    else
        spec = GetAutoSpec() or "?"
    end
    return class, spec
end

-- Raid owner selection only changes the archive being viewed. BiS and ALT
-- always use the logged-in character's own class/spec (or an explicit
-- same-character Spec preview). Never use an archived alt's profile.
local function GetFilterClassSpec()
    return GetDisplayClassSpec()
end

function GokoxLootHistory_ItemStatus(itemId)
    local class, spec = GetFilterClassSpec()
    return SpecStatusForItem(itemId, class, spec)
end

local specRetry = { pending = false, elapsed = 0, tries = 0 }

local function ApplyAutoSpec(forceRefresh)
    local spec = GetAutoSpec()
    if spec and db and db.options then
        db.options.lastAutoSpec = spec
    end
    if forceRefresh and mainFrame and mainFrame:IsShown() and RefreshUI then
        RefreshUI()
    end
    return spec
end

local function StartSpecRetry()
    specRetry.pending = true
    specRetry.elapsed = 0
    specRetry.tries = 0
end

-- ============================================================
-- SavedVariables
-- ============================================================
local function NormalizeRaids()
    if not db or not db.raids then return end
    local normalized = {}
    local maxId = 0
    for k, r in pairs(db.raids) do
        if type(r) == "table" then
            local id = tonumber(r.id) or tonumber(k)
            if id then
                r.id = id
                r.loot = r.loot or {}
                local owner = r.owner or r.character or r.recordedBy or r.toon or r.playerKey
                if owner and owner ~= "" and owner ~= "Unknown" then
                    -- Keep the saved owner. Never rewrite it to whoever is logged in now.
                    r.owner = NormalizeCharName(owner)
                    r.character = r.owner
                    r.recordedBy = r.owner
                    r.toon = r.owner
                    r.playerKey = r.owner
                else
                    r.owner = nil
                    r.character = nil
                    r.recordedBy = nil
                    r.toon = nil
                    r.playerKey = nil
                end
                DisplayZone(r)
                normalized[id] = r
                if id > maxId then maxId = id end
            end
        end
    end
    db.raids = normalized
    if not db.nextRaidId or db.nextRaidId <= maxId then
        db.nextRaidId = maxId + 1
    end
end

local function InitDB()
    if not GokoxLootHistoryDB then
        GokoxLootHistoryDB = {
            raids = {},
            nextRaidId = 1,
            currentRaidId = nil,
            options = {
                autoTrack = true,
                showMinimap = true,
            },
        }
    end
    db = GokoxLootHistoryDB
    if not db.raids then db.raids = {} end
    if not db.nextRaidId then db.nextRaidId = 1 end
    if not db.options then db.options = { autoTrack = true, showMinimap = true } end
    if db.options.manualOwner ~= CharKey() then ClearManualSpec() end
    if db.options.autoTrack == nil then db.options.autoTrack = true end
    if not db.colWidths then db.colWidths = {} end
    if not db.characters then db.characters = {} end
    if not db.activeSessionByChar then db.activeSessionByChar = {} end
    if not db.lastLeftAtByChar then db.lastLeftAtByChar = {} end
    if not db.options.characterFilterByChar then db.options.characterFilterByChar = {} end
    if type(db.options.mineOnlyByChar) ~= "table" then db.options.mineOnlyByChar = {} end
    NormalizeRaids()
    RememberPlayerProfile(nil)
    if LoadColWidths then LoadColWidths() end
    -- A single global currentRaidId leaks across alts. Keep only this character's session.
    local key = CharKey()
    local id = tonumber(db.activeSessionByChar[key])
    if (not id) and db.currentRaidId then
        local legacyId = tonumber(db.currentRaidId)
        local legacy = legacyId and db.raids[legacyId]
        if legacy and SessionOwner(legacy) and NormalizeCharName(SessionOwner(legacy)) == NormalizeCharName(PlayerName()) then
            id = legacyId
            db.activeSessionByChar[key] = id
        end
    end
    if id and db.raids[id] and SessionOwner(db.raids[id]) and NormalizeCharName(SessionOwner(db.raids[id])) == NormalizeCharName(PlayerName()) then
        db.currentRaidId = id
        db.activeSessionByChar[key] = id
    else
        db.currentRaidId = nil
    end
    currentRaidId = nil
    characterFilter = nil
end

local function LatestRaidId()
    local best = nil
    if not db or not db.raids then return nil end
    for id, r in pairs(db.raids) do
        local n = tonumber(id) or (r and r.id)
        if n and (not best or n > best) then
            best = n
        end
    end
    return best
end

local function CountRaids()
    local n = 0
    if not db or not db.raids then return 0 end
    for _ in pairs(db.raids) do n = n + 1 end
    return n
end

function SessionOwner(raid)
    if not raid then return nil end
    local owner = raid.owner or raid.character or raid.recordedBy or raid.toon or raid.playerKey
    if not owner or owner == "" or owner == "Unknown" then return nil end
    return NormalizeCharName(owner)
end

local function OwnerMatchesPlayer(raid, name)
    local owner = SessionOwner(raid)
    if not owner then return false end
    if owner ~= NormalizeCharName(name or PlayerName()) then return false end
    local savedRealm = raid.realm
    local realm = RealmName()
    if savedRealm and savedRealm ~= "" and realm ~= "" and savedRealm ~= realm then
        return false
    end
    return true
end

function StampSessionOwner(raid, name)
    if not raid then return end
    name = NormalizeCharName(name)
    if not name then return end
    local existing = SessionOwner(raid)
    if existing and existing ~= name then
        return
    end
    raid.owner = name
    raid.character = name
    raid.recordedBy = name
    raid.toon = name
    raid.playerKey = name
    if not raid.realm or raid.realm == "" then
        raid.realm = RealmName()
    end
end

function RememberPlayerProfile(raid)
    if not db then return end
    local name = PlayerName()
    local class = GetCurrentClass()
    local spec = GetAutoSpec()
    if (not spec or spec == "") and db.options then
        spec = db.options.lastAutoSpec
    end
    db.characters = db.characters or {}
    db.characters[name] = db.characters[name] or {}
    if class then db.characters[name].class = class end
    if spec and spec ~= "?" then db.characters[name].spec = spec end
    if raid and OwnerMatchesPlayer(raid, name) then
        StampSessionOwner(raid, name)
        if class then raid.class = class end
        if spec and spec ~= "?" then raid.spec = spec end
    end
end

local function GetPlayedCharacters()
    local names, seen = {}, {}
    local me = PlayerName()
    seen[me] = true
    table.insert(names, me)
    if db and db.raids then
        local extras = {}
        for _, r in pairs(db.raids) do
            local owner = SessionOwner(r)
            if owner and owner ~= "" and owner ~= "Unknown" and not seen[owner] then
                seen[owner] = true
                table.insert(extras, owner)
            end
        end
        table.sort(extras)
        for _, name in ipairs(extras) do
            table.insert(names, name)
        end
    end
    return names
end

local function IsPlayedCharacter(name)
    if not name or name == "" then return false end
    if name == PlayerName() then return true end
    for _, played in ipairs(GetPlayedCharacters()) do
        if played == name then return true end
    end
    return false
end

function EnsureCharacterFilter()
    if characterFilter then
        if characterFilter ~= FILTER_ALL and not IsPlayedCharacter(characterFilter) then
            characterFilter = FILTER_ALL
        end
        return
    end
    local saved = db and db.options and db.options.characterFilterByChar and db.options.characterFilterByChar[CharKey()]
    if saved then
        characterFilter = saved
        if characterFilter ~= FILTER_ALL and not IsPlayedCharacter(characterFilter) then
            characterFilter = PlayerName()
        end
        return
    end
    characterFilter = PlayerName()
end

local function SetCharacterFilter(value)
    characterFilter = value or FILTER_ALL
    if characterFilter ~= FILTER_ALL and not IsPlayedCharacter(characterFilter) then
        characterFilter = PlayerName()
    end
    if db and db.options then
        db.options.characterFilterByChar = db.options.characterFilterByChar or {}
        db.options.characterFilterByChar[CharKey()] = characterFilter
    end
end

local function CharacterFilterLabel()
    EnsureCharacterFilter()
    if not characterFilter or characterFilter == FILTER_ALL then
        return "All Characters"
    end
    if characterFilter == PlayerName() then
        return "This Character (" .. PlayerName() .. ")"
    end
    return characterFilter
end

function RaidMatchesCharacter(raid)
    EnsureCharacterFilter()
    if not raid then return false end
    if not characterFilter or characterFilter == FILTER_ALL then
        return true
    end
    local owner = SessionOwner(raid)
    if not owner then return false end
    return owner == NormalizeCharName(characterFilter)
end

local function RaidShownForFilter(raid)
    return RaidMatchesCharacter(raid) and RaidDropCount(raid) > 0
end

function EntryVisible(entry)
    return entry and not IsCurrencyItem(entry.id, entry.link)
end

function DisplayZone(raid)
    if not raid then return GetZone() end
    local zone = raid.zone
    if not IsPlaceholderZone(zone) then return zone end
    local counts, order = {}, {}
    for _, entry in ipairs(raid.loot or {}) do
        local entryZone = entry.zone
        if entryZone and not IsPlaceholderZone(entryZone) then
            if not counts[entryZone] then
                counts[entryZone] = 0
                table.insert(order, entryZone)
            end
            counts[entryZone] = counts[entryZone] + 1
        end
    end
    local best, bestCount = nil, 0
    for _, entryZone in ipairs(order) do
        if counts[entryZone] > bestCount then
            best = entryZone
            bestCount = counts[entryZone]
        end
    end
    if best then
        raid.zone = best
        return best
    end
    return zone or "Unknown"
end

local function UpgradeSessionZone(raid)
    if not raid then return end
    local zone = GetZone()
    if InRealInstance() and not IsPlaceholderZone(zone) then
        if IsPlaceholderZone(raid.zone) or raid.zone ~= zone then
            raid.zone = zone
        end
    elseif IsPlaceholderZone(raid.zone) then
        DisplayZone(raid)
    end
end

local function ClassStatusForItem(itemId, class, spec)
    -- Other specs/classes must not affect this character's loot assessment.
    return SpecStatusForItem(itemId, class, spec)
end

-- Winner filtering is separate from the raid owner and BiS/ALT filters.
-- "Mine" means the selected recorded character, or all played characters
-- if the character dropdown is set to All Characters. Never mutate history.
local function MineOnly()
    return db and db.options and db.options.mineOnlyByChar and db.options.mineOnlyByChar[CharKey()] == true
end

local function MineWinnerSet()
    if not MineOnly() then return nil end
    EnsureCharacterFilter()
    local names = {}
    if characterFilter == FILTER_ALL then
        for _, name in ipairs(GetPlayedCharacters()) do
            local key = NormalizeCharName(name)
            if key then names[key:lower()] = true end
        end
    else
        local key = NormalizeCharName(characterFilter or PlayerName())
        if key then names[key:lower()] = true end
    end
    return names
end

local function EntryMatchesWinner(entry, names)
    if not names then return true end
    local winner = entry and NormalizeCharName(Trim(entry.winner))
    return winner and names[winner:lower()] == true or false
end

function GokoxLootHistory_SetMineOnly(enabled)
    if not db then InitDB() end
    db.options.mineOnlyByChar[CharKey()] = enabled == true
    if mainFrame and mainFrame:IsShown() then RefreshUI() end
end

function GokoxLootHistory_GetMineOnly()
    return MineOnly() == true
end

local function EntryMatchesStatus(entry, class, spec)
    if statusFilter == "all" then return true end
    local st = SpecStatusForItem(entry.id, class, spec)
    if statusFilter == "bis" then return st == "BiS" end
    if statusFilter == "bisalt" then return st == "BiS" or st == "ALT" end
    return true
end

function RaidDropCount(raid)
    local n = 0
    if not raid or not raid.loot then return 0 end
    for _, e in ipairs(raid.loot) do
        if EntryVisible(e) then n = n + 1 end
    end
    return n
end

function GokoxLootHistory_CountVisible()
    if not db then return 0 end
    EnsureCharacterFilter()
    local class, spec = GetFilterClassSpec()
    local mineWinners = MineWinnerSet()
    local raid = selectedRaidId and db.raids[selectedRaidId]
    local n = 0
    local function consider(r)
        if not RaidShownForFilter(r) then return end
        for _, entry in ipairs(r.loot or {}) do
            if EntryVisible(entry) and EntryMatchesWinner(entry, mineWinners) and EntryMatchesStatus(entry, class, spec) then
                n = n + 1
            end
        end
    end
    if raid then
        consider(raid)
    else
        for _, r in pairs(db.raids) do consider(r) end
    end
    return n
end

function GokoxLootHistory_SetCharacterFilter(value)
    SetCharacterFilter(value)
end

function GokoxLootHistory_GetCharacterFilter()
    EnsureCharacterFilter()
    return characterFilter
end

function GokoxLootHistory_EmptyStateShown()
    return lootList and lootList.emptyText and lootList.emptyText:IsShown() and true or false
end


-- ============================================================
-- Boss / zone
-- ============================================================
local function PersistBoss()
    if not db then return end
    db.lastBoss = lastBoss
    db.lastBossAt = lastBossAt
    db.lastBossZone = lastBossZone
end

local function BossLooksValid(unit)
    if not unit or not UnitExists or not UnitExists(unit) then return false end
    if UnitIsPlayer and UnitIsPlayer(unit) then return false end
    if UnitCanAttack and not UnitCanAttack("player", unit) then return false end
    local level = UnitLevel and UnitLevel(unit) or 0
    local classif = UnitClassification and UnitClassification(unit) or ""
    return level == -1 or level >= 80 or classif == "worldboss" or classif == "rareelite" or classif == "elite"
end

local function RememberBoss(name)
    if not name or name == "" or name == "Unknown" then return end
    lastBoss = name
    lastBossAt = NowStamp()
    lastBossZone = GetZone()
    PersistBoss()
end

local function ClearBoss()
    lastBoss = nil
    lastBossAt = 0
    lastBossZone = nil
    PersistBoss()
end

local function RestoreBoss()
    if lastBoss or not db or not db.lastBoss then return end
    local stamp = tonumber(db.lastBossAt) or 0
    if stamp <= 0 or NowStamp() - stamp > BOSS_STICKY_SEC then return end
    local zone = GetZone()
    local savedZone = db.lastBossZone
    if savedZone and savedZone ~= zone and not IsPlaceholderZone(savedZone) and not IsPlaceholderZone(zone) then
        return
    end
    lastBoss = db.lastBoss
    lastBossAt = stamp
    lastBossZone = savedZone or zone
end

function CurrentBossName()
    RestoreBoss()
    if not lastBoss then return nil end
    if lastBossAt > 0 and NowStamp() - lastBossAt > BOSS_STICKY_SEC then
        ClearBoss()
        return nil
    end
    local zone = GetZone()
    if lastBossZone and zone ~= lastBossZone and not IsPlaceholderZone(lastBossZone) and not IsPlaceholderZone(zone) then
        ClearBoss()
        return nil
    end
    return lastBoss
end

local function UpdateLastBoss()
    if BossLooksValid("target") then
        RememberBoss(UnitName("target"))
    end
end

local function NoteBossDeath(destName)
    if not destName or destName == "" then return end
    if destName == lastBoss or (BossLooksValid("target") and UnitName("target") == destName) then
        RememberBoss(destName)
    end
end

local function OnBossZoneChanged()
    local zone = GetZone()
    if lastBoss and lastBossZone and zone ~= lastBossZone then
        if IsPlaceholderZone(lastBossZone) and not IsPlaceholderZone(zone) then
            lastBossZone = zone
            PersistBoss()
        elseif not IsPlaceholderZone(zone) then
            ClearBoss()
        end
    end
end

local bossFrame = CreateFrame("Frame")
bossFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
bossFrame:RegisterEvent("UNIT_TARGET")
bossFrame:RegisterEvent("LOOT_OPENED")
bossFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
bossFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
bossFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
bossFrame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
bossFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "ZONE_CHANGED_NEW_AREA" then
        OnBossZoneChanged()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
        UpdateLastBoss()
        if lastBoss then
            lastBossAt = NowStamp()
            PersistBoss()
        end
        return
    end
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        local _, subEvent, _, _, _, _, destName = ...
        if subEvent == "UNIT_DIED" or subEvent == "PARTY_KILL" then
            NoteBossDeath(destName)
        end
        return
    end
    UpdateLastBoss()
end)

-- ============================================================
-- Raid session
-- ============================================================
local SESSION_RESUME_SEC = 6 * 60 * 60

local function ActiveSessionId()
    if not db then return nil end
    db.activeSessionByChar = db.activeSessionByChar or {}
    local id = tonumber(db.activeSessionByChar[CharKey()])
    local raid = id and db.raids[id]
    if raid and OwnerMatchesPlayer(raid, PlayerName()) then
        return id
    end
    return nil
end

local function SetActiveSession(id)
    if not db then return end
    db.activeSessionByChar = db.activeSessionByChar or {}
    db.activeSessionByChar[CharKey()] = id
    db.currentRaidId = id
end

local function StartRaidSession()
    local id = db.nextRaidId or 1
    db.nextRaidId = id + 1
    currentRaidId = id
    db.raids[id] = {
        id      = id,
        date    = NowString(),
        started = NowStamp(),
        zone    = GetZone(),
        size    = GroupSize(),
        loot    = {},
    }
    StampSessionOwner(db.raids[id], PlayerName())
    RememberPlayerProfile(db.raids[id])
    UpgradeSessionZone(db.raids[id])
    SetActiveSession(id)
    Print("New raid session #" .. id .. " started in " .. db.raids[id].zone)
end

local function ResumeSession(id)
    local r = id and db.raids[id]
    if not r or not OwnerMatchesPlayer(r, PlayerName()) then
        return false
    end
    currentRaidId = id
    SetActiveSession(id)
    RememberPlayerProfile(r)
    UpgradeSessionZone(r)
    r.size = GroupSize()
    Debug("Resumed raid session #" .. id)
    return true
end

local function CanResumeSession()
    local id = ActiveSessionId()
    if not id then return false end
    local r = db.raids[id]
    if not OwnerMatchesPlayer(r, PlayerName()) then return false end
    local zone = GetZone()
    if r.zone and zone and r.zone == zone then
        return true
    end
    local started = r.started or 0
    if started > 0 and NowStamp() - started <= SESSION_RESUME_SEC then
        return true
    end
    local leftAt = db.lastLeftAtByChar and db.lastLeftAtByChar[CharKey()]
    if leftAt and NowStamp() - leftAt <= 30 * 60 then
        return true
    end
    return false
end

local function EnsureSession()
    if currentRaidId and db.raids[currentRaidId] and OwnerMatchesPlayer(db.raids[currentRaidId], PlayerName()) then
        local r = db.raids[currentRaidId]
        RememberPlayerProfile(r)
        UpgradeSessionZone(r)
        r.size = GroupSize()
        return
    end
    currentRaidId = nil
    if CanResumeSession() then
        ResumeSession(ActiveSessionId())
        return
    end
    StartRaidSession()
end

local function EndRaidSession()
    db.lastLeftAtByChar = db.lastLeftAtByChar or {}
    db.lastLeftAtByChar[CharKey()] = NowStamp()
    -- Keep this character's active session so a reload / rejoin can resume.
    currentRaidId = nil
end

-- ============================================================
-- Loot capture
-- ============================================================
local function AddLootEntry(winner, itemLink, itemId, quality, isTest)
    EnsureSession()
    local r = db.raids[currentRaidId]
    if not r then return nil end

    RefreshClassCache()
    local class = playerClassCache[winner]
    if winner == PlayerName() then
        class = GetCurrentClass()
    end

    local entry = {
        time    = NowString(),
        stamp   = NowStamp(),
        winner  = winner or "Unknown",
        class   = class,
        link    = itemLink,
        id      = itemId,
        quality = quality,
        zone    = GetZone(),
        boss    = CurrentBossName() or "Unknown",
        test    = isTest and true or nil,
    }
    table.insert(r.loot, entry)
    UpgradeSessionZone(r)

    local classNow, specNow = GetFilterClassSpec()
    local status = SpecStatusForItem(itemId, classNow, specNow)
    local extra = status == "BiS" and "  |cff00ff00BiS|r" or status == "ALT" and "  |cff66bbffALT|r" or ""
    Print(string.format("%s → %s%s", winner, itemLink or ("item:" .. tostring(itemId)), extra))
    return entry
end

local function ShouldTrackNow()
    if not db or not db.options or db.options.autoTrack == false then
        return false
    end
    -- Live group check: do not depend solely on the isActive flag, which can
    -- lag behind roster events on login / reload.
    return InGroup() or isActive
end

function GokoxLootHistory_OnChatLoot(msg)
    if not db then InitDB() end
    if not ShouldTrackNow() then
        Debug("ignored loot (not in group): " .. tostring(msg))
        return false
    end

    local winner, link = ParseLootMessage(msg)
    if not winner or not link then return false end

    local itemId = ItemIdFromLink(link)
    if not itemId then
        Debug("no item id in link: " .. tostring(link))
        return false
    end

    local ok, quality = IsRecordableQuality(link, itemId)
    if not ok then
        Debug("filtered quality " .. tostring(quality) .. " for item " .. tostring(itemId))
        return false
    end
    if IsCurrencyItem(itemId, link) then
        Debug("filtered currency item " .. tostring(itemId))
        return false
    end

    AddLootEntry(winner, link, itemId, quality, false)
    if mainFrame and mainFrame:IsShown() and RefreshUI then
        RefreshUI()
    end
    return true
end

local function OnChatLoot(msg)
    GokoxLootHistory_OnChatLoot(msg)
end

-- ============================================================
-- Activation
-- ============================================================
local function Activate()
    if not db then InitDB() end
    RefreshClassCache()
    if currentRaidId and db.raids[currentRaidId] and not OwnerMatchesPlayer(db.raids[currentRaidId], PlayerName()) then
        currentRaidId = nil
    end
    if CanResumeSession() then
        ResumeSession(ActiveSessionId())
    elseif not currentRaidId then
        StartRaidSession()
    end
    if isActive then
        if minimapBtn then minimapBtn:Show() end
        return
    end
    isActive = true
    if minimapBtn then minimapBtn:Show() end
    Print("Active (in group/raid). Epic loot will be recorded. /glh to open.")
end

local function Deactivate()
    if not isActive then
        if minimapBtn then minimapBtn:Hide() end
        return
    end
    isActive = false
    EndRaidSession()
    if minimapBtn then minimapBtn:Hide() end
    -- Keep the window usable so saved raids remain viewable while solo.
    if mainFrame and mainFrame:IsShown() and RefreshUI then
        RefreshUI()
    end
    Print("Inactive (left group/raid). History is kept.")
end

local function CheckGroupState()
    if not db then return end
    if InGroup() then
        Activate()
    else
        Deactivate()
    end
end

-- ============================================================
-- UI helpers
-- ============================================================
local ROW_H = 24
local DEFAULT_COL_WIDTHS = { time = 92, winner = 118, item = 340, status = 72, boss = 190 }
local COL_MIN = { time = 72, winner = 72, item = 140, status = 52, boss = 100 }
local COL_MAX = { time = 150, winner = 220, item = 620, status = 120, boss = 340 }
local COL_ORDER = { "time", "winner", "item", "status", "boss" }
local colWidths = {
    time = 92, winner = 118, item = 340, status = 72, boss = 190,
}

function LoadColWidths()
    for _, key in ipairs(COL_ORDER) do
        local w = db and db.colWidths and tonumber(db.colWidths[key]) or DEFAULT_COL_WIDTHS[key]
        if w < COL_MIN[key] then w = COL_MIN[key] end
        if w > COL_MAX[key] then w = COL_MAX[key] end
        colWidths[key] = math.floor(w + 0.5)
    end
end

local function SaveColWidths()
    if not db then return end
    db.colWidths = db.colWidths or {}
    for _, key in ipairs(COL_ORDER) do
        db.colWidths[key] = colWidths[key]
    end
end

local function ResetColWidths()
    for _, key in ipairs(COL_ORDER) do
        colWidths[key] = DEFAULT_COL_WIDTHS[key]
    end
    SaveColWidths()
end

local function ClampColWidth(key, w)
    w = tonumber(w) or DEFAULT_COL_WIDTHS[key]
    if w < COL_MIN[key] then w = COL_MIN[key] end
    if w > COL_MAX[key] then w = COL_MAX[key] end
    return math.floor(w + 0.5)
end

local function ColumnLayout()
    local w = {
        time = colWidths.time,
        winner = colWidths.winner,
        item = colWidths.item,
        status = colWidths.status,
        boss = colWidths.boss,
    }
    local function total()
        return 8 + w.time + w.winner + 22 + w.item + w.status + w.boss
    end
    if lootList and lootList.GetWidth then
        local avail = (lootList:GetWidth() or 900) - 12
        local overflow = total() - avail
        if overflow > 0 then
            local shrink = math.min(overflow, math.max(0, w.item - COL_MIN.item))
            w.item = w.item - shrink
            overflow = overflow - shrink
        end
        if overflow > 0 then
            w.boss = math.max(COL_MIN.boss, w.boss - overflow)
        end
    end
    local x = { w = w }
    x.time = 8
    x.winner = x.time + w.time
    x.icon = x.winner + w.winner
    x.item = x.icon + 22
    x.status = x.item + w.item
    x.boss = x.status + w.status
    x.right = x.boss + w.boss
    return x
end

local function FitColumnsToList()
    -- Layout is computed live in ColumnLayout so saved widths stay intact.
end

function GokoxLootHistory_SetColWidth(key, w)
    if not DEFAULT_COL_WIDTHS[key] then return end
    colWidths[key] = ClampColWidth(key, w)
    SaveColWidths()
    return colWidths[key]
end

function GokoxLootHistory_GetColWidth(key)
    return colWidths[key]
end

function GokoxLootHistory_ResetCols()
    ResetColWidths()
    if RefreshUI then RefreshUI() end
end

local function Hex(r, g, b)
    return r, g, b
end

local function Paint(frame, r, g, b, a, br, bgc, bb, ba)
    if not frame then return end
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        frame:SetBackdropColor(r, g, b, a or 0.95)
        frame:SetBackdropBorderColor(br or 0.22, bgc or 0.25, bb or 0.32, ba or 0.95)
    else
        local tex = frame.bgTex or frame:CreateTexture(nil, "BACKGROUND")
        tex:SetAllPoints()
        tex:SetTexture(r, g, b, a or 0.95)
        frame.bgTex = tex
    end
end

local function CreateRow(parent, height)
    local f = CreateFrame("Button", nil, parent)
    f:SetHeight(height or ROW_H)
    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    return f
end

local function ClearChildren(parent)
    if not parent then return end
    local kids = { parent:GetChildren() }
    for _, c in ipairs(kids) do
        c:Hide()
        c:SetParent(nil)
    end
end

local function SortedRaids()
    local sorted = {}
    if not db or not db.raids then return sorted end
    for _, r in pairs(db.raids) do
        table.insert(sorted, r)
    end
    table.sort(sorted, function(a, b) return (a.id or 0) > (b.id or 0) end)
    return sorted
end

local function EnsureSelectedRaid()
    if selectedRaidId and db.raids[selectedRaidId] and RaidShownForFilter(db.raids[selectedRaidId]) then
        return
    end
    local function usable(id)
        local r = id and db.raids[id]
        return r and RaidShownForFilter(r)
    end
    if usable(currentRaidId) then
        selectedRaidId = currentRaidId
        return
    end
    if usable(db.currentRaidId) then
        selectedRaidId = db.currentRaidId
        return
    end
    for _, r in ipairs(SortedRaids()) do
        if RaidShownForFilter(r) then
            selectedRaidId = r.id
            return
        end
    end
    selectedRaidId = nil
end

local function InsertItemLink(link)
    if not link then return end
    if ChatEdit_InsertLink and ChatEdit_InsertLink(link) then
        return
    end
    if ChatFrame_OpenChat then
        ChatFrame_OpenChat(link)
    end
end

local function AnnounceLoot(entry)
    if not entry then return end
    local channel = "SAY"
    if GetNumRaidMembers and GetNumRaidMembers() > 0 then
        channel = "RAID"
    elseif GetNumPartyMembers and GetNumPartyMembers() > 0 then
        channel = "PARTY"
    end
    local text = string.format("%s -> %s (%s, %s)",
        entry.link or ("item:" .. tostring(entry.id)),
        entry.winner or "?",
        entry.boss or "Unknown",
        entry.time or "")
    if SendChatMessage then
        SendChatMessage(text, channel)
    end
end

local function MakePill(parent, text, r, g, b)
    local pill = CreateFrame("Frame", nil, parent)
    pill:SetSize(38, 16)
    Paint(pill, 0.08, 0.09, 0.12, 0.95, r, g, b, 0.85)
    local fs = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    pill.label = fs
    return pill
end

local function GroupStatusLabel()
    local raid = GetNumRaidMembers and GetNumRaidMembers() or 0
    local party = GetNumPartyMembers and GetNumPartyMembers() or 0
    if raid > 0 then return "IN RAID", 0.35, 0.78, 0.62 end
    if party > 0 then return "IN PARTY", 0.35, 0.70, 0.78 end
    return "SOLO · ARCHIVE", 0.62, 0.66, 0.74
end

-- ============================================================
-- Refresh
-- ============================================================
function RefreshUI()
    if not mainFrame or not db then return end
    EnsureCharacterFilter()
    EnsureSelectedRaid()

    local headerClass, headerSpec = GetDisplayClassSpec()
    local class, spec = GetFilterClassSpec()
    local mineWinners = MineWinnerSet()
    if mainFrame.headerLabels and mainFrame.headerLabels.status then
        local short = ({["Beast Mastery"]="BM",["Marksmanship"]="MM",["Retribution"]="Ret",["Protection"]="Prot",
            ["Restoration"]="Resto",["Discipline"]="Disc",["Enhancement"]="Enh",["Affliction"]="Aff",
            ["Demonology"]="Demo",["Destruction"]="Destro",["Blood Tank"]="Blood",["Feral DPS"]="Feral",
            ["Feral Tank"]="Bear",["Assassination"]="Assa",["Subtlety"]="Sub",["Elemental"]="Ele",
            ["Survival"]="SV",["Balance"]="Balance"})[spec] or spec or "?"
        mainFrame.headerLabels.status:SetText("|cffe0b45a" .. "BiS: " .. short .. "|r")
    end
    if mainFrame.specText then
        local specColor = ClassColorCode(headerClass)
        mainFrame.specText:SetText("|cffe8edf5" .. (PlayerName() or "") .. "|r  " .. specColor .. (headerSpec or "?") .. "|r")
    end
    if mainFrame.statusPill and mainFrame.statusText then
        local label, r, g, b = GroupStatusLabel()
        mainFrame.statusText:SetText(label)
        Paint(mainFrame.statusPill, 0.09, 0.11, 0.15, 0.95, r, g, b, 0.9)
    end
    if mainFrame.specBtn and mainFrame.specBtn.label then
        if db.options.manualSpec and db.options.manualOwner == CharKey() then
            mainFrame.specBtn.label:SetText("Spec*")
        else
            mainFrame.specBtn.label:SetText("Spec")
        end
    end

    local raidCount = 0
    for _, r in pairs(db.raids) do
        if RaidShownForFilter(r) then raidCount = raidCount + 1 end
    end
    local lootCount, bisMatches, altMatches = 0, 0, 0
    local raid = selectedRaidId and db.raids[selectedRaidId]
    if raid and not RaidShownForFilter(raid) then raid = nil end
    if raid then DisplayZone(raid) end
    if raid and raid.loot then
        for _, entry in ipairs(raid.loot) do
            if EntryVisible(entry) and EntryMatchesWinner(entry, mineWinners) then
                lootCount = lootCount + 1
                local st = SpecStatusForItem(entry.id, class, spec)
                if st == "BiS" then bisMatches = bisMatches + 1
                elseif st == "ALT" then altMatches = altMatches + 1 end
            end
        end
    else
        for _, r in pairs(db.raids) do
            if RaidShownForFilter(r) then
                for _, entry in ipairs(r.loot or {}) do
                    if EntryVisible(entry) and EntryMatchesWinner(entry, mineWinners) then
                        lootCount = lootCount + 1
                    end
                end
            end
        end
    end

    if mainFrame.statRaids then mainFrame.statRaids:SetText(tostring(raidCount)) end
    if mainFrame.statLoot then mainFrame.statLoot:SetText(tostring(lootCount)) end
    if mainFrame.statBis then mainFrame.statBis:SetText(tostring(bisMatches)) end
    if mainFrame.statAlt then mainFrame.statAlt:SetText(tostring(altMatches)) end

    if charDrop and charDrop.label then
        charDrop.label:SetText(CharacterFilterLabel())
    end
    if raidDrop and raidDrop.label then
        if raid then
            raidDrop.label:SetText((raid.date or "") .. "  " .. DisplayZone(raid) .. "  (" .. RaidDropCount(raid) .. ")")
        elseif characterFilter and characterFilter ~= FILTER_ALL then
            raidDrop.label:SetText("No raids recorded for this character")
        else
            raidDrop.label:SetText("Select Raid")
        end
    end
    if mainFrame.filterPills then
        for key, pill in pairs(mainFrame.filterPills) do
            if key == statusFilter then
                Paint(pill, 0.10, 0.22, 0.20, 0.98, 0.28, 0.72, 0.58, 0.95)
            else
                Paint(pill, 0.09, 0.11, 0.15, 0.95, 0.22, 0.25, 0.32, 0.95)
            end
        end
    end

    if mainFrame.mineBtn then
        if MineOnly() then
            Paint(mainFrame.mineBtn, 0.10, 0.22, 0.20, 0.98, 0.28, 0.72, 0.58, 0.95)
        else
            Paint(mainFrame.mineBtn, 0.09, 0.11, 0.15, 0.95, 0.22, 0.25, 0.32, 0.95)
        end
    end

    FitColumnsToList()
    local layout = ColumnLayout()
    if mainFrame.LayoutHeader then mainFrame.LayoutHeader(layout) end

    ClearChildren(lootList.scrollChild)
    local y = 0
    local shown = 0
    if raid and raid.loot then
        for i, entry in ipairs(raid.loot) do
            if EntryVisible(entry) and EntryMatchesWinner(entry, mineWinners) and EntryMatchesStatus(entry, class, spec) then
                shown = shown + 1
                local row = CreateRow(lootList.scrollChild, ROW_H)
                row:SetPoint("TOPLEFT", 0, -y)
                row:SetPoint("TOPRIGHT", 0, -y)
                row.idx = i
                row.entry = entry

                local shade = row:CreateTexture(nil, "BACKGROUND")
                shade:SetAllPoints()
                if shown % 2 == 0 then
                    shade:SetTexture(0.12, 0.13, 0.17, 0.45)
                else
                    shade:SetTexture(0.07, 0.08, 0.11, 0.28)
                end
                local hover = row:CreateTexture(nil, "HIGHLIGHT")
                hover:SetAllPoints()
                hover:SetTexture(0.22, 0.55, 0.48, 0.16)

                local timeFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                timeFs:SetPoint("LEFT", layout.time, 0)
                timeFs:SetWidth(math.max(layout.w.time - 8, 40))
                timeFs:SetJustifyH("LEFT")
                timeFs:SetText("|cffc5cdd8" .. ShortTime(entry.time) .. "|r")

                local winFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                winFs:SetPoint("LEFT", layout.winner, 0)
                winFs:SetWidth(math.max(layout.w.winner - 8, 40))
                winFs:SetJustifyH("LEFT")
                winFs:SetText(ColoredName(entry.winner, entry.class))

                local border = row:CreateTexture(nil, "ARTWORK")
                border:SetSize(20, 20)
                border:SetPoint("LEFT", layout.icon, 0)
                border:SetTexture(0, 0, 0, 0.95)
                local icon = row:CreateTexture(nil, "OVERLAY")
                icon:SetSize(18, 18)
                icon:SetPoint("CENTER", border, "CENTER", 0, 0)
                icon:SetTexture(ItemTexture(entry.id, entry.link))

                local itemFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                itemFs:SetPoint("LEFT", layout.item, 0)
                itemFs:SetWidth(math.max(layout.w.item - 8, 40))
                itemFs:SetJustifyH("LEFT")
                itemFs:SetText(entry.link or ("item:" .. tostring(entry.id or "?")))

                local st = ClassStatusForItem(entry.id, class, spec)
                if st == "BiS" then
                    local pill = MakePill(row, "|cff7ddea8BiS|r", 0.28, 0.72, 0.52)
                    pill:SetPoint("LEFT", row, "LEFT", layout.status, 0)
                elseif st == "ALT" then
                    local pill = MakePill(row, "|cff8ec4eaALT|r", 0.32, 0.55, 0.78)
                    pill:SetPoint("LEFT", row, "LEFT", layout.status, 0)
                end

                local bossFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                bossFs:SetPoint("LEFT", layout.boss, 0)
                bossFs:SetWidth(math.max(layout.w.boss - 12, 40))
                bossFs:SetJustifyH("LEFT")
                local boss = entry.boss or "Unknown"
                local zone = entry.zone or raid.zone or ""
                bossFs:SetText("|cff9aa3b2" .. boss .. " / " .. zone .. "|r")

                row:SetScript("OnClick", function(self, button)
                    selectedLootIdx = self.idx
                    if button == "RightButton" then
                        AnnounceLoot(self.entry)
                    elseif IsShiftKeyDown and IsShiftKeyDown() then
                        InsertItemLink(self.entry and self.entry.link)
                    end
                end)
                row:SetScript("OnEnter", function(self)
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    if self.entry and self.entry.link then
                        GameTooltip:SetHyperlink(self.entry.link)
                    elseif self.entry and self.entry.id then
                        GameTooltip:SetHyperlink("item:" .. self.entry.id)
                    end
                    local status = ClassStatusForItem(self.entry and self.entry.id, class, spec)
                    if status then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("Gokox: " .. status .. " for " .. (spec or "?"), 0.45, 0.86, 0.68)
                        local mark=MARKS[self.entry and self.entry.id]
                        if mark then
                            GameTooltip:AddLine(mark.heroic and "Tier 10 upgrade: 264 to 277" or "Tier 10 upgrade: 251 to 264", 0.65, 0.75, 0.83)
                        end
                    elseif GBT_BIS then
                        GameTooltip:AddLine(" ")
                        GameTooltip:AddLine("Gokox: not BiS/ALT for " .. (spec or "?"), 0.7, 0.7, 0.7)
                    end
                    GameTooltip:AddLine("Shift-click: link in chat", 0.6, 0.6, 0.6)
                    GameTooltip:AddLine("Right-click: announce to raid/party", 0.6, 0.6, 0.6)
                    GameTooltip:Show()
                end)
                row:SetScript("OnLeave", function() GameTooltip:Hide() end)

                y = y + ROW_H
            end
        end
    end

    if lootList.emptyText then
        if shown == 0 then
            local emptyMessage = not raid and "No raids recorded for this character."
                or MineOnly() and "No loot won by your selected character(s) matches these filters."
                or "No loot matches these filters."
            lootList.emptyText:SetText("|cff8b93a3" .. emptyMessage .. "|r")
            lootList.emptyText:Show()
        else
            lootList.emptyText:Hide()
        end
    end
    if shown == 0 then
        y = 32
    end

    lootList.scrollChild:SetHeight(math.max(y, 1))
    if lootList.UpdateScrollChildRect then
        lootList:UpdateScrollChildRect()
    end
end

-- ============================================================
-- Dropdown popups
-- ============================================================
local openPopup

local function HidePopup()
    if openPopup then
        openPopup:Hide()
        openPopup = nil
    end
end

local function ShowPopup(anchor, items)
    HidePopup()
    local popup = CreateFrame("Frame", "GLH_Popup", UIParent)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetWidth(math.max(anchor:GetWidth() or 180, 220))
    popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    Paint(popup, 0.09, 0.11, 0.15, 0.98, 0.22, 0.25, 0.32, 1)
    local h = 4
    for _, item in ipairs(items) do
        local b = CreateFrame("Button", nil, popup)
        b:SetHeight(20)
        b:SetPoint("TOPLEFT", 2, -h)
        b:SetPoint("TOPRIGHT", -2, -h)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 8, 0)
        fs:SetText(item.text)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetTexture(0.22, 0.55, 0.48, 0.18)
        b:SetScript("OnClick", function()
            HidePopup()
            if item.func then item.func() end
        end)
        h = h + 20
    end
    popup:SetHeight(h + 4)
    popup:Show()
    openPopup = popup
end

local function MakeDropButton(parent, width, text)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 24)
    Paint(b, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", 8, 0)
    label:SetPoint("RIGHT", -18, 0)
    label:SetJustifyH("LEFT")
    label:SetText(text)
    b.label = label
    local arrow = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText("|cff9aa3b2v|r")
    b:SetScript("OnEnter", function(self)
        Paint(self, 0.12, 0.14, 0.19, 0.98, 0.32, 0.55, 0.50, 0.95)
    end)
    b:SetScript("OnLeave", function(self)
        Paint(self, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
    end)
    return b
end

local function MakeSlateButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 72, 22)
    Paint(b, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    b.label = fs
    b:SetScript("OnEnter", function(self)
        Paint(self, 0.12, 0.14, 0.19, 0.98, 0.32, 0.55, 0.50, 0.95)
    end)
    b:SetScript("OnLeave", function(self)
        Paint(self, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
    end)
    return b
end

local function MakeFilterPill(parent, key, text, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 72, 22)
    Paint(b, 0.09, 0.11, 0.15, 0.95, 0.22, 0.25, 0.32, 0.95)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    b.label = fs
    b.key = key
    b:SetScript("OnClick", function()
        statusFilter = key
        RefreshUI()
    end)
    return b
end

-- ============================================================
-- Main frame
-- ============================================================
local function CreateMainFrame()
    if mainFrame then return end
    if not db then InitDB() end

    mainFrame = CreateFrame("Frame", "GokoxLootHistoryFrame", UIParent)
    mainFrame:SetSize(math.max(db.options.width or 1000, 900), db.options.height or 580)
    mainFrame:SetPoint("CENTER")
    mainFrame:SetMovable(true)
    mainFrame:SetResizable(true)
    if mainFrame.SetMinResize then mainFrame:SetMinResize(900, 460) end
    if mainFrame.SetClampedToScreen then mainFrame:SetClampedToScreen(true) end
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")
    mainFrame:SetScript("OnDragStart", mainFrame.StartMoving)
    mainFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    mainFrame:SetFrameStrata("DIALOG")
    mainFrame:Hide()
    tinsert(UISpecialFrames, "GokoxLootHistoryFrame")

    Paint(mainFrame, 0.07, 0.08, 0.11, 0.88, 0.22, 0.25, 0.32, 1)

    -- Top band
    local headerBand = CreateFrame("Frame", nil, mainFrame)
    headerBand:SetPoint("TOPLEFT", 8, -8)
    headerBand:SetPoint("TOPRIGHT", -8, -8)
    headerBand:SetHeight(56)
    Paint(headerBand, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.9)

    local kicker = headerBand:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    kicker:SetPoint("TOPLEFT", 12, -8)
    kicker:SetText("LOOT HISTORY  ·  CHARACTER / SPEC")

    local specText = headerBand:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    specText:SetPoint("TOPLEFT", 12, -24)
    mainFrame.specText = specText

    local statusPill = CreateFrame("Frame", nil, headerBand)
    statusPill:SetSize(124, 20)
    statusPill:SetPoint("LEFT", specText, "RIGHT", 12, -1)
    Paint(statusPill, 0.09, 0.11, 0.15, 0.95, 0.35, 0.78, 0.62, 0.9)
    local statusText = statusPill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    statusText:SetPoint("CENTER", 0, 0)
    mainFrame.statusPill = statusPill
    mainFrame.statusText = statusText

    local close = MakeSlateButton(headerBand, "X", 22)
    close:SetPoint("TOPRIGHT", -8, -8)
    close:SetScript("OnClick", function() mainFrame:Hide() end)

    local refreshBtn = MakeSlateButton(headerBand, "Refresh", 68)
    refreshBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
    refreshBtn:SetScript("OnClick", function()
        CheckGroupState()
        ApplyAutoSpec(false)
        RefreshUI()
    end)

    local specBtn = MakeSlateButton(headerBand, "Spec", 56)
    specBtn:SetPoint("RIGHT", refreshBtn, "LEFT", -6, 0)
    specBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    specBtn:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            ClearManualSpec()
            Print("Spec set to auto-detect.")
            ApplyAutoSpec(true)
            return
        end
        local class = GetCurrentClass()
        local specs = SpecCycleList(class)
        if #specs == 0 then return end
        local current = db.options.manualOwner == CharKey() and db.options.manualSpec or GetAutoSpec()
        local nextIdx = 1
        for i, s in ipairs(specs) do
            if s == current then nextIdx = i % #specs + 1; break end
        end
        -- After the last spec, wrap back to auto.
        if current == specs[#specs] and db.options.manualSpec and db.options.manualOwner == CharKey() then
            ClearManualSpec()
            Print("Spec set to auto-detect.")
            ApplyAutoSpec(true)
            return
        end
        db.options.manualSpec = specs[nextIdx]
        db.options.manualClass = class
        db.options.manualOwner = CharKey()
        Print("Spec override: " .. db.options.manualSpec .. "  (right-click Spec for auto)")
        RefreshUI()
    end)
    specBtn:SetScript("OnEnter", function(self)
        Paint(self, 0.12, 0.14, 0.19, 0.98, 0.32, 0.55, 0.50, 0.95)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:AddLine("Left-click: cycle spec override")
        GameTooltip:AddLine("Right-click: auto-detect spec")
        GameTooltip:Show()
    end)
    specBtn:SetScript("OnLeave", function(self)
        Paint(self, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
        GameTooltip:Hide()
    end)
    mainFrame.specBtn = specBtn

    -- Metric strip
    local function MakeStat(index, caption)
        local box = CreateFrame("Frame", nil, mainFrame)
        box:SetSize(150, 46)
        box:SetPoint("TOPLEFT", 8 + (index - 1) * 158, -68)
        Paint(box, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
        local num = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        num:SetPoint("TOP", 0, -6)
        num:SetText("0")
        local cap = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        cap:SetPoint("BOTTOM", 0, 6)
        cap:SetText(caption)
        return num
    end
    mainFrame.statRaids = MakeStat(1, "Raids")
    mainFrame.statLoot = MakeStat(2, "Loot Items")
    mainFrame.statBis = MakeStat(3, "BiS Matches")
    mainFrame.statAlt = MakeStat(4, "ALT Matches")

    -- Filter toolbar
    local charLabel = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    charLabel:SetPoint("TOPLEFT", 10, -124)
    charLabel:SetText("CHARACTER")

    charDrop = MakeDropButton(mainFrame, 200, "All Characters")
    charDrop:SetPoint("TOPLEFT", 10, -138)
    charDrop:SetScript("OnClick", function(self)
        local items = {
            { text = "All Characters", func = function() SetCharacterFilter(FILTER_ALL); selectedRaidId = nil; RefreshUI() end },
            { text = "This Character (" .. PlayerName() .. ")", func = function() SetCharacterFilter(PlayerName()); selectedRaidId = nil; RefreshUI() end },
        }
        for _, name in ipairs(GetPlayedCharacters()) do
            if name ~= PlayerName() then
                local captured = name
                table.insert(items, {
                    text = captured,
                    func = function() SetCharacterFilter(captured); selectedRaidId = nil; RefreshUI() end,
                })
            end
        end
        ShowPopup(self, items)
    end)

    local raidLabel = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    raidLabel:SetPoint("LEFT", charLabel, "RIGHT", 150, 0)
    raidLabel:SetText("RAID")

    raidDrop = MakeDropButton(mainFrame, 250, "Select Raid")
    raidDrop:SetPoint("LEFT", charDrop, "RIGHT", 8, 0)
    raidDrop:SetScript("OnClick", function(self)
        local items = {}
        for _, r in ipairs(SortedRaids()) do
            local raid = r
            local drops = RaidDropCount(raid)
            if RaidShownForFilter(raid) then
                table.insert(items, {
                    text = (raid.date or "") .. "  " .. DisplayZone(raid) .. "  (" .. drops .. ")",
                    func = function()
                        selectedRaidId = raid.id
                        selectedLootIdx = nil
                        RefreshUI()
                    end,
                })
            end
        end
        if #items == 0 then
            local emptyLabel = "No raids saved"
            if characterFilter and characterFilter ~= FILTER_ALL then
                emptyLabel = "No raids recorded for this character"
            end
            table.insert(items, { text = emptyLabel, func = function() end })
        end
        ShowPopup(self, items)
    end)

    mainFrame.filterPills = {}
    local pillAll = MakeFilterPill(mainFrame, "all", "All", 52)
    pillAll:SetPoint("LEFT", raidDrop, "RIGHT", 10, 0)
    local pillBisAlt = MakeFilterPill(mainFrame, "bisalt", "BiS / ALT", 78)
    pillBisAlt:SetPoint("LEFT", pillAll, "RIGHT", 6, 0)
    local pillBis = MakeFilterPill(mainFrame, "bis", "BiS Only", 70)
    pillBis:SetPoint("LEFT", pillBisAlt, "RIGHT", 6, 0)
    mainFrame.filterPills.all = pillAll
    mainFrame.filterPills.bisalt = pillBisAlt
    mainFrame.filterPills.bis = pillBis

    local mineBtn = MakeFilterPill(mainFrame, "mine", "Mine", 64)
    mainFrame.mineBtn = mineBtn
    mineBtn:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", -12, -138)
    pillBis:ClearAllPoints()
    pillBis:SetPoint("RIGHT", mineBtn, "LEFT", -6, 0)
    pillBisAlt:ClearAllPoints()
    pillBisAlt:SetPoint("RIGHT", pillBis, "LEFT", -6, 0)
    pillAll:ClearAllPoints()
    pillAll:SetPoint("RIGHT", pillBisAlt, "LEFT", -6, 0)
    raidDrop:SetPoint("RIGHT", pillAll, "LEFT", -8, 0)
    mineBtn:SetScript("OnClick", function()
        selectedLootIdx = nil
        GokoxLootHistory_SetMineOnly(not MineOnly())
    end)
    mineBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Mine: only loot won by your selected character")
        GameTooltip:AddLine("All Characters: loot won by any recorded toon.", 0.7, 0.75, 0.8)
        GameTooltip:AddLine("Combines with All / BiS / ALT. Never deletes loot.", 0.7, 0.75, 0.8)
        GameTooltip:Show()
    end)
    mineBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Column headers
    local header = CreateFrame("Frame", nil, mainFrame)
    header:SetPoint("TOPLEFT", 10, -170)
    header:SetPoint("TOPRIGHT", -36, -170)
    header:SetHeight(20)
    Paint(header, 0.11, 0.12, 0.16, 0.96, 0.22, 0.25, 0.32, 0.7)
    mainFrame.header = header
    mainFrame.headerLabels = {}
    local function HeaderText(key, text)
        local fs = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetJustifyH("LEFT")
        fs:SetText("|cffe0b45a" .. text .. "|r")
        mainFrame.headerLabels[key] = fs
        return fs
    end
    HeaderText("time", "Time")
    HeaderText("winner", "Winner")
    HeaderText("item", "Item")
    HeaderText("status", "Status")
    HeaderText("boss", "Boss / Zone")

    local resizeKeys = { "time", "winner", "item", "status" }
    mainFrame.resizeHandles = {}
    for _, key in ipairs(resizeKeys) do
        local handle = CreateFrame("Button", nil, header)
        handle:SetWidth(7)
        handle:SetHeight(20)
        handle:EnableMouse(true)
        handle:RegisterForClicks("LeftButtonUp")
        local grip = handle:CreateTexture(nil, "OVERLAY")
        grip:SetPoint("TOP", 0, 0)
        grip:SetPoint("BOTTOM", 0, 0)
        grip:SetWidth(1)
        grip:SetTexture(0.85, 0.72, 0.38, 0.55)
        handle.key = key
        handle:SetScript("OnMouseDown", function(self)
            self.dragging = true
            local scale = 1
            if UIParent and UIParent.GetEffectiveScale then
                scale = UIParent:GetEffectiveScale() or 1
            end
            self.startX = (GetCursorPosition() or 0) / scale
            self.startW = colWidths[self.key]
        end)
        handle:SetScript("OnUpdate", function(self)
            if not self.dragging then return end
            local scale = 1
            if UIParent and UIParent.GetEffectiveScale then
                scale = UIParent:GetEffectiveScale() or 1
            end
            local x = (GetCursorPosition() or 0) / scale
            colWidths[self.key] = ClampColWidth(self.key, self.startW + (x - self.startX))
            SaveColWidths()
            RefreshUI()
        end)
        handle:SetScript("OnMouseUp", function(self)
            self.dragging = false
            SaveColWidths()
        end)
        handle:SetScript("OnClick", function(self)
            local now = GetTime and GetTime() or 0
            if self.lastClick and (now - self.lastClick) < 0.35 then
                ResetColWidths()
                RefreshUI()
            end
            self.lastClick = now
        end)
        handle:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine("Drag to resize column")
            GameTooltip:AddLine("Double-click to reset columns")
            GameTooltip:Show()
        end)
        handle:SetScript("OnLeave", function() GameTooltip:Hide() end)
        mainFrame.resizeHandles[key] = handle
    end

    mainFrame.LayoutHeader = function(layout)
        local labels = mainFrame.headerLabels
        if not labels then return end
        labels.time:ClearAllPoints()
        labels.time:SetPoint("LEFT", layout.time, 0)
        labels.time:SetWidth(layout.w.time - 6)
        labels.winner:ClearAllPoints()
        labels.winner:SetPoint("LEFT", layout.winner, 0)
        labels.winner:SetWidth(layout.w.winner - 6)
        labels.item:ClearAllPoints()
        labels.item:SetPoint("LEFT", layout.item, 0)
        labels.item:SetWidth(layout.w.item - 6)
        labels.status:ClearAllPoints()
        labels.status:SetPoint("LEFT", layout.status, 0)
        labels.status:SetWidth(layout.w.status - 4)
        labels.boss:ClearAllPoints()
        labels.boss:SetPoint("LEFT", layout.boss, 0)
        labels.boss:SetWidth(layout.w.boss - 8)
        local hx = {
            time = layout.winner,
            winner = layout.icon,
            item = layout.status,
            status = layout.boss,
        }
        for key, handle in pairs(mainFrame.resizeHandles) do
            handle:ClearAllPoints()
            handle:SetPoint("LEFT", header, "LEFT", hx[key] - 3, 0)
        end
    end

    lootList = CreateFrame("ScrollFrame", "GLH_LootList", mainFrame, "UIPanelScrollFrameTemplate")
    lootList:SetPoint("TOPLEFT", 10, -192)
    lootList:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -36, 36)
    Paint(lootList, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)
    lootList.scrollChild = CreateFrame("Frame", nil, lootList)
    lootList.scrollChild:SetSize(900, 1)
    lootList:SetScrollChild(lootList.scrollChild)

    lootList.emptyText = lootList:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lootList.emptyText:SetPoint("TOPLEFT", 10, -12)
    lootList.emptyText:SetText("|cff8b93a3No raids recorded for this character.|r")
    lootList.emptyText:Hide()

    mainFrame.dividers = {}
    local function Divider()
        local d = lootList:CreateTexture(nil, "ARTWORK")
        d:SetWidth(1)
        d:SetTexture(1, 1, 1, 0.06)
        table.insert(mainFrame.dividers, d)
        return d
    end
    Divider(); Divider(); Divider(); Divider()
    local oldLayoutHeader = mainFrame.LayoutHeader
    mainFrame.LayoutHeader = function(layout)
        oldLayoutHeader(layout)
        local xs = { layout.winner, layout.icon, layout.status, layout.boss }
        for i, d in ipairs(mainFrame.dividers) do
            d:ClearAllPoints()
            d:SetPoint("TOPLEFT", lootList, "TOPLEFT", xs[i], 0)
            d:SetPoint("BOTTOMLEFT", lootList, "BOTTOMLEFT", xs[i], 0)
        end
    end

    local footer = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", 12, 12)
    footer:SetText("Shift-Click: Link   ·   Right-Click: Post   ·   Mine: your loot")

    local grip = CreateFrame("Button", nil, mainFrame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        mainFrame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        mainFrame:StopMovingOrSizing()
        db.options.width = mainFrame:GetWidth()
        db.options.height = mainFrame:GetHeight()
        RefreshUI()
    end)

    mainFrame:SetScript("OnShow", function()
        HidePopup()
        ApplyAutoSpec(false)
        EnsureCharacterFilter()
        EnsureSelectedRaid()
        RefreshUI()
    end)
    mainFrame:SetScript("OnHide", function()
        HidePopup()
    end)
end

local function ToggleUI()
    CreateMainFrame()
    if mainFrame:IsShown() then
        mainFrame:Hide()
    else
        mainFrame:Show()
    end
end

-- ============================================================
-- Minimap button
-- ============================================================
local function CreateMinimapButton()
    if minimapBtn then return end
    minimapBtn = CreateFrame("Button", "GLH_MinimapBtn", Minimap)
    minimapBtn:SetSize(28, 28)
    minimapBtn:SetFrameStrata("MEDIUM")
    minimapBtn:SetPoint("TOPLEFT", Minimap, "BOTTOMLEFT", -10, 10)
    minimapBtn:SetNormalTexture("Interface\\AddOns\\GokoxLootHistory\\GokoxLootHistory")
    minimapBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    minimapBtn:SetScript("OnClick", ToggleUI)
    minimapBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Gokox Loot History " .. VERSION)
        GameTooltip:AddLine("Left-click to open", 0.8, 0.8, 0.8)
        local label = GroupStatusLabel()
        GameTooltip:AddLine(label, 0.7, 0.85, 0.78)
        GameTooltip:Show()
    end)
    minimapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    minimapBtn:Hide()
end

-- ============================================================
-- Events & slash
-- ============================================================
local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("PARTY_MEMBERS_CHANGED")
eventFrame:RegisterEvent("RAID_ROSTER_UPDATE")
eventFrame:RegisterEvent("CHAT_MSG_LOOT")
eventFrame:RegisterEvent("PLAYER_LOGOUT")
eventFrame:RegisterEvent("PLAYER_TALENT_UPDATE")
eventFrame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
eventFrame:RegisterEvent("CHARACTER_POINTS_CHANGED")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        InitDB()
        RestoreBoss()
        CreateMinimapButton()
        Print("Loaded v" .. VERSION .. ". Tracks epic loot in party/raid. History stays after you leave. /glh")
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not db then InitDB() end
        RestoreBoss()
        if currentRaidId and (not db.raids[currentRaidId] or not OwnerMatchesPlayer(db.raids[currentRaidId], PlayerName())) then
            currentRaidId = nil
        end
        characterFilter = nil
        selectedRaidId = nil
        local activeId = ActiveSessionId()
        if activeId then
            UpgradeSessionZone(db.raids[activeId])
        end
        CheckGroupState()
        ApplyAutoSpec(true)
        StartSpecRetry()
    elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
        CheckGroupState()
        RefreshClassCache()
    elseif event == "CHAT_MSG_LOOT" then
        OnChatLoot(arg1)
    elseif event == "ZONE_CHANGED_NEW_AREA" then
        if not db then InitDB() end
        OnBossZoneChanged()
        local id = currentRaidId or ActiveSessionId()
        if id and db.raids[id] and OwnerMatchesPlayer(db.raids[id], PlayerName()) then
            UpgradeSessionZone(db.raids[id])
        end
        if mainFrame and mainFrame:IsShown() and RefreshUI then
            RefreshUI()
        end
    elseif event == "PLAYER_TALENT_UPDATE" or event == "CHARACTER_POINTS_CHANGED" then
        ApplyAutoSpec(true)
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" then
        -- Dual-spec swap returns to automatic detection.
        ClearManualSpec()
        ApplyAutoSpec(true)
        StartSpecRetry()
    elseif event == "PLAYER_LOGOUT" then
        if db then
            if currentRaidId and db.raids[currentRaidId] and OwnerMatchesPlayer(db.raids[currentRaidId], PlayerName()) then
                SetActiveSession(currentRaidId)
            end
        end
    end
end)

eventFrame:SetScript("OnUpdate", function(self, elapsed)
    if not specRetry.pending then return end
    specRetry.elapsed = specRetry.elapsed + (elapsed or 0)
    if specRetry.elapsed < 1 then return end
    specRetry.elapsed = 0
    specRetry.tries = specRetry.tries + 1
    local spec = ApplyAutoSpec(true)
    if spec or specRetry.tries >= 4 then
        specRetry.pending = false
    end
end)

SLASH_GOKOXLOOTHISTORY1 = "/glh"
SLASH_GOKOXLOOTHISTORY2 = "/gokoxloot"
SlashCmdList = SlashCmdList or {}
SlashCmdList["GOKOXLOOTHISTORY"] = function(msg)
    if not db then InitDB() end
    msg = Trim(msg or ""):lower()
    if msg == "status" then
        Print(isActive and "ACTIVE – tracking epic loot" or "Inactive (not in group/raid)")
        Print("Raids saved: " .. CountRaids())
        local lootN = 0
        for _, r in pairs(db.raids) do lootN = lootN + #(r.loot or {}) end
        Print("Loot entries: " .. lootN)
    elseif msg == "debug" then
        debugMode = not debugMode
        Print("Debug " .. (debugMode and "ON" or "OFF"))
    elseif msg == "clear" or msg == "clear test" or msg == "test" then
        Print("History is protected; clear and test commands have been removed.")
    elseif msg == "help" then
        Print("/glh - open history")
        Print("/glh status - tracking and saved counts")
        Print("Mine - filter loot won by your selected character(s); does not erase history.")
        Print("/glh debug - toggle debug messages")
        Print("/glh resetcols - restore default column widths")
    elseif msg == "resetcols" then
        ResetColWidths()
        Print("Column widths reset.")
        if mainFrame and mainFrame:IsShown() then RefreshUI() end
    else
        ToggleUI()
    end
end

function GokoxLootHistory_CharacterOptions()
    local options = { "All Characters", "This Character (" .. PlayerName() .. ")" }
    for _, name in ipairs(GetPlayedCharacters()) do
        if name ~= PlayerName() then
            table.insert(options, name)
        end
    end
    return options
end

function GokoxLootHistory_RaidOptions()
    local options = {}
    for _, raid in ipairs(SortedRaids()) do
        if RaidShownForFilter(raid) then
            table.insert(options, {
                id = raid.id,
                zone = DisplayZone(raid),
                owner = SessionOwner(raid),
                drops = RaidDropCount(raid),
            })
        end
    end
    return options
end

function GokoxLootHistory_SelectRaid(id)
    selectedRaidId = tonumber(id)
end

function GokoxLootHistory_VisibleWinners()
    local winners = {}
    if not db then return winners end
    EnsureCharacterFilter()
    EnsureSelectedRaid()
    local raid = selectedRaidId and db.raids[selectedRaidId]
    if not raid or not RaidShownForFilter(raid) then return winners end
    local class, spec = GetFilterClassSpec()
    local mineWinners = MineWinnerSet()
    for _, entry in ipairs(raid.loot or {}) do
        if EntryVisible(entry) and EntryMatchesWinner(entry, mineWinners) and EntryMatchesStatus(entry, class, spec) then
            table.insert(winners, entry.winner)
        end
    end
    return winners
end

function GokoxLootHistory_SelectedRaidZone()
    if not db then return nil end
    EnsureSelectedRaid()
    local raid = selectedRaidId and db.raids[selectedRaidId]
    return raid and DisplayZone(raid) or nil
end

function GokoxLootHistory_LastBoss()
    return CurrentBossName()
end
