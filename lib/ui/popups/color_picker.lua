-- HSV color wheel popup with brightness slider, RGB inputs, and preset swatches.

local api = require("api")
local W = require("direct_messages/lib/ui/widgets")

local picker = {}

local TEX_DIR = "../Addon/direct_messages/textures/"
local WHEEL_SIZE = 200
local POPUP_W = 340
local POPUP_H = 446
local TRACK_X = 76
local TRACK_W = 166
local TRACK_H = 14

local TEXT_GOLD = { 1.00, 0.84, 0.00, 1.00 }
local TONE_TRK  = { 0.10, 0.10, 0.12, 0.96 }

-- 3 rows x 10 swatches: dark UI surfaces, bright accents, deep accents
local PRESET_PALETTE = {
    { r = 8,   g = 8,   b = 10  }, { r = 15,  g = 15,  b = 17  }, { r = 19,  g = 20,  b = 23  },
    { r = 27,  g = 28,  b = 33  }, { r = 43,  g = 45,  b = 49  }, { r = 18,  g = 24,  b = 36  },
    { r = 26,  g = 18,  b = 38  }, { r = 16,  g = 28,  b = 24  }, { r = 34,  g = 18,  b = 22  },
    { r = 34,  g = 28,  b = 22  },
    { r = 255, g = 80,  b = 80  }, { r = 255, g = 150, b = 60  }, { r = 255, g = 214, b = 0   },
    { r = 150, g = 220, b = 60  }, { r = 80,  g = 210, b = 120 }, { r = 70,  g = 210, b = 180 },
    { r = 122, g = 199, b = 255 }, { r = 114, g = 137, b = 218 }, { r = 180, g = 115, b = 255 },
    { r = 230, g = 148, b = 250 },
    { r = 199, g = 80,  b = 57  }, { r = 190, g = 100, b = 30  }, { r = 200, g = 160, b = 30  },
    { r = 100, g = 160, b = 30  }, { r = 40,  g = 150, b = 40  }, { r = 30,  g = 150, b = 130 },
    { r = 40,  g = 130, b = 200 }, { r = 50,  g = 70,  b = 190 }, { r = 120, g = 60,  b = 190 },
    { r = 180, g = 60,  b = 140 },
}

local function hsvToRgb(h, s, v)
    local c = v * s
    local hp = (h % 360) / 60
    local x = c * (1 - math.abs(hp % 2 - 1))
    local r, g, b = 0, 0, 0
    if hp < 1 then r, g, b = c, x, 0
    elseif hp < 2 then r, g, b = x, c, 0
    elseif hp < 3 then r, g, b = 0, c, x
    elseif hp < 4 then r, g, b = 0, x, c
    elseif hp < 5 then r, g, b = x, 0, c
    else r, g, b = c, 0, x end
    local m = v - c
    return math.floor((r + m) * 255 + 0.5), math.floor((g + m) * 255 + 0.5), math.floor((b + m) * 255 + 0.5)
end

local function rgbToHsv(r, g, b)
    r, g, b = r / 255, g / 255, b / 255
    local maxc, minc = math.max(r, g, b), math.min(r, g, b)
    local d = maxc - minc
    local h = 0
    if d > 0 then
        if maxc == r then h = ((g - b) / d) % 6
        elseif maxc == g then h = (b - r) / d + 2
        else h = (r - g) / d + 4 end
        h = h * 60
    end
    return h, (maxc == 0 and 0 or d / maxc), maxc
end

local function registerButton(self, btn, customHover)
    table.insert(self.neutralButtons, { btn = btn, customHover = customHover })
    return btn
end

local function pickWheelColor(self, btn)
    if not (api.Input and api.Input.GetMousePos and btn and btn.GetEffectiveOffset) then return end
    local mx, my = api.Input:GetMousePos()
    local wx, wy = btn:GetEffectiveOffset()
    mx, my, wx, wy = tonumber(mx), tonumber(my), tonumber(wx), tonumber(wy)
    if not mx or not my or not wx or not wy then return end
    local ew, eh
    if btn.GetEffectiveExtent then ew, eh = btn:GetEffectiveExtent() end
    if type(ew) ~= "number" or ew <= 0 then ew = WHEEL_SIZE * W.uiScale(); eh = ew end
    if type(eh) ~= "number" or eh <= 0 then eh = ew end
    local rx, ry = ew / 2, eh / 2
    local dx, dy = (mx - wx) - rx, (my - wy) - ry
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist > rx then return end
    self.h = math.deg(math.atan2(dy, dx)) % 360
    self.s = math.min(1, dist / (rx - 2))
    self:applyHSV()
