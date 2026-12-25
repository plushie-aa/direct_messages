local api = require("api")
local cantRead = require("direct_messages/lib/core/cant_read")
local config = require("direct_messages/lib/core/config")
local localMarks = require("direct_messages/lib/core/local_marks")
local storeLib = require("direct_messages/lib/core/store")
local controller = require("direct_messages/lib/core/controller")
local uiLib = require("direct_messages/lib/ui/ui")
local W = require("direct_messages/lib/ui/widgets")

local strFind = string.find

local addon = {
    name = "direct messages",
    author = "Plushie",
    desc = "dm tabs for whispers",
    version = "0.5.0",
}

local CHAT_WHISPER_IN = -3
local CHAT_WHISPER_OUT = -4
local FRIEND_COL_NAME = 1
local FRIEND_COL_ONLINE = 6
local SETTINGS_SAVE_DELAY_MS = 1000
local HISTORY_SAVE_DELAY_MS = 5000

local settings, savedHistoryAll, dmStore, dmUI, eventsWindow = nil, nil, nil, nil, nil
local historyLoaded, inCombat, confirmingClearAll = false, false, false
local settingsDirty, historyDirty = false, false
local settingsSaveTimerMs, historySaveTimerMs = 0, 0
local onlineFriends, searchQuery = {}, ""
local cachedDisplayTab, cachedDisplayVersion, cachedDisplayKey, cachedDisplayLines = nil, nil, nil, nil

local ensureStore

local function flushSettings()
    if settings == nil then return end
    settingsDirty = false
    settingsSaveTimerMs = 0
    config.saveSettings(settings)
end

local function flushHistory()
    if settings == nil or not settings.saveHistory or dmStore == nil then
        historyDirty = false; historySaveTimerMs = 0
        return
    end
    local charName = config.getPlayerName()
    if charName == nil then return end
    if not historyLoaded then
        ensureStore()
        if not historyLoaded then return end
    end
    if type(savedHistoryAll) ~= "table" then savedHistoryAll = config.readHistory() end
    savedHistoryAll[charName] = dmStore:serialize()
    config.writeHistory(savedHistoryAll)
    historyDirty = false
    historySaveTimerMs = 0
end

local function saveSettings(immediate)
    if settings == nil then return end
    if immediate then flushSettings(); return end
    settingsDirty = true
    settingsSaveTimerMs = SETTINGS_SAVE_DELAY_MS
end

local function saveHistory(immediate)
    if settings == nil or not settings.saveHistory or dmStore == nil then return end
    if immediate then flushHistory(); return end
    historyDirty = true
    if historySaveTimerMs <= 0 then historySaveTimerMs = HISTORY_SAVE_DELAY_MS end
end

local function tickPendingSaves(dt)
    if not settingsDirty and not historyDirty then return end
    local step = tonumber(dt) or 16
    if step < 0 then step = 0 elseif step > 250 then step = 250 end
    if settingsDirty then
        settingsSaveTimerMs = settingsSaveTimerMs - step
        if settingsSaveTimerMs <= 0 then flushSettings() end
    end
    if historyDirty then
        historySaveTimerMs = historySaveTimerMs - step
        if historySaveTimerMs <= 0 then flushHistory() end
    end
end

local function learnEmotes(text, silent)
    if not config.recordKnownEmotes(settings, text) then return false end
    if not silent then saveSettings() end
    if dmUI ~= nil then dmUI:updateKnownEmotes(settings.knownEmotes) end
    return true
end

local function learnImage(imgVal, silent)
    if not config.recordKnownImage(settings, imgVal) then return false end
    if not silent then saveSettings() end
    if dmUI ~= nil then dmUI:updateKnownImages(settings.knownImages) end
    return true
end

local function forgetImage(imgVal)
    if not config.removeKnownImage(settings, imgVal) then return false end
    saveSettings()
    if dmUI ~= nil then dmUI:updateKnownImages(settings.knownImages) end
    return true
end

