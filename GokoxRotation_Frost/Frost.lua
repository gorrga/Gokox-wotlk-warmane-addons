-- GokoxRotation: Wrath 3.3.5a dual-wield Frost DK, single-target and AoE.
-- AoE: https://forum.warmane.com/showthread.php?page=7&t=349828
-- https://forum.warmane.com/showthread.php?page=4&t=349828
-- Warmane (NOT Retail):
-- https://forum.warmane.com/showthread.php?p=2854438&t=349828&viewfull=1
-- https://forum.warmane.com/showthread.php?s=66957ad3df1661daff62af4619ebfc51&t=344509
-- https://forum.warmane.com/showthread.php?t=412320
-- https://forum.warmane.com/showthread.php?page=18&t=349828
-- https://forum.warmane.com/showthread.php?p=3067861&t=421911&viewfull=1
-- Spell data: https://wotlkdb.com/?spell=63334 (Glyph of Disease),
-- 58647 (Glyph of Frost Strike), 59052 (Freezing Fog), 51124 (Killing Machine),
-- 49909,49921,51425,55268,51411,49930,50842,57623,45529,51271,47568,46584.
-- A live priority rather than a rigid opener: Warmane's disease misses,
-- rune timing/batching, variable gear and target swaps make a fixed sequence
-- unreliable. This module only recommends buttons; it never casts anything.
local R=GokoxRotation
local IT,PS,OB,FS,HB,BS,PEST,HOW=49909,49921,51425,55268,51411,49930,50842,57623
local BT,UA,ERW,RD,DC,BB=45529,51271,47568,46584,49895,49941
local FF,BP,KM,RIME=55095,55078,51124,59052
local GLYPH_DISEASE,GLYPH_FS,GLYPH_HB,GLYPH_HORN=63334,58647,63335,58680
local function Ready(c,id) return c:Known(id) and c:Ready(id) end
local function Buff(c,id) local remain=c:Buff(id); return tonumber(remain) or 0 end
local function Debuff(c,id) local remain=c:Debuff(id); return tonumber(remain) or 0 end
local function HasGlyph(c,id,alternate)
    if not c.Glyph then return false end
    local a=c:Glyph(id)
    if a==true or (tonumber(a) or 0)>0 then return true end
    if alternate then
        local b=c:Glyph(alternate)
        return b==true or (tonumber(b) or 0)>0
    end
    return false
end
local function DiseaseGlyph(c) return HasGlyph(c,GLYPH_DISEASE,63959) end
local function HBGlyph(c) return HasGlyph(c,GLYPH_HB,63961) end
local function FSCost(c) return HasGlyph(c,GLYPH_FS,58715) and 32 or 40 end
local function HornDuration(c) return HasGlyph(c,GLYPH_HORN,58716) and 180 or 120 end
local function Talent(c,id,name,default)
    if c.Talent then
        local rank=tonumber((c:Talent(id)))
        if rank==nil then rank=tonumber((c:Talent(name))) end
        if rank~=nil then return math.max(0,rank) end
    end
    return default
end
-- Standard Frost PvE uses Annihilation and Blood of the North 3/3, Epidemic
-- often 2/2. Sim disease duration adapts where talents are available.
-- If no duration/rank is available assume 21 seconds (standard build), not
-- longer; recommendation uses measured target auras every time.
local function DiseaseDuration(c)
    return 15+3*math.min(2,Talent(c,49562,"Epidemic",2))
end
local function Chill(c)
    return 2.5*math.min(2,Talent(c,50115,"Chill of the Grave",0))
end
local function ITGain(c) return 10+Chill(c) end
local function OBGain(c) return 15+Chill(c) end
-- Freezing Fog Howling Blast spends no rune; normal Howling Blast spends F+U.
local function HBFree(c)
    return Buff(c,RIME)>math.max(0,tonumber(c.gcd) or 0)+0.05
