@echo off
chcp 65001 >nul 2>&1
setlocal enabledelayedexpansion

REM ============================================================================
REM  Bang Average Football 汉化补丁一键安装器
REM  - 自动检测游戏路径
REM  - 无损备份原版 game.exe
REM  - 交互式菜单：安装汉化 / 数据库 / 还原
REM ============================================================================

title Bang Average Football 汉化补丁安装器

cd /d "%~dp0"

echo.
echo ============================================
echo   Bang Average Football 汉化补丁安装器
echo ============================================
echo.
echo 当前工作目录: %CD%
echo.

REM ---- 检测游戏 exe ----
if not exist "game.exe" (
    if not exist "game_backup.exe" (
        echo [错误] 未找到 game.exe 或 game_backup.exe
        echo 请将本脚本放到游戏根目录（与 game.exe 同级）后重试。
        echo.
        pause
        exit /b 1
    ) else (
        echo [提示] 检测到 game_backup.exe，但未找到 game.exe。
        echo        游戏主程序可能已被汉化补丁覆盖，或尚未安装原版游戏。
    )
) else (
    echo [OK] 已检测到 game.exe
)

echo.

REM ---- 主菜单 ----
:menu
echo ============================================
echo 请选择操作：
echo   [1] 安装简体中文完整汉化补丁
echo   [2] 安装 2021-2022 赛季英超真实数据库
echo   [3] 安装 2013-2014 赛季西甲真实数据库
echo   [4] 还原官方默认语言/数据库
echo   [0] 退出
echo ============================================
set /p choice=请输入选项编号:

if "%choice%"=="1" goto install_cn
if "%choice%"=="2" goto install_epl
if "%choice%"=="3" goto install_laliga
if "%choice%"=="4" goto restore
if "%choice%"=="0" (
    echo 再见！
    exit /b 0
)
echo [错误] 无效选项，请重新输入。
echo.
goto menu

REM ============================================================================
REM  选项 1：安装简体中文汉化补丁
REM ============================================================================
:install_cn
echo.
echo ---- 开始安装简体中文汉化补丁 ----

REM 备份原版 game.exe（仅首次）
if exist "game.exe" (
    if not exist "game_backup.exe" (
        echo [1/3] 首次运行，备份原版 game.exe -^> game_backup.exe
        copy /y "game.exe" "game_backup.exe" >nul
        if errorlevel 1 (
            echo [错误] 备份失败，安装中止。
            pause
            goto menu
        )
        echo       备份完成。
    ) else (
        echo [1/3] 已存在 game_backup.exe，跳过备份。
    )
) else (
    if exist "game_backup.exe" (
        echo [1/3] game.exe 不存在，从 game_backup.exe 恢复原版作为基底。
        copy /y "game_backup.exe" "game.exe" >nul
    ) else (
        echo [错误] 缺少 game.exe 和 game_backup.exe，无法继续。
        pause
        goto menu
    )
)

REM 检查 src 目录
if not exist "src" (
    echo [错误] 未找到 src\ 目录，请确认解压完整（汉化补丁 ZIP 应包含 src\ 文件夹）。
    pause
    goto menu
)

REM 创建 game_src 目录（若不存在）
if not exist "game_src" (
    echo [2/3] 创建 game_src\ 目录...
    mkdir "game_src"
)

REM 将 src/ 下的修改文件覆盖到 game_src/
echo [2/3] 复制汉化修改文件到 game_src\ ...
xcopy "src\*" "game_src\" /e /y /i /q >nul
if errorlevel 1 (
    echo [错误] 复制 src\ 到 game_src\ 失败。
    pause
    goto menu
)
echo       汉化文件已就位。

REM 重新打包 game.exe（需要 Python）
echo [3/3] 重新打包 game.exe ...
where python >nul 2>&1
if errorlevel 1 (
    echo [警告] 未检测到 Python，跳过自动打包。
    echo        请手动运行: python _build_game.py（如有）或使用预打包的 game.exe
    echo.
    echo ===== 汉化文件已部署到 game_src\ =====
    echo        若 game.exe 未自动更新，请手动重新打包。
    pause
    goto menu
)