ensureStore = function()
    local charName = config.getPlayerName()
    if dmStore == nil then
        local savedForChar = nil
        if settings.saveHistory and charName ~= nil then
            savedHistoryAll = config.readHistory()
            savedForChar = savedHistoryAll[charName]
            historyLoaded = true
        end
        dmStore = storeLib.new(savedForChar, { maxMessages = settings.maxMessages, maxTabs = settings.maxTabs })
        return dmStore
    end
    if settings.saveHistory and not historyLoaded and charName ~= nil then
        savedHistoryAll = config.readHistory()
        historyLoaded = true
        local savedForChar = savedHistoryAll[charName]
        if type(savedForChar) == "table" then
            local opts = { maxMessages = settings.maxMessages, maxTabs = settings.maxTabs }
            if #(dmStore:getOrderedTabs()) == 0 then
                dmStore = storeLib.new(savedForChar, opts)
            else
                dmStore = storeLib.merge(savedForChar, dmStore, opts)
            end
            if config.harvestHistoryEmotes(settings, dmStore) then saveSettings() end
        end
    end
    return dmStore
end

local function resetConfirmations()
    if confirmingClearAll then
        confirmingClearAll = false
        if dmUI ~= nil then dmUI:setClearAllConfirming(false) end
    end
end

local function syncDebugChatEvent()
    if eventsWindow == nil then return end
    if settings ~= nil and settings.debugMode == true then
        if eventsWindow.RegisterEvent then eventsWindow:RegisterEvent("CHAT_MESSAGE") end
    else
        if eventsWindow.UnregisterEvent then eventsWindow:UnregisterEvent("CHAT_MESSAGE") end
    end
end

local function applySettings()
    if dmUI ~= nil and settings ~= nil then dmUI:applySettings(settings) end
    syncDebugChatEvent()
end

local function refreshUI()
    if dmUI == nil then return end
    local s = ensureStore()
    local totalUnread = s:getTotalUnread()
    if not dmUI:isVisible() then
        dmUI:updateUnreadBadge(totalUnread)
        return
    end
    local activeTab = s:getActiveTab()
    local displayLines = {}
    if activeTab ~= nil then
        local hasAnyAvatar = W.isRenderableAvatar(activeTab.avatar) or W.isRenderableAvatar(settings.selfAvatar)
        local bodyW = uiLib.getBodyWidth(settings.winWidth, settings.sidebarWidth, settings.fontSize, hasAnyAvatar)
        local maxPx = math.max(60, bodyW - 6)
        local charsPerLine = uiLib.getCharsPerLine(settings.winWidth, settings.sidebarWidth, settings.fontSize, hasAnyAvatar)
        local measureFn = dmUI:getTextMeasureFn()
        local showTrans = (settings.cantReadTranslate ~= false)
        local cacheKey = (settings.showTimestamps and "1" or "0")
            .. "|" .. tostring(settings.groupMinutes or 5)
            .. "|" .. tostring(settings.fontSize or 11)
            .. "|" .. tostring(maxPx)
            .. "|" .. tostring(charsPerLine)
            .. "|" .. (measureFn ~= nil and "1" or "0")
            .. "|" .. (showTrans and "1" or "0")
        if cachedDisplayTab == activeTab and cachedDisplayVersion == activeTab.version and cachedDisplayKey == cacheKey then
            displayLines = cachedDisplayLines
        else
            displayLines = storeLib.buildDisplayLines(
                activeTab, settings.showTimestamps, charsPerLine,
                settings.groupMinutes, measureFn, maxPx, settings.fontSize, showTrans
            )
            cachedDisplayTab, cachedDisplayVersion, cachedDisplayKey, cachedDisplayLines =
                activeTab, activeTab.version, cacheKey, displayLines
        end
    else
        cachedDisplayTab, cachedDisplayVersion, cachedDisplayKey, cachedDisplayLines = nil, nil, nil, nil
    end
    dmUI:draw({
        tabs = controller.buildSidebarEntries(s:getOrderedTabs(), activeTab, searchQuery, onlineFriends),
        activeTab = activeTab, displayLines = displayLines,
        totalUnread = totalUnread, settings = settings,
    })
end

local uiHandlers = controller.createUIHandlers({
    getSettings = function() return settings end,
    getUI = function() return dmUI end,
    isInCombat = function() return inCombat end,
    isConfirmingClearAll = function() return confirmingClearAll end,
    setConfirmingClearAll = function(v) confirmingClearAll = v end,
    setSearchQuery = function(q) searchQuery = q end,
    ensureStore = ensureStore,
    saveSettings = saveSettings,
    saveHistory = saveHistory,
    learnEmotes = learnEmotes,
    learnImage = learnImage,
    forgetImage = forgetImage,
    resetConfirmations = resetConfirmations,
    applySettings = applySettings,
    refreshUI = refreshUI,
})

