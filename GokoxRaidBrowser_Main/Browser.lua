local ADDON, ns = ...
local EXPIRE, ROWS, HEIGHT = 300, 12, 18
local entries, shown = {}, {}

local RAIDS = {
    { "ICC", { "icc", "lod" } },
    { "RS", { "rs", "ruby" } },
    { "TOC", { "toc", "togc" } },
    { "VOA", { "voa" } },
    { "Ulduar", { "ulduar", "ulda", "uld" } },
    { "Naxx", { "naxx" } },
    { "Ony", { "ony", "onyxia" } },
    { "OS", { "os" } },
    { "EoE", { "eoe", "maly" } },
    { "Kara", { "kara", "karazhan" } },
    { "SWP", { "swp", "sunwell" } },
    { "BT", { "bt" } },
}

local function has(text, word)
    return text:find("%f[%a]" .. word .. "%f[%A]") ~= nil
end

-- lowest GearScore mentioned in the message, or nil
local function ParseGS(t)
    local best
    local function add(v)
        if v >= 3000 and v <= 7000 and (not best or v < best) then best = v end
    end
    t = t:gsub("%d+[%.,]?%d*%s*k%s*gold", " "):gsub("%d+[%.,]?%d*%s*k%s*g%f[%A]", " ")
    local function decimal(a, b) add(a * 1000 + b * 100) end
    t = t:gsub("%f[%d](%d)[%.,](%d)%d?%s*k", function(a, b) decimal(a, b) return " " end)
    t = t:gsub("%f[%d](%d)k(%d)", function(a, b) decimal(a, b) return " " end)
    for a, b in t:gmatch("%f[%d](%d)[%.,](%d)%s*%+") do decimal(a, b) end
    for a, b in t:gmatch("%f[%d](%d)[%.,](%d)%s*gs") do decimal(a, b) end
    for a in t:gmatch("%f[%d](%d)%s*k%f[%A]") do add(a * 1000) end
    for v in t:gmatch("%f[%d](%d%d%d%d)%f[%D]") do add(tonumber(v)) end
    return best
end

-- accepts 5800, 5.8 or 5.8k
local function MyGS(text)
    local v = tonumber((text:lower():gsub(",", "."):gsub("[%sk+]", "")))
    if not v or v <= 0 then return end
    if v < 100 then v = v * 1000 end
    return math.floor(v)
end

local function Parse(msg)
    -- drop links so achievement or item names don't count as a raid
    local t = " " .. msg:lower():gsub("|c%x+|h.-|h.-|h|r", " ") .. " "
    if has(t, "wts") or has(t, "wtb") or has(t, "recruiting") or has(t, "lfg") then return end
    local raid
    for _, r in ipairs(RAIDS) do
        for _, word in ipairs(r[2]) do
            if has(t, word) then raid = r[1] break end
        end
        if raid then break end
    end
    if not raid then return end

    local size = (t:find("%f[%d]25%f[%D]") and 25) or (t:find("%f[%d]10%f[%D]") and 10) or nil
    local heroic = has(t, "hc") or has(t, "hm") or has(t, "heroic") or t:find("%d%s*h%f[%A]") ~= nil
    local roles = {
        Tank = (t:find("tank") or has(t, "mt") or has(t, "ot")) and true,
        Heal = (t:find("heal") or t:find("%f[%a]h?pala%s+h") or has(t, "rsham") or has(t, "disc")) and true,
        DPS = (t:find("dps") or has(t, "rdd") or has(t, "mdd")) and true,
    }
    local gs, isRep = ParseGS(t), has(t, "rep")
    local explicit = has(t, "lfm") or t:find("%f[%a]lf%s*%d") or has(t, "need") or has(t, "lf")
        or t:find("looking for") or t:find("/w%f[%A]") or t:find("%f[%a]w%s+me%f[%A]")
        or has(t, "pst") or has(t, "whisper") or has(t, "inv")
    local hasRole = roles.Tank or roles.Heal or roles.DPS
    if not (explicit or gs or (size and (hasRole or isRep))) then return end
    -- "5.8k ret LF ICC" is a player looking for a raid, not a raid looking for players
    if not has(t, "lfm") then
        for _, r in ipairs(RAIDS) do
            for _, word in ipairs(r[2]) do
                if t:find("%f[%a]lf%s+" .. word .. "%f[%A]") then return end
            end
        end
    end
    return raid, size, heroic, roles, gs, isRep
