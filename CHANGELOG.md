# 更新日志 / Changelog

本项目遵循 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.0.0/) 风格，
版本号遵循 [Semantic Versioning](https://semver.org/lang/zh-CN/)。

---

## v1.0.0 - 2026-07-23

### 🎉 首个公开发布版本

为《Bang Average Football》（Love2D 引擎）制作的简体中文汉化补丁，
首次整合经典赛季真实球员数据库，并提供一键安装与 GitHub 自动 Release 流水线。

### Added

- **简体中文语言包**：完整翻译游戏文本（`data/strings.json`），
  属性缩写本地化为单字中文：速/传/射/控/敏/抢/力/扑。
- **方舟像素体中文 TTF 字体缝合**：将原版 `upheavtt.ttf` 替换为方舟像素体，
  并与 simhei.ttf 缝合补齐缺失汉字，从物理层面消除 ImageFont 方块乱码。
- **CJK 字体回退机制**：`assets/fonts/init.lua` 新增 `resolveFontForCJK()`，
  在 zh_CN 语言下将 ImageFont（PNG 位图字体）安全回退到 TTF 字体渲染。
- **2021-2022 赛季英超数据库**（`database_2122_epl`）：20 支球队 / 237 名真实球员，
  含曼城、利物浦、切尔西、热刺、阿森纳、曼联、西汉姆联等完整阵容，
  真实主客场球衣颜色，能力值换算为游戏 1-10 梯度。
  - 明星球员：De Bruyne、Salah、Kane、Son、Cristiano Ronaldo、Bruno Fernandes 等。
- **2013-2014 赛季西甲数据库**（`database_1314_laliga`）：20 支球队 / 225 名真实球员，
  含马德里竞技（冠军）、巴塞罗那、皇家马德里、毕尔巴鄂竞技等完整阵容。
  - 经典球星：Messi、Ronaldo、Diego Costa、Modric、Iniesta、Bale、Griezmann 等。
- **内置数据库自动部署机制**：游戏启动时自动将源码包内置数据库
  复制到 `<saveDir>/custom/databases/`，玩家无需手动放置数据库文件，
  在「新建存档 → 选择数据库」界面直接可见。
- **一键安装脚本** `安装汉化补丁.bat`：交互式菜单支持
  安装汉化 / 安装英超数据库 / 安装西甲数据库 / 还原官方默认。
- **GitHub Actions 自动 Release 流水线**（`.github/workflows/release.yml`）：
  推送 `v*.*.*` tag 自动构建三个发布 ZIP 并创建 GitHub Release。
- **构建脚本** `scripts/build_patch.py` 与 **版本维护脚本** `scripts/bump_version.py`。

### Changed

- **全局字体过滤模式改为 nearest**：`main.lua` 添加
  `love.graphics.setDefaultFilter("nearest", "nearest")`，所有 Font 对象调用
  `setFilter("nearest","nearest")`，保证像素字体清晰不模糊。
- **对话气泡内边距自适应**：zh_CN 语言下主对话气泡 `BORDER_SIZE` 从 4px 增至 7px，
  为中文笔画留出呼吸空间；名字气泡与决策卡保持原尺寸不变。
- **存档槽位布局动态化**：`ui/file_select.lua` 改用 `rightColumnBoxWidth` 与
  动态 `lineGap` 适配中文行高，解决加载存档页面文字挤在一起的问题。
- **属性缩写汉化**：`game_src/data/strings.json` 的 `zh_CN` 条目下，
  将 SPE/PAS/SHO/CON/AGI/TAC/POW/HAN 全部本地化为单字中文。

### Fixed

- **站牌文字坐标偏移回归**：`quest/entities/train_station_sign.lua` 站牌贴图实际
  尺寸 80×24（非之前假设的 48），y=0-5 为悬挂链条、y=6-21 为木牌面板（高 16px），
  修复后文字 Y 锁定为 `self.y + SIGN_PANEL_TOP + (SIGN_PANEL_HEIGHT - canvasHeight) / 2`，
  精准悬浮于木牌面板正中央，不再溢出到下方椅子贴图。
- **`printCentreVertical` 行高计算错误**：`graphics/text.lua` 原代码使用
  `font:getHeight()`（ImageFont 单元格高度），但 zh_CN 实际渲染的是 CJK TTF（行高不同）
  导致垂直居中偏移；改用 `measureFont:getHeight()` 修正。
- **对话分支选项超出右边界**：自动折行兜底逻辑改为 tightbox 右对齐，
  消除选项刺破对话框右侧的问题。
- **加载存档界面文字垂直重叠**：移除 `printCentreVertical` 中错误的自动多行折行分支，
  改用动态行高 `font:getHeight() * 1.2`，避免列表项多行重叠。

### Performance

- **`fonts.isZhCN()` 缓存**：原版每次调用都 `pcall+require+getUserSetting+字符串比较`，
  每帧约 10-15 次调用。新增 memoization 缓存结果，并通过 `user_settings.locale`
  的 `onChange` 钩子在切换语言时自动失效缓存。
- **对话气泡 CJK 换行缓存**：`ui/speech_bubble.lua` 的 `getTextWidthAndLines()` 与
  决策选项换行结果添加 memoization（缓存键含 scale / textSection / uiWidth），
  避免每帧调用 `wrapTextIntoLinesCJK` 重算，显著降低小镇移动掉帧卡顿。
