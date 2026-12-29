--[[
  Sellable bag filtering for WotLK 3.3.5a.
  No C_Item.IsBound: classify hidden GameTooltip lines instead.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

local function Lower(s)
    return string.lower(tostring(s or ""))
end

function AH.TooltipLineIsBound(text)
    if not text or text == "" then return false end
    if ITEM_SOULBOUND and text == ITEM_SOULBOUND then return true end
    if ITEM_BIND_QUEST and text == ITEM_BIND_QUEST then return true end
    if ITEM_CONJURED and text == ITEM_CONJURED then return true end
    if ITEM_ACCOUNTBOUND and text == ITEM_ACCOUNTBOUND then return true end
    if ITEM_BNETACCOUNTBOUND and text == ITEM_BNETACCOUNTBOUND then return true end
    local low = Lower(text)
    if low == "soulbound" then return true end
    if low == "quest item" then return true end
    if low == "conjured item" then return true end
    if string.find(low, "bind to account", 1, true) or string.find(low, "binds to account", 1, true) then return true end
    if string.find(low, "soulbound", 1, true) then return true end
    return false
end

function AH.TooltipLinesAreBound(lines)
    for _, text in ipairs(lines or {}) do
        if AH.TooltipLineIsBound(text) then
            return true
        end
    end
    return false
end

function AH.TooltipLinesAreBoE(lines)
    local boe = ITEM_BIND_ON_EQUIP or "Binds when equipped"
    for _, text in ipairs(lines or {}) do
        if text == boe or Lower(text) == "binds when equipped" then
            return true
        end
    end
    return false
end

-- info: { link, locked, count, damaged, tooltipLines, itemType, rarity }
function AH.IsAuctionableBagItem(info)
    info = info or {}
    if not info.link or info.link == "" then return false, "empty" end
    if info.locked then return false, "locked" end
    if (tonumber(info.count) or 0) <= 0 then return false, "empty" end
    if info.damaged then return false, "damaged" end
    if AH.TooltipLinesAreBound(info.tooltipLines) then return false, "bound" end
    if info.itemType == "Quest" then return false, "quest" end
    return true
end

function AH.ReadBagTooltipLines(tip, prefix)
    local lines = {}
    if not tip then return lines end
    prefix = prefix or (tip.GetName and tip:GetName()) or "GokoxAHBagScanTip"
    local n = tip.NumLines and tip:NumLines() or 0
    for i = 1, n do
        local fs = _G[prefix .. "TextLeft" .. i]
        local text = fs and fs.GetText and fs:GetText()
        if text and text ~= "" then
            lines[#lines + 1] = text
        end
    end
    return lines
end
