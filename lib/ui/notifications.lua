-- Stacked whisper notification cards with native |g emote & avatar rendering.

local api = require("api")
local storeLib = require("direct_messages/lib/core/store")
local themes = require("direct_messages/lib/core/themes")
local W = require("direct_messages/lib/ui/widgets")

local notifications = {}

local MAX_CARDS = 3
local STACK_GAP = 6
local DEFAULT_W = 260
local DEFAULT_H = 46
local DEFAULT_DURATION_MS = 5000

local ANCHOR_OFFSETS = {
    topleft     = { point = "TOPLEFT",     x = 20,  y = 44 },
    topcenter   = { point = "TOP",         x = 0,   y = 44 },
    bottomright = { point = "BOTTOMRIGHT", x = -20, y = -120 },
    bottomleft  = { point = "BOTTOMLEFT",  x = 20,  y = -120 },
    topright    = { point = "TOPRIGHT",    x = -20, y = 44 },
}

local function isStackUpward(settings)
    local pos = type(settings) == "table" and settings.notifyPos or nil
    if type(pos) == "table" and type(pos.y) == "number" then
        local sh = 1080
        if api.Interface and api.Interface.GetScreenHeight then
            local v = tonumber(api.Interface:GetScreenHeight())
            if v and v > 0 then sh = v / W.uiScale() end
        end
        return pos.y > (sh * 0.62)
    end
    local a = type(settings) == "table" and settings.notifyAnchor or "topright"
    return (a == "bottomright" or a == "bottomleft")
end

local function anchorCard(notif, settings, offsetY)
    if notif == nil then return end
    local dy = offsetY or 0
    local pos = type(settings) == "table" and settings.notifyPos or nil
    if type(pos) == "table" and type(pos.x) == "number" and type(pos.y) == "number" then
        W.reanchor(notif, "UIParent", pos.x, pos.y + dy, "TOPLEFT")
        return
    end
    local cfg = ANCHOR_OFFSETS[type(settings) == "table" and settings.notifyAnchor or "topright"] or ANCHOR_OFFSETS.topright
    W.reanchor(notif, "UIParent", cfg.x, cfg.y + dy, cfg.point)
end

local function clearCard(self, card)
    if card.active then
        self.activeCount = math.max(0, (self.activeCount or 0) - 1)
    end
    card.active = false
    card.timerMs = 0
    card.peerKey = nil
    card.lastEmoteKey = nil
    card.lastAvatar = nil
    if card.win ~= nil then card.win:Show(false) end
end

local function computeCardMetrics(card, s)
    local nw = W.clamp(tonumber(s.notifyWidth) or DEFAULT_W, 200, 400)
    local nfs = W.clamp(tonumber(s.notifyFontSize) or 11, 10, 18)
    local msgFs = math.max(10, nfs - 1)
    local hasAvatar = (type(card.senderAvatar) == "string" and card.senderAvatar ~= "")
    local lineH = math.max(15, math.floor(msgFs * 1.40 + 0.5))
    local msgW = nw - 20
    return {
        nw = nw, nfs = nfs, msgFs = msgFs, hasAvatar = hasAvatar,
        senderH = math.max(hasAvatar and 22 or 15, math.floor(nfs * 1.35 + 0.5)),
        lineH = lineH,
        emoteLineH = math.max(24, lineH + 6),
        msgW = msgW,
        perLine = math.max(18, math.floor(msgW / (msgFs * 0.46))),
    }
end

local function resolveCardColors(card, rc)
    local inC = rc.incoming or W.TEXT_WHITE
    if type(card.senderColor) == "table" then
        inC = W.rgbToUnit(card.senderColor, themes.PRESETS.default.incoming, 1)
    end
    local bgC = rc.chatBg or { 0.08, 0.08, 0.10, 1 }
    local isLight = themes.isLight(bgC)
    return {
        sender = inC,
        unread = rc.unread or { 0.88, 0.25, 0.31, 1 },
        bg = bgC,
        isLight = isLight,
        body = isLight and W.TEXT_BODY_LIGHT or W.TEXT_BODY_DARK,
    }
end

