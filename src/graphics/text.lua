local palette = require("data/palette")
local outline = require("graphics/outline")
local Object = require("deps/classic")
local input = require("graphics/input")
local config = require("config")
local canvasCache = require("graphics/canvas_cache")
local fonts = require("assets/fonts")
local utf8 = require("deps/utf8")

local CANVAS_BUFFER = 32
local SHADOW_ALPHA = 0.5

-- This function exists as an esoteric hack to support image fonts with special
-- characters for the BLOCK font. Specifically, this allows multiple font sizes
-- to exist (as they did with TTF fonts) without needing to scale the raw font
-- image file up (which would result in a massive image). The TTF font is still
-- used to identify the font, and is used for any getWidth() etc. calls as these
-- results will still be correct; the font is hotswapped for the image font at
-- draw time and scaled appropriately.
local function getFontAndFontScale(font)
    -- zh_CN 汉化：位图字体（ImageFont）无法渲染中文，zh_CN 下不做热切换，
    -- 直接使用已替换为中文 TTF 的 BLOCK.SMALL/MEDIUM/LARGE，避免打出方块。
    if fonts.isZhCN and fonts.isZhCN() then
        if font == fonts.BLOCK.SMALL or font == fonts.BLOCK.MEDIUM or font == fonts.BLOCK.LARGE then
            return font, 1
        end
        -- 其余需回退字体（ImageFont 或小字号 TTF 如 FIVE.SMALL）统一交给
        -- resolveFontForCJK 处理；非回退字体返回原 font，不影响布局。
        local resolved = fonts.resolveFontForCJK(font)
        if resolved ~= font then
            return resolved, 1
        end
    end
    if font == fonts.BLOCK.SMALL then
        return fonts.BLOCK.IMAGE_FONT, 1
    elseif font == fonts.BLOCK.MEDIUM then
        return fonts.BLOCK.IMAGE_FONT, 2
    elseif font == fonts.BLOCK.LARGE then
        return fonts.BLOCK.IMAGE_FONT, 4
    end
    return font, 1
end

local function getCanvasFromCache(text, color, font)
    return canvasCache.getCanvasFromCache("text", canvasCache.getCacheKey({ text, color, font }))
end

local function addCanvasToCache(canvas, text, color, font)
    canvasCache.addCanvasToCache(canvas, "text", canvasCache.getCacheKey({ text, color, font }))
end

local function printOntoCanvas(text, color, font)
    local canvas = getCanvasFromCache(text, color, font)

    if canvas then
        return canvas
    end

    local fontToDraw, fontScale = getFontAndFontScale(font)

    -- zh_CN 汉化：当回退到 TTF 时，需用 fontToDraw 的度量来计算画布尺寸，
    -- 否则用原 ImageFont 度量会导致中文被裁剪。fontScale 已纳入计算。
    canvas = love.graphics.newCanvas(
        fontToDraw:getWidth(text) * fontScale + CANVAS_BUFFER * 2,
        fontToDraw:getHeight(text) * fontScale + CANVAS_BUFFER * 2
    )
    love.graphics.pushCanvas(canvas)
    love.graphics.setColor(palette.toRgba(color))
    love.graphics.setFont(fontToDraw)
    love.graphics.print(
        text,
        CANVAS_BUFFER,
        CANVAS_BUFFER,
        0,
        fontScale,
        fontScale
    )
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.popCanvas()

    addCanvasToCache(canvas, text, color, font)

    return canvas
end

