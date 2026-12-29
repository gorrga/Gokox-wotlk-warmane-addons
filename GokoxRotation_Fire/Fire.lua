-- WotLK 3.3.5a Fire Mage, advice only. TTW and Frostfire variants.
-- Warmane PvE rotation discussion and crit debuff:
-- https://forum.warmane.com/showthread.php?t=383211
-- https://forum.warmane.com/showthread.php?p=3094450
-- Frostfire-specific glyphs, proc priority and non-clipping bomb:
-- https://forum.warmane.com/showthread.php?t=92538
-- Cooldown and AoE timing (manual placement; no automatic target selection):
-- https://forum.warmane.com/showthread.php?p=3207331&t=462936&viewfull=1
-- https://forum.warmane.com/showthread.php?t=371051&page=2
-- Spell IDs, listed rank-80 costs/cooldowns from client Spell.dbc SQL:
-- https://github.com/wowgaming/client-data/releases/tag/dbc_sql_v1
local R=GokoxRotation
local FB,FFB,PYRO,LB,SCORCH,FIREBLAST=42833,47610,42891,55360,42859,42873
local COMB,IMAGE,ICY,EVO=11129,55342,12472,12051
local FLAME,BLIZZ=42926,42940
local HOT,SCORCH_AURA,CLEAR,STARTER=48108,22959,12536,54741
local FBGLYPH,FFBGLYPH=56368,61205
local function ready(c,id) return c:Known(id) and c:Ready(id) end
local function remain(c,id,any)
    local v
    if any and c.AnyDebuff then v=c:AnyDebuff(id) else v=c:Debuff(id) end
    return tonumber(v) or 0
end
local function buff(c,id)
    local n=c:Buff(id);return tonumber(n) or 0
end
local function talent(c,id)
    if not c.Talent then return 0 end
    local n=c:Talent(id);return tonumber(n) or 0
end
local function glyph(c,id) return c.Glyph and c:Glyph(id) or false end
local function cast(c,id,fallback)
    if c.CastTime then
        local v=c:CastTime(id,fallback)
        if tonumber(v) and v>0 then return v end
    end
    return fallback
end
local function hasteChannel(c,seconds)
    -- WotLK channels use haste; approximate from observed GCD if available.
    local g=tonumber(c.gcdDuration) or 1.5
    return seconds*math.max(2/3,math.min(1,g/1.5))
end
local function filler(c)
    -- TTW (Arcane investment) takes precedence over an old/mistaken glyph.
    if c:Known(FFB) and (not c:Known(FB) or (talent(c,55340)==0 and
        (glyph(c,FFBGLYPH) or talent(c,15047)>0 or c:Known(ICY)))) then
        return FFB,"Frostfire Bolt filler"
    end
    return FB,"Fireball filler (TTW)"
end
local function critMissing(c)
    local longest=0
    -- Improved Scorch, all Improved Shadow Bolt ranks and Winter's Chill
    -- share the 5% spell-crit debuff; don't overwrite active raid coverage.
    for _,id in ipairs({SCORCH_AURA,17794,17797,17798,17799,17800,12579}) do
        longest=math.max(longest,remain(c,id,true))
    end
    -- The cast is useful only if this debuff is absent at its impact.
    return longest<=(tonumber(c.gcd) or 0)+cast(c,SCORCH,1.5)+.05
