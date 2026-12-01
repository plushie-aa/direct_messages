-- Theme presets, alert sounds, and unified color/palette resolvers (pure Lua).

local themes = {}

local BORDER_SUBTLE   = { 0.16, 0.17, 0.21, 0.90 }
local BORDER_LIGHT    = { 0.72, 0.74, 0.78, 0.92 }
local TEXT_WHITE      = { 1.00, 1.00, 1.00, 1.00 }
local TEXT_DARK       = { 0.14, 0.15, 0.18, 1.00 }
local TEXT_BODY_DARK  = { 0.90, 0.91, 0.94, 1.00 }
local TEXT_BODY_LIGHT = { 0.15, 0.16, 0.19, 1.00 }
local TEXT_MUTED_DARK = { 0.56, 0.59, 0.65, 1.00 }
local TEXT_MUTED_LGHT = { 0.40, 0.42, 0.47, 1.00 }
local TEXT_TAB_DARK   = { 0.76, 0.78, 0.83, 1.00 }
local TEXT_TAB_LIGHT  = { 0.22, 0.24, 0.28, 1.00 }
local TEXT_DIM_DARK   = { 0.38, 0.40, 0.45, 1.00 }
local TEXT_DIM_LIGHT  = { 0.54, 0.56, 0.60, 1.00 }
local ROW_HOVER_DARK  = { 0.14, 0.15, 0.19, 0.92 }
local ROW_HOVER_LIGHT = { 0.00, 0.00, 0.00, 0.08 }

local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

local function rgbToUnit(rgb, fallback, alpha)
    local src = type(rgb) == "table" and rgb or fallback
    return {
        clamp(tonumber(src.r) or 0, 0, 255) / 255,
        clamp(tonumber(src.g) or 0, 0, 255) / 255,
        clamp(tonumber(src.b) or 0, 0, 255) / 255,
        alpha or 1,
    }
end

local function shade(c, factor, alpha)
    return { clamp(c[1] * factor, 0, 1), clamp(c[2] * factor, 0, 1), clamp(c[3] * factor, 0, 1), alpha or c[4] or 1 }
end

local function shift(c, delta, alpha)
    return { clamp(c[1] + delta, 0, 1), clamp(c[2] + delta, 0, 1), clamp(c[3] + delta, 0, 1), alpha or c[4] or 1 }
end

themes.THEME_ORDER = {
    { key = "discord_dark",  label = "Discord Dark",  row = 1, col = 1, cols = 2 },
    { key = "discord_light", label = "Discord Light", row = 1, col = 2, cols = 2 },
    { key = "default",       label = "Default",       row = 2, col = 1, cols = 3 },
    { key = "amoled",        label = "AMOLED",        row = 2, col = 2, cols = 3 },
    { key = "aa_chat",       label = "AA Chat",       row = 2, col = 3, cols = 3 },
}

themes.PRESETS = {
    default = {
        windowBg  = { r = 15,  g = 15,  b = 17  }, sidebarBg = { r = 19,  g = 20,  b = 23  },
        chatBg    = { r = 27,  g = 28,  b = 33  }, selected  = { r = 235, g = 110, b = 185 },
        unread    = { r = 225, g = 65,  b = 80  }, incoming  = { r = 230, g = 148, b = 250 },
        outgoing  = { r = 122, g = 199, b = 255 }, accent    = { r = 230, g = 148, b = 250 },
    },
    discord_dark = {
        windowBg  = { r = 30,  g = 31,  b = 34  }, sidebarBg = { r = 43,  g = 45,  b = 49  },
        chatBg    = { r = 49,  g = 51,  b = 56  }, selected  = { r = 88,  g = 101, b = 242 },
        unread    = { r = 242, g = 63,  b = 67  }, incoming  = { r = 235, g = 145, b = 255 },
        outgoing  = { r = 114, g = 195, b = 255 }, accent    = { r = 88,  g = 101, b = 242 },
    },
    discord_light = {
        windowBg  = { r = 227, g = 229, b = 232 }, sidebarBg = { r = 242, g = 243, b = 245 },
        chatBg    = { r = 255, g = 255, b = 255 }, selected  = { r = 235, g = 110, b = 185 },
        unread    = { r = 218, g = 55,  b = 60  }, incoming  = { r = 148, g = 38,  b = 168 },
        outgoing  = { r = 28,  g = 104, b = 196 }, accent    = { r = 88,  g = 101, b = 242 },
    },
    amoled = {
        windowBg  = { r = 0,   g = 0,   b = 0   }, sidebarBg = { r = 0,   g = 0,   b = 0   },
        chatBg    = { r = 0,   g = 0,   b = 0   }, selected  = { r = 235, g = 110, b = 185 },
        unread    = { r = 235, g = 60,  b = 75  }, incoming  = { r = 235, g = 155, b = 255 },
        outgoing  = { r = 125, g = 205, b = 255 }, accent    = { r = 230, g = 148, b = 250 },
    },
    aa_chat = {
        windowBg  = { r = 0,   g = 0,   b = 0   }, sidebarBg = { r = 10,  g = 10,  b = 11  },
        chatBg    = { r = 0,   g = 0,   b = 0   }, selected  = { r = 224, g = 102, b = 255 },
        unread    = { r = 255, g = 92,  b = 92  }, incoming  = { r = 255, g = 153, b = 238 },
        outgoing  = { r = 216, g = 102, b = 242 }, accent    = { r = 230, g = 194, b = 96  },
    },
}

