# 出图流水线：Mac 专用光标的修改与新增

原版的 13 张母版（`assets/masters/`，来自上游 Windows 版）覆盖不了 macOS 的全部光标。Mac 专用的光标单独画，放在 `assets/masters_mac/`，由 `scripts/build_cape.py` 的 `MAC_ART` 表接入。某张图不存在时，会自动退回用原版母版凑出的替代图（叠角标、旋转、借用）。

| 文件 | 作用 |
| --- | --- |
| `docs/PROMPTS.md` | 给画图 AI 的整份提示词，按编号列出每张图 |
| `assets/masters/*.png` | 原版母版，生成时作为参考图上传（不要修改） |
| `assets/masters_mac/<name>.png` | Mac 专用图，1024 px 透明 PNG |
| `scripts/import_art.py` | 把 AI 生成的图规整成上面的格式 |
| `scripts/build_cape.py` | `MAC_ART` 表：图名 → 热点 → 对应的 macOS 光标标识；生成 `bin/Naiwa.cape`、预览图和 README 总览图 |

## 重画或补画（已有条目）

1. **生成**：打开 Gemini 或 ChatGPT 网页版，上传 `docs/PROMPTS.md` 和 `assets/masters/` 里的 5 张参考图（busy、move、normal_select、precision_select、text_select），它会一张一张地画。每张满意后回复「继续」。
   - 只重画其中几张时，告诉它「只画第 N 条」。
   - 要求透明背景。Gemini 和 GPT 网页版都能直出透明 WebP / PNG。
2. **保存**：把下载的图按编号命名（`1.webp`、`2.png`……，编号对应 PROMPTS.md 里的序号），放进同一个文件夹。
3. **导入**：

   ```bash
   python3 scripts/import_art.py --batch <文件夹>        # 按编号批量导入
   python3 scripts/import_art.py <图片> <name>           # 或者单张导入，name 见 MAC_ART
   ```

   会自动补成正方形、去掉 AI 留下的半透明噪点、缩放到 1024 px、存成 PNG。背景不透明的图会被拒绝，需要先抠图。
4. **检查热点**：

   ```bash
   python3 scripts/build_cape.py --preview
   ```

   打开 `dist/preview.png`，红圈是点击位置，应落在下面的位置：
   - 箭头类（copy、alias、context_menu）：和原版箭头的尖端一致，即 `(18, 18)`。生成时要求「箭头位置不变」，一般无需改。
   - 握拳的手：和张开的手（move）一致，即 `(128, 128)`，这样拖动时一张一合指针不会跳。
   - 其余：道具中心（放大镜镜片、I 形、加号、相机等）。

   偏了就改 `MAC_ART` 里对应的热点。坐标是 256 px 坐标系：左上角 (0, 0)，正中 (128, 128)，即 1024 px 坐标除以 4。
5. **生成并打包**：

   ```bash
   python3 scripts/build_cape.py              # 生成 bin/Naiwa.cape
   python3 scripts/build_cape.py --overview   # 更新 README 里的总览图 docs/overview.png
   scripts/build_app.sh               # 打包 dist/奶蛙光标.app 和 NaiwaCursor-mac.zip
   ```

6. **真机检查**：`bin/naiwa-cursor install`，或打开 `dist/奶蛙光标.app`，在实际场景里看一遍。

## 新增一个光标

1. 在 `scripts/build_cape.py` 的 `MAC_ART` **末尾**加一条：`"图名": ((热点x, 热点y), ["macOS 光标标识", ...])`。标识的写法参见同文件 `MAC_CURSORS` 的注释，或 Mousecape 源码 `MCDefs.m`。
2. 在 `docs/PROMPTS.md` **末尾**加一节，编号接着往下排，格式和已有条目一致（标题必须是 ``## N. `图名.png` ``）。
3. 按上面的「重画或补画」流程生成、导入和检查。

`build_cape.py` 会检查 PROMPTS.md 的顺序是否和 `MAC_ART` 一致，不一致就报错，避免批量导入时把图对错位置。

## 现有条目

| 编号 | 图名 | macOS 光标 | 热点 |
| --- | --- | --- | --- |
| 1 | closed_hand | 握拳的手（拖动画布、地图） | 同张开的手 |
| 2 | zoom_in | 放大 | 镜片中心 |
| 3 | zoom_out | 缩小 | 镜片中心 |
| 4 | vertical_text | 竖排文字的 I 形 | I 形中心 |
| 5 | copy | 复制拖拽（⌥ 拖动） | 箭头尖 |
| 6 | alias | 替身拖拽（⌘⌥ 拖动） | 箭头尖 |
| 7 | context_menu | 上下文菜单（按住 ⌃） | 箭头尖 |
| 8 | cell | 表格单元格 | 加号中心 |
| 9 | resize_square | 方块调整 | 方框中心 |
| 10 | camera | 截图选窗口的相机 | 相机中心 |
| 11 | poof | 拖出程序坞的「噗」 | 烟雾中心 |

不做的：计数光标（很少见）、隐藏光标（必须保持透明）、系统彩色转圈（换不掉）。

## 版权

奶蛙形象来自原作者。用 AI 生成或请人补画之前，确认你有权使用和公开发布这些图片，补画应在原作者授权的范围内。
