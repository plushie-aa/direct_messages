-- Whisper alert sound player using hidden 1x1 ArcheAge window sound slots.

local api = require("api")
local themes = require("direct_messages/lib/core/themes")

local sound = {}
local slots = {}

local function getOrCreateSlot(idx)
    local slot = slots[idx]
    if slot ~= nil then return slot end
    slot = api.Interface:CreateEmptyWindow("directMessagesSoundSlot" .. tostring(idx))
    if slot ~= nil then
        slot:AddAnchor("TOPLEFT", "UIParent", 0, 0)
        slot:SetExtent(1, 1)
        if slot.SetCloseOnEscape then slot:SetCloseOnEscape(false) end
        slot:Show(false)
        slots[idx] = slot
    end
    return slot
end

function sound.play(soundKey)
    local keys = themes.getSoundKeys(soundKey or "alert")
    if type(keys) ~= "table" then return end
    for idx, key in ipairs(keys) do
        if type(key) == "string" and key ~= "" then
            local slot = getOrCreateSlot(idx)
            if slot ~= nil and slot.SetSounds ~= nil then
                pcall(function()
                    slot:SetSounds("")
                    if slot:IsVisible() then slot:Show(false) end
                    slot:SetSounds(key)
                    slot:Show(true)
                end)
            end
        end
    end
end

function sound.free()
    for idx, slot in pairs(slots) do
        pcall(function()
            if slot.SetSounds then slot:SetSounds("") end
            slot:Show(false)
            api.Interface:Free(slot)
        end)
        slots[idx] = nil
    end
end

return sound
