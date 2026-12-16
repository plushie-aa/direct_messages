-- Settings metadata tables and per-tab widget builders.

local cantRead = require("direct_messages/lib/core/cant_read")
local themes = require("direct_messages/lib/core/themes")
local W = require("direct_messages/lib/ui/widgets")

local M = {}

M.SET_W = 300
M.SET_H = 384
M.SPAD = 12
M.SGAP = 6
M.INNER_W = M.SET_W - M.SPAD * 2
M.COL_W = math.floor((M.INNER_W - M.SGAP) / 2)
M.COL2_X = M.SPAD + M.COL_W + M.SGAP

M.TONE_ON      = { 0.12, 0.36, 0.18, 0.95 }
M.TONE_OFF     = { 0.34, 0.11, 0.12, 0.95 }
M.TONE_GOLD_BG = { 0.44, 0.33, 0.06, 0.95 }
M.TONE_DANGER  = { 0.52, 0.13, 0.15, 0.98 }

M.COLOR_FIELDS = {
    { key = "windowBg",  label = "Window BG",  tip = "Outer frame background color and HUD button base color." },
    { key = "sidebarBg", label = "Sidebar BG", tip = "Background color of the left conversation list." },
    { key = "chatBg",    label = "Chat BG",    tip = "Background color of the message history pane." },
    { key = "selected",  label = "Selected",   tip = "Highlight tint and bar color for the open DM tab." },
    { key = "unread",    label = "Unread",     tip = "Highlight tint, badge, and NEW divider color for unread DMs." },
    { key = "incoming",  label = "Incoming",   tip = "Sender name color for whispers received from others." },
    { key = "outgoing",  label = "Outgoing",   tip = "Header color for 'You' on whispers you send." },
    { key = "accent",    label = "Accent",     tip = "Accent bar color for pinned tabs, sliders, and headers." },
}

M.THEME_TIPS = {
    default       = "Dark charcoal palette with pink selection and lavender accents.",
    discord_dark  = "Classic Discord dark mode (ash gray surfaces and blurple accents).",
    discord_light = "Light Discord theme with automatic dark text contrast.",
    amoled        = "Pure pitch-black (#000000) across all window, sidebar, and chat surfaces.",
    aa_chat       = "Classic ArcheAge chat style: pure black box, whisper pink names, and warm gold accents.",
}

M.ANCHOR_LABELS = {
    topright = "Top Right", topleft = "Top Left", topcenter = "Top Center",
    bottomright = "Bot Right", bottomleft = "Bot Left",
}

M.SLIDER_DEFS = {
    opacity        = { min = 20,  max = 100, step = 5,  show = function(v) return v .. "%" end,  tip = "Background transparency for the DM window and HUD button (text stays crisp)." },
    fontSize       = { min = 10,  max = 24,  step = 1,  show = tostring,                         tip = "Text size (10-24) for whisper messages, headers, and row spacing (re-wraps automatically)." },
    groupSpacing   = { min = 0,   max = 12,  step = 2,  show = function(v) return v .. "px" end, tip = "Extra vertical pixel spacing between different speakers or time groups." },
    winWidth       = { min = 380, max = 760, step = 20, show = tostring,                         tip = "Total width of the DM window in pixels." },
    winHeight      = { min = 240, max = 560, step = 20, show = tostring,                         tip = "Total height of the DM window in pixels." },
    sidebarWidth   = { min = 110, max = 220, step = 10, show = tostring,                         tip = "Width of the left conversation tab list in pixels." },
    groupMinutes   = { min = 1,   max = 15,  step = 1,  show = function(v) return v .. "m" end,  tip = "Combine consecutive whispers from the same person under one header within this many minutes." },
    maxMessages    = { min = 25,  max = 300, step = 25, show = tostring,                         tip = "Maximum messages saved per conversation tab (oldest messages are trimmed)." },
    maxTabs        = { min = 10,  max = 100, step = 10, show = tostring,                         tip = "Maximum whisper tabs kept open (oldest unpinned tabs are removed first)." },
    notifyDuration = { min = 2,   max = 15,  step = 1,  show = function(v) return v .. "s" end,  tip = "How many seconds a whisper notification popup stays on screen before auto-hiding." },
    notifyWidth    = { min = 200, max = 400, step = 20, show = tostring,                         tip = "Width of the whisper notification popup in pixels." },
    notifyFontSize = { min = 10,  max = 18,  step = 1,  show = tostring,                         tip = "Font size for whisper notification popups (popup height scales automatically)." },
    notifyOpacity  = { min = 30,  max = 100, step = 5,  show = function(v) return v .. "%" end,  tip = "Background transparency for whisper notification popups." },
}

