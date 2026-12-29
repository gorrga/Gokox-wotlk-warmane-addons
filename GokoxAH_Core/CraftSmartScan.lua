-- Two-phase bounded Smart Craft Scan. Uses the existing exact-name paged
-- AH scanner, one queue entry per unique item name. Never queries the whole AH.
GokoxAH = GokoxAH or {}
local AH = GokoxAH
local CACHE_SEC = 10 * 60
local DEPTH_UNITS = 200
local active
local function Key(name)
    return string.lower(AH.Trim(name or ""))
end
local function Copy(q, cached)
    local out = {}
    for k,v in pairs(q) do out[k] = v end
    out.cached = cached and true or nil
    return out
end

function AH.SmartCraftRecipes()
    local wanted, result = {}, {}
    for _,id in ipairs(AH.CRAFT_SMART_SPELL_IDS or {}) do wanted[tonumber(id)] = true end
    for _,recipe in ipairs(AH.CRAFT_CATALOG or {}) do
        if wanted[tonumber(recipe.spellId)] then result[#result+1] = recipe end
    end
    return result
end

local function SearchName(item, realm)
    local id = tonumber(item.id)
    local records = realm.items or {}
    local rec = records[tostring(id)] or records[id]
    if rec and rec.name and rec.name ~= "" then return rec.name end
    return item.output or item.name
end

-- Group exact searches by normalized name while retaining every expected ID.
function AH.SmartCraftQueryGroups(items, realm)
    local groups, byName = {}, {}
    for _,item in ipairs(items or {}) do
        local id, name = tonumber(item.id), SearchName(item, realm or {})
        local key = Key(name)
        if id and id > 0 and key ~= "" then
            if not byName[key] then
                byName[key] = {name=name, key=key, ids={}}
                groups[#groups+1] = byName[key]
            end
            byName[key].ids[id] = true
        end
    end
    return groups
end

-- Ignore bid-only and wrong-name rows; retain exact item ID, total units,
-- listing count, and the lowest few price tiers needed for a single craft.
function AH.SmartCraftReadQuotes(name, listings, stamp)
    local all = {}
    for _,a in ipairs(listings or {}) do
        local id, count, buyout = tonumber(a.itemId), tonumber(a.count), tonumber(a.buyout)
        if id and id > 0 and count and count > 0 and buyout and buyout > 0
            and (not a.name or Key(a.name)==Key(name)) then
            local unit = buyout / count
            local q = all[id]
            if not q then q={id=id,name=a.name or name,stamp=stamp,price=unit,available=0,numAuctions=0,levels={}};all[id]=q end
            q.available=q.available+count
            q.numAuctions=q.numAuctions+1
            if unit<q.price then q.price=unit end
            q.levels[unit]=(q.levels[unit] or 0)+count
        end
    end
    for _,q in pairs(all) do
        local tiers={}
        for unit,qty in pairs(q.levels) do tiers[#tiers+1]={unit=unit,qty=qty} end
        table.sort(tiers,function(a,b) return a.unit<b.unit end)
        q.levels=nil
        q.tiers={}
        local covered=0
        for _,tier in ipairs(tiers) do
            if covered>=DEPTH_UNITS then break end
            q.tiers[#q.tiers+1]=tier
            covered=covered+tier.qty
        end
        q.minQty=q.tiers[1] and q.tiers[1].qty or 0
    end
    return all
end

-- Material cost across price tiers, ignoring whole-stack rounding restrictions.
-- Do not report a profit when the scanned market has fewer than required units.
function AH.SmartCraftMaterialCost(quote, count)
    count=tonumber(count)
    if not quote or not count or count<=0 or (tonumber(quote.available) or 0)<count then
        return nil
    end
    local left,total=count,0
    for _,tier in ipairs(quote.tiers or {}) do
        local take=math.min(left,tier.qty)
        total=total+take*tier.unit
        left=left-take
        if left<=0 then return math.ceil(total-0.0000001) end
    end
    return nil -- depth beyond retained tiers is explicitly unknown
end

local function Current(job)
    return active==job
end
local function Progress(job)
    if job.onProgress then
        local reused=0
        for _,q in pairs(job.quotes) do if q.cached then reused=reused+1 end end
        job.onProgress({phase=job.phase,done=job.phaseDone,total=job.phaseTotal,
            queries=job.queries,reused=reused})
    end
end
local function Store(job, group, raw)
    for id in pairs(group.ids) do
        local q=raw[id] or {id=id,name=group.name,stamp=AH.Now(),available=0,numAuctions=0}
        job.quotes[id]=Copy(q,false)
    end
end
local function Finish(job, ok, err)
    if not Current(job) then return end
    active=nil
    if ok then
        local storage=job.realm
        storage.craftSmartQuotes=storage.craftSmartQuotes or {}
        local prices,reused,priced={},0,0
        for id,q in pairs(job.quotes) do
            prices[tostring(id)]=Copy(q,q.cached)
            storage.craftSmartQuotes[tostring(id)]=Copy(q,false)
            if q.price then priced=priced+1 end
            if q.cached then reused=reused+1 end
        end
        storage.craftSmart={time=AH.Now(),prices=prices,count=priced,queries=job.queries,reused=reused}
    end
    if job.onDone then job.onDone(ok,err,job.realm.craftSmart) end
end

local function Phase(job, items, phase, done)
    if not Current(job) then return false end
    job.phase,job.phaseDone,job.phaseTotal=phase,0,0
    local groups=AH.SmartCraftQueryGroups(items,job.realm)
    local names, byName={}, {}
    local cache=job.realm.craftSmartQuotes or {}
    local now=AH.Now()
    for _,group in ipairs(groups) do
        local previous=job.byName[group.key]
        if previous then
            Store(job,group,previous)
        else
            local need=false
            for id in pairs(group.ids) do
                if not job.quotes[id] then
                    local q=cache[tostring(id)] or cache[id]
                    local stamp=q and tonumber(q.stamp)
                    if q and stamp and stamp>0 and now>=stamp and now-stamp<=CACHE_SEC then
                        job.quotes[id]=Copy(q,true)
                    else need=true end
                end
            end
            if need then
                names[#names+1]=group.name
                byName[group.key]=group
            end
        end
    end
    job.phaseTotal=#names
    Progress(job)
    if #names==0 then done();return true end
    local started=AH.StartQueueScan(names,function(name,listings)
        if not Current(job) then return end
        local key=Key(name)
        local group=byName[key]
        if group and not job.byName[key] then
            local raw=AH.SmartCraftReadQuotes(name,listings,AH.Now())
            job.byName[key]=raw
            Store(job,group,raw)
            job.queries=job.queries+1
            job.phaseDone=job.phaseDone+1
            Progress(job)
        end
    end,function(ok,err)
        if not Current(job) then return end
        if not ok or job.phaseDone~=job.phaseTotal then
            Finish(job,false,err or "incomplete queue")
        else done() end
    end)
    if not started then Finish(job,false,"could not start queue") end
    return started
end

function AH.StartSmartCraftScan(onProgress,onDone)
    if active or not AH.IsAuctionHouseOpen() or AH.IsScanning() then return false end
    local recipes=AH.SmartCraftRecipes()
    if #recipes==0 then return false end
    local job={realm=AH.GetRealmDB(),recipes=recipes,quotes={},byName={},queries=0,onProgress=onProgress,onDone=onDone}
    active=job
    Phase(job,recipes,"products",function()
        local needed={}
        for _,recipe in ipairs(recipes) do
            local quote=job.quotes[tonumber(recipe.id)]
            if quote and quote.price then
                for _,material in ipairs(recipe.reagents or {}) do needed[#needed+1]=material end
            end
        end
        Phase(job,needed,"materials",function() Finish(job,true) end)
    end)
    return true
end

function AH.StopSmartCraftScan()
    if not active then return false end
    local job=active
    if not AH.StopScan() then Finish(job,false,"stopped") end
    return true
end
