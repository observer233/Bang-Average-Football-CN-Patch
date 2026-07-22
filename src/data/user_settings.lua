local versionedJson = require("versioned_json")
local config = require("config")

local RESOLUTION_WIDTHS = {
    640,
    1280,
    1920,
    2560,
    3840,
}

local allResolutionSizes = {}
for _, resolutionWidth in ipairs(RESOLUTION_WIDTHS) do
    -- 16:9, 16:10 ratios
    for _, heightRatio in ipairs({ 9, 10 }) do
        table.insert(allResolutionSizes, {
            WIDTH = resolutionWidth,
            HEIGHT = resolutionWidth * heightRatio / 16,
        })
    end
end

local RESOLUTIONS = {
    WINDOW = {
        -- Using functions for these fields is an unfortunate way to fix a circular
        -- import between this file and i18n.lua.
        FORMATTED = (function ()
            return i18n("Use Window Size")
        end),
    },
    -- Debug Only; doesn't appear in allResolutionSizes.
    VERTICAL = {
        SIZE = {
            WIDTH = 1080,
            HEIGHT = 1920,
        },
        FORMATTED = "VERTICAL",
    },
}
local RESOLUTION_KEYS_ORDERED = { "WINDOW" }

for _, resolutionSize in ipairs(allResolutionSizes) do
    local resolutionKey = resolutionSize.WIDTH.."x"..resolutionSize.HEIGHT
    RESOLUTIONS[resolutionKey] = {
        SIZE = resolutionSize,
        FORMATTED = (function ()
            return resolutionSize.WIDTH.." x "..resolutionSize.HEIGHT
        end),
    }
    table.insert(RESOLUTION_KEYS_ORDERED, resolutionKey)
end

local FRAME_CANVAS_QUALITY_OPTIONS = {
    LOW = "LOW",
    HIGH = "HIGH",
}

local FULLSCREEN_OPTIONS = {
    OFF = "OFF",
    DESKTOP = "DESKTOP",
    EXCLUSIVE = "EXCLUSIVE",
}

local UNRESETTABLE_SETTINGS = {
    -- Resetting locale/switching locales mid-game (without resetting) causes a
    -- mixture of languages to be visible since not all i18n strings will reload.
    "locale",
    "shouldReselectLocale",
}

-- Deliberately not included in user_data/ so it isn't backed up by cloud saving.
-- Settings could be machine specific e.g. resolution, or not cross-OS compatible.
local USER_SETTINGS_FILENAME = "user_settings.json"

