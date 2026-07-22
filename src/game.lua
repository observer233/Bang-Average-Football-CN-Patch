local config = require("config")
local WrappedSteam = require("steam/wrapped_steam")
local SCENE_NAMES = require("scenes/scene_names")
local GameScene = require("scenes/game_scene")
local TeamSelectScene = require("scenes/team_select_scene")
local TeamManagementScene = require("scenes/team_management_scene")
local PostMatchScene = require("scenes/post_match_scene")
local WarmUpScene = require("scenes/warm_up_scene")
local TrainingScenarioScene = require("scenes/training_scenario_scene")
local LeagueScene = require("scenes/league_scene")
local LeagueSetupScene = require("scenes/league_setup_scene")
local MainMenuScene = require("scenes/main_menu_scene")
local TransfersScene = require("scenes/transfers_scene")
local EditShirtNumbersScene = require("scenes/edit_shirt_numbers_scene")
local KitEditorScene = require("scenes/kit_editor_scene")
local GamepadSelectScene = require("scenes/gamepad_select_scene")
local GamepadRecommendedScene = require("scenes/gamepad_recommended_scene")
local LogoScene = require("scenes/logo_scene")
local QuestScene = require("scenes/quest_scene")
local SpaceScene = require("scenes/space_scene")
local TrainJourneyScene = require("scenes/train_journey_scene")
local QuestOpeningScene = require("scenes/quest_opening_scene")
local QuestOpeningTvScene = require("scenes/quest_opening_tv_scene")
local FileSelectScene = require("scenes/file_select_scene")
local UserSettingsScene = require("scenes/user_settings_scene")
local CustomDatabaseManagementScene = require("scenes/custom_database_management/custom_database_management_scene")
local CustomContentManagementScene = require("scenes/custom_content_management_scene")
local LevelPreviewScene = require("scenes/level_preview_scene")
local AmbienceTestScene = require("scenes/ambience_test_scene")
local gamepads = require("logic/gamepad")
local gamera = require("deps/gamera")
local AmbienceManager = require("audio/ambience_manager")
local AMBIENCES = require("audio/ambiences")
local SoundManager = require("audio/sound_manager")
local MusicManager = require("audio/music_manager")
local JukeboxManager = require("audio/jukebox_manager")
local text = require("graphics/text")
local fonts = require("assets/fonts")
local palette = require("data/palette")
local gifcat = require("deps/gifcat")
local pitch = require("graphics/pitch")
local canvasCache = require("graphics/canvas_cache")
local tilesets = require("quest/graphics/tilesets")
local teamUtils = require("utils/team_utils")
local AutosaveIndicator = require("ui/autosave_indicator")
local utf8 = require("deps/utf8")
local userSettings = require("data/user_settings")
local SmoketestRunner = require("smoketest/smoketest_runner")
local SmoketestRecorder = require("smoketest/smoketest_recorder")
local database = require("data/database")
local customAppearanceItems = require("data/custom_appearance/custom_appearance_items")

local FADE_TIMER_MAX = 0.5

local SCENES = {
    [SCENE_NAMES.GAME] = GameScene,
    [SCENE_NAMES.TEAM_SELECT] = TeamSelectScene,
    [SCENE_NAMES.TEAM_MANAGEMENT] = TeamManagementScene,
    [SCENE_NAMES.POST_MATCH] = PostMatchScene,
    [SCENE_NAMES.WARM_UP] = WarmUpScene,
    [SCENE_NAMES.TRAINING_SCENARIO] = TrainingScenarioScene,
    [SCENE_NAMES.LEAGUE] = LeagueScene,
    [SCENE_NAMES.LEAGUE_SETUP] = LeagueSetupScene,
    [SCENE_NAMES.MAIN_MENU] = MainMenuScene,
    [SCENE_NAMES.TRANSFERS] = TransfersScene,
    [SCENE_NAMES.EDIT_SHIRT_NUMBERS] = EditShirtNumbersScene,
    [SCENE_NAMES.KIT_EDITOR] = KitEditorScene,
    [SCENE_NAMES.GAMEPAD_SELECT] = GamepadSelectScene,
    [SCENE_NAMES.GAMEPAD_RECOMMENDED] = GamepadRecommendedScene,
    [SCENE_NAMES.LOGO] = LogoScene,
    [SCENE_NAMES.QUEST] = QuestScene,
    [SCENE_NAMES.TRAIN_JOURNEY] = TrainJourneyScene,
    [SCENE_NAMES.QUEST_OPENING] = QuestOpeningScene,
    [SCENE_NAMES.SPACE] = SpaceScene,
    [SCENE_NAMES.QUEST_OPENING_TV] = QuestOpeningTvScene,
    [SCENE_NAMES.FILE_SELECT] = FileSelectScene,
    [SCENE_NAMES.USER_SETTINGS] = UserSettingsScene,
    [SCENE_NAMES.CUSTOM_DATABASE_MANAGEMENT] = CustomDatabaseManagementScene,
    [SCENE_NAMES.CUSTOM_CONTENT_MANAGEMENT] = CustomContentManagementScene,
    [SCENE_NAMES.LEVEL_PREVIEW] = LevelPreviewScene,
    [SCENE_NAMES.AMBIENCE_TEST] = AmbienceTestScene,
}

