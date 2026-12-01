-- Shared flat UI primitives, theming helpers, and popup utilities.

local api = require("api")

local W = {}

W.PAD             = 6
W.GAP             = 6
W.AVATAR_DIR      = "../Addon/direct_messages/.data/avatars/"
W.avatarMeta      = {}

function W.setAvatarMeta(meta)
    W.avatarMeta = type(meta) == "table" and meta or {}
end
W.BORDER_DARK     = { 0.00, 0.00, 0.00, 0.96 }
W.BORDER_SUBTLE   = { 0.16, 0.17, 0.21, 0.90 }
W.TONE_BTN        = { 0.14, 0.14, 0.16, 0.95 }
W.TONE_HOVER      = { 0.20, 0.21, 0.25, 0.98 }
W.TONE_BLUE       = { 0.16, 0.21, 0.30, 0.95 }
W.TONE_CLOSE_X    = { 0.12, 0.12, 0.15, 0.95 }
W.TONE_CLOSE_HOV  = { 0.45, 0.14, 0.16, 0.98 }
W.TEXT_WHITE      = { 1.00, 1.00, 1.00, 1.00 }
W.TEXT_BODY_DARK  = { 0.90, 0.91, 0.94, 1.00 }
W.TEXT_BODY_LIGHT = { 0.15, 0.16, 0.19, 1.00 }
W.TEXT_MUTED_DARK = { 0.56, 0.59, 0.65, 1.00 }
W.TEXT_MUTED_LGHT = { 0.40, 0.42, 0.47, 1.00 }
W.TEXT_TAB_DARK   = { 0.76, 0.78, 0.83, 1.00 }
W.TEXT_DIM_DARK   = { 0.38, 0.40, 0.45, 1.00 }

function W.truncateName(name, maxLen)
    if type(name) ~= "string" then return "" end
    if #name <= maxLen then return name end
    return string.sub(name, 1, math.max(1, maxLen - 2)) .. ".."
end

function W.bindMethods(target, methods)
    for name, fn in pairs(methods) do
        target[name] = fn
    end
    return target
end

function W.clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

function W.uiScale()
    local s = 1
    pcall(function()
        if api.Interface and api.Interface.GetUIScale then
            local v = tonumber(api.Interface:GetUIScale())
            if v and v > 0 then s = v end
        end
    end)
    return s
end

function W.rgbToUnit(rgb, fallback, alpha)
    local src = type(rgb) == "table" and rgb or fallback
    return {
        W.clamp(tonumber(src.r) or 0, 0, 255) / 255,
        W.clamp(tonumber(src.g) or 0, 0, 255) / 255,
        W.clamp(tonumber(src.b) or 0, 0, 255) / 255,
        alpha or 1,
    }
end

function W.shadeColor(c, factor, alpha)
    return {
        W.clamp(c[1] * factor, 0, 1),
        W.clamp(c[2] * factor, 0, 1),
        W.clamp(c[3] * factor, 0, 1),
        alpha or c[4] or 1,
    }
end

function W.reanchor(widget, parent, x, y, point)
    if widget == nil then return end
    widget:RemoveAllAnchors()
    widget:AddAnchor(point or "TOPLEFT", parent, x or 0, y or 0)
end

function W.setMouseEnabled(widget, on)
    if widget == nil then return end
    pcall(function() widget:Clickable(on) end)
    pcall(function() widget:EnablePick(on) end)
end

function W.registerClicks(btn, includeRight)
    pcall(function() btn:RegisterForClicks("LeftButton") end)
    if includeRight then
        pcall(function() btn:RegisterForClicks("RightButton") end)
    end
end

function W.enableDrag(widget, onStart, onStop)
    pcall(function() widget:EnableDrag(true) end)
    pcall(function() widget:RegisterForDrag("LeftButton") end)
    if onStart then widget:SetHandler("OnDragStart", onStart) end
    if onStop then
        widget:SetHandler("OnDragStop", onStop)
        widget:SetHandler("OnDragEnd", onStop)
    end
