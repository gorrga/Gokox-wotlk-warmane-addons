-- Wrath native minimap launcher; no LibDataBroker or secure action hooks.
-- Standard 3.3.5 UIDropDownMenu API from FrameXML; no modern EasyMenu dependency.
local R=GokoxRotation
local M={}
R.Minimap=M
local icon,menu,dragging,skipClick
local function Now() return GetTime and GetTime() or 0 end
local function Locked()
    return R.UI and R.UI.MovementLocked and R.UI.MovementLocked()
end
local function Command(cmd)
    local handler=SlashCmdList and SlashCmdList.GOKOXROTATION
    if handler then handler(cmd) end
    M.Update()
end
local function Position()
    if not icon or not Minimap then return end
    local angle=R.InitDB().minimapAngle*math.pi/180
    local x,y=math.cos(angle),math.sin(angle)
    local rx=(tonumber((Minimap:GetWidth())) or 140)/2+5
    local ry=(tonumber((Minimap:GetHeight())) or 140)/2+5
    if GetMinimapShape and GetMinimapShape()=="SQUARE" then
        local factor=math.max(math.abs(x),math.abs(y));if factor>0 then x,y=x/factor,y/factor end
    end
    icon:ClearAllPoints();icon:SetPoint("CENTER",Minimap,"CENTER",x*rx,y*ry)
end
local function StopDrag()
    if icon then icon:SetScript("OnUpdate",nil) end
    if dragging then skipClick=Now()+.25 end
    dragging=false
end
local function Drag()
    if Locked() or not GetCursorPosition or not Minimap then StopDrag();return end
    local x,y=GetCursorPosition()
    local scale=Minimap:GetEffectiveScale()
    local cx,cy=Minimap:GetCenter()
    if not x or not y or not cx or not cy or not scale or scale<=0 then return end
    local dx,dy=x/scale-cx,y/scale-cy
    if dx==0 and dy==0 then return end
    local r
    if math.atan2 then r=math.atan2(dy,dx)
    elseif dx==0 then r=dy>=0 and math.pi/2 or -math.pi/2
    else r=math.atan(dy/dx);if dx<0 then r=r+math.pi end end
    R.InitDB().minimapAngle=(r*180/math.pi)%360
    Position()
