-- GokoxRotation: Wrath 3.3.5a Retribution, single-target and cleave.
-- AoE: https://forum.warmane.com/showthread.php?page=13&t=325565
-- https://forum.warmane.com/showthread.php?page=9&t=325565
-- Sources (WoTLK/Warmane, not Retail):
-- https://forum.warmane.com/showthread.php?page=7&t=325565
-- https://forum.warmane.com/showthread.php?page=22&t=325565
-- https://forum.warmane.com/showthread.php?t=341579
-- https://wotlk.evowow.com/?itemset=900 (251/264/277 Ret T10 reset bonus)
-- https://wotlk.evowow.com/?spell=59578 (instant rank-2 Art of War proc)
-- https://wotlk.evowow.com/?spell=53489 (rank-1 proc is NOT instant)
-- Spell IDs and base cooldowns: wotlk.evowow.com/?spell=35395, 53385,
-- 53408, 20271, 48806, 48819, 48801, 48817, 31884, 54428, 31801, 53736.
local R=GokoxRotation
local CS,DS,JOW,JOL,HOW,CON,EXO,HW = 35395,53385,53408,20271,48806,48819,48801,48817
local AW,PLEA,SOV,SOC,SOCMD,SOR=31884,54428,31801,53736,20375,21084
local AOW2=59578
local LIGHT,WISDOM=20185,20186
local HV,BC=31803,53742
local RET_SLOTS={1,3,5,7,10}
local function T10Piece(id)
    return id and ((id>=50324 and id<=50328) or (id>=51160 and id<=51164) or (id>=51275 and id<=51279))
end
local function HasT10()
    local count=0
    for _,slot in ipairs(RET_SLOTS) do
        local id=GetInventoryItemID and GetInventoryItemID("player",slot)
        if not id and GetInventoryItemLink then
            local link=GetInventoryItemLink("player",slot)
            if link then id=tonumber(link:match("item:(%d+)")) end
        end
        if T10Piece(id) then count=count+1 end
    end
    return count>=2
end
local checkAt,cached=nil,false
local function T10(c)
    if c.retT10~=nil then return c.retT10==true or c.retT10==1 end
    local now=GetTime and GetTime() or 0
    if not checkAt or now<checkAt or now-checkAt>=2 then
        cached=HasT10();checkAt=now
    end
    return cached
end
local function Ready(c,id)
    return c:Known(id) and c:Ready(id)
end
local function Buff(c,id)
    local remain=c:Buff(id); return tonumber(remain) or 0
end
local function Debuff(c,id)
    local remain,stacks=c:Debuff(id)
    return tonumber(remain) or 0,tonumber(stacks) or 0
end
local function Remain(c,id)
    return Buff(c,id)>math.max(0,tonumber(c.gcd) or 0)+0.05
end
local function CanHolyWrath(c)
    local typeName=c.creatureType
    if not typeName and UnitCreatureType then typeName=UnitCreatureType("target") end
    return typeName=="Undead" or typeName=="Demon"
        or (CREATURE_TYPE_UNDEAD and typeName==CREATURE_TYPE_UNDEAD)
        or (CREATURE_TYPE_DEMON and typeName==CREATURE_TYPE_DEMON)
end
local function ActiveSeal(c)
    if Remain(c,SOV) then return SOV end
    if Remain(c,SOC) then return SOC end
    if Remain(c,SOCMD) then return SOCMD end
    if Remain(c,SOR) then return SOR end
end
local function PreferredSeal(c,pack)
    if pack and c:Known(SOCMD) then return SOCMD end
    if c:Known(SOV) then return SOV end
    if c:Known(SOC) then return SOC end
    if c:Known(SOCMD) then return SOCMD end
    if c:Known(SOR) then return SOR end
end
local function ManaPct(c)
    if tonumber(c.maxPower) and c.maxPower>0 and tonumber(c.power) then
        return 100*c.power/c.maxPower
    end
    return 100
end
local function Judge(c,mana)
    -- Preserve a Light judgement already maintained by this player unless mana
    -- is tight. Otherwise prefer Wisdom. Never alternate to evade shared CD.
    local light=Debuff(c,LIGHT)
    local wis=Debuff(c,WISDOM)
    if c:Known(JOL) and light>0 and wis<=0 and mana>=40 then return JOL end
    if c:Known(JOW) then return JOW end
    if c:Known(JOL) then return JOL end
