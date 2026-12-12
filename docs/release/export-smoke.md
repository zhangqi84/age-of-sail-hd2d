# 桌面完整导出与冒烟（2026-10-19）

#326 线 4。用户同意下载官方导出模板（经主导转达）。签名与公证没有做。

## 环境

- 导出模板：Godot 4.7.2-stable 官方 `Godot_v4.7.2-stable_export_templates.tpz`。
  - 来源：GitHub 发布页 `godotengine/godot` 4.7.2-stable；
  - 大小：1 281 349 702 字节；
  - SHA512 与同页 `SHA512-SUMS.txt` 一致（`ca4d71c4…84079`）。
- 存放位置：解压在外接盘 `<local-toolchains> 的默认目录 `~/Library/Application Support/Godot/export_templates/4.7.2.stable` 是指向它的符号链接。
- 工程：本地整合 main `33b4d752`、#328 和 #329，没有推送。数据为线 4 完整构建 `line4a`（data_version `m2-d51c1e4c20d4ec104b0be363`），实拷到 `data/`，因为导出越界检查不接受符号链接。
- 命令（发布导出，排除原版图像）：

```bash
python tools/export_game.py --project . --godot godot --preset macOS --output <输出>/macos/NewKoukai2.app --release --check-art
```

```bash
python tools/export_game.py --project . --godot godot --preset "Windows Desktop" --output <输出>/windows/NewKoukai2.exe --release --check-art
```

## macOS

- 产物：`NewKoukai2.app`，514 MB，universal（x86_64 + arm64）。
- `Info.plist`：
  - `CFBundleShortVersionString`、`CFBundleVersion` 均为 `0.5.0`，取自 `project.godot`；
  - `org.newkoukai2.game`，`public.app-category.games`，`NSHighResolutionCapable=true`；
  - `icon.icns` 由占位图标转换。
- 美术载荷检查：`EXPORT_CHECK_OK mode=release entries=1828 art=612 classic_images=0`。
- 数据包内含 `THIRD_PARTY_LICENSES.txt`；产物旁 `licenses/` 有 NOTICES、LICENSES 和 `GODOT_LICENSES.txt` 三个文件。
- 签名：本机不做签名，也不做改签名的副本（用户硬约束）。（2026-12-09 例外：出包脚本对发布目录 `dist/macos` 里我们自己导出的应用做临时签名并严格校验，主导放开、范围只限这一步，见 [build.md](build.md)；不涉及 Godot 编辑器或模板本体。）冒烟用的是未签名的原样导出包：
  - 包里只有官方导出模板自带的签名（`godot.macos.template_release.arm64`，Godot 团队 ID）；
  - 资源变更后封印失效，`codesign --verify` 报 “code has no resources but signature indicates they must be present”；
  - 没有改预设，没有动 Gatekeeper。
  - 更正：本节初稿用过一份 ad-hoc 签名的副本，已删除，以下结果都按原样包重测。
- 冒烟（原样包）：
  - `tools/ci/smoke_export.py`（无头，gl_compatibility）：出现 `NK2_SMOKE_TITLE_READY`，无 ERROR，退出 0。
  - 带窗口、真实渲染器：直接运行包内可执行文件 `Contents/MacOS/NewKoukai2 -- --smoke-title`，日志为 `Metal 4.0 - Forward+ - Apple M4 (Apple9)`，出现 `NK2_SMOKE_TITLE_READY`，退出 0。
  - 只验证了从终端直接运行可执行文件。在 Finder 里双击打开会经过 Gatekeeper，结果取决于签名和公证，等材料到位后再验证。

## Windows

- 产物：`NewKoukai2.exe`（109 MB，PE32+ x86-64 GUI）加 `NewKoukai2.pck`（363 MB）。
- 版本资源中有 `0.5.0`、`NewKoukai2`、`FileVersion`、`ProductName`。
- 美术载荷检查：对同名 `.pck` 结果为 `EXPORT_CHECK_OK mode=release entries=1828 art=612 classic_images=0`。
  - 原 `export_check.py` 把 `.exe` 当 PCK 读，会报“仅支持Godot格式4未加密独立PCK”，导致 `export_game.py --check-art` 对 Windows 导出总是失败。本次改为读取同名 `.pck`。
- `licenses/` 三个文件齐全。
- 冒烟在 Windows 机器上执行（Windows 10.0.26300，RTX 4090）。产物用 scp 拷到 `E:/NewKoukai2-tools/line4-export/`，两端 SHA256 一致。

| 方式 | 结果 |
|---|---|
| 无头，`--rendering-method gl_compatibility -- --smoke-title` | 退出 0，`NK2_SMOKE_TITLE_READY` |
| 带窗口（移到屏幕外 `--position -20000,-20000`）第 1 次 | Vulkan 1.4.351 Forward+，RTX 4090，退出 0，6.1 秒 |
| 第 2 次 | 同上，4.0 秒 |
| 第 3 次 | 同上，4.1 秒 |

正式工程桌面导出走 Forward+，连续启动没有复现 #45 那种首启崩溃。#45 按用户决定延到移动版阶段。

## 没做

- 签名与公证：等用户提供材料，见 [desktop.md](desktop.md) 第四节。
- Windows 上的帧时间与长时运行：夹具可以直接在 Windows 跑，见 [perf.md](perf.md)，本次没有跑。
- 发布导出会排除原版图像，而城市、海上、海战、单挑视图目前只有 classic 路径（#271 已登记），所以发布包进入港口和海上后画面不完整。本次冒烟只到标题画面。

## 发布包核对（2026-10-21，main `67e8e6e4`）

按 #152 “导出包缺现代美术” 一条复查。数据为本次完整构建 `line4m`（data_version `m2-8fccedf78433b42c661a55fe`，12 步全过）。macOS 发布导出，未签名，没有做签名副本。

**结论：#152 那一条已不成立。**

| 检查 | 结果 |
|---|---|
| `tools/ci/check_lfs_real.py` | 0：字体、美术、交响音乐都是实际文件，来源 SHA 一致 |
| `export_game.py --release --check-art` | `EXPORT_CHECK_OK mode=release entries=3177 art=1879 classic_images=0` |
| 现代美术逐个 SHA | `content/art/export_manifest.json` 登记 1879 个，包内逐个一致，0 个不符 |
| 原版图像目录 | 包内没有 `data/images/`；`data/maps/` 只有 134 个 JSON，没有 PNG |

- 现代美术由导出插件 `ModernArtExport` 按清单原样打包，日志为 `art_files=1879`。
- 原版图像由 `ClassicRawExport` 排除，日志为 `classic_images_excluded=1904`。

**顺带修复：交响音乐在包里重复一份**
- 现象：`content/music/remaster/*.ogg` 被引擎导入，`.godot/imported/*.oggvorbisstr` 共 22 个、约 60 MB 也进了数据包。运行时只读 `data/music/remaster/`，这份是多余的。
- 修法：
  - 给 `content/music/remaster/` 加 `.gdignore`，与 `content/audio/sfx/` 的做法一致；
  - 加守护测试 `test_build_source_audio_is_not_imported_twice`。
- 效果：数据包从 417.1 MB 降到 356.7 MB，条目从 3222 降到 3177。

**修复后复测**
- 美术检查与 LFS 检查同上，均通过。
- `smoke_export.py` 无头冒烟：`NK2_SMOKE_TITLE_READY`。
- 带窗口冒烟：Metal 4.0 Forward+，`NK2_SMOKE_TITLE_READY`，日志里没有音频告警。
- 音乐相关 GUT 用例 25/25 通过。

**追加：审校记录不进导出包（主导复验要求）**
- `content/text/review/` 是文案审校的批次划分和逐条审定记录，共 7943 条，其中 224 条带改写后的正文，属于原版派生文本。
- 运行时不读这个目录：`TextService` 只读 `content/text/` 顶层、`ui/` 和 `story_modern/`；只有构建工具 `tools/text/` 读它。之前它随 `all_resources` 进了导出包，约 3 MB。
- 修法：
  - 四个导出预设的 `exclude_filter` 都加上 `content/text/review/*`；
  - `tools/art/export_check.py` 新增 `check_source_only`：调试包和发布包只要含 `content/text/review/` 就报错；
  - 补对应用例两条。
- 复测：`EXPORT_CHECK_OK mode=release entries=3152 art=1879 classic_images=0`，数据包 353.7 MB；无头冒烟、带窗口冒烟都通过。
- 待查：`content/text/glossary.json`、`glyph_compat.json`、`content/text_supplements/*.json` 也在包里，`game/` 和 `core/` 都没有引用它们，可能同样只供构建使用。本次未动。
