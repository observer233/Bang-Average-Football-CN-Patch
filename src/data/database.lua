local config = require("config")
local json = require("deps/json")
local players = require("data/players")
local playersData = require("data/players_data")
local teamsData = require("data/teams_data")
local validateDatabase = require("data/validate_database")
local utf8 = require("deps/utf8")
local DATA = require("data/data")
local CONSTANTS = require("data/constants")
local WrappedSteam = require("steam/wrapped_steam")
local customContentUtils = require("utils/custom_content_utils")

local DATABASE_CREATION_STRATEGIES = {
    EMPTY = "EMPTY",
    CLONE = "CLONE",
}

-- TODO: can this allow special characters? Am I overly worried about filesystems allowing special characters?
local ALLOWED_CHARS_FOR_FILENAMES_AS_STRING = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

local ALLOWED_CHARS_FOR_FILENAMES = {}
for i = 1, utf8.len(ALLOWED_CHARS_FOR_FILENAMES_AS_STRING) do
    local char = utf8.sub(ALLOWED_CHARS_FOR_FILENAMES_AS_STRING, i, i)
    table.insert(ALLOWED_CHARS_FOR_FILENAMES, char)
end

local databaseSummaries = {}

local function getDirectoryForDatabase(databaseName)
    return love.globals.directoryNames.databases.."/"..databaseName
end

local function getPathForDatabase(databaseName)
    local databaseDirectory = getDirectoryForDatabase(databaseName)
    love.filesystem.createDirectory(databaseDirectory)
    return databaseDirectory.."/database.json"
end

local function createSoftDeletedPathForDatabase(databaseName)
    local deletedDatabaseDirectory = love.globals.directoryNames.databasesDeleted.."/"..databaseName
    love.filesystem.createDirectory(deletedDatabaseDirectory)
    return deletedDatabaseDirectory.."/database_deleted_at_"..os.date("%Y%m%d_%H%M%S")..".json"
end

local function loadRawDatabase(databaseName, options)
    options = options or {}

    local rawDatabaseString
    if options.isSteamWorkshopItem then
        local steamWorkshop = WrappedSteam:getSteamWorkshop()
        -- `workshopItemId` is just the database name.
        local installedItem = steamWorkshop:getInstalledItemFromWorkshopItemId(databaseName)
        local fileDataForDatabase = steamWorkshop:getFileDataForWorkshopItemId({
            workshopItemId = installedItem.workshopItemId,
            filename = "database.json",
            readMode = "r",
        })
        if fileDataForDatabase then
            rawDatabaseString = fileDataForDatabase
        end
    else
        local databasePath = getPathForDatabase(databaseName)
        local dataString, _ = love.filesystem.read(databasePath)
        rawDatabaseString = dataString
    end

    local rawDatabase
    -- Not using xpcall/debug.traceback here as we're only interested in the first line of any error.
    local didParseRawDatabase, parseError = pcall((function ()
        rawDatabase = json.decode(rawDatabaseString)
    end))
    -- Not valid JSON, file is corrupt.
    if not didParseRawDatabase then
        local invalidJsonValidationResult = validateDatabase.getInvalidJsonValidationResult(parseError)
        
        return {
            data = nil,
            displayName = databaseName,
            fatalErrors = invalidJsonValidationResult.fatalErrors,
            errors = {},
            warnings = {},
        }
    end
    local rawDatabaseValidationResult = validateDatabase.validateRawDatabase(rawDatabase)

    local displayName = databaseName
    if rawDatabase.display_name then
        displayName = rawDatabase.display_name
    end

    -- Default to male for legacy databases pre-gender field.
    if not rawDatabase.gender then
        rawDatabase.gender = "male"
    end

    return {
        data = rawDatabase,
        displayName = displayName,
        fatalErrors = rawDatabaseValidationResult.fatalErrors,
        errors = rawDatabaseValidationResult.errors,
        warnings = rawDatabaseValidationResult.warnings,
    }
end