end


-- lockout names as GetSavedInstanceInfo returns them (English client)
local INSTANCE = {
    ICC = "Icecrown Citadel", RS = "The Ruby Sanctum", TOC = "Trial of the Crusader",
    VOA = "Vault of Archavon", Ulduar = "Ulduar", Naxx = "Naxxramas",
    Ony = "Onyxia's Lair", OS = "The Obsidian Sanctum", EoE = "The Eye of Eternity",
    Kara = "Karazhan", SWP = "Sunwell Plateau", BT = "Black Temple",
}
local ROLES = {
    { key = "Tank", coords = { 0, 19/64, 22/64, 41/64 } },
    { key = "Heal", coords = { 20/64, 39/64, 1/64, 20/64 } },
    { key = "DPS",  coords = { 20/64, 39/64, 22/64, 41/64 } },
}
local ROLE_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"

local db = { sets = {}, use = 0 }
local raidFilter, fitOnly, search = 0, false, ""
local seen, matched, debugOn = 0, 0, false
local roleOn = {}
local sortKey, sortDown = "time", true
local selected
local rows = {}
local Update

local function Say(text) print("|cff33ccffGokox Raid Browser:|r " .. text) end

local function Current()
    local group = GetActiveTalentGroup()
    local spec, most = "", -1
    for i = 1, 3 do
        local name, _, points = GetTalentTabInfo(i, false, false, group)
        if name and points > most then spec, most = name, points end
    end
    local gs
    if type(GearScore_GetScore) == "function" then
        gs = GearScore_GetScore(UnitName("player"), "player")
    end
    if not gs or gs == 0 then gs = db.manualGS end
    return { spec = spec .. " " .. UnitClass("player"), gs = gs }, group
end

local function Profile()
    if db.use > 0 and db.sets[db.use] then return db.sets[db.use] end
    return (Current())
end

local function IsSaved(e)
    for i = 1, GetNumSavedInstances() do
        local name, _, reset, difficulty, locked, extended, _, isRaid, size = GetSavedInstanceInfo(i)
        if isRaid and (locked or extended) and reset > 0 and name == INSTANCE[e.raid]
            and (not e.size or e.size == size)
            -- only ToC has separate normal and heroic lockouts
            and (e.raid ~= "TOC" or e.heroic == (difficulty >= 3)) then
            return true
        end
    end
    return false
end

local function RaidText(e)
    return e.raid:lower() .. (e.size or "") .. (e.rep and "rep" or (e.heroic and "hc" or (e.size and "nm" or "")))
end

local function Visible(e, mine)
    if raidFilter > 0 and e.raid ~= RAIDS[raidFilter][1] then return false end
    for key in pairs(roleOn) do
        if not e.roles[key] then return false end
    end
    if fitOnly and mine.gs and e.gs and e.gs > mine.gs then return false end
    if search ~= "" then
        local text = (e.name .. " " .. RaidText(e) .. " " .. e.msg):lower()
        if not text:find(search, 1, true) then return false end
    end
    return true
end

-- window
local SOLID = "Interface\\Buttons\\WHITE8X8"
local ACCENT = { 0.25, 0.65, 1 }
local WIDTH, TOP = 440, 104

local function Flat(frame, r, g, b, a, edge)
    frame:SetBackdrop({ bgFile = SOLID, edgeFile = SOLID, edgeSize = 1 })
    frame:SetBackdropColor(r, g, b, a)
    frame:SetBackdropBorderColor(1, 1, 1, edge or 0.08)
end

local function Fill(parent, layer, r, g, b, a)
    local tex = parent:CreateTexture(nil, layer)
    tex:SetTexture(r, g, b, a)
    return tex
end

local win = CreateFrame("Frame", "LFMBrowserFrame", UIParent)
win:SetWidth(WIDTH)
win:SetHeight(402)
local function Anchor()
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 12, -12)
end
Anchor()
Flat(win, 0.06, 0.07, 0.09, 0.97, 0.12)
win:SetFrameStrata("HIGH")
win:SetClampedToScreen(true)
win:SetMovable(true)
win:EnableMouse(true)
win:EnableMouseWheel(true)
win:RegisterForDrag("LeftButton")
win:SetScript("OnDragStart", win.StartMoving)
-- not "user placed", so it opens top left again next session
win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); self:SetUserPlaced(false) end)
win:Hide()
tinsert(UISpecialFrames, "LFMBrowserFrame")

