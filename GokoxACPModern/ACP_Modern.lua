-- Dark table-style skin, search bar and memory readouts for Addon Control Panel.
-- Loaded after ACP.xml, so every frame referenced here already exists.
if not ACP then return end

-- Change the look here
local THEME = {
	bg     = { 0.04, 0.05, 0.08, 0.96 },
	panel  = { 0.09, 0.10, 0.14, 1 },
	header = { 0.16, 0.18, 0.27, 1 },
	border = { 0.30, 0.32, 0.38, 1 },
	accent = { 0.85, 0.22, 0.22 }, -- progress bar
	hover  = { 0.35, 0.45, 0.75 },
	green  = { 0.10, 0.36, 0.22, 1 },
	red    = { 0.45, 0.07, 0.07, 1 },
	line   = { 1, 1, 1, 0.07 },
}
local TEXT_SEARCH  = "Search addons..."
local TEXT_NOMATCH = "No addons match"
local MEMORY_REFRESH = 5 -- seconds between rescans while the panel is open
local ROWS = 20

local frame = ACP_AddonList
local scroll = ACP_AddonList_ScrollFrame
local query = ""
local filter -- nil (all), "memory", "enabled", "loaded" or "disabled"
local cards = {}
local setFilter -- defined with the search code below
local rows = {}

local function flat(f, color)
	f:SetBackdrop({
		bgFile = "Interface\\Buttons\\WHITE8X8",
		edgeFile = "Interface\\Buttons\\WHITE8X8",
		edgeSize = 1,
	})
	f:SetBackdropColor(unpack(color or THEME.panel))
	f:SetBackdropBorderColor(unpack(THEME.border))
end

local function solid(parent, layer, r, g, b, a)
	local t = parent:CreateTexture(nil, layer)
	t:SetTexture(r, g, b, a or 1)
	return t
end

local function place(f, point, x, y, w, h)
	f:ClearAllPoints()
	f:SetPoint(point, frame, point, x, y)
	if w then f:SetWidth(w) end
	if h then f:SetHeight(h) end
end

local function hide(region)
	if region then region:SetAlpha(0) end
end

local function skinButton(b, color)
	local name = b:GetName()
	for _, part in ipairs({ "Left", "Middle", "Right" }) do
		hide(_G[name .. part])
	end
	hide(b:GetNormalTexture())
	hide(b:GetPushedTexture())
	hide(b:GetDisabledTexture())
	flat(b, color)
	local hl = solid(b, "HIGHLIGHT", THEME.hover[1], THEME.hover[2], THEME.hover[3], 0.30)
	hl:SetAllPoints(b)
	b:SetHighlightTexture(hl)
end

local function skinCheck(cb)
	local normal = cb:GetNormalTexture()
	normal:SetTexture(0.20, 0.20, 0.23, 1)
	hide(cb:GetPushedTexture())
	local mark = cb:GetCheckedTexture()
	mark:SetTexture(1, 0.82, 0, 1)
	mark:ClearAllPoints()
	mark:SetPoint("TOPLEFT", cb, "TOPLEFT", 3, -3)
	mark:SetPoint("BOTTOMRIGHT", cb, "BOTTOMRIGHT", -3, 3)
end

local function formatMemory(kb)
	if kb >= 1024 then
		return string.format("%.2f MiB", kb / 1024)
	end
	return string.format("%.0f KiB", kb)
end

---------------------------------------------------------------- Window
for _, region in ipairs({ frame:GetRegions() }) do
	if region:GetObjectType() == "Texture" then region:Hide() end
end
frame:SetWidth(720)
frame:SetHeight(614)
frame:SetHitRectInsets(0, 0, 0, 0)
flat(frame, THEME.bg)

local function label(parent, font, point, x, y)
	local text = parent:CreateFontString(nil, "OVERLAY", font)
	text:SetPoint(point, parent, point, x, y)
	return text
end

-- Header: small grey caption, then character and sort mode
ACP_AddonListHeaderTitle:ClearAllPoints()
ACP_AddonListHeaderTitle:SetPoint("TOPLEFT", frame, "TOPLEFT", 12, -8)
ACP_AddonListHeaderTitle:SetFontObject(GameFontDisableSmall)

local subtitle = label(frame, "GameFontNormal", "TOPLEFT", 12, -23)
local _, class = UnitClass("player")
local c = RAID_CLASS_COLORS[class]
local who = string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, UnitName("player"))