local function removeQuestSpecificDataFromDefaultDatabase(initialData, options)
    options = options or {}

    -- Filter out 'Your Team FC' (used for quest) and moon team.
    initialData.teams = tablex.filter(
        initialData.teams,
        (function (teamData)
            return (
                (teamData.id ~= CONSTANTS.SPECIAL_TEAM_IDS.MOON or options.includeMoonTeam) and
                teamData.id ~= CONSTANTS.SPECIAL_TEAM_IDS.QUEST_USER
            )
        end)
    )

    -- Filter out moon team players, but keep 'Your Team FC' players
    -- as free agents.
    if not options.includeMoonTeam then
        initialData.players = tablex.filter(
            initialData.players,
            (function (playerData)
                return (
                    playerData.team_id ~= CONSTANTS.SPECIAL_TEAM_IDS.MOON
                )
            end)
        )
    end
    for _, playerData in pairs(initialData.players) do
        if playerData.team_id == CONSTANTS.SPECIAL_TEAM_IDS.QUEST_USER then
            playerData.team_id = nil
        end
    end

    -- Scrap unused fields.
    for _, teamData in pairs(initialData.teams) do
        teamData.abbreviation = nil
        teamData.players = nil
    end
    for _, playerData in pairs(initialData.players) do
        playerData.hidden = nil
    end

    -- 'Ungender' player infos.
    if options.genderToClone then
        for _, playerData in pairs(initialData.players) do
            playerData.info = playerData.info[options.genderToClone]
        end
    end

    -- We're not allowing non-string ids in custom databases.
    for _, player in ipairs(initialData.players) do
        player.id = tostring(player.id)
        if player.team_id then
            player.team_id = tostring(player.team_id)
        end
    end
    for _, team in ipairs(initialData.teams) do
        team.id = tostring(team.id)
        for index, playerId in ipairs(team.first_xi) do
            team.first_xi[index] = tostring(playerId)
        end
    end
end

local function saveDatabase(databaseName, rawDatabase)
    local encodedData = json.encode(rawDatabase)
    local databasePath = getPathForDatabase(databaseName)
    love.filesystem.write(databasePath, encodedData)

    love.log(fStr("saveDatabase: saved database to {{databasePath}} (length = {{length}})", {
        databasePath = databasePath,
        length = #encodedData,
    }))
end

local function addDatabase(args)
    local databaseName = args.databaseName
    local creationStrategy = args.creationStrategy
    -- Only provided for CLONE_OTHER creation strategy.
    local cloneFromDatabaseName = args.cloneFromDatabaseName
    local genderToClone = args.genderToClone or nil

    local initialData = {
        gender = genderToClone or "male",
        players = {},
        teams = {},
    }
    local fatalErrorsForInitialData = {}
    local errorsForInitialData = {}
    local warningsForInitialData = {}
    if creationStrategy == DATABASE_CREATION_STRATEGIES.CLONE then
        if cloneFromDatabaseName then
            local databaseSummary = databaseSummaries[cloneFromDatabaseName]
            local isSteamWorkshopItem = databaseSummary.isSteamWorkshopItem

            local rawDatabaseToCloneLoadResult = loadRawDatabase(cloneFromDatabaseName, {
                isSteamWorkshopItem = isSteamWorkshopItem,
            })
            initialData = table.deepCopy(rawDatabaseToCloneLoadResult.data)
            fatalErrorsForInitialData = rawDatabaseToCloneLoadResult.fatalErrors
            errorsForInitialData = rawDatabaseToCloneLoadResult.errors
            warningsForInitialData = rawDatabaseToCloneLoadResult.warnings
        else
            initialData = table.deepCopy(DATA)

            removeQuestSpecificDataFromDefaultDatabase(initialData, {
                genderToClone = genderToClone,
            })

            -- This is amazing. Turns out the original database wasn't technically valid as
            -- one team name was too long. To prevent this new database showing an error,
            -- quietly rename the team.
            for _, teamData in pairs(initialData.teams) do
                if teamData.short_name == "Wivelsbury Heath" then
                    teamData.short_name = "Wivelsbury H."
                    break
                end
            end

            initialData.gender = genderToClone
        end
    end
    initialData.display_name = databaseName

    local filenameForDatabase = ""
    for i = 1, utf8.len(databaseName) do
        local char = utf8.sub(databaseName, i, i)
        if tablex.find(ALLOWED_CHARS_FOR_FILENAMES, char) then
            filenameForDatabase = filenameForDatabase..char
        end
    end
    -- In the unlikely event that none of the chars were usable, default to something simple.
    if #filenameForDatabase == 0 then
        filenameForDatabase = "database"
    end
    filenameForDatabase = filenameForDatabase.."_"..love.uuid(4)

    databaseSummaries[filenameForDatabase] = {
        displayName = databaseName,
        playerCount = #initialData.players,
        teamCount = #initialData.teams,
        fatalErrors = fatalErrorsForInitialData,
        errors = errorsForInitialData,
        warnings = warningsForInitialData,
    }

    love.log(fStr("addDatabase: created new database {{databaseName}} / '{{displayName}}'", {
        databaseName = filenameForDatabase,
        displayName = databaseName,
    }))
    saveDatabase(filenameForDatabase, initialData)

    return filenameForDatabase
