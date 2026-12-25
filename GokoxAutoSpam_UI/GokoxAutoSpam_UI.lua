local MIN_SECONDS = 10 -- faster than this risks a server mute
local GAP = 1.5        -- pause between two channels
local BOX = { bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }

local function say(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff5555Gokox Auto Spam:|r " .. msg)
end

local function db()
    GokoxAutoSpamDB = GokoxAutoSpamDB or {}
    local d = GokoxAutoSpamDB
    d.text = d.text or ""
    d.seconds = d.seconds or 60
    d.channels = d.channels or {}
    return d
end

local function skin(f, r, g, b)
    f:SetBackdrop(BOX)
    f:SetBackdropColor(r, g, b, 0.96)
    f:SetBackdropBorderColor(0.28, 0.28, 0.32, 1)
    return f
end

local function label(parent, text, x, y, font)
    local s = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
    s:SetPoint("TOPLEFT", x, y)
    s:SetText(text)
    return s
end

local function button(parent, width, text, r, g, b)
    local btn = skin(CreateFrame("Button", nil, parent), r, g, b)
    btn:SetWidth(width)
    btn:SetHeight(22)
    btn.text = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    btn.text:SetPoint("CENTER")
    btn.text:SetText(text)
    local glow = btn:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    glow:SetTexture(1, 1, 1, 0.12)
    return btn
end

local frame = skin(CreateFrame("Frame", "GokoxAutoSpamFrame", UIParent), 0.05, 0.05, 0.07)
frame:SetWidth(420)
frame:SetPoint("CENTER", 0, 60)
frame:SetFrameStrata("HIGH")
frame:SetMovable(true)
frame:EnableMouse(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame:Hide()
tinsert(UISpecialFrames, "GokoxAutoSpamFrame")

label(frame, "Gokox Auto Spam", 10, -10, "GameFontNormalLarge")
local close = button(frame, 22, "X", 0.35, 0.06, 0.06)
close:SetPoint("TOPRIGHT", -8, -6)
close:SetScript("OnClick", function() frame:Hide() end)

-- message
label(frame, "Message", 10, -40)
local textBox = skin(CreateFrame("Frame", nil, frame), 0.09, 0.09, 0.12)
textBox:SetWidth(400)
textBox:SetHeight(72)
textBox:SetPoint("TOPLEFT", 10, -54)
textBox:EnableMouse(true)

local input = CreateFrame("EditBox", nil, textBox)
input:SetMultiLine(true)
input:SetMaxLetters(255)
input:SetAutoFocus(false)
input:SetFontObject(ChatFontNormal)
input:SetPoint("TOPLEFT", 6, -6)
input:SetWidth(388)
input:SetHeight(60)
input:SetScript("OnEscapePressed", input.ClearFocus)
input:SetScript("OnEnterPressed", input.ClearFocus)
input:SetScript("OnTextChanged", function(self) db().text = self:GetText() end)
textBox:SetScript("OnMouseDown", function() input:SetFocus() end)
-- shift-click an item to put its link in the message
hooksecurefunc("ChatEdit_InsertLink", function(link)
    if link and input:HasFocus() then input:Insert(link) end
end)

-- interval
label(frame, "Repeat every", 10, -138)
local secondsBox = skin(CreateFrame("Frame", nil, frame), 0.09, 0.09, 0.12)
secondsBox:SetWidth(60)
secondsBox:SetHeight(22)
secondsBox:SetPoint("TOPLEFT", 90, -132)
local seconds = CreateFrame("EditBox", nil, secondsBox)
seconds:SetNumeric(true)
seconds:SetMaxLetters(5)
seconds:SetAutoFocus(false)
seconds:SetFontObject(ChatFontNormal)
seconds:SetPoint("TOPLEFT", 6, -2)
seconds:SetPoint("BOTTOMRIGHT", -6, 2)
seconds:SetScript("OnEscapePressed", seconds.ClearFocus)
seconds:SetScript("OnEnterPressed", seconds.ClearFocus)
seconds:SetScript("OnTextChanged", function(self) db().seconds = tonumber(self:GetText()) or 0 end)
label(frame, "seconds (at least " .. MIN_SECONDS .. ")", 156, -138, "GameFontDisableSmall")

label(frame, "Send to", 10, -168)
local start = button(frame, 400, "Start", 0.08, 0.33, 0.18)
local status = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")

-- channel toggles: the basic chats plus every channel you have joined
local toggles = {}
local function channelList()
    local list = {
        { key = "SAY", name = "Say" }, { key = "YELL", name = "Yell" }, { key = "PARTY", name = "Party" },
        { key = "RAID", name = "Raid" }, { key = "GUILD", name = "Guild" },
    }
    local joined = { GetChannelList() } -- id, name, id, name, ...
    for i = 1, #joined, 2 do
        list[#list + 1] = { key = "#" .. joined[i + 1], name = joined[i] .. ". " .. joined[i + 1] }
    end
    return list
end

local function paint(btn)
    if db().channels[btn.key] then
        btn:SetBackdropColor(0.08, 0.33, 0.18, 1)
        btn.text:SetText("|cff40ff40" .. btn.name .. "|r")
    else
        btn:SetBackdropColor(0.11, 0.11, 0.15, 1)
        btn.text:SetText("|cff888888" .. btn.name .. "|r")
    end
end

local function refresh()
    local list = channelList()
    for i, channel in ipairs(list) do
        local btn = toggles[i]
        if not btn then
            btn = button(frame, 130, "", 0.11, 0.11, 0.15)
            btn:SetScript("OnClick", function(self)
                db().channels[self.key] = not db().channels[self.key] or nil
                paint(self)
            end)
            toggles[i] = btn
        end
        btn.key, btn.name = channel.key, channel.name
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 10 + ((i - 1) % 3) * 135, -184 - math.floor((i - 1) / 3) * 26)
        paint(btn)
        btn:Show()
    end
    for i = #list + 1, #toggles do toggles[i]:Hide() end
    local bottom = 184 + math.ceil(#list / 3) * 26 + 8
    start:ClearAllPoints()
    start:SetPoint("TOPLEFT", 10, -bottom)
    status:ClearAllPoints()
    status:SetPoint("TOP", 0, -bottom - 30)
    frame:SetHeight(bottom + 50)
end

-- sending: this timer keeps running while the window is closed
local timer = CreateFrame("Frame")
timer:Hide()
local queue, wait, pause = {}, 0, 0

local function send(key, text)
    if key:sub(1, 1) == "#" then
        local id = GetChannelName(key:sub(2))
        if id and id > 0 then SendChatMessage(text, "CHANNEL", nil, id) end
    elseif (key == "PARTY" and GetNumPartyMembers() == 0) or (key == "RAID" and GetNumRaidMembers() == 0)
        or (key == "GUILD" and not IsInGuild()) then
        return -- not in that group right now
    else
        SendChatMessage(text, key)
    end
end

local function message()
    return (db().text:gsub("[\r\n]+", " "))
end

local function stop()
    if not timer:IsShown() then return end
    timer:Hide()
    start.text:SetText("Start")
    start:SetBackdropColor(0.08, 0.33, 0.18, 1)
    status:SetText("Stopped")
    say("stopped.")
end

local function begin()
    if not message():find("%S") then say("type a message first.") return end
    if not next(db().channels) then say("pick at least one channel.") return end
    input:ClearFocus()
    seconds:ClearFocus()
    db().seconds = math.max(MIN_SECONDS, db().seconds)
    seconds:SetText(db().seconds)
    queue, wait, pause = {}, 0, 0 -- first message goes out right away
    start.text:SetText("Stop")
    start:SetBackdropColor(0.35, 0.06, 0.06, 1)
    timer:Show()
    say("started, every " .. db().seconds .. " seconds. /gas stop to end.")
end

timer:SetScript("OnUpdate", function(_, dt)
    wait, pause = wait - dt, pause - dt
    if wait <= 0 then
        queue = {}
        for _, channel in ipairs(channelList()) do
            if db().channels[channel.key] then queue[#queue + 1] = channel.key end
        end
        wait = math.max(MIN_SECONDS, db().seconds)
    end
    if queue[1] and pause <= 0 then
        local text = message()
        if text:find("%S") then send(table.remove(queue, 1), text) end
        pause = GAP
    end
    status:SetText("Next message in " .. math.ceil(wait) .. "s")
end)

start:SetScript("OnClick", function()
    if timer:IsShown() then stop() else begin() end
end)

frame:SetScript("OnShow", function()
    input:SetText(db().text)
    seconds:SetText(db().seconds)
    refresh()
end)
frame:RegisterEvent("CHANNEL_UI_UPDATE") -- you joined or left a channel
frame:SetScript("OnEvent", function(self) if self:IsShown() then refresh() end end)

GokoxAutoSpamUI = {
    Stop = stop,
    Toggle = function() if frame:IsShown() then frame:Hide() else frame:Show() end end,
}
