--[[
  Gokox AH Craft tab  –  TradeSkill recipes, mats vs craft profit, inline overlay.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local recipes = {}
local rows = {}
local profitableOnly = false
local overlay

local function CharCraftDB()
    AH.InitDB()
    local key = AH.CharKey()
    local db = GokoxAHDB.crafts[key]
    if type(db) ~= "table" then
        db = { profession = "", recipes = {}, scannedAt = 0 }
        GokoxAHDB.crafts[key] = db
    end
    if type(db.recipes) ~= "table" then db.recipes = {} end
    return db
end

local function ReagentCost(reagents)
    local total = 0
    local missing = false
    for _, r in ipairs(reagents or {}) do
        local rec = r.id and AH.GetItemRecord(r.id)
        if (not rec or not rec.currentMin) and r.name then
            rec = AH.LookupByName(r.name)
        end
        if rec and rec.currentMin then
            total = total + rec.currentMin * (r.count or 1)
        else
            missing = true
        end
    end
    return total, missing
end

local function CraftedBuyout(recipe)
    local rec = recipe.itemId and AH.GetItemRecord(recipe.itemId)
    if (not rec or not rec.currentMin) and recipe.name then
        rec = AH.LookupByName(recipe.name)
    end
    return rec and rec.currentMin or nil
end

function AH.EvaluateRecipe(recipe)
    local mats, missing = ReagentCost(recipe.reagents)
    local unit = CraftedBuyout(recipe)
    local numMade = recipe.numMade or 1
    local calc = AH.ComputeCraftProfit(mats, unit or 0, numMade)
    calc.missing = missing or not unit
    calc.unitBuyout = unit
    calc.name = recipe.name
    calc.link = recipe.link
    calc.itemId = recipe.itemId
    return calc
end

local function ScanOpenTradeSkill()
    if not GetNumTradeSkills then return nil end
    local n = GetNumTradeSkills() or 0
    if n <= 0 then return nil end
    local profession = ""
    if GetTradeSkillLine then
        profession = GetTradeSkillLine() or ""
    end
    local list = {}
    for i = 1, n do
        local name, skillType = GetTradeSkillInfo(i)
        if name and skillType ~= "header" then
            local link = GetTradeSkillItemLink and GetTradeSkillItemLink(i)
            local itemId = AH.ItemIdFromLink(link)
            local minMade = 1
            if GetTradeSkillNumMade then
                minMade = GetTradeSkillNumMade(i) or 1
            end
            local reagents = {}
            local nReag = GetTradeSkillNumReagents and GetTradeSkillNumReagents(i) or 0
            for r = 1, nReag do
                local rName, _, rCount = GetTradeSkillReagentInfo(i, r)
                local rLink = GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, r)
                reagents[#reagents + 1] = {
                    name = rName,
                    count = rCount or 1,
                    id = AH.ItemIdFromLink(rLink),
                    link = rLink,
                }
            end
            list[#list + 1] = {
                name = name,
                link = link,
                itemId = itemId,
                numMade = minMade,
                reagents = reagents,
            }
        end
    end
    local db = CharCraftDB()
    db.profession = profession
    db.recipes = list
    db.scannedAt = AH.Now()
    recipes = list
    return list
end

local function LoadCached()
    local db = CharCraftDB()
    recipes = db.recipes or {}
    return recipes, db
end

local function SortedEvals()
    local out = {}
    for _, recipe in ipairs(recipes) do
        local ev = AH.EvaluateRecipe(recipe)
        if (not profitableOnly) or ((not ev.missing) and ev.profit > 0) then
            out[#out + 1] = ev
        end
    end
    table.sort(out, function(a, b)
        return (a.profit or 0) > (b.profit or 0)
    end)
    return out
end

function AH.CraftTab_Refresh()
    local ui = AH.ui and AH.ui.craft
    if not ui then return end
    if TradeSkillFrame and TradeSkillFrame:IsShown() then
        ScanOpenTradeSkill()
    else
        LoadCached()
    end
    local evals = SortedEvals()
    local parent = ui.child
    local rowH = 22
    for i, ev in ipairs(evals) do
        local row = rows[i]
        if not row then
            row = AH.MakeRow(parent, rowH, AH.COL.craft)
            rows[i] = row
        end
        AH.LayoutRow(row, AH.COL.craft)
        row:SetPoint("TOPLEFT", 0, -(i - 1) * rowH)
        row:SetPoint("TOPRIGHT", 0, -(i - 1) * rowH)
        row:Show()
        AH.PaintRow(row, i, false)
        row.cols[1]:SetText(ev.link or ev.name or "?")
        row.cols[2]:SetText(AH.FormatMoney(ev.matsCost or 0))
        if ev.unitBuyout then
            row.cols[3]:SetText(AH.FormatMoney(ev.netSale or 0))
        else
            row.cols[3]:SetText("|cff8b93a3—|r")
        end
        if ev.missing then
            row.cols[4]:SetText("|cff8b93a3need scan|r")
            row.cols[5]:SetText("|cff8b93a3—|r")
        else
            local profitText = AH.FormatMoney(math.abs(ev.profit or 0))
            if (ev.profit or 0) >= 0 then
                row.cols[4]:SetText("|cff3ddc6a" .. profitText .. "|r")
            else
                row.cols[4]:SetText("|cffff5555-" .. profitText .. "|r")
            end
            row.cols[5]:SetText(string.format("%.0f%%", ev.margin or 0))
        end
        row.cols[6]:SetText(tostring(ev.numMade or 1))
        row:SetScript("OnEnter", function()
            if ev.link and GameTooltip then
                GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(ev.link)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    end
    for i = #evals + 1, #rows do rows[i]:Hide() end
    parent:SetHeight(math.max(#evals * rowH, 1))
    local db = CharCraftDB()
    if ui.status then
        ui.status:SetText((db.profession ~= "" and db.profession or "No profession cached") .. "  ·  " .. tostring(#recipes) .. " recipes")
    end
    AH.UpdateTradeSkillOverlay()
end

function AH.UpdateTradeSkillOverlay()
    if not TradeSkillFrame then return end
    if not overlay then
        overlay = TradeSkillFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        overlay:SetPoint("BOTTOMLEFT", TradeSkillFrame, "BOTTOMLEFT", 24, 86)
        overlay:SetPoint("RIGHT", TradeSkillFrame, "RIGHT", -24, 0)
        overlay:SetJustifyH("LEFT")
        AH.tradeSkillOverlay = overlay
    end
    if not TradeSkillFrame:IsShown() then
        overlay:SetText("")
        return
    end
    local idx = GetTradeSkillSelectionIndex and GetTradeSkillSelectionIndex()
    if not idx then
        overlay:SetText("|cff8b93a3GokoxAH: select a recipe for mats vs craft|r")
        return
    end
    local name, skillType = GetTradeSkillInfo(idx)
    if not name or skillType == "header" then
        overlay:SetText("")
        return
    end
    ScanOpenTradeSkill()
    local recipe
    for _, r in ipairs(recipes) do
        if r.name == name then recipe = r; break end
    end
    if not recipe then
        overlay:SetText("")
        return
    end
    local ev = AH.EvaluateRecipe(recipe)
    if ev.missing then
        overlay:SetText("|cff00ccffGokoxAH|r  Mats vs Craft  ·  scan the AH to price reagents")
        return
    end
    local color = (ev.profit or 0) >= 0 and "|cff3ddc6a" or "|cffff5555"
    overlay:SetText(string.format(
        "|cff00ccffGokoxAH|r  Mats %s   Craft net %s   Profit %s%s|r   %.0f%%",
        AH.FormatMoney(ev.matsCost or 0),
        AH.FormatMoney(ev.netSale or 0),
        color,
        AH.FormatMoney(math.abs(ev.profit or 0)),
        ev.margin or 0
    ))
end

function AH.OnTradeSkillShow()
    ScanOpenTradeSkill()
    AH.UpdateTradeSkillOverlay()
    if TradeSkillFrame and not TradeSkillFrame.gokoxAHHooked then
        TradeSkillFrame:HookScript("OnShow", function()
            ScanOpenTradeSkill()
            AH.UpdateTradeSkillOverlay()
        end)
        if TradeSkillFrame.HookScript then
            -- Selection changes fire TRADE_SKILL_UPDATE; handled in UI events.
        end
        TradeSkillFrame.gokoxAHHooked = true
    end
end

function AH.CraftTab_Create(parent)
    local pane = CreateFrame("Frame", nil, parent)
    pane:SetAllPoints()
    pane:Hide()

    local scanBtn = AH.MakeButton(pane, "Read recipes", 110)
    scanBtn:SetPoint("TOPLEFT", 0, 0)
    scanBtn:SetScript("OnClick", function()
        if TradeSkillFrame and TradeSkillFrame:IsShown() then
            ScanOpenTradeSkill()
            AH.CraftTab_Refresh()
        else
            LoadCached()
            AH.CraftTab_Refresh()
            AH.Print("Open a profession window to refresh recipes. Showing cached crafts.")
        end
    end)
    local priceBtn = AH.MakeButton(pane, "Scan mats / crafts", 140)
    priceBtn:SetPoint("LEFT", scanBtn, "RIGHT", 6, 0)
    priceBtn:SetScript("OnClick", function()
        if TradeSkillFrame and TradeSkillFrame:IsShown() then
            ScanOpenTradeSkill()
        else
            LoadCached()
        end
        local names, seen = {}, {}
        for _, recipe in ipairs(recipes) do
            if recipe.name and not seen[recipe.name] then
                seen[recipe.name] = true
                names[#names + 1] = recipe.name
            end
            for _, r in ipairs(recipe.reagents or {}) do
                if r.name and not seen[r.name] then
                    seen[r.name] = true
                    names[#names + 1] = r.name
                end
            end
        end
        AH.StartQueueScan(names, nil, function()
            AH.CraftTab_Refresh()
            AH.Print("Craft price scan finished.")
        end)
    end)
    local filterBtn = AH.MakeButton(pane, "Profitable only", 120)
    filterBtn:SetPoint("LEFT", priceBtn, "RIGHT", 6, 0)
    filterBtn:SetScript("OnClick", function(self)
        profitableOnly = not profitableOnly
        if profitableOnly then
            self.label:SetText("Showing profit")
        else
            self.label:SetText("Profitable only")
        end
        AH.CraftTab_Refresh()
    end)
    local status = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("LEFT", filterBtn, "RIGHT", 12, 0)

    local body = CreateFrame("Frame", nil, pane)
    body:SetPoint("TOPLEFT", 0, -30)
    body:SetPoint("BOTTOMRIGHT", 0, 0)
    AH.Paint(body, 0.06, 0.07, 0.10, 0.55, 0.18, 0.20, 0.26, 0.8)
    AH.MakeHeader(body, { "Craft", "Mats", "Net AH", "Profit", "Margin", "Made" }, AH.COL.craft.header)

    local scroll = CreateFrame("ScrollFrame", "GokoxAHCraftScroll", body, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -20)
    scroll:SetPoint("BOTTOMRIGHT", -22, 0)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(800, 1)
    scroll:SetScrollChild(child)

    AH.ui = AH.ui or {}
    AH.ui.craft = { pane = pane, child = child, status = status }
    return pane
end

function AH.CraftTab_Show()
    if AH.ui and AH.ui.craft then
        AH.ui.craft.pane:Show()
        AH.CraftTab_Refresh()
    end
end

function AH.CraftTab_Hide()
    if AH.ui and AH.ui.craft then AH.ui.craft.pane:Hide() end
end
