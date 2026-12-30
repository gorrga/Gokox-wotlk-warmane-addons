--[[
  Gokox AH  –  WoW 3.3.5a / Warmane
  Always-loaded stub: SavedVariables, tooltips, AH hooks, slash.
  Core window is LoadOnDemand (GokoxAH_Core).
  Slash: /gah   /gokoxah
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local ADDON_NAME = "GokoxAH"
local CORE = "GokoxAH_Core"
local VERSION = "3.11.0"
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
    if lower == "help" then
        AH.Print("commands:")
        AH.Print("  /gah       - toggle the Auction House window")
        AH.Print("  /gah posted - show posted auctions and value for all characters")
        AH.Print("  /gah craft  - open Craft Profit")
        AH.Print("  /gah help  - show this list")
        return
    end
    if lower == "posted" and AH.PrintPostedSummary then
        AH.PrintPostedSummary()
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
    end
end)

AH.loader = loader

---------------------------------------------------------------------------
-- v3.2 Account-wide per-character posted auction snapshots
---------------------------------------------------------------------------
do
    local ahOpen = false
    local ownerReady = false
    local pendingLocal = false
    local pendingCancels = {}

    function AH.PostedCharKey()
        local realm = AH.RealmName()
        if realm == "" then realm = "Unknown" end
        return realm .. "-" .. AH.PlayerName()
    end

    local function Store()
        local db = AH.InitDB()
        if type(db.posted) ~= "table" then db.posted = {} end
        return db.posted
    end

    local function Num(v)
        v = tonumber(v) or 0
        if v < 0 then return 0 end
        return v
    end

    local function Identity(s)
        s.name = AH.PlayerName()
        s.realm = AH.RealmName()
        if UnitClass then
            local _, class = UnitClass("player")
            s.class = class
        end
        s.updated = AH.Now()
        return s
    end

    local function Notify()
        if AH.PostedSummary_Refresh then AH.PostedSummary_Refresh() end
    end

    function AH.BuildPostedSnapshot(list)
        local s = {
            auctions = 0, items = 0, totalBuyout = 0, totalMinBid = 0,
            totalValue = 0, sold = 0,
        }
        local undercut, known, unknown = 0, 0, 0
        for _, e in ipairs(list or {}) do
            if e.sold then
                s.sold = s.sold + 1
            else
                s.auctions = s.auctions + 1
                s.items = s.items + Num(e.count)
                local buyout = Num(e.buyout)
                if buyout > 0 then
                    s.totalBuyout = s.totalBuyout + buyout
                else
                    s.totalMinBid = s.totalMinBid + Num(e.minBid)
                end
                if e.status == "Undercut" then
                    undercut = undercut + 1
                    known = known + 1
                elseif e.status == "Lowest" then
                    known = known + 1
                else
                    unknown = unknown + 1
                end
            end
        end
        s.totalValue = s.totalBuyout + s.totalMinBid
        if s.auctions == 0 or known > 0 then
            s.undercut = undercut
            s.undercutPartial = unknown > 0 or nil
        end
        return s
    end

    function AH.SavePostedSnapshot(list)
        local s = Identity(AH.BuildPostedSnapshot(list))
        Store()[AH.PostedCharKey()] = s
        return s
    end

    local function ReadOwnerNow()
        if not GetNumAuctionItems or not GetAuctionItemInfo then return nil end
        local n = tonumber((GetNumAuctionItems("owner"))) or 0
        local list = {}
        for i = 1, n do
            local name, _, count, _, _, _, minBid, _, buyout, _, _, _, saleStatus, itemId = GetAuctionItemInfo("owner", i)
            local link = GetAuctionItemLink and GetAuctionItemLink("owner", i)
            itemId = (link and AH.ItemIdFromLink(link)) or itemId
            count, buyout = Num(count), Num(buyout)
            local e = { name = name, count = count, minBid = Num(minBid), buyout = buyout, itemId = itemId, sold = saleStatus == 1 }
            if AH.MyAuctionsKnownStatus then
                local unit = (count > 0 and buyout > 0) and math.floor(buyout / count + 0.5) or 0
                e.status = AH.MyAuctionsKnownStatus(itemId, unit, e.sold)
            end
            list[#list + 1] = e
        end
        return list
    end

    -- manual = true for other reads of the owner list. Keep optimistic post/cancel
    -- adjustments until the server sends the next AUCTION_OWNED_LIST_UPDATE.
    function AH.RecordPostedRead(list, manual)
        if not ownerReady then return nil end
        local store, key = Store(), AH.PostedCharKey()
        if manual and pendingLocal then
            local prev = store[key]
            local fresh = AH.BuildPostedSnapshot(list)
            if prev and prev.auctions == fresh.auctions and prev.items == fresh.items and prev.totalValue == fresh.totalValue then
                -- The client list already matches the adjusted snapshot.
            else
                Notify()
                return prev
            end
        end
        local s = AH.SavePostedSnapshot(list)
        Notify()
        return s
    end

    local function Current()
        local store, key = Store(), AH.PostedCharKey()
        if type(store[key]) ~= "table" then
            store[key] = Identity(AH.BuildPostedSnapshot({}))
            store[key].undercut = nil
        end
        return store[key]
    end

    local function Apply(s, sign, auctions, items, buyoutTotal, minBidTotal)
        s.auctions = math.max(0, Num(s.auctions) + sign * auctions)
        s.items = math.max(0, Num(s.items) + sign * items)
        s.totalBuyout = math.max(0, Num(s.totalBuyout) + sign * buyoutTotal)
        s.totalMinBid = math.max(0, Num(s.totalMinBid) + sign * minBidTotal)
        s.totalValue = s.totalBuyout + s.totalMinBid
        Identity(s)
        pendingLocal = true
        Notify()
    end

    function AH.PostedRecordPost(stack, stacks, buyout)
        stack = Num(stack)
        stacks = Num(stacks)
        if stack < 1 then stack = 1 end
        if stacks < 1 then stacks = 1 end
        buyout = Num(buyout)
        local s = Current()
        Apply(s, 1, stacks, stack * stacks, buyout * stacks, 0)
        return s
    end

    function AH.PostedRecordCancel(entry)
        if not entry or entry.sold then return nil end
        if entry.index and pendingCancels[entry.index] then return nil end
        local s = Store()[AH.PostedCharKey()]
        if type(s) ~= "table" then return nil end
        if entry.index then pendingCancels[entry.index] = true end
        local buyout = Num(entry.buyout)
        local minBid = buyout > 0 and 0 or Num(entry.minBid)
        if entry.status == "Undercut" and s.undercut then
            s.undercut = math.max(0, s.undercut - 1)
        end
        Apply(s, -1, 1, Num(entry.count), buyout, minBid)
        return s
    end

    function AH.RemovePostedChar(key)
        if not key then return false end
        local store = Store()
        if store[key] == nil then return false end
        store[key] = nil
        if key == AH.PostedCharKey() then pendingLocal = false end
        Notify()
        return true
    end

    function AH.PostedClassText(s)
        local currentRealm = AH.RealmName()
        local name = tostring(s.name or s.key or "?")
        if s.realm and s.realm ~= "" and s.realm ~= currentRealm then
            name = name .. "-" .. s.realm
        end
        local c = s.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[s.class]
        if c then
            return string.format("|cff%02x%02x%02x%s|r", math.floor((c.r or 1) * 255 + 0.5), math.floor((c.g or 1) * 255 + 0.5), math.floor((c.b or 1) * 255 + 0.5), name)
        end
        return "|cffffffff" .. name .. "|r"
    end

    function AH.PostedSummary()
        local store = Store()
        local current = AH.PostedCharKey()
        local list = {}
        local total = { auctions = 0, items = 0, totalBuyout = 0, totalMinBid = 0, totalValue = 0, sold = 0 }
        for key, s in pairs(store) do
            if type(s) == "table" then
                list[#list + 1] = { key = key, snap = s, current = key == current }
                for _, f in ipairs({ "auctions", "items", "totalBuyout", "totalMinBid", "totalValue", "sold" }) do
                    total[f] = total[f] + Num(s[f])
                end
                if s.undercut ~= nil then
                    total.undercut = (total.undercut or 0) + Num(s.undercut)
                end
            end
        end
        table.sort(list, function(a, b)
            if a.current ~= b.current then return a.current end
            local na, nb = string.lower(a.key), string.lower(b.key)
            return na < nb
        end)
        for _, row in ipairs(list) do
            if row.snap.undercut == nil and Num(row.snap.auctions) > 0 and total.undercut ~= nil then
                total.undercutPartial = true
            end
            if row.snap.undercutPartial then total.undercutPartial = true end
        end
        return list, total
    end

    function AH.PostedUndercutText(s)
        if s.undercut == nil then return "|cff8b93a3-|r" end
        local n = Num(s.undercut)
        local text = tostring(n)
        if n > 0 then return "|cffff5555" .. text .. "|r" end
        return "|cffe6e6e6" .. text .. "|r"
    end

    function AH.PrintPostedSummary()
        local list, total = AH.PostedSummary()
        if #list == 0 then
            AH.Print("No posted auctions recorded yet. Open the Auction House on a character to record them.")
            return
        end
        AH.Print("Posted auctions per character (as of each character's last update):")
        for _, row in ipairs(list) do
            local s = row.snap
            local u = s.undercut == nil and "-" or tostring(s.undercut)
            AH.Print(AH.PostedClassText(s) .. (row.current and " (you)" or "") .. ": " ..
                Num(s.auctions) .. " auctions, " .. Num(s.items) .. " items, total " ..
                AH.FormatMoney(s.totalValue) .. ", undercut " .. u .. ", updated " .. AH.FormatAge(s.updated))
        end
        local u = total.undercut == nil and "-" or tostring(total.undercut)
        AH.Print("|cffffffffTotal|r: " .. total.auctions .. " auctions, " .. total.items .. " items, total " ..
            AH.FormatMoney(total.totalValue) .. ", undercut " .. u)
    end

    function AH.PostedOnEvent(event)
        if event == "AUCTION_HOUSE_SHOW" then
            ahOpen = true
            ownerReady = false
            pendingLocal = false
            pendingCancels = {}
            if GetOwnerAuctionItems then GetOwnerAuctionItems() end
        elseif event == "AUCTION_HOUSE_CLOSED" then
            ahOpen = false
            ownerReady = false
            pendingLocal = false
            pendingCancels = {}
        elseif event == "AUCTION_OWNED_LIST_UPDATE" then
            local open = ahOpen or (AH.IsAuctionHouseOpen and AH.IsAuctionHouseOpen())
            if not open then return end
            ahOpen = true
            ownerReady = true
            pendingLocal = false
            pendingCancels = {}
            local list = ReadOwnerNow()
            if list then AH.RecordPostedRead(list, false) end
        end
    end

    local postedEvents = CreateFrame("Frame")
    postedEvents:RegisterEvent("AUCTION_HOUSE_SHOW")
    postedEvents:RegisterEvent("AUCTION_HOUSE_CLOSED")
    postedEvents:RegisterEvent("AUCTION_OWNED_LIST_UPDATE")
    postedEvents:SetScript("OnEvent", function(_, event) AH.PostedOnEvent(event) end)
end

---------------------------------------------------------------------------
-- v3.5 Remember what vendors charge, for the Flips tab
---------------------------------------------------------------------------
function AH.RecordMerchantPrices()
    if not GetMerchantNumItems or not GetMerchantItemInfo then return end
    local db = AH.InitDB()
    if type(db.vendorBuy) ~= "table" then db.vendorBuy = {} end
    for i = 1, GetMerchantNumItems() or 0 do
        local name, _, price, quantity, _, _, extendedCost = GetMerchantItemInfo(i)
        if name and not extendedCost and (price or 0) > 0 then
            db.vendorBuy[string.lower(name)] = math.ceil(price / math.max(1, quantity or 1))
            if AH.RecordCraftVendorPrice and GetMerchantItemLink then
                local id = AH.ItemIdFromLink(GetMerchantItemLink(i))
                if id then AH.RecordCraftVendorPrice(id, db.vendorBuy[string.lower(name)]) end
            end
        end
    end
end

local merchantEvents = CreateFrame("Frame")
merchantEvents:RegisterEvent("MERCHANT_SHOW")
merchantEvents:RegisterEvent("MERCHANT_UPDATE")
merchantEvents:SetScript("OnEvent", AH.RecordMerchantPrices)
