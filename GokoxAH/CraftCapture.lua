-- Remember actual merchant buy prices for crafting materials when seen.
-- No character/profession capture, no polling, no changes to saved recipe data.
GokoxAH = GokoxAH or {}
local AH = GokoxAH
function AH.RecordCraftVendorPrice(id, unit)
    id, unit = tonumber(id), tonumber(unit)
    if not id or id < 1 or not unit or unit <= 0 then return end
    local realm = AH.GetRealmDB()
    if type(realm.craftVendorPrices) ~= "table" then realm.craftVendorPrices = {} end
    realm.craftVendorPrices[tostring(id)] = { price = unit, time = AH.Now() }
end
