--[[
  Gokox Boss Guide 1.2.1  –  WoW 3.3.5a (WotLK)
  Per-boss ICC / Ruby Sanctum overviews for 10N, 10H, 25N, 25H.
  Works standalone. Optional DBM-Core live strip.
  Slash: /gbg
]]

GokoxBossGuide = GokoxBossGuide or {}
local GBG = GokoxBossGuide

GBG.VERSION = "1.2.1"
GBG.ADDON = "GokoxBossGuide_Core"
GBG.STUB = "GokoxBossGuide"
GBG.bosses = {}
GBG.bossById = {}
GBG.DIFFS = { "10N", "10H", "25N", "25H" }
GBG.ROLES = { "All", "Tank", "Healer", "Melee", "Ranged" }

-- GetInstanceDifficulty() in 3.3.5a raids: 1=10N, 2=25N, 3=10H, 4=25H
GBG.DIFF_FROM_INSTANCE = {
    [1] = "10N",
    [2] = "25N",
    [3] = "10H",
    [4] = "25H",
}

local db

function GBG.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ccffGokox Boss Guide|r: " .. tostring(msg))
end

function GBG.D(n10, h10, n25, h25)
    return { ["10N"] = n10, ["10H"] = h10, ["25N"] = n25, ["25H"] = h25 }
end

function GBG.RegisterBoss(boss)
    table.insert(GBG.bosses, boss)
    GBG.bossById[boss.id] = boss
    if boss.aliases then
        for _, alias in ipairs(boss.aliases) do
            GBG.bossById[string.lower(alias)] = boss
        end
    end
    GBG.bossById[string.lower(boss.id)] = boss
    GBG.bossById[string.lower(boss.name)] = boss
end

function GBG.GetDB()
    return db
end

function GBG.InitDB()
    if not GokoxBossGuideDB then
        GokoxBossGuideDB = {
            point = "CENTER",
            relPoint = "CENTER",
            x = 0,
            y = 0,
            width = 1040,
            height = 680,
            locked = false,
            difficulty = "25H",
            manualDiff = false,
            role = "All",
            bossId = "marrowgar",
            showLive = true,
            announce = true,
            showMinimap = true,
            minimapAngle = 214,
            autoShowOnPull = false,
            autoOpen = false,
        }
    end
    db = GokoxBossGuideDB
    if not db.difficulty then db.difficulty = "25H" end
    if not db.role then db.role = "All" end
    if not db.bossId then db.bossId = "marrowgar" end
    if db.showLive == nil then db.showLive = true end
    if db.announce == nil then db.announce = true end
    if db.showMinimap == nil then db.showMinimap = true end
    if not db.minimapAngle then db.minimapAngle = 214 end
    -- Pull / target / zone sync must never reopen the window.
    db.autoShowOnPull = false
    db.autoOpen = false
    if not db.width then db.width = 1040 end
    if not db.height then db.height = 680 end
end

function GBG.IsHeroic(diff)
    diff = diff or (db and db.difficulty) or "25H"
    return diff == "10H" or diff == "25H"
end

function GBG.Is25(diff)
    diff = diff or (db and db.difficulty) or "25H"
    return diff == "25N" or diff == "25H"
end

function GBG.DiffValue(map, diff)
    if not map then return "" end
    if type(map) == "string" then return map end
    diff = diff or (db and db.difficulty) or "25H"
    return map[diff] or map["25H"] or map["25N"] or map["10H"] or map["10N"] or ""
end

function GBG.GetBoss(id)
    if not id then
        id = db and db.bossId
    end
    if not id then return GBG.bosses[1] end
    return GBG.bossById[id] or GBG.bossById[string.lower(tostring(id))] or GBG.bosses[1]
end

function GBG.SelectBoss(id, silent)
    local boss = GBG.GetBoss(id)
    if not boss then return end
    db.bossId = boss.id
    if GBG.RefreshUI then GBG.RefreshUI() end
    if not silent then
        GBG.Print(boss.name .. "  ·  " .. (boss.raid or "") .. " " .. db.difficulty)
    end
end