end

function W.makeWindowDraggable(win, handle, onMoved)
    local target = handle or win
    W.enableDrag(target, function()
        win:StartMoving()
        api.Cursor:ClearCursor()
    end, function()
        win:StopMovingOrSizing()
        api.Cursor:ClearCursor()
        if onMoved then
            local pos = W.getWidgetPos(win)
            if pos ~= nil then
                W.reanchor(win, "UIParent", pos.x, pos.y)
                onMoved(pos.x, pos.y)
            end
        end
    end)
end

function W.setDrawableColor(d, c, alphaScale)
    if d == nil or c == nil then return end
    d:SetColor(c[1], c[2], c[3], (c[4] or 1) * (alphaScale or 1))
end

function W.setTextStyle(widget, color, shadow)
    if widget == nil then return end
    pcall(function()
        if color ~= nil then
            widget.style:SetColor(color[1], color[2], color[3], color[4] or 1)
        end
        if shadow ~= nil then
            widget.style:SetShadow(shadow == true)
        end
    end)
end

function W.setEditTextColor(edit, color, shadow)
    W.setTextStyle(edit, color, shadow)
    if edit ~= nil and color ~= nil then
        pcall(function()
            if edit.SetCursorColor then
                edit:SetCursorColor(color[1], color[2], color[3], 1)
            end
        end)
    end
end

function W.fillDrawable(d, widget, inset)
    local m = inset or 0
    d:AddAnchor("TOPLEFT", widget, m, m)
    d:AddAnchor("BOTTOMRIGHT", widget, -m, -m)
    return d
end

function W.createRect(parent, x, y, w, h, color, layer, point)
    local c = color or W.BORDER_SUBTLE
    local d = parent:CreateColorDrawable(c[1], c[2], c[3], c[4] or 1, layer or "background")
    d:SetExtent(w, h)
    d:AddAnchor(point or "TOPLEFT", parent, x, y)
    return d
end

