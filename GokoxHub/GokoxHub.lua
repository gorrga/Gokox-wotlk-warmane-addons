--[[
  Gokox Hub  –  WoW 3.3.5a / Warmane
  One draggable minimap folder for Gokox addons.
  Slash: /ghub   /gokoxhub
]]

GokoxHub = GokoxHub or {}
local Hub = GokoxHub

local ADDON_NAME = "GokoxHub"
local VERSION = "1.0"
local DEFAULT_ANGLE = 210
local MINIMAP_RADIUS = 80
local DRAG_THRESHOLD = 4
local HUB_ICON = "Interface\\AddOns\\GokoxHub\\GokoxHub.tga"

local COLORS = {
    bg     = { 0.04, 0.05, 0.08, 0.96 },
    row    = { 0.09, 0.10, 0.14, 1 },
    border = { 0.28, 0.32, 0.42, 1 },
    hover  = { 0.16, 0.22, 0.34, 1 },
    header = { 0.07, 0.08, 0.12, 1 },
    muted  = { 0.55, 0.58, 0.66 },
    text   = { 0.90, 0.92, 0.96 },
    green  = { 0.28, 0.82, 0.46 },
    grey   = { 0.38, 0.40, 0.46 },
}

Hub.ADDONS = {
    {
        name = "BiS Tracker",
        addon = "GokoxBiSTracker",
        slash = "/gbis",
        icon = "Interface\\Icons\\INV_Chest_Plate_26",
        note = "BiS gear tracker",
    },
    {
        name = "Loot History",
        addon = "GokoxLootHistory",
        slash = "/glh",
        icon = "Interface\\Icons\\INV_Misc_Coin_02",
        note = "Raid loot & BiS log",
    },
    {
        name = "Boss Guide",
        addon = "GokoxBossGuide",
        lodCore = "GokoxBossGuide_Core",
        slash = "/gbg",
        icon = "Interface\\Icons\\Achievement_Boss_LichKing",
        note = "ICC & RS tactics",
    },
    {
        name = "Raid Browser",
        addon = "GokoxRaidBrowser",
        lodCore = "GokoxRaidBrowser_Main",
        slash = "/mrb",
        icon = "Interface\\Icons\\INV_Misc_GroupLooking",
        note = "LFM & raid comp",
    },
    {
        name = "Death Recap",
        addon = "GokoxDeathRecap",
        lodCore = "GokoxDeathRecap_UI",
        slash = "/gdr",
        icon = "Interface\\Icons\\Spell_Shadow_DeathCoil",
        note = "Skada death log",
    },
    {
        name = "Auto Spam",
        addon = "GokoxAutoSpam",
        lodCore = "GokoxAutoSpam_UI",
        slash = "/gas",
        icon = "Interface\\Icons\\INV_Misc_Horn_02",
        note = "Timed chat sender",
    },
    {
        name = "ACP Modern",
        addon = "GokoxACPModern",
        slash = "/acp",
        icon = "Interface\\Icons\\INV_Misc_Gear_01",
        note = "Addon manager",
    },
}

local minimapBtn
local menu
local dragging = false
local dragMoved = false
local dragStartX, dragStartY = 0, 0
local hiddenOthers = {}

local function Trim(s)
    if strtrim then
        return strtrim(s or "")
    end
    return (string.gsub(s or "", "^%s*(.-)%s*$", "%1"))
end

local function Print(msg)
    local frame = DEFAULT_CHAT_FRAME
    if frame and frame.AddMessage then
        frame:AddMessage(tostring(msg))
    end
end

local function Paint(frame, bg, border)
    if not frame or not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Buttons\\WHITE8X8",
        edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 },
    })
    frame:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
    if border then
        frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
    end
end

---------------------------------------------------------------------------
-- SavedVariables
---------------------------------------------------------------------------
function Hub.InitDB()
    if type(GokoxHubDB) ~= "table" then
        GokoxHubDB = {}
    end
    local db = GokoxHubDB
    if db.angle == nil then db.angle = DEFAULT_ANGLE end
    if db.hideOthers == nil then db.hideOthers = false end
    if db.showMinimap == nil then db.showMinimap = true end
    return db
end