end

local function buildPreviewSwatch(self, win)
    W.createRect(win, 18, 40, 30, 30, { 0, 0, 0, 0.96 })
    self.swatch = W.createRect(win, 19, 41, 28, 28, W.TEXT_WHITE)
    self.nowLbl = W.createLabel(win, "dmClrNowLbl", "Now", 18, 74, 30, 12, 10, W.TEXT_MUTED_DARK, ALIGN.CENTER)
end

local function buildColorWheel(self, win)
    local wheelBtn = W.createHitButton(win, "dmClrWheel", 70, 38, WHEEL_SIZE, WHEEL_SIZE)
    if wheelBtn.CreateImageDrawable then
        local d = wheelBtn:CreateImageDrawable("Textures/Defaults/White.dds", "background")
        if d ~= nil and d.SetTgaTexture then
            if d.SetSRGB then d:SetSRGB(false) end
            if pcall(d.SetTgaTexture, d, TEX_DIR .. "colorwheel.png") then
                d:SetCoords(0, 0, WHEEL_SIZE, WHEEL_SIZE)
                W.fillDrawable(d, wheelBtn, 0)
            end
        end
    end
    wheelBtn:SetHandler("OnClick", function(btn) pickWheelColor(self, btn) end)
end

local function buildBrightnessControl(self, win)
    local y = 248
    local function stepBright(delta)
        self.v = W.clamp((self.v or 1) + delta, 0, 1)
        self:applyHSV()
    end
    self.brightLbl = W.createLabel(win, "dmClrBrightLbl", "Bright", 14, y, 56, 16, 11, TEXT_GOLD, ALIGN.LEFT)
    local track = W.createButton(win, "dmClrBrightTrack", "", TRACK_X, y + 1, TRACK_W, TRACK_H, TONE_TRK, function()
        self:updateBrightnessFromMouse()
    end, 10, TONE_TRK)
    self.brightTrack = track
    self.brightFill = W.createRect(track, 1, 1, TRACK_W - 2, TRACK_H - 2, { 1, 0.84, 0, 0.65 })

    W.enableDrag(track, function()
        self.slidingBright = true
        self:updateBrightnessFromMouse()
        api.Cursor:ClearCursor()
    end, function()
        api.Cursor:ClearCursor()
        self.slidingBright = false
    end)
    track:SetHandler("OnWheelUp", function() stepBright(0.05) end)
    track:SetHandler("OnWheelDown", function() stepBright(-0.05) end)

    local bx = TRACK_X + TRACK_W + 6
    registerButton(self, W.createButton(win, "dmClrBrightMinus", "-", bx, y, 18, 16, nil, function() stepBright(-0.05) end, 11))
    self.brightValLabel = W.createLabel(win, "dmClrBrightVal", "100", bx + 20, y, 30, 16, 10, W.TEXT_WHITE, ALIGN.CENTER)
    registerButton(self, W.createButton(win, "dmClrBrightPlus", "+", bx + 52, y, 18, 16, nil, function() stepBright(0.05) end, 11))
end

local function buildRgbControls(self, win)
    local y = 274
    local channels = {
        { id = "R", field = "rEdit", lx = 16,  ex = 30,  col = { 1.00, 0.45, 0.45, 1 } },
        { id = "G", field = "gEdit", lx = 84,  ex = 98,  col = { 0.45, 1.00, 0.45, 1 } },
        { id = "B", field = "bEdit", lx = 152, ex = 166, col = { 0.50, 0.65, 1.00, 1 } },
    }
    for _, ch in ipairs(channels) do
        W.createLabel(win, "dmClr" .. ch.id .. "Lbl", ch.id, ch.lx, y + 2, 12, 14, 11, ch.col, ALIGN.LEFT)
        table.insert(self.editBgs, W.createRect(win, ch.ex, y, 42, 20, { 0.10, 0.10, 0.12, 0.95 }))
        self[ch.field] = W.createEdit(win, "dmClrEdit" .. ch.id, ch.ex + 2, y + 1, 38, 18, 11, 3, ALIGN.CENTER)
    end
    self.setBtn = W.createButton(win, "dmClrSetBtn", "Set", 222, y, 48, 20, W.TONE_BLUE, function()
        local function readEdit(w) return W.clamp(math.floor(tonumber(w:GetText()) or 0), 0, 255) end
        self:setRGB(readEdit(self.rEdit), readEdit(self.gEdit), readEdit(self.bEdit), true)
    end, 11)
