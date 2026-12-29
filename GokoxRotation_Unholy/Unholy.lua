-- Warmane 3.3.5a single-target and AoE Unholy (Scourge Strike build).
-- AoE: https://forum.warmane.com/showthread.php?t=344509
-- https://wotlkdb.com/?spell=49938 and https://wotlkdb.com/?spell=49941
-- Guide: https://forum.warmane.com/showthread.php?t=344509
-- Manual disease cycle: IT, PS, BS, SS, BS, DC; then SS/rune spend.
-- Alternative builds and snapshot timing: https://forum.warmane.com/showthread.php?t=349829
-- No automatic casting, presence switching, Army, ground targeting, or pet commands.
-- Death and Decay is only an icon recommendation; player places the ground spell.
local R = GokoxRotation
local IT, PS, BS, SS, DC = 45477, 45462, 45902, 55090, 47541
local GARG, ERW, HORN, BONE, BT = 49206, 47568, 57330, 49222, 45529
local FF, BP, DES = 55095, 55078, 66803
local PEST,DND,BB=50842,49938,49941
local function diseaseGlyph(c)
    return c.Glyph and (c:Glyph(63334)==true or c:Glyph(63334)==1 or c:Glyph(63959)==true or c:Glyph(63959)==1) or false
end
local function talent(c, name, default)
    if c.Talent then
        local rank=c:Talent(name)
        if rank~=nil then return tonumber(rank) or 0 end
    end
    return default or 0
end
local function diseaseDuration(c)
    return 15+3*math.min(2,talent(c,"Epidemic",2))
end
local function reaping(c)
    return talent(c,"Reaping",0)>=3
end
local function dndCooldown(c)
    return 30-5*math.min(3,math.max(0,talent(c,"Morbidity",0)))
end
local function desolation(c)
    local longest = 0
    for _, id in ipairs({63583,66800,66801,66802,66803}) do
        longest = math.max(longest, c:Buff(id) or 0)
    end
    return longest
end
local function knownReady(c, id)
    return c:Known(id) and c:Ready(id)
