local json = require("deps/json")

local ITEM_TYPES = {
    DATABASE = "DATABASE",
    HAIRSTYLE = "HAIRSTYLE",
    FACIAL_HAIR = "FACIAL_HAIR",
}

local PREVIEW_IMAGE_MIN_SIZE = 512

local function getLocalDirectoryForItemType(itemType)
    if itemType == ITEM_TYPES.DATABASE then
        return love.globals.directoryNames.databases
    elseif itemType == ITEM_TYPES.HAIRSTYLE then
        return love.globals.directoryNames.customHair
    elseif itemType == ITEM_TYPES.FACIAL_HAIR then
        return love.globals.directoryNames.customFacialHair
    end

    -- Shouldn't ever happen!
    return nil
end

local function getItemMetadata(absoluteItemDirectory)
    local metadataFilePath = absoluteItemDirectory.."/meta.json"
    -- Need to use io here instead of love.filesystem to read absolute paths.
    local metadataFile = io.open(metadataFilePath, "r")
    local metadataString
    if metadataFile then
        -- TODO: error handling.
        metadataString = metadataFile:read("*all")
        io.close(metadataFile)
    end

    if metadataString then
        return json.decode(metadataString)
    end

    return {}
end

-- Fields which shouldn't ever have their fields changed once an item has
-- been uploaded to the workshop at least once. No reason for them to change
-- and forbidding it completely will prevent weird shit happening later if
-- people mess with files.
local SINGLE_WRITE_ITEM_METADATA_KEYS = {
    "workshopItemId",
    "creatorId",
}

local function createOrUpdateItemMetadata(args)
    local absoluteItemDirectory = args.absoluteItemDirectory
    local relativeItemDirectory = args.relativeItemDirectory
    local newMetadata = args.newMetadata

    if relativeItemDirectory and not absoluteItemDirectory then
        absoluteItemDirectory = love.filesystem.getSaveDirectory().."/"..relativeItemDirectory
    end

    local metadata = getItemMetadata(absoluteItemDirectory)

    for key, value in pairs(newMetadata) do
        if tablex.find(SINGLE_WRITE_ITEM_METADATA_KEYS, key) then
            metadata[key] = metadata[key] or value
        else
            metadata[key] = value
        end
    end

    local encodedMetadata = json.encode(metadata)
    local metadataFilePath = absoluteItemDirectory.."/meta.json"
    local metadataFile = io.open(metadataFilePath, "w")
    metadataFile:write(encodedMetadata)
    io.close(metadataFile)

    return metadata
end

-- Doesn't need to support absoluteItemDirectory as we'll never bother validating installed workshop items.
local function validatePreviewImage(args)
    local relativeItemDirectory = args.relativeItemDirectory
    local previewImage = args.previewImage or nil

    if relativeItemDirectory then
        local previewImagePath = relativeItemDirectory.."/preview.png"
        local previewImageInfo = love.filesystem.getInfo(previewImagePath)
        if previewImageInfo and previewImageInfo.type == "file" then
            previewImage = love.graphics.newImage(previewImagePath)
        end
    end

    if previewImage then
        if previewImage:getWidth() < PREVIEW_IMAGE_MIN_SIZE or previewImage:getHeight() < PREVIEW_IMAGE_MIN_SIZE then
            return {
                exists = true,
                tooSmall = true,
            }
        end

        return {
            exists = true,
            tooSmall = false,
        }
    end

    return {
        exists = false,
    }
end

local function copyFilesFromDirectory(readDirectory, writeDirectory)
    love.filesystem.createDirectory(writeDirectory)

    local filenames = love.filesystem.getDirectoryItems(readDirectory)
    for _, filename in pairs(filenames) do
        local readPath = readDirectory.."/"..filename
        local writePath = writeDirectory.."/"..filename
        local fileInfo = love.filesystem.getInfo(readPath)
        if fileInfo.type == "file" then
            local content = love.filesystem.read(readPath)
            local writeSuccess, writeMessage = love.filesystem.write(writePath, content)
        elseif fileInfo.type == "directory" then
            copyFilesFromDirectory(readPath, writePath)
        end
    end
