-- Read-only companion for Zidras DBM-Warmane. Listens to the documented
-- DBM_Announce callback AFTER DBM renders its native warning, and adds one
-- small text line beneath the visible warning group. Never modifies DBM
-- options, timer bars, warning text, icons, sounds or chat output.
local H=GokoxDBMHints
local D=H.Data
local addon="GokoxDBMHints"
local states={};local registered=false;local display,pulse,font
local preview=false
local colors={danger="ffff685b",warn="ffffcf68",info="ff79dfb2"}
local function now() return GetTime and GetTime() or 0 end
local function safe(fn,...)
    if type(fn)~="function" then return nil end
    local ok,a,b,c=pcall(fn,...);if ok then return a,b,c end
end
local function enabled()
    if type(GokoxDBMHintsDB)~="table" then GokoxDBMHintsDB={} end
    local db=GokoxDBMHintsDB
    if db.enabled==nil then db.enabled=true end
    if db.damage==nil then db.damage=true end
    if db.general==nil then db.general=true end
    if db.special==nil then db.special=true end
    db.scale=math.max(.7,math.min(1.4,tonumber(db.scale) or 1))
    return db.enabled,db
end
local function printMsg(s)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff00ccffGokox|r DBM Hints: "..s) end
end
local function clean(s)
    s=tostring(s or "")
    -- DBM class colors, role icons, raid markers, texture markup and
    -- brackets are display decoration; strip only these for matching.
    s=s:gsub("|[Tt].-|[Tt]",""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
        :gsub("|H.-|h(.-)|h","%1"):gsub("{rt%d}",""):gsub("[<>]","")
        :gsub("%s+"," "):gsub("^%s+",""):gsub("%s+$","")
    return s:lower()
end
local function lookup(mod,id,text)
    local set=D[tostring(mod or "")]
    if not set then return nil end
    local n=tonumber(id)
    if n and set[n] then return set[n],n end
    -- Only known custom DBM messages in this exact boss module. No global
    -- fuzzy spell-name scan, and no generic advice on unknown alerts.
    local t=clean(text)
    if mod=="Deathwhisper" then
        if t:find("new adds",1,true) then return set.adds,"adds" end
        if t:find("add reviving",1,true) then return set.revive,"revive" end
        if t:find("vengeful shade",1,true) then return set[71426],71426 end
    elseif mod=="GunshipBattle" and t:find("new adds",1,true) then return set.adds,"adds"
    elseif mod=="BPCouncil" and (t:find("target switch",1,true) or t:find("switch target",1,true)) then return set.switch,"switch"
    elseif mod=="Rotface" and t:find("little ooze",1,true) then return set.ooze,"ooze"
    elseif mod=="Putricide" and t:find("re-engage",1,true) then return set.reengage,"reengage"
    elseif mod=="Valithria" and t:find("portals open",1,true) then return set[72483],72483
    elseif mod=="LichKing" then
        if t:find("necrotic plague jumped",1,true) then return set[70337],70337 end
        if t:find("valkyr",1,true) or t:find("val'kyr",1,true) or t:find("you have been grabbed",1,true) then
            return set[69037],69037
        end
    elseif mod=="Sindragosa" then
        if t:find("air phase",1,true) then return set.air,"air" end
        if t:find("landing soon",1,true) then return set.land,"land" end
    elseif mod=="ICCTrash" then
        if t:find("trap activated",1,true) then return set.trap,"trap" end
        if t:find("gauntlet started",1,true) then return set.gauntlet,"gauntlet" end
    elseif mod=="Deathbringer" and t:find("blood beast attacking you",1,true) then return set[72173],72173 end
end
local function playerRole(mod)
    local b=DBM and safe(DBM.GetModByName,DBM,mod)
    if b and safe(b.IsTank,b) then return "tank" end
    if DBM and safe(DBM.IsHealer,DBM) then return "healer" end
    if b and safe(b.IsDps,b) then return "dps" end
    return nil
end
local function difficulty()
    local d=DBM and safe(DBM.GetCurrentInstanceDifficulty,DBM)
    if d=="normal10" or d=="normal25" or d=="heroic10" or d=="heroic25" then return d end
    return nil
end
local function samePlayerTarget(text)
    local name=UnitName and UnitName("player")
    if type(name)~="string" or name=="" then return false end
    -- Exact standalone name, not substring (Gokox vs Gokoxine).
    local wanted=name:lower()
    for s in clean(text):gmatch("[%w_\128-\255]+") do if s==wanted then return true end end
    return false
end
local targetType={target=true,targetdistance=true,targetcount=true,targetcountdistance=true,targetsource=true}
local personal={you=true,youcount=true,youpos=true,youposcount=true,moveaway=true,moveawaycount=true,
    run=true,runcount=true,moveto=true,keepmove=true,stopmove=true,defensive=true,gtfo=true}
local soonType={soon=true,sooncount=true,prewarn=true,bait=true}
local inactiveType={ends=true,endtarget=true,fades=true,stage=true,stagechange=true,prestage=true}
local function plan(mod,id,kind,text,isSpecial,role,diff,showDamage)
    local t=kind or ""
    if inactiveType[t] then return nil end
    local e,key=lookup(mod,id,text)
    if not e then return nil end
    local heroic=diff=="heroic10" or diff=="heroic25"
    local action=heroic and e.heroicAction or e.action
    local effect=heroic and e.heroicEffect or e.effect
    local me=personal[t] or (targetType[t] and samePlayerTarget(text))
    if role and e[role] and not me then action=e[role] end
    if t=="taunt" then action=e.taunt or "TAUNT AS ASSIGNED"
    elseif t=="close" then action=e.near or "MOVE CLEAR OF TARGET"
    elseif t=="gtfo" then action=e.gtfo or "STEP OUT NOW"
    elseif me and (e.self or heroic and e.heroicSelf) then action=heroic and e.heroicSelf or e.self
    elseif t=="interrupt" or t=="interruptcount" then action="INTERRUPT"
    elseif t=="dispel" then action=e.action
    end
    if soonType[t] or key=="switch" and clean(text):find("soon",1,true) then
        action=e.soon or "GET READY"
    end
    if mod=="LichKing" and key==69037 then
        local lower=clean(text)
        if lower:find("below 55",1,true) then
            effect="Heroic Val'kyr releases at 50% HP"
            action="FINISH TO 50% AS ASSIGNED"
        elseif lower:find("you have been grabbed",1,true) then
            effect="Val'kyr carries you toward platform edge";action="RAID STUN / FOCUS VAL'KYR"
        end
    elseif mod=="LichKing" and key==70337 and clean(text):find("jumped",1,true) then
        -- Do not instruct a healer to dispel every jumping add aura.
        action="KEEP PLAGUE ON ADDS"
    end
    if e.damage and showDamage and diff and e.damage[diff] then
        effect="~"..e.damage[diff].."k base shadow in 5s + boss haste"
    end
    return {name=e.name,effect=effect,action=action,level=e.level,key=key,mod=mod,special=isSpecial,kind=t}
end
H.Plan=plan
local function fontList(special)
    if special then return {_G.DBMSpecialWarning1,_G.DBMSpecialWarning2} end
    return {_G.DBMWarning1,_G.DBMWarning2,_G.DBMWarning3}
end
local function visible(f)
    if not f or not safe(f.IsShown,f) then return false end
    local text=safe(f.GetText,f)
    return type(text)=="string" and text~=""
end
local function getMatch(special,text,spellName)
    local wanted=clean(text);if wanted=="" then return nil end
    local match,anchor
    local list=fontList(special)
    -- Numeric indexing also supports partial/missing font globals.
    local spell=clean(spellName)
    for i=1,special and 2 or 3 do
        local f=list[i]
        if visible(f) then
            local got=clean(safe(f.GetText,f))
            anchor=f
            if got==wanted then match=f end
        end
    end
    if match then return match,anchor end
    -- DBM may remove realm suffixes and decorate targets differently.
    -- Only fall back on the actual spell name when it is visibly present.
    if spell~="" and #spell>=4 then
        for i=1,special and 2 or 3 do
            local f=list[i]
            if visible(f) and clean(safe(f.GetText,f)):find(spell,1,true) then match=f end
        end
    end
    return match,anchor
end
local function duration(special)
    local o=DBM and DBM.Options or {}
    local d=tonumber(special and o.SpecialWarningDuration2 or o.WarningDuration2) or 3
    return math.max(.5,math.min(8,d*1.3))
end
local lastStyle,lastLine,lastAnchor,lastWidth
local function showText(kind,state,source,anchor)
    if not display then
        display=CreateFrame("Frame",nil,UIParent);display:SetFrameStrata("TOOLTIP")
        display:EnableMouse(false);display:SetSize(1,1)
        font=display:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        font:SetPoint("TOP",display,"TOP",0,0);font:SetJustifyH("CENTER")
        font:SetShadowColor(0,0,0,1);font:SetShadowOffset(1,-1)
        if font.SetWordWrap then font:SetWordWrap(false) end
    end
    local _,db=enabled()
    local file,size=safe(source.GetFont,source)
    local chosenSize=math.floor(math.max(11,math.min(20,(tonumber(size) or (kind=="special" and 35 or 20))*.55*db.scale))+.5)
    local color=colors[state.plan.level] or colors.warn
    local prefix=source==anchor and "" or (state.plan.name..": ")
    -- Color code includes the full alpha+RGB; no icon or texture markup.
    local line="|cffe4e9f1"..prefix..state.plan.effect.."|r  ·  |c"..color..state.plan.action.."|r"
    file=type(file)=="string" and file or "Fonts\\FRIZQT__.TTF"
    local style=file..":"..chosenSize
    local maxWidth=math.max(200,(safe(UIParent.GetWidth,UIParent) or 1000)*.88)
    -- Only update glyphs/anchors when contents or layout changed; the
    -- active-only pulse simply follows the DBM warning's fade otherwise.
    if line~=lastLine or style~=lastStyle or maxWidth~=lastWidth then
        font:SetFont(file,chosenSize,"OUTLINE");font:SetText(line)
        local measured=safe(font.GetStringWidth,font)
        if type(measured)=="number" and measured>maxWidth then
            font:SetFont(file,math.max(10,math.floor(chosenSize*maxWidth/measured)),"OUTLINE")
        end
        lastLine,lastStyle,lastWidth=line,style,maxWidth
    end
    if anchor~=lastAnchor then
        display:ClearAllPoints();display:SetPoint("TOP",anchor,"BOTTOM",0,-3);lastAnchor=anchor
    end
    display:SetAlpha(math.max(0,math.min(1,tonumber(safe(source.GetAlpha,source)) or 1)))
    display:Show()
end
local function hide()
    if display then display:Hide() end
    if pulse then pulse:SetScript("OnUpdate",nil) end
end
local function checkState(kind)
    local st=states[kind]
    if not st then return end
    if now()>=st.expires then states[kind]=nil;return end
    local source,anchor=getMatch(kind=="special",st.fingerprint)
    if not source or not anchor then states[kind]=nil;return end
    local opts=DBM and DBM.Options or {}
    if (kind=="special" and opts.DontShowSpecialWarningText) or (kind=="general" and opts.DontShowBossAnnounces) then
        states[kind]=nil;return
    end
    return st,source,anchor
end
local elapsed=0
local function update()
    local on,db=enabled()
    if not on then states={};hide();return end
    if not db.special then states.special=nil end
    if not db.general then states.general=nil end
    local st,f,a=checkState("special")
    if st then showText("special",st,f,a)
    else
        st,f,a=checkState("general")
        if st then showText("general",st,f,a) else hide();return end
    end
end
local function startPulse()
    if not pulse then pulse=CreateFrame("Frame") end
    elapsed=0
    pulse:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+(dt or 0);if elapsed>=.08 then elapsed=0;update() end
    end)
