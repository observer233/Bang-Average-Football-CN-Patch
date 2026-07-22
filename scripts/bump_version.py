#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
版本号维护脚本：bump VERSION + 在 CHANGELOG.md 追加新版本条目。

用法:
  python scripts/bump_version.py patch    # 1.0.0 -> 1.0.1
  python scripts/bump_version.py minor    # 1.0.0 -> 1.1.0
  python scripts/bump_version.py major    # 1.0.0 -> 2.0.0
  python scripts/bump_version.py 1.2.3    # 直接指定版本号

执行后会:
  1. 重写 VERSION 文件
  2. 在 CHANGELOG.md 顶部插入新版本空条目（待手动填写更新内容）
"""
import datetime
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VERSION_FILE = os.path.join(ROOT, "VERSION")
CHANGELOG_FILE = os.path.join(ROOT, "CHANGELOG.md")

SEMVER_RE = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")


def read_version():
    if not os.path.isfile(VERSION_FILE):
        return "0.0.0"
    with open(VERSION_FILE, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                return line
    return "0.0.0"


def write_version(ver):
    with open(VERSION_FILE, "w", encoding="utf-8") as f:
        f.write(ver + "\n")


def bump(current, kind):
    m = SEMVER_RE.match(current)
    if not m:
        raise ValueError(f"Invalid current version: {current}")
    major, minor, patch = int(m.group(1)), int(m.group(2)), int(m.group(3))
    if kind == "major":
        major += 1
        minor = 0
        patch = 0
    elif kind == "minor":
        minor += 1
        patch = 0
    elif kind == "patch":
        patch += 1
    else:
        raise ValueError(f"Unknown bump kind: {kind}")
    return f"{major}.{minor}.{patch}"


def update_changelog(new_ver):
    today = datetime.date.today().isoformat()
    new_entry = f"""## v{new_ver} - {today}

### Added
- (待填写新功能)

### Changed
- (待填写改动)

### Fixed
- (待填写修复)

"""
    if not os.path.isfile(CHANGELOG_FILE):
        content = new_entry
    else:
        with open(CHANGELOG_FILE, "r", encoding="utf-8") as f:
            content = f.read()
        # 在首个 '## v' 之前插入；若没有则插到文件头
        idx = content.find("\n## v")
        if idx < 0:
            content = new_entry + content
        else:
            content = content[:idx + 1] + new_entry + content[idx + 1:]
    with open(CHANGELOG_FILE, "w", encoding="utf-8") as f:
        f.write(content)


def main():
    if len(sys.argv) < 2:
        print("Usage: python scripts/bump_version.py [patch|minor|major|<ver>]")
        sys.exit(1)
    arg = sys.argv[1].strip()
    current = read_version()
    if SEMVER_RE.match(arg):
        new_ver = arg
    elif arg in ("patch", "minor", "major"):
        new_ver = bump(current, arg)
    else:
        print(f"ERROR: invalid argument '{arg}' (expected patch/minor/major or x.y.z)",
              file=sys.stderr)
        sys.exit(1)
    if new_ver == current:
        print(f"WARNING: version unchanged ({current})")
    write_version(new_ver)
    update_changelog(new_ver)
    print(f"Bumped version: {current} -> {new_ver}")
    print(f"Updated VERSION and CHANGELOG.md (please fill in the new entry)")


if __name__ == "__main__":
    main()
