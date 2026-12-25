--[[
  Gokox Loot History 1.8  –  WoW 3.3.5a (WotLK / Warmane)
  Records epic and legendary loot while in a party or raid.
  Uses GBT_BIS from GokoxBiSTracker when that addon is loaded.
  History is kept in SavedVariables and stays viewable after leaving the group.
  Slash: /glh   or   /gokoxloot
]]

local ADDON = "GokoxLootHistory"
local VERSION = "1.8"
local db
local isActive = false
local currentRaidId = nil
local lastBoss = nil
local debugMode = false
local playerClassCache = {}

local mainFrame, lootList, toonDrop, raidDrop
local selectedRaidId, selectedLootIdx, selectedToon, onlyNeeds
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

local function GetZone()
    local zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "Unknown"
    if zone == "" then zone = "Unknown" end
    return zone
end

local function PlayerName()
    return (UnitName and UnitName("player")) or "Unknown"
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

local function ItemTexture(itemId, link)
    if itemId and GetItemIcon then
        local tex = GetItemIcon(itemId)
        if tex then return tex end
    end
    if GetItemInfo then
        local query = link or itemId
        if query then
            local _, _, _, _, _, _, _, _, _, tex = GetItemInfo(query)
            if tex then return tex end
        end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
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

local function GetWhoNeeds(itemId)
    local results = {}
    if not GBT_BIS or not itemId then return results end

    for class, specs in pairs(GBT_BIS) do
        for spec, list in pairs(specs) do
            for _, entry in ipairs(list) do
                if entry.id == itemId then
                    table.insert(results, {
                        class  = class,
                        spec   = spec,
                        status = "BiS",
                        slot   = entry.slot,
                        src    = entry.src or "",
                    })
                elseif entry.alt then
                    for _, altId in ipairs(entry.alt) do
                        if altId == itemId then
                            table.insert(results, {
                                class  = class,
                                spec   = spec,
                                status = "ALT",
                                slot   = entry.slot,
                                src    = entry.src or "",
                            })
                            break
                        end
                    end
                end
            end
        end
    end
    return results
end

local function SpecStatusForItem(itemId, class, spec)
    if not itemId or not class or not spec then return nil end
    local who = GetWhoNeeds(itemId)
    local sawAlt = false
    for _, w in ipairs(who) do
        if w.class == class and w.spec == spec then
            if w.status == "BiS" then return "BiS" end
            if w.status == "ALT" then sawAlt = true end
        end
    end
    if sawAlt then return "ALT" end
    return nil
end

local function GetCurrentClass()
    local _, class = UnitClass("player")
    return class
end

local function GetAutoSpec()
    local class = GetCurrentClass()
    local specs = TREE_SPECS[class]
    if not specs then return nil end
    local maxPoints, best = 0, 1
    for i = 1, 3 do
        local pts = 0
        if GetTalentTabInfo then
            -- Same call signature GokoxBiSTracker uses on 3.3.5a / Warmane.
            local _, _, points = GetTalentTabInfo(i)
            pts = tonumber(points) or 0
        end
        if pts > maxPoints then
            maxPoints = pts
            best = i
        end
    end
    return specs[best]
end

local function GetDisplayClassSpec()
    local class = (db and db.options and db.options.manualClass) or GetCurrentClass()
    local spec  = (db and db.options and db.options.manualSpec) or GetAutoSpec() or "?"
    return class, spec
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
    if db.options.autoTrack == nil then db.options.autoTrack = true end
    NormalizeRaids()
    if db.currentRaidId then
        db.currentRaidId = tonumber(db.currentRaidId)
        if not db.raids[db.currentRaidId] then
            db.currentRaidId = nil
        end
    end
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

