-- Raid Comp tab: which buffs and debuffs the current group covers
local _, ns = ...
local Fill, Text = ns.Fill, ns.Text

-- "CLASS" = any spec, "CLASS2" = main talent tree is the second one
-- { panel title, column, row, buffs or counted utilities, debuffs }
local PANELS = {
    { "Physical", 1, 1, {
        { "Attack power", "WARRIOR PALADIN" }, { "+10% AP", "HUNTER2 SHAMAN2 DEATHKNIGHT1" },
        { "Agi and Str", "DEATHKNIGHT SHAMAN" }, { "+5% melee crit", "DRUID2 WARRIOR2" },
        { "+20% melee haste", "SHAMAN DEATHKNIGHT2" },
    }, {
        { "-20% armor", "WARRIOR ROGUE" }, { "-5% armor", "DRUID WARLOCK HUNTER1" },
        { "+4% phys dmg", "ROGUE2 WARRIOR1" }, { "+30% bleed dmg", "DRUID2 WARRIOR1" },
    } },
    { "Magical", 2, 1, {
        { "Spell power", "SHAMAN WARLOCK2" }, { "+5% crit (buff)", "DRUID1 SHAMAN1" },
        { "+5% spell haste", "SHAMAN" }, { "Intellect", "MAGE WARLOCK" },
        { "Spirit", "PRIEST WARLOCK" }, { "Mana regen", "PALADIN SHAMAN" },
    }, {
        { "+13% spell dmg", "WARLOCK DRUID1 DEATHKNIGHT3" }, { "+5% crit (debuff)", "MAGE2 MAGE3 WARLOCK" },
        { "+3% spell hit", "PRIEST3 DRUID1" }, { "+30% disease dmg", "DEATHKNIGHT3" },
    } },
    { "Survival", 3, 1, {
        { "Health", "WARRIOR WARLOCK" }, { "Stamina", "PRIEST" }, { "+6% healing", "DRUID3 PALADIN2" },
        { "Armor aura", "PALADIN" }, { "Armor totem", "SHAMAN" }, { "+25% armor proc", "PRIEST1 PRIEST2 SHAMAN3" },
        { "-3% dmg taken", "PALADIN2 PRIEST1" }, { "Healthstone", "WARLOCK" },
    }, {
        { "-3% hit taken", "DRUID1 HUNTER" }, { "-Attack power", "WARRIOR DRUID2 PALADIN3" },
        { "-Attack speed", "WARRIOR DEATHKNIGHT PALADIN2 DRUID2" },
    } },
    { "Count", 4, 1, count = true, {
        { "Replenishment", "PALADIN3 PRIEST3 HUNTER3 WARLOCK3 MAGE3" },
        { "Remove magic", "PRIEST PALADIN" }, { "Remove poison", "DRUID PALADIN SHAMAN" },
        { "Remove curse", "DRUID MAGE SHAMAN3" }, { "Remove disease", "PRIEST PALADIN SHAMAN" },
        { "Damage cooldown", "PALADIN PRIEST1" }, { "Mana cooldown", "DRUID PRIEST SHAMAN3" },
    }, {
        { "Interrupt", "WARRIOR ROGUE SHAMAN MAGE DEATHKNIGHT" }, { "Purge", "SHAMAN PRIEST WARLOCK HUNTER" },
        { "Remove enrage", "HUNTER ROGUE" }, { "Remove immunity", "WARRIOR PRIEST" },
    } },
    { "Multi Purpose", 1, 2, {
        { "Heroism", "SHAMAN" }, { "All stats", "DRUID" }, { "+10% all stats", "PALADIN" },
        { "+3% damage", "HUNTER1 PALADIN3 MAGE1" }, { "+3% haste", "PALADIN3 DRUID1" },
    }, {
        { "+3% crit taken", "PALADIN3 ROGUE1 SHAMAN1" },
    } },
    { "Situational", 2, 2, {
        { "Shadow resist", "PRIEST PALADIN" }, { "Fire resist", "PALADIN SHAMAN" },
        { "Frost resist", "PALADIN SHAMAN" }, { "Nature resist", "SHAMAN HUNTER" },
    }, {
        { "-Healing received", "WARRIOR1 ROGUE HUNTER2" }, { "-Cast speed", "WARLOCK ROGUE MAGE1" },
    } },
    { "Crowd Control", 3, 2, count = true, {
        { "CC - Humanoid", "MAGE ROGUE HUNTER SHAMAN PALADIN3" }, { "CC - Beast", "MAGE ROGUE HUNTER SHAMAN DRUID" },
        { "CC - Dragonkin", "DRUID ROGUE HUNTER PALADIN3" }, { "CC - Giant", "HUNTER PALADIN3" },
        { "CC - Elemental", "WARLOCK HUNTER" }, { "CC - Demon", "WARLOCK ROGUE HUNTER PALADIN3" },
        { "CC - Undead", "PRIEST HUNTER PALADIN3" },
    }, {} },
    { "Talent Scans", 4, 2, count = true, {
        { "Tanks", "WARRIOR3 PALADIN2", "TANK" },
        { "Melee DPS", "ROGUE DEATHKNIGHT WARRIOR1 WARRIOR2 PALADIN3 SHAMAN2 DRUID2", "MELEE" },
        { "Ranged DPS", "MAGE HUNTER WARLOCK PRIEST3 SHAMAN1 DRUID1" },
        { "Healers", "PALADIN1 PRIEST1 PRIEST2 SHAMAN3 DRUID3" },
    }, {} },
}
-- what gives each entry. "T:" marks a talent, the rest are learned spells or pet abilities
local SOURCES = {
    ["Attack power"] = { WARRIOR = "Battle Shout", PALADIN = "Blessing of Might" },
    ["+10% AP"] = { HUNTER2 = "T:Trueshot Aura", SHAMAN2 = "T:Unleashed Rage", DEATHKNIGHT1 = "T:Abomination's Might" },
    ["Agi and Str"] = { DEATHKNIGHT = "Horn of Winter", SHAMAN = "Strength of Earth Totem" },
    ["+5% melee crit"] = { DRUID2 = "T:Leader of the Pack", WARRIOR2 = "T:Rampage" },
    ["+20% melee haste"] = { SHAMAN = "Windfury Totem", DEATHKNIGHT2 = "T:Improved Icy Talons" },
    ["-20% armor"] = { WARRIOR = "Sunder Armor", ROGUE = "Expose Armor" },
    ["-5% armor"] = { DRUID = "Faerie Fire", WARLOCK = "Curse of Weakness", HUNTER1 = "Wasp pet: Sting" },
    ["+4% phys dmg"] = { ROGUE2 = "T:Savage Combat", WARRIOR1 = "T:Blood Frenzy" },
    ["+30% bleed dmg"] = { DRUID2 = "T:Mangle", WARRIOR1 = "T:Trauma" },
    ["Spell power"] = { SHAMAN = "Flametongue Totem, T:Totem of Wrath", WARLOCK2 = "T:Demonic Pact" },
    ["+5% crit (buff)"] = { DRUID1 = "T:Moonkin Aura", SHAMAN1 = "T:Elemental Oath" },
    ["+5% spell haste"] = { SHAMAN = "Wrath of Air Totem" },
    ["Intellect"] = { MAGE = "Arcane Intellect", WARLOCK = "Felhunter: Fel Intelligence" },
    ["Spirit"] = { PRIEST = "Divine Spirit", WARLOCK = "Felhunter: Fel Intelligence" },
    ["Mana regen"] = { PALADIN = "Blessing of Wisdom", SHAMAN = "Mana Spring Totem" },
    ["+13% spell dmg"] = { WARLOCK = "Curse of the Elements", DRUID1 = "T:Earth and Moon",
        DEATHKNIGHT3 = "T:Ebon Plaguebringer" },
    ["+5% crit (debuff)"] = { MAGE2 = "T:Improved Scorch", MAGE3 = "T:Winter's Chill",
        WARLOCK = "T:Improved Shadow Bolt" },
    ["+3% spell hit"] = { PRIEST3 = "T:Misery", DRUID1 = "T:Improved Faerie Fire" },
    ["+30% disease dmg"] = { DEATHKNIGHT3 = "T:Crypt Fever" },
    ["Health"] = { WARRIOR = "Commanding Shout", WARLOCK = "Imp: Blood Pact" },
    ["Stamina"] = { PRIEST = "Power Word: Fortitude" },
    ["+6% healing"] = { DRUID3 = "T:Tree of Life", PALADIN2 = "T:Improved Devotion Aura" },
    ["Armor aura"] = { PALADIN = "Devotion Aura" },
    ["Armor totem"] = { SHAMAN = "Stoneskin Totem" },
    ["+25% armor proc"] = { PRIEST1 = "T:Inspiration", PRIEST2 = "T:Inspiration", SHAMAN3 = "T:Ancestral Healing" },
    ["-3% dmg taken"] = { PALADIN2 = "T:Blessing of Sanctuary", PRIEST1 = "T:Renewed Hope" },
    ["Healthstone"] = { WARLOCK = "Create Healthstone" },
    ["-3% hit taken"] = { DRUID1 = "T:Insect Swarm", HUNTER = "Scorpid Sting" },
    ["-Attack power"] = { WARRIOR = "Demoralizing Shout", DRUID2 = "Demoralizing Roar", PALADIN3 = "T:Vindication" },
    ["-Attack speed"] = { WARRIOR = "Thunder Clap", DEATHKNIGHT = "Icy Touch (Frost Fever)",
        PALADIN2 = "T:Judgements of the Just", DRUID2 = "T:Infected Wounds" },
    ["Replenishment"] = { PALADIN3 = "T:Judgements of the Wise", PRIEST3 = "T:Vampiric Touch",
        HUNTER3 = "T:Hunting Party", WARLOCK3 = "T:Improved Soul Leech", MAGE3 = "T:Enduring Winter" },
    ["Remove magic"] = { PRIEST = "Dispel Magic", PALADIN = "Cleanse" },
    ["Remove poison"] = { DRUID = "Abolish Poison", PALADIN = "Cleanse", SHAMAN = "Cure Toxins" },
    ["Remove curse"] = { DRUID = "Remove Curse", MAGE = "Remove Curse", SHAMAN3 = "T:Cleanse Spirit" },
    ["Remove disease"] = { PRIEST = "Abolish Disease", PALADIN = "Cleanse", SHAMAN = "Cure Toxins" },
    ["Damage cooldown"] = { PALADIN = "Hand of Sacrifice, T:Divine Sacrifice", PRIEST1 = "T:Pain Suppression" },
    ["Mana cooldown"] = { DRUID = "Innervate", PRIEST = "Hymn of Hope", SHAMAN3 = "T:Mana Tide Totem" },
    ["Interrupt"] = { WARRIOR = "Pummel, Shield Bash", ROGUE = "Kick", SHAMAN = "Wind Shear",
        MAGE = "Counterspell", DEATHKNIGHT = "Mind Freeze" },
    ["Purge"] = { SHAMAN = "Purge", PRIEST = "Dispel Magic", WARLOCK = "Felhunter: Devour Magic",
        HUNTER = "Tranquilizing Shot" },
    ["Remove enrage"] = { HUNTER = "Tranquilizing Shot", ROGUE = "Anesthetic Poison" },
    ["Remove immunity"] = { WARRIOR = "Shattering Throw", PRIEST = "Mass Dispel" },
    ["Heroism"] = { SHAMAN = "Heroism / Bloodlust" },
    ["All stats"] = { DRUID = "Mark of the Wild" },
    ["+10% all stats"] = { PALADIN = "Blessing of Kings" },
    ["+3% damage"] = { HUNTER1 = "T:Ferocious Inspiration", PALADIN3 = "T:Sanctified Retribution",
        MAGE1 = "T:Arcane Empowerment" },
    ["+3% haste"] = { PALADIN3 = "T:Swift Retribution", DRUID1 = "T:Improved Moonkin Form" },
    ["+3% crit taken"] = { PALADIN3 = "T:Heart of the Crusader", ROGUE1 = "T:Master Poisoner",
        SHAMAN1 = "T:Totem of Wrath" },
    ["Shadow resist"] = { PRIEST = "Shadow Protection", PALADIN = "Shadow Resistance Aura" },
    ["Fire resist"] = { PALADIN = "Fire Resistance Aura", SHAMAN = "Fire Resistance Totem" },
    ["Frost resist"] = { PALADIN = "Frost Resistance Aura", SHAMAN = "Frost Resistance Totem" },
    ["Nature resist"] = { SHAMAN = "Nature Resistance Totem", HUNTER = "Aspect of the Wild" },
    ["-Healing received"] = { WARRIOR1 = "T:Mortal Strike", ROGUE = "Wound Poison", HUNTER2 = "T:Aimed Shot" },
    ["-Cast speed"] = { WARLOCK = "Curse of Tongues", ROGUE = "Mind-numbing Poison", MAGE1 = "T:Slow" },
    ["CC - Humanoid"] = { MAGE = "Polymorph", ROGUE = "Sap", HUNTER = "Freezing Trap", SHAMAN = "Hex",
        PALADIN3 = "T:Repentance" },
    ["CC - Beast"] = { MAGE = "Polymorph", ROGUE = "Sap", HUNTER = "Freezing Trap", SHAMAN = "Hex",
        DRUID = "Hibernate" },
    ["CC - Dragonkin"] = { DRUID = "Hibernate", ROGUE = "Sap", HUNTER = "Freezing Trap", PALADIN3 = "T:Repentance" },
    ["CC - Giant"] = { HUNTER = "Freezing Trap", PALADIN3 = "T:Repentance" },
    ["CC - Elemental"] = { WARLOCK = "Banish", HUNTER = "Freezing Trap" },
    ["CC - Demon"] = { WARLOCK = "Banish", ROGUE = "Sap", HUNTER = "Freezing Trap", PALADIN3 = "T:Repentance" },
    ["CC - Undead"] = { PRIEST = "Shackle Undead", HUNTER = "Freezing Trap", PALADIN3 = "T:Repentance" },
}

