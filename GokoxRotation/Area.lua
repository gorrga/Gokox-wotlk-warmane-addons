-- GokoxRotation: conservative recent enemy evidence, Wrath 3.3.5a.
-- A 3.3.5 client cannot query arbitrary enemy distances or modern nameplates.
-- Count only recent personal melee/AoE contacts (or hostile melee hitting us).
-- Do not count raid/pet damage, distant ranged spells, or disease ticks.
local R=GokoxRotation
local A={}
R.Area=A
local WINDOW=4.5
local MAX_ENEMIES=24
local HOSTILE=tonumber(COMBATLOG_OBJECT_REACTION_HOSTILE) or 0x40
local seen,dead,batches={}, {}, {}
local pestAt,pestTarget,lastTime
local function truth(v) return v==true or v==1 end
local function safe(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a=pcall(fn,...)
    if ok then return a end
end
local function clock()
    return tonumber(safe(GetTime))
end
local function guid(unit)
    local g=safe(UnitGUID,unit)
    if type(g)=="string" and g~="" then return g end
end
local function target()
    local g=guid("target")
    if not g then return nil end
    if R.TargetValid then
        if truth(safe(R.TargetValid)) then return g end
        return nil
    end
    if UnitExists and not truth(safe(UnitExists,"target")) then return nil end
    if not truth(safe(UnitCanAttack,"player","target")) then return nil end
    if truth(safe(UnitIsDeadOrGhost,"target")) then return nil end
    return g
end
local function hostile(flags,g,t)
    if g and g==t then return true end -- already verified as attackable
    local f=tonumber(flags)
    return f and f>=0 and math.floor(f/HOSTILE)%2==1 or false
end
local function clear()
    seen={};dead={};batches={};pestAt=nil;pestTarget=nil;lastTime=nil
end
function A.Reset() clear() end
local function prune(t)
    if lastTime and t<lastTime then clear() end
    lastTime=t
    for g,at in pairs(seen) do if t-at>WINDOW then seen[g]=nil end end
    for g,at in pairs(dead) do if t-at>WINDOW then dead[g]=nil end end
    for k,b in pairs(batches) do if t-b.started>.45 then batches[k]=nil end end
end
local function mark(g,t)
    if not g or dead[g] or g==guid("player") then return false end
    local fresh=seen[g]==nil
    if fresh then
        local n,oldestAt,oldest=0,math.huge,nil
        for other,at in pairs(seen) do
            n=n+1
            if at<oldestAt then oldestAt,oldest=at,other end
        end
        if n>=MAX_ENEMIES and oldest then seen[oldest]=nil end
    end
    seen[g]=t
    return fresh
end
-- Explicit WotLK melee / local-splash ability IDs. These are direct contacts,
-- unlike e.g. Shadowmourne procs or wandering diseases on earlier targets.
local direct={}
for _,id in ipairs({
    1680,44949,845,7369,11608,11609,20569,25231,47519,47520, -- WW and Cleave
    23881,47450,47449,47471,47475, -- Bloodthirst, HS, Execute, Slam
    53385,35395,20424,48817,2812,10318,27139,48816, -- Divine Storm, CS, Seal Command, Holy Wrath
    49184,51409,51410,51411,48721,49939,49940,49941, -- HB / Blood Boil
    45902,49926,49927,49928,49929,49930, -- Blood Strike
    45462,49917,49918,49919,49920,49921, -- Plague Strike
    49020,51423,51424,51425,49143,51416,51417,51418,51419,55268, -- Oblit/FS
    55090,55265,55270,55271, -- Scourge Strike
    50842, -- failed/successful direct spread effects where logged
}) do direct[id]=true end
-- Rank IDs and triggered periodic damage IDs; ground damage only proves
-- relevance if the CURRENT target is hit in the very same tick packet.
local ground={}
for _,id in ipairs({26573,20116,20922,20923,20924,27173,48818,48819}) do ground[id]="consecration" end
for _,id in ipairs({43265,49936,49937,49938,52212}) do ground[id]="deathdecay" end
-- Ranged clustered effects: do not count arbitrary ranged single-target
-- damage or Starfall's scattered primary stars as nearby adds.
for _,id in ipairs({50294,53188,53189,53190}) do ground[id]="starfall-splash" end
for _,id in ipairs({42231,42232,42233,42230,48466}) do ground[id]="hurricane" end
for _,id in ipairs({61391,61390,61388,61387,53227}) do ground[id]="typhoon" end
for _,id in ipairs({42925,42926}) do ground[id]="flamestrike" end
for _,id in ipairs({42937,42938}) do ground[id]="blizzard" end
for _,id in ipairs({44461,55361,55362}) do ground[id]="living-bomb-explosion" end
local dies={UNIT_DIED=true,UNIT_DESTROYED=true,PARTY_KILL=true,SPELL_INSTAKILL=true}
local validEvents={
    SWING_DAMAGE=true,SWING_MISSED=true,SPELL_DAMAGE=true,SPELL_MISSED=true,
    SPELL_PERIODIC_DAMAGE=true,SPELL_CAST_SUCCESS=true,SPELL_AURA_APPLIED=true,SPELL_AURA_REFRESH=true
}
local function groundMark(key,g,t,activeTarget)
    if not activeTarget then return false end
    local b=batches[key]
    if not b or b.target~=activeTarget or t-b.started>.4 then
        b={started=t,target=activeTarget,guids={},count=0,confirmed=false};batches[key]=b
    end
    if not b.guids[g] and b.count<MAX_ENEMIES then
        b.guids[g]=true;b.count=b.count+1
    end
    if g==activeTarget then b.confirmed=true end
    if not b.confirmed then return false end
    local changed=false
    for dest in pairs(b.guids) do if mark(dest,t) then changed=true end end
    return changed
end
-- Raw Wrath COMBAT_LOG_EVENT_UNFILTERED arguments (not the event name):
-- timestamp, subevent, srcGUID, srcName, srcFlags, dstGUID, dstName,
-- dstFlags, spellID,... . Also accept the later hideCaster/raidFlags form.
-- Return true when enemy evidence is added/removed so UI can wake if needed.
function A.Observe(...)
    local event=select(2,...)
    if not validEvents[event] and not dies[event] then return false end
    local t=clock();if not t then return false end
    local player=guid("player");if not player then return false end
    local source,sflags,dest,dflags,spell
    local third=select(3,...)
    if type(third)=="boolean" or (third==nil and (type(select(6,...))=="number" or type(select(10,...))=="number")) then
        source=select(4,...);sflags=select(6,...)
        if type(select(7,...))=="string" then -- hideCaster, no raid flags variant
            dest=select(7,...);dflags=select(9,...);spell=tonumber((select(10,...)))
        else
            dest=select(8,...);dflags=select(10,...);spell=tonumber((select(12,...)))
        end
    else
        source=third;sflags=select(5,...);dest=select(6,...);dflags=select(8,...);spell=tonumber((select(9,...)))
    end
    if not dies[event] and source~=player and dest~=player then return false end
    local activeTarget=target()
    if dies[event] then
        local present=dest and seen[dest]~=nil
        if dest and (present or dest==activeTarget) then
            prune(t);seen[dest]=nil;dead[dest]=t
            for _,b in pairs(batches) do b.guids[dest]=nil end
            return present
        end
        return false
    end
    -- Incoming hostile autoattack is evidence of near melee, not arbitrary
    -- incoming spells or somebody else's attack. No pets/raid sources counted.
    if dest==player and source~=player and (event=="SWING_DAMAGE" or event=="SWING_MISSED")
        and hostile(sflags,source,activeTarget) then
        prune(t);return mark(source,t)
    end
    if source~=player or not activeTarget then return false end
    if spell==50842 and event=="SPELL_CAST_SUCCESS" then
        -- Pestilence directly spreads the player's own diseases near target.
        -- Allow only attached application events, never periodic disease ticks.
        prune(t);pestAt=t;pestTarget=activeTarget;return false
    end
    if type(dest)~="string" or dest==player or not hostile(dflags,dest,activeTarget) then return false end
    if event=="SWING_DAMAGE" or event=="SWING_MISSED" then
        prune(t);return mark(dest,t)
    end
    if (event=="SPELL_DAMAGE" or event=="SPELL_MISSED") and direct[spell] then
        prune(t);return mark(dest,t)
    end
    if ground[spell] and (event=="SPELL_PERIODIC_DAMAGE" or event=="SPELL_DAMAGE" or event=="SPELL_MISSED") then
        prune(t);return groundMark(ground[spell],dest,t,activeTarget)
    end
    if (event=="SPELL_AURA_APPLIED" or event=="SPELL_AURA_REFRESH")
       and (spell==55095 or spell==55078) and pestAt and pestTarget==activeTarget
       and t>=pestAt and t-pestAt<=.8 then
        prune(t);return mark(dest,t)
    end
    return false
end
function A.Count()
    local activeTarget=target()
    local t=clock()
    if t then prune(t) end
    if not activeTarget then return 0 end
    if not t then return 1 end
    local n=1
    for g in pairs(seen) do if g~=activeTarget and not dead[g] then n=n+1 end end
    return n
end
function A.IsAoE(count)
    local db=safe(R.FeatureDB)
    local mode=type(db)=="table" and db.aoeMode or "auto"
    if mode=="single" then return false end
    if mode=="aoe" then return true end
    return (tonumber(count) or A.Count())>=2
end