-- ============================================================
-- Boss / zone
-- ============================================================
local function UpdateLastBoss()
    if not UnitExists or not UnitExists("target") then return end
    if UnitIsPlayer and UnitIsPlayer("target") then return end
    if UnitCanAttack and not UnitCanAttack("player", "target") then return end
    local name = UnitName("target")
    local level = UnitLevel and UnitLevel("target") or 0
    local classif = UnitClassification and UnitClassification("target") or ""
    if name and (level == -1 or level >= 80 or classif == "worldboss" or classif == "rareelite" or classif == "elite") then
        lastBoss = name
    end
end

local bossFrame = CreateFrame("Frame")
bossFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
bossFrame:RegisterEvent("UNIT_TARGET")
bossFrame:RegisterEvent("LOOT_OPENED")
bossFrame:SetScript("OnEvent", function()
    UpdateLastBoss()
end)

-- ============================================================
-- Raid session
-- ============================================================
local SESSION_RESUME_SEC = 6 * 60 * 60

local function StartRaidSession()
    local id = db.nextRaidId or 1
    db.nextRaidId = id + 1
    currentRaidId = id
    db.currentRaidId = id
    db.raids[id] = {
        id      = id,
        date    = NowString(),
        started = NowStamp(),
        zone    = GetZone(),
        size    = GroupSize(),
        loot    = {},
    }
    Print("New raid session #" .. id .. " started in " .. db.raids[id].zone)
end

local function ResumeSession(id)
    currentRaidId = id
    db.currentRaidId = id
    local r = db.raids[id]
    if r then
        r.zone = GetZone()
        r.size = GroupSize()
        Debug("Resumed raid session #" .. id)
    end
end

local function CanResumeSession()
    local id = db and tonumber(db.currentRaidId)
    if not id or not db.raids[id] then return false end
    local r = db.raids[id]
    local zone = GetZone()
    if r.zone and zone and r.zone == zone then
        return true
    end
    local started = r.started or 0
    if started > 0 and NowStamp() - started <= SESSION_RESUME_SEC then
        return true
    end
    if db.lastLeftAt and NowStamp() - db.lastLeftAt <= 30 * 60 then
        return true
    end
    return false
end

local function EnsureSession()
    if currentRaidId and db.raids[currentRaidId] then
        local r = db.raids[currentRaidId]
        r.zone = GetZone()
        r.size = GroupSize()
        return
    end
    if CanResumeSession() then
        ResumeSession(tonumber(db.currentRaidId))
        return
    end
    StartRaidSession()
end

local function EndRaidSession()
    db.lastLeftAt = NowStamp()
    -- Keep db.currentRaidId so a reload / rejoin can resume, and so solo
    -- viewing can still open the raid that just ended.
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
        boss    = lastBoss or "Unknown",
        test    = isTest and true or nil,
    }
    table.insert(r.loot, entry)

    local who = GetWhoNeeds(itemId)
    local bisCount, altCount = 0, 0
    for _, w in ipairs(who) do
        if w.status == "BiS" then bisCount = bisCount + 1
        elseif w.status == "ALT" then altCount = altCount + 1 end
    end
    local extra = ""
    if bisCount > 0 or altCount > 0 then
        extra = string.format("  |cff00ff00BiS:%d|r  |cff66bbffALT:%d|r", bisCount, altCount)
    end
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
    if CanResumeSession() then
        ResumeSession(tonumber(db.currentRaidId))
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
local function CreateRow(parent, height)
    local f = CreateFrame("Button", nil, parent)
    f:SetHeight(height or 20)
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
    local regions = { parent:GetRegions() }
    for _, r in ipairs(regions) do
        if r.glhOwned then
            r:Hide()
        end
    end
end