local line = Fill(win, "ARTWORK", ACCENT[1], ACCENT[2], ACCENT[3], 1)
line:SetPoint("TOPLEFT", 1, -1)
line:SetPoint("TOPRIGHT", -1, -1)
line:SetHeight(2)

local function Text(parent, font, x, y, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font)
    fs:SetPoint("TOPLEFT", x, y)
    if width then
        fs:SetWidth(width)
        fs:SetHeight(12)
        fs:SetJustifyH("LEFT")
    end
    return fs
end

local function Button(parent, label, width, point, x, y, onClick, primary)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(width)
    b:SetHeight(24)
    b:SetPoint(point, x, y)
    if primary then Flat(b, 0.12, 0.36, 0.62, 1, 0.2) else Flat(b, 0.12, 0.13, 0.17, 1) end
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("CENTER")
    b:SetFontString(fs)
    b:SetText(label)
    local glow = Fill(b, "HIGHLIGHT", 1, 1, 1, 0.08)
    glow:SetAllPoints()
    b:SetScript("OnClick", onClick)
    return b
end

local browse = CreateFrame("Frame", nil, win)
browse:SetAllPoints(win)
local status = browse:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
status:SetPoint("TOPRIGHT", -36, -13)
Button(win, "x", 20, "TOPRIGHT", -8, -8, function() win:Hide() end):SetHeight(20)

ns.win, ns.Flat, ns.Fill, ns.Text, ns.Button, ns.Say = win, Flat, Fill, Text, Button, Say
ns.pages, ns.tabs = { browse }, {}
function ns.ShowPage(index)
    ns.current = index
    if ns.OnPage then ns.OnPage(index) end
    for i, page in ipairs(ns.pages) do
        if i == index then page:Show() else page:Hide() end
        ns.tabs[i]:SetBackdropColor(i == index and 0.12 or 0.09, i == index and 0.36 or 0.1,
            i == index and 0.62 or 0.13, 1)
    end
end
function ns.AddTab(index, label)
    ns.tabs[index] = Button(win, label, 84, "TOPLEFT", 10 + (index - 1) * 88, -8, function() ns.ShowPage(index) end)
    ns.tabs[index]:SetHeight(20)
end
ns.AddTab(1, "Browser")

-- each tab has a minimum size (also its default) and a maximum
local SIZES_BY_PAGE = { { 440, 402, 900, 800 }, { 1070, 460, 1500, 900 } }
local currentPage, drag = 1, nil
ns.layouts = {}

local function Resize(width, height)
    local limit = SIZES_BY_PAGE[currentPage]
    width = math.max(limit[1], math.min(limit[3], width))
    height = math.max(limit[2], math.min(limit[4], height))
    win:SetWidth(width)
    win:SetHeight(height)
    if ns.layouts[currentPage] then ns.layouts[currentPage](width, height) end
    return width, height
end

function ns.OnPage(index)
    currentPage = index
    local size = db.size and db.size[index] or SIZES_BY_PAGE[index]
    Resize(size[1], size[2])
end

local function Cursor()
    local x, y = GetCursorPosition()
    local scale = win:GetEffectiveScale()
    return x / scale, y / scale
end

local grip = CreateFrame("Button", nil, win)
grip:SetWidth(16)
grip:SetHeight(16)
grip:SetPoint("BOTTOMRIGHT", -1, 1)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetScript("OnMouseDown", function()
    -- pin the top left corner so only the right and bottom edges move
    local left, top = win:GetLeft(), win:GetTop()
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    local x, y = Cursor()
    drag = { x = x, y = y, width = win:GetWidth(), height = win:GetHeight() }
end)
grip:SetScript("OnMouseUp", function() drag = nil end)
grip:SetScript("OnHide", function() drag = nil end)
grip:SetScript("OnUpdate", function()
    if not drag then return end
    local x, y = Cursor()
    local width, height = Resize(drag.width + x - drag.x, drag.height + drag.y - y)
    db.size = db.size or {}
    db.size[currentPage] = { width, height }
end)

