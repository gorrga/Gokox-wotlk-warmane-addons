-- Tiny always-on part of Gokox Raid Browser. It keeps the last few raid-looking chat
-- lines and loads the real window (GokoxRaidBrowser_Main) the first time you ask for it.
local MAIN = "GokoxRaidBrowser_Main"
local CAP, KEEP = 100, 300 -- lines kept, and how many seconds they stay useful

local stub = { buffer = {}, seen = 0 }
GokoxRaidBrowserStub = stub

local PATTERNS = {}
for _, word in ipairs({ "icc", "lod", "rs", "ruby", "toc", "togc", "voa", "ulduar", "ulda", "uld", "naxx",
    "ony", "onyxia", "os", "eoe", "maly", "kara", "karazhan", "swp", "sunwell", "bt" }) do
    PATTERNS[#PATTERNS + 1] = "%f[%a]" .. word .. "%f[%A]"
end

local function RaidLike(msg)
    msg = msg:lower()
    for i = 1, #PATTERNS do
        if msg:find(PATTERNS[i]) then return true end
    end
end

local frame = CreateFrame("Frame")
stub.frame = frame
frame:RegisterEvent("CHAT_MSG_CHANNEL")
frame:RegisterEvent("CHAT_MSG_YELL")
frame:RegisterEvent("CHAT_MSG_SAY")
frame:SetScript("OnEvent", function(self, event, msg, author, ...)
    stub.seen = stub.seen + 1
    if not msg or #msg > 255 or not RaidLike(msg) then return end
    local buffer, now = stub.buffer, GetTime()
    buffer[#buffer + 1] = { msg = msg, author = author, guid = (select(10, ...)), time = now }
    while #buffer > CAP or (buffer[1] and now - buffer[1].time > KEEP) do
        table.remove(buffer, 1)
    end
end)

function GokoxRaidBrowser_Load()
    if IsAddOnLoaded(MAIN) then return true end
    local ok, reason = LoadAddOn(MAIN)
    if not ok then
        print("|cff33ccffGokox Raid Browser:|r could not load the window (" .. tostring(reason)
            .. "). Check that GokoxRaidBrowser_Main is in your AddOns folder.")
    end
    return ok and true or false
end

SLASH_GOKOXRB1 = "/mrb"
SLASH_GOKOXRB2 = "/gokox"
SlashCmdList["GOKOXRB"] = function(input)
    if GokoxRaidBrowser_Load() and GokoxRaidBrowser_Slash then GokoxRaidBrowser_Slash(input or "") end
end

BINDING_HEADER_GOKOXRB = "Gokox Raid Browser"
BINDING_NAME_GOKOXRB_COPY = "Copy selected raid message"