local TREES = {
    DEATHKNIGHT = { "Blood", "Frost", "Unholy" }, DRUID = { "Balance", "Feral", "Resto" },
    HUNTER = { "BM", "MM", "Survival" }, MAGE = { "Arcane", "Fire", "Frost" },
    PALADIN = { "Holy", "Prot", "Ret" }, PRIEST = { "Disc", "Holy", "Shadow" },
    ROGUE = { "Assassination", "Combat", "Subtlety" }, SHAMAN = { "Elemental", "Enhance", "Resto" },
    WARLOCK = { "Affliction", "Demo", "Destro" }, WARRIOR = { "Arms", "Fury", "Prot" },
}
local NAMES = { DEATHKNIGHT = "Death Knight", DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage",
    PALADIN = "Paladin", PRIEST = "Priest", ROGUE = "Rogue", SHAMAN = "Shaman",
    WARLOCK = "Warlock", WARRIOR = "Warrior" }

local specs = {} -- guid -> main tree 1..3
local members, lines = {}, {}
local pending, pendingTime, cursor = nil, 0, 0

local page = CreateFrame("Frame", nil, ns.win)
page:SetAllPoints(ns.win)
page:Hide()
ns.pages[2] = page

local summary = Text(page, "GameFontHighlightSmall", 10, -36, 420)