end
local function HBRunes(c) if HBFree(c) then return {} else return {f=1,u=1} end end
local function HBGain(c) return (HBFree(c) and 0 or 15)+Chill(c) end
local function HBFever(c)
    if HBGlyph(c) then return DiseaseDuration(c) end
end

-- Distinguish a genuine blood rune from a death rune where the engine exposes
-- native counts. Never mindlessly spend a death rune on Blood Strike.
local function Native(c,kind)
    local count
    if c.NativeRunes then count=c:NativeRunes(kind)
    elseif c.CountRunes then count=c:CountRunes(kind) end
    if type(count)=="number" then return count end
    return nil
end
local function HasNativeBlood(c)
    local b=Native(c,"b")
    if b~=nil then return b>0 end
    -- Without native counts, a B rune but neither an F nor U nor wildcard
    -- proves at least one actual blood rune is available.
    return c:CanRunes(1,0,0) and not c:CanRunes(0,1,0) and not c:CanRunes(0,0,1)
end
local function NoRunes(c)
    return not c:CanRunes(1,0,0) and not c:CanRunes(0,1,0) and not c:CanRunes(0,0,1)
end
local function Pick(c)
    local aoe=c.aoe==true
    local enemies=aoe and math.max(2,tonumber(c.enemyCount) or 3) or 1
    local delay=math.max(0,tonumber(c.gcd) or 0)
    local ff,bp=Debuff(c,FF),Debuff(c,BP)
    local earliest=math.min(ff,bp)
    local diseaseGlyph=DiseaseGlyph(c)
    local both=ff>delay+0.15 and bp>delay+0.15
    local rp,cap=tonumber(c.power) or 0,tonumber(c.maxPower) or 100
    if cap<=0 then cap=100 end
    local melee=c.meleeRange~=false
    local km=Buff(c,KM)
    local rime=Buff(c,RIME)
    local freeHB=rime>delay+0.05 and Ready(c,HB)
    local paidHB=aoe and c:CanRunes(0,1,1) and Ready(c,HB)
    local fs=melee and Ready(c,FS) and rp>=FSCost(c)
    local ob=melee and c:CanRunes(0,1,1) and Ready(c,OB)
    local blood=HasNativeBlood(c)
    local pestReady=melee and both and c:CanRunes(1,0,0) and Ready(c,PEST)
    local canPest=diseaseGlyph and pestReady
    local function since(id)
        local v=tonumber((c:Since(id)))
        return v and v>=0 and v or math.huge
    end
    local sincePest=since(PEST)
    local newest=math.min(since(IT),since(PS))
    local spreadDue=sincePest>=12 or (sincePest>3 and sincePest>newest+.15)
    local canSpread=aoe and pestReady and spreadDue and earliest>delay+3

    -- HoW is useful before the pull, but never delays disease application in
    -- combat. On single target, Frost Fever and Blood Plague must both be ours.
    if not c.inCombat and Buff(c,HOW)<=delay and rp<=cap-10 and Ready(c,HOW) then
        return HOW,"Pre-pull Horn of Winter"
    end
    if ff<=delay+0.15 then
        if aoe and freeHB and HBGlyph(c) then return HB,"Rime Howling Blast applies Frost Fever to pack" end
        if c:CanRunes(0,1,0) and Ready(c,IT) then return IT,"Apply missing Frost Fever" end
    end
    if bp<=delay+0.15 and melee and c:CanRunes(0,0,1) and Ready(c,PS) then
        return PS,"Apply missing Blood Plague"
    end

    -- Warmane latency and spell misses make last-second refresh risky.
    -- Pestilence refreshes the primary target ONLY with Glyph of Disease
    -- and cannot recreate a disease already expired or missing.
    if canPest and earliest<=delay+5.5 then
        return PEST,aoe and "Spread and refresh both diseases (Glyph of Disease)" or "Refresh both diseases early (Glyph of Disease)"
    end
    if canSpread then return PEST,"Spread Frost Fever and Blood Plague to pack" end
    -- With Glyph of Disease, keep using Pestilence until a disease really
    -- expires (or expires during the current GCD). Do not overwrite healthy
    -- individual diseases just because a blood rune is momentarily unavailable.
    -- Without the glyph the expiration checks above provide the manual fallback.
    -- If a blood/death rune can refresh before the earliest expiry, prefer
    -- spending it now rather than potentially consuming it on Obliterate.
    if canPest and earliest<=delay+10.5 and not c:CanRunes(1,1,1) and ob then
        return PEST,"Reserve a blood/death rune to refresh diseases"
    end

    -- Don't spend runic power at a full bar when a rune strike would overcap
    -- it; Frost Strike is also the preferred Killing Machine consumer on ST.
    -- On a pack preserve Killing Machine for a ready multi-target HB.
    if fs and rp>=cap-OBGain(c) and not (aoe and km>delay+0.05 and (freeHB or paidHB)) then
        return FS,"Dump runic power before overcapping"
    end

    -- Major offensive cooldowns only on bosses in combat and only with both
    -- diseases healthy. After using native frost runes, pair Blood Tap with
    -- Unbreakable Armor to avoid consuming a Frost rune needed for Obliterate.
    if c.inCombat and c.boss and both and earliest>delay+6 then
        local f=Native(c,"f")
        local d=Native(c,"d")
        local b=Native(c,"b")
        local sinceBT=tonumber((c:Since(BT)))
        local recentBT=Buff(c,BT)>delay or (sinceBT and sinceBT>=0 and sinceBT<3)
        if recentBT and c:CanRunes(0,1,0) and Ready(c,UA) and (f==nil or f==0) then
            return UA,"Unbreakable Armor using Blood Tap death rune"
        end
        local uaCD=tonumber((c:CD(UA))) or math.huge
        if c:Known(UA) and (not R.Burst or not c.smartBurst or R.Burst.ShouldUse(c,UA)) and uaCD<=delay+0.15 and not c:CanRunes(0,1,0)
            and Ready(c,BT) and rp<=cap-10
            and (b==nil or b<2) then
            return BT,"Blood Tap to make a rune for Unbreakable Armor"
        end
        if c:CanRunes(0,1,0) and Ready(c,UA) and (f==0 and (d or 0)>0 or not ob and not Ready(c,BT)) then
            return UA,"Unbreakable Armor boss burst"
        end
    end

    -- Never waste a nearly expiring free Howling Blast. Otherwise prioritize
    -- rune throughput/Obliterate over RP, casting FS/HB in natural gaps.
    if freeHB and rime<=delay+1.7 then return HB,"Use expiring Freezing Fog" end
    -- At 2+ targets Rime and KM Howling Blast cleave beats a single-target
    -- spender. At 3+ spend a normal F+U pair on Howling Blast too.
    if aoe and (freeHB or (paidHB and (enemies>=3 or km>delay+0.05 or not ob))) then
        return HB,freeHB and "Free Howling Blast into pack" or "Howling Blast AoE priority"
    end
    if both and ob then return OB,"Obliterate with both diseases" end

    -- Keep one blood rune available for the next disease refresh. If the last
    -- native blood rune would enter a 10s cooldown, refresh slightly early.
    local preparingReset=c.inCombat and c.boss and c:Known(ERW)
        and (tonumber((c:CD(ERW))) or math.huge)<=delay+0.15
        and Buff(c,UA)>delay+1 and earliest<=DiseaseDuration(c)-3
    if canPest and blood and not c:CanRunes(2,0,0)
        and (earliest<=delay+10.5 or preparingReset) then
        return PEST,"Refresh diseases before spending the last blood rune"
    end
    if both and melee and blood and c:CanRunes(1,0,0) then
        if aoe and enemies>=4 and sincePest<12 and Ready(c,BB) then
            return BB,"Blood Boil on diseased pack"
        end
        if Ready(c,BS) then return BS,"Blood Strike to convert blood rune into death rune" end
    end

    if c.inCombat and c.boss and both and earliest>delay+5.5 then
        -- The 5-minute rune reset is valuable only after the old cycle is spent.
        -- Don't throw away the 25 RP or ready runes.
        if NoRunes(c) and rp<=cap-25 and Ready(c,ERW) then
            return ERW,"Empower Rune Weapon after spending all six runes"
        end
        -- Raise Dead is a GCD; fit it in a rune gap rather than delay Obliterate.
        if melee and Ready(c,RD) and (Buff(c,UA)>delay+1 or
           ((tonumber((c:CD(UA))) or math.huge)>15 and (tonumber(c.elapsed) or 0)>=10)) then
            return RD,"Raise Dead for extra boss damage"
        end
    end

    if aoe and freeHB then return HB,"Rime Howling Blast into pack" end
    if km>delay+0.05 and fs then return FS,"Killing Machine Frost Strike" end
    if freeHB then return HB,"Free Howling Blast (Rime)" end
    if fs then return FS,"Frost Strike while runes recharge" end
    if not melee and rp>=40 and Ready(c,DC) then return DC,"Death Coil while outside melee" end
    if melee and blood and Ready(c,BS) and c:CanRunes(1,0,0) then
        return BS,"Convert available blood rune while recovering diseases"
    end
    if rp<=cap-10 and Ready(c,HOW) then return HOW,"Horn of Winter filler / runic power" end

    -- Intentionally leave a waiting interval instead of wasting death runes
    -- on low-value Blood Strike or using a rune-cost Howling Blast on one target.
    return nil,"Wait for runes or a proc; keep auto-attacking"
