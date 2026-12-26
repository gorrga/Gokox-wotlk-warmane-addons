--[[
  Gokox AH Invest tab  –  dips, vendor flips, biggest movers.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local view = "dips" -- dips | vendor | movers
local rows = {}
local current = {}

local function Threshold()
    AH.InitDB()
    return tonumber(GokoxAHDB.options.dipThreshold) or 20
end

local function JumpToBuy(entry)
    if not entry then return end
    local name = entry.name
    if (not name or name == "") and entry.id and GetItemInfo then
        name = GetItemInfo(entry.id)
    end
    if AH.ShowTab then AH.ShowTab("buy") end
    if name then
        AH.BuyTab_Prefill(name)
    end
end

function AH.InvestTab_Refresh()
    local ui = AH.ui and AH.ui.invest
    if not ui then return end
    local realm = AH.GetRealmDB()
    local found = AH.DetectInvestOpportunities(realm.items, { dipThreshold = Threshold() })
    if view == "vendor" then
        current = found.vendorFlips
    elseif view == "movers" then
        current = found.movers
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
    if ui.thresh then
        ui.thresh:SetText("Dip threshold  " .. tostring(Threshold()) .. "%")
    end
    local parent = ui.child
    local rowH = 22
    for i, entry in ipairs(current) do
        local row = rows[i]
        if not row then
            row = AH.MakeRow(parent, rowH)
            rows[i] = row
        end
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        local tex = "Interface\\Icons\\INV_Misc_QuestionMark"
        if entry.id and GetItemIcon then
            tex = GetItemIcon(entry.id) or tex
        end
        row.icon:SetTexture(tex)
        row.icon:Show()
        row.cols[1]:SetText(entry.name or ("item:" .. tostring(entry.id or "?")))
        row.cols[2]:SetText(AH.FormatMoney(entry.currentMin or 0))
        if view == "vendor" then
            row.cols[3]:SetText(AH.FormatMoney(entry.vendorPrice or 0))
            row.cols[4]:SetText("|cff3ddc6a" .. AH.FormatMoney(entry.profit or 0) .. "|r")
            row.cols[5]:SetText(AH.FormatDelta(entry.deltaPct, entry.deltaPct == nil))
        elseif view == "movers" then
            row.cols[3]:SetText(entry.prevMin and AH.FormatMoney(entry.prevMin) or "|cff8b93a3—|r")
            row.cols[4]:SetText(AH.FormatDelta(entry.deltaPct, false))
            row.cols[5]:SetText(string.format("%.0f%%", entry.absDelta or 0))
        else
            row.cols[3]:SetText(entry.avgPrice and AH.FormatMoney(entry.avgPrice) or "|cff8b93a3—|r")
            row.cols[4]:SetText(AH.FormatDelta(entry.deltaPct, entry.deltaPct == nil))
            row.cols[5]:SetText(entry.reason == "avg" and "below avg" or "scan drop")
        end
        row.entry = entry
        row:SetScript("OnClick", function(self)
            JumpToBuy(self.entry)
        end)
        row:SetScript("OnEnter", function(self)
            if GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if self.entry and self.entry.id then
                    GameTooltip:SetHyperlink("item:" .. self.entry.id)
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
        if #current == 0 then ui.empty:Show() else ui.empty:Hide() end
    end
end

function AH.InvestTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local pills = {}
    local function Pill(key, text, x)
        local b = AH.MakeButton(pane, text, 120)
        b:SetPoint("TOPLEFT", x, 0)
        b:SetScript("OnClick", function()
            view = key
            AH.InvestTab_Refresh()
        end)
        pills[key] = b
        return b
    end
    Pill("dips", "Dips / Undervalued", 0)
    Pill("vendor", "Vendor Flips", 126)
    Pill("movers", "Biggest Movers", 252)

    local minus = AH.MakeButton(pane, "-", 22)
    minus:SetPoint("TOPLEFT", 390, 0)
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

    local body = CreateFrame("Frame", nil, pane)
    body:SetPoint("TOPLEFT", 0, -30)
    body:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(body, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)
    AH.MakeHeader(body, { "Item", "Now", "Ref", "Delta / Profit", "Note" }, { 28, 280, 380, 490, 620 })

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
    AH.ui.invest = { pane = pane, child = child, pills = pills, thresh = thresh, empty = empty }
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
