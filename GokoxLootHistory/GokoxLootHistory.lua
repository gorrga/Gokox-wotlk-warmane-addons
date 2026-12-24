--[[
  Gokox Loot History 1.1  –  WoW 3.3.5a (WotLK)
  Loot history that only activates in party or raid.
  Uses GBT_BIS from GokoxBiSTracker for BiS / ALT status.
  Only records Epic (quality 4) items.
  History is never auto-deleted.
  Slash: /glh   or   /gokoxloot
]]

local ADDON = "GokoxLootHistory"
local db
local isActive = false
local currentRaidId = nil
local lastBoss = nil

local function UpdateLastBoss()
    if UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsPlayer("target") then
        local name = UnitName("target")
        local level = UnitLevel("target")
        if level and (level >= 80 or level == -1) then
            lastBoss = name
        end
    end
end

local bossFrame = CreateFrame("Frame")
bossFrame:RegisterEvent("PLAYER_TARGET_CHANGED")
bossFrame:RegisterEvent("UNIT_TARGET")
bossFrame:SetScript("OnEvent", UpdateLastBoss)

-- ============================================================
-- Helpers
-- ============================================================
local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff00ccffGokox Loot History|r: " .. tostring(msg))
end

local function InGroup()
    return GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0
end

local function NowString()
    return date("%d/%m/%Y %H:%M")
end

local function GetZone()
    return GetRealZoneText() or GetZoneText() or "Unknown"
end

local function ItemIdFromLink(link)
    if not link then return nil end
    local id = link:match("item:(%d+)")
    return id and tonumber(id) or nil
end

local function IsEpic(link)
    if not link then return false end
    local _, _, quality = GetItemInfo(link)
    return quality == 4
end

-- ============================================================
-- BiS lookup
-- ============================================================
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
        local pts = GetTalentTabPoints and GetTalentTabPoints(i) or 0
        if pts > maxPoints then
            maxPoints = pts
            best = i
        end
    end
    return specs[best]
end

local function GetDisplayClassSpec()
    local class = db.options.manualClass or GetCurrentClass()
    local spec  = db.options.manualSpec or GetAutoSpec() or "?"
    return class, spec
end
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

local function ClassColor(class)
    return (CLASS_COLORS[class] or "|cffffffff") .. class:sub(1,1) .. class:sub(2):lower() .. "|r"
end