local close = ACP_AddonListCloseButton
hide(close:GetNormalTexture())
hide(close:GetPushedTexture())
hide(close:GetHighlightTexture())
place(close, "TOPRIGHT", -8, -10, 22, 22)
flat(close, THEME.red)
label(close, "GameFontNormal", "CENTER", 0, 0):SetText("X")

skinButton(ACP_AddonList_ReloadUI, THEME.green)
place(ACP_AddonList_ReloadUI, "TOPRIGHT", -36, -10, 120, 22)

-- Stat boxes
local function card(index, key, caption, tip, r, g, b)
	local box = CreateFrame("Button", "ACP_AddonListCard" .. key, frame)
	place(box, "TOPLEFT", 12 + (index - 1) * 136, -44, 130, 46)
	flat(box)
	local hl = solid(box, "HIGHLIGHT", THEME.hover[1], THEME.hover[2], THEME.hover[3], 0.18)
	hl:SetAllPoints(box)
	local value = label(box, "GameFontNormalLarge", "TOP", 0, -7)
	value:SetTextColor(r, g, b)
	local text = label(box, "GameFontDisableSmall", "BOTTOM", 0, 7)
	text:SetText(caption)
	box:SetScript("OnClick", function() setFilter(key) end)
	box:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(tip)
		GameTooltip:AddLine("Click again to show all addons.", 0.6, 0.6, 0.6)
		GameTooltip:Show()
	end)
	box:SetScript("OnLeave", function() GameTooltip:Hide() end)
	cards[key] = { box = box, value = value, text = text, color = { r, g, b } }
	return value
end
local cardMemory   = card(1, "memory", "Addon memory", "Loaded addons, heaviest first", 1, 0.55, 0.1)
local cardEnabled  = card(2, "enabled", "Enabled", "Show only enabled addons", 0.1, 1, 0.1)
local cardLoaded   = card(3, "loaded", "Loaded", "Show only loaded addons", 1, 0.65, 0.35)
local cardDisabled = card(4, "disabled", "Disabled", "Show only disabled addons", 1, 0.3, 0.3)

-- Enabled progress bar
label(frame, "GameFontNormalSmall", "TOPLEFT", 14, -96):SetText("Addons enabled")
local percent = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
percent:SetPoint("TOPRIGHT", frame, "TOPLEFT", 556, -96)

local track = solid(frame, "BORDER", unpack(THEME.line))
track:SetPoint("TOPLEFT", 12, -110)
track:SetWidth(544)
track:SetHeight(3)
local fill = solid(frame, "ARTWORK", unpack(THEME.accent))
fill:SetPoint("TOPLEFT", 12, -110)
fill:SetHeight(3)

---------------------------------------------------------------- Search and sort
place(ACP_AddonListCollapseAll, "TOPLEFT", 12, -122)

local dropdown = ACP_AddonListSortDropDown
for _, part in ipairs({ "Left", "Middle", "Right" }) do
	hide(_G["ACP_AddonListSortDropDown" .. part])
end
UIDropDownMenu_SetWidth(dropdown, 130)
place(dropdown, "TOPRIGHT", 4, -116)
local dropBg = CreateFrame("Frame", nil, frame)
dropBg:SetPoint("TOPLEFT", dropdown, "TOPLEFT", 16, -2)
dropBg:SetWidth(148)
dropBg:SetHeight(24)
dropBg:SetFrameLevel(math.max(dropdown:GetFrameLevel() - 1, 0))
flat(dropBg)

local search = CreateFrame("EditBox", "ACP_AddonListSearch", frame)
place(search, "TOPLEFT", 34, -118, 514, 24)
search:SetAutoFocus(false)
search:SetFontObject(ChatFontNormal)
search:SetTextInsets(8, 24, 0, 0)
search:SetMaxLetters(60)
flat(search)

local hint = label(search, "GameFontDisable", "LEFT", 8, 0)
hint:SetText(TEXT_SEARCH)

local clear = CreateFrame("Button", nil, search)
clear:SetPoint("RIGHT", -4, 0)
clear:SetWidth(18)
clear:SetHeight(18)
label(clear, "GameFontDisable", "CENTER", 0, 0):SetText("x")
clear:SetScript("OnClick", function()
	search:SetText("")
	search:ClearFocus()
end)
clear:Hide()

---------------------------------------------------------------- Table
local head = solid(frame, "BORDER", unpack(THEME.header))
head:SetPoint("TOPLEFT", 8, -148)
head:SetWidth(704)
head:SetHeight(19)
label(frame, "GameFontNormalSmall", "TOPLEFT", 86, -152):SetText("Addon")
label(frame, "GameFontNormalSmall", "TOPLEFT", 416, -152):SetText("Status")
local memoryHead = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
memoryHead:SetPoint("TOPRIGHT", frame, "TOPLEFT", 682, -152)
memoryHead:SetText("Memory")