local function printWithOutline(text, x, y, font, scale, options)
    local textCanvas = printOntoCanvas(text, options.color, font)

    local outlinedTextCanvas = outline.drawToCanvasWithOutline(
        (function()
            love.graphics.draw(textCanvas)
        end),
        palette.toRgba(options.outlineColor),
        options.outlineWidth,
        textCanvas:getWidth(),
        textCanvas:getHeight(),
        canvasCache.getCacheKey({ text, options.color, font, options.outlineColor, options.outlineWidth })
    )

    local alpha = options.alpha or 1

    if options.shadowDepth and options.shadowDepth > 0 then
        love.graphics.setColor(0, 0, 0, SHADOW_ALPHA * alpha)
        love.graphics.draw(
            outlinedTextCanvas,
            x - CANVAS_BUFFER * scale + options.shadowDepth * scale,
            y - CANVAS_BUFFER * scale + options.shadowDepth * scale,
            0,
            scale,
            scale
        )
    end
    love.graphics.setColor(1, 1, 1, alpha)
    love.graphics.draw(
        outlinedTextCanvas,
        x - CANVAS_BUFFER * scale,
        y - CANVAS_BUFFER * scale,
        0,
        scale,
        scale
    )
    love.graphics.setColor(1, 1, 1, 1)
end

local function printSimple(text, x, y, font, scale, options)
    options = options or {}

    -- Pixely fonts require hard pixels.
    x = math.floor(x)
    y = math.floor(y)

    local fontToDraw, fontScale = getFontAndFontScale(font)
    love.graphics.setFont(fontToDraw)

    local alpha = options.alpha or 1
    if options.outlineColor then
        printWithOutline(text, x, y, font, scale, options)
    else
        if options.shadowDepth then
            love.graphics.setColor(0, 0, 0, SHADOW_ALPHA * alpha)
            love.graphics.print(
                text,
                x + options.shadowDepth,
                y + options.shadowDepth,
                0,
                scale * fontScale,
                scale * fontScale
            )
        end
        love.graphics.setColor(palette.toRgba(options.color, alpha))
        love.graphics.print(
            text,
            x,
            y,
            0,
            scale * fontScale,
            scale * fontScale
        )
    end

    if options.overlayColor then
        love.graphics.setColor(palette.toRgba(options.overlayColor, options.overlayAlpha))
        love.graphics.print(
            text,
            x,
            y,
            0,
            scale * fontScale,
            scale * fontScale
        )
    end

    love.graphics.setColor(1, 1, 1, 1)
end

local function printCentreVertical(text, x, y, width, height, font, scale, options)
    options = options or {}
    -- zh_CN 汉化：用回退 TTF 度量中文宽度和高度。ImageFont 对中文 getWidth 返回 0，
    -- 且 getHeight 返回图片单元格高度（与实际渲染的 CJK TTF 行高不一致），
    -- 会导致居中数学偏移错误（文字在框内偏下/偏上）。
    local measureFont = font
    if fonts.isZhCN and fonts.isZhCN() then
        measureFont = fonts.resolveFontForCJK(font)
    end
    local textWidth = measureFont:getWidth(text) * scale
    local textHeight = measureFont:getHeight() * scale

    -- zh_CN 汉化：紧凑框兜底。caller 传 width<=0 时原意是用 width=textWidth 做
    -- 无偏移绘制，但 ImageFont 对中文 getWidth=0 使 x 被推到右边界。
    -- 这里按「右对齐到 x」重绘：drawX = x - textWidth，使文本结束于 x，
    -- 避免向右溢出（覆盖 hud/match_stats/job 等 30+ 右对齐场景）。
    -- 注意：刻意不在此处做多行折行——折行会改变行数，破坏 caller 的纵向布局
    -- （列表/卡片的 item_height 只预留了单行高度，多行会导致重叠）。
    -- 需要折行的场景应显式调用 printCentreWrapped / printLeftWrapped。
    if fonts.isZhCN and fonts.isZhCN() and width <= 0 then
        printSimple(
            text,
            math.floor(x - textWidth),
            math.floor(y + (height - textHeight)/2),
            font,
            scale,
            options
        )
        return
    end

    printSimple(
        text,
        math.floor(x + (width - textWidth)/2),
        math.floor(y + (height - textHeight)/2),
        font,
        scale,
        options
    )
end

local function printCentreVerticalOnly(text, x, y, height, font, scale, options)
    options = options or {}
    local textHeight = font:getHeight(text) * scale

    printSimple(
        text,
        x,
        math.floor(y + (height - textHeight)/2),
        font,
        scale,
        options
    )
