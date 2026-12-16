-- Chat history pane: header, Discord-style message rows, avatars, emotes, scrollbar, and footer.

local api = require("api")
local localMarks = require("direct_messages/lib/core/local_marks")
local themes = require("direct_messages/lib/core/themes")
local scrollbarLib = require("direct_messages/lib/ui/scrollbar")
local W = require("direct_messages/lib/ui/widgets")

local chatPane = {}

local HEADER_H = 22
local FOOTER_H = 26
local MSG_ROW_H = 16
local EMOTE_ROW_H = 24
local DIVIDER_ROW_H = 16
local MSG_INSET = 6
local MAX_ROWS = 34
local SB_HIT_W = scrollbarLib.HIT_W

local function computeAvatarMetrics(fontSize)
    local fs = W.clamp(tonumber(fontSize) or 11, 10, 24)
    local avFontSize = W.clamp(math.floor(fs * 1.80 + 0.5), 22, 34)
    local avBox = math.max(34, math.floor(avFontSize * 1.55 + 0.5))
    local avIndent = math.max(30, math.floor(avFontSize * 1.22 + 0.5) + 8)
    return avFontSize, avBox, avIndent
end

local function formatDiscordTime(timeStr)
    if type(timeStr) ~= "string" or timeStr == "" then return "" end
    local h, m = timeStr:match("^(%d%d?):(%d%d)$")
    local hour = tonumber(h)
    if hour == nil or m == nil then return timeStr end
    local h12 = hour % 12
    if h12 == 0 then h12 = 12 end
    return tostring(h12) .. ":" .. m .. (hour >= 12 and " PM" or " AM")
end

function chatPane.getBodyWidth(winWidth, sidebarWidth, fontSize, hasAvatar)
    local w = W.clamp(tonumber(winWidth) or 510, 380, 760)
    local sw = W.clamp(tonumber(sidebarWidth) or 148, 110, 220)
    local chatW = math.max(180, w - W.PAD * 2 - W.GAP - sw)
    local mRowW = math.max(120, chatW - MSG_INSET - SB_HIT_W - 2)
    local avIndent = 0
    if hasAvatar then
        local _, _, indent = computeAvatarMetrics(fontSize)
        avIndent = indent
    end
    return math.max(60, mRowW - avIndent)
end

function chatPane.getCharsPerLine(winWidth, sidebarWidth, fontSize, hasAvatar)
    local fs = W.clamp(tonumber(fontSize) or 11, 10, 24)
    local bodyW = chatPane.getBodyWidth(winWidth, sidebarWidth, fs, hasAvatar)
    return math.max(12, math.floor((bodyW - 6) / (fs * 0.47)))
end

local function getLineHeight(line, msgRowH, emoteRowH, divRowH)
    if line == nil then return msgRowH or MSG_ROW_H end
    if line.kind == "date" or line.kind == "new" then return divRowH or DIVIDER_ROW_H end
    if line.hasEmote then return emoteRowH or EMOTE_ROW_H end
    return msgRowH or MSG_ROW_H
end

local function computeMaxOffset(lines, viewportH, groupGap, msgRowH, emoteRowH, divRowH)
    local total = #lines
    if total == 0 then return 0 end
    local used, firstVisible = 0, total
    for idx = total, 1, -1 do
        local h = getLineHeight(lines[idx], msgRowH, emoteRowH, divRowH)
        if idx < total and lines[idx + 1] ~= nil and lines[idx + 1].kind == "header"
            and lines[idx].kind ~= "date" and lines[idx].kind ~= "new" then
            h = h + groupGap
        end
        if used + h > viewportH then break end
        used = used + h
        firstVisible = idx
    end
    return math.max(0, firstVisible - 1)
end