-- Window-open sound keys (played via hidden 1x1 sound slots).
themes.SOUNDS = {
    { key = "dialog_common",        label = "Dialog Alert",   keys = { "dialog_common" } },
    { key = "battlefield_entrance", label = "Queue Pop",      keys = { "battlefield_entrance" } },
    { key = "achievement",          label = "Achievement",    keys = { "achievement" } },
    { key = "web_note",             label = "Note Pop",       keys = { "web_note" } },
    { key = "loot",                 label = "Loot Ping",      keys = { "loot" } },
    { key = "store",                label = "Shop Chime",     keys = { "store" } },
    { key = "expedition",           label = "Guild Alert",    keys = { "expedition" } },
    { key = "mail",                 label = "Mail Window",    keys = { "mail" } },
    { key = "alert",                label = "Ranking + Book", keys = { "ranking", "skill_book" } },
}

local SOUND_BY_KEY = {}
local NEXT_SOUND_KEY = {}
for i, s in ipairs(themes.SOUNDS) do
    SOUND_BY_KEY[s.key] = s
    NEXT_SOUND_KEY[s.key] = themes.SOUNDS[(i % #themes.SOUNDS) + 1].key
end

function themes.copyPreset(presetKey)
    local src = themes.PRESETS[presetKey] or themes.PRESETS.default
    local out = {}
    for k, c in pairs(src) do out[k] = { r = c.r, g = c.g, b = c.b } end
    return out
end

function themes.getSoundKeys(soundKey)
    local s = SOUND_BY_KEY[soundKey]
    return s ~= nil and s.keys or themes.SOUNDS[1].keys
end

function themes.getSoundLabel(soundKey)
    local s = SOUND_BY_KEY[soundKey]
    return s ~= nil and s.label or themes.SOUNDS[1].label
end

function themes.nextSoundKey(currentKey)
    return NEXT_SOUND_KEY[currentKey] or themes.SOUNDS[1].key
end

-- Perceived relative luminance (0..1) from a 0..1 RGB table.
function themes.isLight(c)
    if type(c) ~= "table" then return false end
    return (0.299 * (c[1] or 0) + 0.587 * (c[2] or 0) + 0.114 * (c[3] or 0)) > 0.55
end

local function pickColor(settings, key)
    local def = themes.PRESETS.default[key]
    local src = type(settings) == "table" and type(settings.colors) == "table" and settings.colors[key] or nil
    return rgbToUnit(type(src) == "table" and src or def, def, 1)
end

-- Resolves all main window, sidebar, chat, launcher, and notification surface colors.
function themes.resolveColors(settings)
    local winC, sideC, chatC = pickColor(settings, "windowBg"), pickColor(settings, "sidebarBg"), pickColor(settings, "chatBg")
    local selC, unreadC, accentC = pickColor(settings, "selected"), pickColor(settings, "unread"), pickColor(settings, "accent")
    local chatIsLight, sideIsLight = themes.isLight(chatC), themes.isLight(sideC)
    return {
        windowBg = winC, sidebarBg = sideC,
        sidebarFoot = shade(sideC, sideIsLight and 0.92 or 0.72, 1),
        chatBg = chatC,
        chatHdr = shade(chatC, chatIsLight and 0.93 or 0.80, 1),
        chatFoot = shade(chatC, chatIsLight and 0.94 or 0.76, 1),
        launcherBg = shade(winC, themes.isLight(winC) and 0.95 or 1.25, 1),
        selected = selC, selectedFill = { selC[1], selC[2], selC[3], sideIsLight and 0.24 or 0.28 },
        unread = unreadC, unreadFill = { unreadC[1], unreadC[2], unreadC[3], sideIsLight and 0.22 or 0.26 },
        accent = accentC, incoming = pickColor(settings, "incoming"), outgoing = pickColor(settings, "outgoing"),
        bodyText = chatIsLight and TEXT_BODY_LIGHT or TEXT_BODY_DARK,
        mutedChat = chatIsLight and TEXT_MUTED_LGHT or TEXT_MUTED_DARK,
        tabIdle = sideIsLight and TEXT_TAB_LIGHT or TEXT_TAB_DARK,
        tabActive = sideIsLight and TEXT_BODY_LIGHT or TEXT_WHITE,
        dimSide = sideIsLight and TEXT_DIM_LIGHT or TEXT_DIM_DARK,
        hover = sideIsLight and ROW_HOVER_LIGHT or ROW_HOVER_DARK,
        divider = chatIsLight and BORDER_LIGHT or BORDER_SUBTLE,
        sideDivider = sideIsLight and BORDER_LIGHT or BORDER_SUBTLE,
        chatIsLight = chatIsLight, sideIsLight = sideIsLight,
    }
end

-- Computes the popup palette shared by Settings, Color Picker, Avatar Picker, and DM action buttons.
function themes.computePopupPalette(settings, resolved)
    local alpha = clamp(tonumber(settings and settings.opacity) or 95, 20, 100) / 100
    local borderAlpha = clamp(alpha + 0.15, 0.28, 1.0)
    local rc = type(resolved) == "table" and resolved or nil
    local winC = (rc and rc.windowBg) or pickColor(settings, "windowBg")
    local sideC = (rc and rc.sidebarBg) or pickColor(settings, "sidebarBg")
    local chatC = (rc and rc.chatBg) or pickColor(settings, "chatBg")
    local selC = (rc and rc.selected) or pickColor(settings, "selected")
    local accentC = (rc and rc.accent) or pickColor(settings, "accent")

    local isLight = (rc and rc.sideIsLight) or themes.isLight(sideC) or themes.isLight(winC)
    local isPureBlack = (winC[1] < 0.01 and winC[2] < 0.01 and winC[3] < 0.01 and sideC[1] < 0.01 and sideC[2] < 0.01 and sideC[3] < 0.01)

    local bodyC = isPureBlack and { 0, 0, 0, 1 } or sideC
    local headerC = isPureBlack and { 0, 0, 0, 1 } or (isLight and shade(winC, 0.95, 1) or shade(sideC, 0.78, 1))
    local btnC, btnHoverC, trackC, btnBorderC
    if isLight then
        btnC, btnHoverC, trackC, btnBorderC = shade(winC, 0.94, 0.96), shade(winC, 0.86, 0.98), shade(winC, 0.88, 0.96), { 0.62, 0.64, 0.68, 0.92 }
    elseif isPureBlack then
        btnC, btnHoverC, trackC, btnBorderC = { 0.07, 0.07, 0.08, 0.96 }, { 0.15, 0.15, 0.18, 0.98 }, { 0.05, 0.05, 0.06, 0.96 }, { 0.20, 0.21, 0.25, 0.92 }
    else
        btnC, btnHoverC, trackC, btnBorderC = shift(chatC, 0.04, 0.95), shift(chatC, 0.10, 0.98), shade(winC, 0.75, 0.96), { 0.00, 0.00, 0.00, 0.92 }
    end

    local lift = isLight and 0.15 or 0.05
    local activeBtnC = { clamp(selC[1] * 0.55 + lift, 0, 1), clamp(selC[2] * 0.55 + lift, 0, 1), clamp(selC[3] * 0.55 + lift, 0, 1), 0.96 }
    local activeIsLight = themes.isLight(activeBtnC)

    return {
        body = bodyC, header = headerC,
        headerText = (isLight and themes.isLight(accentC)) and shade(accentC, 0.58, 1) or accentC,
        mutedText = isLight and TEXT_MUTED_LGHT or TEXT_MUTED_DARK,
        track = trackC, btn = btnC, btnHover = btnHoverC, btnBorder = btnBorderC,
        btnText = isLight and TEXT_DARK or TEXT_WHITE, btnShadow = not isLight,
        activeBtn = activeBtnC, activeBtnText = activeIsLight and TEXT_DARK or TEXT_WHITE,
        activeShadow = not activeIsLight, isLight = isLight, accent = accentC,
        divColor = isLight and BORDER_LIGHT or BORDER_SUBTLE,
    }, alpha, borderAlpha
end

return themes