end

local function printCentre(text, x, y, width, font, scale, options)
    options = options or {}
    local textHeight = font:getHeight(text) * scale
    printCentreVertical(text, x, y, width, textHeight, font, scale, options)
end

-- zh_CN 汉化：中文无词间空格，原 %S+ 分词会让整段中文成为一个"单词"无法换行。
-- 此函数对超长词（如中文长串）按 utf8 字符逐字断行，英文单词仍保持完整。
local function wrapTextIntoLinesCJK(text, width, font)
    local lines = {}
    local currentLine = ""

    for word in string.gmatch(text, "%S+") do
        if font:getWidth(word) > width then
            -- 单个词就超宽，按 utf8 字符逐字断行
            if #currentLine > 0 then
                table.insert(lines, currentLine)
                currentLine = ""
            end
            local seg = ""
            local wordLen = utf8.len(word)
            local i = 1
            while i <= wordLen do
                local char = utf8.sub(word, i, i)
                if #seg > 0 and font:getWidth(seg .. char) > width then
                    table.insert(lines, seg)
                    seg = char
                else
                    seg = seg .. char
                end
                i = i + 1
            end
            if #seg > 0 then
                currentLine = seg
            end
        else
            -- 正常按空格分词
            if #currentLine == 0 then
                currentLine = word
            else
                local candidateLine = currentLine.." "..word
                if font:getWidth(candidateLine) > width then
                    table.insert(lines, currentLine)
                    currentLine = word
                else
                    currentLine = candidateLine
                end
            end
        end
    end

    if #currentLine > 0 then
        table.insert(lines, currentLine)
    end

    return lines
end

local function wrapTextIntoLines(text, width, font)
    -- zh_CN 汉化：中文无词间空格，用按字符断行算法；
    -- 同时用回退 TTF 字体度量（ImageFont 对中文 getWidth 不准）。
    if fonts.isZhCN and fonts.isZhCN() then
        local measureFont = fonts.resolveFontForCJK(font)
        return wrapTextIntoLinesCJK(text, width, measureFont)
    end

    local lines = {}

    local currentLine = ""
    for word in string.gmatch(text, "%S+") do
        if #currentLine == 0 then
            -- Should only run on first word. Every time after that, currentLine will
            -- have at least one word in it.
            currentLine = word
        else
            local candidateLine = currentLine.." "..word
            local candidateLineWidth = font:getWidth(candidateLine)
            if candidateLineWidth > width then
                -- Out of space; save buffered line and move onto next line.
                table.insert(lines, currentLine)
                currentLine = word
            else
                currentLine = candidateLine
            end
        end
    end

    -- Save whatever is left in the buffer.
    table.insert(lines, currentLine)

    return lines
end

local function printWrapped(printFunction, text, x, y, width, font, scale, options)
    options = options or {}

    -- zh_CN 汉化：用回退 TTF 字体计算行高（ImageFont 的 getHeight 对中文不准），
    -- 保证换行后的行距与实际渲染高度匹配。
    local measureFont = font
    if fonts.isZhCN and fonts.isZhCN() then
        measureFont = fonts.resolveFontForCJK(font)
    end

    local fontHeight = measureFont:getHeight("ABCDEFG") * scale
    if options.lineSpacing then
        fontHeight = fontHeight + options.lineSpacing
    end

    local lines = wrapTextIntoLines(text, width / scale, font)
    for yOffset, line in ipairs(lines) do
        printFunction(line, (yOffset - 1) * fontHeight)
    end

    -- Return the drawn height to allow calling functions to operate
    -- off the eventual height of the wrapped text.
    return #lines * fontHeight
end

local function printCentreWrapped(text, x, y, width, font, scale, options)
    return printWrapped(
        (function (line, yOffset)
            printCentre(line, x, y + yOffset, width, font, scale, options)
        end),
        text, x, y, width, font, scale, options
    )
