-- Read-only WotLK 3.3.5a action/key binding resolver.
-- FrameXML sources:
-- https://raw.githubusercontent.com/wowgaming/3.3.5-interface-files/main/ActionButton.lua
-- https://raw.githubusercontent.com/wowgaming/3.3.5-interface-files/main/MultiActionBars.xml
-- https://raw.githubusercontent.com/wowgaming/3.3.5-interface-files/main/Bindings.xml
-- Refresh invalidates on structural events (UPDATE_BINDINGS, ACTIONBAR_SLOT_CHANGED,
-- ACTIONBAR_PAGE_CHANGED, UPDATE_BONUS_ACTIONBAR, UPDATE_SHAPESHIFT_FORM,
-- ACTIVE_TALENT_GROUP_CHANGED, UPDATE_MACROS, SPELLS_CHANGED, PLAYER_ENTERING_WORLD).
-- No action bar is changed, no clicks/casts or secure hooks are performed.
local R=GokoxRotation
local exact,names={},{}
local dirty,settleAt=true,nil
local queryCache={}
local MULTI={
    {prefix="MULTIACTIONBAR1BUTTON",frame="MultiBarBottomLeftButton",page=6},
    {prefix="MULTIACTIONBAR2BUTTON",frame="MultiBarBottomRightButton",page=5},
    {prefix="MULTIACTIONBAR3BUTTON",frame="MultiBarRightButton",page=3},
    {prefix="MULTIACTIONBAR4BUTTON",frame="MultiBarLeftButton",page=4},
}
local ADDONS={"BT4Button","DominosActionButton","DominosButton"}
local CLICKS={"LeftButton","Keybind","HOTKEY"}
local SHORT={
    MOUSEWHEELUP="WU",MOUSEWHEELDOWN="WD",SPACE="Spc",TAB="Tab",ENTER="Ent",
    BACKSPACE="BS",DELETE="Del",INSERT="Ins",HOME="Home",END="End",PAGEUP="PgUp",
    PAGEDOWN="PgDn",UP="Up",DOWN="Dn",LEFT="Lt",RIGHT="Rt",
    NUMPADPLUS="N+",NUMPADMINUS="N-",NUMPADMULTIPLY="N*",NUMPADDIVIDE="N/",
    NUMPADDECIMAL="N.",NUMPADENTER="NEnt",NUMLOCK="Num",
}
local function ShortKey(key)
    if type(key)~="string" or key=="" then return nil end
    local prefix=""
    local rest=key:upper()
    while true do
        local modifier,tail=rest:match("^(%a+)%-(.+)$")
        if modifier=="SHIFT" then prefix=prefix.."S-"
        elseif modifier=="CTRL" or modifier=="CONTROL" then prefix=prefix.."C-"
        elseif modifier=="ALT" then prefix=prefix.."A-"
        elseif modifier=="META" or modifier=="CMD" then prefix=prefix.."M-"
        else break end
        rest=tail
    end
    local button=rest:match("^BUTTON(%d+)$")
    local numpad=rest:match("^NUMPAD(%d)$")
    rest=button and ("M"..button) or numpad and ("N"..numpad) or SHORT[rest] or rest
    return prefix..rest
end
local function Trim(text)
    if type(text)~="string" then return "" end
    return text:match("^%s*(.-)%s*$") or ""
end
local function CanonName(value)
    if value==nil then return nil end
    if GetSpellInfo then
        local name=GetSpellInfo(value)
        if type(name)=="string" and name~="" then return name:lower() end
    end
    if type(value)~="string" then return nil end
    value=Trim(value)
    if value=="" then return nil end
    -- Wrath names can carry an explicit rank suffix in a binding/macro.
    local root=value:gsub("%s*%b()$","")
    if root~=value and GetSpellInfo then
        local verified=GetSpellInfo(root)
        if verified then return verified:lower() end
    end
    return value:lower()
end
local function Spell(value)
    if type(value)=="number" then
        local name=CanonName(value)
        if name then return value,name end
        return nil
    end
    if type(value)=="string" and value~="" then return nil,CanonName(value) end
end