end

local EXPECTED_IMAGES = {
    {
        filename = "match.png",
        minWidth = 128,
        minHeight = 80,
    },
    {
        filename = "story.png",
        minWidth = 48,
        minHeight = 32,
    },
}

local MISSING_ITEM_PREVIEW_IMAGE = love.graphics.newImage("assets/images/ui/missing_custom_appearance_preview.png")

local function validateCustomAppearanceItem(args)
    local itemDirectory = args.itemDirectory
    local relativeItemDirectory = args.relativeItemDirectory
    local absoluteItemDirectory = args.absoluteItemDirectory
    local metadata = args.metadata
    local isSteamWorkshopItem = args.isSteamWorkshopItem
    local steamWorkshop = args.steamWorkshop

    local alreadyUsedItemDirectoryNames = args.alreadyUsedItemDirectoryNames or {}
    local alreadyUsedWorkshopIds = args.alreadyUsedWorkshopIds or {}
    local previewImageCanvasSize = args.previewImageCanvasSize or nil

    local errors = List({})

    local function loadImageByFilename(filename)
        local image = nil
        local isImageValid = nil
        local imageLoadError = nil

        if relativeItemDirectory then
            local expectedImagePath = relativeItemDirectory.."/"..filename
            local expectedImageInfo = love.filesystem.getInfo(expectedImagePath)
            if expectedImageInfo and expectedImageInfo.type == "file" then
                isImageValid, imageLoadError = xpcall((function()
                    image = love.graphics.newImage(expectedImagePath)
                end), debug.traceback)
            end
        elseif absoluteItemDirectory and isSteamWorkshopItem then
            if steamWorkshop then
                local fileDataForImage = steamWorkshop:getFileDataForWorkshopItemId({
                    workshopItemId = args.itemDirectory,
                    filename = filename,
                    readMode = "rb",
                })
                if fileDataForImage then
                    isImageValid, imageLoadError = xpcall((function()
                        image = love.graphics.newImage(fileDataForImage)
                    end), debug.traceback)
                end
            end
        end

        return image, imageLoadError
    end

    for _, expectedImageConfig in ipairs(EXPECTED_IMAGES) do
        local image, imageLoadError = loadImageByFilename(expectedImageConfig.filename)
        
        if image then
            if image:getWidth() < expectedImageConfig.minWidth or image:getHeight() < expectedImageConfig.minHeight then
                table.insert(errors, {
                    message = i18n("Image file is the wrong size: '{{filename}}' (must be at least {{minWidth}}px x {{minHeight}}px)", {
                        filename = expectedImageConfig.filename,
                        minWidth = expectedImageConfig.minWidth,
                        minHeight = expectedImageConfig.minHeight,
                    }),
                    filename = expectedImageConfig.filename,
                })
            end
        elseif imageLoadError then
            table.insert(errors, {
                message = i18n("Image file is invalid: '{{filename}}'", {
                    filename = expectedImageConfig.filename,
                }),
                filename = expectedImageConfig.filename,
            })
        else
            table.insert(errors, {
                message = i18n("Missing image file: '{{filename}}'", {
                    filename = expectedImageConfig.filename,
                }),
                filename = expectedImageConfig.filename,
            })
        end
    end

    table.sort(errors, (function (a, b)
        return a.filename < b.filename
    end))

    -- Not using `getItemMetadata()` here since this is a local-item-only case
    -- (installed workshop items will already have metadata available).
    if not metadata and relativeItemDirectory then
        local metadataFilePath = relativeItemDirectory.."/meta.json"
        local metadataFileInfo = love.filesystem.getInfo(metadataFilePath)
        if metadataFileInfo and metadataFileInfo.type == "file" then
            local metadataString, _ = love.filesystem.read(metadataFilePath)
            metadata = json.decode(metadataString)
        end
    end

    -- If local item has already 'claimed' an item name/ID, a Steam Workshop item should be prevented from
    -- using it as well so we only have one instance of any name/ID.
    if isSteamWorkshopItem and metadata then
        if tablex.find(alreadyUsedItemDirectoryNames, metadata.id) then
            table.insert(errors, {
                message = i18n("Item ID '{{itemId}}' is already in use by a local custom appearance item. This Workshop item will not be loaded.", {
                    itemId = metadata.id,
                }),
                filename = "",
            })
        elseif alreadyUsedWorkshopIds[metadata.id] then
            table.insert(errors, {
                message = i18n("Another Steam Workshop item with the same ID '{{itemId}}' ('{{workshopItemId}}') has already been loaded.", {
                    itemId = metadata.id,
                    workshopItemId = alreadyUsedWorkshopIds[metadata.id],
                }),
                filename = "",
            })
        end
    end

    local previewImageCanvas
    local previewImageValidation
    if previewImageCanvasSize then
        previewImageCanvas = love.graphics.newCanvas(previewImageCanvasSize, previewImageCanvasSize)
        previewImageCanvas:setFilter("linear", "linear", 32)

        local previewImage, previewImageLoadError = loadImageByFilename("preview.png")
        if previewImageLoadError then
            previewImageValidation = {
                exists = true,
                isCorrupt = true,
            }
        else
            previewImageValidation = validatePreviewImage({
                previewImage = previewImage,
            })
        end
        if not previewImageValidation.exists or previewImageValidation.isCorrupt then
            previewImage = MISSING_ITEM_PREVIEW_IMAGE
        end
        previewImage:setFilter("linear", "linear")

        local previewImageScale = math.floor(
            math.min(
                previewImage:getWidth() / previewImageCanvasSize,
                previewImage:getHeight() / previewImageCanvasSize
            )
        )

        love.graphics.pushCanvas(previewImageCanvas)
        love.graphics.draw(
            previewImage,
            (previewImageCanvasSize - previewImage:getWidth() / previewImageScale) / 2,
            (previewImageCanvasSize - previewImage:getHeight() / previewImageScale) / 2,
            0,
            1 / previewImageScale,
            1 / previewImageScale
        )
        love.graphics.popCanvas()
    end

    return {
        itemDirectory = itemDirectory,
        relativeItemDirectory = relativeItemDirectory,
        absoluteItemDirectory = absoluteItemDirectory,
        metadata = metadata,
        errors = errors,
        isSteamWorkshopItem = isSteamWorkshopItem,
        previewImageCanvas = previewImageCanvas,
        previewImageValidation = previewImageValidation,
    }