M.TOGGLE_ROWS = {
    { field = "historyBtn",       key = "saveHistory",       prefix = "History: " },
    { field = "autoOpenBtn",      key = "openOnWhisper",     prefix = "Auto-Open: " },
    { field = "soundBtn",         key = "soundOnWhisper",    prefix = "Sound: " },
    { field = "timeBtn",          key = "showTimestamps",    prefix = "Timestamps: " },
    { field = "outgoingBtn",      key = "captureOutgoing",   prefix = "Outgoing: " },
    { field = "launcherBtn",      key = "showLauncher",      prefix = "HUD Button: " },
    { field = "closeOnEscBtn",    key = "closeOnEscape",     prefix = "Close on Esc: ", defaultTrue = true },
    { field = "readOnReplyBtn",   key = "markReadOnReply",   prefix = "Read on Reply: ", defaultTrue = true },
    { field = "notifyBtn",        key = "notifyOnWhisper",   prefix = "Notification: " },
    { field = "notifyPreviewBtn", key = "notifyShowPreview", prefix = "Show Text: ", defaultTrue = true },
    { field = "debugBtn",         key = "debugMode",         prefix = "Debug: " },
    { field = "translateBtn",     key = "cantReadTranslate", prefix = "Translate: ", defaultTrue = true },
}

local function toggleBtn(self, parent, id, text, x, y, settingKey, tip)
    return W.createButton(parent, id, text, x, y, M.COL_W, 20, M.TONE_ON, function()
        if self.handlers.onToggleSetting then self.handlers.onToggleSetting(settingKey) end
    end, 10, nil, tip)
end

function M.buildGeneralTab(self, gen)
    local SPAD, COL_W, COL2_X, INNER_W = M.SPAD, M.COL_W, M.COL2_X, M.INNER_W
    self:createHeaderLabel(gen, "dmSetSecBeh", "BEHAVIOR", SPAD, 6, 200, 13, 10)
    self.historyBtn     = toggleBtn(self, gen, "dmSetHist", "History: ON", SPAD, 22, "saveHistory", "Save whisper tabs and messages per character across reloads and sessions.")
    self.autoOpenBtn    = toggleBtn(self, gen, "dmSetAuto", "Auto-Open: OFF", COL2_X, 22, "openOnWhisper", "Automatically open the DM window when a new whisper arrives (keeps your active tab).")
    self.timeBtn        = toggleBtn(self, gen, "dmSetTime", "Timestamps: ON", SPAD, 46, "showTimestamps", "Show timestamps next to sender names in chat.")
    self.outgoingBtn    = toggleBtn(self, gen, "dmSetOut", "Outgoing: ON", COL2_X, 46, "captureOutgoing", "Also record whispers you send to other players in their DM tab.")
    self.launcherBtn    = toggleBtn(self, gen, "dmSetHud", "HUD Button: ON", SPAD, 70, "showLauncher", "Show or hide the floating draggable DMs button on screen.")
    self.combatBtn      = W.createButton(gen, "dmSetCombat", "Combat: Off", COL2_X, 70, COL_W, 20, M.TONE_OFF, function()
        if self.handlers.onCycleCombatMode then self.handlers.onCycleCombatMode() end
    end, 10, nil, "Behavior in combat: Off (no change), Fade (dim opacity), or Hide (temporarily hide DMs).")
    self.closeOnEscBtn  = toggleBtn(self, gen, "dmSetEsc", "Close on Esc: ON", SPAD, 94, "closeOnEscape", "Allow pressing Escape to close the DM chat window. Turn OFF to keep DMs open when pressing Esc.")
    self.readOnReplyBtn = toggleBtn(self, gen, "dmSetReadReply", "Read on Reply: ON", COL2_X, 94, "markReadOnReply", "Automatically mark a DM tab as read when you whisper back to that player, even if you haven't viewed their tab.")

    self:createDivider(gen, SPAD, 121, INNER_W)
    self:createHeaderLabel(gen, "dmSetSecLim", "LIMITS", SPAD, 128, 200, 13, 10)
    self:makeSlider(gen, "groupMinutes", "Group min", 145)
    self:makeSlider(gen, "maxMessages", "Max msgs", 168)
    self:makeSlider(gen, "maxTabs", "Max tabs", 191)

    self:createDivider(gen, SPAD, 217, INNER_W)
    self:createHeaderLabel(gen, "dmSetSecAct", "ACTIONS", SPAD, 224, 200, 13, 10)
    self:registerNeutralButton(W.createButton(gen, "dmSetMarkRead", "Mark All Read", SPAD, 241, COL_W, 20, nil, function()
        if self.handlers.onMarkAllRead then self.handlers.onMarkAllRead() end
    end, 10, nil, "Clear unread badges across all conversations."))
    self:registerNeutralButton(W.createButton(gen, "dmSetCloseRead", "Close Read", COL2_X, 241, COL_W, 20, nil, function()
        if self.handlers.onCloseReadTabs then self.handlers.onCloseReadTabs() end
    end, 10, nil, "Close all read, unpinned tabs while keeping unread and pinned DMs."))
    self:registerNeutralButton(W.createButton(gen, "dmSetResetPos", "Reset Pos", SPAD, 266, COL_W, 20, nil, function()
        if self.handlers.onResetPositions then self.handlers.onResetPositions() end
    end, 10, nil, "Reset the DM window, HUD button, and notification popup back to default screen positions."))
    self.clearAllButton = W.createButton(gen, "dmSetClearAll", "Clear All Tabs", COL2_X, 266, COL_W, 20, M.TONE_OFF, function()
        if self.handlers.onClearAllTabs then self.handlers.onClearAllTabs() end
    end, 10, W.TONE_CLOSE_HOV, "Click twice to permanently close and wipe all conversation tabs.")
    self.debugBtn = toggleBtn(self, gen, "dmSetDebug", "Debug: OFF", SPAD, 291, "debugMode", "Log raw chat events to your chat window for troubleshooting (can also type 'dmdebug' in chat).")
    if cantRead.isAvailable() then
        self.translateBtn = toggleBtn(self, gen, "dmSetTranslate", "Translate: ON", COL2_X, 291, "cantReadTranslate", "Show incoming whisper translations from the Can't Read addon below the original message.")
    end
