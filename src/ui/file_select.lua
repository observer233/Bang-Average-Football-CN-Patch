
local card = require("ui/card")
local text = require("graphics/text")
local fonts = require("assets/fonts")
local palette = require("data/palette")
local teamManagement = require("ui/team_management")
local kitPreview = require("graphics/kit_preview")
local ICONS = require("ui/icons")
local uiUtils = require("utils/ui_utils")
local textUtils = require("utils/text_utils")
local leagueUtils = require("utils/league_utils")
local GLYPHS = require("graphics/glyphs")

local LEGACY_FILE_RIBBON_IMAGE = love.graphics.newImage("assets/images/ui/file_select_1.0_ribbon.png")

local NO_DATA_TEXT_QUEST = i18n("Create New Story File")
local NO_DATA_TEXT_LEAGUE = i18n("Create New Tournament File")
local NO_DATA_TEXT_FOR_TEAM_SELECT = i18n("No Data")
local CORRUPTED_FILE_TEXT = i18n("Data Corrupted - Try Restoring Backup")
local CORRUPTED_FILE_SHORT_TEXT = i18n("Data Corrupted")
local INCOMPATIBLE_FILE_TEXT = i18n("Incompatible Data")
local INCOMPATIBLE_FILE_SHORT_TEXT = i18n("Incompatible")

local TROPHY_ICONS_FOR_DIVISIONS = {
    ICONS.TROPHY.GOLD,
    ICONS.TROPHY.SILVER,
    ICONS.TROPHY.BRONZE,
}

local FILE_BUTTON_HEIGHT = teamManagement.playerPreviewHeight
local PLAYER_PREVIEW_WIDTH = 240
local SLOT_NUMBER_WIDTH = 32
-- This calculation is the width of 3 trophies plus buffer. Even though we should trophy slots by default
-- in post-1.1 files, we're keeping this calculation and value for posterity and consistency respectively.
local TEAM_PREVIEW_WIDTH = (8 + 32 + 8 + 32 + 8 + 32 + 8) -- 128
local FILE_BUTTON_WIDTH = 8 + SLOT_NUMBER_WIDTH + PLAYER_PREVIEW_WIDTH + TEAM_PREVIEW_WIDTH + 8

local LEAGUE_TEAM_PREVIEW_WIDTH = 16 + 48 + 8 + 48 + 16

local FILE_BUTTON_FOR_TEAM_SELECT_BUFFER = 8
local FILE_BUTTON_FOR_TEAM_SELECT_WIDTH = 128
local FILE_BUTTON_FOR_TEAM_SELECT_HEIGHT = FILE_BUTTON_FOR_TEAM_SELECT_BUFFER + 16 + 40 + FILE_BUTTON_FOR_TEAM_SELECT_BUFFER

