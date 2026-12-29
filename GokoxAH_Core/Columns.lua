--[[
  Shared Excel column layouts. Header x and row x must match for every table.
]]

GokoxAH = GokoxAH or {}
local AH = GokoxAH

-- Each layout: header/row x offsets, column widths, optional clipRight for scroll area.
AH.COL = {
    sellBag = {
        header = { 26, 166, 210, 300 },
        row    = { 26, 166, 210, 300 },
        widths = { 136, 40, 86, 36 },
        clipRight = 338,
        hideIcon = false,
    },
    sellComp = {
        header = { 8, 58, 120, 250 },
        row    = { 8, 58, 120, 250 },
        widths = { 46, 56, 124, 170 },
        hideIcon = true,
    },
    buyResults = {
        header = { 28, 235, 290, 410, 550, 730 },
        row    = { 28, 235, 290, 410, 550, 730 },
        widths = { 200, 48, 110, 130, 170, 62 },
        hideIcon = false,
    },
    postAll = {
        header = { 48, 256, 310, 384, 514, 634 },
        row    = { 48, 256, 310, 384, 514, 634 },
        widths = { 202, 48, 68, 124, 114, 290 },
        hideIcon = false,
    },
    flips = {
        header = { 28, 252, 306, 420, 534, 648 },
        row    = { 28, 252, 306, 420, 534, 648 },
        widths = { 218, 48, 108, 108, 108, 110 },
        hideIcon = false,
    },
    myAuctions = {
        header = { 28, 250, 310, 450, 600, 740 },
        row    = { 28, 250, 310, 450, 600, 740 },
        widths = { 216, 54, 134, 144, 134, 170 },
        hideIcon = false,
    },
}

function AH.ColumnLayoutsAligned(layout)
    if type(layout) ~= "table" then return false, "missing layout" end
    local header, row, widths = layout.header, layout.row, layout.widths
    if type(header) ~= "table" or type(row) ~= "table" then
        return false, "missing header/row"
    end
    if #header ~= #row then
        return false, "header/row count mismatch"
    end
    for i = 1, #header do
        if header[i] ~= row[i] then
            return false, "column " .. i .. " header x " .. tostring(header[i]) .. " ~= row x " .. tostring(row[i])
        end
        if widths and widths[i] then
            local right = row[i] + widths[i]
            if layout.clipRight and right > layout.clipRight then
                return false, "column " .. i .. " clips past " .. tostring(layout.clipRight)
            end
            if i < #row and right > row[i + 1] then
                return false, "column " .. i .. " overlaps column " .. (i + 1)
            end
        end
    end
    return true
end
