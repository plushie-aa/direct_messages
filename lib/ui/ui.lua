-- Direct Messages window coordinator wiring sidebar, chat pane, launcher, sound, menus, and popups.

local api = require("api")
local michaelClientLib = require("direct_messages/lib/vendor/michael_client")
local themes = require("direct_messages/lib/core/themes")
local settingsUILib = require("direct_messages/lib/ui/popups/settings_ui")
local colorPickerLib = require("direct_messages/lib/ui/popups/color_picker")
local avatarPickerLib = require("direct_messages/lib/ui/popups/avatar_picker")
local notificationsLib = require("direct_messages/lib/ui/notifications")
local sidebarLib = require("direct_messages/lib/ui/sidebar_pane")
local chatLib = require("direct_messages/lib/ui/chat_pane")
local launcherLib = require("direct_messages/lib/ui/launcher")
local soundLib = require("direct_messages/lib/ui/sound")
local W = require("direct_messages/lib/ui/widgets")

local ui = {}

local ADDON_MENU_TITLE = "Direct Messages"
local MENU_W = 114
local MENU_ITEM_H = 20

ui.getCharsPerLine = chatLib.getCharsPerLine
ui.getBodyWidth = chatLib.getBodyWidth

local function attachShiftDrag(self, target, win, onMoved)
    W.enableDrag(target, function()
        local shiftDown = api.Input and api.Input.IsShiftKeyDown and api.Input:IsShiftKeyDown() == true
        if not shiftDown then return end
        self:hideContextMenu()
        self.draggingMainWin = true
        win:StartMoving()
        api.Cursor:ClearCursor()
    end, function()
        if not self.draggingMainWin then return end
        self.draggingMainWin = false
        win:StopMovingOrSizing()
        api.Cursor:ClearCursor()
        local pos = W.getWidgetPos(win)
        if pos ~= nil then
            W.reanchor(win, "UIParent", pos.x, pos.y)
            if self.settingsUI ~= nil and self.settingsUI:isVisible() then self.settingsUI:anchorToDM() end
            if onMoved then onMoved(pos.x, pos.y) end
        end
    end)
end

local function buildContextMenus(self)
    self.contextMenu = W.createPopupMenu("directMessagesContextMenu", "dmCtx_", {
        { id = "pin", label = "Pin" }, { id = "mute", label = "Mute" },
        { id = "color", label = "Set Color" }, { id = "avatar", label = "Set Avatar" },
        { id = "party", label = "Invite Party" }, { id = "raid", label = "Invite Raid" },
        { id = "read", label = "Mark Read" }, { id = "clear", label = "Clear Chat" },
        { id = "close", label = "Close Tab" },
    }, MENU_W, MENU_ITEM_H, function(actionId)
        local key, name = self.contextTargetKey, self.contextTargetName
        self:hideContextMenu()
        if key ~= nil and self.handlers.onContextAction then self.handlers.onContextAction(actionId, key, name) end
    end, function() self:hideContextMenu() end)

    self.selfContextMenu = W.createPopupMenu("directMessagesSelfMenu", "dmSelfCtx_", {
        { id = "my_avatar", label = "Set My Avatar" },
        { id = "my_color",  label = "Set My Color" },
        { id = "peer_menu", label = "Chat Options" },
    }, MENU_W, MENU_ITEM_H, function(actionId)
        local peerEntry = self.chat and self.chat.activeTabEntry or nil
        self:hideContextMenu()
        if actionId == "my_avatar" and self.handlers.onOpenSelfAvatar then self.handlers.onOpenSelfAvatar()
        elseif actionId == "my_color" and self.handlers.onOpenSelfColor then self.handlers.onOpenSelfColor()
        elseif actionId == "peer_menu" and peerEntry ~= nil then self:openContextMenu(peerEntry) end
    end, function() self:hideContextMenu() end)
end

