-- Pure Lua conversation state model for Direct Messages (no game API, no setmetatable).

local fmt = require("direct_messages/lib/core/chat_format")

local store = {}

local DEFAULT_MAX_MESSAGES = 100
local DEFAULT_MAX_TABS = 50

local trim = fmt.trim
local normalizeKey = fmt.normalizeKey

local function clampRgb(rgb)
    if type(rgb) ~= "table" or not (tonumber(rgb.r) and tonumber(rgb.g) and tonumber(rgb.b)) then
        return nil
    end
    return {
        r = math.max(0, math.min(255, math.floor(tonumber(rgb.r)))),
        g = math.max(0, math.min(255, math.floor(tonumber(rgb.g)))),
        b = math.max(0, math.min(255, math.floor(tonumber(rgb.b)))),
    }
end

local function bumpVersion(tab)
    if tab ~= nil then tab.version = (tab.version or 0) + 1 end
end

local function trimMessages(tab, maxMessages)
    local total = #tab.messages
    if total <= maxMessages then return end
    local drop = total - maxMessages
    if drop == 1 then
        table.remove(tab.messages, 1)
    else
        local kept = {}
        for i = drop + 1, total do kept[i - drop] = tab.messages[i] end
        tab.messages = kept
    end
    if tab.newMarkerIndex ~= nil then
        tab.newMarkerIndex = tab.newMarkerIndex - drop
        if tab.newMarkerIndex < 1 then tab.newMarkerIndex = nil end
    end
    bumpVersion(tab)
end

local function moveToFront(order, key)
    for i, existing in ipairs(order) do
        if existing == key then table.remove(order, i); break end
    end
    table.insert(order, 1, key)
end

local function removeFromOrder(order, key)
    for i, existing in ipairs(order) do
        if existing == key then table.remove(order, i); return i end
    end
    return nil
end

local function evictOldestTab(self, protectKey)
    for i = #self.order, 1, -1 do
        local k = self.order[i]
        local t = self.tabs[k]
        if k ~= protectKey and (t == nil or not t.pinned) then
            table.remove(self.order, i)
            self.tabs[k] = nil
            if self.activeKey == k then self.activeKey = self.order[1] end
            return
        end
    end
    local oldestKey = table.remove(self.order)
    if oldestKey ~= nil and oldestKey ~= protectKey then
        self.tabs[oldestKey] = nil
        if self.activeKey == oldestKey then self.activeKey = self.order[1] end
    end
end

