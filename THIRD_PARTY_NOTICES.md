# 第三方资源与致谢

本文件列出 **age-of-sail-hd2d** 开源仓库及官方 Release 资产包中包含的全部第三方资源，以及仅在本地开发与内容构建时使用的工具。

- 许可全文：[`THIRD_PARTY_LICENSES.txt`](THIRD_PARTY_LICENSES.txt)，由 `tools/export/build_notices.py` 从下表许可原文逐字拼接生成，`--check` 核对是否最新。
- Godot 引擎及其内置组件的许可：由所用引擎在运行时给出，游戏内“帮助 → 许可证”页直接显示；导出时由 `tools/export/dump_engine_licenses.gd` 写成 `GODOT_LICENSES.txt`。
- 发布包：`tools/export_game.py` 完整导出后，把 `THIRD_PARTY_NOTICES.md`、`THIRD_PARTY_LICENSES.txt`、`GODOT_LICENSES.txt` 放到导出产物旁的 `licenses/` 目录。

## 一、随项目及 Release 资产包分发

| 资源 | 版本 | 许可 | 用途 | 许可原文 |
|---|---|---|---|---|
| Godot Engine 及其内置第三方组件 | 4.7.2.stable.official | MIT（Expat）；内置组件各自许可 | 引擎、导出模板 | 运行时 `Engine.get_license_text()`、`get_copyright_info()`、`get_license_info()` |
| Fusion Pixel Font 12px 等宽（zh_hans、zh_tw） | 2026.10.16 | SIL OFL 1.1 | 像素字体回退与兼容显示 | `content/fonts/fusion_pixel/ofl.txt` |
| ├ Ark Pixel Font | 随上 | SIL OFL 1.1 | Fusion Pixel 的来源字库 | `content/fonts/fusion_pixel/licenses/ark-pixel/ofl.txt` |
| ├ Cubic 11（俐方體11號） | 随上 | 附加自由使用声明 + SIL OFL 1.1 | 同上 | `content/fonts/fusion_pixel/licenses/cubic-11/ofl.txt` |
| └ Galmuri | 随上 | SIL OFL 1.1 | 同上 | `content/fonts/fusion_pixel/licenses/galmuri/license.txt` |
| 思源黑体 Source Han Sans SC/TC（Medium、Bold 子集，改名 NK2 Han Sans） | 2.005R | SIL OFL 1.1（保留字体名 “Source”） | HD-2D 界面中文显示 | `content/fonts/hd_sans/ofl.txt` |
| 思源宋体 Source Han Serif SC/TC（Medium、Bold 子集，改名 NK2 Han Serif） | 2.003R | SIL OFL 1.1（保留字体名 “Source”） | 羊皮纸类卡片中文显示 | `content/fonts/hd_serif/ofl.txt` |
| MuseScore_General SoundFont（sf3） | 0.2 | MIT | 11 首纯原创交响配乐（`content/music/remaster/orig_*.ogg`）的渲染音色；亦用于玩家本地可选交响重编 | `content/music/remaster/licenses/musescore_general_license.md` |
| Natural Earth 1:10m 河流与湖泊中心线及欧洲补充河流 | 5.0.0 | 公有领域 | 海上区块（`content/art/hd2d/sea/chunks/`，72 块）烘焙时的真实河道走向 | 公有领域（无需许可文本） |
| Freesound CC0 环境声与音效采样 | — | CC0 1.0 Public Domain | 现代片头视频（`content/art/shared/title/opening.ogv`）内嵌环境声与拟音分轨（不含原版旋律） | CC0 1.0（公有领域奉献） |

思源黑体（© 2014-2025 Adobe）与思源宋体（© 2017-2022 Adobe）均按 OFL 第 3 条做游戏用字子集并移除保留字体名 “Source”，分别改名为 “NK2 Han Sans SC/TC” 与 “NK2 Han Serif SC/TC”，版权与许可记录原样保留。

### 交响音乐音色库致谢（MuseScore_General）

本项目纯原创交响配乐使用 MIT 授权的 `MuseScore_General` 音色库渲染。按其授权条款要求，衍生作品原样保留以下致谢与版权声明：

- FluidR3 (original version) by Frank Wen, Copyright (c) 2000-02
- Mono conversion (FluidR3Mono) by Michael Cowgill, Copyright (c) 2014-17
- Adaptation for MuseScore_General.sf2 by S. Christian Collins, Copyright (c) 2018-19
- Temple Blocks instrument provided by Ethan Winer, Copyright (c) 2002
- Drumline Cymbals provided by Michael Schorsch, Copyright (c) 2016

完整正文见 [`content/music/remaster/licenses/musescore_general_license.md`](content/music/remaster/licenses/musescore_general_license.md)。

## 二、不含任何原版游戏文件与原版派生音频（BYOG 原则）

本开源仓库及 GitHub Releases **绝不包含**以下任何受版权限制的材料：

- 原版 DOS 游戏程序、数据文件与剧本原文；
- 任何商业 CD 原声母带；
- 原版旋律派生交响改编曲（`track_00.ogg` ～ `track_21.ogg`、`story_joao_opening.ogg`、`opening_music.ogg`）；
- 原版 FM 音色派生效果音（`sfx_0.ogg` ～ `sfx_7.ogg`）。

上述数据与音频均由玩家在拥有合法正版 DOS 原件的前提下，通过本仓库开源脚本 `tools/build_content.py` 及 `tools/content/remaster/pipeline.py` 在**玩家本机**离线生成到 `data/` 目录。

## 三、项目自有代码与素材授权

- **源码、脚本与工程配置**（`core/`、`game/`、`tools/`、`tests/`）：采用 **GNU GPL v3.0** 授权，见根目录 [`LICENSE`](LICENSE)。
- **自制美术、现代文本与 11 首纯原创交响配乐**（`content/art/`、`content/text/`、`content/story/`、`content/music/remaster/orig_*.ogg`、`game/audio/ui_sfx/`）：采用 **CC BY-SA 4.0** 授权，见根目录 [`ASSET_LICENSE`](ASSET_LICENSE)。

## 四、仅用于本地开发与构建（不随游戏分发）

| 工具 | 许可 | 用途 |
|---|---|---|
| GUT（Godot Unit Test） | MIT | 单元测试框架（`addons/gut/`），导出时排除 |
| FluidSynth | LGPL-2.1-or-later | 玩家本地可选交响音乐离线渲染 |
| pedalboard | GPL-3.0 | 玩家本地可选交响音乐混音 |
| Nuked OPL3 | LGPL-2.1-or-later | 玩家本地原版 FM 音乐/效果音离线合成 |
| ffmpeg / libogg / libvorbis | LGPL / BSD-3-Clause | 玩家本地离线编码 Ogg Vorbis |
| fontTools | MIT | 思源字体子集化构建工具 |
| ETOPO 2022（NOAA） & Natural Earth 1:10m 海岸线 | CC0-1.0 / 公有领域 | 世界地形配准参考数据（原件不入库） |
