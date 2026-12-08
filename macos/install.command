#!/bin/bash
# 双击安装奶蛙光标（macOS）。只影响当前用户，不需要管理员密码。
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
DEST="$HOME/Library/Application Support/NaiwaCursor"
LABEL="com.naiwa.cursor"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"

mkdir -p "$DEST" "$HOME/Library/LaunchAgents"
cp "$SRC/naiwa-cursor" "$SRC/Naiwa.cape" "$DEST/"
xattr -c "$DEST"/* >/dev/null 2>&1 || true   # 去掉下载带来的隔离标记，登录项才能直接运行
chmod +x "$DEST/naiwa-cursor"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$DEST/naiwa-cursor</string>
    <string>listen</string>
    <string>$DEST/Naiwa.cape</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><dict><key>SuccessfulExit</key><false/></dict>
  <key>ProcessType</key><string>Interactive</string>
  <key>StandardErrorPath</key><string>$DEST/naiwa-cursor.log</string>
</dict>
</plist>
PLIST

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
launchctl bootstrap "gui/$(id -u)" "$PLIST"

sleep 1
if [ "$("$DEST/naiwa-cursor" status)" = "applied" ]; then
  echo "✅ 奶蛙光标已应用，登录后会自动生效。卸载请双击 restore.command。"
else
  echo "❌ 应用失败，日志：$DEST/naiwa-cursor.log"
  exit 1
fi
