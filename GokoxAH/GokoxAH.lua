--[[
  Gokox AH  –  WoW 3.3.5a / Warmane
  Always-loaded stub: SavedVariables, tooltips, AH / TradeSkill hooks, slash.
  Core window is LoadOnDemand (GokoxAH_Core).
  Slash: /gah   /gokoxah
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local ADDON_NAME = "GokoxAH"
local CORE = "GokoxAH_Core"
local VERSION = "2.1.1"
local HISTORY_LEN = 14

AH.VERSION = VERSION
AH.HISTORY_LEN = HISTORY_LEN

local ahButton
local tooltipHooked = false

---------------------------------------------------------------------------
-- Tiny 3.3.5a-safe helpers
---------------------------------------------------------------------------
local function Trim(s)
    s = tostring(s or "")
    s = s:gsub("^%s+", "")
    s = s:gsub("%s+$", "")
    return s
end
AH.Trim = Trim

function AH.Print(msg)
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ccffGokox AH|r: " .. tostring(msg))
    end
end

function AH.Now()
    if time then return time() end
    return 0
end

function AH.PlayerName()
    return (UnitName and UnitName("player")) or "Unknown"
end

function AH.RealmName()
    return (GetRealmName and GetRealmName()) or ""
end

function AH.FactionName()
    local faction = UnitFactionGroup and UnitFactionGroup("player")
    if faction == "Alliance" or faction == "Horde" then
        return faction
    end
    return "Neutral"
end

function AH.RealmKey()
    local realm = AH.RealmName()
    if realm == "" then realm = "Unknown" end
    return realm .. "-" .. AH.FactionName()
end

function AH.CharKey()
    local name = AH.PlayerName() or "Unknown"
    local realm = AH.RealmName()
    if realm ~= "" then return name .. "-" .. realm end
    return name
end

function AH.ItemIdFromLink(link)
    if not link then return nil end
    local id = tostring(link):match("item:(%d+)")
    return id and tonumber(id) or nil
end

function AH.ItemNameFromLink(link)
    if not link then return nil end
    return tostring(link):match("%[(.-)%]")
end

function AH.FormatMoney(copper)
    copper = math.floor(tonumber(copper) or 0)
    if copper < 0 then copper = 0 end
    local gold = math.floor(copper / 10000)
    local silver = math.floor((copper % 10000) / 100)
    local cop = copper % 100
    local parts = {}
    if gold > 0 then
        parts[#parts + 1] = "|cffffd700" .. gold .. "g|r"
    end
    if silver > 0 or gold > 0 then
        parts[#parts + 1] = "|cffc7c7cf" .. silver .. "s|r"
    end
    parts[#parts + 1] = "|cffeda55f" .. cop .. "c|r"
    return table.concat(parts, " ")
end

function AH.FormatDelta(deltaPct, isNew)
    if isNew or deltaPct == nil then
        return "|cff8ec4ea new|r"
    end
    local n = tonumber(deltaPct) or 0
    if n > 0.05 then
        return string.format("|cff3ddc6a+%.0f%%|r", n)
    elseif n < -0.05 then
        return string.format("|cffff5555%.0f%%|r", n)
    end
    return "|cff9aa3b20%|r"
end

function AH.FormatAge(stamp)
    stamp = tonumber(stamp) or 0
    if stamp <= 0 then return "never" end
    local now = AH.Now()
    local age = now - stamp
    if age < 0 then age = 0 end
    if age < 60 then return tostring(age) .. "s ago" end
    if age < 3600 then return tostring(math.floor(age / 60)) .. "m ago" end
    if age < 86400 then return tostring(math.floor(age / 3600)) .. "h ago" end
    return tostring(math.floor(age / 86400)) .. "d ago"
end

---------------------------------------------------------------------------
-- SavedVariables
---------------------------------------------------------------------------
local DEFAULTS = {
    undercutCopper = 1,
    undercutPct = 0,
    undercutMode = "copper", -- copper | pct
    dipThreshold = 20,
    buySafetyMult = 1.25,
    duration = 2, -- 1=12h 2=24h 3=48h
    width = 980,
    height = 620,
    autoOpen = true,
    vendorFloor = true,
    baitPct = 50,
    crashPct = 35,
    skipFresh = true,
    freshSec = 300,
}

function AH.InitDB()
    if type(GokoxAHDB) ~= "table" then
        GokoxAHDB = {}
    end
    local db = GokoxAHDB
    if type(db.realms) ~= "table" then db.realms = {} end
    if type(db.crafts) ~= "table" then db.crafts = {} end
    if type(db.shoppingLists) ~= "table" then db.shoppingLists = {} end
    if type(db.options) ~= "table" then db.options = {} end
    local opt = db.options
    for k, v in pairs(DEFAULTS) do
        if opt[k] == nil then opt[k] = v end
    end
    if type(db.pos) == "table" then
        if not db.pos.point or not db.pos.relPoint then
            db.pos = nil
        end
    end
    return db
end

function AH.GetRealmDB()
    AH.InitDB()
    local key = AH.RealmKey()
    local realm = GokoxAHDB.realms[key]
    if type(realm) ~= "table" then
        realm = { items = {}, lastFullScan = 0, lastGetAll = 0, changeLog = {}, depth = {} }
        GokoxAHDB.realms[key] = realm
    end
    if type(realm.items) ~= "table" then realm.items = {} end
    if type(realm.changeLog) ~= "table" then realm.changeLog = {} end
    if type(realm.depth) ~= "table" then realm.depth = {} end
    if realm.lastGetAll == nil then realm.lastGetAll = 0 end
    return realm, key
end

function AH.GetItemRecord(itemId)
    itemId = tonumber(itemId)
    if not itemId then return nil end
    local realm = AH.GetRealmDB()
    return realm.items[tostring(itemId)] or realm.items[itemId]
end

function AH.GetVendorPrice(itemId, link)
    if GetItemInfo then
        local query = link or itemId
        if query then
            local vendor = select(11, GetItemInfo(query))
            if vendor and vendor > 0 then return vendor end
        end
    end
    local rec = AH.GetItemRecord(itemId)
    if rec and rec.vendorPrice and rec.vendorPrice > 0 then
        return rec.vendorPrice
    end
    return nil
end

---------------------------------------------------------------------------
-- Load on demand
---------------------------------------------------------------------------
function AH.LoadCore()
    if IsAddOnLoaded and IsAddOnLoaded(CORE) then
        return true
    end
    if not LoadAddOn then return false end
    local loaded, reason = LoadAddOn(CORE)
    if not loaded then
        AH.Print("Could not load " .. CORE .. " (" .. tostring(reason or "unknown") .. "). Copy both GokoxAH folders into Interface\\AddOns.")
        return false
    end
    if AH.OnCoreLoaded then
        AH.OnCoreLoaded()
    end
    return IsAddOnLoaded and IsAddOnLoaded(CORE)
end

---------------------------------------------------------------------------
-- Tooltips
---------------------------------------------------------------------------
local function AddPriceLines(tooltip, itemId, link, stackCount)
    if not tooltip or not itemId then return end
    local rec = AH.GetItemRecord(itemId)
    local vendor = AH.GetVendorPrice(itemId, link)
    stackCount = tonumber(stackCount) or 1
    if stackCount < 1 then stackCount = 1 end

    if rec and rec.currentMin and rec.currentMin > 0 then
        local unit = rec.currentMin
        tooltip:AddLine(" ")
        tooltip:AddLine("|cff00ccffGokox AH|r", 0.55, 0.78, 1)
        local line = "Min buyout  " .. AH.FormatMoney(unit)
        if stackCount > 1 then
            line = line .. "   stack " .. AH.FormatMoney(unit * stackCount)
        end
        tooltip:AddLine(line, 0.90, 0.92, 0.96)
        local isNew = rec.prevMin == nil
        tooltip:AddLine("Since last scan  " .. AH.FormatDelta(rec.deltaPct, isNew), 0.85, 0.88, 0.92)
        if rec.avgPrice and rec.avgPrice > 0 then
            tooltip:AddLine("Market avg  " .. AH.FormatMoney(rec.avgPrice) .. "   " .. AH.FormatAge(rec.lastScanTime), 0.70, 0.74, 0.82)
        else
            tooltip:AddLine("Scan age  " .. AH.FormatAge(rec.lastScanTime), 0.70, 0.74, 0.82)
        end
        if AH.IsStaleScan and AH.IsStaleScan(rec.lastScanTime) then
            tooltip:AddLine("Stale  >24h", 0.90, 0.62, 0.28)
        end
    elseif vendor then
        tooltip:AddLine(" ")
        tooltip:AddLine("|cff00ccffGokox AH|r", 0.55, 0.78, 1)
    end
    if vendor and vendor > 0 then
        tooltip:AddLine("Vendor  " .. AH.FormatMoney(vendor), 0.78, 0.72, 0.48)
    end
end

local function TooltipStackCount(tooltip)
    if not tooltip then return 1 end
    local owner = tooltip.GetOwner and tooltip:GetOwner()
    if owner then
        if type(owner.count) == "number" and owner.count > 1 then
            return owner.count
        end
        -- Default bag buttons: parent frame id is the bag, button id is the slot.
        if owner.GetID and owner.GetParent and GetContainerItemInfo then
            local slot = owner:GetID()
            local parent = owner:GetParent()
            local bag = parent and parent.GetID and parent:GetID()
            if bag and slot and bag >= 0 and bag <= 4 and slot > 0 then
                local _, count = GetContainerItemInfo(bag, slot)
                if count and count > 1 then
                    return count
                end
            end
        end
    end
    return 1
end

local function OnTooltipSetItem(tooltip)
    if not tooltip or not tooltip.GetItem then return end
    local name, link = tooltip:GetItem()
    if not link then return end
    local itemId = AH.ItemIdFromLink(link)
    if not itemId then return end
    local count = TooltipStackCount(tooltip)
    if tooltip.gokoxAHItemId == itemId and tooltip.gokoxAHCount == count then
        return
    end
    tooltip.gokoxAHItemId = itemId
    tooltip.gokoxAHCount = count
    AddPriceLines(tooltip, itemId, link, count)
end

local function HookTooltips()
    if tooltipHooked then return end
    if GameTooltip and GameTooltip.HookScript then
        GameTooltip:HookScript("OnTooltipSetItem", OnTooltipSetItem)
        GameTooltip:HookScript("OnHide", function(self)
            self.gokoxAHItemId = nil
            self.gokoxAHCount = nil
        end)
    end
    if ItemRefTooltip and ItemRefTooltip.HookScript then
        ItemRefTooltip:HookScript("OnTooltipSetItem", OnTooltipSetItem)
        ItemRefTooltip:HookScript("OnHide", function(self)
            self.gokoxAHItemId = nil
            self.gokoxAHCount = nil
        end)
    end
    tooltipHooked = true
end

---------------------------------------------------------------------------
-- AuctionFrame button
---------------------------------------------------------------------------
local function EnsureAHButton()
    if ahButton or not AuctionFrame then return ahButton end
    ahButton = CreateFrame("Button", "GokoxAHAuctionButton", AuctionFrame)
    ahButton:SetSize(72, 22)
    ahButton:SetPoint("TOPRIGHT", AuctionFrame, "TOPRIGHT", -48, -42)
    ahButton:SetFrameLevel((AuctionFrame:GetFrameLevel() or 1) + 8)
    if ahButton.SetBackdrop then
        ahButton:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8X8",
            edgeFile = "Interface\\Buttons\\WHITE8X8",
            edgeSize = 1,
            insets = { left = 1, right = 1, top = 1, bottom = 1 },
        })
        ahButton:SetBackdropColor(0.09, 0.11, 0.15, 0.96)
        ahButton:SetBackdropBorderColor(0.22, 0.25, 0.32, 0.95)
    end
    local fs = ahButton:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    fs:SetPoint("CENTER", 0, 0)
    fs:SetText("|cff00ccffGokoxAH|r")
    ahButton.label = fs
    ahButton:SetScript("OnEnter", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.12, 0.14, 0.19, 0.98)
            self:SetBackdropBorderColor(0.32, 0.55, 0.50, 0.95)
        end
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine("Gokox AH")
            GameTooltip:AddLine("Open the GokoxAH window", 0.8, 0.82, 0.88)
            GameTooltip:Show()
        end
    end)
    ahButton:SetScript("OnLeave", function(self)
        if self.SetBackdropColor then
            self:SetBackdropColor(0.09, 0.11, 0.15, 0.96)
            self:SetBackdropBorderColor(0.22, 0.25, 0.32, 0.95)
        end
        if GameTooltip then GameTooltip:Hide() end
    end)
    ahButton:SetScript("OnClick", function()
        if AH.LoadCore() and AH.ShowUI then
            AH.autoOpened = false
            AH.ShowUI()
            if AH.RaiseAboveAuctionFrame then
                AH.RaiseAboveAuctionFrame()
            end
        end
    end)
    return ahButton
end

---------------------------------------------------------------------------
-- Slash
---------------------------------------------------------------------------
local function HandleSlash(msg)
    msg = Trim(msg or "")
    local lower = string.lower(msg)
    if lower == "skipfresh" then
        AH.InitDB()
        GokoxAHDB.options.skipFresh = not (GokoxAHDB.options.skipFresh ~= false)
        AH.Print(GokoxAHDB.options.skipFresh and "Skip-fresh batch scans enabled." or "Skip-fresh batch scans disabled.")
        return
    end
    if lower == "vendorfloor" then
        AH.InitDB()
        GokoxAHDB.options.vendorFloor = not (GokoxAHDB.options.vendorFloor ~= false)
        AH.Print(GokoxAHDB.options.vendorFloor and "Vendor-floor protection enabled." or "Vendor-floor protection disabled.")
        return
    end
    if lower == "autoopen" then
        AH.InitDB()
        GokoxAHDB.options.autoOpen = not AH.AutoOpenEnabled()
        AH.Print(GokoxAHDB.options.autoOpen and "Auto-open with the Auction House enabled." or "Auto-open with the Auction House disabled.")
        return
    end
    if lower == "help" then
        AH.Print("commands:")
        AH.Print("  /gah            - toggle the Auction House window")
        AH.Print("  /gah scan       - full AH scan (Auction House must be open)")
        AH.Print("  /gah sell|buy|cancel|craft|invest")
        AH.Print("  /gah autoopen   - toggle auto-open with the Auction House")
        AH.Print("  /gah skipfresh  - toggle skip-fresh batch scans")
        AH.Print("  /gah vendorfloor - toggle vendor-floor protection")
        AH.Print("  /gah help")
        return
    end
    if not AH.LoadCore() then
        return
    end
    if AH.HandleSlash then
        AH.HandleSlash(msg)
    else
        AH.Print("Core loaded, but slash handler is missing.")
    end
end

SLASH_GOKOXAH1 = "/gah"
SLASH_GOKOXAH2 = "/gokoxah"
SlashCmdList = SlashCmdList or {}
SlashCmdList["GOKOXAH"] = HandleSlash

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:RegisterEvent("PLAYER_LOGIN")
loader:RegisterEvent("AUCTION_HOUSE_SHOW")
loader:RegisterEvent("AUCTION_HOUSE_CLOSED")
loader:RegisterEvent("TRADE_SKILL_SHOW")

loader:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON_NAME then
            AH.InitDB()
            HookTooltips()
        end
    elseif event == "PLAYER_LOGIN" then
        AH.InitDB()
        HookTooltips()
    elseif event == "AUCTION_HOUSE_SHOW" then
        AH.InitDB()
        EnsureAHButton()
        if ahButton then ahButton:Show() end
        AH.LoadCore()
        if AH.OnAuctionHouseShow then
            AH.OnAuctionHouseShow()
        end
        AH.HandleAuctionHouseShow(AH)
    elseif event == "AUCTION_HOUSE_CLOSED" then
        AH.HandleAuctionHouseClosed(AH)
        if AH.OnAuctionHouseClosed then
            AH.OnAuctionHouseClosed()
        end
    elseif event == "TRADE_SKILL_SHOW" then
        AH.InitDB()
        if AH.LoadCore() and AH.OnTradeSkillShow then
            AH.OnTradeSkillShow()
        end
    end
end)

AH.loader = loader