local function GetAllToons()
    local toons, seen = {}, {}
    if not db or not db.raids then return toons end
    for _, r in pairs(db.raids) do
        for _, e in ipairs(r.loot or {}) do
            local w = e.winner or "Unknown"
            if not seen[w] then
                seen[w] = true
                table.insert(toons, w)
            end
        end
    end
    table.sort(toons)
    return toons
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
    if selectedRaidId and db.raids[selectedRaidId] then
        return
    end
    if currentRaidId and db.raids[currentRaidId] then
        selectedRaidId = currentRaidId
        return
    end
    if db.currentRaidId and db.raids[db.currentRaidId] then
        selectedRaidId = db.currentRaidId
        return
    end
    selectedRaidId = LatestRaidId()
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
    pill:SetSize(36, 16)
    local bg = pill:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(r, g, b, 0.28)
    local edge = pill:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", 0, 0)
    edge:SetPoint("BOTTOMRIGHT", 0, 0)
    edge:SetTexture(r, g, b, 0.7)
    local inner = pill:CreateTexture(nil, "ARTWORK")
    inner:SetPoint("TOPLEFT", 1, -1)
    inner:SetPoint("BOTTOMRIGHT", -1, 1)
    inner:SetTexture(0.02, 0.03, 0.04, 0.85)
    local fs = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    pill.label = fs
    return pill
end

