# 背景音乐目录（纯原创配乐 + 本地交响合成说明）

本目录在开源仓库中**仅保留 11 首纯原创地域/航海/港口交响配乐**（`orig_*.ogg`，依据项目根目录 `ASSET_LICENSE` 以 **CC BY-SA 4.0** 授权），不包含任何原版游戏衍生曲目或商业原声母带。

## 本地由原版文件生成 22+1 首原版交响曲

若您拥有合法取得的正版 DOS 中文版《大航海时代Ⅱ》文件（含 `D2.MML`），可通过本仓库开源构建脚本 `tools/build_content.py`（配合系统安装的 FluidSynth 与 MIT 授权的 `MuseScore_General.sf3` 音色库）在**您自己的电脑本地**完成离线编曲、混音与循环裁剪，输出到 `data/music/remaster/`：

- 22 首原版曲目交响改编版（`track_00.ogg` ～ `track_21.ogg`）
- 剧情专用配乐（`story_joao_opening.ogg`）
- 片头视频配乐分轨（`opening_music.ogg`，由 `track_17.ogg` 切出前 60.36 秒与淡出尾音）

运行时只读取 `data/music/remaster/`。本目录放置 `.gdignore`，避免 Godot 重复导入。

## 纯原创曲目与轮换机制

`pool.json` 定义各场景的原创配乐候选池，键优先级从高到低为 `port:<港口ID>` > `region:<交易区ID>` > `request:<原版请求号>`：

- 当本地已从原版 `D2.MML` 生成 22 首原版交响曲时，同一场景将在原版曲与对应纯原创曲之间等概率轮换；
- 若未生成原版交响曲，运行时将自动回退播放当前场景可用的纯原创曲。

| 文件 | 稳定 ID | 场景 | 适用范围（`pool.json`） | 循环 |
|---|---|---|---|---|
| `orig_city_africa.ogg` | `ORIG:city_africa` | 港口 | 西非（region:5）、东非（region:8） | 43.6 s 起，一圈 87.3 s |
| `orig_city_americas.ogg` | `ORIG:city_americas` | 港口 | 加勒比（region:6）、南美（region:7） | 40.0 s 起，一圈 80.0 s |
| `orig_city_china.ogg` | `ORIG:city_china` | 港口 | 东亚中国港（region:12） | 68.6 s 起，一圈 137.1 s |
| `orig_city_india.ogg` | `ORIG:city_india` | 港口 | 印度（region:10） | 40.0 s 起，一圈 80.0 s |
| `orig_city_japan.ogg` | `ORIG:city_japan` | 港口 | 堺（port:98）、长崎（port:99） | 53.3 s 起，一圈 106.7 s |
| `orig_city_mideast.ogg` | `ORIG:city_mideast` | 港口 | 北非（region:3）、奥斯曼（region:4）、阿拉伯（region:9） | 38.4 s 起，一圈 76.8 s |
| `orig_city_seasia.ogg` | `ORIG:city_seasia` | 港口 | 东南亚（region:11） | 48.0 s 起，一圈 96.0 s |
| `orig_port_market.ogg` | `ORIG:port_market` | 港口 | 欧洲港口（request:10） | 55.4 s 起，一圈 110.8 s |
| `orig_port_outpost.ogg` | `ORIG:port_outpost` | 港口 | 补给港（request:15） | 43.6 s 起，一圈 87.3 s |
| `orig_sea_farwater.ogg` | `ORIG:sea_farwater` | 航海 | 航海（request:4–9） | 51.4 s 起，一圈 102.9 s |
| `orig_sea_tailwind.ogg` | `ORIG:sea_tailwind` | 航海 | 航海（request:4–9） | 83.5 s 起，一圈 167.0 s |

## 音色库授权致谢

本目录纯原创曲目使用 MIT 授权的 `MuseScore_General v0.2` 音色库渲染。按其授权要求，衍生作品保留以下版权与致谢声明（全文见 [`licenses/musescore_general_license.md`](licenses/musescore_general_license.md)）：

- FluidR3 (original version) by Frank Wen, Copyright (c) 2000-02
- Mono conversion (FluidR3Mono) by Michael Cowgill, Copyright (c) 2014-17
- Adaptation for MuseScore_General.sf2 by S. Christian Collins, Copyright (c) 2018-19
- Temple Blocks instrument provided by Ethan Winer, Copyright (c) 2002
- Drumline Cymbals provided by Michael Schorsch, Copyright (c) 2016
