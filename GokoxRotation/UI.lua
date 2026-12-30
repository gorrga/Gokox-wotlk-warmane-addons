-- GokoxRotation: adjustable 3–5 passive spell icons and a smaller offensive cooldown row.
local R=GokoxRotation
local F,icons,small={}, {}, {}
local dividers={}
local events=CreateFrame("Frame")
local panel,grip,settings,ToggleSettings,Wake,nextGlow
local temporaryPreview=false
local preview=false
local lastUpdate,nextPoll,dirtyAt=0,0,nil
local layouting=false
local currentContext
local rolling,ghost,lastQueue,pendingCast
local ROLL_TIME=.120
local GLOW_SPREAD=1.15
local COOLDOWN_GAP_SCALE=1.10
local POLL_INTERVAL=.24
local DIRTY_INTERVAL=.030
local ROLL_POLL=.025
local function QueueCount() return R.InitDB().queueSize end
local function QueueWidth(size,count) return 10+size*count+4*(count-1) end
local function SizeFromWidth(w)
    local count=QueueCount()
    return math.max(28,math.min(76,math.floor((w-10-4*(count-1))/count+.5)))
end
local function Clock() return GetTime and GetTime() or 0 end
local backdrop={bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1,insets={left=1,right=1,top=1,bottom=1}}
local function Paint(frame,r,g,b,a,er,eg,eb,ea)
    frame:SetBackdrop(backdrop)
    frame:SetBackdropColor(r,g,b,a)
    frame:SetBackdropBorderColor(er,eg,eb,ea or 1)
end
local GOLD={1,.82,.35};local SLATE={.43,.47,.54};local GREEN={.3,.88,.48}
local SILVER={.92,.94,.97};local TIMER={.29,1,.24}
local BEVEL="Interface\\AddOns\\GokoxRotation\\Media\\IconBevel"
local function TintBorder(b,color,alpha)
    b.border:SetVertexColor(color[1],color[2],color[3],alpha or 1)
end
local function Saturation(b,value)
    if b.texture.SetDesaturated then pcall(b.texture.SetDesaturated,b.texture,value) end
end
local function AnchorGlow(size)
    if not nextGlow or not icons[1] then return end
    local margin=math.max(5,math.floor(size*.187+.5))*GLOW_SPREAD
    nextGlow:ClearAllPoints()
    nextGlow:SetPoint("TOPLEFT",icons[1],"TOPLEFT",-margin,margin)
    nextGlow:SetPoint("BOTTOMRIGHT",icons[1],"BOTTOMRIGHT",margin,-margin)
end
local function UpdateGlow(info)
    if not nextGlow then return end
    if not info then nextGlow:Hide();return end
    -- Single static halo, beneath every spell icon. It follows the new
    -- first icon during a roll and can never highlight a stale ghost.
    nextGlow:SetAlpha((info.delay or 0)>0 and .70 or 1)
    nextGlow:Show()
end
-- Subtle lower-strip halo; keep it behind the icon and timer, and
-- never illuminate a merely ready or cooling-down item.
local function AnchorSmallGlow(b,size)
    if not b.activeGlow then return end
    local margin=math.max(2,math.min(7,math.floor(size*.187+.5)))*GLOW_SPREAD
    b.activeGlow:ClearAllPoints()
    b.activeGlow:SetPoint("TOPLEFT",b,"TOPLEFT",-margin,margin)
    b.activeGlow:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",margin,-margin)
end
local function SmallGlow(b,isActive)
    if not b.activeGlow then return end
    if isActive then b.activeGlow:Show() else b.activeGlow:Hide() end
end
local function CounterSize(b,size)
    local font=b.count.GetFont and b.count:GetFont()
    local fontSize=math.max(9,math.floor(size*(b.big and .40 or .48)+.5))
    if b.count.SetFont then pcall(b.count.SetFont,b.count,font or "Fonts\\FRIZQT__.TTF",fontSize,"OUTLINE") end
    if b.badge and b.badge.SetFont then
        pcall(b.badge.SetFont,b.badge,font or "Fonts\\FRIZQT__.TTF",math.max(8,math.floor(size*.31+.5)),"OUTLINE")
    end
end
local WHITE={.93,.94,.96};local MUTED={.58,.63,.7}
local function Color(fs,c) fs:SetTextColor(c[1],c[2],c[3]) end
local function timeText(n)
    n=math.ceil(math.max(0,tonumber(n) or 0))
    if n>=60 then return string.format("%d:%02d",math.floor(n/60),math.ceil(n)%60) end
    return tostring(math.ceil(n))
end
local function Print(s)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff00ccffGokox|r Rotation: "..s) end
end
local function CombatLocked()
    if InCombatLockdown then local flag=InCombatLockdown();if flag==true or flag==1 then return true end end
    if UnitAffectingCombat then
        local flag=UnitAffectingCombat("player")
        return flag==true or flag==1
    end
    return R.InCombat()
end
local function MovementLocked() return R.InitDB().locked or CombatLocked() end
local function UpdateMovementState()
    local locked=MovementLocked()
    if panel then panel:SetMovable(not locked);panel:SetResizable(not locked) end
    if grip then if locked then grip:Hide() else grip:Show() end end
    if settings and settings.updateLock then settings.updateLock() end
end
local function SavePos()
    if not panel then return end
    local x,y=panel:GetCenter()
    local cx,cy=UIParent:GetCenter()
    if x and cx then local d=R.InitDB();d.x=x-cx;d.y=y-cy end
end
local function DragStart()
    if not MovementLocked() then F.moving=true;panel:StartMoving() end
end
local function DragStop()
    if F.moving then F.moving=false;panel:StopMovingOrSizing();SavePos() end
end
local function CancelMotion()
    if not panel then return end
    if F.moving or F.resizing then
        F.moving=false;F.resizing=false
        panel:StopMovingOrSizing();SavePos()
    end
    UpdateMovementState()
end
local function Tooltip(self)
    if not GameTooltip or not self.info or not self.info.id then return end
    local d=self.info
    GameTooltip:SetOwner(self,"ANCHOR_TOP")
    if d.group=="equipment" and d.slot and GameTooltip.SetInventoryItem then
        local ok=pcall(GameTooltip.SetInventoryItem,GameTooltip,"player",d.slot)
        if not ok then GameTooltip:SetText(d.source or R.Name(d.id) or "Equipment") end
    elseif GameTooltip.SetSpellByID then
        local ok=pcall(GameTooltip.SetSpellByID,GameTooltip,d.id)
        if not ok then GameTooltip:SetText(R.Name(d.id) or ("Spell "..d.id)) end
    elseif GameTooltip.SetHyperlink then
        local ok=pcall(GameTooltip.SetHyperlink,GameTooltip,"spell:"..d.id)
        if not ok then GameTooltip:SetText(R.Name(d.id) or ("Spell "..d.id)) end
    else GameTooltip:SetText(R.Name(d.id) or ("Spell "..d.id)) end
    if d.source and d.source~="" then GameTooltip:AddLine(d.source,.88,.74,.40,true) end
    if d.reason and d.reason~="" then GameTooltip:AddLine(d.reason, .8,.85,.92,true) end
    if d.modeLine then GameTooltip:AddLine(d.modeLine,.66,.71,.78,true) end
    if d.forecast then GameTooltip:AddLine("Forecast — changes with actual procs, resources and successful casts.",.66,.71,.78,true) end
    if d.status then GameTooltip:AddLine(d.status,.8,.85,.92,true) end
    if not MovementLocked() then GameTooltip:AddLine("Drag to move · resize using the lower-right grip",.60,.68,.76,true)
    elseif CombatLocked() then GameTooltip:AddLine("Position and size locked in combat",.60,.68,.76,true) end
    GameTooltip:AddLine("Right-click for size and transparency.",.60,.68,.76,true)
    GameTooltip:Show()
