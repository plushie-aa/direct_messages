-- Chat history pane: header, Discord-style message rows, avatars, emotes, scrollbar, and footer.

local api = require("api")
local themes = require("direct_messages/lib/core/themes")
local scrollbarLib = require("direct_messages/lib/ui/scrollbar")
local W = require("direct_messages/lib/ui/widgets")

local chatPane = {}

local HEADER_H = 22
local FOOTER_H = 24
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
    row:Show(false)
    return row
end

local function buildFooter(self, pane)
    self.emptyLabel = W.createTextbox(pane, "dmChatEmpty", "No whispers yet.\n\nWhen someone whispers you, a new DM tab appears on the left.", MSG_INSET + 2, HEADER_H + 14, self.width - 30, 90, 11, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.footerBg   = W.createRect(pane, 1, -1, self.width - 2, FOOTER_H - 1, { 0.078, 0.081, 0.096, 0.98 }, "background", "BOTTOMLEFT")
    self.footerLine = W.createRect(pane, 1, -FOOTER_H, self.width - 2, 1, W.BORDER_SUBTLE, "background", "BOTTOMLEFT")
    self.replyHintLabel = W.createLabel(pane, "dmReplyHint", "Waiting for whispers...", MSG_INSET, self.bodyH - FOOTER_H + 5, self.width - 68, 15, 10, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.latestBtn = W.createButton(pane, "dmScrollLatestBtn", "Latest*", self.width - 56, self.bodyH - FOOTER_H + 4, 50, 16, W.TONE_BLUE, function()
        self:scrollToBottom()
    end, 10, W.TONE_HOVER)
    self.latestBtn:Show(false)
end

local function hideRow(row)
    row:Show(false); row.lineKind = nil; row.lineDirection = nil
    W.setAvatarSlot(row.headerAvatarSlot, nil)
    if row.emoteWidget ~= nil then row.emoteWidget:Show(false); row.lastEmoteText = nil end
end

local function renderDivider(row, line, ctx)
    W.setAvatarSlot(row.headerAvatarSlot, nil)
    if row.emoteWidget ~= nil then row.emoteWidget:Show(false); row.lastEmoteText = nil end
    row.senderLabel:SetText(""); row.timeLabel:SetText(""); row.bodyLabel:Show(false)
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
    local measuredW
    pcall(function() if row.senderLabel.style.GetTextWidth then measuredW = row.senderLabel.style:GetTextWidth(senderText) end end)
    local senderW = (type(measuredW) == "number" and measuredW > 0)
        and math.min(maxSenderW, math.ceil(measuredW) + 2)
        or math.min(maxSenderW, math.floor(#senderText * ctx.fs * 0.56) + 4)

    W.reanchor(row.senderLabel, row, ctx.contentX, 0)
    row.senderLabel:SetExtent(senderW + 2, ctx.baseRowH); row.senderLabel:SetText(senderText)
    W.setTextStyle(row.senderLabel, line.direction == "out" and ctx.outC or ctx.inC)

    W.reanchor(row.timeLabel, row, ctx.contentX + senderW + 6, ctx.timeOffsetY)
    row.timeLabel:SetExtent(math.max(40, ctx.bodyW - senderW - 6), ctx.baseRowH)
    row.timeLabel:SetText(formatDiscordTime(line.time or ""))
    row.bodyLabel:Show(false)
    if row.emoteWidget ~= nil then row.emoteWidget:Show(false); row.lastEmoteText = nil end
end

local function renderBody(row, line, lineH, ctx)
    W.setAvatarSlot(row.headerAvatarSlot, nil)
    row.senderLabel:SetText(""); row.timeLabel:SetText("")
    local textVal = line.text or ""
    if line.hasEmote and row.emoteWidget ~= nil then
        W.reanchor(row.emoteWidget, row, ctx.contentX, 0); row.emoteWidget:SetExtent(ctx.bodyW, lineH)
        local key, ok = W.setEmoteLines(row.emoteWidget, { textVal }, textVal, row.lastEmoteText)
        if ok then
            row.lastEmoteText = key; row.bodyLabel:Show(false); row.emoteWidget:Show(true)
            return
        end
        row.emoteWidget:Show(false)
    elseif row.emoteWidget ~= nil then
        row.emoteWidget:Show(false); row.lastEmoteText = nil
    end
    W.reanchor(row.bodyLabel, row, ctx.contentX, 0)
    row.bodyLabel:SetExtent(ctx.bodyW, lineH); row.bodyLabel:SetText(textVal); row.bodyLabel:Show(true)
end

local Methods = {}

function Methods:layout(win, chatX, chatW, bodyH)
    self.width, self.bodyH = chatW, bodyH
    self.viewportH = bodyH - HEADER_H - FOOTER_H - 4

    W.reanchor(self.pane, win, chatX, W.PAD)
    self.pane:SetExtent(chatW, bodyH)
    self.hitBtn:SetExtent(chatW - 2, bodyH - 2)
    self.headerBg:SetExtent(chatW - 2, HEADER_H - 1)
    self.headerLine:SetExtent(chatW - 2, 1)
    self.titleLabel:SetExtent(math.max(60, chatW - 46), 16)
    W.reanchor(self.closeBtn, self.pane, chatW - 21, 2)
    self.footerBg:SetExtent(chatW - 2, FOOTER_H - 1)
    self.footerLine:SetExtent(chatW - 2, 1)
    W.reanchor(self.replyHintLabel, self.pane, MSG_INSET, bodyH - FOOTER_H + 5)
    self.replyHintLabel:SetExtent(math.max(60, chatW - 68), 15)
    W.reanchor(self.latestBtn, self.pane, chatW - 56, bodyH - FOOTER_H + 4)
    self.scrollbar:layout(self.pane, chatW - SB_HIT_W - 2, HEADER_H + 3, self.viewportH)

    local mRowW = math.max(120, chatW - MSG_INSET - SB_HIT_W - 2)
    self.msgRowW = mRowW
    local rowH, emoteH, divH = self.msgRowH or MSG_ROW_H, self.emoteRowH or EMOTE_ROW_H, self.dividerRowH or DIVIDER_ROW_H
    local divSideW = math.max(16, math.floor((mRowW - 72) / 2))
    self.emptyLabel:SetExtent(math.max(80, mRowW - 4), 90)

    for _, row in ipairs(self.rows) do
        row:SetExtent(mRowW, rowH)
        row.bodyWidth = mRowW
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

    local divLineY, shadow = math.floor(divRowH / 2), not rc.chatIsLight
    for _, row in ipairs(self.rows) do
        row.bodyLabel:SetExtent(row.bodyWidth or (mRowW - 6), msgRowH)
        if row.emoteWidget ~= nil then row.emoteWidget:SetExtent(row.bodyWidth or (mRowW - 6), emoteRowH) end
        W.resizeAvatarSlot(row.headerAvatarSlot, avBox, avFontSize, self.avatarImgSize, fontChanged)
        W.reanchor(row.divLeft, row, 2, divLineY, "TOPLEFT")
        W.reanchor(row.divRight, row, -2, divLineY, "TOPRIGHT")
        row.divLabel:SetExtent(64, math.max(14, divRowH - 2))
        pcall(function()
            row.senderLabel.style:SetFontSize(fs); row.senderLabel.style:SetShadow(shadow)
            row.bodyLabel.style:SetFontSize(fs); W.setTextStyle(row.bodyLabel, rc.bodyText, shadow)
            row.timeLabel.style:SetFontSize(timeFs); W.setTextStyle(row.timeLabel, rc.mutedChat, shadow)
            row.divLabel.style:SetFontSize(divFs); row.divLabel.style:SetShadow(shadow)
            if row.emoteWidget ~= nil then
                row.emoteWidget.style:SetFontSize(fs); W.setTextStyle(row.emoteWidget, rc.bodyText, shadow)
                if fontChanged or lightChanged then row.lastEmoteText = nil end
            end
        end)
    end
end

function Methods:applyPalette(p)
    if p == nil then return end
    W.setBtnStyle(self.closeBtn, p.btn, W.TONE_CLOSE_HOV, p.btnText, p.btnShadow)
    W.setBtnStyle(self.latestBtn, p.activeBtn, p.btnHover, p.activeBtnText, p.activeShadow)
end

function Methods:scrubScrollFromMouse()
    local maxOffset = computeMaxOffset(self.displayLines, self.viewportH, self.effectiveGroupGap or self.groupSpacing or 4, self.msgRowH, self.emoteRowH, self.dividerRowH)
    self.scrollbar:applyFromMouse(maxOffset, self.msgOffset, function(nextOffset)
        self.msgOffset, self.pinnedToBottom = nextOffset, (nextOffset >= maxOffset)
        self:renderMessages()
    end)
end

function Methods:setContent(activeTab, displayLines, selfAvatar, rc)
    self.lastColors = rc or self.lastColors or {}
    self.selfAvatar = selfAvatar
    local titleColor = self.lastColors.chatIsLight and W.TEXT_BODY_LIGHT or W.TEXT_WHITE
    local mutedColor = self.lastColors.mutedChat or W.TEXT_MUTED_DARK

    if activeTab == nil then
        self.activeTabEntry, self.activeTabColor, self.activeTabAvatar = nil, nil, nil
        W.setAvatarSlot(self.avatarSlot, nil)
        self.atLabel:Show(false)
        W.reanchor(self.titleLabel, self.pane, 10, 3)
        self.titleLabel:SetExtent(math.max(60, self.width - 36), 16)
        self.titleLabel:SetText("No Conversation"); W.setTextStyle(self.titleLabel, mutedColor)
        self.replyHintLabel:SetText("Waiting for whispers...")
        self.displayLines = {}
        self.emptyLabel:Show(true)
    else
        self.activeTabEntry = {
            key = activeTab.key, name = activeTab.name, unread = activeTab.unread or 0,
            pinned = activeTab.pinned == true, muted = activeTab.muted == true,
            color = activeTab.color, avatar = activeTab.avatar,
        }
        self.activeTabColor = (type(activeTab.color) == "table") and W.rgbToUnit(activeTab.color, themes.PRESETS.default.incoming, 1) or nil
        local hasChatAv = (type(activeTab.avatar) == "string" and activeTab.avatar ~= "")
        self.activeTabAvatar = hasChatAv and activeTab.avatar or nil
        W.setAvatarSlot(self.avatarSlot, activeTab.avatar)
        self.atLabel:Show(not hasChatAv)
        local titleX = hasChatAv and 32 or 20
        W.reanchor(self.titleLabel, self.pane, titleX, 3)
        self.titleLabel:SetExtent(math.max(60, self.width - titleX - 26), 16)
        self.titleLabel:SetText(activeTab.name); W.setTextStyle(self.titleLabel, self.activeTabColor or titleColor)
        self.replyHintLabel:SetText("/w " .. activeTab.name .. " <message>")
        self.displayLines = displayLines or {}
        self.emptyLabel:Show(#self.displayLines == 0)
        if #self.displayLines == 0 then self.emptyLabel:SetText("No messages in this tab yet.") end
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

    local maxOffset = computeMaxOffset(lines, self.viewportH, gap, self.msgRowH, self.emoteRowH, self.dividerRowH)
    self.msgOffset = self.pinnedToBottom and maxOffset or W.clamp(self.msgOffset or 0, 0, maxOffset)
    if self.msgOffset >= maxOffset then self.pinnedToBottom = true end

    local rc, fs = self.lastColors or {}, self.fontSize or 11
    local mRowW = self.msgRowW or math.max(120, self.width - MSG_INSET - SB_HIT_W - 2)
    local ctx = {
        inC = self.activeTabColor or rc.incoming or W.TEXT_WHITE, outC = rc.outgoing or W.TEXT_WHITE,
        unreadC = rc.unread or { 0.88, 0.25, 0.31, 1 }, divC = rc.divider or W.BORDER_SUBTLE,
        mutedC = rc.mutedChat or W.TEXT_MUTED_DARK, avBox = avBox, avImgSize = self.avatarImgSize or 28, contentX = contentX,
        bodyW = math.max(60, mRowW - contentX), timeW = self.timeColW or 60,
        baseRowH = self.msgRowH or MSG_ROW_H, fs = fs,
        timeOffsetY = math.max(1, math.floor((fs - W.clamp(fs - 2, 9, 16)) * 0.55)),
    }

    local topY = HEADER_H + 3
    local cursorY, maxBottomY, overflowed, visibleCount, prevKind = topY, topY + self.viewportH, false, 0, nil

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
            row:SetHeight(lineH); W.reanchor(row, self.pane, MSG_INSET, nextY); row:Show(true)
            cursorY, visibleCount, prevKind = nextY + lineH, visibleCount + 1, line.kind

            local isDiv = (line.kind == "date" or line.kind == "new")
            row.divLeft:SetVisible(isDiv); row.divRight:SetVisible(isDiv); row.divLabel:Show(isDiv)
            if isDiv then renderDivider(row, line, ctx)
            elseif line.kind == "header" then renderHeader(self, row, line, ctx)
            else renderBody(row, line, lineH, ctx) end
        end
    end
    self.scrollbar:update(#lines, visibleCount, self.msgOffset, maxOffset)
    self.latestBtn:Show((not self.pinnedToBottom) and maxOffset > 0)
end

function Methods:scrollToBottom()
    self.pinnedToBottom = true
    self:renderMessages()
end

function Methods:onUpdate(isWinVisible)
    self.scrollbar:onUpdate(isWinVisible, function() self:scrubScrollFromMouse() end)
end

function Methods:stopDrag()
    self.scrollbar:stopDrag()
end

function Methods:getTextMeasureFn()
    local probe = self.rows and self.rows[1] and self.rows[1].senderLabel or nil
    if probe == nil then return nil end
    local emoteW = math.max(20, math.floor((self.fontSize or 11) * 1.55 + 0.5))
    return function(str)
        if type(str) ~= "string" or str == "" then return 0 end
        local plain, emoteCount = str:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|g%d+;", "")
        local w = 0
        if plain ~= "" then
            local ok, measured = pcall(function()
                return probe.style.GetTextWidth and probe.style:GetTextWidth(plain) or nil
            end)
            if not ok or type(measured) ~= "number" or measured <= 0 then return nil end
            w = measured
        end
        return w + emoteCount * emoteW
    end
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
    }, Methods)

    local pane = W.createBox(win, "dmChatPane", chatX, W.PAD, chatW, bodyH, W.rgbToUnit(themes.PRESETS.default.chatBg, themes.PRESETS.default.chatBg, 0.98))
    self.pane = pane

    local function scrollMessages(delta)
        self.cb.onHideContextMenu()
        local maxOffset = computeMaxOffset(self.displayLines, self.viewportH, self.effectiveGroupGap or self.groupSpacing or 4, self.msgRowH, self.emoteRowH, self.dividerRowH)
        self.msgOffset = W.clamp(self.msgOffset + delta, 0, maxOffset)
        self.pinnedToBottom = (self.msgOffset >= maxOffset)
        self:renderMessages()
    end
    pane:SetHandler("OnWheelUp", function() scrollMessages(-3) end)
    pane:SetHandler("OnWheelDown", function() scrollMessages(3) end)

    buildHeader(self, pane, scrollMessages)
    for i = 1, MAX_ROWS do self.rows[i] = buildRow(self, pane, i, scrollMessages) end
    self.scrollbar = scrollbarLib.create(pane, "dmScrollTrack", chatW - SB_HIT_W - 2, HEADER_H + 3, self.viewportH, {
        onScrub = function() self:scrubScrollFromMouse() end,
        onWheel = scrollMessages,
    })
    buildFooter(self, pane)
    return self
end

return chatPane
