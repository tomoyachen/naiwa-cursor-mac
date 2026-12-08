#!/bin/bash
# 双击安装奶蛙光标（macOS）。只影响当前用户，不需要管理员密码。
cd "$(dirname "$0")" && xattr -c naiwa-cursor Naiwa.cape 2>/dev/null; exec ./naiwa-cursor install
