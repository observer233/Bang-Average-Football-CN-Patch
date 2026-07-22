local utf8 = require("deps/utf8")

local ALL_CHARS = " !\"#$%&'(){}*+=,-./@0123456789:;<>?ABCDEFGHIJKLMNOPQRSTUVWXYZ_abcdefghijklmnopqrstuvwxyzÀÁÂÃÄÅÇÈÉÊËÍÎÏİÑÓÔÖÕØÙÚÛÜÆŒàáâãäåçèéêëíîïıñóôöõøùúûüæœĆćČčĘęŁłŃńŞşŠš¡¿ßºªĞğŽžȘșȚț"

local ALL_CHARS_AS_TABLE = {}
for i = 1, utf8.len(ALL_CHARS) do
    local char = utf8.sub(ALL_CHARS, i, i)
    table.insert(ALL_CHARS_AS_TABLE, char)
end

-- Commented out fonts are either unused (and so skipped so they aren't loaded
-- unnecessarily) or just left for posterity having been replaced by image fonts.
local fonts = {
    -- HUD = love.graphics.newFont("assets/fonts/Blocktopia.ttf", 16),
    HUD = love.graphics.newImageFont("assets/fonts/images/Blocktopia.png", ALL_CHARS),
    BLOCK = {
        IMAGE_FONT = love.graphics.newImageFont("assets/fonts/images/upheavtt.png", ALL_CHARS),
        SMALL = love.graphics.newFont("assets/fonts/upheavtt.ttf", 20),
        MEDIUM = love.graphics.newFont("assets/fonts/upheavtt.ttf", 40),
        LARGE = love.graphics.newFont("assets/fonts/upheavtt.ttf", 80),
        -- X_LARGE = love.graphics.newFont("assets/fonts/upheavtt.ttf", 120),
    },
    FIVE = {
        SMALL = love.graphics.newFont("assets/fonts/FiveByFive.ttf", 8),
        -- MEDIUM = love.graphics.newFont("assets/fonts/FiveByFive.ttf", 16),
        -- LARGE = love.graphics.newFont("assets/fonts/FiveByFive.ttf", 24),
    },
    -- SIGN = love.graphics.newFont("assets/fonts/8-bit-hud.ttf", 5),
    SIGN = love.graphics.newImageFont("assets/fonts/images/8-bit-hud.png", ALL_CHARS),
    -- PARAGRAPH = love.graphics.newFont("assets/fonts/7x5.ttf", 8),
    PARAGRAPH = love.graphics.newImageFont("assets/fonts/images/7x5.png", ALL_CHARS),
    -- Not a font, but needed elsewhere.
    ALL_CHARS = ALL_CHARS_AS_TABLE,
}

-- ===== zh_CN 汉化补丁：位图字体（ImageFont）中文回退逻辑 =====
-- ImageFont（PNG 位图字体）无法渲染中文字符，会导致方块/乱码。
-- 当当前语言为 zh_CN 时，所有 ImageFont 渲染需安全回退到已替换为
-- 方舟像素体中文 TTF 的 upheavtt.ttf，从物理层面消除方块。

-- 标记所有 ImageFont 引用（用于后续判断某个 font 对象是否为位图字体）
local IMAGE_FONT_REFS = {
    [fonts.HUD] = true,
    [fonts.BLOCK.IMAGE_FONT] = true,
    [fonts.SIGN] = true,
    [fonts.PARAGRAPH] = true,
}

-- zh_CN 专用 TTF 回退字体（upheavtt.ttf 已被方舟像素体物理覆盖）
-- 尺寸尽量贴近原 ImageFont 的视觉大小，保证布局不错乱。
-- FIVE.SMALL 原 8px 对方舟 12px 像素字体过小（点阵重叠模糊），
-- 提升至 12px（方舟原生尺寸）保证小字清晰可读。
local CJK_TTF_FALLBACK = {
    HUD = love.graphics.newFont("assets/fonts/upheavtt.ttf", 16),
    SIGN = love.graphics.newFont("assets/fonts/upheavtt.ttf", 16),
    PARAGRAPH = love.graphics.newFont("assets/fonts/upheavtt.ttf", 12),
    FIVE = love.graphics.newFont("assets/fonts/upheavtt.ttf", 12),
}