-- ============================================================
-- SavedVariables
-- ============================================================
local function InitDB()
    if not GokoxLootHistoryDB then
        GokoxLootHistoryDB = {
            raids = {},
            nextRaidId = 1,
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
end

-- ============================================================
-- Raid session
-- ============================================================
local function StartRaidSession()
    if currentRaidId then return end
    local id = db.nextRaidId
    db.nextRaidId = id + 1
    currentRaidId = id
    db.raids[id] = {
        id   = id,
        date = NowString(),
        zone = GetZone(),
        size = GetNumRaidMembers() > 0 and GetNumRaidMembers() or (GetNumPartyMembers() + 1),
        loot = {},
    }
    Print("New raid session #" .. id .. " started in " .. db.raids[id].zone)
end

local function EndRaidSession()
    currentRaidId = nil
end

local function EnsureSession()
    if not currentRaidId then
        StartRaidSession()
    end
    local r = db.raids[currentRaidId]
    if r then
        r.zone = GetZone()
        r.size = GetNumRaidMembers() > 0 and GetNumRaidMembers() or (GetNumPartyMembers() + 1)
    end
end

-- ============================================================
-- Loot capture (epic only)
-- ============================================================
local function AddLootEntry(winner, itemLink, itemId)
    if not IsEpic(itemLink) then return end

    EnsureSession()
    local r = db.raids[currentRaidId]
    if not r then return end

    local entry = {
        time   = NowString(),
        winner = winner or "Unknown",
        link   = itemLink,
        id     = itemId,
        zone   = GetZone(),
        boss   = lastBoss or "Unknown",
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
    Print(string.format("%s → %s%s", winner, itemLink or ("item:"..itemId), extra))
end

local function OnChatLoot(msg)
    if not isActive or not db.options.autoTrack then return end

    local winner, link
    winner, link = msg:match("^You receive loot: (.+)$")
    if winner then
        winner = UnitName("player")
    else
        winner, link = msg:match("^(.+) receives loot: (.+)$")
    end
    if not link then return end

    link = link:gsub("x%d+$", "")
    local itemId = ItemIdFromLink(link)
    if itemId and IsEpic(link) then
        AddLootEntry(winner, link, itemId)
        if mainFrame and mainFrame:IsShown() then
            RefreshUI()
        end
    end
end

-- ============================================================
-- Activation
-- ============================================================
local function Activate()
    if isActive then return end
    isActive = true
    StartRaidSession()
    if minimapBtn then minimapBtn:Show() end
    Print("Active (in group/raid). Epic loot will be recorded. /glh to open.")
end

local function Deactivate()
    if not isActive then return end
    isActive = false
    EndRaidSession()
    if minimapBtn then minimapBtn:Hide() end
    if mainFrame and mainFrame:IsShown() then mainFrame:Hide() end
    Print("Inactive (left group/raid). History is kept.")
end

local function CheckGroupState()
    if InGroup() then
        Activate()
    else
        Deactivate()
    end
end

-- ============================================================
-- UI
-- ============================================================
local mainFrame, raidList, lootList, whoList, toonList, toonDrop, raidDrop
local selectedRaidId, selectedLootIdx, selectedToon, onlyNeeds = false

local function CreateRow(parent, height)
    local f = CreateFrame("Button", nil, parent)
    f:SetHeight(height or 20)
    f:SetHighlightTexture("Interface\\Buttons\\UI-Listbox-Highlight2")
    f:GetHighlightTexture():SetAlpha(0.25)
    return f
end

local function ClearChildren(parent)
    local kids = { parent:GetChildren() }
    for _, c in ipairs(kids) do
        c:Hide()
        c:SetParent(nil)
    end
end

local function GetAllToons()
    local toons = {}
    local seen = {}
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

function RefreshUI()
    if not mainFrame then return end

    if mainFrame.statusText then
        mainFrame.statusText:SetText(isActive and "|cff00ff00ACTIVE|r" or "|cffff6666inactive|r")
    end

    -- Update dropdown texts
    if toonDrop then
        UIDropDownMenu_SetText(toonDrop, selectedToon or "All Toons")
    end
    if raidDrop then
        local r = selectedRaidId and db.raids[selectedRaidId]
        UIDropDownMenu_SetText(raidDrop, r and ("#" .. r.id .. " " .. (r.zone or "")) or "Select Raid")
    end

    -- ===== Loot list (filtered by raid + toon + needs) =====
    ClearChildren(lootList.scrollChild)
    local y = 0
    local raid = selectedRaidId and db.raids[selectedRaidId]
    if raid and raid.loot then
        for i, entry in ipairs(raid.loot) do
            if not selectedToon or entry.winner == selectedToon then
                local who = GetWhoNeeds(entry.id)
                local bis, alt = 0, 0
                local needsForSelected = false
                local class, spec = GetDisplayClassSpec()
                for _, w in ipairs(who) do
                    if w.status == "BiS" then bis = bis + 1
                    elseif w.status == "ALT" then alt = alt + 1 end
                    if onlyNeeds and class and spec and w.class == class and w.spec == spec then
                        needsForSelected = true
                    end
                end
                if onlyNeeds and not needsForSelected then
                    -- skip
                else
                    local row = CreateRow(lootList.scrollChild, 22)
                    row:SetPoint("TOPLEFT", 0, -y)
                    row:SetPoint("TOPRIGHT", 0, -y)
                    row.idx = i

                    local txt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    txt:SetPoint("LEFT", 4, 0)
                    txt:SetJustifyH("LEFT")
                    local statusStr = ""
                    if bis > 0 or alt > 0 then
                        statusStr = string.format("  |cff00ff00B:%d|r |cff66bbffA:%d|r", bis, alt)
                    end
                    local bossStr = (entry.boss and entry.boss ~= "Unknown") and ("  |cffaaaaaa[" .. entry.boss .. "]|r") or ""
                    txt:SetText(string.format("%s  %s → %s%s%s", entry.time or "", entry.winner or "?", entry.link or ("ID "..(entry.id or "?")), statusStr, bossStr))

                    row:SetScript("OnClick", function(self)
                        selectedLootIdx = self.idx
                        RefreshUI()
                    end)
                    row:SetScript("OnEnter", function(self)
                        if entry.link then
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            GameTooltip:SetHyperlink(entry.link)
                            GameTooltip:Show()
                        end
                    end)
                    row:SetScript("OnLeave", function() GameTooltip:Hide() end)

                    if selectedLootIdx == i then
                        row:LockHighlight()
                    end
                    y = y + 22
                end
            end
        end
    end
    lootList.scrollChild:SetHeight(math.max(y, 1))
    lootList:UpdateScrollChildRect()

    -- ===== Who needs this =====
    ClearChildren(whoList.scrollChild)
    y = 0
    if raid and selectedLootIdx and raid.loot[selectedLootIdx] then
        local entry = raid.loot[selectedLootIdx]
        local who = GetWhoNeeds(entry.id)

        local hdr = whoList.scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        hdr:SetPoint("TOPLEFT", 4, -2)
        hdr:SetText((entry.link or "Item") .. " is useful for:")
        y = 22

        if #who == 0 then
            local none = whoList.scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            none:SetPoint("TOPLEFT", 8, -y)
            none:SetText("|cff888888Not in any BiS / ALT list.|r")
            y = y + 18
        else
            table.sort(who, function(a, b)
                if a.status ~= b.status then return a.status == "BiS" end
                if a.class ~= b.class then return a.class < b.class end
                return a.spec < b.spec
            end)
            for _, w in ipairs(who) do
                local row = CreateRow(whoList.scrollChild, 18)
                row:SetPoint("TOPLEFT", 0, -y)
                row:SetPoint("TOPRIGHT", 0, -y)

                local col = (w.status == "BiS") and "|cff00ff00BiS|r" or "|cff66bbffALT|r"
                local txt = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                txt:SetPoint("LEFT", 6, 0)
                txt:SetText(string.format("%s  %s  –  %s  (%s)", col, ClassColor(w.class), w.spec, w.slot or ""))
                y = y + 18
            end
        end
    else
        local hint = whoList.scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        hint:SetPoint("TOPLEFT", 8, -8)
        hint:SetText("|cff888888Select a loot entry to see which class/spec it is BiS or ALT for.|r")
        y = 30
    end
    whoList.scrollChild:SetHeight(math.max(y, 1))
    whoList:UpdateScrollChildRect()
end

local function CreateMainFrame()
    if mainFrame then return end

    mainFrame = CreateFrame("Frame", "GokoxLootHistoryFrame", UIParent)
    mainFrame:SetSize(db.options.width or 980, db.options.height or 560)
    mainFrame:SetPoint("CENTER")
    mainFrame:SetMovable(true)
    mainFrame:SetResizable(true)
    mainFrame:SetMinResize(700, 400)
    mainFrame:SetMaxResize(1400, 900)
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")
    mainFrame:SetScript("OnDragStart", mainFrame.StartMoving)
    mainFrame:SetScript("OnDragStop", mainFrame.StopMovingOrSizing)
    mainFrame:SetFrameStrata("DIALOG")
    mainFrame:Hide()
    tinsert(UISpecialFrames, "GokoxLootHistoryFrame")

    -- Resize grip (bottom-right)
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

    -- Dark background matching BiS Tracker
    local bg = mainFrame:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture(0.01, 0.01, 0.02, 0.98)

    local border = CreateFrame("Frame", nil, mainFrame)
    border:SetAllPoints()
    border:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 8,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    border:SetBackdropBorderColor(0.15, 0.15, 0.2, 1)

    -- Title
    local title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -12)
    local class, spec = GetDisplayClassSpec()
    title:SetText("|cff00ccff" .. (UnitName("player") or "Unknown") .. "|r  |cffaaaaaa–|r  |cffcccccc" .. (GetRealmName() or "Unknown") .. "|r  |cffffcc00(" .. (class or "?") .. " " .. (spec or "?") .. ")|r")
    mainFrame.title = title

    local close = CreateFrame("Button", nil, mainFrame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)

    local status = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("TOPRIGHT", close, "TOPLEFT", -10, -6)
    mainFrame.statusText = status

    -- Top filters (Excel-like dropdowns)
    local toonLabel = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    toonLabel:SetPoint("TOPLEFT", 16, -42)
    toonLabel:SetText("|cffffcc00Toon|r")

    toonDrop = CreateFrame("Frame", "GLH_ToonDrop", mainFrame, "UIDropDownMenuTemplate")
    toonDrop:SetPoint("TOPLEFT", 60, -36)
    UIDropDownMenu_SetWidth(toonDrop, 140)
    UIDropDownMenu_Initialize(toonDrop, function(self, level)
        local info = UIDropDownMenu_CreateInfo()
        info.text = "All Toons"
        info.func = function() selectedToon = nil; RefreshUI() end
        UIDropDownMenu_AddButton(info)
        for _, t in ipairs(GetAllToons()) do
            info = UIDropDownMenu_CreateInfo()
            info.text = t
            info.func = function() selectedToon = t; RefreshUI() end
            UIDropDownMenu_AddButton(info)
        end
    end)

    local raidLabel = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    raidLabel:SetPoint("TOPLEFT", 230, -42)
    raidLabel:SetText("|cffffcc00Raid|r")

    raidDrop = CreateFrame("Frame", "GLH_RaidDrop", mainFrame, "UIDropDownMenuTemplate")
    raidDrop:SetPoint("TOPLEFT", 280, -36)
    UIDropDownMenu_SetWidth(raidDrop, 220)
    UIDropDownMenu_Initialize(raidDrop, function(self, level)
        local sorted = {}
        for id, r in pairs(db.raids) do table.insert(sorted, r) end
        table.sort(sorted, function(a, b) return a.id > b.id end)
        for _, r in ipairs(sorted) do
            local info = UIDropDownMenu_CreateInfo()
            info.text = "#" .. r.id .. "  " .. (r.date or "") .. "  " .. (r.zone or "")
            info.func = function() selectedRaidId = r.id; selectedLootIdx = nil; RefreshUI() end
            UIDropDownMenu_AddButton(info)
        end
    end)

    -- Loot panel (takes more space now)
    local lootLabel = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lootLabel:SetPoint("TOPLEFT", 16, -80)
    lootLabel:SetText("|cffffcc00Epic Loot|r")

    lootList = CreateFrame("ScrollFrame", "GLH_LootList", mainFrame, "UIPanelScrollFrameTemplate")
    lootList:SetPoint("TOPLEFT", 14, -100)
    lootList:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -200, 50)
    local lootBG = lootList:CreateTexture(nil, "BACKGROUND")
    lootBG:SetAllPoints()
    lootBG:SetTexture(0.04, 0.04, 0.06, 0.98)
    lootList.scrollChild = CreateFrame("Frame", nil, lootList)
    lootList.scrollChild:SetSize(400, 1)
    lootList:SetScrollChild(lootList.scrollChild)

    -- Who needs (right side)
    local whoLabel = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    whoLabel:SetPoint("TOPLEFT", lootList, "TOPRIGHT", 10, 20)
    whoLabel:SetText("|cffffcc00BiS / ALT for|r")

    whoList = CreateFrame("ScrollFrame", "GLH_WhoList", mainFrame, "UIPanelScrollFrameTemplate")
    whoList:SetPoint("TOPLEFT", lootList, "TOPRIGHT", 8, 0)
    whoList:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -10, 50)
    local whoBG = whoList:CreateTexture(nil, "BACKGROUND")
    whoBG:SetAllPoints()
    whoBG:SetTexture(0.04, 0.04, 0.06, 0.98)
    whoList.scrollChild = CreateFrame("Frame", nil, whoList)
    whoList.scrollChild:SetSize(160, 1)
    whoList:SetScrollChild(whoList.scrollChild)

    -- Bottom buttons (no Delete – history is permanent)
    local function MakeBtn(text, x, onClick)
        local b = CreateFrame("Button", nil, mainFrame, "UIPanelButtonTemplate")
        b:SetSize(110, 24)
        b:SetPoint("BOTTOMLEFT", x, 16)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end

    MakeBtn("Refresh", 16, function()
        CheckGroupState()
        RefreshUI()
    end)

    MakeBtn("Needs", 136, function()
        onlyNeeds = not onlyNeeds
        local _, spec = GetDisplayClassSpec()
        Print(onlyNeeds and ("Showing only items for " .. (spec or "your spec")) or "Showing all epic loot")
        RefreshUI()
    end)

    MakeBtn("Spec", 256, function()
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
        if mainFrame and mainFrame.title then
            local c, s = GetDisplayClassSpec()
            mainFrame.title:SetText("|cff00ccff" .. (UnitName("player") or "Unknown") .. "|r  |cffaaaaaa–|r  |cffcccccc" .. (GetRealmName() or "Unknown") .. "|r  |cffffcc00(" .. (c or "?") .. " " .. (s or "?") .. ")|r")
        end
        RefreshUI()
    end)

    MakeBtn("Export", 376, function()
        if not selectedRaidId or not db.raids[selectedRaidId] then return end
        local r = db.raids[selectedRaidId]
        local lines = {
            "Raid #" .. r.id .. "  " .. (r.date or "") .. "  " .. (r.zone or "") .. "  size " .. (r.size or 0),
            "----------------------------------------"
        }
        for _, e in ipairs(r.loot or {}) do
            if not selectedToon or e.winner == selectedToon then
                local who = GetWhoNeeds(e.id)
                local tags = {}
                for _, w in ipairs(who) do
                    table.insert(tags, w.status .. ":" .. w.class .. "-" .. w.spec)
                end
                table.insert(lines, string.format("%s | %s | %s | %s", e.time or "", e.winner or "", e.link or e.id, table.concat(tags, ", ")))
            end
        end
        local text = table.concat(lines, "\n")
        if not GLH_ExportFrame then
            local f = CreateFrame("Frame", "GLH_ExportFrame", UIParent)
            f:SetSize(520, 380)
            f:SetPoint("CENTER")
            f:SetFrameStrata("FULLSCREEN_DIALOG")
            f:SetBackdrop({
                bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
                edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
                tile = true, tileSize = 32, edgeSize = 32,
                insets = { left = 8, right = 8, top = 8, bottom = 8 },
            })
            f:EnableMouse(true)
            f:SetMovable(true)
            f:RegisterForDrag("LeftButton")
            f:SetScript("OnDragStart", f.StartMoving)
            f:SetScript("OnDragStop", f.StopMovingOrSizing)
            local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            t:SetPoint("TOP", 0, -14)
            t:SetText("Export – select & Ctrl+C")
            local eb = CreateFrame("EditBox", nil, f)
            eb:SetMultiLine(true)
            eb:SetFontObject(GameFontHighlightSmall)
            eb:SetPoint("TOPLEFT", 20, -40)
            eb:SetPoint("BOTTOMRIGHT", -40, 50)
            eb:SetAutoFocus(false)
            f.edit = eb
            local sc = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
            sc:SetPoint("TOPLEFT", 16, -36)
            sc:SetPoint("BOTTOMRIGHT", -36, 46)
            sc:SetScrollChild(eb)
            eb:SetWidth(450)
            local closeB = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
            closeB:SetSize(80, 24)
            closeB:SetPoint("BOTTOM", 0, 16)
            closeB:SetText("Close")
            closeB:SetScript("OnClick", function() f:Hide() end)
            GLH_ExportFrame = f
        end
        GLH_ExportFrame.edit:SetText(text)
        GLH_ExportFrame.edit:HighlightText()
        GLH_ExportFrame:Show()
    end)

    MakeBtn("Close", 850, function() mainFrame:Hide() end)

    mainFrame:SetScript("OnShow", function()
        if not selectedRaidId and currentRaidId then
            selectedRaidId = currentRaidId
        end
        RefreshUI()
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
local minimapBtn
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
        GameTooltip:AddLine("Gokox Loot History")
        GameTooltip:AddLine("Left-click to open", 0.8, 0.8, 0.8)
        GameTooltip:AddLine(isActive and "|cff00ff00Tracking active|r" or "|cffff6666Not in group|r", 1, 1, 1)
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

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" and arg1 == ADDON then
        InitDB()
        CreateMinimapButton()
    elseif event == "PLAYER_ENTERING_WORLD" then
        CheckGroupState()
    elseif event == "PARTY_MEMBERS_CHANGED" or event == "RAID_ROSTER_UPDATE" then
        CheckGroupState()
    elseif event == "CHAT_MSG_LOOT" then
        OnChatLoot(arg1)
    end
end)

SLASH_GOKOXLOOTHISTORY1 = "/glh"
SLASH_GOKOXLOOTHISTORY2 = "/gokoxloot"
SlashCmdList["GOKOXLOOTHISTORY"] = function(msg)
    msg = (msg or ""):lower():trim()
    if msg == "status" then
        Print(isActive and "ACTIVE – tracking epic loot" or "Inactive (not in group/raid)")
        local n = 0
        for _ in pairs(db.raids) do n = n + 1 end
        Print("Raids saved: " .. n)
    elseif msg == "clear" then
        Print("History is permanent. Use Export if you need a copy. Clear is disabled.")
    else
        ToggleUI()
    end
end

Print("Loaded. Activates in party/raid. Only epic items are recorded. History is kept forever. /glh")
