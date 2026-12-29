--[[
  Gokox Hub  –  WoW 3.3.5a / Warmane
  One draggable minimap folder for Gokox addons.
  Slash: /ghub   /gokoxhub
]]

GokoxHub = GokoxHub or {}
local Hub = GokoxHub

local ADDON_NAME = "GokoxHub"
local VERSION = "1.2.1"
local DEFAULT_ANGLE = 210
local MINIMAP_RADIUS = 80
local DRAG_THRESHOLD = 4
local HUB_ICON = "Interface\\AddOns\\GokoxHub\\GokoxHub.tga"
local BTN_SIZE = 44
local ICON_SIZE = 36
local BORDER_SIZE = 74
local DEFAULT_MENU_W = 268
local DEFAULT_MENU_H = 363
local MIN_MENU_W = 220
local MIN_MENU_H = 230
local MAX_MENU_W = 480
local MAX_MENU_H = 560
local HEADER_H = 28
local FOOTER_H = 28
local MENU_PAD = 8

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
        name = "Auction House",
        addon = "GokoxAH",
        lodCore = "GokoxAH_Core",
        slash = "/gah",
        icon = "Interface\\Icons\\INV_Misc_Coin_01",
        note = "Buy, sell & craft profit",
    },
    {
        name = "Alts",
        addon = "GokoxAlts",
        slash = "/galts",
        icon = "Interface\\Icons\\INV_Misc_Book_09",
        note = "Alt lockouts & inventory",
    },
    {
        name = "Rotation",
        addon = "GokoxRotation",
        slash = "/grot",
        args = "options",
        icon = "Interface\\Icons\\Ability_Warrior_Bloodthirst",
        note = "Rotation settings & coach",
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

local function Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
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
    if db.menuWidth ~= nil then
        db.menuWidth = Clamp(tonumber(db.menuWidth) or DEFAULT_MENU_W, MIN_MENU_W, MAX_MENU_W)
    end
    if db.menuHeight ~= nil then
        db.menuHeight = Clamp(tonumber(db.menuHeight) or DEFAULT_MENU_H, MIN_MENU_H, MAX_MENU_H)
    end
    if type(db.menuPos) == "table" then
        if not db.menuPos.point or not db.menuPos.relPoint then
            db.menuPos = nil
        else
            db.menuPos.x = tonumber(db.menuPos.x) or 0
            db.menuPos.y = tonumber(db.menuPos.y) or 0
        end
    else
        db.menuPos = nil
    end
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
    -- Old clients may return nil or raise for an unknown addon name.
    local ok, name, _, _, enabled, loadable, reason = pcall(GetAddOnInfo, addonName)
    if not ok or not name then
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

-- Hide missing addon folders rather than crowding the menu with them.
-- Disabled or incomplete installs remain grey, retaining the original status cue.
function Hub.IsPresent(entry)
    return entry and Hub.GetAddOnState(entry.addon) ~= "missing"
end

local function InstalledCount()
    local count = 0
    for _, entry in ipairs(Hub.ADDONS) do
        if Hub.IsPresent(entry) then count = count + 1 end
    end
    return count
end

local function HeightForRows(count, rowHeight)
    return HEADER_H + FOOTER_H + 12 + count * rowHeight + math.max(count - 1, 0) * 3
end

local function MinHeight(count)
    return math.max(MIN_MENU_H, HeightForRows(count, 20))
end

local function DefaultHeight(count)
    return math.max(MIN_MENU_H, HeightForRows(count, 26) + 8)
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
    if entry.lodCore and not EnsureLoaded(entry.lodCore) then
        Print("GokoxHub: " .. entry.name .. " core could not be loaded.")
        return false
    end
    local ran = Hub.RunSlash(entry.slash, entry.args or "")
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
    -- A dropdown opened by a minimap button is not itself a minimap icon.
    if string.match(name, "MinimapMenu$") then return false end
    -- Alts keeps its own minimap hover tooltip for cross-character raid lockouts.
    if string.match(name, "^GokoxAlts.*Minimap") then return false end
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
        minimapBtn:SetFrameStrata("HIGH")
        minimapBtn:SetFrameLevel(20)
        minimapBtn:SetAlpha(1)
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
    GokoxHubDB.menuPos = nil
    GokoxHubDB.menuWidth = nil
    GokoxHubDB.menuHeight = nil
    Hub.ApplyMinimapButton()
    if menu then
        menu:SetSize(DEFAULT_MENU_W, DefaultHeight(InstalledCount()))
        if menu.Layout then
            menu:Layout()
        end
        if menu.Place then
            menu:Place()
        end
    end
    Print("GokoxHub: Minimap and window reset.")
end

local function CreateMinimapButton()
    if minimapBtn then return minimapBtn end

    -- Parent to UIParent so Minimap hover/fade logic cannot hide or dim the button.
    minimapBtn = CreateFrame("Button", "GokoxHubMinimapButton", UIParent)
    minimapBtn:SetSize(BTN_SIZE, BTN_SIZE)
    minimapBtn:SetFrameStrata("HIGH")
    minimapBtn:SetFrameLevel(20)
    minimapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimapBtn:EnableMouse(true)

    local icon = minimapBtn:CreateTexture(nil, "BACKGROUND")
    icon:SetTexture(HUB_ICON)
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("CENTER", 0, 0)
    icon:SetTexCoord(0, 1, 0, 1)
    minimapBtn.icon = icon

    local border = minimapBtn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(BORDER_SIZE, BORDER_SIZE)
    border:SetPoint("TOPLEFT", minimapBtn, "TOPLEFT", 0, 0)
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
    local present = Hub.IsPresent(entry)
    local available = present and Hub.IsAvailable(entry)
    row.entry = entry
    row.present = present
    row.available = available
    if not present then
        row:Hide()
        return
    end
    row:Show()
    row.icon:SetTexture(entry.icon)
    row.name:SetText(entry.name)
    row.slash:SetText(entry.slash .. (entry.args and (" " .. entry.args) or ""))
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

local function SaveMenuPos()
    if not menu then return end
    Hub.InitDB()
    local point, _, relPoint, x, y = menu:GetPoint(1)
    if point and relPoint then
        GokoxHubDB.menuPos = {
            point = point,
            relPoint = relPoint,
            x = x or 0,
            y = y or 0,
        }
    end
end

local function SaveMenuSize()
    if not menu then return end
    Hub.InitDB()
    GokoxHubDB.menuWidth = Clamp(menu:GetWidth() or DEFAULT_MENU_W, MIN_MENU_W, MAX_MENU_W)
    GokoxHubDB.menuHeight = Clamp(menu:GetHeight() or DEFAULT_MENU_H, MIN_MENU_H, MAX_MENU_H)
end

local function LayoutMenu()
    if not menu then return end
    local width = menu:GetWidth() or DEFAULT_MENU_W
    local height = menu:GetHeight() or DEFAULT_MENU_H
    width = Clamp(width, MIN_MENU_W, MAX_MENU_W)
    height = Clamp(height, MIN_MENU_H, MAX_MENU_H)

    menu.header:ClearAllPoints()
    menu.header:SetPoint("TOPLEFT", 1, -1)
    menu.header:SetPoint("TOPRIGHT", -1, -1)
    menu.header:SetHeight(HEADER_H)

    menu.footer:ClearAllPoints()
    menu.footer:SetPoint("BOTTOMLEFT", MENU_PAD, 8)
    menu.footer:SetPoint("BOTTOMRIGHT", -MENU_PAD, 8)
    menu.footer:SetHeight(20)

    local visible = {}
    for _, row in ipairs(menu.rows) do
        if row.present then
            visible[#visible + 1] = row
        end
    end
    local n = #visible
    local top = HEADER_H + 6
    local bottom = FOOTER_H + 6
    local avail = height - top - bottom
    local gap = 3
    local rowH = 26
    if n > 0 then
        local packed = n * rowH + (n - 1) * gap
        if avail > packed then
            -- Keep sparse menus compact; don't stretch a handful of rows apart.
            gap = math.min(8, (avail - n * rowH) / math.max(n - 1, 1))
        else
            rowH = math.max(20, math.floor((avail - (n - 1) * gap) / n))
        end
    end

    for i = 1, n do
        local row = visible[i]
        local y = -(top + (i - 1) * (rowH + gap))
        row:ClearAllPoints()
        row:SetHeight(rowH)
        row:SetPoint("TOPLEFT", MENU_PAD, y)
        row:SetPoint("TOPRIGHT", -MENU_PAD, y)
        if row.name and row.slash then
            row.name:ClearAllPoints()
            row.name:SetPoint("LEFT", row.dot, "RIGHT", 6, 0)
            row.name:SetPoint("RIGHT", row.slash, "LEFT", -6, 0)
        end
    end

    if menu.empty then
        if n == 0 then menu.empty:Show() else menu.empty:Hide() end
    end

    if menu.grip then
        menu.grip:ClearAllPoints()
        menu.grip:SetPoint("BOTTOMRIGHT", -2, 2)
    end
end

local function PlaceMenu()
    if not menu then return end
    Hub.InitDB()
    menu:ClearAllPoints()
    local pos = GokoxHubDB.menuPos
    if pos and pos.point and pos.relPoint then
        menu:SetPoint(pos.point, UIParent, pos.relPoint, pos.x or 0, pos.y or 0)
        return
    end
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

    Hub.InitDB()
    local width = GokoxHubDB.menuWidth or DEFAULT_MENU_W
    local count = InstalledCount()
    local height = math.max(GokoxHubDB.menuHeight or DefaultHeight(count), MinHeight(count))

    menu = CreateFrame("Frame", "GokoxHubMenu", UIParent)
    menu:SetSize(width, height)
    menu:SetFrameStrata("DIALOG")
    menu:SetToplevel(true)
    menu:EnableMouse(true)
    menu:SetMovable(true)
    menu:SetResizable(true)
    menu:SetMinResize(MIN_MENU_W, MinHeight(count))
    menu:SetMaxResize(MAX_MENU_W, MAX_MENU_H)
    menu:SetClampedToScreen(true)
    menu:Hide()
    Paint(menu, COLORS.bg, COLORS.border)

    local header = CreateFrame("Frame", "GokoxHubMenuHeader", menu)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(HEADER_H)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function()
        menu:StartMoving()
    end)
    header:SetScript("OnDragStop", function()
        menu:StopMovingOrSizing()
        SaveMenuPos()
    end)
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
        row:SetHeight(26)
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

        local slash = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        slash:SetPoint("RIGHT", -8, 0)
        slash:SetJustifyH("RIGHT")
        row.slash = slash

        local name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        name:SetPoint("LEFT", dot, "RIGHT", 6, 0)
        name:SetPoint("RIGHT", slash, "LEFT", -6, 0)
        name:SetJustifyH("LEFT")
        row.name = name

        row:SetScript("OnEnter", function(self)
            Paint(self, COLORS.hover, COLORS.border)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:AddLine(entry.name)
                GameTooltip:AddLine(entry.note, 0.8, 0.82, 0.88)
                GameTooltip:AddLine(entry.slash .. (entry.args and (" " .. entry.args) or ""), 0.55, 0.70, 0.95)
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

    local empty = menu:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    empty:SetPoint("TOPLEFT", MENU_PAD + 4, -(HEADER_H + 18))
    empty:SetText("No other Gokox addons installed.")
    empty:SetTextColor(COLORS.muted[1], COLORS.muted[2], COLORS.muted[3])
    menu.empty = empty

    local footer = CreateFrame("Button", "GokoxHubHideOthersToggle", menu)
    footer:SetHeight(20)
    footer:SetPoint("BOTTOMLEFT", MENU_PAD, 8)
    footer:SetPoint("BOTTOMRIGHT", -MENU_PAD, 8)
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
    label:SetText("Hide Gokox icons (keep Alts)")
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

    local grip = CreateFrame("Button", "GokoxHubMenuResizeGrip", menu)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel((menu:GetFrameLevel() or 1) + 5)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        menu:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        menu:StopMovingOrSizing()
        SaveMenuSize()
        LayoutMenu()
    end)
    menu.grip = grip

    menu:SetScript("OnSizeChanged", function()
        LayoutMenu()
        if menu:IsShown() then
            SaveMenuSize()
        end
    end)

    function menu:Layout()
        LayoutMenu()
    end

    function menu:Refresh()
        Hub.InitDB()
        local count = 0
        for i, entry in ipairs(Hub.ADDONS) do
            RefreshRow(self.rows[i], entry)
            if self.rows[i].present then count = count + 1 end
        end
        local minH = MinHeight(count)
        self:SetMinResize(MIN_MENU_W, minH)
        if self:GetHeight() < minH then self:SetHeight(minH) end
        LayoutMenu()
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

    LayoutMenu()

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
        Print("  /ghub reset    - reset minimap icon and window")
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
        if not menu then
            CreateMenu()
        end
        Hub.ApplyMinimapButton()
        Hub.ApplyHideOthers()
    end
end)

Hub.loader = loader