-- ============================================================
-- Refresh
-- ============================================================
function RefreshUI()
    if not mainFrame or not db then return end
    EnsureSelectedRaid()

    local class, spec = GetDisplayClassSpec()
    if mainFrame.specText then
        mainFrame.specText:SetText("|cffaaaaaa" .. (PlayerName() or "") .. " - " .. (spec or "?") .. "|r")
    end
    if mainFrame.statusText then
        if isActive then
            mainFrame.statusText:SetText("|cff00ff00IN GROUP|r")
        else
            mainFrame.statusText:SetText("|cffff3333NOT IN GROUP|r")
        end
    end

    local raidCount = CountRaids()
    local lootCount, bisMatches, altMatches = 0, 0, 0
    local raid = selectedRaidId and db.raids[selectedRaidId]
    if raid and raid.loot then
        for _, entry in ipairs(raid.loot) do
            if not selectedToon or entry.winner == selectedToon then
                lootCount = lootCount + 1
                local st = SpecStatusForItem(entry.id, class, spec)
                if st == "BiS" then bisMatches = bisMatches + 1
                elseif st == "ALT" then altMatches = altMatches + 1 end
            end
        end
    else
        for _, r in pairs(db.raids) do
            lootCount = lootCount + #(r.loot or {})
        end
    end

    if mainFrame.statRaids then mainFrame.statRaids:SetText(tostring(raidCount)) end
    if mainFrame.statLoot then mainFrame.statLoot:SetText(tostring(lootCount)) end
    if mainFrame.statBis then mainFrame.statBis:SetText(tostring(bisMatches)) end
    if mainFrame.statAlt then mainFrame.statAlt:SetText(tostring(altMatches)) end

    if toonDrop and toonDrop.label then
        toonDrop.label:SetText(selectedToon or "All Toons")
    end
    if raidDrop and raidDrop.label then
        if raid then
            raidDrop.label:SetText("#" .. raid.id .. "  " .. (raid.zone or ""))
        else
            raidDrop.label:SetText("Select Raid")
        end
    end

    ClearChildren(lootList.scrollChild)
    local y = 0
    local shown = 0
    if raid and raid.loot then
        for i, entry in ipairs(raid.loot) do
            if not selectedToon or entry.winner == selectedToon then
                local who = GetWhoNeeds(entry.id)
                local needsForSelected = false
                for _, w in ipairs(who) do
                    if onlyNeeds and class and spec and w.class == class and w.spec == spec then
                        needsForSelected = true
                    end
                end
                if not onlyNeeds or needsForSelected then
                    shown = shown + 1
                    local row = CreateRow(lootList.scrollChild, 22)
                    row:SetPoint("TOPLEFT", 0, -y)
                    row:SetPoint("TOPRIGHT", 0, -y)
                    row.idx = i
                    row.entry = entry

                    local shade = row:CreateTexture(nil, "BACKGROUND")
                    shade:SetAllPoints()
                    if shown % 2 == 0 then
                        shade:SetTexture(1, 1, 1, 0.035)
                    else
                        shade:SetTexture(0, 0, 0, 0.12)
                    end
                    local hover = row:CreateTexture(nil, "HIGHLIGHT")
                    hover:SetAllPoints()
                    hover:SetTexture(0.2, 0.7, 0.35, 0.18)

                    local timeFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    timeFs:SetPoint("LEFT", 6, 0)
                    timeFs:SetWidth(78)
                    timeFs:SetJustifyH("LEFT")
                    timeFs:SetText("|cffcccccc" .. (entry.time or "") .. "|r")

                    local winFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    winFs:SetPoint("LEFT", 90, 0)
                    winFs:SetWidth(110)
                    winFs:SetJustifyH("LEFT")
                    winFs:SetText(ColoredName(entry.winner, entry.class))

                    local icon = row:CreateTexture(nil, "ARTWORK")
                    icon:SetSize(18, 18)
                    icon:SetPoint("LEFT", 206, 0)
                    icon:SetTexture(ItemTexture(entry.id, entry.link))
                    local border = row:CreateTexture(nil, "OVERLAY")
                    border:SetPoint("TOPLEFT", icon, "TOPLEFT", -1, 1)
                    border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 1, -1)
                    border:SetTexture(0, 0, 0, 0.9)
                    icon:SetDrawLayer("OVERLAY")

                    local itemFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    itemFs:SetPoint("LEFT", 230, 0)
                    itemFs:SetPoint("RIGHT", row, "RIGHT", -250, 0)
                    itemFs:SetJustifyH("LEFT")
                    itemFs:SetText(entry.link or ("item:" .. tostring(entry.id or "?")))

                    local st = SpecStatusForItem(entry.id, class, spec)
                    if st == "BiS" then
                        local pill = MakePill(row, "|cff00ff00BiS|r", 0.1, 0.8, 0.2)
                        pill:SetPoint("RIGHT", row, "RIGHT", -196, 0)
                    elseif st == "ALT" then
                        local pill = MakePill(row, "|cff66bbffALT|r", 0.2, 0.5, 0.9)
                        pill:SetPoint("RIGHT", row, "RIGHT", -196, 0)
                    end

                    local bossFs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    bossFs:SetPoint("RIGHT", -8, 0)
                    bossFs:SetWidth(180)
                    bossFs:SetJustifyH("LEFT")
                    local boss = entry.boss or "Unknown"
                    local zone = entry.zone or raid.zone or ""
                    bossFs:SetText("|cffaaaaaa" .. boss .. " / " .. zone .. "|r")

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
                        local status = SpecStatusForItem(self.entry and self.entry.id, class, spec)
                        if status then
                            GameTooltip:AddLine(" ")
                            GameTooltip:AddLine("Gokox: " .. status .. " for " .. (spec or "?"), 0.4, 1, 0.4)
                        elseif GBT_BIS then
                            GameTooltip:AddLine(" ")
                            GameTooltip:AddLine("Gokox: not BiS/ALT for " .. (spec or "?"), 0.7, 0.7, 0.7)
                        end
                        GameTooltip:AddLine("Shift-click: link in chat", 0.6, 0.6, 0.6)
                        GameTooltip:AddLine("Right-click: announce to raid/party", 0.6, 0.6, 0.6)
                        GameTooltip:Show()
                    end)
                    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

                    y = y + 22
                end
            end
        end
    end

    if shown == 0 then
        local empty = lootList.scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        empty:SetPoint("TOPLEFT", 8, -8)
        empty:SetText("|cff888888No loot entries for this selection. Choose a raid or wait for epic loot to be recorded.|r")
        y = 28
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
    popup:SetWidth(anchor:GetWidth() or 160)
    popup:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    local bg = popup:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(0.02, 0.05, 0.03, 0.95)
    local h = 4
    for _, item in ipairs(items) do
        local b = CreateFrame("Button", nil, popup)
        b:SetHeight(18)
        b:SetPoint("TOPLEFT", 2, -h)
        b:SetPoint("TOPRIGHT", -2, -h)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 6, 0)
        fs:SetText(item.text)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetTexture(0.2, 0.7, 0.3, 0.25)
        b:SetScript("OnClick", function()
            HidePopup()
            if item.func then item.func() end
        end)
        h = h + 18
    end
    popup:SetHeight(h + 4)
    popup:Show()
    openPopup = popup