end

function M.buildNotifyTab(self, pane)
    local SPAD, COL_W, COL2_X, INNER_W = M.SPAD, M.COL_W, M.COL2_X, M.INNER_W
    self:createHeaderLabel(pane, "dmSetSecNotif", "NOTIFICATION POPUP", SPAD, 4, 220, 13, 10)
    self.notifyBtn        = toggleBtn(self, pane, "dmSetNotif", "Notification: ON", SPAD, 19, "notifyOnWhisper", "Show a clickable popup notification when an unmuted whisper arrives.")
    self.notifyPreviewBtn = toggleBtn(self, pane, "dmSetNotifPrev", "Show Text: ON", COL2_X, 19, "notifyShowPreview", "Show message text inside notifications, or turn OFF to hide message content (privacy mode).")
    self.notifyWhenBtn    = self:registerNeutralButton(W.createButton(pane, "dmSetNotifWhen", "When: Closed", SPAD, 42, COL_W, 20, nil, function()
        if self.handlers.onCycleNotifyWhen then self.handlers.onCycleNotifyWhen() end
    end, 10, nil, "Closed: only when DMs are closed. Unfocused: when viewing another tab or closed. Always: every whisper."))
    self.notifyAnchorBtn  = self:registerNeutralButton(W.createButton(pane, "dmSetNotifPos", "Pos: Top Right", COL2_X, 42, COL_W, 20, nil, function()
        if self.handlers.onCycleNotifyAnchor then self.handlers.onCycleNotifyAnchor() end
    end, 10, nil, "Cycles screen anchor presets (Top Right, Top Left, Top Center, Bot Right, Bot Left). Shift+Drag popup for custom placement."))
    self.notifyTestBtn    = W.createButton(pane, "dmSetNotifTest", "Test Notification", SPAD, 65, INNER_W, 20, nil, function()
        if self.handlers.onTestNotification then self.handlers.onTestNotification() end
    end, 10, nil, "Show a sample notification popup to preview size, opacity, and Shift+Drag positioning.")

    self:makeSlider(pane, "notifyDuration", "Duration", 92)
    self:makeSlider(pane, "notifyWidth", "Width", 113)
    self:makeSlider(pane, "notifyFontSize", "Font size", 134)
    self:makeSlider(pane, "notifyOpacity", "Opacity", 155)

    self:createDivider(pane, SPAD, 179, INNER_W)
    self:createHeaderLabel(pane, "dmSetSecSnd", "ALERT SOUND", SPAD, 185, 200, 13, 10)
    self.soundBtn     = toggleBtn(self, pane, "dmSetSnd", "Sound: ON", SPAD, 201, "soundOnWhisper", "Play an alert sound when an unread whisper arrives from an unmuted person.")
    self.soundTestBtn = W.createButton(pane, "dmSetSndTest", "Test Sound", COL2_X, 201, COL_W, 20, nil, function()
        if self.handlers.onTestSound then self.handlers.onTestSound() end
    end, 10, nil, "Play the currently selected alert sound.")
    self.soundKeyBtn  = self:registerNeutralButton(W.createButton(pane, "dmSetSndKey", "Preset: Dialog Alert", SPAD, 224, INNER_W, 20, nil, function()
        if self.handlers.onCycleSound then self.handlers.onCycleSound() end
    end, 10, nil, "Cycles through ArcheAge alert sounds. Plays immediately on click."))