local function restoreTab(self, rawTab)
    if type(rawTab) ~= "table" then return end
    local displayName = trim(rawTab.name)
    local key = normalizeKey(displayName)
    if key == "" or self.tabs[key] ~= nil or #self.order >= self.maxTabs then return end

    local msgs = {}
    if type(rawTab.messages) == "table" then
        local startIdx = math.max(1, #rawTab.messages - self.maxMessages + 1)
        for i = startIdx, #rawTab.messages do
            local m = rawTab.messages[i]
            if type(m) == "table" and type(m.text) == "string" and m.text ~= "" then
                local dir = m.direction == "out" and "out" or "in"
                local senderName = (type(m.sender) == "string" and m.sender ~= "") and m.sender or displayName
                table.insert(msgs, {
                    sender = dir == "out" and "You" or senderName,
                    text = m.text, direction = dir,
                    time = type(m.time) == "string" and m.time or "",
                    date = type(m.date) == "string" and m.date or nil,
                    translation = (type(m.translation) == "string" and m.translation ~= "") and m.translation or nil,
                })
            end
        end
    end

    local av = fmt.isValidAvatar(rawTab.avatar) and rawTab.avatar or nil
    local rawUnread = math.floor(tonumber(rawTab.unread) or 0)
    local unread = math.max(0, math.min(#msgs, rawUnread))
    self.seq = self.seq + 1
    self.tabs[key] = {
        key = key, name = displayName, messages = msgs,
        unread = unread,
        pinned = rawTab.pinned == true, muted = rawTab.muted == true,
        color = clampRgb(rawTab.color), avatar = av,
        newMarkerIndex = nil, lastSeq = self.seq, version = 1,
    }
    table.insert(self.order, key)
end

local Methods = {}

function Methods:getTab(peerName)
    local key = normalizeKey(peerName)
    return key ~= "" and self.tabs[key] or nil
end

function Methods:getActiveTab()
    return self.activeKey ~= nil and self.tabs[self.activeKey] or nil
end

function Methods:getOrderedTabs()
    local list = {}
    for _, key in ipairs(self.order) do
        local tab = self.tabs[key]
        if tab ~= nil then table.insert(list, tab) end
    end
    return list
end

function Methods:getTotalUnread()
    local total = 0
    for _, key in ipairs(self.order) do
        local tab = self.tabs[key]
        if tab ~= nil and not tab.muted and tab.unread > 0 then total = total + tab.unread end
    end
    return total
end

function Methods:selectTab(peerNameOrKey)
    local key = normalizeKey(peerNameOrKey)
    local tab = self.tabs[key]
    if tab == nil then return nil end

    if self.activeKey ~= nil and self.activeKey ~= key then
        local prev = self.tabs[self.activeKey]
        if prev ~= nil and prev.newMarkerIndex ~= nil then
            prev.newMarkerIndex = nil
            bumpVersion(prev)
        end
    end
    self.activeKey = key
    local nextMarker = ((tab.unread or 0) > 0 and #(tab.messages or {}) > 0)
        and math.max(1, #tab.messages - tab.unread + 1) or nil
    if tab.newMarkerIndex ~= nextMarker then
        tab.newMarkerIndex = nextMarker
        bumpVersion(tab)
    end
    tab.unread = 0
    return tab
end

function Methods:markTabRead(peerNameOrKey)
    local tab = self.tabs[normalizeKey(peerNameOrKey)]
    if tab == nil then return false end
    if tab.newMarkerIndex ~= nil then bumpVersion(tab) end
    tab.unread = 0; tab.newMarkerIndex = nil
    return true
end

function Methods:markTabUnread(peerNameOrKey)
    local key = normalizeKey(peerNameOrKey)
    local tab = self.tabs[key]
    if tab == nil then return false end
    tab.unread = math.max(1, tab.unread or 0)
    if type(tab.messages) == "table" and #tab.messages > 0 then
        if tab.newMarkerIndex ~= #tab.messages then
            tab.newMarkerIndex = #tab.messages
            bumpVersion(tab)
        end
    end
    if self.activeKey == key then self.activeKey = nil end
    return true
end

function Methods:markActiveRead()
    local tab = self:getActiveTab()
    if tab == nil then return false end
    local changed = false
    if (tab.unread or 0) > 0 then
        changed = true
        if #(tab.messages or {}) > 0 then
            local nextMarker = math.max(1, #tab.messages - tab.unread + 1)
            if tab.newMarkerIndex ~= nextMarker then
                tab.newMarkerIndex = nextMarker
                bumpVersion(tab)
            end
        end
        tab.unread = 0
    end
    return changed
end

function Methods:markAllRead()
    local changed = false
    for _, key in ipairs(self.order) do
        local tab = self.tabs[key]
        if tab ~= nil then
            if (tab.unread or 0) > 0 then tab.unread = 0; changed = true end
            if tab.newMarkerIndex ~= nil then
                tab.newMarkerIndex = nil
                bumpVersion(tab)
                changed = true
            end
        end
    end
    return changed
end

function Methods:togglePin(peerNameOrKey)
    local tab = self.tabs[normalizeKey(peerNameOrKey)]
    if tab == nil then return nil end
    tab.pinned = not tab.pinned
    return tab.pinned
end

function Methods:toggleMute(peerNameOrKey)
    local tab = self.tabs[normalizeKey(peerNameOrKey)]
    if tab == nil then return nil end
    tab.muted = not tab.muted
    return tab.muted
end

function Methods:closeReadTabs()
    local closed = 0
    for i = #self.order, 1, -1 do
        local key = self.order[i]
        local tab = self.tabs[key]
        if tab ~= nil and not tab.pinned and (tab.unread or 0) == 0 then
            table.remove(self.order, i); self.tabs[key] = nil; closed = closed + 1
            if self.activeKey == key then self.activeKey = nil end
        end
    end
    if self.activeKey == nil and #self.order > 0 then self.activeKey = self.order[1] end
    return closed
end

function Methods:clearAll()
    self.order, self.tabs, self.activeKey = {}, {}, nil
end

function Methods:setLimits(maxMessages, maxTabs)
    local nMsg = tonumber(maxMessages)
    if nMsg ~= nil and nMsg >= 1 then
        self.maxMessages = math.floor(nMsg)
        for _, key in ipairs(self.order) do
            if self.tabs[key] ~= nil then trimMessages(self.tabs[key], self.maxMessages) end
        end
    end
    local nTab = tonumber(maxTabs)
    if nTab ~= nil and nTab >= 1 then
        self.maxTabs = math.floor(nTab)
        while #self.order > self.maxTabs do evictOldestTab(self, nil) end
    end
end

function Methods:addMessage(peerName, text, options)
    local displayName, msgText = trim(peerName), trim(text)
    local key = normalizeKey(displayName)
    if key == "" or msgText == "" then return nil, false end

    local opts = type(options) == "table" and options or {}
    local dir = opts.direction == "out" and "out" or "in"
    local tab, isNewTab = self.tabs[key], false
    if tab == nil then
        isNewTab = true
        tab = { key = key, name = displayName, messages = {}, unread = 0, pinned = false, muted = false, newMarkerIndex = nil, lastSeq = 0, version = 0 }
        self.tabs[key] = tab
    else
        tab.name = displayName
    end

    self.seq = self.seq + 1
    tab.lastSeq = self.seq
    table.insert(tab.messages, {
        sender = dir == "out" and "You" or displayName, text = msgText, direction = dir,
        time = type(opts.time) == "string" and opts.time or "",
        date = type(opts.date) == "string" and opts.date or nil,
        translation = (type(opts.translation) == "string" and opts.translation ~= "") and opts.translation or nil,
    })
    bumpVersion(tab)
    trimMessages(tab, self.maxMessages)
    moveToFront(self.order, key)
    while #self.order > self.maxTabs do evictOldestTab(self, key) end
    if self.activeKey == nil then self.activeKey = key end

    if dir == "in" then
        tab.unread = (opts.isViewing == true and self.activeKey == key) and 0 or ((tab.unread or 0) + 1)
    else
        tab.newMarkerIndex = nil
    end
    return tab, isNewTab
end

function Methods:attachTranslation(peerName, translatedText)
    local key = normalizeKey(peerName)
    local clean = trim(translatedText)
    if key == "" or clean == "" then return false, nil end
    local tab = self.tabs[key]
    if tab == nil or type(tab.messages) ~= "table" or #tab.messages == 0 then
        return false, nil
    end

    local cleanLower = clean:lower()
    local startIdx = math.max(1, #tab.messages - 5)
    for i = #tab.messages, startIdx, -1 do
        local m = tab.messages[i]
        if type(m) == "table" and m.direction == "in" and m.translation == nil then
            local origPlain = m.text or ""
            if string.find(origPlain, "|", 1, true) ~= nil then
                origPlain = origPlain:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            end
            if trim(origPlain):lower() == cleanLower then
                return false, nil
            end
            m.translation = clean
            m._wrapKey = nil
            m._wrapRows = nil
            bumpVersion(tab)
            return true, tab
        end
    end
    return false, nil
end

function Methods:setTabColor(peerNameOrKey, rgb)
    local tab = self.tabs[normalizeKey(peerNameOrKey)]
    if tab == nil then return false end
    tab.color = clampRgb(rgb)
    return true
end

function Methods:setTabAvatar(peerNameOrKey, avatarVal)
    local tab = self.tabs[normalizeKey(peerNameOrKey)]
    if tab == nil then return false end
    tab.avatar = fmt.isValidAvatar(avatarVal) and avatarVal or nil
    return true
end

function Methods:clearTab(peerNameOrKey)
    local tab = self.tabs[normalizeKey(peerNameOrKey)]
    if tab == nil then return false end
    tab.messages, tab.unread, tab.newMarkerIndex = {}, 0, nil
    bumpVersion(tab)
    return true
end

function Methods:closeTab(peerNameOrKey)
    local key = normalizeKey(peerNameOrKey)
    if self.tabs[key] == nil then return false end
    local removedIdx = removeFromOrder(self.order, key)
    self.tabs[key] = nil
    if self.activeKey == key then
        if #self.order == 0 then
            self.activeKey = nil
        else
            local nextIdx = math.min(removedIdx or 1, #self.order)
            self.activeKey = self.order[nextIdx]
            if self.activeKey ~= nil and self.tabs[self.activeKey] ~= nil then self.tabs[self.activeKey].unread = 0 end
        end
    end
    return true
end

function Methods:serialize()
    local out = { activeKey = self.activeKey, tabs = {} }
    for _, key in ipairs(self.order) do
        local tab = self.tabs[key]
        if tab ~= nil then
            local msgs = {}
            for _, m in ipairs(tab.messages) do
                table.insert(msgs, { sender = m.sender, text = m.text, direction = m.direction, time = m.time, date = m.date, translation = m.translation })
            end
            local entry = { name = tab.name, unread = tab.unread or 0, pinned = tab.pinned == true, muted = tab.muted == true, messages = msgs }
            if type(tab.color) == "table" then entry.color = { r = tab.color.r, g = tab.color.g, b = tab.color.b } end
            if type(tab.avatar) == "string" and tab.avatar ~= "" then entry.avatar = tab.avatar end
            table.insert(out.tabs, entry)
        end
    end
    return out
end

function store.merge(saved, liveStore, options)
    local merged = store.new(saved, options)
    if liveStore == nil then return merged end
    local liveTabs = liveStore:getOrderedTabs()
    for i = #liveTabs, 1, -1 do
        local lt = liveTabs[i]
        local hadTab = (merged.tabs[lt.key] ~= nil)
        for _, m in ipairs(lt.messages or {}) do
            merged:addMessage(lt.name, m.text, {
                direction = m.direction, time = m.time, date = m.date,
                translation = m.translation,
                isViewing = false,
            })
        end
        local mt = merged.tabs[lt.key]
        if mt ~= nil then
            if lt.pinned then mt.pinned = true end
            if lt.muted then mt.muted = true end
            if lt.color ~= nil then mt.color = clampRgb(lt.color) end
            if lt.avatar ~= nil then mt.avatar = fmt.isValidAvatar(lt.avatar) and lt.avatar or mt.avatar end
            if not hadTab then mt.unread = lt.unread or 0 end
        end
    end
    if liveStore.activeKey ~= nil and merged.tabs[liveStore.activeKey] ~= nil then
        merged.activeKey = liveStore.activeKey
    end
    return merged
end

function store.new(saved, options)
    local opts = type(options) == "table" and options or {}
    local self = {
        order = {}, tabs = {}, activeKey = nil, seq = 0,
        maxMessages = tonumber(opts.maxMessages) or DEFAULT_MAX_MESSAGES,
        maxTabs = tonumber(opts.maxTabs) or DEFAULT_MAX_TABS,
    }
    for name, fn in pairs(Methods) do self[name] = fn end

    if type(saved) == "table" and type(saved.tabs) == "table" then
        for _, rawTab in ipairs(saved.tabs) do restoreTab(self, rawTab) end
        local savedActive = normalizeKey(saved.activeKey)
        self.activeKey = (savedActive ~= "" and self.tabs[savedActive] ~= nil) and savedActive or self.order[1]
    end
    return self
end

for k, v in pairs(fmt) do store[k] = v end

return store
