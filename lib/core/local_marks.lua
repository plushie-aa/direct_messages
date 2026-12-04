-- Optional integration with the Local_Marks addon (pixel-art marks as DM avatars).
-- Completely dormant when Local_Marks is not installed; built-in shapes derived from Local_Marks (MIT).

local api = require("api")

local localMarks = {}

local ADDON_ID = "Local_Marks"
local DATA_PATH = ADDON_ID .. "/.data/settings.txt"
local GRID = 11
local DRAW_GRID = 15
local MAX_CUSTOM = 100

local RAINBOW = {
    r = { 1, 0.15, 0.15 }, o = { 1, 0.55, 0.1 }, y = { 1, 0.9, 0.15 },
    g = { 0.2, 0.85, 0.25 }, b = { 0.25, 0.5, 1 }, p = { 0.65, 0.3, 0.95 },
}
local RAINBOW_K = { k = { 0, 0, 0 } }
for ch, c in pairs(RAINBOW) do RAINBOW_K[ch] = c end

local BUILTIN = {
    { id = "star", code = "st", label = "Star", palette = { k = { 0, 0, 0 }, l = { 1, 0.929, 0.549 }, m = { 1, 0.859, 0.098 }, d = { 0.6, 0.514, 0.059 } },
      shape = { "....klk....", "...klmlk...", "kkkkmmmkkkk", "llllmmmllll", "kdmmmmmmmdk", ".kmmmmmmmk.", ".kmmmdmmmk.", ".kmmdkdmmk.", "klmdk.kdmlk", "kddk...kddk", ".kk.....kk." } },
    { id = "heart", code = "he", label = "Heart", palette = { k = { 0, 0, 0 }, l = { 1, 0.624, 0.698 }, m = { 1, 0.247, 0.4 }, d = { 0.6, 0.149, 0.239 } },
      shape = { "klllk.klllk", "lmmmlklmmml", "mmmmmlmmmmm", "dmmmmmmmmmd", "kdmmmmmmmdk", ".kdmmmmmdk.", "..kdmmmdk..", "...kdmdk...", "....kdk....", ".....k....." } },
    { id = "diamond", code = "di", label = "Diamond", palette = { k = { 0, 0, 0 }, l = { 0.749, 0.8, 1 }, m = { 0.498, 0.6, 1 }, d = { 0.298, 0.357, 0.6 } },
      shape = { "....klk....", "...klmlk...", "..klmmmlk..", ".klmmmmmlk.", "klmmmmmmmlk", "lmmmmmmmmml", "kdmmmmmmmdk", ".kdmmmmmdk.", "..kdmmmdk..", "...kdmdk...", "....kdk...." } },
    { id = "cross", code = "cr", label = "Cross", palette = { k = { 0, 0, 0 }, l = { 0.647, 1, 0.749 }, m = { 0.298, 1, 0.498 }, d = { 0.176, 0.6, 0.298 } },
      shape = { "...klllk...", "...kmmmk...", "...kmmmk...", "kkkkmmmkkkk", "llllmmmllll", "mmmmmmmmmmm", "ddddmmmdddd", "kkkkmmmkkkk", "...kmmmk...", "...kmmmk...", "...kdddk..." } },
    { id = "circle", code = "ci", label = "Circle", palette = { k = { 0, 0, 0 }, l = { 0.6, 0.922, 1 }, m = { 0.2, 0.847, 1 }, d = { 0.118, 0.51, 0.6 } },
      shape = { ".kklllllkk.", "kllmmmmmllk", "kmmmmmmmmmk", "lmmmmmmmmml", "mmmmmmmmmmm", "mmmmmmmmmmm", "mmmmmmmmmmm", "dmmmmmmmmmd", "kmmmmmmmmmk", "kddmmmmmddk", ".kkdddddkk." } },
    { id = "triangle", code = "tr", label = "Triangle", palette = { k = { 0, 0, 0 }, l = { 1, 0.773, 0.573 }, m = { 1, 0.549, 0.149 }, d = { 0.6, 0.329, 0.086 } },
      shape = { "....klk....", "...klmlk...", "...kmmmk...", "..klmmmlk..", "..kmmmmmk..", ".klmmmmmlk.", ".kmmmmmmmk.", "klmmmmmmmlk", "kmmmmmmmmmk", "lmmmmmmmmml", "ddddddddddd" } },
    { id = "crown", code = "cw", label = "Crown (Leader)", palette = { k = { 0, 0, 0 }, l = { 1, 0.922, 0.549 }, m = { 1, 0.847, 0.098 }, d = { 0.6, 0.51, 0.059 } },
      shape = { "lk..klk..kl", "mlk.kmk.klm", "mmlklmlklmm", "mmmlmmmlmmm", "mmmmmmmmmmm", "mmmmmmmmmmm", "ddddddddddd", "kkkkkkkkkkk" } },
    { id = "skull", code = "sk", label = "Skull (Kill)", palette = { k = { 0, 0, 0 }, m = { 0.949, 0.949, 0.898 }, d = { 0.659, 0.678, 0.737 }, e = { 0.039, 0.039, 0.047 } },
      shape = { ".kmmmmmmmk.", "kmmmmmmmmmk", "mmmmmmmmmmd", "mmeemmmeemd", "mmeemmmeemd", "mmmmmemmmmd", "kmmmmmmmmmd", ".kmmmmmmmdk", ".kmemememk.", ".kmkmkmkmk.", "..k.k.k.k.." } },
    { id = "alert", code = "al", label = "Alert (!)", palette = { k = { 0, 0, 0 }, l = { 1, 0.624, 0.6 }, m = { 1, 0.247, 0.2 }, d = { 0.6, 0.149, 0.118 } },
      shape = { "..klllllk..", "..kdmmmdk..", "...kmmmk...", "...kmmmk...", "...kmmmk...", "...kmmmk...", "...kdddk...", "....kkk....", "...klllk...", "...kdddk...", "....kkk...." } },
    { id = "bolt", code = "bo", label = "Lightning (CC)", palette = { k = { 0, 0, 0 }, l = { 0.647, 0.949, 1 }, m = { 0.298, 0.898, 1 }, d = { 0.176, 0.537, 0.6 } },
      shape = { ".....kllllk", "....klmmdk.", "...klmmmkk.", "..klmmmmllk", ".klddmmmdk.", "..kkkmmdk..", "...klmdk...", "..klmdk....", "..kddk.....", ".klkk......", "..k........" } },
    { id = "revive", code = "rv", label = "Revive (Ankh)", palette = RAINBOW_K,
      shape = { "..krrrrrk..", ".krrkkkrrk.", ".kookkkook.", "kkkoooookkk", "yyyyyyyyyyy", "yyyyyyyyyyy", "kkkkgggkkkk", "...kgggk...", "...kbbbk...", "...kbbbk...", "...kpppk..." } },
    { id = "butterfly_pink", code = "bp", label = "Butterfly (Pink)", palette = { k = { 0, 0, 0 }, l = { 1, 0.776, 0.918 }, m = { 1, 0.447, 0.749 }, d = { 0.8, 0.247, 0.549 }, e = { 0.498, 0.078, 0.318 } },
      shape = { ".klk.k.klk.", ".kklkeklkk.", "klmmkekmmlk", "lmmmkekmmml", "mmmmkekmmmm", "kmmmkekmmmk", ".kddkekddk.", "kdddkekdddk", "kddkkekkddk", ".kk..k..kk." } },
    { id = "butterfly_white", code = "bu", label = "Butterfly (White)", palette = { k = { 0, 0, 0 }, m = { 1, 1, 1 }, d = { 0.698, 0.757, 0.898 }, e = { 0.376, 0.427, 0.6 } },
      shape = { ".kmk.k.kmk.", ".kkmkekmkk.", "kmmmkekmmmk", "mmmmkekmmmm", "mmmmkekmmmm", "kmmmkekmmmk", ".kddkekddk.", "kdddkekdddk", "kddkkekkddk", ".kk..k..kk." } },
    { id = "butterfly_black", code = "bk", label = "Butterfly (Black)", palette = { w = { 1, 1, 1 }, l = { 0.42, 0.42, 0.478 }, h = { 0.749, 0.749, 0.8 }, m = { 0.098, 0.098, 0.118 }, d = { 0.02, 0.02, 0.027 } },
      shape = { ".wlw.w.wlw.", ".wwlwhwlww.", "wlmmwhwmmlw", "lmmmwhwmmml", "mmmmwhwmmmm", "wmmmwhwmmmw", ".wddwhwddw.", "wdddwhwdddw", "wddwwhwwddw", ".ww..w..ww." } },
    { id = "rainbow", code = "rb", label = "Rainbow", palette = RAINBOW_K,
      shape = { "..krrrrrk..", ".krooooork.", "krooyyyoork", "rooygggyoor", "roygbbbgyor", "roygbkbgyor", "roygbkbgyor", "kkkkk.kkkkk" } },
}

