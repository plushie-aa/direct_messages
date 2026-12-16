-- Tabbed Settings window anchored to the Direct Messages window.

local api = require("api")
local themes = require("direct_messages/lib/core/themes")
local T = require("direct_messages/lib/ui/popups/settings_tabs")
local W = require("direct_messages/lib/ui/widgets")

local settingsUI = {}

local TITLEBAR_H = 24
local CONTENT_TOP = 52
local CONTENT_H = T.SET_H - CONTENT_TOP
local TRACK_X = 76
local TRACK_W = 126
local TRACK_H = 14

local function makePane(win, id, visible)
    local p = api.Interface:CreateWidget("emptywidget", id, win)
    p:AddAnchor("TOPLEFT", win, 0, CONTENT_TOP)
    p:SetExtent(T.SET_W, CONTENT_H)
    p:Show(visible)
    return p
end

local function buildTabBar(self, win)
    local tabW = math.floor((T.INNER_W - T.SGAP * 2) / 3)
    self.tabGeneralBtn = W.createButton(win, "dmSetTabGen", "General", T.SPAD, 29, tabW, 19, nil, function() self:selectTab("general") end, 10, nil, "Behavior toggles, history limits, and tab actions.")
    self.tabNotifyBtn  = W.createButton(win, "dmSetTabNotif", "Notify", T.SPAD + tabW + T.SGAP, 29, tabW, 19, nil, function() self:selectTab("notify") end, 10, nil, "Whisper notification popup appearance, position, timing, and alert sounds.")
    self.tabStyleBtn   = W.createButton(win, "dmSetTabStyle", "Style", T.SPAD + (tabW + T.SGAP) * 2, 29, T.INNER_W - (tabW + T.SGAP) * 2, 19, nil, function() self:selectTab("style") end, 10, nil, "Themes, window size, opacity, font size, and custom colors.")
    self:createDivider(win, T.SPAD, 51, T.INNER_W)
end

local function updateTogglesAndModes(self, settings)
    local hov = (self.palette and self.palette.btnHover) or W.TONE_HOVER
    for _, row in ipairs(T.TOGGLE_ROWS) do
        local btn = self[row.field]
        if btn ~= nil then
            local on = row.defaultTrue and (settings[row.key] ~= false) or (settings[row.key] == true)
            W.setBtnText(btn, row.prefix .. (on and "ON" or "OFF"))
            W.setBtnStyle(btn, on and T.TONE_ON or T.TONE_OFF, hov, W.TEXT_WHITE, true)
        end
    end

    local nw = settings.notifyWhen or "closed"
    W.setBtnText(self.notifyWhenBtn, "When: " .. (nw == "always" and "Always" or (nw == "background" and "Unfocused" or "Closed")))
    local posLabel = type(settings.notifyPos) == "table" and "Custom" or (T.ANCHOR_LABELS[settings.notifyAnchor or "topright"] or "Top Right")
    W.setBtnText(self.notifyAnchorBtn, "Pos: " .. posLabel)

    local cm = settings.combatMode or "off"
    local cmLabel = cm == "fade" and "Fade" or (cm == "hide" and "Hide" or "Off")
    local cmTone = cm == "fade" and T.TONE_GOLD_BG or (cm == "hide" and self.palette.activeBtn or T.TONE_OFF)
    W.setBtnText(self.combatBtn, "Combat: " .. cmLabel)
    W.setBtnStyle(self.combatBtn, cmTone, hov, (cm == "hide") and self.palette.activeBtnText or W.TEXT_WHITE, (cm == "hide") and self.palette.activeShadow or true)
    W.setBtnText(self.soundKeyBtn, "Preset: " .. themes.getSoundLabel(settings.soundKey))
end

local function updateSliders(self, settings)
    for key, def in pairs(T.SLIDER_DEFS) do
        local v = W.clamp(tonumber(settings[key]) or def.min, def.min, def.max)
        self.sliderValues[key] = v
        local frac = (v - def.min) / (def.max - def.min)
        local fill = self.sliderFill[key]
        if fill ~= nil then
            fill:SetVisible(frac > 0)
            if frac > 0 then fill:SetExtent(math.max(1, math.floor(frac * (TRACK_W - 2))), TRACK_H - 2) end
        end
        if self.sliderValueLabel[key] ~= nil then self.sliderValueLabel[key]:SetText(def.show(v)) end
    end
