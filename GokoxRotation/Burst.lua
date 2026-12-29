-- GokoxRotation / Warmane 3.3.5a smart burst, advisory only.
-- Live aura observations, brief bounded holds, and conservative target health trends.
-- Guides: https://forum.warmane.com/showthread.php?t=325565&page=32
-- https://forum.warmane.com/showthread.php?t=424566
-- https://forum.warmane.com/showthread.php?t=421911
-- https://forum.warmane.com/showthread.php?t=344509
local R = GokoxRotation
local B = {}
R.Burst = B

local tracked = {
    [31884]={duration=20, cooldown=120, wait=6}, -- Wings
    [12292]={duration=30, cooldown=180, wait=7}, -- Death Wish
    [1719] ={duration=12, cooldown=300, wait=6}, -- Recklessness, three specials
    [51271]={duration=20, cooldown=60,  wait=5}, -- Unbreakable Armor
    [49206]={duration=30, cooldown=180, wait=9}, -- Gargoyle (AP/haste)
    [53201]={duration=10, cooldown=90, wait=3}, -- Starfall (glyph adjusts cooldown)
    [33831]={duration=30, cooldown=180, wait=6}, -- Force of Nature
    [11129]={duration=8, cooldown=120, wait=5}, -- Combustion (charges)
    [55342]={duration=30, cooldown=180, wait=5}, -- Mirror Image
    [12472]={duration=20, cooldown=180, wait=6}, -- Icy Veins
}
-- WotLK client aura IDs, not Retail item IDs. Gargoyle values strength/AP/haste
-- rather than crit/ArP; ordinary melee cooldowns still benefit from either.
local procIDs = {
    [53365]="str",[60229]="str",[60233]="agi",
    [67708]="str",[67773]="str",[67703]="agi",[67772]="agi",
    [71484]="str",[71561]="str",[71486]="ap",[71558]="ap",
    [71485]="agi",[71556]="agi",[71487]="arp",[71557]="arp",
    [71491]="crit",[71559]="crit",[71492]="haste",[71560]="haste",
    [71401]="ap",[71541]="ap",[75456]="ap",[75458]="ap",
    [65014]="ap",[67671]="ap",[64800]="ap",
    [60437]="arp",[65019]="arp",[71403]="arp",
    [60302]="haste",[53908]="haste",[54758]="haste",
    [53909]="spell",[60064]="spell",[60479]="spell",[60494]="spell",[64713]="spell",
    [71600]="spell",[71643]="spell",[71605]="spell",[71636]="spell",[75466]="spell",[75473]="spell",
    [20572]="ap",[33697]="ap",[33702]="ap",[26297]="haste",[59620]="ap",
}
local lustIDs={2825,32182}
local damageBuffIDs={55849,55852} -- Malygos Power Spark
local vulnerableIDs={[66758]=true} -- Icehowl Staggered Daze (actual aura only)
-- Known WotLK trinkets with an explicit use effect, not passive/proc-only items.
-- GetItemSpell can additionally discover the cast aura for other items; only
-- trusted offensive effect IDs trigger a hold. Never activate these ourselves.
local onUseItems={
    [45263]="ap", -- Wrathstone
    [47734]="ap", -- Mark of Supremacy
    [48722]="haste", -- Shard of the Crystal Heart
    [37166]="ap", -- Sphere of Red Dragon's Blood
    [39257]="ap", -- Loatheb's Shadow
}
-- Common 45-second internal cooldowns; estimates start from observed auras.
-- DBW is deliberately excluded due differing server reports.
local passiveICD={[71401]=45,[71541]=45,[75456]=45,[75458]=45,
    [67703]=45,[67708]=45,[67772]=45,[67773]=45}