---------------------------------------------------------------------------
-- Slash resolution (no RunMacroText)
---------------------------------------------------------------------------
function Hub.RunSlash(cmd, args)
    if not cmd or cmd == "" then
        return false
    end
    local want = string.lower(cmd)
    if string.sub(want, 1, 1) ~= "/" then
        want = "/" .. want
    end
    SlashCmdList = SlashCmdList or {}
    for globalName, value in pairs(_G) do
        if type(globalName) == "string" and type(value) == "string" then
            local key = string.match(globalName, "^SLASH_(.+)%d+$")
            if key and string.lower(value) == want then
                local handler = SlashCmdList[key]
                if type(handler) == "function" then
                    handler(args or "")
                    return true, key
                end
            end
        end
    end
    return false
end

---------------------------------------------------------------------------
-- Availability / loading
---------------------------------------------------------------------------
local function AddonEnabled(enabled)
    return enabled and enabled ~= 0
end

function Hub.GetAddOnState(addonName)
    if not addonName or not GetAddOnInfo then
        return "missing"
    end
    local name, _, _, enabled, loadable, reason = GetAddOnInfo(addonName)
    if not name then
        return "missing"
    end
    if not AddonEnabled(enabled) then
        return "disabled"
    end
    if IsAddOnLoaded and IsAddOnLoaded(addonName) then
        return "loaded"
    end
    if AddonEnabled(loadable) or (IsAddOnLoadOnDemand and IsAddOnLoadOnDemand(addonName)) then
        return "loadable"
    end
    if reason == "DEMAND_LOADED" then
        return "loadable"
    end
    return "unavailable", reason
end

function Hub.IsAvailable(entry)
    if not entry then return false end
    local state = Hub.GetAddOnState(entry.addon)
    if state ~= "loaded" and state ~= "loadable" then
        return false
    end
    if entry.lodCore then
        local coreState = Hub.GetAddOnState(entry.lodCore)
        if coreState ~= "loaded" and coreState ~= "loadable" then
            return false
        end
    end
    return true
end

local function EnsureLoaded(addonName)
    if not addonName then return true end
    if IsAddOnLoaded and IsAddOnLoaded(addonName) then
        return true
    end
    local state = Hub.GetAddOnState(addonName)
    if state == "missing" or state == "disabled" or state == "unavailable" then
        return false
    end
    if LoadAddOn then
        local ok = LoadAddOn(addonName)
        if ok or (IsAddOnLoaded and IsAddOnLoaded(addonName)) then
            return true
        end
    end
    return IsAddOnLoaded and IsAddOnLoaded(addonName)
end

function Hub.Launch(entry)
    if not entry then return false end
    if not Hub.IsAvailable(entry) then
        Print("GokoxHub: " .. entry.name .. " is not installed or disabled.")
        return false
    end
    if not EnsureLoaded(entry.addon) then
        Print("GokoxHub: " .. entry.name .. " is not installed or disabled.")
        return false
    end
    if entry.lodCore then
        EnsureLoaded(entry.lodCore)
    end
    local ran = Hub.RunSlash(entry.slash, "")
    if not ran then
        Print("GokoxHub: " .. entry.name .. " is not installed or disabled.")
        return false
    end
    return true
end

---------------------------------------------------------------------------
-- Hide other Gokox minimap buttons
---------------------------------------------------------------------------
local function IsOtherGokoxMinimap(name)
    if type(name) ~= "string" then return false end
    if name == "GokoxHubMinimapButton" then return false end
    if string.match(name, "^Gokox.*Minimap") then return true end
    return false
end

function Hub.ApplyHideOthers()
    Hub.InitDB()
    if GokoxHubDB.hideOthers then
        for globalName, frame in pairs(_G) do
            if IsOtherGokoxMinimap(globalName) and type(frame) == "table" and frame.Hide then
                if frame.IsShown and frame:IsShown() then
                    hiddenOthers[globalName] = true
                elseif hiddenOthers[globalName] == nil then
                    hiddenOthers[globalName] = false
                end
                frame:Hide()
            end
        end
    else
        for globalName, wasShown in pairs(hiddenOthers) do
            local frame = _G[globalName]
            if wasShown and frame and frame.Show then
                frame:Show()
            end
        end
        hiddenOthers = {}
    end
end

function Hub.SetHideOthers(enabled)
    Hub.InitDB()
    GokoxHubDB.hideOthers = enabled and true or false
    Hub.ApplyHideOthers()
    if menu and menu.Refresh then
        menu:Refresh()
    end
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------
local function PlaceMinimapButton()
    if not minimapBtn or not Minimap then return end
    Hub.InitDB()
    local angle = math.rad(GokoxHubDB.angle or DEFAULT_ANGLE)
    minimapBtn:ClearAllPoints()
    minimapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * MINIMAP_RADIUS, math.sin(angle) * MINIMAP_RADIUS)