local function createMainWindow(self, settings, initW, initH)
    local win = api.Interface:CreateEmptyWindow("directMessagesWindow", "UIParent")
    win:SetExtent(initW, initH)
    local winPos = type(settings) == "table" and settings.windowPos or nil
    if type(winPos) == "table" and type(winPos.x) == "number" and type(winPos.y) == "number" then
        win:AddAnchor("TOPLEFT", "UIParent", winPos.x, winPos.y)
    else
        win:AddAnchor("CENTER", "UIParent", 0, 0)
    end
    if win.SetCloseOnEscape then win:SetCloseOnEscape(settings == nil or settings.closeOnEscape ~= false) end
    self.winEdges = W.createEdgeBorder(win, W.BORDER_DARK)
    local bodyInit = W.rgbToUnit(themes.PRESETS.default.windowBg, themes.PRESETS.default.windowBg, 0.96)
    self.winBodyBg = W.fillDrawable(win:CreateColorDrawable(bodyInit[1], bodyInit[2], bodyInit[3], bodyInit[4], "background"), win, 1)
    win:SetHandler("OnCloseByEsc", function()
        if self.lastSettings ~= nil and self.lastSettings.closeOnEscape == false then return end
        self:hide(); if self.handlers.onClosed then self.handlers.onClosed() end
    end)
    win:SetHandler("OnShow", function() self.winVisible = true end)
    win:SetHandler("OnHide", function() self.winVisible = false end)
    self.window = win
    return win
end

local function buildWrappedSettingsHandlers(self)
    local wrapped = {}
    for k, v in pairs(self.handlers) do wrapped[k] = v end
    wrapped.getColorPicker = function() return self:ensureColorPicker() end
    wrapped.onHideColorPicker = function() if self.colorPicker ~= nil then self.colorPicker:hide() end end
    wrapped.onSettingsClosed = function()
        self:syncSettingsButtonTone()
        if self.handlers.onSettingsClosed then self.handlers.onSettingsClosed() end
    end
    wrapped.onResetPositions = function()
        self:resetPositions()
        if self.handlers.onResetPositions then self.handlers.onResetPositions() end
    end
    return wrapped
end

local function prepareAvatarPicker(self)
    local ap = self:ensureAvatarPicker()
    if ap == nil then return nil end
    if self.colorPicker ~= nil then self.colorPicker:hide() end
    return ap
end

local UI = {}

function UI:applyLayout(winW, winH, sidebarW)
    winW = W.clamp(tonumber(winW) or 510, 380, 760)
    winH = W.clamp(tonumber(winH) or 320, 240, 560)
    sidebarW = math.min(W.clamp(tonumber(sidebarW) or 148, 110, 220), winW - 220)
    if self.winW == winW and self.winH == winH and self.sidebarW == sidebarW then return end

    self.winW, self.winH, self.sidebarW = winW, winH, sidebarW
    local bodyH = winH - W.PAD * 2
    local chatX = W.PAD + sidebarW + W.GAP
    local chatW = winW - chatX - W.PAD

    self.window:SetExtent(winW, winH)
    self.sidebar:layout(sidebarW, bodyH)
    self.chat:layout(self.window, chatX, chatW, bodyH)
    if self.settingsUI ~= nil and self.settingsUI:isVisible() then self.settingsUI:anchorToDM() end
end

function UI:openContextMenu(entry)
    if self.contextMenu == nil or entry == nil then return end
    if self.selfContextMenu ~= nil then self.selfContextMenu:Show(false) end
    self.contextTargetKey, self.contextTargetName = entry.key, entry.name
    local btns = self.contextMenu._buttons
    btns.pin._label:SetText(entry.pinned and "Unpin" or "Pin")
    btns.mute._label:SetText(entry.muted and "Unmute" or "Mute")
    btns.read._label:SetText((entry.unread or 0) > 0 and "Mark Read" or "Mark Unread")
    W.showPopupAtMouse(self.contextMenu)
end

function UI:openSelfContextMenu()
    if self.selfContextMenu == nil then return end
    if self.contextMenu ~= nil then self.contextMenu:Show(false) end
    local peerBtn = self.selfContextMenu._buttons.peer_menu
    if peerBtn ~= nil then
        local peerName = self.chat and self.chat.activeTabEntry and self.chat.activeTabEntry.name or nil
        peerBtn._label:SetText(peerName and (W.truncateName(peerName, 11) .. " Menu") or "Chat Options")
        peerBtn:Show(peerName ~= nil)
    end
    W.showPopupAtMouse(self.selfContextMenu)
end

function UI:hideContextMenu()
    if self.contextMenu ~= nil then self.contextMenu:Show(false) end
    if self.selfContextMenu ~= nil then self.selfContextMenu:Show(false) end
    self.contextTargetKey, self.contextTargetName = nil, nil