local empty = label(frame, "GameFontDisable", "TOP", 0, -190)
empty:SetText(TEXT_NOMATCH)
empty:Hide()

scroll:ClearAllPoints()
scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 44, -170)
scroll:SetWidth(644)
scroll:SetHeight(398)
hide(ACP_AddonList_ScrollFrameTop)
hide(ACP_AddonList_ScrollFrameMiddle)
hide(ACP_AddonList_ScrollFrameBottom)

for i = 1, ROWS do
	local name = "ACP_AddonListEntry" .. i
	local row = _G[name]
	row:SetWidth(640)
	if i == 1 then place(row, "TOPLEFT", 44, -170) end

	local divider = solid(row, "BACKGROUND", unpack(THEME.line))
	divider:SetPoint("TOPLEFT", row, "BOTTOMLEFT", -36, -1)
	divider:SetWidth(680)
	divider:SetHeight(1)
	local hl = solid(row, "HIGHLIGHT", THEME.hover[1], THEME.hover[2], THEME.hover[3], 0.20)
	hl:SetAllPoints(row)

	_G[name .. "Title"]:SetWidth(300)
	_G[name .. "Status"]:SetWidth(110)
	local memory = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	memory:SetPoint("RIGHT", row, "RIGHT", -2, 0)
	memory:SetWidth(70)
	memory:SetJustifyH("RIGHT")

	skinCheck(_G[name .. "Enabled"])
	skinButton(_G[name .. "LoadNow"])
	rows[i] = {
		row = row, memory = memory,
		check = _G[name .. "Enabled"],
		status = _G[name .. "Status"],
	}
end

---------------------------------------------------------------- Footer
local function footerButton(b, point, bx, w)
	skinButton(b)
	place(b, point, bx, 10, w, 24)
end
footerButton(ACP_AddonListSetButton, "BOTTOMLEFT", 12, 70)
footerButton(ACP_AddonListDisableAll, "BOTTOMLEFT", 90, 120)
footerButton(ACP_AddonListEnableAll, "BOTTOMLEFT", 218, 120)
footerButton(ACP_AddonListBottomClose, "BOTTOMRIGHT", -12, 90)

local recurse = ACP_AddonList_NoRecurse
skinCheck(recurse)
recurse:SetWidth(16)
recurse:SetHeight(16)
recurse:ClearAllPoints()
recurse:SetPoint("LEFT", ACP_AddonListEnableAll, "RIGHT", 10, 0)

---------------------------------------------------------------- Memory
local warned
local function updateStats()
	for i = 1, ROWS do
		local r = rows[i]
		local addon = r.row.addon
		local loaded = addon and IsAddOnLoaded(addon)
		local kb = loaded and GetAddOnMemoryUsage(addon)
		-- Blizzard modules are not tracked by the game and report 0
		r.memory:SetText(kb and kb > 0 and formatMemory(kb) or "")
		-- the original leaves the status of a normally running addon empty
		if loaded and (r.status:GetText() or "") == "" then
			r.status:SetText("|cff00ff00Loaded|r")
		end
	end

	local count, enabledCount, loadedCount, sum = GetNumAddOns(), 0, 0, 0
	for i = 1, count do
		local _, _, _, enabled = GetAddOnInfo(i)
		if enabled then enabledCount = enabledCount + 1 end
		if IsAddOnLoaded(i) then
			loadedCount = loadedCount + 1
			sum = sum + GetAddOnMemoryUsage(i)
		end
	end
	if sum == 0 and loadedCount > 0 then
		-- per-addon figures are unavailable: show the whole UI's Lua memory
		cardMemory:SetText(formatMemory(collectgarbage("count")))
		cards.memory.text:SetText("All UI memory")
		for i = 1, ROWS do
			local addon = rows[i].row.addon
			rows[i].memory:SetText(addon and IsAddOnLoaded(addon) and "n/a" or "")
		end
		if not warned then
			warned = true
			local culprit
			for _, fn in ipairs({ "UpdateAddOnMemoryUsage", "GetAddOnMemoryUsage" }) do
				local secure, by = issecurevariable(fn)
				if not secure then culprit = by end
			end
			ACP:Print("The game reports no per-addon memory. " .. (culprit
				and ("Memory functions were replaced by: " .. culprit)
				or "No addon was found replacing the memory functions."))
		end
	else
		cardMemory:SetText(formatMemory(sum))
		cards.memory.text:SetText("Addon memory")
	end
	cardEnabled:SetText(enabledCount .. "/" .. count)
	cardLoaded:SetText(loadedCount)
	cardDisabled:SetText(count - enabledCount)

	local share = count > 0 and enabledCount / count or 0
	percent:SetText(string.format("%.0f%%", share * 100))
	fill:SetWidth(math.max(544 * share, 1))

	local sorter = ACP_Data and ACP_Data.sorter or ""
	subtitle:SetText(who .. "  |cffffffff-|r  " .. sorter)