end
local function Icon(parent,big)
    local b=CreateFrame("Frame",nil,parent)
    b:EnableMouse(true);b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart",DragStart);b:SetScript("OnDragStop",DragStop)
    b:SetScript("OnEnter",Tooltip);b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    b:SetScript("OnMouseUp",function(_,button) if button=="RightButton" and ToggleSettings then ToggleSettings() end end)
    b.big=big
    if not big then
        local glow=b:CreateTexture(nil,"BACKGROUND")
        glow:SetTexture("Interface\\AddOns\\GokoxRotation\\Media\\NextGlow")
        glow:SetBlendMode("ADD");glow:SetAlpha(.55);glow:Hide()
        b.activeGlow=glow
    end
    local texture=b:CreateTexture(nil,"ARTWORK")
    texture:SetPoint("TOPLEFT",1.5,-1.5);texture:SetPoint("BOTTOMRIGHT",-1.5,1.5)
    texture:SetTexCoord(.07,.93,.07,.93)
    texture:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    b.texture=texture
    local border=b:CreateTexture(nil,"OVERLAY")
    border:SetAllPoints(b);border:SetTexture(BEVEL);border:SetTexCoord(0,1,0,1)
    b.border=border;TintBorder(b,SILVER)
    local level=tonumber((b:GetFrameLevel())) or 0
    if big then
        local sweep=CreateFrame("Cooldown",nil,b,"CooldownFrameTemplate")
        sweep:SetAllPoints(texture);sweep.noCooldownCount=true
        if sweep.SetHideCountdownNumbers then pcall(sweep.SetHideCountdownNumbers,sweep,true) end
        sweep:SetFrameLevel(level+1)
        if sweep.SetDrawEdge then pcall(sweep.SetDrawEdge,sweep,false) end
        sweep:Hide();b.sweep=sweep
    end
    local labelLayer=CreateFrame("Frame",nil,b);labelLayer:SetAllPoints(b)
    labelLayer:SetFrameLevel(level+3)
    local count=labelLayer:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    count:SetPoint("CENTER",0,0);count:SetText("");count:SetShadowColor(0,0,0,1);count:SetShadowOffset(1,-1)
    b.count=count
    if not big then
        local badge=labelLayer:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        badge:SetPoint("TOPRIGHT",-2,-1);badge:SetText("");badge:SetShadowColor(0,0,0,1)
        badge:SetShadowOffset(1,-1);Color(badge,GOLD);b.badge=badge
    end
    CounterSize(b,R.InitDB().size)
    if big then
        local key=labelLayer:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        key:SetPoint("TOPLEFT",3,-3);key:SetText("");key:SetShadowColor(0,0,0,1)
        key:SetShadowOffset(1,-1);Color(key,WHITE);b.key=key
    end
    b:Hide()
    return b
end
local function ApplyIcon(b,info,current)
    b.info=info
    Saturation(b,false)
    if not info then
        b.texture:SetTexture("Interface\\Buttons\\WHITE8X8");b.texture:SetVertexColor(.08,.10,.13,.55)
        b.count:SetText("");TintBorder(b,SLATE,.45)
        b:Show();return
    end
    b.texture:SetTexture(R.Icon(info.id))
    local color=current and GOLD or SILVER
    local alpha=current and (info.delay>0 and .80 or 1) or .96
    b.texture:SetVertexColor(1,1,1,alpha)
    TintBorder(b,color,current and 1 or .90)
    b.count:SetText(info.delay>0 and (info.delay<1 and "<1" or timeText(info.delay)) or "")
    Color(b.count,TIMER)
    b:Show()
end
local function Helpers(b,c,info,current)
    if not b.key then return end
    local enabled=R.FeatureDB().showKeys
    if c and info then
        local remain=c:CD(info.id)
        if remain>.15 then
            b.count:SetText(timeText(remain));Color(b.count,TIMER)
            if remain>2 then Saturation(b,true);b.texture:SetVertexColor(1,1,1,.82) end
        end
    end
    local label=enabled and info and R.GetKeybind and R.GetKeybind(info.id) or nil
    b.key:SetText(label or "")
    local start,duration
    if enabled and current and c and info and b.sweep then
        local id=info.id
        local meta=c.spec and c.spec.sim and c.spec.sim[id]
        local remain=c:CD(id)
        local gcd=meta and meta.gcd==0 and 0 or c.gcd or 0
        local castRemain=c.castingRemaining or 0
        if castRemain>math.max(gcd,remain)+.05 and c.castingStart and c.castingEnd then
            start,duration=c.castingStart,c.castingEnd-c.castingStart
        elseif remain>gcd+.05 and c.cdStarts and c.cdStarts[id] then
            start,duration=c.cdStarts[id],c.cdLengths[id]
        elseif gcd>.05 then
            start,duration=c.gcdStart,c.gcdLength
        end
    end
    if not b.sweep then return end
    if start and duration and duration>0 and start+duration>(c and c.now or Clock()) then
        if b.sweepStart~=start or b.sweepDuration~=duration then
            if b.sweep.SetCooldown then pcall(b.sweep.SetCooldown,b.sweep,start,duration)
            elseif CooldownFrame_SetTimer then pcall(CooldownFrame_SetTimer,b.sweep,start,duration,1) end
            b.sweepStart,b.sweepDuration=start,duration
        end
        b.sweep:Show()
    else b.sweep:Hide();b.sweepStart=nil;b.sweepDuration=nil end
end
local function GearIcon(b,d)
    local status,txt,color,alpha,grey
    local active=d.active or 0
    if active>0 then
        color=GOLD;alpha=1
        txt=d.stackMode and tostring(d.stacks or 1) or active<math.huge and timeText(active) or ""
        status=(d.target and "Target stacks" or "Active")..(d.stackMode and (": "..(d.stacks or 1).." stacks") or "")
        if active<math.huge then status=status.." | Remaining: "..timeText(active).."s" end
        if not d.stackMode and (d.stacks or 0)>1 then status=status.." | "..d.stacks.." stacks" end
        if d.group=="equipment" and (d.cooldown or 0)>.15 then status=status..(d.estimated and " | Estimated ICD: " or " | Cooldown: ")..timeText(d.cooldown) end
    elseif (d.cooldown or 0)>.15 then
        color=SILVER;txt=timeText(d.cooldown);status=(d.estimated and "Estimated internal cooldown: " or "Cooldown: ")..txt;alpha=.55;grey=true
    elseif d.passive then
        color=SLATE;txt=d.standby and d.stackMode and "0" or "";alpha=.60;grey=true
        status=d.noProc and "No tracked timed effect" or d.knownICD and "Estimated internal cooldown elapsed; waiting for random proc" or "Waiting for proc"
    elseif d.available then
        color=GREEN;txt="";status="Ready";alpha=1
    else
        color=SLATE;txt="?";status="Cooldown unavailable or item disabled";alpha=.5;grey=true
    end
    if (d.weaponCopies or 0)>1 then status=status.." | "..d.weaponCopies.." equipped weapons" end
    if (d.activeCopies or 0)>1 then
        status=status.." | "..d.activeCopies.." active copies (timer: longest remaining)"
    end
    if b.badge then
        local double=d.id==59620 and (d.activeCopies or 0)>1 and active>0
        b.badge:SetText(double and "×"..d.activeCopies or "")
        b.count:ClearAllPoints()
        if double then b.count:SetPoint("BOTTOM",0,2) else b.count:SetPoint("CENTER",0,0) end
    end
    b.info={id=d.id,group=d.group,item=d.item,slot=d.slot,source=d.source,status=status,reason=d.reason,active=active,passive=d.passive,estimated=d.estimated}
    b.texture:SetTexture(d.icon or R.Icon(d.id));b.texture:SetVertexColor(1,1,1,alpha)
    Saturation(b,grey==true);TintBorder(b,color,1)
    SmallGlow(b,active>0)
    b.count:SetText(txt);Color(b.count,active>0 and TIMER or d.estimated and GOLD or d.passive and MUTED or txt=="?" and MUTED or TIMER);b:Show()
