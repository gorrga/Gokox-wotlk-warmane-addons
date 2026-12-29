-- Warmane WotLK 3.3.5a Fury: single-target or cleave priority, advice only.
-- Rotation rationale: Warmane Inform guide (BT/WW, procced Slam, safe Execute)
-- https://forum.warmane.com/showthread.php?t=211093
-- Klinda guide (BT > WW single target, don't clip core CDs, manage HS rage)
-- https://forum.warmane.com/showthread.php?t=449174
-- Filler/cooldown timing: https://forum.warmane.com/showthread.php?t=424566
-- Spell IDs/costs/cooldowns verified against 3.3.5a client-data Spell.dbc SQL:
-- https://github.com/wowgaming/client-data/releases/tag/dbc_sql_v1
-- 4pc T10 reduced-Slam-GCD aura: AzerothCore 3.3.5a reference
-- https://www.azerothcore.org/doxygen/d8/d08/spell__warrior_8cpp.html
-- Live cooldowns/auras always override forecast assumptions. No combat actions.

local R = GokoxRotation
local BT, WW, SLAM = 23881, 1680, 47475
local HS, EXECUTE, THROW = 47450, 47471, 57755
local DEATH_WISH, RECKLESSNESS, BLOODRAGE = 12292, 1719, 2687
local BLOODSURGE, SLAM_FAST, CLEAVE, WW_GLYPH = 46916, 71072, 47520, 58370

local function Ready(c, id)
    return c:Known(id) and c:Ready(id)
end

local function CD(c,id)
    if not c:Known(id) then return math.huge end
    return tonumber(c:CD(id)) or math.huge
end

local function Buff(c,id)
    local remaining = c:Buff(id)
    return tonumber(remaining) or 0
end

local function pick(c)
    local rage = tonumber(c.power) or 0
    local hp = tonumber(c.healthPct) or 100
    local ownHealth = tonumber(c.playerHealthPct) or 100
    local gcd = math.max(0, tonumber(c.gcd) or 0)
    local executePhase = hp > 0 and hp < 20
    local aoe=c.aoe==true
    local dump=aoe and c:Known(CLEAVE) and CLEAVE or HS
    local dumpThreshold=dump==CLEAVE and 75 or (executePhase and 80 or 65)
    local btCD, wwCD = CD(c,BT), CD(c,WW)
    -- Bloodrage is off-GCD; don't waste rage or spend health when critically low.
    -- The forecast credits only 20 immediate rage, not periodic ticks or auto attacks.
    if c.inCombat and rage < 25 and ownHealth > 35 and Ready(c,BLOODRAGE) then
        return BLOODRAGE,"Generate rage (health cost)"
    end
    -- Both swing replacements are queued, NOT globals. Cleave costs more
    -- than Heroic Strike and lacks its Glyph rage refund, so reserve more rage.
    if c.inCombat and rage >= dumpThreshold and
        not c:Queued(HS) and not c:Queued(CLEAVE) and Ready(c,dump) then
        if dump==CLEAVE then return CLEAVE,"Queue Cleave with excess rage (2+ enemies)" end
        return HS,"Queue Heroic Strike with excess rage"
    end
    -- On a pack, Whirlwind hits multiple mobs: give it priority over BT.
    if aoe and Ready(c,WW) and rage >= 25 then return WW,"Whirlwind AoE priority" end
    if Ready(c,BT) and rage >= 20 then return BT,"Bloodthirst on cooldown" end
    if Ready(c,WW) and rage >= 25 then return WW,"Whirlwind on cooldown" end

    local free = math.min(btCD,wwCD)-gcd
    local fullFree = free >= 1.48
    local slamTime = Buff(c,BLOODSURGE)
    local slamGCD = Buff(c,SLAM_FAST) > gcd + 0.08 and 1 or 1.5
    local procUsable = slamTime > gcd + 0.08 and rage >= 15 and Ready(c,SLAM)
    local expiring = procUsable and slamTime <= gcd + 1.55

    -- A last-chance Bloodsurge may fill a short gap. Otherwise don't spend
    -- GCDs on fillers when a core attack would become available sooner.
    if expiring and free > 0.08 then return SLAM,"Instant Slam proc about to expire" end

    -- Damage cooldowns only on a boss already being fought, in a free GCD;
    -- the player must still decide whether the current encounter phase is safe.
    -- Keep some rage and ignore both cooldowns when the target is almost dead.
    if c.boss and c.inCombat and hp > 3 and ownHealth > 50 and fullFree then
        if rage >= 35 and Buff(c,DEATH_WISH) <= gcd and Ready(c,DEATH_WISH) then
            return DEATH_WISH,"Death Wish in free GCD; use when safe"
        end
        if rage >= 45 and Buff(c,RECKLESSNESS) <= gcd and Ready(c,RECKLESSNESS) then
            return RECKLESSNESS,"Recklessness in free GCD; use when safe"
        end
    end
    -- Bloodsurge only: never hard-cast Slam in this boss rotation.
    if procUsable and free >= slamGCD - 0.02 then
        return SLAM,"Instant Slam in free GCD"
    end
    -- Execute spends up to 30 rage. It is a filler only below 20%; reserve
    -- 25 rage after its worst-case cost for the next core action.
    if executePhase and fullFree and rage >= 55 and Ready(c,EXECUTE) then
        return EXECUTE,"Execute filler; retain rage for core attacks"
    end
    if (fullFree or rage < 20) and Ready(c,THROW) then
        return THROW,"Heroic Throw filler"
    end
    return nil,"Pool rage / wait for Bloodthirst or Whirlwind"
end

R.Specs.FURY = {
    class="WARRIOR", tree=2, label="Fury Warrior", powerType=1,
    spells={BT,WW,SLAM,HS,EXECUTE,THROW,DEATH_WISH,RECKLESSNESS,BLOODRAGE,CLEAVE},
    -- Conservative simulation costs, typical Fury glyph/talent cooldowns
    -- (8s Whirlwind, 2min Death Wish, 200s Recklessness, 40s Bloodrage).
    -- Random procs/autoattack rage not predicted. T10 Slam may be 1s live,
    -- but static forecast GCD is conservatively 1.5 to avoid inventing charges.
    sim={
        [BT]={cooldown=4,gcd=1.5,cost=20},
        [WW]={cooldown=function(c) return (c.Glyph and not c:Glyph(WW_GLYPH)) and 10 or 8 end,gcd=1.5,cost=25},
        [SLAM]={cooldown=0,gcd=1.5,cost=15,consumeBuffs={BLOODSURGE,SLAM_FAST}},
        [HS]={cooldown=0,gcd=0,cost=15,queued=true},
        [CLEAVE]={cooldown=0,gcd=0,cost=20,queued=true},
        [EXECUTE]={cooldown=0,gcd=1.5,cost=30},
        [THROW]={cooldown=60,gcd=1.5,cost=0},
        [DEATH_WISH]={cooldown=120,gcd=1.5,cost=10,selfCast=true,buffs={[DEATH_WISH]=30}},
        [RECKLESSNESS]={cooldown=200,gcd=1.5,cost=0,selfCast=true,buffs={[RECKLESSNESS]=12}},
        [BLOODRAGE]={cooldown=40,gcd=0,cost=0,gain=20,selfCast=true,buffs={[29131]=10}},
    },
    pick=pick,
}
