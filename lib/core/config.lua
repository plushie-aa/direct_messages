-- Settings/history persistence (.data/), emote harvesting, time formatting, and game API lookups.

local api = require("api")
local storeLib = require("direct_messages/lib/core/store")
local themes = require("direct_messages/lib/core/themes")

local config = {}

local SETTINGS_FILE = "direct_messages/.data/settings.lua"
local HISTORY_FILE = "direct_messages/.data/history.lua"
local AVATAR_INDEX_FILE = "direct_messages/.data/avatars/index.lua"

local GRADE_HEX = {
    [0] = "9E9E9E", [1] = "FFFFFF", [2] = "3BD252", [3] = "4C9CFF",
    [4] = "B06CFF", [5] = "E5B84B", [6] = "FF9E3B", [7] = "FF5B5B",
    [8] = "FF7A3B", [9] = "78D6FF", [10] = "D878FF", [11] = "FF4D79", [12] = "FFE46B",
}

local DEFAULT_SETTINGS = {
    saveHistory = true, openOnWhisper = false, soundOnWhisper = true, soundKey = "alert",
    showTimestamps = true, captureOutgoing = true, showLauncher = true,
    closeOnEscape = true, markReadOnReply = true,
    notifyOnWhisper = true, notifyWhen = "closed", notifyShowPreview = true,
    notifyDuration = 5, notifyWidth = 260, notifyFontSize = 11, notifyOpacity = 95,
    notifyAnchor = "topright", combatMode = "off", theme = "default",
    opacity = 95, fontSize = 11, groupSpacing = 4, groupMinutes = 5,
    winWidth = 510, winHeight = 320, sidebarWidth = 148, maxMessages = 100, maxTabs = 50,
    cantReadTranslate = true, debugMode = false,
}

local OPTIONAL_SETTING_KEYS = {
    windowPos = true, launcherPos = true, notifyPos = true,
    selfAvatar = true, knownEmotes = true, knownImages = true,
}

config.DEFAULT_KNOWN_EMOTES = { "|g1929;", "|g150;" }

local cachedCharName = nil
local avatarMeta = {}

function config.resetPlayerCache()
    cachedCharName = nil
end

function config.getAvatarMeta()
    return avatarMeta
end

function config.normalizeKnownEmotes(list)
    local out, seen = {}, {}
    local function addTag(tag)
        if type(tag) == "string" and tag:match("^|g%d+;$") and not seen[tag] and #out < 48 then
            seen[tag] = true
            table.insert(out, tag)
        end
    end
    if type(list) == "table" then
        for _, tag in ipairs(list) do addTag(tag) end
    end
    for _, tag in ipairs(config.DEFAULT_KNOWN_EMOTES) do addTag(tag) end
    return out
end

local function safeRead(path)
    if not (api.File and api.File.Read) then return nil end
    local ok, data = pcall(api.File.Read, api.File, path)
    return ok and data or nil
end

local function safeWrite(path, data)
    if data == nil or not (api.File and api.File.Write) then return false end
    return pcall(api.File.Write, api.File, path, data)
end

function config.normalizeKnownImages(list)
    local out, seen = {}, {}
    avatarMeta = {}
    local function addImg(val)
        local norm = storeLib.isImageAvatar(val) and val or storeLib.normalizeImageAvatar(val)
        if norm ~= nil and not seen[norm] and #out < 48 then
            seen[norm] = true
            table.insert(out, norm)
        end
    end
    local idxList = safeRead(AVATAR_INDEX_FILE)
    if type(idxList) == "table" then
        for _, entry in ipairs(idxList) do
            if type(entry) == "table" and type(entry.file) == "string" then
                addImg(entry.file)
                local fname = storeLib.getImageAvatarFilename("img:" .. entry.file)
                if fname ~= nil then
                    avatarMeta[fname] = {
                        cache = type(entry.cache) == "string" and entry.cache or nil,
                        w = tonumber(entry.w),
                        h = tonumber(entry.h),
                    }
                end
            else
                addImg(entry)
            end
        end
    end
    if type(list) == "table" then
        for _, val in ipairs(list) do addImg(val) end
    end
    return out
