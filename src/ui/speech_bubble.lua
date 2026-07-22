local anim8 = require("deps/anim8")
local text = require("graphics/text")
local fonts = require("assets/fonts")
local palette = require("data/palette")
local Object = require("deps/classic")
local SoundManager = require("audio/sound_manager")
local SOUNDS = require("audio/sounds")
local canvasCache = require("graphics/canvas_cache")
local utf8 = require("deps/utf8")
local input = require("graphics/input")

-- Don't accept any confirmation of decision until decision has been on screen
-- for this many seconds. Prevents missing decisions due to button mashing.
local MIN_DECISION_VISIBLE_TIME_FOR_INTERACTION = 0.5

local SHADOW_DEPTH = 2

local TILE_SIZE = 8
local IMAGE = love.graphics.newImage("assets/images/ui/speechbubble.png")
local GRID = anim8.newGridFromImage(IMAGE, TILE_SIZE, TILE_SIZE)

local BUBBLE_TILES = {
    TOP = {
        LEFT = anim8.newAnimation(IMAGE, GRID(1, 1)),
        CENTRE = anim8.newAnimation(IMAGE, GRID(2, 1)),
        RIGHT = anim8.newAnimation(IMAGE, GRID(3, 1)),
    },
    CENTRE = {
        LEFT = anim8.newAnimation(IMAGE, GRID(1, 2)),
        CENTRE = anim8.newAnimation(IMAGE, GRID(2, 2)),
        RIGHT = anim8.newAnimation(IMAGE, GRID(3, 2)),
    },
    BOTTOM = {
        LEFT = anim8.newAnimation(IMAGE, GRID(1, 3)),
        CENTRE = anim8.newAnimation(IMAGE, GRID(2, 3)),
        RIGHT = anim8.newAnimation(IMAGE, GRID(3, 3)),
    },
}
local BUBBLE_TIP_GRID = anim8.newGridFromImage(IMAGE, 16, 8, 0, 24)
local BUBBLE_TIP = anim8.newAnimation(IMAGE, BUBBLE_TIP_GRID(1, 1))

local function getCanvasFromCache(width, height, options)
    options = options or {}
    return canvasCache.getCanvasFromCache(
        "speechBubble",
        canvasCache.getCacheKey({ width, height, options.hideTopRow })
    )
end

local function addCanvasToCache(canvas, width, height, options)
    options = options or {}
    canvasCache.addCanvasToCache(
        canvas,
        "speechBubble",
        canvasCache.getCacheKey({ width, height, options.hideTopRow })
    )
end

-- Only love.warn() once; we're just catching that it's happening at all,
-- we don't need to log every frame and create massive logfiles.
local haveWarnedAboutBadCanvasDimension = false

local function drawBubbleOntoCanvas(width, height, options)
    options = options or {}

    -- A few Windows users have reported a crash here during the `argument` cutscene
    -- caused by incorrect/zero-or-smaller canvas dimensions. This is a hack to prevent
    -- the crash, but will likely cause weird behaviour instead.
    local didWarnAboutBadCanvasDimension = false
    if width <= 0 then
        width = 1
        if not haveWarnedAboutBadCanvasDimension then
            love.warn("drawBubbleOntoCanvas: width is unexpectedly <= 0")
            didWarnAboutBadCanvasDimension = true
        end
    end
    if height <= 0 then
        height = 1
        if not haveWarnedAboutBadCanvasDimension then
            love.warn("drawBubbleOntoCanvas: height is unexpectedly <= 0")
            didWarnAboutBadCanvasDimension = true
        end
    end
    haveWarnedAboutBadCanvasDimension = haveWarnedAboutBadCanvasDimension or didWarnAboutBadCanvasDimension

    local canvas = love.graphics.newCanvas(width, height)
    love.graphics.pushCanvas(canvas)

    -- Draw left and top edges, plus middle.
    for dx = 0, width - TILE_SIZE - 1, TILE_SIZE do
        for dy = 0, height - TILE_SIZE - 1, TILE_SIZE do
            local row = BUBBLE_TILES.CENTRE
            if dy == 0 then
                row = BUBBLE_TILES.TOP
            end

            local animation = row.CENTRE
            if dx == 0 then
                animation = row.LEFT
            end

            -- Optionally allow the top row to be skipped. This can be useful
            -- if we want a bubble to overlap with another bubble without showing
            -- that it is clearly two bubbles (e.g. bubble around continue button).
            if not (dy == 0 and options.hideTopRow) then
                animation:draw(dx, dy)
            end
        end
    end

    -- Draw bottom and right edges.
    for dx = TILE_SIZE, width - TILE_SIZE - 1, TILE_SIZE do
        BUBBLE_TILES.BOTTOM.CENTRE:draw(dx, height - TILE_SIZE)
    end
    for dy = TILE_SIZE, height - TILE_SIZE - 1, TILE_SIZE do
        BUBBLE_TILES.CENTRE.RIGHT:draw(width - TILE_SIZE, dy, 0)
    end

    -- Draw corners (hiding top right if hideTopRow is true)
    if not options.hideTopRow then
        BUBBLE_TILES.TOP.RIGHT:draw(width - TILE_SIZE, 0)
    end
    BUBBLE_TILES.BOTTOM.RIGHT:draw(width - TILE_SIZE, height - TILE_SIZE)
    BUBBLE_TILES.BOTTOM.LEFT:draw(0, height - TILE_SIZE)

    love.graphics.popCanvas()
    return canvas
