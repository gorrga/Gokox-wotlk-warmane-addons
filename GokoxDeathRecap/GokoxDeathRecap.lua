-- Small loader: the window and its code load only when first needed.
local function window()
    if not GokoxDeathRecapUI then
        local loaded, reason = LoadAddOn("GokoxDeathRecap_UI")
        if not loaded then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff5555Gokox Death Recap:|r could not load the window: "
                .. tostring(reason))
        end
    end
    return GokoxDeathRecapUI
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_DEAD")
loader:SetScript("OnEvent", function()
    local ui = window()
    if ui then ui.OnDeath() end
end)

SLASH_GOKOXTESTDEATH1 = "/testdeath"
SlashCmdList.GOKOXTESTDEATH = function()
    local ui = window()
    if ui then ui.Test() end
end

SLASH_GOKOXDEATHRECAP1 = "/gdr"
SlashCmdList.GOKOXDEATHRECAP = function(msg)
    local ui = window()
    if not ui then return end
    if msg == "reset" then ui.Reset() else ui.Last() end
end