end

local function printLeftWrapped(text, x, y, width, font, scale, options)
    return printWrapped(
        (function (line, yOffset)
            printSimple(line, x, y + yOffset, font, scale, options)
        end),
        text, x, y, width, font, scale, options
    )
end

local function getWrappedHeight(text, width, font, scale, options)
    -- Use a dummy drawing function to get the expected height of some
    -- wrapped text before drawing it later, to help calculate positions/
    -- card heights etc.
    options = options or {}
    return printWrapped(
        (function () end),
        text, 0, 0, width, font, scale, options
    )
end

local RichText = Object:extend()

function RichText:new(parts, height, font, textOptions)
    self.height = height
    self.font = font
    self.textOptions = textOptions

    self.textParts = {}
    self.imageParts = {}
    self.width = 0

    local x = 0
    for _, part in ipairs(parts) do
        local partWidth
        if type(part) == "string" then
            table.insert(
                self.textParts,
                {
                    x = x,
                    y = (self.height - self.font:getHeight("ABCDEFGHIJKLM"))/2,
                    text = part,
                }
            )
            partWidth = self.font:getWidth(part)
        else
            local drawable = part.drawable
            if not drawable then
                drawable = part
            end
            local imageFrames = drawable.frames
            if not imageFrames then
                imageFrames = drawable.PLAYSTATION.NORMAL.frames
            end
            local _, _, imageWidth, imageHeight = imageFrames[1]:getViewport()
            table.insert(
                self.imageParts,
                {
                    x = x,
                    y = (self.height - imageHeight)/2,
                    width = imageWidth,
                    height = imageHeight,
                    image = drawable,
                    arcRatio = part.arcRatio,
                }
            )
            partWidth = imageWidth
        end
        x = x + partWidth
        self.width = self.width + partWidth
    end
end

function RichText:draw(x, y, scale, gamepad)
    for _, textPart in ipairs(self.textParts) do
        printSimple(
            textPart.text,
            x + textPart.x * scale,
            y + textPart.y * scale,
            self.font,
            scale,
            self.textOptions
        )
    end
    local activeDevice
    if gamepad then
        activeDevice = gamepad:getActiveDevice()
    end
    for _, imagePart in ipairs(self.imageParts) do
        local image = imagePart.image
        if not image.draw then
            if activeDevice == "joy" or config.DEBUG.FORCE_INPUT_CONSOLE then
                image = imagePart.image[gamepad:getInputMapping()]
            else
                image = imagePart.image.KEYBOARD
            end
            if self.textOptions.useFlatImages then
                image = image.FLAT
            else
                image = image.NORMAL
            end
        end
        
        local imageX = math.floor(x + imagePart.x * scale)
        local imageY = math.floor(y + (imagePart.y + (self.textOptions.imageYOffset or 0)) * scale)

        local function drawImage(xOffset, yOffset)
            image:draw(
                math.floor(imageX + xOffset),
                math.floor(imageY + yOffset),
                0,
                scale,
                scale
            )
        end

        local alpha = 1
        if self.textOptions.alpha then
            alpha = self.textOptions.alpha
        end

        if self.textOptions.shadowDepth then
            love.graphics.setColor(0, 0, 0, SHADOW_ALPHA * alpha)
            drawImage(self.textOptions.shadowDepth * scale, self.textOptions.shadowDepth * scale)
            love.graphics.setColorClear()
        end

        -- Show an arc-stenciled outline to indicate a button being held down,
        -- or some other reason I haven't thought of yet.
        if imagePart.arcRatio then
            love.graphics.stencil((function()
                love.graphics.arc(
                    "fill",
                    imageX + imagePart.width / 2 * scale,
                    imageY + imagePart.height / 2 * scale,
                    32 * scale,
                    -math.pi/2,
                    -math.pi/2 + imagePart.arcRatio * math.pi * 2
                )
            end))
            love.graphics.setStencilTest("greater", 0)
            local imageWithOutline = outline.drawToCanvasWithOutline(
                (function()
                    image:draw(8, 8)
                end),
                palette.toRgba(palette.WHITE),
                1,
                imagePart.width + 16,
                imagePart.height + 16,
                canvasCache.getCacheKey({ image })
            )
            love.graphics.draw(
                imageWithOutline,
                imageX - 8 * scale,
                imageY - 8 * scale,
                0,
                scale,
                scale
            )
            love.graphics.setStencilTest()
        end

        love.graphics.setColor(palette.toRgba(self.textOptions.color, alpha))
        drawImage(0, 0)
        if self.textOptions.overlayColor then
            love.graphics.setColor(palette.toRgba(self.textOptions.overlayColor, self.textOptions.overlayAlpha))
            drawImage(0, 0)
        end
        love.graphics.setColorClear()
    end
