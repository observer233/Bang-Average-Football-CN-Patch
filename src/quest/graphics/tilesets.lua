local json = require("deps/json")
local locales = require("data/locales")
local userSettings = require("data/user_settings")

local CACHE_TTL = 10

local function loadTileConversionMap()
    local dataString, _ = love.filesystem.read("assets/images/quest/tilesets/packed/packed_tileset_conversion_map.json")
    return json.decode(dataString)
end

local tileConversionMap = loadTileConversionMap()

local function convertTileIdForPackedTileset(tilesetName, tileId)
    return tileConversionMap[tilesetName][tostring(tileId)]
end

local function getWaterAnimations(topLeftTileIds, gridWidth, gridHeight, tilesetWidth, xOffset, options)
    options = options or {}
    local animationLength = options.animationLength or 4
    local animatedTiles = {}
    for _, topLeftTileId in ipairs(topLeftTileIds) do
        for x = 0, gridWidth - 1 do
            for y = 0, gridHeight - 1 do
                local tileId = topLeftTileId + x + y * tilesetWidth
                animatedTiles[tileId] = {}
                for i = 0, animationLength - 1 do
                    animatedTiles[tileId][i + 1] = tileId + xOffset * i
                end
                if options.includeReverse then
                    for i = 1, animationLength - 2 do
                        animatedTiles[tileId][animationLength + i] = tileId + xOffset * (animationLength - i - 1)
                    end
                end
            end
        end
    end
    return animatedTiles
end

local function getImageLoader(path)
    return function ()
        return love.graphics.newImage(path)
    end
end

local TILESETS = {
    ["1_Generic_16x16"] = {},
    ["2_LivingRoom_16x16"] = {},
    ["3_Bathroom_16x16"] = {},
    ["4_Bedroom_16x16"] = {},
    ["5_Classroom_and_library_16x16"] = {},
    ["6_Music_and_sport_16x16"] = {},
    ["7_Art_16x16"] = {},
    ["12_Kitchen_16x16"] = {},
    ["13_Conference_Hall_16x16"] = {},
    ["14_Basement_16x16"] = {},
    ["15_Christmas_16x16"] = {},
    ["16_Grocery_store_16x16"] = {},
    ["17_Visibile_Upstairs_System_16x16"] = {},
    ["19_Hospital_16x16"] = {},
    ["22_Museum"] = {},
    ["Modern_Office_16x16"] = {},
    ["Room_Builder_16x16"] = {},
    ["Modern_Exteriors_Custom"] = {},
    ["Modern_Exteriors_Complete_Tileset"] = {
        climateOverrides = {
            SPRING = {
                imageLoader = getImageLoader("assets/images/quest/tilesets/Modern_Exteriors_Complete_Tileset_Spring.png"),
            },
            SUMMER = {
                imageLoader = getImageLoader("assets/images/quest/tilesets/Modern_Exteriors_Complete_Tileset_Summer.png"),
            },
            AUTUMN = {
                imageLoader = getImageLoader("assets/images/quest/tilesets/Modern_Exteriors_Complete_Tileset_Autumn.png"),
            },
            WINTER =  {
                imageLoader = getImageLoader("assets/images/quest/tilesets/Modern_Exteriors_Complete_Tileset_Winter.png"),
            },
        },
    },
    ["2_City_16x16"] = {},
    ["3_Buildings_16x16"] = {},
    ["Serene_Village_16x16"] = {},
    ["beach_tileset"] = {},
    ["GK_A5_TSfloors_1"] = {},
    ["GK_B_ObjectsandShadows_1"] = {},
    ["timefantasy_house"] = {},
    ["timefantasy_inside"] = {},
    ["timefantasy_outside"] = {},
    ["timefantasy_doors"] = {},
    ["ff_master_tile_sheet"] = {},
    ["beach_hut"] = {},
    ["future_master_tiles"] = {},
    ["Modern_Interiors_Custom"] = {},
    ["Elthen_Town_Tileset_v1.4"] = {},
    ["Elthen_House_Interior_Tileset"] = {},
    ["locale_specific.en_GB"] = {
        localeOverrides = {
            en_GB = {
                imageLoader = getImageLoader("assets/images/quest/tilesets/locale_specific.en_GB.png"),
            },
            pt_BR = {
                imageLoader = getImageLoader("assets/images/quest/tilesets/locale_specific.pt_BR.png"),
            },
            es_AR = {
                imageLoader = getImageLoader("assets/images/quest/tilesets/locale_specific.es_AR.png"),
            },
        }
    },
}

local customLocaleDataPath, customLocaleDataFilenames = love.i18n.getCustomLocaleDataPathAndFilenames()
if customLocaleDataPath and tablex.find(customLocaleDataFilenames, "tiles.png") then
    local customLocaleTilesPath = customLocaleDataPath.."/tiles.png"
    local locale = userSettings.getUserSetting("locale")
    TILESETS["locale_specific.en_GB"].localeOverrides[locale] = {
        imageLoader = getImageLoader(customLocaleTilesPath),
    }