end

local function drawBubble(x, y, width, height, scale, options)
    options = options or {}

    x = math.floor(x)
    y = math.floor(y)
    width = math.ceil(width)
    height = math.ceil(height)

    local canvasOptions = {
        hideTopRow = options.hideTopRow,
    }
    local canvas = getCanvasFromCache(width, height, canvasOptions)
    if not canvas then
        canvas = drawBubbleOntoCanvas(width, height, canvasOptions)
        -- Caching disabled because with scaling, it carries no benefit.
        -- addCanvasToCache(canvas, width, height)
    end

    local animationScale = 1
    if options.progress then
        animationScale = options.progress
        x = x + (options.originX - x) * (1 - animationScale)
        y = y + (options.originY - y - 8 * scale) * (1 - animationScale)
    end

    x = math.floor(x)
    y = math.floor(y)

    love.graphics.setColorBlack(0.25)
    if not options.hideShadow then
        love.graphics.draw(canvas, x + SHADOW_DEPTH * scale, y + SHADOW_DEPTH * scale, 0, scale * animationScale, scale * animationScale)
    end
    love.graphics.setColorClear()

    if options.drawPoint then
        -- Tip is deliberately drawn without shadow.
        -- TODO: y - 2 so tip/point is drawn under bubble but with overlap to prevent any
        -- weird gaps between bubble and tip.
        BUBBLE_TIP:draw(
            math.floor(options.originX) - 8 * scale * animationScale,
            math.floor(options.originY - 8 * scale - 2 * scale),
            0,
            scale * animationScale,
            scale
        )
    end

    love.graphics.draw(canvas, x, y, 0, scale * animationScale, scale * animationScale)

    if options.drawInner then
        options.drawInner(x, y, scale * animationScale)
    end
end

local APPEARANCE_TIMER_MAX = 0.25
local MAX_VIBRATION_TIME = 0.5
local BORDER_SIZE = 4
local NAME_AND_DECISION_FONT = fonts.HUD

-- zh_CN 汉化：中文笔画密集，给主对话框多留 3px 内边距避免贴边/溢出。
-- 仅作用于主对话气泡，名字气泡与决策卡保持原 BORDER_SIZE 不变。
local function getDialogPadding()
    if fonts.isZhCN and fonts.isZhCN() then
        return BORDER_SIZE + 3
    end
    return BORDER_SIZE
end
local NAME_AND_DECISION_LINE_HEIGHT = 18
local NAME_BUBBLE_HEIGHT = BORDER_SIZE * 2 + NAME_AND_DECISION_LINE_HEIGHT
-- Characters per second
local SCROLL_SPEED = 96
local CONTINUE_BUTTON_HEIGHT = 16
local CONTINUE_RICH_TEXT = text.createRichTextWithInputs(
    {
        "ACCEPT",
    },
    CONTINUE_BUTTON_HEIGHT,
    -- Irrelevant since there's no text, but needs to be included.
    fonts.HUD,
    {
        color = palette.WHITE,
    }
)

local DECISION_DIALOG_ARROW_SIZE = 16

local function getDialogFontFromSize(size)
    -- Medium (default) case.
    local dialogFont = {
        font = fonts.HUD,
        scale = 1,
        yBuffer = 2,
        -- Honestly half of this game is just compensating for the fact
        -- that the Blocktopia isn't aligned properly vertically.
        yOffset = 1,
    }
    if size == "LARGE" then
        dialogFont.scale = 2
    elseif size == "SMALL" then
        dialogFont = {
            font = fonts.HUD,
            scale = 0.5,
            yBuffer = 1,
            yOffset = 1,
        }
    end

    -- zh_CN 汉化：fonts.HUD 是 ImageFont（位图字体），getHeight 对中文不准且无法渲染。
    -- 使用回退 TTF 字体计算 lineHeight，保证行距与实际渲染高度匹配，避免多行重叠。
    local heightFont = dialogFont.font
    if fonts.isZhCN and fonts.isZhCN() then
        heightFont = fonts.resolveFontForCJK(dialogFont.font)
    end
    dialogFont.lineHeight = (heightFont:getHeight("ABCDEFGHIJKLMNOPQRSTUVWXYZ") + dialogFont.yBuffer) * dialogFont.scale

    return dialogFont
end

local SpeechBubble = Object:extend()

function SpeechBubble:new(dialogInteraction, gamepad, options)
    options = options or {}

    self.dialogInteraction = dialogInteraction
    self.gamepad = gamepad
    self.text = nil

    self.textSection = 1
    self.cursorPosition = 1
    self.scrollPosition = 0

    -- By default, speech bubbles cannot be more than half of the UI width.
    self.maxWidthRatio = options.maxWidthRatio or dialogInteraction.maxWidthRatio or 0.5

    self.isDismissed = false
    self.bubbleAppearingTimer = 0
    self.timeSinceReachedEndOfSection = 0
    self.decisionVisibleTimer = 0

    self.wasDecisionAlreadyActive = false
    self.playedOpenSound = false
end

