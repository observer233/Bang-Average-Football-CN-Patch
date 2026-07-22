local Object = require("deps/classic")
local text = require("graphics/text")
local fonts = require("assets/fonts")
local palette = require("data/palette")
local locales = require("data/locales")
local config = require("config")

local INPUT_HINT_HEIGHT = 24

local LocaleSelect = Object:extend()

function LocaleSelect:new()
    self.localeIndex = nil
    self.userHasSelectedLocale = false

    self.customLocales = love.i18n.getCustomLocales()
    self.allLocales = List({})
    self.allLocales:extend(List(locales.ordered))
    self.allLocales:extend(self.customLocales)
end

function LocaleSelect:update(dt)
    local userSettings = require("data/user_settings")
    -- We have to force userSettings to initialise because if it initialises while
    -- importing logic/gamepad, it will get stuck in a cyclic import since logic/gamepad
    -- is needed to init one of the settings. This obviously makes the whole 'maybeInitUserSettings'
    -- design completely pointless since we're not doing it just-in-time organically but
    -- we'll deal with that in a different life.
    userSettings.maybeInitUserSettings()
    local gamepads = require("logic/gamepad")

    if self.userHasSelectedLocale then
        return
    end

    if not self.localeIndex then
        self.localeIndex = tablex.find(self.allLocales, userSettings.getUserSetting("locale")) or 1
    end
    for _, gamepad in ipairs(gamepads) do
        gamepad:update({
            dt = dt,
        })
    end
    if gamepads.any:pressed("left") then
        self.localeIndex = self.localeIndex - 1
        self.localeIndex = (self.localeIndex - 1) % #self.allLocales + 1
    elseif gamepads.any:pressed("right") then
        self.localeIndex = self.localeIndex + 1
        self.localeIndex = (self.localeIndex - 1) % #self.allLocales + 1
    elseif gamepads.any:pressedAny({ "start", "accept" }) then
        local selectedLocale = self.allLocales[self.localeIndex]
        userSettings.setUserSetting("locale", selectedLocale)
        self.userHasSelectedLocale = true
        love.log(fStr("Selected locale: {{locale}}", {
            locale = selectedLocale,
        }))
    end

    return self.userHasSelectedLocale
end

function LocaleSelect:draw(scale)
    if self.userHasSelectedLocale then
        return
    end

    if self.localeIndex then
        local gamepads = require("logic/gamepad")

        local currentLocale = self.allLocales[self.localeIndex]
        local formattedSelectedLocale = "< "..currentLocale.." >"
        if locales.formatted[currentLocale] then
            formattedSelectedLocale = "< "..locales.formatted[currentLocale].displayName.." >"
        end

        -- zh_CN 汉化：语言选择界面此时保存的语言仍为 en_GB，无法触发自动
        -- ImageFont→TTF 回退。当高亮的语言为 zh_CN（displayName 含中文）时，
        -- 手动使用 TTF 字体渲染 displayName，避免 ImageFont 打出方块。
        local displayNameFont = fonts.HUD
        if currentLocale == "zh_CN" and fonts.CJK_TTF_FALLBACK then
            displayNameFont = fonts.CJK_TTF_FALLBACK.HUD
        end
        local formattedSelectedLocaleHeight = displayNameFont:getHeight(formattedSelectedLocale)

        local selectLanguagesRows = math.ceil(#locales.ordered / 2)
        local contentHeight = (selectLanguagesRows * 16 + 8 + formattedSelectedLocaleHeight + 16 + INPUT_HINT_HEIGHT) * scale
        local contentY = (love.graphics.getActualHeight() - contentHeight)/2
        local formattedSelectedLocaleY = (love.graphics.getActualHeight() - formattedSelectedLocaleHeight)/2

        local languagesY = contentY
        local nextLocaleIndex = 1
        for row = 1, selectLanguagesRows do
            local localesForRow = { locales.ordered[nextLocaleIndex] }
            if row > 1 or (#locales.ordered % 2) == 0 then
                localesForRow = {
                    locales.ordered[nextLocaleIndex],
                    -- Possibly nil if we're on the last row.
                    locales.ordered[nextLocaleIndex + 1],
                }
            end
            local selectLanguageText = locales.formatted[localesForRow[1]].selectLanguageText
            for localeIndex = 2, #localesForRow do
                selectLanguageText = selectLanguageText.." / "..locales.formatted[localesForRow[localeIndex]].selectLanguageText
                nextLocaleIndex = nextLocaleIndex + 1
            end
            nextLocaleIndex = nextLocaleIndex + 1

            text.printCentreVertical(
                selectLanguageText,
                0,
                languagesY + (row - 1) * 16 * scale,
                love.graphics.getActualWidth(),
                16 * scale,
                fonts.FIVE.SMALL,
                scale,
                {
                    color = palette.WHITE,
                }
            )
        end

        local formattedSelectedLocaleY = contentY + (selectLanguagesRows * 16 + 8) * scale
        text.printCentreVertical(
            formattedSelectedLocale,
            0,
            formattedSelectedLocaleY,
            love.graphics.getActualWidth(),
            formattedSelectedLocaleHeight * scale,
            displayNameFont,
            scale,
            {
                color = palette.WHITE,
            }
        )

        local inputHintY = formattedSelectedLocaleY + (formattedSelectedLocaleHeight + 16) * scale
        text.drawRichTextWithInputs(
            {
                "MOVEMENT",
                ": ",
                i18n("Change Language", nil, { forceLocale = currentLocale }),
                " - ",
                "ACCEPT",
                "START",
                ": ",
                i18n("Start Game", nil, { forceLocale = currentLocale }),
            },
            INPUT_HINT_HEIGHT,
            fonts.FIVE.SMALL,
            text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK, 1),
            gamepads[1],
            {
                x = 0,
                y = inputHintY,
                scale = scale,
                centreHorizontally = true,
                containerWidth = love.graphics.getActualWidth(),
            }
        )
    end
end

return LocaleSelect()
