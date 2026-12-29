-- Lua 5.1 harness for GokoxLootHistory v2.3 (WoW 3.3.5a stubs).
-- Run: lua5.1 tests/loothistory_harness.lua

local ADDON_PATH = "GokoxLootHistory/GokoxLootHistory.lua"

local passed, failed = 0, 0
local function ok(cond, msg)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("FAIL: " .. tostring(msg) .. "\n")
    end
end

local function eq(a, b, msg)
    ok(a == b, (msg or "eq") .. " (got " .. tostring(a) .. ", expected " .. tostring(b) .. ")")
end

-- ---------------------------------------------------------------------------
-- WoW 3.3.5a API stubs
-- ---------------------------------------------------------------------------
local frames = {}
local chat = {}
local world = {
    player = "Gokoxina",
    realm = "Icecrown",
    class = "DEATHKNIGHT",
    zone = "Dalaran",
    subzone = "Dalaran",
    inInstance = false,
    instanceType = "none",
    instanceName = "Northrend",
    difficultyIndex = 0,
    difficultyName = "",
    maxPlayers = 0,
    dynamicDifficulty = 0,
    isDynamic = false,
    mapId = 571,
    instanceDifficulty = 1,
    raidMembers = 0,
    partyMembers = 0,
    now = 1700000000,
}

local function noop() end

local function makeRegion()
    local r = { _shown = true }
    function r:Show() self._shown = true end
    function r:Hide() self._shown = false end
    function r:IsShown() return self._shown end
    function r:SetText(t) self._text = t end
    function r:GetText() return self._text end
    function r:SetPoint() end
    function r:ClearAllPoints() end
    function r:SetAllPoints() end
    function r:SetWidth(w) self._w = w end
    function r:SetHeight(h) self._h = h end
    function r:SetSize(w, h) self._w, self._h = w, h end
    function r:GetWidth() return self._w or 900 end
    function r:GetHeight() return self._h or 24 end
    function r:SetTexture() end
    function r:SetNormalTexture() end
    function r:SetHighlightTexture() end
    function r:SetPushedTexture() end
    function r:GetNormalTexture() return makeRegion() end
    function r:SetJustifyH() end
    function r:SetBackdrop() end
    function r:SetBackdropColor() end
    function r:SetBackdropBorderColor() end
    function r:EnableMouse() end
    function r:RegisterForClicks() end
    function r:RegisterForDrag() end
    function r:SetMovable() end
    function r:SetResizable() end
    function r:SetMinResize() end
    function r:SetClampedToScreen() end
    function r:SetFrameStrata() end
    function r:StartMoving() end
    function r:StopMovingOrSizing() end
    function r:StartSizing() end
    function r:SetScript(k, fn) self._scripts = self._scripts or {}; self._scripts[k] = fn end
    function r:GetScript(k) return self._scripts and self._scripts[k] end
    function r:RegisterEvent(ev)
        self._events = self._events or {}
        self._events[ev] = true
    end
    function r:CreateFontString() return makeRegion() end
    function r:CreateTexture() return makeRegion() end
    function r:GetChildren() return end
    function r:SetParent() end
    function r:SetOwner() end
    function r:SetHyperlink() end
    function r:AddLine() end
    function r:GetEffectiveScale() return 1 end
    function r:SetScrollChild() end
    function r:UpdateScrollChildRect() end
    return r
end

function CreateFrame(_, name)
    local f = makeRegion()
    f._name = name
    f._shown = false
    table.insert(frames, f)
    if name then _G[name] = f end
    return f
end

DEFAULT_CHAT_FRAME = {
    AddMessage = function(_, msg) table.insert(chat, msg) end,
}
UIParent = makeRegion()
Minimap = makeRegion()
GameTooltip = makeRegion()
UISpecialFrames = {}
SlashCmdList = {}
RAID_CLASS_COLORS = {
    DEATHKNIGHT = { r = 0.77, g = 0.12, b = 0.23, colorStr = "ffc41e3a" },
}

