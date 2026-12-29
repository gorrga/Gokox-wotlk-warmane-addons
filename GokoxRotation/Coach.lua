-- GokoxRotation DPS Coach. Read-only Skada segment integration and local
-- boss-target observations, never mutates any meter or sends/casts an action.
-- Skada-WoTLK Revisited reference:
-- https://github.com/bkader/Skada-WoTLK/blob/main/Skada/Core/Core.lua
-- https://github.com/bkader/Skada-WoTLK/blob/main/Skada/Core/Prototypes.lua
-- Legacy sets use players; Revisited uses actors, gotboss and success.
local R=GokoxRotation
local C={}
R.Coach=C
local fight,pending,report,window
local pulse=CreateFrame("Frame")
local function clock() return GetTime and GetTime() or 0 end
local function safe(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,c=pcall(fn,...)
    if ok then return a,b,c end
end
local function truth(v) return v==true or v==1 end
local function epoch() return tonumber((safe(time))) end
local function enabled() return R.FeatureDB().coach==true end
local function combat() return truth(safe(InCombatLockdown)) or truth(safe(UnitAffectingCombat,"player")) end
local function neat(s) return tostring(s or ""):gsub("|",""):gsub("[\r\n]"," ") end
local function number(v) return tonumber(v) or 0 end
local function dummy(n) return string.lower(tostring(n or "")):find("training dummy",1,true)~=nil end
local function recordBoss(f)
    if not f or not R.TargetValid() then return nil end
    local guid=safe(UnitGUID,"target")
    local name=safe(UnitName,"target")
    if not guid or dummy(name) then return nil end
    local boss=tonumber((safe(UnitLevel,"target")))==-1 or safe(UnitClassification,"target")=="worldboss"
    if boss then f.bosses[guid]=neat(name);return guid end
end
local function skada()
    local x=_G.Skada
    return type(x)=="table" and x or nil
end
-- Never read total or a previous segment as this fight. Prefer matching start
-- time and capture the live segment by reference, not a name-only guess.
local function matches(f,set)
    if type(set)~="table" or set.phase or set==f.previousLast then return false end
    local start=tonumber(set.starttime)
    if start and f.epoch then return math.abs(start-f.epoch)<=8 end
    return set==f.liveSet
end
local function captureSet(f)
    local sk=skada();local set=sk and sk.current
    if type(set)~="table" or set==f.previousLast or set.endtime or set.phase then return end
    if set.starttime and f.epoch and math.abs(number(set.starttime)-f.epoch)>8 then return end
    f.liveSet=set
end
local function findSet(f)
    local sk=skada();if not sk then return nil end
    local candidates={}
    if sk.last then candidates[#candidates+1]=sk.last end
    if type(sk.sets)=="table" then for i=1,math.min(5,#sk.sets) do candidates[#candidates+1]=sk.sets[i] end end
    if f.liveSet then candidates[#candidates+1]=f.liveSet end
    if sk.current then candidates[#candidates+1]=sk.current end
    -- Older releases may expose the completed segment only through GetSet.
    for _,key in ipairs({"last",1,"current"}) do
        local set=safe(sk.GetSet,sk,key)
        if type(set)=="table" then candidates[#candidates+1]=set end
    end
    local best,score
    for _,set in ipairs(candidates) do
        if matches(f,set) then
            local n=(set==f.liveSet and 5 or 0)+(set.endtime and 6 or 0)
                +(truth(set.success) and 4 or 0)+(set.mobname==f.killName and 2 or 0)
            if not best or n>score then best,score=set,n end
        end
    end
    return best,sk
end
local function playerActor(set,guid,name)
    local list=set and (set.actors or set.players)
    if type(list)~="table" then return nil end
    local byName
    for key,a in pairs(list) do
        if type(a)=="table" and not truth(a.enemy) then
            if guid and (a.id==guid or a.guid==guid or key==guid) then return a,list end
            if name and (a.name==name or key==name) then byName=a end
        end
    end
    return byName,list
end
local playable={WARRIOR=true,PALADIN=true,HUNTER=true,ROGUE=true,PRIEST=true,DEATHKNIGHT=true,SHAMAN=true,MAGE=true,WARLOCK=true,DRUID=true}
local function damageStats(f,set,sk)
    local a,list=playerActor(set,f.guid,f.name)
    if not a then return nil end
    local duration=number(set.time)
    if duration<=0 and set.endtime and set.starttime then duration=number(set.endtime)-number(set.starttime) end
    if duration<=0 then duration=math.max(1,f.ended-f.started) end
    local damage=number(a.damage)
    if sk.profile and sk.profile.absdamage and a.totaldamage then damage=number(a.totaldamage) end
    local dps,actual=safe(a.GetDPS,a,set)
    if type(actual)=="number" and actual>=0 then damage=actual end
    if type(dps)~="number" or dps<0 then
        local t=tonumber((safe(sk.GetActiveTime,sk,set,a)))
        if not t or t<=0 then
            if sk.profile and sk.profile.timemesure~=2 and number(a.time)>0 then t=math.min(duration,number(a.time))
            else t=duration end
        end
        dps=damage/math.max(1,t)
    end
    local rank,total=1,1
    for _,other in pairs(list) do
        if type(other)=="table" and other~=a and not truth(other.enemy)
            and (playable[other.class] or (not other.class and other.id and other.id~=f.guid)) and number(other.damage)>0 then
            local otherDamage=sk.profile and sk.profile.absdamage and other.totaldamage or other.damage
            total=total+1;if number(otherDamage)>damage then rank=rank+1 end
        end
    end
    return {damage=damage,dps=dps,duration=duration,rank=rank,participants=total,source="Skada"}
end
local function numericID(id)
    return tonumber(id)
end
local bigIDs={FURY={12292,1719},RET={31884},FROST={51271,47568},UNHOLY={49206,47568},BALANCE={53201,33831},FIRE={11129,55342,12472}}
local function makeFight()
    local data=R.ActiveSpec()
    if not enabled() or not data then return nil end
    local sk=skada()
    local f={started=clock(),epoch=epoch(),guid=safe(UnitGUID,"player"),name=safe(UnitName,"player"),spec=data.key,
        label=data.label,bosses={},damage=0,observed=0,lastSample=nil,cap=0,ff=0,bp=0,seal=0,
        casts={},ready={},moonfire=0,insect=0,eclipse=0,bomb=0,lowMana=0,big=bigIDs[data.key] or {},previousLast=sk and sk.last}
    recordBoss(f);captureSet(f)
    return f
end
local function closeReport() if window then window:Hide() end end
local function formatNumber(n)
    n=math.max(0,math.floor(number(n)+.5))
    if n>=1000000 then return string.format("%.2fm",n/1000000) end
    if n>=1000 then return string.format("%.1fk",n/1000) end
    return tostring(n)
end
local function fmtTime(n)
    n=math.max(0,math.floor(number(n)+.5));return string.format("%d:%02d",math.floor(n/60),n%60)
end
local function pcent(a,b) return b>0 and math.floor(a/b*100+.5) or nil end
local function result(f,set,sk)
    local r=damageStats(f,set,sk or {}) or {damage=f.damage,dps=f.damage/math.max(1,f.ended-f.started),
        duration=f.ended-f.started,source="Local combat log (player only)"}
    r.boss=neat(f.killName or (set and set.mobname) or "Boss")
    if r.boss=="" then r.boss="Boss" end
    r.spec=f.label or f.spec
    r.observed=f.observed;r.cooldowns={};r.tips={}
    if f.observed>1 then
        if f.spec=="FROST" or f.spec=="UNHOLY" then
            r.frost=pcent(f.ff,f.observed);r.blood=pcent(f.bp,f.observed)
            if math.min(r.frost or 100,r.blood or 100)<90 then r.tips[#r.tips+1]="Keep both diseases active on the boss." end
        elseif f.spec=="RET" then
            r.seal=pcent(f.seal,f.observed)
            if (r.seal or 100)<75 then r.tips[#r.tips+1]="Watch Vengeance/Corruption stack uptime." end
        elseif f.spec=="BALANCE" then
            r.moonfire=pcent(f.moonfire,f.observed);r.insect=pcent(f.insect,f.observed);r.eclipse=pcent(f.eclipse,f.observed)
            if math.min(r.moonfire or 100,r.insect or 100)<65 then r.tips[#r.tips+1]="Review DoT refreshes during Eclipse transitions; avoid clipping." end
        elseif f.spec=="FIRE" then
            r.bomb=pcent(f.bomb,f.observed)
            if (r.bomb or 100)<80 then r.tips[#r.tips+1]="Reapply Living Bomb after it explodes; avoid clipping." end
        end
        if f.spec=="FIRE" or f.spec=="BALANCE" then
            r.lowMana=f.lowMana
            if f.lowMana>=5 then r.tips[#r.tips+1]="Plan mana recovery before running out." end
        elseif f.spec~="RET" then
            r.cap=f.cap
            if f.cap>=3 then r.tips[#r.tips+1]=f.spec=="FURY" and "Spend rage before reaching cap." or "Dump runic power before it caps." end
        end
    end
    for _,id in ipairs(f.big) do
        local casts=f.casts[id] or 0;local ready=f.ready[id] or 0
        if casts>0 or f.known and f.known[id] then
            r.cooldowns[#r.cooldowns+1]={id=id,casts=casts,ready=ready}
            if ready>=7 and #r.tips<3 then r.tips[#r.tips+1]="Review "..neat(R.Name(id) or "cooldown").." ready time." end
        end
    end
    if #r.tips==0 then r.tips[1]="No major issues observed in the sampled windows." end
    return r
end
local function Font(parent,template,x,y,w,align)
    local f=parent:CreateFontString(nil,"OVERLAY",template or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT",x,y);if w then f:SetWidth(w) end
    f:SetJustifyH(align or "LEFT");return f
end
local function CreateWindow()
    if window then return end
    window=CreateFrame("Frame","GokoxRotationCoachFrame",UIParent)
    window:SetSize(346,200);window:SetPoint("CENTER",UIParent,"CENTER",0,100)
    window:SetFrameStrata("DIALOG");window:SetClampedToScreen(true);window:SetMovable(true);window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1,insets={left=1,right=1,top=1,bottom=1}})
    window:SetBackdropColor(.025,.032,.045,.93);window:SetBackdropBorderColor(.31,.35,.43,.95)
    window:SetScript("OnDragStart",function() if not combat() then window:StartMoving() end end)
    window:SetScript("OnDragStop",function() window:StopMovingOrSizing() end)
    window.title=Font(window,"GameFontNormal",11,-10,308);window.title:SetText("DPS Coach");window.title:SetTextColor(.88,.72,.35)
    local close=CreateFrame("Button",nil,window);close:SetSize(24,24);close:SetPoint("TOPRIGHT",-3,-3)
    local label=close:CreateFontString(nil,"OVERLAY","GameFontNormal");label:SetPoint("CENTER");label:SetText("x")
    close:SetScript("OnClick",closeReport)
    window.boss=Font(window,"GameFontNormalSmall",11,-31,324);window.boss:SetTextColor(.78,.9,.98)
    window.rows={}
    window.foot=Font(window,"GameFontHighlightSmall",11,-50,324);window.foot:SetTextColor(.58,.63,.7);if window.foot.SetWordWrap then window.foot:SetWordWrap(true) end
    window:Hide()
end
local function render(r)
    if not r then return false end
    CreateWindow()
    window.boss:SetText(neat(r.boss).." | "..neat(r.spec))
    local rows={{"DPS",formatNumber(r.dps)},{"Damage",formatNumber(r.damage)},{"Fight duration",fmtTime(r.duration)}}
    if r.rank and r.participants and r.participants>1 then rows[#rows+1]={"Damage rank",r.rank.." / "..r.participants} end
    if r.frost then rows[#rows+1]={"Frost Fever / Blood Plague",r.frost.."% / "..r.blood.."%"} end
    if r.seal then rows[#rows+1]={"5-stack seal uptime",r.seal.."%"} end
    if r.moonfire then rows[#rows+1]={"Moonfire / Insect Swarm",r.moonfire.."% / "..r.insect.."%"} end
    if r.eclipse then rows[#rows+1]={"Eclipse uptime",r.eclipse.."%"} end
    if r.bomb then rows[#rows+1]={"Living Bomb uptime",r.bomb.."%"} end
    if r.lowMana then rows[#rows+1]={"Low mana (observed)",fmtTime(r.lowMana)} end
    if r.cap then rows[#rows+1]={"Resource cap (observed)",fmtTime(r.cap)} end
    for _,cd in ipairs(r.cooldowns or {}) do
        rows[#rows+1]={neat(R.Name(cd.id) or ("Cooldown "..cd.id)),cd.casts.."x | Ready "..fmtTime(cd.ready)}
    end
    local y=-53
    for i,row in ipairs(rows) do
        if not window.rows[i] then
            local bg=window:CreateTexture(nil,"BACKGROUND");bg:SetPoint("TOPLEFT",9,y);bg:SetSize(328,22)
            bg:SetTexture(.08,.10,.13,.7)
            window.rows[i]={bg=bg,left=Font(window,"GameFontHighlightSmall",15,y-5,190),right=Font(window,"GameFontNormalSmall",205,y-5,125,"RIGHT")}
        end
        local q=window.rows[i]
        q.bg:ClearAllPoints();q.bg:SetPoint("TOPLEFT",9,y);q.bg:Show()
        q.left:ClearAllPoints();q.left:SetPoint("TOPLEFT",15,y-5);q.left:SetText(row[1]);q.left:Show()
        q.right:ClearAllPoints();q.right:SetPoint("TOPLEFT",205,y-5);q.right:SetText(row[2]);q.right:Show()
        y=y-24
    end
    for i=#rows+1,#window.rows do local q=window.rows[i];q.bg:Hide();q.left:Hide();q.right:Hide() end
    local tips={"Source: "..neat(r.source)..". Ready time/uptime are sampled only while targeting a boss."}
    for i=1,math.min(2,#(r.tips or {})) do tips[#tips+1]="• "..neat(r.tips[i]) end
    window.foot:ClearAllPoints();window.foot:SetPoint("TOPLEFT",11,y-4);window.foot:SetText(table.concat(tips,"\n"))
    window:SetHeight(-y+72);window:Show()
    return true
end
function C.ShowLast()
    local r=report or R.FeatureDB().lastCoach
    if type(r)~="table" or type(r.damage)~="number" then return false end
    return render(r)
end
function C.Reset()
    fight=nil;pending=nil;C.deferred=false;pulse:SetScript("OnUpdate",nil);closeReport()
end
function C.SetEnabled()
    if not enabled() then C.Reset() end
end
function C.Cast(id,name,at)
    if not fight or not enabled() then return end
    id=numericID(id)
    for _,cd in ipairs(fight.big) do
        if cd==id or R.Name(cd)==name then fight.casts[cd]=(fight.casts[cd] or 0)+1;return end
    end
end
function C.Sample(c)
    local f=fight
    if not f or not enabled() or not c or c.simulated or not c.inCombat then return end
    local t=c.now or clock()
    captureSet(f)
    local boss=recordBoss(f)
    local previous=f.lastSample
    f.lastSample=t
    local dt=previous and math.max(0,math.min(.7,t-previous)) or 0
    if not boss or (previous and t-previous>1) then return end
    f.observed=f.observed+dt
    if c.spec.key=="FROST" or c.spec.key=="UNHOLY" then
        if c:Debuff(55095)>0 then f.ff=f.ff+dt end
        if c:Debuff(55078)>0 then f.bp=f.bp+dt end
    elseif c.spec.key=="RET" then
        local _,hv=c:Debuff(31803);local _,bc=c:Debuff(53742)
        if math.max(number(hv),number(bc))>=5 then f.seal=f.seal+dt end
    end
    if c.spec.key=="BALANCE" then
        if c:Debuff(48463)>0 then f.moonfire=f.moonfire+dt end
        if c:Debuff(48468)>0 then f.insect=f.insect+dt end
        if c:Buff(48517)>0 or c:Buff(48518)>0 then f.eclipse=f.eclipse+dt end
    elseif c.spec.key=="FIRE" then
        if c:Debuff(55360)>0 then f.bomb=f.bomb+dt end
    end
    if c.maxPower and c.maxPower>0 then
        if c.spec.key=="BALANCE" or c.spec.key=="FIRE" then
            if c.power<.2*c.maxPower then f.lowMana=f.lowMana+dt end
        elseif c.spec.key~="RET" and c.power>=c.maxPower-.1 then f.cap=f.cap+dt end
    end
    f.known=f.known or {}
    for _,id in ipairs(f.big) do
        if c:Known(id) then
            f.known[id]=true
            local active=c:Buff(id)>0 or (id==49206 and c:Since(id)<30)
            if not active and c:CD(id)<=.15 and c:Ready(id) then f.ready[id]=(f.ready[id] or 0)+dt end
        end
    end
end
function C.Observe(...)
    local f=fight or pending
    if not f or not enabled() or (not fight and clock()-f.finishedAt>1.2) then return end
    local event=select(2,...)
    local third=select(3,...)
    local source,dest,base
    -- Wrath: timestamp,event,sourceGUID,sourceName,sourceFlags,
    -- destGUID,destName,destFlags, then payload. Also accept later layouts.
    if type(third)=="boolean" then
        if type(select(7,...))=="string" then source=select(4,...);dest=select(7,...);base=10
        else source=select(4,...);dest=select(8,...);base=12 end
    else source=third;dest=select(6,...);base=9 end
    if (event=="UNIT_DIED" or event=="PARTY_KILL" or event=="UNIT_DESTROYED") and f.bosses[dest] then
        f.killName=f.bosses[dest];f.killAt=clock()
    end
    if not fight or source~=f.guid then return end
    local amount,over
    if event=="SWING_DAMAGE" then amount=select(base,...);over=select(base+1,...)
    elseif event=="SPELL_DAMAGE" or event=="SPELL_PERIODIC_DAMAGE" or event=="RANGE_DAMAGE" or event=="DAMAGE_SHIELD" then
        amount=select(base+3,...);over=select(base+4,...)
    end
    if type(amount)=="number" then f.damage=f.damage+math.max(0,amount-math.max(0,number(over))) end
end
local function settle()
    if not pending then return end
    local f=pending
    local set,sk=findSet(f)
    local verified=set and set.gotboss and truth(set.success) and not dummy(set.mobname)
    local direct=f.killName and not dummy(f.killName)
    local complete=set and (set.endtime or (sk and set==sk.last and not sk.current))
    if clock()<f.finishedAt+.7 then return end
    if sk and not complete and clock()<f.finishedAt+4 then return end
    if not direct and not verified and clock()<f.finishedAt+(sk and 4 or 1.25) then return end
    pending=nil
    if direct or verified then
        if verified and set and set.mobname then f.killName=set.mobname end
        report=result(f,set,sk)
        R.FeatureDB().lastCoach=report
        if not combat() then render(report) else C.deferred=true end
    end
end
local function Tick()
    if not enabled() then C.Reset();return end
    if fight and not combat() then
        -- UI may not receive a combat end when class is unsupported; no stale timer.
        C.End()
    end
    if fight and (not fight.lastSample or clock()-fight.lastSample>.45) then
        if R.ActiveSpec() and R.TargetValid() then C.Sample(R.MakeContext()) else fight.lastSample=clock() end
    end
    if pending then settle() end
    if C.deferred and not combat() then C.deferred=false;C.ShowLast() end
    if not fight and not pending and not C.deferred then pulse:SetScript("OnUpdate",nil) end
end
function C.Begin()
    closeReport()
    if not enabled() then return end
    fight=makeFight()
    if fight then pulse:SetScript("OnUpdate",Tick) end
end
function C.End()
    if not fight then return end
    local f=fight;fight=nil
    f.ended=clock();f.finishedAt=f.ended
    -- Do not open after ordinary trash, wipes or dummy practice. A successful
    -- Skada boss segment can establish a kill even if we were assigned adds.
    if f.killName or next(f.bosses) or skada() then pending=f;pulse:SetScript("OnUpdate",Tick) end
end
C.GetWindow=function() return window end
C.GetReport=function() return report end
C.GetFight=function() return fight end
C.Tick=Tick