REM 调用打包脚本（内联 Python，从 game_backup.exe 提取 stub + 压缩 game_src/）
python -c "import os,sys,zipfile,io;root=os.getcwd();src=os.path.join(root,'game_src');bk=os.path.join(root,'game_backup.exe');out=os.path.join(root,'game.exe');buf=io.BytesIO();zf=zipfile.ZipFile(buf,'w',zipfile.ZIP_DEFLATED,compresslevel=9);[zf.write(os.path.join(dp,fn),os.path.relpath(os.path.join(dp,fn),src).replace(os.sep,'/')) for dp,dns,fns in os.walk(src) for fn in sorted(fns) for dns.sort() in [None] or [dns.sort()]] if False else [zf.write(os.path.join(dp,fn),os.path.relpath(os.path.join(dp,fn),src).replace(os.sep,'/')) for dp,dns,fns in os.walk(src) for fn in sorted(fns)];zf.close();data=open(bk,'rb').read();pk=data.find(b'PK\x03\x04');stub=data if pk<0 else data[:pk];open(out,'wb').write(stub+buf.getvalue());print('game.exe rebuilt:',os.path.getsize(out),'bytes')" 2>nul
if errorlevel 1 (
    echo [警告] 内联打包失败，尝试备用方式...
    REM 备用：如果项目根有 _build_game.py
    if exist "_build_game.py" (
        python _build_game.py
    ) else (
        echo [错误] 自动打包失败，且未找到 _build_game.py
        echo        汉化文件已部署到 game_src\，但 game.exe 未更新。
        echo        请手动运行打包脚本。
        pause
        goto menu
    )
)

echo.
echo ============================================
echo   ✓ 简体中文汉化补丁安装完成！
echo ============================================
echo.
echo 启动游戏后请在 主菜单 -^> 设置 -^> 语言 中选择「简体中文」
echo.
pause
goto menu

REM ============================================================================
REM  选项 2：安装 21-22 英超数据库
REM ============================================================================
:install_epl
echo.
echo ---- 安装 2021-2022 赛季英超数据库 ----
if not exist "database_mods\2122_epl\database.json" (
    echo [错误] 未找到 database_mods\2122_epl\database.json
    echo        请确认数据库补丁 ZIP 已正确解压。
    pause
    goto menu
)

REM Love2D 存档目录: %APPDATA%\LOVE\Bang Average Football\custom\databases\
set "SAVE_DIR=%APPDATA%\LOVE\Bang Average Football"
set "DB_DIR=%SAVE_DIR%\custom\databases\database_2122_epl"

echo 数据库将部署到: %DB_DIR%
if not exist "%DB_DIR%" mkdir "%DB_DIR%"
copy /y "database_mods\2122_epl\database.json" "%DB_DIR%\database.json" >nul
if errorlevel 1 (
    echo [错误] 复制数据库文件失败。
    pause
    goto menu
)
echo.
echo ============================================
echo   ✓ 21-22 英超数据库安装完成！
echo ============================================
echo 新建存档时即可在「选择数据库」界面看到该数据库。
echo.
pause
goto menu

REM ============================================================================
REM  选项 3：安装 13-14 西甲数据库
REM ============================================================================
:install_laliga
echo.
echo ---- 安装 2013-2014 赛季西甲数据库 ----
if not exist "database_mods\1314_laliga\database.json" (
    echo [错误] 未找到 database_mods\1314_laliga\database.json
    echo        请确认数据库补丁 ZIP 已正确解压。
    pause
    goto menu
)

set "SAVE_DIR=%APPDATA%\LOVE\Bang Average Football"
set "DB_DIR=%SAVE_DIR%\custom\databases\database_1314_laliga"

echo 数据库将部署到: %DB_DIR%
if not exist "%DB_DIR%" mkdir "%DB_DIR%"
copy /y "database_mods\1314_laliga\database.json" "%DB_DIR%\database.json" >nul
if errorlevel 1 (
    echo [错误] 复制数据库文件失败。
    pause
    goto menu
)
echo.
echo ============================================
echo   ✓ 13-14 西甲数据库安装完成！
echo ============================================
echo 新建存档时即可在「选择数据库」界面看到该数据库。
echo.
pause
goto menu

REM ============================================================================
REM  选项 4：还原官方默认
REM ============================================================================
:restore
echo.
echo ---- 还原官方默认 ----
if not exist "game_backup.exe" (
    echo [错误] 未找到 game_backup.exe，无法还原。
    echo        可能从未运行过汉化安装，或备份已被删除。
    pause
    goto menu
)

echo [1/2] 从 game_backup.exe 恢复 game.exe ...
copy /y "game_backup.exe" "game.exe" >nul
if errorlevel 1 (
    echo [错误] 还原 game.exe 失败。
    pause
    goto menu
)
echo      game.exe 已还原为原版。

echo [2/2] 清理已部署的自定义数据库 ...
set "SAVE_DIR=%APPDATA%\LOVE\Bang Average Football\custom\databases"
if exist "%SAVE_DIR%\database_2122_epl" rmdir /s /q "%SAVE_DIR%\database_2122_epl" 2>nul
if exist "%SAVE_DIR%\database_1314_laliga" rmdir /s /q "%SAVE_DIR%\database_1314_laliga" 2>nul
if exist "game_src" rmdir /s /q "game_src" 2>nul
echo      已清理。

echo.
echo ============================================
echo   ✓ 已还原官方默认！
echo ============================================
echo 游戏已恢复原版状态。
echo.
pause
goto menu
