-- Passive equipment display. Read actual equipped item IDs, enchant IDs,
-- inventory cooldowns, and live player/owned target auras. No activation.
local R=GokoxRotation
local G={}
R.Gear=G
local catalog=R.GearCatalog or {}
local glove={
    [3604]={use=54758,buffs={54758},enchantSpell=54999,label="Hyperspeed Accelerators"},
    [3603]={use=54757,enchantSpell=54998,label="Hand-Mounted Pyro Rocket"},
}
local cloak={
    [3722]={procs={55637},label="Lightweave Embroidery"},
    [3730]={procs={55775},label="Swordguard Embroidery"},
}
local weapon={
    [2673]={procs={28093},label="Mongoose"},
    [3225]={procs={42976},label="Executioner"},
    [3789]={procs={59620},label="Berserking"},
    [3790]={procs={59626},label="Black Magic"},
    [3368]={procs={53365},label="Rune of the Fallen Crusader"},
    [3369]={procs={53386},label="Rune of Cinderglacier"},
    [3370]={target={51714},label="Rune of Razorice"},
    [3869]={procs={64440},label="Blade Ward"},
}
local shadow={procs={71905,73422},label="Shadowmourne"}
local stackIDs={[71905]=true,[71432]=true,[71396]=true,[60314]=true,[60486]=true,[65006]=true,
    [71570]=true,[71572]=true,[51714]=true,[53386]=true,[60196]=true}
local matchingStacks={[71601]=71600,[71644]=71643,[67736]=67735,[67744]=67743}
local slots={13,14,10,15,16,17}
local equipped,dirty,lastScan={},true,nil
local slotInfo,tooltipCache={},{}
local scanner
local gloveEvidence
local trinketHistory={}
local counts={equipment=0,passive=0,active=0}
local useBySpell={}
local allTrinketProcs={}
for _,entry in pairs(catalog) do
    if entry.use then useBySpell[entry.use]=entry end
    for _,id in ipairs(entry.procs or {}) do allTrinketProcs[id]=true end
