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
        header = { 8, 64, 186, 314 },
        row    = { 8, 64, 186, 314 },
        widths = { 50, 116, 122, 180 },
        hideIcon = true,
    },
    buyResults = {
        header = { 28, 200, 240, 354, 468, 572 },
        row    = { 28, 200, 240, 354, 468, 572 },
        widths = { 168, 36, 110, 110, 100, 50 },
        hideIcon = false,
    },
    buyLists = {
        header = { 8 },
        row    = { 8 },
        widths = { 220 },
        hideIcon = true,
    },
    buyItems = {
        header = { 8, 148, 210 },
        row    = { 8, 148, 210 },
        widths = { 136, 58, 36 },
        clipRight = 248,
        hideIcon = true,
    },
    cancel = {
        header = { 28, 252, 296, 410, 524, 638 },
        row    = { 28, 252, 296, 410, 524, 638 },
        widths = { 220, 40, 110, 110, 110, 140 },
        hideIcon = false,
    },
    craft = {
        header = { 8, 280, 384, 488, 602, 676 },
        row    = { 8, 280, 384, 488, 602, 676 },
        widths = { 266, 100, 100, 110, 70, 50 },
        hideIcon = true,
    },
    invest = {
        header = { 28, 276, 390, 504, 618 },
        row    = { 28, 276, 390, 504, 618 },
        widths = { 244, 110, 110, 110, 140 },
        hideIcon = false,
    },
    investChanges = {
        header = { 28, 250, 370, 490, 580 },
        row    = { 28, 250, 370, 490, 580 },
        widths = { 216, 114, 114, 84, 120 },
        hideIcon = false,
    },
    investLog = {
        header = { 8, 120, 320, 440, 560 },
        row    = { 8, 120, 320, 440, 560 },
        widths = { 108, 194, 114, 114, 80 },
        hideIcon = true,
    },
    investResets = {
        header = { 28, 252, 326, 450, 574 },
        row    = { 28, 252, 326, 450, 574 },
        widths = { 220, 70, 120, 120, 180 },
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