local function MainTree(inspect)
    local group = GetActiveTalentGroup(inspect)
    local best, most = nil, 0
    for i = 1, 3 do
        local _, _, points = GetTalentTabInfo(i, inspect, false, group)
        if points and points > most then best, most = i, points end
    end
    return best
end

local function Roster()
    wipe(members)
    local units = {}
    local raid = GetNumRaidMembers()
    if raid > 0 then
        for i = 1, raid do units[i] = "raid" .. i end
    else
        units[1] = "player"
        for i = 1, GetNumPartyMembers() do units[i + 1] = "party" .. i end
    end
    for _, unit in ipairs(units) do
        local name, guid = UnitName(unit), UnitGUID(unit)
        local _, class = UnitClass(unit)
        if name and guid and class then
            if UnitIsUnit(unit, "player") then specs[guid] = MainTree(false) end
            tinsert(members, { mainTank = GetPartyAssignment("MAINTANK", unit), unit = unit, name = name, guid = guid, class = class, tree = specs[guid] })
        end
    end
end

local function Providers(list, role)
    local found = {}
    for _, m in ipairs(members) do
        -- raid main tanks count as tanks whatever their tree
        if m.mainTank and role == "TANK" then
            tinsert(found, m)
        elseif not (m.mainTank and role == "MELEE") then
        for token in list:gmatch("%S+") do
            local class, tree = token:match("^(%u+)(%d?)$")
            if m.class == class and (tree == "" or m.tree == tonumber(tree)) then
                tinsert(found, m)
                break
            end
        end
        end
    end
    return found