end

local function UpdateMinimapDrag()
    if not dragging or not minimapBtn or not Minimap then return end
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    if not mx or not my or not scale or scale == 0 then return end
    px, py = px / scale, py / scale
    if not dragMoved then
        local dx = px - dragStartX
        local dy = py - dragStartY
        if (dx * dx + dy * dy) < (DRAG_THRESHOLD * DRAG_THRESHOLD) then
            return
        end
        dragMoved = true
        if menu and menu:IsShown() then
            menu:Hide()
        end
    end
    local angle = math.deg(math.atan2(py - my, px - mx))
    Hub.InitDB()
    GokoxHubDB.angle = angle
    PlaceMinimapButton()
    if menu and menu:IsShown() and menu.Place then
        menu:Place()
    end
end

function Hub.ApplyMinimapButton()
    Hub.InitDB()
    if not minimapBtn then return end
    if GokoxHubDB.showMinimap then
        minimapBtn:Show()
        PlaceMinimapButton()
    else
        minimapBtn:Hide()
        if menu and menu:IsShown() then
            menu:Hide()
        end
    end
end

function Hub.ToggleMinimap()
    Hub.InitDB()
    GokoxHubDB.showMinimap = not GokoxHubDB.showMinimap
    Hub.ApplyMinimapButton()
    Print(GokoxHubDB.showMinimap and "GokoxHub: Minimap button shown." or "GokoxHub: Minimap button hidden.")
end

function Hub.ResetPosition()
    Hub.InitDB()
    GokoxHubDB.angle = DEFAULT_ANGLE
    GokoxHubDB.showMinimap = true
    Hub.ApplyMinimapButton()
    if menu and menu:IsShown() and menu.Place then
        menu:Place()
    end
    Print("GokoxHub: Minimap position reset.")
end

local function CreateMinimapButton()
    if minimapBtn then return minimapBtn end

    minimapBtn = CreateFrame("Button", "GokoxHubMinimapButton", Minimap)
    minimapBtn:SetSize(32, 32)
    minimapBtn:SetFrameStrata("MEDIUM")
    minimapBtn:SetFrameLevel(8)
    minimapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimapBtn:EnableMouse(true)

    local icon = minimapBtn:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(HUB_ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexCoord(0, 1, 0, 1)
    minimapBtn.icon = icon

    local border = minimapBtn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(54, 54)
    border:SetPoint("TOPLEFT", 0, 0)
    minimapBtn.border = border

    minimapBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    minimapBtn:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" or button == "RightButton" then
            dragging = true
            dragMoved = (button == "RightButton") or IsShiftKeyDown()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale() or 1
            dragStartX, dragStartY = px / scale, py / scale
            self:SetScript("OnUpdate", UpdateMinimapDrag)
        end
    end)

    minimapBtn:SetScript("OnMouseUp", function(self, button)
        local wasDrag = dragging and dragMoved
        dragging = false
        dragMoved = false
        self:SetScript("OnUpdate", nil)
        if wasDrag then
            return
        end
        if button == "LeftButton" and not IsShiftKeyDown() then
            Hub.ToggleMenu()
        end
    end)

    minimapBtn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Gokox Hub")
        GameTooltip:AddLine("Click to open addons, Drag to move", 0.85, 0.85, 0.85)
        GameTooltip:Show()
    end)
    minimapBtn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
    end)

    Hub.minimapButton = minimapBtn
    Hub.ApplyMinimapButton()
    return minimapBtn
end

---------------------------------------------------------------------------
-- Folder menu
---------------------------------------------------------------------------
local function RefreshRow(row, entry)
    local available = Hub.IsAvailable(entry)
    row.entry = entry
    row.available = available
    row.icon:SetTexture(entry.icon)
    row.name:SetText(entry.name)
    row.slash:SetText(entry.slash)
    if available then
        row.icon:SetVertexColor(1, 1, 1)
        row.icon:SetAlpha(1)
        row.name:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
        row.slash:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])
        row.dot:SetTexture(COLORS.green[1], COLORS.green[2], COLORS.green[3], 1)
        row:SetAlpha(1)
    else
        row.icon:SetVertexColor(0.45, 0.45, 0.45)
        row.icon:SetAlpha(0.55)
        row.name:SetTextColor(0.50, 0.52, 0.58)
        row.slash:SetTextColor(0.38, 0.40, 0.46)
        row.dot:SetTexture(COLORS.grey[1], COLORS.grey[2], COLORS.grey[3], 1)
        row:SetAlpha(0.72)
    end
    Paint(row, COLORS.row, COLORS.border)