end

local function updateColorSwatches(self, settings)
    local defaults = themes.PRESETS.default
    local srcColors = type(settings.colors) == "table" and settings.colors or {}
    for _, field in ipairs(T.COLOR_FIELDS) do
        local k = field.key
        local c = type(srcColors[k]) == "table" and srcColors[k] or defaults[k]
        local r = W.clamp(tonumber(c.r) or defaults[k].r, 0, 255)
        local g = W.clamp(tonumber(c.g) or defaults[k].g, 0, 255)
        local b = W.clamp(tonumber(c.b) or defaults[k].b, 0, 255)
        self.currentColors[k] = { r = r, g = g, b = b }
        if self.colorSwatches[k] ~= nil then self.colorSwatches[k]:SetColor(r / 255, g / 255, b / 255, 1) end
    end
end

local Methods = {}

function Methods:createDivider(parent, x, y, w)
    local d = W.createRect(parent, x, y, w, 1, W.BORDER_SUBTLE)
    table.insert(self.dividers, d)
    return d
end

function Methods:createHeaderLabel(parent, id, text, x, y, w, h, size)
    local l = W.createLabel(parent, id, text, x, y, w, h, size or 10, W.TEXT_WHITE, ALIGN.LEFT)
    table.insert(self.headerLabels, l)
    return l
end

function Methods:registerNeutralButton(btn, customHover)
    table.insert(self.neutralButtons, { btn = btn, customHover = customHover })
    return btn
end

function Methods:emitSliderValue(key, rawValue)
    local def = T.SLIDER_DEFS[key]
    if def == nil then return end
    local snapped = W.clamp(math.floor((rawValue - def.min) / def.step + 0.5) * def.step + def.min, def.min, def.max)
    if snapped == self.sliderValues[key] then return end
    self.sliderValues[key] = snapped
    if self.handlers.onSetSetting then self.handlers.onSetSetting(key, snapped) end
end

function Methods:applySliderFromMouse(key)
    local def = T.SLIDER_DEFS[key]
    local frac = def and W.getMouseFractionX(self.window, TRACK_X, TRACK_W) or nil
    if frac == nil then return end
    self:emitSliderValue(key, def.min + frac * (def.max - def.min))
end

function Methods:makeSlider(parent, key, title, y)
    local def = T.SLIDER_DEFS[key]
    table.insert(self.mutedLabels, W.createLabel(parent, "dmSet_" .. key .. "_lbl", title, 12, y, 62, 16, 10, W.TEXT_MUTED_DARK, ALIGN.LEFT, def.tip))

    local track = W.createButton(parent, "dmSet_" .. key .. "_track", "", TRACK_X, y + 1, TRACK_W, TRACK_H, { 0.10, 0.10, 0.11, 0.96 }, function()
        self:applySliderFromMouse(key)
    end, 10, { 0.10, 0.10, 0.11, 0.96 }, def.tip)
    table.insert(self.sliderTracks, track)

    local fill = W.createRect(track, 1, 1, 1, TRACK_H - 2, { 0.90, 0.58, 0.98, 0.72 })
    fill:SetVisible(false)
    W.enableDrag(track, function()
        self.slidingKey = key; self:applySliderFromMouse(key); api.Cursor:ClearCursor()
    end, function()
        api.Cursor:ClearCursor(); if self.slidingKey == key then self.slidingKey = nil end
    end)

    local bx = TRACK_X + TRACK_W + 6
    self:registerNeutralButton(W.createButton(parent, "dmSet_" .. key .. "_minus", "-", bx, y, 18, 16, nil, function()
        self:emitSliderValue(key, (self.sliderValues[key] or def.min) - def.step)
    end, 10, nil, def.tip))
    local valLbl = W.createLabel(parent, "dmSet_" .. key .. "_val", "", bx + 20, y, 36, 16, 10, W.TEXT_WHITE, ALIGN.CENTER)
    table.insert(self.valueLabels, valLbl)
    self:registerNeutralButton(W.createButton(parent, "dmSet_" .. key .. "_plus", "+", bx + 58, y, 18, 16, nil, function()
        self:emitSliderValue(key, (self.sliderValues[key] or def.min) + def.step)
    end, 10, nil, def.tip))

    self.sliderFill[key] = fill
    self.sliderValueLabel[key] = valLbl