end
local function pick(c)
    local aoe=c.aoe==true
    local enemies=aoe and math.max(2,tonumber(c.enemyCount) or 3) or 1
    local melee=c.meleeRange~=false
    local f, b = c:Debuff(FF) or 0, c:Debuff(BP) or 0
    local des = desolation(c)
    local power = c.power or 0
    local maxPower = c.maxPower or 100
    local elapsed = c.elapsed or 0
    local gcd = math.max(c.gcd or 0, 1.5)
    local gargReady = c.boss and c.inCombat and c:Known(GARG) and (c:CD(GARG) or 0) <= 0
    local gargSoon = c.boss and c.inCombat and c:Known(GARG) and (c:CD(GARG) or 0) <= 6

    -- Single-target Unholy uses manual reapplication, never Pestilence.
    -- Only reapply the missing disease, or one that will expire before the
    -- next legal GCD. Keep the other disease and its tick timing intact.
    local due=math.max(0,c.gcd or 0)+0.10
    if f <= due and c:CanRunes(0,1,0) and knownReady(c, IT) then
        return IT, "Apply missing Frost Fever"
    end
    if b <= due and c:CanRunes(0,0,1) and knownReady(c, PS) then
        return PS, "Apply missing Blood Plague"
    end

    -- AoE: spread the player's two diseases before spending on pack damage.
    -- Ordinary Pestilence never refreshes the primary target without its glyph.
    local both=f>due and b>due
    local function since(id)
        local v=tonumber((c:Since(id)))
        return v and v>=0 and v or math.huge
    end
    local sincePest=since(PEST)
    local newest=math.min(since(IT),since(PS))
    local spreadDue=sincePest>=12 or (sincePest>3 and sincePest>newest+.15)
    if aoe and melee and both and c:CanRunes(1,0,0) and knownReady(c,PEST) then
        -- This spec intentionally uses manual primary-disease refresh. Pesti
        -- is only recommended to spread; if the glyph happens to be fitted,
        -- forecasting still models the real refresh effect.
        if spreadDue and math.min(f,b)>due+3 then return PEST,"Spread both diseases to pack" end
    end
    local dnd=aoe and enemies>=3 and c.inCombat and both and c:CanRunes(1,1,1) and knownReady(c,DND)
    -- Establish Desolation early but reserve the last B rune if a ready
    -- Death and Decay can hit the pack. Maintain Desolation on the next B rune.
    if des <= gcd and (c:Since(BS) or 999) >= 17
      and c:CanRunes(1,0,0) and knownReady(c, BS) and (not dnd or c:CanRunes(2,1,1)) then
        return BS, "Maintain Desolation"
    end

    -- Snapshot a proc if it appears; don't stall a useful gargoyle indefinitely.
    local proc = (c:Buff(53365) or 0) > 0 or (c:Buff(2825) or 0) > 0
      or (c:Buff(32182) or 0) > 0 or (c:Buff(53908) or 0) > 0
      or (c:Buff(54758) or 0) > 0
    if gargReady and power >= 60 and f > 0 and b > 0
      and (proc or elapsed >= 9 or c.smartBurst) and knownReady(c, GARG) then
        return GARG, "Summon Gargoyle"
    end

    -- Spend RP before capping, preserving enough for the imminent Gargoyle.
    if power >= maxPower - 15 and power >= 40
      and (not gargSoon or power >= 100) and knownReady(c, DC) then
        return DC, "Prevent runic power cap"
    end
    if dnd then return DND,"Death and Decay on clustered pack (place manually)" end
    if aoe and enemies>=3 and melee and both and des>gcd and sincePest<12
      and c:CanRunes(1,0,0) and knownReady(c,BB)
      and ((tonumber((c:CD(DND))) or math.huge)>2 or c:CanRunes(2,0,0)) then
        return BB,"Blood Boil on diseased pack"
    end
    if f > due and b > due and c:CanRunes(0,1,1) and knownReady(c, SS) then
        return SS, "Scourge Strike"
    end
    -- Bone Shield is best applied pre-pull, or during a spare rune window.
    if c:Known(BONE) and (c:Buff(BONE) or 0) <= 0 and (not c.inCombat or elapsed >= 12)
      and c:CanRunes(0,0,1) and knownReady(c, BONE) then
        return BONE, "Reapply Bone Shield"
    end
    if c:CanRunes(1,0,0) and knownReady(c, BS)
      and (not c.NativeRunes or c:NativeRunes("b")>0) then
        return BS, "Spend blood rune"
    end
    if c.boss and c.inCombat and elapsed >= 4
      and not c:CanRunes(1,0,0) and not c:CanRunes(0,1,0) and not c:CanRunes(0,0,1)
      and knownReady(c, ERW) then
        return ERW, "Refresh all runes"
    end
    if power >= 40 and (not gargSoon or power >= 100) and knownReady(c, DC) then
        return DC, "Spend runic power"
    end
    if c.inCombat and (c.playerHealthPct or 100) > 40 and not c:CanRunes(1,0,0)
      and not c:CanRunes(0,1,0) and not c:CanRunes(0,0,1) and knownReady(c, BT) then
        return BT, "Activate a death rune"
    end
    if knownReady(c, HORN) and power <= maxPower - 10 then
        return HORN, "Generate runic power"
    end
    return nil, "Wait for runes or runic power"
end
R.Specs.UNHOLY = {
    class = "DEATHKNIGHT", tree = 3, label = "Unholy DK", powerType = 6,
    spells = {IT, PS, BS, SS, DC, GARG, ERW, HORN, BONE, BT, PEST, DND, BB},
    sim = {
        -- Disease durations and RP are conservative base values. Actual combat
        -- events continually correct the forecast for talents/procs/rune state.
        [IT]   = {runes={f=1}, gain=10, debuffs={[FF]=diseaseDuration}},
        [PS]   = {runes={u=1}, gain=10, debuffs={[BP]=diseaseDuration}},
        [BS]   = {runes={b=1}, gain=10, buffs={[DES]=20}, bloodToDeath=reaping},
        [PEST] = {runes={b=1},gain=10,bloodToDeath=reaping,refreshDiseases=diseaseGlyph},
        [DND]  = {runes={b=1,f=1,u=1},gain=15,cooldown=dndCooldown,selfCast=true},
        [BB]   = {runes={b=1},gain=10,selfCast=true},
        [SS]   = {runes={f=1,u=1}, gain=15},
        [DC]   = {cost=40},
        [GARG] = {cost=60,cooldown=180},
        [ERW]  = {gain=25,cooldown=300,gcd=0,runeReset=true,selfCast=true},
        [HORN] = {gain=10,cooldown=20,selfCast=true},
        [BONE] = {runes={u=1},gain=10,cooldown=60,selfCast=true,buffs={[BONE]=300}},
        [BT]   = {cooldown=60,gcd=0,bloodTap=true,selfCast=true},
    },
    pick = pick,
}