end
local function Entries()
    local d,c=R.InitDB(),R.FeatureDB()
    local combat=(InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player"))
    combat=combat==true or combat==1
    local mode=({auto="Auto",single="Single target",aoe="Forced AoE"})[c.aoeMode]
    local function state(v) return v and "On" or "Off" end
    return {
        {text="GokoxRotation",title=true},
        {text="Display settings (size / opacity)",cmd="options"},
        {text="Spell queue: "..d.queueSize.." icons",cmd="queue",disabled=R.UI and R.UI.MovementLocked()},
        {text="Rotation: "..state(d.enabled),cmd=d.enabled and "hide" or "show"},
        {text="Visibility: "..({always="Always",combat="Combat only",target="Hostile target"})[d.visibility],cmd="visibility"},
        {text="AoE: "..mode.." (cycle)",cmd="aoe"},
        {text="Smart burst: "..state(c.smartBurst),cmd="burst"},
        {text="Keybinds + GCD: "..state(c.showKeys),cmd="keys"},
        {text="DPS Coach: "..state(c.coach),cmd="coach"},
        {text="Equipment CDs: "..state(c.equipmentCDs),cmd="equipment"},
        {text="Gear procs: "..state(c.activeProcs),cmd="procs"},
        {text="Gear diagnostics",cmd="gear"},
        {text="Last DPS report",cmd="report"},
        {text=combat and "Position locked in combat" or "Position lock: "..state(d.locked),cmd=d.locked and "unlock" or "lock",disabled=combat},
        {text="Preview: "..state(R.UI and R.UI.PreviewActive and R.UI.PreviewActive()),cmd="preview"},
        {text="Reset position and size",cmd="reset",disabled=combat},
        {text="Print detection status",cmd="status"},
        {text="Hide minimap icon",cmd="minimap"},
        {text="Close"},
    }
end
local function OpenMenu()
    if not UIDropDownMenu_Initialize or not UIDropDownMenu_AddButton or not ToggleDropDownMenu then
        Command("options");return
    end
    if not menu then menu=CreateFrame("Frame","GokoxRotationMinimapMenu",UIParent,"UIDropDownMenuTemplate") end
    UIDropDownMenu_Initialize(menu,function(_,level)
        if level and level~=1 then return end
        for _,entry in ipairs(Entries()) do
            local info=UIDropDownMenu_CreateInfo and UIDropDownMenu_CreateInfo() or {}
            info.text=entry.text;info.notCheckable=true;info.isTitle=entry.title
            info.disabled=entry.disabled;info.keepShownOnClick=false
            local command=entry.cmd
            if command then info.func=function() Command(command) end
            elseif not entry.title then info.func=function() if CloseDropDownMenus then CloseDropDownMenus() end end end
            UIDropDownMenu_AddButton(info,level or 1)
        end
    end,"MENU")
    ToggleDropDownMenu(1,nil,menu,icon:GetName(),0,0)
end
local function Tooltip(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self,"ANCHOR_LEFT")
    GameTooltip:SetText("GokoxRotation",.88,.72,.35)
    GameTooltip:AddLine(R.StatusText(),.8,.85,.92,true)
    GameTooltip:AddLine("Left-click: display settings",.85,.9,.95)
    GameTooltip:AddLine("Right-click: quick options",.85,.9,.95)
    if not Locked() then GameTooltip:AddLine("Drag to move around the minimap",.6,.68,.76)
    else GameTooltip:AddLine("Position locked",.6,.68,.76) end
    GameTooltip:Show()
end
local function Create()
    if icon or not Minimap then return end
    icon=CreateFrame("Button","GokoxRotationMinimapButton",Minimap)
    icon:SetSize(31,31);icon:SetFrameStrata("MEDIUM")
    icon:SetFrameLevel((tonumber((Minimap:GetFrameLevel())) or 0)+8)
    local tex=icon:CreateTexture(nil,"BACKGROUND")
    tex:SetSize(20,20);tex:SetPoint("CENTER")
    tex:SetTexture("Interface\\Icons\\Ability_DualWield");tex:SetTexCoord(.08,.92,.08,.92)
    local border=icon:CreateTexture(nil,"OVERLAY")
    border:SetSize(54,54);border:SetPoint("TOPLEFT",icon,"TOPLEFT",0,0)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    icon:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    icon:RegisterForClicks("LeftButtonUp","RightButtonUp")
    icon:RegisterForDrag("LeftButton")
    icon:SetScript("OnClick",function(_,button)
        if skipClick and Now()<skipClick then return end
        if button=="RightButton" then OpenMenu() else Command("options") end
    end)
    icon:SetScript("OnEnter",Tooltip)
    icon:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
    icon:SetScript("OnDragStart",function()
        if Locked() then return end
        dragging=true
        if GameTooltip then GameTooltip:Hide() end
        icon:SetScript("OnUpdate",Drag)
        Drag()
    end)
    icon:SetScript("OnDragStop",StopDrag)
    icon:SetScript("OnHide",StopDrag)
    Position()
end
function M.Update()
    local detection=R.Detection()
    -- Keep diagnostics accessible if the supported module failed or is late.
    -- Unsupported class/spec is still completely inert by default.
    local show=not R.InitDB().minimapHidden and (R.ActiveSpec() or detection.route
        or detection.classSupported and detection.state=="waiting")
    if not show then if icon then StopDrag();icon:Hide() end;return end
    Create()
    if icon then
        if Locked() then StopDrag() end
        Position();icon:Show()
    end
end
M.GetButton=function() return icon end
M.GetEntries=Entries
M.OpenMenu=OpenMenu