-- True if main.lua was run for the actual game, not
-- level previews, ambience test, tileset packing etc.
local isGameRunning = false
-- True if tileset packing was run, in which case we
-- don't actually want to run the full game and can
-- just exit cleanly.
local shouldInstantlyQuit = false

local scene

function love.getScene()
    return scene
end

local sceneName
local camera
local fadingIn = false
local fadingCallback = nil
local fadingOut = false
local fadeTimer = 0
local MIN_FPS = 30
local manualZoom = false

local lastAutoScreenshotTime = love.timer.getTime()
local AUTO_SCREENSHOT_INTERVAL = 15
local AUTO_SCREENSHOT_BURST_INTERVAL = 10
local lastManualScreenshotTime = love.timer.getTime() - AUTO_SCREENSHOT_BURST_INTERVAL

local frameCanvas

local function saveScreenshot(options)
    options = options or {}

    if options.isManual then
        lastManualScreenshotTime = love.timer.getTime()
    else
        lastAutoScreenshotTime = love.timer.getTime()
    end

    local millis = tostring(math.floor((love.timer.getTime() % 1) * 1000))
    while #millis < 3 do
        millis = "0"..millis
    end
    -- Rather than using the built-in love.graphics.captureScreenshot(),
    -- write the current frameCanvas to a file. This means it will preserve
    -- the internal resolution the user is using rather than stretching it and
    -- making it blurry.
    local imageData = frameCanvas:newImageData()
    local screenshotFilename = love.globals.directoryNames.screenshots.."/"..os.date("%Y%m%d_%H%M%S").."_"..millis..".png"
    local logLine = "Saved screenshot to {{filename}}"
    if options.isCrashing then
        screenshotFilename = love.globals.logFilename..".png"
        logLine = "Saved pre-crash screenshot to {{filename}}"
    end
    imageData:encode("png", screenshotFilename)
    love.log(love.formatString(logLine, {
        filename = screenshotFilename,
    }))
end

local function updateGamepads(dt)
    for _, gamepad in ipairs(gamepads) do
        gamepad:update({
            dt = dt,
            -- Don't listen for inputs while scenes are fading. Scenes don't
            -- update at all while fading out but do update while fading in;
            -- that's where it's most important to ignore gamepad inputs to prevent
            -- eager users from doing stuff before scene has even finished appearing.
            shouldDisable = (
                config.DISABLE_GAMEPADS_DURING_SCENE_FADING and 
                (fadingIn or fadingOut) and
                fadeTimer > FADE_TIMER_MAX / 2
            ),
        })
    end
end

local function setScene(newSceneName, optionsForNewScene, options)
    options = options or {}
    fadingCallback = (function()
        if newSceneName then
            sceneName = newSceneName
            if options.restoreScene then
                scene = options.restoreScene
                love.log(love.formatString(
                    "Restoring old {{sceneName}}.",
                    {
                        sceneName = tostring(scene),
                    }
                ))
                -- It's possible for a resize to happen between a scene being suspended and
                -- then restored (e.g. going to a TrainingScenarioScene and then returning
                -- to a QuestScene.)
                scene:onResize()
                scene:onRestore()
            else
                scene = SCENES[sceneName](setScene, optionsForNewScene)
                if not scene then
                    love.error(fStr("scene is unexpectedly nil (expected sceneName: {{sceneName}})", {
                        sceneName = sceneName,
                    }))
                end
                love.log(love.formatString(
                    "Creating new {{sceneName}}.",
                    {
                        sceneName = tostring(scene),
                    }
                ))
            end
        end

        if options.onSceneChange then
            options.onSceneChange()
        end
    end)
    fadingOut = true
    fadingIn = false
