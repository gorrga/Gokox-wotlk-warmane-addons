--[[
  Gokox Boss Guide loader  –  WoW 3.3.5a
  Always loaded, tiny stub. Core is LoadOnDemand.
  Slash: /gbg   /gokoxboss   /gokoxbossguide
]]

GokoxBossGuide = GokoxBossGuide or {}
local GBG = GokoxBossGuide

local CORE = "GokoxBossGuide_Core"
local dbmHooked = false
local minimapBtn
local minimapDragging = false

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ccffGokox Boss Guide|r: " .. tostring(msg))
end

local function InitDB()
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
    local db = GokoxBossGuideDB
    if db.showMinimap == nil then db.showMinimap = true end
    if not db.minimapAngle then db.minimapAngle = 214 end
    db.autoShowOnPull = false
    db.autoOpen = false
end

local function InTrackedRaid()
    local zone = GetRealZoneText() or GetZoneText() or ""
    if zone == "Icecrown Citadel" or zone == "The Ruby Sanctum" then
        return true
    end
    if string.find(zone, "Icecrown Citadel", 1, true) or string.find(zone, "Ruby Sanctum", 1, true) then
        return true
    end
    return false
end

function GBG.LoadCore()
    if IsAddOnLoaded(CORE) then
        return true
    end
    local loaded, reason = LoadAddOn(CORE)
    if not loaded then
        Print("Could not load " .. CORE .. " (" .. tostring(reason or "unknown") .. "). Copy both addon folders into Interface\\AddOns.")
        return false
    end
    if GBG.OnCoreLoaded then
        GBG.OnCoreLoaded()
    end
    return IsAddOnLoaded(CORE)
end

local function PlaceMinimapButton()
    if not minimapBtn or not GokoxBossGuideDB then return end
    local angle = math.rad(GokoxBossGuideDB.minimapAngle or 214)
    local radius = 80
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function UpdateMinimapDrag()
    if not minimapDragging or not minimapBtn then return end
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not mx or not my or not scale or scale == 0 then return end
    px, py = px / scale, py / scale
    local angle = math.deg(math.atan2(py - my, px - mx))
    GokoxBossGuideDB.minimapAngle = angle
    PlaceMinimapButton()
end

function GBG.ApplyMinimapButton()
    if not minimapBtn then return end
    if GokoxBossGuideDB and GokoxBossGuideDB.showMinimap then
        minimapBtn:Show()
        PlaceMinimapButton()
    else
        minimapBtn:Hide()
    end
end

function GBG.ToggleMinimap()
    InitDB()
    GokoxBossGuideDB.showMinimap = not GokoxBossGuideDB.showMinimap
    GBG.ApplyMinimapButton()
    Print(GokoxBossGuideDB.showMinimap and "Minimap button shown." or "Minimap button hidden.")
end

local function CreateMinimapButton()
    if minimapBtn then return end

    minimapBtn = CreateFrame("Button", "GokoxBossGuideMinimapButton", Minimap)
    minimapBtn:SetSize(32, 32)
    minimapBtn:SetFrameStrata("MEDIUM")
    minimapBtn:SetFrameLevel(8)
    minimapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    local icon = minimapBtn:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture("Interface\\Icons\\Achievement_Boss_LichKing")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    minimapBtn.icon = icon

    local border = minimapBtn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)

    minimapBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    minimapBtn:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" or (button == "LeftButton" and IsShiftKeyDown()) then
            minimapDragging = true
            self:SetScript("OnUpdate", UpdateMinimapDrag)
        end
    end)

    minimapBtn:SetScript("OnMouseUp", function(self, button)
        if minimapDragging then
            minimapDragging = false
            self:SetScript("OnUpdate", nil)
            return
        end
        if button == "LeftButton" and not IsShiftKeyDown() then
            if GBG.LoadCore() and GBG.ToggleUI then
                GBG.ToggleUI()
            end
        end
    end)

    minimapBtn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("GokoxBossGuide")
        GameTooltip:AddLine("Left-Click: Toggle", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Drag: Move", 0.85, 0.85, 0.85)
        GameTooltip:AddLine("Right-click or Shift-drag to move", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    minimapBtn:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    GBG.ApplyMinimapButton()
end

local function ForwardSlash(msg)
    msg = strtrim(msg or "")
    if string.lower(msg) == "minimap" then
        GBG.ToggleMinimap()
        return
    end
    if not GBG.LoadCore() then
        return
    end
    if GBG.HandleSlash then
        GBG.HandleSlash(msg)
    else
        Print("Core loaded, but slash handler is missing.")
    end
end

SLASH_GOKOXBOSSGUIDE1 = "/gbg"
SLASH_GOKOXBOSSGUIDE2 = "/gokoxboss"
SLASH_GOKOXBOSSGUIDE3 = "/gokoxbossguide"
SlashCmdList["GOKOXBOSSGUIDE"] = ForwardSlash

local function TryHookDBM()
    if dbmHooked then return end
    if not DBM or type(DBM.RegisterCallback) ~= "function" then
        return
    end
    local ok = pcall(function()
        DBM:RegisterCallback("DBM_Pull", function(event, mod)
            local shouldLoad = InTrackedRaid()
            if not shouldLoad and mod then
                local id = tostring(mod.id or mod.modId or "")
                local name = ""
                if mod.combatInfo and mod.combatInfo.name then
                    name = tostring(mod.combatInfo.name)
                end
                local blob = string.lower(id .. " " .. name)
                if string.find(blob, "marrowgar", 1, true)
                    or string.find(blob, "deathwhisper", 1, true)
                    or string.find(blob, "gunship", 1, true)
                    or string.find(blob, "saurfang", 1, true)
                    or string.find(blob, "festergut", 1, true)
                    or string.find(blob, "rotface", 1, true)
                    or string.find(blob, "putricide", 1, true)
                    or string.find(blob, "council", 1, true)
                    or string.find(blob, "lanathel", 1, true)
                    or string.find(blob, "valithria", 1, true)
                    or string.find(blob, "sindragosa", 1, true)
                    or string.find(blob, "lich", 1, true)
                    or string.find(blob, "halion", 1, true) then
                    shouldLoad = true
                end
            end
            if shouldLoad then
                GBG.LoadCore()
                if GBG.OnDBMPull then
                    pcall(GBG.OnDBMPull, event, mod)
                end
            end
        end)
    end)
    if ok then
        dbmHooked = true
    end
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_ENTERING_WORLD")
loader:RegisterEvent("ZONE_CHANGED_NEW_AREA")

loader:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == "GokoxBossGuide" then
            InitDB()
            CreateMinimapButton()
            TryHookDBM()
        elseif arg1 == "DBM-Core" then
            TryHookDBM()
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        TryHookDBM()
        if InTrackedRaid() then
            GBG.LoadCore()
        end
    end
end)