local function DM_OnFriendListInfo(totalCount, startIndex, memberInfos)
    if type(memberInfos) ~= "table" then return end
    local seen, changed = {}, false
    for _, info in ipairs(memberInfos) do
        if type(info) == "table" and type(info[FRIEND_COL_NAME]) == "string" and info[FRIEND_COL_NAME] ~= "" then
            local key = storeLib.normalizeKey(info[FRIEND_COL_NAME])
            local nextOnline = (info[FRIEND_COL_ONLINE] == true)
            if onlineFriends[key] ~= nextOnline then
                onlineFriends[key] = nextOnline
                changed = true
            end
            seen[key] = true
        end
    end
    if tonumber(startIndex) == 0 and tonumber(totalCount) == #memberInfos then
        for key, wasOnline in pairs(onlineFriends) do
            if not seen[key] and wasOnline then
                onlineFriends[key] = false
                changed = true
            end
        end
    end
    if changed and dmUI ~= nil and dmUI:isVisible() then refreshUI() end
end

local function DM_OnAcquaintanceLogin(name)
    if type(name) ~= "string" or name == "" then return end
    local key = storeLib.normalizeKey(name)
    if onlineFriends[key] == true then return end
    onlineFriends[key] = true
    if dmUI ~= nil and dmUI:isVisible() and dmStore ~= nil and dmStore:getTab(key) ~= nil then
        refreshUI()
    end
end

local function DM_OnCombatStateChanged(arg1, arg2)
    local nextState = nil
    if type(arg1) == "boolean" then
        nextState = arg1
    elseif type(arg2) == "boolean" then
        local myId = config.getPlayerUnitId()
        if arg1 == "player" or (myId ~= nil and arg1 == myId) then nextState = arg2 end
    end
    if nextState == nil or nextState == inCombat then return end
    inCombat = nextState
    if dmUI ~= nil and settings ~= nil then dmUI:setCombatState(inCombat, settings.combatMode) end
end

local function cleanPeerName(raw)
    if type(raw) ~= "string" then return "" end
    local s = raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local linked = s:match("|k([^;]+);")
    if linked ~= nil then s = linked end
    return storeLib.trim(s)
end

local function lookupUnitName(unit)
    if unit == nil or not (api.Unit and api.Unit.GetUnitNameById) then return "" end
    local name = api.Unit:GetUnitNameById(unit)
    return type(name) == "string" and cleanPeerName(name) or ""
end

local function isSameNameKey(name, selfKey)
    return selfKey ~= "" and storeLib.normalizeKey(name) == selfKey
end

local function resolveWhisper(channelId, unit, playerName, speakerName, specifyName)
    if channelId ~= CHAT_WHISPER_IN and channelId ~= CHAT_WHISPER_OUT then return nil, "" end
    local selfKey = playerName and storeLib.normalizeKey(playerName) or ""
    local speaker = cleanPeerName(speakerName)
    local specify = cleanPeerName(specifyName)

    if channelId == CHAT_WHISPER_IN then
        if speaker ~= "" and isSameNameKey(speaker, selfKey) and specify ~= "" and not isSameNameKey(specify, selfKey) then
            return "out", specify
        end
        if speaker ~= "" and not isSameNameKey(speaker, selfKey) then return "in", speaker end
        if specify ~= "" and not isSameNameKey(specify, selfKey) then return "in", specify end
        local uName = lookupUnitName(unit)
        if uName ~= "" and not isSameNameKey(uName, selfKey) then return "in", uName end
    else
        if specify ~= "" and not isSameNameKey(specify, selfKey) then return "out", specify end
        if speaker ~= "" and not isSameNameKey(speaker, selfKey) then return "out", speaker end
        local uName = lookupUnitName(unit)
        if uName ~= "" and not isSameNameKey(uName, selfKey) then return "out", uName end
    end
    return nil, ""
end