function SpeechBubble:update(dt)
    -- A SpeechBubble may be created sometime before it's actually used (e.g. a prebuilt cutscene),
    -- so it's important to only play the opening sound once the updating starts.
    if not self.playedOpenSound then
        SoundManager:playSound(SOUNDS.UI.MAXIMISE)
        self.playedOpenSound = true
    end

    -- Delay this to first update cycle since DialogActivity can still be created
    -- by a DialogAction before the action actually happens.
    -- TODO: this was copied from DialogActivity when the equivalent code lived there
    -- and I don't actually know if it still applies. Ideally this would be moved to :new()
    if not self.text then
        self.text = self.dialogInteraction.getText()
    end

    if self.isDismissed then
        -- Bubble disappears twice as quickly as it appeared.
        self.bubbleAppearingTimer = self.bubbleAppearingTimer - dt * 2
    else
        self.bubbleAppearingTimer = self.bubbleAppearingTimer + dt
    end

    self.bubbleAppearingTimer = math.clamp(self.bubbleAppearingTimer, 0, APPEARANCE_TIMER_MAX)

    if self:isAtEndOfSection() then
        self.timeSinceReachedEndOfSection = self.timeSinceReachedEndOfSection + dt
    else
        self.timeSinceReachedEndOfSection = 0
    end

    if self:isAtEndOfSection() and not self.isDismissed then
        if self.gamepad and self:isDecisionActive() then
            self.decisionVisibleTimer = self.decisionVisibleTimer + dt

            if not self.wasDecisionAlreadyActive then
                SoundManager:playSound(SOUNDS.UI.DIALOG.DECISION)
            end
            self.wasDecisionAlreadyActive = true

            if self.gamepad:pressed("accept") then
                self:acceptDecisionOptionAndGoToNextSection()
            elseif self.gamepad:pressed("back") then
                -- Assume last option is a 'no' option. Require user to press 'back' twice
                -- to select last option (one to move cursor to it, one to select it, essentially).
                if self.cursorPosition == #self.dialogInteraction.decision then
                    self:acceptDecisionOptionAndGoToNextSection()
                else
                    self.cursorPosition = #self.dialogInteraction.decision
                end
            end

            local cursorDelta = 0
            if self.gamepad:pressed("up") then
                cursorDelta = -1
                SoundManager:playSound(SOUNDS.UI.CURSOR)
            elseif self.gamepad:pressed("down") then
                cursorDelta = 1
                SoundManager:playSound(SOUNDS.UI.CURSOR)
            end
    
            self.cursorPosition = (self.cursorPosition + cursorDelta - 1) % #self.dialogInteraction.decision + 1
        else
            self.decisionVisibleTimer = 0

            local shouldProgress = false
            if self.dialogInteraction.autoProgress then
                if self.timeSinceReachedEndOfSection > self.dialogInteraction.autoProgressTime then
                    shouldProgress = true
                end 
            else
                local section = self:formatCurrentTextSection()
                -- Some text sections will forcibly progress on completion without user intervention
                -- for comic effect or some other reason.
                if section.autoProgress then
                    if self.timeSinceReachedEndOfSection > section.autoProgressTime then
                        shouldProgress = true
                    end
                else
                    if self.gamepad and self.gamepad:pressedAny({ "accept", "back" }) then
                        SoundManager:playSound(SOUNDS.UI.FORWARD)
                        shouldProgress = true
                    end
                end
            end

            if shouldProgress then
                self:goToNextSection()
            end
        end
    elseif self.bubbleAppearingTimer == APPEARANCE_TIMER_MAX then
        self.scrollPosition = self.scrollPosition + dt * SCROLL_SPEED
        -- 'down' instead of 'pressed' so user can hold B and skip everything if they want.
        if self.gamepad and self.gamepad:down("back") then
            -- TODO: this is a hack instead of finding the actual end position i.e. length
            -- of all lines in the section.
            self.scrollPosition = 99999
        end
    end

    -- TODO: used to animate speech bubble sizes properly but
    -- still hacky to use dt while drawing, ideally we could do
    -- this some other way.
    self.cachedDt = dt
end

function SpeechBubble:goToNextSection()
    if self:isAtEndOfText() then
        self.isDismissed = true
        SoundManager:playSound(SOUNDS.UI.MINIMISE)
    else
        self.textSection = self.textSection + 1
        self.scrollPosition = 0
    end
    self.wasDecisionAlreadyActive = false
end

function SpeechBubble:acceptDecisionOptionAndGoToNextSection()
    -- Decision needs to be visible to user for minimum amount of timer before
    -- an option can be confirmed to prevent user missing the decision due to
    -- button mashing.
    if self.decisionVisibleTimer < MIN_DECISION_VISIBLE_TIME_FOR_INTERACTION then
        return
    end

    local selectedDecision = self.dialogInteraction.decision[self.cursorPosition]
    self.result = selectedDecision.nextInteraction
    if selectedDecision.sideEffect then
        selectedDecision.sideEffect()
    end
    self:goToNextSection()
end

function SpeechBubble:formatCurrentTextSection()
    -- More complicated lines might be tables with a size field rather
    -- than just a simple string. For the sake of simplicity, just
    -- make them all formatted tables.
    -- This method only looks at the current section as there's currently
    -- no case where we want to look at other sections.
    local section = self.text[self.textSection]

    local sectionText = section
    local vibrate = false
    local size = "MEDIUM"
    local autoProgress = false
    local autoProgressTime = 0.25
    if type(sectionText) == "table" then
        sectionText = section.text
        size = section.size or size
        vibrate = section.vibrate or vibrate
        autoProgress = section.autoProgress or autoProgress
        autoProgressTime = section.autoProgressTime or autoProgressTime
    end

    return {
        text = sectionText,
        size = size,
        vibrate = vibrate,
        autoProgress = autoProgress,
        autoProgressTime = autoProgressTime,
    }