end

local function loadDatabase(databaseName, options)
    options = options or {}

    local isSteamWorkshopItem = false
    if options.forceIsSteamWorkshopItem ~= nil then
        isSteamWorkshopItem = options.forceIsSteamWorkshopItem
    else
        local databaseSummary = databaseSummaries[databaseName]
        isSteamWorkshopItem = databaseSummary.isSteamWorkshopItem
    end

    local rawDatabaseLoadResult = loadRawDatabase(databaseName, {
        isSteamWorkshopItem = isSteamWorkshopItem,
    })

    if #rawDatabaseLoadResult.fatalErrors > 0 or #rawDatabaseLoadResult.errors > 0 then
        return {
            database = nil,
            -- Prioritise name in db file (if provided) rather than filename.
            displayName = rawDatabaseLoadResult.displayName or databaseName,
            fatalErrors = rawDatabaseLoadResult.fatalErrors,
            errors = rawDatabaseLoadResult.errors,
            warnings = {},
        }
    end

    local rawDatabase = rawDatabaseLoadResult.data

    local customDatabasePlayersData = playersData.formatRawPlayersData(
        rawDatabase.players,
        players.setCalculatedFieldsForPlayerData
    )

    local customDatabaseTeamsData = teamsData.formatRawTeamsData(rawDatabase.teams, {
        playersData = customDatabasePlayersData,
    })

    return {
        database = {
            players = customDatabasePlayersData,
            teams = customDatabaseTeamsData,
        },
        -- Prioritise name in db file (if provided) rather than filename.
        displayName = rawDatabaseLoadResult.displayName or databaseName,
        fatalErrors = {},
        errors = {},
        warnings = rawDatabaseLoadResult.warnings,
    }
end

-- Lists all valid .json files in custom/databases. Currently doesn't read any of them.
local function listDatabases(options)
    if not config.ALLOW_CUSTOM_CONTENT then
        return List({})
    end

    options = options or {}

    local databaseDirectories = love.filesystem.getDirectoryItems(love.globals.directoryNames.databases)
    local validDatabaseDirectories = tablex.filter(
        databaseDirectories,
        (function (databaseDirectory)
            -- Check the directory isn't a private directory (e.g. "_deleted").
            if string.sub(databaseDirectory, 1, 1) == "_" then
                return false
            end
        
            -- Check a valid JSON file exists. We don't care about any other files.
            if not love.filesystem.getInfo(love.globals.directoryNames.databases.."/"..databaseDirectory.."/database.json") then
                return false
            end

            return true
        end)
    )
    local databaseNames = tablex.map(
        (function (databaseDirectory)
            return {
                name = databaseDirectory,
                isSteamWorkshopItem = false,
            }
        end),
        validDatabaseDirectories
    )

    local steamWorkshop = WrappedSteam:getSteamWorkshop()
    if steamWorkshop and options.includeSteamWorkshopItems then
        local installedItems = steamWorkshop:getInstalledItemsForItemType("DATABASE")
        for _, installedItem in ipairs(installedItems) do
            table.insert(databaseNames, {
                name = tostring(installedItem.workshopItemId),
                isSteamWorkshopItem = true,
            })
        end
    end

    table.sort(databaseNames, (function (a, b)
        return a.name < b.name
    end))

    return databaseNames