end

function UI:layoutNotifications(settings)
    if settings ~= nil then self.lastSettings = settings end
    if self.notifications ~= nil then self.notifications:layout(self.lastSettings, self.resolvedColors) end
end

function UI:isNotificationVisible() return self.notifications ~= nil and self.notifications:isVisible() end
function UI:refreshNotificationTimer() if self.notifications ~= nil then self.notifications:refreshTimer() end end
function UI:dismissNotificationForPeer(peerKey) if self.notifications ~= nil then self.notifications:dismissForPeer(peerKey) end end

function UI:showNotification(peerKey, senderName, previewText, opts)
    if self.notifications == nil then return end
    self.notifications.lastSettings = self.lastSettings
    self.notifications.resolvedColors = self.resolvedColors
    self.notifications:show(peerKey, senderName, previewText, opts)
end

function UI:ensureColorPicker()
    if self.colorPicker == nil then
        self.colorPicker = colorPickerLib.create()
        self.colorPickerDirty = true
    end
    if self.colorPickerDirty and self.popupPalette ~= nil then
        self.colorPicker:applyTheme(self.popupPalette)
        self.colorPickerDirty = false
    end
    return self.colorPicker
end

function UI:ensureAvatarPicker()
    if self.avatarPicker == nil then
        self.avatarPicker = avatarPickerLib.create()
        self.avatarPickerDirty = true
    end
    if self.avatarPickerDirty and self.popupPalette ~= nil then
        self.avatarPicker:applyTheme(self.popupPalette)
        self.avatarPickerDirty = false
    end
    return self.avatarPicker
end

function UI:ensureSettingsUI()
    if self.settingsUI == nil and self.window ~= nil then
        self.settingsUI = settingsUILib.create(self.window, buildWrappedSettingsHandlers(self))
        self.settingsUIDirty = true
    end
    if self.settingsUI ~= nil and self.settingsUIDirty and self.lastSettings ~= nil then
        self.settingsUI:update(self.lastSettings, self.popupPalette, self.popupAlpha, self.popupBorderAlpha)
        self.settingsUIDirty = false
    end
    return self.settingsUI
end

function UI:openPersonColorPicker(tabKey, tabName, currentRgb, defaultRgb)
    local cp = self:ensureColorPicker()
    if cp == nil then return end
    if self.avatarPicker ~= nil then self.avatarPicker:hide() end
    local def = defaultRgb or themes.PRESETS.default.incoming
    cp:open("person:" .. tostring(tabKey), tabName, type(currentRgb) == "table" and currentRgb or def, def, self.window, function(_, newRgb)
        local isDefault = (newRgb.r == def.r and newRgb.g == def.g and newRgb.b == def.b)
        if self.handlers.onSetPersonColor then self.handlers.onSetPersonColor(tabKey, isDefault and nil or newRgb) end
    end, function()
        if self.handlers.onPersonColorCommitted then self.handlers.onPersonColorCommitted() end
    end)
end

function UI:openSelfColorPicker(currentRgb, defaultRgb)
    local cp = self:ensureColorPicker()
    if cp == nil then return end
    if self.avatarPicker ~= nil then self.avatarPicker:hide() end
    local def = defaultRgb or themes.PRESETS.default.outgoing
    cp:open("outgoing", "You", type(currentRgb) == "table" and currentRgb or def, def, self.window, function(_, newRgb)
        if self.handlers.onSetColor then self.handlers.onSetColor("outgoing", newRgb) end
    end, function()
        if self.handlers.onColorCommitted then self.handlers.onColorCommitted() end
    end)
end

function UI:openAvatarPicker(tabKey, tabName, currentAvatar, knownEmotes, knownImages)
    local ap = prepareAvatarPicker(self)
    if ap == nil then return end
    ap:open(tabKey, tabName, currentAvatar, knownEmotes, knownImages, self.window, function(k, avatarVal)
        if self.handlers.onSetPersonAvatar then self.handlers.onSetPersonAvatar(k, avatarVal) end
    end, function(imgVal)
        if self.handlers.onRemoveKnownImage then self.handlers.onRemoveKnownImage(imgVal) end
    end)
end