local state={ready={}, samples={},recentProcs={}}
local function safe(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,d,e,f,g,h,i,j,k,l=pcall(fn,...)
    if ok then return a,b,d,e,f,g,h,i,j,k,l end
end
local function enabled()
    local db=R.FeatureDB and R.FeatureDB()
    return db and db.smartBurst==true
end
local function reset()
    state={ready={},samples={},recentProcs={}}
end
B.Reset=reset
local function healthTrend(c)
    local guid=safe(UnitGUID,"target")
    local h,m=tonumber((safe(UnitHealth,"target"))),tonumber((safe(UnitHealthMax,"target")))
    if not guid or not h or not m or m<=0 or h<=0 then
        state.guid=nil;state.samples={};return nil
    end
    local targetName=string.lower(tostring((safe(UnitName,"target")) or ""))
    if targetName:find("training dummy",1,true) then
        state.guid=nil;state.samples={};return nil
    end
    local t=c.now
    local pct=h/m*100
    local s=state.samples
    local last=s[#s]
    if guid~=state.guid or state.maxHealth~=m or (last and (pct>last.p+1 or t-last.t>5)) then
        state.guid=guid;state.maxHealth=m;s={};state.samples=s;last=nil;state.lastDrop=nil
    end
    if not last or t-last.t>=.75 then
        if last and pct<last.p-.05 then state.lastDrop=t end
        s[#s+1]={p=pct,t=t}
    end
    while #s>1 and t-s[1].t>12 do table.remove(s,1) end
    local first=s[1]
    if #s<5 or not first or t-first.t<4 or not state.lastDrop or t-state.lastDrop>3 then return nil end
    local loss=first.p-pct
    if loss<2 then return nil end
    return math.min(1800,pct/(loss/(t-first.t)))
end
local function inventoryItem(slot)
    local id=tonumber((safe(GetInventoryItemID,"player",slot)))
    if not id then
        local link=safe(GetInventoryItemLink,"player",slot)
        id=link and tonumber(link:match("item:(%d+)"))
    end
    return id
end
local function trinkets(c)
    local out={}
    for _,slot in ipairs({13,14}) do
        local item=inventoryItem(slot)
        if item then
            local effectName,effect=safe(GetItemSpell,item)
            effect=tonumber(effect)
            if onUseItems[item] or (effect and procIDs[effect]) then
                local s,d,e=safe(GetInventoryItemCooldown,"player",slot)
                local cd=(tonumber(s) or 0)+(tonumber(d) or 0)-c.now
                local usable=e==1 or e==true
                -- If no ability cooldown is available, don't assume a ready use.
                if usable and tonumber(s) and tonumber(d) then
                    local aura=(effect and c:Buff(effect)) or (effectName and c:Buff(effectName)) or 0
                    out[#out+1]={readyAt=c.now+math.max(0,cd),effect=effect,item=item,
                        activeUntil=c.now+aura,kind=onUseItems[item] or procIDs[effect]}
                end
            end
        end
    end
    return out
end
local function vulnerability(c)
    local longest=0
    for i=1,40 do
        local n,_,_,_,_,dur,exp,_,_,_,id=safe(UnitDebuff,"target",i)
        if not n then break end
        if vulnerableIDs[tonumber(id)] then
            longest=math.max(longest, (tonumber(exp) or c.now)-c.now)
        end
    end
    return longest
end
function B.Capture(c)
    -- This routine is called once for a *live* context after spell CDs/auras
    -- were captured. Cloned/simulated contexts carry only serializable values.
    if not c or c.simulated then return end
    if not enabled() or not c.inCombat or not c.boss then reset();c.burst=nil;return end
    local t=c.now
    if type(t)~="number" then return end
    local ready={}
    for id in pairs(tracked) do
        local m=c.spec and c.spec.sim and c.spec.sim[id]
        local offset=m and m.gcd==0 and 0 or (c.gcd or 0)
        if c:Known(id) and c:CD(id)<=math.max(offset,.15) then
            if not state.ready[id] then state.ready[id]=t end
            ready[id]=state.ready[id]
        else
            state.ready[id]=nil
        end
    end
    local observed={}
    for id,kind in pairs(procIDs) do
        local rem=c:Buff(id) or 0
        if rem>0 and rem<math.huge then
            observed[#observed+1]={expires=t+rem,kind=kind}
            if passiveICD[id] then
                local a=c.buffs and c.buffs.player and c.buffs.player[id]
                local dur=a and a.duration
                local prior=state.recentProcs[id]
                if dur and dur>0 then state.recentProcs[id]={start=t+rem-dur,expires=t+rem}
                elseif not prior or prior.expires<t then state.recentProcs[id]={start=t,expires=t+rem} end
            end
        end
    end
    local lust=0
    for _,id in ipairs(lustIDs) do lust=math.max(lust,c:Buff(id) or 0) end
    local window=vulnerability(c)
    for _,id in ipairs(damageBuffIDs) do window=math.max(window,c:Buff(id) or 0) end
    local upcoming={}
    for id,proc in pairs(state.recentProcs) do
        local nextAt=proc.start+passiveICD[id]
        if t>nextAt+10 then state.recentProcs[id]=nil
        else upcoming[#upcoming+1]={readyAt=nextAt,kind=procIDs[id]} end
    end
    c.burst={capturedAt=t,ready=ready,procs=observed,lustUntil=t+lust,
        windowUntil=t+window,ttd=healthTrend(c),trinkets=trinkets(c),upcoming=upcoming}
end
local function effectiveCD(c,id,base)
    local m=c.spec and c.spec.sim and c.spec.sim[id]
    local cd=m and m.cooldown
    if type(cd)=="function" then cd=cd(c) end
    return tonumber(cd) or base
end
local function important(kind,id)
    if id==53201 or id==33831 or id==11129 or id==55342 or id==12472 then
        return kind=="spell" or kind=="haste" or kind=="crit"
    end
    if id==49206 then return kind=="str" or kind=="ap" or kind=="haste" end
    return kind~="spell"
end
function B.ShouldUse(c,id)
    local def=tracked[id]
    if not def or not c or not c.burst or not c.boss or not c.inCombat then return true end
    local b=c.burst
    local m=c.spec and c.spec.sim and c.spec.sim[id]
    local offset=m and m.gcd==0 and 0 or (c.gcd or 0)
    local t=(c.now or b.capturedAt)+offset
    local spent=math.max(0,t-(b.ready[id] or b.capturedAt))
    local left=math.max(0,def.wait-spent)
    if left<=0 then return true,"Burst ready" end
    local remaining=b.ttd and math.max(0,b.ttd-(t-b.capturedAt))
    if remaining then
        if remaining<=def.duration+left+3 then return true,"Fight ending" end
        local cd=effectiveCD(c,id,def.cooldown)
        -- Avoid a hold that could sacrifice a usable extra cast, allowing
        -- three seconds' error because a health trend is not a phase timer.
        if cd>0 then
            local open=math.floor(math.max(0,remaining-3)/cd)
            local delayed=math.floor(math.max(0,remaining-left-3)/cd)
            if open>delayed then return true,"Keep extra cooldown use" end
        end
    end
    if b.windowUntil>t+1 then return true,"Boss damage window" end
    -- Bloodlust/Heroism is a real observed buff rather than an assumed pull timer.
    if b.lustUntil>t+1 then return true,"Bloodlust / Heroism" end
    for _,p in ipairs(b.procs) do
        if p.expires>t+(id==49206 and 1 or 2) and important(p.kind,id) then
            return true,"Damage proc active"
        end
    end
    if (id==1719 and c:Buff(12292)>2) or (id==12292 and c:Buff(1719)>2) then
        return true,"Stack Fury cooldowns"
    end
    for _,trinket in ipairs(b.trinkets) do
        if trinket.activeUntil and trinket.activeUntil>t+1 and important(trinket.kind,id) then
            return true,"Damage trinket active"
        end
    end
    for _,trinket in ipairs(b.trinkets) do
        if important(trinket.kind,id) and trinket.readyAt<=t+left then
            return false,trinket.readyAt<=t and "Use damage trinket first" or "Waiting for trinket"
        end
    end
    for _,proc in ipairs(b.upcoming or {}) do
        if important(proc.kind,id) and proc.readyAt>=t-1 and proc.readyAt<=t+left then
            return false,"Trinket proc may be soon"
        end
    end
    -- A short pull window allows ordinary gear procs to appear. Outside the
    -- opener do not blindly assume a future raid cooldown or passive proc.
    if (c.elapsed or 0)<15 then return false,"Waiting briefly for pull procs" end
    return true,"Burst ready"
end
function B.Status(c,id)
    local use,reason=B.ShouldUse(c,id)
    return not use and reason or nil
end
