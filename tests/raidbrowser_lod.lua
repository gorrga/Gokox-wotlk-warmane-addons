-- Lua 5.1 checks for GokoxRaidBrowser LoD (Light of Dawn / ICC) matching.
-- Uses the same %f frontier pattern as Stub.lua and Browser.lua.

local function read(path)
    local f = assert(io.open(path, "r"), "missing " .. path)
    local text = f:read("*a")
    f:close()
    return text
end

local function has(text, word)
    return text:lower():find("%f[%a]" .. word .. "%f[%A]") ~= nil
end

local failed = 0
local function check(ok, label)
    if ok then
        print("ok  " .. label)
    else
        failed = failed + 1
        print("FAIL  " .. label)
    end
end

local stub = read("GokoxRaidBrowser/Stub.lua")
local browser = read("GokoxRaidBrowser_Main/Browser.lua")

check(stub:find('"lod"', 1, true) ~= nil, "Stub.lua lists lod as a raid-like keyword")
check(browser:find('{ "ICC", { "icc", "lod" } }', 1, true) ~= nil,
    "Browser.lua maps lod to ICC")
check(stub:find('%f[%a]', 1, true) ~= nil and browser:find('%f[%a]', 1, true) ~= nil,
    "both files keep Lua 5.1 word-boundary frontiers")

local matches = {
    "LFM LoD 1/25",
    "lod 25hc",
    "need healer for lod",
    "LoD,",
    "LOD",
    "LFM lod 25 hc need tank",
    "LoD 25HC 5.8k",
    "(lod)",
    "lod/icc",
}

local rejects = {
    "blood",
    "reload",
    "explode",
    "need blood DK",
    "please reload ui",
    "LFM ICC 25 HC",
    "melody",
    "clod",
}

for i = 1, #matches do
    check(has(matches[i], "lod"), "matches: " .. matches[i])
end

for i = 1, #rejects do
    check(not has(rejects[i], "lod"), "does not match: " .. rejects[i])
end

if failed > 0 then
    print(failed .. " check(s) failed")
    os.exit(1)
end
print("all lod matching checks passed")