function UI:openSelfAvatarPicker(currentAvatar, knownEmotes, knownImages)
    local ap = prepareAvatarPicker(self)
    if ap == nil then return end
    local anchor = (self.settingsUI ~= nil and self.settingsUI:isVisible() and self.settingsUI.window) or self.window
    ap:open("__self__", "You", currentAvatar, knownEmotes, knownImages, anchor, function(_, avatarVal)
        if self.handlers.onSetSelfAvatar then self.handlers.onSetSelfAvatar(avatarVal) end
    end, function(imgVal)
        if self.handlers.onRemoveKnownImage then self.handlers.onRemoveKnownImage(imgVal) end
    end)
end

function UI:isCapturingAvatar() return self.avatarPicker ~= nil and self.avatarPicker:isCapturing() end
function UI:receiveCapturedEmote(tag) return self.avatarPicker ~= nil and self.avatarPicker:receiveCapturedEmote(tag) or false end
function UI:updateKnownEmotes(list) if self.avatarPicker ~= nil then self.avatarPicker:setKnownEmotes(list) end end
function UI:updateKnownImages(list) if self.avatarPicker ~= nil then self.avatarPicker:setKnownImages(list) end end
function UI:isVisible() return self.winVisible == true and self.window ~= nil end
function UI:isSettingsVisible() return self.settingsUI ~= nil and self.settingsUI:isVisible() end
function UI:toggle() if self:isVisible() then self:hide() else self:show() end end
function UI:scrollToBottom() if self.chat ~= nil then self.chat:scrollToBottom() end end
function UI:setClearAllConfirming(c) if self.settingsUI ~= nil then self.settingsUI:setClearAllConfirming(c) end end
function UI:playNotifySound(soundKey) soundLib.play(soundKey) end
function UI:getWindowPosition() return W.getWidgetPos(self.window) end
function UI:getTextMeasureFn() return self.chat ~= nil and self.chat:getTextMeasureFn() or nil end

function UI:syncSettingsButtonTone()
    if self.sidebar ~= nil then self.sidebar:syncSettingsButton(self.popupPalette, self:isSettingsVisible()) end
end

function UI:setCombatState(inCombat, combatMode)
    self.inCombat, self.combatMode = (inCombat == true), combatMode or "off"
    if self.combatMode == "hide" then
        if self.inCombat and self:isVisible() then self.wasVisibleBeforeCombat = true; self:hide()
        elseif (not self.inCombat) and self.wasVisibleBeforeCombat then self.wasVisibleBeforeCombat = false; self:show() end
    else
        self.wasVisibleBeforeCombat = false
    end
    if self.lastSettings ~= nil then self:applyAppearance(self.lastSettings) end
end

function UI:onUpdate(dt)
    local visible = self.winVisible
    if self.chat ~= nil and self.chat.scrollbar.dragging then
        self.chat:onUpdate(visible)
    end
    if self.settingsUI ~= nil and self.settingsUI.slidingKey ~= nil then
        self.settingsUI:onUpdate()
    end
    if self.colorPicker ~= nil and self.colorPicker.slidingBright then
        self.colorPicker:onUpdate()
    end
    if visible and self.sidebar ~= nil then
        self.sidebar:pollSearch(dt)
    end
    if self.notifications ~= nil and self.notifications.activeCount > 0 then
        self.notifications:onUpdate(dt)
    end
end

function UI:updateUnreadBadge(count)
    if self.launcher == nil then return end
    self.launcher:updateUnread(tonumber(count) or 0, self.resolvedColors or {}, self.effectiveOpacity)
end

function UI:show()
    if self.window == nil then return end
    if self.notifications ~= nil then self.notifications:hideAll() end
    self.winVisible = true
    self.window:Show(true)
    if self.window.Raise then self.window:Raise(1) end
    if self.handlers.onOpened then self.handlers.onOpened() end
end

function UI:hide()
    if self.window == nil then return end
    self:hideContextMenu()
    if self.sidebar ~= nil then self.sidebar:clearSearchFocus() end
    if self.avatarPicker ~= nil then self.avatarPicker:hide() end
    if self.colorPicker ~= nil then self.colorPicker:hide() end
    if self.settingsUI ~= nil and self.settingsUI:isVisible() then self.settingsUI:hide(); self:syncSettingsButtonTone() end
    if self.chat ~= nil then self.chat:stopDrag() end
    local pos = W.getWidgetPos(self.window)
    if pos ~= nil and self.handlers.onWindowMoved then self.handlers.onWindowMoved(pos.x, pos.y) end
    self.winVisible = false
    self.window:Show(false)