end

local isTextInputEnabled = false

local function updateScene(dt)
    local times = 1
    if config.DEBUG.TURBO and gamepads[1]:down("turbo") then
        times = 4
    end
    for i = 1, times do
        updateGamepads(dt)
        if scene and not fadingOut and (love.window.hasFocus() or not userSettings.getUserSetting("pauseWhenWindowLosesFocus")) then
            scene:updateScene(dt)
            -- For whatever reason, Steam Deck Gaming Mode performance tanks if `love.keyboard.setTextInput()`
            -- is called every frame. Only calling it when the value changes fixes the issue, and also ensures
            -- that the on-screen keyboard shows when text input is enabled.
            local newIsTextInputEnabled = scene:isTextInputEnabled()
            if newIsTextInputEnabled ~= isTextInputEnabled then
                love.log(fStr("isTextInputEnabled changed from {{oldValue}} to {{newValue}}; calling 'love.keyboard.setTextInput()'", {
                    oldValue = tostring(isTextInputEnabled),
                    newValue = tostring(newIsTextInputEnabled),
                }))
                love.keyboard.setTextInput(newIsTextInputEnabled)
            end
            isTextInputEnabled = newIsTextInputEnabled
        end
    end

    if config.DEBUG.ENABLE_MANUAL_ZOOM_BUTTON and gamepads[1]:pressed("zoom") then
        manualZoom = not manualZoom
    end

    SoundManager:update()
    MusicManager:update(dt)
    AmbienceManager:update(dt)
end

-- Filter any text input from the user to prevent adding characters
-- which aren't supported by the game's fonts.
local function filterInputText(t)
    local filteredString = ""
    for i = 1, utf8.len(t) do
        local char = utf8.sub(t, i, i)
        if tablex.find(fonts.ALL_CHARS, char) then
            filteredString = filteredString..char
        end
    end
    return filteredString
end

local game = {}

local smoketestRunner = nil
local smoketestRecorder = nil

function game.load(args)
    if args[1] == "--level-preview" then
        local levelPreviewOptions = {}
        if args[2] then
            if args[2] == "all" then
                levelPreviewOptions.bruteForceLoadEveryLevel = true
            else
                levelPreviewOptions.levelName = args[2]
            end
        end
        setScene(SCENE_NAMES.LEVEL_PREVIEW, levelPreviewOptions)
    elseif args[1] == "--ambience-test" then
        setScene(SCENE_NAMES.AMBIENCE_TEST)
    elseif args[1] == "--tileset-packer" then
        require("tile_packer")()
        shouldInstantlyQuit = true
    else
        if args[1] == "--smoketest-run" then
            smoketestRunner = SmoketestRunner({
                smoketestId = args[2],
                onKeyPress = game.keypressed,
                onTextInput = game.textinput,
            })

            function love.keyboard.isScancodeDown(key)
                return smoketestRunner:isDown(key)
            end
        elseif args[1] == "--smoketest-record" then
            smoketestRecorder = SmoketestRecorder({
                smoketestId = args[2],
                hasTextInput = (function ()
                    return love.keyboard.hasTextInput()
                end),
            })
        end
        
        isGameRunning = true
        -- Start ambience before MainMenuScene to get some nice vibes while
        -- logos and stuff are showing.
        AmbienceManager:playConstantAmbience(AMBIENCES.FOREST.SPRING[1])
        setScene(SCENE_NAMES.LOGO)
    end

    gifcat.init()
    if isGameRunning then
        WrappedSteam:init()

        customAppearanceItems.maybeCopyHelpFiles()
        database.maybeCopyHelpFiles()
        -- zh_CN 汉化：部署内置真实球员数据库（21-22 英超 / 13-14 西甲）到 <saveDir>/custom/databases/
        database.maybeCopyBundledDatabases()
    end

    if not config.ANDROID then
        love.mouse.setVisible(false)
    end

    love.frame = 0

    if config.DEBUG.PROFILING then
        love.profiler = require('deps/profile')
        love.profiler.start()
    end

    if config.RANDOMISE_TEAM_DATA then
        teamUtils.randomiseAllTeamData()
    end