end
local function CDIcon(b,c,d)
    if d.group=="equipment" or d.group=="proc" then GearIcon(b,d);return end
    if b.badge then b.badge:SetText("");b.count:ClearAllPoints();b.count:SetPoint("CENTER",0,0) end
    local cooldown=c:CD(d.id)
    local active=0;local estimated=false
    if d.aura then active=c:Buff(d.aura)
    elseif d.activeFor then
        local elapsed=c:Since(d.id)
        if elapsed<d.activeFor then active=d.activeFor-elapsed;estimated=true end
    end
    local color,status,txt,alpha
    if active>0 then
        color=GOLD;txt=active<math.huge and timeText(active) or "";status=(estimated and "Active (estimated from last summon): " or "Active: ")..(txt~="" and txt.."s" or "yes");alpha=1
    elseif cooldown<=.15 then
        local allow,why=true,nil
        if c.smartBurst and R.Burst and R.Burst.ShouldUse then allow,why=R.Burst.ShouldUse(c,d.id) end
        if allow==false then color={.85,.55,.20};txt="H";status="Hold: "..tostring(why or "Waiting for burst window");alpha=.75
        else color=GREEN;txt="";status="Ready";alpha=1 end
    else color=SLATE;txt=timeText(cooldown);status="Cooldown: "..txt;alpha=.55 end
    b.info={id=d.id,group="class",status=status,reason="Offensive cooldown; follow the encounter’s timing."}
    b.texture:SetTexture(R.Icon(d.id));b.texture:SetVertexColor(1,1,1,alpha)
    Saturation(b,cooldown>.15 and active<=0)
    TintBorder(b,cooldown>.15 and active<=0 and SILVER or color,1)
    SmallGlow(b,active>0 and not estimated)
    b.count:SetText(txt);Color(b.count,active>0 and GOLD or txt=="H" and GOLD or TIMER);b:Show()
end
-- The live queue is updated first. These helpers animate only its presentation.
-- Clipping is implemented with legacy texture coordinates and frame widths,
-- rather than newer SetClipsChildren/animation APIs unavailable in some Wrath clients.
local function Slot(b,x,size,left,right)
    local lo,hi=math.max(left,x),math.min(right,x+size)
    local w=hi-lo
    if w<4 then b:Hide();return end
    b:ClearAllPoints();b:SetPoint("TOPLEFT",lo,-5);b:SetSize(w,size)
    local start,finish=(lo-x)/size,(hi-x)/size
    b.texture:SetTexCoord(.07+.86*start,.07+.86*finish,.07,.93)
    b.border:SetTexCoord(start,finish,0,1)
    if w<22 then b.count:Hide() else b.count:Show() end
    if b.key then if w<22 then b.key:Hide() else b.key:Show() end end
    b:Show()
end
local function ResetSlots()
    if not panel then return end
    local size=R.InitDB().size
    local count=QueueCount()
    for i,b in ipairs(icons) do
        if i<=count then
            b:ClearAllPoints();b:SetSize(size,size);b:SetPoint("TOPLEFT",5+(i-1)*(size+4),-5)
            b.texture:SetTexCoord(.07,.93,.07,.93);b.border:SetTexCoord(0,1,0,1);b.count:Show();b:SetAlpha(1);b:Show()
            if b.key then b.key:Show() end
        else b:Hide() end
    end
    if ghost then ghost:Hide() end
end
local function StopRoll()
    if rolling then rolling=nil;ResetSlots() end
end
local function Animate(t)
    if not rolling then return end
    local p=math.max(0,math.min(1,(t-rolling.started)/ROLL_TIME))
    if p>=1 then StopRoll();return end
    -- Smooth ease-out, with the next spell already highlighted in gold.
    local progress=1-(1-p)^2
    local size=R.InitDB().size
    local count=QueueCount()
    local step=size+4;local left,right=5,5+count*size+4*(count-1)
    Slot(ghost,left-step*progress,size,left,right);ghost:SetAlpha((1-progress)^2)
    for i=1,count do
        local b=icons[i]
        local destination=left+(i-1)*step
        Slot(b,destination+step*(1-progress),size,left,right)
        b:SetAlpha(i==count and math.min(1,progress*1.6) or 1)
    end
end
local function SameQueue(a,b)
    if not a or not b then return false end
    for i=1,QueueCount() do
        if (a[i] and a[i].id)~=(b[i] and b[i].id) then return false end
    end
    return true
end
local function CopyQueue(q)
    local out={}
    for i=1,QueueCount() do
        if q[i] then
            local a={};for k,v in pairs(q[i]) do a[k]=v end
            out[i]=a
        end
    end
    return out
end
local function BeginRoll(old,new,t)
    StopRoll()
    if not ghost then
        ghost=Icon(panel,false)
        ghost:EnableMouse(false)
    end
    -- Removed spell is dim, never still highlighted as the next action.
    ghost.big=true;CounterSize(ghost,R.InitDB().size)
    ApplyIcon(ghost,old[1],false);ghost.info=nil
    rolling={started=t,to=CopyQueue(new)}
    Animate(t)
end
local function OnSuccessfulCast(name)
    if rolling then StopRoll() end
    local first=lastQueue and lastQueue[1]
    if first and R.Name(first.id)==name then
        pendingCast={from=CopyQueue(lastQueue),at=Clock()}
    else pendingCast=nil end
