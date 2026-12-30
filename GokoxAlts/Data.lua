-- Gokox Alts: event-driven, local cross-character snapshots for WoW 3.3.5a.
GokoxAlts = GokoxAlts or {}
local A = GokoxAlts
A.VERSION = "1.0.1"

local function Now() return time and time() or 0 end
A.Now = Now
local function On(v) return v == true or v == 1 end
local function Text(v) return tostring(v or "") end
local function SortedKeys(t)
    local keys = {}
    for k in pairs(t or {}) do keys[#keys + 1] = k end
    table.sort(keys)
    return keys
end

function A.InitDB()
    if type(GokoxAltsDB) ~= "table" then GokoxAltsDB = {} end
    local db = GokoxAltsDB
    if type(db.characters) ~= "table" then db.characters = {} end
    return db
end

function A.CurrentKey()
    local name = UnitName and UnitName("player")
    local realm = GetRealmName and GetRealmName()
    if not name or name == "" or name == UNKNOWN or not realm or realm == "" then return nil end
    return realm .. ":" .. name
end

function A.Current()
    local key = A.CurrentKey()
    if not key then return nil end
    local db = A.InitDB()
    local c = db.characters[key]
    if type(c) ~= "table" then c = {}; db.characters[key] = c end
    c.name = UnitName("player")
    c.realm = GetRealmName()
    if UnitClass then c.className, c.class = UnitClass("player") end
    if UnitFactionGroup then c.faction = UnitFactionGroup("player") end
    if UnitLevel then c.level = UnitLevel("player") end
    c.lastSeen = Now()
    return c
end

-- Lua 5.1 has no grouping modifier for string.format.
function A.Gold(copper)
    if copper == nil then return "--" end
    local n = math.max(0, math.floor(tonumber(copper) or 0))
    local whole = math.floor(n / 10000)
    local g = tostring(whole)
    local out = ""
    while #g > 3 do
        out = "," .. string.sub(g, -3) .. out
        g = string.sub(g, 1, -4)
    end
    return g .. out .. "g " .. string.format("%02ds", math.floor((n % 10000) / 100))
end

function A.Age(stamp, now)
    stamp = tonumber(stamp)
    if not stamp or stamp <= 0 then return "Not recorded" end
    local sec = math.max(0, (now or Now()) - stamp)
    if sec < 60 then return "just now" end
    if sec < 3600 then return math.floor(sec / 60) .. "m ago" end
    if sec < 86400 then return math.floor(sec / 3600) .. "h ago" end
    return math.floor(sec / 86400) .. "d ago"
end

function A.Remaining(stamp, now)
    local sec = math.max(0, (tonumber(stamp) or 0) - (now or Now()))
    if sec == 0 then return "Expired" end
    if sec >= 86400 then return math.floor(sec / 86400) .. "d " .. math.floor(sec % 86400 / 3600) .. "h" end
    if sec >= 3600 then return math.floor(sec / 3600) .. "h " .. math.floor(sec % 3600 / 60) .. "m" end
    return math.max(1, math.ceil(sec / 60)) .. "m"
end

function A.RecordMoney()
    local c = A.Current()
    if c and GetMoney then c.gold, c.goldAt = GetMoney(), Now() end
end

function A.RecordRaids()
    if not GetNumSavedInstances or not GetSavedInstanceInfo then return end
    local c = A.Current()
    if not c then return end
    local count = GetNumSavedInstances()
    if type(count) ~= "number" then return end
    local now, rows = Now(), {}
    for i = 1, count do
        local name, id, reset, difficulty, locked, extended, _, isRaid, size, difficultyName = GetSavedInstanceInfo(i)
        -- The 3.3.5a API explicitly supplies locked, isRaid and raid maxPlayers.
        if name and (On(locked) or On(extended)) and (On(isRaid) or (isRaid == nil and (tonumber(size) or 0) >= 10)) and tonumber(reset) and reset > 0 then
            local d = tonumber(difficulty) or 0
            local heroic = d == 3 or d == 4
            -- Older Wrath clients can pass size through difficulty: 1/3=10, 2/4=25.
            local n = tonumber(size)
            if not n or n == 0 then n = (d == 1 or d == 3) and 10 or ((d == 2 or d == 4) and 25 or nil) end
            rows[#rows + 1] = { name=name, id=id, difficulty=d, size=n, heroic=heroic,
                difficultyName=difficultyName, extended=On(extended), expires=now+reset }
        end
    end
    c.raids, c.raidsAt = rows, now
end

function A.ActiveRaids(c, now)
    local list = {}
    now = now or Now()
    for _, row in ipairs(c and c.raids or {}) do
        if (tonumber(row.expires) or 0) > now then list[#list + 1] = row end
    end
    table.sort(list, function(x,y)
        if x.expires ~= y.expires then return x.expires < y.expires end
        if x.name ~= y.name then return x.name < y.name end
        return (x.size or 0) < (y.size or 0)
    end)
    return list
end

function A.RaidLabel(row)
    if row.size and row.difficulty and row.difficulty >= 1 and row.difficulty <= 4 then
        return row.name .. " " .. row.size .. (row.heroic and "H" or "N")
    end
    return row.name .. (row.difficultyName and (" (" .. row.difficultyName .. ")") or "")
end

function A.RecordCurrencies()
    if not GetCurrencyListSize or not GetCurrencyListInfo then return end
    local c = A.Current()
    if not c then return end
    local size = GetCurrencyListSize()
    if type(size) ~= "number" or size == 0 then return end
    local rows, visible = {}, false
    local collapsed = false
    for i = 1, size do
        local name, header, expanded, _, _, amount, icon = GetCurrencyListInfo(i)
        if On(header) then
            if not On(expanded) then collapsed=true end
        elseif name and name ~= "" and type(amount) == "number" then
            rows[#rows+1] = {name=name,count=amount,icon=icon}
            visible=true
        end
    end
    if visible or not collapsed then
        table.sort(rows, function(x,y)
            local a,b = string.lower(x.name), string.lower(y.name)
            local ae,be = a:find("emblem",1,true) ~= nil,b:find("emblem",1,true) ~= nil
            if ae ~= be then return ae end
            return a < b
        end)
        c.currencies, c.currenciesAt, c.currencyPartial = rows, Now(), collapsed
    else
        -- Preserve old values rather than replacing a previously visible list with nothing.
        c.currencyPartial = true
    end
end

local PROFESSIONS = {
    ["Alchemy"]=true,["Blacksmithing"]=true,["Enchanting"]=true,["Engineering"]=true,
    ["Herbalism"]=true,["Inscription"]=true,["Jewelcrafting"]=true,["Leatherworking"]=true,
    ["Mining"]=true,["Skinning"]=true,["Tailoring"]=true,["Cooking"]=true,["Fishing"]=true,
    ["First Aid"]=true,
}
function A.RecordProfessions()
    if not GetNumSkillLines or not GetSkillLineInfo then return end
    local c = A.Current()
    if not c then return end
    local size = GetNumSkillLines()
    if type(size) ~= "number" or size == 0 then return end
    local rows, group, collapsed = {}, false, false
    for i=1,size do
        local name, header, expanded, rank, _, _, maxRank = GetSkillLineInfo(i)
        if On(header) then
            group = name == "Professions" or name == "Secondary Skills" or name == "Secondary Professions"
                or name == TRADE_SKILLS or name == PROFESSIONS_HEADER or name == SECONDARY_SKILLS
            if group and not On(expanded) then collapsed=true end
        elseif name and (PROFESSIONS[name] or group) and (tonumber(rank) or 0) > 0 then
            rows[#rows+1] = {name=name,rank=rank,max=tonumber(maxRank)}
        end
    end
    table.sort(rows,function(x,y) return x.name < y.name end)
    if #rows > 0 or not collapsed then
        c.professions, c.professionsAt, c.professionPartial = rows, Now(), collapsed
    else
        c.professionPartial = true
    end
end

local function AddBag(rows,bag)
    local slots = GetContainerNumSlots(bag)
    if type(slots) ~= "number" then return false end
    for i=1,slots do
        local texture, count, _, _, _, _, infoLink = GetContainerItemInfo(bag, i)
        local link = (GetContainerItemLink and GetContainerItemLink(bag, i)) or infoLink
        if not link and (texture or (tonumber(count) or 0)>0) then return false end
        if link then
            local itemId = string.match(link, "item:(%d+)")
            if itemId then
                local key = tostring(itemId)
                local item = rows[key]
                if not item then
                    item={id=tonumber(itemId),name=string.match(link,"%[(.-)%]") or ("Item "..key),count=0,link=link}
                    rows[key]=item
                end
                item.count=item.count+math.max(1, tonumber(count) or 1)
            end
        end
    end
    return true
end

function A.ReadBags(bank)
    if not GetContainerNumSlots or not GetContainerItemInfo or not GetContainerItemLink then return nil end
    local rows = {}
    if bank then
        if not A.bankOpen then return nil end
        if (GetContainerNumSlots(BANK_CONTAINER or -1) or 0)==0 then return nil end
        if not AddBag(rows, BANK_CONTAINER or -1) then return nil end
        local first=(NUM_BAG_SLOTS or 4)+1
        for bag=first, first+(NUM_BANKBAGSLOTS or 7)-1 do if not AddBag(rows,bag) then return nil end end
    else
        if (GetContainerNumSlots(0) or 0)==0 then return nil end
        for bag=0,NUM_BAG_SLOTS or 4 do
            if not AddBag(rows,bag) then return nil end
        end
    end
    return rows
end

function A.RecordInventory(bank)
    local rows = A.ReadBags(bank)
    if not rows then return end
    local c=A.Current()
    if not c then return end
    if bank then c.bank, c.bankAt=rows,Now()
    else c.bags,c.bagsAt=rows,Now() end
end

function A.Characters()
    local db = A.InitDB()
    local keys=SortedKeys(db.characters)
    local current=A.CurrentKey()
    table.sort(keys,function(x,y)
        if x==current then return y~=current end
        if y==current then return false end
        local a,b=db.characters[x],db.characters[y]
        if (a.name or "") ~= (b.name or "") then return (a.name or "") < (b.name or "") end
        return x<y
    end)
    return keys
end

function A.InventoryRows(selected,query,all)
    local characters=A.InitDB().characters
    local rows={}
    local needle=string.lower(Text(query))
    local keys=all and A.Characters() or (selected and {selected} or {})
    for _,key in ipairs(keys) do
        local c=characters[key]
        if c then
            local ids={}
            for id in pairs(c.bags or {}) do ids[id]=true end
            for id in pairs(c.bank or {}) do ids[id]=true end
            for id in pairs(ids) do
                local b,k=(c.bags or {})[id],(c.bank or {})[id]
                local item=b or k
                if item and (needle=="" or string.find(string.lower(item.name or ""),needle,1,true) or tostring(id)==needle) then
                    rows[#rows+1]={item=item,character=c.name,realm=c.realm,bags=c.bagsAt and (b and b.count or 0) or nil,
                        bank=c.bankAt and (k and k.count or 0) or nil, bagsAt=c.bagsAt,bankAt=c.bankAt}
                end
            end
        end
    end
    table.sort(rows,function(x,y)
        local a,b=string.lower(x.item.name or ""),string.lower(y.item.name or "")
        if a~=b then return a<b end
        if x.character~=y.character then return x.character<y.character end
        return (x.realm or "") < (y.realm or "")
    end)
    return rows
end

-- Burst coalescing: a timer exists only while events are waiting to be processed.
local frame=CreateFrame("Frame")
local pending,elapsed={},0
function A.Queue(kind)
    pending[kind]=true
    elapsed=0
    frame:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<0.35 then return end
        frame:SetScript("OnUpdate",nil)
        local work=pending;pending={}
        if work.money then A.RecordMoney() end
        if work.bags then A.RecordInventory(false) end
        if work.bank and A.bankOpen then A.RecordInventory(true) end
        if work.currencies then A.RecordCurrencies() end
        if work.skills then A.RecordProfessions() end
        if A.RefreshIfShown then A.RefreshIfShown() end
    end)
end

local function RequestRaid()
    if RequestRaidInfo then RequestRaidInfo() end
end
local function Snapshot()
    A.RecordMoney(); A.Queue("bags"); A.Queue("currencies"); A.Queue("skills"); RequestRaid()
end
function A.HandleEvent(event,arg)
    local refresh=true
    if event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD" then Snapshot()
    elseif event=="PLAYER_MONEY" then A.Queue("money");refresh=false
    elseif event=="BAG_UPDATE" then
        local bag=tonumber(arg);refresh=false
        if not bag or (bag>=0 and bag<=(NUM_BAG_SLOTS or 4)) then A.Queue("bags") end
        if A.bankOpen and (not bag or bag==-1 or bag>(NUM_BAG_SLOTS or 4)) then A.Queue("bank") end
    elseif event=="BANKFRAME_OPENED" then A.bankOpen=true; A.RecordInventory(true); A.Queue("bank")
    elseif event=="BANKFRAME_CLOSED" then A.bankOpen=false
    elseif event=="PLAYERBANKSLOTS_CHANGED" or event=="PLAYERBANKBAGSLOTS_CHANGED" then
        if A.bankOpen then A.Queue("bank") end;refresh=false
    elseif event=="UPDATE_INSTANCE_INFO" then A.RecordRaids()
    elseif event=="CURRENCY_DISPLAY_UPDATE" or event=="CHAT_MSG_CURRENCY" then A.Queue("currencies");refresh=false
    elseif event=="SKILL_LINES_CHANGED" or event=="CHAT_MSG_SKILL" or event=="TRADE_SKILL_SHOW" then A.Queue("skills");refresh=false
    elseif event=="PLAYER_LEVEL_UP" then A.RecordMoney()
    elseif event=="PLAYER_LOGOUT" then
        A.RecordMoney(); A.RecordInventory(false); A.RecordCurrencies(); A.RecordProfessions()
        if A.bankOpen then A.RecordInventory(true) end
    end
    if refresh and A.RefreshIfShown then A.RefreshIfShown() end
end
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_MONEY","BAG_UPDATE",
    "BANKFRAME_OPENED","BANKFRAME_CLOSED","PLAYERBANKSLOTS_CHANGED","PLAYERBANKBAGSLOTS_CHANGED",
    "UPDATE_INSTANCE_INFO","CURRENCY_DISPLAY_UPDATE","CHAT_MSG_CURRENCY","SKILL_LINES_CHANGED",
    "CHAT_MSG_SKILL","TRADE_SKILL_SHOW","PLAYER_LEVEL_UP","PLAYER_LOGOUT"}) do
    -- Optional events on some 3.3.5a builds must not prevent loading.
    pcall(frame.RegisterEvent,frame,event)
end
frame:SetScript("OnEvent",function(_,event,arg) A.HandleEvent(event,arg) end)

-- Major WotLK raids: ICC and Ruby Sanctum share lockout per size; ToC is split.
-- The tooltip includes extra saved raids discovered in any tracked character.
local MAJOR = {
    {"Icecrown Citadel",10,nil,"ICC 10 N/H"}, {"Icecrown Citadel",25,nil,"ICC 25 N/H"},
    {"The Ruby Sanctum",10,nil,"RS 10 N/H"}, {"The Ruby Sanctum",25,nil,"RS 25 N/H"},
    {"Trial of the Crusader",10,false,"ToC 10N"}, {"Trial of the Crusader",10,true,"ToGC 10H"},
    {"Trial of the Crusader",25,false,"ToC 25N"}, {"Trial of the Crusader",25,true,"ToGC 25H"},
    {"Vault of Archavon",10,nil,"VoA 10"}, {"Vault of Archavon",25,nil,"VoA 25"},
}
local function IsTrial(name)
    return name=="Trial of the Crusader" or name=="Trial of the Grand Crusader"
end
local function CanonName(name)
    if IsTrial(name) then return "Trial of the Crusader" end
    return name
end
function A.RaidGroupKey(name,size,heroic)
    name=CanonName(name)
    local key=name..":"..tostring(size or 0)
    if IsTrial(name) then key=key..(heroic and ":H" or ":N") end
    return key
end

function A.RaidGroups(now)
    now=now or Now()
    local groups,seen={},{}
    local function add(name,size,heroic,label)
        local key=A.RaidGroupKey(name,size,heroic)
        if seen[key] then return end
        seen[key]=true
        groups[#groups+1]={key=key,label=label,name=name,size=size,heroic=heroic}
    end
    for _,g in ipairs(MAJOR) do add(g[1],g[2],g[3],g[4]) end
    local extras={}
    for _,c in pairs(A.InitDB().characters) do
        for _,r in ipairs(A.ActiveRaids(c,now)) do
            local key=A.RaidGroupKey(r.name,r.size,r.heroic)
            if not seen[key] then
                extras[#extras+1]={name=r.name,size=r.size,heroic=r.heroic,label=r.name..(r.size and (" "..r.size) or "")}
                seen[key]=true
            end
        end
    end
    table.sort(extras,function(a,b) return a.label<b.label end)
    for _,g in ipairs(extras) do
        g.key=A.RaidGroupKey(g.name,g.size,g.heroic)
        groups[#groups+1]=g
    end
    return groups
end

function A.RaidStatus(c,g,now)
    now=now or Now()
    for _,r in ipairs(A.ActiveRaids(c,now)) do
        if A.RaidGroupKey(r.name,r.size,r.heroic)==g.key then
            return "locked",A.Remaining(r.expires,now)
        end
    end
    if not c or not c.raidsAt or c.raidsAt<=0 or now-c.raidsAt>86400 then return "unknown","?" end
    return "recordedFree","Ready*"
end


-- Tooltip rows group lockouts by raid and show only the relevant instance sizes.
function A.RaidMatrixRows(now)
    now=now or Now()
    local rows, byRow = {}, {}
    local function Add(name, heroic, label, size)
        name=CanonName(name)
        local key=name..(IsTrial(name) and (heroic and ":H" or ":N") or "")
        local row=byRow[key]
        if not row then
            row={name=name,heroic=heroic,label=label or name,sizes={},seen={}}
            byRow[key]=row; rows[#rows+1]=row
        end
        local token=size or 0
        if not row.seen[token] then
            row.seen[token]=true
            row.sizes[#row.sizes+1]={key=A.RaidGroupKey(name,size,heroic),size=size,
                label=size and tostring(size) or "Raid"}
        end
    end
    local common={
        {"Icecrown Citadel",nil,"Icecrown Citadel"},
        {"The Ruby Sanctum",nil,"Ruby Sanctum"},
        {"Naxxramas",nil,"Naxxramas"},
        {"Trial of the Crusader",false,"Trial of the Crusader"},
        {"Trial of the Crusader",true,"Trial of the Grand Crusader"},
        {"Vault of Archavon",nil,"Vault of Archavon"},
    }
    for _,item in ipairs(common) do
        Add(item[1],item[2],item[3],10); Add(item[1],item[2],item[3],25)
    end
    local extras={}
    for _,c in pairs(A.InitDB().characters) do
        for _,r in ipairs(A.ActiveRaids(c,now)) do extras[#extras+1]=r end
    end
    table.sort(extras,function(a,b)
        if a.name~=b.name then return a.name<b.name end
        return (a.size or 0)<(b.size or 0)
    end)
    for _,r in ipairs(extras) do Add(r.name,r.heroic,r.name,r.size) end
    for _,row in ipairs(rows) do
        table.sort(row.sizes,function(a,b) return (a.size or 0)<(b.size or 0) end)
        row.seen=nil
    end
    return rows
end

-- Sparse cells: show active saved raid sizes; leave recently checked free
-- sizes blank. Unknown/stale data is visibly different from a free snapshot.
function A.RaidMatrixCell(c,row,now)
    local parts, details, unknown, locked = {}, {}, 0, 0
    for _,g in ipairs(row.sizes) do
        local status, value = A.RaidStatus(c,g,now)
        details[#details+1]={label=g.label,status=status,value=value}
        if status=="locked" then
            locked=locked+1
            parts[#parts+1]="|cffff8270"..g.label.."|r"
        elseif status=="unknown" then
            unknown=unknown+1
            parts[#parts+1]="|cff77808b?"..g.label.."|r"
        end
    end
    if unknown>0 and locked==0 then return "|cff77808b?|r",details end
    return table.concat(parts,"  "),details
end
