-- Sidebar conversation list, search box, unread badges, and footer controls.

local api = require("api")
local localMarks = require("direct_messages/lib/core/local_marks")
local themes = require("direct_messages/lib/core/themes")
local W = require("direct_messages/lib/ui/widgets")

local sidebarPane = {}

local SEARCH_H = 24
local FOOTER_H = 26
local ROW_H = 25
local INSET = 4
local MAX_ROWS = 22
local COLOR_ONLINE = { 0.24, 0.82, 0.44, 1.00 }

local function createSettingsIconButton(parent, id, x, y, onClick)
    local btn = W.createButton(parent, id, "", x, y, 18, 17, W.TONE_BTN, onClick, 10, W.TONE_HOVER, "Settings")
    for _, spec in ipairs({ { y = 4, kx = 5 }, { y = 8, kx = 10 }, { y = 12, kx = 6 } }) do
        W.createRect(btn, 3, spec.y, 12, 1, { W.TEXT_TAB_DARK[1], W.TEXT_TAB_DARK[2], W.TEXT_TAB_DARK[3], 0.9 }, "artwork")
        W.createRect(btn, spec.kx, spec.y - 1, 3, 3, W.TEXT_WHITE, "artwork")
    end
    return btn
end

local function buildSearchBar(self, pane, w)
    local sw = w - INSET * 2
    self.searchBorder = W.createRect(pane, INSET, 4, sw, 18, { W.BORDER_SUBTLE[1], W.BORDER_SUBTLE[2], W.BORDER_SUBTLE[3], 0.85 })
    self.searchBg = W.createRect(pane, INSET + 1, 5, sw - 2, 16, { 0.05, 0.05, 0.06, 0.92 })
    self.searchEdit = W.createEdit(pane, "dmSidebarSearch", INSET + 2, 5, sw - 18, 16, 10, 32, ALIGN.LEFT, function()
        self:clearSearchFocus()
    end)
    self.searchQuery = ""
    self.searchPlaceholder = W.createLabel(pane, "dmSearchPH", "Search...", INSET + 6, 6, sw - 22, 14, 10, W.TEXT_DIM_DARK, ALIGN.LEFT)
    self.searchClearBtn = W.createButton(pane, "dmSearchClr", "x", INSET + sw - 15, 5, 14, 16, W.TONE_CLOSE_X, function()
        self:clearSearch()
    end, 9, W.TONE_CLOSE_HOV, "Clear search")
    self.searchClearBtn:Show(false)
end