end

local function getCoroutineForLoadingDatabaseSummaries()
    return coroutine.create((function ()
        -- Load into a temporary variable so we maintain the old one for UIs
        -- while the coroutine is running.
        local loadedDatabaseSummaries = {}

        local databaseNames = listDatabases({
            includeSteamWorkshopItems = true,
        })

        coroutine.yield()

        for _, databaseNameData in pairs(databaseNames) do
            local databaseName = databaseNameData.name
            local loadDatabaseResult = loadDatabase(databaseName, {
                forceIsSteamWorkshopItem = databaseNameData.isSteamWorkshopItem,
            })
            if #loadDatabaseResult.fatalErrors > 0 or #loadDatabaseResult.errors > 0 then
                loadedDatabaseSummaries[databaseName] = {
                    displayName = loadDatabaseResult.displayName,
                    fatalErrors = loadDatabaseResult.fatalErrors,
                    errors = loadDatabaseResult.errors,
                    warnings = loadDatabaseResult.warnings,
                    isSteamWorkshopItem = databaseNameData.isSteamWorkshopItem,
                }
            else
                local database = loadDatabaseResult.database
                loadedDatabaseSummaries[databaseName] = {
                    displayName = loadDatabaseResult.displayName,
                    playerCount = #tablex.keys(database.players),
                    teamCount = #database.teams,
                    fatalErrors = {},
                    errors = {},
                    warnings = loadDatabaseResult.warnings,
                    isSteamWorkshopItem = databaseNameData.isSteamWorkshopItem,
                }
            end
            coroutine.yield()
        end

        databaseSummaries = loadedDatabaseSummaries
    end))
end

local function getDatabaseSummaries()
    return databaseSummaries
end

local function deleteDatabase(databaseName)
    -- Soft delete files so they can be recovered. Create new file in
    -- 'deleted' subdirectory, copy database contents to new file, and
    -- delete the old file.
    local databasePath = getPathForDatabase(databaseName)
    local databaseFile = love.filesystem.newFile(databasePath)
    local softDeletedDatabasePath = createSoftDeletedPathForDatabase(databaseName)
    local softDeletedDatabaseFile = love.filesystem.newFile(softDeletedDatabasePath)

    softDeletedDatabaseFile:open("w")
    databaseFile:open("r")

    softDeletedDatabaseFile:write(databaseFile:read())
    softDeletedDatabaseFile:flush()

    databaseFile:close()
    softDeletedDatabaseFile:close()

    -- Need to delete everything in the directory in order to delete the directory itself.
    -- The reason we need to do this in a full brute force manner is because we can't trust
    -- users to keep these directories clean, so just deleting database.json may not be enough
    -- to then be able to delete the containing directory (e.g. if user has added other files
    -- for some reason). 
    local function recursivelyDeleteFiles(fileOrDirectoryPath)
        local fileOrDirectoryInfo = love.filesystem.getInfo(fileOrDirectoryPath)
        if fileOrDirectoryInfo.type == "directory" then
            local directoryItems = love.filesystem.getDirectoryItems(fileOrDirectoryPath)
            for _, directoryItem in pairs(directoryItems) do
                recursivelyDeleteFiles(fileOrDirectoryPath.."/"..directoryItem)
            end
        end
        love.filesystem.remove(fileOrDirectoryPath)
    end

    local databaseDirectory = getDirectoryForDatabase(databaseName)
    recursivelyDeleteFiles(databaseDirectory)

    databaseSummaries[databaseName] = nil

    love.log(fStr("deleteDatabase: deleted database at {{databasePath}}", {
        databasePath = databasePath,
    }))