end

local function buildColorSwatches(self, sty)
    local SPAD, COL_W, COL2_X, INNER_W = M.SPAD, M.COL_W, M.COL2_X, M.INNER_W
    self:createDivider(sty, SPAD, 203, INNER_W)
    self:createHeaderLabel(sty, "dmSetSecClr", "COLORS", SPAD, 208, 200, 13, 10)

    for idx, field in ipairs(M.COLOR_FIELDS) do
        local rIdx, cIdx = math.floor((idx - 1) / 2), (idx - 1) % 2
        local fKey, fLabel = field.key, field.label
        local btn = self:registerNeutralButton(W.createButton(sty, "dmSetClr_" .. fKey, "", cIdx == 0 and SPAD or COL2_X, 222 + rIdx * 21, COL_W, 18, nil, function()
            local cp = self:getColorPicker()
            if cp == nil then return end
            local cur = self.currentColors[fKey] or themes.PRESETS.default[fKey]
            cp:open(fKey, fLabel, cur, themes.PRESETS.default[fKey], self.window, function(colorKey, newRgb)
                if self.handlers.onSetColor then self.handlers.onSetColor(colorKey, newRgb) end
            end, function()
                if self.handlers.onColorCommitted then self.handlers.onColorCommitted() end
            end)
        end, 10, nil, field.tip))
        W.createRect(btn, 4, 3, 12, 12, { 0, 0, 0, 0.95 }, "artwork")
        local def = themes.PRESETS.default[fKey]
        self.colorSwatches[fKey] = W.createRect(btn, 5, 4, 10, 10, { def.r / 255, def.g / 255, def.b / 255, 1 }, "artwork")
        table.insert(self.swatchLabels, W.createLabel(btn, "dmSetClrLbl_" .. fKey, fLabel, 20, 1, COL_W - 22, 16, 10, W.TEXT_WHITE, ALIGN.LEFT))
    end

    self:registerNeutralButton(W.createButton(sty, "dmSetMyAvatar", "My Avatar", SPAD, 307, COL_W, 19, nil, function()
        if self.handlers.onOpenSelfAvatar then self.handlers.onOpenSelfAvatar() end
    end, 10, nil, "Pick a built-in AA Classic emote to show as your own avatar next to 'You' in chat."))
    self:registerNeutralButton(W.createButton(sty, "dmSetResetClr", "Reset Colors", COL2_X, 307, COL_W, 19, nil, function()
        if self.handlers.onResetColors then self.handlers.onResetColors() end
    end, 10, nil, "Restore all 8 custom colors back to the Default theme."))
end

function M.buildStyleTab(self, sty)
    local SPAD, SGAP, INNER_W = M.SPAD, M.SGAP, M.INNER_W
    self:createHeaderLabel(sty, "dmSetSecTheme", "THEMES", SPAD, 4, 200, 13, 10)
    for _, t in ipairs(themes.THEME_ORDER) do
        local cols = t.cols or 2
        local btnW = math.floor((INNER_W - SGAP * (cols - 1)) / cols)
        local tx = SPAD + (t.col - 1) * (btnW + SGAP)
        if t.col == cols then btnW = INNER_W - (t.col - 1) * (btnW + SGAP) end
        local tKey = t.key
        self.themeButtons[tKey] = W.createButton(sty, "dmSetTheme_" .. tKey, t.label, tx, 18 + (t.row - 1) * 21, btnW, 18, nil, function()
            if self.handlers.onApplyTheme then self.handlers.onApplyTheme(tKey) end
        end, 10, nil, M.THEME_TIPS[tKey])
    end

    self:createDivider(sty, SPAD, 62, INNER_W)
    self:createHeaderLabel(sty, "dmSetSecLay", "LAYOUT", SPAD, 67, 200, 13, 10)
    self:makeSlider(sty, "opacity", "Opacity", 82)
    self:makeSlider(sty, "fontSize", "Font size", 102)
    self:makeSlider(sty, "groupSpacing", "Msg gap", 122)
    self:makeSlider(sty, "winWidth", "Win width", 142)
    self:makeSlider(sty, "winHeight", "Win height", 162)
    self:makeSlider(sty, "sidebarWidth", "Sidebar W", 182)
    buildColorSwatches(self, sty)
end

return M