end
-- Both normal/heroic ranks can share a tooltip name. Private server
-- scripts may expose the corresponding sibling aura. DDS and DBW
-- keep all their variable procs in the validated same-item family.
local variants={
    {50342,50343},{50340,50345},{50348,50353},{50360,50365},
    {50362,50363},{47115,47131,47303,47464},{54569,54590},{54572,54588},
}
for _,family in ipairs(variants) do
    local merged,seen={},{}
    for _,item in ipairs(family) do
        for _,id in ipairs(catalog[item] and catalog[item].procs or {}) do
            if not seen[id] then merged[#merged+1]=id;seen[id]=true end
        end
    end
    -- Keep the verified exact original id first; alternative id matching
    -- is used only when a corresponding item family is actually equipped.
    for _,item in ipairs(family) do
        if catalog[item] then catalog[item].alternates=merged end
    end
end
local function lower(v) return type(v)=="string" and string.lower(v) or "" end
local function contains(s,x) return x~="" and s:find(x,1,true)~=nil end
local function safe(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,c,d=pcall(fn,...)
    if ok then return a,b,c,d end
end
local function get(slot)
    local link=safe(GetInventoryItemLink,"player",slot)
    local id,e
    if type(link)=="string" then
        id=link:match("[iI]tem:(%d+)")
        e=link:match("[iI]tem:%d+:(%-?%d*)")
    end
    id=tonumber(id) or tonumber((safe(GetInventoryItemID,"player",slot)))
    local icon=safe(GetInventoryItemTexture,"player",slot)
    if (not id or id<=0) and not icon then return end
    id=id or 0
    local name=safe(GetItemInfo,link or id)
    if not name then name=safe(GetItemInfo,id) end
    if not name and type(link)=="string" then name=link:match("|h%[([^%]]+)%]|h") end
    local effectName,effect=safe(GetItemSpell,link or id)
    if not effectName then effectName,effect=safe(GetItemSpell,id) end
    return {slot=slot,item=id,enchant=tonumber(e),link=link,
        icon=icon,name=name,
        effectName=effectName,effect=tonumber(effect)}
end
-- Hidden, private tooltip; do not touch the player's GameTooltip. Only
-- inspect actual equipped slots, at most once per cached gear snapshot.
local function tooltip(item,now)
    local key=tostring(item.link or item.item)
    local prior=tooltipCache[item.slot]
    if prior and prior.key==key and now-prior.at<8 and now>=prior.at then return prior.lines end
    if not scanner then
        scanner=safe(CreateFrame,"GameTooltip","GokoxRotationGearScan",UIParent,"GameTooltipTemplate")
        if not scanner then return {} end
    end
    local lines={}
    local ok=pcall(function()
        scanner:SetOwner(UIParent,"ANCHOR_NONE")
        scanner:ClearLines();scanner:SetInventoryItem("player",item.slot)
        local n=tonumber(scanner:NumLines()) or 0
        for i=1,math.min(32,n) do
            for _,side in ipairs({"Left","Right"}) do
                local fs=_G["GokoxRotationGearScanText"..side..i]
                local text=fs and fs:GetText()
                if type(text)=="string" and text~="" then lines[#lines+1]=lower(text) end
            end
        end
        scanner:Hide()
    end)
    if not ok then safe(scanner.Hide,scanner) end
    tooltipCache[item.slot]={key=key,at=now,lines=lines}
    return lines
end
local function useLine(lines)
    local prefix=lower(_G.ITEM_SPELL_TRIGGER_ONUSE or "Use:")
    for _,line in ipairs(lines) do
        if contains(line,prefix) or contains(line,"use:") then
            return line
        end
    end
end
local function offensive(text)
    if not text or contains(text,"damage taken") or contains(text,"absorb") or contains(text,"damage you take") or contains(text,"damage received") then return false end
    for _,word in ipairs({"attack power","spell power","spell damage","haste","critical strike","crit rating","armor penetration","expertise","strength","agility","intellect","hit rating","damage to","deals damage","damage to your target"}) do
        if contains(text,word) then return true end
    end
    return false
end
local function enchantFromTooltip(item,defs,now)
    local lines=tooltip(item,now)
    local use=useLine(lines)
    local effect=lower(item.effectName)
    for _,def in pairs(defs) do
        local label=lower(def.label)
        if (def.use and item.effect==def.use) or contains(effect,label) or (def.use and effect~="" and lower(R.Name(def.use))==effect) then return def,"item spell" end
        for _,line in ipairs(lines) do
            if contains(line,label) or (def.enchantSpell and contains(line,lower(R.Name(def.enchantSpell)))) then return def,"tooltip enchant" end
        end
    end
    if item.slot==10 and use then
        if contains(use,"haste") then return glove[3604],"glove use tooltip" end
        if contains(use,"fire damage") or contains(use,"pyro rocket") then return glove[3603],"glove use tooltip" end
        if offensive(use) then return {useSlot=true,label="Glove offensive use"},"glove use tooltip" end
    end
end
local function trinketDef(item,now)
    local def=catalog[item.item]
    if def then return def,"item ID" end
    if item.effect and useBySpell[item.effect] then return useBySpell[item.effect],"item spell ID" end
    if item.effectName and not item.effect then
        local effectName=lower(item.effectName)
        for id,entry in pairs(useBySpell) do
            if lower(R.Name(id))==effectName and effectName~="" then return entry,"item spell name" end
        end
    end
    local use=useLine(tooltip(item,now))
    if offensive(use) then return {use=item.effect,useSlot=true},"offensive use tooltip" end
    return nil,"unknown trinket"
end
function G.Invalidate()
    dirty=true
    tooltipCache={}
end
local function scan(now)
    if not dirty and lastScan and now-lastScan<1 and now>=lastScan then return end
    dirty=false;lastScan=now;equipped={};slotInfo={}
    for _,slot in ipairs(slots) do
        local item=get(slot)
        if item then
            local def,method
            if slot==13 or slot==14 then
                def,method=trinketDef(item,now)
            else
                local defs=slot==10 and glove or slot==15 and cloak or weapon
                def=defs[item.enchant]
                if def then method="enchant ID" else def,method=enchantFromTooltip(item,defs,now) end
            end
            local entry={item=item,def=def,method=method}
            slotInfo[slot]=entry
            if def then equipped[#equipped+1]=entry end
            if (slot==16 or slot==17) and item.item==49623 then
                equipped[#equipped+1]={item=item,def=shadow,method="Shadowmourne item ID"}
                entry.shadow=true
            end
        end
    end
end
local function remaining(c,id,target)
    if target then return c:Debuff(id) end
    return c:Buff(id)
end
local function buffState(c,ids)
    local best,stacks,aura=0,0,nil
    for _,id in ipairs(ids or {}) do
        local r,s=c:Buff(id)
        -- For on-use effects, only show actual temporary player buffs. A
        -- permanent equip aura is not evidence that an item is active.
        if r>0 and (best<=0 or (r<math.huge and (best==math.huge or r>best))) then best,stacks,aura=r,s,id end
    end
    if aura and matchingStacks[aura] then
        local _,s=c:Buff(matchingStacks[aura]);stacks=math.max(stacks or 0,s or 0)
    end
    return best,stacks,aura
end
local function itemName(entry)
    local item,def=entry.item,entry.def
    return (def and def.label) or item.name or ("Equipped item "..item.item)
end
local function equipIcon(entry)
    local item,def=entry.item,entry.def
    if item.slot==10 and def.use then return R.Icon(def.use) end
    return item.icon or R.Icon(def.use or item.item)
end
local function cooldown(c,item,def)
    local start,duration,ready=safe(GetInventoryItemCooldown,"player",item.slot)
    local has=type(start)=="number" and type(duration)=="number"
    local valid=has and (ready==1 or ready==true)
    local cd=has and math.max(0,start+duration-c.now) or 0
    -- Legacy clients can omit/disable inventory cooldown state while the
    -- item cooldown itself is still available. Keep real spent time; never
    -- manufacture a ready state from an unknown spellbook cooldown.
    local is,du,en=safe(GetItemCooldown,item.item)
    if type(is)=="number" and type(du)=="number" and (en==1 or en==true) then
        cd=math.max(cd,math.max(0,is+du-c.now));valid=true
    end
    if item.slot==10 and def.use and cd<=.15 then
        local ss,sd=safe(GetSpellCooldown,def.use)
        if type(ss)=="number" and type(sd)=="number" and sd>1.6 then
            cd=math.max(cd,ss+sd-c.now)
        end
    end
    return math.max(0,cd),valid
end
local function equipment(c,entry)
    local item,def=entry.item,entry.def
    if not (def.use or def.useSlot) then return end
    local active,stacks=buffState(c,def.buffs)
    local cd,valid=cooldown(c,item,def)
    return {id=def.use or item.item,group="equipment",item=item.item,slot=item.slot,icon=equipIcon(entry),
        source=itemName(entry),active=active,stacks=stacks,cooldown=cd,available=valid,
        reason="Equipped offensive on-use effect ("..(entry.method or "verified").."). Use manually when safe."}
end
-- Passive trinkets have no usable item cooldown API. Estimate only from
-- a validated proc timestamp (or an observed transition into an aura)
-- using the reference spell_proc cooldown data. Never invent initial ICD.
local function passiveTrinket(c,entry,owners)
    local item,def=entry.item,entry.def
    local key=item.link or tostring(item.item)
    local h=trinketHistory[item.slot]
    if not h or h.key~=key or c.now<(h.last or c.now) then h={key=key};trinketHistory[item.slot]=h end
    local active,stacks,aura=buffState(c,def and def.procs)
    if active<=0 and def and def.alternates then
        local candidates={}
        for _,id in ipairs(def.alternates) do
            if not owners[id] or owners[id]==entry then candidates[#candidates+1]=id end
        end
        active,stacks,aura=buffState(c,candidates)
    end
    if active>0 and aura then
        local a=c.buffs and c.buffs.player and (c.buffs.player[aura] or c.buffs.player[R.Name(aura)])
        local start
        if a and tonumber(a.duration) and a.duration>0 and tonumber(a.expires) and a.expires>c.now then
            local observed=a.expires-a.duration
            if observed<=c.now+.2 then start=observed end
        elseif h.observed and not h.wasActive and h.last and c.now-h.last<=1 then
            start=c.now
        end
        if start and (not h.start or start>h.start+.25) then h.start=start end
    end
    h.wasActive=active>0;h.observed=true;h.last=c.now
    local estimated=def and def.icd and h.start and math.max(0,h.start+def.icd-c.now) or 0
    return {id=item.item,group="equipment",item=item.item,slot=item.slot,icon=item.icon or "Interface\\Icons\\INV_Misc_QuestionMark",
        source=itemName(entry),active=active,stacks=stacks,stackMode=aura and stackIDs[aura] or false,
        cooldown=estimated,estimated=estimated>0,passive=true,knownICD=def and def.icd and h.start~=nil,
        noProc=not (def and def.procs),reason=def and def.procs and "Equipped passive trinket; proc chance is automatic. Amber cooldown is an estimate from an observed proc." or "Equipped trinket; no supported timed offensive effect detected."}
end
local function proc(c,entry,id,target,seen)
    if seen[id] then return end
    local r,stacks=remaining(c,id,target)
    if r<=0 then return end
    local stackMode=stackIDs[id] or false
    if matchingStacks[id] then
        local _,s=c:Buff(matchingStacks[id])
        if (s or 0)>0 then stacks=s;stackMode=true end
    end
    -- Only approved observed buffs, never passive permanent equip effects.
    -- Mote of Anger is a legitimate durationless stack aura.
    -- A live known proc may lack expiry metadata on private clients.
    -- Show its active icon without an invented countdown.
    seen[id]=true
    return {id=id,group="proc",item=entry.item.item,slot=entry.item.slot,icon=R.Icon(id),
        source=itemName(entry),active=r,stacks=stacks,stackMode=stackMode,target=target,
        reason=target and "Active target debuff from your equipped weapon." or (r==math.huge and "Observed active proc; duration unavailable." or "Observed equipment proc; shown only while active.")}
end
local function activeProcs(c,entry,seen,out,owners)
    local def=entry.def
    for _,id in ipairs(def.procs or {}) do
        local d=proc(c,entry,id,false,seen);if d then out[#out+1]=d end
    end
    -- Only try sibling-rank buffs if no exact proc from this item is active.
    -- If another equipped source declares that exact aura, it owns it.
    local hasExact=false
    for _,id in ipairs(def.procs or {}) do if c:Buff(id)>0 then hasExact=true end end
    if not hasExact then
        for _,id in ipairs(def.alternates or {}) do
            local d
            if not owners[id] or owners[id]==entry then d=proc(c,entry,id,false,seen) end
            if d then out[#out+1]=d;break end
        end
    end
    if R.TargetValid() then
        for _,id in ipairs(def.target or {}) do
            local d=proc(c,entry,id,true,seen);if d then out[#out+1]=d end
        end
    end
end
local function standbyWeapon(entry,seen,out)
    local def=entry.def
    for _,id in ipairs(def.procs or {}) do if seen[id] then return end end
    for _,id in ipairs(def.target or {}) do if seen[id] then return end end
    local id=(def.procs and def.procs[1]) or (def.target and def.target[1])
    if not id then return end
    seen[id]=true
    out[#out+1]={id=id,group="proc",item=entry.item.item,slot=entry.item.slot,icon=R.Icon(id),
        source=itemName(entry),active=0,passive=true,standby=true,
        stackMode=(id==71905 or id==51714),stacks=0,
        reason="Equipped weapon effect; waiting for a real proc or target debuff."}
end
local function duplicateAura(d)
    if not UnitBuff or d.active<=0 then return end
    local count,best=0,0
    for i=1,40 do
        local ok,name,rank,icon,stacks,kind,duration,expiry,caster,stealable,consolidate,id=pcall(UnitBuff,"player",i)
        if not ok or not name then break end
        if tonumber(id)==d.id or (not tonumber(id) and name==R.Name(d.id)) then
            -- Berserking may be exposed as two aura entries or a merged
            -- two-copy buff. For charge-bearing enchants (e.g. Cinderglacier),
            -- charges alone do not prove that both weapons procced.
            count=count+(d.id==59620 and math.max(1,tonumber(stacks) or 1) or 1)
            if tonumber(expiry) and expiry>0 then
                local t=GetTime and GetTime() or 0
                best=math.max(best,expiry-t)
            end
        end
    end
    if count>1 then d.activeCopies=math.min(count,d.weaponCopies or count);if best>0 then d.active=best end end
end
function G.Collect(c,showEquipment,showProcs)
    local items,procs={},{}
    counts={equipment=0,passive=0,active=0}
    if not c or c.simulated then return items,procs end
    scan(c.now)
    -- If the original client does not return a glove enchant or item spell,
    -- a real Hyperspeed aura can establish the on-use effect for that
    -- particular equipped glove until its item link changes.
    local g=slotInfo[10]
    if g then
        local key=g.item.link or (g.item.item>0 and tostring(g.item.item))
        if key~=gloveEvidence then gloveEvidence=nil end
        if key and not g.def and (g.item.enchant==nil or g.item.enchant==0) then
            if c:Buff(54758)>0 then gloveEvidence=key end
            if gloveEvidence==key then
                g.def=glove[3604];g.method="observed Hyperspeed aura";equipped[#equipped+1]=g
            end
        end
    else gloveEvidence=nil end
    local seen,owners={},{}
    local activeItems=0
    local weapons,weaponMeta={},{}
    for _,entry in ipairs(equipped) do
        local def=entry.def
        for _,id in ipairs(def.procs or {}) do owners[id]=entry end
        if entry.item.slot==16 or entry.item.slot==17 then
            if not weaponMeta[def] then
                weapons[#weapons+1]=entry
                weaponMeta[def]={count=0}
            end
            weaponMeta[def].count=weaponMeta[def].count+1
        end
        if def.procs or def.target then counts.passive=counts.passive+1 end
    end
    -- Every equipped trinket stays in the equipment group, including
    -- passive and unknown/static trinkets. Keep slot order stable.
    for _,slot in ipairs({13,14,10}) do
        local entry=slotInfo[slot]
        if entry then
            local d
            if entry.def and (entry.def.use or entry.def.useSlot) then
                d=equipment(c,entry)
                if slot==13 or slot==14 then trinketHistory[slot]=nil end
            elseif slot~=10 then d=passiveTrinket(c,entry,owners) end
            if d then
                counts.equipment=counts.equipment+1
                if showEquipment then
                    items[#items+1]=d
                    if (d.active or 0)>0 then activeItems=activeItems+1 end
                    -- A known trinket's item icon already renders its proc.
                    -- Reserve its exact and compatible sibling auras so the
                    -- weapon strip cannot display the same proc a second time.
                    if slot~=10 and entry.def then
                        for _,id in ipairs(entry.def.procs or {}) do seen[id]=true end
                        for _,id in ipairs(entry.def.alternates or {}) do
                            if not owners[id] or owners[id]==entry then seen[id]=true end
                        end
                    end
                end
            end
        elseif slot==13 or slot==14 then trinketHistory[slot]=nil end
    end
    if showProcs then
        for _,entry in ipairs(equipped) do
            local slot=entry.item.slot
            -- If the equipment row is hidden, active trinket auras still
            -- belong to the independently enabled gear-proc view.
            if not showEquipment or (slot~=13 and slot~=14) then
                activeProcs(c,entry,seen,procs,owners)
            end
        end
        -- Weapon proc icons remain visible even between procs. Identical
        -- enchants are merged; annotate the number actually equipped.
        local copies={}
        for _,entry in ipairs(weapons) do
            standbyWeapon(entry,seen,procs)
            local count=weaponMeta[entry.def].count
            for _,id in ipairs(entry.def.procs or {}) do copies[id]=count end
            for _,id in ipairs(entry.def.target or {}) do copies[id]=count end
        end
        for _,d in ipairs(procs) do
            if (copies[d.id] or 0)>1 then d.weaponCopies=copies[d.id];duplicateAura(d) end
        end
    end
    -- A recognized proc aura is real even if an equipped trinket's item
    -- data has not loaded or the server uses an uncatalogued item ID.
    -- Do not guess which trinket produced it; label the source unverified.
    local unknown
    for _,slot in ipairs({13,14}) do
        local entry=slotInfo[slot]
        if entry and not entry.def then unknown=entry;break end
    end
    if showProcs and unknown then
        local exact={}
        for _,entry in ipairs(equipped) do
            for _,id in ipairs(entry.def.procs or {}) do exact[id]=true end
        end
        for id in pairs(allTrinketProcs) do
            if not exact[id] then
                local d=proc(c,unknown,id,false,seen)
                if d then
                    d.source="Observed trinket proc (source unverified)"
                    procs[#procs+1]=d
                end
            end
        end
    end
    -- Stable order for effects spilling out of the unknown-source fallback.
    table.sort(procs,function(a,b)
        local aw=a.slot==16 or a.slot==17
        local bw=b.slot==16 or b.slot==17
        if aw~=bw then return aw end
        if a.slot==b.slot then return a.id<b.id end
        return a.slot<b.slot
    end)
    -- Active count includes the shown equipment effects, not standby icons.
    counts.active=activeItems
    for _,d in ipairs(procs) do if (d.active or 0)>0 then counts.active=counts.active+1 end end
    return items,procs
end
local slotNames={[13]="Trinket 1",[14]="Trinket 2",[10]="Gloves",[15]="Cloak",[16]="Main hand",[17]="Off hand"}
function G.Status()
    return string.format("Gear: %d slots | %d proc sources | %d active",counts.equipment,counts.passive,counts.active)
end
function G.Diagnostics(c)
    G.Invalidate()
    local lines={"Gear diagnostics ("..R.VERSION..")"}
    if not c then return {"No supported active spec. Log in on a supported spec to check gear."} end
    local items,procs=G.Collect(c,true,true)
    for _,slot in ipairs(slots) do
        local entry=slotInfo[slot]
        if entry then
            local item,def=entry.item,entry.def
            local mode=def and ((def.use or def.useSlot) and "on-use" or "passive proc") or "no supported effect detected"
            local label=item.name or (item.item>0 and "item "..item.item or "item ID unavailable")
            local extra=slot==13 or slot==14
            local enchant=not extra and (" enchant "..(item.enchant~=nil and tostring(item.enchant) or "unavailable")) or ""
            lines[#lines+1]=slotNames[slot]..": "..label.." ["..item.item..enchant.."] - "..mode
                ..(def and def.label and " ("..def.label..")" or "")..(entry.shadow and " + Shadowmourne" or "")..(not def and item.effectName and " | Item spell "..item.effectName or "")
        else lines[#lines+1]=slotNames[slot]..": empty or not loaded" end
    end
    lines[#lines+1]=#items.." equipped items shown; "..counts.active.." active procs. Amber timers are estimated ICDs."
    for _,d in ipairs(items) do lines[#lines+1]=d.source..": "..(d.active>0 and "active" or d.cooldown>.15 and ((d.estimated and "Estimated ICD " or "CD ")..math.ceil(d.cooldown).."s") or d.passive and (d.noProc and "no tracked effect" or "waiting for proc") or d.available and "ready" or "cooldown unavailable") end
    for _,d in ipairs(procs) do lines[#lines+1]=(R.Name(d.id) or d.id)..": "..(d.active<=0 and "waiting for proc" or d.active<math.huge and math.ceil(d.active).."s" or "active, timer unavailable") end
    return lines
end