end

local function maybeCopyHelpFiles()
    if not config.ALLOW_CUSTOM_CONTENT then
        return
    end

    local sourceDirectory = "data/custom_database/help"
    local destinationDirectory = love.globals.directoryNames.databases.."/_help"
    customContentUtils.maybeCopyHelpFiles({
        sourceDirectory = sourceDirectory,
        destinationDirectory = destinationDirectory,
    })
end

-- zh_CN 汉化补丁：将游戏源码包内置的真实球员数据库（位于 data/custom_databases/）
-- 部署到 <saveDir>/custom/databases/，让用户在「新建存档」界面能直接选择
-- 21-22 英超 / 13-14 西甲 数据库。
--
-- 原版游戏只扫描 <saveDir>/custom/databases/ 下的子目录（见 listDatabases），
-- 源码包内的 data/custom_databases/ 不会被自动发现，因此需要在启动时部署。
-- 每次启动都覆盖复制，保证补丁更新后内置数据库内容能同步到用户存档目录。
local BUNDLED_DATABASES_SOURCE_DIRECTORY = "data/custom_databases"

local function maybeCopyBundledDatabases()
    if not config.ALLOW_CUSTOM_CONTENT then
        return
    end

    -- 源码包中可能没有内置数据库目录（原版游戏没有），此时直接跳过。
    local sourceInfo = love.filesystem.getInfo(BUNDLED_DATABASES_SOURCE_DIRECTORY)
    if not sourceInfo or sourceInfo.type ~= "directory" then
        return
    end

    local bundledDatabaseDirectories = love.filesystem.getDirectoryItems(BUNDLED_DATABASES_SOURCE_DIRECTORY)
    for _, databaseName in ipairs(bundledDatabaseDirectories) do
        -- 跳过私有目录（_ 开头，如 _help）和非目录文件
        if string.sub(databaseName, 1, 1) ~= "_" then
            local sourcePath = BUNDLED_DATABASES_SOURCE_DIRECTORY.."/"..databaseName
            local dirInfo = love.filesystem.getInfo(sourcePath)
            if dirInfo and dirInfo.type == "directory" then
                -- 必须存在 database.json 才认为是有效数据库
                local databaseJsonInfo = love.filesystem.getInfo(sourcePath.."/database.json")
                if databaseJsonInfo and databaseJsonInfo.type == "file" then
                    local destinationPath = love.globals.directoryNames.databases.."/"..databaseName
                    love.log(fStr("maybeCopyBundledDatabases(): deploying bundled database '{{name}}' to '{{destination}}'", {
                        name = databaseName,
                        destination = destinationPath,
                    }))
                    -- 强制覆盖复制，保证补丁更新后内置数据库内容能同步到用户存档目录。
                    customContentUtils.copyFilesFromDirectory(sourcePath, destinationPath)
                end
            end
        end
    end
end

return {
    addDatabase = addDatabase,
    DATABASE_CREATION_STRATEGIES = DATABASE_CREATION_STRATEGIES,
    removeQuestSpecificDataFromDefaultDatabase = removeQuestSpecificDataFromDefaultDatabase,
    saveDatabase = saveDatabase,
    loadDatabase = loadDatabase,
    loadRawDatabase = loadRawDatabase,
    listDatabases = listDatabases,
    getDatabaseSummaries = getDatabaseSummaries,
    getCoroutineForLoadingDatabaseSummaries = getCoroutineForLoadingDatabaseSummaries,
    deleteDatabase = deleteDatabase,
    maybeCopyHelpFiles = maybeCopyHelpFiles,
    -- zh_CN 汉化：导出部署内置数据库的函数。
    maybeCopyBundledDatabases = maybeCopyBundledDatabases,
}