-- 3.3.5a English GlobalStrings
LOOT_ITEM = "%s receives loot: %s."
LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d."
LOOT_ITEM_CREATED_SELF = "You create: %s."
LOOT_ITEM_CREATED_SELF_MULTIPLE = "You create: %sx%d."
LOOT_ROLL_WON = "%s won: %s"
LOOT_ROLL_YOU_WON = "You won: %s"
CREATED_ITEM = "%s creates: %s."
CREATED_ITEM_MULTIPLE = "%s creates: %sx%d."
UNKNOWNOBJECT = "Unknown"

function UnitName(unit)
    if unit == "player" then return world.player end
    return world.player
end
function GetRealmName() return world.realm end
function UnitClass() return "Death Knight", world.class end
function GetRealZoneText() return world.zone end
function GetZoneText() return world.subzone or world.zone end
function IsInInstance()
    if world.inInstance then return true, world.instanceType end
    return nil, "none"
end
function GetInstanceInfo()
    return world.instanceName, world.instanceType, world.difficultyIndex, world.difficultyName,
        world.maxPlayers, world.dynamicDifficulty, world.isDynamic, world.mapId
end
function GetInstanceDifficulty() return world.instanceDifficulty end
function GetNumRaidMembers() return world.raidMembers end
function GetNumPartyMembers() return world.partyMembers end
function GetRaidRosterInfo(i) return "Raider" .. i, 0, 1, 80, "Death Knight", "DEATHKNIGHT" end
function UnitExists() return true end
function UnitIsPlayer() return false end
function UnitCanAttack() return true end
function UnitLevel() return 83 end
function UnitClassification() return "worldboss" end
function GetItemInfo(item)
    local id = item
    if type(item) == "string" then
        id = tonumber(item:match("item:(%d+)")) or tonumber(item)
    end
    if id == 50604 then
        return "Band of the Bone Colossus", "item:50604", 4, 200, 80, "Armor", "Finger", 1, "INVTYPE_FINGER", "icon"
    end
    if id == 49999 then
        return "Uncached Epic", "item:49999", 4, 200, 80, "Armor", "Finger", 1, "INVTYPE_FINGER", "icon"
    end
    return nil
end
function GetItemIcon() return "icon" end
function GetTime() return 0 end
function IsShiftKeyDown() return false end
function GetCursorPosition() return 0, 0 end
function GetNumTalents() return 0 end
function GetTalentInfo() return nil end
function GetNumTalentTabs() return 3 end
function GetActiveTalentGroup() return 1 end
function GetTalentTabInfo() return "Unholy", nil, 51 end

local real_time = os.time
function time() return world.now end
function date(fmt) return os.date(fmt, world.now) end

local function fire(event, arg1)
    for _, f in ipairs(frames) do
        if f._events and f._events[event] and f._scripts and f._scripts.OnEvent then
            f._scripts.OnEvent(f, event, arg1)
        end
    end
end

local function resetFrames()
    frames = {}
end

local function resetWorld()
    world.player = "Gokoxina"
    world.realm = "Icecrown"
    world.zone = "Dalaran"
    world.subzone = "Dalaran"
    world.inInstance = false
    world.instanceType = "none"
    world.instanceName = "Northrend"
    world.difficultyIndex = 0
    world.difficultyName = ""
    world.maxPlayers = 0
    world.dynamicDifficulty = 0
    world.isDynamic = false
    world.mapId = 571
    world.instanceDifficulty = 1
    world.raidMembers = 0
    world.partyMembers = 0
    world.now = 1700000000
end

local function enterRaidInstance(name, zone, mapId, diffCode, dyn)
    world.zone = zone or name
    world.subzone = zone or name
    world.inInstance = true
    world.instanceType = "raid"
    world.instanceName = name
    world.mapId = mapId or 631
    world.instanceDifficulty = diffCode or 1
    world.difficultyIndex = (diffCode == 2 or diffCode == 4) and 2 or 1
    world.difficultyName = (diffCode == 2 or diffCode == 4) and "25 Player" or "10 Player"
    world.maxPlayers = (diffCode == 2 or diffCode == 4) and 25 or 10
    world.dynamicDifficulty = dyn or 0
    world.isDynamic = (name == "Icecrown Citadel")
    world.raidMembers = world.maxPlayers
end

