# 给 AI 助手的操作手册：在 macOS 上安装 / 卸载奶蛙光标

本文写给能在用户 Mac 上执行终端命令的 AI 助手（Claude、豆包、WorkBuddy 等），也适合人照着做。按顺序执行，每一步都有可检查的结果。

## 前提

- macOS 11 或更高，Apple 芯片和 Intel 都支持。
- 不需要管理员密码，不需要安装 Mousecape 或 Xcode。只影响当前登录用户。

## 1. 获取程序

任选一种，下面用 `$EXE` 表示得到的 `naiwa-cursor` 程序路径。

- **发行版（推荐，普通用户）**：从 <https://github.com/tomoyachen/naiwa-cursor-mac/releases/latest> 下载 `NaiwaCursor-mac.zip`，解压得到 `奶蛙光标.app`。
  `EXE="<解压目录>/奶蛙光标.app/Contents/MacOS/naiwa-cursor"`
- **仓库**：`git clone https://github.com/tomoyachen/naiwa-cursor-mac.git`，
  `EXE="<仓库>/bin/naiwa-cursor"`（同目录下必须有 `Naiwa.cape`）。克隆的仓库不带隔离标记，可直接运行。

浏览器下载的文件带「隔离」标记，Gatekeeper 会直接杀掉进程（终端里表现为退出码 137）。两种处理方式：

- 让用户双击 `奶蛙光标.app`，按提示到「系统设置 → 隐私与安全性」底部点「仍要打开」。这一步是安全确认，必须由用户本人点，AI 助手不要代点。之后应用会弹出对话框，用户点「应用奶蛙光标」即可，跳到第 3 步验证。
- 用户明确同意后，AI 助手去掉隔离标记再用命令行安装：`xattr -d com.apple.quarantine "<解压目录>/奶蛙光标.app"`（用 `xattr -c` 逐个清除也行；这台机器上的 `xattr` 可能不支持 `-r`）。

## 2. 安装（应用光标）

```bash
"$EXE" install              # 标准大小
"$EXE" install --scale 2    # 或者 ×2、×3（用户觉得光标太小时）
```

成功时输出：`✅ 奶蛙光标已应用（大小 ×1），登录后会自动生效。`（双击应用、选大小、点「应用奶蛙光标」效果相同。）

之后改大小：`"$HOME/Library/Application Support/NaiwaCursor/naiwa-cursor" scale 3`（1、2、3），立即生效并在登录后保持。

安装做了这些事，排错时可以逐项检查：

| 位置 | 内容 |
| --- | --- |
| `~/Library/Application Support/NaiwaCursor/` | `naiwa-cursor` 程序、`Naiwa.cape` 副本、`scale`（当前大小）、`scale.orig`（安装前的指针大小，卸载时恢复） |
| `~/Applications/奶蛙光标.app` | 从 `.app` 安装时复制一份，方便用户以后用 Spotlight 找到它（命令行安装不会复制） |
| `~/Library/LaunchAgents/com.naiwa.cursor.plist` | 登录项：登录时自动应用，睡眠唤醒、换显示器、切换用户后自动重新应用 |

## 3. 验证

```bash
"$HOME/Library/Application Support/NaiwaCursor/naiwa-cursor" status   # 应输出 applied
launchctl print "gui/$(id -u)/com.naiwa.cursor" | grep -m1 "state ="   # 应为 state = running
```

AI 助手一般截不到带光标的屏幕，最后请用户亲眼确认：箭头、文字上的 I 形、链接上的手、窗口边缘的调整箭头都变成了奶蛙。

## 4. 卸载（恢复系统光标）

任选一种：

- 用户双击 `奶蛙光标.app`，点「恢复系统光标」。
- 命令行：`"$EXE" uninstall`，或者用已安装的副本：`"$HOME/Library/Application Support/NaiwaCursor/naiwa-cursor" uninstall`

成功时输出：`✅ 已恢复系统默认光标。`（退出码 0）

如果输出 `⚠️ 「…」光标被 macOS 锁定…`（退出码 1）：这些光标系统不允许撤销注册，请用户注销并重新登录，之后就是系统原版。 会恢复原来的指针大小，并移除登录项、`~/Library/Application Support/NaiwaCursor/` 和 `~/Applications/奶蛙光标.app`。

验证：`~/Library/LaunchAgents/com.naiwa.cursor.plist` 不存在，并请用户确认光标恢复原样。

程序都找不到时，手动清理后注销再登录即可：

```bash
launchctl bootout "gui/$(id -u)/com.naiwa.cursor"
rm -rf "$HOME/Library/Application Support/NaiwaCursor" "$HOME/Library/LaunchAgents/com.naiwa.cursor.plist" "$HOME/Applications/奶蛙光标.app"
```

## 排错

| 现象 | 处理 |
| --- | --- |
| 双击提示「Apple 无法验证」或「已损坏」 | 让用户到「系统设置 → 隐私与安全性」底部点「仍要打开」（见第 1 步） |
| 命令行退出码 137、没有任何输出 | 文件带隔离标记被 Gatekeeper 拦截，见第 1 步 |
| 输出 `❌ 应用失败` 或对话框提示失败 | 查看 `~/Library/Application Support/NaiwaCursor/naiwa-cursor.log`；再手动运行 `"$EXE" apply <Naiwa.cape 路径>` 看报错 |
| 部分光标没变 | 先确认是最新版仓库（macOS 26 起箭头和 I 形要写 `ArrowS` / `IBeamS`，旧版主题没有）。有些应用（游戏、设计软件、远程桌面）自己画光标，不受影响，属正常 |
| 彩色等待转圈（沙滩球）没变 | 系统单独绘制，换不掉，属正常 |
| 恢复后「程序无响应」「拷贝」等个别光标还是奶蛙 | macOS 锁定了这些光标、不允许撤销。注销并重新登录即可恢复；新版不会再在没有备份时替换它们 |
| 重启后没生效 | 检查登录项是否存在、是否在运行（见第 3 步），不在就重新运行安装 |
| 已经装了 Mousecape | 两者会互相覆盖。只保留一个：要么在 Mousecape 里 Reset，要么运行 `"$EXE" uninstall` |

## 原理（给想改代码的人）

- `src/naiwa-cursor.m`：调用 WindowServer 的私有接口 `CGSRegisterCursorWithImages` 注册光标，和 Mousecape 一样。首次应用前把系统原版光标复制一份（名字前缀 `com.naiwa.cursor.backup.`），恢复时复制回去，再用 `CoreCursorUnregisterAll` 还原其余光标。`Wait`、`Copy` 等光标 macOS 可能在首次用到时才注册，且注册后无法移除：应用时还没注册、没法备份的不会替换（等下次重新应用再补上），以免恢复时还原不了。
- `scripts/build_tool.sh`：重新编译通用二进制 `bin/naiwa-cursor`（需要 Xcode 命令行工具）。
- `scripts/build_cape.py`：从 `assets/masters/` 和 `assets/masters_mac/` 生成 `bin/Naiwa.cape`（需要 Pillow）。补画光标的流程见 `docs/ART_PIPELINE.md`。
- `scripts/build_app.sh`：打包 `奶蛙光标.app` 和发行用的 `NaiwaCursor-mac.zip`（输出到 `dist/`）。
- 私有接口没有官方保证，macOS 大版本升级后可能需要更新。
