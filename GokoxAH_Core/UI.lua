--[[
  Gokox AH window  –  dark-slate Excel-style frame, tabs, scan progress.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local VERSION = AH.VERSION or "3.10.0"
local DEFAULT_W, DEFAULT_H = 980, 620
local MIN_W, MIN_H = 820, 480
local MAX_W, MAX_H = 1280, 860

local mainFrame
local currentTab = "sell"

---------------------------------------------------------------------------
-- Shared widgets (Loot History slate style)
---------------------------------------------------------------------------
function AH.Paint(frame, r, g, b, a, br, bgc, bb, ba)
    if not frame then return end
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        frame:SetBackdropColor(r, g, b, a or 0.95)
        frame:SetBackdropBorderColor(br or 0.22, bgc or 0.25, bb or 0.32, ba or 0.95)
    else
        local tex = frame.bgTex or frame:CreateTexture(nil, "BACKGROUND")
        tex:SetAllPoints()
        tex:SetTexture(r, g, b, a or 0.95)
        frame.bgTex = tex
    end
end

function AH.MakeButton(parent, text, width)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 72, 22)
    AH.Paint(b, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText(text)
    b.label = fs
    b:SetScript("OnEnter", function(self)
        AH.Paint(self, 0.12, 0.14, 0.19, 0.98, 0.32, 0.55, 0.50, 0.95)
    end)
    b:SetScript("OnLeave", function(self)
        AH.Paint(self, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
    end)
    return b
end

function AH.MakeEdit(parent, width)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(width or 120, 20)
    e:SetAutoFocus(false)
    e:SetFontObject(GameFontHighlightSmall)
    e:SetTextInsets(6, 6, 0, 0)
    AH.Paint(e, 0.07, 0.08, 0.11, 0.96, 0.22, 0.25, 0.32, 0.95)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return e
end

function AH.MakeHeader(parent, labels, xs)
    local header = CreateFrame("Frame", nil, parent)
    header:SetHeight(20)
    header:SetPoint("TOPLEFT", 0, 0)
    header:SetPoint("TOPRIGHT", 0, 0)
    AH.Paint(header, 0.11, 0.12, 0.16, 0.96, 0.22, 0.25, 0.32, 0.7)
    for i, text in ipairs(labels) do
        local fs = header:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", xs[i] or 8, 0)
        fs:SetText("|cffe0b45a" .. text .. "|r")
        if i < #xs then
            local rail = header:CreateTexture(nil, "ARTWORK")
            rail:SetWidth(1)
            rail:SetPoint("TOP", header, "TOPLEFT", (xs[i + 1] or 0) - 6, 0)
            rail:SetPoint("BOTTOM", header, "BOTTOMLEFT", (xs[i + 1] or 0) - 6, 0)
            rail:SetTexture(0.85, 0.72, 0.38, 0.45)
        end
    end
    return header
end

function AH.LayoutRow(row, layout)
    if not row or not layout then return end
    local xs = layout.row or layout.header or {}
    local widths = layout.widths or {}
    if layout.hideIcon then
        if row.icon then row.icon:Hide() end
        if row.iconBorder then row.iconBorder:Hide() end
    else
        if row.icon then row.icon:Show() end
        if row.iconBorder then row.iconBorder:Show() end
    end
    for i = 1, 7 do
        local fs = row.cols[i]
        if fs then
            fs:ClearAllPoints()
            if xs[i] then
                fs:SetPoint("LEFT", xs[i], 0)
                fs:SetWidth(widths[i] or 90)
                fs:Show()
            else
                fs:SetText("")
                fs:Hide()
            end
        end
    end
    row.layout = layout
end

function AH.MakeRow(parent, height, layout)
    local row = CreateFrame("Button", nil, parent)
    row:SetHeight(height or 22)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local shade = row:CreateTexture(nil, "BACKGROUND")
    shade:SetAllPoints()
    row.shade = shade
    local hover = row:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetTexture(0.22, 0.55, 0.48, 0.16)
    local border = row:CreateTexture(nil, "ARTWORK")
    border:SetSize(18, 18)
    border:SetPoint("LEFT", 4, 0)
    border:SetTexture(0, 0, 0, 0.95)
    row.iconBorder = border
    local icon = row:CreateTexture(nil, "OVERLAY")
    icon:SetSize(16, 16)
    icon:SetPoint("CENTER", border, "CENTER", 0, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.icon = icon
    row.cols = {}
    for i = 1, 7 do
        local fs = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetPoint("LEFT", 8, 0)
        fs:SetJustifyH("LEFT")
        fs:SetWidth(90)
        row.cols[i] = fs
    end
    if layout then
        AH.LayoutRow(row, layout)
    end
    return row
end

function AH.PaintRow(row, index, selected)
    if not row or not row.shade then return end
    if selected then
        row.shade:SetTexture(0.16, 0.28, 0.26, 0.55)
    elseif index % 2 == 0 then
        row.shade:SetTexture(0.12, 0.13, 0.17, 0.45)
    else
        row.shade:SetTexture(0.07, 0.08, 0.11, 0.28)
    end
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local TABS = {
    { key = "buy", label = "Buy", prefix = "BuyTab" },
    { key = "sell", label = "Sell", prefix = "SellTab" },
    { key = "postall", label = "Post All", prefix = "PostAllTab" },
    { key = "mine", label = "My Auctions", prefix = "MyAuctionsTab" },
    { key = "flips", label = "Flips", prefix = "FlipsTab" },
    { key = "craft", label = "Craft Profit", prefix = "CraftTab" },
}

local missingTabHintShown = false

local function TabCallback(tab, action)
    local fn = AH[tab.prefix .. "_" .. action]
    if type(fn) == "function" then return fn end
    return nil
end

function AH.CreateAvailableTabs(content, buttons)
    local skipped = {}
    for _, tab in ipairs(TABS) do
        local create = TabCallback(tab, "Create")
        local ok = false
        if create then
            local success, err = pcall(create, content)
            ok = success
            if not success then
                AH.Print("Could not create the " .. tab.label .. " tab: " .. tostring(err))
                local frame = AH.ui and AH.ui[tab.key]
                if frame and frame.pane and frame.pane.Hide then frame.pane:Hide() end
                if AH.ui then AH.ui[tab.key] = nil end
            end
        else
            if not missingTabHintShown then
                missingTabHintShown = true
                if DEFAULT_CHAT_FRAME then
                    DEFAULT_CHAT_FRAME:AddMessage("GokoxAH: restart WoW fully to load new files")
                elseif AH.Print then
                    AH.Print("GokoxAH: restart WoW fully to load new files")
                end
            end
        end
        if not ok then skipped[tab.key] = true end
    end
    AH.skippedTabs = skipped
    if buttons then
        local x = 10
        for _, tab in ipairs(TABS) do
            local btn = buttons[tab.key]
            if btn then
                if skipped[tab.key] then
                    btn:Hide()
                else
                    btn:ClearAllPoints()
                    btn:SetPoint("TOPLEFT", x, -68)
                    x = x + 98
                end
            end
        end
    end
    return skipped
end

local function TabAvailable(key)
    for _, tab in ipairs(TABS) do
        if tab.key == key then
            if AH.skippedTabs and AH.skippedTabs[key] then return false end
            return TabCallback(tab, "Show") ~= nil and TabCallback(tab, "Create") ~= nil
        end
    end
    return false
end

local function SavePos()
    if not mainFrame then return end
    AH.InitDB()
    local point, _, relPoint, x, y = mainFrame:GetPoint(1)
    if point and relPoint then
        GokoxAHDB.pos = { point = point, relPoint = relPoint, x = x or 0, y = y or 0 }
    end
    GokoxAHDB.options.width = mainFrame:GetWidth()
    GokoxAHDB.options.height = mainFrame:GetHeight()
end

local function RestorePos()
    if not mainFrame then return end
    AH.InitDB()
    local opt = GokoxAHDB.options
    local w = tonumber(opt.width) or DEFAULT_W
    local h = tonumber(opt.height) or DEFAULT_H
    if w < MIN_W then w = MIN_W end
    if h < MIN_H then h = MIN_H end
    mainFrame:SetSize(w, h)
    mainFrame:ClearAllPoints()
    local pos = GokoxAHDB.pos
    if pos and pos.point and pos.relPoint then
        mainFrame:SetPoint(pos.point, UIParent, pos.relPoint, pos.x or 0, pos.y or 0)
    else
        mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
    end
end

function AH.ShowTab(key)
    currentTab = key or currentTab
    for _, tab in ipairs(TABS) do
        local hide = TabCallback(tab, "Hide")
        if hide and not (AH.skippedTabs and AH.skippedTabs[tab.key]) then
            hide()
        end
    end
    if not TabAvailable(currentTab) then
        if TabAvailable("sell") then
            currentTab = "sell"
        else
            for _, tab in ipairs(TABS) do
                if TabAvailable(tab.key) then
                    currentTab = tab.key
                    break
                end
            end
        end
    end
    for _, tab in ipairs(TABS) do
        if tab.key == currentTab and TabAvailable(tab.key) then
            TabCallback(tab, "Show")()
        end
    end
    if mainFrame and mainFrame.tabButtons then
        for _, tab in ipairs(TABS) do
            local btn = mainFrame.tabButtons[tab.key]
            if btn then
                if tab.key == currentTab then
                    AH.Paint(btn, 0.10, 0.22, 0.20, 0.98, 0.28, 0.72, 0.58, 0.95)
                else
                    AH.Paint(btn, 0.09, 0.11, 0.15, 0.96, 0.22, 0.25, 0.32, 0.95)
                end
            end
        end
    end
end

function AH.OnScanProgress(pct, text, state)
    if not mainFrame then return end
    pct = tonumber(pct) or 0
    if pct < 0 then pct = 0 end
    if pct > 1 then pct = 1 end
    local bar = mainFrame.progress
    if bar and bar.fill then
        local w = (bar:GetWidth() or 200) - 2
        bar.fill:SetWidth(math.max(1, w * pct))
    end
    if mainFrame.status then
        mainFrame.status:SetText(text or "")
    end
    if mainFrame.stopBtn then
        if state and state.running then mainFrame.stopBtn:Show() else mainFrame.stopBtn:Hide() end
    end
end

function AH.OnScanComplete(ok, err)
    if mainFrame and mainFrame.status then
        if ok then
            mainFrame.status:SetText("Scan complete")
        else
            mainFrame.status:SetText("Scan stopped (" .. tostring(err or "error") .. ")")
        end
    end
    if mainFrame and mainFrame.stopBtn then mainFrame.stopBtn:Hide() end
    if currentTab == "sell" and AH.SellTab_Refresh then AH.SellTab_Refresh() end
    if currentTab == "buy" and AH.BuyTab_Refresh then AH.BuyTab_Refresh() end
    if currentTab == "postall" and AH.PostAllTab_Refresh then AH.PostAllTab_Refresh() end
    if currentTab == "mine" and AH.MyAuctionsTab_Refresh then AH.MyAuctionsTab_Refresh() end
    if currentTab == "flips" and AH.FlipsTab_Refresh then AH.FlipsTab_Refresh() end
    if currentTab == "craft" and AH.CraftTab_Refresh then AH.CraftTab_Refresh() end
end

local function CreateMainFrame()
    if mainFrame then return mainFrame end
    AH.InitDB()

    mainFrame = CreateFrame("Frame", "GokoxAHFrame", UIParent)
    mainFrame:SetSize(DEFAULT_W, DEFAULT_H)
    mainFrame:SetFrameStrata("DIALOG")
    mainFrame:SetToplevel(true)
    mainFrame:EnableMouse(true)
    mainFrame:SetMovable(true)
    mainFrame:SetResizable(true)
    mainFrame:SetMinResize(MIN_W, MIN_H)
    mainFrame:SetMaxResize(MAX_W, MAX_H)
    mainFrame:SetClampedToScreen(true)
    mainFrame:Hide()
    AH.Paint(mainFrame, 0.04, 0.05, 0.08, 0.92, 0.28, 0.32, 0.42, 1)

    local header = CreateFrame("Frame", nil, mainFrame)
    header:SetPoint("TOPLEFT", 1, -1)
    header:SetPoint("TOPRIGHT", -1, -1)
    header:SetHeight(28)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() mainFrame:StartMoving() end)
    header:SetScript("OnDragStop", function()
        mainFrame:StopMovingOrSizing()
        SavePos()
    end)
    AH.Paint(header, 0.07, 0.08, 0.12, 1, 0.07, 0.08, 0.12, 1)

    local title = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("LEFT", 10, 0)
    title:SetText("|cff00ccffGokox|r AH v" .. VERSION)
    title:SetTextColor(0.78, 0.86, 1.0)

    local ver = header:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    ver:SetPoint("LEFT", title, "RIGHT", 8, 0)
    ver:SetText("")

    local close = AH.MakeButton(header, "x", 22)
    close:SetPoint("RIGHT", -6, 0)
    close:SetScript("OnClick", function() mainFrame:Hide() end)

    local scanBtn = AH.MakeButton(header, "Full Scan Ready", 130)
    scanBtn:SetPoint("RIGHT", close, "LEFT", -6, 0)
    scanBtn:SetScript("OnClick", function()
        AH.StartFullScan()
    end)
    mainFrame.scanBtn = scanBtn
    local stopBtn = AH.MakeButton(header, "Stop", 52)
    stopBtn:SetPoint("RIGHT", scanBtn, "LEFT", -6, 0)
    stopBtn:SetScript("OnClick", function()
        if AH.StopScan then AH.StopScan() end
    end)
    stopBtn:Hide()
    mainFrame.stopBtn = stopBtn

    local progress = CreateFrame("Frame", nil, mainFrame)
    progress:SetPoint("TOPLEFT", 10, -36)
    progress:SetPoint("TOPRIGHT", -10, -36)
    progress:SetHeight(10)
    AH.Paint(progress, 0.08, 0.09, 0.12, 0.95, 0.22, 0.25, 0.32, 0.8)
    local fill = progress:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    fill:SetTexture(0.28, 0.72, 0.58, 0.9)
    progress.fill = fill
    mainFrame.progress = progress

    local status = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    status:SetPoint("TOPLEFT", 12, -50)
    status:SetText("Open the Auction House to scan live prices. Cached prices stay browsable.")
    mainFrame.status = status

    mainFrame.tabButtons = {}
    local x = 10
    for _, tab in ipairs(TABS) do
        local btn = AH.MakeButton(mainFrame, tab.label, 92)
        btn:SetHeight(25)
        btn:SetPoint("TOPLEFT", x, -68)
        btn:SetScript("OnClick", function()
            AH.ShowTab(tab.key)
        end)
        mainFrame.tabButtons[tab.key] = btn
        x = x + 98
    end

    local content = CreateFrame("Frame", nil, mainFrame)
    content:SetPoint("TOPLEFT", 10, -96)
    content:SetPoint("BOTTOMRIGHT", -10, 28)
    mainFrame.content = content

    AH.ui = AH.ui or {}
    AH.CreateAvailableTabs(content, mainFrame.tabButtons)

    local footer = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    footer:SetPoint("BOTTOMLEFT", 12, 10)
    footer:SetText("/gah   ·   Scan at the Auction House   ·   Buy: use Buy button; Shift-click a row for quantity")

    local grip = CreateFrame("Button", nil, mainFrame)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function() mainFrame:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        mainFrame:StopMovingOrSizing()
        SavePos()
    end)

    if UISpecialFrames then
        local found = false
        for i = 1, #UISpecialFrames do
            if UISpecialFrames[i] == "GokoxAHFrame" then found = true; break end
        end
        if not found then table.insert(UISpecialFrames, "GokoxAHFrame") end
    end

    mainFrame:SetScript("OnHide", function()
        SavePos()
    end)
    mainFrame:SetScript("OnUpdate", function(self, elapsed)
        self._coolAcc = (self._coolAcc or 0) + (elapsed or 0)
        if self._coolAcc < 0.5 then return end
        self._coolAcc = 0
        AH.RefreshGetAllButton()
    end)

    RestorePos()
    AH.frame = mainFrame
    return mainFrame
end

function AH.IsUIShown()
    return mainFrame and mainFrame:IsShown() and true or false
end

function AH.RaiseAboveAuctionFrame()
    if not mainFrame then return end
    mainFrame:SetFrameStrata("DIALOG")
    local level = 20
    if AuctionFrame and AuctionFrame.GetFrameLevel then
        level = (AuctionFrame:GetFrameLevel() or 1) + 20
    end
    mainFrame:SetFrameLevel(level)
    if mainFrame.Raise then
        mainFrame:Raise()
    end
    if AuctionFrame and AuctionFrame:IsShown() and (not GokoxAHDB or not GokoxAHDB.pos) then
        mainFrame:ClearAllPoints()
        mainFrame:SetPoint("TOPLEFT", AuctionFrame, "TOPRIGHT", 8, 0)
    end
end

function AH.RefreshGetAllButton()
    if not mainFrame or not mainFrame.scanBtn then return end
    local realm = AH.GetRealmDB and AH.GetRealmDB()
    local canAll = false
    if CanSendAuctionQuery then
        local _, all = CanSendAuctionQuery()
        canAll = all and true or false
    end
    local left = 0
    if AH.GetAllCooldownLeft then
        left = AH.GetAllCooldownLeft(realm and realm.lastGetAll, AH.Now and AH.Now() or 0, canAll)
    end
    local label = AH.FormatGetAllStatus and AH.FormatGetAllStatus(left) or "Full Scan"
    if not canAll then
        -- Paged full scan does not need getAll, so keep the button usable on Warmane.
        label = "Full Scan"
    end
    if mainFrame.scanBtn.label then
        mainFrame.scanBtn.label:SetText(label)
    end
end

function AH.ShowUI()
    CreateMainFrame()
    RestorePos()
    mainFrame:Show()
    AH.ShowTab(currentTab)
    if AuctionFrame and AuctionFrame.IsShown and AuctionFrame:IsShown() then
        AH.RaiseAboveAuctionFrame()
    end
end

function AH.HideUI()
    if mainFrame then mainFrame:Hide() end
end

function AH.ToggleUI()
    CreateMainFrame()
    if mainFrame:IsShown() then
        mainFrame:Hide()
        return false
    end
    AH.ShowUI()
    return true
end

function AH.HandleSlash(msg)
    msg = AH.Trim(msg or "")
    local lower = string.lower(msg)
    if lower == "posted" and AH.PrintPostedSummary then
        AH.PrintPostedSummary()
        return
    end
    if lower == "craft" then
        currentTab = "craft"
        AH.ShowUI()
        return
    end
    if lower == "" then
        AH.ToggleUI()
        return
    end
    AH.ToggleUI()
end

function AH.OnAuctionHouseShow()
    if mainFrame and mainFrame.status then
        mainFrame.status:SetText("Auction House open. Full Scan is ready.")
    end
    if mainFrame and mainFrame:IsShown() then
        AH.RaiseAboveAuctionFrame()
    end
end

function AH.OnAuctionHouseClosed()
    if mainFrame and mainFrame.status then
        mainFrame.status:SetText("Auction House closed. Cached prices stay browsable.")
    end
end

function AH.OnCoreLoaded()
    AH.InitDB()
end

local events = CreateFrame("Frame")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:SetScript("OnEvent", function(_, event)
    if event == "AUCTION_HOUSE_CLOSED" then
        AH.OnAuctionHouseClosed()
    end
end)

AH.OnCoreLoaded()