local function applyCardFonts(notif, m, col)
    if notif._sender.style then notif._sender.style:SetFontSize(m.nfs) end
    if notif._msg.style then notif._msg.style:SetFontSize(m.msgFs) end
    if notif._emoteMsg ~= nil and notif._emoteMsg.style then
        notif._emoteMsg.style:SetFontSize(m.msgFs)
        W.setTextStyle(notif._emoteMsg, col.body, not col.isLight)
    end
end

local function renderEmoteBody(card, notif, rawMsg, m, isLight)
    local wrapped = storeLib.wrapText(rawMsg, math.max(14, math.floor(m.msgW / (m.msgFs * 0.54))))
    local lineCount = math.min(3, math.max(1, #wrapped))
    local lines = {}
    for i = 1, lineCount do lines[i] = wrapped[i] end
    if #wrapped > 3 then lines[3] = lines[3] .. "..." end

    local msgH = lineCount * m.emoteLineH + 2
    notif._msg:Show(false)
    W.reanchor(notif._emoteMsg, notif, 10, 2 + m.senderH)
    notif._emoteMsg:SetExtent(m.msgW, msgH)

    local key = tostring(m.msgFs) .. "|" .. tostring(m.nw) .. "|" .. tostring(isLight) .. "|" .. table.concat(lines, "\n")
    card.lastEmoteKey = W.setEmoteLines(notif._emoteMsg, lines, key, card.lastEmoteKey)
    notif._emoteMsg:Show(true)
    return msgH
end

local function renderTextBody(card, notif, rawMsg, m)
    if notif._emoteMsg ~= nil then
        notif._emoteMsg:Show(false)
        card.lastEmoteKey = nil
    end
    local maxChars = m.perLine * 3
    local text = (#rawMsg > maxChars) and (rawMsg:sub(1, math.max(4, maxChars - 3)) .. "...") or rawMsg
    local estLines = W.clamp(math.ceil(math.max(1, #text) / m.perLine), 1, 3)
    local msgH = estLines * m.lineH + 2

    notif._msg:SetExtent(m.msgW, m.lineH * 3 + 4)
    notif._msg:SetText(text)
    local measuredH = notif._msg.GetTextHeight and notif._msg:GetTextHeight() or nil
    if type(measuredH) == "number" and measuredH > 0 then
        msgH = W.clamp(math.ceil(measuredH) + 3, m.lineH + 2, m.lineH * 3 + 6)
    end
    W.reanchor(notif._msg, notif, 10, 6 + m.senderH)
    notif._msg:SetExtent(m.msgW, msgH)
    notif._msg:Show(true)
    return msgH
end

local function applyCardChrome(notif, card, m, nh, col, alpha)
    local borderAlpha = W.clamp(alpha + 0.15, 0.35, 1.0)
    notif:SetExtent(m.nw, nh)
    notif._accent:SetExtent(3, nh - 2)
    notif._hit:SetExtent(m.nw - 22, nh - 2)
    W.reanchor(notif._closeBtn, notif, m.nw - 19, 4)

    W.setAvatarSlot(notif._avatarSlot, card.senderAvatar)
    local senderX = m.hasAvatar and 32 or 10
    W.reanchor(notif._sender, notif, senderX, m.hasAvatar and 4 or 5)
    notif._sender:SetExtent(math.max(40, m.nw - senderX - 24), m.senderH)
    notif._sender:SetText(card.senderName or "")

    W.setEdgeBorderColor(notif._edges, W.BORDER_DARK, borderAlpha)
    W.setDrawableColor(notif._bg, col.bg, alpha)
    W.setDrawableColor(notif._accent, col.unread, 1)
    W.setTextStyle(notif._sender, col.sender, not col.isLight)
    W.setTextStyle(notif._msg, col.body, not col.isLight)
end

local function pickTargetCard(cards, peerKey)
    if peerKey ~= nil then
        for _, card in ipairs(cards) do
            if card.active and card.peerKey == peerKey then return card end
        end
    end
    for _, card in ipairs(cards) do
        if not card.active then return card end
    end
    local oldest = cards[1]
    for _, card in ipairs(cards) do
        if (card.orderSeq or 0) < (oldest.orderSeq or 0) then oldest = card end
    end
    return oldest
end

local function buildCard(self, idx, settings)
    local notif = api.Interface:CreateEmptyWindow("directMessagesNotification" .. idx, "UIParent")
    notif:SetExtent(DEFAULT_W, DEFAULT_H)
    anchorCard(notif, settings, 0)
    if notif.SetCloseOnEscape then notif:SetCloseOnEscape(false) end

    notif._edges = W.createEdgeBorder(notif, W.BORDER_DARK)
    notif._bg = W.fillDrawable(notif:CreateColorDrawable(0.08, 0.08, 0.10, 0.95, "background"), notif, 1)
    notif._accent = W.createRect(notif, 1, 1, 3, DEFAULT_H - 2, { 0.88, 0.25, 0.31, 1 })

    local card = {
        win = notif, active = false, peerKey = nil, senderName = "",
        senderColor = nil, senderAvatar = nil, rawText = "",
        timerMs = 0, orderSeq = 0, lastAvatar = nil, lastEmoteKey = nil,
    }

    local hit = W.createHitButton(notif, "dmNotifHit" .. idx, 1, 1, DEFAULT_W - 22, DEFAULT_H - 2)
    hit:SetHandler("OnClick", function()
        local key = card.peerKey
        self:dismissCard(card)
        if key ~= nil and self.handlers.onNotificationClicked then self.handlers.onNotificationClicked(key) end
    end)
    W.enableDrag(hit, function()
        local shiftDown = api.Input and api.Input.IsShiftKeyDown and api.Input:IsShiftKeyDown() == true
        if not shiftDown then return end
        self.draggingCard = card
        notif:StartMoving()
        api.Cursor:ClearCursor()
    end, function()
        if self.draggingCard ~= card then return end
        self.draggingCard = nil
        notif:StopMovingOrSizing()
        api.Cursor:ClearCursor()
        local pos = W.getWidgetPos(notif)
        if pos ~= nil then
            if self.handlers.onNotificationMoved then self.handlers.onNotificationMoved(pos.x, pos.y) end
            self:layout()
        end
    end)
    notif._hit = hit

    notif._avatarSlot = W.createAvatarSlot(notif, "dmNotifAv" .. idx, {
        emoteX = 8, emoteY = -6, emoteW = 22, emoteH = 22, emoteSize = 11,
        imgX = 8, imgY = 4, imgSize = 20,
    })
    notif._sender = W.createLabel(notif, "dmNotifSender" .. idx, "", 10, 5, DEFAULT_W - 34, 15, 11, W.TEXT_WHITE, ALIGN.LEFT)
    notif._msg = W.createTextbox(notif, "dmNotifMsg" .. idx, "", 10, 22, DEFAULT_W - 20, 18, 10, W.TEXT_BODY_DARK, ALIGN.LEFT)
    if notif._msg.SetAutoWordwrap then notif._msg:SetAutoWordwrap(true) end
    if notif._msg.SetLineSpace then notif._msg:SetLineSpace(2) end
    notif._emoteMsg = W.createEmoteWidget(notif, "dmNotifEmote" .. idx, 10, 22, DEFAULT_W - 20, 24, 10, W.TEXT_BODY_DARK, ALIGN.LEFT, 3, 2)
    notif._closeBtn = W.createButton(notif, "dmNotifClose" .. idx, "x", DEFAULT_W - 19, 4, 15, 15, W.TONE_CLOSE_X, function()
        self:dismissCard(card)
    end, 9, W.TONE_CLOSE_HOV)

    notif:Show(false)
    return card
end

local Methods = {}

function Methods:styleCard(card, settings, resolvedColors)
    if card == nil or card.win == nil then return DEFAULT_H end
    local s = settings or self.lastSettings or {}
    local m = computeCardMetrics(card, s)
    local col = resolveCardColors(card, resolvedColors or self.resolvedColors or {})
    local notif = card.win
    local rawMsg = card.rawText or ""

    applyCardFonts(notif, m, col)
    local hasEmote = (string.find(rawMsg, "|g%d+;") ~= nil) and (notif._emoteMsg ~= nil)
    local msgH = hasEmote and renderEmoteBody(card, notif, rawMsg, m, col.isLight) or renderTextBody(card, notif, rawMsg, m)
    local nh = 10 + m.senderH + msgH + 4

    self.durationMs = W.clamp(tonumber(s.notifyDuration) or 5, 2, 15) * 1000
    applyCardChrome(notif, card, m, nh, col, W.clamp(tonumber(s.notifyOpacity) or 95, 30, 100) / 100)
    return nh
end

function Methods:layout(settings, resolvedColors)
    if settings ~= nil then self.lastSettings = settings end
    if resolvedColors ~= nil then self.resolvedColors = resolvedColors end
    if (self.activeCount or 0) <= 0 then return end
    local s = self.lastSettings or {}
    local active = {}
    for _, card in ipairs(self.cards) do
        if card.active then table.insert(active, card) end
    end
    table.sort(active, function(a, b) return (a.orderSeq or 0) > (b.orderSeq or 0) end)

    local stackUp, offsetY = isStackUpward(s), 0
    for _, card in ipairs(active) do
        local h = self:styleCard(card, s, self.resolvedColors)
        anchorCard(card.win, s, stackUp and (-offsetY) or offsetY)
        offsetY = offsetY + h + STACK_GAP
    end
end

function Methods:isVisible()
    return (self.activeCount or 0) > 0
end

function Methods:refreshTimer()
    local dur = self.durationMs or DEFAULT_DURATION_MS
    for _, card in ipairs(self.cards) do
        if card.active then card.timerMs = dur end
    end
end

function Methods:dismissCard(card)
    if card == nil then return end
    clearCard(self, card)
    self:layout()
end

function Methods:dismissForPeer(peerKey)
    if peerKey == nil or (self.activeCount or 0) <= 0 then return end
    local changed = false
    for _, card in ipairs(self.cards) do
        if card.active and card.peerKey == peerKey then clearCard(self, card); changed = true end
    end
    if changed then self:layout() end
end

function Methods:hideAll()
    if (self.activeCount or 0) <= 0 then return end
    for _, card in ipairs(self.cards) do clearCard(self, card) end
    self.activeCount = 0
end

function Methods:show(peerKey, senderName, previewText, opts)
    local options = type(opts) == "table" and opts or {}
    local target = pickTargetCard(self.cards, peerKey)
    local s = self.lastSettings or {}
    self.durationMs = W.clamp(tonumber(s.notifyDuration) or 5, 2, 15) * 1000
    self.seq = (self.seq or 0) + 1

    if not target.active then
        target.active = true
        self.activeCount = (self.activeCount or 0) + 1
    end
    target.peerKey = peerKey
    target.senderName = senderName or ""
    target.senderColor = options.color
    target.senderAvatar = options.avatar
    target.rawText = previewText or ""
    target.orderSeq = self.seq
    target.lastEmoteKey = nil
    target.lastAvatar = nil
    target.timerMs = self.durationMs

    self:layout()
    target.win:Show(true)
    if target.win.Raise then target.win:Raise(3) end
end

function Methods:onUpdate(dt)
    if (self.activeCount or 0) <= 0 then return end
    local step = W.clamp(tonumber(dt) or 16, 0, 250)
    local anyExpired = false
    for _, card in ipairs(self.cards) do
        if card.active and self.draggingCard ~= card and card.timerMs > 0 then
            card.timerMs = card.timerMs - step
            if card.timerMs <= 0 then clearCard(self, card); anyExpired = true end
        end
    end
    if anyExpired then self:layout() end
end

function Methods:free()
    self.draggingCard = nil
    self.activeCount = 0
    for idx, card in ipairs(self.cards) do
        if card.win ~= nil then api.Interface:Free(card.win); card.win = nil end
        self.cards[idx] = nil
    end
end

function notifications.create(settings, handlers)
    local self = W.bindMethods({
        cards = {}, seq = 0, activeCount = 0, durationMs = DEFAULT_DURATION_MS,
        draggingCard = nil, lastSettings = settings, resolvedColors = {},
        handlers = handlers or {},
    }, Methods)
    for idx = 1, MAX_CARDS do
        self.cards[idx] = buildCard(self, idx, settings)
    end
    return self
end

return notifications
