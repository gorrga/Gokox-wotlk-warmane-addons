-- Small loader: the window loads the first time you type the command.
SLASH_GOKOXAUTOSPAM1 = "/gas"
SLASH_GOKOXAUTOSPAM2 = "/gokoxautospam"
SlashCmdList.GOKOXAUTOSPAM = function(msg)
    if not GokoxAutoSpamUI then
        local loaded, reason = LoadAddOn("GokoxAutoSpam_UI")
        if not loaded then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff5555Gokox Auto Spam:|r could not load: " .. tostring(reason))
            return
        end
    end
    if msg == "stop" then GokoxAutoSpamUI.Stop() else GokoxAutoSpamUI.Toggle() end
end