end

local function MakeDropButton(parent, width, text)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 22)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(0.12, 0.38, 0.18, 0.95)
    local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", 8, 0)
    label:SetText(text)
    b.label = label
    local arrow = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    arrow:SetPoint("RIGHT", -8, 0)
    arrow:SetText("v")
    return b
end

local function MakeGreenButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 90, 22)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(0.12, 0.38, 0.18, 0.95)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    b:SetScript("OnEnter", function(self)
        bg:SetTexture(0.18, 0.5, 0.24, 1)
    end)
    b:SetScript("OnLeave", function(self)
        bg:SetTexture(0.12, 0.38, 0.18, 0.95)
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
    mainFrame:SetSize(db.options.width or 980, db.options.height or 560)
    mainFrame:SetPoint("CENTER")
    mainFrame:SetMovable(true)
    mainFrame:SetResizable(true)
    if mainFrame.SetMinResize then mainFrame:SetMinResize(760, 420) end
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")
    mainFrame:SetScript("OnDragStart", mainFrame.StartMoving)
    mainFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
    end)
    mainFrame:SetFrameStrata("DIALOG")
    mainFrame:Hide()
    tinsert(UISpecialFrames, "GokoxLootHistoryFrame")

    local bg = mainFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(0.01, 0.02, 0.03, 0.82)

    local border = CreateFrame("Frame", nil, mainFrame)
    border:SetAllPoints()
    if border.SetBackdrop then
        border:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 8,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        border:SetBackdropBorderColor(0.15, 0.2, 0.18, 1)
    end

    local classLabel = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    classLabel:SetPoint("TOPLEFT", 16, -12)
    classLabel:SetText("|cffaaaaaaCLASS / SPEC|r")

    local specText = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    specText:SetPoint("TOPLEFT", 16, -26)
    mainFrame.specText = specText

    local changeSpec = MakeGreenButton(mainFrame, "Change spec", 100)
    changeSpec:SetPoint("TOPRIGHT", -36, -14)
    changeSpec:SetScript("OnClick", function()
        local class = GetCurrentClass()
        local specs = TREE_SPECS[class] or {}
        if #specs == 0 then return end
        local current = db.options.manualSpec or GetAutoSpec()
        local nextIdx = 1
        for i, s in ipairs(specs) do
            if s == current then nextIdx = i % #specs + 1; break end
        end
        db.options.manualSpec = specs[nextIdx]
        db.options.manualClass = class
        Print("Spec set to " .. db.options.manualSpec)
        RefreshUI()
    end)

    local close = CreateFrame("Button", nil, mainFrame)
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", -10, -14)
    local closeBg = close:CreateTexture(nil, "BACKGROUND")
    closeBg:SetAllPoints()
    closeBg:SetTexture(0.55, 0.08, 0.08, 0.95)
    local closeX = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeX:SetPoint("CENTER", 0, 0)
    closeX:SetText("|cffff4444X|r")
    close:SetScript("OnClick", function() mainFrame:Hide() end)

    -- Stats row
    local function MakeStat(x, caption)
        local box = CreateFrame("Frame", nil, mainFrame)
        box:SetSize(110, 42)
        box:SetPoint("TOPLEFT", x, -52)
        local sbg = box:CreateTexture(nil, "BACKGROUND")
        sbg:SetAllPoints()
        sbg:SetTexture(0, 0, 0, 0.25)
        local num = box:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        num:SetPoint("TOP", 0, -4)
        num:SetText("0")
        local cap = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        cap:SetPoint("BOTTOM", 0, 4)
        cap:SetText("|cffaaaaaa" .. caption .. "|r")
        return num
    end
    mainFrame.statRaids = MakeStat(16, "Raids")
    mainFrame.statLoot = MakeStat(130, "Loot items")
    mainFrame.statBis = MakeStat(244, "BiS matches")
    mainFrame.statAlt = MakeStat(358, "ALT matches")

    local status = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    status:SetPoint("TOPLEFT", 490, -64)
    mainFrame.statusText = status

    toonDrop = MakeDropButton(mainFrame, 160, "All Toons")
    toonDrop:SetPoint("TOPLEFT", 16, -104)
    toonDrop:SetScript("OnClick", function(self)
        local items = {
            { text = "All Toons", func = function() selectedToon = nil; RefreshUI() end },
        }
        for _, t in ipairs(GetAllToons()) do
            table.insert(items, { text = t, func = function() selectedToon = t; RefreshUI() end })
        end
        ShowPopup(self, items)
    end)

    raidDrop = MakeDropButton(mainFrame, 260, "Select Raid")
    raidDrop:SetPoint("LEFT", toonDrop, "RIGHT", 10, 0)
    raidDrop:SetScript("OnClick", function(self)
        local items = {}
        for _, r in ipairs(SortedRaids()) do
            local raid = r
            table.insert(items, {
                text = "#" .. raid.id .. "  " .. (raid.date or "") .. "  " .. (raid.zone or ""),
                func = function()
                    selectedRaidId = raid.id
                    selectedLootIdx = nil
                    RefreshUI()
                end,
            })
        end
        if #items == 0 then
            table.insert(items, { text = "No raids saved", func = function() end })
        end
        ShowPopup(self, items)
    end)

    -- Column headers
    local header = CreateFrame("Frame", nil, mainFrame)
    header:SetPoint("TOPLEFT", 14, -134)
    header:SetPoint("TOPRIGHT", -28, -134)
    header:SetHeight(18)
    local function HeaderText(x, text, width)
        local fs = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("LEFT", x, 0)
        if width then fs:SetWidth(width) end
        fs:SetJustifyH("LEFT")
        fs:SetText("|cffffcc00" .. text .. "|r")
        return fs
    end
    HeaderText(6, "Time", 78)
    HeaderText(90, "Winner", 110)
    HeaderText(230, "Item")
    HeaderText(620, "Status", 70)
    HeaderText(700, "Boss / Zone", 180)

    local headerLine = header:CreateTexture(nil, "ARTWORK")
    headerLine:SetPoint("BOTTOMLEFT", 0, 0)
    headerLine:SetPoint("BOTTOMRIGHT", 0, 0)
    headerLine:SetHeight(1)
    headerLine:SetTexture(1, 1, 1, 0.08)

    lootList = CreateFrame("ScrollFrame", "GLH_LootList", mainFrame, "UIPanelScrollFrameTemplate")
    lootList:SetPoint("TOPLEFT", 14, -154)
    lootList:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -28, 50)
    local lootBG = lootList:CreateTexture(nil, "BACKGROUND")
    lootBG:SetAllPoints()
    lootBG:SetTexture(0.02, 0.03, 0.04, 0.35)
    lootList.scrollChild = CreateFrame("Frame", nil, lootList)
    lootList.scrollChild:SetSize(900, 1)
    lootList:SetScrollChild(lootList.scrollChild)

    -- faint column dividers
    local function Divider(parent, x)
        local d = parent:CreateTexture(nil, "ARTWORK")
        d:SetPoint("TOPLEFT", x, 0)
        d:SetPoint("BOTTOMLEFT", x, 0)
        d:SetWidth(1)
        d:SetTexture(1, 1, 1, 0.06)
        d.glhOwned = true
    end
    Divider(lootList, 86)
    Divider(lootList, 202)
    Divider(lootList, 610)
    Divider(lootList, 690)

    local refreshBtn = MakeGreenButton(mainFrame, "Refresh", 90)
    refreshBtn:SetPoint("BOTTOMLEFT", 16, 16)
    refreshBtn:SetScript("OnClick", function()
        CheckGroupState()
        RefreshUI()
    end)

    local needsBtn = MakeGreenButton(mainFrame, "Needs", 90)
    needsBtn:SetPoint("LEFT", refreshBtn, "RIGHT", 8, 0)
    needsBtn:SetScript("OnClick", function()
        onlyNeeds = not onlyNeeds
        local _, spec = GetDisplayClassSpec()
        Print(onlyNeeds and ("Showing only items for " .. (spec or "your spec")) or "Showing all epic loot")
        RefreshUI()
    end)

    local clearBtn = MakeGreenButton(mainFrame, "Clear", 90)
    clearBtn:SetPoint("LEFT", needsBtn, "RIGHT", 8, 0)
    clearBtn:SetScript("OnClick", function()
        if not (IsShiftKeyDown and IsShiftKeyDown()) then
            Print("Shift-click Clear to delete the selected raid.")
            return
        end
        if not selectedRaidId or not db.raids[selectedRaidId] then
            Print("No raid selected.")
            return
        end
        local id = selectedRaidId
        db.raids[id] = nil
        if db.currentRaidId == id then db.currentRaidId = nil end
        if currentRaidId == id then currentRaidId = nil end
        selectedRaidId = nil
        selectedLootIdx = nil
        Print("Cleared raid #" .. id .. ".")
        RefreshUI()
    end)
    clearBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Shift-click to clear the selected raid")
        GameTooltip:Show()
    end)
    clearBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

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
        GameTooltip:AddLine(isActive and "|cff00ff00Tracking active|r" or "|cffff6666Not in group|r", 1, 1, 1)
        GameTooltip:Show()
    end)
    minimapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    minimapBtn:Hide()
