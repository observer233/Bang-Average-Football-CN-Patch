# 《Bang Average Football》简体中文汉化补丁

> 玩家自制 · 非官方 · 仅供学习交流使用 · 请支持正版游戏

为 [Bang Average Football](https://store.steampowered.com/app/2942080/Bang_Average_Football/)
（Love2D 引擎像素足球游戏）制作的简体中文汉化补丁，并附带两个经典赛季的真实球员数据库。

---

## ✨ 核心功能

- 🇨🇳 **完整简体中文化**：游戏文本、属性、菜单、对话全部翻译
- 🔤 **高清像素汉字**：方舟像素体 + simhei 缝合字体，消除位图字体方块乱码
- 📐 **自适应 CJK 排版**：对话气泡、存档槽、站牌名牌的中文换行与垂直居中专门优化
- ⚽ **21-22 英超数据库**：曼城、利物浦、切尔西等 20 队 / 237 名真实球员
- 🏆 **13-14 西甲数据库**：马竞（冠军）、巴萨、皇马等 20 队 / 225 名经典球星
- ⚡ **性能优化**：CJK 换行结果缓存、`isZhCN()` memoization，降低小镇移动掉帧
- 🎀 **一键安装**：双击 `.bat` 脚本即可安装/还原，自动备份原版

---

## 📦 三步安装教程（小白友好）

### 第 1 步：下载 Release 包

前往本项目的 [Releases 页面](../../releases)，下载最新版的：

- `BangAverageFootball_CN_Patch_vX.Y.Z.zip`（汉化补丁，必下）
- `Database_Mod_2122_EPL.zip`（可选：21-22 英超数据库）
- `Database_Mod_1314_LaLiga.zip`（可选：13-14 西甲数据库）

### 第 2 步：解压到游戏根目录

找到你的 Steam 游戏安装目录（通常是
`C:\Program Files (x86)\Steam\steamapps\common\Bang Average Football\`），
把 ZIP 里的**所有文件**解压到这个目录下，与原版 `game.exe` 同级。

解压后你应该看到这些新增文件：

```
Bang Average Football\
├── game.exe                    ← 原版游戏（会被脚本自动备份）
├── src\                        ← 汉化修改文件
├── database_mods\              ← 数据库 JSON
├── 安装汉化补丁.bat            ← 一键安装脚本
└── README.md
```

### 第 3 步：运行安装脚本

**双击 `安装汉化补丁.bat`**，按菜单提示操作：

```
============================================
  Bang Average Football 汉化补丁安装器
============================================
请选择操作：
  [1] 安装简体中文完整汉化补丁
  [2] 安装 2021-2022 赛季英超真实数据库
  [3] 安装 2013-2014 赛季西甲真实数据库
  [4] 还原官方默认语言/数据库
  [0] 退出
============================================
```

- 首次运行会自动把 `game.exe` 备份为 `game_backup.exe`（可随时还原）
- 装完汉化补丁后，启动游戏 → 主菜单 → 设置 → 语言 → 选择「简体中文」
- 装完数据库后，新建存档时即可在「选择数据库」界面看到新选项

---

## 🎮 数据库内容预览

### 21-22 英超（`database_2122_epl`）

| 球队 | 明星球员 |
|------|---------|
| 曼城 Manchester City | De Bruyne, Foden, Cancelo |
| 利物浦 Liverpool | Salah, Mané, Van Dijk, Alexander-Arnold |
| 切尔西 Chelsea | Lukaku, Mount, Kante, Werner |
| 热刺 Tottenham | Kane, Son, Kulusevski |
| 阿森纳 Arsenal | Saka, Ødegaard, Smith Rowe |
| 曼联 Manchester United | C. Ronaldo, Bruno Fernandes, Sancho |
| ...另 14 支球队 | 完整 20 队阵容 |

### 13-14 西甲（`database_1314_laliga`）

| 球队 | 明星球员 |
|------|---------|
| 马德里竞技 Atlético Madrid（冠军）| Diego Costa, Koke, Godín, Courtois |
| 巴塞罗那 Barcelona | Messi, Iniesta, Xavi, Neymar |
| 皇家马德里 Real Madrid | C. Ronaldo, Bale, Modrić, Ramos |
| 毕尔巴鄂竞技 Athletic Bilbao | Aduriz, Muniain, Laporte |
| ...另 16 支球队 | 完整 20 队阵容 |

---

## ❓ 常见问题 FAQ

### Q1：安装后启动游戏出现方块/乱码？
A：确认你装的是完整汉化补丁（选项 1），且在游戏内主菜单 → 设置 → 语言中
选择了「简体中文」。字体回退机制会自动将位图字体替换为方舟像素 TTF。

### Q2：装了数据库但新建存档时看不到？
A：数据库需要先装汉化补丁（选项 1）才能被游戏正确加载。装好后游戏启动时
会自动把内置数据库部署到存档目录，新建存档时即可见。

### Q3：想还原原版怎么办？
A：再次双击 `安装汉化补丁.bat`，选 `[4] 还原官方默认语言/数据库`，
脚本会从 `game_backup.exe` 恢复原版。

### Q4：Steam 验证文件完整性会不会破坏汉化？
A：会的。Steam 验证会覆盖 `game.exe`，让汉化失效。验证后需要重新运行
安装脚本重新部署。建议平时不要验证完整性。

### Q5：游戏更新后汉化还能用吗？
A：游戏大版本更新可能修改 Lua 文件结构，导致汉化补丁部分失效。
请到本项目 [Releases 页面](../../releases) 查看是否有对应新版本的补丁。

---

## 🛠️ 开发者指南

### 项目结构

```
.
├── .github/workflows/release.yml   # GitHub Actions 自动 Release
├── src/                            # 汉化修改文件（覆盖到 game_src/ 对应位置）
│   ├── assets/fonts/               # 缝合后的中文 TTF + init.lua 字体回退
│   ├── graphics/text.lua           # CJK 排版与换行修复
│   ├── data/                       # strings.json 翻译 + locales/user_settings
│   ├── ui/                         # speech_bubble 缓存 + file_select 修复
│   ├── quest/                      # train_station_sign 站牌坐标
│   ├── utils/custom_content_utils  # 导出 copyFilesFromDirectory
│   ├── i18n.lua / locale_select    # zh_CN 语言加载与界面
│   └── main.lua / game.lua         # 启动钩子与 setDefaultFilter
├── database_mods/                  # 独立数据库补丁
│   ├── 2122_epl/database.json      # 21-22 英超
│   └── 1314_laliga/database.json   # 13-14 西甲
├── scripts/
│   ├── build_patch.py              # 打包发布 ZIP
│   └── bump_version.py             # 版本号与 CHANGELOG 维护
├── 安装汉化补丁.bat                # 玩家一键安装
├── README.md
├── CHANGELOG.md
└── VERSION                         # 当前版本号
```

### 本地构建发布包

```powershell
python scripts/build_patch.py --version 1.0.0 --out dist
```

会在 `dist/` 下生成三个 ZIP（汉化补丁 + 两个数据库）。

### 发布新版本

```powershell
# 1. bump 版本号（会自动更新 VERSION 与 CHANGELOG.md）
python scripts/bump_version.py patch   # 1.0.0 -> 1.0.1

# 2. 填写 CHANGELOG.md 新版本条目

# 3. 提交并打 tag
git add .
git commit -m "release: v1.0.1"
git tag v1.0.1
git push origin main
git push origin v1.0.1   # 推送 tag 会自动触发 GitHub Actions 构建 Release
```

---

## 📝 技术细节

### 字体回退机制
原版游戏使用 PNG 位图字体（ImageFont），无法渲染中文。汉化补丁通过
`fonts.resolveFontForCJK()` 在 zh_CN 语言下将 ImageFont 安全回退到
方舟像素 TTF 字体，从物理层面消除方块乱码。

### CJK 排版优化
- `wrapTextIntoLinesCJK` 专门处理中文换行（按 UTF-8 字符宽度计算）
- `printCentreVertical` 使用 `measureFont:getHeight()` 而非 ImageFont 高度
- 对话气泡 `BORDER_SIZE` 在 zh_CN 下从 4px 增至 7px

### 性能优化
- `isZhCN()` memoization + `locale.onChange` 钩子失效缓存
- 对话气泡换行结果缓存（缓存键含 scale/textSection/uiWidth）
- 避免每帧调用 `wrapTextIntoLinesCJK`

---

## 🐛 问题反馈

遇到 Bug 或有改进建议，请到 [Issues 页面](../../issues) 提交，
并附上：

1. 游戏版本号（主菜单 → 关于）
2. 汉化补丁版本号（见 `VERSION` 文件）
3. 复现步骤与截图
4. `logs/` 目录下的最新日志文件（如有）

---

## ⚖️ 声明

本项目为玩家自制非官方汉化补丁，与游戏原开发者无关。
所有游戏版权归原开发者所有，请支持正版游戏。
数据库中的球员姓名为公开信息，能力值为基于现实表现的合理估算。
