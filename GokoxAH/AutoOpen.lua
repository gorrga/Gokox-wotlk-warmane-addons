--[[
  Auto-open helpers for GokoxAH. Kept CreateFrame-free so Lua 5.1 tests can load them.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

AH.autoOpened = false

function AH.AutoOpenEnabled()
    if AH.InitDB then AH.InitDB() end
    if type(GokoxAHDB) ~= "table" or type(GokoxAHDB.options) ~= "table" then
        return true
    end
    if GokoxAHDB.options.autoOpen == nil then
        return true
    end
    return GokoxAHDB.options.autoOpen and true or false
end

function AH.HandleAuctionHouseShow(ui)
    ui = ui or AH
    if ui.LoadCore then ui.LoadCore() end
    if not AH.AutoOpenEnabled() then
        return false
    end
    local alreadyShown = false
    if ui.IsUIShown then
        alreadyShown = ui.IsUIShown() and true or false
    elseif ui.frame and ui.frame.IsShown then
        alreadyShown = ui.frame:IsShown() and true or false
    end
    if not alreadyShown then
        AH.autoOpened = true
    end
    if ui.ShowUI then ui.ShowUI() end
    if ui.RaiseAboveAuctionFrame then ui.RaiseAboveAuctionFrame() end
    return true
end

function AH.HandleAuctionHouseClosed(ui)
    ui = ui or AH
    if AH.autoOpened then
        if ui.HideUI then ui.HideUI() end
        AH.autoOpened = false
        return true
    end
    return false
end
