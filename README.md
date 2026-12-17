# 奶蛙光标 macOS 版

把 macOS 的鼠标指针换成奶蛙。双击安装，支持 ×1 / ×2 / ×3 三种大小，随时一键恢复系统光标。

![奶蛙光标总览](docs/overview.png)

本项目由 [65636/naiwa-cursor](https://github.com/65636/naiwa-cursor)（奶蛙 Windows 光标）移植而来。奶蛙形象和原版母版归原作者所有；Mac 专用的光标（握拳的手、放大缩小等）是按原版风格补画的。

## 安装

1. 到 [Releases](https://github.com/tomoyachen/naiwa-cursor-mac/releases/latest) 下载 `NaiwaCursor-mac.zip`，解压得到「奶蛙光标」。
2. 双击「奶蛙光标」，选择大小，点「应用奶蛙光标」。之后每次登录都会自动生效。

第一次打开会提示「Apple 无法验证"奶蛙光标"」（应用没有付费的 Apple 开发者签名）：先点「完成」，再到「系统设置 → 隐私与安全性」页面底部点「仍要打开」。只需要放行一次。

## 调整大小或恢复系统光标

用 Spotlight（⌘ 空格）搜「奶蛙光标」打开（安装时已放进你的「应用程序」文件夹）：

- 换大小：选 ×1 / ×2 / ×3，点「应用」。
- 恢复：点「恢复系统光标」。会还原系统光标和原来的指针大小，并删除所有安装的文件。如果提示个别光标（如「程序无响应」「拷贝」）被系统锁定，注销并重新登录一次即可。

## 让 AI 助手安装

把下面这句话发给能操作你电脑的 AI 助手（Claude、豆包、WorkBuddy 等）：

```text
请按 https://raw.githubusercontent.com/tomoyachen/naiwa-cursor-mac/main/docs/AGENT_GUIDE.md 的步骤，在我的 Mac 上安装奶蛙光标。
```

安装、验证、卸载和排错的完整步骤见 [`docs/AGENT_GUIDE.md`](docs/AGENT_GUIDE.md)。

## 说明

- 只影响当前用户，不需要管理员密码，不需要安装其他软件。
- 一个安装包同时支持 Apple 芯片和 Intel（通用二进制），最低 macOS 11；已在 macOS 27 上实测，更早的版本未实测。
- 主题带 1x / 2x / 5x / 10x 四档图像，Retina 屏和放大后都清晰。
- 彩色等待转圈（沙滩球）由系统单独绘制，换不掉；部分应用（如游戏、某些设计软件）自己绘制光标，不受影响。
- 基于 macOS 的私有接口（和 Mousecape 相同），系统大版本升级后可能需要更新本应用。
- 也可以用 [Mousecape](https://github.com/alexzielenski/Mousecape) 导入 `bin/Naiwa.cape`，两者只用一个即可。

## 项目结构

| 路径 | 内容 |
| --- | --- |
| `install.command` / `restore.command` | 克隆仓库后双击安装 / 恢复（效果和应用相同） |
| `bin/naiwa-cursor` | 预编译的通用版命令行工具，也是应用本体 |
| `bin/Naiwa.cape` | 光标主题（Mousecape 格式） |
| `src/naiwa-cursor.m` | 工具源码：应用 / 恢复光标、登录项、大小、对话框 |
| `assets/masters/` | 原版母版（1024 px，来自上游） |
| `assets/masters_mac/` | Mac 专用光标的补画 |
| `scripts/` | 构建脚本：`build_cape.py`（主题）、`build_tool.sh`（编译）、`build_app.sh`（打包应用）、`import_art.py`（导入新图） |
| `docs/` | `AGENT_GUIDE.md`（给 AI 助手）、`ART_PIPELINE.md`（补画 / 新增光标流程）、`PROMPTS.md`（画图 AI 提示词） |

## 开发

```bash
pip install Pillow
python3 scripts/build_cape.py              # 生成 bin/Naiwa.cape
python3 scripts/build_cape.py --preview    # dist/preview.png：每个光标和它的点击位置
scripts/build_tool.sh                      # 编译 bin/naiwa-cursor（需要 Xcode 命令行工具）
scripts/build_app.sh 1.0.1                 # 打包 dist/奶蛙光标.app 和 dist/NaiwaCursor-mac.zip
```

修改或新增光标图片的流程见 [`docs/ART_PIPELINE.md`](docs/ART_PIPELINE.md)。

### macOS 光标对应表

| macOS 光标 | 使用的图 |
| --- | --- |
| 箭头、上下文箭头 | 正常选择 |
| I 形（文本） | 文本选择 |
| 指向的手（链接） | 链接选择 |
| 张开的手、移动 | 移动 |
| 等待、忙碌 | 忙碌、后台运行 |
| 禁止 | 不可用 |
| 十字准星 | 精确选择 |
| 帮助 | 帮助选择 |
| 左右 / 上下 / 斜向调整（含窗口边缘） | 水平、垂直、斜向调整 |
| 握拳的手、放大、缩小、竖排 I 形、复制拖拽、替身拖拽、上下文菜单、单元格、方块调整、截图相机、程序坞「噗」 | Mac 专用补画（`assets/masters_mac/`） |

保持系统原样的：计数光标、隐藏光标。