end

function UI:toggleSettings()
    if self:isSettingsVisible() then
        self.settingsUI:hide()
        self:syncSettingsButtonTone()
        return
    end
    local sui = self:ensureSettingsUI()
    if sui == nil then return end
    sui:show()
    self:syncSettingsButtonTone()
end

function UI:resetPositions()
    if self.window ~= nil then W.reanchor(self.window, "UIParent", 0, 0, "CENTER") end
    if self.settingsUI ~= nil and self.settingsUI:isVisible() then self.settingsUI:anchorToDM() end
    if self.launcher ~= nil then self.launcher:resetPosition() end
    if self.lastSettings ~= nil then self.lastSettings.notifyPos = nil end
    self:layoutNotifications()
end

function UI:applyAppearance(settings)
    if type(settings) ~= "table" then return end
    self.lastSettings = settings
    self:applyLayout(settings.winWidth, settings.winHeight, settings.sidebarWidth)

    local baseAlpha = W.clamp(tonumber(settings.opacity) or 95, 20, 100) / 100
    local alpha = (self.inCombat and (settings.combatMode or "off") == "fade") and math.min(baseAlpha, 0.22) or baseAlpha
    self.effectiveOpacity = alpha
    local borderAlpha = W.clamp(alpha + 0.15, 0.22, 1.0)
    local rc = themes.resolveColors(settings)
    self.resolvedColors = rc
    local p, pAlpha, pBorderAlpha = themes.computePopupPalette(settings, rc)
    self.popupPalette, self.popupAlpha, self.popupBorderAlpha = p, pAlpha, pBorderAlpha

    if self.window ~= nil and self.window.SetCloseOnEscape then
        self.window:SetCloseOnEscape(settings.closeOnEscape ~= false)
    end
    W.setEdgeBorderColor(self.winEdges, W.BORDER_DARK, borderAlpha)
    W.setDrawableColor(self.winBodyBg, rc.windowBg, alpha * 0.55)

    self.sidebar:applyTheme(rc, alpha, borderAlpha)
    self.chat:applyTheme(rc, alpha, borderAlpha)
    W.themePopupMenu(self.contextMenu, rc.sidebarBg, rc.selectedFill, rc.tabActive, not rc.sideIsLight)
    W.themePopupMenu(self.selfContextMenu, rc.sidebarBg, rc.selectedFill, rc.tabActive, not rc.sideIsLight)
    self.launcher:applyTheme(settings, rc, alpha, borderAlpha)

    local sideFs = W.clamp(tonumber(settings.fontSize) or 11, 10, 14)
    self.sidebar:applyFontSize(sideFs)
    self.chat:applyTypography(settings, rc)

    self.sidebar:applyPalette(p, self:isSettingsVisible())
    self.chat:applyPalette(p)
    if self.avatarPicker ~= nil then
        if self.avatarPicker:isVisible() then self.avatarPicker:applyTheme(p); self.avatarPickerDirty = false
        else self.avatarPickerDirty = true end
    end
    if self.colorPicker ~= nil then
        if self.colorPicker:isVisible() then self.colorPicker:applyTheme(p); self.colorPickerDirty = false
        else self.colorPickerDirty = true end
    end
    self:layoutNotifications(settings)
end

function UI:applySettings(settings)
    if type(settings) ~= "table" then return end
    self:applyAppearance(settings)
    if self.settingsUI ~= nil then
        if self.settingsUI:isVisible() then
            self.settingsUI:update(settings, self.popupPalette, self.popupAlpha, self.popupBorderAlpha)
            self.settingsUIDirty = false
        else
            self.settingsUIDirty = true
        end
    end
end