end

function game.keyreleased(key)
    if smoketestRecorder then
        smoketestRecorder:onKeyRelease(key)
    end
end

function game.keypressed(key, scancode)
    if smoketestRecorder then
        smoketestRecorder:onKeyPress(key)
    end

    if love.keyboard.hasTextInput() then
        local isControlOrCommandDown = love.keyboard.isDown("lctrl", "rctrl")
        if love.system.getOS() == "OS X" then
            isControlOrCommandDown = love.keyboard.isDown("lgui","rgui")
        end

        -- Allow users to paste from clipboard.
        if isControlOrCommandDown and key == "v" then
            scene:onTextInput(filterInputText(love.system.getClipboardText()))
        elseif key == "backspace" then
            scene:onTextInput(nil, {
                isBackspace = true,
            })
        elseif key == "return" then
            scene:onTextInput(nil, {
                isReturn = true,
            })
        end
    else
        if config.DEBUG.RUN_GC_ON_DEMAND and key == "w" then
            collectgarbage()
        end

        if config.DEBUG.SCREENSHOTS_MANUAL and key == "p" then
            saveScreenshot({
                isManual = true,
            })
        end

        if key == "return" and (love.keyboard.isDown("lalt") or love.keyboard.isDown("ralt")) then
            if tablex.find({ "Windows", "Linux" }, love.system.getOS()) then
                local currentFullscreenSetting = userSettings.getUserSetting("fullscreen")
                local newFullscreenSetting
                if currentFullscreenSetting == userSettings.FULLSCREEN_OPTIONS.OFF then
                    newFullscreenSetting = userSettings.FULLSCREEN_OPTIONS.DESKTOP
                else
                    newFullscreenSetting = userSettings.FULLSCREEN_OPTIONS.OFF
                end
                userSettings.setUserSetting("fullscreen", newFullscreenSetting)
            end
        end
    end
end

function game.quit()
    gifcat.close()
    if isGameRunning then
        WrappedSteam:shutdown()
    end

    if smoketestRecorder then
        smoketestRecorder:dump()
    end

    return false
end

function game.resize()
    if scene then
        scene:onResize()
    end
end

function game.update(dt)
    -- Smoketests need fixed frame times in order to be
    -- replayed reliably without timing issues.
    if smoketestRunner then
        for i = 1, 16 do
            game.updateInner(1 / 30)
        end
    elseif smoketestRecorder then
        game.updateInner(1 / 30)
    else
        game.updateInner(dt)
    end
end

function game.updateInner(dt)
    if smoketestRunner then
        smoketestRunner:update(dt)
    end
    if smoketestRecorder then
        smoketestRecorder:update(dt)
    end

    love.resetMatchActive()

    if shouldInstantlyQuit then
        love.event.quit()
        return
    end

    love.frame = love.frame + 1
    if config.DEBUG.PROFILING and love.frame%100 == 0 then
        love.report = love.profiler.report(50)
        love.profiler.reset()
        love.log(love.report or "Please wait...")
    end

    if dt > (1/MIN_FPS) then
        dt = 1 / MIN_FPS
    end

    updateScene(dt)

    if fadingOut then
        fadeTimer = math.min(fadeTimer + dt, FADE_TIMER_MAX)
        if fadeTimer == FADE_TIMER_MAX then
            fadingCallback()
            fadingOut = false
            fadingIn = true
            collectgarbage()
        end
    elseif fadingIn then
        fadeTimer = math.max(fadeTimer - dt, 0)
        if fadeTimer == 0 then
            fadingIn = false
        end
    end

    gifcat.update(dt)
    WrappedSteam:update()

    if love.frame % 60 == 0 then
        canvasCache.clearOldCacheEntries()
        tilesets.clearOldLoadedTilesets()
    end

    if config.JUKEBOX then
        local jukeboxVolume = 1
        if scene and scene:isJukeboxMuted() then
            jukeboxVolume = 0
        end
        JukeboxManager:setVolume(jukeboxVolume)
        JukeboxManager:update(dt)
    end

    AutosaveIndicator:update(dt)

    if config.DEBUG.RUN_GC_ON_DEMAND and gamepads[1]:doublePressed("throughball") then
        collectgarbage()
    end

    if config.DEBUG.SCREENSHOTS_AUTO and isGameRunning then
        local autoScreenshotInterval = AUTO_SCREENSHOT_INTERVAL
        if love.timer.getTime() - lastManualScreenshotTime < AUTO_SCREENSHOT_BURST_INTERVAL then
            autoScreenshotInterval = AUTO_SCREENSHOT_INTERVAL / 4
        end
        if (
            love.timer.getTime() - lastAutoScreenshotTime > autoScreenshotInterval and
            -- Wait a short period of manual screenshot was just taken.
            love.timer.getTime() - lastManualScreenshotTime > 1
        ) then
            saveScreenshot({
                isManual = false,
            })
        end
    end
