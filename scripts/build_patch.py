#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Bang Average Football CN Patch - 构建脚本
将 src/ 汉化覆盖文件与 database_mods/ 数据库打包为发布 ZIP。

输出三个独立发布包：
  1. BangAverageFootball_CN_Patch_v{ver}.zip   - 汉化补丁覆盖包
  2. Database_Mod_2122_EPL.zip                  - 21-22 英超数据库
  3. Database_Mod_1314_LaLiga.zip               - 13-14 西甲数据库

用法:
  python scripts/build_patch.py [--version 1.0.0] [--out dist]

在 GitHub Actions release.yml 中由 -v 参数传入版本号（来自 git tag）。
"""
import argparse
import os
import sys
import zipfile
import io

# 仓库根目录：scripts/build_patch.py 的上两级
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC_DIR = os.path.join(ROOT, "src")
DB_MODS_DIR = os.path.join(ROOT, "database_mods")

VERSION_FILE = os.path.join(ROOT, "VERSION")


def read_version():
    """读取仓库版本号（VERSION 文件，纯文本首行）。"""
    if os.path.isfile(VERSION_FILE):
        with open(VERSION_FILE, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line:
                    return line
    return "0.0.0"


def zip_directory(src_root, zip_buf, prefix=""):
    """将 src_root 下所有文件加入 zip_buf，archive 路径相对于 src_root。
    prefix: zip 内顶层目录前缀（如 'game_src/' 用于让玩家直接覆盖游戏目录）。
    """
    if not os.path.isdir(src_root):
        return 0
    count = 0
    for dirpath, dirnames, filenames in os.walk(src_root):
        dirnames.sort()
        for filename in sorted(filenames):
            abs_path = os.path.join(dirpath, filename)
            rel_path = os.path.relpath(abs_path, src_root)
            arcname = (prefix + rel_path).replace(os.sep, "/")
            zip_buf.write(abs_path, arcname)
            count += 1
    return count


def build_cn_patch(out_dir, version):
    """构建汉化补丁 ZIP。
    玩家解压到游戏根目录后，src/ 下的文件需要被复制到 game_src/ 对应位置。
    为方便玩家，ZIP 内同时附带 install 说明和 src/ 原样目录。
    """
    out_path = os.path.join(out_dir, f"BangAverageFootball_CN_Patch_v{version}.zip")
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        # 1. src/ 目录原样打包（玩家脚本会从这里复制到 game_src/）
        n = zip_directory(SRC_DIR, zf, prefix="src/")
        # 2. 附带安装脚本（若存在）
        bat_path = os.path.join(ROOT, "安装汉化补丁.bat")
        if os.path.isfile(bat_path):
            zf.write(bat_path, "安装汉化补丁.bat")
        # 3. 附带版本说明
        readme_path = os.path.join(ROOT, "README.md")
        if os.path.isfile(readme_path):
            zf.write(readme_path, "README.md")
    size = os.path.getsize(out_path)
    print(f"[CN Patch] {out_path}  ({n} files, {size:,} bytes)")
    return out_path


def build_database_zip(db_name, out_dir):
    """构建单个数据库 ZIP。
    ZIP 内顶层即 database.json，玩家解压后会放到
    <saveDir>/custom/databases/<db_name>/database.json。
    """
    src_db_dir = os.path.join(DB_MODS_DIR, db_name)
    if not os.path.isdir(src_db_dir):
        print(f"[WARN] database_mods/{db_name} not found, skipping")
        return None
    out_path = os.path.join(out_dir, f"Database_Mod_{db_name}.zip")
    with zipfile.ZipFile(out_path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for dirpath, dirnames, filenames in os.walk(src_db_dir):
            dirnames.sort()
            for filename in sorted(filenames):
                abs_path = os.path.join(dirpath, filename)
                rel_path = os.path.relpath(abs_path, src_db_dir)
                # zip 内保留 database.json 在根目录
                arcname = rel_path.replace(os.sep, "/")
                zf.write(abs_path, arcname)
    size = os.path.getsize(out_path)
    print(f"[Database ] {out_path}  ({size:,} bytes)")
    return out_path


def main():
    parser = argparse.ArgumentParser(description="Build CN patch release zips")
    parser.add_argument("--version", "-v", default=None,
                        help="Release version (default: read from VERSION file)")
    parser.add_argument("--out", "-o", default=None,
                        help="Output directory (default: dist/)")
    args = parser.parse_args()

    version = args.version or read_version()
    out_dir = args.out or os.path.join(ROOT, "dist")
    os.makedirs(out_dir, exist_ok=True)

    print(f"== Building release v{version} -> {out_dir} ==")
    build_cn_patch(out_dir, version)
    build_database_zip("2122_epl", out_dir)
    build_database_zip("1314_laliga", out_dir)
    print(f"== Done. Output in: {out_dir} ==")


if __name__ == "__main__":
    main()
