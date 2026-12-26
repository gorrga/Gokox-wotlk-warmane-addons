local MAX_ROWS = 14
local ROW_HEIGHT = 21
local lastRecap

local function say(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffff5555Gokox Death Recap:|r " .. msg)
end

local function newer(death, best)
    return death and death.timeod and (not best or death.timeod > best.timeod)
end

local function allSets()
    local list = {}
    if not Skada then return list end
    if Skada.current then list[#list + 1] = Skada.current end
    if Skada.last then list[#list + 1] = Skada.last end
    for _, set in ipairs(Skada.sets or {}) do list[#list + 1] = set end
    return list
end

-- A player's newest death in any fight Skada still has.
local function findDeath(name, since)
    local best, class
    for _, set in ipairs(allSets()) do
        local actor = set.actors and set.actors[name]
        if actor then
            class = class or actor.class
            for _, death in ipairs(actor.deathlog or {}) do
                if death.timeod and death.timeod >= (since or 0) and newer(death, best) then best = death end
            end
        end
    end
    return best, class
end

-- Copy Skada's entry, because Skada recycles its tables between fights.
local function snapshot(death)
    local recap = { when = death.timeod, maxhp = death.hpm or 0, events = {} }
    local entries = {}
    for _, e in ipairs(death.log or {}) do entries[#entries + 1] = e end
    table.sort(entries, function(a, b) return a.time < b.time end)

    local deathTime = death.time or (entries[#entries] and entries[#entries].time) or 0
    for i = math.max(1, #entries - MAX_ROWS + 1), #entries do
        local e = entries[i]
        -- Skada stores spells as "id.school", with a leading "-" for DoTs/HoTs.
        local spellid = e.id and tonumber(string.match(tostring(e.id), "^%-?(%d+)"))
        local spell, _, icon
        if spellid then spell, _, icon = GetSpellInfo(spellid) end
        recap.events[#recap.events + 1] = {
            ago = e.time - deathTime, spell = spell or "Unknown", icon = icon, src = e.src,
            amt = e.amt, hp = e.hp, ovk = e.ovk, abs = e.abs, res = e.res, blo = e.blo,
            crit = e.cri, aura = e.aur, removed = e.rem,
        }
    end
    return recap
end

GokoxDeathRecapUI = {} -- called by the loader

local testPlayers -- filled by /testdeath, nil for real data
local current    -- name of the player on screen

local function color(texture, r, g, b, a) texture:SetTexture(r, g, b, a or 1) end

local function panel(parent, r, g, b, a)
    local f = CreateFrame("Frame", nil, parent)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(r, g, b, a or 1)
    f:SetBackdropBorderColor(0.28, 0.28, 0.32, 1)
    return f
end

local function label(parent, font, justify)
    local text = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    text:SetJustifyH(justify or "LEFT")
    return text
end

local function flatButton(parent, width, text, r, g, b)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetWidth(width)
    btn:SetHeight(22)
    btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    btn:SetBackdropColor(r, g, b, 1)
    btn:SetBackdropBorderColor(r * 2, g * 2, b * 2, 1)
    btn.text = label(btn, "GameFontHighlightSmall", "CENTER")
    btn.text:SetPoint("CENTER")
    btn.text:SetText(text)
    local glow = btn:CreateTexture(nil, "HIGHLIGHT")
    glow:SetAllPoints()
    color(glow, 1, 1, 1, 0.12)
    return btn
end

local frame = panel(UIParent, 0.05, 0.05, 0.07, 0.94)
_G.GokoxDeathRecapFrame = frame
frame:SetWidth(740)
frame:SetPoint("CENTER", 0, 80)
frame:SetFrameStrata("HIGH")
frame:SetMovable(true)
frame:EnableMouse(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame:Hide()
tinsert(UISpecialFrames, "GokoxDeathRecapFrame") -- Esc closes it

local caption = label(frame, "GameFontDisableSmall")
caption:SetPoint("TOPLEFT", 10, -8)
local title = label(frame, "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 10, -24)

local close = flatButton(frame, 22, "X", 0.35, 0.06, 0.06)
close:SetPoint("TOPRIGHT", -8, -6)
close:SetScript("OnClick", function() frame:Hide() end)
local change = flatButton(frame, 110, "Change player", 0.08, 0.33, 0.18)
change:SetPoint("RIGHT", close, "LEFT", -6, 0)
local skadaButton = flatButton(frame, 110, "Open in Skada", 0.22, 0.22, 0.28)
skadaButton:SetPoint("RIGHT", change, "LEFT", -6, 0)

local boxes = {}
for i, name in ipairs({ "Damage taken", "Healing received", "Overkill", "Soaked", "Max health" }) do
    local box = panel(frame, 0.09, 0.09, 0.12)
    box:SetWidth(100)
    box:SetHeight(44)
    box:SetPoint("TOPLEFT", 10 + (i - 1) * 106, -48)
    box.value = label(box, "GameFontNormal", "CENTER")
    box.value:SetPoint("TOP", 0, -8)
    local caption2 = label(box, "GameFontDisableSmall", "CENTER")
    caption2:SetPoint("BOTTOM", 0, 7)
    caption2:SetText(name)
    boxes[i] = box.value
end
local died = label(frame)
died:SetPoint("TOPLEFT", 546, -64)

-- title, default width in pixels (at the default window width), justify
local COLUMNS = {
    { "Time", 54, "RIGHT" }, { "Spell", 226 }, { "Source", 170 },
    { "Amount", 90, "RIGHT" }, { "Detail", 130 }, { "Health", 50, "RIGHT" },
}
local DEFAULT_WIDTH, PAD, GAP, MIN_COLUMN = 740, 10, 8, 40
local TOP = 102 -- where the table header starts

local function db() -- saved between sessions
    GokoxDeathRecapDB = GokoxDeathRecapDB or {}
    return GokoxDeathRecapDB
end

-- Column widths are stored as shares of the table, so they follow the window size.
local function shares()
    local d = db()
    if not d.columns or #d.columns ~= #COLUMNS then
        d.columns = {}
        for i, col in ipairs(COLUMNS) do d.columns[i] = col[2] / (DEFAULT_WIDTH - 2 * PAD) end
    end
    return d.columns
end

local function cell(parent, col, font)
    local text = label(parent, font, col[3])
    text:SetHeight(14)
    return text
end

local function strip(y, r, g, b, a)
    local row = CreateFrame("Frame", nil, frame)
    row:SetHeight(ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 1, y)
    row:SetPoint("TOPRIGHT", -1, y)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    color(bg, r, g, b, a)
    return row
end

local header = strip(-TOP, 0.16, 0.17, 0.24, 1)
header.cells = {}
for c, col in ipairs(COLUMNS) do
    header.cells[c] = cell(header, col, "GameFontNormalSmall")
    header.cells[c]:SetText(col[1])
end

local rows = {}
for i = 1, MAX_ROWS do
    local shade = (i % 2 == 0) and 0.11 or 0.075
    local row = strip(-TOP - i * ROW_HEIGHT, shade, shade, shade + 0.02, 0.9)
    row.cells = {}
    for c, col in ipairs(COLUMNS) do row.cells[c] = cell(row, col) end
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(16)
    row.icon:SetHeight(16)
    rows[i] = row
end

local dividers = {}

local function place(row, c, x, width)
    local text = row.cells[c]
    if c == 2 then -- the spell column also holds the icon
        if row.icon then
            row.icon:ClearAllPoints()
            row.icon:SetPoint("LEFT", x, 0)
        end
        x, width = x + 20, width - 20
    end
    text:ClearAllPoints()
    text:SetPoint("LEFT", x, 0)
    text:SetWidth(math.max(1, width - GAP))
end

local function layout()
    local total, x = frame:GetWidth() - 2 * PAD, PAD
    for c, share in ipairs(shares()) do
        local width = share * total
        place(header, c, x, width)
        for _, row in ipairs(rows) do place(row, c, x, width) end
        x = x + width
        if dividers[c] then
            dividers[c]:ClearAllPoints()
            dividers[c]:SetPoint("CENTER", header, "LEFT", x - GAP / 2, 0)
        end
    end
end

local function cursorX() return GetCursorPosition() / frame:GetEffectiveScale() end

local function stopDrag(self) self:SetScript("OnUpdate", nil) end

-- Dragging a divider moves width between the two columns next to it.
for c = 1, #COLUMNS - 1 do
    local handle = CreateFrame("Frame", nil, header)
    handle:SetWidth(10)
    handle:SetHeight(ROW_HEIGHT)
    handle:EnableMouse(true)
    local line = handle:CreateTexture(nil, "OVERLAY")
    line:SetWidth(1)
    line:SetHeight(ROW_HEIGHT - 6)
    line:SetPoint("CENTER")
    color(line, 0.5, 0.5, 0.6, 1)
    handle:SetScript("OnEnter", function() color(line, 1, 0.82, 0, 1) end)
    handle:SetScript("OnLeave", function() color(line, 0.5, 0.5, 0.6, 1) end)
    handle:SetScript("OnMouseDown", function(self)
        local widths = shares()
        local startX, left, right = cursorX(), widths[c], widths[c + 1]
        self:SetScript("OnUpdate", function()
            local total = frame:GetWidth() - 2 * PAD
            local low = math.min(0, MIN_COLUMN / total - left)
            local high = math.max(0, right - MIN_COLUMN / total)
            local move = math.max(low, math.min(high, (cursorX() - startX) / total))
            widths[c], widths[c + 1] = left + move, right - move
            layout()
        end)
    end)
    handle:SetScript("OnMouseUp", stopDrag)
    handle:SetScript("OnHide", stopDrag)
    dividers[c] = handle
end

local empty = label(frame, "GameFontDisable", "CENTER")
empty:SetPoint("TOP", 0, -132)

local function short(n)
    n = math.abs(n or 0)
    if n >= 1000 then return string.format("%.1fk", n / 1000) end
    return tostring(math.floor(n))
end

local function amount(e)
    if e.aura then return "|cffb060ff" .. (e.removed and "faded" or "applied") .. "|r" end
    local amt = e.amt or 0
    if amt < 0 then return "|cffff4040-" .. short(amt) .. "|r" end
    if amt > 0 then return "|cff40ff40+" .. short(amt) .. "|r" end
    return "|cffffa0000|r"
end

local function detail(e)
    local parts = {}
    if e.crit then parts[#parts + 1] = "|cffff8040crit|r" end
    if e.ovk then parts[#parts + 1] = "|cffc0a000" .. short(e.ovk) .. " over|r" end
    local soaked = (e.abs or 0) + (e.res or 0) + (e.blo or 0)
    if soaked > 0 then parts[#parts + 1] = "|cffffa000" .. short(soaked) .. " soaked|r" end
    return table.concat(parts, " ")
end

local function className(class)
    return class and ((LOCALIZED_CLASS_NAMES_MALE or {})[class] or class)
end

local function classHex(class)
    local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if not c then return "ffffffff" end
    return string.format("ff%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
end

local picker -- the player list, built below
local events, maxhp, offset = {}, 0, 0 -- offset: rows scrolled up from the death

local more = label(frame, "GameFontDisableSmall")
more:SetPoint("BOTTOMLEFT", PAD, 5)

local function draw()
    local fit = math.floor((frame:GetHeight() - TOP - 20) / ROW_HEIGHT) - 1
    fit = math.max(1, math.min(MAX_ROWS, fit))
    local hidden = math.max(0, #events - fit)
    offset = math.max(0, math.min(offset, hidden))
    for i, row in ipairs(rows) do
        local e = i <= fit and events[hidden - offset + i]
        if e then
            local cells = row.cells
            cells[1]:SetText(string.format("%.1fs", e.ago))
            cells[2]:SetText(e.spell)
            cells[3]:SetText("|cffaaaaaa" .. (e.src or "") .. "|r")
            cells[4]:SetText(amount(e))
            cells[5]:SetText(detail(e))
            cells[6]:SetText(maxhp > 0 and e.hp and string.format("%d%%", e.hp / maxhp * 100) or "")
            row.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            row:Show()
        else
            row:Hide()
        end
    end
    more:SetText(hidden > 0 and "Scroll with the mouse wheel to see all events" or "")
end

local function show(name, recap, class)
    current = name
    caption:SetText(testPlayers and "TEST DATA - DEATH RECAP" or "DEATH RECAP")
    local text = "|c" .. classHex(class) .. name .. "|r"
    if class then text = text .. "  -  " .. className(class) end
    title:SetText(text)

    events, maxhp, offset = recap and recap.events or {}, recap and recap.maxhp or 0, 0
    local damage, healing, overkill, soaked = 0, 0, 0, 0
    for _, e in ipairs(events) do
        local amt = e.amt or 0
        if amt < 0 then damage = damage - amt else healing = healing + amt end
        overkill = overkill + (e.ovk or 0)
        soaked = soaked + (e.abs or 0) + (e.res or 0) + (e.blo or 0)
    end
    boxes[1]:SetText("|cffff4040" .. short(damage) .. "|r")
    boxes[2]:SetText("|cff40ff40" .. short(healing) .. "|r")
    boxes[3]:SetText(short(overkill))
    boxes[4]:SetText(short(soaked))
    boxes[5]:SetText(short(recap and recap.maxhp or 0))
    died:SetText(recap and ("Died at " .. date("%H:%M:%S", recap.when)) or "")

    empty:SetText(#events == 0 and "No death recorded for this player." or "")
    -- fit the list until you size the window yourself
    frame:SetHeight(db().height or (TOP + 20 + (math.max(#events, 3) + 1) * ROW_HEIGHT))
    layout()
    draw()
    frame:Show()
end

local function showPlayer(name)
    if testPlayers and testPlayers[name] then
        local p = testPlayers[name]
        show(name, p.death and snapshot(p.death), p.class)
    else
        local death, class = findDeath(name)
        if not class then class = select(2, UnitClass(name)) end
        show(name, death and snapshot(death), class)
    end
end

-- Everyone in your group plus every player Skada has in its fights.
local function playerList()
    local found, list = {}, {}
    local function add(name, class)
        if not name or found[name] then return end
        local entry = { name = name, class = class }
        found[name] = entry
        list[#list + 1] = entry
    end
    if testPlayers then
        for name, p in pairs(testPlayers) do add(name, p.class); found[name].dead = p.death ~= nil end
    else
        local raid = GetNumRaidMembers()
        for i = 1, raid do add((UnitName("raid" .. i)), select(2, UnitClass("raid" .. i))) end
        if raid == 0 then
            for i = 1, GetNumPartyMembers() do add((UnitName("party" .. i)), select(2, UnitClass("party" .. i))) end
        end
        add((UnitName("player")), select(2, UnitClass("player")))
        for _, set in ipairs(allSets()) do
            for name, actor in pairs(set.actors or {}) do
                if not actor.enemy and actor.class and actor.class ~= "PET" then add(name, actor.class) end
            end
        end
        for _, entry in ipairs(list) do entry.dead = findDeath(entry.name) ~= nil end
    end
    table.sort(list, function(a, b)
        if a.dead ~= b.dead then return a.dead == true end
        return a.name < b.name
    end)
    return list
end

picker = panel(frame, 0.05, 0.05, 0.07, 0.98)
picker:SetPoint("TOPRIGHT", change, "BOTTOMRIGHT", 28, -4)
picker:SetFrameStrata("DIALOG")
picker:EnableMouse(true)
picker:Hide()
local hint = label(picker, "GameFontDisableSmall")
hint:SetPoint("TOPLEFT", 8, -7)
hint:SetText("Players with a death are listed first")
local names = {}

local function fillPicker()
    local list = playerList()
    local columns = math.max(2, math.ceil(#list / 15))
    local perColumn = math.ceil(#list / columns)
    for i, entry in ipairs(list) do
        local btn = names[i]
        if not btn then
            btn = flatButton(picker, 120, "", 0.11, 0.11, 0.15)
            btn:SetHeight(20)
            btn:SetScript("OnClick", function(self)
                picker:Hide()
                showPlayer(self.player)
            end)
            names[i] = btn
        end
        local col, line = math.floor((i - 1) / perColumn), (i - 1) % perColumn
        btn:ClearAllPoints()
        btn:SetPoint("TOPLEFT", 6 + col * 124, -22 - line * 22)
        btn.player = entry.name
        btn.text:SetText(entry.dead and ("|c" .. classHex(entry.class) .. entry.name .. "|r")
            or ("|cff666666" .. entry.name .. "|r"))
        btn:Show()
    end
    for i = #list + 1, #names do names[i]:Hide() end
    picker:SetWidth(8 + columns * 124)
    picker:SetHeight(28 + perColumn * 22)
end

change:SetScript("OnClick", function()
    if picker:IsShown() then picker:Hide() else fillPicker(); picker:Show() end
end)
frame:SetScript("OnHide", function() picker:Hide() end)

frame:SetResizable(true)
frame:SetMinResize(680, TOP + 20 + 4 * ROW_HEIGHT)
frame:SetMaxResize(1400, 800)
frame:SetWidth(db().width or DEFAULT_WIDTH)
frame:SetHeight(db().height or 425)
frame:EnableMouseWheel(true)
frame:SetScript("OnMouseWheel", function(_, delta)
    offset = offset + delta
    draw()
end)
frame:SetScript("OnSizeChanged", function()
    layout()
    draw()
end)

local grip = CreateFrame("Button", nil, frame)
grip:SetWidth(16)
grip:SetHeight(16)
grip:SetPoint("BOTTOMRIGHT", -2, 2)
grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
grip:SetScript("OnMouseUp", function()
    frame:StopMovingOrSizing()
    db().width, db().height = frame:GetWidth(), frame:GetHeight()
end)

function GokoxDeathRecapUI.Reset()
    db().width, db().height, db().columns = nil, nil, nil
    frame:SetWidth(DEFAULT_WIDTH)
    frame:SetHeight(425)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", 0, 80)
    layout()
    draw()
end

local function openSkada()
    if not (Skada and Skada.GetModes) then return end
    for _, mode in ipairs(Skada:GetModes()) do
        if mode.moduleName == "Deaths" then
            local win = Skada:GetWindows()[1]
            if win then
                win:SetSelectedSet("current")
                win:DisplayMode(mode)
            end
            return
        end
    end
    say("Skada's Deaths module is turned off.")
end

skadaButton:SetScript("OnClick", openSkada)

-- Skada may log the death a moment after the game does, so check for a few seconds.
local watcher = CreateFrame("Frame")
local since, elapsed, waited = 0, 0, 0
watcher:Hide()
watcher:SetScript("OnUpdate", function(self, dt)
    elapsed = elapsed + dt
    if elapsed < 0.5 then return end
    waited, elapsed = waited + elapsed, 0
    local me = UnitName("player")
    local death, class = findDeath(me, since)
    if death then
        self:Hide()
        testPlayers = nil
        lastRecap = snapshot(death)
        picker:Hide()
        show(me, lastRecap, class or select(2, UnitClass("player")))
    elseif waited >= 10 then
        self:Hide()
        say("Skada recorded no death. Check that Skada and its Deaths module are on.")
    end
end)

function GokoxDeathRecapUI.OnDeath()
    since, elapsed, waited = time() - 3, 0, 0
    watcher:Show()
end

function GokoxDeathRecapUI.Test()
    local now = 100
    local function death(hits)
        return { timeod = time(), time = now, hpm = 25000, log = hits }
    end
    local me = UnitName("player")
    testPlayers = {
        [me] = { class = select(2, UnitClass("player")), death = death({
            { id = "6603.1", src = "Test Boss", amt = -6200, hp = 25000, time = now - 4.2 },
            { id = "2061.2", src = "Test Healer", amt = 5400, hp = 18800, time = now - 3.1 },
            { id = "-348.4", src = "Test Warlock", amt = -2100, hp = 24200, time = now - 2.0 },
            { id = "133.4", src = "Test Mage", amt = -11800, hp = 22100, time = now - 1.1, cri = true, abs = 1500 },
            { id = "6603.1", src = "Test Boss", amt = -14000, hp = 10300, time = now, ovk = 3700 },
        }) },
        ["Testmage"] = { class = "MAGE", death = death({
            { id = "133.4", src = "Test Boss", amt = -9000, hp = 17000, time = now - 1.5 },
            { id = "6603.1", src = "Test Boss", amt = -12000, hp = 8000, time = now, ovk = 4000 },
        }) },
        ["Testpriest"] = { class = "PRIEST" },
    }
    picker:Hide()
    showPlayer(me)
end

function GokoxDeathRecapUI.Last()
    testPlayers = nil
    picker:Hide()
    if lastRecap then
        show(UnitName("player"), lastRecap, select(2, UnitClass("player")))
    else
        showPlayer(UnitName("player"))
    end
end
