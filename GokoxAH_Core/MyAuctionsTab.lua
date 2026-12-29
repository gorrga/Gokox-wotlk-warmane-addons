--[[
  Gokox AH v3.1 My Auctions tab  -  your active auctions and whether each is undercut.
  "Check undercuts" scans each distinct item (every page, queue scan with progress/ETA)
  and compares against the lowest unit buyout of auctions not owned by you.
  Read-only by default; clicking a row twice cancels that auction (second click confirms).
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local auctions = {}
local shown = {}
local rows = {}
local lowestOther = {}  -- itemId -> lowest unit buyout by someone else (false = checked, none found)
local checked = {}      -- itemId -> timestamp of last check this session
local checking = false
local armedIndex = nil
local armedAt = 0
local RefreshList

local SORT_KEYS = { "item", "qty", "mine", "lowest", "status", "time" }
local STATUS_ORDER = { Undercut = 1, Lowest = 2, Sold = 3, ["No data"] = 4 }

local function Options()
    AH.InitDB()
    return GokoxAHDB.options
end

local function ViewState()
    local opt = Options()
    if type(opt.myAuctionsView) ~= "table" then opt.myAuctionsView = {} end
    local v = opt.myAuctionsView
    if type(v.sortKey) ~= "string" then v.sortKey = "item" end
    if v.sortDesc == nil then v.sortDesc = false end
    if v.undercutOnly == nil then v.undercutOnly = false end
    return v
end

local function Status(text)
    local ui = AH.ui and AH.ui.mine
    if ui and ui.status then ui.status:SetText(text or "") end
end

local TIME_LEFT = { [1] = "Short (<30m)", [2] = "Medium (30m-2h)", [3] = "Long (2h-12h)", [4] = "Very long (>12h)" }

---------------------------------------------------------------------------
-- Pure helpers (tested)
---------------------------------------------------------------------------
-- Lowest unit buyout among auctions not owned by playerName.
function AH.LowestOtherUnit(list, playerName)
    local me = string.lower(tostring(playerName or ""))
    local best
    for _, a in ipairs(list or {}) do
        local unit = tonumber(a.unit) or 0
        if unit <= 0 and (tonumber(a.buyout) or 0) > 0 and (tonumber(a.count) or 0) > 0 then
            unit = a.buyout / a.count
        end
        local owner = string.lower(tostring(a.owner or ""))
        local mine = me ~= "" and owner == me
        if unit > 0 and (tonumber(a.buyout) or 0) > 0 and not mine then
            if not best or unit < best then best = unit end
        end
    end
    return best
end

-- "Undercut" | "Lowest" | "No data" | "Sold"
function AH.MyAuctionStatus(myUnit, lowest, wasChecked, sold)
    if sold then return "Sold" end
    if not wasChecked then return "No data" end
    myUnit = tonumber(myUnit) or 0
    if myUnit <= 0 then return "No data" end
    if lowest and lowest > 0 and lowest < myUnit then return "Undercut" end
    return "Lowest"
end

function AH.MyAuctionStatusText(status)
    if status == "Undercut" then return "|cffff5555Undercut|r" end
    if status == "Lowest" then return "|cff3ddc6aLowest|r" end
    if status == "Sold" then return "|cffe0b45aSold|r" end
    return "|cff8b93a3No data|r"
end

local function SortValue(e, key)
    if key == "qty" then return tonumber(e.count) or 0 end
    if key == "mine" then return tonumber(e.unit) or 0 end
    if key == "lowest" then return tonumber(e.lowest) or -1 end
    if key == "status" then return STATUS_ORDER[e.status or "No data"] or 9 end
    if key == "time" then return tonumber(e.timeLeft) or 0 end
    return string.lower(e.name or "")
end

function AH.SortMyAuctions(list, key, desc)
    key = key or "item"
    table.sort(list, function(a, b)
        local va, vb = SortValue(a, key), SortValue(b, key)
        if va ~= vb then
            if desc then return va > vb end
            return va < vb
        end
        local na, nb = string.lower(a.name or ""), string.lower(b.name or "")
        if na ~= nb then return na < nb end
        return (tonumber(a.index) or 0) < (tonumber(b.index) or 0)
    end)
    return list
end

function AH.FilterMyAuctions(list, undercutOnly)
    local out = {}
    for _, e in ipairs(list or {}) do
        if not undercutOnly or e.status == "Undercut" then out[#out + 1] = e end
    end
    return out
end

---------------------------------------------------------------------------
-- Reading owned auctions
---------------------------------------------------------------------------
local function ReadOwned()
    auctions = {}
    if not GetNumAuctionItems or not AH.IsAuctionHouseOpen or not AH.IsAuctionHouseOpen() then return end
    local n = GetNumAuctionItems("owner") or 0
    local player = AH.PlayerName and AH.PlayerName() or ""
    for i = 1, n do
        local info = AH.ReadAuctionItemInfo("owner", i) or {}
        local link = GetAuctionItemLink and GetAuctionItemLink("owner", i)
        local itemId = (link and AH.ItemIdFromLink(link)) or info.itemId
        local count = tonumber(info.count) or 0
        local buyout = tonumber(info.buyout) or 0
        local unit = (count > 0 and buyout > 0) and math.floor(buyout / count + 0.5) or 0
        local tl = GetAuctionItemTimeLeft and GetAuctionItemTimeLeft("owner", i) or 0
        local e = {
            index = i,
            name = info.name,
            link = link,
            texture = info.texture,
            itemId = itemId,
            count = count,
            buyout = buyout,
            minBid = tonumber(info.minBid) or 0,
            unit = unit,
            timeLeft = tonumber(tl) or 0,
            sold = info.saleStatus == 1,
        }
        if itemId and checked[itemId] then
            local lo = lowestOther[itemId]
            e.lowest = lo or nil
            e.checkedAt = checked[itemId]
            e.status = AH.MyAuctionStatus(unit, lo or nil, true, e.sold)
        else
            e.status = AH.MyAuctionStatus(unit, nil, false, e.sold)
        end
        auctions[#auctions + 1] = e
    end
    if AH.RecordPostedRead then AH.RecordPostedRead(auctions, true) end
end

function AH.MyAuctionsKnownStatus(itemId, unit, sold)
    if itemId and checked[itemId] then
        return AH.MyAuctionStatus(unit, lowestOther[itemId] or nil, true, sold)
    end
    return AH.MyAuctionStatus(unit, nil, false, sold)
end

local function UpdateHeaderArrows()
    local ui = AH.ui and AH.ui.mine
    if not ui or not ui.headerButtons then return end
    local v = ViewState()
    for i, btn in ipairs(ui.headerButtons) do
        local label = btn.baseLabel
        if SORT_KEYS[i] == v.sortKey then
            label = label .. (v.sortDesc and " |cffffffffv|r" or " |cffffffff^|r")
        end
        btn.label:SetText("|cffe0b45a" .. label .. "|r")
    end
end

RefreshList = function()
    local ui = AH.ui and AH.ui.mine
    if not ui then return end
    ReadOwned()
    local v = ViewState()
    AH.SortMyAuctions(auctions, v.sortKey, v.sortDesc)
    shown = AH.FilterMyAuctions(auctions, v.undercutOnly)
    local parent = ui.child
    local rowH = 25
    local undercut = 0
    for _, e in ipairs(auctions) do
        if e.status == "Undercut" then undercut = undercut + 1 end
    end
    for i, e in ipairs(shown) do
        local row = rows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.myAuctions)
            rows[i] = row
        end
        AH.LayoutRow(row, AH.COL.myAuctions)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, armedIndex == e.index)
        row.icon:SetTexture(e.texture or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.cols[1]:SetText(e.link or e.name or "?")
        row.cols[2]:SetText(tostring(e.count or 0))
        row.cols[3]:SetText(e.unit > 0 and AH.FormatMoney(e.unit) or "|cff8b93a3No buyout|r")
        row.cols[4]:SetText(e.lowest and AH.FormatMoney(e.lowest) or "|cff8b93a3-|r")
        local st = AH.MyAuctionStatusText(e.status)
        if armedIndex == e.index then st = "|cffff5555Click again to cancel|r" end
        row.cols[5]:SetText(st)
        row.cols[6]:SetText(e.sold and "" or (TIME_LEFT[e.timeLeft] or ""))
        row.entry = e
        row:SetScript("OnClick", function(self)
            local entry = self.entry
            if not entry or entry.sold then return end
            local now = GetTime and GetTime() or 0
            if armedIndex == entry.index and (now - armedAt) <= 5 then
                armedIndex = nil
                if CancelAuction then
                    CancelAuction(entry.index)
                    if AH.PostedRecordCancel then AH.PostedRecordCancel(entry) end
                end
                AH.Print("Cancelled " .. (entry.link or entry.name or "auction") .. ".")
                Status("Cancelled " .. (entry.name or "auction") .. ".")
            else
                armedIndex = entry.index
                armedAt = now
                Status("|cffff5555Click the same row again within 5s to cancel " .. (entry.name or "this auction") .. ".|r")
            end
            RefreshList()
        end)
        row:SetScript("OnEnter", function(self)
            if self.entry and self.entry.link and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.entry.link)
                if not self.entry.sold then
                    if self.entry.checkedAt then
                        GameTooltip:AddLine("Competition checked " .. AH.FormatAge(self.entry.checkedAt), 0.65, 0.75, 0.8)
                        if self.entry.lowest and self.entry.unit > self.entry.lowest then
                            GameTooltip:AddLine("Undercut by " .. AH.FormatMoney(self.entry.unit - self.entry.lowest) .. " per item", 1, 0.7, 0.4)
                        end
                    else
                        GameTooltip:AddLine("Competition not checked yet.", 0.65, 0.75, 0.8)
                    end
                    GameTooltip:AddLine("Click twice to cancel this auction", 0.9, 0.5, 0.5)
                end
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #shown + 1, #rows do rows[i]:Hide() end
    parent:SetHeight(math.max(#shown * rowH, 1))
    if ui.empty then
        if #shown == 0 then
            ui.empty:SetText(#auctions == 0 and "|cff8b93a3You have no active auctions.|r" or "|cff8b93a3No undercut auctions.|r")
            ui.empty:Show()
        else
            ui.empty:Hide()
        end
    end
    if ui.count then
        ui.count:SetText(#auctions .. " auctions, " .. undercut .. " undercut")
    end
    if ui.undercutCheck then
        ui.undercutCheck:SetChecked(v.undercutOnly and true or false)
    end
    UpdateHeaderArrows()
end

function AH.MyAuctionsTab_Check()
    if checking then return end
    if not AH.IsAuctionHouseOpen() then
        AH.Print("Open the Auction House to check undercuts.")
        return
    end
    if AH.IsScanning() then
        AH.Print("A scan is already running.")
        return
    end
    ReadOwned()
    local names, seen = {}, {}
    for _, e in ipairs(auctions) do
        if e.name and not e.sold and not seen[e.name] then
            seen[e.name] = true
            names[#names + 1] = e.name
        end
    end
    if #names == 0 then
        Status("You have no active auctions.")
        RefreshList()
        return
    end
    checking = true
    Status("|cff8ec4eaChecking undercuts for " .. #names .. " items...|r")
    local player = AH.PlayerName and AH.PlayerName() or ""
    local started = AH.StartQueueScan(names, function(name, list)
        local byId = {}
        for _, a in ipairs(list or {}) do
            if a.itemId then
                byId[a.itemId] = byId[a.itemId] or {}
                table.insert(byId[a.itemId], a)
            end
        end
        for id, group in pairs(byId) do
            local lo = AH.LowestOtherUnit(group, player)
            lowestOther[id] = lo or false
            checked[id] = AH.Now()
        end
        -- Items whose scan returned nothing at all: mark checked with no other seller.
        for _, e in ipairs(auctions) do
            if e.name == name and e.itemId and not byId[e.itemId] then
                lowestOther[e.itemId] = false
                checked[e.itemId] = AH.Now()
            end
        end
    end, function(ok)
        checking = false
        RefreshList()
        local undercut = 0
        for _, e in ipairs(auctions) do
            if e.status == "Undercut" then undercut = undercut + 1 end
        end
        if ok then
            Status("Undercut check finished. " .. undercut .. " of " .. #auctions .. " auctions undercut.")
        else
            Status("Undercut check stopped.")
        end
    end)
    if not started then
        checking = false
        Status("")
    end
end

local function OnHeaderClick(index)
    local v = ViewState()
    local key = SORT_KEYS[index]
    if not key then return end
    if v.sortKey == key then
        v.sortDesc = not v.sortDesc
    else
        v.sortKey = key
        v.sortDesc = false
    end
    RefreshList()
end


---------------------------------------------------------------------------
-- v3.2 Compact summary of posted auctions across characters
---------------------------------------------------------------------------
do
    local SUMMARY_H = 17
    local MAX_VISIBLE = 4
    local XS = { 8, 250, 330, 414, 584, 674 }
    local WS = { 236, 74, 78, 164, 84, 116 }
    local LABELS = { "Character", "Auctions", "Items", "Total value (gold)", "Undercut", "Updated" }

    local function MakeSummaryRow(parent, bold)
        local row = CreateFrame("Button", nil, parent)
        row:SetHeight(SUMMARY_H)
        row:SetPoint("LEFT", parent, "LEFT", 0, 0)
        row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        local shade = row:CreateTexture(nil, "BACKGROUND")
        shade:SetAllPoints()
        row.shade = shade
        local hover = row:CreateTexture(nil, "HIGHLIGHT")
        hover:SetAllPoints()
        hover:SetTexture(0.22, 0.55, 0.48, 0.16)
        row.cols = {}
        row.boldCols = {}
        for i = 1, #XS do
            local fs = row:CreateFontString(nil, "OVERLAY", bold and "GameFontHighlightSmall" or "GameFontNormalSmall")
            fs:SetPoint("LEFT", XS[i], 0)
            fs:SetWidth(WS[i])
            fs:SetJustifyH("LEFT")
            row.cols[i] = fs
            if bold then
                -- 3.3.5 fonts have no bold variant; draw the text twice, offset, to thicken it.
                local b = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                b:SetPoint("LEFT", XS[i] + 1, 0)
                b:SetWidth(WS[i])
                b:SetJustifyH("LEFT")
                row.boldCols[i] = b
            end
        end
        return row
    end

    local function SetCells(row, values)
        for i = 1, #values do
            row.cols[i]:SetText(values[i])
            if row.boldCols[i] then row.boldCols[i]:SetText(values[i]) end
        end
    end

    local function White(text) return "|cffffffff" .. tostring(text) .. "|r" end
    local function Money(v) return AH.FormatMoney and AH.FormatMoney(v or 0) or tostring(v or 0) end

    local removeKey, removeAt

    function AH.ConfirmRemovePosted(key)
        local db = GokoxAHDB and GokoxAHDB.posted
        local s = db and db[key]
        if not s then return end
        local name = s.name or key
        if StaticPopupDialogs and StaticPopup_Show then
            StaticPopupDialogs["GOKOXAH_REMOVE_POSTED"] = {
                text = "Remove %s from the posted auctions summary?\nThis only removes the saved record. It does not cancel any auctions.",
                button1 = "Remove",
                button2 = CANCEL or "Cancel",
                OnAccept = function(dialog, data)
                    local k = removeKey or data or (dialog and dialog.data)
                    if k then AH.RemovePostedChar(k) end
                    removeKey = nil
                end,
                OnCancel = function() removeKey = nil end,
                timeout = 0,
                whileDead = true,
                hideOnEscape = true,
                preferredIndex = 3,
            }
            removeKey = key
            removeAt = nil
            StaticPopup_Show("GOKOXAH_REMOVE_POSTED", name, nil, key)
            return
        end
        local now = GetTime and GetTime() or 0
        if removeKey == key and removeAt and (now - removeAt) <= 5 then
            removeKey, removeAt = nil, nil
            AH.RemovePostedChar(key)
        else
            removeKey, removeAt = key, now
            Status("|cffff5555Right-click " .. tostring(name) .. " again within 5s to remove it from the summary.|r")
        end
    end

    AH.CreatePostedSummary = function(pane, list)
        local box = CreateFrame("Frame", nil, pane)
        box:SetPoint("BOTTOMLEFT", 0, 0)
        box:SetPoint("BOTTOMRIGHT", 0, 0)
        box:SetHeight(100)
        AH.Paint(box, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)

        local caption = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        caption:SetPoint("TOPLEFT", 8, -4)
        caption:SetJustifyH("LEFT")

        local head = CreateFrame("Frame", nil, box)
        head:SetPoint("TOPLEFT", 0, -18)
        head:SetPoint("TOPRIGHT", 0, -18)
        head:SetHeight(18)
        AH.Paint(head, 0.11, 0.12, 0.16, 0.96, 0.22, 0.25, 0.32, 0.7)
        for i, label in ipairs(LABELS) do
            local fs = head:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            fs:SetPoint("LEFT", XS[i], 0)
            fs:SetText("|cffe0b45a" .. label .. "|r")
            if i < #XS then
                local rail = head:CreateTexture(nil, "ARTWORK")
                rail:SetWidth(1)
                rail:SetPoint("TOP", head, "TOPLEFT", XS[i + 1] - 6, 0)
                rail:SetPoint("BOTTOM", head, "BOTTOMLEFT", XS[i + 1] - 6, 0)
                rail:SetTexture(0.85, 0.72, 0.38, 0.45)
            end
        end

        local srows = {}
        local offset = 0
        local totalRow = MakeSummaryRow(box, true)
        local empty = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        empty:SetPoint("TOPLEFT", 8, -39)
        empty:SetText("No posted auctions recorded yet.")

        local function Wheel(_, delta)
            offset = offset - (delta or 0)
            AH.PostedSummary_Refresh()
        end
        box:EnableMouseWheel(true)
        box:SetScript("OnMouseWheel", Wheel)

        local function ShowTip(self)
            if not self.charKey or not GameTooltip then return end
            local s = GokoxAHDB.posted and GokoxAHDB.posted[self.charKey]
            if not s then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(AH.PostedClassText(s))
            GameTooltip:AddLine("Recorded " .. AH.FormatAge(s.updated) .. ". Updates when this character opens the Auction House.", 0.8, 0.82, 0.88, true)
            GameTooltip:AddLine("Sold, waiting for mail: " .. tostring(s.sold or 0), 0.8, 0.82, 0.88)
            if s.undercutPartial then
                GameTooltip:AddLine("Undercut: only some of these auctions were checked.", 0.8, 0.82, 0.88)
            end
            GameTooltip:AddLine("Right-click to remove this character from the summary", 0.9, 0.5, 0.5)
            GameTooltip:Show()
        end

        AH.PostedSummary_Refresh = function()
            local chars, total = AH.PostedSummary()
            local visible = math.min(#chars, MAX_VISIBLE)
            local maxOffset = math.max(0, #chars - MAX_VISIBLE)
            if offset > maxOffset then offset = maxOffset end
            if offset < 0 then offset = 0 end
            offset = math.floor(offset)
            local lines = math.max(visible, 1)
            local height = 18 + 18 + lines * SUMMARY_H + SUMMARY_H + 3
            box:SetHeight(height)
            list:ClearAllPoints()
            list:SetPoint("TOPLEFT", 0, -30)
            list:SetPoint("BOTTOMRIGHT", 0, height + 6)

            local cap = "Posted by all characters  |  each row is as of that character's last update  |  right-click a row to remove"
            if #chars > MAX_VISIBLE then
                cap = cap .. "  |  scroll " .. (offset + 1) .. "-" .. (offset + visible) .. " of " .. #chars
            end
            caption:SetText(cap)

            for i = 1, visible do
                local row = srows[i]
                if not row then
                    row = MakeSummaryRow(box, false)
                    row:ClearAllPoints()
                    row:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -(36 + (i - 1) * SUMMARY_H))
                    row:SetPoint("TOPRIGHT", box, "TOPRIGHT", -1, -(36 + (i - 1) * SUMMARY_H))
                    row:EnableMouseWheel(true)
                    row:SetScript("OnMouseWheel", Wheel)
                    row:SetScript("OnClick", function(self, button)
                        if button == "RightButton" and self.charKey then
                            AH.ConfirmRemovePosted(self.charKey)
                        end
                    end)
                    row:SetScript("OnEnter", ShowTip)
                    row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                    srows[i] = row
                end
                local c = chars[offset + i]
                local s = c.snap
                row.charKey = c.key
                AH.PaintRow(row, i, c.current)
                local name = AH.PostedClassText(s)
                if c.current then name = name .. " |cff7ddea8(you)|r" end
                SetCells(row, {
                    name,
                    White(s.auctions or 0),
                    White(s.items or 0),
                    Money(s.totalValue),
                    AH.PostedUndercutText(s),
                    "|cffb0b6c2" .. AH.FormatAge(s.updated) .. "|r",
                })
                row:Show()
            end
            for i = visible + 1, #srows do
                srows[i]:Hide()
                srows[i].charKey = nil
            end
            if #chars == 0 then empty:Show() else empty:Hide() end
            totalRow:ClearAllPoints()
            totalRow:SetPoint("TOPLEFT", box, "TOPLEFT", 1, -(36 + lines * SUMMARY_H + 1))
            totalRow:SetPoint("TOPRIGHT", box, "TOPRIGHT", -1, -(36 + lines * SUMMARY_H + 1))
            totalRow.shade:SetTexture(0.14, 0.15, 0.20, 0.85)
            SetCells(totalRow, {
                White("Total"),
                White(total.auctions),
                White(total.items),
                Money(total.totalValue),
                AH.PostedUndercutText(total),
                "",
            })
            totalRow:Show()
        end

        local acc = 0
        box:SetScript("OnUpdate", function(_, elapsed)
            acc = acc + (elapsed or 0)
            if acc < 15 then return end
            acc = 0
            -- Only refresh the relative times; avoid resetting anything else.
            for _, row in ipairs(srows) do
                if row.charKey and GokoxAHDB.posted and GokoxAHDB.posted[row.charKey] then
                    row.cols[6]:SetText("|cffb0b6c2" .. AH.FormatAge(GokoxAHDB.posted[row.charKey].updated) .. "|r")
                end
            end
        end)
        AH.PostedSummary_Refresh()
        return box
    end
end

function AH.MyAuctionsTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()
    local v = ViewState()

    local checkBtn = AH.MakeButton(pane, "Check undercuts", 120)
    checkBtn:SetPoint("TOPLEFT", 0, 0)
    checkBtn:SetScript("OnClick", function() AH.MyAuctionsTab_Check() end)

    local refreshBtn = AH.MakeButton(pane, "Refresh", 70)
    refreshBtn:SetPoint("LEFT", checkBtn, "RIGHT", 6, 0)
    refreshBtn:SetScript("OnClick", function()
        if GetOwnerAuctionItems then GetOwnerAuctionItems() end
        armedIndex = nil
        RefreshList()
    end)

    local box = CreateFrame("CheckButton", nil, pane, "UICheckButtonTemplate")
    box:SetSize(22, 22)
    box:SetPoint("LEFT", refreshBtn, "RIGHT", 10, 0)
    box:SetChecked(v.undercutOnly and true or false)
    local boxLabel = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    boxLabel:SetPoint("LEFT", box, "RIGHT", 2, 0)
    boxLabel:SetText("Undercut only")
    box:SetScript("OnClick", function(self)
        ViewState().undercutOnly = self:GetChecked() and true or false
        RefreshList()
    end)

    local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("LEFT", boxLabel, "RIGHT", 14, 0)
    status:SetJustifyH("LEFT")
    status:SetText("|cff8b93a3Check undercuts to compare your auctions with other sellers.|r")

    local count = pane:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    count:SetPoint("RIGHT", pane, "RIGHT", -4, 0)
    count:SetPoint("TOP", checkBtn, "TOP", 0, -5)
    count:SetText("")

    local list = CreateFrame("Frame", nil, pane)
    list:SetPoint("TOPLEFT", 0, -30)
    list:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(list, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)
    local header = AH.MakeSortHeader(list, { "Item", "Qty", "My price per item", "Lowest price per item", "Status", "Time left" }, AH.COL.myAuctions.header, AH.COL.myAuctions, OnHeaderClick)
    local scroll = CreateFrame("ScrollFrame", "GokoxAHMyAuctionsScroll", list, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(900, 1)
    scroll:SetScrollChild(child)
    local empty = scroll:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    empty:SetPoint("TOPLEFT", 10, -10)
    empty:SetText("|cff8b93a3You have no active auctions.|r")

    local summaryBox = AH.CreatePostedSummary(pane, list)

    AH.ui = AH.ui or {}
    AH.ui.mine = {
        summary = summaryBox,
        pane = pane,
        child = child,
        empty = empty,
        status = status,
        count = count,
        headerButtons = header.buttons,
        undercutCheck = box,
    }

    local events = CreateFrame("Frame")
    events:RegisterEvent("AUCTION_OWNED_LIST_UPDATE")
    events:RegisterEvent("AUCTION_HOUSE_SHOW")
    events:SetScript("OnEvent", function(_, event)
        if event == "AUCTION_HOUSE_SHOW" and GetOwnerAuctionItems and not AH.PostedOnEvent then
            GetOwnerAuctionItems()
        end
        if pane:IsShown() and not checking then
            armedIndex = nil
            RefreshList()
        end
    end)
    return pane
end

function AH.MyAuctionsTab_Refresh()
    if not AH.ui or not AH.ui.mine then return end
    RefreshList()
end

function AH.MyAuctionsTab_Show()
    if AH.ui and AH.ui.mine then
        AH.ui.mine.pane:Show()
        if GetOwnerAuctionItems and AH.IsAuctionHouseOpen and AH.IsAuctionHouseOpen() then
            GetOwnerAuctionItems()
        end
        AH.MyAuctionsTab_Refresh()
    end
end

function AH.MyAuctionsTab_Hide()
    if AH.ui and AH.ui.mine then AH.ui.mine.pane:Hide() end
end
