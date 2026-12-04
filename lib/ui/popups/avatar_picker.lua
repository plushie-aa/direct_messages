-- Avatar picker popup supporting |g<id>; emotes, .data/avatars/ images, and optional Local_Marks.

local api = require("api")
local localMarks = require("direct_messages/lib/core/local_marks")
local storeLib = require("direct_messages/lib/core/store")
local W = require("direct_messages/lib/ui/widgets")

local avatarPicker = {}

local POP_W = 276
local POP_H = 336
local GRID_COLS = 6
local GRID_ROWS = 4
local PAGE_SIZE = GRID_COLS * GRID_ROWS
local TONE_ON = { 0.14, 0.42, 0.22, 0.96 }

local function registerButton(self, btn, customHover)
    table.insert(self.neutralButtons, { btn = btn, customHover = customHover })
    return btn
end

local function formatEditValue(val)
    if type(val) ~= "string" then return "" end
    local num = val:match("^|g(%d+);$")
    if num ~= nil then return num end
    if storeLib.isMarkAvatar(val) then
        if not localMarks.isAvailable() then return "" end
        return localMarks.getLabel(val) or storeLib.getMarkAvatarId(val) or ""
    end
    return storeLib.getImageAvatarFilename(val) or ""
end

local function buildTopControls(self, win)
    W.createRect(win, 12, 30, 30, 30, { 0, 0, 0, 0.94 })
    self.previewBg = W.createRect(win, 13, 31, 28, 28, { 0.10, 0.10, 0.12, 0.96 })
    self.previewSlot = W.createAvatarSlot(win, "dmAvPrev", {
        emoteX = 13, emoteY = 28, emoteW = 28, emoteH = 22, emoteSize = 11, emoteAlign = ALIGN.CENTER,
        imgX = 13, imgY = 31, imgSize = 28, markX = 12, markY = 30, markSize = 30, bordered = false,
    })
    self.previewEmpty = W.createLabel(win, "dmAvPrevEmpty", "-", 13, 36, 28, 18, 11, W.TEXT_MUTED_DARK, ALIGN.CENTER)

    self.tabEmotesBtn = W.createButton(win, "dmAvTabEmotes", "Emotes", 48, 33, 106, 24, nil, function()
        self:setMode("emotes")
    end, 10, nil, "Pick a built-in AA Classic chat emote.")
    self.tabImagesBtn = W.createButton(win, "dmAvTabImages", "Images", 158, 33, 106, 24, nil, function()
        self:setMode("images")
    end, 10, nil, "Use a custom .png, .jpg, .bmp, or .tga image from .data/avatars/.")
    self.tabMarksBtn = W.createButton(win, "dmAvTabMarks", "Marks", 194, 33, 70, 24, nil, function()
        self:setMode("marks")
    end, 10, nil, "Use a drawn or built-in mark from the Local_Marks addon.")
    self.tabMarksBtn:Show(false)

    self.captureBtn = W.createButton(win, "dmAvCapture", "Capture Next Chat Emote", 12, 64, POP_W - 24, 22, nil, function()
        self.capturing = not self.capturing
        self:syncCaptureButton()
    end, 10)
    self.imageHintLabel = W.createLabel(win, "dmAvImgHint", "Put images in .data/avatars/ & run sync_avatars.bat", 12, 67, POP_W - 24, 16, 9, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.imageHintLabel:Show(false)
end

local function buildAvatarGrid(self, win)
    self.sectionLabel = W.createLabel(win, "dmAvSecGrid", "SEEN EMOTES", 12, 93, 140, 14, 10, W.TEXT_WHITE, ALIGN.LEFT)
    registerButton(self, W.createButton(win, "dmAvPrevPg", "<", POP_W - 76, 91, 18, 16, nil, function()
        self.page = math.max(1, self.page - 1); self:renderGrid()
    end, 10))
    self.pageLabel = W.createLabel(win, "dmAvPageLbl", "1/1", POP_W - 56, 92, 24, 14, 9, W.TEXT_MUTED_DARK, ALIGN.CENTER)
    registerButton(self, W.createButton(win, "dmAvNextPg", ">", POP_W - 30, 91, 18, 16, nil, function()
        self.page = self.page + 1; self:renderGrid()
    end, 10))

    local cellW, cellH, gap = 39, 32, 4
    for idx = 1, PAGE_SIZE do
        local r, c = math.floor((idx - 1) / GRID_COLS), (idx - 1) % GRID_COLS
        local cell = W.createButton(win, "dmAvCell" .. idx, "", 12 + c * (cellW + gap), 111 + r * (cellH + gap), cellW, cellH, nil, nil, 10)
        W.registerClicks(cell, true)
        cell:SetHandler("OnClick", function(_, mouseBtn)
            local val = cell._val
            if val == nil then return end
            if mouseBtn == "RightButton" and self.mode == "images" then
                if self.onRemoveImage then self.onRemoveImage(val) end
                return
            end
            self:selectAvatar(val, true)
        end)
        cell:SetHandler("OnEnter", function()
            W.setDrawableColor(cell._fill, cell._hoverTone)
            local fname = storeLib.getImageAvatarFilename(cell._val)
            if fname ~= nil then
                W.showTooltip(cell, fname .. " (right-click to remove)")
            else
                local mLabel = localMarks.getLabel(cell._val)
                if mLabel ~= nil then W.showTooltip(cell, mLabel) end
            end
        end)
        cell:SetHandler("OnLeave", function()
            W.setDrawableColor(cell._fill, cell._tone)
            W.clearTooltip(cell)
        end)
        cell._slot = W.createAvatarSlot(cell, "dmAvCellAv" .. idx, {
            emoteX = 2, emoteY = -2, emoteW = cellW - 4, emoteH = 22, emoteSize = 11, emoteAlign = ALIGN.CENTER,
            imgX = 6, imgY = 3, imgSize = 26, markX = 4, markY = 1, markSize = 30,
        })
        cell:Show(false)
        self.cells[idx] = cell
    end
end

local function buildInputControls(self, win)
    local y = 260
    self.idLabel = W.createLabel(win, "dmAvIdLbl", "Emote ID:", 12, y + 3, 62, 16, 10, W.TEXT_MUTED_DARK, ALIGN.LEFT)
    self.idEditBg = W.createRect(win, 76, y, 112, 20, { 0.10, 0.10, 0.12, 0.96 })
    self.idEdit = W.createEdit(win, "dmAvIdEdit", 78, y + 1, 108, 18, 10, 128, ALIGN.LEFT)
    registerButton(self, W.createButton(win, "dmAvSetId", "Apply", 194, y, POP_W - 206, 20, nil, function()
        if self.idEdit ~= nil and self.idEdit.ClearFocus then self.idEdit:ClearFocus() end
        local raw = storeLib.trim(self.idEdit:GetText() or "")
        if raw == "" then return end
        if self.mode == "marks" or raw:sub(1, 5) == "mark:" then
            if localMarks.isAvailable() then
                local markVal = localMarks.resolveInput(raw)
                if markVal ~= nil then self:selectAvatar(markVal, true) end
            end
            return
        end
        if self.mode == "images" or raw:find("[%.%a]") then
            local imgVal = storeLib.normalizeImageAvatar(raw)
            if imgVal ~= nil then
                self:selectAvatar(imgVal, true)
                return
            end
        end
        local num = raw:match("(%d+)")
        if num ~= nil then self:selectAvatar("|g" .. num .. ";", false) end
    end, 10))
end

local function buildFooterButtons(self, win)
    local y, halfW = 294, math.floor((POP_W - 30) / 2)
    registerButton(self, W.createButton(win, "dmAvClear", "Clear Avatar", 12, y, halfW, 24, nil, function()
        self:selectAvatar(nil, true)
    end, 10, W.TONE_CLOSE_HOV), W.TONE_CLOSE_HOV)
    registerButton(self, W.createButton(win, "dmAvDone", "Close", 18 + halfW, y, POP_W - 30 - halfW, 24, nil, function()
        self:hide()
    end, 10))
end

local Methods = {}

local function resizeTabBtn(btn, parent, x, w)
    W.reanchor(btn, parent, x, 33)
    btn:SetExtent(w, 24)
    if btn._label ~= nil then btn._label:SetExtent(w, 22) end
end

function Methods:syncTabLayout()
    local hasMarks = localMarks.isAvailable()
    if self._lastHasMarks == hasMarks then return end
    self._lastHasMarks = hasMarks
    local avail = POP_W - 60 -- x=48 to POP_W-12
    if hasMarks then
        local w = math.floor((avail - 8) / 3)
        resizeTabBtn(self.tabEmotesBtn, self.window, 48, w)
        resizeTabBtn(self.tabImagesBtn, self.window, 48 + w + 4, w)
        resizeTabBtn(self.tabMarksBtn, self.window, 48 + (w + 4) * 2, avail - (w + 4) * 2)
        self.tabMarksBtn:Show(true)
    else
        local w = math.floor((avail - 4) / 2)
        resizeTabBtn(self.tabEmotesBtn, self.window, 48, w)
        resizeTabBtn(self.tabImagesBtn, self.window, 48 + w + 4, avail - w - 4)
        self.tabMarksBtn:Show(false)
        if self.mode == "marks" then self.mode = "emotes" end
    end
end

function Methods:syncModeTabs()
    local p = self.palette
    local base = p and p.btn or W.TONE_BTN
    local act = p and p.activeBtn or TONE_ON
    local hov = p and p.btnHover or W.TONE_HOVER
    local borderC = p and p.btnBorder or { 0, 0, 0, 0.92 }
    local txt = p and p.btnText or W.TEXT_WHITE
    local actTxt = p and p.activeBtnText or W.TEXT_WHITE
    local sh, actSh = true, true
    if p ~= nil then sh, actSh = p.btnShadow, p.activeShadow end

    if self.mode == "marks" and not localMarks.isAvailable() then self.mode = "emotes" end
    local isEmote = (self.mode == "emotes")
    local isImage = (self.mode == "images")
    local isMark = (self.mode == "marks")

    W.setBtnStyle(self.tabEmotesBtn, isEmote and act or base, hov, isEmote and actTxt or txt, isEmote and actSh or sh, borderC)
    W.setBtnStyle(self.tabImagesBtn, isImage and act or base, hov, isImage and actTxt or txt, isImage and actSh or sh, borderC)
    if self.tabMarksBtn ~= nil then
        W.setBtnStyle(self.tabMarksBtn, isMark and act or base, hov, isMark and actTxt or txt, isMark and actSh or sh, borderC)
    end
    self.captureBtn:Show(isEmote)
    self.imageHintLabel:Show(not isEmote)
    if isImage then
        self.imageHintLabel:SetText("Put images in .data/avatars/ & run sync_avatars.bat")
        self.sectionLabel:SetText("SAVED IMAGES")
        self.idLabel:SetText("Image file:")
    elseif isMark then
        self.imageHintLabel:SetText("From Local_Marks (draw more with 'marks draw')")
        self.sectionLabel:SetText("LOCAL MARKS")
        self.idLabel:SetText("Mark name:")
    else
        self.sectionLabel:SetText("SEEN EMOTES")
        self.idLabel:SetText("Emote ID:")
    end
end

function Methods:setMode(mode)
    if mode == "marks" then
        localMarks.load()
        self:syncTabLayout()
        self.mode = localMarks.isAvailable() and "marks" or "emotes"
    elseif mode == "images" then
        self.mode = "images"
    else
        self.mode = "emotes"
    end
    if self.mode ~= "emotes" then self.capturing = false end
    self.page = 1
    self:syncModeTabs()
    self:syncCaptureButton()
    self:renderGrid()
end

function Methods:selectAvatar(val, syncEdit)
    self.capturing = false
    self.currentAvatar = val
    if syncEdit and self.idEdit ~= nil then
        self.idEdit:SetText(formatEditValue(val))
    end
    self:syncCaptureButton()
    if self.onChanged and self.targetKey ~= nil then
        self.onChanged(self.targetKey, val)
    end
    self:renderGrid()
end

function Methods:syncCaptureButton()
    local p = self.palette
    local borderC = p and p.btnBorder or { 0, 0, 0, 0.92 }
    local hov = p and p.btnHover or W.TONE_HOVER
    if self.capturing then
        W.setBtnText(self.captureBtn, "Listening... send :emote:")
        W.setBtnStyle(self.captureBtn, TONE_ON, hov, W.TEXT_WHITE, true, borderC)
    else
        W.setBtnText(self.captureBtn, "Capture Next Chat Emote")
        if p ~= nil then
            W.setBtnStyle(self.captureBtn, p.activeBtn, hov, p.activeBtnText, p.activeShadow, borderC)
        else
            W.setBtnStyle(self.captureBtn, W.TONE_BTN, hov, W.TEXT_WHITE, true, borderC)
        end
    end
end

function Methods:renderGrid()
    local items
    if self.mode == "marks" then
        items = localMarks.isAvailable() and localMarks.getAllTags() or {}
    elseif self.mode == "images" then
        items = self.knownImages or {}
    else
        items = self.knownEmotes or {}
    end
    local totalPages = math.max(1, math.ceil(#items / PAGE_SIZE))
    self.page = W.clamp(self.page or 1, 1, totalPages)

    local startIdx = (self.page - 1) * PAGE_SIZE
    local p = self.palette
    local baseTone, actTone = p and p.btn or W.TONE_BTN, p and p.activeBtn or TONE_ON
    local hovTone, borderC = p and p.btnHover or W.TONE_HOVER, p and p.btnBorder or { 0, 0, 0, 0.92 }

    for i, cell in ipairs(self.cells) do
        local val = items[startIdx + i]
        cell._val = val
        cell:Show(val ~= nil)
        if val ~= nil then
            W.setBtnStyle(cell, (self.currentAvatar == val) and actTone or baseTone, hovTone, nil, nil, borderC)
        end
        W.setAvatarSlot(cell._slot, val)
    end

    if self.pageLabel ~= nil then self.pageLabel:SetText(tostring(self.page) .. "/" .. tostring(totalPages)) end
    W.setAvatarSlot(self.previewSlot, self.currentAvatar)
    if self.previewEmpty ~= nil then self.previewEmpty:Show(not W.isRenderableAvatar(self.currentAvatar)) end
end

function Methods:setKnownEmotes(list)
    self.knownEmotes = type(list) == "table" and list or {}
    if self:isVisible() and self.mode == "emotes" then self:renderGrid() end
end

function Methods:setKnownImages(list)
    self.knownImages = type(list) == "table" and list or {}
    if self:isVisible() and self.mode == "images" then self:renderGrid() end
end

function Methods:applyTheme(p)
    if type(p) ~= "table" then return end
    self.palette = p
    W.setDrawableColor(self.bodyBg, p.body, 0.98)
    W.setDrawableColor(self.headerBg, p.header, 0.98)
    W.setDrawableColor(self.accentBar, p.accent, 0.90)
    W.setTextStyle(self.titleLabel, p.headerText, not p.isLight)
    W.setTextStyle(self.sectionLabel, p.headerText, not p.isLight)
    W.setTextStyle(self.idLabel, p.mutedText, not p.isLight)
    W.setTextStyle(self.imageHintLabel, p.mutedText, not p.isLight)
    W.setTextStyle(self.pageLabel, p.mutedText, not p.isLight)
    W.setTextStyle(self.previewEmpty, p.mutedText, not p.isLight)
    W.setDrawableColor(self.previewBg, p.track, 0.96)
    W.setDrawableColor(self.idEditBg, p.track, 0.96)
    W.setEditTextColor(self.idEdit, p.btnText, not p.isLight)
    for _, entry in ipairs(self.neutralButtons or {}) do
        W.setBtnStyle(entry.btn, p.btn, entry.customHover or p.btnHover, p.btnText, p.btnShadow, p.btnBorder)
    end
    self:syncModeTabs()
    self:syncCaptureButton()
    if self:isVisible() then self:renderGrid() end
end

function Methods:isCapturing()
    return self.capturing == true and self:isVisible()
end

function Methods:receiveCapturedEmote(emoteTag)
    if not self:isCapturing() then return false end
    if not storeLib.isEmoteAvatar(emoteTag) then return false end
    self:selectAvatar(emoteTag, true)
    return true
end

function Methods:open(targetKey, displayName, currentAvatar, knownEmotes, knownImages, anchorWidget, onChanged, onRemoveImage)
    localMarks.load()
    self:syncTabLayout()
    self.targetKey = targetKey
    self.currentAvatar = currentAvatar
    self.knownEmotes = type(knownEmotes) == "table" and knownEmotes or self.knownEmotes or {}
    self.knownImages = type(knownImages) == "table" and knownImages or self.knownImages or {}
    self.onChanged = onChanged
    self.onRemoveImage = onRemoveImage
    self.capturing = false
    self.page = 1
    if storeLib.isMarkAvatar(currentAvatar) and localMarks.isAvailable() then
        self.mode = "marks"
    elseif storeLib.isImageAvatar(currentAvatar) then
        self.mode = "images"
    else
        self.mode = "emotes"
    end

    if self.titleLabel ~= nil then self.titleLabel:SetText("AVATAR: " .. tostring(displayName or targetKey):upper()) end
    if self.idEdit ~= nil then self.idEdit:SetText(formatEditValue(currentAvatar)) end
    self:syncModeTabs()
    self:syncCaptureButton()
    self:renderGrid()
    if self.window ~= nil then
        W.anchorBeside(self.window, anchorWidget, POP_W, 8)
        self.window:Show(true)
        if self.window.Raise then self.window:Raise(3) end
    end
end

function Methods:hide()
    self.capturing = false
    W.clearTooltip(self.window)
    if self.idEdit ~= nil and self.idEdit.ClearFocus then self.idEdit:ClearFocus() end
    if self.window ~= nil then self.window:Show(false) end
end

function Methods:isVisible()
    return self.window ~= nil and self.window:IsVisible() == true
end

function Methods:free()
    self.capturing = false
    W.clearTooltip(self.window)
    if self.window ~= nil then api.Interface:Free(self.window); self.window = nil end
end

function avatarPicker.create()
    local self = W.bindMethods({
        targetKey = nil, currentAvatar = nil, knownEmotes = {}, knownImages = {},
        onChanged = nil, onRemoveImage = nil, capturing = false, mode = "emotes", page = 1,
        cells = {}, neutralButtons = {}, palette = nil,
    }, Methods)

    local frame = W.createPopupFrame({
        winId = "directMessagesAvatarPopup", w = POP_W, h = POP_H, anchorX = 200,
        headerH = 24, accentColor = { 0.90, 0.58, 0.98, 0.90 },
        titleId = "dmAvTitle", title = "AVATAR", titleX = 10, titleY = 4,
        closeId = "dmAvCloseTop", closeRight = 22, closeY = 3, closeH = 17,
        onClose = function() self:hide() end, draggable = true,
    })
    self.window, self.bodyBg, self.headerBg = frame.window, frame.bodyBg, frame.headerBg
    self.accentBar, self.titleLabel = frame.accentBar, frame.titleLabel
    registerButton(self, frame.closeBtn, W.TONE_CLOSE_HOV)

    buildTopControls(self, self.window)
    buildAvatarGrid(self, self.window)
    buildInputControls(self, self.window)
    buildFooterButtons(self, self.window)
    return self
end

return avatarPicker