end

-- ============================================================
-- Test / clear helpers
-- ============================================================
local TEST_LINK = "|cffa335ee|Hitem:50604:0:0:0:0:0:0:0:80|h[Band of the Bone Colossus]|h|r"

local function InjectTestLoot()
    if not db then InitDB() end
    -- Allow a test entry even while solo so /reload persistence can be checked
    -- without being in a raid.
    if not currentRaidId then
        if CanResumeSession() then
            ResumeSession(tonumber(db.currentRaidId))
        else
            StartRaidSession()
        end
    end
    lastBoss = lastBoss or "Test Boss"
    AddLootEntry(PlayerName(), TEST_LINK, 50604, 4, true)
    selectedRaidId = currentRaidId or db.currentRaidId
    Print("Injected a sample epic loot entry. Use /glh clear test to remove test rows.")
    if mainFrame and mainFrame:IsShown() then RefreshUI() end
end

local function ClearTestLoot()
    if not db then return end
    local removed = 0
    for _, r in pairs(db.raids) do
        local kept = {}
        for _, e in ipairs(r.loot or {}) do
            if e.test then
                removed = removed + 1
            else
                table.insert(kept, e)
            end
        end
        r.loot = kept
    end
    Print("Removed " .. removed .. " test loot entries.")
    if mainFrame and mainFrame:IsShown() then RefreshUI() end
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

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        InitDB()
        CreateMinimapButton()
        Print("Loaded v" .. VERSION .. ". Tracks epic loot in party/raid. History stays after you leave. /glh")
    elseif event == "PLAYER_ENTERING_WORLD" then
        if not db then InitDB() end
        CheckGroupState()
    elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
        CheckGroupState()
        RefreshClassCache()
    elseif event == "CHAT_MSG_LOOT" then
        OnChatLoot(arg1)
    elseif event == "PLAYER_LOGOUT" then
        if db then
            db.currentRaidId = currentRaidId or db.currentRaidId
        end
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
    elseif msg == "test" then
        InjectTestLoot()
    elseif msg == "clear" or msg == "clear test" then
        ClearTestLoot()
    elseif msg == "help" then
        Print("/glh - open history")
        Print("/glh status - tracking and saved counts")
        Print("/glh test - inject a sample epic (check /reload persistence)")
        Print("/glh clear - remove test entries")
        Print("/glh debug - toggle debug messages")
    else
        ToggleUI()
    end
end
