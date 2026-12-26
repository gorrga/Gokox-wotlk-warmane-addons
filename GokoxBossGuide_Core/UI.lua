--[[
  Compact Excel-like UI with Dungeon Journal visuals.
  v1.2 readability pass: wrapped rows, column rails, grouped header.
]]

local GBG = GokoxBossGuide

local FRAME_W = 1040
local FRAME_H = 680
local MIN_ROW_H = 40
local PHASE_H = 22
local PHASE_GAP = 8
local ROW_PAD = 12

local TAG_COLOR = {
    AVOID = "|cffff8a8a",
    SOAK = "|cff7ad7ea",
    SWAP = "|cffffc27a",
    DISPEL = "|cff8ec4f0",
    SPREAD = "|cffe7a0d0",
    STACK = "|cff9ad7a4",
    INTERRUPT = "|cffe6d98a",
    CD = "|cffc4b0ea",
    HC = "|cffffb06a",
}

local TAG_BG = {
    AVOID = { 0.32, 0.10, 0.10, 0.88 },
    SOAK = { 0.08, 0.22, 0.26, 0.88 },
    SWAP = { 0.30, 0.20, 0.08, 0.88 },
    DISPEL = { 0.08, 0.16, 0.28, 0.88 },
    SPREAD = { 0.26, 0.10, 0.20, 0.88 },
    STACK = { 0.08, 0.22, 0.12, 0.88 },
    INTERRUPT = { 0.24, 0.22, 0.08, 0.88 },
    CD = { 0.18, 0.12, 0.26, 0.88 },
    HC = { 0.30, 0.16, 0.06, 0.88 },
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

-- Column geometry inside a row. Gutters keep the spreadsheet readable.
local COL = {
    ability = { x = 78, w = 156 },
    tag = { x = 242, w = 78 },
    dmg = { x = 328, w = 188 },
    todo = { x = 524, w = 268 },
    cds = { x = 800, w = 176 },
}
local SEP_X = { 236, 322, 518, 794 }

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

local function PhaseLabel(value, diff)
    if type(value) == "table" then
        return GBG.DiffValue(value, diff)
    end
    return value or ""
end

local function AbilityTag(ability)
    if ability.hcOnly then return "HC" end
    return ability.tag or "CD"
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
        if r == "All" then
            return { "Tank", "Healer", "DPS" }
        end
        local key = r
        if r == "Melee" or r == "Ranged" then key = "DPS" end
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

local function ShowPostTooltip(owner, title, body)
    GameTooltip:SetOwner(owner, "ANCHOR_BOTTOM")
    GameTooltip:SetText(title or "Post to raid", 1, 0.82, 0.2)
    if body and body ~= "" then
        GameTooltip:AddLine(body, 0.84, 0.85, 0.89, true)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Click / Right-Click: Post to Raid", 0.55, 0.75, 0.95)
    GameTooltip:AddLine("Shift-Click: Insert into chat", 0.55, 0.75, 0.95)
    GameTooltip:AddLine("Ctrl-Click: Raid Warning", 0.5, 0.55, 0.6)
    GameTooltip:Show()
end

local function HandlePostClick(button, postFn, insertText)
    if button == "LeftButton" and IsShiftKeyDown() then
        GBG.InsertChatText(insertText)
    elseif button == "LeftButton" or button == "RightButton" then
        postFn(IsControlKeyDown())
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

local function MakeColText(row, col, r, g, b)
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", col.x, -6)
    fs:SetWidth(col.w - 10)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    fs:SetTextColor(r, g, b)
    return fs
end

local function CreateAbilityRow(parent)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(MIN_ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

    row.bg = row:CreateTexture(nil, "BACKGROUND")
    row.bg:SetAllPoints()
    row.hover = row:CreateTexture(nil, "BORDER")
    row.hover:SetAllPoints()
    row.hover:SetTexture(1, 1, 1, 0.06)
    row.hover:Hide()

    row.accent = row:CreateTexture(nil, "ARTWORK")
    row.accent:SetPoint("TOPLEFT", 0, 0)
    row.accent:SetPoint("BOTTOMLEFT", 0, 0)
    row.accent:SetWidth(3)

    row.seps = {}
    for i, x in ipairs(SEP_X) do
        local sep = row:CreateTexture(nil, "ARTWORK")
        sep:SetWidth(1)
        sep:SetPoint("TOP", row, "TOPLEFT", x, -4)
        sep:SetPoint("BOTTOM", row, "BOTTOMLEFT", x, 4)
        sep:SetTexture(1, 1, 1, 0.10)
        row.seps[i] = sep
    end

    row.icon = MakeIcon(row, 20)
    row.icon:SetPoint("LEFT", 8, 0)
    row.roleIcons = {}
    for i = 1, 3 do
        local tex = row:CreateTexture(nil, "OVERLAY")
        tex:SetSize(12, 12)
        tex:SetPoint("LEFT", 34 + (i - 1) * 13, 0)
        row.roleIcons[i] = tex
    end

    row.phaseText = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.phaseText:SetPoint("LEFT", 12, 0)
    row.phaseText:SetTextColor(1, 0.84, 0.38)

    row.tagPill = CreateFrame("Frame", nil, row)
    row.tagPill:SetSize(68, 16)
    row.tagPill:SetPoint("LEFT", COL.tag.x, 0)
    Backdrop(row.tagPill, 0.88, 0.7)
    row.tagText = row.tagPill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.tagText:SetPoint("CENTER", 0, 0)

    row.cols = {
        MakeColText(row, COL.ability, 1, 1, 1),
        nil,
        MakeColText(row, COL.dmg, 1.00, 0.78, 0.55),
        MakeColText(row, COL.todo, 0.84, 0.85, 0.89),
        MakeColText(row, COL.cds, 0.55, 0.85, 0.78),
    }

    row:SetScript("OnEnter", function(self)
        if self.kind == "ability" and self.ability then
            self.hover:Show()
            ShowAbilityTooltip(self, self.ability)
        elseif self.kind == "phase" then
            self.hover:Show()
            ShowPostTooltip(self, self.phaseLabel or "Phase", GBG.BuildPhaseMessage(self.phaseLabel))
        end
    end)
    row:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    row:SetScript("OnClick", function(self, button)
        if self.kind == "phase" then
            HandlePostClick(button, function(raidWarn)
                GBG.PostPhaseCallout(self.phaseLabel, raidWarn)
            end, GBG.BuildPhaseMessage(self.phaseLabel))
            return
        end
        HandleAbilityClick(self.ability, button)
    end)
    return row
end

local function MeasureAbilityRow(row)
    local maxH = 0
    for _, idx in ipairs({ 1, 3, 4, 5 }) do
        local h = row.cols[idx]:GetStringHeight() or 12
        if h > maxH then maxH = h end
    end
    local height = math.max(MIN_ROW_H, math.ceil(maxH + ROW_PAD))
    row:SetHeight(height)
    return height
end

local function ShowAbilityRow(row, ability, diff, shown, liveName)
    row.ability = ability
    row.kind = "ability"
    row.icon:Show()
    row.tagPill:Show()
    row.phaseText:Hide()
    row.hover:Hide()
    for _, idx in ipairs({ 1, 3, 4, 5 }) do row.cols[idx]:Show() end
    for i = 1, #row.seps do row.seps[i]:Show() end

    local highlight = liveName and ability.name == liveName
    if highlight then
        row.bg:SetTexture(0.28, 0.22, 0.08, 0.50)
    elseif shown % 2 == 0 then
        row.bg:SetTexture(1, 1, 1, 0.030)
    else
        row.bg:SetTexture(0, 0, 0, 0.10)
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

    local name = ability.name or ""
    if ability.hcOnly then
        name = name .. " |cffffb06a[HC]|r"
    end
    row.cols[1]:SetText(name)
    row.cols[3]:SetText(AbilityField(ability, "dmg", diff))
    row.cols[4]:SetText(AbilityField(ability, "todo", diff))
    row.cols[5]:SetText(AbilityField(ability, "cds", diff))

    local tag = AbilityTag(ability)
    local bg = TAG_BG[tag] or TAG_BG.CD
    row.tagPill:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
    row.tagPill:SetBackdropBorderColor(bg[1] + 0.15, bg[2] + 0.15, bg[3] + 0.15, 0.7)
    local extra = ""
    if ability.hcOnly and not GBG.IsHeroic(diff) then
        extra = ""
    end
    row.tagText:SetText((TAG_COLOR[tag] or "|cffffffff") .. tag .. "|r" .. extra)

    local alpha = (ability.hcOnly and not GBG.IsHeroic(diff)) and 0.55 or 1
    row.cols[1]:SetAlpha(alpha)
    row.cols[3]:SetAlpha(alpha)
    row.cols[4]:SetAlpha(alpha)
    row.cols[5]:SetAlpha(alpha)
    row.icon:SetAlpha(alpha)
    row.tagPill:SetAlpha(alpha)

    return MeasureAbilityRow(row)
end

local function ShowPhaseRow(row, text)
    row.ability = nil
    row.kind = "phase"
    row:SetHeight(PHASE_H)
    row.bg:SetTexture(0.16, 0.14, 0.07, 0.55)
    row.accent:SetTexture(0.85, 0.72, 0.25, 0.95)
    row.accent:Show()
    row.hover:Hide()
    row.icon:Hide()
    row.tagPill:Hide()
    for i = 1, 3 do row.roleIcons[i]:Hide() end
    for _, idx in ipairs({ 1, 3, 4, 5 }) do row.cols[idx]:Hide() end
    for i = 1, #row.seps do row.seps[i]:Hide() end
    row.phaseLabel = text or ""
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
            local br = PhaseLabel(ability.phaseBreak, diff)
            if br ~= "" then
                table.insert(items, { kind = "phase", text = br })
            end
            local label = PhaseLabel(ability.phase, diff)
            if label ~= "" and label ~= lastPhase then
                table.insert(items, { kind = "phase", text = label })
                lastPhase = label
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
        if item.kind == "phase" then
            if y > 0 then y = y + PHASE_GAP end
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", 0, -y)
            row:Show()
            ShowPhaseRow(row, item.text)
            y = y + PHASE_H
        else
            shownAbility = shownAbility + 1
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", 0, -y)
            row:SetPoint("TOPRIGHT", 0, -y)
            row:Show()
            local h = ShowAbilityRow(row, item.ability, diff, shownAbility, liveName)
            y = y + h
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
    mainFrame.summary:SetText(boss and ((boss.summary or "") .. "   " .. (boss.positioning or "")) or "")
    if mainFrame.timeline then
        local line = boss and boss.timeline or ""
        if line ~= "" then
            mainFrame.timeline:SetText("|cffffcc00Timeline|r  |cffd6dae4" .. line .. "|r")
        else
            mainFrame.timeline:SetText("")
        end
    end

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
    mainFrame:SetMinResize(920, 540)
    mainFrame:SetMaxResize(1400, 920)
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

    -- Top band: identity on the left, actions on the right.
    mainFrame.kicker = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mainFrame.kicker:SetPoint("TOPLEFT", 16, -10)
    mainFrame.kicker:SetTextColor(0.55, 0.58, 0.62)
    mainFrame.kicker:SetText("RAID / BOSS")

    mainFrame.bossIcon = MakeIcon(mainFrame, 26)
    mainFrame.bossIcon:SetPoint("TOPLEFT", 16, -26)

    mainFrame.title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    mainFrame.title:SetPoint("LEFT", mainFrame.bossIcon, "RIGHT", 8, 1)

    local pill = CreateFrame("Frame", nil, mainFrame)
    pill:SetSize(78, 16)
    pill:SetPoint("LEFT", mainFrame.title, "RIGHT", 8, 0)
    Backdrop(pill, 0.55, 0.9)
    local pillText = pill:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    pillText:SetPoint("CENTER")
    mainFrame.diffPill = pillText

    local close = CreateFrame("Button", nil, mainFrame)
    close:SetSize(18, 18)
    close:SetPoint("TOPRIGHT", -12, -12)
    local closeText = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeText:SetPoint("CENTER")
    closeText:SetText("|cffff8800X|r")
    close:SetScript("OnClick", function() mainFrame:Hide() end)

    local announce = MakeFlatButton(mainFrame, "Announce", 72, 18)
    announce:SetPoint("RIGHT", close, "LEFT", -8, 0)
    announce:SetBackdropColor(0.12, 0.38, 0.18, 0.9)
    announce.label:SetTextColor(0.85, 1, 0.85)
    announce:SetScript("OnClick", function() GBG.AnnounceBoss() end)

    local diffPrev
    for i = #GBG.DIFFS, 1, -1 do
        local diff = GBG.DIFFS[i]
        local b = MakeFlatButton(mainFrame, diff, 36, 18)
        if not diffPrev then
            b:SetPoint("RIGHT", announce, "LEFT", -10, 0)
        else
            b:SetPoint("RIGHT", diffPrev, "LEFT", -2, 0)
        end
        b:SetScript("OnClick", function() GBG.SetDifficulty(diff, true) end)
        diffButtons[diff] = b
        diffPrev = b
    end

    local bossBtn = MakeFlatButton(mainFrame, "Boss", 52, 18)
    bossBtn:SetPoint("RIGHT", diffButtons["10N"], "LEFT", -10, 0)
    bossBtn:SetScript("OnClick", function()
        local menu = EnsureBossMenu()
        if menu:IsShown() then menu:Hide() else
            menu:ClearAllPoints()
            menu:SetPoint("TOPRIGHT", bossBtn, "BOTTOMRIGHT", 0, -2)
            menu:Show()
        end
    end)

    -- Metric strip: large value on top, muted label below.
    local metricLabels = { "MELEE HIT", "KEY BURST / TANK HIT", "ENRAGE / PHASES", "DBM / ROLE FOCUS" }
    for i = 1, 4 do
        local box = CreateFrame("Frame", nil, mainFrame)
        box:SetSize(246, 46)
        box:SetPoint("TOPLEFT", 16 + (i - 1) * 252, -62)
        Backdrop(box, 0.45, 0.85)
        local val = box:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        val:SetPoint("TOPLEFT", 8, -7)
        val:SetPoint("RIGHT", -8, 0)
        val:SetJustifyH("LEFT")
        val:SetTextColor(1, 1, 1)
        local lab = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        lab:SetPoint("BOTTOMLEFT", 8, 6)
        lab:SetTextColor(0.55, 0.58, 0.62)
        lab:SetText(metricLabels[i])
        box.value = val
        metricBoxes[i] = box
    end

    local summaryBar = CreateFrame("Frame", nil, mainFrame)
    summaryBar:SetPoint("TOPLEFT", 16, -114)
    summaryBar:SetPoint("TOPRIGHT", -16, -114)
    summaryBar:SetHeight(40)
    Backdrop(summaryBar, 0.35, 0.7)

    local summaryBtn = CreateFrame("Button", nil, summaryBar)
    summaryBtn:SetPoint("TOPLEFT", 1, -1)
    summaryBtn:SetPoint("TOPRIGHT", -1, -1)
    summaryBtn:SetHeight(19)
    summaryBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local summaryHover = summaryBtn:CreateTexture(nil, "HIGHLIGHT")
    summaryHover:SetAllPoints()
    summaryHover:SetTexture(1, 1, 1, 0.06)
    mainFrame.summary = summaryBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mainFrame.summary:SetPoint("LEFT", 7, 0)
    mainFrame.summary:SetPoint("RIGHT", -7, 0)
    mainFrame.summary:SetJustifyH("LEFT")
    mainFrame.summary:SetTextColor(0.78, 0.80, 0.84)
    summaryBtn:SetScript("OnEnter", function(self)
        ShowPostTooltip(self, "Summary / Positioning", GBG.BuildSummaryMessage("summary"))
    end)
    summaryBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    summaryBtn:SetScript("OnClick", function(self, button)
        HandlePostClick(button, function(raidWarn)
            GBG.PostSummary("summary", raidWarn)
        end, GBG.BuildSummaryMessage("summary"))
    end)

    local timelineBtn = CreateFrame("Button", nil, summaryBar)
    timelineBtn:SetPoint("BOTTOMLEFT", 1, 1)
    timelineBtn:SetPoint("BOTTOMRIGHT", -1, 1)
    timelineBtn:SetHeight(18)
    timelineBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local timelineHover = timelineBtn:CreateTexture(nil, "HIGHLIGHT")
    timelineHover:SetAllPoints()
    timelineHover:SetTexture(1, 1, 1, 0.06)
    mainFrame.timeline = timelineBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    mainFrame.timeline:SetPoint("LEFT", 7, 0)
    mainFrame.timeline:SetPoint("RIGHT", -7, 0)
    mainFrame.timeline:SetJustifyH("LEFT")
    timelineBtn:SetScript("OnEnter", function(self)
        ShowPostTooltip(self, "Phase Timeline", GBG.BuildSummaryMessage("timeline"))
    end)
    timelineBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    timelineBtn:SetScript("OnClick", function(self, button)
        HandlePostClick(button, function(raidWarn)
            GBG.PostSummary("timeline", raidWarn)
        end, GBG.BuildSummaryMessage("timeline"))
    end)

    local live = CreateFrame("Frame", nil, mainFrame)
    live:SetPoint("TOPLEFT", 16, -160)
    live:SetPoint("TOPRIGHT", -16, -160)
    live:SetHeight(20)
    Backdrop(live, 0.4, 0.8)
    local liveText = live:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    liveText:SetPoint("LEFT", 8, 0)
    liveText:SetPoint("RIGHT", -8, 0)
    liveText:SetJustifyH("LEFT")
    mainFrame.live = live
    mainFrame.liveText = liveText

    -- Role filter bar sits directly above the table.
    local roleBar = CreateFrame("Frame", nil, mainFrame)
    roleBar:SetPoint("TOPLEFT", 16, -186)
    roleBar:SetPoint("TOPRIGHT", -16, -186)
    roleBar:SetHeight(22)
    local rolePrev
    for _, role in ipairs(GBG.ROLES) do
        local width = 58
        if role == "Healer" or role == "Ranged" then width = 68 end
        local b = MakeFlatButton(roleBar, "", width, 18)
        if role ~= "All" then
            local icon = b:CreateTexture(nil, "OVERLAY")
            icon:SetSize(12, 12)
            icon:SetPoint("LEFT", 5, 0)
            SetRoleIcon(icon, role)
            b.roleIcon = icon
            b.label:ClearAllPoints()
            b.label:SetPoint("LEFT", 19, 0)
            b.label:SetText(role)
        else
            b.label:SetText("All")
        end
        if not rolePrev then
            b:SetPoint("LEFT", 0, 0)
        else
            b:SetPoint("LEFT", rolePrev, "RIGHT", 4, 0)
        end
        b:SetScript("OnClick", function() GBG.SetRole(role) end)
        roleButtons[role] = b
        rolePrev = b
    end

    local header = CreateFrame("Frame", nil, mainFrame)
    header:SetPoint("TOPLEFT", 16, -212)
    header:SetPoint("TOPRIGHT", -30, -212)
    header:SetHeight(18)
    local headers = {
        { "Ability", COL.ability.x },
        { "Tag", COL.tag.x + 18 },
        { "Damage & Debuff", COL.dmg.x },
        { "What to Do", COL.todo.x },
        { "CDs", COL.cds.x },
    }
    for _, h in ipairs(headers) do
        local fs = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", h[2], 0)
        fs:SetText("|cffffcc00" .. h[1] .. "|r")
    end

    local scroll = CreateFrame("ScrollFrame", "GokoxBossGuideScroll", mainFrame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 16, -232)
    scroll:SetPoint("BOTTOMRIGHT", -30, 30)
    local scrollChild = CreateFrame("Frame", nil, scroll)
    scrollChild:SetSize(980, 1)
    scroll:SetScrollChild(scrollChild)
    mainFrame.scroll = scroll
    mainFrame.scrollChild = scrollChild

    local footer = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    footer:SetPoint("BOTTOMLEFT", 16, 10)
    footer:SetText("|cff7d8794Click summary, timeline, or a phase to post  ·  Shift-Click: Link  ·  Right-Click: Raid  ·  Ctrl: RW|r")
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

function GBG.IsUIShown()
    return mainFrame and mainFrame:IsShown()
end

function GBG.RefreshUIIfOpen()
    if GBG.IsUIShown() and GBG.RefreshUI then
        GBG.RefreshUI()
    end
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