end

function game.textinput(t)
    if scene then
        scene:onTextInput(filterInputText(t))
    end
end

function game.joystickadded()
    gamepads.resetJoysticks()
end

function game.joystickremoved(joystick)
    for gamepadId, gamepad in ipairs(gamepads) do
        if joystick == gamepad:getJoystick() then
            love.log(fStr("Gamepad {{gamepadId}}: joystick removed.", {
                gamepadId = gamepad.id,
            }))
        end
    end
    gamepads.resetJoysticks()
    if scene then
        scene:onJoystickRemoved()
    end
end

function game.mousepressed(x, y, button, isTouch)
--     print("mouse", x, y, button, isTouch)
end

function game.draw(args)
    local scale = args.scale
    local debugScale = args.debugScale

    if manualZoom then
        scale = 1
    end

    if (
        not frameCanvas or
        frameCanvas:getWidth() ~= love.graphics.getWidth() or
        frameCanvas:getHeight() ~= love.graphics.getHeight()
    ) then
        frameCanvas = love.graphics.newCanvas(love.graphics.getWidth(), love.graphics.getHeight())
        frameCanvas:setFilter("linear", "linear", 32)
    end

    love.graphics.pushCanvas(frameCanvas, { stencil = true })
    love.graphics.clear(palette.toRgba(palette.BLACK))

    if scene then
        scene:draw(scale)
    end

    if fadingOut or fadingIn then
        love.graphics.drawFullscreenFade(fadeTimer / FADE_TIMER_MAX)
    end

    -- Show visual indicator that game has auto-paused due to losing focus, but don't do it for the first few
    -- frames since window may start without focus and then automatically re-focus, and having the message flash
    -- on screen briefly looks shit.
    if love.frame > 60 and not love.window.hasFocus() and userSettings.getUserSetting("pauseWhenWindowLosesFocus") then
        love.graphics.drawFullscreenFade()
        text.printCentreVertical(
            i18n("Autopaused, waiting for focus..."),
            0,
            0,
            love.graphics.getWidth(),
            love.graphics.getHeight(),
            fonts.HUD,
            scale,
            text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
        )
    end

    gamepads[1]:draw(scale)

    love.graphics.popCanvas()
    if config.DEBUG.VIDEO_RECORDING_MODE or config.DEBUG.VIDEO_RECORDING_MODE_VERTICAL then
        love.graphics.draw(
            frameCanvas,
            0,
            0,
            0,
            1,
            1
        )
    else
        local frameCanvasScale = math.min(
            love.graphics.getActualWidth() / frameCanvas:getWidth(),
            love.graphics.getActualHeight() / frameCanvas:getHeight()
        )
        love.graphics.draw(
            frameCanvas,
            (love.graphics.getActualWidth() - frameCanvas:getWidth() * frameCanvasScale) / 2,
            (love.graphics.getActualHeight() - frameCanvas:getHeight() * frameCanvasScale) / 2,
            0,
            frameCanvasScale,
            frameCanvasScale
        )
    end

    if config.DEBUG.DRAW_UI_CONTAINER then
        love.graphics.setLineWidth(2 * debugScale)
        love.graphics.setColor(1, 1, 0, 1)
        love.graphics.rectangle(
            "line",
            love.graphics.ui.getX(),
            love.graphics.ui.getY(),
            love.graphics.ui.getWidth(),
            love.graphics.ui.getHeight()
        )
        love.graphics.line(
            love.graphics.ui.getX() + love.graphics.ui.getWidth()/2,
            love.graphics.ui.getY(),
            love.graphics.ui.getX() + love.graphics.ui.getWidth()/2,
            love.graphics.ui.getY() + love.graphics.ui.getHeight()
        )
        love.graphics.line(
            love.graphics.ui.getX(),
            love.graphics.ui.getY() + love.graphics.ui.getHeight()/2,
            love.graphics.ui.getX() + love.graphics.ui.getWidth(),
            love.graphics.ui.getY() + love.graphics.ui.getHeight()/2
        )
        love.graphics.setColorClear()
    end

    if (
        config.SHOW_METRICS.FPS or
        config.SHOW_METRICS.MEMORY or
        config.SHOW_METRICS.TEXTURE_MEMORY or
        userSettings.getUserSetting("showFps") or
        userSettings.getUserSetting("showMemoryUsage")
    ) then
        local metricsX = 4 * debugScale
        local metricsY = 4 * debugScale
        local metricsWidth = 6 + 4
        local metricsHeight = 4 + 6
        if config.SHOW_METRICS.FPS or userSettings.getUserSetting("showFps") then
            metricsWidth = math.max(metricsWidth, 6 + fonts.FIVE.SMALL:getWidth("FPS: 999") + 4)
            metricsHeight = metricsHeight + 8
        end
        if config.SHOW_METRICS.MEMORY or userSettings.getUserSetting("showMemoryUsage") then
            metricsWidth = math.max(metricsWidth, 6 + fonts.FIVE.SMALL:getWidth("Mem: 999.999MB") + 4)
            metricsHeight = metricsHeight + 8
        end
        if config.SHOW_METRICS.TEXTURE_MEMORY or userSettings.getUserSetting("showMemoryUsage") then
            metricsWidth = math.max(6 + fonts.FIVE.SMALL:getWidth("TexMem: 9999.999MB") + 4)
            metricsHeight = metricsHeight + 8
        end
        love.graphics.setColorBlack()
        love.graphics.rectangle(
            "fill",
            metricsX,
            metricsY,
            metricsWidth * debugScale,
            metricsHeight * debugScale
        )
        love.graphics.setColorClear()
        local metricY = metricsY + 4 * debugScale
        if config.SHOW_METRICS.FPS or userSettings.getUserSetting("showFps") then
            local fpsText = "FPS: "..love.timer.getFPS()
            text.printCentreVertical(
                fpsText,
                metricsX + 6 * debugScale,
                metricY,
                fonts.FIVE.SMALL:getWidth(fpsText) * debugScale,
                8 * debugScale,
                fonts.FIVE.SMALL,
                debugScale,
                {
                    color = palette.WHITE,
                }
            )
            metricY = metricY + 8 * debugScale
        end
        if config.SHOW_METRICS.MEMORY or userSettings.getUserSetting("showMemoryUsage") then
            local memoryText = "Mem: "..tostring(math.floor(collectgarbage("count"))/1000).."MB"
            text.printCentreVertical(
                memoryText,
                metricsX + 6 * debugScale,
                metricY,
                fonts.FIVE.SMALL:getWidth(memoryText) * debugScale,
                8 * debugScale,
                fonts.FIVE.SMALL,
                debugScale,
                -- If this is given an outline, it will mess up canvas caching as the Lua
                -- VM memory count can be basically any decimal number, so cache misses will
                -- happen more or less every frame.
                {
                    color = palette.WHITE,
                }
            )
            metricY = metricY + 8 * debugScale
        end
        if config.SHOW_METRICS.TEXTURE_MEMORY or userSettings.getUserSetting("showMemoryUsage") then
            local textureMemory = love.graphics.getStats().texturememory
            local textureMemoryInMegabytes = math.floor(textureMemory)/1000000
            local textureMemoryText = "TexMem: "..tostring(math.floor(textureMemoryInMegabytes * 1000) / 1000).."MB"
            text.printCentreVertical(
                textureMemoryText,
                metricsX + 6 * debugScale,
                metricY,
                fonts.FIVE.SMALL:getWidth(textureMemoryText) * debugScale,
                8 * debugScale,
                fonts.FIVE.SMALL,
                debugScale,
                -- If this is given an outline, it will mess up canvas caching as the Lua
                -- VM memory count can be basically any decimal number, so cache misses will
                -- happen more or less every frame.
                {
                    color = palette.WHITE,
                }
            )
            metricY = metricY + 8 * debugScale
        end
    end
end

return game
