--[[
  Compact Excel-like UI with Dungeon Journal visuals:
  spell icons, role badges, phase strips, severity accents, chat links.
]]

local GBG = GokoxBossGuide

local FRAME_W = 1040
local FRAME_H = 640
local ROW_H = 36
local PHASE_H = 18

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

local SEVERITY_COLOR = {
    deadly = { 0.90, 0.22, 0.22, 0.95 },
    tank = { 1.00, 0.55, 0.15, 0.95 },
    hc = { 0.72, 0.35, 0.95, 0.95 },
    dispel = { 0.30, 0.75, 0.95, 0.95 },
    heal = { 0.30, 0.85, 0.40, 0.95 },
}

local ROLE_TEX = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_COORDS = {
    Tank = { 0, 19 / 64, 22 / 64, 41 / 64 },
    Healer = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
    DPS = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
    Melee = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
    Ranged = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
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
        if btn.label then btn.label:SetTextColor(1, 0.86, 0.35) end
    else
        btn:SetBackdropColor(0.08, 0.09, 0.11, 0.75)
        btn:SetBackdropBorderColor(0.24, 0.26, 0.30, 0.95)
        if btn.label then btn.label:SetTextColor(0.82, 0.84, 0.86) end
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

local function TrimIcon(tex)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

local function MakeIcon(parent, size)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(size + 2, size + 2)
    Backdrop(holder, 0.9, 1)
    holder:SetBackdropColor(0.02, 0.02, 0.03, 0.95)
    holder:SetBackdropBorderColor(0.08, 0.08, 0.10, 1)
    local tex = holder:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", -1, 1)
    TrimIcon(tex)
    holder.tex = tex
    return holder
end

local function SetRoleIcon(tex, role)
    local c = ROLE_COORDS[role] or ROLE_COORDS.DPS
    tex:SetTexture(ROLE_TEX)
    tex:SetTexCoord(c[1], c[2], c[3], c[4])
end

local function AbilityRoles(ability)
    local roles = ability.roles
    if not roles or #roles == 0 then
        return { "Tank", "Healer", "DPS" }
    end
    local out, seen = {}, {}
    for _, r in ipairs(roles) do
        local key = r
        if r == "Melee" or r == "Ranged" or r == "All" then
            key = (r == "All") and "DPS" or "DPS"
            if r == "All" then
                return { "Tank", "Healer", "DPS" }
            end
        end
        if not seen[key] then
            seen[key] = true
            table.insert(out, key)
        end
    end
    return out
end

local function ShowAbilityTooltip(owner, ability)
    if not ability then return end
    local diff = DB() and DB().difficulty or "25H"
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local linked = false
    if ability.spellId then
        local ok = pcall(function()
            GameTooltip:SetHyperlink("spell:" .. ability.spellId)
        end)
        linked = ok and GameTooltip:NumLines() and GameTooltip:NumLines() > 0
    end
    if not linked then
        GameTooltip:SetText(ability.name or "Ability", 1, 0.82, 0.2)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(ability.name or "", 1, 0.82, 0.2)
    if ability.hcOnly then
        GameTooltip:AddLine("[HC] Heroic only", 1, 0.55, 0.15)
    end
    GameTooltip:AddLine("10N  " .. AbilityField(ability, "dmg", "10N"), 0.85, 0.85, 0.85, true)
    GameTooltip:AddLine("10H  " .. AbilityField(ability, "dmg", "10H"), 0.85, 0.85, 0.85, true)
    GameTooltip:AddLine("25N  " .. AbilityField(ability, "dmg", "25N"), 0.85, 0.85, 0.85, true)
    GameTooltip:AddLine("25H  " .. AbilityField(ability, "dmg", "25H"), 0.85, 0.85, 0.85, true)
    if ability.debuff and ability.debuff ~= "" then
        GameTooltip:AddLine(ability.debuff, 0.7, 0.8, 1, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("What to Do: " .. AbilityField(ability, "todo", diff), 1, 1, 1, true)
    GameTooltip:AddLine("CDs: " .. AbilityField(ability, "cds", diff), 0.75, 0.7, 1, true)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Shift-Click: Link in chat | Right-Click: Post to Raid", 0.55, 0.75, 0.95)
    GameTooltip:AddLine("Ctrl+Right-Click: Raid Warning (leader/assist)", 0.5, 0.55, 0.6)
    GameTooltip:Show()
end

local function HandleAbilityClick(ability, button)
    if not ability then return end
    if button == "LeftButton" and IsShiftKeyDown() then
        GBG.InsertAbilityLink(ability)
    elseif button == "RightButton" then
        GBG.PostAbilityCallout(ability, IsControlKeyDown())
    end
end

local function EnsureBossMenu()
    if bossMenu then return bossMenu end
    bossMenu = CreateFrame("Frame", "GokoxBossGuideBossMenu", mainFrame)
    bossMenu:SetSize(240, 280)
    bossMenu:SetFrameStrata("FULLSCREEN_DIALOG")
    Backdrop(bossMenu, 0.94, 1)
    bossMenu:Hide()

    local y = -6
    for _, boss in ipairs(GBG.bosses) do
        local row = CreateFrame("Button", nil, bossMenu)
        row:SetSize(228, 18)
        row:SetPoint("TOPLEFT", 6, y)
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(14, 14)
        icon:SetPoint("LEFT", 2, 0)
        icon:SetTexture(GBG.GetBossIcon(boss))
        TrimIcon(icon)
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 20, 0)
        fs:SetText((boss.raid or "") .. "  " .. boss.name)
        row:SetScript("OnClick", function()
            GBG.SelectBoss(boss.id, true)
            bossMenu:Hide()
        end)
        row:SetScript("OnEnter", function()
            fs:SetTextColor(1, 0.86, 0.35)
        end)
        row:SetScript("OnLeave", function()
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

local function CreateAbilityRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.accent = row:CreateTexture(nil, "ARTWORK")
    row.accent:SetPoint("TOPLEFT", 0, 0)
    row.accent:SetPoint("BOTTOMLEFT", 0, 0)
    row.accent:SetWidth(3)
    row.icon = MakeIcon(row, 20)
    row.icon:SetPoint("LEFT", 8, 0)
    row.roleIcons = {}
    for i = 1, 3 do
        local tex = row:CreateTexture(nil, "OVERLAY")
        tex:SetSize(12, 12)
        tex:SetPoint("LEFT", 32 + (i - 1) * 13, 0)
        row.roleIcons[i] = tex
    end
    row.phaseText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.phaseText:SetPoint("LEFT", 10, 0)
    row.phaseText:SetTextColor(1, 0.82, 0.25)
    row.cols = {}
    local widths = { 150, 70, 200, 310, 190 }
    local x = 74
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
        if self.ability then ShowAbilityTooltip(self, self.ability) end
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnClick", function(self, button)
        HandleAbilityClick(self.ability, button)
    end)
    return row
end

local function ShowAbilityRow(row, ability, diff, shown, liveName)
    row.ability = ability
    row.kind = "ability"
    row:SetHeight(ROW_H)
    row.icon:Show()
    row.phaseText:Hide()
    for c = 1, 5 do row.cols[c]:Show() end

    local highlight = liveName and ability.name == liveName
    if highlight then
        row.bg:SetTexture(0.28, 0.22, 0.08, 0.55)
    elseif shown % 2 == 0 then
        row.bg:SetTexture(1, 1, 1, 0.035)
    else
        row.bg:SetTexture(0, 0, 0, 0.12)
    end

    local sev = SEVERITY_COLOR[GBG.AbilitySeverity(ability)] or SEVERITY_COLOR.deadly
    row.accent:SetTexture(sev[1], sev[2], sev[3], sev[4])
    row.accent:Show()
    row.icon.tex:SetTexture(GBG.GetAbilityIcon(ability))
    TrimIcon(row.icon.tex)

    local badges = AbilityRoles(ability)
    for i = 1, 3 do
        if badges[i] then
            SetRoleIcon(row.roleIcons[i], badges[i])
            row.roleIcons[i]:Show()
        else
            row.roleIcons[i]:Hide()
        end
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

    local alpha = (ability.hcOnly and not GBG.IsHeroic(diff)) and 0.55 or 1
    for c = 1, 5 do row.cols[c]:SetAlpha(alpha) end
    row.icon:SetAlpha(alpha)
end

local function ShowPhaseRow(row, text)
    row.ability = nil
    row.kind = "phase"
    row:SetHeight(PHASE_H)
    row.bg:SetTexture(0.18, 0.16, 0.08, 0.45)
    row.accent:SetTexture(0.85, 0.72, 0.25, 0.9)
    row.accent:Show()
    row.icon:Hide()
    for i = 1, 3 do row.roleIcons[i]:Hide() end
    for c = 1, 5 do row.cols[c]:Hide() end
    row.phaseText:SetText(text or "")
    row.phaseText:Show()
end

local function LayoutRows(boss, diff, role)
    local scrollChild = mainFrame.scrollChild
    local abilities = boss and boss.abilities or {}
    local items = {}
    local lastPhase
    for _, ability in ipairs(abilities) do
        if GBG.AbilityVisible(ability, role, diff) then
            if ability.phase and ability.phase ~= lastPhase then
                table.insert(items, { kind = "phase", text = ability.phase })
                lastPhase = ability.phase
            end
            table.insert(items, { kind = "ability", ability = ability })
        end
    end

    for i = 1, math.max(#rows, #items) do
        if not rows[i] then
            rows[i] = CreateAbilityRow(scrollChild)
        end
    end

    local liveName = GBG.liveCue and GBG.liveCue.ability
    local y = 0
    local shownAbility = 0
    for i, item in ipairs(items) do
        local row = rows[i]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -y)
        row:SetPoint("TOPRIGHT", 0, -y)
        row:Show()
        if item.kind == "phase" then
            ShowPhaseRow(row, item.text)
            y = y + PHASE_H
        else
            shownAbility = shownAbility + 1
            ShowAbilityRow(row, item.ability, diff, shownAbility, liveName)
            y = y + ROW_H
        end
    end

    for i = #items + 1, #rows do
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
    mainFrame.bossIcon.tex:SetTexture(GBG.GetBossIcon(boss))
    TrimIcon(mainFrame.bossIcon.tex)
    mainFrame.title:SetText("|cff00ccff" .. (boss and boss.name or "Boss") .. "|r")
    mainFrame.diffPill:SetText("|cffffcc00" .. raidLabel .. " " .. diff .. "|r")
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
    mainFrame:SetMinResize(900, 500)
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

    mainFrame.bossIcon = MakeIcon(mainFrame, 26)
    mainFrame.bossIcon:SetPoint("TOPLEFT", 14, -24)

    mainFrame.title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    mainFrame.title:SetPoint("LEFT", mainFrame.bossIcon, "RIGHT", 8, 2)

    local pill = CreateFrame("Frame", nil, mainFrame)
    pill:SetSize(78, 16)
    pill:SetPoint("LEFT", mainFrame.title, "RIGHT", 8, 0)
    Backdrop(pill, 0.55, 0.9)
    local pillText = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pillText:SetPoint("CENTER")
    mainFrame.diffPill = pillText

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
        local width = 54
        if role == "Healer" or role == "Ranged" then width = 62 end
        local b = MakeFlatButton(mainFrame, "", width, 18)
        if role ~= "All" then
            local icon = b:CreateTexture(nil, "OVERLAY")
            icon:SetSize(12, 12)
            icon:SetPoint("LEFT", 4, 0)
            SetRoleIcon(icon, role)
            b.roleIcon = icon
            b.label:ClearAllPoints()
            b.label:SetPoint("LEFT", 18, 0)
            b.label:SetText(role)
        else
            b.label:SetText("All")
        end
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
    mainFrame.summary:SetPoint("TOPLEFT", 14, -56)
    mainFrame.summary:SetPoint("TOPRIGHT", -14, -56)
    mainFrame.summary:SetJustifyH("LEFT")
    mainFrame.summary:SetTextColor(0.78, 0.80, 0.82)

    local metricLabels = { "MELEE HIT", "KEY BURST / TANK HIT", "ENRAGE / PHASES", "DBM / ROLE FOCUS" }
    for i = 1, 4 do
        local box = CreateFrame("Frame", nil, mainFrame)
        box:SetSize(248, 42)
        box:SetPoint("TOPLEFT", 14 + (i - 1) * 254, -86)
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
    live:SetPoint("TOPLEFT", 14, -134)
    live:SetPoint("TOPRIGHT", -14, -134)
    live:SetHeight(22)
    Backdrop(live, 0.4, 0.8)
    local liveText = live:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    liveText:SetPoint("LEFT", 8, 0)
    liveText:SetPoint("RIGHT", -8, 0)
    liveText:SetJustifyH("LEFT")
    mainFrame.live = live
    mainFrame.liveText = liveText

    local header = CreateFrame("Frame", nil, mainFrame)
    header:SetPoint("TOPLEFT", 14, -162)
    header:SetPoint("TOPRIGHT", -28, -162)
    header:SetHeight(18)
    local headers = {
        { "Ability", 74 },
        { "Type / Tag", 224 },
        { "Damage & Debuff", 294 },
        { "What to Do", 494 },
        { "CDs", 804 },
    }
    for _, h in ipairs(headers) do
        local fs = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", h[2], 0)
        fs:SetText("|cffffcc00" .. h[1] .. "|r")
    end

    local scroll = CreateFrame("ScrollFrame", "GokoxBossGuideScroll", mainFrame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 14, -182)
    scroll:SetPoint("BOTTOMRIGHT", -28, 28)
    local scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(980, 1)
    scroll:SetScrollChild(scrollChild)
    mainFrame.scroll = scroll
    mainFrame.scrollChild = scrollChild

    local footer = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footer:SetPoint("BOTTOMLEFT", 14, 10)
    footer:SetText("|cff8899aaShift-Click: Link in chat  ·  Right-Click: Post to Raid  ·  Ctrl+Right-Click: Raid Warning|r")
    mainFrame.footer = footer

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