end

for tilesetName, tilesetData in pairs(TILESETS) do
    tilesetData.name = tilesetName
    tilesetData.imageLoader = getImageLoader("assets/images/quest/tilesets/"..tilesetName..".png")
end

TILESETS.packed = {
    name = "packed",
    alwaysPersist = true,
    imageLoader = getImageLoader(
        "assets/images/quest/tilesets/packed/packed_tileset.en_GB.SPRING.png"
    ),
    -- Populated after construction.
    localeOverrides = {},
    -- Only used as a fallback for custom locales (they'll only ever use
    -- non-locale-specific tiles from this tileset anyway.)
    climateOverrides = {
        SPRING = {
            imageLoader = getImageLoader("assets/images/quest/tilesets/packed/packed_tileset.en_GB.SPRING.png"),
        },
        SUMMER = {
            imageLoader = getImageLoader("assets/images/quest/tilesets/packed/packed_tileset.en_GB.SUMMER.png"),
        },
        AUTUMN = {
            imageLoader = getImageLoader("assets/images/quest/tilesets/packed/packed_tileset.en_GB.AUTUMN.png"),
        },
        WINTER =  {
            imageLoader = getImageLoader("assets/images/quest/tilesets/packed/packed_tileset.en_GB.WINTER.png"),
        },
    },
}

for _, locale in ipairs(locales.ordered) do
    -- zh_CN 汉化：仅当对应 locale 的 packed_tileset 图片资源实际存在时才创建
    -- localeOverride。不存在的 locale（如 zh_CN，未提供本地化 tileset 图）
    -- 会跳过此处，运行时回退到顶层默认的 en_GB 季节图，避免 newImage 加载
    -- 不存在的文件导致崩溃。
    local samplePath = "assets/images/quest/tilesets/packed/packed_tileset."..locale..".SPRING.png"
    if love.filesystem.getInfo(samplePath) then
        TILESETS.packed.localeOverrides[locale] = {
            climateOverrides = {
                SPRING = {
                    imageLoader = getImageLoader(
                        "assets/images/quest/tilesets/packed/packed_tileset."..locale..".SPRING.png"
                    ),
                },
                SUMMER = {
                    imageLoader = getImageLoader(
                        "assets/images/quest/tilesets/packed/packed_tileset."..locale..".SUMMER.png"
                    ),
                },
                AUTUMN = {
                    imageLoader = getImageLoader(
                        "assets/images/quest/tilesets/packed/packed_tileset."..locale..".AUTUMN.png"
                    ),
                },
                WINTER =  {
                    imageLoader = getImageLoader(
                        "assets/images/quest/tilesets/packed/packed_tileset."..locale..".WINTER.png"
                    ),
                },
            },
        }
    end
end

local function getTileset(name, options)
    options = options or {}
    local tileset = TILESETS[name]

    if not tileset then
        -- This shouldn't happen.
        return nil
    end

    tileset.lastRead = love.timer.getTime()
    -- We can optionally hint that this tileset should be cached forever e.g. if a tileset
    -- image is referenced globally/at a module level and will never be GC'd.
    tileset.persist = options.persist or tileset.alwaysPersist
    -- Load tileset images if they aren't currently cached.
    if not tileset.image then
        tileset.image = tileset.imageLoader()
        if tileset.localeOverrides then
            for _, localeOverride in pairs(tileset.localeOverrides) do
                if localeOverride.imageLoader then
                    localeOverride.image = localeOverride.imageLoader()
                end
                if localeOverride.climateOverrides then
                    for _, climateOverride in pairs(localeOverride.climateOverrides) do
                        climateOverride.image = climateOverride.imageLoader()
                    end
                end
            end
        end
        if tileset.climateOverrides then
            for _, climateOverride in pairs(tileset.climateOverrides) do
                climateOverride.image = climateOverride.imageLoader()
            end
        end
        love.log(love.formatString("Tileset cache miss: loading {{tilesetName}} from disk.", {
            tilesetName = tileset.name
        }))
    end

    return tileset
end

local function clearOldLoadedTilesets()
    for name, tileset in pairs(TILESETS) do
        if not tileset.persist and tileset.lastRead and love.timer.getTime() - tileset.lastRead > CACHE_TTL then
            tileset.lastRead = nil
            tileset.image = nil
            if tileset.climateOverrides then
                for _, climateOverride in pairs(tileset.climateOverrides) do
                    climateOverride.image = nil
                end
            end
            if tileset.localeOverrides then
                for _, localeOverride in pairs(tileset.localeOverrides) do
                    localeOverride.image = nil
                end
            end
        end
    end
end

return {
    getTileset = getTileset,
    clearOldLoadedTilesets = clearOldLoadedTilesets,
    convertTileIdForPackedTileset = convertTileIdForPackedTileset,
}