end

local function clampByte(v, fallback)
    local n = tonumber(v)
    if n == nil then return fallback end
    n = math.floor(n + 0.5)
    if n < 0 then return 0 elseif n > 255 then return 255 end
    return n
end

local function normalizePos(pos)
    if type(pos) ~= "table" then return nil end
    local x, y = tonumber(pos.x), tonumber(pos.y)
    if x == nil or y == nil then return nil end
    return { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
end

function config.loadSettings()
    local raw = safeRead(SETTINGS_FILE)
    local merged = {}
    for k, v in pairs(DEFAULT_SETTINGS) do merged[k] = v end
    merged.colors = themes.copyPreset("default")

    local existed = (type(raw) == "table")
    if existed then
        for k, v in pairs(raw) do
            if k == "colors" and type(v) == "table" then
                for ck, cv in pairs(v) do
                    if merged.colors[ck] ~= nil and type(cv) == "table" then
                        merged.colors[ck] = {
                            r = clampByte(cv.r, merged.colors[ck].r),
                            g = clampByte(cv.g, merged.colors[ck].g),
                            b = clampByte(cv.b, merged.colors[ck].b),
                        }
                    end
                end
            elseif DEFAULT_SETTINGS[k] ~= nil then
                if type(v) == type(DEFAULT_SETTINGS[k]) then
                    merged[k] = v
                end
            elseif k == "windowPos" or k == "launcherPos" or k == "notifyPos" then
                merged[k] = normalizePos(v)
            elseif k == "selfAvatar" then
                merged[k] = storeLib.isValidAvatar(v) and v or nil
            elseif OPTIONAL_SETTING_KEYS[k] then
                merged[k] = v
            end
        end
    end
    merged.knownEmotes = config.normalizeKnownEmotes(merged.knownEmotes)
    merged.knownImages = config.normalizeKnownImages(merged.knownImages)
    if not existed then
        safeWrite(SETTINGS_FILE, merged)
    end
    return merged
end

function config.saveSettings(settings)
    if settings ~= nil then safeWrite(SETTINGS_FILE, settings) end
end

function config.readHistory()
    local raw = safeRead(HISTORY_FILE)
    return type(raw) == "table" and raw or {}
end

function config.writeHistory(historyTable)
    if type(historyTable) == "table" then safeWrite(HISTORY_FILE, historyTable) end
end

function config.recordKnownEmotes(settings, text)
    if settings == nil or type(text) ~= "string" or text == "" then return false end
    local found = storeLib.extractEmotes(text)
    if #found == 0 then return false end
    if type(settings.knownEmotes) ~= "table" then
        settings.knownEmotes = config.normalizeKnownEmotes(nil)
    end
    local seen = {}
    for _, tag in ipairs(settings.knownEmotes) do seen[tag] = true end
    local changed = false
    for _, tag in ipairs(found) do
        if not seen[tag] then
            seen[tag] = true
            table.insert(settings.knownEmotes, 1, tag)
            changed = true
        end
    end
    while #settings.knownEmotes > 48 do table.remove(settings.knownEmotes) end
    return changed
end

function config.recordKnownImage(settings, imageVal)
    if settings == nil then return false end
    local tag = storeLib.isImageAvatar(imageVal) and imageVal or storeLib.normalizeImageAvatar(imageVal)
    if tag == nil then return false end
    if type(settings.knownImages) ~= "table" then
        settings.knownImages = config.normalizeKnownImages(nil)
    end
    for _, existing in ipairs(settings.knownImages) do
        if existing == tag then return false end
    end
    table.insert(settings.knownImages, 1, tag)
    while #settings.knownImages > 48 do table.remove(settings.knownImages) end
    return true
end

function config.removeKnownImage(settings, imageVal)
    if settings == nil or type(settings.knownImages) ~= "table" then return false end
    for i, existing in ipairs(settings.knownImages) do
        if existing == imageVal then
            table.remove(settings.knownImages, i)
            return true
        end
    end
    return false
end

function config.harvestHistoryEmotes(settings, dmStore)
    if dmStore == nil or settings == nil then return false end
    local changed = false
    if storeLib.isImageAvatar(settings.selfAvatar) and config.recordKnownImage(settings, settings.selfAvatar) then
        changed = true
    end
    for _, tab in ipairs(dmStore:getOrderedTabs()) do
        if storeLib.isImageAvatar(tab.avatar) then
            if config.recordKnownImage(settings, tab.avatar) then changed = true end
        elseif storeLib.isEmoteAvatar(tab.avatar) then
            if config.recordKnownEmotes(settings, tab.avatar) then changed = true end
        end
        for _, m in ipairs(tab.messages or {}) do
            if type(m.text) == "string" and string.find(m.text, "|g", 1, true) and config.recordKnownEmotes(settings, m.text) then
                changed = true
            end
        end
    end
    return changed
end

function config.getPlayerUnitId()
    if api.Unit and api.Unit.GetUnitId then
        local id = api.Unit:GetUnitId("player")
        if id ~= nil then return id end
    end
    return nil
end

function config.getPlayerName()
    if cachedCharName ~= nil and cachedCharName ~= "" then return cachedCharName end
    local unitId = config.getPlayerUnitId()
    if unitId ~= nil and api.Unit and api.Unit.GetUnitNameById then
        local name = api.Unit:GetUnitNameById(unitId)
        if type(name) == "string" and name ~= "" then cachedCharName = name; return name end
    end
    if api.Unit and api.Unit.UnitName then
        local name = api.Unit:UnitName("player")
        if type(name) == "string" and name ~= "" then cachedCharName = name; return name end
    end
    return nil
end

local function twoDigits(n)
    local num = tonumber(n)
    if num == nil then return "00" end
    num = math.floor(num)
    return (num < 10 and "0" or "") .. tostring(num)
end

function config.getDateTimeStrings()
    if api.Time and api.Time.GetLocalTime and api.Time.TimeToDate then
        local rawTime = api.Time:GetLocalTime()
        if rawTime ~= nil then
            local d = api.Time:TimeToDate(rawTime)
            if type(d) == "table" then
                local hour = d.hour or d.hours or d.wHour or d.tm_hour
                local minute = d.minute or d.min or d.minutes or d.wMinute or d.tm_min
                local year = d.year or d.years or d.wYear or d.tm_year
                local month = d.month or d.mon or d.months or d.wMonth or d.tm_mon
                local day = d.day or d.mday or d.wDay or d.dayOfMonth or d.tm_mday
                if hour ~= nil and minute ~= nil then
                    local dateStr = nil
                    local yNum = tonumber(year)
                    if yNum ~= nil and month ~= nil and day ~= nil then
                        if yNum < 100 then yNum = yNum + 2000 end
                        dateStr = tostring(math.floor(yNum)) .. "-" .. twoDigits(month) .. "-" .. twoDigits(day)
                    end
                    return twoDigits(hour) .. ":" .. twoDigits(minute), dateStr
                end
            end
        end
    end
    if os and os.date then
        local t = os.date("%H:%M")
        local d = os.date("%Y-%m-%d")
        if type(t) == "string" then return t, type(d) == "string" and d or nil end
    end
    return "", nil
end

function config.lookupItemInfo(itemId)
    if api.Item and api.Item.GetItemInfoByType then
        local info = api.Item:GetItemInfoByType(itemId)
        if type(info) == "table" and type(info.name) == "string" then
            local gradeHex = (type(info.gradeColor) == "string" and info.gradeColor ~= "") and info.gradeColor or GRADE_HEX[tonumber(info.itemGrade)]
            return info.name, gradeHex
        end
    end
    return nil, nil
end

return config