end

local function createRichText(parts, height, font, textOptions)
    -- Only doing this so the file only exports functions and not a mix
    -- of functions and classes.
    -- local richText = text.RichText(...) looks worse than richText = text.createRichText(...) imo.
    -- I am an embarrassment.
    return RichText(parts, height, font, textOptions)
end

local function drawRichText(richText, drawOptions, gamepad)
    -- Draws a premade RichText instance with support for alignment.
    local drawX = drawOptions.x
    local drawY = drawOptions.y
    if drawOptions.centreHorizontally then
        drawX = drawOptions.x + (drawOptions.containerWidth - richText.width * drawOptions.scale)/2
    end

    richText:draw(
        drawX,
        drawY,
        drawOptions.scale,
        gamepad
    )
end

local function createRichTextWithInputs(parts, height, font, textOptions)
    for i = 1, #parts do
        local partText = parts[i]
        local arcRatio = nil
        if type(parts[i]) == "table" then
            partText = parts[i].text
            arcRatio = parts[i].arcRatio
        end
        local inputAnimations = input.getAnimationsForAction({
            actionName = partText,
        })
        if inputAnimations then
            parts[i] = {
                drawable = inputAnimations,
                arcRatio = arcRatio
            }
        end
    end
    return createRichText(parts, height, font, textOptions)
end

local function drawRichTextWithInputs(parts, height, font, textOptions, gamepad, drawOptions)
    -- Creates a single use RichText object and draws it straight away.
    local richText = createRichTextWithInputs(parts, height, font, textOptions)
    drawRichText(richText, drawOptions, gamepad)
end

local styleBuilders = {}

function styleBuilders.outlinedSmallText(color, outlineColor, alpha, options)
    options = options or {}
    return {
        color = color,
        alpha = alpha or 1,
        outlineWidth = 1,
        outlineColor = outlineColor,
        shadowDepth = options.shadowDepth or 1,
    }
end

function styleBuilders.outlinedSmallTextWithFadedOverlay(color, outlineColor, overlayColor, overlayAlpha, alpha)
    local outlinedSmallTextStyle = styleBuilders.outlinedSmallText(color, outlineColor, alpha)
    outlinedSmallTextStyle.overlayColor = overlayColor
    outlinedSmallTextStyle.overlayAlpha = overlayAlpha
    return outlinedSmallTextStyle
end

local styles = {
    titleText = {
        color = palette.WHITE,
        alpha = 1,
        outlineWidth = 2,
        outlineColor = palette.BLACK,
        shadowDepth = 2,
    },
}

return {
    createRichText = createRichText,
    drawRichText = drawRichText,
    createRichTextWithInputs = createRichTextWithInputs,
    drawRichTextWithInputs = drawRichTextWithInputs,
    print = printSimple,
    printCentre = printCentre,
    printCentreVertical = printCentreVertical,
    printCentreVerticalOnly = printCentreVerticalOnly,
    wrapTextIntoLines = wrapTextIntoLines,
    printCentreWrapped = printCentreWrapped,
    printLeftWrapped = printLeftWrapped,
    getWrappedHeight = getWrappedHeight,
    styleBuilders = styleBuilders,
    styles = styles,
}
