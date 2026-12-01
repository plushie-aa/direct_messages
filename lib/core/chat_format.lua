-- Pure text cleaning, emote extraction, word wrapping, search matching, and Discord row builder.

local fmt = {}

local DEFAULT_GROUP_MINUTES = 5
local MONTH_NAMES = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

function fmt.trim(s)
    if type(s) ~= "string" then return "" end
    return s:gsub("^%s*(.-)%s*$", "%1")
end

function fmt.normalizeKey(name)
    return fmt.trim(name):lower()
end

local function formatDateLabel(dateStr)
    if type(dateStr) ~= "string" then return "" end
    local _, m, d = dateStr:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    local mn, dn = tonumber(m), tonumber(d)
    if mn == nil or dn == nil or MONTH_NAMES[mn] == nil then return dateStr end
    return MONTH_NAMES[mn] .. " " .. tostring(dn)
end

-- Color tags = 0 width; |g<id>; emotes = 3 chars.
local function visualLength(str)
    if type(str) ~= "string" then return 0 end
    local vis = str:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|g%d+;", "XXX")
    return #vis
end

local function sanitizeColorHex(hex)
    if type(hex) ~= "string" then return nil end
    local clean = hex:gsub("^#", ""):gsub("^|c", "")
    if clean:match("^%x%x%x%x%x%x%x%x$") then return clean end
    if clean:match("^%x%x%x%x%x%x$") then return "FF" .. clean end
    return nil
end

-- Cleans chat markup, resolves |i item links with grade colors, preserves |g emotes.
function fmt.cleanMessage(message, itemLookup)
    if type(message) ~= "string" then return "" end
    local cleaned = message:gsub("@@", "@"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")

    for _ = 1, 10 do
        local beginIdx = string.find(cleaned, "|i", 1, true)
        if not beginIdx then break end
        local _, endIdx = string.find(cleaned, "0;", beginIdx, true)
        if not endIdx then break end

        local itemId = tonumber(string.sub(cleaned, beginIdx, endIdx):match("^|i(%d+)"))
        local replacement = "[Item]"
        if itemId ~= nil and type(itemLookup) == "function" then
            local ok, itemName, gradeHex = pcall(itemLookup, itemId)
            if ok and type(itemName) == "string" and itemName ~= "" then
                local hex8 = sanitizeColorHex(gradeHex)
                replacement = hex8 and ("|c" .. hex8 .. "[" .. itemName .. "]|r") or ("[" .. itemName .. "]")
            end
        end
        cleaned = string.sub(cleaned, 1, beginIdx - 1) .. replacement .. string.sub(cleaned, endIdx + 1)
    end
    return fmt.trim(cleaned:gsub("\r\n", "\n"):gsub("\r", "\n"))
end

-- Strips color tags while preserving |g<id>; emotes for notifications.
function fmt.notifyPreview(text)
    if type(text) ~= "string" then return "" end
    return fmt.trim(text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\r\n]+", " "):gsub("%s+", " "))
end

function fmt.extractEmotes(text)
    local found = {}
    if type(text) ~= "string" or text == "" then return found end
    for tag in string.gmatch(text, "|g%d+;") do table.insert(found, tag) end
    return found
end

function fmt.isEmoteAvatar(val)
    return type(val) == "string" and val:match("^|g%d+;$") ~= nil
end

function fmt.getImageAvatarFilename(val)
    if type(val) ~= "string" then return nil end
    local name = val:match("^img:(.+)$")
    if name == nil or name:find("[/\\]") or name:find("%.%.", 1, true) then return nil end
    local lower = name:lower()
    if not (lower:match("^[%w%._%-]+%.png$") or lower:match("^[%w%._%-]+%.jpe?g$") or lower:match("^[%w%._%-]+%.tga$") or lower:match("^[%w%._%-]+%.dds$")) then
        return nil
    end
    return name
end

function fmt.isImageAvatar(val)
    return fmt.getImageAvatarFilename(val) ~= nil
end

function fmt.isValidAvatar(val)
    return fmt.isEmoteAvatar(val) or fmt.isImageAvatar(val)
end

function fmt.normalizeImageAvatar(input)
    local s = fmt.trim(input)
    if s == "" then return nil end
    s = s:gsub("^img:", "")
    if not s:find("%.") then s = s .. ".png" end
    local tag = "img:" .. s
    return fmt.isImageAvatar(tag) and tag or nil
end

function fmt.matchesQuery(tab, query)
    if type(query) ~= "string" then return true end
    local q = fmt.trim(query):lower()
    if q == "" then return true end
    if tab == nil then return false end
    if type(tab.name) == "string" and string.find(tab.name:lower(), q, 1, true) ~= nil then return true end
    if type(tab.messages) == "table" then
        for i = #tab.messages, 1, -1 do
            local m = tab.messages[i]
            if type(m) == "table" and type(m.text) == "string" then
                local plain = m.text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):lower()
                if string.find(plain, q, 1, true) ~= nil then return true end
            end
        end
    end
    return false
end

local function pushLongWord(lines, word, limit, measureFn, maxPx)
    if measureFn and maxPx then
        local cur = ""
        for i = 1, #word do
            local ch = string.sub(word, i, i)
            local cand = cur .. ch
            local w = measureFn(cand)
            if cur ~= "" and w ~= nil and w > maxPx then
                table.insert(lines, cur)
                cur = ch
            else
                cur = cand
            end
        end
        return cur, visualLength(cur)
    end
    local pos = 1
    while pos <= #word do
        local chunk = string.sub(word, pos, pos + limit - 1)
        if pos + limit - 1 < #word then
            table.insert(lines, chunk)
        else
            return chunk, #chunk
        end
        pos = pos + limit
    end
    return "", 0
