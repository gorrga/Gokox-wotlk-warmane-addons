--[[
  Gokox AH Invest tab  –  dips, vendor flips, biggest changes, price log.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local view = "dips" -- dips | vendor | changes | log | resets
local changeMode = "all" -- drops | spikes | all
local resetBudget = 0 -- 0 = all, else copper cap
local rows = {}
local current = {}
local clearArmed = false

local function Threshold()
    AH.InitDB()
    return tonumber(GokoxAHDB.options.dipThreshold) or 20
end

local function FormatStamp(stamp)
    stamp = tonumber(stamp) or 0
    if stamp <= 0 then return "—" end
    if date then
        return date("%m/%d %H:%M", stamp)
    end
    return tostring(stamp)
end

local function JumpToBuy(entry)
    if not entry then return end
    local name = entry.name
    local id = entry.id or tonumber(entry.itemKey)
    if (not name or name == "") and id and GetItemInfo then
        name = GetItemInfo(id)
    end
    if AH.ShowTab then AH.ShowTab("buy") end
    if name then
        AH.BuyTab_Prefill(name)
    end
end

local function ActiveLayout()
    if view == "changes" then return AH.COL.investChanges end
    if view == "log" then return AH.COL.investLog end
    if view == "resets" then return AH.COL.investResets end
    return AH.COL.invest
end

local function ShowHeader()
    local ui = AH.ui and AH.ui.invest
    if not ui or not ui.headers then return end
    for key, header in pairs(ui.headers) do
        if key == view or (view == "dips" or view == "vendor") and key == "invest" then
            header:Show()
        else
            header:Hide()
        end
    end
    if view == "dips" or view == "vendor" then
        if ui.headers.invest then ui.headers.invest:Show() end
        if ui.headers.changes then ui.headers.changes:Hide() end
        if ui.headers.log then ui.headers.log:Hide() end
        if ui.headers.resets then ui.headers.resets:Hide() end
    elseif view == "resets" then
        if ui.headers.invest then ui.headers.invest:Hide() end
        if ui.headers.changes then ui.headers.changes:Hide() end
        if ui.headers.log then ui.headers.log:Hide() end
        if ui.headers.resets then ui.headers.resets:Show() end
    end
end

function AH.InvestTab_Refresh()
    local ui = AH.ui and AH.ui.invest
    if not ui then return end
    local realm = AH.GetRealmDB()
    local found = AH.DetectInvestOpportunities(realm.items, { dipThreshold = Threshold() })
    if view == "vendor" then
        current = found.vendorFlips
    elseif view == "changes" then
        current = AH.RankBiggestChanges(realm.items, changeMode)
    elseif view == "log" then
        current = AH.ChangeLogNewestFirst(realm.changeLog)
    elseif view == "resets" then
        current = AH.CollectResets(realm.depth, realm.items, resetBudget > 0 and resetBudget or nil)
    else
        current = found.dips
    end
    if ui.pills then
        for key, pill in pairs(ui.pills) do
            if key == view then
                AH.Paint(pill, 0.10, 0.22, 0.20, 0.98, 0.28, 0.72, 0.58, 0.95)
            else
                AH.Paint(pill, 0.09, 0.11, 0.15, 0.95, 0.22, 0.25, 0.32, 0.95)
            end
        end
    end
    if ui.budgetPills then
        for key, pill in pairs(ui.budgetPills) do
            if view == "resets" then pill:Show() else pill:Hide() end
            local active = (key == "all" and resetBudget == 0)
                or (key == "100" and resetBudget == 1000000)
                or (key == "500" and resetBudget == 5000000)
            if active then
                AH.Paint(pill, 0.10, 0.22, 0.20, 0.98, 0.28, 0.72, 0.58, 0.95)
            else
                AH.Paint(pill, 0.09, 0.11, 0.15, 0.95, 0.22, 0.25, 0.32, 0.95)
            end
        end
    end
    if ui.changePills then
        for key, pill in pairs(ui.changePills) do
            if view == "changes" then pill:Show() else pill:Hide() end
            if key == changeMode then
                AH.Paint(pill, 0.10, 0.22, 0.20, 0.98, 0.28, 0.72, 0.58, 0.95)
            else
                AH.Paint(pill, 0.09, 0.11, 0.15, 0.95, 0.22, 0.25, 0.32, 0.95)
            end
        end
    end
    if ui.clearBtn then
        if view == "log" then ui.clearBtn:Show() else ui.clearBtn:Hide() end
        if not clearArmed and ui.clearBtn.label then
            ui.clearBtn.label:SetText("Clear Log")
        end
    end
    if ui.thresh then
        if view == "dips" then
            ui.thresh:SetText("Dip threshold  " .. tostring(Threshold()) .. "%")
            ui.thresh:Show()
        else
            ui.thresh:SetText("")
        end
    end
    if ui.minus then if view == "dips" then ui.minus:Show() else ui.minus:Hide() end end
    if ui.plus then if view == "dips" then ui.plus:Show() else ui.plus:Hide() end end
    if ui.vendorScanBtn then
        if view == "vendor" then ui.vendorScanBtn:Show() else ui.vendorScanBtn:Hide() end
    end
    if ui.vendorScanStatus then
        if view == "vendor" then
            ui.vendorScanStatus:Show()
            if AH.IsScanning and AH.IsScanning() and AH.ScanProgress then
                local scan = AH.ScanProgress()
                if scan and scan.mode == "category" then
                    ui.vendorScanStatus:SetText(scan.label or "Vendor scan")
                end
            elseif ui.vendorScanStatus:GetText() == "" then
                ui.vendorScanStatus:SetText("|cff8b93a3Scans vendor-item categories only. Weapons and Armor are skipped.|r")
            end
        else
            ui.vendorScanStatus:Hide()
        end
    end

    ShowHeader()
    local layout = ActiveLayout()
    local parent = ui.child
    local rowH = 22
    for i, entry in ipairs(current) do
        local row = rows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, layout)
            rows[i] = row
        end
        AH.LayoutRow(row, layout)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        local id = entry.id or tonumber(entry.itemKey)
        if not layout.hideIcon then
            local tex = "Interface\\Icons\\INV_Misc_QuestionMark"
            if id and GetItemIcon then
                tex = GetItemIcon(id) or tex
            end
            row.icon:SetTexture(tex)
            row.icon:Show()
        end
        if view == "log" then
            row.cols[1]:SetText(FormatStamp(entry.time))
            row.cols[2]:SetText(entry.name or ("item:" .. tostring(entry.itemKey or "?")))
            row.cols[3]:SetText(AH.FormatMoney(entry.oldPrice or 0))
            row.cols[4]:SetText(AH.FormatMoney(entry.newPrice or 0))
            row.cols[5]:SetText(AH.FormatDelta(entry.deltaPct, false))
        elseif view == "changes" then
            row.cols[1]:SetText(entry.name or ("item:" .. tostring(id or "?")))
            row.cols[2]:SetText(AH.FormatMoney(entry.oldPrice or entry.prevMin or 0))
            row.cols[3]:SetText(AH.FormatMoney(entry.newPrice or entry.currentMin or 0))
            row.cols[4]:SetText(AH.FormatDelta(entry.deltaPct, false))
            row.cols[5]:SetText(FormatStamp(entry.time))
        elseif view == "resets" then
            row.cols[1]:SetText(entry.name or ("item:" .. tostring(id or "?")))
            row.cols[2]:SetText(tostring(entry.unitsToBuy or 0))
            row.cols[3]:SetText(AH.FormatMoney(entry.totalCost or 0))
            row.cols[4]:SetText(AH.FormatMoney(entry.newFloor or 0))
            local profit = entry.netProfit or 0
            local color = profit >= 0 and "|cff3ddc6a" or "|cffff5555"
            row.cols[5]:SetText(string.format("%s%s|r (%.0f%%)", color, AH.FormatMoney(math.abs(profit)), entry.roiPct or 0))
        else
            row.cols[1]:SetText(entry.name or ("item:" .. tostring(id or "?")))
            row.cols[2]:SetText(AH.FormatMoney(entry.currentMin or 0))
            if view == "vendor" then
                row.cols[3]:SetText(AH.FormatMoney(entry.vendorPrice or 0))
                row.cols[4]:SetText("|cff3ddc6a" .. AH.FormatMoney(entry.profit or 0) .. "|r")
                row.cols[5]:SetText(AH.FormatDelta(entry.deltaPct, entry.deltaPct == nil))
            else
                row.cols[3]:SetText(entry.avgPrice and AH.FormatMoney(entry.avgPrice) or "|cff8b93a3—|r")
                row.cols[4]:SetText(AH.FormatDelta(entry.deltaPct, entry.deltaPct == nil))
                row.cols[5]:SetText(entry.reason == "avg" and "below avg" or "scan drop")
            end
        end
        row.entry = entry
        row:SetScript("OnClick", function(self)
            JumpToBuy(self.entry)
        end)
        row:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                local tipId = self.entry and (self.entry.id or tonumber(self.entry.itemKey))
                if tipId then
                    GameTooltip:SetHyperlink("item:" .. tipId)
                else
                    GameTooltip:AddLine(self.entry and self.entry.name or "")
                end
                GameTooltip:AddLine("Click to open Buy and snipe", 0.6, 0.8, 0.7)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #current + 1, #rows do rows[i]:Hide() end
    parent:SetHeight(math.max(#current * rowH, 1))
    if ui.empty then
        if #current == 0 then
            ui.empty:Show()
            if view == "log" then
                ui.empty:SetText("|cff8b93a3No price changes recorded yet. Scan the AH to start the log.|r")
            elseif view == "changes" then
                ui.empty:SetText("|cff8b93a3No price changes from the last scan yet.|r")
            elseif view == "resets" then
                ui.empty:SetText("|cff8b93a3No affordable resets in the last depth snapshot.|r")
            elseif view == "vendor" then
                ui.empty:SetText("|cff8b93a3Click Scan Vendor Flips to scan vendor-item categories. Weapons and Armor are skipped.|r")
            else
                ui.empty:SetText("|cff8b93a3Run a full scan to surface dips and vendor flips.|r")
            end
        else
            ui.empty:Hide()
        end
    end
end

function AH.InvestTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local pills = {}
    local function Pill(key, text, x, w)
        local b = AH.MakeButton(pane, text, w or 120)
        b:SetPoint("TOPLEFT", x, 0)
        b:SetScript("OnClick", function()
            view = key
            clearArmed = false
            AH.InvestTab_Refresh()
        end)
        pills[key] = b
        return b
    end
    Pill("dips", "Dips (< Avg)", 0, 100)
    Pill("vendor", "Vendor Flips", 106, 100)
    Pill("changes", "Biggest Changes", 212, 120)
    Pill("log", "Price Log", 338, 84)
    Pill("resets", "Resets", 428, 72)

    local minus = AH.MakeButton(pane, "-", 22)
    minus:SetPoint("TOPLEFT", 510, 0)
    minus:SetScript("OnClick", function()
        AH.InitDB()
        local t = Threshold() - 5
        if t < 5 then t = 5 end
        GokoxAHDB.options.dipThreshold = t
        AH.InvestTab_Refresh()
    end)
    local plus = AH.MakeButton(pane, "+", 22)
    plus:SetPoint("LEFT", minus, "RIGHT", 4, 0)
    plus:SetScript("OnClick", function()
        AH.InitDB()
        local t = Threshold() + 5
        if t > 80 then t = 80 end
        GokoxAHDB.options.dipThreshold = t
        AH.InvestTab_Refresh()
    end)
    local thresh = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    thresh:SetPoint("LEFT", plus, "RIGHT", 8, 0)

    local changePills = {}
    local function ChangePill(key, text, x)
        local b = AH.MakeButton(pane, text, 110)
        b:SetPoint("TOPLEFT", x, -26)
        b:SetScript("OnClick", function()
            changeMode = key
            AH.InvestTab_Refresh()
        end)
        changePills[key] = b
        return b
    end
    ChangePill("drops", "Biggest Drops", 0)
    ChangePill("spikes", "Biggest Spikes", 116)
    ChangePill("all", "All Moves", 232)

    local budgetPills = {}
    local function BudgetPill(key, text, x, copper)
        local b = AH.MakeButton(pane, text, 80)
        b:SetPoint("TOPLEFT", x, -26)
        b:SetScript("OnClick", function()
            resetBudget = copper
            AH.InvestTab_Refresh()
        end)
        budgetPills[key] = b
        return b
    end
    BudgetPill("all", "All", 0, 0)
    BudgetPill("100", "<= 100g", 86, 1000000)
    BudgetPill("500", "<= 500g", 172, 5000000)
    budgetPills.all:Hide()
    budgetPills["100"]:Hide()
    budgetPills["500"]:Hide()

    local vendorScanBtn = AH.MakeButton(pane, "Scan Vendor Flips", 140)
    vendorScanBtn:SetPoint("TOPLEFT", 0, -26)
    vendorScanBtn:SetScript("OnClick", function()
        if AH.IsScanning and AH.IsScanning() then
            AH.Print("A scan is already running. Stop it first.")
            return
        end
        if not AH.IsAuctionHouseOpen or not AH.IsAuctionHouseOpen() then
            AH.Print("Open the Auction House to scan vendor flips.")
            return
        end
        local indices = AH.VendorFlipClassIndices and AH.VendorFlipClassIndices() or {}
        local started = AH.StartCategoryScan and AH.StartCategoryScan(indices, function(ok)
            if ok and AH.InvestTab_Refresh then AH.InvestTab_Refresh() end
        end)
        if started and AH.ui and AH.ui.invest and AH.ui.invest.vendorScanStatus then
            AH.ui.invest.vendorScanStatus:SetText("Vendor scan starting...")
        end
    end)
    vendorScanBtn:Hide()
    local vendorScanStatus = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    vendorScanStatus:SetPoint("LEFT", vendorScanBtn, "RIGHT", 8, 0)
    vendorScanStatus:SetText("")
    vendorScanStatus:Hide()

    local clearBtn = AH.MakeButton(pane, "Clear Log", 100)
    clearBtn:SetPoint("TOPLEFT", 0, -26)
    clearBtn:SetScript("OnClick", function(self)
        if not clearArmed then
            clearArmed = true
            self.label:SetText("Confirm clear")
            return
        end
        AH.ClearChangeLog()
        clearArmed = false
        self.label:SetText("Clear Log")
        AH.Print("Price change log cleared.")
        AH.InvestTab_Refresh()
    end)

    local body = CreateFrame("Frame", nil, pane)
    body:SetPoint("TOPLEFT", 0, -54)
    body:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(body, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

    local headers = {}
    headers.invest = AH.MakeHeader(body, { "Item", "Now", "Ref", "Delta / Profit", "Note" }, AH.COL.invest.header)
    headers.changes = AH.MakeHeader(body, { "Item", "Old Price", "New Price", "Change (%)", "Time" }, AH.COL.investChanges.header)
    headers.log = AH.MakeHeader(body, { "Time", "Item", "Old Price", "New Price", "Change (%)" }, AH.COL.investLog.header)
    headers.resets = AH.MakeHeader(body, { "Item", "Buy Qty", "Reset Cost", "New Floor", "Est. Profit (ROI%)" }, AH.COL.investResets.header)
    headers.changes:Hide()
    headers.log:Hide()
    headers.resets:Hide()

    local scroll = CreateFrame("ScrollFrame", "GokoxAHInvestScroll", body, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(800, 1)
    scroll:SetScrollChild(child)
    local empty = scroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetText("|cff8b93a3Run a full scan to surface dips, vendor flips, and movers.|r")

    AH.ui = AH.ui or {}
    AH.ui.invest = {
        pane = pane,
        child = child,
        pills = pills,
        changePills = changePills,
        budgetPills = budgetPills,
        thresh = thresh,
        empty = empty,
        headers = headers,
        clearBtn = clearBtn,
        vendorScanBtn = vendorScanBtn,
        vendorScanStatus = vendorScanStatus,
        minus = minus,
        plus = plus,
        body = body,
    }
    return pane
end

function AH.InvestTab_Show()
    if AH.ui and AH.ui.invest then
        AH.ui.invest.pane:Show()
        AH.InvestTab_Refresh()
    end
end

function AH.InvestTab_Hide()
    if AH.ui and AH.ui.invest then AH.ui.invest.pane:Hide() end
end