local function drawQuestDataForFileButton(args)
    local questData = args.questData
    local isLegacyFile = args.isLegacyFile
    local x = args.x
    local y = args.y
    local scale = args.scale

    local teamData = questData:getUserTeamData()
    local leagueData = questData:getLeagueData()

    -- We're drawing the regular player preview seen in team management, and then
    -- cheekily drawing the year/gameweek text over where the stats should be.
    teamManagement.drawPlayerPreview(
        questData:getUserPlayerData(),
        leagueData.gender,
        teamData,
        false,
        teamData.kits.home,
        x,
        y,
        PLAYER_PREVIEW_WIDTH * scale,
        scale,
        {
            hideCard = true,
            hideStats = true,
        }
    )

    local yearGameweekText = i18n("Year {{year}} - Gameweek {{week}}", {
        year = leagueData.currentSeason,
        week = leagueData.nextGameweek,
    })
    -- zh_CN 汉化：用固定的可用宽度而非 fonts.HUD:getWidth（中文返回 0），
    -- 防止触发紧凑框兜底右对齐导致文字刺破卡片。
    local questYearGameweekBoxWidth = (PLAYER_PREVIEW_WIDTH - 64) * scale
    text.printCentreVertical(
        yearGameweekText,
        x + 64 * scale,
        y + (8 + 44) * scale,
        questYearGameweekBoxWidth,
        32 * scale,
        fonts.HUD,
        scale,
        text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
    )

    local teamPreviewX = x + PLAYER_PREVIEW_WIDTH * scale
    local shirtsX = teamPreviewX + (TEAM_PREVIEW_WIDTH - 96)/2 * scale
    local shirtY = y + 10 * scale

    card.draw(
        card.STYLES.INSET,
        teamPreviewX,
        y + 8 * scale,
        TEAM_PREVIEW_WIDTH,
        FILE_BUTTON_HEIGHT - 16,
        scale
    )
    kitPreview.drawShirt(
        teamData.kits.home,
        shirtsX,
        shirtY,
        scale
    )
    kitPreview.drawShirt(
        teamData.kits.away,
        shirtsX + 48 * scale,
        shirtY,
        scale
    )

    local hasDefeatedMoonTeam = questData:getGlobal("hasDefeatedMoonTeam")
    local divisionsWon = questData:getDivisionsWon()

    local trophiesX
    local maxNonAlienTrophies
    if isLegacyFile then
        trophiesX = teamPreviewX + 8 * scale
        maxNonAlienTrophies = 3
    else
        trophiesX = teamPreviewX + 4 * scale
        maxNonAlienTrophies = 4
    end
    local trophiesY = y + 48 * scale

    for trophyIndex = 1, maxNonAlienTrophies do
        local divisionIndex = 4 - trophyIndex
        local trophyX
        if isLegacyFile then
            trophyX = trophiesX + (trophyIndex - 1) * (32 + 8) * scale
            -- Squish trophies to make room for alien trophy if user has it.
            if hasDefeatedMoonTeam then
                trophyX = trophiesX + (trophyIndex - 1) * (32 - 6) * scale
            end
        else
            -- Need to make room for the cup as well.
            trophyX = trophiesX + (trophyIndex - 1) * (32 - 3) * scale
            if hasDefeatedMoonTeam then
                trophyX = trophiesX + (trophyIndex - 1) * (32 - 10) * scale
            end
        end

        local trophyIcon = ICONS.TROPHY.EMPTY
        local trophyIconAlpha = 0.75
        if divisionIndex > 0 and tablex.find(divisionsWon, divisionIndex) then
            trophyIcon = TROPHY_ICONS_FOR_DIVISIONS[divisionIndex]
            trophyIconAlpha = 1
        elseif trophyIndex == 4 and questData:getGlobal("hasWonCup") then
            trophyIcon = ICONS.TROPHY.CUP
            trophyIconAlpha = 1
        end

        uiUtils.drawWithShadow(
            (function (xOffset, yOffset)
                trophyIcon:draw(
                    trophyX + xOffset,
                    trophiesY + yOffset,
                    0,
                    scale * 2,
                    scale * 2
                )
            end),
            {
                depth = 1 * scale,
                alpha = trophyIconAlpha,
            }
        )
    end

    if hasDefeatedMoonTeam then
        local alienTrophyX
        if isLegacyFile then
            alienTrophyX = trophiesX + 3 * (32 - 6) * scale
        else
            alienTrophyX = trophiesX + 4 * (32 - 10) * scale
        end
        uiUtils.drawWithShadow(
            (function (xOffset, yOffset)
                ICONS.TROPHY.ALIEN:draw(
                    alienTrophyX + xOffset,
                    trophiesY + yOffset,
                    0,
                    scale * 2,
                    scale * 2
                )
            end),
            {
                depth = 1 * scale,
            }
        )
    end
end

