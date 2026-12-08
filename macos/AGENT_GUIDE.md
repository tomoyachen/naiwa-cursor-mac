# 给 AI 助手的操作手册：在 macOS 上安装 / 卸载奶蛙光标

本文写给能在用户 Mac 上执行终端命令的 AI 助手（Claude、豆包、WorkBuddy 等），也适合人照着做。按顺序执行，每一步都有可检查的结果。

## 前提

- macOS 11 或更高，Apple 芯片和 Intel 都支持。
- 不需要管理员密码，不需要安装 Mousecape 或 Xcode。只影响当前登录用户。
- 需要本仓库的 `macos/` 目录完整存在（`naiwa-cursor`、`Naiwa.cape`、`install.command`、`restore.command`）。

## 1. 获取仓库

已有仓库就跳过。否则任选一种：

```bash
git clone https://github.com/65636/naiwa-cursor.git ~/naiwa-cursor
```

或让用户在 GitHub 页面下载 ZIP 并解压，记下解压后的路径。下面用 `$REPO` 表示仓库根目录。

## 2. 安装（应用光标）

```bash
bash "$REPO/macos/install.command"
```

成功时最后一行输出：`✅ 奶蛙光标已应用，登录后会自动生效。`

安装做了这些事，排错时可以逐项检查：

| 位置 | 内容 |
| --- | --- |
| `~/Library/Application Support/NaiwaCursor/` | `naiwa-cursor` 程序和 `Naiwa.cape` 的副本（之后移动或删除仓库都不影响） |
| `~/Library/LaunchAgents/com.naiwa.cursor.plist` | 登录项：登录时自动应用，睡眠唤醒、换显示器、切换用户后自动重新应用 |

## 3. 验证

```bash
"$HOME/Library/Application Support/NaiwaCursor/naiwa-cursor" status   # 应输出 applied
launchctl print "gui/$(id -u)/com.naiwa.cursor" | grep -m1 "state ="   # 应为 state = running
```

AI 助手一般截不到带光标的屏幕，最后请用户亲眼确认：箭头、文字上的 I 形、链接上的手、窗口边缘的调整箭头都变成了奶蛙。

## 4. 卸载（恢复系统光标）

```bash
bash "$REPO/macos/restore.command"
```

成功时输出：`✅ 已恢复系统默认光标。` 会同时移除登录项和 `~/Library/Application Support/NaiwaCursor/`。

验证：`~/Library/LaunchAgents/com.naiwa.cursor.plist` 不存在，并请用户确认光标恢复原样。

仓库已经删了也能卸载：

```bash
launchctl bootout "gui/$(id -u)/com.naiwa.cursor"
"$HOME/Library/Application Support/NaiwaCursor/naiwa-cursor" reset
rm -rf "$HOME/Library/Application Support/NaiwaCursor" "$HOME/Library/LaunchAgents/com.naiwa.cursor.plist"
```

如果连 `naiwa-cursor` 也没了，注销再登录即可恢复系统光标。

## 排错

| 现象 | 处理 |
| --- | --- |
| 双击 `.command` 提示「无法验证开发者」或「已损坏」 | 让用户右键文件 → 打开 → 打开；或到「系统设置 → 隐私与安全性」底部点「仍要打开」。AI 助手可改用上面的 `bash ...` 命令运行，效果相同 |
| 输出 `❌ 应用失败` | 查看 `~/Library/Application Support/NaiwaCursor/naiwa-cursor.log`；再手动运行 `naiwa-cursor apply <Naiwa.cape 路径>` 看报错 |
| 部分光标没变 | 先确认是最新版仓库（macOS 26 起箭头和 I 形要写 `ArrowS` / `IBeamS`，旧版主题没有）。有些应用（游戏、设计软件、远程桌面）自己画光标，不受影响，属正常 |
| 彩色等待转圈（沙滩球）没变 | 系统单独绘制，换不掉，属正常 |
| 重启后没生效 | 检查登录项是否存在、是否在运行（见第 3 步），不在就重新运行安装 |
| 已经装了 Mousecape | 两者会互相覆盖。只保留一个：要么在 Mousecape 里 Reset，要么运行本仓库的 `restore.command` |

## 原理（给想改代码的人）

- `macos/src/naiwa-cursor.m`：调用 WindowServer 的私有接口 `CGSRegisterCursorWithImages` 注册光标，和 Mousecape 一样。首次应用前把系统原版光标复制一份（名字前缀 `com.naiwa.cursor.backup.`），恢复时复制回去，再用 `CoreCursorUnregisterAll` 还原其余光标。
- `macos/build_tool.sh`：重新编译通用二进制 `macos/naiwa-cursor`（需要 Xcode 命令行工具）。
- `macos/build_cape.py`：从 `cursor_assets/masters/` 生成 `Naiwa.cape`（需要 Pillow）。
- 私有接口没有官方保证，macOS 大版本升级后可能需要更新。