end

function SpeechBubble:getTextWidthAndLines(scale)
    -- zh_CN 汉化：缓存换行结果。draw 路径每帧会调用两次 getTextWidthAndLines
    -- （setBubblePositions + draw body），CJK 换行会分配多个 table，
    -- 每帧重复计算造成 GC 压力。缓存键 = (scale, textSection, uiWidth)，
    -- 文本推进/打字机效果不改变换行（只在整段文本切换时才需重算）。
    local uiWidth = love.graphics.ui.getWidth()
    if self._twlCacheKey then
        local k = self._twlCacheKey
        if k.scale == scale and k.section == self.textSection and k.uiWidth == uiWidth then
            return self._twlCacheWidth, self._twlCacheLines
        end
    end

    local textWidth, textLines = self:_computeTextWidthAndLines(scale)
    self._twlCacheKey = { scale = scale, section = self.textSection, uiWidth = uiWidth }
    self._twlCacheWidth = textWidth
    self._twlCacheLines = textLines
    return textWidth, textLines
end

function SpeechBubble:_computeTextWidthAndLines(scale)
    -- zh_CN 汉化：中文无词间空格，原 %S+ 分词会让整段中文成为一个"单词"无法换行，
    -- 且 ImageFont 对中文 getWidth 返回 0 导致气泡尺寸为 0、文字溢出。
    -- 此分支独立处理 CJK 换行：按 utf8 字符断行 + 回退 TTF 字体度量。
    if fonts.isZhCN and fonts.isZhCN() then
        return self:getTextWidthAndLinesCJK(scale)
    end

    local targetTextWidth = love.graphics.ui.getWidth() * self.maxWidthRatio - BORDER_SIZE * 2 * scale

    local section = self:formatCurrentTextSection()
    local words = {}
    for word in string.gmatch(section.text, "%S+") do
        table.insert(words, word)
    end

    local dialogFont = getDialogFontFromSize(section.size)

    local function getWidthForLine(line)
        local width = 0
        for _, word in ipairs(line) do
            if input.getAnimationsForAction({
                actionName = word,
            }) then
                -- Assuming at this point that inputs will only ever be used
                -- for regular size text.
                width = width + 16 
            else
                width = width + dialogFont.font:getWidth(word)
            end
        end
        return width
    end

    local function buildTextLinesForWidth(textWidth)
        local textLinesForWidth = {}
        local longestLineWidth = 0
        local currentLine = {
            words = List({ words[1] }),
            width = 0,
        }
        for i = 2, #words do
            local word = words[i]
            table.insert(currentLine.words, " ")
            table.insert(currentLine.words, word)
            local currentLineWidth = getWidthForLine(currentLine.words) * scale * dialogFont.scale
            if currentLineWidth > textWidth then
                -- Clean up candidate line to restore original state.
                table.remove(currentLine.words)
                table.remove(currentLine.words)
                currentLine.width = getWidthForLine(currentLine.words) * scale * dialogFont.scale
                longestLineWidth = math.max(longestLineWidth, currentLine.width)

                table.insert(textLinesForWidth, currentLine)

                currentLine = {
                    words = List({ word }),
                    width = 0,
                }
            end
        end
        currentLine.width = getWidthForLine(currentLine.words) * scale * dialogFont.scale
        longestLineWidth = math.max(longestLineWidth, currentLine.width)
        table.insert(textLinesForWidth, currentLine)

        return textLinesForWidth, longestLineWidth
    end

    local textLines, textWidth = buildTextLinesForWidth(targetTextWidth)
    -- Use a slightly wider width if there's a small overhang.
    if textWidth > 64 * scale and #textLines > 1 and textLines[#textLines].width / scale < 64 then
        local slightlyWiderTargetTextWidth = math.min(targetTextWidth + 64 * scale, love.graphics.ui.getWidth())
        textLines, textWidth = buildTextLinesForWidth(slightlyWiderTargetTextWidth)
    end
    
    return textWidth, textLines
end

