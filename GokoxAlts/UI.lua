local A=GokoxAlts
local SOLID="Interface\\Buttons\\WHITE8X8"
local W,H=870,540
local GOLD={0.88,0.72,0.35}
local WHITE={0.91,0.93,0.95}
local MUTED={0.52,0.57,0.64}
local GREEN={0.31,0.82,0.55}
local AMBER={1,0.68,0.30}
local BG={0.045,0.055,0.08}
local PANEL={0.07,0.085,0.115}
local EDGE={0.24,0.28,0.35}
local TAB={0.11,0.13,0.17}
local BLUE={0.17,0.71,0.92}
local window, selected, mode=nil,nil,"overview"
local allInventory=false
local charOffset,detailOffset=0,0
local query=""
local charRows,detailRows={},{}

local function Flat(frame,c,b)
    frame:SetBackdrop({bgFile=SOLID,edgeFile=SOLID,edgeSize=1})
    frame:SetBackdropColor(c[1],c[2],c[3],0.98)
    frame:SetBackdropBorderColor(b[1],b[2],b[3],1)
end
local function Label(parent,size,bold)
    local fs=parent:CreateFontString(nil,"OVERLAY",bold and "GameFontNormal" or "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT"); fs:SetTextColor(WHITE[1],WHITE[2],WHITE[3])
    return fs
end
local function Color(fs,c) fs:SetTextColor(c[1],c[2],c[3]) end
local function At(fs,x,y,w)
    fs:SetPoint("TOPLEFT",x,y); if w then fs:SetWidth(w) end
end
local function Button(parent,x,y,w,label,callback)
    local b=CreateFrame("Button",nil,parent)
    b:SetSize(w,24); b:SetPoint("TOPLEFT",x,y)
    Flat(b,TAB,EDGE)
    b.text=Label(b,12,true); b.text:SetPoint("CENTER");b.text:SetText(label)
    Color(b.text,WHITE)
    b:SetScript("OnClick",callback)
    b:SetScript("OnEnter",function() Flat(b,{0.16,0.20,0.23},BLUE) end)
    b:SetScript("OnLeave",function() Flat(b,TAB,EDGE) end)
    return b
end
local function Panel(parent,x,y,w,h)
    local p=CreateFrame("Frame",nil,parent);p:SetSize(w,h);p:SetPoint("TOPLEFT",x,y)
    Flat(p,PANEL,EDGE)
    p:EnableMouseWheel(true)
    return p
end
local function Strip(parent,x,y,w)
    local row=CreateFrame("Button",nil,parent);row:SetSize(w,23);row:SetPoint("TOPLEFT",x,y)
    Flat(row,{0.095,0.11,0.145},{0.095,0.11,0.145})
    return row
end

local function ClassColor(c)
    local t=RAID_CLASS_COLORS and RAID_CLASS_COLORS[c.class]
    if t then return {t.r,t.g,t.b} end
    return WHITE
end
local function NumChar()
    local db=A.InitDB()
    local n,total,known=0,0,0
    for _,c in pairs(db.characters) do
        n=n+1
        if type(c.gold)=="number" then total=total+c.gold;known=known+1 end
    end
    return n,total,known
end

local function SelectKey(key)
    selected=key;detailOffset=0
    A.Refresh()
