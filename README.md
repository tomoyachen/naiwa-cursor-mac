# 奶蛙鼠标指针皮肤（Windows / macOS）

奶蛙主题光标套装：Windows 10/11 用的 17 种 `.cur` 指针、设计母版，以及 macOS 用的 Mousecape 主题（`macos/Naiwa.cape`）。

## Windows 使用方法

1. 下载仓库 ZIP 并解压，或克隆仓库，保留完整目录结构。
2. 在项目根目录双击 `install.cmd` 安装。
3. 恢复 Windows 默认指针时，在项目根目录双击 `restore.cmd`。

安装和恢复脚本会从自身所在目录调用所需文件，因此可以移动整个项目文件夹后使用；不要单独移动脚本或 `.cur` 文件。安装只修改当前 Windows 用户的指针设置，无需管理员权限。

## 部署提示

- 创建桌面快捷方式时，快捷方式应直接指向仓库中的 `install.cmd` 或 `restore.cmd`，并将“起始位置”设为项目根目录。
- 不要自行生成或调用其他包装脚本，也不要重命名、复制或移动仓库入口文件。

部分应用会自行绘制指针，可能不受 Windows 主题设置影响。



## macOS 使用方法

1. 到 [Releases](https://github.com/tomoyachen/naiwa-cursor-mac/releases/latest) 下载 `NaiwaCursor-mac.zip`，解压得到「奶蛙光标」应用。
2. 双击「奶蛙光标」，点「应用奶蛙光标」。之后每次登录都会自动生效。
3. 想换回系统光标时，再打开「奶蛙光标」，点「恢复系统光标」，然后就可以把应用删掉。

第一次打开会提示「Apple 无法验证"奶蛙光标"」（应用没有付费的 Apple 开发者签名）：先点「完成」，到「系统设置 → 隐私与安全性」页面底部点「仍要打开」，再点「打开」。只需要放行一次。

已经克隆了仓库的话，也可以直接双击 `macos/install.command` 安装、`macos/restore.command` 恢复。

说明：

- 只影响当前用户，不需要管理员密码，不需要安装其他软件。安装会把所需文件复制到 `~/Library/Application Support/NaiwaCursor/`，之后移动或删除仓库都不影响使用。
- 程序为 Apple 芯片和 Intel 通用版，最低 macOS 11；已在 macOS 27 上实测安装、重新登录自动应用和恢复，更早的版本未实测。
- 主题按 32 pt 制作，带 1x / 2x / 5x / 10x 四档图像，Retina 屏和「辅助功能 → 指针大小」放大后都清晰。
- 彩色等待转圈（沙滩球）由系统单独绘制，换不掉，属于正常现象；部分应用（如游戏、某些设计软件）自己绘制光标，不受影响。
- 也可以用 [Mousecape](https://github.com/alexzielenski/Mousecape) 导入 `macos/Naiwa.cape`，两者只用一个即可。
- 让 AI 助手代为安装、卸载或排错，请让它按 [`macos/AGENT_GUIDE.md`](macos/AGENT_GUIDE.md) 操作。
- 有些 Mac 光标原版没有画（握拳的手、放大缩小等），目前用现有图叠角标或借用代替；补画方法见 [`macos/ART_BRIEF.md`](macos/ART_BRIEF.md)。
- 修改母版或映射后，运行 `python3 macos/build_cape.py`（需要 Pillow）重新生成 `Naiwa.cape`；修改 `macos/src/` 后运行 `macos/build_tool.sh` 重新编译；运行 `macos/build_app.sh` 打包应用和 Release 用的 zip。

### macOS 光标对应表

| macOS 光标 | 使用的奶蛙指针 |
| --- | --- |
| 箭头、上下文箭头 | 正常选择 |
| I 形（文本） | 文本选择 |
| 竖排文本 I 形 | 文本选择（旋转 90°） |
| 指向的手（链接） | 链接选择 |
| 张开的手、握拳的手、移动、方块调整 | 移动 |
| 等待、忙碌 | 忙碌、后台运行 |
| 禁止 | 不可用 |
| 十字准星、单元格 | 精确选择 |
| 帮助 | 帮助选择 |
| 左右 / 上下 / 斜向调整（含窗口边缘） | 水平、垂直、斜向调整 |
| 复制拖拽（⌥ 拖动） | 正常选择 + 绿色 ＋ 角标 |
| 替身拖拽（⌘⌥ 拖动） | 正常选择 + 弯箭头角标 |
| 上下文菜单（按住 ⌃） | 正常选择 + 菜单角标 |
| 放大 / 缩小 | 正常选择 + 放大镜 ＋ / − 角标 |

没有放进主题、保持系统原样的：程序坞「噗」、截图相机、计数光标、隐藏光标。Windows 的手写、位置选择、个人选择、候选选择在 macOS 上没有对应光标。