-- A Wrath GetMacroSpell returns spell name/rank. Newer backports may also
-- supply an ID. Do not parse castsequences or complex macros as a guarantee.
-- If the body is accessible, reject ambiguous actions or an explicit
-- #showtooltip that refers to a different spell from the simple cast line.
local function Macro(id)
    if not GetMacroSpell then return nil end
    local first,rank,spellID=GetMacroSpell(id)
    if type(first)=="number" then spellID=first;first=GetSpellInfo and GetSpellInfo(first) end
    local name=CanonName(type(spellID)=="number" and spellID or first)
    if not name then return nil end
    local body=GetMacroBody and GetMacroBody(id)
    if not body and GetMacroInfo then local _,_,text=GetMacroInfo(id);body=text end
    if type(body)=="string" and body~="" then
        local cast,ambiguous=nil,false
        for line in (body.."\n"):gmatch("([^\n]*)\n") do
            local command,operand=line:match("^%s*(/%S+)%s*(.-)%s*$")
            if command then
                command=command:lower()
                if command=="/castsequence" or command=="/castrandom" or command=="/userandom" or command=="/click" then
                    ambiguous=true
                elseif command=="/cast" or command==(type(SLASH_CAST1)=="string" and SLASH_CAST1:lower() or "")
                    or command==(type(SLASH_CAST2)=="string" and SLASH_CAST2:lower() or "") then
                    if cast or operand:find(";",1,true) then ambiguous=true end
                    -- Target conditionals with one resulting spell are fine;
                    -- a semicolon or additional cast would not be provable.
                    local clean=Trim(operand:gsub("%b[]",""):gsub("^!",""))
                    cast=CanonName(clean)
                end
            end
        end
        if ambiguous or not cast or cast~=name then return nil end
    end
    return type(spellID)=="number" and spellID or nil,name
end
local function Slot(index)
    index=tonumber(index)
    if not GetActionInfo or not index or index<1 or index>180 then return nil end
    local kind,id,subtype=GetActionInfo(index)
    if kind=="spell" and subtype~="pet" then
        local spellId,name=Spell(id);return spellId,name,false
    elseif kind=="macro" then
        local spellId,name=Macro(id);return spellId,name,true
    end
end
local function Attr(button,key)
    if button and button.GetAttribute then return button:GetAttribute(key) end
end
local function ResolveButton(button,default,mouse)
    if not button then return nil end
    local kind=Attr(button,"type") or Attr(button,"type1")
    if kind=="spell" then
        local id,name=Spell(Attr(button,"spell") or Attr(button,"spell1"));if name then return id,name,false end
    elseif kind=="macro" then
        local macro=Attr(button,"macro") or Attr(button,"macro1")
        if macro then local id,name=Macro(macro);if name then return id,name,true end end
        -- Raw secure macrotext does not have a reliable GetMacroSpell result.
        return nil
    end
    -- The secure "action" attribute reflects the live page for Bartender/
    -- Dominos. Blizzard uses actionpage+button ID instead of that attribute.
    local index=tonumber(Attr(button,"action"))
    if index and index>0 then return Slot(index) end
    if default and ActionButton_CalculateAction then
        local ok,value=pcall(ActionButton_CalculateAction,button,mouse or "LeftButton")
        if ok and tonumber(value) and tonumber(value)>0 then return Slot(value) end
    end
    if button.GetAction then
        local typ,id=button:GetAction()
        if typ=="spell" then local spellId,name=Spell(id);return spellId,name,false
        elseif typ=="macro" then local spellId,name=Macro(id);return spellId,name,true
        elseif typ=="action" then return Slot(id)
        elseif type(typ)=="number" then return Slot(typ) end
    end
    index=tonumber(button._state_action) or tonumber(button.action)
    if not index and default and ActionButton_GetPagedID then
        local ok,value=pcall(ActionButton_GetPagedID,button)
        if ok then index=tonumber(value) end
    end
    if index and index>0 then return Slot(index) end
end
local function Shown(frame)
    return frame and frame.IsShown and frame:IsShown()
end
local function Main(i)
    if Shown(_G.VehicleMenuBar) then
        return ResolveButton(_G["VehicleMenuBarActionButton"..i],true)
    end
    local bonus=Shown(_G.BonusActionBarFrame)
    local page=GetActionBarPage and tonumber(GetActionBarPage()) or 1
    local offset=GetBonusBarOffset and tonumber(GetBonusBarOffset()) or 0
    local button=_G[(bonus and "BonusActionButton" or "ActionButton")..i]
    local id,name,macro=ResolveButton(button,true)
    if name then return id,name,macro end
    -- If the frame has a real current action, an empty slot is authoritative.
    -- Without a frame/action mapping (mock or unloaded optional bar), use the
    -- documented page index rather than assuming page 1.
    if button and (tonumber(Attr(button,"action")) or tonumber(button.action)
        or tonumber(button._state_action)) then return nil end
    if (bonus or not _G.BonusActionBarFrame) and page==1 and offset>0 then page=6+offset end
    return Slot((page-1)*12+i)
end
local function Multi(info,i)
    local b=_G[info.frame..i]
    local id,name,macro=ResolveButton(b,true)
    if name then return id,name,macro end
    if b and (tonumber(Attr(b,"action")) or tonumber(b.action) or tonumber(b._state_action)) then return nil end
    return Slot((info.page-1)*12+i)
end
local function SupportedFrame(name)
    if type(name)~="string" then return false end
    return name:match("^BT4Button%d+$") or name:match("^DominosActionButton%d+$")
        or name:match("^DominosButton%d+$") or name:match("^ActionButton%d+$")
        or name:match("^BonusActionButton%d+$") or name:match("^MultiBarBottomLeftButton%d+$")
        or name:match("^MultiBarBottomRightButton%d+$") or name:match("^MultiBarRightButton%d+$")
        or name:match("^MultiBarLeftButton%d+$") or name:match("^VehicleMenuBarActionButton%d+$")