local function notifyIncomingWhisper(tab, cleaned, isOpen, isViewingThisTab)
    local suppressed = inCombat and settings.combatMode == "hide"
    if tab.muted or suppressed then refreshUI(); return end

    if settings.openOnWhisper and dmUI ~= nil and not isOpen then dmUI:show() else refreshUI() end
    if settings.notifyOnWhisper and dmUI ~= nil then
        local when = settings.notifyWhen or "closed"
        local shouldNotify = (when == "always")
            or (when == "background" and not isViewingThisTab)
            or (when == "closed" and not isOpen and not settings.openOnWhisper)
        if shouldNotify then
            local preview = (settings.notifyShowPreview ~= false) and storeLib.notifyPreview(cleaned) or "New whisper"
            dmUI:showNotification(tab.key, tab.name, preview, { color = tab.color, avatar = tab.avatar })
        end
    end
    if settings.soundOnWhisper and dmUI ~= nil and not isViewingThisTab then
        dmUI:playNotifySound(settings.soundKey)
    end
end

local function isDebugEnabled()
    return settings ~= nil and settings.debugMode == true
end

local function formatArgs(...)
    local n = select("#", ...)
    local parts = {}
    for i = 1, n do
        parts[i] = tostring(i) .. "=" .. tostring(select(i, ...))
    end
    return table.concat(parts, " ")
end

local function onCantReadTranslation(sender, translated)
    if settings == nil or settings.cantReadTranslate == false then return end
    local s = ensureStore()
    local attached = s:attachTranslation(sender, translated)
    if isDebugEnabled() then
        api.Log:Info("[DM cant_read] attached=" .. tostring(attached) .. " sender=" .. tostring(sender) .. " text=" .. tostring(translated))
    end
    if attached then
        saveHistory()
        refreshUI()
    end
end

local function DM_OnChatMessage(channel, unit, isHostile, speakerName, message, speakerInChatBound, specifyName, ...)
    if isDebugEnabled() then
        api.Log:Info(
            "[DM raw] ch=" .. tostring(channel)
                .. " unit=" .. tostring(unit)
                .. " spk=" .. tostring(speakerName)
                .. " spec=" .. tostring(specifyName)
                .. " msg=" .. tostring(message)
        )
    end
    if type(message) ~= "string" or message == "" then return end

    if strFind(message, "|g", 1, true) ~= nil then
        learnEmotes(message)
        if dmUI ~= nil and dmUI:isCapturingAvatar() then
            local pName = config.getPlayerName()
            if pName == nil or speakerName == pName then
                local emotes = storeLib.extractEmotes(message)
                if #emotes > 0 then dmUI:receiveCapturedEmote(emotes[1]) end
            end
        end
    end
    if #message <= 15 and (message == "dmdebug" or storeLib.trim(message):lower() == "dmdebug") then
        local pName = config.getPlayerName()
        if pName ~= nil and cleanPeerName(speakerName):lower() == pName:lower() then
            if settings ~= nil then
                settings.debugMode = not settings.debugMode
                saveSettings()
                applySettings()
            end
            api.Log:Info("[Direct Messages] Debug mode " .. (isDebugEnabled() and "enabled" or "disabled") .. " (player=" .. tostring(pName) .. ").")
            return
        end
    end

    local channelId = tonumber(channel) or channel
    if channelId ~= CHAT_WHISPER_IN and channelId ~= CHAT_WHISPER_OUT then return end
    local playerName = config.getPlayerName()
    local direction, peerName = resolveWhisper(channelId, unit, playerName, speakerName, specifyName)
    if isDebugEnabled() then
        api.Log:Info("[DM resolved] dir=" .. tostring(direction) .. " peer=" .. tostring(peerName))
    end
    if direction == nil or peerName == "" then return end

    local s = ensureStore()
    local peerKey = storeLib.normalizeKey(peerName)
    if direction == "out" and not settings.captureOutgoing then
        if settings.markReadOnReply and s:markTabRead(peerKey) then
            if dmUI ~= nil then dmUI:dismissNotificationForPeer(peerKey) end
            saveHistory(); refreshUI()
        end
        return
    end

    local cleaned = storeLib.cleanMessage(message, config.lookupItemInfo)
    if cleaned == "" then return end

    local isOpen = dmUI ~= nil and dmUI:isVisible()
    local activeTab = s:getActiveTab()
    local isViewingThisTab = isOpen and activeTab ~= nil and activeTab.key == peerKey
    local timeStr, dateStr = config.getDateTimeStrings()
    local tab = s:addMessage(peerName, cleaned, { direction = direction, time = timeStr, date = dateStr, isViewing = isViewingThisTab })
    if tab == nil then return end

    if direction == "out" and settings.markReadOnReply then
        s:markTabRead(tab.key)
        if dmUI ~= nil then dmUI:dismissNotificationForPeer(tab.key) end
    end
    saveHistory()

    if direction == "in" then
        if settings.cantReadTranslate ~= false then cantRead.noteIncomingWhisper() end
        notifyIncomingWhisper(tab, cleaned, isOpen, isViewingThisTab)
    else
        refreshUI()
    end