end

local function buildPresetGrid(self, win)
    local cell, gap = 22, 3
    local gridX = math.floor((POPUP_W - (10 * cell + 9 * gap)) / 2)
    for i, c in ipairs(PRESET_PALETTE) do
        local row, col = math.floor((i - 1) / 10), (i - 1) % 10
        local sq = W.createHitButton(win, "dmClrPreset" .. i, gridX + col * (cell + gap), 306 + row * (cell + gap), cell, cell)
        W.fillDrawable(sq:CreateColorDrawable(0, 0, 0, 0.92, "background"), sq, 0)
        W.fillDrawable(sq:CreateColorDrawable(c.r / 255, c.g / 255, c.b / 255, 1, "background"), sq, 1)
        local cr, cg, cb = c.r, c.g, c.b
        sq:SetHandler("OnClick", function() self:setRGB(cr, cg, cb, true) end)
    end
end

local function buildFooterButtons(self, win)
    local y = 396
    registerButton(self, W.createButton(win, "dmClrDefaultBtn", "Default", 44, y, 118, 24, nil, function()
        if self.defaultColor ~= nil then self:setRGB(self.defaultColor.r, self.defaultColor.g, self.defaultColor.b, true) end
    end, 11))
    registerButton(self, W.createButton(win, "dmClrDoneBtn", "Close", 178, y, 118, 24, nil, function() self:hide() end, 11))
end

local Methods = {}

function Methods:syncInputs()
    local r = W.clamp(math.floor(tonumber(self.r) or 0), 0, 255)
    local g = W.clamp(math.floor(tonumber(self.g) or 0), 0, 255)
    local b = W.clamp(math.floor(tonumber(self.b) or 0), 0, 255)
    if self.swatch ~= nil then self.swatch:SetColor(r / 255, g / 255, b / 255, 1) end
    if self.rEdit ~= nil then
        self.rEdit:SetText(tostring(r)); self.gEdit:SetText(tostring(g)); self.bEdit:SetText(tostring(b))
    end
    local vPct = W.clamp(math.floor((self.v or 1) * 100 + 0.5), 0, 100)
    if self.brightValLabel ~= nil then self.brightValLabel:SetText(tostring(vPct)) end
    if self.brightFill ~= nil then
        local w = math.floor((vPct / 100) * (TRACK_W - 2) + 0.5)
        self.brightFill:SetVisible(w >= 1)
        if w >= 1 then self.brightFill:SetExtent(w, TRACK_H - 2) end
    end
end

function Methods:emitColor()
    self.dirty = true
    if self.onChanged ~= nil and self.targetKey ~= nil then
        self.onChanged(self.targetKey, { r = self.r, g = self.g, b = self.b })
    end
end

function Methods:flushCommit()
    if not self.dirty then return end
    self.dirty = false
    if self.onClosed ~= nil then self.onClosed() end
end

function Methods:applyHSV()
    self.r, self.g, self.b = hsvToRgb(self.h, self.s, self.v)
    self:syncInputs()
    self:emitColor()
end

function Methods:setRGB(r, g, b, emit)
    self.r = W.clamp(math.floor(tonumber(r) or 0), 0, 255)
    self.g = W.clamp(math.floor(tonumber(g) or 0), 0, 255)
    self.b = W.clamp(math.floor(tonumber(b) or 0), 0, 255)
    self.h, self.s, self.v = rgbToHsv(self.r, self.g, self.b)
    self:syncInputs()
    if emit ~= false then self:emitColor() end
end

function Methods:updateBrightnessFromMouse()
    local frac = W.getMouseFractionX(self.window, TRACK_X, TRACK_W)
    if frac == nil then return end
    self.v = frac
    self:applyHSV()
end