local available = false
local builtinsCompiled = false
local builtinIds = {}
local customRev = 0
local loadRev = 0
local allTags = {}
local defById = {}
local byInput = {}

local function clamp01(v)
    v = tonumber(v) or 0
    if v < 0 then return 0 elseif v > 1 then return 1 end
    return v
end

local function trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function nameKey(s)
    return trim(tostring(s or ""):lower():gsub("_", " "))
end

local function inkFor(def, ch)
    if def.palette ~= nil and def.palette[ch] ~= nil then return def.palette[ch] end
    if ch == "#" then return def.colour end
    return nil
end

-- Merges adjacent same-color pixels into minimal rectangles and computes tight bounds.
local function buildRects(def)
    local rects, open = {}, {}
    local minX, minY, maxX, maxY = 999, 999, 0, 0
    for y, line in ipairs(def.shape) do
        local nextOpen = {}
        local x, len = 1, #line
        while x <= len do
            local ch = line:sub(x, x)
            local ink = (ch ~= ".") and inkFor(def, ch) or nil
            if ink ~= nil then
                local first = x
                while x <= len and line:sub(x, x) == ch do x = x + 1 end
                local w = x - first
                if first < minX then minX = first end
                if (x - 1) > maxX then maxX = x - 1 end
                if y < minY then minY = y end
                if y > maxY then maxY = y end
                local key = first .. ":" .. w .. ":" .. ch
                local r = open[key]
                if r ~= nil then
                    r.h = r.h + 1
                else
                    r = { x = first, y = y, w = w, h = 1, ink = ink }
                    rects[#rects + 1] = r
                end
                nextOpen[key] = r
            else
                x = x + 1
            end
        end
        open = nextOpen
    end
    def.rects = rects
    if maxX >= minX and maxY >= minY then
        def.minX, def.minY = minX, minY
        def.boundW, def.boundH = maxX - minX + 1, maxY - minY + 1
    else
        def.minX, def.minY, def.boundW, def.boundH = 1, 1, def.size or GRID, def.size or GRID
    end
end

local function ensureBuiltinsCompiled()
    if builtinsCompiled then return end
    builtinsCompiled = true
    for _, d in ipairs(BUILTIN) do
        d.size = GRID
        d.key = d.id
        builtinIds[d.id] = true
        buildRects(d)
    end
end

local function sanitizeCustom(c)
    if type(c) ~= "table" or type(c.id) ~= "string" or c.id == "" or type(c.shape) ~= "table" then return nil end
    if not c.id:match("^[%w_%-]+$") then return nil end
    local size = (tonumber(c.size) == DRAW_GRID) and DRAW_GRID or GRID
    local shape = {}
    for i = 1, size do
        local row = c.shape[i]
        if type(row) ~= "string" then break end
        row = row:sub(1, size)
        shape[i] = row .. string.rep(".", size - #row)
    end
    if #shape == 0 then return nil end
    local palette = {}
    if type(c.palette) == "table" then
        for k, v in pairs(c.palette) do
            if type(k) == "string" and #k == 1 and k ~= "." and type(v) == "table"
                and tonumber(v[1]) and tonumber(v[2]) and tonumber(v[3]) then
                palette[k] = { clamp01(v[1]), clamp01(v[2]), clamp01(v[3]) }
            end
        end
    end
    local label = trim(c.label)
    if label == "" then label = "Custom" end
    return { id = c.id, label = label:sub(1, 20), size = size, shape = shape, palette = palette, custom = true }
end

local function hasAnyKey(t)
    if type(t) ~= "table" then return false end
    for _ in pairs(t) do return true end
    return false
end

local function readLocalMarksData()
    if api.File and api.File.Read then
        local ok, data = pcall(api.File.Read, api.File, DATA_PATH)
        if ok and hasAnyKey(data) then return data end
    end
    return nil
end

local function registerDef(def)
    allTags[#allTags + 1] = "mark:" .. def.id
    defById[def.id] = def
    local idK = nameKey(def.id)
    local lblK = nameKey(def.label)
    if idK ~= "" and byInput[idK] == nil then byInput[idK] = def end
    if lblK ~= "" and byInput[lblK] == nil then byInput[lblK] = def end
    if type(def.code) == "string" and def.code ~= "" then
        local codeK = nameKey(def.code)
        if byInput[codeK] == nil then byInput[codeK] = def end
    end
end

function localMarks.load()
    loadRev = loadRev + 1
    allTags, defById, byInput = {}, {}, {}
    local data = readLocalMarksData()
    if data == nil then
        available = false
        return false
    end

    available = true
    ensureBuiltinsCompiled()

    -- Custom drawn marks appear first so the user's drawings are immediately accessible.
    local seen = {}
    if type(data.custom) == "table" then
        local count = 0
        for _, raw in ipairs(data.custom) do
            if count >= MAX_CUSTOM then break end
            local def = sanitizeCustom(raw)
            if def ~= nil and not seen[def.id] and not builtinIds[def.id] then
                seen[def.id] = true
                count = count + 1
                customRev = customRev + 1
                def.key = def.id .. "#" .. tostring(customRev)
                buildRects(def)
                registerDef(def)
            end
        end
    end

    for _, d in ipairs(BUILTIN) do
        registerDef(d)
    end
    return true
end

function localMarks.isAvailable()
    return available == true
end

function localMarks.getRevision()
    return loadRev
end

function localMarks.getAllTags()
    return allTags
end

function localMarks.extractId(val)
    if type(val) ~= "string" then return nil end
    return val:match("^mark:([%w_%-]+)$")
end

function localMarks.getDef(valOrId)
    if not available or type(valOrId) ~= "string" then return nil end
    local id = valOrId:match("^mark:([%w_%-]+)$") or valOrId
    return defById[id]
end

function localMarks.getLabel(valOrId)
    local def = localMarks.getDef(valOrId)
    return def ~= nil and def.label or nil
end

function localMarks.resolveInput(raw)
    if not available or type(raw) ~= "string" then return nil end
    local s = trim(raw)
    if s == "" then return nil end
    s = s:gsub("^mark:", "")
    local def = defById[s] or byInput[nameKey(s)]
    return def ~= nil and ("mark:" .. def.id) or nil
end

-- Paints a mark into a slot's lazy markBox using pooled CreateColorDrawable rectangles.
function localMarks.paint(slot, def)
    if slot == nil or def == nil or slot.markBox == nil then return false end
    local boxSize = slot.markSize or 20
    local cacheKey = tostring(def.key) .. ":" .. tostring(boxSize)
    if slot.markKey == cacheKey then return true end

    local rects = def.rects or {}
    local span = math.max(1, math.max(def.boundW or GRID, def.boundH or GRID))
    local px = math.max(1, math.floor(boxSize / span))
    local ox = math.floor((boxSize - (def.boundW or GRID) * px) / 2)
    local oy = math.floor((boxSize - (def.boundH or GRID) * px) / 2)
    local minX, minY = def.minX or 1, def.minY or 1

    local parts = slot.markParts
    local inks = slot.markInks
    local parent = slot.markBox
    for i = 1, #rects do
        local r = rects[i]
        local ink = r.ink
        local part = parts[i]
        if part == nil then
            part = parent:CreateColorDrawable(ink[1], ink[2], ink[3], 1, "artwork")
            if part == nil then return false end
            parts[i] = part
            inks[i] = ink
        elseif inks[i] ~= ink then
            part:SetColor(ink[1], ink[2], ink[3], 1)
            inks[i] = ink
        end
        part:SetExtent(r.w * px, r.h * px)
        part:RemoveAllAnchors()
        part:AddAnchor("TOPLEFT", parent, ox + (r.x - minX) * px, oy + (r.y - minY) * px)
        part:SetVisible(true)
    end
    for i = #rects + 1, (slot.markNParts or 0) do
        if parts[i] ~= nil then parts[i]:SetVisible(false) end
    end
    slot.markNParts = #rects
    slot.markKey = cacheKey
    return true
end

return localMarks