function UI:draw(viewState)
    if self.lastSettings == nil and viewState.settings ~= nil then
        self:applySettings(viewState.settings)
    end
    local rc = self.resolvedColors or {}
    self.sidebar:render(viewState.tabs or {}, rc)

    local selfAv = (type(viewState.settings) == "table" and type(viewState.settings.selfAvatar) == "string" and viewState.settings.selfAvatar ~= "")
        and viewState.settings.selfAvatar or nil
    self.chat:setContent(viewState.activeTab, viewState.displayLines, selfAv, rc)

    local count = tonumber(viewState.totalUnread) or 0
    self.sidebar:updateUnread(count, rc.unread or { 0.88, 0.25, 0.31, 1 })
    self.launcher:updateUnread(count, rc, self.effectiveOpacity)
end

function UI:free()
    self.draggingMainWin = false
    self.winVisible = false
    if self.chat ~= nil then self.chat:stopDrag() end
    for _, key in ipairs({ "colorPicker", "avatarPicker", "settingsUI", "notifications", "launcher" }) do
        if self[key] ~= nil then self[key]:free(); self[key] = nil end
    end
    for _, key in ipairs({ "contextMenu", "selfContextMenu", "window" }) do
        if self[key] ~= nil then api.Interface:Free(self[key]); self[key] = nil end
    end
    soundLib.free()
    michaelClientLib.removeAddon(ADDON_MENU_TITLE)
end

function ui.create(handlers, settings)
    local initW = W.clamp(tonumber(settings and settings.winWidth) or 510, 380, 760)
    local initH = W.clamp(tonumber(settings and settings.winHeight) or 320, 240, 560)
    local initSW = W.clamp(tonumber(settings and settings.sidebarWidth) or 148, 110, 220)
    local bodyH = initH - W.PAD * 2

    local self = W.bindMethods({
        handlers = handlers or {}, effectiveOpacity = 0.95, resolvedColors = {},
        popupPalette = nil, popupAlpha = 0.95, popupBorderAlpha = 1.0,
        settingsUIDirty = false, avatarPickerDirty = false, colorPickerDirty = false,
        draggingMainWin = false, winVisible = false,
        inCombat = false, combatMode = "off", wasVisibleBeforeCombat = false,
        winW = 0, winH = 0, sidebarW = 0,
    }, UI)

    local win = createMainWindow(self, settings, initW, initH)
    self.sidebar = sidebarLib.create(win, initSW, bodyH, {
        onSelectTab = self.handlers.onSelectTab,
        onCloseTab = self.handlers.onCloseTab,
        onSearchChanged = self.handlers.onSearchChanged,
        onOpenContextMenu = function(e) self:openContextMenu(e) end,
        onHideContextMenu = function() self:hideContextMenu() end,
        onToggleSettings = function() self:toggleSettings() end,
    })
    self.chat = chatLib.create(win, W.PAD + initSW + W.GAP, initW - W.PAD * 2 - W.GAP - initSW, bodyH, {
        onHideContextMenu = function() self:hideContextMenu() end,
        onClearSearchFocus = function() self.sidebar:clearSearchFocus() end,
        onOpenContextMenu = function(e) self:openContextMenu(e) end,
        onOpenSelfContextMenu = function() self:openSelfContextMenu() end,
        onCloseWindow = function() self:hide(); if self.handlers.onClosed then self.handlers.onClosed() end end,
    })
    buildContextMenus(self)
    self.notifications = notificationsLib.create(settings, self.handlers)
    self.launcher = launcherLib.create(
        type(settings) == "table" and settings.launcherPos or nil,
        type(settings) == "table" and settings.showLauncher ~= false,
        { onToggle = function() self:toggle() end, onMoved = self.handlers.onLauncherMoved }
    )
    self.avatarPicker = nil
    self.colorPicker = nil
    self.settingsUI = nil

    self:applyLayout(initW, initH, initSW)
    local function onMoved(x, y) if self.handlers.onWindowMoved then self.handlers.onWindowMoved(x, y) end end
    attachShiftDrag(self, win, win, onMoved)
    attachShiftDrag(self, self.sidebar.pane, win, onMoved)
    for _, target in ipairs(self.chat:getDragTargets()) do attachShiftDrag(self, target, win, onMoved) end

    win:Show(false)
    local configMenu = michaelClientLib.initializeMichaelClient()
    if configMenu ~= nil and configMenu.michaelClient ~= nil then
        configMenu.michaelClient:AddAddon(ADDON_MENU_TITLE, function() self:toggle() end)
    end
    return self
end

return ui