local function buildRow(self, pane, i, onScroll)
    local row = api.Interface:CreateWidget("emptywidget", "dmTabRow" .. i, pane)
    row:AddAnchor("TOPLEFT", pane, INSET, SEARCH_H + 4 + (i - 1) * ROW_H)
    row:SetExtent(140, ROW_H - 2)

    local hitBtn = W.createHitButton(row, "dmTabHit" .. i, 0, 0, 122, ROW_H - 2, true)
    row.hitBtn = hitBtn
    row.selectedBg = W.fillDrawable(row:CreateColorDrawable(0.92, 0.43, 0.72, 0.28, "background"), row, 0); row.selectedBg:SetVisible(false)
    row.unreadBg   = W.fillDrawable(row:CreateColorDrawable(0.88, 0.25, 0.31, 0.26, "background"), row, 0); row.unreadBg:SetVisible(false)
    row.hoverBg    = W.fillDrawable(row:CreateColorDrawable(0.14, 0.15, 0.19, 0.92, "background"), row, 0); row.hoverBg:SetVisible(false)
    row.accentBar  = W.createRect(row, 0, 2, 3, ROW_H - 6, { 0.92, 0.43, 0.72, 1 }); row.accentBar:SetVisible(false)

    row.avatarSlot = W.createAvatarSlot(row, "dmTabAv" .. i, {
        emoteX = 4, emoteY = -8, emoteW = 22, emoteH = 22, emoteSize = 11,
        imgX = 4, imgY = 2, imgSize = 19,
    })
    row.onlineDot = W.createRect(row, 6, 9, 5, 5, COLOR_ONLINE, "artwork"); row.onlineDot:SetVisible(false)
    row.sectionDivider = row:CreateColorDrawable(W.BORDER_SUBTLE[1], W.BORDER_SUBTLE[2], W.BORDER_SUBTLE[3], 0.85, "artwork")
    row.sectionDivider:AddAnchor("BOTTOMLEFT", row, 2, 1); row.sectionDivider:AddAnchor("BOTTOMRIGHT", row, -2, 1)
    row.sectionDivider:SetHeight(1); row.sectionDivider:SetVisible(false)

    row.nameLabel  = W.createLabel(row, "dmTabName" .. i, "", 8, 2, 92, ROW_H - 4, 11, W.TEXT_TAB_DARK, ALIGN.LEFT)
    row.badgeLabel = W.createLabel(row, "dmTabBadge" .. i, "", 96, 3, 24, ROW_H - 6, 10, W.TEXT_WHITE, ALIGN.RIGHT)
    row.closeButton = W.createButton(row, "dmTabClose" .. i, "x", 122, 3, 15, 16, W.TONE_CLOSE_X, function()
        self.cb.onHideContextMenu(); self:clearSearchFocus()
        if row.tabKey ~= nil and self.cb.onCloseTab then self.cb.onCloseTab(row.tabKey) end
    end, 10, W.TONE_CLOSE_HOV)
    row.closeButton:Show(false)

    local function onEnter() if row.tabKey ~= nil and not row.isSelected then row.hoverBg:SetVisible(true) end end
    local function onLeave() row.hoverBg:SetVisible(false) end
    for _, target in ipairs({ row, hitBtn }) do
        target:SetHandler("OnEnter", onEnter); target:SetHandler("OnLeave", onLeave)
        target:SetHandler("OnWheelUp", function() onScroll(-1) end)
        target:SetHandler("OnWheelDown", function() onScroll(1) end)
    end
    hitBtn:SetHandler("OnClick", function(_, mouseBtn)
        if row.tabKey == nil then return end
        self:clearSearchFocus()
        if mouseBtn == "RightButton" then self.cb.onOpenContextMenu(row.tabEntry)
        else self.cb.onHideContextMenu(); if self.cb.onSelectTab then self.cb.onSelectTab(row.tabKey) end end
    end)
    row.isVisible = false
    row:Show(false)
    return row
end

