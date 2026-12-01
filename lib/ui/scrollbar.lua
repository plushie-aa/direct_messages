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
    W.reanchor(self.hit, parent, x, y)
    self.hit:SetExtent(HIT_W, viewportH)
    self.trackBg:SetExtent(VIS_W, viewportH)
end

function Methods:applyFromMouse(maxOffset, currentOffset, onOffsetChanged)
    if self.hit == nil or maxOffset <= 0 then return end
    pcall(function()
        local _, my = api.Input:GetMousePos()
        local _, wy = self.hit:GetEffectiveOffset()
        local _, eh
        pcall(function() _, eh = self.hit:GetEffectiveExtent() end)
        if type(eh) ~= "number" or eh <= 0 then eh = self.viewportH * W.uiScale() end
        if not tonumber(my) or not tonumber(wy) or eh <= 0 then return end
        local nextOffset = W.clamp(math.floor(W.clamp((tonumber(my) - tonumber(wy)) / eh, 0, 1) * maxOffset + 0.5), 0, maxOffset)
        if nextOffset ~= currentOffset and onOffsetChanged then
            onOffsetChanged(nextOffset)
        end
    end)
end

function Methods:update(totalLines, visibleCount, offset, maxOffset)
    if maxOffset > 0 and totalLines > 0 then
        self.hit:Show(true)
        local thumbH = W.clamp(math.floor(W.clamp(visibleCount / totalLines, 0.10, 0.92) * self.viewportH + 0.5), 20, self.viewportH - 4)
        local thumbY = math.floor((offset / maxOffset) * (self.viewportH - thumbH) + 0.5)
        self.thumb:SetExtent(VIS_W, thumbH)
        W.reanchor(self.thumb, self.hit, 3, thumbY)
    else
        self.hit:Show(false)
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