end
local function Layout(n,groups)
    if not panel or layouting then return end
    layouting=true
    local d=R.InitDB();local size=d.size;local gap=4;local pad=5
    local stripGap=gap*COOLDOWN_GAP_SCALE;local groupGap=7*COOLDOWN_GAP_SCALE
    local count=d.queueSize;local w=QueueWidth(size,count)
    local topChanged=F.layoutSize~=size or F.queueCount~=count
    if topChanged then StopRoll();pendingCast=nil end
    groups=groups or F.layoutGroups or {}
    local sub=math.floor(size*.55+.5)
    local x,row,previous=pad,1,nil
    local positions,lines={},{}
    for i=1,n do
        local group=groups[i] or "class"
        local split=previous and previous~=group
        local proposed=x+(split and groupGap or 0)
        if proposed+sub>w-pad+.1 and x>pad then
            row=row+1;x=pad;split=false
        elseif split then
            lines[#lines+1]={x=x+(groupGap-5)*.5,row=row};x=proposed
        end
        positions[i]={x=x,row=row};x=x+sub+stripGap;previous=group
    end
    local h=pad*2+size+(n>0 and row*(sub+stripGap) or 0)
    -- The five large icons never move when transient procs come/go. Keep the
    -- panel top-left fixed when the lower strip wraps to a different height.
    local left,top
    if not topChanged and not F.resizing and F.layoutHeight~=h then
        left=panel:GetLeft();top=panel:GetTop()
    end
    panel:SetMinResize(QueueWidth(28,count),42);panel:SetMaxResize(QueueWidth(76,count)+8,math.max(155,h))
    panel:SetSize(w,h)
    if type(left)=="number" and type(top)=="number" then
        panel:ClearAllPoints();panel:SetPoint("TOPLEFT",UIParent,"BOTTOMLEFT",left,top)
    end
    if topChanged then
        for i,b in ipairs(icons) do
            if i<=count then
                b:ClearAllPoints();b:SetSize(size,size);b:SetPoint("TOPLEFT",pad+(i-1)*(size+gap),-pad)
                b.texture:SetTexCoord(.07,.93,.07,.93);b.border:SetTexCoord(0,1,0,1)
                b:SetAlpha(1);b.count:Show();if b.key then b.key:Show() end
                CounterSize(b,size);b:Show()
            else b.info=nil;b:Hide() end
        end
        AnchorGlow(size)
    end
    for i=1,n do
        if not small[i] then small[i]=Icon(panel,false) end
        local b=small[i];local pos=positions[i]
        b:ClearAllPoints();b:SetSize(sub,sub);b:SetPoint("TOPLEFT",pos.x,-(pad+size+stripGap+(pos.row-1)*(sub+stripGap)));CounterSize(b,sub);AnchorSmallGlow(b,sub)
    end
    for i=n+1,#small do small[i].info=nil;SmallGlow(small[i],false);small[i]:Hide() end
    for i,line in ipairs(lines) do
        if not dividers[i] then
            dividers[i]=panel:CreateTexture(nil,"BACKGROUND");dividers[i]:SetTexture(.36,.40,.46,.9)
        end
        local v=dividers[i];v:ClearAllPoints();v:SetPoint("TOPLEFT",line.x,-(pad+size+stripGap+(line.row-1)*(sub+stripGap)+2));v:SetSize(1,sub-4);v:Show()
    end
    for i=#lines+1,#dividers do dividers[i]:Hide() end
    UpdateMovementState()
    F.layoutCount=n;F.queueCount=count;F.layoutSize=size;F.layoutHeight=h
    F.layoutGroups=groups;F.layoutSignature=table.concat(groups,",")
    layouting=false
end
local function Create()
    if panel then return end
    panel=CreateFrame("Frame","GokoxRotationFrame",UIParent)
    panel:SetFrameStrata("MEDIUM");panel:SetToplevel(true);panel:SetMovable(true);panel:SetResizable(true)
    panel:SetClampedToScreen(true);panel:EnableMouse(true);panel:RegisterForDrag("LeftButton")
    panel:SetMinResize(QueueWidth(28,QueueCount()),42);panel:SetMaxResize(QueueWidth(76,QueueCount())+8,155)
    Paint(panel,.015,.020,.029,.54,.18,.21,.25,.32)
    panel:SetScript("OnDragStart",DragStart);panel:SetScript("OnDragStop",DragStop)
    panel:SetScript("OnMouseUp",function(_,button) if button=="RightButton" and ToggleSettings then ToggleSettings() end end)
    for i=1,5 do icons[i]=Icon(panel,true) end
    nextGlow=panel:CreateTexture(nil,"BACKGROUND")
    nextGlow:SetTexture("Interface\\AddOns\\GokoxRotation\\Media\\NextGlow")
    nextGlow:SetBlendMode("ADD")
    nextGlow:Hide()
    AnchorGlow(R.InitDB().size)
    grip=CreateFrame("Button",nil,panel);grip:SetSize(12,12);grip:SetPoint("BOTTOMRIGHT",-1,1);grip:EnableMouse(true)
    local t=grip:CreateTexture(nil,"OVERLAY");t:SetAllPoints();t:SetTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:RegisterForDrag("LeftButton")
    grip:SetScript("OnDragStart",function() if not MovementLocked() then StopRoll();pendingCast=nil;panel:StartSizing("BOTTOMRIGHT");F.resizing=true end end)
    grip:SetScript("OnDragStop",function()
        if F.resizing then
            panel:StopMovingOrSizing();F.resizing=false
            if not MovementLocked() then
                local w=panel:GetWidth();R.InitDB().size=SizeFromWidth(w)
                SavePos()
            end
            Layout(F.layoutCount or 0)
        end
    end)
    panel:SetScript("OnSizeChanged",function(_,w)
        if F.resizing and not layouting and not MovementLocked() then
            R.InitDB().size=SizeFromWidth(w)
            Layout(F.layoutCount or 0)
        end
    end)
    local d=R.InitDB()
    panel:ClearAllPoints();panel:SetPoint("CENTER",UIParent,"CENTER",tonumber(d.x) or 0,tonumber(d.y) or -135)
    Layout(0);panel:SetAlpha(d.opacity);panel:Hide()
end
local function StopTick()
    StopRoll();pendingCast=nil;lastQueue=nil;dirtyAt=nil;nextPoll=0
    if nextGlow then nextGlow:Hide() end
    for _,b in ipairs(small) do SmallGlow(b,false) end
    CancelMotion()
    if panel then panel:SetScript("OnUpdate",nil);panel:Hide() end
    if settings then settings:Hide() end
end

local function SetOpacity(percent)
    local d=R.InitDB()
    local v=math.max(20,math.min(100,tonumber(percent) or d.opacity*100))
    d.opacity=math.floor(v+.5)/100
    if panel then panel:SetAlpha(d.opacity) end
    if settings and settings.opacityValue then settings.opacityValue:SetText(string.format("%d%%",math.floor(d.opacity*100+.5))) end
    return d.opacity
end

local function SetSizeValue(value)
    local d=R.InitDB()
    local requested=math.floor(math.max(28,math.min(76,tonumber(value) or d.size))+.5)
    if MovementLocked() and requested~=d.size then
        if settings and settings.sizeSlider and not F.revertingSize then
            F.revertingSize=true;settings.sizeSlider:SetValue(d.size);F.revertingSize=false
        end
        return d.size
    end
    if requested~=d.size then d.size=requested;if panel then Layout(F.layoutCount or 0) end end
    if settings and settings.sizeValue then settings.sizeValue:SetText(tostring(d.size)) end
    return d.size
end

local function CloseSettings()
    if settings then settings:Hide() end
    if temporaryPreview then
        temporaryPreview=false; preview=false
        if Wake then Wake() end
    end
end

local function CreateSettings()
    if settings then return end
    settings=CreateFrame("Frame","GokoxRotationSettings",UIParent)
    settings:SetFrameStrata("DIALOG");settings:SetClampedToScreen(true);settings:EnableMouse(true)
    settings:SetSize(218,365);settings:SetPoint("TOPLEFT",panel,"BOTTOMLEFT",0,-4)
    Paint(settings,.025,.032,.045,.96,.31,.35,.43,1)
    local title=settings:CreateFontString(nil,"OVERLAY","GameFontNormalSmall");title:SetPoint("TOPLEFT",9,-8);title:SetText("Rotation display");Color(title,GOLD)
    local status=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    status:SetPoint("TOPLEFT",10,-24);status:SetWidth(196);status:SetJustifyH("LEFT")
    local function UpdateStatus()
        status:SetText(R.StatusText())
        Color(status,R.ActiveSpec() and GREEN or R.ModuleError() and {1,.42,.35} or MUTED)
    end
    settings.updateStatus=UpdateStatus;settings.status=status;UpdateStatus()
    local close=CreateFrame("Button",nil,settings);close:SetSize(20,20);close:SetPoint("TOPRIGHT",-3,-3)
    local cross=close:CreateFontString(nil,"OVERLAY","GameFontNormalSmall");cross:SetPoint("CENTER");cross:SetText("x")
    close:SetScript("OnClick",CloseSettings)
    local function Slider(label,y,lo,hi,initial,change)
        local name=settings:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
        name:SetPoint("TOPLEFT",10,y);name:SetText(label);Color(name,WHITE)
        local num=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");num:SetPoint("TOPRIGHT",-10,y);Color(num,GOLD)
        local bar=CreateFrame("Slider",nil,settings);bar:SetOrientation("HORIZONTAL")
        bar:SetPoint("TOPLEFT",10,y-17);bar:SetPoint("TOPRIGHT",-10,y-17);bar:SetHeight(13)
        Paint(bar,.07,.085,.11,.96,.26,.30,.38,1)
        bar:SetMinMaxValues(lo,hi);bar:SetValueStep(1)
        local thumb=bar:CreateTexture(nil,"ARTWORK");thumb:SetTexture(GOLD[1],GOLD[2],GOLD[3],1);thumb:SetSize(9,15)
        bar:SetThumbTexture(thumb);bar:SetValue(initial)
        bar:SetScript("OnValueChanged",function(_,v) change(v) end)
        return bar,num
    end
    local d=R.InitDB()
    settings.opacitySlider,settings.opacityValue=Slider("Opacity",-46,20,100,d.opacity*100,SetOpacity)
    settings.sizeSlider,settings.sizeValue=Slider("Icon size",-82,28,76,d.size,SetSizeValue)
    local featureButtons={}
    local function RefreshFeatureLabels()
        local d=R.FeatureDB()
        local mode=({auto="Auto",single="Off / Single Target",aoe="Forced AoE"})[d.aoeMode]
        featureButtons[1].label:SetText("AoE mode: "..mode)
        featureButtons[2].label:SetText("Smart burst: "..(d.smartBurst and "On" or "Off"))
        featureButtons[3].label:SetText("Keybinds + GCD: "..(d.showKeys and "On" or "Off"))
        featureButtons[4].label:SetText("DPS Coach: "..(d.coach and "On" or "Off"))
        local vis=R.InitDB().visibility
        featureButtons[5].label:SetText("Visibility: "..({always="Always",combat="Combat only",target="Hostile target"})[vis])
        featureButtons[6].label:SetText("Spell queue: "..QueueCount().." icons")
        featureButtons[7].label:SetText("Equipment CDs: "..(d.equipmentCDs and "On" or "Off"))
        featureButtons[8].label:SetText("Gear procs: "..(d.activeProcs and "On" or "Off"))
        Color(featureButtons[1].label,d.aoeMode=="single" and MUTED or GREEN)
        Color(featureButtons[2].label,d.smartBurst and GREEN or MUTED)
        Color(featureButtons[3].label,d.showKeys and GREEN or MUTED)
        Color(featureButtons[4].label,d.coach and GREEN or MUTED)
        Color(featureButtons[5].label,GREEN)
        Color(featureButtons[6].label,MovementLocked() and MUTED or GREEN)
        Color(featureButtons[7].label,d.equipmentCDs and GREEN or MUTED)
        Color(featureButtons[8].label,d.activeProcs and GREEN or MUTED)
    end
    local function FeatureButton(i,action)
        local button=CreateFrame("Button",nil,settings)
        button:SetSize(196,20);button:SetPoint("TOPLEFT",11,-(121+(i-1)*23))
        Paint(button,.09,.11,.15,.95,.26,.30,.38,1)
        button.label=button:CreateFontString(nil,"OVERLAY","GameFontNormalSmall");button.label:SetPoint("CENTER")
        button:SetScript("OnClick",function() action(R.FeatureDB());RefreshFeatureLabels();if Wake then Wake() end end)
        featureButtons[i]=button
    end
    FeatureButton(1,function(d)
        d.aoeMode=({auto="single",single="aoe",aoe="auto"})[d.aoeMode]
        if R.Area and R.Area.Reset then R.Area.Reset() end
    end)
    FeatureButton(2,function(d) d.smartBurst=not d.smartBurst;if R.Burst and R.Burst.Reset then R.Burst.Reset() end end)
    FeatureButton(3,function(d) d.showKeys=not d.showKeys;if d.showKeys and R.RefreshBindings then R.RefreshBindings() end end)
    FeatureButton(4,function(d) d.coach=not d.coach;if R.Coach then R.Coach.SetEnabled() end end)
    FeatureButton(5,function()
        local db=R.InitDB()
        db.visibility=({target="always",always="combat",combat="target"})[db.visibility]
        db.combatOnly=db.visibility=="combat"
    end)
    FeatureButton(6,function()
        local d=R.InitDB()
        if MovementLocked() then return end
        d.queueSize=d.queueSize==5 and 3 or d.queueSize+1
        if panel then Layout(F.layoutCount or 0) end
    end)
    FeatureButton(7,function(d) d.equipmentCDs=not d.equipmentCDs end)
    FeatureButton(8,function(d) d.activeProcs=not d.activeProcs end)
    local gearStatus=settings:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    gearStatus:SetPoint("TOPLEFT",11,-306);gearStatus:SetWidth(196);gearStatus:SetJustifyH("LEFT")
    gearStatus:SetTextColor(.63,.70,.78)
    settings.gearStatus=gearStatus
    settings.updateFeatures=RefreshFeatureLabels
    settings.featureButtons=featureButtons
    RefreshFeatureLabels()
    local lock=CreateFrame("Button",nil,settings);lock:SetSize(196,20);lock:SetPoint("BOTTOM",0,6)
    Paint(lock,.09,.11,.15,.95,.26,.30,.38,1)
    local lockText=lock:CreateFontString(nil,"OVERLAY","GameFontNormalSmall");lockText:SetPoint("CENTER")
    local function updateLock()
        local combat=CombatLocked()
        lockText:SetText(combat and "Position locked in combat" or R.InitDB().locked and "Unlock position and size" or "Lock position and size")
        if combat then lock:Disable() else lock:Enable() end
        if MovementLocked() then
            settings.sizeSlider:Disable();featureButtons[6]:Disable();Color(featureButtons[6].label,MUTED)
        else
            settings.sizeSlider:Enable();featureButtons[6]:Enable();Color(featureButtons[6].label,GREEN)
        end
    end
    lock:SetScript("OnClick",function()
        if CombatLocked() then return end
        local db=R.InitDB();db.locked=not db.locked
        Layout(F.layoutCount or 0);updateLock()
    end)
    settings.updateLock=updateLock;settings.lockButton=lock;settings:Hide()
end

ToggleSettings=function()
    if settings and settings:IsShown() then CloseSettings();return end
    if not preview and (not R.InitDB().enabled or not R.ActiveSpec() or not R.TargetValid() or (R.InitDB().combatOnly and not R.InCombat())) then
        temporaryPreview=true;preview=true
    end
    if Wake then Wake() end
    Create();CreateSettings()
    local d=R.InitDB()
    settings.opacitySlider:SetValue(d.opacity*100);SetOpacity(d.opacity*100)
    settings.sizeSlider:SetValue(d.size);SetSizeValue(d.size)
    settings.updateLock();settings.updateFeatures();settings.updateStatus();settings:ClearAllPoints();settings:SetPoint("TOPLEFT",panel,"BOTTOMLEFT",0,-4);settings:Show()
end
local function ShouldDisplay()
    local d=R.InitDB()
    if preview then return true end
    if not d.enabled then return false end
    if not R.ActiveSpec() then return false end
    if d.visibility=="always" then return true end
    if d.visibility=="combat" then return R.InCombat() end
    return R.TargetValid()
end
local function Refresh()
    if not ShouldDisplay() then StopTick();return end
    Create()
    if F.resizing then return end
    local data=R.ActiveSpec()
    local c=R.MakeContext(data);currentContext=c
    if R.Coach and c then R.Coach.Sample(c) end
    local live=data and R.InitDB().enabled and R.TargetValid()
    local queue=live and c and R.BuildQueue(c) or {}
    if preview and not live and data then
        local examples={FURY={23881,1680,47475,47450,57755},RET={53385,35395,53408,48819,48801},
            FROST={49909,49921,51425,55268,50842},UNHOLY={45477,45462,55090,45902,47541},
            BALANCE={770,48463,48461,48465,53201},FIRE={55360,42833,42891,42859,55342}}
        for i,id in ipairs(examples[data.key] or {}) do
            if i<=QueueCount() then queue[i]={id=id,delay=0,forecast=i>1,reason="Preview only; target an enemy to start."} end
        end
    end
    if settings and settings.updateStatus then settings.updateStatus() end
    if c and queue[1] then
        queue[1].modeLine=c.aoeMode=="single" and "Single target (locked)"
            or c.aoeMode=="aoe" and "AoE (forced)"
            or ("Auto: "..(c.aoe and "AoE" or "Single target").." / "..tostring(c.enemyCount).." recent enemy contacts")
    end
    local cds,groups={},{}
    if c then
        for _,d in ipairs(R.GetCooldownStrip(data)) do
            if c:Known(d.id) then cds[#cds+1]=d;groups[#groups+1]="class" end
        end
        if R.Gear then
            local db=R.FeatureDB();local items,procs=R.Gear.Collect(c,db.equipmentCDs,db.activeProcs)
            for _,d in ipairs(items) do cds[#cds+1]=d;groups[#groups+1]="equipment" end
            for _,d in ipairs(procs) do cds[#cds+1]=d;groups[#groups+1]="proc" end
            if settings and settings.gearStatus then settings.gearStatus:SetText(R.Gear.Status()) end
        end
    end
    local signature=table.concat(groups,",")
    if F.layoutCount~=#cds or F.queueCount~=QueueCount() or F.layoutSignature~=signature then Layout(#cds,groups) end
    local t=Clock()
    -- A proc, miss, target/aura change or any reordered prediction always
    -- supersedes an animation immediately. Never wait for the animation to end.
    if rolling and not SameQueue(rolling.to,queue) then StopRoll() end
    local old
    if pendingCast then
        local from=pendingCast.from
        if t-pendingCast.at>.30 then pendingCast=nil
        elseif not queue[1] or (from[1] and queue[1].id~=from[1].id) then
            if queue[1] and from[2] and queue[1].id==from[2].id
                and live then old=from end
            pendingCast=nil
        end
    end
    for i=1,QueueCount() do ApplyIcon(icons[i],queue[i],i==1);Helpers(icons[i],c,queue[i],i==1) end
    for i=QueueCount()+1,#icons do icons[i].info=nil;icons[i]:Hide() end
    UpdateGlow(queue[1])
    if old then BeginRoll(old,queue,t)
    elseif rolling then Animate(t) end
    lastQueue=CopyQueue(queue)
    for i,d in ipairs(cds) do CDIcon(small[i],c,d) end
    if not panel:IsShown() then panel:Show() end
    lastUpdate=Clock();dirtyAt=nil
    local idle=not live and not R.InCombat()
    nextPoll=lastUpdate+(idle and .70 or POLL_INTERVAL)
    if c and not idle then
        -- Bring the next refresh up to the observed end of a cast, GCD or
        -- cooldown. Network lead is bounded; no readiness is invented.
        local lead=c.queueLead or .08
        local function deadline(n)
            if n and n>.015 then nextPoll=math.min(nextPoll,lastUpdate+math.max(.025,n-lead)) end
        end
        deadline(c.gcd);deadline(c.castingRemaining)
        if queue[1] then deadline(c:CD(queue[1].id)) end
    end
end
local function MarkDirty()
    if not panel or not panel:IsShown() then return end
    local t=Clock()
    dirtyAt=dirtyAt or math.max(t,lastUpdate+DIRTY_INTERVAL)
end
local function Tick(_,dt)
    local t=Clock()
    if (dirtyAt and t>=dirtyAt) or t>=nextPoll or (rolling and t-lastUpdate>=ROLL_POLL) then Refresh() end
    if rolling then Animate(t) end
end
Wake=function()
    if not ShouldDisplay() then StopTick();return end
    Create();panel:SetScript("OnUpdate",Tick);Refresh()
end
function R.RefreshUI() Wake() end
-- Unsupported classes/specs leave only the small talent detection bootstrap
-- registered; no combat log, cooldown, rune, spellbook or aura processing.
local liveEvents={"GLYPH_ADDED","GLYPH_REMOVED","GLYPH_UPDATED",
    "PLAYER_REGEN_DISABLED","PLAYER_TARGET_CHANGED","PLAYER_DEAD","PLAYER_ALIVE","PLAYER_UNGHOST",
    "PLAYER_EQUIPMENT_CHANGED","UNIT_INVENTORY_CHANGED","GET_ITEM_INFO_RECEIVED","BAG_UPDATE_COOLDOWN","UNIT_SPELLCAST_SUCCEEDED","COMBAT_LOG_EVENT_UNFILTERED",
    "SPELL_UPDATE_COOLDOWN","RUNE_POWER_UPDATE","RUNE_TYPE_UPDATE","UNIT_AURA",
    "UNIT_MANA","UNIT_RAGE","UNIT_RUNIC_POWER","UNIT_ENERGY","UNIT_POWER","UNIT_HEALTH","UNIT_MAXHEALTH",
    "UNIT_SPELLCAST_START","UNIT_SPELLCAST_STOP","UNIT_SPELLCAST_FAILED","UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_DELAYED","UNIT_SPELLCAST_CHANNEL_START","UNIT_SPELLCAST_CHANNEL_UPDATE","UNIT_SPELLCAST_CHANNEL_STOP",
    "PLAYER_STARTED_MOVING","PLAYER_STOPPED_MOVING",
    "UPDATE_BINDINGS","ACTIONBAR_SLOT_CHANGED","ACTIONBAR_PAGE_CHANGED","UPDATE_BONUS_ACTIONBAR","UPDATE_MACROS",
    "UPDATE_SHAPESHIFT_FORM","UNIT_ENTERED_VEHICLE","UNIT_EXITED_VEHICLE","ADDON_LOADED"}
local liveRegistered=false
local lastModuleError
local enteredWorld=false
local retryUntil,nextRetry
local function SetLiveEvents(on)
    if on==liveRegistered then return end
    liveRegistered=on
    for _,e in ipairs(liveEvents) do
        if on then pcall(events.RegisterEvent,events,e)
        else pcall(events.UnregisterEvent,events,e) end
    end
end
local function DetectSpec()
    local old=R.ActiveSpec()
    R.InitDB();R.FeatureDB();R.RefreshSpec()
    if old~=R.ActiveSpec() and R.Coach then R.Coach.Reset() end
    if R.ActiveSpec() and R.FeatureDB().showKeys and R.RefreshBindings then R.RefreshBindings() end
    SetLiveEvents(R.ActiveSpec()~=nil)
    local err=R.ModuleError()
    if err and err~=lastModuleError then
        Print("Rotation module unavailable: "..err..". Install and enable all seven GokoxRotation folders.")
    end
    lastModuleError=err
    if R.Minimap and R.Minimap.Update then R.Minimap.Update() end
    if settings and settings.updateStatus then settings.updateStatus() end
end
local function MaybeSetup()
    local cfg=R.FeatureDB()
    if not enteredWorld or cfg.setupSeen or CombatLocked() then return end
    if not R.ActiveSpec() and not R.Detection().route then return end
    cfg.setupSeen=true
    if not settings or not settings:IsShown() then ToggleSettings() end
end
local function BeginDetectionRetry()
    local d=R.Detection()
    if R.ActiveSpec() or not d.classSupported or R.ModuleError() then
        retryUntil=nil;events:SetScript("OnUpdate",nil);return
    end
    retryUntil=Clock()+7;nextRetry=Clock()+.35
    events:SetScript("OnUpdate",function()
        local t=Clock()
        if not retryUntil or t>=retryUntil then
            retryUntil=nil;events:SetScript("OnUpdate",nil);return
        end
        if not CombatLocked() and t>=nextRetry then
            nextRetry=t+.40;DetectSpec();Wake();MaybeSetup()
            if R.ActiveSpec() or R.ModuleError() then retryUntil=nil;events:SetScript("OnUpdate",nil) end
        end
    end)
end
local function OnEvent(_,event,...)
    local a={...}
    if event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD" or event=="PLAYER_TALENT_UPDATE"
        or event=="CHARACTER_POINTS_CHANGED" or event=="ACTIVE_TALENT_GROUP_CHANGED" then
        StopRoll();pendingCast=nil;lastQueue=nil
        if R.Area and R.Area.Reset then R.Area.Reset() end
        if R.Burst and R.Burst.Reset then R.Burst.Reset() end
        if event=="PLAYER_ENTERING_WORLD" then enteredWorld=true;if R.Gear then R.Gear.Invalidate() end end
        DetectSpec();Wake();MaybeSetup()
        if event=="PLAYER_LOGIN" or event=="PLAYER_ENTERING_WORLD" or event=="ACTIVE_TALENT_GROUP_CHANGED" then
            BeginDetectionRetry()
        end
    elseif event=="SPELLS_CHANGED" or event=="LEARNED_SPELL_IN_TAB" then
        if not R.ActiveSpec() then
            if R.Detection().classSupported then DetectSpec();Wake();MaybeSetup() end
        else
            R.RefreshKnown();if R.FeatureDB().showKeys and R.RefreshBindings then R.RefreshBindings() end;Wake()
        end
    elseif event=="GLYPH_ADDED" or event=="GLYPH_REMOVED" or event=="GLYPH_UPDATED" then
        R.RefreshGlyphs();Wake()
    elseif event=="UPDATE_BINDINGS" or event=="ACTIONBAR_SLOT_CHANGED" or event=="ACTIONBAR_PAGE_CHANGED"
        or event=="UPDATE_BONUS_ACTIONBAR" or event=="UPDATE_MACROS" or event=="UPDATE_SHAPESHIFT_FORM"
        or (event=="UNIT_ENTERED_VEHICLE" and a[1]=="player") or (event=="UNIT_EXITED_VEHICLE" and a[1]=="player")
        or (event=="ADDON_LOADED" and (a[1]=="Bartender4" or a[1]=="Dominos")) then
        if R.FeatureDB().showKeys and R.RefreshBindings then R.RefreshBindings();Wake() end
    elseif event=="PLAYER_REGEN_DISABLED" then
        if R.Area and R.Area.Reset then R.Area.Reset() end
        if R.Burst and R.Burst.Reset then R.Burst.Reset() end
        R.BeginCombat();if R.Coach then R.Coach.Begin() end;CancelMotion();if R.Minimap then R.Minimap.Update() end;Wake()
    elseif event=="PLAYER_REGEN_ENABLED" then
        if R.Coach then R.Coach.End() end
        R.EndCombat()
        if R.Area and R.Area.Reset then R.Area.Reset() end
        if R.Burst and R.Burst.Reset then R.Burst.Reset() end
        if R.PendingModule() or (not R.ActiveSpec() and R.Detection().classSupported) then DetectSpec() end
        UpdateMovementState()
        if R.Minimap then R.Minimap.Update() end
        if R.ActiveSpec() or preview then Wake() end
        MaybeSetup()
    elseif event=="PLAYER_EQUIPMENT_CHANGED" then R.RefreshEquipment();if R.Gear then R.Gear.Invalidate() end;Wake()
    elseif event=="UNIT_INVENTORY_CHANGED" and a[1]=="player" then if R.Gear then R.Gear.Invalidate() end;MarkDirty()
    elseif event=="GET_ITEM_INFO_RECEIVED" then if R.Gear then R.Gear.Invalidate() end;MarkDirty()
    elseif event=="BAG_UPDATE_COOLDOWN" then MarkDirty()
    elseif event=="PLAYER_TARGET_CHANGED" or event=="PLAYER_DEAD" or event=="PLAYER_ALIVE" or event=="PLAYER_UNGHOST" then
        StopRoll();pendingCast=nil;lastQueue=nil
        if event~="PLAYER_TARGET_CHANGED" then
            if R.Area and R.Area.Reset then R.Area.Reset() end
            if R.Burst and R.Burst.Reset then R.Burst.Reset() end
        end
        Wake()
    elseif event=="UNIT_SPELLCAST_START" or event=="UNIT_SPELLCAST_CHANNEL_START" then
        if a[1]=="player" then
            -- For casters a verified cast start advances the visual queue.
            -- Do not count it as a successful cast; interruption corrects it.
            local spec=R.ActiveSpec()
            if spec and (spec.class=="DRUID" or spec.class=="MAGE") then
                local n=type(a[2])=="string" and a[2] or R.Name(tonumber(a[5]) or tonumber(a[2]))
                if n then OnSuccessfulCast(n) end
                Wake()
            else MarkDirty() end
        end
    elseif event=="UNIT_SPELLCAST_FAILED" or event=="UNIT_SPELLCAST_INTERRUPTED" then
        if a[1]=="player" then StopRoll();pendingCast=nil;Wake() end
    elseif event=="UNIT_SPELLCAST_STOP" or event=="UNIT_SPELLCAST_DELAYED"
        or event=="UNIT_SPELLCAST_CHANNEL_UPDATE" or event=="UNIT_SPELLCAST_CHANNEL_STOP" then
        if a[1]=="player" then MarkDirty() end
    elseif event=="SPELL_UPDATE_COOLDOWN" then
        -- A true reset during a rolling animation preempts the animation now.
        if (rolling or pendingCast) and panel and panel:IsShown() then Refresh() else MarkDirty() end
    elseif event=="RUNE_POWER_UPDATE" or event=="RUNE_TYPE_UPDATE" or event=="PLAYER_STARTED_MOVING" or event=="PLAYER_STOPPED_MOVING"
        or ((event=="UNIT_AURA" or event=="UNIT_MANA" or event=="UNIT_RAGE" or event=="UNIT_RUNIC_POWER" or event=="UNIT_ENERGY"
          or event=="UNIT_POWER" or event=="UNIT_HEALTH" or event=="UNIT_MAXHEALTH") and (a[1]=="player" or a[1]=="target")) then
        MarkDirty()
    elseif event=="UNIT_SPELLCAST_SUCCEEDED" and a[1]=="player" then
        local id=tonumber(a[5]) or tonumber(a[2]);local n=type(a[2])=="string" and a[2] or nil
        if R.RecordCast(id,n) then OnSuccessfulCast(n or R.Name(id));Wake() end
    elseif event=="COMBAT_LOG_EVENT_UNFILTERED" then
        if R.Coach then R.Coach.Observe(...) end
        local changed=R.Area and R.Area.Observe and R.FeatureDB().aoeMode~="single" and R.Area.Observe(...)
        if changed then MarkDirty() end
        local guid=UnitGUID and UnitGUID("player")
        if guid and a[2]=="SPELL_CAST_SUCCESS" then
            if a[3]==guid then if R.RecordCast(tonumber(a[9]),a[10]) then OnSuccessfulCast(a[10] or R.Name(tonumber(a[9])));Wake() end
            elseif a[4]==guid then if R.RecordCast(tonumber(a[12]),a[13]) then OnSuccessfulCast(a[13] or R.Name(tonumber(a[12])));Wake() end end
        end
    end
end
-- These low-frequency events are sufficient to detect spec changes and
-- retry any module that was deferred by combat lockdown.
for _,e in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","PLAYER_TALENT_UPDATE",
    "CHARACTER_POINTS_CHANGED","ACTIVE_TALENT_GROUP_CHANGED","PLAYER_REGEN_ENABLED","SPELLS_CHANGED","LEARNED_SPELL_IN_TAB"}) do
    pcall(events.RegisterEvent,events,e)
end
events:SetScript("OnEvent",OnEvent)
SLASH_GOKOXROTATION1="/grot"
SLASH_GOKOXROTATION2="/gokoxrotation"
SlashCmdList.GOKOXROTATION=function(msg)
    msg=string.lower(tostring(msg or "")):match("^%s*(.-)%s*$")
    local d=R.InitDB()
    if msg=="lock" or msg=="unlock" then
        if CombatLocked() then Print("Position and size are locked during combat.");return end
        d.locked=msg=="lock";if panel then Layout(F.layoutCount or 0) end;Print(d.locked and "Locked." or "Unlocked.")
    elseif msg=="reset" then
        if CombatLocked() then Print("Cannot reset position during combat.");return end
        d.locked=false;d.x=0;d.y=-135;d.size=46;d.opacity=1;Create();panel:ClearAllPoints();panel:SetPoint("CENTER",UIParent,"CENTER",d.x,d.y);Layout(F.layoutCount or 0);SetOpacity(100);Wake()
    elseif msg=="preview" then temporaryPreview=false;preview=not preview;DetectSpec();Wake();Print(preview and "Preview on." or "Preview off.")
    elseif msg=="options" or msg=="opacity" or msg=="transparency" then DetectSpec();ToggleSettings()
    elseif msg:match("^opacity%s+[%d%.]+$") then local v=tonumber(msg:match("^opacity%s+([%d%.]+)$"));SetOpacity(v);if settings and settings:IsShown() then settings.opacitySlider:SetValue(d.opacity*100) end;Print("Opacity: "..math.floor(d.opacity*100+.5).."%")
    elseif msg=="aoe" or msg:match("^aoe%s+") then
        local f=R.FeatureDB();local arg=msg:match("^aoe%s+(%S+)$")
        if arg=="off" then arg="single" elseif arg=="on" then arg="auto" end
        if arg=="auto" or arg=="single" or arg=="aoe" then f.aoeMode=arg
        elseif not arg then f.aoeMode=({auto="single",single="aoe",aoe="auto"})[f.aoeMode]
        else Print("/grot aoe auto | single | aoe");return end
        if R.Area and R.Area.Reset then R.Area.Reset() end
        if settings and settings.updateFeatures then settings.updateFeatures() end
        Wake();Print("AoE mode: "..f.aoeMode)
    elseif msg=="burst" or msg=="keys" or msg=="coach" or msg=="equipment" or msg=="procs" or msg:match("^burst%s+") or msg:match("^keys%s+") or msg:match("^coach%s+") or msg:match("^equipment%s+") or msg:match("^procs%s+") then
        local feature,arg=msg:match("^(%S+)%s*(%S*)$")
        local f=R.FeatureDB();local key=({burst="smartBurst",coach="coach",keys="showKeys",equipment="equipmentCDs",procs="activeProcs"})[feature]
        if arg=="on" then f[key]=true elseif arg=="off" then f[key]=false
        elseif arg=="" then f[key]=not f[key] else Print("/grot "..feature.." on | off");return end
        if key=="showKeys" and f[key] and R.RefreshBindings then R.RefreshBindings() end
        if key=="smartBurst" and R.Burst and R.Burst.Reset then R.Burst.Reset() end
        if key=="coach" and R.Coach then R.Coach.SetEnabled() end
        if settings and settings.updateFeatures then settings.updateFeatures() end
        Wake();Print(feature..": "..(f[key] and "On" or "Off"))
    elseif msg=="queue" or msg:match("^queue%s+") then
        if MovementLocked() then Print("Unlock position and size, and leave combat to change queue length.");return end
        local n=tonumber(msg:match("^queue%s+(%d+)$"))
        if msg=="queue" then n=d.queueSize==5 and 3 or d.queueSize+1 end
        if not n or n<3 or n>5 then Print("/grot queue 3 | 4 | 5");return end
        d.queueSize=n
        if panel then Layout(F.layoutCount or 0) end
        if settings and settings.updateFeatures then settings.updateFeatures() end
        Wake();Print("Spell queue: "..n.." icons")
    elseif msg=="visibility" or msg:match("^visibility%s+") or msg=="combat" then
        local mode=msg:match("^visibility%s+(%S+)$")
        if msg=="combat" then mode=d.visibility=="combat" and "always" or "combat" end
        if not mode then mode=({target="always",always="combat",combat="target"})[d.visibility] end
        if mode~="always" and mode~="combat" and mode~="target" then Print("/grot visibility always | combat | target");return end
        d.visibility=mode;d.combatOnly=mode=="combat"
        if settings and settings.updateFeatures then settings.updateFeatures() end
        Wake();Print("Visibility: "..({always="Always",combat="Combat only",target="Hostile target"})[mode])
    elseif msg=="show" then d.enabled=true;DetectSpec();Wake();if not R.ActiveSpec() then Print(R.DebugStatus()) end
    elseif msg=="hide" then d.enabled=false;preview=false;temporaryPreview=false;StopTick()
    elseif msg=="minimap" then
        d.minimapHidden=not d.minimapHidden
        if R.Minimap then R.Minimap.Update() end
        Print(d.minimapHidden and "Minimap icon hidden. /grot minimap to restore." or "Minimap icon shown.")
    elseif msg=="gear" then
        if R.Gear then
            for _,line in ipairs(R.Gear.Diagnostics(R.MakeContext())) do Print(line) end
            Wake()
        else Print("Gear module not loaded; replace all seven addon folders.") end
    elseif msg=="report" then if not R.Coach or not R.Coach.ShowLast() then Print("No boss report saved yet.") end
    elseif msg=="status" then DetectSpec();Wake();Print(R.DebugStatus())
    elseif msg=="help" then Print("/grot minimap | status | options | queue 3/4/5 | visibility always/combat/target | coach on/off | equipment on/off | procs on/off | gear | report | aoe auto/single/aoe | burst on/off | keys on/off | opacity | show | hide | preview | lock | unlock | reset | combat")
    else d.enabled=not d.enabled;if not d.enabled then preview=false end;Wake();Print(d.enabled and "Enabled." or "Disabled.") end
end
-- Tests may inspect the passive frame state; no action execution is exposed.
R.UI={Refresh=Refresh,Wake=Wake,IsRolling=function() return rolling~=nil end,GetGhost=function() return ghost end,GetPanel=function() return panel end,GetContext=function() return currentContext end,
    GetIcons=function() return icons,small end,GetDividers=function() return dividers end,GetSettings=function() return settings end,GetGrip=function() return grip end,GetGlow=function() return nextGlow end,MovementLocked=MovementLocked,PreviewActive=function() return preview and not temporaryPreview end}