end

local function DM_OnUpdate(dt)
    if dmUI ~= nil then dmUI:onUpdate(dt) end
    if cantRead.needsPoll() then cantRead.onUpdate(dt) end
    tickPendingSaves(dt)
end

local function createEventsWindow()
    local w = api.Interface:CreateEmptyWindow("directMessagesEvents", "UIParent")
    w:AddAnchor("TOPLEFT", "UIParent", 0, 0); w:SetExtent(1, 1)
    if w.SetCloseOnEscape then w:SetCloseOnEscape(false) end
    w:Show(true)
    w:SetHandler("OnEvent", function(_, event, ...)
        if event == "FRIENDLIST_INFO" then pcall(DM_OnFriendListInfo, ...)
        elseif event == "ACQUAINTANCE_LOGIN" then pcall(DM_OnAcquaintanceLogin, ...)
        elseif event == "UNIT_COMBAT_STATE_CHANGED" then pcall(DM_OnCombatStateChanged, ...)
        elseif event == "CHAT_MESSAGE" and isDebugEnabled() then
            api.Log:Info("[DM evt] " .. formatArgs(...))
        end
    end)
    w:RegisterEvent("FRIENDLIST_INFO")
    w:RegisterEvent("ACQUAINTANCE_LOGIN")
    w:RegisterEvent("UNIT_COMBAT_STATE_CHANGED")
    return w
end

local function DM_OnLoad()
    if dmUI ~= nil then dmUI:free(); dmUI = nil end
    if eventsWindow ~= nil then api.Interface:Free(eventsWindow); eventsWindow = nil end

    config.resetPlayerCache()
    savedHistoryAll, dmStore, historyLoaded = nil, nil, false
    onlineFriends, inCombat, confirmingClearAll, searchQuery = {}, false, false, ""
    settingsDirty, historyDirty, settingsSaveTimerMs, historySaveTimerMs = false, false, 0, 0
    cachedDisplayTab, cachedDisplayVersion, cachedDisplayKey, cachedDisplayLines = nil, nil, nil, nil

    settings = config.loadSettings()
    W.setAvatarMeta(config.getAvatarMeta())
    localMarks.load()
    cantRead.init(onCantReadTranslation)
    dmUI = uiLib.create(uiHandlers, settings)
    ensureStore()
    if config.harvestHistoryEmotes(settings, dmStore) then saveSettings() end
    dmUI:updateKnownEmotes(settings.knownEmotes)
    dmUI:updateKnownImages(settings.knownImages)
    applySettings()
    refreshUI()

    eventsWindow = createEventsWindow()
    syncDebugChatEvent()
    api.On("CHAT_MESSAGE", DM_OnChatMessage)
    api.On("UPDATE", DM_OnUpdate)
end

local function DM_OnUnload()
    api.On("CHAT_MESSAGE", function() return end)
    api.On("UPDATE", function() return end)
    cantRead.unload()
    if eventsWindow ~= nil then api.Interface:Free(eventsWindow); eventsWindow = nil end
    if dmUI ~= nil then
        dmUI:free(); dmUI = nil
    end
    if historyDirty then flushHistory() end
    if settingsDirty then flushSettings() end
    config.resetPlayerCache()
    dmStore, historyLoaded, savedHistoryAll = nil, false, nil
    onlineFriends, inCombat, confirmingClearAll = {}, false, false
    cachedDisplayTab, cachedDisplayVersion, cachedDisplayKey, cachedDisplayLines = nil, nil, nil, nil
end

addon.OnLoad = DM_OnLoad
addon.OnUnload = DM_OnUnload
addon.OnSettingToggle = function() if dmUI ~= nil then dmUI:toggle() end end

return addon
