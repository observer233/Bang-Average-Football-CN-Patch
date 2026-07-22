local QuestEntity = require("quest/entities/entity")
local anim8 = require("deps/anim8")
local text = require("graphics/text")
local fonts = require("assets/fonts")
local palette = require("data/palette")

local IMAGE = love.graphics.newImage("assets/images/quest/sprites/entities/train_station_sign.png")
local WIDTH = 80
local MAX_TEXT_WIDTH = WIDTH - 6
local TEXT_SCALE = 4

local TrainStationSign = QuestEntity:extend()

function TrainStationSign:new(world, x, y, width, height, properties)
    TrainStationSign.super.new(self, world, x, y, WIDTH, 48, properties)
    self.name = properties.name
end

function TrainStationSign:update(dt)
    if not self.textCanvas then
        local nameText = self.name or self.questData:getGlobal("townName")
        -- zh_CN 汉化：用回退 TTF 度量中文宽度（ImageFont 对中文 getWidth 返回 0）。
        local measureFont = fonts.SIGN
        if fonts.isZhCN and fonts.isZhCN() then
            measureFont = fonts.resolveFontForCJK(fonts.SIGN)
        end
        local textWidth = measureFont:getWidth(nameText)
        if textWidth < 1 then
            textWidth = 1
        end
        -- zh_CN 汉化：画布高度按实际字体行高动态计算，避免 ImageFont 行高
        -- 与 CJK TTF 渲染行高不一致导致文字在画布内偏移。
        local textLineHeight = measureFont:getHeight()
        self.textCanvas = love.graphics.newCanvas(textWidth * TEXT_SCALE, textLineHeight * TEXT_SCALE)
        love.graphics.pushCanvas(self.textCanvas)
        self.textCanvas:setFilter("linear", "linear")
        text.printCentreVertical(
            nameText,
            0,
            0,
            textWidth * TEXT_SCALE,
            textLineHeight * TEXT_SCALE,
            fonts.SIGN,
            TEXT_SCALE,
            {
                color = palette.BLACK,
            }
        )
        love.graphics.popCanvas()
    end
end

function TrainStationSign:isVisible()
    return true
end

function TrainStationSign:getPlayerCollisionType(player)
    return nil
end

function TrainStationSign:draw()
    love.graphics.draw(IMAGE, self.x, self.y)


    if self.textCanvas then
        local textCanvasScaleX = 1
        local canvasWidth = self.textCanvas:getWidth() / TEXT_SCALE
        local canvasHeight = self.textCanvas:getHeight() / TEXT_SCALE
        if MAX_TEXT_WIDTH < canvasWidth then
            textCanvasScaleX = MAX_TEXT_WIDTH / canvasWidth
        end
        local textCanvasX = self.x + (WIDTH - canvasWidth * textCanvasScaleX) / 2
        -- zh_CN 汉化：精准锁定到木牌贴图内部中央。
        -- 图片实际尺寸 80x24：顶部 0-5px 是悬挂链条，6-21px 是木牌面板（高度16px），
        -- 22-23 透明。文字必须在面板区域 [6, 22] 内垂直居中：
        --   panelTop=6, panelHeight=16, panelCenter=14
        --   textCanvasY = self.y + panelTop + (panelHeight - canvasHeight) / 2
        -- 原版硬编码 self.y + 5 接近面板顶部偏上，中文字体行高更大时会把字
        -- 推下溢出到面板外的椅子/地面贴图。改用面板数学居中。
        local SIGN_PANEL_TOP = 6
        local SIGN_PANEL_HEIGHT = 16
        local textCanvasY = self.y + SIGN_PANEL_TOP + (SIGN_PANEL_HEIGHT - canvasHeight) / 2
        love.graphics.draw(self.textCanvas, textCanvasX, textCanvasY, 0, textCanvasScaleX / TEXT_SCALE, 1 / TEXT_SCALE)
    end
end

return TrainStationSign