end

local function ClassColor(class)
    local c = RAID_CLASS_COLORS[class]
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

-- players who might have it but have not been inspected yet
local function Maybe(list)
    local maybe = {}
    for _, m in ipairs(members) do
        if not m.tree then
            for token in list:gmatch("%S+") do
                local class, tree = token:match("^(%u+)(%d?)$")
                if m.class == class and tree ~= "" then
                    tinsert(maybe, m.name)
                    break
                end
            end
        end
    end
    return maybe
end

local SPELLS = {
    ["Battle Shout"] = 47436,
    ["Blessing of Might"] = 48932,
    ["Trueshot Aura"] = 19506,
    ["Unleashed Rage"] = 30809,
    ["Abomination's Might"] = 53138,
    ["Horn of Winter"] = 57623,
    ["Strength of Earth Totem"] = 58643,
    ["Leader of the Pack"] = 17007,
    ["Rampage"] = 29801,
    ["Windfury Totem"] = 8512,
    ["Improved Icy Talons"] = 55610,
    ["Sunder Armor"] = 7386,
    ["Expose Armor"] = 8647,
    ["Faerie Fire"] = 770,
    ["Curse of Weakness"] = 50511,
    ["Sting"] = 56631,
    ["Savage Combat"] = 58413,
    ["Blood Frenzy"] = 29859,
    ["Mangle"] = 48566,
    ["Trauma"] = 46855,
    ["Flametongue Totem"] = 58656,
    ["Totem of Wrath"] = 57722,
    ["Demonic Pact"] = 47240,
    ["Moonkin Aura"] = 24907,
    ["Elemental Oath"] = 51470,
    ["Wrath of Air Totem"] = 3738,
    ["Arcane Intellect"] = 42995,
    ["Fel Intelligence"] = 57567,
    ["Divine Spirit"] = 48073,
    ["Blessing of Wisdom"] = 48936,
    ["Mana Spring Totem"] = 58774,
    ["Curse of the Elements"] = 47865,
    ["Earth and Moon"] = 48511,
    ["Ebon Plaguebringer"] = 51161,
    ["Improved Scorch"] = 12873,
    ["Winter's Chill"] = 28593,
    ["Improved Shadow Bolt"] = 17803,
    ["Misery"] = 33193,
    ["Improved Faerie Fire"] = 33602,
    ["Crypt Fever"] = 49632,
    ["Commanding Shout"] = 47440,
    ["Blood Pact"] = 47982,
    ["Power Word: Fortitude"] = 48161,
    ["Tree of Life"] = 33891,
    ["Improved Devotion Aura"] = 20140,
    ["Devotion Aura"] = 48942,
    ["Stoneskin Totem"] = 58753,
    ["Inspiration"] = 15363,
    ["Ancestral Healing"] = 16240,
    ["Blessing of Sanctuary"] = 20911,
    ["Renewed Hope"] = 57472,
    ["Create Healthstone"] = 47878,
    ["Insect Swarm"] = 48468,
    ["Scorpid Sting"] = 3043,
    ["Demoralizing Shout"] = 47437,
    ["Demoralizing Roar"] = 48560,
    ["Vindication"] = 26016,
    ["Thunder Clap"] = 47502,
    ["Icy Touch"] = 49909,
    ["Judgements of the Just"] = 53696,
    ["Infected Wounds"] = 48485,
    ["Judgements of the Wise"] = 31878,
    ["Vampiric Touch"] = 48160,
    ["Hunting Party"] = 53292,
    ["Improved Soul Leech"] = 54118,
    ["Enduring Winter"] = 44561,
    ["Dispel Magic"] = 988,
    ["Cleanse"] = 4987,
    ["Abolish Poison"] = 2893,
    ["Cure Toxins"] = 526,
    ["Remove Curse"] = 2782,
    ["MAGE:Remove Curse"] = 475,
    ["Cleanse Spirit"] = 51886,
    ["Abolish Disease"] = 552,
    ["Hand of Sacrifice"] = 6940,
    ["Divine Sacrifice"] = 64205,
    ["Pain Suppression"] = 33206,
    ["Innervate"] = 29166,
    ["Hymn of Hope"] = 64901,
    ["Mana Tide Totem"] = 16190,
    ["Pummel"] = 6552,
    ["Shield Bash"] = 72,
    ["Kick"] = 1766,
    ["Wind Shear"] = 57994,
    ["Counterspell"] = 2139,
    ["Mind Freeze"] = 47528,
    ["Purge"] = 8012,
    ["Devour Magic"] = 48011,
    ["Tranquilizing Shot"] = 19801,
    ["Anesthetic Poison"] = 26785,
    ["Shattering Throw"] = 64382,
    ["Mass Dispel"] = 32375,
    ["Heroism"] = 32182,
    ["Bloodlust"] = 2825,
    ["Mark of the Wild"] = 48469,
    ["Blessing of Kings"] = 20217,
    ["Ferocious Inspiration"] = 34460,
    ["Sanctified Retribution"] = 31869,
    ["Arcane Empowerment"] = 31583,
    ["Swift Retribution"] = 53648,
    ["Improved Moonkin Form"] = 48396,
    ["Heart of the Crusader"] = 20337,
    ["Master Poisoner"] = 58410,
    ["Shadow Protection"] = 48169,
    ["Shadow Resistance Aura"] = 48943,
    ["Fire Resistance Aura"] = 48947,
    ["Frost Resistance Aura"] = 48945,
    ["Fire Resistance Totem"] = 58739,
    ["Frost Resistance Totem"] = 58745,
    ["Nature Resistance Totem"] = 58749,
    ["Aspect of the Wild"] = 49071,
    ["Mortal Strike"] = 47486,
    ["Wound Poison"] = 13218,
    ["Aimed Shot"] = 49050,
    ["Curse of Tongues"] = 11719,
    ["Mind-numbing Poison"] = 5761,
    ["Slow"] = 31589,
    ["Polymorph"] = 12826,
    ["Sap"] = 51724,
    ["Freezing Trap"] = 14311,
    ["Hex"] = 51514,
    ["Repentance"] = 20066,
    ["Hibernate"] = 18658,
    ["Banish"] = 18647,
    ["Shackle Undead"] = 10955,
}

local UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- abilities for one player or one "CLASS2" token
local function Abilities(entry, class, tree)
    local t, list = SOURCES[entry], {}
    local raw = t and (tree and t[class .. tree] or t[class])
    if not raw then return list end
    for part in raw:gsub(" / ", ", "):gmatch("[^,]+") do
        part = part:match("^%s*(.-)%s*$")
        local label, talents = part:gsub("^T:", "")
        local name = label:gsub("^Felhunter: ", ""):gsub("^Imp: ", ""):gsub("^Wasp pet: ", ""):gsub(" %b()", "")
        local id = SPELLS[class .. ":" .. name] or SPELLS[name]
        local found, _, icon = GetSpellInfo(id or 0)
        -- only trust the id if the game agrees on the name
        local ok = found == name
        tinsert(list, { name = name, class = class, id = id, icon = ok and icon or UNKNOWN_ICON,
            link = ok and GetSpellLink(id) or nil, label = label .. (talents > 0 and " (talent)" or "") })
    end
    return list
end

local function SourceText(entry, class, tree)
    local parts = {}
    for _, a in ipairs(Abilities(entry, class, tree)) do
        tinsert(parts, "|T" .. a.icon .. ":14|t " .. a.label)
    end
    if #parts > 0 then return table.concat(parts, "  ") end
end