local function buildHeader(self, pane, onScroll)
    self.headerBg   = W.createRect(pane, 1, 1, self.width - 2, HEADER_H - 1, { 0.085, 0.088, 0.105, 0.98 })
    self.headerLine = W.createRect(pane, 1, HEADER_H, self.width - 2, 1, W.BORDER_SUBTLE)

    local hit = W.createHitButton(pane, "dmChatHit", 1, 1, self.width - 2, self.bodyH - 2, true)
    hit:SetHandler("OnClick", function(_, mouseBtn)
        self.cb.onClearSearchFocus()
        if mouseBtn == "RightButton" then
            if self.activeTabEntry ~= nil then self.cb.onOpenContextMenu(self.activeTabEntry) end
        else
            self.cb.onHideContextMenu()
        end
    end)
    hit:SetHandler("OnWheelUp", function() onScroll(-3) end)
    hit:SetHandler("OnWheelDown", function() onScroll(3) end)
    self.hitBtn = hit

    self.avatarSlot = W.createAvatarSlot(pane, "dmChatAvatar", {
        emoteX = 6, emoteY = -8, emoteW = 26, emoteH = 26, emoteSize = 14,
        imgX = 6, imgY = 2, imgSize = 18,
    })
    self.atLabel = W.createLabel(pane, "dmChatAt", "@", 8, 3, 14, 16, 12, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.titleLabel = W.createLabel(pane, "dmChatTitle", "No Conversation", 20, 3, self.width - 46, 16, 11, W.TEXT_WHITE, ALIGN.LEFT)
    self.closeBtn = W.createButton(pane, "dmWinClose", "x", self.width - 21, 2, 18, 17, W.TONE_BTN, function()
        self.cb.onCloseWindow()
    end, 11, W.TONE_CLOSE_HOV, "Close Window")
end

local function buildRow(self, pane, i, onScroll)
    local row = api.Interface:CreateWidget("emptywidget", "dmMsgRow" .. i, pane)
    row:AddAnchor("TOPLEFT", pane, MSG_INSET, HEADER_H + 3)
    row:SetExtent(300, MSG_ROW_H)

    local hit = W.createHitButton(row, "dmMsgHit" .. i, nil, nil, nil, nil, true)
    hit:AddAnchor("TOPLEFT", row, 0, 0); hit:AddAnchor("BOTTOMRIGHT", row, 0, 0)
    hit:SetHandler("OnClick", function(_, mouseBtn)
        self.cb.onClearSearchFocus()
        if mouseBtn == "RightButton" then
            if row.lineKind == "header" and row.lineDirection == "out" then self.cb.onOpenSelfContextMenu()
            elseif self.activeTabEntry ~= nil then self.cb.onOpenContextMenu(self.activeTabEntry) end
        else
            self.cb.onHideContextMenu()
        end
    end)
    hit:SetHandler("OnWheelUp", function() onScroll(-3) end)
    hit:SetHandler("OnWheelDown", function() onScroll(3) end)
    row.hitBtn = hit

    row.headerAvatarSlot = W.createAvatarSlot(row, "dmMsgHdrAv" .. i, {
        emoteX = 0, emoteY = -5, emoteW = 34, emoteH = 34, emoteSize = 22,
        imgX = 0, imgY = 1, imgSize = 28,
    })
    row.senderLabel = W.createLabel(row, "dmMsgSender" .. i, "", 0, 0, 200, MSG_ROW_H, 11, W.TEXT_WHITE, ALIGN.LEFT)
    row.timeLabel   = W.createLabel(row, "dmMsgTime" .. i, "", 90, 0, 74, MSG_ROW_H, 10, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    row.bodyLabel   = W.createTextbox(row, "dmMsgBody" .. i, "", 0, 0, 300, MSG_ROW_H, 11, W.TEXT_BODY_DARK, ALIGN.LEFT)
    row.emoteWidget = W.createEmoteWidget(row, "dmMsgEmote" .. i, 0, 0, 300, EMOTE_ROW_H, 11, W.TEXT_BODY_DARK)
    row.bodyWidth = 294

    local divCol = { W.BORDER_SUBTLE[1], W.BORDER_SUBTLE[2], W.BORDER_SUBTLE[3], 0.85 }
    row.divLeft  = W.createRect(row, 2, 8, 100, 1, divCol, "artwork", "TOPLEFT"); row.divLeft:SetVisible(false)
    row.divRight = W.createRect(row, -2, 8, 100, 1, divCol, "artwork", "TOPRIGHT"); row.divRight:SetVisible(false)
    row.divLabel = W.createLabel(row, "dmMsgDiv" .. i, "", 104, 1, 64, 14, 9, W.TEXT_MUTED_DARK, ALIGN.CENTER); row.divLabel:Show(false)

    row:SetHandler("OnWheelUp", function() onScroll(-3) end)
    row:SetHandler("OnWheelDown", function() onScroll(3) end)
    row.isVisible = false
    row.lastDivVisible = false
    row.emoteVisible = false
    row.bodyVisible = true
    row.hasHeaderText = false
    row.isTransStyle = false
    row.lastStyleVer = 0
    row.renderedLine = nil
    row.renderedVer = 0
    row:Show(false)
    return row
end

local function buildFooter(self, pane)
    self.emptyLabel = W.createTextbox(pane, "dmChatEmpty", "No whispers yet.\n\nWhen someone whispers you, a new DM tab appears on the left.", MSG_INSET + 2, HEADER_H + 14, self.width - 30, 90, 11, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.footerBg   = W.createRect(pane, 1, -1, self.width - 2, FOOTER_H - 1, { 0.078, 0.081, 0.096, 0.98 }, "background", "BOTTOMLEFT")
    self.footerLine = W.createRect(pane, 1, -FOOTER_H, self.width - 2, 1, W.BORDER_SUBTLE, "background", "BOTTOMLEFT")
    self.replyHintLabel = W.createLabel(pane, "dmReplyHint", "Waiting for whispers...", MSG_INSET, self.bodyH - FOOTER_H + 6, self.width - 68, 15, 10, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.latestBtn = W.createButton(pane, "dmScrollLatestBtn", "Latest*", self.width - 56, self.bodyH - FOOTER_H + 5, 50, 16, W.TONE_BLUE, function()
        self:scrollToBottom()
    end, 10, W.TONE_HOVER)
    self.latestBtn:Show(false)
end

local function hideRow(row)
    if not row.isVisible then return end
    row.isVisible = false
    row.renderedLine = nil
    row:Show(false); row.lineKind = nil; row.lineDirection = nil
    W.setAvatarSlot(row.headerAvatarSlot, nil)
    if row.emoteWidget ~= nil and row.emoteVisible then
        row.emoteWidget:Show(false); row.emoteVisible = false; row.lastEmoteText = nil
    end
end

local function renderDivider(row, line, ctx)
    W.setAvatarSlot(row.headerAvatarSlot, nil)
    if row.emoteWidget ~= nil and row.emoteVisible then
        row.emoteWidget:Show(false); row.emoteVisible = false; row.lastEmoteText = nil
    end
    if row.hasHeaderText then
        row.senderLabel:SetText(""); row.timeLabel:SetText("")
        row.hasHeaderText = false
    end
    if row.bodyVisible then row.bodyLabel:Show(false); row.bodyVisible = false end
    local isNew = (line.kind == "new")
    local col = isNew and ctx.unreadC or ctx.divC
    W.setDrawableColor(row.divLeft, col, 0.85); W.setDrawableColor(row.divRight, col, 0.85)
    row.divLabel:SetText(line.label or ""); W.setTextStyle(row.divLabel, isNew and ctx.unreadC or ctx.mutedC)
end

local function renderHeader(self, row, line, ctx)
    local hdrAvatar = (line.direction == "out") and self.selfAvatar or self.activeTabAvatar
    if type(hdrAvatar) == "string" and hdrAvatar ~= "" and row.headerAvatarSlot ~= nil then
        W.reanchorAvatarSlot(
            row.headerAvatarSlot, row,
            0, math.floor((ctx.baseRowH * 2 - ctx.avBox) / 2) - 9,
            0, math.max(0, math.floor((ctx.baseRowH * 2 - ctx.avImgSize) / 2))
        )
        W.setAvatarSlot(row.headerAvatarSlot, hdrAvatar)
    else
        W.setAvatarSlot(row.headerAvatarSlot, nil)
    end

    local senderText = line.sender or ""
    local maxSenderW = math.max(40, ctx.bodyW - ctx.timeW - 8)
    local measuredW = self.senderWidthCache[senderText]
    if measuredW == nil then
        measuredW = (row.senderLabel.style and row.senderLabel.style.GetTextWidth)
            and row.senderLabel.style:GetTextWidth(senderText) or false
        self.senderWidthCache[senderText] = measuredW
    end
    local senderW = (type(measuredW) == "number" and measuredW > 0)
        and math.min(maxSenderW, math.ceil(measuredW) + 2)
        or math.min(maxSenderW, math.floor(#senderText * ctx.fs * 0.56) + 4)

    if row.lastSenderX ~= ctx.contentX then
        row.lastSenderX = ctx.contentX
        W.reanchor(row.senderLabel, row, ctx.contentX, 0)
    end
    row.senderLabel:SetExtent(senderW + 2, ctx.baseRowH); row.senderLabel:SetText(senderText)
    W.setTextStyle(row.senderLabel, line.direction == "out" and ctx.outC or ctx.inC)

    local timeX = ctx.contentX + senderW + 6
    if row.lastTimeX ~= timeX or row.lastTimeY ~= ctx.timeOffsetY then
        row.lastTimeX, row.lastTimeY = timeX, ctx.timeOffsetY
        W.reanchor(row.timeLabel, row, timeX, ctx.timeOffsetY)
    end
    row.timeLabel:SetExtent(math.max(40, ctx.bodyW - senderW - 6), ctx.baseRowH)
    local fmtTime = line._fmtTime
    if fmtTime == nil then
        fmtTime = formatDiscordTime(line.time or "")
        line._fmtTime = fmtTime
    end
    row.timeLabel:SetText(fmtTime)
    row.hasHeaderText = true
    if row.bodyVisible then row.bodyLabel:Show(false); row.bodyVisible = false end
    if row.emoteWidget ~= nil and row.emoteVisible then
        row.emoteWidget:Show(false); row.emoteVisible = false; row.lastEmoteText = nil
    end
end

local function renderBody(row, line, lineH, ctx)
    W.setAvatarSlot(row.headerAvatarSlot, nil)
    if row.hasHeaderText then
        row.senderLabel:SetText(""); row.timeLabel:SetText("")
        row.hasHeaderText = false
    end
    local isTrans = (line.isTranslation == true)
    if row.isTransStyle ~= isTrans or row.lastStyleVer ~= ctx.styleVer then
        local col = isTrans and ctx.mutedC or ctx.bodyC
        W.setTextStyle(row.bodyLabel, col, ctx.bodyShadow)
        if row.emoteWidget ~= nil then
            W.setTextStyle(row.emoteWidget, col, ctx.bodyShadow)
            row.lastEmoteText = nil
        end
        row.isTransStyle = isTrans
        row.lastStyleVer = ctx.styleVer
    end
    local textVal = line.text or ""
    if line.hasEmote and row.emoteWidget ~= nil then
        if row.lastEmoteX ~= ctx.contentX then
            row.lastEmoteX = ctx.contentX
            W.reanchor(row.emoteWidget, row, ctx.contentX, 0)
        end
        if row.lastEmoteW ~= ctx.bodyW or row.lastEmoteH ~= lineH then
            row.lastEmoteW, row.lastEmoteH = ctx.bodyW, lineH
            row.emoteWidget:SetExtent(ctx.bodyW, lineH)
        end
        local key, ok = W.setEmoteLine(row.emoteWidget, textVal, textVal, row.lastEmoteText)
        if ok then
            row.lastEmoteText = key
            if row.bodyVisible then row.bodyLabel:Show(false); row.bodyVisible = false end
            if not row.emoteVisible then row.emoteWidget:Show(true); row.emoteVisible = true end
            return
        end
        if row.emoteVisible then row.emoteWidget:Show(false); row.emoteVisible = false end
    elseif row.emoteWidget ~= nil and row.emoteVisible then
        row.emoteWidget:Show(false); row.emoteVisible = false; row.lastEmoteText = nil
    end
    if row.lastBodyX ~= ctx.contentX then
        row.lastBodyX = ctx.contentX
        W.reanchor(row.bodyLabel, row, ctx.contentX, 0)
    end
    if row.lastBodyW ~= ctx.bodyW or row.lastBodyH ~= lineH then
        row.lastBodyW, row.lastBodyH = ctx.bodyW, lineH
        row.bodyLabel:SetExtent(ctx.bodyW, lineH)
    end
    row.bodyLabel:SetText(textVal)
    if not row.bodyVisible then row.bodyLabel:Show(true); row.bodyVisible = true end
end

local Methods = {}

function Methods:layout(win, chatX, chatW, bodyH)
    self.width, self.bodyH = chatW, bodyH
    self.viewportH = bodyH - HEADER_H - FOOTER_H - 4
    self.renderVer = (self.renderVer or 0) + 1
    self._lastHdrKey = nil

    W.reanchor(self.pane, win, chatX, W.PAD)
    self.pane:SetExtent(chatW, bodyH)
    self.hitBtn:SetExtent(chatW - 2, bodyH - 2)
    self.headerBg:SetExtent(chatW - 2, HEADER_H - 1)
    self.headerLine:SetExtent(chatW - 2, 1)
    self.titleLabel:SetExtent(math.max(60, chatW - 46), 16)
    W.reanchor(self.closeBtn, self.pane, chatW - 21, 2)
    self.footerBg:SetExtent(chatW - 2, FOOTER_H - 1)
    self.footerLine:SetExtent(chatW - 2, 1)
    W.reanchor(self.replyHintLabel, self.pane, MSG_INSET, bodyH - FOOTER_H + 6)
    self.replyHintLabel:SetExtent(math.max(60, chatW - 68), 15)
    W.reanchor(self.latestBtn, self.pane, chatW - 56, bodyH - FOOTER_H + 5)
    self.scrollbar:layout(self.pane, chatW - SB_HIT_W - 2, HEADER_H + 3, self.viewportH)

    local mRowW = math.max(120, chatW - MSG_INSET - SB_HIT_W - 2)
    self.msgRowW = mRowW
    local rowH, emoteH, divH = self.msgRowH or MSG_ROW_H, self.emoteRowH or EMOTE_ROW_H, self.dividerRowH or DIVIDER_ROW_H
    local divSideW = math.max(16, math.floor((mRowW - 72) / 2))
    self.emptyLabel:SetExtent(math.max(80, mRowW - 4), 90)

    for _, row in ipairs(self.rows) do
        row:SetExtent(mRowW, rowH)
        row.bodyWidth = mRowW
        row.lastY, row.lastH = nil, nil
        row.lastSenderX, row.lastTimeX, row.lastTimeY = nil, nil, nil
        row.lastBodyX, row.lastBodyW, row.lastBodyH = nil, mRowW, rowH
        row.lastEmoteX, row.lastEmoteW, row.lastEmoteH = nil, mRowW, emoteH
        row.bodyLabel:SetExtent(row.bodyWidth, rowH)
        if row.emoteWidget ~= nil then row.emoteWidget:SetExtent(row.bodyWidth, emoteH); row.lastEmoteText = nil end
        row.divLeft:SetExtent(divSideW, 1)
        row.divRight:SetExtent(divSideW, 1)
        W.reanchor(row.divLabel, row, math.floor((mRowW - 64) / 2), 1)
        row.divLabel:SetExtent(64, math.max(14, divH - 2))
    end
end

function Methods:applyTheme(rc, alpha, borderAlpha)
    self.lastColors = rc
    self.renderVer = (self.renderVer or 0) + 1
    self.styleVer = (self.styleVer or 0) + 1
    self._lastHdrKey = nil
    W.setEdgeBorderColor(self.pane._edges, W.BORDER_DARK, borderAlpha)
    W.setDrawableColor(self.pane._bg, rc.chatBg, alpha)
    W.setDrawableColor(self.headerBg, rc.chatHdr, alpha)
    W.setDrawableColor(self.headerLine, rc.divider, borderAlpha)
    W.setDrawableColor(self.footerBg, rc.chatFoot, alpha)
    W.setDrawableColor(self.footerLine, rc.divider, borderAlpha)
    W.setTextStyle(self.atLabel, rc.mutedChat, not rc.chatIsLight)
    W.setTextStyle(self.titleLabel, nil, not rc.chatIsLight)
    W.setTextStyle(self.replyHintLabel, rc.mutedChat, not rc.chatIsLight)
    W.setTextStyle(self.emptyLabel, rc.mutedChat, not rc.chatIsLight)
end

function Methods:applyTypography(settings, rc)
    local fs = W.clamp(tonumber(settings.fontSize) or 11, 10, 24)
    local timeFs, divFs = W.clamp(fs - 2, 9, 16), W.clamp(fs - 2, 9, 14)
    local msgRowH = math.max(16, math.floor(fs * 1.45 + 0.5))
    local emoteRowH = math.max(24, msgRowH + 6)
    local divRowH = math.max(16, math.floor(fs * 1.25 + 0.5))
    local mRowW = self.msgRowW or math.max(120, self.width - MSG_INSET - SB_HIT_W - 2)
    local avFontSize, avBox, avIndent = computeAvatarMetrics(fs)
    local fontChanged = (self.fontSize ~= fs)
    local lightChanged = (self.lastChatIsLight ~= rc.chatIsLight)

    self.fontSize, self.lastChatIsLight = fs, rc.chatIsLight
    self.msgRowH, self.emoteRowH, self.dividerRowH = msgRowH, emoteRowH, divRowH
    self.timeColW = math.max(58, math.floor(timeFs * 5.8 + 0.5))
    self.avatarBox, self.avatarIndent = avBox, avIndent
    self.avatarImgSize = W.clamp(avIndent - 6, 26, 40)
    self.groupSpacing = W.clamp(tonumber(settings.groupSpacing) or 4, 0, 12)
    if fontChanged then
        self.senderWidthCache = {}
        self.renderVer = (self.renderVer or 0) + 1
    elseif lightChanged then
        self.renderVer = (self.renderVer or 0) + 1
    end

    local divLineY, shadow = math.floor(divRowH / 2), not rc.chatIsLight
    for _, row in ipairs(self.rows) do
        if fontChanged then
            local bw = row.bodyWidth or (mRowW - 6)
            row.bodyLabel:SetExtent(bw, msgRowH)
            row.lastBodyW, row.lastBodyH = bw, msgRowH
            if row.emoteWidget ~= nil then
                row.emoteWidget:SetExtent(bw, emoteRowH)
                row.lastEmoteW, row.lastEmoteH = bw, emoteRowH
            end
            row.lastY, row.lastH = nil, nil
            W.resizeAvatarSlot(row.headerAvatarSlot, avBox, avFontSize, self.avatarImgSize, true)
            W.reanchor(row.divLeft, row, 2, divLineY, "TOPLEFT")
            W.reanchor(row.divRight, row, -2, divLineY, "TOPRIGHT")
            row.divLabel:SetExtent(64, math.max(14, divRowH - 2))
            if row.senderLabel.style then row.senderLabel.style:SetFontSize(fs) end
            if row.bodyLabel.style then row.bodyLabel.style:SetFontSize(fs) end
            if row.timeLabel.style then row.timeLabel.style:SetFontSize(timeFs) end
            if row.divLabel.style then row.divLabel.style:SetFontSize(divFs) end
            if row.emoteWidget ~= nil and row.emoteWidget.style then row.emoteWidget.style:SetFontSize(fs) end
        end
        if fontChanged or lightChanged then
            if row.senderLabel.style then row.senderLabel.style:SetShadow(shadow) end
            if row.divLabel.style then row.divLabel.style:SetShadow(shadow) end
        end
        W.setTextStyle(row.bodyLabel, rc.bodyText, shadow)
        W.setTextStyle(row.timeLabel, rc.mutedChat, shadow)
        if row.emoteWidget ~= nil then
            W.setTextStyle(row.emoteWidget, rc.bodyText, shadow)
            if fontChanged or lightChanged then row.lastEmoteText = nil end
        end
        row.isTransStyle = false
        row.lastStyleVer = self.styleVer or 0
    end
end

function Methods:applyPalette(p)
    if p == nil then return end
    W.setBtnStyle(self.closeBtn, p.btn, W.TONE_CLOSE_HOV, p.btnText, p.btnShadow)
    W.setBtnStyle(self.latestBtn, p.activeBtn, p.btnHover, p.activeBtnText, p.activeShadow)
end

function Methods:getMaxOffset(lines, gap)
    local count = #lines
    if self._moLines == lines and self._moCount == count and self._moVp == self.viewportH
        and self._moGap == gap and self._moRow == self.msgRowH
        and self._moEmote == self.emoteRowH and self._moDiv == self.dividerRowH then
        return self._moVal
    end
    local val = computeMaxOffset(lines, self.viewportH, gap, self.msgRowH, self.emoteRowH, self.dividerRowH)
    self._moLines, self._moCount, self._moVp = lines, count, self.viewportH
    self._moGap, self._moRow, self._moEmote, self._moDiv = gap, self.msgRowH, self.emoteRowH, self.dividerRowH
    self._moVal = val
    return val
end

function Methods:scrubScrollFromMouse()
    local maxOffset = self:getMaxOffset(self.displayLines, self.effectiveGroupGap or self.groupSpacing or 4)
    self.scrollbar:applyFromMouse(maxOffset, self.msgOffset, function(nextOffset)
        self.msgOffset, self.pinnedToBottom = nextOffset, (nextOffset >= maxOffset)
        self:renderMessages()
    end)
end

function Methods:setContent(activeTab, displayLines, selfAvatar, rc)
    local markRev = localMarks.getRevision()
    if self._lastMarkRev ~= markRev then
        self._lastMarkRev = markRev
        self.renderVer = (self.renderVer or 0) + 1
        self._lastHdrKey = nil
    end
    local nextColors = rc or self.lastColors or {}
    if nextColors ~= self.lastColors then
        self.lastColors = nextColors
        self.renderVer = (self.renderVer or 0) + 1
        self._lastHdrKey = nil
    end
    if self.selfAvatar ~= selfAvatar then
        self.selfAvatar = selfAvatar
        self.renderVer = (self.renderVer or 0) + 1
    end
    local titleColor = self.lastColors.chatIsLight and W.TEXT_BODY_LIGHT or W.TEXT_WHITE
    local mutedColor = self.lastColors.mutedChat or W.TEXT_MUTED_DARK

    if activeTab == nil then
        if self.activeTabAvatar ~= nil or self.activeTabColor ~= nil then
            self.renderVer = (self.renderVer or 0) + 1
        end
        self.activeTabEntry, self.activeTabColor, self.activeTabAvatar = nil, nil, nil
        self._tabColorR, self._tabColorG, self._tabColorB = nil, nil, nil
        W.setAvatarSlot(self.avatarSlot, nil)
        if self._lastHdrKey ~= "__empty__" then
            self._lastHdrKey = "__empty__"
            self.atLabel:Show(false)
            W.reanchor(self.titleLabel, self.pane, 10, 3)
            self.titleLabel:SetExtent(math.max(60, self.width - 36), 16)
            self.titleLabel:SetText("No Conversation"); W.setTextStyle(self.titleLabel, mutedColor)
            self.replyHintLabel:SetText("Waiting for whispers...")
        end
        self.displayLines = {}
        self.emptyLabel:Show(true)
    else
        self.activeTabEntry = {
            key = activeTab.key, name = activeTab.name, unread = activeTab.unread or 0,
            pinned = activeTab.pinned == true, muted = activeTab.muted == true,
            color = activeTab.color, avatar = activeTab.avatar,
        }
        local cr, cg, cb = nil, nil, nil
        if type(activeTab.color) == "table" then cr, cg, cb = activeTab.color.r, activeTab.color.g, activeTab.color.b end
        if cr ~= self._tabColorR or cg ~= self._tabColorG or cb ~= self._tabColorB then
            self._tabColorR, self._tabColorG, self._tabColorB = cr, cg, cb
            self.activeTabColor = (cr ~= nil) and W.rgbToUnit(activeTab.color, themes.PRESETS.default.incoming, 1) or nil
            self.renderVer = (self.renderVer or 0) + 1
            self._lastHdrKey = nil
        end
        local hasChatAv = W.isRenderableAvatar(activeTab.avatar)
        local nextAv = hasChatAv and activeTab.avatar or nil
        if self.activeTabAvatar ~= nextAv then
            self.activeTabAvatar = nextAv
            self.renderVer = (self.renderVer or 0) + 1
            self._lastHdrKey = nil
        end
        W.setAvatarSlot(self.avatarSlot, activeTab.avatar)
        local hdrKey = activeTab.key .. "|" .. activeTab.name
        if self._lastHdrKey ~= hdrKey then
            self._lastHdrKey = hdrKey
            self.atLabel:Show(not hasChatAv)
            local titleX = hasChatAv and 32 or 20
            W.reanchor(self.titleLabel, self.pane, titleX, 3)
            self.titleLabel:SetExtent(math.max(60, self.width - titleX - 26), 16)
            self.titleLabel:SetText(activeTab.name); W.setTextStyle(self.titleLabel, self.activeTabColor or titleColor)
            self.replyHintLabel:SetText("/w " .. activeTab.name .. " <message>")
        end
        self.displayLines = displayLines or {}
        local isEmpty = (#self.displayLines == 0)
        self.emptyLabel:Show(isEmpty)
        if isEmpty then self.emptyLabel:SetText("No messages in this tab yet.") end
    end
    self:renderMessages()
end

function Methods:renderMessages()
    local lines = self.displayLines or {}
    local hasAnyAvatar = (self.activeTabAvatar ~= nil) or (self.selfAvatar ~= nil)
    local avBox = self.avatarBox or 34
    local contentX = hasAnyAvatar and (self.avatarIndent or (avBox + 2)) or 0
    local gap = hasAnyAvatar and math.max(self.groupSpacing or 4, 8) or (self.groupSpacing or 4)
    self.effectiveGroupGap = gap

    local maxOffset = self:getMaxOffset(lines, gap)
    self.msgOffset = self.pinnedToBottom and maxOffset or W.clamp(self.msgOffset or 0, 0, maxOffset)
    if self.msgOffset >= maxOffset then self.pinnedToBottom = true end

    local rc, fs = self.lastColors or {}, self.fontSize or 11
    local mRowW = self.msgRowW or math.max(120, self.width - MSG_INSET - SB_HIT_W - 2)
    local ctx = self._ctx
    ctx.inC = self.activeTabColor or rc.incoming or W.TEXT_WHITE
    ctx.outC = rc.outgoing or W.TEXT_WHITE
    ctx.unreadC = rc.unread or { 0.88, 0.25, 0.31, 1 }
    ctx.divC = rc.divider or W.BORDER_SUBTLE
    ctx.mutedC = rc.mutedChat or W.TEXT_MUTED_DARK
    ctx.bodyC = rc.bodyText or W.TEXT_BODY_DARK
    ctx.bodyShadow = not rc.chatIsLight
    ctx.styleVer = self.styleVer or 0
    ctx.avBox, ctx.avImgSize, ctx.contentX = avBox, self.avatarImgSize or 28, contentX
    ctx.bodyW, ctx.timeW, ctx.baseRowH, ctx.fs = math.max(60, mRowW - contentX), self.timeColW or 60, self.msgRowH or MSG_ROW_H, fs
    ctx.timeOffsetY = math.max(1, math.floor((fs - W.clamp(fs - 2, 9, 16)) * 0.55))

    local topY = HEADER_H + 3
    local cursorY, maxBottomY, overflowed, visibleCount, prevKind = topY, topY + self.viewportH, false, 0, nil
    local renderVer = self.renderVer or 0

    for i, row in ipairs(self.rows) do
        local line = (not overflowed) and lines[self.msgOffset + i] or nil
        local lineH = line and getLineHeight(line, self.msgRowH, self.emoteRowH, self.dividerRowH) or 0
        local nextY = cursorY
        if line ~= nil and i > 1 and line.kind == "header" and prevKind ~= "date" and prevKind ~= "new" then
            nextY = nextY + gap
        end

        if line == nil or (nextY + lineH > maxBottomY) then
            if line ~= nil then overflowed = true end
            hideRow(row)
        else
            row.lineKind, row.lineDirection = line.kind, line.direction
            if row.lastH ~= lineH then
                row.lastH = lineH
                row:SetHeight(lineH)
            end
            if row.lastY ~= nextY then
                row.lastY = nextY
                W.reanchor(row, self.pane, MSG_INSET, nextY)
            end
            if not row.isVisible then
                row.isVisible = true
                row:Show(true)
            end
            cursorY, visibleCount, prevKind = nextY + lineH, visibleCount + 1, line.kind

            if row.renderedLine ~= line or row.renderedVer ~= renderVer then
                row.renderedLine = line
                row.renderedVer = renderVer
                local isDiv = (line.kind == "date" or line.kind == "new")
                if row.lastDivVisible ~= isDiv then
                    row.lastDivVisible = isDiv
                    row.divLeft:SetVisible(isDiv); row.divRight:SetVisible(isDiv); row.divLabel:Show(isDiv)
                end
                if isDiv then renderDivider(row, line, ctx)
                elseif line.kind == "header" then renderHeader(self, row, line, ctx)
                else renderBody(row, line, lineH, ctx) end
            end
        end
    end
    self.scrollbar:update(#lines, visibleCount, self.msgOffset, maxOffset)
    local showLatest = (not self.pinnedToBottom) and maxOffset > 0
    if self._lastLatestVis ~= showLatest then
        self._lastLatestVis = showLatest
        self.latestBtn:Show(showLatest)
    end
end

function Methods:scrollToBottom()
    self.pinnedToBottom = true
    self:renderMessages()
end

function Methods:onUpdate(isWinVisible)
    self.scrollbar:onUpdate(isWinVisible, self._scrubFn)
end

function Methods:stopDrag()
    self.scrollbar:stopDrag()
end

function Methods:getTextMeasureFn()
    local fs = self.fontSize or 11
    if self._measureFn ~= nil and self._measureFs == fs then
        return self._measureFn
    end
    local probe = self.rows and self.rows[1] and self.rows[1].senderLabel or nil
    local style = probe and probe.style or nil
    local getW = style and style.GetTextWidth or nil
    if getW == nil then return nil end
    local emoteW = math.max(20, math.floor(fs * 1.55 + 0.5))
    local fn = function(str)
        if type(str) ~= "string" or str == "" then return 0 end
        if string.find(str, "|", 1, true) == nil then
            local measured = getW(style, str)
            return (type(measured) == "number" and measured > 0) and measured or nil
        end
        local plain, emoteCount = str:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|g%d+;", "")
        local w = 0
        if plain ~= "" then
            local measured = getW(style, plain)
            if type(measured) ~= "number" or measured <= 0 then return nil end
            w = measured
        end
        return w + emoteCount * emoteW
    end
    self._measureFn = fn
    self._measureFs = fs
    return fn
end

function Methods:getDragTargets()
    local list = { self.pane, self.hitBtn }
    for _, row in ipairs(self.rows) do
        table.insert(list, row)
        table.insert(list, row.hitBtn)
    end
    return list
end

function chatPane.create(win, chatX, chatW, bodyH, callbacks)
    local self = W.bindMethods({
        cb = callbacks or {}, width = chatW, bodyH = bodyH,
        viewportH = bodyH - HEADER_H - FOOTER_H - 4,
        groupSpacing = 4, lastColors = {}, rows = {}, displayLines = {},
        msgOffset = 0, pinnedToBottom = true,
        renderVer = 1, styleVer = 1, senderWidthCache = {}, _ctx = {},
    }, Methods)

    local pane = W.createBox(win, "dmChatPane", chatX, W.PAD, chatW, bodyH, W.rgbToUnit(themes.PRESETS.default.chatBg, themes.PRESETS.default.chatBg, 0.98))
    self.pane = pane

    local function scrollMessages(delta)
        self.cb.onHideContextMenu()
        local maxOffset = self:getMaxOffset(self.displayLines, self.effectiveGroupGap or self.groupSpacing or 4)
        self.msgOffset = W.clamp(self.msgOffset + delta, 0, maxOffset)
        self.pinnedToBottom = (self.msgOffset >= maxOffset)
        self:renderMessages()
    end
    pane:SetHandler("OnWheelUp", function() scrollMessages(-3) end)
    pane:SetHandler("OnWheelDown", function() scrollMessages(3) end)

    buildHeader(self, pane, scrollMessages)
    for i = 1, MAX_ROWS do self.rows[i] = buildRow(self, pane, i, scrollMessages) end
    self._scrubFn = function() self:scrubScrollFromMouse() end
    self.scrollbar = scrollbarLib.create(pane, "dmScrollTrack", chatW - SB_HIT_W - 2, HEADER_H + 3, self.viewportH, {
        onScrub = self._scrubFn,
        onWheel = scrollMessages,
    })
    buildFooter(self, pane)
    return self
end

return chatPane