end
local function clear()
    states={};preview=false;hide()
end
local function OnAnnounce(_,message,icon,kind,id,mod,isSpecial)
    local on,db=enabled()
    if not on or not D[tostring(mod or "")] then return end
    local band=isSpecial and "special" or "general"
    states[band]=nil
    local o=DBM and DBM.Options or {}
    if isSpecial and (not db.special or o.DontShowSpecialWarningText) or not isSpecial and (not db.general or o.DontShowBossAnnounces) then update();return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then update();return end
    local p=plan(mod,id,kind,message,isSpecial,playerRole(mod),difficulty(),db.damage)
    if not p then update();return end
    local name=tonumber(id) and safe(GetSpellInfo,tonumber(id)) or p.name
    local f=getMatch(isSpecial,message,name)
    if not f then update();return end -- no visible DBM warning: no extra alert
    states[band]={plan=p,fingerprint=clean(safe(f.GetText,f)),expires=now()+duration(isSpecial)}
    update();startPulse()
end
H.OnAnnounce=OnAnnounce
H.GetDisplay=function() return display,font end
H.GetState=function() return states end
H.Update=update
local function register()
    if registered then return true end
    if type(DBM)~="table" or type(DBM.RegisterCallback)~="function" then return false end
    if not _G.DBMWarning1 or not _G.DBMSpecialWarning1 then return false end
    local ok=pcall(DBM.RegisterCallback,DBM,"DBM_Announce",OnAnnounce)
    if not ok then return false end
    registered=true
    for _,event in ipairs({"DBM_Kill","DBM_Wipe","DBM_Pull"}) do
        pcall(DBM.RegisterCallback,DBM,event,clear)
    end
    return true