end

local function maybeCopyHelpFiles(args)
    local sourceDirectory = args.sourceDirectory
    local destinationDirectory = args.destinationDirectory

    local customItemHelpDirectory = destinationDirectory

    if love.filesystem.getInfo(customItemHelpDirectory) then
        love.log(fStr("maybeCopyHelpFiles(): '{{customItemHelpDirectory}}' already exists; skipping copying files.", {
            customItemHelpDirectory = customItemHelpDirectory
        }))
    else
        love.log(fStr("maybeCopyHelpFiles(): '{{customItemHelpDirectory}}' does not exist; copying files.", {
            customItemHelpDirectory = customItemHelpDirectory
        }))
        copyFilesFromDirectory(sourceDirectory, destinationDirectory)
        love.log(fStr("maybeCopyHelpFiles(): files copied into '{{customItemHelpDirectory}}' successfully.", {
            customItemHelpDirectory = customItemHelpDirectory
        }))
    end
end

return {
    ITEM_TYPES = ITEM_TYPES,
    PREVIEW_IMAGE_MIN_SIZE = PREVIEW_IMAGE_MIN_SIZE,
    getLocalDirectoryForItemType = getLocalDirectoryForItemType,
    getItemMetadata = getItemMetadata,
    createOrUpdateItemMetadata = createOrUpdateItemMetadata,
    validatePreviewImage = validatePreviewImage,
    validateCustomAppearanceItem = validateCustomAppearanceItem,
    maybeCopyHelpFiles = maybeCopyHelpFiles,
    -- zh_CN 汉化：导出 copyFilesFromDirectory 供 database.lua 部署内置数据库使用。
    copyFilesFromDirectory = copyFilesFromDirectory,
}