end

function Methods:syncTabTones()
    local p = self.palette
    if p == nil then return end
    for _, t in ipairs({ { key = "general", btn = self.tabGeneralBtn }, { key = "notify", btn = self.tabNotifyBtn }, { key = "style", btn = self.tabStyleBtn } }) do
        local act = (self.activeTab == t.key)
        W.setBtnStyle(t.btn, act and p.activeBtn or p.btn, p.btnHover, act and p.activeBtnText or p.btnText, act and p.activeShadow or p.btnShadow)
    end
end

function Methods:getColorPicker()
    return self.handlers.getColorPicker and self.handlers.getColorPicker() or nil
end

function Methods:selectTab(tabName)
    W.clearTooltip(self.window)
    self.activeTab = tabName
    self.generalPane:Show(tabName == "general")
    self.notifyPane:Show(tabName == "notify")
    self.stylePane:Show(tabName == "style")
    self:syncTabTones()
    if tabName ~= "style" and self.handlers.onHideColorPicker then self.handlers.onHideColorPicker() end
end

function Methods:anchorToDM() W.anchorBeside(self.window, self.anchorWindow, T.SET_W, 6) end
function Methods:isVisible() return self.window ~= nil and self.window:IsVisible() == true end
function Methods:toggle() if self:isVisible() then self:hide() else self:show() end end

function Methods:show()
    if self.window == nil then return end
    self:anchorToDM()
    self.window:Show(true)
    if self.window.Raise then self.window:Raise(2) end
end

function Methods:hide()
    W.clearTooltip(self.window)
    self.slidingKey = nil
    if self.handlers.onHideColorPicker then self.handlers.onHideColorPicker() end
    if self.window ~= nil then self.window:Show(false) end
    if self.handlers.onSettingsClosed then self.handlers.onSettingsClosed() end
end

function Methods:setClearAllConfirming(confirming)
    self.confirmingClearAll = (confirming == true)
    if self.clearAllButton == nil then return end
    W.setBtnText(self.clearAllButton, confirming and "Click Again" or "Clear All Tabs")
    W.setBtnStyle(self.clearAllButton, confirming and T.TONE_DANGER or T.TONE_OFF, W.TONE_CLOSE_HOV, W.TEXT_WHITE, true)
end

