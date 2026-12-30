-- GokoxRotation DPS Coach. Read-only Skada segment integration and local
-- boss-target observations, never mutates any meter or sends/casts an action.
-- Skada-WoTLK Revisited reference:
-- https://github.com/bkader/Skada-WoTLK/blob/main/Skada/Core/Core.lua
-- https://github.com/bkader/Skada-WoTLK/blob/main/Skada/Core/Prototypes.lua
-- Legacy sets use players; Revisited uses actors, gotboss and success.
local R=GokoxRotation
local C={}
R.Coach=C
local fight,pending,report,window,shownReport
local render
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
        casts={},spellCasts={},ready={},opportunities={},procs={},moonfire=0,insect=0,eclipse=0,bomb=0,lowMana=0,big=bigIDs[data.key] or {},previousLast=sk and sk.last}
    recordBoss(f);captureSet(f)
    return f
end
local function closeReport() if window then window:StopMovingOrSizing();window.dragging=nil;window.resizing=nil;window:Hide() end end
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
-- Advice is evidence, not a predicted DPS loss. The opportunity timer
-- only counts sustained, sampled, usable top-priority windows outside the
-- GCD and hard casts. 0.6s grace avoids flagging ordinary latency/reactions.
local priorityIDs={
    FURY={[23881]=true,[1680]=true,[47475]=true,[47471]=true},
    RET={[53385]=true,[35395]=true,[53408]=true,[20271]=true,[48806]=true},
    FROST={[49909]=true,[49921]=true,[51425]=true,[55268]=true,[51411]=true,[50842]=true},
    UNHOLY={[45477]=true,[45462]=true,[55090]=true,[45902]=true,[47541]=true},
    BALANCE={[48461]=true,[48465]=true,[48463]=true,[48468]=true,[770]=true},
    FIRE={[42833]=true,[47610]=true,[42891]=true,[55360]=true,[42859]=true},
}
local procIDs={
    FURY={{buff=46916,spell=47475,label="Bloodsurge",action="Use instant Slam in a spare GCD before Bloodsurge expires."}},
    FROST={{buff=59052,spell=51411,label="Rime",action="Use the free Howling Blast before Rime expires, without dropping diseases."}},
    FIRE={{buff=48108,spell=42891,label="Hot Streak",action="Use instant Pyroblast before Hot Streak expires."}},
}
local actions={
    [23881]="Keep Bloodthirst on cooldown when rage permits.",
    [1680]="Use Whirlwind on cooldown; prioritize it on multiple targets.",
    [47475]="Use instant Slam when Bloodsurge fits between core attacks.",
    [47471]="Spend excess rage on Execute without delaying core attacks.",
    [53385]="Use Divine Storm promptly, including consecutive Tier 10 resets.",
    [35395]="Use Crusader Strike when it is the next priority.",
    [53408]="Use Judgement when it is the next priority; keep mana flowing.",
    [20271]="Use Judgement when it is the next priority.",
    [48806]="Use Hammer of Wrath promptly in execute range.",
    [49909]="Reapply Icy Touch only when Frost Fever drops.",
    [49921]="Reapply Plague Strike only when Blood Plague drops.",
    [51425]="Use Obliterate when runes and diseases allow.",
    [55268]="Use Frost Strike when runic power permits.",
    [51411]="Use free Howling Blast or appropriate AoE when available.",
    [50842]="Refresh both diseases with Pestilence before they expire (Glyph of Disease).",
    [45477]="Reapply Icy Touch when Frost Fever drops.",
    [45462]="Reapply Plague Strike when Blood Plague drops.",
    [55090]="Use Scourge Strike when runes and diseases allow.",
    [45902]="Use Blood Strike to maintain Desolation and spend blood runes.",
    [47541]="Spend runic power on Death Coil without delaying disease upkeep.",
    [770]="Apply Faerie Fire when the shared raid debuff is missing.",
    [42859]="Apply Scorch when the shared spell-crit debuff is missing.",
    [48461]="Cast Wrath promptly when recommended, especially during Solar Eclipse.",
    [48465]="Cast Starfire promptly when recommended, especially during Lunar Eclipse.",
    [48463]="Refresh Moonfire in the appropriate priority window without clipping it.",
    [48468]="Refresh Insect Swarm in the appropriate priority window without clipping it.",
    [42833]="Start the next Fireball promptly when ready and stationary.",
    [47610]="Start the next Frostfire Bolt promptly when ready and stationary.",
    [42891]="Use instant Pyroblast from Hot Streak promptly.",
    [55360]="Reapply Living Bomb after it explodes, without clipping.",
}
local function result(f,set,sk)
    local r=damageStats(f,set,sk or {}) or {damage=f.damage,dps=f.damage/math.max(1,f.ended-f.started),
        duration=f.ended-f.started,source="Local combat log (player only)"}
    r.boss=neat(f.killName or (set and set.mobname) or "Boss")
    if r.boss=="" then r.boss="Boss" end
    r.spec=f.label or f.spec
    r.observed=f.observed;r.cooldowns={};r.tips={};r.advice={}
    local candidates={}
    local suppressed={}
    local function add(label,value,action,score)
        candidates[#candidates+1]={label=label,value=value,action=action,score=score}
    end
    if f.observed>1 then
        if f.spec=="FROST" or f.spec=="UNHOLY" then
            r.frost=pcent(f.ff,f.observed);r.blood=pcent(f.bp,f.observed)
            if f.observed>=8 then
                local glyph=f.spec=="FROST" and f.diseaseGlyph
                local suffix=glyph and " Refresh active diseases with Pestilence before expiry." or ""
                if r.frost<90 then suppressed[49909]=true;suppressed[45477]=true;add("Frost Fever missing",fmtTime(f.observed-f.ff).." | "..r.frost.."% up","Reapply Icy Touch when Frost Fever drops."..suffix,f.observed-f.ff) end
                if r.blood<90 then suppressed[49921]=true;suppressed[45462]=true;add("Blood Plague missing",fmtTime(f.observed-f.bp).." | "..r.blood.."% up","Reapply Plague Strike when Blood Plague drops."..suffix,f.observed-f.bp) end
            end
        elseif f.spec=="RET" then
            r.seal=pcent(f.seal,f.observed)
            if f.sealEligible and f.sealEligible>=8 and (f.sealMissing or 0)>=5 then
                add("Seal stacks below 5",fmtTime(f.sealMissing),"Maintain melee contact and Vengeance/Corruption on sustained targets; allow initial stacking.",f.sealMissing)
            end
        elseif f.spec=="BALANCE" then
            r.moonfire=pcent(f.moonfire,f.observed);r.insect=pcent(f.insect,f.observed);r.eclipse=pcent(f.eclipse,f.observed)
            -- DoT uptime is contextual for Balance; use actual priority delays
            -- rather than penalizing deliberate non-refreshes during Eclipse.
        elseif f.spec=="FIRE" then
            r.bomb=pcent(f.bomb,f.observed)
            if f.observed>=8 and r.bomb<80 and f.observed-f.bomb>=4 then
                suppressed[55360]=true;add("Living Bomb downtime",fmtTime(f.observed-f.bomb).." | "..r.bomb.."% up","Reapply Living Bomb when it explodes; skip targets about to die.",f.observed-f.bomb)
            end
        end
        if f.spec=="FIRE" or f.spec=="BALANCE" or f.spec=="RET" then
            r.lowMana=f.lowMana
            if f.lowMana>=5 then
                local action=f.spec=="FIRE" and "Plan Evocation or mana gems during safe downtime." or f.spec=="BALANCE" and "Use Innervate before running out." or "Use Judgement and Divine Plea when mana is low."
                add("Low mana (<20%)",fmtTime(f.lowMana),action,f.lowMana)
            end
        else
            r.cap=f.cap
            if f.cap>=3 then
                local action=f.spec=="FURY" and "Queue Heroic Strike (Cleave on packs) more often at high rage; preserve Bloodthirst and Whirlwind." or f.spec=="FROST" and "Spend excess runic power on Frost Strike." or "Spend excess runic power on Death Coil."
                add(f.spec=="FURY" and "Rage capped" or "Runic power capped",fmtTime(f.cap).." | "..pcent(f.cap,f.observed).."%",action,f.cap)
            end
        end
    end
    local missed={}
    for _,def in ipairs(procIDs[f.spec] or {}) do
        local p=f.procs[def.buff]
        if p and p.missed and p.missed>0 then
            missed[def.spell]=true
            add(def.label.." expired unused",p.missed.."x observed",def.action,p.missed*4)
        end
    end
    for id,o in pairs(f.opportunities) do
        if o.seconds>=1 and not missed[id] and not suppressed[id] then
            add(neat(R.Name(id) or tostring(id)).." delayed",fmtTime(o.seconds).." | "..o.windows.." windows",
                (id==50842 and not f.diseaseGlyph and "Spread active diseases to nearby enemies when appropriate." or actions[id] or "Use when recommended.").." ("..(f.spellCasts[id] or 0).." casts.)",o.seconds)
        end
    end
    for _,id in ipairs(f.big) do
        local casts=f.casts[id] or 0;local ready=f.ready[id] or 0
        if casts>0 or f.known and f.known[id] then
            r.cooldowns[#r.cooldowns+1]={id=id,casts=casts,ready=ready}
            if ready>=5 then
                add(neat(R.Name(id) or "Cooldown").." unused",fmtTime(ready).." ready | "..casts.."x",
                    "Consider using it earlier when the boss is attackable and burst is safe; holding for mechanics may be correct.",ready*.6)
            end
        end
    end
    table.sort(candidates,function(a,b) if a.score==b.score then return a.label<b.label end return a.score>b.score end)
    for i=1,math.min(3,#candidates) do r.advice[i]=candidates[i];r.tips[i]=candidates[i].action end
    if #r.advice==0 then r.tips[1]=f.observed<3 and "Not enough boss-target data for advice." or "No major issues observed in sampled windows." end
    return r
end
local function Font(parent,template,x,y,w,align)
    local f=parent:CreateFontString(nil,"OVERLAY",template or "GameFontHighlightSmall")
    f:SetPoint("TOPLEFT",x,y);if w then f:SetWidth(w) end
    f:SetJustifyH(align or "LEFT");return f
end
local function layoutDB()
    local d=R.FeatureDB()
    if type(d.coachLayout)~="table" then d.coachLayout={} end
    local l=d.coachLayout
    l.width=math.max(340,math.min(640,tonumber(l.width) or 420))
    l.opacity=math.max(.20,math.min(1,tonumber(l.opacity) or R.InitDB().opacity))
    return l
end
local function savePosition()
    local x,y=window:GetCenter();local px,py=UIParent:GetCenter()
    if type(x)=="number" and type(y)=="number" and type(px)=="number" and type(py)=="number" then
        local l=layoutDB();l.x=x-px;l.y=y-py
    end
end
local function locked() return combat() or layoutDB().locked==true end
local function stopMotion()
    if window and (window.dragging or window.resizing) then
        window:StopMovingOrSizing();window.dragging=nil;window.resizing=nil
    end
end
local function CreateWindow()
    if window then return end
    local l=layoutDB()
    window=CreateFrame("Frame","GokoxRotationCoachFrame",UIParent)
    window:SetSize(l.width,200);window:SetPoint("CENTER",UIParent,"CENTER",tonumber(l.x) or 0,tonumber(l.y) or 100)
    window:SetFrameStrata("DIALOG");window:SetClampedToScreen(true);window:SetMovable(true);window:SetResizable(true);window:EnableMouse(true)
    window:SetMinResize(340,200);window:SetMaxResize(640,850)
    window:RegisterForDrag("LeftButton")
    window:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1,insets={left=1,right=1,top=1,bottom=1}})
    window:SetBackdropColor(.025,.032,.045,.88);window:SetBackdropBorderColor(.31,.35,.43,.95);window:SetAlpha(l.opacity)
    window:SetScript("OnDragStart",function() if not locked() then window.dragging=true;window:StartMoving() end end)
    window:SetScript("OnDragStop",function() if window.dragging then stopMotion();if not locked() then savePosition() end end end)
    window:SetScript("OnHide",stopMotion)
    window.title=Font(window,"GameFontNormalSmall",11,-10,200);window.title:SetText("DPS Coach");window.title:SetTextColor(.88,.72,.35)
    local close=CreateFrame("Button",nil,window);close:SetSize(24,24);close:SetPoint("TOPRIGHT",-3,-3)
    local label=close:CreateFontString(nil,"OVERLAY","GameFontNormal");label:SetPoint("CENTER");label:SetText("x")
    close:SetScript("OnClick",closeReport)
    local lock=CreateFrame("Button",nil,window);lock:SetSize(54,24);lock:SetPoint("TOPRIGHT",-29,-3)
    lock.label=lock:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");lock.label:SetPoint("CENTER")
    local function updateLock()
        lock.label:SetText(layoutDB().locked and "Locked" or "Lock")
        if layoutDB().locked then lock.label:SetTextColor(.88,.72,.35) else lock.label:SetTextColor(.6,.68,.76) end
        if window.grip then if locked() then window.grip:Hide() else window.grip:Show() end end
    end
    lock:SetScript("OnClick",function() if not combat() then stopMotion();layoutDB().locked=not layoutDB().locked;updateLock() end end)
    window.lockButton=lock
    window.boss=Font(window,"GameFontNormalSmall",11,-31,l.width-22);window.boss:SetTextColor(.78,.9,.98)
    window.rows={};window.advice={}
    window.heading=Font(window,"GameFontNormalSmall",11,-50,l.width-22);window.heading:SetText("WHAT TO IMPROVE");window.heading:SetTextColor(.88,.72,.35)
    window.foot=Font(window,"GameFontHighlightSmall",11,-50,l.width-22);window.foot:SetTextColor(.58,.63,.7);if window.foot.SetWordWrap then window.foot:SetWordWrap(true) end
    local opacity=CreateFrame("Slider",nil,window);opacity:SetOrientation("HORIZONTAL");opacity:SetSize(65,10);opacity:SetPoint("BOTTOMLEFT",78,12)
    opacity:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    opacity:SetBackdropColor(.07,.085,.11,.96);opacity:SetBackdropBorderColor(.26,.30,.38,1)
    local thumb=opacity:CreateTexture(nil,"ARTWORK");thumb:SetTexture(.88,.72,.35,1);thumb:SetSize(8,12);opacity:SetThumbTexture(thumb)
    opacity:SetMinMaxValues(20,100);opacity:SetValueStep(1);opacity:SetValue(l.opacity*100)
    local op=window:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");op:SetPoint("BOTTOMLEFT",11,11);op:SetText("Opacity "..math.floor(l.opacity*100+.5).."%");op:SetTextColor(.63,.70,.78)
    opacity:SetScript("OnValueChanged",function(_,v) layoutDB().opacity=v/100;window:SetAlpha(v/100);op:SetText("Opacity "..math.floor(v+.5).."%") end)
    window.opacitySlider=opacity
    local grip=CreateFrame("Button",nil,window);grip:SetSize(14,14);grip:SetPoint("BOTTOMRIGHT",-2,2);grip:EnableMouse(true)
    local t=grip:CreateTexture(nil,"OVERLAY");t:SetAllPoints();t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart",function() if not locked() then window.resizing=true;window:StartSizing("BOTTOMRIGHT") end end)
    grip:SetScript("OnDragStop",function()
        if not window.resizing then return end
        local w=window:GetWidth();stopMotion()
        if not locked() then layoutDB().width=math.max(340,math.min(640,w));savePosition() end
        if shownReport then render(shownReport) end
    end)
    window.grip=grip;window.updateLock=updateLock;updateLock()
    -- If a pull begins during a drag/resize, stop immediately.
    window:RegisterEvent("PLAYER_REGEN_DISABLED");window:RegisterEvent("PLAYER_REGEN_ENABLED")
    window:SetScript("OnEvent",function(_,event)
        if event=="PLAYER_REGEN_DISABLED" then stopMotion();if shownReport and window:IsShown() then render(shownReport) end end
        updateLock()
    end)
    window:Hide()
end
local function place(font,x,y,w)
    font:ClearAllPoints();font:SetPoint("TOPLEFT",x,y);font:SetWidth(w);font:Show()
end
local function textHeight(font,text,w)
    -- Wrath FontString:GetText() returns nil for blank labels; height can
    -- also be 0 before the frame is drawn. Measure the intended string
    -- and accept missing persisted text without throwing.
    if type(text)~="string" then text=neat(text) end
    local h=safe(font.GetStringHeight,font)
    if type(h)=="number" and h>0 then return h end
    return 12*math.max(1,math.ceil(#text/math.max(1,math.floor((tonumber(w) or 1)/6))))
end
render=function(r)
    if not r then return false end
    CreateWindow();shownReport=r
    local width=layoutDB().width
    window:SetWidth(width);window:SetAlpha(layoutDB().opacity)
    window.updateLock()
    place(window.boss,11,-31,width-22);window.boss:SetText(neat(r.boss).." | "..neat(r.spec))
    local rows={{"DPS",formatNumber(r.dps)},{"Damage",formatNumber(r.damage)},{"Fight duration",fmtTime(r.duration)}}
    if r.rank and r.participants and r.participants>1 then rows[#rows+1]={"Damage rank",r.rank.." / "..r.participants} end
    if r.frost~=nil or r.blood~=nil then rows[#rows+1]={"Frost Fever / Blood Plague",(r.frost~=nil and neat(r.frost).."%" or "?").." / "..(r.blood~=nil and neat(r.blood).."%" or "?")} end
    if r.seal then rows[#rows+1]={"5-stack seal uptime",r.seal.."%"} end
    if r.moonfire~=nil or r.insect~=nil then rows[#rows+1]={"Moonfire / Insect Swarm",(r.moonfire~=nil and neat(r.moonfire).."%" or "?").." / "..(r.insect~=nil and neat(r.insect).."%" or "?")} end
    if r.eclipse then rows[#rows+1]={"Eclipse uptime",r.eclipse.."%"} end
    if r.bomb then rows[#rows+1]={"Living Bomb uptime",r.bomb.."%"} end
    if r.lowMana then rows[#rows+1]={"Low mana (observed)",fmtTime(r.lowMana)} end
    if r.cap then rows[#rows+1]={"Resource cap (observed)",fmtTime(r.cap)} end
    if type(r.cooldowns)=="table" then
        for _,cd in ipairs(r.cooldowns) do
            if type(cd)=="table" and tonumber(cd.id) then
                local casts=cd.casts~=nil and neat(cd.casts).."x" or "? casts"
                local ready=cd.ready~=nil and fmtTime(cd.ready) or "?"
                rows[#rows+1]={neat(R.Name(tonumber(cd.id)) or ("Cooldown "..cd.id)),casts.." | Ready "..ready}
            end
        end
    end
    local y=-51
    for i,row in ipairs(rows) do
        if not window.rows[i] then
            local bg=window:CreateTexture(nil,"BACKGROUND");bg:SetTexture(.08,.10,.13,.65)
            window.rows[i]={bg=bg,left=Font(window,"GameFontHighlightSmall",15,y-5,190),right=Font(window,"GameFontNormalSmall",205,y-5,125,"RIGHT")}
        end
        local q=window.rows[i];local right=math.floor((width-30)*.38)
        q.bg:ClearAllPoints();q.bg:SetPoint("TOPLEFT",9,y);q.bg:SetSize(width-18,19);q.bg:Show()
        place(q.left,15,y-3,width-31-right);q.left:SetText(row[1])
        place(q.right,width-15-right,y-3,right);q.right:SetText(row[2]);q.right:SetTextColor(.88,.78,.39)
        y=y-21
    end
    for i=#rows+1,#window.rows do local q=window.rows[i];q.bg:Hide();q.left:Hide();q.right:Hide() end
    y=y-8;place(window.heading,11,y,width-22);y=y-19
    -- Old/no-data reports can have blank labels or missing/empty advice.
    -- Normalize a display-only copy; never edit the recorded measurements.
    local advice={}
    if type(r.advice)=="table" then
        for _,a in ipairs(r.advice) do
            if type(a)=="table" and (#neat(a.action)>0 or #neat(a.label)>0) then
                advice[#advice+1]={label=neat(a.label),value=neat(a.value),action=neat(a.action)}
                if #advice==3 then break end
            end
        end
    end
    if #advice==0 then
        local tips={}
        if type(r.tips)=="table" then
            for _,tip in ipairs(r.tips) do
                if type(tip)=="string" and tip~="" then tips[#tips+1]=neat(tip) end
            end
        end
        local action=#tips>0 and table.concat(tips,"; ") or "No measured advice yet."
        advice={{label="",value="",action=action}}
    end
    for i=1,math.min(3,#advice) do
        local a=advice[i]
        if not window.advice[i] then
            local bg=window:CreateTexture(nil,"BACKGROUND");bg:SetTexture(.08,.10,.13,.78)
            local metric=Font(window,"GameFontNormalSmall",15,y-4,100,"RIGHT")
            metric:SetTextColor(1,.66,.30)
            local title=Font(window,"GameFontHighlightSmall",15,y-4,180);title:SetTextColor(.92,.82,.57)
            local body=Font(window,"GameFontHighlightSmall",15,y-18,300);body:SetTextColor(.80,.85,.91)
            if body.SetWordWrap then body:SetWordWrap(true) end
            window.advice[i]={bg=bg,title=title,metric=metric,body=body}
        end
        local q=window.advice[i];local right=math.floor((width-30)*.40)
        local label=neat(a.label)
        local title=(label~="" and i..". " or "")..label
        local metric=neat(a.value)
        place(q.title,15,y-4,width-31-right);q.title:SetText(title)
        place(q.metric,width-15-right,y-4,right);q.metric:SetText(metric)
        local head=0
        if title~="" or metric~="" then
            head=math.max(textHeight(q.title,title,width-31-right),textHeight(q.metric,metric,right))
        end
        local body=neat(a.action)
        place(q.body,15,y-head-8,width-30);q.body:SetText(body)
        local h=head+textHeight(q.body,body,width-30)+13
        q.bg:ClearAllPoints();q.bg:SetPoint("TOPLEFT",9,y);q.bg:SetSize(width-18,h);q.bg:Show()
        y=y-h-3
    end
    for i=math.min(3,#advice)+1,#window.advice do local q=window.advice[i];q.bg:Hide();q.title:Hide();q.metric:Hide();q.body:Hide() end
    local foot="Source: "..neat(r.source).." | Boss-target sample: "..fmtTime(r.observed).." / "..fmtTime(r.duration)..".\nAdvice is observed, not estimated DPS loss; mechanics can justify delays."
    place(window.foot,11,y-5,width-22);window.foot:SetText(foot)
    window:SetHeight(-y+textHeight(window.foot,foot,width-22)+31);window:Show()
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
    local f=fight
    for _,cd in ipairs(f.big) do
        if cd==id or R.Name(cd)==name then f.casts[cd]=(f.casts[cd] or 0)+1;break end
    end
    for key in pairs(priorityIDs[f.spec] or {}) do
        if key==id or R.Name(key)==name then f.spellCasts[key]=(f.spellCasts[key] or 0)+1;break end
    end
    f.openOpportunity=nil
end
local function opportunities(f,c,boss,dt,t,continuous)
    local clean=continuous and c.gcd<=.10 and (c.castingRemaining or 0)<=.10 and not c.moving and c.meleeRange~=false
    local id
    if clean then
        -- Fury's queued next-swing attack is independent of the GCD.
        -- Check what global it should use alongside a rage dump.
        local evaluation=c
        if f.spec=="FURY" and c.power>=65 and not c:Queued(47450) and not c:Queued(47520) then
            -- Shallow read-only view: the priority only reads the context.
            -- Copy the queued map alone, never copy all cooldowns/auras.
            evaluation=setmetatable({},getmetatable(c))
            for k,v in pairs(c) do evaluation[k]=v end
            evaluation.queued={}
            for k,v in pairs(c.queued) do evaluation.queued[k]=v end
            evaluation.queued[47450]=true;evaluation.queued[47520]=true
        end
        id=R.Recommend(evaluation)
        if not (priorityIDs[f.spec] or {})[id] or not c:Ready(id) or c.inRange[id]==0 then id=nil end
    end
    local o=f.openOpportunity
    if id and o and o.id==id and o.boss==boss then
        local before=math.max(0,o.duration-.6)
        o.duration=o.duration+dt
        local excess=math.max(0,o.duration-.6)-before
        if excess>0 then
            local stat=f.opportunities[id] or {seconds=0,windows=0}
            if not o.counted then stat.windows=stat.windows+1;o.counted=true end
            stat.seconds=stat.seconds+excess;f.opportunities[id]=stat
        end
    elseif id then f.openOpportunity={id=id,boss=boss,duration=0}
    else f.openOpportunity=nil end
    for _,def in ipairs(procIDs[f.spec] or {}) do
        local remain=c:Buff(def.buff)
        local p=f.procs[def.buff] or {missed=0}
        f.procs[def.buff]=p
        local casts=f.spellCasts[def.spell] or 0
        if not continuous then p.expiry=nil;p.actionable=0 end
        if remain>0 and remain<math.huge then
            if not p.expiry or t+remain>p.expiry+.5 or casts~=p.casts then
                p.expiry=t+remain;p.actionable=0;p.casts=casts
            end
            if clean and id==def.spell then p.actionable=p.actionable+dt end
        elseif p.expiry then
            -- Natural expiration near the observed expiry, not dispel,
            -- consumption, refresh, target switch or blind interval.
            if continuous and math.abs(t-p.expiry)<=.7 and casts==p.casts and p.actionable>=.6 then p.missed=p.missed+1 end
            p.expiry=nil;p.actionable=0
        end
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
    local continuous=boss and boss==f.lastBoss and previous and t-previous<=.7 and t>=previous
    local dt=continuous and t-previous or 0
    if boss~=f.lastBoss then f.targetSince=t end
    f.lastBoss=boss
    if not boss then f.openOpportunity=nil;for _,p in pairs(f.procs) do p.expiry=nil;p.actionable=0 end;return end
    opportunities(f,c,boss,dt,t,continuous)
    f.observed=f.observed+dt
    if c.spec.key=="FROST" or c.spec.key=="UNHOLY" then
        if c:Debuff(55095)>0 then f.ff=f.ff+dt end
        if c.spec.key=="FROST" then f.diseaseGlyph=c:Glyph(63334) or c:Glyph(63959) end
        if c:Debuff(55078)>0 then f.bp=f.bp+dt end
    elseif c.spec.key=="RET" then
        local _,hv=c:Debuff(31803);local _,bc=c:Debuff(53742)
        local stacked=math.max(number(hv),number(bc))>=5
        if stacked then f.seal=f.seal+dt end
        if (c:Buff(31801)>0 or c:Buff(53736)>0) and t-(f.targetSince or t)>=12 and not c.aoe and c.meleeRange~=false then
            f.sealEligible=(f.sealEligible or 0)+dt
            if not stacked then f.sealMissing=(f.sealMissing or 0)+dt end
        end
    end
    if c.spec.key=="BALANCE" then
        if c:Debuff(48463)>0 then f.moonfire=f.moonfire+dt end
        if c:Debuff(48468)>0 then f.insect=f.insect+dt end
        if c:Buff(48517)>0 or c:Buff(48518)>0 then f.eclipse=f.eclipse+dt end
    elseif c.spec.key=="FIRE" then
        if c:Debuff(55360)>0 then f.bomb=f.bomb+dt end
    end
    if c.maxPower and c.maxPower>0 then
        if c.spec.key=="BALANCE" or c.spec.key=="FIRE" or c.spec.key=="RET" then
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
        if R.ActiveSpec() and R.TargetValid() then C.Sample(R.MakeContext()) else fight.lastSample=clock();fight.lastBoss=nil;fight.openOpportunity=nil;for _,p in pairs(fight.procs) do p.expiry=nil;p.actionable=0 end end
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
