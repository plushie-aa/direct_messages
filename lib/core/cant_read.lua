-- Optional zero-edit companion bridge for the cant_read translation addon.
-- Completely dormant when cant_read is not installed; uses api.Log.Info hook
-- (zero race, zero disk I/O) with automatic fallback peek of translated_messages.

local api = require("api")

local cantRead = {}

local TRANSLATED_FILE = "cant_read/translated_messages"
local POLL_WINDOW_MS = 5000
local POLL_INTERVAL_MS = 50

local available = false
local base64Lib = nil
local onTranslation = nil

local hookInstalled = false
local hookActive = false
local origLogInfo = nil
local hookWrapper = nil

local pollRemainingMs = 0
local pollAccumMs = 0
local lastRawMsg = nil
local inDeliver = false

local function setField(tbl, key, val)
    tbl[key] = val
end

local function trim(s)
    if type(s) ~= "string" then return "" end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function deliver(sender, translated)
    if inDeliver or not hookActive or onTranslation == nil then return end
    local s = trim(sender)
    local t = trim(translated)
    if s == "" or t == "" then return end
    inDeliver = true
    pcall(onTranslation, s, t)
    inDeliver = false
end

local function tryInstallLogHook()
    if hookInstalled then
        hookActive = true
        return true
    end
    if api.Log == nil or type(api.Log.Info) ~= "function" then
        return false
    end
    local prev = api.Log.Info
    local wrapper = function(logSelf, msg, ...)
        if hookActive and type(msg) == "string" then
            local check = (msg:sub(1, 2) == "|c") and msg:sub(11) or msg
            if check:sub(1, 4) == " -> " then
                local sender, translated = check:match("^ %-> (.-) to you: (.+)$")
                if sender ~= nil and translated ~= nil then
                    deliver(sender, translated)
                end
            end
        end
        return prev(logSelf, msg, ...)
    end
    local ok = pcall(setField, api.Log, "Info", wrapper)
    if ok and api.Log.Info == wrapper then
        origLogInfo = prev
        hookWrapper = wrapper
        hookInstalled = true
        hookActive = true
        return true
    end
    return false
end

local function splitTripleSemi(str)
    local p1 = string.find(str, ";;;", 1, true)
    if p1 == nil then return nil end
    local p2 = string.find(str, ";;;", p1 + 3, true)
    if p2 == nil then return nil end
    return str:sub(1, p1 - 1), str:sub(p1 + 3, p2 - 1), str:sub(p2 + 3)
end

local function peekTranslatedFile()
    if not (api.File and api.File.Read) or base64Lib == nil then return end
    local ok, data = pcall(api.File.Read, api.File, TRANSLATED_FILE)
    if not ok or type(data) ~= "table" then return end
    local raw = data.chatMsg
    if type(raw) ~= "string" or raw == "" or raw == lastRawMsg then return end
    lastRawMsg = raw

    local ch, sender, encoded = splitTripleSemi(raw)
    if ch ~= "-3" or sender == nil or encoded == nil or encoded == "" then return end
    local okDec, decoded = pcall(base64Lib.decode, encoded)
    if okDec and type(decoded) == "string" and decoded ~= "" then
        deliver(sender, decoded)
    end
end

function cantRead.init(callback)
    onTranslation = callback
    pollRemainingMs = 0
    pollAccumMs = 0
    lastRawMsg = nil

    local ok, b64 = pcall(require, "cant_read/base64/rfc")
    if not ok or type(b64) ~= "table" or type(b64.decode) ~= "function" then
        available = false
        base64Lib = nil
        hookActive = false
        return false
    end

    available = true
    base64Lib = b64
    hookActive = true
    tryInstallLogHook()
    return true
end

function cantRead.isAvailable()
    return available == true
end

function cantRead.isUsingHook()
    return hookInstalled == true and hookActive == true
end

function cantRead.needsPoll()
    return available and (not hookInstalled) and pollRemainingMs > 0
end

function cantRead.noteIncomingWhisper()
    if not available or hookInstalled then return end
    pollRemainingMs = POLL_WINDOW_MS
    pollAccumMs = POLL_INTERVAL_MS
end

function cantRead.onUpdate(dt)
    if not available or hookInstalled or pollRemainingMs <= 0 then return end
    local step = tonumber(dt) or 16
    if step < 0 then step = 0 elseif step > 250 then step = 250 end
    pollRemainingMs = pollRemainingMs - step
    pollAccumMs = pollAccumMs + step
    if pollAccumMs >= POLL_INTERVAL_MS then
        pollAccumMs = 0
        peekTranslatedFile()
    end
end

function cantRead.unload()
    hookActive = false
    onTranslation = nil
    pollRemainingMs = 0
    pollAccumMs = 0
    lastRawMsg = nil
    if hookInstalled and api.Log ~= nil and api.Log.Info == hookWrapper and origLogInfo ~= nil then
        pcall(setField, api.Log, "Info", origLogInfo)
        hookInstalled = false
        origLogInfo = nil
        hookWrapper = nil
    end
end

return cantRead