end
local function pick(c)
    local gcd=math.max(0,tonumber(c.gcd) or 0)
    local hp=tonumber(c.healthPct) or 100
    local mana=(tonumber(c.power) or 0)/math.max(1,tonumber(c.maxPower) or 1)
    local moving=c.moving==true
    local aoe=c.aoe==true
    local enemies=tonumber(c.enemyCount) or 0
    local longTarget=c.boss or hp>=25
    -- Evocation only after Hot Streak; low mana delays a damage GCD more
    -- than preserving a possible future proc. Player must choose a safe channel.
    if buff(c,HOT)>gcd+.08 and ready(c,PYRO) then
        return PYRO,"Instant Pyroblast (Hot Streak)"
    end
    if c.inCombat and not moving and mana<.20 and ready(c,EVO) then
        return EVO,"Low mana: Evocation, channel if safe"
    end
    if not moving and longTarget and talent(c,12873)>0 and critMissing(c)
       and c:Since(SCORCH)>.7 and ready(c,SCORCH) then
        return SCORCH,"Apply missing raid spell-crit debuff"
    end
    -- Never clip a pending Living Bomb explosion. A conservative short
    -- guard also covers the live server aura delay immediately after casting.
    if longTarget and remain(c,LB,false)<=math.max(0,gcd-.15)
       and c:Since(LB)>.6 and ready(c,LB) then
        return LB,"Living Bomb expired; reapply"
    end
    if c.inCombat and c.boss and hp>3 then
        if buff(c,COMB)<=gcd and buff(c,28682)<=gcd and ready(c,COMB) then
            return COMB,"Combustion on active boss (off GCD)"
        end
        if buff(c,ICY)<=gcd and ready(c,ICY) then
            return ICY,"Icy Veins on active boss (off GCD)"
        end
        if mana>.15 and ready(c,IMAGE) then
            return IMAGE,"Mirror Image on active boss"
        end
    end
    if aoe and (enemies>=3 or enemies==0) and mana>.20 then
        if buff(c,STARTER)>gcd and ready(c,FLAME) then
            return FLAME,"Instant Flamestrike; manually place on pack"
        end
        -- One Flamestrike ground DoT per 8 seconds; don't suggest
        -- overlapping casts of the same rank. Blizzard is a manual channel.
        if not moving and c:Since(FLAME)>=8 and ready(c,FLAME) then
            return FLAME,"Flamestrike; manually place on pack"
        end
        if not moving and ready(c,BLIZZ) then
            return BLIZZ,"Blizzard; manually place and channel on pack"
        end
    end
    if moving then
        if ready(c,FIREBLAST) then return FIREBLAST,"Instant Fire Blast while moving" end
        return nil,"Moving: wait for instant spell or stop to cast"
    end
    local id,reason=filler(c)
    if ready(c,id) then return id,reason end
    local alternate=id==FB and FFB or FB
    if ready(c,alternate) then return alternate,"Available spell filler" end
    if ready(c,SCORCH) then return SCORCH,"Low-cost Scorch filler" end
    return nil,"No available cast; recover mana or move into range"
end
-- Forecast: base mana at level 80, conservative unmodified spell costs;
-- observed clearcasting is consumed, but future crits, mana returns, Hot
-- Streak, Firestarter and tier-10 procs are deliberately not fabricated.
local function cost(p,clears)
    return function(c)
        if clears and buff(c,CLEAR)>(tonumber(c.gcd) or 0) then return 0 end
        return (tonumber(c.baseMana) or 3268)*p/100
    end
end
local function hard(id,s)
    return function(c) return cast(c,id,s) end
end
local function fireballTime(c)
    local base=3.5-.1*talent(c,11069)-(glyph(c,FBGLYPH) and 0.15 or 0)
    -- Improved Fireball grants .1 second per point; live API preferred.
    return cast(c,FB,base)
end
R.Specs.FIRE={
    class="MAGE",tree=2,label="Fire Mage",powerType=0,
    spells={FB,FFB,PYRO,LB,SCORCH,FIREBLAST,COMB,IMAGE,ICY,EVO,FLAME,BLIZZ},
    sim={
        [FB]={cost=cost(19,true),consumeBuffs={CLEAR},castTime=fireballTime},
        [FFB]={cost=cost(14,true),consumeBuffs={CLEAR},castTime=hard(FFB,3)},
        [PYRO]={cost=cost(22,true),consumeBuffs={HOT,CLEAR},castTime=0,debuffs={[PYRO]=12}},
        [LB]={cost=cost(22,true),consumeBuffs={CLEAR},castTime=0,debuffs={[LB]=12}},
        [SCORCH]={cost=cost(8,true),consumeBuffs={CLEAR},castTime=hard(SCORCH,1.5),
                  debuffs={[SCORCH_AURA]=function(c) if talent(c,12873)>=3 then return 30 end end}},
        [FIREBLAST]={cost=cost(21,true),consumeBuffs={CLEAR},cooldown=8,castTime=0},
        [COMB]={cooldown=120,gcd=0,selfCast=true,castTime=0,buffs={[28682]=10}},
        [IMAGE]={cost=cost(10,false),cooldown=180,selfCast=true,castTime=0},
        [ICY]={cost=cost(3,false),cooldown=180,gcd=0,selfCast=true,castTime=0,buffs={[ICY]=20}},
        [EVO]={cooldown=240,selfCast=true,castTime=function(c) return hasteChannel(c,8) end,
               gain=function(c) return (c.maxPower or 0)*.60 end},
        [FLAME]={cost=function(c)
            if buff(c,STARTER)>(tonumber(c.gcd) or 0) then return 0 end
            return cost(30,true)(c) end,consumeBuffs={CLEAR,STARTER},castTime=function(c)
            if buff(c,STARTER)>(tonumber(c.gcd) or 0) then return 0 end
            return cast(c,FLAME,2) end},
        [BLIZZ]={cost=cost(74,true),consumeBuffs={CLEAR},castTime=function(c) return hasteChannel(c,8) end}
    },
    pick=pick
}