function W.getWidgetPos(w)
    if w == nil then return nil end
    local ok, x, y = pcall(function() return w:GetOffset() end)
    if ok and type(x) == "number" and type(y) == "number" then
        return { x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end
    return nil
end

function W.getMouseFractionX(win, trackX, trackW)
    if win == nil then return nil end
    local ok, mx = pcall(function() return api.Input:GetMousePos() end)
    local wx
    pcall(function() wx = win:GetEffectiveOffset() end)
    if not tonumber(wx) then pcall(function() wx = win:GetOffset() end) end
    if not ok or not tonumber(mx) or not tonumber(wx) then return nil end
    local scale = 1
    pcall(function()
        local ox = win:GetOffset()
        if tonumber(ox) and ox > 1 then scale = tonumber(wx) / tonumber(ox) end
    end)
    return W.clamp((tonumber(mx) - (tonumber(wx) + trackX * scale)) / (trackW * scale), 0, 1)
end

function W.anchorBeside(win, anchorWidget, winW, gap)
    if win == nil or anchorWidget == nil then return end
    local g = gap or 8
    local flipLeft = false
    pcall(function()
        local ax = anchorWidget:GetOffset()
        local aw = anchorWidget:GetWidth()
        local sw = api.Interface and api.Interface.GetScreenWidth and api.Interface:GetScreenWidth()
        local scale = W.uiScale()
        if tonumber(ax) and tonumber(aw) and tonumber(sw) and scale > 0 then
            if (ax + aw + g + winW) > (sw / scale) and (ax - g - winW) >= 0 then
                flipLeft = true
            end
        end
    end)
    win:RemoveAllAnchors()
    if flipLeft then
        win:AddAnchor("TOPRIGHT", anchorWidget, "TOPLEFT", -g, 0)
    else
        win:AddAnchor("TOPLEFT", anchorWidget, "TOPRIGHT", g, 0)
    end
end

function W.createEdgeBorder(widget, c)
    local col = c or W.BORDER_DARK
    local function edge(p1, p2, o1, o2, setDim, dim)
        local e = widget:CreateColorDrawable(col[1], col[2], col[3], col[4], "background")
        e:AddAnchor(p1, widget, 0, o1)
        e:AddAnchor(p2, widget, 0, o2)
        e[setDim](e, dim)
        return e
    end
    return {
        edge("TOPLEFT", "TOPRIGHT", 0, 0, "SetHeight", 1),
        edge("BOTTOMLEFT", "BOTTOMRIGHT", 0, 0, "SetHeight", 1),
        edge("TOPLEFT", "BOTTOMLEFT", 1, -1, "SetWidth", 1),
        edge("TOPRIGHT", "BOTTOMRIGHT", 1, -1, "SetWidth", 1),
    }
end

function W.setEdgeBorderColor(edges, c, alphaScale)
    if type(edges) ~= "table" or c == nil then return end
    local a = (c[4] or 1) * (alphaScale or 1)
    for _, edge in ipairs(edges) do
        edge:SetColor(c[1], c[2], c[3], a)
    end
end

function W.createBox(parent, id, x, y, w, h, bgColor, borderColor)
    local box = api.Interface:CreateWidget("emptywidget", id, parent)
    box:AddAnchor("TOPLEFT", parent, x, y)
    box:SetExtent(w, h)
    box._edges = W.createEdgeBorder(box, borderColor or W.BORDER_DARK)
    box._bg = W.fillDrawable(box:CreateColorDrawable(bgColor[1], bgColor[2], bgColor[3], bgColor[4], "background"), box, 1)
    return box
end

function W.createHitButton(parent, id, x, y, w, h, includeRight)
    local btn = parent:CreateChildWidget("button", id, 0, true)
    btn:SetText("")
    if x ~= nil and y ~= nil then btn:AddAnchor("TOPLEFT", parent, x, y) end
    if w ~= nil and h ~= nil then btn:SetExtent(w, h) end
    W.registerClicks(btn, includeRight)
    return btn
end

function W.showTooltip(widget, text)
    if widget == nil or type(text) ~= "string" or text == "" then return end
    pcall(function()
        local x, y = widget:GetEffectiveOffset()
        if tonumber(x) and tonumber(y) then
            api.Interface:SetTooltipOnPos(text, widget, x + (widget:GetWidth() or 0) + 6, y)
        end
    end)
end

function W.clearTooltip(widget)
    pcall(function() api.Interface:SetTooltipOnPos("", widget, 0, 0) end)
end

function W.createLabel(parent, id, text, x, y, w, h, size, color, align, tooltip)
    local l = parent:CreateChildWidget("label", id, 0, true)
    l:SetExtent(w, h)
    if x ~= nil and y ~= nil then l:AddAnchor("TOPLEFT", parent, x, y) end
    l:SetText(text or "")
    pcall(function()
        l.style:SetFontSize(size or 10)
        l.style:SetAlign(align or ALIGN.LEFT)
        l.style:SetShadow(true)
    end)
    W.setTextStyle(l, color or W.TEXT_WHITE, true)
    if tooltip then
        l:SetHandler("OnEnter", function() W.showTooltip(l, tooltip) end)
        l:SetHandler("OnLeave", function() W.clearTooltip(l) end)
    else
        W.setMouseEnabled(l, false)
    end
    l:Show(true)
    return l
end

function W.createTextbox(parent, id, text, x, y, w, h, size, color, align)
    local tb = parent:CreateChildWidget("textbox", id, 0, true)
    tb:SetExtent(w, h)
    if x ~= nil and y ~= nil then tb:AddAnchor("TOPLEFT", parent, x, y) end
    pcall(function()
        tb.style:SetFontSize(size or 11)
        tb.style:SetAlign(align or ALIGN.LEFT)
        tb.style:SetShadow(true)
    end)
    W.setTextStyle(tb, color or W.TEXT_BODY_DARK, true)
    W.setMouseEnabled(tb, false)
    tb:SetText(text or "")
    tb:Show(true)
    return tb
end

function W.setBtnStyle(btn, tone, hoverTone, textColor, shadow, borderColor)
    if btn == nil then return end
    if borderColor ~= nil and btn._border ~= nil then W.setDrawableColor(btn._border, borderColor) end
    if tone ~= nil then
        btn._tone = tone
        if btn._fill ~= nil then W.setDrawableColor(btn._fill, tone) end
    end
    if hoverTone ~= nil then btn._hoverTone = hoverTone end
    if btn._label ~= nil and (textColor ~= nil or shadow ~= nil) then
        W.setTextStyle(btn._label, textColor, shadow)
    end
end

function W.setBtnText(btn, text)
    if btn ~= nil and btn._label ~= nil then btn._label:SetText(text or "") end
end

function W.createButton(parent, id, text, x, y, w, h, tone, onClick, fontSize, hoverTone, tooltip)
    local btn = parent:CreateChildWidget("button", id, 0, true)
    btn:SetText("")
    btn:SetExtent(w, h)
    btn:AddAnchor("TOPLEFT", parent, x, y)

    local baseTone = tone or W.TONE_BTN
    btn._border = W.fillDrawable(btn:CreateColorDrawable(0, 0, 0, 0.92, "background"), btn, 0)
    btn._fill = W.fillDrawable(btn:CreateColorDrawable(baseTone[1], baseTone[2], baseTone[3], baseTone[4], "background"), btn, 1)
    btn._tone = baseTone
    btn._hoverTone = hoverTone or W.TONE_HOVER
    btn._label = W.createLabel(btn, id .. "_txt", text, 0, 1, w, h - 2, fontSize or 10, W.TEXT_WHITE, ALIGN.CENTER)

    btn:SetHandler("OnEnter", function()
        W.setDrawableColor(btn._fill, btn._hoverTone)
        if tooltip then W.showTooltip(btn, tooltip) end
    end)
    btn:SetHandler("OnLeave", function()
        W.setDrawableColor(btn._fill, btn._tone)
        if tooltip then W.clearTooltip(btn) end
    end)
    if onClick then btn:SetHandler("OnClick", onClick) end
    btn:Show(true)
    return btn
end

function W.createPopupFrame(opts)
    local win = api.Interface:CreateEmptyWindow(opts.winId, "UIParent")
    win:SetExtent(opts.w, opts.h)
    if opts.anchorX ~= nil then
        win:AddAnchor("CENTER", "UIParent", opts.anchorX, opts.anchorY or 0)
    end
    if win.SetCloseOnEscape then win:SetCloseOnEscape(opts.closeOnEsc ~= false) end

    local frame = { window = win }
    if opts.edgeBorder then
        frame.winEdges = W.createEdgeBorder(win, W.BORDER_DARK)
    else
        W.fillDrawable(win:CreateColorDrawable(0, 0, 0, 0.96, "background"), win, 0)
    end
    frame.bodyBg = W.fillDrawable(win:CreateColorDrawable(0.06, 0.06, 0.07, 0.98, "background"), win, 1)

    local hdrH = opts.headerH or 24
    frame.headerBg = W.createRect(win, 1, 1, opts.w - 2, opts.headerDiv and (hdrH - 1) or hdrH, { 0.09, 0.09, 0.11, 0.98 })
    if opts.headerDiv then
        frame.hdrDiv = W.createRect(win, 1, hdrH, opts.w - 2, 1, { 0, 0, 0, 0.95 })
    end
    if opts.accentColor then
        frame.accentBar = W.createRect(win, 1, 1, 3, hdrH, opts.accentColor)
    end

    frame.titleLabel = W.createLabel(win, opts.titleId, opts.title or "", opts.titleX or 12, opts.titleY or 4, opts.w - 38, 16, 11, opts.titleColor or W.TEXT_WHITE, ALIGN.LEFT)
    frame.closeBtn = W.createButton(win, opts.closeId, "x", opts.w - (opts.closeRight or 22), opts.closeY or 3, 18, opts.closeH or 17, nil, opts.onClose, 11, W.TONE_CLOSE_HOV, opts.closeTip)

    if opts.onClose then win:SetHandler("OnCloseByEsc", opts.onClose) end
    if opts.draggable then W.makeWindowDraggable(win) end
    win:Show(false)
    return frame
end

local function stripEditSkin(edit)
    pcall(function()
        if edit.bg ~= nil then
            edit.bg:SetVisible(false)
            if edit.bg.SetColor then edit.bg:SetColor(0, 0, 0, 0) end
        end
        if edit.background ~= nil then
            edit.background:SetVisible(false)
            if edit.background.SetColor then edit.background:SetColor(0, 0, 0, 0) end
        end
        if edit.bg == nil and edit.background == nil and edit.RemoveAllDrawables ~= nil then
            edit:RemoveAllDrawables()
        end
    end)
end

function W.createEdit(parent, id, x, y, w, h, fontSize, maxLen, align, onEscape)
    local edit = W_CTRL.CreateEdit(id, parent)
    edit:SetExtent(w, h)
    edit:AddAnchor("TOPLEFT", parent, x, y)
    if edit.SetMaxTextLength and maxLen then edit:SetMaxTextLength(maxLen) end

    local function strip() stripEditSkin(edit) end
    strip()
    pcall(function() edit:SetHandler("OnFocusIn", strip) end)
    pcall(function() edit:SetHandler("OnFocusOut", strip) end)
    pcall(function() edit:SetHandler("OnEnter", strip) end)
    if onEscape then pcall(function() edit:SetHandler("OnEscapePressed", onEscape) end) end
    pcall(function() edit:SetInset(3, 0, 2, 0) end)
    pcall(function()
        edit.style:SetAlign(align or ALIGN.LEFT)
        edit.style:SetFontSize(fontSize or 10)
        edit.style:SetColor(1, 1, 1, 1)
        if edit.SetCursorColor then edit:SetCursorColor(1, 1, 1, 1) end
    end)
    edit:Show(true)
    return edit
end

function W.createEmoteWidget(parent, id, x, y, w, h, size, color, align, maxLines, lineSpace)
    local ok, msg = pcall(function() return api.Interface:CreateWidget("message", id, parent) end)
    if not ok or msg == nil then
        local ok2, msg2 = pcall(function() return parent:CreateChildWidget("message", id, 0, true) end)
        if not ok2 or msg2 == nil then return nil end
        msg = msg2
    end
    msg:SetExtent(w, h)
    msg:AddAnchor("TOPLEFT", parent, x, y)
    local col = color or W.TEXT_WHITE
    pcall(function()
        msg.style:SetFontSize(size or 11)
        msg.style:SetAlign(align or ALIGN.LEFT)
        msg.style:SetShadow(align == nil or align == ALIGN.LEFT)
        msg.style:SetColor(col[1], col[2], col[3], col[4] or 1)
    end)
    pcall(function() msg:SetMaxLines(maxLines or 2) end)
    pcall(function() msg:SetLineSpace(lineSpace or 0) end)
    pcall(function() msg:ChangeSortOrder(false) end)
    pcall(function() msg:SetTimeVisible(86400) end)
    pcall(function() msg:SetFadeDuration(0) end)
    pcall(function() msg:EnableFade(false) end)
    W.setMouseEnabled(msg, false)
    msg:Show(false)
    return msg
end

function W.setEmoteTag(widget, tag, lastTag)
    if widget == nil then return nil end
    if type(tag) ~= "string" or tag == "" then
        widget:Show(false)
        return nil
    end
    if lastTag ~= tag then
        pcall(function() widget:Clear() end)
        pcall(function() widget:SetTimeVisible(86400) end)
        if not pcall(function() widget:AddMessage(tag) end) then
            widget:Show(false)
            return nil
        end
    end
    widget:Show(true)
    return tag
end

function W.setEmoteLines(widget, lines, cacheKey, lastKey)
    if widget == nil then return nil, false end
    local ok = true
    if lastKey ~= cacheKey then
        pcall(function() widget:Clear() end)
        pcall(function() widget:SetTimeVisible(86400) end)
        for _, ln in ipairs(lines) do
            if not pcall(function() widget:AddMessage(ln) end) then ok = false end
        end
    end
    if not ok then return nil, false end
    return cacheKey, true
end

function W.createAvatarSlot(parent, id, opts)
    local o = opts or {}
    local emote = W.createEmoteWidget(
        parent, id, o.emoteX or 0, o.emoteY or 0, o.emoteW or 22, o.emoteH or 22,
        o.emoteSize or 11, W.TEXT_WHITE, o.emoteAlign, 1
    )
    local imgBox = api.Interface:CreateWidget("emptywidget", id .. "_img", parent)
    local imgSize = o.imgSize or 20
    imgBox:SetExtent(imgSize, imgSize)
    imgBox:AddAnchor("TOPLEFT", parent, o.imgX or 0, o.imgY or 0)
    W.setMouseEnabled(imgBox, false)

    local inset = (o.bordered ~= false) and 1 or 0
    if inset > 0 then
        W.fillDrawable(imgBox:CreateColorDrawable(0, 0, 0, 0.90, "background"), imgBox, 0)
    end
    local imgDrawable = imgBox:CreateImageDrawable("Textures/Defaults/White.dds", "artwork")
    pcall(function() imgDrawable:SetSRGB(false) end)
    W.fillDrawable(imgDrawable, imgBox, inset)
    imgBox:Show(false)

    return {
        emote = emote, imgBox = imgBox, imgDrawable = imgDrawable,
        lastValue = nil, lastEmote = nil, lastImage = nil,
    }
end

function W.reanchorAvatarSlot(slot, parent, emoteX, emoteY, imgX, imgY)
    if slot == nil then return end
    if slot.emote ~= nil then W.reanchor(slot.emote, parent, emoteX, emoteY) end
    if slot.imgBox ~= nil then W.reanchor(slot.imgBox, parent, imgX, imgY) end
end

function W.resizeAvatarSlot(slot, avBox, avFontSize, imgSize, resetEmote)
    if slot == nil then return end
    if slot.emote ~= nil then
        slot.emote:SetExtent(avBox, avBox)
        pcall(function() slot.emote.style:SetFontSize(avFontSize) end)
        if resetEmote then slot.lastEmote = nil end
    end
    if slot.imgBox ~= nil and imgSize then
        slot.imgBox:SetExtent(imgSize, imgSize)
    end
end

function W.setAvatarSlot(slot, value)
    if slot == nil then return end
    if type(value) ~= "string" or value == "" then
        if slot.emote ~= nil then slot.emote:Show(false) end
        if slot.imgBox ~= nil then slot.imgBox:Show(false) end
        slot.lastValue = nil
        return
    end
    if value:match("^|g%d+;$") then
        if slot.imgBox ~= nil then slot.imgBox:Show(false) end
        slot.lastEmote = W.setEmoteTag(slot.emote, value, slot.lastEmote)
        slot.lastValue = value
        return
    end
    local filename = value:match("^img:(.+)$")
    if filename ~= nil and not filename:find("[/\\]") and not filename:find("%.%.", 1, true) and slot.imgDrawable ~= nil then
        if slot.emote ~= nil then slot.emote:Show(false) end
        if slot.lastImage ~= filename then
            local meta = W.avatarMeta and W.avatarMeta[filename] or nil
            local useCache = (meta ~= nil and type(meta.cache) == "string" and not meta.cache:find("[/\\]") and not meta.cache:find("%.%.", 1, true))
            local path = useCache and (W.AVATAR_DIR .. ".cache/" .. meta.cache) or (W.AVATAR_DIR .. filename)
            local ok = pcall(function()
                slot.imgDrawable:SetTgaTexture(path)
                if meta ~= nil and type(meta.w) == "number" and type(meta.h) == "number" and meta.w > 0 and meta.h > 0 then
                    slot.imgDrawable:SetCoords(0, 0, meta.w, meta.h)
                elseif slot.imgDrawable.GetTextureSize then
                    local tw, th = slot.imgDrawable:GetTextureSize()
                    if type(tw) == "number" and type(th) == "number" and tw > 0 and th > 0 then
                        slot.imgDrawable:SetCoords(0, 0, tw, th)
                    end
                end
            end)
            if not ok then
                slot.imgBox:Show(false)
                slot.lastValue = nil
                return
            end
            slot.lastImage = filename
        end
        slot.imgBox:Show(true)
        slot.lastValue = value
        return
    end
    if slot.emote ~= nil then slot.emote:Show(false) end
    if slot.imgBox ~= nil then slot.imgBox:Show(false) end
    slot.lastValue = nil
end

local function createMenuItem(menu, prefix, item, index, width, itemH, onAction)
    local actionId = item.id
    local btn = W.createHitButton(menu, prefix .. actionId, 2, 3 + (index - 1) * itemH, width - 4, itemH)
    local hov = W.fillDrawable(btn:CreateColorDrawable(0.16, 0.21, 0.30, 0.9, "background"), btn, 0)
    hov:SetVisible(false)
    btn._hov = hov
    btn._label = W.createLabel(btn, prefix .. "Lbl_" .. actionId, item.label, 8, 2, width - 16, itemH - 4, 10, W.TEXT_WHITE, ALIGN.LEFT)
    btn:SetHandler("OnEnter", function() hov:SetVisible(true) end)
    btn:SetHandler("OnLeave", function() hov:SetVisible(false) end)
    btn:SetHandler("OnClick", function() if onAction then onAction(actionId) end end)
    return btn
end

function W.createPopupMenu(winId, prefix, items, width, itemH, onAction, onClose)
    local menu = api.Interface:CreateEmptyWindow(winId, "UIParent")
    menu:SetExtent(width, 6 + #items * itemH)
    if menu.SetCloseOnEscape then menu:SetCloseOnEscape(true) end
    W.fillDrawable(menu:CreateColorDrawable(0, 0, 0, 0.96, "background"), menu, 0)
    menu._bg = W.fillDrawable(menu:CreateColorDrawable(0.07, 0.07, 0.085, 0.98, "background"), menu, 1)

    local buttons = {}
    for i, item in ipairs(items) do
        buttons[item.id] = createMenuItem(menu, prefix, item, i, width, itemH, onAction)
    end
    menu:SetHandler("OnCloseByEsc", function() if onClose then onClose() end end)
    menu:Show(false)
    menu._buttons = buttons
    return menu
end

function W.themePopupMenu(menu, bgColor, hoverColor, textColor, shadow)
    if menu == nil or menu._bg == nil then return end
    W.setDrawableColor(menu._bg, bgColor, 0.97)
    for _, btn in pairs(menu._buttons or {}) do
        W.setDrawableColor(btn._hov, hoverColor, 1)
        W.setTextStyle(btn._label, textColor, shadow)
    end
end

function W.showPopupAtMouse(menu)
    if menu == nil then return end
    local mx, my
    pcall(function() mx, my = api.Input:GetMousePos() end)
    local scale = W.uiScale()
    if tonumber(mx) and tonumber(my) then
        W.reanchor(menu, "UIParent", math.floor(mx / scale), math.floor(my / scale))
    else
        W.reanchor(menu, "UIParent", 0, 0, "CENTER")
    end
    menu:Show(true)
    pcall(function() menu:Raise(3) end)
end

return W