end
local function Resolve(command)
    if type(command)~="string" then return nil end
    local index=tonumber(command:match("^ACTIONBUTTON(%d+)$"))
    if index and index>=1 and index<=12 then return Main(index) end
    for _,m in ipairs(MULTI) do
        index=tonumber(command:match("^"..m.prefix.."(%d+)$"))
        if index and index>=1 and index<=12 then return Multi(m,index) end
    end
    local frame,mouse=command:match("^CLICK ([^:]+):(.+)$")
    if SupportedFrame(frame) and (mouse=="LeftButton" or mouse=="Keybind" or mouse=="HOTKEY") then
        local default=frame:match("^ActionButton") or frame:match("^BonusActionButton")
            or frame:match("^MultiBar") or frame:match("^VehicleMenuBar")
        return ResolveButton(_G[frame],default,mouse)
    end
    local spell=command:match("^SPELL (.+)$")
    if spell then local id,name=Spell(spell);return id,name,false end
    local macroName=command:match("^MACRO (.+)$")
    if macroName then local id,name=Macro(macroName);return id,name,true end
end

local function Remember(id,name,key,macro)
    if not name then return end
    local label=ShortKey(key)
    if not label then return end
    -- Prefer a direct spell button over a verified macro when several are
    -- bound; otherwise prefer the compact label for this tiny icon overlay.
    local score=(macro and 100 or 0)+#label
    local entry={label=label,score=score}
    if id and (not exact[id] or score<exact[id].score) then exact[id]=entry end
    if not names[name] or score<names[name].score then names[name]=entry end
end
local function Scan()
    exact,names,queryCache={},{},{}
    if not GetBindingKey then dirty=false;return end
    local seen,keys={},{}
    local function ScanKey(command,key)
        if type(key)~="string" or key=="" or keys[key] then return end
        local actual=command
        -- Override bindings can redirect ACTIONBUTTON to a live addon frame.
        -- If an effective command is reported, it takes precedence.
        if GetBindingAction then
            local resolved=GetBindingAction(key,true)
            if type(resolved)=="string" and resolved~="" then actual=resolved end
        end
        local id,name,macro=Resolve(actual)
        if name then keys[key]=true;Remember(id,name,key,macro) end
    end
    local function Command(command)
        if type(command)~="string" or seen[command] then return end
        seen[command]=true
        local k1,k2,k3,k4=GetBindingKey(command)
        ScanKey(command,k1);ScanKey(command,k2);ScanKey(command,k3);ScanKey(command,k4)
    end
    for i=1,12 do
        Command("ACTIONBUTTON"..i)
        for _,m in ipairs(MULTI) do Command(m.prefix..i) end
    end
    -- Some actionbar addons register named secure-button bindings, not
    -- Blizzard's standard action commands. Resolve their real live context.
    if GetNumBindings and GetBinding then
        local count=tonumber(GetNumBindings()) or 0
        for i=1,count do
            local command=GetBinding(i)
            if type(command)=="string" and (command:match("^CLICK ") or command:match("^SPELL ") or command:match("^MACRO ")) then
                Command(command)
            end
        end
    end
    -- Older addon forks may not expose CLICK bindings through GetBinding(i).
    -- Check only existing frames, never bind an absent guessed button.
    for _,prefix in ipairs(ADDONS) do
        for i=1,120 do
            local name=prefix..i
            if _G[name] then for _,mouse in ipairs(CLICKS) do Command("CLICK "..name..":"..mouse) end end
        end
    end
    for i=1,12 do
        local name="ActionButton"..i
        if _G[name] then Command("CLICK "..name..":LeftButton") end
        name="BonusActionButton"..i
        if _G[name] then Command("CLICK "..name..":LeftButton") end
        for _,m in ipairs(MULTI) do
            name=m.frame..i
            if _G[name] then Command("CLICK "..name..":LeftButton") end
        end
    end
    dirty=false
end
function R.RefreshBindings()
    -- Lazy scan prevents an older addon frame's attribute update from leaving
    -- a stale page in the cache. One additional rebuild after event settling,
    -- not per icon or per combat tick.
    dirty=true
    exact,names,queryCache={},{},{}
    settleAt=GetTime and (GetTime()+.12) or nil
end
function R.GetKeybind(spellID)
    if spellID==nil then return nil end
    if dirty then Scan() end
    if settleAt and GetTime and GetTime()>=settleAt then settleAt=nil;Scan() end
    local result=queryCache[spellID]
    if result~=nil then if result==false then return nil else return result end end
    local name=CanonName(spellID)
    local found=exact[spellID] or (name and names[name])
    result=found and found.label or false
    queryCache[spellID]=result
    return result or nil
end