function GBG.SetDifficulty(diff, manual)
    if diff ~= "10N" and diff ~= "10H" and diff ~= "25N" and diff ~= "25H" then
        return
    end
    db.difficulty = diff
    if manual then db.manualDiff = true end
    if GBG.RefreshUI then GBG.RefreshUI() end
end

function GBG.SetRole(role)
    db.role = role or "All"
    if GBG.RefreshUI then GBG.RefreshUI() end
end

function GBG.InTrackedRaid()
    local zone = GetRealZoneText() or GetZoneText() or ""
    if zone == "Icecrown Citadel" or zone == "The Ruby Sanctum" then
        return true, zone
    end
    local _, instanceType = IsInInstance()
    if instanceType == "raid" then
        if string.find(zone, "Icecrown") or string.find(zone, "Ruby Sanctum") then
            return true, zone
        end
    end
    return false, zone
end

function GBG.SyncDifficultyFromInstance()
    local inRaid = GBG.InTrackedRaid()
    if not inRaid then return end
    if db.manualDiff then return end
    local code = GetInstanceDifficulty and GetInstanceDifficulty() or 1
    local diff = GBG.DIFF_FROM_INSTANCE[code]
    if diff and diff ~= db.difficulty then
        db.difficulty = diff
        if GBG.RefreshUI then GBG.RefreshUI() end
    elseif diff then
        db.difficulty = diff
    end
end

function GBG.NpcIdFromGUID(guid)
    if type(guid) ~= "string" then return nil end
    if string.sub(guid, 1, 2) ~= "0x" then return nil end
    -- 3.3.5 creature GUID: 0xF130 + 6 hex NPC id + spawn
    local kind = string.sub(guid, 3, 6)
    if kind ~= "F130" and kind ~= "F150" then return nil end
    return tonumber(string.sub(guid, 7, 12), 16)
end

function GBG.FindBossByUnit(unit)
    if not unit or not UnitExists(unit) then return nil end
    local name = UnitName(unit)
    local npcId = GBG.NpcIdFromGUID(UnitGUID(unit))
    for _, boss in ipairs(GBG.bosses) do
        if npcId and boss.npcIds then
            for _, id in ipairs(boss.npcIds) do
                if id == npcId then return boss end
            end
        end
        if name and boss.names then
            for _, n in ipairs(boss.names) do
                if n == name then return boss end
            end
        end
        if name and boss.name == name then return boss end
    end
    return nil
end

function GBG.FindBossByText(text)
    if not text or text == "" then return nil end
    local lower = string.lower(text)
    if GBG.bossById[lower] then return GBG.bossById[lower] end
    for _, boss in ipairs(GBG.bosses) do
        if string.find(string.lower(boss.name), lower, 1, true) then
            return boss
        end
        if boss.dbmIds then
            for _, id in ipairs(boss.dbmIds) do
                if string.lower(id) == lower or string.find(lower, string.lower(id), 1, true) then
                    return boss
                end
            end
        end
        if boss.names then
            for _, n in ipairs(boss.names) do
                if string.find(string.lower(n), lower, 1, true) then
                    return boss
                end
            end
        end
    end
    return nil
end

function GBG.GetAbilityIcon(ability)
    local fallback = (ability and ability.icon) or "Interface\\Icons\\INV_Misc_Book_09"
    if ability and ability.spellId and GetSpellInfo then
        local icon = select(3, GetSpellInfo(ability.spellId))
        if icon and icon ~= "" and not string.find(string.lower(icon), "questionmark", 1, true) then
            return icon
        end
    end
    return fallback
end

function GBG.GetBossIcon(boss)
    if boss and boss.icon then return boss.icon end
    return "Interface\\Icons\\Achievement_Boss_LichKing"
end

function GBG.GetAbilityLink(ability)
    if not ability then return "" end
    local spellId = ability.spellId
    local name = ability.name or "Spell"
    if spellId and GetSpellLink then
        local link = GetSpellLink(spellId)
        if link and link ~= "" then return link end
    end
    if spellId then
        return string.format("|cff71d5ff|Hspell:%d|h[%s]|h|r", spellId, name)
    end
    return name
