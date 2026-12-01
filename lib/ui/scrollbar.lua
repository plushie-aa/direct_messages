-- Thin flat vertical scrollbar widget with click, drag, and hover feedback.

local api = require("api")
local W = require("direct_messages/lib/ui/widgets")

local scrollbar = {}

local HIT_W = 10
local VIS_W = 4
local TRACK_COLOR   = { 0.04, 0.04, 0.05, 0.38 }
local THUMB_COLOR   = { 0.46, 0.49, 0.56, 0.72 }
local THUMB_HOVER   = { 0.70, 0.74, 0.82, 0.92 }

local Methods = {}

function Methods:layout(parent, x, y, viewportH)
    self.viewportH = viewportH
    self._lastTotal = nil
    W.reanchor(self.hit, parent, x, y)
    self.hit:SetExtent(HIT_W, viewportH)
    self.trackBg:SetExtent(VIS_W, viewportH)
end

function Methods:applyFromMouse(maxOffset, currentOffset, onOffsetChanged)
    if self.hit == nil or maxOffset <= 0 then return end
    if not (api.Input and api.Input.GetMousePos and self.hit.GetEffectiveOffset) then return end
    local _, my = api.Input:GetMousePos()
    local _, wy = self.hit:GetEffectiveOffset()
    local _, eh
    if self.hit.GetEffectiveExtent then _, eh = self.hit:GetEffectiveExtent() end
    if type(eh) ~= "number" or eh <= 0 then eh = self.viewportH * W.uiScale() end
    my, wy = tonumber(my), tonumber(wy)
    if not my or not wy or eh <= 0 then return end
    local nextOffset = W.clamp(math.floor(W.clamp((my - wy) / eh, 0, 1) * maxOffset + 0.5), 0, maxOffset)
    if nextOffset ~= currentOffset and onOffsetChanged then
        onOffsetChanged(nextOffset)
    end
end

function Methods:update(totalLines, visibleCount, offset, maxOffset)
    if self._lastTotal == totalLines and self._lastVis == visibleCount
        and self._lastOff == offset and self._lastMax == maxOffset then
        return
    end
    self._lastTotal, self._lastVis, self._lastOff, self._lastMax = totalLines, visibleCount, offset, maxOffset
    if maxOffset > 0 and totalLines > 0 then
        if not self._shown then self.hit:Show(true); self._shown = true end
        local thumbH = W.clamp(math.floor(W.clamp(visibleCount / totalLines, 0.10, 0.92) * self.viewportH + 0.5), 20, self.viewportH - 4)
        local thumbY = math.floor((offset / maxOffset) * (self.viewportH - thumbH) + 0.5)
        if self._thumbH ~= thumbH then
            self._thumbH = thumbH
            self.thumb:SetExtent(VIS_W, thumbH)
        end
        if self._thumbY ~= thumbY then
            self._thumbY = thumbY
            W.reanchor(self.thumb, self.hit, 3, thumbY)
        end
    elseif self._shown ~= false then
        self.hit:Show(false)
        self._shown = false
    end
end

function Methods:onUpdate(isVisible, onDragTick)
    if not self.dragging then return end
    if not isVisible then
        self.dragging = false
    elseif onDragTick then
        onDragTick()
    end
end

function Methods:stopDrag()
    self.dragging = false
    W.setDrawableColor(self.thumb, self.hover and THUMB_HOVER or THUMB_COLOR)
end

function scrollbar.create(parent, id, x, y, viewportH, callbacks)
    local cb = callbacks or {}
    local self = W.bindMethods({ viewportH = viewportH, dragging = false, hover = false }, Methods)

    local hit = W.createHitButton(parent, id, x, y, HIT_W, viewportH)
    self.trackBg = W.createRect(hit, 3, 0, VIS_W, viewportH, TRACK_COLOR)
    self.thumb   = W.createRect(hit, 3, 0, VIS_W, 30, THUMB_COLOR, "artwork")
    self.hit = hit

    hit:SetHandler("OnEnter", function() self.hover = true; W.setDrawableColor(self.thumb, THUMB_HOVER) end)
    hit:SetHandler("OnLeave", function() self.hover = false; if not self.dragging then W.setDrawableColor(self.thumb, THUMB_COLOR) end end)
    hit:SetHandler("OnClick", function() if cb.onScrub then cb.onScrub() end end)
    hit:SetHandler("OnWheelUp", function() if cb.onWheel then cb.onWheel(-3) end end)
    hit:SetHandler("OnWheelDown", function() if cb.onWheel then cb.onWheel(3) end end)
    W.enableDrag(hit, function()
        self.dragging = true
        W.setDrawableColor(self.thumb, THUMB_HOVER)
        if cb.onScrub then cb.onScrub() end
        api.Cursor:ClearCursor()
    end, function()
        api.Cursor:ClearCursor()
        self:stopDrag()
    end)
    hit:Show(false)
    return self
end

scrollbar.HIT_W = HIT_W

return scrollbar