end

local function fitsWidth(str, visLen, limit, measureFn, maxPx)
    if measureFn and maxPx then
        local w = measureFn(str)
        if w ~= nil then return w <= maxPx end
    end
    return visLen <= limit
end

local function wrapParagraph(lines, paragraph, limit, measureFn, maxPx)
    if paragraph == "" then table.insert(lines, ""); return end
    local usePx = (type(measureFn) == "function" and type(maxPx) == "number" and maxPx > 0)
    local mFn = usePx and measureFn or nil
    local current, currentVis = "", 0
    for word in string.gmatch(paragraph, "%S+") do
        local wVis = visualLength(word)
        local hasMarkup = (string.find(word, "|", 1, true) ~= nil)
        if current ~= "" and fitsWidth(current .. " " .. word, currentVis + 1 + wVis, limit, mFn, maxPx) then
            current, currentVis = current .. " " .. word, currentVis + 1 + wVis
        else
            if current ~= "" then table.insert(lines, current) end
            if hasMarkup or fitsWidth(word, wVis, limit, mFn, maxPx) then
                current, currentVis = word, wVis
            else
                current, currentVis = pushLongWord(lines, word, limit, mFn, maxPx)
            end
        end
    end
    if current ~= "" then table.insert(lines, current) end
end

-- Pixel-accurate word wrap when measureFn + maxPx are provided; visual-length fallback otherwise.
function fmt.wrapText(text, maxChars, measureFn, maxPx)
    local limit = math.max(10, tonumber(maxChars) or 45)
    if type(text) ~= "string" or text == "" then return { "" } end

    local lines, startPos, len = {}, 1, #text
    while startPos <= len do
        local nlPos = string.find(text, "\n", startPos, true)
        local paragraph = nlPos and string.sub(text, startPos, nlPos - 1) or string.sub(text, startPos)
        startPos = nlPos and (nlPos + 1) or (len + 1)
        wrapParagraph(lines, paragraph, limit, measureFn, maxPx)
    end
    if #lines == 0 then lines[1] = "" end
    return lines
end

local function parseTimeMinutes(timeStr)
    if type(timeStr) ~= "string" then return nil end
    local h, m = timeStr:match("^(%d%d?):(%d%d)$")
    h, m = tonumber(h), tonumber(m)
    if h == nil or m == nil or h < 0 or h > 23 or m < 0 or m > 59 then return nil end
    return h * 60 + m
end

local function isWithinGroupWindow(startMin, startDate, curMin, curDate, windowMins)
    if startMin == nil or curMin == nil then return false end
    local diff, rolled = curMin - startMin, false
    if diff < 0 then diff = diff + 1440; rolled = true end
    if diff > windowMins then return false end
    if type(startDate) == "string" and startDate ~= "" and type(curDate) == "string" and curDate ~= "" then
        if startDate ~= curDate and not rolled then return false end
    end
    return true
end

-- Builds Discord-style visual rows (date, new, header, body).
function fmt.buildDisplayLines(tab, showTimestamps, maxChars, groupMinutes, measureFn, maxPx)
    local rows = {}
    if tab == nil or type(tab.messages) ~= "table" then return rows end

    local windowMins = tonumber(groupMinutes)
    if windowMins == nil or windowMins < 0 then windowMins = DEFAULT_GROUP_MINUTES end

    local prevDir, prevDate, gStartMin, gStartDate, gStartTime = nil, nil, nil, nil, nil
    local newMarkerIdx = tonumber(tab.newMarkerIndex)

    for idx, msg in ipairs(tab.messages) do
        local dir = msg.direction == "out" and "out" or "in"
        local rawTime = type(msg.time) == "string" and msg.time or ""
        local curMin = parseTimeMinutes(rawTime)
        local curDate = (type(msg.date) == "string" and msg.date ~= "") and msg.date or nil
        local insertedDiv = false

        if curDate ~= nil and prevDate ~= nil and curDate ~= prevDate then
            table.insert(rows, { kind = "date", label = formatDateLabel(curDate) })
            insertedDiv = true
        end
        if newMarkerIdx ~= nil and idx == newMarkerIdx then
            table.insert(rows, { kind = "new", label = "NEW" })
            insertedDiv = true
        end

        local needHeader = insertedDiv or (prevDir ~= dir)
            or (curMin ~= nil and gStartMin ~= nil and not isWithinGroupWindow(gStartMin, gStartDate, curMin, curDate, windowMins))
            or (curMin == nil and showTimestamps and rawTime ~= gStartTime)

        if needHeader then
            table.insert(rows, {
                kind = "header",
                sender = dir == "out" and "You" or (msg.sender or tab.name or "Unknown"),
                time = showTimestamps and rawTime or "",
                direction = dir,
            })
            gStartMin, gStartDate, gStartTime = curMin, curDate, rawTime
        end

        for _, line in ipairs(fmt.wrapText(msg.text or "", maxChars, measureFn, maxPx)) do
            table.insert(rows, { kind = "body", text = line, direction = dir, hasEmote = (string.find(line, "|g%d+;") ~= nil) })
        end
        prevDir = dir
        if curDate ~= nil then prevDate = curDate end
    end
    return rows
end

return fmt