function Methods:onUpdate()
    if not self.slidingBright then return end
    if self.window == nil or not self.window:IsVisible() then self.slidingBright = false; return end
    self:updateBrightnessFromMouse()
end

function Methods:open(targetKey, title, currentColor, defaultColor, anchorWidget, onChanged, onClosed)
    self:flushCommit()
    self.targetKey = targetKey
    self.defaultColor = defaultColor or { r = 20, g = 20, b = 24 }
    self.onChanged = onChanged
    self.onClosed = onClosed
    self.dirty = false
    if self.titleLabel ~= nil then self.titleLabel:SetText("COLOR: " .. tostring(title or targetKey):upper()) end
    local c = type(currentColor) == "table" and currentColor or self.defaultColor
    self:setRGB(c.r or 20, c.g or 20, c.b or 24, false)
    if self.window ~= nil then
        W.anchorBeside(self.window, anchorWidget, POPUP_W, 8)
        self.window:Show(true)
        if self.window.Raise then self.window:Raise(2) end
    end
end

function Methods:hide()
    self.slidingBright = false
    self:flushCommit()
    if self.window ~= nil then self.window:Show(false) end
end

function Methods:isVisible()
    return self.window ~= nil and self.window:IsVisible() == true
end

function Methods:applyTheme(p)
    if type(p) ~= "table" then return end
    W.setDrawableColor(self.bodyBg, p.body, 0.98)
    W.setDrawableColor(self.headerBg, p.header, 0.98)
    W.setDrawableColor(self.accentBar, p.accent, 0.90)
    W.setTextStyle(self.titleLabel, p.headerText, not p.isLight)
    W.setTextStyle(self.brightLbl, p.headerText, not p.isLight)
    W.setTextStyle(self.nowLbl, p.mutedText, not p.isLight)
    W.setTextStyle(self.brightValLabel, p.btnText, not p.isLight)
    W.setDrawableColor(self.brightFill, { p.accent[1], p.accent[2], p.accent[3], 0.72 })

    for _, entry in ipairs(self.neutralButtons or {}) do
        W.setBtnStyle(entry.btn, p.btn, entry.customHover or p.btnHover, p.btnText, p.btnShadow, p.btnBorder)
    end
    W.setBtnStyle(self.brightTrack, p.track, p.track, nil, nil, p.btnBorder)
    W.setBtnStyle(self.setBtn, p.activeBtn, p.btnHover, p.activeBtnText, p.activeShadow, p.btnBorder)
    for _, bg in ipairs(self.editBgs or {}) do W.setDrawableColor(bg, p.track, 0.96) end
    for _, ed in ipairs({ self.rEdit, self.gEdit, self.bEdit }) do W.setEditTextColor(ed, p.btnText, not p.isLight) end
end

function Methods:free()
    self.slidingBright = false
    self:flushCommit()
    if self.window ~= nil then api.Interface:Free(self.window); self.window = nil end
end

function picker.create()
    local self = W.bindMethods({
        h = 0, s = 0, v = 1, r = 20, g = 20, b = 24,
        slidingBright = false, dirty = false, targetKey = nil, defaultColor = nil,
        onChanged = nil, onClosed = nil, neutralButtons = {}, editBgs = {},
    }, Methods)

    local frame = W.createPopupFrame({
        winId = "directMessagesColorPopup", w = POPUP_W, h = POPUP_H, anchorX = 220,
        headerH = 26, accentColor = { TEXT_GOLD[1], TEXT_GOLD[2], TEXT_GOLD[3], 0.85 },
        titleId = "dmClrTitle", title = "COLOR", titleX = 12, titleY = 5, titleColor = TEXT_GOLD,
        closeId = "dmClrCloseTop", closeRight = 24, closeY = 4, closeH = 18,
        onClose = function() self:hide() end, draggable = true,
    })
    self.window, self.bodyBg, self.headerBg = frame.window, frame.bodyBg, frame.headerBg
    self.accentBar, self.titleLabel = frame.accentBar, frame.titleLabel
    registerButton(self, frame.closeBtn, W.TONE_CLOSE_HOV)

    buildPreviewSwatch(self, self.window)
    buildColorWheel(self, self.window)
    buildBrightnessControl(self, self.window)
    buildRgbControls(self, self.window)
    buildPresetGrid(self, self.window)
    buildFooterButtons(self, self.window)
    return self
end

return picker
