-- UI action handlers, context menu dispatcher, sidebar grouping, and test notifications.

local api = require("api")
local config = require("direct_messages/lib/core/config")
local storeLib = require("direct_messages/lib/core/store")
local themes = require("direct_messages/lib/core/themes")

local controller = {}

local NOTIFY_ANCHORS = { "topright", "topleft", "topcenter", "bottomright", "bottomleft" }
local NOTIFY_MODES = { closed = "background", background = "always", always = "closed" }
local COMBAT_MODES = { off = "fade", fade = "hide", hide = "off" }

function controller.buildSidebarEntries(ordered, activeTab, searchQuery, onlineFriends)
    local unreadEntries, pinnedEntries, readEntries = {}, {}, {}
    local normQuery = (type(searchQuery) == "string" and searchQuery ~= "") and storeLib.trim(searchQuery):lower() or ""
    local hasQuery = (normQuery ~= "")
    local activeKey = activeTab ~= nil and activeTab.key or nil
    for _, tab in ipairs(ordered) do
        if (not hasQuery) or storeLib.matchesQuery(tab, nil, normQuery) then
            local isSelected = (activeKey ~= nil and tab.key == activeKey)
            local unread, isMuted, isPinned = tab.unread or 0, tab.muted == true, tab.pinned == true
            local entry = {
                key = tab.key, name = tab.name, unread = unread, pinned = isPinned, muted = isMuted,
                color = tab.color, avatar = tab.avatar, online = onlineFriends[tab.key] == true,
                selected = isSelected, hasDividerAfter = false,
            }
            if unread > 0 and (not isSelected) and (not isMuted) then table.insert(unreadEntries, entry)
            elseif isPinned then table.insert(pinnedEntries, entry)
            else table.insert(readEntries, entry) end
        end
    end
    if #unreadEntries > 0 and (#pinnedEntries > 0 or #readEntries > 0) then unreadEntries[#unreadEntries].hasDividerAfter = true end
    if #pinnedEntries > 0 and #readEntries > 0 then pinnedEntries[#pinnedEntries].hasDividerAfter = true end

    local out = {}
    for _, list in ipairs({ unreadEntries, pinnedEntries, readEntries }) do
        for _, entry in ipairs(list) do table.insert(out, entry) end
    end
    return out
end

local function handleContextAction(ctx, actionId, key, name)
    ctx.resetConfirmations()
    local s, dmUI, settings = ctx.ensureStore(), ctx.getUI(), ctx.getSettings()
    if actionId == "pin" then
        s:togglePin(key); ctx.saveHistory(); ctx.refreshUI()
    elseif actionId == "mute" then
        s:toggleMute(key); ctx.saveHistory(); ctx.refreshUI()
    elseif actionId == "color" then
        local tab = s:getTab(key)
        if tab ~= nil and dmUI ~= nil then
            local defIn = (settings and settings.colors and settings.colors.incoming) or themes.PRESETS.default.incoming
            dmUI:openPersonColorPicker(key, tab.name, tab.color, defIn)
        end
    elseif actionId == "avatar" then
        local tab = s:getTab(key)
        if tab ~= nil and dmUI ~= nil then
            dmUI:openAvatarPicker(key, tab.name, tab.avatar, settings and settings.knownEmotes or config.DEFAULT_KNOWN_EMOTES, settings and settings.knownImages or {})
        end
    elseif actionId == "party" or actionId == "raid" then
        if name and api.Team and api.Team.InviteToTeam then
            pcall(api.Team.InviteToTeam, api.Team, name, actionId == "party")
            api.Log:Info("[Direct Messages] Invited " .. tostring(name) .. " to " .. actionId .. ".")
        end
    elseif actionId == "read" then
        local tab = s:getTab(key)
        if tab ~= nil and (tab.unread or 0) > 0 then s:markTabRead(key) else s:markTabUnread(key) end
        ctx.saveHistory(); ctx.refreshUI()
    elseif actionId == "clear" then
        s:clearTab(key); ctx.saveHistory(); ctx.refreshUI()
    elseif actionId == "close" and s:closeTab(key) then
        ctx.saveHistory(); ctx.refreshUI()
        if dmUI ~= nil then dmUI:scrollToBottom() end
    end