local USER_SETTING_CONFIGS = {
    volumes = {
        getDefault = (function ()
            return table.deepCopy({
                -- Use integers to avoid dodgy float precision bollocks.
                music = 75,
                ambience = 75,
                sfxUi = 75,
                sfxInGame = 75,
            })
        end),
    },
    fullscreen = {
        getDefault = (function ()
            if love.system.isProbablySteamDeck() then
                love.log("Steam Deck detected; setting 'fullscreen' to DESKTOP.")
                return FULLSCREEN_OPTIONS.DESKTOP
            end

            return FULLSCREEN_OPTIONS.OFF
        end),
        osEligibility = {
            disallow = { "os x", "android", "ios" },
        },
        onChange = (function (value)
            if value == FULLSCREEN_OPTIONS.OFF then
                love.window.setFullscreen(false)
                return
            end
            if value == FULLSCREEN_OPTIONS.DESKTOP then
                love.window.setFullscreen(true, "desktop")
                return
            end
            love.window.setFullscreen(true, "exclusive")
        end),
    },
    resolution = {
        getDefault = (function ()
            return "WINDOW"
        end),
        osEligibility = {
            disallow = { "android", "ios" },
        },
    },
    particleTrails = {
        getDefault = (function ()
            return true
        end),
    },
    bakedOffFieldVisualEntities = {
        getDefault = (function ()
            return tablex.find({ "android", "ios" }, love.system.getOS():lower())
        end),
    },
    frameCanvasQuality = {
        getDefault = (function ()
            if tablex.find({ "android", "ios" }, love.system.getOS():lower()) then
                return FRAME_CANVAS_QUALITY_OPTIONS.LOW
            end

            if love.system.isProbablySteamDeck() then
                love.log("Steam Deck detected; setting 'frameCanvasQuality' to LOW.")
                return FRAME_CANVAS_QUALITY_OPTIONS.LOW
            end

            return FRAME_CANVAS_QUALITY_OPTIONS.HIGH
        end),
        osEligibility = {
            disallow = { "android", "ios" },
        },
    },
    locale = {
        getDefault = (function ()
            return "en_GB"
        end),
        osEligibility = {
            -- Hide everywhere for now.
            allow = {},
        },
        -- zh_CN 汉化：语言切换时使 fonts.isZhCN() 的缓存失效，
        -- 避免切换语言后仍用旧缓存导致字体回退逻辑错误。
        onChange = (function (value)
            local ok, fonts = pcall(require, "assets/fonts")
            if ok and fonts and fonts.invalidateZhCNCache then
                fonts.invalidateZhCNCache()
            end
        end),
    },
    -- Decoy setting used to know whether the user should see the LocaleSelect
    -- when starting the game. They should see it the first time they open the
    -- game, and any time after restarting via the Change Language button.
    shouldReselectLocale = {
        getDefault = (function ()
            return true
        end),
    },
    showFps = {
        getDefault = (function ()
            return false
        end),
    },
    showMemoryUsage = {
        getDefault = (function ()
            return false
        end),
        isDebugOnly = true,
    },
    pauseWhenWindowLosesFocus = {
        getDefault = (function ()
            return true
        end),
    },
    forceKeyboardGamepad = {
        getDefault = (function ()
            return false
        end),
        osEligibility = {
            disallow = { "android", "ios" },
        },
        onChange = (function (value)
            local gamepads = require("logic/gamepad")
            gamepads.resetJoysticks({
                resetAllJoysticks = true,
            })
        end),
    },
    disableFlashing = {
        getDefault = (function ()
            return false
        end),
    },
    disableScreenShake = {
        getDefault = (function ()
            return false
        end),
    },
    matchSpeed = {
        getDefault = (function ()
            -- Expressed as percentage rather than float.
            return 100
        end),
    },
    showTeamIndicators = {
        getDefault = (function ()
            return false
        end),
    },
    highContrastKits = {
        getDefault = (function ()
            return false
        end),
    },
    disableReplays = {
        getDefault = (function ()
            return false
        end),
    },
    hideReplayGifWatermark = {
        getDefault = (function ()
            return false
        end),
        isEligible = (function ()
            return config.REPLAY_GIFS
        end),
    },
    remappedButtons = {
        osEligibility = {
            disallow = { "android", "ios" },
        },
        getDefault = (function ()
            return table.deepCopy({
                changeplayer = "pass",
                slidetackle = "shoot",
            })
        end),
    },
    remappedKeys = {
        osEligibility = {
            disallow = { "android", "ios" },
        },
        getDefault = (function ()
            return {}
        end),
    },
}

local GLOBAL_VOLUMES_SCALES = {
    -- Music should be quieter than other sounds.
    music = 0.5,
    ambience = 1,
    sfxUi = 1,
    sfxInGame = 1,
}

local function isUserSettingEligible(key)
    local settingConfig = USER_SETTING_CONFIGS[key]

    -- settingConfig may be nil if key is for a setting that no longer exists.
    if not settingConfig then
        return false
    end

    if settingConfig.isDebugOnly and not config.DEBUG.SHOW_DEBUG_USER_SETTINGS then
        return false
    end

    if settingConfig.osEligibility then
        local os = love.system.getOS():lower()
        if settingConfig.osEligibility.disallow and tablex.find(settingConfig.osEligibility.disallow, os) then
            return false
        end
        if settingConfig.osEligibility.allow and not tablex.find(settingConfig.osEligibility.allow, os) then
            return false
        end
    end

    if settingConfig.isEligible and not settingConfig.isEligible() then
        return false
    end

    return true
end

local function readUserSettingsFromFile()
    local userSettingsFromFile = versionedJson.read(
        USER_SETTINGS_FILENAME,
        versionedJson.DATA_TYPES.USER_SETTINGS
    ).userSettings
    -- Validate settings loaded from file to find missing settings e.g. from old version.
    for settingName, settingConfig in pairs(USER_SETTING_CONFIGS) do
        if userSettingsFromFile[settingName] == nil then
            userSettingsFromFile[settingName] = settingConfig.getDefault()
        end

        -- Disallow manually edited resolutions, or old resolutions.
        if settingName == "resolution" and not tablex.find(RESOLUTION_KEYS_ORDERED, userSettingsFromFile[settingName]) then
            userSettingsFromFile[settingName] = settingConfig.getDefault()
        end
    end
    return userSettingsFromFile