local function buildFooter(self, pane, w, h)
    self.emptyLabel = W.createTextbox(pane, "dmSidebarEmpty", "No whisper tabs yet.", INSET + 3, SEARCH_H + 8, 132, 48, 10, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.footerBg   = W.createRect(pane, 1, -1, w - 2, FOOTER_H - 1, { 0.06, 0.06, 0.075, 0.98 }, "background", "BOTTOMLEFT")
    self.footerLine = W.createRect(pane, 1, -FOOTER_H, w - 2, 1, W.BORDER_SUBTLE, "background", "BOTTOMLEFT")
    self.settingsBtn = createSettingsIconButton(pane, "dmWinSettings", 5, h - FOOTER_H + 5, function()
        self.cb.onHideContextMenu(); self.cb.onToggleSettings()
    end)
    self.statusLabel = W.createLabel(pane, "dmSidebarStatus", "", 28, h - FOOTER_H + 7, w - 34, 14, 9, W.TEXT_DIM_DARK, ALIGN.RIGHT)
end

local function renderRow(row, entry, rc, maxChars, themeVer)
    if entry == nil then
        if not row.isVisible then return end
        row.isVisible = false
        row._rVer = nil
        row:Show(false); row.tabKey = nil; row.tabEntry = nil; row.isSelected = false
        W.setAvatarSlot(row.avatarSlot, nil)
        return
    end
    local unread, selected, online, pinned, muted = entry.unread or 0, entry.selected == true, entry.online == true, entry.pinned == true, entry.muted == true
    local divAfter = entry.hasDividerAfter == true
    local cr, cg, cb = nil, nil, nil
    if type(entry.color) == "table" and not muted then
        cr, cg, cb = entry.color.r, entry.color.g, entry.color.b
    end
    row.tabKey, row.tabEntry, row.isSelected = entry.key, entry, selected

    if row.isVisible and row._rVer == themeVer and row._rMax == maxChars
        and row._rKey == entry.key and row._rName == entry.name
        and row._rUnread == unread and row._rSel == selected
        and row._rOnline == online and row._rPin == pinned and row._rMute == muted
        and row._rAv == entry.avatar and row._rDiv == divAfter
        and row._rCr == cr and row._rCg == cg and row._rCb == cb then
        return
    end
    row._rVer, row._rMax = themeVer, maxChars
    row._rKey, row._rName = entry.key, entry.name
    row._rUnread, row._rSel, row._rOnline, row._rPin, row._rMute = unread, selected, online, pinned, muted
    row._rAv, row._rDiv = entry.avatar, divAfter
    row._rCr, row._rCg, row._rCb = cr, cg, cb

    if not row.isVisible then
        row.isVisible = true
        row:Show(true)
    end
    local hasAvatar = W.isRenderableAvatar(entry.avatar)

    row.selectedBg:SetVisible(selected)
    row.unreadBg:SetVisible((not selected) and unread > 0 and (not muted))
    row.sectionDivider:SetVisible(divAfter)
    W.setAvatarSlot(row.avatarSlot, entry.avatar)

    if row.lastDotAv ~= hasAvatar then
        row.lastDotAv = hasAvatar
        W.reanchor(row.onlineDot, row, hasAvatar and 21 or 6, hasAvatar and 15 or 9)
    end
    row.onlineDot:SetVisible(online)

    local nameX = hasAvatar and 28 or (online and 14 or 7)
    local nameW = math.max(30, (row.rowWidth or 140) - nameX - 42)
    if row.lastNameX ~= nameX then
        row.lastNameX = nameX
        W.reanchor(row.nameLabel, row, nameX, 2)
    end
    if row.lastNameW ~= nameW then
        row.lastNameW = nameW
        row.nameLabel:SetExtent(nameW, ROW_H - 4)
    end

    local selC, unreadC, accentC = rc.selected or { 0.92, 0.43, 0.72, 1 }, rc.unread or { 0.88, 0.25, 0.31, 1 }, rc.accent or { 0.90, 0.58, 0.98, 1 }
    local idleC, activeC, dimC = rc.tabIdle or W.TEXT_TAB_DARK, rc.tabActive or W.TEXT_WHITE, rc.dimSide or W.TEXT_DIM_DARK
    local customC = (cr ~= nil) and W.rgbToUnit(entry.color, themes.PRESETS.default.incoming, 1) or nil

    if selected then
        row.hoverBg:SetVisible(false); W.setDrawableColor(row.accentBar, selC); row.accentBar:SetVisible(true)
        W.setTextStyle(row.nameLabel, customC or activeC)
    elseif unread > 0 and not muted then
        W.setDrawableColor(row.accentBar, unreadC); row.accentBar:SetVisible(true)
        W.setTextStyle(row.nameLabel, customC or activeC)
    elseif pinned then
        W.setDrawableColor(row.accentBar, accentC); row.accentBar:SetVisible(true)
        W.setTextStyle(row.nameLabel, customC or (muted and dimC or idleC))
    else
        row.accentBar:SetVisible(false)
        W.setTextStyle(row.nameLabel, customC or (muted and dimC or idleC))
    end

    row.nameLabel:SetText(W.truncateName(entry.name, math.max(4, maxChars - (hasAvatar and 3 or (online and 1 or 0)))))
    if unread > 0 then
        row.badgeLabel:SetText("(" .. tostring(unread) .. ")"); W.setTextStyle(row.badgeLabel, muted and dimC or unreadC)
    elseif muted then
        row.badgeLabel:SetText("mute"); W.setTextStyle(row.badgeLabel, dimC)
    else
        row.badgeLabel:SetText("")
    end
    if not row.closeShown then
        row.closeShown = true
        row.closeButton:Show(true)
    end
end

local Methods = {}

function Methods:layout(sidebarW, bodyH)
    self.width, self.bodyH = sidebarW, bodyH
    self.themeVer = (self.themeVer or 0) + 1
    self.visibleRows = W.clamp(math.floor((bodyH - SEARCH_H - FOOTER_H - 6) / ROW_H), 1, MAX_ROWS)

    local sRowW = sidebarW - INSET * 2
    self.pane:SetExtent(sidebarW, bodyH)
    self.searchBorder:SetExtent(sRowW, 18)
    self.searchBg:SetExtent(sRowW - 2, 16)
    self.searchEdit:SetExtent(math.max(40, sRowW - 20), 16)
    self.searchPlaceholder:SetExtent(math.max(40, sRowW - 22), 14)
    W.reanchor(self.searchClearBtn, self.pane, INSET + sRowW - 15, 5)
    self.footerBg:SetExtent(sidebarW - 2, FOOTER_H - 1)
    self.footerLine:SetExtent(sidebarW - 2, 1)

    local ctrlY = bodyH - FOOTER_H + 5
    W.reanchor(self.settingsBtn, self.pane, 5, ctrlY)
    W.reanchor(self.statusLabel, self.pane, 28, ctrlY + 2)
    self.statusLabel:SetExtent(math.max(40, sidebarW - 34), 14)
    self.emptyLabel:SetExtent(math.max(60, sRowW - 6), 48)
    self.maxChars = math.max(6, math.floor((sRowW - 52) / 6.6))

    for _, row in ipairs(self.rows) do
        row:SetExtent(sRowW, ROW_H - 2)
        row.hitBtn:SetExtent(math.max(30, sRowW - 18), ROW_H - 2)
        W.reanchor(row.badgeLabel, row, math.max(20, sRowW - 42), 3)
        W.reanchor(row.closeButton, row, sRowW - 16, 3)
        row.rowWidth = sRowW
        row.lastNameW = nil
    end
end

function Methods:applyTheme(rc, alpha, borderAlpha)
    self.lastColors = rc
    self.themeVer = (self.themeVer or 0) + 1
    W.setEdgeBorderColor(self.pane._edges, W.BORDER_DARK, borderAlpha)
    W.setDrawableColor(self.pane._bg, rc.sidebarBg, alpha)
    local pureBlack = (rc.sidebarBg[1] < 0.01 and rc.sidebarBg[2] < 0.01 and rc.sidebarBg[3] < 0.01)
    local sBg = pureBlack and { 0.03, 0.03, 0.035, 0.96 } or (rc.sideIsLight and W.shadeColor(rc.sidebarBg, 0.92, 0.96) or W.shadeColor(rc.sidebarBg, 0.65, 0.94))
    W.setDrawableColor(self.searchBg, sBg, alpha)
    W.setDrawableColor(self.searchBorder, rc.sideDivider, borderAlpha)
    W.setEditTextColor(self.searchEdit, rc.tabActive, not rc.sideIsLight)
    W.setTextStyle(self.searchPlaceholder, rc.dimSide, not rc.sideIsLight)
    W.setDrawableColor(self.footerBg, rc.sidebarFoot, alpha)
    W.setDrawableColor(self.footerLine, rc.sideDivider, borderAlpha)
    W.setTextStyle(self.emptyLabel, rc.sideIsLight and W.TEXT_MUTED_LGHT or W.TEXT_MUTED_DARK, not rc.sideIsLight)

    for _, row in ipairs(self.rows) do
        W.setDrawableColor(row.selectedBg, rc.selectedFill, alpha)
        W.setDrawableColor(row.unreadBg, rc.unreadFill, alpha)
        W.setDrawableColor(row.hoverBg, rc.hover, alpha)
        W.setDrawableColor(row.sectionDivider, rc.sideDivider, 0.85)
        W.setTextStyle(row.nameLabel, nil, not rc.sideIsLight)
        W.setTextStyle(row.badgeLabel, nil, not rc.sideIsLight)
    end
end

function Methods:applyFontSize(sideFs)
    self.maxChars = math.max(5, math.floor(((self.width or 148) - INSET * 2 - 52) / (sideFs * 0.62)))
    if self.lastFontSize == sideFs then return end
    self.lastFontSize = sideFs
    for _, row in ipairs(self.rows) do
        if row.nameLabel.style then row.nameLabel.style:SetFontSize(sideFs) end
    end
end

function Methods:syncSettingsButton(p, isOpen)
    if self.settingsBtn == nil then return end
    W.setBtnStyle(self.settingsBtn, isOpen and (p and p.activeBtn or W.TONE_BLUE) or (p and p.btn or W.TONE_BTN), p and p.btnHover or W.TONE_HOVER)
end

function Methods:applyPalette(p, settingsOpen)
    if p == nil then return end
    W.setBtnStyle(self.searchClearBtn, p.btn, W.TONE_CLOSE_HOV, p.btnText, p.btnShadow)
    self:syncSettingsButton(p, settingsOpen)
end

function Methods:render(entries, rc)
    local markRev = localMarks.getRevision()
    if self._lastMarkRev ~= markRev then
        self._lastMarkRev = markRev
        self.themeVer = (self.themeVer or 0) + 1
    end
    if entries ~= nil then self.entries = entries end
    if rc ~= nil then
        if rc ~= self.lastColors then self.themeVer = (self.themeVer or 0) + 1 end
        self.lastColors = rc
    end
    local list = self.entries or {}
    local vis = self.visibleRows or 11
    self.offset = W.clamp(self.offset or 0, 0, math.max(0, #list - vis))

    local isEmpty = (#list == 0)
    self.emptyLabel:Show(isEmpty)
    if isEmpty then
        self.emptyLabel:SetText((self.searchQuery ~= "") and "No matching DMs." or "No whisper tabs yet.")
    end
    local colors, maxChars, themeVer = self.lastColors or {}, self.maxChars or 11, self.themeVer or 1
    for i, row in ipairs(self.rows) do
        renderRow(row, (i <= vis) and list[self.offset + i] or nil, colors, maxChars, themeVer)
    end
end

function Methods:updateUnread(count, unreadC)
    if self.statusLabel == nil then return end
    if self._lastUnread ~= count then
        self._lastUnread = count
        self.statusLabel:SetText(count > 0 and (tostring(count) .. " unread") or "")
    end
    if count > 0 and self._lastUnreadC ~= unreadC then
        self._lastUnreadC = unreadC
        W.setTextStyle(self.statusLabel, unreadC)
    end
end

function Methods:clearSearchFocus()
    if self.searchEdit ~= nil and self.searchEdit.ClearFocus then self.searchEdit:ClearFocus() end
end

function Methods:clearSearch()
    if self.searchEdit ~= nil then
        if self.searchEdit.SetText then self.searchEdit:SetText("") end
        if self.searchEdit.ClearFocus then self.searchEdit:ClearFocus() end
    end
    if self.searchQuery ~= "" then
        self.searchQuery = ""
        self.searchPlaceholder:Show(true)
        self.searchClearBtn:Show(false)
        if self.cb.onSearchChanged then self.cb.onSearchChanged("") end
    end
end

function Methods:pollSearch(dt)
    if self.searchEdit == nil or self.searchEdit.GetText == nil then return end
    self.searchPollAcc = (self.searchPollAcc or 0) + (tonumber(dt) or 16)
    if self.searchPollAcc < 60 then return end
    self.searchPollAcc = 0
    local q = self.searchEdit:GetText()
    if type(q) == "string" and q ~= self.searchQuery then
        self.searchQuery = q
        self.searchPlaceholder:Show(q == "")
        self.searchClearBtn:Show(q ~= "")
        if self.cb.onSearchChanged then self.cb.onSearchChanged(q) end
    end
end

function sidebarPane.create(win, sidebarW, bodyH, callbacks)
    local self = W.bindMethods({
        cb = callbacks or {}, width = sidebarW, bodyH = bodyH,
        visibleRows = 11, maxChars = 11, entries = {}, offset = 0,
        lastColors = {}, rows = {},
    }, Methods)

    local pane = W.createBox(win, "dmSidebar", W.PAD, W.PAD, sidebarW, bodyH, W.rgbToUnit(themes.PRESETS.default.sidebarBg, themes.PRESETS.default.sidebarBg, 0.98))
    self.pane = pane
    buildSearchBar(self, pane, sidebarW)

    local function scrollSidebar(delta)
        self.cb.onHideContextMenu(); self:clearSearchFocus()
        self.offset = self.offset + delta
        self:render()
    end
    pane:SetHandler("OnWheelUp", function() scrollSidebar(-1) end)
    pane:SetHandler("OnWheelDown", function() scrollSidebar(1) end)

    for i = 1, MAX_ROWS do
        self.rows[i] = buildRow(self, pane, i, scrollSidebar)
    end
    buildFooter(self, pane, sidebarW, bodyH)
    return self
end

return sidebarPane
