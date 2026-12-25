-- Floating draggable HUD launcher button for Direct Messages.

local api = require("api")
local themes = require("direct_messages/lib/core/themes")
local W = require("direct_messages/lib/ui/widgets")

local launcher = {}

local Methods = {}

function Methods:applyTheme(settings, rc, alpha, borderAlpha)
    if self.win == nil then return end
    self.win:Show(settings.showLauncher ~= false)
    if self.btn == nil then return end
    W.setEdgeBorderColor(self.btn._edges, W.BORDER_DARK, borderAlpha)
    W.setDrawableColor(self.btn._fill, self.btn._hasUnread and rc.unreadFill or rc.launcherBg, alpha)
    W.setDrawableColor(self.btn._accent, self.btn._hasUnread and rc.unread or rc.accent)
end

function Methods:updateUnread(count, rc, alpha)
    if self.btn == nil then return end
    local bgC = rc.launcherBg or W.TONE_BTN
    local unreadC = rc.unread or { 0.88, 0.25, 0.31, 1 }
    local unreadFill = rc.unreadFill or { 0.88, 0.25, 0.31, 0.26 }
    local isLight = themes.isLight(bgC)
    local has = (count > 0)

    self.btn._hasUnread = has
    if self.btn._lastCount ~= count then
        self.btn._lastCount = count
        self.btn._label:SetText(has and ("DMs (" .. tostring(count) .. ")") or "DMs")
    end
    W.setTextStyle(self.btn._label, has and W.TEXT_WHITE or (isLight and W.TEXT_BODY_LIGHT or W.TEXT_TAB_DARK), has or not isLight)
    W.setDrawableColor(self.btn._fill, has and unreadFill or bgC, alpha or 0.95)
    W.setDrawableColor(self.btn._accent, has and unreadC or (rc.accent or { 0.90, 0.58, 0.98, 1 }))
end

function Methods:resetPosition()
    if self.win ~= nil then W.reanchor(self.win, "UIParent", -440, 8, "TOPRIGHT") end
end

function Methods:free()
    if self.win ~= nil then api.Interface:Free(self.win); self.win = nil end
end

function launcher.create(position, visible, callbacks)
    local self = W.bindMethods({ cb = callbacks or {} }, Methods)

    local win = api.Interface:CreateEmptyWindow("directMessagesLauncher", "UIParent")
    win:SetExtent(78, 24)
    if type(position) == "table" and type(position.x) == "number" and type(position.y) == "number" then
        win:AddAnchor("TOPLEFT", "UIParent", position.x, position.y)
    else
        win:AddAnchor("TOPRIGHT", "UIParent", -440, 8)
    end
    if win.SetCloseOnEscape then win:SetCloseOnEscape(false) end
    win:Show(visible ~= false)
    self.win = win

    local btn = W.createHitButton(win, "dmLauncherBtn", 0, 0, 78, 24)
    btn._edges = W.createEdgeBorder(btn, W.BORDER_DARK)
    btn._fill = W.fillDrawable(btn:CreateColorDrawable(W.TONE_BTN[1], W.TONE_BTN[2], W.TONE_BTN[3], W.TONE_BTN[4], "background"), btn, 1)
    btn._accent = W.createRect(btn, 1, 1, 3, 22, { 0.90, 0.58, 0.98, 1 })
    btn._label = W.createLabel(btn, "dmLauncherTxt", "DMs", 4, 3, 72, 18, 11, W.TEXT_TAB_DARK, ALIGN.CENTER)
    btn._hasUnread = false
    btn:RegisterForClicks("RightButton")
    btn:SetHandler("OnClick", function(_, mouseBtn)
        if mouseBtn == "RightButton" then
            if self.cb.onMarkAllRead then
                self.cb.onnarkAllRead()
            end
        else
            if self.cb.onToggle then
                self.cb.onToggle()
            end
        end
    end)
    W.makeWindowDraggable(win, btn, function(x, y) if self.cb.onMoved then self.cb.onMoved(x, y) end end)
    self.btn = btn
    return self
end

return launcher