-- zh_CN 汉化：CJK 专用换行实现。
-- 1. 用 %S+ 先切出"原子词"（保留英文单词与输入动作名完整）。
-- 2. 单个原子词宽度超气泡可用宽度时，按 utf8 字符逐字拆分（中文长串无空格）。
-- 3. 同词拆出的字符之间不插空格；不同原子词之间插空格（保留英文间距）。
-- 4. 全程使用回退 TTF 字体度量（ImageFont 对中文 getWidth 返回 0）。
-- 返回结构与原 getTextWidthAndLines 一致：textWidth, textLines（每项 {words=List, width=N}）。
function SpeechBubble:getTextWidthAndLinesCJK(scale)
    local padding = getDialogPadding()
    local targetTextWidth = love.graphics.ui.getWidth() * self.maxWidthRatio - padding * 2 * scale

    local section = self:formatCurrentTextSection()
    local dialogFont = getDialogFontFromSize(section.size)
    local measureFont = fonts.resolveFontForCJK(dialogFont.font)

    local function getWordWidth(word)
        if input.getAnimationsForAction({ actionName = word }) then
            return 16
        end
        return measureFont:getWidth(word)
    end

    -- 拆分为原子：{text=..., spaceBefore=bool}
    -- spaceBefore=false 表示与前一原子之间不插空格（同词拆分出的字符）。
    local atoms = {}
    local isFirstWord = true
    for word in string.gmatch(section.text, "%S+") do
        local isInput = input.getAnimationsForAction({ actionName = word }) ~= nil
        local wordWidth = getWordWidth(word) * scale * dialogFont.scale
        if (not isInput) and wordWidth > targetTextWidth then
            -- 单个词超宽：按 utf8 字符逐字拆分（中文长串）
            local wordLen = utf8.len(word)
            for i = 1, wordLen do
                if i == 1 then
                    -- 首字符：与前一原子词之间按需插空格（同非拆分词）
                    table.insert(atoms, {
                        text = utf8.sub(word, 1, 1),
                        spaceBefore = not isFirstWord,
                    })
                else
                    -- 同词后续字符：不插空格（中文无词间空格）
                    table.insert(atoms, {
                        text = utf8.sub(word, i, i),
                        spaceBefore = false,
                    })
                end
                isFirstWord = false
            end
        else
            table.insert(atoms, {
                text = word,
                spaceBefore = not isFirstWord,
            })
            isFirstWord = false
        end
    end

    local spaceWidth = measureFont:getWidth(" ") * scale * dialogFont.scale

    -- 按宽度构建行
    local textLines = {}
    local longestLineWidth = 0
    local currentAtoms = {}
    local currentWidth = 0

    local function buildWordsFromAtoms(atomsList)
        local words = List({})
        for idx, a in ipairs(atomsList) do
            if a.spaceBefore and idx > 1 then
                table.insert(words, " ")
            end
            table.insert(words, a.text)
        end
        return words
    end

    for _, atom in ipairs(atoms) do
        local atomWidth = getWordWidth(atom.text) * scale * dialogFont.scale
        local addedWidth = atomWidth
        if atom.spaceBefore and #currentAtoms > 0 then
            addedWidth = addedWidth + spaceWidth
        end

        if #currentAtoms > 0 and currentWidth + addedWidth > targetTextWidth then
            -- 当前行已满，提交并开新行
            local words = buildWordsFromAtoms(currentAtoms)
            table.insert(textLines, { words = words, width = currentWidth })
            longestLineWidth = math.max(longestLineWidth, currentWidth)
            currentAtoms = {}
            currentWidth = 0
            -- 新行首个原子不需要前导空格
            atom.spaceBefore = false
            addedWidth = atomWidth
        end

        table.insert(currentAtoms, atom)
        currentWidth = currentWidth + addedWidth
    end

    if #currentAtoms > 0 then
        local words = buildWordsFromAtoms(currentAtoms)
        table.insert(textLines, { words = words, width = currentWidth })
        longestLineWidth = math.max(longestLineWidth, currentWidth)
    end

    return longestLineWidth, textLines
end