end

local function PlaceMenu()
    if not menu then return end
    menu:ClearAllPoints()
    local anchor = minimapBtn
    if anchor and anchor.IsShown and anchor:IsShown() and anchor.GetCenter and Minimap and Minimap.GetCenter then
        local bx = anchor:GetCenter()
        local mx = Minimap:GetCenter()
        if bx and mx and bx < mx then
            menu:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 8)
        else
            menu:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -8, 8)
        end
    elseif Minimap then
        menu:SetPoint("TOPRIGHT", Minimap, "TOPLEFT", -8, 0)
    else
        menu:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
end

local function CreateMenu()
    if menu then return menu end

    local rowH = 26
    local headerH = 28
    local footerH = 28
    local pad = 8
    local width = 268
    local height = headerH + pad + (#Hub.ADDONS * (rowH + 3)) + footerH + pad

    menu = CreateFrame("Frame", "GokoxHubMenu", UIParent)
    menu:SetSize(width, height)
    menu:SetFrameStrata("DIALOG")
    menu:SetToplevel(true)
    menu:EnableMouse(true)
    menu:SetClampedToScreen(true)
    menu:Hide()
    Paint(menu, COLORS.bg, COLORS.border)

    local header = CreateFrame("Frame", nil, menu)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(headerH)
    Paint(header, COLORS.header, nil)
    menu.header = header

    local headerIcon = header:CreateTexture(nil, "ARTWORK")
    headerIcon:SetSize(18, 18)
    headerIcon:SetPoint("LEFT", 8, 0)
    headerIcon:SetTexture(HUB_ICON)
    headerIcon:SetTexCoord(0, 1, 0, 1)
    menu.headerIcon = headerIcon

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", headerIcon, "RIGHT", 6, 0)
    title:SetText("GOKOX ADDONS")
    title:SetTextColor(0.78, 0.86, 1.0)
    menu.title = title

    local ver = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ver:SetPoint("LEFT", title, "RIGHT", 8, 0)
    ver:SetText("v" .. VERSION)
    ver:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])
    menu.version = ver

    local close = CreateFrame("Button", nil, header)
    close:SetSize(18, 18)
    close:SetPoint("RIGHT", -6, 0)
    local closeText = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    closeText:SetPoint("CENTER", 0, 0)
    closeText:SetText("x")
    closeText:SetTextColor(0.70, 0.74, 0.82)
    close:SetScript("OnEnter", function()
        closeText:SetTextColor(1, 1, 1)
    end)
    close:SetScript("OnLeave", function()
        closeText:SetTextColor(0.70, 0.74, 0.82)
    end)
    close:SetScript("OnClick", function()
        menu:Hide()
    end)
    menu.close = close

    menu.rows = {}
    for i, entry in ipairs(Hub.ADDONS) do
        local row = CreateFrame("Button", "GokoxHubMenuRow" .. i, menu)
        row:SetHeight(rowH)
        row:SetPoint("TOPLEFT", pad, -(headerH + 6 + (i - 1) * (rowH + 3)))
        row:SetPoint("TOPRIGHT", -pad, -(headerH + 6 + (i - 1) * (rowH + 3)))
        row:RegisterForClicks("LeftButtonUp")
        Paint(row, COLORS.row, COLORS.border)

        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetSize(18, 18)
        icon:SetPoint("LEFT", 6, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.icon = icon

        local dot = row:CreateTexture(nil, "OVERLAY")
        dot:SetSize(7, 7)
        dot:SetPoint("LEFT", icon, "RIGHT", 6, 0)
        row.dot = dot

        local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        name:SetPoint("LEFT", dot, "RIGHT", 6, 0)
        name:SetJustifyH("LEFT")
        row.name = name

        local slash = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        slash:SetPoint("RIGHT", -8, 0)
        slash:SetJustifyH("RIGHT")
        row.slash = slash

        row:SetScript("OnEnter", function(self)
            Paint(self, COLORS.hover, COLORS.border)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(entry.name)
                GameTooltip:AddLine(entry.note, 0.8, 0.82, 0.88)
                GameTooltip:AddLine(entry.slash, 0.55, 0.70, 0.95)
                if not self.available then
                    GameTooltip:AddLine("Not installed or disabled", 0.9, 0.35, 0.35)
                end
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function(self)
            Paint(self, COLORS.row, COLORS.border)
            if GameTooltip then GameTooltip:Hide() end
        end)
        row:SetScript("OnClick", function(self)
            if Hub.Launch(self.entry) then
                menu:Hide()
            else
                RefreshRow(self, self.entry)
            end
        end)

        menu.rows[i] = row
        RefreshRow(row, entry)
    end

    local footer = CreateFrame("Button", "GokoxHubHideOthersToggle", menu)
    footer:SetHeight(20)
    footer:SetPoint("BOTTOMLEFT", pad, 6)
    footer:SetPoint("BOTTOMRIGHT", -pad, 6)
    footer:RegisterForClicks("LeftButtonUp")

    local box = footer:CreateTexture(nil, "ARTWORK")
    box:SetSize(12, 12)
    box:SetPoint("LEFT", 2, 0)
    footer.box = box

    local check = footer:CreateTexture(nil, "OVERLAY")
    check:SetSize(8, 8)
    check:SetPoint("CENTER", box, "CENTER", 0, 0)
    footer.check = check

    local label = footer:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    label:SetPoint("LEFT", box, "RIGHT", 6, 0)
    label:SetText("Hide other Gokox minimap icons")
    label:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])
    footer.label = label

    footer:SetScript("OnClick", function()
        Hub.InitDB()
        Hub.SetHideOthers(not GokoxHubDB.hideOthers)
    end)
    footer:SetScript("OnEnter", function()
        label:SetTextColor(0.85, 0.88, 0.94)
    end)
    footer:SetScript("OnLeave", function()
        label:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])
    end)
    menu.footer = footer

    function menu:Refresh()
        Hub.InitDB()
        for i, entry in ipairs(Hub.ADDONS) do
            RefreshRow(self.rows[i], entry)
        end
        Paint(self.footer.box, COLORS.row, COLORS.border)
        if GokoxHubDB.hideOthers then
            self.footer.check:SetTexture(COLORS.green[1], COLORS.green[2], COLORS.green[3], 1)
            self.footer.check:Show()
        else
            self.footer.check:Hide()
        end
        Hub.ApplyHideOthers()
    end

    function menu:Place()
        PlaceMenu()
    end

    if UISpecialFrames then
        local found = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "GokoxHubMenu" then
                found = true
                break
            end
        end
        if not found then
            table.insert(UISpecialFrames, "GokoxHubMenu")
        end
    end

    Hub.menu = menu
    return menu
