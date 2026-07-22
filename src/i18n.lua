local utf8 = require("deps/utf8")
local json = require("deps/json")
local locales = require("data/locales")

local FAKE_LOCALIZED_CHARS = {
    a = {"à", "á", "â", "ã", "ä", "å", "æ"},
    A = {"À", "Á", "Â", "Ã", "Ä", "Å", "Æ"},
    c = {"ç", "ć", "č"},
    C = {"Ć", "Č", "Ç"},
    e = {"è", "é", "ê", "ë", "ę"},
    E = {"È", "É", "Ê", "Ë", "Ę"},
    g = {"ğ"},
    G = {"Ğ"},
    i = {"í", "î", "ï", "ı"},
    I = {"Í", "Î", "Ï", "I", "İ"},
    l = {"ł"},
    L = {"Ł"},
    n = {"ñ", "ń"},
    N = {"Ñ", "Ń"},
    o = {"ó", "ô", "ö", "ø", "œ"},
    O = {"Ó", "Ô", "Ö", "Ø", "Œ"},
    s = {"ş", "š", "ß"},
    S = {"Ş", "Š", "ß"},
    u = {"ù", "ú", "û", "ü"},
    U = {"Ù", "Ú", "Û", "Ü"},
    ["!"] = {"¡"},
    ["?"] = {"¿"},
}

-- Do uppercase characters as well. Some (all) will already be specified
-- manually because :upper() won't work for them.
for lowerCaseChar, lowerCaseFakeChars in pairs(FAKE_LOCALIZED_CHARS) do
    -- Add original vanilla char to options so characters aren't always
    -- wacky (looks odd especially with Ls).
    table.insert(lowerCaseFakeChars, lowerCaseChar)
    if not FAKE_LOCALIZED_CHARS[lowerCaseChar:upper()] then
        FAKE_LOCALIZED_CHARS[lowerCaseChar:upper()] = tablex.map(
            (function (lowerCaseFakeChar)
                return lowerCaseFakeChar:upper()
            end),
            lowerCaseFakeChars
        )
    end
end

local STRINGS = require("strings")

local fakeLocalisedStrings = {}

local loadedCustomLocale = {}

local function getLocalisedString(stringId, options)
    options = options or {}

    -- Importing these at module level causes import loops.
    local userSettings = require("data/user_settings")
    local config = require("config")

    local locale = options.forceLocale or userSettings.getUserSetting("locale")
    local stringsToRead = STRINGS
    if love.i18n.isUsingCustomLocale(locale) and loadedCustomLocale.locale ~= locale then
        local customLocaleDataPath, customLocaleDataFilenames = love.i18n.getCustomLocaleDataPathAndFilenames(locale)
        if customLocaleDataPath and tablex.find(customLocaleDataFilenames, "strings.json") then
            local dataString, _ = love.filesystem.read(customLocaleDataPath.."/strings.json")
            local stringsData = json.decode(dataString)

            loadedCustomLocale = {
                locale = locale,
                strings = stringsData,
            }
        end
    end

    if loadedCustomLocale.locale == locale then
        stringsToRead = loadedCustomLocale.strings
    end
    -- zh_CN 汉化：始终读取本地化字符串，不因 global_CJK 回退到英文。
    -- 变量替换逻辑由后续 love.formatString 处理，此处保持不变。
    if (not global_CJK or locale == "zh_CN") and stringsToRead[stringId] and stringsToRead[stringId][locale] and #stringsToRead[stringId][locale] > 0 then
        return stringsToRead[stringId][locale]
    end

    if config.DEBUG.USE_FAKE_LOCALISATIONS_FOR_UNTRANSLATED_STRINGS then
        if fakeLocalisedStrings[stringId] then
            return fakeLocalisedStrings[stringId]
        end

        fakeLocalisedStrings[stringId] = math.withRandomSeed(stringId, (function ()
            local unlocalisedString = options.unlocalisedString
            -- Find any uses of all-caps input identifiers
            -- e.g. PASS, SHOOT etc.
            local input = require("graphics/input")
            local inputIndexes = {}
            for _, actionName in pairs(input.actionNames) do
                local inputIndex = string.find(unlocalisedString, actionName)
                if inputIndex then
                    for i = inputIndex, inputIndex + utf8.len(unlocalisedString) do
                        table.insert(inputIndexes, i)
                    end
                end
            end

            local fakeLocalisedString = ""
            local lastChar = nil
            local shouldRewriteChars = true
            for i = 1, utf8.len(unlocalisedString) do
                local char = utf8.sub(unlocalisedString, i, i)

                -- Don't rewrite chars if inside a {{value}} block.
                if shouldRewriteChars and char == "{" and lastChar == "{" then
                    shouldRewriteChars = false
                elseif not shouldRewriteChars and char == "}" and lastChar == "}" then
                    shouldRewriteChars = true
                end

                if not tablex.find(inputIndexes, i) and shouldRewriteChars and FAKE_LOCALIZED_CHARS[char] then
                    char = table.random(FAKE_LOCALIZED_CHARS[char])
                end
                fakeLocalisedString = fakeLocalisedString..char
                lastChar = char
            end
            return fakeLocalisedString
        end))

        return fakeLocalisedStrings[stringId]
    end

    -- String hasn't been translated, just show it as is.
    return options.unlocalisedString
end

local function i18n(string, values, options)
    values = values or {}
    options = options or {}

    local stringId = string
    if values._id then
        stringId = values._id
    end

    values._gender = values._gender or love.i18n.getActiveGender()

    local localisedString = getLocalisedString(stringId, {
        unlocalisedString = string,
        logContext = options.logContext,
        forceLocale = options.forceLocale,
    })

    return love.formatString(localisedString, values)
end

-- Separate i18n function for dialog strings or any strings that require context around
-- tone, conversational role etc.
local function i18nDialog(string, values)
    local lineIndex = 1
    local context = nil
    for tracebackLine in debug.traceback():gmatch("(.-)\n") do
        if lineIndex == 3 then
            local tracebackLineParts = stringx.split(tracebackLine, "/")
            context = stringx.split(tracebackLineParts[#tracebackLineParts], ".lua")[1]
            break
        end
        lineIndex = lineIndex + 1
    end

    local localisedString = i18n(string, values, {
        logContext = true,
    })

    return localisedString
end

return {
    i18n = i18n,
    i18nDialog = i18nDialog,
}