function SpeechBubble:setBubblePositions(originX, originY, scale)
    -- Don't update position or size if dialog is dismissed, a different
    -- animation handles that. However, if somehow the user has been able to dismiss
    -- the bubble super super quickly (possible in smoketests), we need to at least
    -- run this function once so the positions aren't nil.
    if self.isDismissed and self.originX then
        return
    end

    local dt = self.cachedDt
    if not dt then
        return
    end

    local textWidth, textLines = self:getTextWidthAndLines(scale)
    local section = self:formatCurrentTextSection()
    local dialogFont = getDialogFontFromSize(section.size)

    -- zh_CN 汉化：使用 CJK 内边距，气泡框略宽略高，避免中文贴边/溢出。
    local padding = getDialogPadding()
    local bubbleWidth = textWidth / scale + padding * 2
    local bubbleHeight = (padding * 2 + dialogFont.lineHeight * #textLines)

    local bubbleX = originX - (bubbleWidth / 2) * scale + self.dialogInteraction.xOffset * scale
    local bubbleY = originY - (bubbleHeight + 8) * scale

    -- Calculate decision bubble position and sizes even if decision isn't
    local totalBubbleWidth = bubbleWidth
    local totalBubbleHeight = bubbleHeight

    if self.dialogInteraction.getName then
        totalBubbleHeight = totalBubbleHeight + BORDER_SIZE + NAME_BUBBLE_HEIGHT
    end

    local decisionCardX, decisionCardY, decisionCardWidth, decisionCardHeight
    if self.dialogInteraction.decision then
        -- zh_CN 汉化：用回退 TTF 度量中文决策标签宽度。
        local decisionFont = NAME_AND_DECISION_FONT
        if fonts.isZhCN and fonts.isZhCN() then
            decisionFont = fonts.resolveFontForCJK(NAME_AND_DECISION_FONT)
        end
        local decisionMeasureFont = decisionFont

        local widestDecisionOptionWidth = 0
        for _, decisionOption in ipairs(self.dialogInteraction.decision) do
            local textWidth = decisionMeasureFont:getWidth(decisionOption.label)
            if textWidth > widestDecisionOptionWidth then
                widestDecisionOptionWidth = textWidth
            end
        end

        decisionCardWidth = widestDecisionOptionWidth + DECISION_DIALOG_ARROW_SIZE + BORDER_SIZE * 2

        -- zh_CN 汉化：决策卡片右边界防溢出。
        -- 限制卡片宽度使「主气泡 + 间隙 + 决策卡片」整体不超出屏幕宽度，
        -- 预留两侧 BORDER_SIZE 与 10px 右侧安全边距；超长中文选项改走 CJK 换行。
        local uiWidth = love.graphics.ui.getWidth()
        local maxTotalWidth = uiWidth / scale - BORDER_SIZE * 2 - 10
        local maxCardWidth = maxTotalWidth - bubbleWidth - BORDER_SIZE
        if maxCardWidth < 48 then
            maxCardWidth = 48
        end
        if decisionCardWidth > maxCardWidth then
            decisionCardWidth = maxCardWidth
        end

        -- 计算每个选项在可用文本宽度内的换行，统计总行数以确定卡片高度。
        -- wrapTextIntoLines 在 zh_CN 下会自动走 wrapTextIntoLinesCJK 按字符断行。
        local availableTextWidth = decisionCardWidth - DECISION_DIALOG_ARROW_SIZE - BORDER_SIZE * 2
        if availableTextWidth < 1 then
            availableTextWidth = 1
        end
        -- zh_CN 汉化：缓存决策选项换行结果。每帧重新换行 N 个选项分配 N 个 table，
        -- 对话分支场景下造成 GC 卡顿。缓存键 = (availableTextWidth, 选项数+内容)。
        -- 内容变化（label 改变）或宽度变化时才重算。
        local decisionCacheKey = availableTextWidth..":"..#self.dialogInteraction.decision
        if self._decisionWrapCacheKey == decisionCacheKey and self._decisionWrapCacheLabels then
            -- 校验 label 内容是否变化（极少变化，但防御性检查）
            local labelsMatch = true
            for i, opt in ipairs(self.dialogInteraction.decision) do
                if self._decisionWrapCacheLabels[i] ~= opt.label then
                    labelsMatch = false
                    break
                end
            end
            if labelsMatch then
                self.decisionWrappedLines = self._decisionWrapCacheLines
                self.decisionLineHeight = NAME_AND_DECISION_LINE_HEIGHT
                -- 跳过下面的重算，但仍需 totalLines 来算 decisionCardHeight
                local totalLines = 0
                for _, lines in ipairs(self.decisionWrappedLines) do
                    totalLines = totalLines + #lines
                end
                decisionCardHeight = NAME_AND_DECISION_LINE_HEIGHT * totalLines + BORDER_SIZE * 2
                totalBubbleWidth = totalBubbleWidth + BORDER_SIZE + decisionCardWidth
                totalBubbleHeight = math.max(totalBubbleHeight, decisionCardHeight)
                goto decisionWrapDone
            end
        end
        local wrappedLines = {}
        local totalLines = 0
        local cacheLabels = {}
        for _, decisionOption in ipairs(self.dialogInteraction.decision) do
            local lines = text.wrapTextIntoLines(decisionOption.label, availableTextWidth, decisionMeasureFont)
            if not lines or #lines == 0 then
                lines = { decisionOption.label }
            end
            table.insert(wrappedLines, lines)
            table.insert(cacheLabels, decisionOption.label)
            totalLines = totalLines + #lines
        end
        self.decisionWrappedLines = wrappedLines
        self.decisionLineHeight = NAME_AND_DECISION_LINE_HEIGHT
        -- zh_CN 汉化：写入缓存
        self._decisionWrapCacheKey = decisionCacheKey
        self._decisionWrapCacheLabels = cacheLabels
        self._decisionWrapCacheLines = wrappedLines

        decisionCardHeight = NAME_AND_DECISION_LINE_HEIGHT * totalLines + BORDER_SIZE * 2

        totalBubbleWidth = totalBubbleWidth + BORDER_SIZE + decisionCardWidth
        totalBubbleHeight = math.max(totalBubbleHeight, decisionCardHeight)

        ::decisionWrapDone::
    end

    bubbleX = math.clamp(
        bubbleX,
        love.graphics.ui.getX() + BORDER_SIZE * scale,
        love.graphics.ui.getX() + love.graphics.ui.getWidth() - (totalBubbleWidth + BORDER_SIZE) * scale
    )
    bubbleY = math.clamp(
        bubbleY,
        love.graphics.ui.getY() + (totalBubbleHeight - bubbleHeight) * scale + BORDER_SIZE * scale,
        love.graphics.ui.getY() + love.graphics.ui.getHeight() - (bubbleHeight + BORDER_SIZE) * scale
    )

    if decisionCardWidth and decisionCardHeight then
        decisionCardX = bubbleX + (bubbleWidth + BORDER_SIZE) * scale
        decisionCardY = bubbleY + (bubbleHeight - decisionCardHeight) * scale
        -- zh_CN 汉化：最终右边界防溢出 - 确保决策卡片右边缘严格不超出屏幕。
        -- 使用绝对屏幕宽度（love.graphics.getWidth）做兜底，满足
        -- (x + width) * scale <= screenWidth - 10 的硬约束。
        -- 注意：decisionCardX 与 decisionCardWidth*scale 均为屏幕像素（已含 scale），
        -- 此处直接比较屏幕像素，避免单位混淆。
        local screenRight = love.graphics.getWidth() - 10 * scale
        if decisionCardX + decisionCardWidth * scale > screenRight then
            decisionCardX = screenRight - decisionCardWidth * scale
        end
    end

    self.targetBubbleX = bubbleX
    self.targetBubbleY = bubbleY
    self.targetBubbleWidth = bubbleWidth
    self.targetBubbleHeight = bubbleHeight

    if not self.bubbleX then
        self.bubbleX = bubbleX
        self.bubbleY = bubbleY
        self.bubbleWidth = bubbleWidth
        self.bubbleHeight = bubbleHeight
    else
        self.bubbleX = self.bubbleX + (self.targetBubbleX - self.bubbleX) * dt * 32
        self.bubbleY = self.bubbleY + (self.targetBubbleY - self.bubbleY) * dt * 32
        self.bubbleWidth = self.bubbleWidth + (self.targetBubbleWidth - self.bubbleWidth) * dt * 32
        self.bubbleHeight = self.bubbleHeight + (self.targetBubbleHeight - self.bubbleHeight) * dt * 32
    end

    self.decisionCardX = decisionCardX
    self.decisionCardY = decisionCardY
    self.decisionCardWidth = decisionCardWidth
    self.decisionCardHeight = decisionCardHeight
end

function SpeechBubble:isAtEndOfSection()
    local section = self:formatCurrentTextSection()
    -- zh_CN 汉化：scrollPosition 按字符数推进（SCROLL_SPEED 字符/秒），
    -- 需用 utf8.len 计算字符数；# 返回字节数，中文 3 字节/字符会导致
    -- 打字机提前/延迟结束（每字消耗 3 单位进度）。
    return self.scrollPosition >= utf8.len(section.text)
end

function SpeechBubble:isAtEndOfText()
    return self.textSection == #self.text and self:isAtEndOfSection()
end

function SpeechBubble:isDecisionActive()
    return self.dialogInteraction.decision and self:isAtEndOfText() and not self.isDismissed
end

function SpeechBubble:draw(originX, originY, scale, options)
    options = options or {}

    if not self.text then
        return
    end

    self:setBubblePositions(originX, originY, scale)

    local bubbleProgress = love.easing.easeOutQuad(self.bubbleAppearingTimer / APPEARANCE_TIMER_MAX)

    if self.dialogInteraction.getName and not self.dialogInteraction.hideName then
        local nameForDialog = self.dialogInteraction.getName()
        if nameForDialog then
            -- zh_CN 汉化：用回退 TTF 度量中文名字宽度，否则 ImageFont getWidth 返回 0。
            local nameFont = NAME_AND_DECISION_FONT
            if fonts.isZhCN and fonts.isZhCN() then
                nameFont = fonts.resolveFontForCJK(NAME_AND_DECISION_FONT)
            end
            local nameBubbleWidth = nameFont:getWidth(nameForDialog) + BORDER_SIZE * 2
            local nameBubbleY = self.bubbleY - (NAME_BUBBLE_HEIGHT + BORDER_SIZE) * scale
            drawBubble(self.bubbleX, nameBubbleY, nameBubbleWidth, NAME_BUBBLE_HEIGHT, scale, {
                progress = bubbleProgress,
                originX = originX,
                originY = originY,
                drawInner = (function (x, y, scale)
                    text.printCentreVertical(
                        nameForDialog,
                        x,
                        y + BORDER_SIZE * scale + 1 * scale,
                        nameBubbleWidth * scale,
                        (NAME_BUBBLE_HEIGHT - 2 * BORDER_SIZE) * scale,
                        NAME_AND_DECISION_FONT,
                        scale,
                        {
                            color = palette.BLACK
                        }
                    )
                end)
            })
        end
    end

    drawBubble(self.bubbleX, self.bubbleY, self.bubbleWidth, self.bubbleHeight, scale, {
        -- Used to animate bubble from bottom to top.
        progress = bubbleProgress,
        originX = originX,
        originY = originY,
        drawPoint = not options.hidePoint,
    })

    local section = self:formatCurrentTextSection()
    if not section.autoProgress and not self.dialogInteraction.autoProgress then
        -- Draw continue button before text is drawn to ensure text isn't covered up
        -- if there's an overlap.
        local continueButtonBubbleBuffer = 1 -- TODO: INLINE CONSTANT
        local continueButtonBubbleWidth = continueButtonBubbleBuffer * 2 + CONTINUE_BUTTON_HEIGHT
        -- Bubble is taller than it is wide so it blends into the bigger text bubble.
        local continueButtonBubbleHeight = 16 + CONTINUE_BUTTON_HEIGHT + continueButtonBubbleBuffer
        local continueButtonBubbleX = self.bubbleX + (self.bubbleWidth - continueButtonBubbleWidth) * scale
        local continueButtonBubbleY = self.bubbleY + (self.bubbleHeight - continueButtonBubbleHeight + 16) * scale
        if self.bubbleAppearingTimer == APPEARANCE_TIMER_MAX and self:isAtEndOfSection() then
            drawBubble(continueButtonBubbleX, continueButtonBubbleY, continueButtonBubbleWidth, continueButtonBubbleHeight, scale, {
                hideTopRow = true,
                -- Looks weird if shadows overlap.
                hideShadow = true,
            })
            CONTINUE_RICH_TEXT:draw(
                continueButtonBubbleX + continueButtonBubbleBuffer * scale,
                continueButtonBubbleY + 16 * scale,
                scale,
                self.gamepad
            )
        end
    end

    if self.bubbleAppearingTimer == APPEARANCE_TIMER_MAX then
        local dialogFont = getDialogFontFromSize(section.size)
        -- zh_CN 汉化：使用 CJK 内边距作为文本起始偏移，配合 setBubblePositions
        -- 中放大的气泡尺寸，避免中文贴边。
        local padding = getDialogPadding()
        local dialogX = self.bubbleX + padding * scale
        local dialogY = self.bubbleY + padding * scale

        if section.vibrate and self.timeSinceReachedEndOfSection <= MAX_VIBRATION_TIME then
            -- Slow down vibration after 0.75 of MAX_VIBRATION_TIME
            local vibrationFadeOutPoint = 0.75
            local vibrateAmountLinear = math.clamp(
                1 - ((self.timeSinceReachedEndOfSection / MAX_VIBRATION_TIME) - vibrationFadeOutPoint)/(1 - vibrationFadeOutPoint),
                0,
                1
            )
            local vibrationAmount = 1 - love.easing.easeOutQuad(1 - vibrateAmountLinear)
            dialogX = dialogX + (2 * math.random() - 1) * 2 * scale * dialogFont.scale
            dialogY = dialogY + (2 * math.random() - 1) * 2 * scale * dialogFont.scale
        end

        local function getLinePortionToDraw(line, charactersToDraw)
            local lineToDraw = List({})

            local charactersUsed = 0
            for i, word in ipairs(line) do
                if charactersToDraw - charactersUsed <= 0 then
                    break
                end

                if input.getAnimationsForAction({
                    actionName = word,
                }) then
                    table.insert(lineToDraw, word)
                    charactersUsed = charactersUsed + 1
                else
                    local wordToDraw = utf8.sub(word, 1, charactersToDraw - charactersUsed)
                    table.insert(lineToDraw, wordToDraw)
                    -- zh_CN 汉化：utf8.sub 按字符切，charactersUsed 必须也按字符计。
                    -- 用 #（字节数）会让中文 3 字节算 3 字符进度，打字机速度变为 3 倍。
                    charactersUsed = charactersUsed + utf8.len(wordToDraw)
                end
            end

            return lineToDraw, charactersUsed
        end

        local textWidth, textLines = self:getTextWidthAndLines(scale)

        -- zh_CN 汉化：传回退 TTF 字体给 RichText，使其内部 getWidth/getHeight
        -- 用 TTF 度量中文；否则 ImageFont 对中文 getWidth 返回 0，各 part 会叠在 x=0。
        local richTextFont = dialogFont.font
        if fonts.isZhCN and fonts.isZhCN() then
            richTextFont = fonts.resolveFontForCJK(dialogFont.font)
        end

        local charactersRemaining = math.floor(self.scrollPosition)
        for yOffset, line in ipairs(textLines) do
            local lineToDraw, charactersUsed = getLinePortionToDraw(line.words, charactersRemaining)
            text.drawRichText(
                text.createRichTextWithInputs(
                    lineToDraw,
                    dialogFont.lineHeight / dialogFont.scale,
                    richTextFont,
                    {
                        color = palette.BLACK,
                        useFlatImages = true,
                        -- Manually offset to account for lowercase tails e.g. j, y, p etc.
                        -- Just looks nicer visually.
                        imageYOffset = -1,
                    }
                ),
                {
                    x = dialogX,
                    y = dialogY + (yOffset - 1) * dialogFont.lineHeight * scale + dialogFont.yOffset * scale,
                    scale = scale * dialogFont.scale,
                },
                self.gamepad
            )
            charactersRemaining = charactersRemaining - charactersUsed
            if charactersRemaining <= 0 then
                break
            end
        end
    end

    if self:isDecisionActive() then
        drawBubble(self.decisionCardX, self.decisionCardY, self.decisionCardWidth, self.decisionCardHeight, scale)
        -- zh_CN 汉化：用回退 TTF 度量中文决策标签，确保右对齐位置正确。
        local decisionDrawFont = NAME_AND_DECISION_FONT
        if fonts.isZhCN and fonts.isZhCN() then
            decisionDrawFont = fonts.resolveFontForCJK(NAME_AND_DECISION_FONT)
        end
        local wrappedLines = self.decisionWrappedLines or {}
        local lineHeight = self.decisionLineHeight or NAME_AND_DECISION_LINE_HEIGHT
        -- zh_CN 汉化：按换行后的行数累加绘制，支持长中文选项多行右对齐，
        -- 防止单行长文本横向刺破决策卡片。
        local runningY = self.decisionCardY + BORDER_SIZE * scale + 1 * scale
        for optionIndex, decisionOption in ipairs(self.dialogInteraction.decision) do
            local lines = wrappedLines[optionIndex] or { decisionOption.label }
            local textColor = palette.GREY_DARK
            if optionIndex == self.cursorPosition then
                textColor = palette.BLACK
                -- 选中项游标 ">" 绘制在首行左侧
                text.printCentreVertical(
                    ">",
                    self.decisionCardX + BORDER_SIZE * scale,
                    runningY,
                    NAME_AND_DECISION_FONT:getWidth(">") * scale,
                    lineHeight * scale,
                    NAME_AND_DECISION_FONT,
                    scale,
                    {
                        color = textColor,
                    }
                )
            end
            -- 右对齐绘制该选项的所有换行行
            for lineIndex = 1, #lines do
                local lineText = lines[lineIndex]
                local lineWidth = decisionDrawFont:getWidth(lineText)
                text.printCentreVertical(
                    lineText,
                    self.decisionCardX + (self.decisionCardWidth - BORDER_SIZE - lineWidth) * scale,
                    runningY + (lineIndex - 1) * lineHeight * scale,
                    lineWidth * scale,
                    lineHeight * scale,
                    NAME_AND_DECISION_FONT,
                    scale,
                    {
                        color = textColor,
                    }
                )
            end
            runningY = runningY + #lines * lineHeight * scale
        end
    end
end

function SpeechBubble:isDone()
    return self.isDismissed and self.bubbleAppearingTimer <= 0
end

return SpeechBubble
