--[[
  Compact Excel-like UI. Semi-transparent dark slate, gold headers, flat buttons.
]]

local GBG = GokoxBossGuide

local FRAME_W = 1040
local FRAME_H = 640
local ROW_H = 34

local TAG_COLOR = {
    AVOID = "|cffff5555",
    SOAK = "|cff55ddff",
    SWAP = "|cffffaa33",
    DISPEL = "|cff66aaff",
    SPREAD = "|cffff77cc",
    STACK = "|cff77ff77",
    INTERRUPT = "|cffffff66",
    CD = "|cffc090ff",
    HC = "|cffff8800",
}

local mainFrame
local rows = {}
local metricBoxes = {}
local diffButtons = {}
local roleButtons = {}
local bossMenu

local function DB()
    return GBG.GetDB()
end

local function Backdrop(frame, bgA, edgeA)
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 0, right = 0, top = 0, bottom = 0 },
    })
    frame:SetBackdropColor(0.05, 0.055, 0.07, bgA or 0.82)
    frame:SetBackdropBorderColor(0.24, 0.26, 0.30, edgeA or 0.95)
end

local function MakeFlatButton(parent, text, w, h)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w or 44, h or 18)
    Backdrop(b, 0.55, 0.9)
    b:SetBackdropColor(0.08, 0.09, 0.11, 0.75)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text or "")
    b.label = fs
    b:SetScript("OnEnter", function(self)
        self:SetBackdropBorderColor(0.55, 0.58, 0.62, 1)
    end)
    b:SetScript("OnLeave", function(self)
        if not self.active then
            self:SetBackdropBorderColor(0.24, 0.26, 0.30, 0.95)
        end
    end)
    return b
end

local function SetButtonActive(btn, active)
    btn.active = active and true or false
    if active then
        btn:SetBackdropColor(0.16, 0.18, 0.12, 0.9)
        btn:SetBackdropBorderColor(0.85, 0.72, 0.25, 1)
        btn.label:SetTextColor(1, 0.86, 0.35)
    else
        btn:SetBackdropColor(0.08, 0.09, 0.11, 0.75)
        btn:SetBackdropBorderColor(0.24, 0.26, 0.30, 0.95)
        btn.label:SetTextColor(0.82, 0.84, 0.86)
    end
end

local function AbilityField(ability, key, diff)
    local v = ability[key]
    if type(v) == "table" then
        return GBG.DiffValue(v, diff)
    end
    return v or ""
end

local function TagText(ability, diff)
    local tag = ability.tag or "CD"
    if ability.hcOnly then
        tag = "HC"
    end
    local col = TAG_COLOR[tag] or "|cffffffff"
    local extra = ""
    if ability.hcOnly and not GBG.IsHeroic(diff) then
        extra = " |cff888888n/a|r"
    end
    return col .. tag .. "|r" .. extra
end

local function EnsureBossMenu()
    if bossMenu then return bossMenu end
    bossMenu = CreateFrame("Frame", "GokoxBossGuideBossMenu", mainFrame)
    bossMenu:SetSize(220, 280)
    bossMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    Backdrop(bossMenu, 0.94, 1)
    bossMenu:Hide()

    local y = -6
    for i, boss in ipairs(GBG.bosses) do
        local row = CreateFrame("Button", nil, bossMenu)
        row:SetSize(208, 18)
        row:SetPoint("TOPLEFT", 6, y)
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 4, 0)
        fs:SetText((boss.raid or "") .. "  " .. boss.name)
        row:SetScript("OnClick", function()
            GBG.SelectBoss(boss.id, true)
            bossMenu:Hide()
        end)
        row:SetScript("OnEnter", function(self)
            fs:SetTextColor(1, 0.86, 0.35)
        end)
        row:SetScript("OnLeave", function(self)
            fs:SetTextColor(0.9, 0.9, 0.9)
        end)
        y = y - 18
    end
    bossMenu:SetHeight(math.abs(y) + 8)
    return bossMenu
end

function GBG.ApplyFrameState()
    if not mainFrame then return end
    local db = DB()
    if not db then return end
    mainFrame:SetSize(db.width or FRAME_W, db.height or FRAME_H)
    mainFrame:ClearAllPoints()
    mainFrame:SetPoint(db.point or "CENTER", UIParent, db.relPoint or "CENTER", db.x or 0, db.y or 0)
    if db.locked then
        mainFrame:EnableMouse(true)
        mainFrame:RegisterForDrag()
    else
        mainFrame:RegisterForDrag("LeftButton")
    end