local function drawLeagueDataForFileButton(args)
    local leagueData = args.leagueData
    local x = args.x
    local y = args.y
    local scale = args.scale

    local contentY = y + 8 * scale

    local teamPreviewX = x + 8 * scale
    local shirtsX = teamPreviewX + (LEAGUE_TEAM_PREVIEW_WIDTH - (48 + 8 + 48))/2 * scale
    local shirtY = contentY + (6 + 16 + 2) * scale

    local teamData = leagueData.teamsData[leagueData.userTeamId]
    card.draw(
        card.STYLES.INSET,
        teamPreviewX,
        contentY,
        LEAGUE_TEAM_PREVIEW_WIDTH,
        FILE_BUTTON_HEIGHT - 16,
        scale
    )
    kitPreview.drawShirt(
        teamData.kits.home,
        shirtsX,
        shirtY,
        scale
    )
    kitPreview.drawShirt(
        teamData.kits.away,
        shirtsX + (48 + 8) * scale,
        shirtY,
        scale
    )
    local primaryTextColor, secondaryTextColor = palette.getColorsForKit(teamData.kits.home)
    text.printCentreVertical(
        teamData.shortName,
        teamPreviewX,
        contentY + 6 * scale,
        LEAGUE_TEAM_PREVIEW_WIDTH * scale,
        16 * scale,
        fonts.HUD,
        scale,
        text.styleBuilders.outlinedSmallText(primaryTextColor, secondaryTextColor, 1)
    )

    local rightColumnTextX = teamPreviewX + (LEAGUE_TEAM_PREVIEW_WIDTH + 8) * scale
    -- zh_CN 汉化：右栏文本可用宽度。原版用 fonts.HUD:getWidth(text) 做紧凑框宽度，
    -- 但 ImageFont 对中文 getWidth 返回 0，导致 width<=0 触发兜底右对齐，
    -- 多行文本纵向叠加（原 18px 行距下中文高度不足）。改用固定的右栏可用宽度，
    -- 使 printCentreVertical 在框内正确居中，行距按动态行高递增拉开。
    local rightColumnWidth = FILE_BUTTON_WIDTH - 8 - SLOT_NUMBER_WIDTH - PLAYER_PREVIEW_WIDTH - TEAM_PREVIEW_WIDTH - 8 - LEAGUE_TEAM_PREVIEW_WIDTH - 8
    if rightColumnWidth < 48 then
        rightColumnWidth = 48
    end
    local rightColumnBoxWidth = rightColumnWidth * scale
    -- zh_CN 汉化：动态行高。中文 TTF 行高约 16px，按 1.2 倍系数留间距，下限 18px。
    -- 原版硬编码 18/36/54 行距对英文小字号合适，但中文需拉开。
    local lineGap = 18
    if fonts.isZhCN and fonts.isZhCN() then
        local fontLineHeight = fonts.resolveFontForCJK(fonts.HUD):getHeight()
        lineGap = math.max(18, math.floor(fontLineHeight * 1.2))
    end
    local row1Y = contentY
    local row2Y = contentY + lineGap * scale
    local row3Y = contentY + lineGap * 2 * scale
    local row4Y = contentY + lineGap * 3 * scale

    local yearGameweekText = i18n("Year {{year}} - Gameweek {{week}}", {
        year = leagueData.currentSeason,
        week = leagueData.nextGameweek,
    })
    text.printCentreVertical(
        yearGameweekText,
        rightColumnTextX,
        row1Y,
        rightColumnBoxWidth,
        16 * scale,
        fonts.HUD,
        scale,
        text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
    )

    local currentSeason = leagueData.seasons[leagueData.currentSeason]

    local leaguePhaseSetupText = nil
    if #currentSeason.divisions > 0 then
        local formattedLeagueFormat
        if leagueData.leagueFormat == "DIVISIONS" then
            formattedLeagueFormat = i18n("Divisions")
        elseif leagueData.leagueFormat == "GROUPS" then
            formattedLeagueFormat = i18n("Groups")
        end

        if currentSeason.knockoutPhase then
            leaguePhaseSetupText = formattedLeagueFormat.." + "..i18n("Knockout")
        else
            leaguePhaseSetupText = formattedLeagueFormat
        end
    end

    local leagueSetupText
    if leaguePhaseSetupText then
        leagueSetupText = leaguePhaseSetupText
        if currentSeason.cup then
            leagueSetupText = leaguePhaseSetupText.." + "..i18n("Cup")
        end
    else
        leagueSetupText = i18n("Cup")
    end

    text.printCentreVertical(
        leagueSetupText,
        rightColumnTextX,
        row2Y,
        rightColumnBoxWidth,
        12 * scale,
        fonts.FIVE.SMALL,
        scale,
        text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
    )

    -- Current season status
    local userDivision, userDivisionIndex = leagueUtils.getDivisionForTeamId(
        leagueData.userTeamId,
        leagueData
    )
    local userDivisionName = leagueUtils.getNameForDivision({
        divisionIndex = userDivisionIndex,
        divisionNames = leagueData.divisionNames,
        leagueFormat = leagueData.leagueFormat,
        isQuest = false,
    })
    
    -- Only show either league status or cup status. Too cluttered to show both (and league
    -- is presumably more important if both leagues and cup are active).
    local statusText
    if userDivision then
        local userTeamIsEligibleForKnockoutPhase = (
            -- Anyone can qualify from groups.
            leagueData.leagueFormat == "GROUPS" or
            -- Only top division can qualify from divisions.
            userDivisionIndex == 1
        )
        if userTeamIsEligibleForKnockoutPhase and leagueData.nextGameweek > #userDivision.schedule and currentSeason.knockoutPhase then
            -- Season is in knockout phase.
            statusText = i18n("Eliminated")
            for roundIndex = #currentSeason.knockoutPhase.rounds, 1, -1 do
                local knockoutRound = currentSeason.knockoutPhase.rounds[roundIndex]
                local userTeamFixtureForRound = nil
                for _, fixture in ipairs(knockoutRound.fixtures) do
                    if fixture.homeTeamId == leagueData.userTeamId or fixture.awayTeamId == leagueData.userTeamId then
                        userTeamFixtureForRound = fixture
                        break
                    end
                end

                if userTeamFixtureForRound then
                    statusText = leagueUtils.getCupOrKnockoutRoundName({
                        round = roundIndex,
                        roundsTotal = #currentSeason.knockoutPhase.rounds
                    })
                    break
                end
            end
        else
            -- Season is in league phase (or potentially, league phase is finished
            -- with no knockout phase, but cup is still going).
            local leaguePosition = tablex.find_if(
                userDivision.standings,
                (function (standing)
                    return standing.teamId == leagueData.userTeamId
                end)
            )
            local leaguePositionText = textUtils.formatPosition(leaguePosition)

            statusText = userDivisionName.." - "..leaguePositionText
        end
    else
        for roundIndex = #currentSeason.cup.rounds, 1, -1 do
            local cupRound = currentSeason.cup.rounds[roundIndex]
            local userTeamFixtureForRound = nil
            for _, fixture in ipairs(cupRound.fixtures) do
                if fixture.homeTeamId == leagueData.userTeamId or fixture.awayTeamId == leagueData.userTeamId then
                    userTeamFixtureForRound = fixture
                    break
                end
            end

            if userTeamFixtureForRound then
                statusText = leagueUtils.getCupOrKnockoutRoundName({
                    round = roundIndex,
                    roundsTotal = #currentSeason.cup.rounds
                })
                break
            end
        end
    end

    text.printCentreVertical(
        statusText,
        rightColumnTextX,
        row3Y,
        rightColumnBoxWidth,
        16 * scale,
        fonts.HUD,
        scale,
        text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
    )

    local richTextParts
    if userDivision then
        local teamCount = #userDivision.standings * #currentSeason.divisions
        richTextParts = List({
            GLYPHS.TEAM, " ", textUtils.formatNumber(teamCount), " ",
            GLYPHS.DOT, " ",
            GLYPHS.DIVISION, " ", textUtils.formatNumber(#currentSeason.divisions),
        })

        if currentSeason.knockoutPhase then
            richTextParts:extend(List({
                " ",
                GLYPHS.DOT, " ",
                GLYPHS.BRACKET, " ", textUtils.formatNumber(#currentSeason.knockoutPhase.rounds),
            }))
        end
    else
        local teamCount = math.pow(2, #currentSeason.cup.rounds)
        richTextParts = List({
            GLYPHS.TEAM, " ", textUtils.formatNumber(teamCount), " ",
            GLYPHS.DOT, " ",
            GLYPHS.BRACKET, " ", textUtils.formatNumber(#currentSeason.cup.rounds),
        })
    end
    local fileSummaryRichText = text.createRichText(
        richTextParts,
        16,
        fonts.FIVE.SMALL,
        text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
    )
    text.drawRichText(
        fileSummaryRichText,
        {
            x = rightColumnTextX,
            y = row4Y,
            containerWidth = rightColumnBoxWidth,
            centreHorizontally = true,
            scale = scale,
        }
    )
end

local function drawFileButton(args)
    local slotIndex = args.slotIndex
    local fileType = args.fileType
    local fileData = args.fileData
    local isSelected = args.isSelected
    local x = args.x
    local y = args.y
    local scale = args.scale

    local isLegacyQuestFile = false
    if fileData and not fileData.isCorrupted and fileType == "QUEST" then
        local leagueData = fileData:getLeagueData()
        isLegacyQuestFile = not fileData:canHaveSpecialOffers() or not leagueData.seasons[1].cup
    end

    local cardStyle = card.STYLES.BLUE
    if fileData and fileData.isCorrupted then
        cardStyle = card.STYLES.BLACK
    elseif fileType == "LEAGUE" then
        cardStyle = card.STYLES.PURPLE
    end

    card.draw(
        cardStyle,
        x,
        y,
        FILE_BUTTON_WIDTH,
        FILE_BUTTON_HEIGHT,
        scale
    )

    local slotNumberTextX = x + 8 * scale
    local slotNumberTextHeight = 16 + 24
    local slotNumberTextY = y + (FILE_BUTTON_HEIGHT - slotNumberTextHeight) / 2 * scale
    -- Use smaller font for locales where the 'Slot' label might overflow.
    local slotText = i18n("Slot")
    local slotFont = fonts.HUD
    if fonts.HUD:getWidth(slotText) > 40 then
        slotFont = fonts.FIVE.SMALL
    end
    text.printCentreVertical(
        slotText,
        slotNumberTextX,
        slotNumberTextY,
        SLOT_NUMBER_WIDTH * scale,
        16 * scale,
        slotFont,
        scale,
        text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
    )
    text.printCentreVertical(
        slotIndex,
        slotNumberTextX,
        slotNumberTextY + 16 * scale,
        SLOT_NUMBER_WIDTH * scale,
        24 * scale,
        fonts.BLOCK.MEDIUM,
        scale,
        text.styles.titleText
    )

    if isLegacyQuestFile then
        love.graphics.draw(
            LEGACY_FILE_RIBBON_IMAGE,
            slotNumberTextX + (SLOT_NUMBER_WIDTH - LEGACY_FILE_RIBBON_IMAGE:getWidth())/2 * scale,
            slotNumberTextY - (LEGACY_FILE_RIBBON_IMAGE:getHeight() + 2) * scale,
            0,
            scale,
            scale
        )
    end

    local fileContentX = slotNumberTextX + SLOT_NUMBER_WIDTH * scale
    if fileData and (fileData.isCorrupted or fileData.isIncompatible) then
        local messageText
        if questData.isCorrupted then
            messageText = CORRUPTED_FILE_TEXT
        else
            messageText = INCOMPATIBLE_FILE_TEXT
        end
        text.printCentreVertical(
            messageText,
            x,
            y,
            FILE_BUTTON_WIDTH * scale,
            FILE_BUTTON_HEIGHT * scale,
            fonts.HUD,
            scale,
            text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
        )
    elseif fileData and fileType == "LEAGUE" then
        drawLeagueDataForFileButton({
            leagueData = fileData,
            x = fileContentX,
            y = y,
            scale = scale,
        })
    elseif fileData and fileType == "QUEST" then
        drawQuestDataForFileButton({
            questData = fileData,
            isLegacyFile = isLegacyQuestFile,
            x = fileContentX,
            y = y,
            scale = scale,
        })
    else
        local noDataText
        if fileType == "QUEST" then
            noDataText = NO_DATA_TEXT_QUEST
        elseif fileType == "LEAGUE" then
            noDataText = NO_DATA_TEXT_LEAGUE
        end
        text.printCentreVertical(
            noDataText,
            x,
            y,
            FILE_BUTTON_WIDTH * scale,
            FILE_BUTTON_HEIGHT * scale,
            fonts.HUD,
            scale,
            text.styleBuilders.outlinedSmallText(palette.WHITE, palette.BLACK)
        )
    end
end

local function drawFileButtonForTeamSelect(questData, isSelected, x, y, scale)
    card.draw(
        card.STYLES.BLUE,
        x,
        y,
        FILE_BUTTON_FOR_TEAM_SELECT_WIDTH,
        FILE_BUTTON_FOR_TEAM_SELECT_HEIGHT,
        scale
    )
    if questData and (questData.isCorrupted or questData.isIncompatible) then
        local messageText
        if questData.isCorrupted then
            messageText = CORRUPTED_FILE_SHORT_TEXT
        else
            messageText = INCOMPATIBLE_FILE_SHORT_TEXT
        end
        text.printCentreVertical(
            messageText,
            x,
            y,
            FILE_BUTTON_FOR_TEAM_SELECT_WIDTH * scale,
            FILE_BUTTON_FOR_TEAM_SELECT_HEIGHT * scale,
            fonts.HUD,
            scale,
            text.styleBuilders.outlinedSmallText(palette.GREY_LIGHT, palette.BLACK, 0.75)
        )
    elseif questData then
        local teamData = questData:getUserTeamData()
        local primaryColor, secondaryColor = palette.getColorsForKit(teamData.kits.home)
        text.printCentreVertical(
            teamData.shortName,
            x,
            y + FILE_BUTTON_FOR_TEAM_SELECT_BUFFER * scale,
            FILE_BUTTON_FOR_TEAM_SELECT_WIDTH * scale,
            16 * scale,
            fonts.HUD,
            scale,
            text.styleBuilders.outlinedSmallText(primaryColor, secondaryColor, 1)
        )

        local shirtsX = x + (FILE_BUTTON_FOR_TEAM_SELECT_WIDTH - 48 * 2 - 16)/2 * scale
        local shirtsY = y + (FILE_BUTTON_FOR_TEAM_SELECT_BUFFER + 16) * scale
        kitPreview.drawShirt(
            teamData.kits.home,
            shirtsX,
            shirtsY,
            scale
        )
        kitPreview.drawShirt(
            teamData.kits.away,
            shirtsX + 64 * scale,
            shirtsY,
            scale
        )

        text.printCentreVertical(
            textUtils.formatRating(teamData.rating),
            x,
            shirtsY,
            FILE_BUTTON_FOR_TEAM_SELECT_WIDTH * scale,
            48 * scale,
            fonts.HUD,
            scale,
            text.styleBuilders.outlinedSmallText(primaryColor, secondaryColor, 1)
        )
    else
        text.printCentreVertical(
            NO_DATA_TEXT_FOR_TEAM_SELECT,
            x,
            y,
            FILE_BUTTON_FOR_TEAM_SELECT_WIDTH * scale,
            FILE_BUTTON_FOR_TEAM_SELECT_HEIGHT * scale,
            fonts.HUD,
            scale,
            text.styleBuilders.outlinedSmallText(palette.GREY_LIGHT, palette.BLACK, 0.75)
        )
    end
end

return {
    drawFileButton = drawFileButton,
    fileButtonWidth = FILE_BUTTON_WIDTH,
    fileButtonHeight = FILE_BUTTON_HEIGHT,
    drawFileButtonForTeamSelect = drawFileButtonForTeamSelect,
    fileButtonForTeamSelectWidth = FILE_BUTTON_FOR_TEAM_SELECT_WIDTH,
    fileButtonForTeamSelectHeight = FILE_BUTTON_FOR_TEAM_SELECT_HEIGHT,
}