end

local function rescanMemory()
	UpdateAddOnMemoryUsage()
	updateStats()
end

---------------------------------------------------------------- Search
local function plain(text)
	return (text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
end

local function passes(index)
	if not filter then return true end
	if filter == "loaded" or filter == "memory" then return IsAddOnLoaded(index) end
	local _, _, _, enabled = GetAddOnInfo(index)
	if filter == "enabled" then return enabled end
	return not enabled
end

local originalRebuild = ACP.RebuildSortedAddonList
function ACP:RebuildSortedAddonList()
	if query == "" and not filter then
		return originalRebuild(self)
	end

	-- Look at every installed addon, including those in collapsed groups
	local found, key, size = {}, {}, {}
	for i = 1, GetNumAddOns() do
		local name, title = GetAddOnInfo(i)
		local shown = plain(title or name)
		if passes(i) and (query == "" or shown:find(query, 1, true) or plain(name):find(query, 1, true)) then
			table.insert(found, i)
			key[i] = shown
			size[i] = filter == "memory" and GetAddOnMemoryUsage(i) or 0
		end
	end
	table.sort(found, function(a, b)
		if size[a] ~= size[b] then return size[a] > size[b] end
		return key[a] < key[b]
	end)

	local list = self.sortedAddonList
	for k in pairs(list) do list[k] = nil end
	for i, index in ipairs(found) do list[i] = index end
end

local function refilter()
	FauxScrollFrame_SetOffset(scroll, 0)
	ACP_AddonList_ScrollFrameScrollBar:SetValue(0)
	ACP:RebuildSortedAddonList()
	ACP:AddonList_OnShow()
end

local function paintCards()
	for key, card in pairs(cards) do
		if key == filter then
			card.box:SetBackdropColor(unpack(THEME.header))
			card.box:SetBackdropBorderColor(unpack(card.color))
		else
			card.box:SetBackdropColor(unpack(THEME.panel))
			card.box:SetBackdropBorderColor(unpack(THEME.border))
		end
	end
end

function setFilter(key)
	if not ACP_Data then return end
	if filter == key then filter = nil else filter = key end
	if filter == "memory" then UpdateAddOnMemoryUsage() end
	paintCards()
	refilter()
end

local originalRefresh = ACP.AddonList_OnShow
function ACP:AddonList_OnShow(...)
	originalRefresh(self, ...)
	for i = 1, ROWS do
		local r = rows[i]
		local child = query == "" and not filter and r.check:GetWidth() < 20
		r.check:ClearAllPoints()
		r.check:SetPoint("LEFT", r.row, "LEFT", child and 24 or 8, 0)
		r.check:SetWidth(14)
		r.check:SetHeight(14)
	end
	if (query ~= "" or filter) and #self.sortedAddonList == 0 then
		empty:Show()
	else
		empty:Hide()
	end
	updateStats()
end

search:SetScript("OnTextChanged", function(self)
	local text = self:GetText()
	if text == "" then hint:Show() clear:Hide() else hint:Hide() clear:Show() end

	local newQuery = strtrim(text):lower()
	if newQuery == query or not ACP_Data then return end
	query = newQuery

	refilter()
end)
search:SetScript("OnEscapePressed", function(self)
	self:SetText("")
	self:ClearFocus()
end)
search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

local watcher = CreateFrame("Frame", "ACP_AddonListWatcher", frame)
local elapsed = 0
watcher:SetScript("OnShow", function()
	elapsed = 0
	rescanMemory()
end)
watcher:SetScript("OnUpdate", function(_, dt)
	elapsed = elapsed + dt
	if elapsed >= MEMORY_REFRESH then
		elapsed = 0
		rescanMemory()
	end
end)
watcher:SetScript("OnHide", function()
	search:SetText("")
	search:ClearFocus()
	if filter then setFilter(filter) end
end)