function ns.CheckSpells()
    local bad, done = {}, {}
    for entry, t in pairs(SOURCES) do
        for token in pairs(t) do
            local class, tree = token:match("^(%u+)(%d?)$")
            for _, a in ipairs(Abilities(entry, class, tonumber(tree))) do
                if not a.link and not done[a.name] then
                    done[a.name] = true
                    tinsert(bad, a.name)
                end
            end
        end
    end
    ns.Say(#bad == 0 and "all spell icons and links found."
        or (#bad .. " spells not matched: " .. table.concat(bad, ", ")))
end

local function ShowDetails(row)
    local name, list = row.data[1], row.data[2]
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:AddLine(name)

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Supplied by", 1, 0.82, 0)
    for _, m in ipairs(row.found) do
        local spec = m.tree and (TREES[m.class][m.tree] .. " ") or ""
        GameTooltip:AddDoubleLine(m.name, spec .. NAMES[m.class],
            1, 1, 1, ClassColor(m.class))
        local source = SourceText(name, m.class, m.tree)
        if source then GameTooltip:AddLine("   " .. source, 0.7, 0.7, 0.7) end
    end
    if #row.found == 0 then GameTooltip:AddLine("Nobody in your group", 1, 0.3, 0.3) end

    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Who can supply it", 1, 0.82, 0)
    for token in list:gmatch("%S+") do
        local class, tree = token:match("^(%u+)(%d?)$")
        local who = NAMES[class] .. (tree == "" and "" or (" - " .. TREES[class][tonumber(tree)]))
        local r, g, b = ClassColor(class)
        local source = SourceText(name, class, tonumber(tree))
        GameTooltip:AddDoubleLine(who, source or "", r, g, b, 1, 1, 1)
    end
    if SOURCES[name] then GameTooltip:AddLine("Click to link these spells", 0.5, 0.5, 0.5) end

    local maybe = Maybe(list)
    if #maybe > 0 then
        GameTooltip:AddLine("Spec not checked yet: " .. table.concat(maybe, ", "), 1, 0.67, 0.2, 1)
    end
    GameTooltip:Show()
end

local ICON = "Interface\\RaidFrame\\ReadyCheck-"

local links = CreateFrame("Frame", nil, page)
links:SetWidth(270)
links:SetPoint("TOPLEFT", ns.win, "TOPRIGHT", 4, 0)
ns.Flat(links, 0.06, 0.07, 0.09, 0.97, 0.12)
links:EnableMouse(true)
links:Hide()
local linksTitle = Text(links, "GameFontNormal", 10, -10, 220)
Text(links, "GameFontDisableSmall", 10, -26, 250):SetText("Click a spell to put its link in chat")
ns.Button(links, "x", 20, "TOPRIGHT", -6, -6, function() links:Hide() end):SetHeight(20)
local linkRows = {}

local function LinkRow(i)
    if linkRows[i] then return linkRows[i] end
    local row = CreateFrame("Button", nil, links)
    row:SetWidth(254)
    row:SetHeight(30)
    row:SetPoint("TOPLEFT", 8, -44 - (i - 1) * 32)
    local glow = Fill(row, "HIGHLIGHT", 1, 1, 1, 0.1)
    glow:SetAllPoints()
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetWidth(26)
    row.icon:SetHeight(26)
    row.icon:SetPoint("LEFT", 2, 0)
    row.label = Text(row, "GameFontHighlightSmall", 36, -3, 215)
    row.who = Text(row, "GameFontDisableSmall", 36, -16, 215)
    row:SetScript("OnClick", function(self)
        local link = self.ability.link
        if not link then
            ns.Say("no link for " .. self.ability.name .. " on this client.")
        elseif not ChatEdit_InsertLink(link) then
            ChatFrame_OpenChat(link)
        end
    end)
    row:SetScript("OnEnter", function(self)
        if not self.ability.link then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetHyperlink("spell:" .. self.ability.id)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    linkRows[i] = row
    return row
end

local function ShowLinks(line)
    local entry = line.data[1]
    if not SOURCES[entry] then return end
    GameTooltip:Hide()
    local n = 0
    for token in line.data[2]:gmatch("%S+") do
        local class, tree = token:match("^(%u+)(%d?)$")
        for _, a in ipairs(Abilities(entry, class, tonumber(tree))) do
            n = n + 1
            local row = LinkRow(n)
            row.ability = a
            row.icon:SetTexture(a.icon)
            row.label:SetText(a.label)
            row.who:SetText((tree == "" and "" or (TREES[class][tonumber(tree)] .. " ")) .. NAMES[class])
            row.who:SetTextColor(ClassColor(class))
            row:Show()
        end
    end
    for i = n + 1, #linkRows do linkRows[i]:Hide() end
    linksTitle:SetText(entry)
    links:SetHeight(50 + n * 32)
    links:Show()
end
local memberRows = {}

local function Box(x, y, width, height, title)
    local box = CreateFrame("Frame", nil, page)
    box:SetPoint("TOPLEFT", x, y - 15)
    box:SetWidth(width)
    box:SetHeight(height)
    box:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    box:SetBackdropColor(0.07, 0.11, 0.18, 0.9)
    box:SetBackdropBorderColor(0.5, 0.55, 0.65, 1)
    local heading = Text(page, "GameFontNormal", x + 6, y)
    heading:SetText(title)
    return box, heading
end

local summary

-- "Missing" column: each uncovered buff or debuff and who would fill it
local missing, missingRows, missingOffset, MISSING_ROWS = {}, {}, 0, 26
local MISSING_HEIGHT, memberLimit, wrapAt, gridBoxes = 14, 27, 34, {}

local missingTitle

local function Colored(class, text)
    local r, g, b = ClassColor(class)
    return string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, text)
end

local function DrawMissing()
    missingOffset = math.max(0, math.min(missingOffset, #missing - MISSING_ROWS))
    for i, row in ipairs(missingRows) do
        local item = i <= MISSING_ROWS and missing[i + missingOffset]
        if item then
            row.data = item.line and item.line.data
            row.found = item.line and item.line.found
            row.label:SetText(item.text)
            if item.header then row.back:Show() else row.back:Hide() end
            row:Show()
        else
            row:Hide()
        end
    end
end

local function BuildMissing()
    wipe(missing)
    local count = 0
    for _, line in ipairs(lines) do
        if not line.count and #line.found == 0 then
            count = count + 1
            local maybe = #Maybe(line.data[2]) > 0
            if count > 1 then tinsert(missing, { text = "" }) end
            tinsert(missing, { line = line, header = true, text = (maybe and "|cffffe633" or "|cffffffff")
                .. (line.sign == "-" and "Debuff: " or "") .. line.data[1] .. (maybe and " (unchecked)" or "") .. "|r" })
            -- wrap the providers onto as many lines as they need
            local text, length = "", 0
            for token in line.data[2]:gmatch("%S+") do
                local class, tree = token:match("^(%u+)(%d?)$")
                local who = NAMES[class] .. (tree == "" and "" or (" " .. TREES[class][tonumber(tree)]))
                if length > 0 and length + #who > wrapAt then
                    tinsert(missing, { line = line, text = "      " .. text .. " /" })
                    text, length = "", 0
                end
                text = text .. (length > 0 and " / " or "") .. Colored(class, who)
                length = length + #who + 3
            end
            tinsert(missing, { line = line, text = "      " .. text })
        end
    end
    missingTitle:SetText("Missing (" .. count .. ")" .. (#missing > MISSING_ROWS and " - scroll" or ""))
    DrawMissing()
end

local function Refresh()
    Roster()
    for _, row in ipairs(lines) do
        local found = Providers(row.data[2], row.data[3])
        row.found = found
        if row.number then row.number:SetText(#found > 0 and #found or "") end
        if row.count then
            row.value:SetText(#found)
            if #found > 0 then
                row.label:SetTextColor(0.9, 0.9, 0.9)
                row.value:SetTextColor(0.3, 0.9, 0.3)
            else
                row.label:SetTextColor(0.5, 0.5, 0.5)
                row.value:SetTextColor(1, 0.25, 0.25)
            end
        elseif #found > 0 then
            row.icon:SetTexture(ICON .. "Ready")
            row.label:SetTextColor(0.25, 0.95, 0.25)
        elseif #Maybe(row.data[2]) > 0 then
            row.icon:SetTexture(ICON .. "Waiting")
            row.label:SetTextColor(1, 0.9, 0.2)
        else
            row.icon:SetTexture(ICON .. "NotReady")
            row.label:SetTextColor(0.5, 0.5, 0.5)
        end
    end

    local unknown = 0
    for _, m in ipairs(members) do
        if not m.tree then unknown = unknown + 1 end
    end
    table.sort(members, function(a, b) return a.name < b.name end)
    for i, row in ipairs(memberRows) do
        local m = i <= memberLimit and members[i]
        if m and i == memberLimit and #members > i then
            row.name:SetText("+" .. (#members - i + 1) .. " more")
            row.name:SetTextColor(0.6, 0.6, 0.6)
            row.spec:SetText("")
        elseif m then
            row.name:SetText(m.name)
            row.name:SetTextColor(ClassColor(m.class))
            row.spec:SetText(m.tree and TREES[m.class][m.tree]:sub(1, 6) or "?")
        else
            row.name:SetText("")
            row.spec:SetText("")
        end
    end
    BuildMissing()
    summary:SetText("Members: " .. #members .. "    Specs still to scan: " .. unknown
        .. (unknown > 0 and "  (stay close to them)" or ""))
end

local roster = Box(10, -34, 148, 370, "Raid Members")
for i = 1, 40 do
    local y = -7 - (i - 1) * 13
    memberRows[i] = { name = Text(roster, "GameFontHighlightSmall", 7, y, 90),
        spec = Text(roster, "GameFontDisableSmall", 100, y, 44) }
end

local function Line(box, data, y, sign, count)
    local row = CreateFrame("Button", nil, box)
    row:SetWidth(152)
    row:SetHeight(14)
    row:SetPoint("TOPLEFT", 5, y)
    local glow = Fill(row, "HIGHLIGHT", 1, 1, 1, 0.1)
    glow:SetAllPoints()
    local mark = Text(row, "GameFontNormalSmall", 2, -1, 8)
    mark:SetText(count and "*" or sign)
    if count then mark:SetTextColor(0.6, 0.6, 0.6)
    elseif sign == "+" then mark:SetTextColor(0.2, 0.9, 0.9)
    else mark:SetTextColor(1, 0.3, 0.9) end
    row.label = Text(row, "GameFontHighlightSmall", 13, -1, 108)
    row.label:SetText(data[1])
    if count then
        row.value = Text(row, "GameFontHighlightSmall", 137, -1, 14)
    else
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetWidth(12)
        row.icon:SetHeight(12)
        row.icon:SetPoint("TOPLEFT", 137, -1)
        row.number = Text(row, "GameFontHighlightSmall", 119, -1, 16)
        row.number:SetJustifyH("RIGHT")
    end
    row.data, row.count, row.found, row.sign = data, count, {}, sign
    row:SetScript("OnEnter", ShowDetails)
    row:SetScript("OnClick", ShowLinks)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    tinsert(lines, row)
end

local missingBox = Box(162, -34, 240, 370, "")
missingTitle = Text(page, "GameFontNormal", 168, -34)
missingBox:EnableMouseWheel(true)
missingBox:SetScript("OnMouseWheel", function(self, delta)
    missingOffset = missingOffset - delta * 3
    GameTooltip:Hide()
    DrawMissing()
end)
for i = 1, 60 do
    local row = CreateFrame("Button", nil, missingBox)
    row:SetWidth(230)
    row:SetHeight(MISSING_HEIGHT)
    row:SetPoint("TOPLEFT", 5, -6 - (i - 1) * MISSING_HEIGHT)
    row.back = Fill(row, "BACKGROUND", 0.25, 0.65, 1, 0.14)
    row.back:SetAllPoints()
    local glow = Fill(row, "HIGHLIGHT", 1, 1, 1, 0.08)
    glow:SetAllPoints()
    row.label = Text(row, "GameFontHighlightSmall", 3, 0, 226)
    -- spacer lines have nothing to show
    row:SetScript("OnEnter", function(self) if self.data then ShowDetails(self) end end)
    row:SetScript("OnClick", function(self) if self.data then ShowLinks(self) end end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    missingRows[i] = row
end

for _, panel in ipairs(PANELS) do
    local title, column, line, first, second = panel[1], panel[2], panel[3], panel[4], panel[5]
    local x, y = 408 + (column - 1) * 165, line == 1 and -34 or -256
    local box, heading = Box(x, y, 162, line == 1 and 200 or 133, title)
    tinsert(gridBoxes, { box = box, heading = heading, x = x, y = y })
    for i, data in ipairs(first) do
        Line(box, data, -6 - (i - 1) * 14, "+", panel.count)
    end
    -- debuffs sit under the buffs with a small gap
    for i, data in ipairs(second) do
        Line(box, data, -12 - (#first + i - 1) * 14, "-", panel.count)
    end
end

summary = Text(page, "GameFontHighlightSmall", 12, -434, 520)
summary:ClearAllPoints()
summary:SetPoint("BOTTOMLEFT", 12, 16)

-- extra width goes to the Missing column, extra height to both lists
ns.layouts[2] = function(width, height)
    local extraW, extraH = width - 1070, height - 460
    roster:SetHeight(370 + extraH)
    missingBox:SetWidth(240 + extraW)
    missingBox:SetHeight(370 + extraH)
    memberLimit = math.min(40, math.floor((364 + extraH) / 13))
    MISSING_ROWS = math.min(60, math.floor((360 + extraH) / MISSING_HEIGHT))
    wrapAt = math.floor((240 + extraW - 40) / 6)
    for _, row in ipairs(missingRows) do
        row:SetWidth(230 + extraW)
        row.label:SetWidth(226 + extraW)
    end
    for _, g in ipairs(gridBoxes) do
        g.box:ClearAllPoints()
        g.box:SetPoint("TOPLEFT", g.x + extraW, g.y - 15)
        g.heading:ClearAllPoints()
        g.heading:SetPoint("TOPLEFT", g.x + extraW + 6, g.y)
    end
    if page:IsShown() then Refresh() end
end
ns.Button(page, "Rescan", 90, "BOTTOMRIGHT", -106, 10, function()
    wipe(specs)
    pending = nil
    Refresh()
end)
ns.Button(page, "Close", 90, "BOTTOMRIGHT", -10, 10, function() ns.win:Hide() end)

-- inspect one group member at a time; the server drops faster requests
local elapsedTotal = 0
page:SetScript("OnUpdate", function(self, elapsed)
    elapsedTotal = elapsedTotal + elapsed
    if elapsedTotal < 1.5 then return end
    elapsedTotal = 0
    Refresh()
    if pending and GetTime() - pendingTime < 3 then return end
    pending = nil
    if InspectFrame and InspectFrame:IsShown() then return end
    for _ = 1, #members do
        cursor = cursor % #members + 1
        local m = members[cursor]
        if not m.tree and CanInspect(m.unit) then
            pending, pendingTime = m, GetTime()
            NotifyInspect(m.unit)
            return
        end
    end
end)
page:SetScript("OnShow", Refresh)

page:RegisterEvent("INSPECT_TALENT_READY")
page:RegisterEvent("RAID_ROSTER_UPDATE")
page:RegisterEvent("PARTY_MEMBERS_CHANGED")
page:SetScript("OnEvent", function(self, event)
    if event == "INSPECT_TALENT_READY" then
        if not pending or UnitGUID(pending.unit) ~= pending.guid then return end
        specs[pending.guid] = MainTree(true)
        pending = nil
    end
    if page:IsShown() then Refresh() end
end)

ns.AddTab(2, "Raid Comp")
ns.ShowPage(1)
