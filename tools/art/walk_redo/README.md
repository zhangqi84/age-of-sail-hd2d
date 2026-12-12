# 行走重做帧（walk_redo）

行走专项（用户 2026-11-10 说“人物精灵走动的效果太差”，看过 v8 对比录像后说“可以，推广”）的素材工具。
画法参照《歧路旅人》的地图人物：上半身固定，只换腿，6 帧（两个 3 帧半步），触地帧整身低 1 像素；
固定帧率播放（走每秒 6.67 帧、跑每秒 10 帧），换朝向或走跑切换时从第 0 帧重播。

## 帧约定

| 动作 | 每方向帧数 | 过渡帧（并腿） | 触地帧 | 帧率 |
|---|---|---|---|---|
| idle | 1 | — | — | — |
| walk | 6 | 0、3 | 1、4 | 20/3 |
| run | 6 | 0、3 | 2、5（1、4 是迈腿中途，停步时同样先落过渡帧） | 10 |

画布、锚点与原帧相同（66×66，鞋底第 57 行）。右向用右向自己的待机帧（不是左向镜像），保住右向的脸。

## 文件

- `pixels.py`：字符图与像素互转、摆臂错位、读帧。
- `side_legs.py`：侧面腿部姿态印章（逐像素手绘，若昂的腿）与侧面帧拼装。
- `front_back_legs.py`：正面、背面帧（从待机腿抽行做透视缩短，触地帧整身下沉 1 像素）。
- `build_frames.py`：从待机帧生成全部帧，可出预览图。
- `install.py`：把帧装进 `content/art/hd2d/characters/<slug>/`，改写该角色 `manifest.json`。

## 用法（仓库根目录）

```bash
python3 tools/pack/art_frames.py unpack
python3 -m tools.art.walk_redo.build_frames --idle-dir content/art/hd2d/characters/joao/idle --out local/walk-redo/joao --sheet local/walk-redo/joao_sheet.png
python3 tools/art/walk_redo/install.py --slug joao --src local/walk-redo/joao
python3 tools/pack/art_frames.py pack
python3 tools/hd2d/build_art_index.py && python3 tools/hd2d/build_desc_index.py && python3 tools/art/art_manifest.py
```

美术另画好的帧（目录结构相同）可以跳过 `build_frames`，直接 `install.py --src <目录>`。
三件套里 `art_manifest.py` 要最后跑（它记录 `index.json` 的 SHA）。

## manifest 与运行时

`install.py` 在 `states.walk`、`states.run` 的 `timing_by_direction` 里写 `fps`、`contact_frames`、
`transition_frames`、`distance_per_cycle_px`，在顶层写 `gait`：

- `facing_side_bias`（0.35）：归一化速度“前后 > 左右 + 偏置”才用正面、背面帧，否则用左右帧（斜走用侧面帧）。
- `run_min_speed_mps`（3.0）：主角速度不低于它时播 run（城市里主角 3.33 米/秒，即满速播跑）。
- `settle_transition_s`（0.08）：停在触地帧时，在后面过渡帧停留的秒数。

`build_art_index.py` 把这些字段带进 `index.json` 的条目。`Hd2dCharacter` 见到条目带 `fps` 与
`transition_frames` 就按新规则播，否则（没重做的主角、路人）按原来的距离驱动规则（行走专项 B1 方案丙）。

## 其余五位主角（heroes/）

`heroes/` 是奥托、恩斯特、阿里、皮耶特罗、卡塔丽娜的生成脚本（用户 2026-11-11 看过同屏录像后同意转正式）。
每人的腿形、颜色、外套下摆、摆臂不同，各一个模块；共用部分在 `_lib.py`（侧面拼腿、远腿压暗）与
`_fb.py`（正背面印章画法、对侧摆臂、idle 换支撑姿态印章）。

| 角色 | 模块 | 要点 |
|---|---|---|
| 奥托 | `otto.py` | 长外套：侧面下摆摆动、触地帧下摆收起；正背面摆臂补袖口和手、下摆渐变错位；正背面 idle 补袖口和手 |
| 恩斯特 | `ernst.py` | 长外套：侧面下摆与近侧手臂摆动；正背面抽行、手臂交替伸缩、下摆渐变摆动 |
| 阿里 | `ali.py` | 灯笼裤：侧面手绘腿形；正背面印章；背面 3/4 背身，支撑腿用褶线站姿印章 I |
| 皮耶特罗 | `pietro.py` | 侧面若昂腿形重配色、手臂前后摆；正背面印章；背面同阿里，远脚着地行第 55 行 |
| 卡塔丽娜 | `catalina.py` | 侧面若昂腿形重配色、剑鞘尖跟身体；正背面印章；正背面 idle 补袖口和手 |

输入是各人的原待机帧，缺省从 git 历史里重做之前的 `.nkp` 读取（`__main__.ORIGINAL_REV`），
所以素材装进仓库以后仍能逐像素重新生成：

```bash
python3 tools/pack/art_frames.py unpack
python3 -m tools.art.walk_redo.heroes --slug all --out local/walk-redo
for s in otto ernst ali pietro catalina; do python3 tools/art/walk_redo/install.py --slug $s --src local/walk-redo/$s; done
python3 tools/pack/art_frames.py pack
python3 tools/hd2d/build_art_index.py && python3 tools/hd2d/build_desc_index.py && python3 tools/art/art_manifest.py
```

`--no-folds` 让阿里、皮耶特罗背面只在 idle 与 walk 第 0、3 帧用褶线印章（行走专项试验成品 v6，核对用）；
缺省所有支撑腿（姿态 S）都用褶线印章，起步、停步时褶纹不再整片消失。

## 换角色

其他主角的腿形、颜色、佩剑位置不同：在 `side_legs.STAMPS`、`front_back_legs.CONFIG`、`build_frames.SWORD_X`、
`ARM_BOX` 按该角色调整（或另画帧直接 `install.py`），出预览图核对后再装。