end
local function OverviewRows(c)
    local rows={}
    local function Add(title,value,color)
        rows[#rows+1]={left=title,right=value,color=color}
    end
    Add("GOLD",A.Gold(c.gold),GOLD)
    Add("Last seen",A.Age(c.lastSeen),MUTED)
    Add("RAID LOCKOUTS",A.Age(c.raidsAt),GOLD)
    local raids=A.ActiveRaids(c)
    if not c.raidsAt then Add("Not yet checked","Visit this character",MUTED)
    elseif #raids==0 then Add("No recorded active lockouts","",MUTED)
    else
        for _,r in ipairs(raids) do Add(A.RaidLabel(r),(r.extended and "Extended · " or "")..A.Remaining(r.expires),AMBER) end
    end
    Add("CURRENCIES",A.Age(c.currenciesAt),GOLD)
    if not c.currenciesAt then Add("Not recorded","Open Currency tab",MUTED)
    else
        if c.currencyPartial then Add("Collapsed categories may hide currencies","",MUTED) end
        if #(c.currencies or {})==0 then Add("No visible currencies recorded","",MUTED) end
        for _,r in ipairs(c.currencies or {}) do Add(r.name,tostring(r.count),WHITE) end
    end
    Add("PROFESSIONS",A.Age(c.professionsAt),GOLD)
    if not c.professionsAt then Add("Not recorded","Open Skills",MUTED)
    else
        if c.professionPartial then Add("Some skill categories were collapsed","",MUTED) end
        if #(c.professions or {})==0 then Add("No visible professions recorded","",MUTED) end
        for _,r in ipairs(c.professions or {}) do Add(r.name,tostring(r.rank)..(r.max and (" / "..r.max) or ""),WHITE) end
    end
    return rows
end
local function InventoryRows()
    local items=A.InventoryRows(selected,query,allInventory)
    local rows={}
    for _,r in ipairs(items) do
        local name=r.item.name or ""
        if allInventory then name=name.."  ·  "..r.character end
        rows[#rows+1]={left=name,
            right=(r.bags==nil and "?" or tostring(r.bags)).." / "..(r.bank==nil and "?" or tostring(r.bank)),
            color=WHITE,item=r.item,
            tip="Bags: "..A.Age(r.bagsAt).."  |  Bank: "..A.Age(r.bankAt)}
    end
    return rows
end

function A.Refresh()
    if not window or not window:IsShown() then return end
    local db=A.InitDB()
    local keys=A.Characters()
    if not db.characters[selected] then selected=keys[1] end
    local n,total,known=NumChar()
    window.summary:SetText(tostring(n).." characters   ·   "..A.Gold(known>0 and total or nil)..(known<n and " known" or " total saved"))
    charOffset=math.max(0,math.min(charOffset,math.max(0,#keys-#charRows)))
    for i,row in ipairs(charRows) do
        local key=keys[i+charOffset];row.key=key
        if key then
            local c=db.characters[key]
            local name=c.name or key
            if c.realm ~= (GetRealmName and GetRealmName()) then name=name.." *" end
            row.name:SetText(name);Color(row.name,ClassColor(c))
            row.gold:SetText(A.Gold(c.gold));Color(row.gold,GOLD)
            row.locks:SetText(c.raidsAt and tostring(#A.ActiveRaids(c)) or "?")
            Color(row.locks, c.raidsAt and AMBER or MUTED)
            Flat(row,key==selected and {0.11,0.20,0.21} or {0.085,0.10,0.14},key==selected and BLUE or {0.12,0.14,0.18})
            row:Show()
        else row:Hide() end
    end
    window.charPage:SetText(#keys==0 and "Log in to record your character" or string.format("%d–%d / %d  ·  scroll",charOffset+1,math.min(#keys,charOffset+#charRows),#keys))
    local c=selected and db.characters[selected]
    if not c then
        window.name:SetText("No characters recorded")
        window.meta:SetText("Visit a character to take its first snapshot.")
        for _,r in ipairs(detailRows) do r:Hide() end
        window.detailPage:SetText("")
        return
    end
    window.name:SetText(c.name or "Character");Color(window.name,ClassColor(c))
    window.meta:SetText((c.level and ("Level "..c.level.." ") or "")..(c.className or "").."  ·  "..(c.realm or ""))
    local isInventory=mode=="inventory"
    Color(window.overview.text,isInventory and WHITE or GOLD)
    Color(window.inventory.text,isInventory and GOLD or WHITE)
    if isInventory then
        window.search:Show();window.scope:Show()
        window.scope.text:SetText(allInventory and "All characters" or "Selected toon")
        local note
        if allInventory then note="Search across all toons · hover item for snapshot age"
        else note="Bags: "..A.Age(c.bagsAt).."  ·  Bank: "..A.Age(c.bankAt) end
        window.detailHeader:SetText(note)
        window.detailRight:SetText("Bags / bank")
    else
        window.search:Hide();window.scope:Hide()
        window.detailHeader:SetText("Snapshot details  ·  scroll for more")
        window.detailRight:SetText("")
    end
    local rows=isInventory and InventoryRows() or OverviewRows(c)
    if #rows==0 then
        rows[1]={left=query~="" and "No matching items" or "No inventory snapshot yet",right="",color=MUTED}
    end
    detailOffset=math.max(0,math.min(detailOffset,math.max(0,#rows-#detailRows)))
    for i,r in ipairs(detailRows) do
        local value=rows[i+detailOffset]
        r.value=value
        if value then
            r.left:SetText(value.left or "");Color(r.left,value.color==GOLD and GOLD or WHITE)
            r.right:SetText(value.right or "");Color(r.right,value.color or WHITE)
            r:Show()
        else r:Hide() end
    end
    window.detailPage:SetText(string.format("%d–%d / %d  ·  scroll",detailOffset+1,math.min(#rows,detailOffset+#detailRows),#rows))
end

function A.RefreshIfShown()
    if window and window:IsShown() then A.Refresh() end
end

local function MakeWindow()
    if window then return window end
    local f=CreateFrame("Frame","GokoxAltsFrame",UIParent);window=f
    f:SetSize(W,H);f:SetPoint("CENTER");f:SetFrameStrata("DIALOG");f:SetClampedToScreen(true)
    Flat(f,BG,EDGE);f:EnableMouse(true);f:SetMovable(true);f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",function(self) self:StartMoving() end)
    f:SetScript("OnDragStop",function(self)
        self:StopMovingOrSizing()
        local p,_,rp,x,y=self:GetPoint()
        A.InitDB().position={p,rp,x,y}
    end)
    local pos=A.InitDB().position
    if type(pos)=="table" and pos[1] and pos[2] then f:ClearAllPoints();f:SetPoint(pos[1],UIParent,pos[2],pos[3] or 0,pos[4] or 0) end
    local title=Label(f,16,true);At(title,14,-10,260);title:SetText("|cff00ccffGokox|r Alts  |cff8b93a3v"..A.VERSION.."|r")
    f.summary=Label(f,12,true);f.summary:SetPoint("TOPRIGHT",-48,-12);Color(f.summary,GOLD)
    Button(f,W-38,-8,26,"×",function() f:Hide() end)
    local left=Panel(f,12,-44,340,H-58)
    local right=Panel(f,364,-44,W-376,H-58)
    local charHead=Label(left,12,true);At(charHead,9,-9,162);charHead:SetText("CHARACTER");Color(charHead,GOLD)
    local goldHead=Label(left,12,true);At(goldHead,174,-9,100);goldHead:SetText("GOLD");Color(goldHead,GOLD)
    local lockHead=Label(left,12,true);At(lockHead,285,-9,48);lockHead:SetText("LOCKS");Color(lockHead,GOLD)
    for i=1,17 do
        local row=Strip(left,6,-30-(i-1)*24,328);charRows[#charRows+1]=row
        row.name=Label(row,12);At(row.name,5,-5,160)
        row.gold=Label(row,12);At(row.gold,169,-5,103)
        row.locks=Label(row,12);At(row.locks,280,-5,45)
        row:SetScript("OnClick",function(self) if self.key then SelectKey(self.key) end end)
        row:SetScript("OnEnter",function(self)
            local c=A.InitDB().characters[self.key]
            if c and GameTooltip then
                GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
                GameTooltip:SetText(c.name.." — "..(c.realm or ""))
                GameTooltip:AddLine("Raid check: "..A.Age(c.raidsAt),0.7,0.75,0.8)
                GameTooltip:AddLine("Last seen: "..A.Age(c.lastSeen),0.7,0.75,0.8)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    end
    f.charPage=Label(left,11);f.charPage:SetPoint("BOTTOMLEFT",10,8);Color(f.charPage,MUTED)
    left:SetScript("OnMouseWheel",function(_,delta) charOffset=charOffset-delta; A.Refresh() end)
    f.name=Label(right,14,true);At(f.name,10,-10,445)
    f.meta=Label(right,11);At(f.meta,10,-31,445);Color(f.meta,MUTED)
    f.overview=Button(right,9,-51,105,"Overview",function() mode="overview";detailOffset=0;A.Refresh() end)
    f.inventory=Button(right,120,-51,105,"Inventory",function() mode="inventory";detailOffset=0;A.Refresh() end)
    f.search=CreateFrame("EditBox",nil,right,"InputBoxTemplate");f.search:SetSize(137,22);f.search:SetPoint("TOPLEFT",231,-52)
    f.search:SetAutoFocus(false);f.search:SetMaxLetters(70)
    f.search:SetTextInsets(5,5,0,0)
    f.search:SetScript("OnTextChanged",function(self) query=self:GetText() or "";detailOffset=0;A.Refresh() end)
    f.search:SetScript("OnEnterPressed",function(self) self:ClearFocus() end)
    f.search:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    f.scope=Button(right,374,-51,110,"Selected toon",function() allInventory=not allInventory;detailOffset=0;A.Refresh() end)
    f.detailHeader=Label(right,11);At(f.detailHeader,10,-84,355);Color(f.detailHeader,MUTED)
    f.detailRight=Label(right,11);f.detailRight:SetPoint("TOPRIGHT",-12,-84);Color(f.detailRight,GOLD)
    for i=1,15 do
        local row=Strip(right,6,-105-(i-1)*23,482);detailRows[#detailRows+1]=row
        row.left=Label(row,12);At(row.left,5,-5,325)
        row.right=Label(row,12);row.right:SetPoint("TOPRIGHT",-6,-5);row.right:SetWidth(145);row.right:SetJustifyH("RIGHT")
        row:SetScript("OnEnter",function(self)
            local v=self.value
            if v and v.item and GameTooltip then
                GameTooltip:SetOwner(self,"ANCHOR_LEFT")
                if v.item.link and GameTooltip.SetHyperlink then GameTooltip:SetHyperlink(v.item.link)
                else GameTooltip:SetText(v.item.name or "Item") end
                GameTooltip:AddLine(v.tip or "",0.7,0.75,0.8)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    end
    f.detailPage=Label(right,11);f.detailPage:SetPoint("BOTTOMLEFT",10,8);Color(f.detailPage,MUTED)
    right:SetScript("OnMouseWheel",function(_,delta) detailOffset=detailOffset-delta;A.Refresh() end)
    f:SetScript("OnHide",function() if f.search then f.search:ClearFocus() end end)
    f:Hide()
    if UISpecialFrames then UISpecialFrames[#UISpecialFrames+1]="GokoxAltsFrame" end
    return f
end

function A.Show()
    A.RecordMoney()
    A.RecordInventory(false)
    A.RecordCurrencies()
    A.RecordProfessions()
    if RequestRaidInfo then RequestRaidInfo() end
    local f=MakeWindow();f:Show();A.Refresh()
end

function A.Toggle()
    if window and window:IsShown() then window:Hide() else A.Show() end
end

local minimap
local function PositionIcon()
    if not minimap or not Minimap then return end
    local angle=(tonumber(A.InitDB().minimapAngle) or 215)*math.pi/180
    local radius=(Minimap:GetWidth() or 140)/2+5
    minimap:ClearAllPoints()
    minimap:SetPoint("CENTER",Minimap,"CENTER",math.cos(angle)*radius,math.sin(angle)*radius)
end
local function CursorAngle()
    local x,y=GetCursorPosition()
    local scale=Minimap:GetEffectiveScale()
    if not scale or scale<=0 then return end
    local cx,cy=Minimap:GetCenter()
    if not cx or not cy then return end
    local dx,dy=x/scale-cx,y/scale-cy
    local r
    if math.atan2 then r=math.atan2(dy,dx)
    elseif dx==0 then r=dy>=0 and math.pi/2 or -math.pi/2
    else r=math.atan(dy/dx);if dx<0 then r=r+math.pi end end
    A.InitDB().minimapAngle=(r*180/math.pi)%360;PositionIcon()
end

-- A small interactive SavedInstances-style grid, shown only while hovering.
local lockGrid, lockOffset, raidOffset = nil, 0, 0
local gridHeaders, gridRows = {}, {}
local HideGrid, ShowLockTooltip
local function HideDetail()
    if GameTooltip and lockGrid and lockGrid.detailOwner then GameTooltip:Hide() end
    if lockGrid then lockGrid.detailOwner=nil end
end
HideGrid=function()
    if not lockGrid then return end
    lockGrid:SetScript("OnUpdate",nil);HideDetail();lockGrid:Hide()
end
local function ScheduleHide()
    if not lockGrid or not lockGrid:IsShown() then return end
    local elapsed=0
    lockGrid:SetScript("OnUpdate",function(self,dt)
        elapsed=elapsed+dt
        if elapsed<.24 then return end
        self:SetScript("OnUpdate",nil)
        if (minimap and ((minimap.IsMouseOver and minimap:IsMouseOver()) or (MouseIsOver and MouseIsOver(minimap)))) or ((self.IsMouseOver and self:IsMouseOver()) or (MouseIsOver and MouseIsOver(self))) then return end
        HideGrid()
    end)
end
local function CancelHide()
    if lockGrid then lockGrid:SetScript("OnUpdate",nil) end
end

local function GridDetail(cell)
    CancelHide()
    if not GameTooltip or not cell.details then return end
    lockGrid.detailOwner=cell
    GameTooltip:SetOwner(cell,"ANCHOR_BOTTOM")
    GameTooltip:SetText((cell.c.name or "Character").." · "..cell.row.label,GOLD[1],GOLD[2],GOLD[3])
    for _,d in ipairs(cell.details) do
        local v,c
        if d.status=="locked" then v,c="Saved · resets in "..d.value,{1,.51,.44}
        elseif d.status=="recordedFree" then v,c="No active saved lock*",GREEN
        else v,c="Unknown / stale",MUTED end
        GameTooltip:AddDoubleLine(d.label,v,GOLD[1],GOLD[2],GOLD[3],c[1],c[2],c[3])
    end
    GameTooltip:AddLine("Lockout snapshot: "..A.Age(cell.c.raidsAt),.65,.70,.76)
    GameTooltip:Show()
end

local function MakeGrid()
    if lockGrid then return lockGrid end
    local f=CreateFrame("Frame","GokoxAltsRaidGrid",UIParent)
    lockGrid=f
    f:SetFrameStrata("DIALOG");f:SetClampedToScreen(true);f:EnableMouse(true);f:EnableMouseWheel(true)
    Flat(f,{.025,.031,.045},{.27,.30,.37})
    f.title=Label(f,12,true);f.title:SetPoint("TOPLEFT",9,-7);f.title:SetText("Gokox Alts  ·  Raid lockouts");Color(f.title,GOLD)
    f.legend=Label(f,11);f.legend:SetPoint("BOTTOMLEFT",9,7)
    f.legend:SetText("|cffff827010 / 25|r saved   |cff77808b?|r unknown   blank = no recorded active lock*")
    f.subtitle=Label(f,11);f.subtitle:SetPoint("BOTTOMLEFT",9,22);Color(f.subtitle,MUTED)
    f.subtitle:SetText("*Recent snapshot · hover a cell for resets · click minimap to open")
    f:SetScript("OnEnter",CancelHide)
    f:SetScript("OnLeave",ScheduleHide)
    f:SetScript("OnMouseWheel",function(_,delta)
        if IsShiftKeyDown and IsShiftKeyDown() then raidOffset=raidOffset-delta
        else lockOffset=lockOffset-delta end
        if minimap then ShowLockTooltip(minimap,true) end
    end)
    f:Hide()
    return f
end

ShowLockTooltip=function(self,keepOffset)
    CancelHide();HideDetail()
    if not keepOffset then lockOffset,raidOffset=0,0 end
    local f=MakeGrid()
    local db,keys,now=A.InitDB(),A.Characters(),A.Now()
    local rows=A.RaidMatrixRows(now)
    local left,col,rowH=158,62,16
    -- Fit columns to the actual screen; use the mouse wheel only if a huge
    -- number of alts would otherwise push the hover grid off the screen.
    local sw=math.max(430,UIParent:GetWidth() or 1024)
    local sh=math.max(300,UIParent:GetHeight() or 768)
    local maxCols=math.max(1,math.floor((sw-left-34)/col))
    local maxRows=math.max(6,math.floor((sh-100)/rowH))
    lockOffset=math.max(0,math.min(lockOffset,math.max(0,#keys-maxCols)))
    raidOffset=math.max(0,math.min(raidOffset,math.max(0,#rows-maxRows)))
    local n=math.min(#keys,maxCols)
    local count=math.min(#rows,maxRows)
    f:SetSize(math.max(430,left+n*col+12),72+(count+1)*rowH)
    f:ClearAllPoints();f:SetPoint("TOPRIGHT",self,"TOPLEFT",-4,0)
    local dup={}
    for _,key in ipairs(keys) do local name=db.characters[key].name or key;dup[name]=(dup[name] or 0)+1 end
    for j=1,n do
        local header=gridHeaders[j]
        if not header then
            header=Label(f,11,true);header:SetJustifyH("CENTER")
            gridHeaders[j]=header
        end
        local c=db.characters[keys[lockOffset+j]]
        local name=c.name or keys[lockOffset+j]
        if dup[name] and dup[name]>1 then name=name.."*" end
        header:ClearAllPoints();header:SetPoint("TOPLEFT",left+(j-1)*col,-29);header:SetWidth(col-2)
        header:SetText(name);Color(header,ClassColor(c));header:Show()
    end
    for j=n+1,#gridHeaders do gridHeaders[j]:Hide() end
    for i=1,count do
        local row=gridRows[i]
        if not row then
            local bg=f:CreateTexture(nil,"BACKGROUND")
            local label=Label(f,11)
            row={label=label,bg=bg,cells={}}
            gridRows[i]=row
        end
        local data=rows[raidOffset+i]
        local y=-47-(i-1)*rowH
        row.bg:ClearAllPoints();row.bg:SetPoint("TOPLEFT",7,y+2)
        row.bg:SetSize(math.max(416,left+n*col-2),rowH)
        local shade=i%2==0 and .058 or .041
        row.bg:SetTexture(shade,shade+.009,shade+.02,.98);row.bg:Show()
        row.label:ClearAllPoints();row.label:SetPoint("TOPLEFT",9,y);row.label:SetWidth(left-11)
        row.label:SetText(data.label);Color(row.label,GOLD);row.label:Show()
        for j=1,n do
            local cell=row.cells[j]
            if not cell then
                cell=CreateFrame("Button",nil,f)
                cell.text=Label(cell,11,true);cell.text:SetPoint("CENTER");cell.text:SetJustifyH("CENTER")
                cell:SetScript("OnEnter",GridDetail)
                cell:SetScript("OnLeave",function() HideDetail();ScheduleHide() end)
                row.cells[j]=cell
            end
            local c=db.characters[keys[lockOffset+j]]
            cell.c,cell.row=c,data
            local display,details=A.RaidMatrixCell(c,data,now)
            cell.details=details
            cell:SetSize(col-2,rowH);cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT",left+(j-1)*col,y+2)
            cell.text:SetText(display);cell:Show()
        end
        for j=n+1,#row.cells do row.cells[j]:Hide() end
    end
    for i=count+1,#gridRows do
        local r=gridRows[i];r.label:Hide();r.bg:Hide()
        for _,cell in ipairs(r.cells) do cell:Hide() end
    end
    local subtitle="*Recent snapshot · hover cell for reset · click minimap to open"
    if n<#keys then subtitle="Alts "..(lockOffset+1).."–"..(lockOffset+n).." / "..#keys.." · scroll for more columns" end
    if count<#rows then subtitle=subtitle.." · Shift-scroll for raids" end
    if #keys==0 then subtitle="Log in to each toon to record its lockout snapshot" end
    f.subtitle:SetText(subtitle)
    f:Show()
end

function A.CreateMinimap()
    if minimap or not Minimap then return minimap end
    local b=CreateFrame("Button","GokoxAltsMinimapButton",Minimap)
    minimap=b
    b:SetSize(31,31);b:SetFrameStrata("MEDIUM");b:SetFrameLevel(8)
    local icon=b:CreateTexture(nil,"BACKGROUND");icon:SetSize(20,20);icon:SetPoint("CENTER")
    icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01");icon:SetTexCoord(.08,.92,.08,.92)
    local border=b:CreateTexture(nil,"OVERLAY");border:SetSize(54,54);border:SetPoint("TOPLEFT",b,"TOPLEFT",0,0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b:RegisterForClicks("LeftButtonUp");b:RegisterForDrag("RightButton")
    b:SetScript("OnClick",function() HideGrid();A.Toggle() end)
    b:SetScript("OnEnter",ShowLockTooltip)
    b:SetScript("OnLeave",ScheduleHide)
    b:SetScript("OnHide",HideGrid)
    b:SetScript("OnDragStart",function(self) HideGrid();self:SetScript("OnUpdate",CursorAngle) end)
    b:SetScript("OnDragStop",function(self) self:SetScript("OnUpdate",nil) end)
    PositionIcon()
    if A.InitDB().minimapHidden then b:Hide() else b:Show() end
    return b
end

local setup=CreateFrame("Frame")
setup:RegisterEvent("PLAYER_LOGIN")
setup:SetScript("OnEvent",function() A.CreateMinimap() end)
SLASH_GOKOXALTS1="/galts"
SLASH_GOKOXALTS2="/gokoxalts"
SlashCmdList.GOKOXALTS=function(msg)
    msg=string.lower((msg or ""):match("^%s*(.-)%s*$"))
    if msg=="minimap" then
        local db=A.InitDB();db.minimapHidden=not db.minimapHidden
        local b=A.CreateMinimap();if b then if db.minimapHidden then b:Hide() else b:Show() end end
        if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Gokox Alts: minimap icon "..(db.minimapHidden and "hidden" or "shown")) end
    else A.Toggle() end
end
