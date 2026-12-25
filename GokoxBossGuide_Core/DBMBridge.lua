--[[
  Optional DBM-Core bridge. Safe if DBM is missing or a different fork.
]]

local GBG = GokoxBossGuide

GBG.dbmStatus = "No DBM"
GBG.liveCue = nil

local function SafeModName(mod)
    if not mod then return nil end
    if mod.id then return tostring(mod.id) end
    if mod.modId then return tostring(mod.modId) end
    if mod.combatInfo and mod.combatInfo.name then return tostring(mod.combatInfo.name) end
    if mod.localization and mod.localization.general and mod.localization.general.name then
        return tostring(mod.localization.general.name)
    end
    return nil
end

local function SelectFromMod(mod)
    local key = SafeModName(mod)
    local boss = key and GBG.FindBossByText(key) or nil
    if not boss and mod and mod.combatInfo and mod.combatInfo.eId then
        -- no reliable encounter id map on every 3.3.5 fork
    end
    if boss then
        GBG.SelectBoss(boss.id, true)
    end
    GBG.SyncDifficultyFromInstance()
    return boss
end

local function SetLive(kind, text, timer, spellHint)
    local boss = GBG.GetBoss()
    local ability = GBG.MatchAbility(boss, spellHint or text or "")
    GBG.liveCue = {
        kind = kind or "DBM",
        text = text or "",
        timer = timer,
        ability = ability and ability.name or nil,
        tag = ability and ability.tag or "CD",
        todo = ability and (type(ability.todo) == "table" and GBG.DiffValue(ability.todo) or ability.todo) or "",
        cds = ability and (type(ability.cds) == "table" and GBG.DiffValue(ability.cds) or ability.cds) or "",
        expires = timer and (GetTime() + timer) or (GetTime() + 6),
    }
    if GBG.RefreshUI then GBG.RefreshUI() end
end

function GBG.OnDBMPull(event, mod)
    SelectFromMod(mod)
    GBG.dbmStatus = "Pull"
    -- Sync boss, difficulty, and the live strip. Never auto-open the window.
    SetLive("PULL", (SafeModName(mod) or "Boss") .. " pulled", nil, SafeModName(mod))
    if GBG.RefreshUIIfOpen then
        GBG.RefreshUIIfOpen()
    end
end

local function OnKill(event, mod)
    SelectFromMod(mod)
    GBG.dbmStatus = "Kill"
    GBG.liveCue = nil
    if GBG.RefreshUI then GBG.RefreshUI() end
end

local function OnWipe(event, mod)
    GBG.dbmStatus = "Wipe"
    GBG.liveCue = nil
    if GBG.RefreshUI then GBG.RefreshUI() end
end

local function OnAnnounce(event, message, icon, atype, spellId, modId)
    local text = tostring(message or "")
    if modId then
        local boss = GBG.FindBossByText(tostring(modId))
        if boss then GBG.SelectBoss(boss.id, true) end
    end
    GBG.dbmStatus = "Live"
    SetLive("WARN", text, nil, text)
end

local function OnTimer(event, id, msg, timer, icon, ttype, spellId, colorId, modId)
    local text = tostring(msg or id or "")
    if modId then
        local boss = GBG.FindBossByText(tostring(modId))
        if boss then GBG.SelectBoss(boss.id, true) end
    end
    GBG.dbmStatus = "Live"
    SetLive("TIMER", text, tonumber(timer) or nil, text)
end

local function Register(event, fn)
    if not DBM or type(DBM.RegisterCallback) ~= "function" then
        return false
    end
    local ok = pcall(DBM.RegisterCallback, DBM, event, function(...)
        local ok2, err = pcall(fn, ...)
        if not ok2 then
            GBG.Print("DBM hook error: " .. tostring(err))
        end
    end)
    return ok
end

function GBG.InitDBM()
    if GBG._dbmReady then return end
    if not DBM then
        GBG.dbmStatus = "No DBM"
        return
    end
    if type(DBM.RegisterCallback) ~= "function" then
        GBG.dbmStatus = "DBM present"
        return
    end

    local hooked = 0
    if Register("DBM_Pull", GBG.OnDBMPull) then hooked = hooked + 1 end
    if Register("DBM_Kill", OnKill) then hooked = hooked + 1 end
    if Register("DBM_Wipe", OnWipe) then hooked = hooked + 1 end
    if Register("DBM_Announce", OnAnnounce) then hooked = hooked + 1 end
    if Register("DBM_TimerStart", OnTimer) then hooked = hooked + 1 end

    if hooked > 0 then
        GBG._dbmReady = true
        GBG.dbmStatus = "Linked"
    else
        GBG.dbmStatus = "DBM present"
    end
end

-- Retry if DBM loads after the core.
local watcher = CreateFrame("Frame")
watcher:RegisterEvent("ADDON_LOADED")
watcher:SetScript("OnEvent", function(self, event, name)
    if name == "DBM-Core" then
        GBG.InitDBM()
        if GBG.RefreshUI then GBG.RefreshUI() end
    end
end)

local ticker = CreateFrame("Frame")
ticker:SetScript("OnUpdate", function(self, elapsed)
    local cue = GBG.liveCue
    if not cue then return end
    if cue.expires and GetTime() > cue.expires then
        GBG.liveCue = nil
        if GBG.RefreshUI then GBG.RefreshUI() end
    elseif cue.timer and GBG.liveStripText then
        local left = cue.expires - GetTime()
        if left < 0 then left = 0 end
        GBG.liveStripText:SetText(string.format("|cffffcc00%s|r  %s  |cffaaaaaa%.1fs|r", cue.kind or "DBM", cue.text or "", left))
    end
end)