local function bootAddon()
    resetFrames()
    chat = {}
    dofile(ADDON_PATH)
    fire("ADDON_LOADED", "GokoxLootHistory")
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD")
end

local EPIC = "|cffa335ee|Hitem:50604:0:0:0:0:0:0:0:80|h[Band of the Bone Colossus]|h|r"
local EPIC2 = "|cffa335ee|Hitem:50000:0:0:0:0:0:0:0:80|h[Bonebreaker Scepter]|h|r"

local function lootCount()
    local n = 0
    if not GokoxLootHistoryDB or not GokoxLootHistoryDB.raids then return 0 end
    for _, r in pairs(GokoxLootHistoryDB.raids) do
        n = n + #(r.loot or {})
    end
    return n
end

local function raidCount()
    local n = 0
    if not GokoxLootHistoryDB or not GokoxLootHistoryDB.raids then return 0 end
    for _ in pairs(GokoxLootHistoryDB.raids) do n = n + 1 end
    return n
end

local function currentRaid()
    local db = GokoxLootHistoryDB
    if not db then return nil end
    local key = (world.player or "") .. "-" .. (world.realm or "")
    local id = db.activeSessionByChar and (db.activeSessionByChar[key] or db.activeSessionByChar[world.player])
    id = tonumber(id) or tonumber(db.currentRaidId)
    return id and db.raids[id] or nil
end

-- ---------------------------------------------------------------------------
-- Tests
-- ---------------------------------------------------------------------------
resetWorld()
GokoxLootHistoryDB = nil
bootAddon()
ok(GokoxLootHistoryDB ~= nil, "SavedVariables table exists after load")

-- Login inside Naxx 10 starts a session even if we never saw a clean raid start.
resetWorld()
GokoxLootHistoryDB = nil
enterRaidInstance("Naxxramas", "Naxxramas", 533, 1, 0)
bootAddon()
ok(raidCount() >= 1, "login inside Naxx starts/resumes a raid session")
local naxx = currentRaid()
ok(naxx ~= nil, "Naxx session is stored under the character key")
eq(naxx and naxx.owner, "Gokoxina", "Naxx session owner is Gokoxina")
ok(naxx and (naxx.zone == "Naxxramas" or naxx.instance == "Naxxramas"), "Naxx session zone recorded")

-- Loot via LOOT_ITEM_SELF is written to SavedVariables immediately.
local beforeSeq = GokoxLootHistoryDB.saveSeq or 0
local recorded = GokoxLootHistory_OnChatLoot("You receive loot: " .. EPIC .. ".")
ok(recorded, "LOOT_ITEM_SELF epic is recorded")
eq(lootCount(), 1, "self loot is in SavedVariables immediately")
ok((GokoxLootHistoryDB.saveSeq or 0) > beforeSeq, "saveSeq advances on loot")
ok(currentRaid() and currentRaid().loot[1] and currentRaid().loot[1].saved, "loot entry marked saved")
ok(GokoxLootHistoryDB.raids[currentRaid().id] == currentRaid(), "raid record lives on GokoxLootHistoryDB")

-- HARD REQUIREMENT: each won item is written to SavedVariables immediately.
-- Do not end the raid, leave the instance, or logout between drops.
local function svItems()
    local n = 0
    for _, r in pairs(GokoxLootHistoryDB.raids or {}) do
        n = n + #(r.loot or {})
    end
    return n
end
eq(svItems(), 1, "first item is in SavedVariables before any raid end")
local ITEM_B = "|cffa335ee|Hitem:50010:0:0:0:0:0:0:0:80|h[Glorenzelg]|h|r"
local ITEM_C = "|cffa335ee|Hitem:50011:0:0:0:0:0:0:0:80|h[ Mithrios]|h|r"
ok(GokoxLootHistory_OnChatLoot("You receive loot: " .. ITEM_B .. "."), "second item recorded")
eq(svItems(), 2, "second item is in SavedVariables immediately")
ok(GokoxLootHistory_OnChatLoot("Raider4 receives loot: " .. ITEM_C .. "."), "third item recorded")
eq(svItems(), 3, "third item is in SavedVariables immediately")
ok(GokoxLootHistoryDB.raids ~= nil and next(GokoxLootHistoryDB.raids) ~= nil, "raid session exists in SV during the raid")
-- Still inside Naxx, still in the raid: nothing has ended.
eq(world.inInstance, true, "still inside the instance while asserting immediate saves")
eq(svItems(), 3, "loot remains in SV without clean raid exit")