end

local userSettings

local function maybeInitUserSettings()
    -- This function gets deferred to the first time where it's necessary i.e. right when
    -- a setting needs to be read or written. This prevents weird threading fuckery when
    -- gifcat starts in its own thread (this caused segfaults before this solution).
    if userSettings then
        return
    end

    pcall((function()
        if love.filesystem.getInfo(USER_SETTINGS_FILENAME) then
            userSettings = readUserSettingsFromFile()
        end
    end))

    if userSettings then
        love.log("userSettings: loaded from file successfully.")
    else
        love.log("userSettings: no user settings file found. Creating userSettings from defaults.")
        userSettings = {}
        for settingName, settingConfig in pairs(USER_SETTING_CONFIGS) do
            userSettings[settingName] = settingConfig.getDefault()
        end
    end

    for key, value in pairs(userSettings) do
        local settingConfig = USER_SETTING_CONFIGS[key]
        if isUserSettingEligible(key) and settingConfig.onChange then
            settingConfig.onChange(value)
        end
    end
end

local function writeUserSettings()
    maybeInitUserSettings()
    versionedJson.write(USER_SETTINGS_FILENAME, { userSettings = userSettings })
end

local function getUserSetting(key)
    maybeInitUserSettings()
    if (
        key == "locale" and
        not config.ALLOW_CHANGING_LOCALES
    ) then
        return "en_GB"
    end
    return userSettings[key]
end

local function setUserSetting(key, value)
    maybeInitUserSettings()
    userSettings[key] = value
    local settingConfig = USER_SETTING_CONFIGS[key]
    if settingConfig.onChange then
        settingConfig.onChange(value)
    end
    writeUserSettings()
end

local function getVolumeForKey(key)
    maybeInitUserSettings()
    return love.easing.easeInQuad(getUserSetting("volumes")[key] / 100) * GLOBAL_VOLUMES_SCALES[key]
end

local function getFrameCanvasScaleForUserQuality()
    maybeInitUserSettings()
    if userSettings.frameCanvasQuality == FRAME_CANVAS_QUALITY_OPTIONS.LOW then
        return 2
    end
    return 4
end

local function filterUserSettings(keys)
    maybeInitUserSettings()
    -- Filter out ineligible settings from a provided list.
    -- Keys which aren't actually user settings (e.g. questAiLevel)
    -- will be preserved.
    local allUserSettingKeys = tablex.keys(userSettings)
    return tablex.filter(
        keys,
        (function (key)
            return (
                not tablex.find(allUserSettingKeys, key) or
                isUserSettingEligible(key)
            )
        end)
    )
end

local function resetToDefault(key)
    local settingConfig = USER_SETTING_CONFIGS[key]
    setUserSetting(key, settingConfig.getDefault())
end

local function resetAllToDefaults()
    maybeInitUserSettings()
    for key, _ in pairs(userSettings) do
        if not tablex.find(UNRESETTABLE_SETTINGS, key) then
            resetToDefault(key)
        end
    end
end

return {
    getUserSetting = getUserSetting,
    setUserSetting = setUserSetting,
    writeUserSettings = writeUserSettings,
    getVolumeForKey = getVolumeForKey,
    getFrameCanvasScaleForUserQuality = getFrameCanvasScaleForUserQuality,
    filterUserSettings = filterUserSettings,
    resetToDefault = resetToDefault,
    resetAllToDefaults = resetAllToDefaults,
    maybeInitUserSettings = maybeInitUserSettings,
    RESOLUTIONS = RESOLUTIONS,
    RESOLUTION_KEYS_ORDERED = RESOLUTION_KEYS_ORDERED,
    FRAME_CANVAS_QUALITY_OPTIONS = FRAME_CANVAS_QUALITY_OPTIONS,
    FULLSCREEN_OPTIONS = FULLSCREEN_OPTIONS,
}