end

R.Specs.FROST={
    class="DEATHKNIGHT",tree=2,label="Frost DK",powerType=6,
    spells={IT,PS,OB,FS,HB,BS,PEST,HOW,BT,UA,ERW,RD,DC,BB},
    -- Forecasts only deterministic changes; don't invent Killing Machine,
    -- Freezing Fog, hit-dependent procs, or future autoattack RP gains.
    -- Live readiness, rune types, glyphs and auras are reread before every pick.
    sim={
        [IT]={cooldown=0,gcd=1.5,runes={f=1},gain=ITGain,debuffs={[FF]=DiseaseDuration},consumeBuffs={KM}},
        [PS]={cooldown=0,gcd=1.5,runes={u=1},gain=10,debuffs={[BP]=DiseaseDuration}},
        [OB]={cooldown=0,gcd=1.5,runes={f=1,u=1},gain=OBGain},
        [FS]={cooldown=0,gcd=1.5,cost=FSCost,consumeBuffs={KM}},
        -- ST recommends free HB only; AoE may spend F+U on a normal HB.
        [HB]={cooldown=8,gcd=1.5,runes=HBRunes,gain=HBGain,consumeBuffs={KM,RIME},debuffs={[FF]=HBFever}},
        [BS]={cooldown=0,gcd=1.5,runes={b=1},gain=10,bloodToDeath=true},
        [PEST]={cooldown=0,gcd=1.5,runes={b=1},gain=10,bloodToDeath=true,refreshDiseases=DiseaseGlyph},
        [BB]={cooldown=0,gcd=1.5,runes={b=1},gain=10,selfCast=true},
        [HOW]={cooldown=20,gcd=1.5,gain=10,buffs={[HOW]=HornDuration}},
        [BT]={cooldown=60,gcd=0,gain=10,bloodTap=true,buffs={[BT]=20}},
        [UA]={cooldown=60,gcd=0,runes={f=1},gain=10,buffs={[UA]=20}},
        [ERW]={cooldown=300,gcd=0,gain=25,runeReset=true},
        [RD]={cooldown=180,gcd=1.5},
        [DC]={cooldown=0,gcd=1.5,cost=40},
    },
    pick=Pick,
}
