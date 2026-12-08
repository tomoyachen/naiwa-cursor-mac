#!/bin/bash
# 双击恢复 macOS 系统默认光标，并移除奶蛙光标的登录项和已安装文件。
set -uo pipefail
DEST="$HOME/Library/Application Support/NaiwaCursor"
LABEL="com.naiwa.cursor"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null
rm -f "$PLIST"
if [ -x "$DEST/naiwa-cursor" ]; then
  "$DEST/naiwa-cursor" reset
else
  "$(cd "$(dirname "$0")" && pwd)/naiwa-cursor" reset
fi
rm -rf "$DEST"
echo "✅ 已恢复系统默认光标。"