local offset = 0
local function Rewind()
    offset = 0
    Update()
end

-- gear sets
Button(browse, "Save Gear", 90, "TOPLEFT", 10, -34, function()
    local set, group = Current()
    db.sets[group] = set
    Say("saved set " .. group .. ": " .. set.spec .. (set.gs and (", " .. set.gs .. " GS") or ""))
    Update()
end)
local setButton = Button(browse, "", 325, "TOPLEFT", 105, -34, function()
    -- cycle: live gear, then each saved set
    repeat db.use = (db.use + 1) % 3 until db.use == 0 or db.sets[db.use]
    Update()
end)

-- filters
Button(browse, "Raid: All", 90, "TOPLEFT", 10, -60, function(self)
    raidFilter = (raidFilter + 1) % (#RAIDS + 1)
    self:SetText("Raid: " .. (raidFilter == 0 and "All" or RAIDS[raidFilter][1]))
    Rewind()
end)
local box = CreateFrame("EditBox", "LFMBrowserSearch", browse)
box:SetWidth(230)
box:SetHeight(24)
box:SetPoint("TOPLEFT", 105, -60)
Flat(box, 0.02, 0.02, 0.03, 1, 0.15)
box:SetFontObject(GameFontHighlightSmall)
box:SetTextInsets(8, 8, 0, 0)
box:SetAutoFocus(false)
local hint = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
hint:SetPoint("LEFT", 8, 0)
hint:SetText("Search name, raid or message")
box:SetScript("OnTextChanged", function(self)
    search = self:GetText():lower()
    if search == "" then hint:Show() else hint:Hide() end
    Rewind()
end)
box:SetScript("OnEnterPressed", box.ClearFocus)
box:SetScript("OnEscapePressed", box.ClearFocus)
local fitButton = Button(browse, "GS: All", 90, "TOPRIGHT", -10, -60, function(self)
    fitOnly = not fitOnly
    self:SetText(fitOnly and "GS: Fits me" or "GS: All")
    Rewind()
end)

-- column headers: text sorts, role icons filter
local head = Fill(browse, "ARTWORK", 1, 1, 1, 0.05)
head:SetPoint("TOPLEFT", 10, -86)
head:SetWidth(420)
head:SetHeight(18)

local function Header(label, key, x, width)
    local b = CreateFrame("Button", nil, browse)
    b:SetWidth(width)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", 10 + x, -86)
    Text(b, "GameFontDisableSmall", 0, -3, width):SetText(label)
    b.home = 10 + x
    b:SetScript("OnClick", function()
        if sortKey == key then
            sortDown = not sortDown
        else
            sortKey, sortDown = key, (key == "gs" or key == "time")
        end
        Rewind()
    end)
    return b
end
Header("NAME", "name", 8, 115)
Header("GS", "gs", 128, 32)
Header("RAID", "raid", 168, 130)
local ageHeader = Header("AGE", "time", 384, 34)
local msgHeader = Text(browse, "GameFontDisableSmall", 310, -89, 100)
msgHeader:SetText("MESSAGE")
local roleButtons = {}

for i, role in ipairs(ROLES) do
    local b = CreateFrame("Button", nil, browse)
    b:SetWidth(16)
    b:SetHeight(16)
    b:SetPoint("TOPLEFT", 10 + 312 + (i - 1) * 22, -87)
    roleButtons[i] = b
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexture(ROLE_TEXTURE)
    icon:SetTexCoord(unpack(role.coords))
    icon:SetAlpha(0.35)
    b:SetScript("OnClick", function()
        roleOn[role.key] = not roleOn[role.key] or nil
        icon:SetAlpha(roleOn[role.key] and 1 or 0.35)
        Rewind()
    end)
end

local empty = browse:CreateFontString(nil, "OVERLAY", "GameFontDisable")
empty:SetPoint("TOP", 0, -TOP - 60)

-- full message of the selected ad; an edit box so it can be copied with Ctrl+C
local detail = CreateFrame("Frame", nil, browse)
detail:SetWidth(420)
detail:SetHeight(42)
detail:SetPoint("BOTTOMLEFT", 10, 36)
Flat(detail, 0.02, 0.02, 0.03, 1)
local copy = CreateFrame("EditBox", "LFMBrowserCopy", detail)
copy:SetPoint("TOPLEFT", 8, -6)
copy:SetWidth(340)
copy:SetHeight(30)
copy:SetMultiLine(true)
copy:SetMaxLetters(0)
copy:SetAutoFocus(false)
copy:SetFontObject(GameFontHighlightSmall)
local copyText = ""
local function SetCopy(text)
    if text ~= copyText then
        copyText = text
        copy:SetText(text)
        copy:ClearFocus()
    end
end
local function SelectAll()
    copy:SetFocus()
    copy:HighlightText()
end
copy:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
copy:SetScript("OnMouseUp", SelectAll)
copy:SetScript("OnEscapePressed", copy.ClearFocus)
copy:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
-- typing over the message puts it back
copy:SetScript("OnTextChanged", function(self)
    if self:GetText() ~= copyText then self:SetText(copyText); self:HighlightText() end
end)

-- used by the Copy button and by the key set under Key Bindings
function GokoxRB_Copy()
    if not (selected and entries[selected]) then
        Say("click a raid first.")
        return
    end
    win:Show()
    ns.ShowPage(1)
    Update()
    SelectAll()
    Say("message selected, press Ctrl+C (Esc to leave).")
end
Button(detail, "Copy", 56, "RIGHT", -6, 0, GokoxRB_Copy)

local function Plain(msg)
    return (msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|H.-|h", ""):gsub("|h", ""):gsub("|r", ""))
end

local function Whisper(e)
    ChatFrame_OpenChat("/w " .. e.name .. " ")
end

local RESEND_WAIT = 5 -- seconds, so a double click can't get you muted

-- whisper spec and GS; allowed again for the same player after a short wait
local function SendInfo(e, invite)
    local mine = Profile()
    if not mine.gs then
        Say("no GearScore found. Type /mrb gs 5400 (or install GearScoreLite).")
        return
    end
    local wait = e.sentAt and math.ceil(e.sentAt + RESEND_WAIT - GetTime()) or 0
    if wait > 0 then
        Say("wait " .. wait .. "s before messaging " .. e.name .. " again.")
        return
    end
    local text = string.format("%s, %.1fk GS", mine.spec, mine.gs / 1000)
    if invite then text = "Inv " .. RaidText(e) .. ": " .. text end
    local link = ns.BestAchievement(e.raid, e.size)
    -- chat messages are limited to 255 characters
    if link and #text + #link < 255 then text = text .. " " .. link end
    SendChatMessage(text, "WHISPER", nil, e.name)
    e.sentAt = GetTime()
    e.sent = (e.sent or 0) + 1
    Update()
end

local function Message(e) SendInfo(e, false) end
local function Join(e) SendInfo(e, true) end

local MAX_ROWS = 34
for i = 1, MAX_ROWS do
    local row = CreateFrame("Button", nil, browse)
    row:SetWidth(420)
    row:SetHeight(HEIGHT)
    row:SetPoint("TOPLEFT", 10, -TOP - (i - 1) * HEIGHT)
    row.back = Fill(row, "BACKGROUND", 1, 1, 1, 0)
    row.back:SetAllPoints()
    local glow = Fill(row, "HIGHLIGHT", 1, 1, 1, 0.07)
    glow:SetAllPoints()
    row.mark = Fill(row, "ARTWORK", ACCENT[1], ACCENT[2], ACCENT[3], 1)
    row.mark:SetPoint("TOPLEFT")
    row.mark:SetPoint("BOTTOMLEFT")
    row.mark:SetWidth(3)
    row.name = Text(row, "GameFontNormalSmall", 8, -3, 115)
    row.gs = Text(row, "GameFontNormalSmall", 128, -3, 32)
    row.raid = Text(row, "GameFontNormalSmall", 168, -3, 130)
    row.age = Text(row, "GameFontDisableSmall", 384, -3, 34)
    row.msg = Text(row, "GameFontHighlightSmall", 300, -3, 100)
    row.icons = {}
    for j, role in ipairs(ROLES) do
        local icon = row:CreateTexture(nil, "ARTWORK")
        icon:SetWidth(14)
        icon:SetHeight(14)
        icon:SetPoint("TOPLEFT", 313 + (j - 1) * 22, -2)
        icon:SetTexture(ROLE_TEXTURE)
        icon:SetTexCoord(unpack(role.coords))
        row.icons[role.key] = icon
    end
    row:SetScript("OnClick", function(self)
        selected = self.entry.name
        Update()
    end)
    row:SetScript("OnDoubleClick", function(self) Whisper(self.entry) end)
    row:SetScript("OnEnter", function(self)
        local e = self.entry
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(e.name)
        GameTooltip:AddLine(e.msg, 1, 1, 1, 1)
        if IsSaved(e) then GameTooltip:AddLine("You are saved to this raid.", 1, 0.2, 0.2) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = row
end

ns.layouts[1] = function(width, height)
    local extra = width - 440
    ROWS = math.floor((height - 186) / HEIGHT)
    setButton:SetWidth(width - 115)
    box:SetWidth(width - 210)
    head:SetWidth(width - 20)
    detail:SetWidth(width - 20)
    copy:SetWidth(width - 100)
    ageHeader:ClearAllPoints()
    ageHeader:SetPoint("TOPLEFT", ageHeader.home + extra, -86)
    for i, b in ipairs(roleButtons) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", 10 + 312 + extra + (i - 1) * 22, -87)
    end
    -- wider windows show the message itself in the list
    local showMsg = extra >= 80
    if showMsg then msgHeader:Show() else msgHeader:Hide() end
    for _, row in ipairs(rows) do
        row:SetWidth(width - 20)
        row.age:ClearAllPoints()
        row.age:SetPoint("TOPLEFT", 384 + extra, -3)
        for j, role in ipairs(ROLES) do
            local icon = row.icons[role.key]
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", 313 + extra + (j - 1) * 22, -2)
        end
        row.msg:SetWidth(math.max(1, extra))
        if showMsg then row.msg:Show() else row.msg:Hide() end
    end
    Update()
end

win:SetScript("OnMouseWheel", function(self, delta)
    offset = math.max(0, math.min(offset - delta * 3, #shown - ROWS))
    Update()
end)

local function WithSelected(action)
    return function()
        local e = selected and entries[selected]
        if e then action(e) else Say("click a row first.") end
    end
end
Button(browse, "Send Message", 136, "BOTTOMLEFT", 10, 8, WithSelected(Message))
Button(browse, "Join", 136, "BOTTOM", 0, 8, WithSelected(Join), true)
Button(browse, "Clear", 136, "BOTTOMRIGHT", -10, 8, function()
    wipe(entries)
    selected = nil
    Rewind()
end)

local function SortValue(e)
    if sortKey == "name" then return e.name end
    if sortKey == "raid" then return RaidText(e) end
    if sortKey == "gs" then return e.gs or 0 end
    return e.time
end

function Update()
    local now, mine = GetTime(), Profile()
    wipe(shown)
    for name, e in pairs(entries) do
        if now - e.time > EXPIRE then
            entries[name] = nil
        elseif Visible(e, mine) then
            tinsert(shown, e)
        end
    end
    table.sort(shown, function(a, b)
        local x, y = SortValue(a), SortValue(b)
        if x == y then return a.name < b.name end
        if sortDown then return x > y end
        return x < y
    end)

    setButton:SetText((db.use == 0 and "Active" or ("Set " .. db.use)) .. ": " .. mine.spec
        .. (mine.gs and string.format(" %.1fk", mine.gs / 1000) or ""))

    offset = math.max(0, math.min(offset, #shown - ROWS))
    status:SetText(seen .. " lines, " .. matched .. " ads")
    if #shown > 0 then empty:SetText("")
    elseif next(entries) then empty:SetText("All ads are hidden by your filters.")
    else empty:SetText("Listening to chat. New raid ads will appear here.") end
    local pick = selected and entries[selected]
    SetCopy(pick and Plain(pick.msg) or "Click a raid, then press Copy.")
    for i, row in ipairs(rows) do
        local e = i <= ROWS and shown[i + offset]
        row.entry = e or nil
        if e then
            local color = e.class and RAID_CLASS_COLORS[e.class]
            row.name:SetText(e.name)
            if color then row.name:SetTextColor(color.r, color.g, color.b)
            else row.name:SetTextColor(1, 0.82, 0) end
            row.gs:SetText(e.gs and string.format("%.1f", e.gs / 1000) or "-")
            if mine.gs and e.gs and e.gs > mine.gs then row.gs:SetTextColor(1, 0.3, 0.3)
            else row.gs:SetTextColor(1, 0.82, 0) end
            row.raid:SetText(RaidText(e) .. (e.sent and (" (sent" .. (e.sent > 1 and (" x" .. e.sent) or "") .. ")") or ""))
            row.msg:SetText(Plain(e.msg))
            if IsSaved(e) then row.raid:SetTextColor(1, 0.15, 0.15)
            else row.raid:SetTextColor(0.2, 1, 1) end
            for key, icon in pairs(row.icons) do
                if e.roles[key] then icon:Show() else icon:Hide() end
            end
            row.age:SetText(math.floor(now - e.time) .. "s")
            if e.name == selected then
                row.back:SetTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.18)
                row.mark:Show()
            else
                row.back:SetTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0)
                row.mark:Hide()
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

local elapsedTotal = 0
win:SetScript("OnUpdate", function(self, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal >= 1 then elapsedTotal = 0; Update() end
end)
win:SetScript("OnShow", function() RequestRaidInfo(); Update() end)

-- one chat line, live or replayed from the loader's buffer
local function Ingest(msg, author, guid, when)
    seen = seen + 1
    local raid, size, heroic, roles, gs, rep = Parse(msg)
    if not raid then
        if debugOn then Say("skipped " .. author .. ": " .. msg) end
        return
    end
    matched = matched + 1
    local class
    if guid and guid ~= "" then class = select(2, GetPlayerInfoByGUID(guid)) end
    local old = entries[author]
    entries[author] = { name = author, msg = msg, raid = raid, size = size, heroic = heroic,
        roles = roles, gs = gs, rep = rep, class = class, time = when or GetTime(),
        sent = old and old.raid == raid and old.sent or nil, sentAt = old and old.sentAt }
end

local listener = CreateFrame("Frame")
listener:RegisterEvent("ADDON_LOADED")
listener:RegisterEvent("UPDATE_INSTANCE_INFO")
listener:RegisterEvent("CHAT_MSG_CHANNEL")
listener:RegisterEvent("CHAT_MSG_YELL")
listener:RegisterEvent("CHAT_MSG_SAY")
listener:SetScript("OnEvent", function(self, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON then return end
        GokoxRaidBrowserDB = GokoxRaidBrowserDB or {}
        db = GokoxRaidBrowserDB
        db.sets = db.sets or {}
        db.use = 0
        ns.OnPage(ns.current or 1)
        -- take over from the loader: replay what it kept, then stop it listening
        local stub = GokoxRaidBrowserStub
        if stub then
            seen = stub.seen or 0
            for _, line in ipairs(stub.buffer or {}) do
                Ingest(line.msg, line.author, line.guid, line.time)
            end
            stub.buffer, stub.loaded = nil, true
            if stub.frame then stub.frame:UnregisterAllEvents() end
        end
        return
    end
    if event ~= "UPDATE_INSTANCE_INFO" then
        local msg, author = ...
        Ingest(msg, author, (select(12, ...)))
    end
    if win:IsShown() then Update() end
end)

function GokoxRaidBrowser_Slash(input)
    if input:lower() == "check" then
        ns.CheckSpells()
        ns.CheckAchievements()
        return
    elseif input:lower() == "reset" then
        db.size = nil
        Anchor()
        ns.OnPage(ns.current or 1)
        return
    elseif input:lower() == "debug" then
        debugOn = not debugOn
        Say("debug " .. (debugOn and "on: skipped chat lines will be printed." or "off."))
        return
    elseif input:lower() == "test" then
        entries.TestLeader = { name = "TestLeader", msg = "LFM ICC 25 HC need tank and heals 5.8k",
            raid = "ICC", size = 25, heroic = true, roles = { Tank = true, Heal = true },
            gs = 5800, time = GetTime() }
        win:Show()
        Update()
        return
    end
    local value = input:lower():match("^gs%s+(.+)")
    if value then
        db.manualGS = MyGS(value)
        Say("GearScore set to " .. (db.manualGS or "none") .. ".")
        if win:IsShown() then Update() end
    elseif win:IsShown() then
        win:Hide()
    else
        win:Show()
    end
end