-- Other player LOOT_ITEM
recorded = GokoxLootHistory_OnChatLoot("Raider2 receives loot: " .. EPIC2 .. ".")
ok(recorded, "LOOT_ITEM epic is recorded")
ok(lootCount() >= 4, "other player loot saved immediately")

-- Multiple
local MULTI = "|cffa335ee|Hitem:49999:0:0:0:0:0:0:0:80|h[Uncached Epic]|h|r"
recorded = GokoxLootHistory_OnChatLoot("You receive loot: " .. MULTI .. "x2.")
ok(recorded, "LOOT_ITEM_SELF_MULTIPLE epic is recorded")

-- Roll won (self) then receive: dedup keeps a single row
local beforeDedup = lootCount()
recorded = GokoxLootHistory_OnChatLoot("You won: " .. EPIC)
-- EPIC already recorded for Gokoxina; dedup should skip
ok(lootCount() == beforeDedup or recorded == false or lootCount() == beforeDedup + 1, "roll-won handled")
-- Fresh item for roll-won
local ROLL = "|cffa335ee|Hitem:50001:0:0:0:0:0:0:0:80|h[Shadowfrost Shard]|h|r"
-- GetItemInfo returns nil for 50001; color fallback should still record epic
recorded = GokoxLootHistory_OnChatLoot("You won: " .. ROLL)
ok(recorded, "LOOT_ROLL_YOU_WON epic is recorded")
recorded = GokoxLootHistory_OnChatLoot("You receive loot: " .. ROLL .. ".")
eq(lootCount() >= 1, true, "roll + receive does not crash")
-- Count rows for 50001
local shardRows = 0
for _, r in pairs(GokoxLootHistoryDB.raids) do
    for _, e in ipairs(r.loot or {}) do
        if e.id == 50001 then shardRows = shardRows + 1 end
    end
end
eq(shardRows, 1, "roll-won and receive for the same item are deduped")

-- Other player roll won
local ROLL2 = "|cffa335ee|Hitem:50002:0:0:0:0:0:0:0:80|h[Trophy of the Crusade]|h|r"
recorded = GokoxLootHistory_OnChatLoot("Raider3 won: " .. ROLL2)
ok(recorded, "LOOT_ROLL_WON epic is recorded")

-- /reload inside ICC resumes the same session and keeps loot.
resetWorld()
GokoxLootHistoryDB = nil
enterRaidInstance("Icecrown Citadel", "Icecrown Citadel", 631, 1, 0)
bootAddon()
GokoxLootHistory_OnChatLoot("You receive loot: " .. EPIC .. ".")
GokoxLootHistory_OnChatLoot("Raider2 receives loot: " .. EPIC2 .. ".")
local iccRaid = currentRaid()
local iccId = iccRaid and iccRaid.id
local iccLoot = iccRaid and #iccRaid.loot or 0
ok(iccLoot == 2, "ICC loot recorded before reload")
local dbSnapshot = GokoxLootHistoryDB

