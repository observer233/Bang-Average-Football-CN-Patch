love.graphics.setDefaultFilter("nearest", "nearest")

-- Game would slow to a crawl after about 30 seconds of match play
-- on M1 Pro. The cause was never truly found but it caused pairs()
-- invocations and table removals to become significantly slower (see
-- debug-timings branch).
-- After a lot of testing and trial and error, it was discovered that
-- disabling the JIT compiler would resolve the performance issues. It's
-- unclear why but presumably it involves the Apple Silicon compilation
-- of LuaJIT and will be fixed in future. Periodically, this line should
-- be reviewed to see if it's still necessary.
--
-- EDIT 2022-01-04: https://love2d.org/forums/viewtopic.php?p=245746#p245746
-- "One note about arm64 support – LuaJIT 2.1's JIT code memory allocator
-- has issues with arm64 that makes it run out of JIT compiler memory very
-- easily (which won't crash your game but it will make it run slower).
-- There's a workaround inside LÖVE to try to make as much memory possibl
-- available to it, but it's not perfect. Hopefully the situation improves
-- in LuaJIT's source code soon."
-- See also: https://github.com/LuaJIT/LuaJIT/issues/285
jit.off()

local loadedModules = {}

-- Globals
require("load_globals")()

local errorHandlers = require("error_handlers")
local config = require("config")
local text = require("graphics/text")
local fonts = require("assets/fonts")
local palette = require("data/palette")
local LocaleSelect = require("locale_select")

local MODULES_TO_LOAD_SEPARATELY = {
    -- User data
    "versioned_json",
    "data/custom_formations",
    "data/shared_data",
    "steam/wrapped_steam",
    "quest/quest_data",
}

local game
local loadArgs
local isAfterFirstFrame = false
local userShouldSelectLocale = nil
local userHasSelectedLocale = false
local moduleIndexToLoadNext = 1
-- Canvases are built in coroutine when game first boots as the underlying function is
-- slow and benefits from being spread across multiple frames.
local levelRendererBuildWaterNoiseCanvasesCoroutine = coroutine.create((function ()
    local lastYieldTime = love.timer.getTime()

    local function maybeYield()
        local timeSinceLastYield = love.timer.getTime() - lastYieldTime
        local timeSinceLastYieldRounded = math.floor(timeSinceLastYield * 10000) / 10000
        if timeSinceLastYield > 1 / 12 then
            love.log(fStr("Yielding LevelRenderer.buildWaterNoiseCanvases after {{t}}s...", {
                t = timeSinceLastYieldRounded,
            }))
            lastYieldTime = love.timer.getTime()
            coroutine.yield()
        end
    end

    local LevelRenderer = require("quest/graphics/level_renderer")
    LevelRenderer.buildWaterNoiseCanvases(maybeYield)
end))

-- Spread loading of large pitch images across multiple frames to attempt to solve odd
-- and elusive Windows crash possibly caused by trying to load too much in one frame.
local loadPitchImagesCoroutine = coroutine.create((function ()
    local pitchImages = require("graphics/pitch_images")
    pitchImages.loadImages()
end))

local scale

local function getScaleForScreenHeight(height)
    return math.max(
        math.round(
            (height / 360) - 0.25
        ),
        1
    )
end

local function getScale()
    -- 360p = 1
    -- 720p = 2 (also 900p = 2)
    -- 1080p = 3
    -- 1440p = 4
    local scaleForScreenHeight = getScaleForScreenHeight(love.graphics.getHeight())
    if config.DEBUG.VIDEO_RECORDING_MODE_VERTICAL then
        return scaleForScreenHeight - 1
    end
    return scaleForScreenHeight
end

-- Used for drawing debug content independent of
-- user-configured resolution.
local function getDebugScale()
    return getScaleForScreenHeight(love.graphics.getActualHeight())
end

local function getRendererInfoAsTable()
    local name, version, vendor, device = love.graphics.getRendererInfo()
    return {
        name = name,
        version = version,
        vendor = vendor,
        device = device,
    }
end

function love.load(args)
    loadArgs = args
    love.log("love.load()", pretty.write({
        os = love.system.getOS(),
        arch = jit.arch,
        processorCount = love.system.getProcessorCount(),
        limits = love.graphics.getSystemLimits(),
        rendererInfo = getRendererInfoAsTable(),
        features = love.graphics.getSupported(),
    }))

    love.keyboard.setTextInput(false)
end

function love.update(dt)
    if game then
        game.update(dt)
    elseif isAfterFirstFrame then
        local userSettings = require("data/user_settings")
        if userShouldSelectLocale == nil then
            if userSettings.getUserSetting("shouldReselectLocale") then
                userShouldSelectLocale = true
                love.log("shouldReselectLocale = true; showing user LocaleSelect.")
            else
                userShouldSelectLocale = false

                love.log("shouldReselectLocale = false; skipping locale selection.")
                userHasSelectedLocale = true
            end
        elseif not userHasSelectedLocale then
            if config.ALLOW_CHANGING_LOCALES then
                userHasSelectedLocale = LocaleSelect:update(dt)

                -- We're only setting this value from the ALLOW_CHANGING_LOCALES branch so
                -- `shouldReselectLocale` doesn't get set to false if switching locales is
                -- still disabled. This ensures users always see the LocaleSelect the first
                -- time playing after locales are enabled.
                if userHasSelectedLocale then
                    love.globals.didUserSelectLocale = true
                    userSettings.setUserSetting("shouldReselectLocale", false)
                end
            else
                love.log("ALLOW_CHANGING_LOCALES = false; skipping locale selection.")
                userHasSelectedLocale = true

                userSettings.setUserSetting("locale", "en_GB")
            end
        elseif moduleIndexToLoadNext <= #MODULES_TO_LOAD_SEPARATELY then
            local moduleToLoadNext = MODULES_TO_LOAD_SEPARATELY[moduleIndexToLoadNext]
            love.log(fStr("Loading {{module}}...", {
                module = moduleToLoadNext,
            }))
            require(moduleToLoadNext)
            love.log(fStr("Loaded {{module}} successfully.", {
                module = moduleToLoadNext,
            }))
            moduleIndexToLoadNext = moduleIndexToLoadNext + 1
        elseif levelRendererBuildWaterNoiseCanvasesCoroutine then
            local success, err = coroutine.resume(levelRendererBuildWaterNoiseCanvasesCoroutine)
            if not success then
                love.error("levelRendererBuildWaterNoiseCanvasesCoroutine did not finish successfully.")
                error(err)
            end

            if coroutine.status(levelRendererBuildWaterNoiseCanvasesCoroutine) == "dead" then
                levelRendererBuildWaterNoiseCanvasesCoroutine = nil
                love.log("Completed levelRendererBuildWaterNoiseCanvasesCoroutine")
            end
        elseif loadPitchImagesCoroutine then
            local success, err = coroutine.resume(loadPitchImagesCoroutine)
            if not success then
                love.error("loadPitchImagesCoroutine did not finish successfully.")
                error(err)
            end

            if coroutine.status(loadPitchImagesCoroutine) == "dead" then
                loadPitchImagesCoroutine = nil
                love.log("Completed loadPitchImagesCoroutine")
            end
        else
            love.log("Loading game.lua...")
            game = require("game")
            love.log("Loaded game.lua successfully.")

            function love.keypressed(key, scancode)
                game.keypressed(key, scancode)
            end

            function love.keyreleased(key, scancode)
                game.keyreleased(key, scancode)
            end

            function love.quit()
                return game.quit()
            end

            function love.resize()
                game.resize()
            end

            function love.textinput(t)
                game.textinput(t)
            end

            function love.joystickadded()
                game.joystickadded()
            end

            function love.joystickremoved(joystick)
                game.joystickremoved(joystick)
            end

            -- Rerun `joystickadded` handler to make sure all joysticks are connected to gamepads.
            -- In LÖVE 11.5 with SDL 2.32.2, joysticks sometimes connect before this handler is ready.
            if #love.joystick.getJoysticks() > 0 then
                game.joystickadded()
            end

            game.load(loadArgs)
        end
    else
        isAfterFirstFrame = true
    end
end

function love.draw()
    scale = getScale()
    local debugScale = getDebugScale()
    if game then
        game.draw({
            scale = scale,
            debugScale = debugScale,
        })
    elseif not userHasSelectedLocale then
        LocaleSelect:draw(debugScale)
    else
        text.printCentreVertical(
            i18n("Loading").."...",
            0,
            0,
            love.graphics.getActualWidth(),
            love.graphics.getActualHeight(),
            fonts.FIVE.SMALL,
            debugScale,
            {
                color = palette.WHITE,
            }
        )
    end
end

function love.errorhandler(msg)
    local errorHandler
    local didGetErrorHandler, err = xpcall((function ()
        local didSaveScreenshot, saveScrenshootErr = xpcall((function ()
            if isGameRunning then
                -- Clear canvas as frame canvas may be active when the game
                -- crashes and this will pervent the screenshot from being saved.
                love.graphics.setCanvas()
                saveScreenshot({
                    isCrashing = true,
                })
            end
        end), debug.traceback)
        if not didSaveScreenshot then
            love.error("Failed to save pre-crash screenshot", saveScrenshootErr)
        end
        local debugScale = getDebugScale()
        if config.SHOW_STACKTRACE then
            errorHandler = errorHandlers.defaultHandler(msg, debugScale)
            return
        end
        errorHandler = errorHandlers.overrideHandler(msg, debugScale)
        return
    end), debug.traceback)

    if didGetErrorHandler then
        return errorHandler
    end

    love.error("Failed to get errorHandler.", err)
    love.error("Original error.", msg)
end