-- 所有需要 zh_CN 回退到 TTF 的字体引用集合：
-- - ImageFont（无法渲染中文）
-- - FIVE.SMALL（8px 过小，方舟字体需至少 12px 才清晰）
local CJK_FALLBACK_FONT_REFS = {
    [fonts.HUD] = true,
    [fonts.BLOCK.IMAGE_FONT] = true,
    [fonts.SIGN] = true,
    [fonts.PARAGRAPH] = true,
    [fonts.FIVE.SMALL] = true,
}

-- 反向映射：需回退字体 → 对应的 TTF 回退字体
local CJK_FONT_TO_TTF = {
    [fonts.HUD] = CJK_TTF_FALLBACK.HUD,
    [fonts.SIGN] = CJK_TTF_FALLBACK.SIGN,
    [fonts.PARAGRAPH] = CJK_TTF_FALLBACK.PARAGRAPH,
    [fonts.FIVE.SMALL] = CJK_TTF_FALLBACK.FIVE,
}

-- 检测当前用户语言是否为 zh_CN
-- zh_CN 汉化：缓存结果。isZhCN() 在每帧的 printCentreVertical/wrapTextIntoLines 等
-- 多处被调用（单次对话气泡约 10-15 次/帧），每次都 pcall+require+getUserSetting+字符串比较。
-- 语言切换极少发生（仅在设置界面手动切换），通过 invalidateZhCNCache 在 onChange 时失效。
local zhCNCache = nil  -- nil=未初始化, true/false=已缓存
local function isZhCN()
    if zhCNCache ~= nil then
        return zhCNCache
    end
    local ok, userSettings = pcall(require, "data/user_settings")
    if ok and userSettings then
        zhCNCache = userSettings.getUserSetting("locale") == "zh_CN"
        return zhCNCache
    end
    zhCNCache = false
    return false
end

-- zh_CN 汉化：使 isZhCN 缓存失效（在 user_settings.locale 的 onChange 钩子中调用）。
local function invalidateZhCNCache()
    zhCNCache = nil
end

-- 判断指定 font 对象是否为 ImageFont（位图字体）
local function isImageFont(font)
    return IMAGE_FONT_REFS[font] == true
end

-- 获取需回退字体对应的中文 TTF；非回退字体或非 zh_CN 时原样返回。
local function resolveFontForCJK(font)
    if isZhCN() and CJK_FALLBACK_FONT_REFS[font] then
        return CJK_FONT_TO_TTF[font] or font
    end
    return font
end

-- 强制所有 Font 对象使用 nearest 过滤模式，确保像素清晰，
-- 避免缩放时中文笔画模糊。配合 main.lua 的 setDefaultFilter 双保险。
local function applyNearestFilter(font)
    if font and font.setFilter then
        font:setFilter("nearest", "nearest")
    end
end
applyNearestFilter(fonts.HUD)
applyNearestFilter(fonts.BLOCK.IMAGE_FONT)
applyNearestFilter(fonts.BLOCK.SMALL)
applyNearestFilter(fonts.BLOCK.MEDIUM)
applyNearestFilter(fonts.BLOCK.LARGE)
applyNearestFilter(fonts.FIVE.SMALL)
applyNearestFilter(fonts.SIGN)
applyNearestFilter(fonts.PARAGRAPH)
applyNearestFilter(CJK_TTF_FALLBACK.HUD)
applyNearestFilter(CJK_TTF_FALLBACK.SIGN)
applyNearestFilter(CJK_TTF_FALLBACK.PARAGRAPH)
applyNearestFilter(CJK_TTF_FALLBACK.FIVE)

fonts.isImageFont = isImageFont
fonts.isZhCN = isZhCN
fonts.resolveFontForCJK = resolveFontForCJK
fonts.CJK_TTF_FALLBACK = CJK_TTF_FALLBACK
-- zh_CN 汉化：导出缓存失效函数，供 user_settings.locale 的 onChange 钩子调用。
fonts.invalidateZhCNCache = invalidateZhCNCache

return fonts