function Methods:applyTheme(settings, prePalette, preAlpha, preBorderAlpha)
    local p, alpha, borderAlpha = prePalette, preAlpha, preBorderAlpha
    if p == nil then
        p, alpha, borderAlpha = themes.computePopupPalette(settings)
    end
    self.palette = p

    W.setEdgeBorderColor(self.winEdges, W.BORDER_DARK, borderAlpha)
    W.setDrawableColor(self.bodyBg, p.body, alpha)
    W.setDrawableColor(self.headerBg, p.header, alpha)
    W.setDrawableColor(self.hdrDiv, p.divColor, borderAlpha)

    for _, d in ipairs(self.dividers) do W.setDrawableColor(d, p.divColor, 0.90) end
    for _, l in ipairs(self.headerLabels) do W.setTextStyle(l, p.headerText, not p.isLight) end
    for _, l in ipairs(self.mutedLabels) do W.setTextStyle(l, p.mutedText, not p.isLight) end
    for _, l in ipairs(self.valueLabels) do W.setTextStyle(l, p.btnText, not p.isLight) end
    for _, l in ipairs(self.swatchLabels) do W.setTextStyle(l, p.btnText, not p.isLight) end
    for _, entry in ipairs(self.neutralButtons) do
        W.setBtnStyle(entry.btn, p.btn, entry.customHover or p.btnHover, p.btnText, p.btnShadow, p.btnBorder)
    end
    for _, row in ipairs(T.TOGGLE_ROWS) do
        if self[row.field] ~= nil then W.setDrawableColor(self[row.field]._border, p.btnBorder) end
    end
    for _, b in ipairs({ self.combatBtn, self.clearAllButton, self.tabGeneralBtn, self.tabNotifyBtn, self.tabStyleBtn }) do
        if b ~= nil then W.setDrawableColor(b._border, p.btnBorder) end
    end
    for _, t in ipairs(self.sliderTracks) do W.setBtnStyle(t, p.track, p.track, nil, nil, p.btnBorder) end
    for _, fill in pairs(self.sliderFill) do W.setDrawableColor(fill, { p.accent[1], p.accent[2], p.accent[3], 0.72 }) end
    for _, tb in ipairs({ self.soundTestBtn, self.notifyTestBtn }) do
        W.setBtnStyle(tb, p.activeBtn, p.btnHover, p.activeBtnText, p.activeShadow, p.btnBorder)
    end
    self:syncTabTones()

    local activeTheme = settings.theme or "default"
    for key, btn in pairs(self.themeButtons) do
        local act = (key == activeTheme)
        W.setBtnStyle(btn, act and p.activeBtn or p.btn, p.btnHover, act and p.activeBtnText or p.btnText, act and p.activeShadow or p.btnShadow, p.btnBorder)
    end
end

function Methods:update(settings, prePalette, preAlpha, preBorderAlpha)
    if type(settings) ~= "table" then return end
    self:applyTheme(settings, prePalette, preAlpha, preBorderAlpha)
    updateTogglesAndModes(self, settings)
    updateSliders(self, settings)
    updateColorSwatches(self, settings)
end

function Methods:onUpdate()
    if self.slidingKey ~= nil then
        if not self:isVisible() then self.slidingKey = nil else self:applySliderFromMouse(self.slidingKey) end
    end
end

function Methods:free()
    W.clearTooltip(self.window)
    self.slidingKey = nil
    if self.window ~= nil then api.Interface:Free(self.window); self.window = nil end
end

function settingsUI.create(anchorWindow, handlers)
    local self = W.bindMethods({
        anchorWindow = anchorWindow, handlers = handlers or {}, activeTab = "general",
        sliderFill = {}, sliderValueLabel = {}, sliderValues = {}, sliderTracks = {}, slidingKey = nil,
        themeButtons = {}, colorSwatches = {}, currentColors = {},
        headerLabels = {}, mutedLabels = {}, valueLabels = {}, swatchLabels = {},
        dividers = {}, neutralButtons = {}, palette = nil,
    }, Methods)

    local frame = W.createPopupFrame({
        winId = "directMessagesSettingsWindow", w = T.SET_W, h = T.SET_H,
        edgeBorder = true, headerH = TITLEBAR_H, headerDiv = true,
        titleId = "dmSetTitle", title = "DM SETTINGS", titleX = T.SPAD, titleY = 4,
        closeId = "dmSetClose", closeRight = T.SPAD + 18, closeY = 3, closeH = 17, closeTip = "Close settings",
        onClose = function() self:hide() end,
    })
    self.window, self.winEdges, self.bodyBg = frame.window, frame.winEdges, frame.bodyBg
    self.headerBg, self.hdrDiv = frame.headerBg, frame.hdrDiv
    table.insert(self.headerLabels, frame.titleLabel)
    self:registerNeutralButton(frame.closeBtn, W.TONE_CLOSE_HOV)

    buildTabBar(self, self.window)
    self.generalPane = makePane(self.window, "dmSetGenPane", true)
    self.notifyPane  = makePane(self.window, "dmSetNotifyPane", false)
    self.stylePane   = makePane(self.window, "dmSetStylePane", false)
    T.buildGeneralTab(self, self.generalPane)
    T.buildNotifyTab(self, self.notifyPane)
    T.buildStyleTab(self, self.stylePane)

    self:anchorToDM()
    return self
end

return settingsUI
