-- GokoxRotation: Wrath 3.3.5a Balance Druid (Moonkin).
-- Warmane PvE sources (NOT Cataclysm/Retail Eclipse energy):
-- https://forum.warmane.com/showthread.php?t=66055
-- https://forum.warmane.com/showthread.php?page=2&t=66055
-- https://forum.warmane.com/showthread.php?t=482300
-- https://forum.warmane.com/showthread.php?t=451294
-- Wrath spell data: https://wotlk.evowow.com/?spell=48517 (Solar),
-- 48518 (Lunar), 48525 (Eclipse rank 3), 57865 (Nature's Splendor),
-- 57851 (Improved Insect Swarm), 48461,48465,48463,48468,770,
-- 53201,33831,48467,61384,29166,24858,16886.
-- Glyph aura IDs: https://wotlkdb.com/?spell=54845 (Starfire)
-- https://db.rising-gods.de/?spell=54828 (Starfall)
-- https://wotlk.evowow.com/?spell=54829 (Moonfire), 54830 (Insect Swarm)
-- https://wotlk.evowow.com/?spell=62134 (Typhoon application).
-- The forecast consumes elapsed cast/GCD time and known aura effects only;
-- it never predicts a new Eclipse or Nature's Grace from an unobserved crit.
local R=GokoxRotation
local WRATH,SF,MF,IS,FF,FFF=48461,48465,48463,48468,770,16857
local STARFALL,TREANTS,HURRICANE,TYPHOON,INNERVATE,MOONKIN=53201,33831,48467,61384,29166,24858
local SOLAR,LUNAR,GRACE=48517,48518,16886
local RANKS={
    [MF]={48463,48462,26988,26987,9835,9834,9833,8929,8928,8927,8926,8925,8924,8921},
    [IS]={48468,27013,24977,24976,24975,24974,5570},
    [WRATH]={48461,48459,26985,26984,9912,8905,6780,5180,5179,5178,5177,5176},
    [SF]={48465,48464,26986,25298,9876,9875,8951,8950,8949,2912},
    [STARFALL]={53201,53200,53199,48505},
    [HURRICANE]={48467,27012,17402,17401,16914},
}
local function Ready(c,id) return c:Known(id) and c:Ready(id) end
local function Has(c,name,id,alternate)
    if not c.Glyph then return false end
    local function on(v) return v==true or (tonumber(v) or 0)>0 end
    if on((c:Glyph(id))) then return true end
    if alternate and on((c:Glyph(alternate))) then return true end
    return on((c:Glyph(name)))
end
local function Talent(c,id,name,default)
    if c.Talent then
        local rank=tonumber((c:Talent(id)))
        if rank==nil then rank=tonumber((c:Talent(name))) end
        if rank~=nil then return math.max(0,rank) end
    end
    return default
end
local function Buff(c,id)
    local best=tonumber((c:Buff(id))) or 0
    if best>0 then return best end
    for _,rank in ipairs(RANKS[id] or {}) do
        if rank~=id then best=math.max(best,tonumber((c:Buff(rank))) or 0) end
    end
    return best
end
local function Dot(c,id)
    local best=tonumber((c:Debuff(id))) or 0
    if best>0 then return best end
    -- Actual aura IDs vary by trained rank. The engine intentionally avoids
    -- treating a different numeric aura ID as the exact requested one.
    for _,rank in ipairs(RANKS[id] or {}) do
        if rank~=id then best=math.max(best,tonumber((c:Debuff(rank))) or 0) end
    end
    return best
end
local function Any(c,id)
    if c.AnyDebuff then return math.max(Dot(c,id),tonumber((c:AnyDebuff(id))) or 0) end
    return Dot(c,id)
end
local function Since(c,id)
    local value=tonumber((c:Since(id)))
    return value and value>=0 and value or math.huge
end
local function Splendor(c) return math.min(1,Talent(c,57865,"Nature's Splendor",1)) end
local function MFDuration(c) return 12+3*Splendor(c) end
local function ISDuration(c) return 12+2*Splendor(c) end
local function SFGlyph(c) return Has(c,"Glyph of Starfire",54845,54871) end
local function MFGlyph(c) return Has(c,"Glyph of Moonfire",54829,54876) end
local function ISGlyph(c) return Has(c,"Glyph of Insect Swarm",54830,54872) end
local function TyphoonGlyph(c) return Has(c,"Glyph of Typhoon",62135,62134) end
local function StarfallCD(c) return Has(c,"Glyph of Starfall",54828,54874) and 60 or 90 end
local function SFExtension(c)
    if not SFGlyph(c) then return nil end
    local current=Dot(c,MF)
    if current<=0 then return nil end
    local since=Since(c,MF)
    if since==math.huge then return nil end -- unknown original application; do not guess
    local limit=math.max(0,MFDuration(c)+9-since)
    if limit<=current then return nil end
    return math.min(current+3,limit)
end
local function Cast(c,id,base)
    local talent=math.min(5,Talent(c,16814,"Starlight Wrath",5))
    local fallback=math.max(1,base-.1*talent)
    if c:Buff(GRACE)>math.max(0,tonumber(c.gcd) or 0) then fallback=fallback/1.2 end
    if c.CastTime then
        local actual=tonumber((c:CastTime(id,fallback)))
        if actual and actual>0 then return actual end
    end
    return fallback
end
local function ManaPct(c)
    local max,power=tonumber(c.maxPower) or 0,tonumber(c.power)
    if max>0 and power then return power/max*100 end
    return 100
end
local function TargetDuration(c)
    local t=tonumber(c.targetTTD or c.ttd)
    return t and t>0 and t or math.huge
end
local function IsMoving(c) return c.moving==true or (type(c.moving)=="number" and c.moving>0) end
local function Ranged(c)
    -- The actual 30yd Starfall radius can be shorter than talented nuke
    -- range. Respect an explicit out-of-range observation; the player still
    -- verifies safe position/nearby mobs before using a ground or AoE spell.
    if c.targetInRange==false or c.rangedRange==false then return false end
    if type(c.inRange)=="table" and c.inRange[WRATH]==0 and c.inRange[SF]==0 then return false end
    return true
end
local function Pick(c)
    local delay=math.max(0,tonumber(c.gcd) or 0)
    local mana=ManaPct(c)
    local hp=tonumber(c.healthPct) or 100
    local ttd=TargetDuration(c)
    local moving=IsMoving(c)
    local enemies=tonumber(c.enemyCount) or 1
    local aoe=c.aoe==true and enemies>=2
    local largePack=aoe and enemies>=3
    local ranged=Ranged(c)
    local lunar,solar=Buff(c,LUNAR),Buff(c,SOLAR)
    local L=lunar>delay+.05
    local S=solar>delay+.05
    local hasEclipse=Talent(c,48525,"Eclipse",3)>0
    local mf,is=Dot(c,MF),Dot(c,IS)
    local mfDue,isDue=mf<=delay+.08,is<=delay+.08
    local dotTarget=ttd>=5 and (c.boss or aoe or hp>=18)
    local usefulLong=(c.boss or aoe) and ttd>5 and (hp>2 or ttd~=math.huge)
    
    if Buff(c,MOONKIN)<=delay+.05 and Ready(c,MOONKIN) then
        return MOONKIN,"Enter Moonkin Form"
    end
    -- Faerie Fire is a shared raid debuff. Do not overwrite another druid's
    -- healthy regular/Feral FF merely because our own is missing.
    if dotTarget and (c.boss or aoe or hp>=55) and math.max(Any(c,FF),Any(c,FFF))<=delay+.08 and Ready(c,FF) then
        return FF,"Maintain raid Faerie Fire if absent"
    end
    if c.inCombat and mana<23 and Buff(c,INNERVATE)<=delay+.05 and Ready(c,INNERVATE) then
        return INNERVATE,"Innervate yourself for mana recovery"
    end
    if c.inCombat and usefulLong and ranged and mana>=18 and Ready(c,STARFALL) and Buff(c,STARFALL)<=delay+.05 and Since(c,STARFALL)>9.8 then
        return STARFALL,"Starfall on a durable boss or grouped enemies; verify safe radius"
    end
    if c.inCombat and usefulLong and ranged and mana>=13 and ttd>=12 and (c.boss or enemies>=3)
        and Ready(c,TREANTS) then
        return TREANTS,"Force of Nature on a target that will live long enough"
    end

    -- Hurricane is expensive and channeled. Only use it on confirmed packs
    -- with sufficient mana; never during movement. Typhoon is deliberately
    -- limited to its no-knockback glyph, so the rotation does not scatter
    -- the tank's mobs.
    if largePack and c.inCombat and ranged then
        if mana>=28 and TyphoonGlyph(c) and Ready(c,TYPHOON) then
            return TYPHOON,"Glyphed Typhoon AoE (no knockback)"
        end
        if not moving and mana>=38 and ttd>=4 and Ready(c,HURRICANE) then
            return HURRICANE,"Hurricane on confirmed grouped targets"
        end
    end

    if moving then
        if dotTarget and mana>=12 then
            if mfDue and Ready(c,MF) then return MF,"Moving: apply expired Moonfire" end
            if isDue and Ready(c,IS) then return IS,"Moving: apply expired Insect Swarm" end
        end
        return nil,"Moving: preserve existing DoTs and wait for an instant"
    end

    -- Wrath 3.3.5a Eclipse is a real random proc, not an energy meter. While
    -- Lunar is active cast Starfire; while Solar is active cast Wrath.
    -- Refresh the synergistic DoT if it is actually expired at the very
    -- start of that Eclipse. Avoid sacrificing mid-Eclipse nukes to clip
    -- DoTs; the next phase/transition gives another refresh window.
    local improvedIS=Talent(c,57851,"Improved Insect Swarm",3)
    if L or S then
        if L then
            if lunar-delay>=12 and dotTarget and mana>=12 and mfDue and (SFGlyph(c) or MFGlyph(c) or improvedIS>0) and Ready(c,MF) then
                return MF,"Fresh Lunar: expired Moonfire for Starfire synergy"
            end
            if Ready(c,SF) then return SF,"Lunar Eclipse: Starfire" end
            if Ready(c,WRATH) then return WRATH,"Starfire unavailable; use Wrath" end
        else
            if solar-delay>=12 and dotTarget and mana>=12 and isDue and (improvedIS>0 or ISGlyph(c) or c.boss) and Ready(c,IS) then
                return IS,"Fresh Solar: expired Insect Swarm for Wrath synergy"
            end
            if Ready(c,WRATH) then return WRATH,"Solar Eclipse: Wrath" end
            if Ready(c,SF) then return SF,"Wrath unavailable; use Starfire" end
        end
    end

    -- Outside Eclipse, continue the previous nuke to trigger the other
    -- Eclipse once eligible. A new fight opens with Wrath. The forecast
    -- advances aura expiry but never pretends a crit has occurred.
    local lastWrath,lastSF=Since(c,WRATH),Since(c,SF)
    local continueSF=hasEclipse and c.inCombat and lastSF<lastWrath and lastSF<45
    if dotTarget and mana>=12 then
        if continueSF then
            -- Coming out of Lunar: prep Insect Swarm for the coming Solar.
            if isDue and Ready(c,IS) then return IS,"Eclipse transition: refresh expired Insect Swarm" end
            if mfDue and Ready(c,MF) then return MF,"Refresh expired Moonfire (never clip)" end
        else
            -- Coming out of Solar / opening: prep Moonfire for the next Lunar.
            if mfDue and Ready(c,MF) then return MF,"Eclipse transition: refresh expired Moonfire" end
            if isDue and Ready(c,IS) then return IS,"Refresh expired Insect Swarm (never clip)" end
        end
    end
    if continueSF and Ready(c,SF) then return SF,"Seek Solar Eclipse with Starfire" end
    if Ready(c,WRATH) then return WRATH,hasEclipse and "Seek Lunar Eclipse with Wrath" or "Wrath filler" end
    if Ready(c,SF) then return SF,"Starfire filler" end
    return nil,"Wait for a usable Balance spell"
end

R.Specs.BALANCE={
    class="DRUID",tree=1,label="Balance Druid",powerType=0,
    spells={MOONKIN,FF,MF,IS,WRATH,SF,STARFALL,TREANTS,INNERVATE,HURRICANE,TYPHOON},
    ranks=RANKS,
    -- The Wrath spellbook/readiness APIs resolve the learned rank and real
    -- mana usability. Do not guess absolute mana after talents/clearcasting.
    -- Aura durations, glyph cooldowns and hard-cast timing are simulated.
    sim={
        [MOONKIN]={cooldown=0,gcd=1.5,selfCast=true,buffs={[MOONKIN]=3600}},
        [FF]={cooldown=0,gcd=1.5,debuffs={[FF]=300}},
        [MF]={cooldown=0,gcd=1.5,debuffs={[MF]=MFDuration}},
        [IS]={cooldown=0,gcd=1.5,debuffs={[IS]=ISDuration}},
        [WRATH]={cooldown=0,gcd=1.5,castTime=function(c) return Cast(c,WRATH,2) end},
        [SF]={cooldown=0,gcd=1.5,castTime=function(c) return Cast(c,SF,3.5) end,
              debuffs={[MF]=SFExtension}},
        [STARFALL]={cooldown=StarfallCD,gcd=1.5,selfCast=true,buffs={[STARFALL]=10}},
        [TREANTS]={cooldown=180,gcd=1.5,selfCast=true},
        [INNERVATE]={cooldown=180,gcd=1.5,selfCast=true,buffs={[INNERVATE]=10}},
        [HURRICANE]={cooldown=0,gcd=1.5,castTime=10,selfCast=true},
        [TYPHOON]={cooldown=20,gcd=1.5,selfCast=true},
    },
    pick=Pick,
}