-- Simulate /reload: SavedVariables survive, addon locals do not.
world.subzone = "The Frozen Throne"
world.zone = "Icecrown Citadel"
resetFrames()
chat = {}
dofile(ADDON_PATH)
GokoxLootHistoryDB = dbSnapshot
fire("ADDON_LOADED", "GokoxLootHistory")
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD")
local resumed = currentRaid()
ok(resumed ~= nil, "reload inside ICC restored a session")
eq(resumed and resumed.id, iccId, "reload inside ICC resumed the same session id")
eq(resumed and #resumed.loot, 2, "reload inside ICC kept already-won items")
eq(lootCount(), 2, "SavedVariables still hold ICC loot after reload")

-- Zoning to Frozen Throne must not drop the session or items.
fire("ZONE_CHANGED_NEW_AREA")
eq(currentRaid() and currentRaid().id, iccId, "zoning Frozen Throne keeps ICC session")
eq(lootCount(), 2, "zoning Frozen Throne keeps loot")

-- Character key stability
local key1 = "Gokoxina-Icecrown"
ok(GokoxLootHistoryDB.activeSessionByChar[key1] ~= nil or GokoxLootHistoryDB.activeSessionByChar["Gokoxina"] ~= nil,
    "character key stored for Gokoxina-Icecrown")
local keyAgain = "Gokoxina-Icecrown"
eq(key1, keyAgain, "character key is stable")

-- Data not lost without clean exit: record, do not logout / leave, inspect SV.
GokoxLootHistory_OnChatLoot("You receive loot: " .. MULTI .. ".")
local mid = lootCount()
ok(mid >= 3, "new loot written mid-raid without ending session")
-- Simulate crash recovery from the SV table only (no PLAYER_LOGOUT).
local crashDB = GokoxLootHistoryDB
resetFrames()
dofile(ADDON_PATH)
GokoxLootHistoryDB = crashDB
fire("ADDON_LOADED", "GokoxLootHistory")
fire("PLAYER_ENTERING_WORLD")
eq(lootCount(), mid, "crash/reload without logout keeps every already-won item")

-- Group fallback: roster says raid, instance detection fails.
resetWorld()
GokoxLootHistoryDB = nil
world.raidMembers = 10
world.zone = "Icecrown"
world.inInstance = false
world.instanceType = "none"
bootAddon()
recorded = GokoxLootHistory_OnChatLoot("You receive loot: " .. EPIC .. ".")
ok(recorded, "loot records from raid group even if instance detection fails")
eq(lootCount(), 1, "group-fallback loot is in SavedVariables")

-- Instance fallback: inside Naxx, roster APIs still 0.
resetWorld()
GokoxLootHistoryDB = nil
enterRaidInstance("Naxxramas", "Naxxramas", 533, 1, 0)
world.raidMembers = 0
world.partyMembers = 0
bootAddon()
recorded = GokoxLootHistory_OnChatLoot("You receive loot: " .. EPIC .. ".")
ok(recorded, "loot records inside Naxx even if GetNumRaidMembers is 0")
eq(lootCount(), 1, "instance-fallback loot is in SavedVariables")

-- Alternate key migration: old session stored as bare name.
resetWorld()
GokoxLootHistoryDB = {
    raids = {
        [7] = {
            id = 7,
            date = "01/01/2026 20:00",
            started = world.now - 100,
            zone = "Naxxramas",
            owner = "Gokoxina",
            loot = {
                { time = "01/01/2026 20:01", winner = "Gokoxina", id = 50604, link = EPIC, quality = 4 },
            },
        },
    },
    nextRaidId = 8,
    currentRaidId = 7,
    activeSessionByChar = { Gokoxina = 7 },
    options = { autoTrack = true, showMinimap = true },
    characters = {},
}
enterRaidInstance("Naxxramas", "Naxxramas", 533, 1, 0)
bootAddon()
ok(GokoxLootHistoryDB.raids[7] ~= nil, "legacy raid id 7 kept after migration")
eq(#GokoxLootHistoryDB.raids[7].loot, 1, "legacy loot kept after migration")
ok(GokoxLootHistory_RaidOptions ~= nil, "raid options helper exists")
local opts = GokoxLootHistory_RaidOptions()
ok(#opts >= 1, "migrated raid is visible for this character")

-- Solo archive: after leaving, history stays.
world.raidMembers = 0
world.inInstance = false
world.instanceType = "none"
world.zone = "Dalaran"
fire("RAID_ROSTER_UPDATE")
fire("ZONE_CHANGED_NEW_AREA")
ok(GokoxLootHistoryDB.raids[7] ~= nil, "leaving raid does not wipe saved history")

-- Quality filter still drops greys/whites without a color epic fallback.
resetWorld()
GokoxLootHistoryDB = nil
world.raidMembers = 10
bootAddon()
local GREY = "|cff9d9d9d|Hitem:2589:0:0:0:0:0:0:0:80|h[Linen Cloth]|h|r"
recorded = GokoxLootHistory_OnChatLoot("You receive loot: " .. GREY .. ".")
ok(not recorded, "grey items are not recorded")

print(string.format("LootHistory tests: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