end
local function Pick(c)
    local mana=ManaPct(c)
    local hp=tonumber(c.healthPct) or 100
    local execute=hp<=20 and hp>0
    local aoe=c.aoe==true
    local enemies=aoe and math.max(2,tonumber(c.enemyCount) or 3) or 1
    local pack=aoe and enemies>=3
    local melee=c.meleeRange~=false
    local chosenSeal,activeSeal=PreferredSeal(c,pack),ActiveSeal(c)
    if chosenSeal and not activeSeal and Ready(c,chosenSeal) then
        return chosenSeal,chosenSeal==SOCMD and "Seal of Command for sustained AoE" or "Maintain Vengeance/Corruption for sustained single-target damage"
    end
    -- Don't throw away established boss seal stacks for a brief add wave or
    -- spend a global switching seals on two-target cleave. On a sustained
    -- trash pack switch only if a ready Divine Storm wouldn't be delayed.
    if chosenSeal and activeSeal and activeSeal~=chosenSeal and Ready(c,chosenSeal) then
        if not aoe and c.boss then return chosenSeal,"Maintain Vengeance/Corruption for sustained single-target damage" end
        if pack and chosenSeal==SOCMD and not c.boss and mana>=25 and not (melee and Ready(c,DS))
            and (tonumber((c:Since(SOCMD))) or math.huge)>8 then
            return SOCMD,"Seal of Command for sustained pack damage"
        end
    end
    local judge=Judge(c,mana)
    local lastStorm=c:Since(DS)
    local reset=type(lastStorm)=="number" and lastStorm>=0 and lastStorm<9.8
    -- Always recommend a real ready Tier 10 Storm, even immediately after
    -- another Storm. There is no minimum time between actual reset procs.
    local t10=T10(c) or reset
    if (aoe or t10) and melee and Ready(c,DS) then
        return DS,aoe and "Divine Storm AoE priority" or "Divine Storm ready (Tier 10 reset priority)"
    end
    -- Wings are off the global cooldown; advise after a ready Storm but
    -- ahead of other strikes when the boss burst conditions are met.
    local _,hv=Debuff(c,HV);local _,bc=Debuff(c,BC)
    if c.inCombat and c.boss and activeSeal and not Remain(c,AW) and Ready(c,AW)
        and (math.max(hv,bc)>=5 or (tonumber(c.elapsed) or 0)>=10 or execute or activeSeal==SOCMD or activeSeal==SOR) then
        return AW,"Avenging Wrath boss burst"
    end
    if mana<35 and judge and Ready(c,judge) then return judge,"Judgement for mana" end
    if pack and melee and mana>=35 and Ready(c,CON) then return CON,"Consecration under clustered enemies" end
    if pack and melee and mana>=35 and CanHolyWrath(c) and Ready(c,HW) then return HW,"Holy Wrath against undead/demon pack" end
    if t10 and melee and Ready(c,CS) then return CS,"Crusader Strike (endgame Tier 10 priority)" end
    if judge and Ready(c,judge) then return judge,"Judgement off cooldown" end
    if execute and Ready(c,HOW) then return HOW,"Hammer of Wrath execute" end
    if mana<35 and Ready(c,PLEA) and not Remain(c,PLEA) then return PLEA,"Divine Plea mana recovery" end
    if melee and Ready(c,CS) then return CS,"Crusader Strike off cooldown" end
    if melee and Ready(c,DS) then return DS,"Divine Storm off cooldown" end
    -- Plea fills otherwise idle globals without replacing normal high-priority
    -- strikes. Avoid mana-heavy ground/AoE fillers when mana is low.
    if mana<60 and Ready(c,PLEA) and not Remain(c,PLEA) then return PLEA,"Restore mana before expensive fillers" end
    if melee and mana>=25 and Ready(c,CON) then return CON,"Consecration filler" end
    -- Rank 1 Art of War only shortens the cast. Rank 2 is instant; a hard
    -- cast resets swing timing, so never recommend it in the raid rotation.
    if Remain(c,AOW2) and Ready(c,EXO) then return EXO,"Instant Exorcism (Art of War)" end
    if melee and mana>=35 and CanHolyWrath(c) and Ready(c,HW) then return HW,"Holy Wrath on undead/demon filler" end
    return nil,"Wait for a usable ability; maintain auto-attacks"
end
R.Specs.RET={
    class="PALADIN",tree=3,label="Retribution Paladin",powerType=0,
    spells={CS,DS,JOW,JOL,HOW,CON,EXO,HW,AW,PLEA,SOV,SOC,SOCMD,SOR},
    -- Cooldowns use common max-level 3.3.5a Ret values. Mana costs and gains
    -- depend on actual base mana/talents/glyphs and on hits/procs; never
    -- pretend that a percentage of *maximum* mana is the absolute cost.
    -- Plea restores mana over time, not all at once. RNG effects are read live.
    sim={
        [CS]={cooldown=4,gcd=1.5},
        [DS]={cooldown=10,gcd=1.5},
        [JOW]={cooldown=8,gcd=1.5,debuffs={[WISDOM]=20}},
        [JOL]={cooldown=8,gcd=1.5,debuffs={[LIGHT]=20}},
        [HOW]={cooldown=6,gcd=1.5},
        [CON]={cooldown=8,gcd=1.5},
        [EXO]={cooldown=15,gcd=1.5,consumeBuffs={AOW2}},
        [HW]={cooldown=30,gcd=1.5},
        [AW]={cooldown=120,gcd=0,buffs={[AW]=20}},
        [PLEA]={cooldown=60,gcd=1.5,buffs={[PLEA]=15}},
        [SOV]={cooldown=0,gcd=1.5,buffs={[SOV]=1800},consumeBuffs={SOC,SOCMD,SOR}},
        [SOC]={cooldown=0,gcd=1.5,buffs={[SOC]=1800},consumeBuffs={SOV,SOCMD,SOR}},
        [SOCMD]={cooldown=0,gcd=1.5,buffs={[SOCMD]=1800},consumeBuffs={SOV,SOC,SOR}},
        [SOR]={cooldown=0,gcd=1.5,buffs={[SOR]=1800},consumeBuffs={SOV,SOC,SOCMD}},
    },
    hasRetT10=HasT10,pick=Pick,
}