end

function GBG.AbilitySeverity(ability)
    if not ability then return "deadly" end
    if ability.hcOnly or ability.tag == "HC" then return "hc" end
    local tag = ability.tag
    if tag == "DISPEL" or tag == "INTERRUPT" then return "dispel" end
    if tag == "SWAP" or tag == "SOAK" then return "tank" end
    if tag == "CD" or tag == "STACK" then return "heal" end
    return "deadly"
end

function GBG.InsertAbilityLink(ability)
    local link = GBG.GetAbilityLink(ability)
    if not link or link == "" then return end
    local editBox = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if editBox and ChatEdit_InsertLink then
        ChatEdit_InsertLink(link)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat(link)
    else
        GBG.Print(link)
    end
end

local function CanRaidWarn()
    if GetNumRaidMembers() <= 0 then return false end
    local me = UnitName("player")
    for i = 1, GetNumRaidMembers() do
        local name, rank = GetRaidRosterInfo(i)
        if name == me then
            return rank and rank >= 1
        end
    end
    return false
end

local CHAT_LIMIT = 240

local function LinkSafeCut(msg, limit)
    local cut = limit
    local searchFrom = 1
    while true do
        local hStart = string.find(msg, "|H", searchFrom, true)
        if not hStart or hStart > limit then break end
        local hEnd = string.find(msg, "|h|r", hStart, true)
        if not hEnd then
            hEnd = string.find(msg, "|h", hStart + 2, true)
        end
        if hEnd and hEnd + 2 > limit and hStart > 1 then
            return hStart - 1
        end
        searchFrom = (hEnd or hStart) + 1
    end
    local i = limit
    while i > 40 do
        local ch = string.sub(msg, i, i)
        if ch == " " or ch == "." or ch == ";" or ch == "," then
            return i
        end
        i = i - 1
    end
    return cut
end

function GBG.ChunkChat(msg, limit)
    limit = limit or CHAT_LIMIT
    msg = tostring(msg or "")
    local chunks = {}
    while string.len(msg) > limit do
        local cut = LinkSafeCut(msg, limit)
        if cut < 1 then cut = limit end
        local piece = strtrim(string.sub(msg, 1, cut))
        if piece ~= "" then
            table.insert(chunks, piece)
        end
        msg = strtrim(string.sub(msg, cut + 1))
        if cut >= string.len(msg) + cut and piece == "" then
            break
        end
    end
    if msg ~= "" then
        table.insert(chunks, msg)
    end
    return chunks
end

function GBG.SendGuideChat(msg, raidWarn)
    if not msg or msg == "" then return end
    local channel
    if raidWarn and CanRaidWarn() then
        channel = "RAID_WARNING"
    elseif GetNumRaidMembers() > 0 then
        channel = "RAID"
    elseif GetNumPartyMembers() > 0 then
        channel = "PARTY"
    end
    local chunks = GBG.ChunkChat(msg, CHAT_LIMIT)
    for _, chunk in ipairs(chunks) do
        if string.len(chunk) > 255 then
            chunk = string.sub(chunk, 1, 240)
        end
        if channel then
            SendChatMessage(chunk, channel)
        else
            GBG.Print(chunk)
        end
    end
end

function GBG.InsertChatText(text)
    if not text or text == "" then return end
    local editBox = ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow()
    if editBox and ChatEdit_InsertLink then
        ChatEdit_InsertLink(text)
    elseif ChatFrame_OpenChat then
        ChatFrame_OpenChat(text)
    else
        GBG.Print(text)
    end
end

function GBG.PostAbilityCallout(ability, raidWarn)
    if not ability then return end
    local db = GBG.GetDB()
    local diff = db and db.difficulty or "25H"
    local todo = ability.todo
    if type(todo) == "table" then todo = GBG.DiffValue(todo, diff) end
    local cds = ability.cds
    if type(cds) == "table" then cds = GBG.DiffValue(cds, diff) end
    local msg = string.format("%s (%s): %s | CDs: %s", GBG.GetAbilityLink(ability), diff, todo or "", cds or "")
    GBG.SendGuideChat(msg, raidWarn)