end

function Hub.ToggleMenu()
    Hub.InitDB()
    CreateMenu()
    if menu:IsShown() then
        menu:Hide()
        return false
    end
    menu:Refresh()
    menu:Place()
    menu:Show()
    return true
end

function Hub.ShowMenu()
    CreateMenu()
    if not menu:IsShown() then
        Hub.ToggleMenu()
    else
        menu:Refresh()
        menu:Place()
    end
end

function Hub.HideMenu()
    if menu then menu:Hide() end
end

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function HandleSlash(msg)
    Hub.InitDB()
    msg = string.lower(Trim(msg or ""))
    if msg == "minimap" then
        Hub.ToggleMinimap()
    elseif msg == "reset" then
        Hub.ResetPosition()
    elseif msg == "help" then
        Print("GokoxHub commands:")
        Print("  /ghub          - toggle addon folder")
        Print("  /ghub minimap  - show or hide the minimap button")
        Print("  /ghub reset    - reset minimap position")
    else
        Hub.ToggleMenu()
    end
end

SLASH_GOKOXHUB1 = "/ghub"
SLASH_GOKOXHUB2 = "/gokoxhub"
SlashCmdList = SlashCmdList or {}
SlashCmdList["GOKOXHUB"] = HandleSlash

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("PLAYER_ENTERING_WORLD")

loader:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            Hub.InitDB()
            CreateMinimapButton()
            CreateMenu()
            Hub.ApplyHideOthers()
        elseif GokoxHubDB and GokoxHubDB.hideOthers then
            Hub.ApplyHideOthers()
        end
    elseif event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        Hub.InitDB()
        if not minimapBtn then
            CreateMinimapButton()
        end
        Hub.ApplyMinimapButton()
        Hub.ApplyHideOthers()
    end
end)

Hub.loader = loader