end
local examples={{"Lanathel",71340,"you","Pact of the Darkfallen"},
 {"Lanathel",71266,"you","Swarming Shadows"},{"LichKing",72762,"moveaway","Defile"},
 {"Sindragosa",70128,"stack","Mystic Buffet (5)"},{"LichKing",69409,"defensive","Soul Reaper"}}
local example=0
local function demo()
    local on=enabled()
    if not on then printMsg("Enable hints with /gdh on first.");return end
    local a,b=safe(InCombatLockdown),safe(UnitAffectingCombat,"player")
    if a==true or a==1 or b==true or b==1 then printMsg("Preview only outside combat.");return end
    if not registered or not DBM or type(DBM.AddSpecialWarning)~="function" then printMsg("Compatible DBM-Warmane warning API unavailable.");return end
    example=example%#examples+1;local e=examples[example]
    -- Native DBM display preview only, never sound, flash or raid chat.
    DBM:AddSpecialWarning(e[4])
    OnAnnounce("DBM_Announce",e[4],nil,e[3],e[2],e[1],true)
    preview=true
end
local event=CreateFrame("Frame")
event:RegisterEvent("ADDON_LOADED");event:RegisterEvent("PLAYER_LOGIN")
event:RegisterEvent("PLAYER_ENTERING_WORLD");event:RegisterEvent("PLAYER_DEAD")
event:SetScript("OnEvent",function(_,e,name)
    if e=="ADDON_LOADED" and name==addon then enabled();register()
    elseif e=="PLAYER_LOGIN" then register()
    elseif e=="PLAYER_ENTERING_WORLD" then clear();register()
    elseif e=="PLAYER_DEAD" then clear() end
end)
SLASH_GOKOXDBMHINTS1="/gdh";SLASH_GOKOXDBMHINTS2="/gokoxdbmhints"
SlashCmdList=SlashCmdList or {}
SlashCmdList.GOKOXDBMHINTS=function(msg)
    local _,db=enabled();msg=tostring(msg or ""):lower():gsub("^%s+",""):gsub("%s+$","")
    if msg=="on" then db.enabled=true;register();printMsg("On")
    elseif msg=="off" then db.enabled=false;clear();printMsg("Off")
    elseif msg=="test" or msg=="preview" then demo()
    elseif msg=="damage on" or msg=="damage off" then db.damage=msg=="damage on";printMsg("Damage estimates: "..(db.damage and "On" or "Off"))
    elseif msg=="general on" or msg=="general off" then db.general=msg=="general on";update();printMsg("General warnings: "..(db.general and "On" or "Off"))
    elseif msg=="special on" or msg=="special off" then db.special=msg=="special on";update();printMsg("Special warnings: "..(db.special and "On" or "Off"))
    elseif msg=="larger" or msg=="smaller" then db.scale=math.max(.7,math.min(1.4,db.scale+(msg=="larger" and .1 or -.1)));update();printMsg("Hint size: "..math.floor(db.scale*100+.5).."%")
    elseif msg=="status" then printMsg((db.enabled and "On" or "Off").." | DBM callback: "..(registered and "connected" or "not available"))
    else printMsg("/gdh test | on | off | status | damage on/off | general on/off | special on/off | larger | smaller") end
end