end

local function PhaseText(value, diff)
    if type(value) == "table" then
        return GBG.DiffValue(value, diff)
    end
    return value or ""
end

function GBG.BuildSummaryMessage(kind)
    local boss = GBG.GetBoss()
    local db = GBG.GetDB()
    if not boss or not db then return "" end
    local diff = db.difficulty or "25H"
    if kind == "timeline" then
        return string.format("[%s (%s)] Timeline: %s", boss.name, diff, boss.timeline or "")
    end
    local text = (boss.summary or "")
    if boss.positioning and boss.positioning ~= "" then
        text = text .. " " .. boss.positioning
    end
    return string.format("[%s (%s)]: %s", boss.name, diff, text)
end

function GBG.PostSummary(kind, raidWarn)
    GBG.SendGuideChat(GBG.BuildSummaryMessage(kind), raidWarn)
end

function GBG.BuildPhaseMessage(phaseLabel)
    local boss = GBG.GetBoss()
    local db = GBG.GetDB()
    if not boss or not db or not phaseLabel or phaseLabel == "" then return "" end
    local diff = db.difficulty or "25H"
    local names = {}
    for _, ability in ipairs(boss.abilities or {}) do
        local phase = PhaseText(ability.phase, diff)
        local br = PhaseText(ability.phaseBreak, diff)
        if phase == phaseLabel or br == phaseLabel then
            table.insert(names, ability.name)
        end
    end
    local body = (#names > 0) and table.concat(names, ", ") or "See guide"
    return string.format("[%s (%s) - %s]: %s", boss.name, diff, phaseLabel, body)
end

function GBG.PostPhaseCallout(phaseLabel, raidWarn)
    GBG.SendGuideChat(GBG.BuildPhaseMessage(phaseLabel), raidWarn)
end

function GBG.AbilityVisible(ability, role, diff)
    if not ability then return false end
    if ability.hcOnly and not GBG.IsHeroic(diff) then
        -- still show heroic-only rows so Normal vs Heroic is obvious
    end
    if not role or role == "All" then return true end
    if not ability.roles or #ability.roles == 0 then return true end
    for _, r in ipairs(ability.roles) do
        if r == "All" or r == role then return true end
    end
    return false
end

function GBG.MatchAbility(boss, text)
    if not boss or not text then return nil end
    local lower = string.lower(text)
    local best, bestLen = nil, 0
    for _, ability in ipairs(boss.abilities or {}) do
        local keys = ability.dbmMatch or { ability.name }
        for _, key in ipairs(keys) do
            local k = string.lower(key)
            if string.find(lower, k, 1, true) and string.len(k) > bestLen then
                best = ability
                bestLen = string.len(k)
            end
        end
    end
    return best
end

function GBG.AnnounceBoss()
    local boss = GBG.GetBoss()
    if not boss then return end
    local diff = db.difficulty
    local lines = boss.announce and (boss.announce[diff] or boss.announce.default)
    if not lines then
        lines = {
            boss.name .. " " .. diff .. ": " .. (boss.summary or ""),
        }
    end
    local channel
    if GetNumRaidMembers() > 0 then
        channel = "RAID"
    elseif GetNumPartyMembers() > 0 then
        channel = "PARTY"
    end
    for _, line in ipairs(lines) do
        local msg = "[GBG] " .. line
        if channel then
            GBG.SendGuideChat(msg, false)
        else
            GBG.Print(line)
        end
    end
end

function GBG.ResetPosition()
    db.point, db.relPoint, db.x, db.y = "CENTER", "CENTER", 0, 0
    db.width, db.height = 1040, 680
    db.locked = false
    db.manualDiff = false
    if GBG.ApplyFrameState then GBG.ApplyFrameState() end
    GBG.Print("Window reset.")
end

function GBG.HandleSlash(msg)
    if not db then GBG.InitDB() end
    msg = strtrim(msg or "")
    local lower = string.lower(msg)
    if lower == "" then
        if GBG.ToggleUI then GBG.ToggleUI() end
    elseif lower == "show" then
        if GBG.ShowUI then GBG.ShowUI() end
    elseif lower == "hide" then
        if GBG.HideUI then GBG.HideUI() end
    elseif lower == "lock" then
        db.locked = not db.locked
        if GBG.ApplyFrameState then GBG.ApplyFrameState() end
        GBG.Print(db.locked and "Frame locked." or "Frame unlocked.")
    elseif lower == "reset" then
        GBG.ResetPosition()
    elseif lower == "live" then
        db.showLive = not db.showLive
        if GBG.RefreshUI then GBG.RefreshUI() end
        GBG.Print(db.showLive and "Live DBM strip shown." or "Live DBM strip hidden.")
    elseif lower == "auto" then
        db.manualDiff = false
        GBG.SyncDifficultyFromInstance()
        GBG.Print("Difficulty sync: " .. db.difficulty)
        if GBG.RefreshUI then GBG.RefreshUI() end
    elseif lower == "minimap" then
        if GBG.ToggleMinimap then
            GBG.ToggleMinimap()
        else
            db.showMinimap = not db.showMinimap
            GBG.Print(db.showMinimap and "Minimap button shown." or "Minimap button hidden.")
        end
    elseif GBG.DIFF_FROM_INSTANCE[1] and (lower == "10n" or lower == "10h" or lower == "25n" or lower == "25h") then
        GBG.SetDifficulty(string.upper(lower), true)
        GBG.Print("Difficulty set to " .. db.difficulty)
    else
        local boss = GBG.FindBossByText(msg)
        if boss then
            GBG.SelectBoss(boss.id)
            if GBG.ShowUI then GBG.ShowUI() end
        else
            GBG.Print("Commands: /gbg  show  hide  lock  reset  live  auto  minimap  10n/10h/25n/25h  <boss>")
        end
    end
end

-- Slash stays on the always-loaded stub. Core still accepts forwarded commands.
if not SlashCmdList["GOKOXBOSSGUIDE"] then
    SLASH_GOKOXBOSSGUIDE1 = "/gbg"
    SLASH_GOKOXBOSSGUIDE2 = "/gokoxboss"
    SLASH_GOKOXBOSSGUIDE3 = "/gokoxbossguide"
    SlashCmdList["GOKOXBOSSGUIDE"] = GBG.HandleSlash
end

function GBG.OnCoreLoaded()
    if GBG._coreReady then return end
    GBG._coreReady = true
    GBG.InitDB()
    if GBG.CreateUI then GBG.CreateUI() end
    if GBG.InitDBM then GBG.InitDBM() end
    local inRaid, zone = GBG.InTrackedRaid()
    if inRaid then
        GBG.SyncDifficultyFromInstance()
        if zone == "The Ruby Sanctum" then
            GBG.SelectBoss("halion", true)
        elseif zone == "Icecrown Citadel" and db.bossId == "halion" then
            GBG.SelectBoss("marrowgar", true)
        end
    end
    GBG.Print("Core loaded. /gbg to open. ICC + Ruby Sanctum, 10/25 N/H.")
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
eventFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
eventFrame:RegisterEvent("PLAYER_DIFFICULTY_CHANGED")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == GBG.ADDON then
        GBG.OnCoreLoaded()
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "PLAYER_DIFFICULTY_CHANGED" then
        if not db then return end
        local inRaid, zone = GBG.InTrackedRaid()
        if inRaid then
            GBG.SyncDifficultyFromInstance()
            if zone == "The Ruby Sanctum" then
                GBG.SelectBoss("halion", true)
            end
            if GBG.RefreshUI then GBG.RefreshUI() end
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if not db then return end
        local boss = GBG.FindBossByUnit("target")
        if boss then
            GBG.SelectBoss(boss.id, true)
            GBG.SyncDifficultyFromInstance()
        end
    end
end)

-- LoadOnDemand: files run before ADDON_LOADED on some clients; cover both paths.
if IsAddOnLoaded and IsAddOnLoaded(GBG.ADDON) then
    GBG.OnCoreLoaded()
end