end

local function LayoutRows(boss, diff, role)
    local scrollChild = mainFrame.scrollChild
    local shown = 0
    local abilities = boss and boss.abilities or {}

    for i = 1, math.max(#rows, #abilities) do
        local row = rows[i]
        if not row then
            row = CreateFrame("Button", nil, scrollChild)
            row:SetHeight(ROW_H)
            row.bg = row:CreateTexture(nil, "BACKGROUND")
            row.bg:SetAllPoints()
            row.cols = {}
            local widths = { 148, 72, 210, 330, 200 }
            local x = 4
            for c = 1, 5 do
                local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                fs:SetPoint("TOPLEFT", x, -3)
                fs:SetWidth(widths[c] - 8)
                fs:SetJustifyH("LEFT")
                fs:SetJustifyV("TOP")
                row.cols[c] = fs
                x = x + widths[c]
            end
            row:SetScript("OnEnter", function(self)
                if not self.ability then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(self.ability.name, 1, 0.82, 0.2)
                GameTooltip:AddLine(AbilityField(self.ability, "dmg", DB().difficulty), 0.85, 0.85, 0.85, true)
                GameTooltip:AddLine(self.ability.debuff or "", 0.7, 0.8, 1, true)
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(AbilityField(self.ability, "todo", DB().difficulty), 1, 1, 1, true)
                GameTooltip:AddLine(AbilityField(self.ability, "cds", DB().difficulty), 0.75, 0.7, 1, true)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            rows[i] = row
        end
    end

    local liveName = GBG.liveCue and GBG.liveCue.ability
    local y = 0
    for _, ability in ipairs(abilities) do
        if GBG.AbilityVisible(ability, role, diff) then
            shown = shown + 1
            local row = rows[shown]
            row.ability = ability
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", 0, -y)
            row:Show()

            local highlight = liveName and ability.name == liveName
            if highlight then
                row.bg:SetTexture(0.28, 0.22, 0.08, 0.55)
            elseif shown % 2 == 0 then
                row.bg:SetTexture(1, 1, 1, 0.035)
            else
                row.bg:SetTexture(0, 0, 0, 0.12)
            end

            local name = ability.name
            if ability.hcOnly then
                name = name .. " |cffff8800[HC]|r"
            end
            row.cols[1]:SetText(name)
            row.cols[2]:SetText(TagText(ability, diff))
            row.cols[3]:SetText(AbilityField(ability, "dmg", diff))
            row.cols[4]:SetText(AbilityField(ability, "todo", diff))
            row.cols[5]:SetText(AbilityField(ability, "cds", diff))

            if ability.hcOnly and not GBG.IsHeroic(diff) then
                for c = 1, 5 do row.cols[c]:SetAlpha(0.55) end
            else
                for c = 1, 5 do row.cols[c]:SetAlpha(1) end
            end
            y = y + ROW_H
        end
    end

    for i = shown + 1, #rows do
        rows[i]:Hide()
        rows[i].ability = nil
    end

    scrollChild:SetHeight(math.max(y, 1))
    mainFrame.scroll:UpdateScrollChildRect()
end

function GBG.RefreshUI()
    if not mainFrame then return end
    local db = DB()
    if not db then return end
    local boss = GBG.GetBoss()
    local diff = db.difficulty or "25H"
    local role = db.role or "All"

    mainFrame.kicker:SetText("RAID / BOSS")
    local raidLabel = (boss and boss.raid == "RS") and "RS" or "ICC"
    mainFrame.title:SetText("|cff00ccff" .. (boss and boss.name or "Boss") .. "|r  |cffaaaaaa·|r  |cffffcc00" .. raidLabel .. " " .. diff .. "|r")
    mainFrame.summary:SetText(boss and ((boss.summary or "") .. "  " .. (boss.positioning or "")) or "")

    local metrics = boss and boss.metrics or {}
    metricBoxes[1].value:SetText(GBG.DiffValue(metrics.melee, diff))
    metricBoxes[2].value:SetText(GBG.DiffValue(metrics.burst, diff))
    metricBoxes[3].value:SetText(GBG.DiffValue(metrics.phase, diff))
    local focus = metrics.focus or role
    if role ~= "All" then focus = role end
    metricBoxes[4].value:SetText((GBG.dbmStatus or "No DBM") .. "  ·  " .. tostring(focus))

    for _, key in ipairs(GBG.DIFFS) do
        SetButtonActive(diffButtons[key], diff == key)
    end
    for _, key in ipairs(GBG.ROLES) do
        SetButtonActive(roleButtons[key], role == key)
    end

    if db.showLive then
        mainFrame.live:Show()
        local cue = GBG.liveCue
        if cue then
            local left = ""
            if cue.expires then
                left = string.format("  |cffaaaaaa%.1fs|r", math.max(0, cue.expires - GetTime()))
            end
            local action = cue.tag and ((TAG_COLOR[cue.tag] or "|cffffffff") .. cue.tag .. "|r  ") or ""
            mainFrame.liveText:SetText("|cffffcc00" .. (cue.kind or "DBM") .. "|r  " .. (cue.text or "") .. left .. "   " .. action .. (cue.todo or ""))
        else
            mainFrame.liveText:SetText("|cff888888Live DBM strip  ·  waiting for pull / warning|r")
        end
        GBG.liveStripText = mainFrame.liveText
    else
        mainFrame.live:Hide()
    end

    LayoutRows(boss, diff, role)
end

function GBG.CreateUI()
    if mainFrame then return end
    local db = DB()
    if not db then GBG.InitDB(); db = DB() end

    mainFrame = CreateFrame("Frame", "GokoxBossGuideFrame", UIParent)
    mainFrame:SetSize(db.width or FRAME_W, db.height or FRAME_H)
    mainFrame:SetPoint("CENTER")
    mainFrame:SetMovable(true)
    mainFrame:SetResizable(true)
    mainFrame:SetMinResize(860, 480)
    mainFrame:SetMaxResize(1400, 900)
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")
    mainFrame:SetScript("OnDragStart", function(self)
        if not DB().locked then self:StartMoving() end
    end)
    mainFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relPoint, x, y = self:GetPoint()
        local d = DB()
        d.point, d.relPoint, d.x, d.y = point, relPoint, x, y
    end)
    mainFrame:SetFrameStrata("HIGH")
    mainFrame:Hide()
    tinsert(UISpecialFrames, "GokoxBossGuideFrame")
    Backdrop(mainFrame, 0.82, 0.95)

    mainFrame.kicker = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mainFrame.kicker:SetPoint("TOPLEFT", 14, -10)
    mainFrame.kicker:SetTextColor(0.55, 0.58, 0.62)
    mainFrame.kicker:SetText("RAID / BOSS")

    mainFrame.title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    mainFrame.title:SetPoint("TOPLEFT", 14, -24)

    local close = CreateFrame("Button", nil, mainFrame)
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", -10, -10)
    local closeText = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeText:SetPoint("CENTER")
    closeText:SetText("|cffff8800X|r")
    close:SetScript("OnClick", function() mainFrame:Hide() end)

    local announce = MakeFlatButton(mainFrame, "Announce", 72, 18)
    announce:SetPoint("TOPRIGHT", close, "TOPLEFT", -8, 0)
    announce:SetBackdropColor(0.12, 0.38, 0.18, 0.9)
    announce.label:SetTextColor(0.85, 1, 0.85)
    announce:SetScript("OnClick", function() GBG.AnnounceBoss() end)

    local bossBtn = MakeFlatButton(mainFrame, "Boss", 52, 18)
    bossBtn:SetPoint("TOPRIGHT", announce, "TOPLEFT", -6, 0)
    bossBtn:SetScript("OnClick", function()
        local menu = EnsureBossMenu()
        if menu:IsShown() then menu:Hide() else
            menu:ClearAllPoints()
            menu:SetPoint("TOPRIGHT", bossBtn, "BOTTOMRIGHT", 0, -2)
            menu:Show()
        end
    end)

    local prev
    for i = #GBG.ROLES, 1, -1 do
        local role = GBG.ROLES[i]
        local b = MakeFlatButton(mainFrame, role, (role == "All" or role == "Tank") and 46 or 52, 18)
        if not prev then
            b:SetPoint("TOPRIGHT", bossBtn, "TOPLEFT", -8, 0)
        else
            b:SetPoint("TOPRIGHT", prev, "TOPLEFT", -3, 0)
        end
        b:SetScript("OnClick", function() GBG.SetRole(role) end)
        roleButtons[role] = b
        prev = b
    end

    prev = nil
    for i = #GBG.DIFFS, 1, -1 do
        local diff = GBG.DIFFS[i]
        local b = MakeFlatButton(mainFrame, diff, 36, 18)
        if not prev then
            b:SetPoint("TOPRIGHT", roleButtons["All"], "TOPLEFT", -10, 0)
        else
            b:SetPoint("TOPRIGHT", prev, "TOPLEFT", -3, 0)
        end
        b:SetScript("OnClick", function() GBG.SetDifficulty(diff, true) end)
        diffButtons[diff] = b
        prev = b
    end

    mainFrame.summary = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mainFrame.summary:SetPoint("TOPLEFT", 14, -48)
    mainFrame.summary:SetPoint("TOPRIGHT", -14, -48)
    mainFrame.summary:SetJustifyH("LEFT")
    mainFrame.summary:SetTextColor(0.78, 0.80, 0.82)

    local metricLabels = { "MELEE HIT", "KEY BURST / TANK HIT", "ENRAGE / PHASES", "DBM / ROLE FOCUS" }
    for i = 1, 4 do
        local box = CreateFrame("Frame", nil, mainFrame)
        box:SetSize(248, 42)
        box:SetPoint("TOPLEFT", 14 + (i - 1) * 254, -78)
        Backdrop(box, 0.45, 0.85)
        local lab = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lab:SetPoint("TOPLEFT", 8, -5)
        lab:SetTextColor(0.55, 0.58, 0.62)
        lab:SetText(metricLabels[i])
        local val = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        val:SetPoint("TOPLEFT", 8, -20)
        val:SetPoint("RIGHT", -6, 0)
        val:SetJustifyH("LEFT")
        val:SetTextColor(1, 1, 1)
        box.value = val
        metricBoxes[i] = box
    end

    local live = CreateFrame("Frame", nil, mainFrame)
    live:SetPoint("TOPLEFT", 14, -126)
    live:SetPoint("TOPRIGHT", -14, -126)
    live:SetHeight(22)
    Backdrop(live, 0.4, 0.8)
    local liveText = live:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    liveText:SetPoint("LEFT", 8, 0)
    liveText:SetPoint("RIGHT", -8, 0)
    liveText:SetJustifyH("LEFT")
    mainFrame.live = live
    mainFrame.liveText = liveText

    local header = CreateFrame("Frame", nil, mainFrame)
    header:SetPoint("TOPLEFT", 14, -154)
    header:SetPoint("TOPRIGHT", -28, -154)
    header:SetHeight(18)
    local headers = {
        { "Ability", 4 },
        { "Type / Tag", 152 },
        { "Damage & Debuff", 224 },
        { "What to Do", 434 },
        { "CDs", 764 },
    }
    for _, h in ipairs(headers) do
        local fs = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", h[2], 0)
        fs:SetText("|cffffcc00" .. h[1] .. "|r")
    end

    local scroll = CreateFrame("ScrollFrame", "GokoxBossGuideScroll", mainFrame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -174)
    scroll:SetPoint("BOTTOMRIGHT", -28, 14)
    local scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(980, 1)
    scroll:SetScrollChild(scrollChild)
    mainFrame.scroll = scroll
    mainFrame.scrollChild = scrollChild

    local grip = CreateFrame("Button", nil, mainFrame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        if not DB().locked then mainFrame:StartSizing("BOTTOMRIGHT") end
    end)
    grip:SetScript("OnMouseUp", function()
        mainFrame:StopMovingOrSizing()
        local d = DB()
        d.width = mainFrame:GetWidth()
        d.height = mainFrame:GetHeight()
        GBG.RefreshUI()
    end)

    mainFrame:SetScript("OnShow", function()
        GBG.SyncDifficultyFromInstance()
        GBG.RefreshUI()
    end)

    GBG.ApplyFrameState()
end

function GBG.ShowUI()
    GBG.CreateUI()
    mainFrame:Show()
    GBG.RefreshUI()
end

function GBG.HideUI()
    if mainFrame then mainFrame:Hide() end
end

function GBG.ToggleUI()
    GBG.CreateUI()
    if mainFrame:IsShown() then
        mainFrame:Hide()
    else
        mainFrame:Show()
        GBG.RefreshUI()
    end
end
