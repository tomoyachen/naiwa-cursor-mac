#!/bin/bash
# 双击恢复 macOS 系统默认光标，并移除奶蛙光标的登录项和已安装的文件。
cd "$(dirname "$0")/bin" && exec ./naiwa-cursor uninstall