end

function controller.createUIHandlers(ctx)
    local testNotifyIdx = 0

    local function showNextTestNotification()
        local dmUI, settings = ctx.getUI(), ctx.getSettings()
        if dmUI == nil or settings == nil then return end
        local samples = {
            { name = config.getPlayerName() or "Plushie", msg = "This is a sample DM notification with emotes! |g1929; |g150;", avatar = "|g1929;", color = { r = 230, g = 148, b = 250 } },
            { name = "Guildmate", msg = "Stacked notification #2 - multiple whispers stack cleanly!", avatar = "|g150;", color = { r = 122, g = 199, b = 255 } },
            { name = "Raid Lead", msg = "Stacked notification #3! Shift+Drag any card to reposition.", avatar = nil, color = { r = 255, g = 186, b = 104 } },
        }
        testNotifyIdx = (testNotifyIdx % #samples) + 1
        local sample = samples[testNotifyIdx]
        local preview = (settings.notifyShowPreview ~= false) and storeLib.notifyPreview(sample.msg) or "New whisper"
        dmUI:showNotification(nil, sample.name, preview, { color = sample.color, avatar = sample.avatar })
    end

    return {
        onOpened = function()
            ctx.resetConfirmations()
            if ctx.ensureStore():markActiveRead() then ctx.saveHistory() end
            ctx.refreshUI()
            local dmUI = ctx.getUI()
            if dmUI ~= nil then dmUI:scrollToBottom() end
        end,
        onClosed = ctx.resetConfirmations,
        onSettingsClosed = ctx.resetConfirmations,
        onWindowMoved = function(x, y)
            local s = ctx.getSettings()
            if s and (type(s.windowPos) ~= "table" or s.windowPos.x ~= x or s.windowPos.y ~= y) then
                s.windowPos = { x = x, y = y }; ctx.saveSettings()
            end
        end,
        onLauncherMoved = function(x, y)
            local s = ctx.getSettings()
            if s and (type(s.launcherPos) ~= "table" or s.launcherPos.x ~= x or s.launcherPos.y ~= y) then
                s.launcherPos = { x = x, y = y }; ctx.saveSettings()
            end
        end,
        onNotificationMoved = function(x, y)
            local s = ctx.getSettings()
            if s and (type(s.notifyPos) ~= "table" or s.notifyPos.x ~= x or s.notifyPos.y ~= y) then
                s.notifyPos = { x = x, y = y }; ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI()
            end
        end,
        onResetPositions = function()
            local s = ctx.getSettings()
            if s then s.windowPos, s.launcherPos, s.notifyPos = nil, nil, nil; ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI() end
        end,
        onSelectTab = function(key)
            ctx.resetConfirmations()
            local s = ctx.ensureStore()
            local prevKey = s.activeKey
            local target = s:getTab(key)
            local hadUnread = target ~= nil and (target.unread or 0) > 0
            s:selectTab(key)
            if prevKey ~= s.activeKey or hadUnread then ctx.saveHistory() end
            ctx.refreshUI()
            local dmUI = ctx.getUI()
            if dmUI ~= nil then dmUI:scrollToBottom() end
        end,
        onCloseTab = function(key)
            ctx.resetConfirmations()
            if ctx.ensureStore():closeTab(key) then
                ctx.saveHistory(); ctx.refreshUI()
                local dmUI = ctx.getUI()
                if dmUI ~= nil then dmUI:scrollToBottom() end
            end
        end,
        onContextAction = function(actionId, key, name) handleContextAction(ctx, actionId, key, name) end,
        onNotificationClicked = function(key)
            ctx.resetConfirmations()
            if key == nil then return end
            ctx.ensureStore():selectTab(key); ctx.saveHistory()
            local dmUI = ctx.getUI()
            if dmUI ~= nil then dmUI:show(); dmUI:scrollToBottom() end
        end,
        onMarkAllRead = function()
            ctx.resetConfirmations()
            if ctx.ensureStore():markAllRead() then ctx.saveHistory() end
            ctx.refreshUI()
        end,
        onCloseReadTabs = function()
            ctx.resetConfirmations()
            if ctx.ensureStore():closeReadTabs() > 0 then
                ctx.saveHistory(); ctx.refreshUI()
                local dmUI = ctx.getUI()
                if dmUI ~= nil then dmUI:scrollToBottom() end
            end
        end,
        onClearAllTabs = function()
            local s, dmUI = ctx.ensureStore(), ctx.getUI()
            if #(s:getOrderedTabs()) == 0 then return end
            if not ctx.isConfirmingClearAll() then
                ctx.setConfirmingClearAll(true)
                if dmUI ~= nil then dmUI:setClearAllConfirming(true) end
                return
            end
            ctx.resetConfirmations(); s:clearAll(); ctx.saveHistory(true); ctx.refreshUI()
        end,
        onToggleSetting = function(k)
            local settings = ctx.getSettings()
            if settings == nil then return end
            ctx.resetConfirmations(); settings[k] = not settings[k]; ctx.saveSettings()
            if k == "saveHistory" and settings.saveHistory then
                ctx.ensureStore()
                ctx.saveHistory()
            end
            ctx.applySettings(); ctx.refreshUI()
        end,
        onCycleCombatMode = function()
            local settings, dmUI = ctx.getSettings(), ctx.getUI()
            if settings == nil then return end
            ctx.resetConfirmations()
            settings.combatMode = COMBAT_MODES[settings.combatMode or "off"] or "off"
            ctx.saveSettings()
            if dmUI ~= nil then dmUI:setCombatState(ctx.isInCombat(), settings.combatMode) end
            ctx.applySettings(); ctx.refreshUI()
        end,
        onCycleSound = function()
            local settings, dmUI = ctx.getSettings(), ctx.getUI()
            if settings == nil then return end
            ctx.resetConfirmations()
            settings.soundKey = themes.nextSoundKey(settings.soundKey)
            ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI()
            if dmUI ~= nil then dmUI:playNotifySound(settings.soundKey) end
        end,
        onTestSound = function()
            local settings, dmUI = ctx.getSettings(), ctx.getUI()
            if dmUI ~= nil and settings ~= nil then dmUI:playNotifySound(settings.soundKey) end
        end,
        onCycleNotifyWhen = function()
            local settings = ctx.getSettings()
            if settings == nil then return end
            ctx.resetConfirmations()
            settings.notifyWhen = NOTIFY_MODES[settings.notifyWhen or "closed"] or "closed"
            ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI()
        end,
        onCycleNotifyAnchor = function()
            local settings, dmUI = ctx.getSettings(), ctx.getUI()
            if settings == nil then return end
            ctx.resetConfirmations()
            local nextAnchor = NOTIFY_ANCHORS[1]
            if type(settings.notifyPos) == "table" then
                settings.notifyPos = nil; nextAnchor = settings.notifyAnchor or NOTIFY_ANCHORS[1]
            else
                local cur = settings.notifyAnchor or NOTIFY_ANCHORS[1]
                for i, a in ipairs(NOTIFY_ANCHORS) do
                    if a == cur then nextAnchor = NOTIFY_ANCHORS[(i % #NOTIFY_ANCHORS) + 1]; break end
                end
            end
            settings.notifyAnchor = nextAnchor; ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI()
            if dmUI ~= nil then
                dmUI:layoutNotifications(settings)
                if dmUI:isNotificationVisible() then dmUI:refreshNotificationTimer()
                else
                    local preview = settings.notifyShowPreview ~= false and "Preview position updated! Shift+Drag to place anywhere." or "New whisper"
                    dmUI:showNotification(nil, config.getPlayerName() or "Direct Messages", preview)
                end
            end
        end,
        onSearchChanged = function(q) ctx.setSearchQuery(type(q) == "string" and q or ""); ctx.refreshUI() end,
        onSetPersonColor = function(key, rgb)
            -- Live preview only; disk write is deferred until the color picker closes.
            if ctx.ensureStore():setTabColor(key, rgb) then ctx.refreshUI() end
        end,
        onPersonColorCommitted = function() ctx.saveHistory() end,
        onSetPersonAvatar = function(key, val)
            if storeLib.isImageAvatar(val) then ctx.learnImage(val)
            elseif storeLib.isEmoteAvatar(val) then ctx.learnEmotes(val) end
            if ctx.ensureStore():setTabAvatar(key, val) then ctx.saveHistory(); ctx.refreshUI() end
        end,
        onOpenSelfAvatar = function()
            local settings, dmUI = ctx.getSettings(), ctx.getUI()
            if dmUI ~= nil and settings ~= nil then
                dmUI:openSelfAvatarPicker(settings.selfAvatar, settings.knownEmotes or config.DEFAULT_KNOWN_EMOTES, settings.knownImages or {})
            end
        end,
        onOpenSelfColor = function()
            local settings, dmUI = ctx.getSettings(), ctx.getUI()
            if dmUI ~= nil and settings ~= nil then
                local defOut = themes.PRESETS.default.outgoing
                dmUI:openSelfColorPicker((settings.colors and settings.colors.outgoing) or defOut, defOut)
            end
        end,
        onSetSelfAvatar = function(val)
            local settings = ctx.getSettings()
            if settings == nil then return end
            if storeLib.isImageAvatar(val) then
                ctx.learnImage(val); settings.selfAvatar = val
            elseif storeLib.isEmoteAvatar(val) then
                ctx.learnEmotes(val); settings.selfAvatar = val
            elseif storeLib.isMarkAvatar(val) then
                settings.selfAvatar = val
            else
                settings.selfAvatar = nil
            end
            ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI()
        end,
        onRemoveKnownImage = function(imgVal) ctx.forgetImage(imgVal) end,
        onTestNotification = showNextTestNotification,
        onSetSetting = function(k, value)
            local settings, dmUI = ctx.getSettings(), ctx.getUI()
            if settings == nil then return end
            ctx.resetConfirmations(); settings[k] = value; ctx.saveSettings()
            if k == "maxMessages" or k == "maxTabs" then
                ctx.ensureStore():setLimits(settings.maxMessages, settings.maxTabs); ctx.saveHistory()
            end
            ctx.applySettings(); ctx.refreshUI()
            if dmUI ~= nil and dmUI:isNotificationVisible() and (k == "notifyDuration" or k == "notifyWidth" or k == "notifyFontSize" or k == "notifyOpacity") then
                dmUI:refreshNotificationTimer()
            end
        end,
        onApplyTheme = function(themeKey)
            local settings = ctx.getSettings()
            if settings == nil then return end
            ctx.resetConfirmations(); settings.theme = themeKey; settings.colors = themes.copyPreset(themeKey)
            ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI()
        end,
        onSetColor = function(colorKey, rgb)
            -- Live preview only; saveSettings is deferred until the color picker closes.
            local settings = ctx.getSettings()
            if settings == nil or type(rgb) ~= "table" then return end
            if type(settings.colors) ~= "table" then settings.colors = themes.copyPreset("default") end
            settings.theme = "custom"
            settings.colors[colorKey] = { r = tonumber(rgb.r) or 0, g = tonumber(rgb.g) or 0, b = tonumber(rgb.b) or 0 }
            ctx.applySettings(); ctx.refreshUI()
        end,
        onColorCommitted = function() ctx.saveSettings() end,
        onResetColors = function()
            local settings = ctx.getSettings()
            if settings == nil then return end
            ctx.resetConfirmations(); settings.theme = "default"; settings.colors = themes.copyPreset("default")
            ctx.saveSettings(); ctx.applySettings(); ctx.refreshUI()
        end,
    }
end

return controller
