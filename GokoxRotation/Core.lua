-- GokoxRotation: a read-only priority adviser for WotLK 3.3.5a.
-- No secure action buttons, casting, macros, target selection or protected actions.
GokoxRotation = GokoxRotation or {}
local R = GokoxRotation
R.VERSION = "1.1.8"
R.Specs = R.Specs or {}
local C = {}; C.__index = C
local unpack = unpack or table.unpack
local names, book, glyphs, casts, talents, observedCD, knownCache = {}, {}, {}, {}, {}, {}, {}
local spec, combatStart, lastCast, lastAt, retT10
local latencyAt,latencyValue,lastGCDDuration
local function now() return GetTime and GetTime() or 0 end
local function safe(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,c,d,e,f,g,h,i,j,k,l=pcall(fn,...)
    if ok then return a,b,c,d,e,f,g,h,i,j,k,l end
end
local function truth(v) return v==true or v==1 end
local function clone(t)
    local n={}
    for k,v in pairs(t or {}) do n[k]=type(v)=="table" and clone(v) or v end
    return n
end
function R.Name(id)
    if type(id)=="string" then return id end
    if type(id)~="number" then return nil end
    if names[id] then return names[id] end
    local n=safe(GetSpellInfo,id)
    if n and n~="" then names[id]=n;return n end
end
function R.Icon(id)
    local n,rank,icon=safe(GetSpellInfo,id)
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end
function R.InitDB()
    if type(GokoxRotationDB)~="table" then GokoxRotationDB={} end
    local d=GokoxRotationDB
    if d.enabled==nil then d.enabled=true end
    if d.locked==nil then d.locked=false end
    if d.visibility~="always" and d.visibility~="combat" and d.visibility~="target" then
        d.visibility=d.combatOnly and "combat" or "target"
    end
    d.combatOnly=d.visibility=="combat"
    d.minimapAngle=(tonumber(d.minimapAngle) or 135)%360
    if type(d.minimapHidden)~="boolean" then d.minimapHidden=false end
    d.size=math.max(28,math.min(76,tonumber(d.size) or 46))
    d.queueSize=math.max(3,math.min(5,math.floor((tonumber(d.queueSize) or 5)+.5)))
    d.opacity=math.max(.20,math.min(1,tonumber(d.opacity) or 1))
    return d
end
-- New optional features are character-specific; the established layout is
-- still account-wide for backward compatibility with v1.0.4.
function R.FeatureDB()
    if type(GokoxRotationCharacterDB)~="table" then GokoxRotationCharacterDB={} end
    local d=GokoxRotationCharacterDB
    if d.aoeMode~="auto" and d.aoeMode~="single" and d.aoeMode~="aoe" then d.aoeMode="auto" end
    if type(d.smartBurst)~="boolean" then d.smartBurst=true end
    if type(d.showKeys)~="boolean" then d.showKeys=true end
    if type(d.coach)~="boolean" then d.coach=true end
    if type(d.equipmentCDs)~="boolean" then d.equipmentCDs=true end
    if type(d.activeProcs)~="boolean" then d.activeProcs=true end
    return d
end
function R.RefreshKnown()
    book={};knownCache={}
    local tabs=tonumber(safe(GetNumSpellTabs)) or 0
    for i=1,tabs do
        local _,_,offset,count=safe(GetSpellTabInfo,i)
        for j=(tonumber(offset) or 0)+1,(tonumber(offset) or 0)+(tonumber(count) or 0) do
            local name=safe(GetSpellName,j,BOOKTYPE_SPELL or "spell")
            if not name then name=safe(GetSpellBookItemName,j,BOOKTYPE_SPELL or "spell") end
            if type(name)=="string" and name~="" then book[name]=j end
        end
    end
end
function R.RefreshGlyphs()
    glyphs={}
    for i=1,6 do
        local enabled,typ,index,id=safe(GetGlyphSocketInfo,i)
        if enabled~=false and tonumber(id) and tonumber(id)>0 then
            glyphs[tonumber(id)]=true
            local name=R.Name(tonumber(id));if name then glyphs[name]=true end
        end
    end
end
local function ActiveGroup()
    local group=tonumber((safe(GetActiveTalentGroup,false,false)))
    return group and group>=1 and group<=2 and group or nil
end
function R.RefreshTalents()
    talents={}
    local group=ActiveGroup()
    for t=1,3 do
        local n=tonumber((safe(GetNumTalents,t,false,false,group))) or 0
        for j=1,n do
            local name,_,_,_,rank=safe(GetTalentInfo,t,j,false,false,group)
            if name then talents[name]=tonumber(rank) or 0 end
        end
    end
end
-- Only the small bootstrap and UI are loaded at login. Each matching
-- WotLK talent tree is a separate load-on-demand addon.
local routes={
    WARRIOR={[2]={key="FURY",addon="GokoxRotation_Fury",label="Fury Warrior",signature={23881}}},
    PALADIN={[3]={key="RET",addon="GokoxRotation_Ret",label="Retribution Paladin",signature={35395,53385}}},
    DRUID={[1]={key="BALANCE",addon="GokoxRotation_Balance",label="Balance Druid",signature={24858,33831,53201}}},
    MAGE={[2]={key="FIRE",addon="GokoxRotation_Fire",label="Fire Mage",signature={11129,44457}}},
    DEATHKNIGHT={[2]={key="FROST",addon="GokoxRotation_Frost",label="Frost Death Knight",signature={49143,49184,55268,51411}},
                 [3]={key="UNHOLY",addon="GokoxRotation_Unholy",label="Unholy Death Knight",signature={55090,49206}}},
}
local refreshing,pendingModule,moduleError
local detection={}
function R.PendingModule() return pendingModule end
function R.ModuleError() return moduleError end
function R.Detection() return detection end
function R.StatusText()
    if spec then return "Active: "..(spec.label or spec.key) end
    if moduleError then return "Module unavailable: "..(detection.label or "rotation") end
    if pendingModule then return "Waiting until combat ends" end
    if detection.state=="waiting" then return "Waiting for character talents" end
    return "No supported specialization"
end
function R.DebugStatus()
    local p=detection.points or {}
    local text="v"..R.VERSION.." | "..tostring(detection.class or "?").." | talent group "..tostring(detection.group or "?")
        .." | points "..tostring(p[1] or 0).."/"..tostring(p[2] or 0).."/"..tostring(p[3] or 0)
        .." | "..tostring(detection.method or "none").." | "..R.StatusText()
    if moduleError then text=text.." | "..moduleError end
    return text
end
local function TabPoints(i,group)
    -- Original Wrath FrameXML explicitly passes the active talent group.
    -- Legacy layout: name, icon, pointsSpent. Some modified clients use
    -- the later layout with pointsSpent in position five instead.
    local a,b,c,d,e=safe(GetTalentTabInfo,i,false,false,group)
    if a==nil then a,b,c,d,e=safe(GetTalentTabInfo,i) end
    local points=tonumber(c)
    if points==nil then points=tonumber(e) end
    return math.max(0,points or 0)
end
local function SumTalents(i,group)
    local count=tonumber((safe(GetNumTalents,i,false,false,group))) or 0
    local total=0
    for j=1,count do
        local _,_,_,_,rank=safe(GetTalentInfo,i,j,false,false,group)
        total=total+(tonumber(rank) or 0)
    end
    return total
end
local function SignatureTree(classRoutes)
    local found
    for i,route in pairs(classRoutes) do
        local known=false
        for _,id in ipairs(route.signature) do
            local n=R.Name(id)
            if n and book[n] then known=true;break end
        end
        if known then
            if found and found~=i then return nil end
            found=i
        end
    end
    return found
end
function R.RefreshSpec()
    if refreshing then return spec end
    refreshing=true
    local _,class=safe(UnitClass,"player")
    local classRoutes=routes[class]
    local group=ActiveGroup()
    local tree,points=nil,0
    local totals={0,0,0};local method="talent tabs"
    if classRoutes then
        -- Always refresh the player's spellbook while detecting; it may
        -- populate after PLAYER_LOGIN on a private-server client.
        R.RefreshKnown()
        for i=1,3 do
            local n=TabPoints(i,group);totals[i]=n
            if n>points then tree,points=i,n end
        end
        if points==0 then
            method="individual talents"
            for i=1,3 do
                local n=SumTalents(i,group);totals[i]=n
                if n>points then tree,points=i,n end
            end
        end
        -- Infer from verified learned spellbook spells only when the
        -- active talent API has no usable points. Never assume Fury or
        -- override a confirmed unsupported talent allocation.
        if points==0 then tree=SignatureTree(classRoutes);method="spellbook fallback" end
    end
    local old=spec
    spec=nil;pendingModule=nil;moduleError=nil
    local route=classRoutes and classRoutes[tree]
    detection={class=class,group=group,points=totals,tree=tree,method=method,
        classSupported=classRoutes~=nil,route=route and route.addon,label=route and route.label,
        state=route and "loading" or (classRoutes and not tree and "waiting" or "unsupported")}
    if route then
        if not R.Specs[route.key] then
            if truth(safe(InCombatLockdown)) then
                pendingModule=route.addon
            elseif type(LoadAddOn)=="function" then
                local ok,loaded,reason=pcall(LoadAddOn,route.addon)
                if not R.Specs[route.key] then
                    moduleError=route.addon.." ("..tostring(ok and (reason or "module not registered") or loaded)..")"
                end
            else moduleError=route.addon.." (LoadAddOn unavailable)" end
        end
        local data=R.Specs[route.key]
        if data and data.class==class and data.tree==tree then data.key=route.key;spec=data end
        detection.state=spec and "active" or pendingModule and "deferred" or "error"
    end
    if old~=spec then casts={};observedCD={};lastCast=nil;lastAt=nil;lastGCDDuration=nil end
    if spec then
        R.RefreshGlyphs();R.RefreshTalents();R.RefreshEquipment()
    else
        glyphs={};talents={};retT10=false
        if not classRoutes then book={} end
    end
    refreshing=false
    return spec
end
function R.ActiveSpec() return spec end
function R.RefreshEquipment() retT10=spec and spec.hasRetT10 and spec.hasRetT10() or false end
function R.TargetValid()
    if not UnitExists or not UnitCanAttack then return false end
    return truth(safe(UnitExists,"target")) and truth(safe(UnitCanAttack,"player","target"))
        and not truth(safe(UnitIsDeadOrGhost,"target"))
        and not truth(safe(UnitIsDeadOrGhost,"player"))
end
function R.InCombat()
    return truth(safe(UnitAffectingCombat,"player")) or combatStart~=nil
end
function R.BeginCombat()
    combatStart=now(); if not lastAt or combatStart-lastAt>.75 then casts={};observedCD={};lastAt=nil;lastCast=nil end
end
function R.EndCombat()
    combatStart=nil;casts={};observedCD={};lastAt=nil;lastCast=nil
end
function R.RecordCast(id,name,at)
    local n=type(name)=="string" and name or R.Name(id)
    if not n or n=="" then return false end
    at=tonumber(at) or now()
    if casts[n] and at-casts[n]<.12 then return false end
    casts[n]=at;observedCD[n]=nil
    if tonumber(id) then casts[tonumber(id)]=at end
    lastCast,lastAt=n,at
    if R.Coach and R.Coach.Cast then R.Coach.Cast(id,n,at) end
    return true
end

local function cooldownRaw(id)
    local n=R.Name(id)
    local s,d,e=safe(GetSpellCooldown,n or id)
    if s==nil and n and book[n] then s,d,e=safe(GetSpellCooldown,book[n],BOOKTYPE_SPELL or "spell") end
    return tonumber(s) or 0, tonumber(d) or 0,e
end
local function globalCooldown(t,raw)
    local s,d=safe(GetSpellCooldown,61304)
    s,d=tonumber(s) or 0,tonumber(d) or 0
    if s>0 and d>0 and d<=1.6 and s+d>t then return s+d-t,s,d end
    local gs,gd,remaining=0,0,0
    -- 3.3.5 clients also report the universal cooldown on ordinary spells.
    for _,v in pairs(raw) do
        local a,b=v[1],v[2]
        if a>0 and b>0 and b<=1.55 and a+b>t and a+b-t>remaining then gs,gd,remaining=a,b,a+b-t end
    end
    return remaining,gs,gd
end
local function auraMap(unit,isDebuff)
    local map,all={},{}
    local fn=isDebuff and UnitDebuff or UnitBuff
    if not fn then return map,all end
    for i=1,40 do
        local n,rank,icon,count,kind,duration,expires,caster,steal,consolidate,id=safe(fn,unit,i)
        if not n then break end
        local mine=caster=="player" or (caster and truth(safe(UnitIsUnit,caster,"player")))
        local a={name=n,id=tonumber(id),expires=tonumber(expires) or 0,stacks=math.max(1,tonumber(count) or 1),duration=tonumber(duration) or 0}
        if isDebuff then
            local function remember(key)
                local old=all[key]
                if not old or a.expires==0 or (old.expires~=0 and a.expires>old.expires) then all[key]=a end
            end
            remember(n);if a.id then remember(a.id) end
        end
        if not isDebuff or mine then map[n]=a;if a.id then map[a.id]=a end end
    end
    -- Some Wrath clients return no caster but honor the PLAYER debuff filter.
    if isDebuff and not next(map) then
        for i=1,40 do
            local n,rank,icon,count,kind,duration,expires,caster,steal,consolidate,id=safe(fn,unit,i,"PLAYER")
            if not n then break end
            if not caster or caster=="player" or truth(safe(UnitIsUnit,caster,"player")) then
                local a={name=n,id=tonumber(id),expires=tonumber(expires) or 0,stacks=math.max(1,tonumber(count) or 1),duration=tonumber(duration) or 0}
                map[n]=a;if tonumber(id) then map[tonumber(id)]=a end
                if not all[n] then all[n]=a end;if a.id and not all[a.id] then all[a.id]=a end
            end
        end
    end
    return map,all
end
local function aura(map,id,t)
    local a=map and map[id]
    if not a and map then
        local byName=map[R.Name(id)]
        if byName and (type(id)~="number" or not byName.id or byName.id==id) then a=byName end
    end
    if not a then return 0,0 end
    local remaining=a.expires>0 and math.max(0,a.expires-t) or math.huge
    return remaining,remaining>0 and a.stacks or 0
end
function C:Buff(id,unit)
    local map=self.buffs[unit or "player"]
    if id==59578 and map and not map[id] then
        local byName=map[R.Name(id)]
        if byName and not byName.id and self:Talent(R.Name(id))~=2 then return 0,0 end
    end
    return aura(map,id,self.now)
end
function C:Debuff(id,unit) return aura(self.debuffs[unit or "target"],id,self.now) end
function C:AnyDebuff(id)
    local remain,stacks=aura(self.raidDebuffs,id,self.now)
    if remain<=0 and self.raidDebuffs then remain,stacks=aura(self.raidDebuffs,R.Name(id),self.now) end
    local own,ownStacks=self:Debuff(id)
    if own>remain then return own,ownStacks end
    return remain,stacks
end
function C:CastTime(id,fallback)
    local v=self.castTimes and self.castTimes[id]
    if type(v)=="number" and v>=0 then return v end
    return math.max(0,tonumber(fallback) or 0)
end
function C:Glyph(id) return self.glyphs[id] or self.glyphs[R.Name(id)] or false end
function C:Talent(id) return self.talents and (self.talents[id] or self.talents[R.Name(id)]) end
function C:Known(id)
    local n=R.Name(id);return self.known[id] or (n and self.known[n]) or false
end
function C:CD(id)
    local n=R.Name(id); local ready=self.cooldowns[id] or (n and self.cooldowns[n]) or 0
    return math.max(0,ready-self.now)
end
function C:Since(id)
    local n=R.Name(id);local t=self.casts[id] or (n and self.casts[n])
    return t and math.max(0,self.now-t) or math.huge
end
function C:Queued(id)
    return self.queued[id] or self.queued[R.Name(id)] or false
end
local function value(v,c)
    if type(v)=="function" then return tonumber((v(c))) or 0 end
    return tonumber(v) or 0
end
local function RuneSelection(runes,b,f,u,at)
    local demand={[1]=b or 0,[2]=u or 0,[3]=f or 0}
    local used,death={},{}
    for i,r in ipairs(runes or {}) do
        if r.ready<=at+.07 then
            local rt=r.type
            if rt==4 then death[#death+1]=i
            elseif demand[rt] and demand[rt]>0 then demand[rt]=demand[rt]-1;used[#used+1]=i end
        end
    end
    local deficit=demand[1]+demand[2]+demand[3]
    if deficit>#death then return nil end
    for i=1,deficit do used[#used+1]=death[i] end
    return used
end
function C:CanRunes(b,f,u)
    return RuneSelection(self.runes,b,f,u,self.now+(self.gcd or 0))~=nil
end
function C:NativeRunes(kind)
    if type(kind)=="string" then kind=({b=1,u=2,f=3,d=4,blood=1,unholy=2,frost=3,death=4})[string.lower(kind)] end
    local n=0
    for _,r in ipairs(self.runes or {}) do if r.type==kind and r.ready<=self.now+(self.gcd or 0)+.07 then n=n+1 end end
    return n
end
C.CountRunes=C.NativeRunes
function C:Ready(id)
    if not self:Known(id) then return false end
    local m=self.spec.sim and self.spec.sim[id] or {}
    if self.moving and m.castTime and value(m.castTime,self)>.05 then return false end
    local delay=m.gcd==0 and 0 or (self.gcd or 0)
    local tolerance=math.max(.06,math.min(.16,self.queueLead or .13))
    if self:CD(id)>delay+tolerance then return false end
    if m.queued and self:Queued(id) then return false end
    if m.cost and self.power+0.01<value(m.cost,self) then
        -- On live mana users the server's usability result wins over a
        -- conservative forecast of talented or proc-discounted mana costs.
        if self.simulated or not (self.spec.powerType==0 and self.usable[id]==true) then return false end
    end
    local r=m.runes
    if type(r)=="function" then r=r(self) end
    if r and not RuneSelection(self.runes,r.b or r[1],r.f or r[2],r.u or r[3],self.now+delay) then return false end
    if self.inRange[id]==0 and not m.selfCast then return false end
    if not self.simulated then
        local n=R.Name(id)
        if self.usable[id]==false then
            -- For runic skills that become available immediately after a GCD,
            -- a known ready rune/resource gate can override the current unusable state.
            if not (delay>.05 and self.resourceBlocked[id] and r) then return false end
        end
    end
    if R.Burst and R.Burst.ShouldUse and self.smartBurst then
        local allowed=R.Burst.ShouldUse(self,id)
        if allowed==false then return false end
    end
    return true
end
local function setAura(map,id,d,t)
    if not d or d<=0 then map[id]=nil;local n=R.Name(id);if n then map[n]=nil end;return end
    local a={id=type(id)=="number" and id or nil,expires=t+d,stacks=1,duration=d};map[id]=a;local n=R.Name(id);if n then map[n]=a end
end
local function clearAura(map,id)
    map[id]=nil;local n=R.Name(id);if n then map[n]=nil end
end
function C:Clone()
    local n={}
    local mutable={buffs=true,debuffs=true,raidDebuffs=true,casts=true,cooldowns=true,queued=true,runes=true}
    for k,v in pairs(self) do
        n[k]=mutable[k] and type(v)=="table" and clone(v) or v
    end
    n.simulated=true
    return setmetatable(n,C)
end
function C:Wait(dt)
    dt=math.max(0,dt or 0);self.now=self.now+dt;self.gcd=math.max(0,self.gcd-dt);self.elapsed=self.elapsed+dt
end
function C:Apply(id,remainingCast,alreadyCasting)
    local m=self.spec.sim and self.spec.sim[id] or {}
    local off=m.gcd==0
    if not off and not alreadyCasting then self:Wait(self.gcd or 0) end
    local t=self.now
    local cast=math.max(0,remainingCast or value(m.castTime,self))
    local priorGCD=self.gcd or 0
    local cost,gain=value(m.cost,self),value(m.gain,self)
    local runes=m.runes;if type(runes)=="function" then runes=runes(self) end
    local b,f,u=0,0,0
    if runes then b,f,u=runes.b or runes[1] or 0,runes.f or runes[2] or 0,runes.u or runes[3] or 0 end
    local chosen=runes and RuneSelection(self.runes,b,f,u,t) or {}
    if chosen then
        for _,i in ipairs(chosen) do
            local rune=self.runes[i]
            rune.ready=t+10
            if (m.bloodToDeath==true or type(m.bloodToDeath)=="function" and m.bloodToDeath(self)) and rune.base==1 then rune.type=4
            elseif rune.type==4 then rune.type=rune.base end
        end
    end
    if m.runeReset or m.resetRunes then for _,r in ipairs(self.runes) do r.ready=t end end
    if m.bloodTap or m.runeTap or m.activateBloodRune then
        local chosenBlood
        for _,r in ipairs(self.runes) do
            if r.base==1 and (not chosenBlood or (r.ready>t and chosenBlood.ready<=t)) then chosenBlood=r end
        end
        if chosenBlood then chosenBlood.type=4;chosenBlood.ready=t end
    end
    self.power=math.max(0,math.min(self.maxPower or 100000,self.power-cost+gain))
    local n=R.Name(id)
    local cd=value(m.cooldown,self)
    -- Even if a module forgot a cooldown, don't repeatedly predict the same off-GCD action.
    if off and cd<=0 and not m.queued then cd=1 end
    -- Hard casts and channels occupy their actual cast time. Projects
    -- deterministic effects only at completion; never invent random procs.
    if cast>0 then self:Wait(cast);t=self.now end
    self.cooldowns[id]=t+cd;if n then self.cooldowns[n]=t+cd end
    local function duration(d)
        if type(d)=="function" then return tonumber((d(self))) else return tonumber(d) end
    end
    for auraId,d in pairs(m.buffs or {}) do local v=duration(d);if v~=nil then setAura(self.buffs.player,auraId,v,t) end end
    for auraId,d in pairs(m.debuffs or {}) do local v=duration(d);if v~=nil then setAura(self.debuffs.target,auraId,v,t) end end
    for _,auraId in ipairs(m.consumeBuffs or {}) do clearAura(self.buffs.player,auraId) end
    for _,auraId in ipairs(m.consumeDebuffs or {}) do clearAura(self.debuffs.target,auraId) end
    if m.refreshDiseases==true or type(m.refreshDiseases)=="function" and m.refreshDiseases(self) then
        for _,disease in ipairs({55095,55078}) do
            local a=self.debuffs.target[disease] or self.debuffs.target[R.Name(disease)]
            if a and (a.expires==0 or a.expires>t) then setAura(self.debuffs.target,disease,a.duration and a.duration>0 and a.duration or 21,t) end
        end
    end
    if m.queued then self.queued[id]=true;if n then self.queued[n]=true end end
    self.casts[id]=t;if n then self.casts[n]=t end
    -- Spell-based GCD exceptions supplied by the priority module.
    if not off then
        local gcd=math.min(m.gcd or self.gcdDuration,self.gcdDuration or 1.5)
        self.gcd=math.max(0,(alreadyCasting and priorGCD or gcd)-cast)
    end
end
-- Offensive cooldowns for the small strip. Duration is an estimate only
-- for summon effects which do not expose a player aura.
R.CooldownStrip={
    FURY={{id=12292,aura=12292},{id=1719,aura=1719}},
    RET={{id=31884,aura=31884}},
    FROST={{id=51271,aura=51271},{id=47568}},
    UNHOLY={{id=49206,activeFor=30},{id=47568},{id=42650,activeFor=40}},
    BALANCE={{id=53201,aura=53201},{id=33831,activeFor=30}},
    FIRE={{id=11129,aura=28682},{id=55342,activeFor=30},{id=12472,aura=12472}},
}
function R.GetCooldownStrip(data)
    local out={}
    for _,d in ipairs(data.cooldowns or R.CooldownStrip[data.key] or {}) do out[#out+1]=d end
    -- Offensive racial cooldown only if actually learned.
    for _,d in ipairs({{id=20572,aura=20572},{id=26297,aura=26297}}) do out[#out+1]=d end
    return out
end
local function allIDs(data)
    if data._spellIDs then return data._spellIDs end
    local out={}
    for _,id in ipairs(data.spells or {}) do if tonumber(id) then out[tonumber(id)]=true end end
    for id in pairs(data.sim or {}) do if tonumber(id) then out[tonumber(id)]=true end end
    for _,d in ipairs(R.GetCooldownStrip(data)) do out[d.id]=true end
    if data.class=="WARRIOR" then out[47520]=true end
    data._spellIDs=out;return out
end
local function isKnown(id)
    if knownCache[id]~=nil then return knownCache[id] end
    local n=R.Name(id)
    if not n then return false end
    local known=book[n]~=nil or truth(safe(IsSpellKnown,id))
    knownCache[id]=known
    return known
end
function R.MakeContext(data)
    data=data or spec;if not data then return nil end
    local t=now()
    if not latencyAt or t-latencyAt>=2 or t<latencyAt then
        local _,_,home,world=safe(GetNetStats)
        latencyValue=math.max(0,tonumber(world) or tonumber(home) or 0)/1000
        latencyAt=t
    end
    local latency=latencyValue or 0
    local lead=math.max(.06,math.min(.30,latency*.5+.045))
    local targetDebuffs,raidDebuffs=auraMap("target",true)
    local castName,_,_,_,castStart,castEnd=safe(UnitCastingInfo,"player")
    if not castName then castName,_,_,_,castStart,castEnd=safe(UnitChannelInfo,"player") end
    local remaining=math.max(0,(tonumber(castEnd) or 0)/1000-t)
    local ids=allIDs(data)
    local raw={}
    for id in pairs(ids) do
        if isKnown(id) then local a,b,e=cooldownRaw(id);raw[id]={a,b,e} end
    end
    local g,gs,gd=globalCooldown(t,raw)
    if gd>0 then lastGCDDuration=gd end
    local power=tonumber(safe(UnitPower,"player",data.powerType)) or tonumber(safe(UnitMana,"player")) or 0
    local maxPower=tonumber(safe(UnitPowerMax,"player",data.powerType)) or tonumber(safe(UnitManaMax,"player")) or 100
    local h=tonumber(safe(UnitHealth,"target")) or 0
    local mh=tonumber(safe(UnitHealthMax,"target")) or 1
    local level=tonumber(safe(UnitLevel,"target")) or 0
    local playerLevel=tonumber(safe(UnitLevel,"player")) or 80
    local classification=safe(UnitClassification,"target")
    local dummy=string.find(string.lower(tostring(safe(UnitName,"target") or "")),"training dummy",1,true)
    local ph=tonumber(safe(UnitHealth,"player")) or 100
    local pmh=tonumber(safe(UnitHealthMax,"player")) or 100
    local c=setmetatable({playerHealthPct=pmh>0 and ph/pmh*100 or 100,petExists=truth(safe(UnitExists,"pet")) and not truth(safe(UnitIsDeadOrGhost,"pet")),
        creatureType=safe(UnitCreatureType,"target"),spec=data,now=t,gcd=g,gcdDuration=gd>0 and gd or ((data.class=="DRUID" or data.class=="MAGE") and lastGCDDuration or 1.5) or 1.5,gcdStart=gs,gcdLength=gd,power=power,maxPower=maxPower,
        healthPct=mh>0 and h/mh*100 or 100,elapsed=combatStart and math.max(0,t-combatStart) or 0,
        inCombat=R.InCombat(),boss=level==-1 or classification=="worldboss" or level>=playerLevel+3 or dummy~=nil,
        known={},cooldowns={},cdStarts={},cdLengths={},castTimes={},usable={},resourceBlocked={},inRange={},queued={},runes={},glyphs=glyphs,talents=talents,casts=casts,
        buffs={player=auraMap("player",false)},debuffs={target=targetDebuffs},raidDebuffs=raidDebuffs,
        moving=(tonumber((safe(GetUnitSpeed,"player"))) or 0)>.1,latency=latency,queueLead=lead,
        castingName=castName,castingRemaining=remaining,castingStart=(tonumber(castStart) or 0)/1000,castingEnd=(tonumber(castEnd) or 0)/1000,
        lastCast=lastCast,lastCastAt=lastAt,targetGUID=safe(UnitGUID,"target"),
        targetHealth=h,targetHealthMax=mh,smartBurst=R.FeatureDB().smartBurst},C)
    c.aoeMode=R.FeatureDB().aoeMode
    c.enemyCount=R.Area and R.Area.Count and R.Area.Count() or 1
    c.aoe=R.Area and R.Area.IsAoE and R.Area.IsAoE(c.enemyCount) or false
    if c.aoeMode=="aoe" then c.enemyCount=math.max(3,c.enemyCount) end
    if data.class=="DEATHKNIGHT" then
        if c:Buff(48265)>0 and gd==0 then c.gcdDuration=1 end
        for i=1,6 do
            local typ=tonumber(safe(GetRuneType,i)) or (i<=2 and 1 or i<=4 and 2 or 3)
            local s,d,ready=safe(GetRuneCooldown,i);s,d=tonumber(s) or 0,tonumber(d) or 0
            local base=i<=2 and 1 or i<=4 and 2 or 3
            c.runes[i]={type=typ,base=base,ready=(truth(ready) or (s==0 and d==0)) and t or math.max(t,s+d)}
        end
    end
    if data.hasRetT10 then c.retT10=retT10 end
    for id in pairs(ids) do
        local n=R.Name(id)
        local known=raw[id]~=nil;c.known[id]=known
        if n then c.known[n]=known end
        if known then
            local meta=data.sim and data.sim[id]
            if meta and meta.castTime then
                local _,_,_,_,_,_,ms=safe(GetSpellInfo,n or id)
                if type(ms)=="number" and ms>=0 then c.castTimes[id]=ms/1000 end
                if castName and n==castName and remaining>0 then c.castingID=id end
            end
            local s,d,e=raw[id][1],raw[id][2],raw[id][3]
            local untilTime=s>0 and d>0 and s+d or t
            if gd>0 and math.abs(s-gs)<.04 and math.abs(d-gd)<.04 then untilTime=t
            elseif untilTime>t then c.cdStarts[id]=s;c.cdLengths[id]=d end
            -- Briefly bridge the event/API-update race after a successful cast.
            local m=data.sim and data.sim[id]
            local since=c:Since(id)
            if m and n and since<math.max(.10,math.min(.25,lead+.06)) and value(m.cooldown,c)>0 then
                if untilTime>t then observedCD[n]=casts[n]
                -- After an actual cooldown was observed, a ready API value
                -- is a real reset. Do not mask it behind the cast-event bridge.
                elseif observedCD[n]~=casts[n] then untilTime=t+value(m.cooldown,c)-since end
            end
            c.cooldowns[id]=untilTime;if n then c.cooldowns[n]=untilTime end
            local usable,noMana=safe(IsUsableSpell,n or id)
            if IsUsableSpell then c.usable[id]=truth(usable);c.resourceBlocked[id]=truth(noMana) end
            c.inRange[id]=safe(IsSpellInRange,n or id,"target")
            local q=truth(safe(IsCurrentSpell,n or id))
            if n and book[n] and not q then q=truth(safe(IsCurrentSpell,book[n],BOOKTYPE_SPELL or "spell")) end
            c.queued[id]=q;if n then c.queued[n]=q end
        end
    end
    local meleeSpell=data.class=="PALADIN" and 35395
        or data.class=="DEATHKNIGHT" and (data.key=="FROST" and 49921 or 45462)
        or data.class=="WARRIOR" and 23881
    if meleeSpell then
        local range=c.inRange[meleeSpell]
        if range==0 then c.meleeRange=false elseif range==1 then c.meleeRange=true end
    end
    if c.smartBurst and R.Burst and R.Burst.Capture then R.Burst.Capture(c) end
    return c
end
function R.Recommend(c)
    if not c or not c.spec or not c.spec.pick then return nil end
    local ok,id,reason=pcall(c.spec.pick,c)
    if not ok then R.lastError=tostring(id);return nil end
    if tonumber(id) and c:Known(id) then return id,reason end
end
function R.BuildQueue(c,count)
    local result={}
    if not c then return result end
    local working=c
    local castDelay=0
    if c.castingID and (c.castingRemaining or 0)>.01 and not c.simulated then
        working=c:Clone()
        working:Apply(c.castingID,c.castingRemaining,true)
        castDelay=math.max(0,c.castingRemaining-(c.queueLead or 0))
        working.castingRemaining=0;working.castingID=nil
    end
    count=math.max(3,math.min(5,math.floor(tonumber(count) or R.InitDB().queueSize)))
    for i=1,count do
        local id,reason=R.Recommend(working)
        local delay=0
        if not id then
            if not working.simulated then working=working:Clone() end
            -- A short idle gap is a wait forecast, not a cast recommendation.
            for j=1,12 do
                working:Wait(.25);delay=delay+.25
                id,reason=R.Recommend(working)
                if id then break end
            end
        end
        if not id then break end
        local wait=delay+(i==1 and castDelay or 0)
        result[#result+1]={id=id,reason=reason or "",delay=wait,forecast=i>1 or wait>0}
        if i<count then
            if not working.simulated then working=working:Clone() end
            working:Apply(id)
        end
    end
    return result
end
R.Context=C
