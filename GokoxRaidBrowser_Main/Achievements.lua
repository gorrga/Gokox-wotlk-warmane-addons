-- picks your best achievement for the raid you are whispering about
local _, ns = ...

-- per raid and size, best first: { achievement id, text its name must contain }
local LIST = {
    ICC = {
        [10] = { {4583,"fallen king"}, {4636,"lich king"}, {4602,"icecrown raider"}, {4631,"frostwing"},
            {4630,"crimson"}, {4629,"plagueworks"}, {4628,"citadel"}, {4530,"frozen throne"}, {4532,"lich king"},
            {4527,"frostwing"}, {4529,"crimson"}, {4528,"plagueworks"}, {4531,"spire"} },
        [25] = { {4584,"light of dawn"}, {4637,"lich king"}, {4603,"icecrown raider"}, {4635,"frostwing"},
            {4634,"crimson"}, {4633,"plagueworks"}, {4632,"citadel"}, {4597,"frozen throne"}, {4608,"lich king"},
            {4607,"frostwing"}, {4606,"crimson"}, {4605,"plagueworks"}, {4604,"spire"} },
    },
    RS = {
        [10] = { {4818,"twilight destroyer"}, {4817,"twilight destroyer"} },
        [25] = { {4816,"twilight destroyer"}, {4815,"twilight destroyer"} },
    },
    TOC = {
        [10] = { {3810,"insanity"}, {3809,"mad skill"}, {3808,"skill"}, {3918,"grand crusade"}, {3917,"crusade"} },
        [25] = { {3819,"insanity"}, {3818,"mad skill"}, {3817,"skill"}, {3812,"grand crusade"}, {3916,"crusade"} },
    },
    VOA = { [10] = { {4585,"toravon"}, {1722,"archavon"} }, [25] = { {4586,"toravon"}, {1721,"archavon"} } },
    Ulduar = {
        [10] = { {2957,"ulduar raider"}, {3036,"observed"}, {2894,"ulduar"} },
        [25] = { {2958,"ulduar raider"}, {3037,"observed"}, {2895,"ulduar"} },
    },
    Naxx = {
        [10] = { {2187,"undying"}, {2137,"raider"}, {576,"naxxramas"} },
        [25] = { {2186,"immortal"}, {2138,"raider"}, {577,"naxxramas"} },
    },
    Ony = { [10] = { {4396,"onyxia"} }, [25] = { {4397,"onyxia"} } },
    OS = {
        [10] = { {2051,"twilight zone"}, {1876,"black dragonflight"} },
        [25] = { {2054,"twilight zone"}, {625,"black dragonflight"} },
    },
    EoE = { [10] = { {622,"spellweaver"} }, [25] = { {623,"spellweaver"} } },
    Kara = { [10] = { {690,"karazhan"} } },
    SWP = { [25] = { {698,"sunwell"} } },
    BT = { [25] = { {697,"black temple"} } },
}

-- name and completion, only if the game agrees the id is the one we mean
local function Look(entry)
    local id, name, _, completed = GetAchievementInfo(entry[1])
    if id and name and name:lower():find(entry[2], 1, true) then return true, completed end
    return false
end

-- link to the best completed one: the advertised size first, then the other
function ns.BestAchievement(raid, size)
    local sizes = LIST[raid]
    if not sizes then return end
    local first = size or 25
    for _, s in ipairs({ first, first == 25 and 10 or 25 }) do
        for _, entry in ipairs(sizes[s] or {}) do
            local ok, completed = Look(entry)
            if ok and completed then return GetAchievementLink(entry[1]) end
        end
    end
end

function ns.CheckAchievements()
    local bad = {}
    for raid, sizes in pairs(LIST) do
        for _, list in pairs(sizes) do
            for _, entry in ipairs(list) do
                if not Look(entry) then tinsert(bad, raid .. " " .. entry[1]) end
            end
        end
    end
    ns.Say(#bad == 0 and "all achievements found."
        or (#bad .. " achievement ids not matched: " .. table.concat(bad, ", ")))
end
