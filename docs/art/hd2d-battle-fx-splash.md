# HD-2D 海战水花：H3 黑底视频抽帧

主导 2026-10-25 转述用户意见：水花要有真实的水柱结构和水线，用本地 H3 视频重做 3–4 条。烟、火、炮口火光、炮烟见 [hd2d-battle-fx-particles.md](hd2d-battle-fx-particles.md)。

## 1. 成品

| 键 | 文件 | 规格 | 锚点 | 播放 |
|---|---|---|---|---|
| `hd2d:fx:splash` | `content/art/hd2d/fx/splash.png` | 10 帧横排，每帧 128×128 | `bottom_center` | 12 fps，不循环；`height_ship` 0.7、`lift_cells` 0 |
| `hd2d:fx:splash_ring` | `content/art/hd2d/fx/splash_ring.png` | 10 帧横排，每帧 128×128 | `center_flat` | 12 fps，与水柱同时起播、帧号对齐；`width_cells` 0.6 |

- 水柱高按被瞄准那艘船的船高乘 0.7（原版比例下比船矮）；底边贴水面，所以离落点上移为 0。
- 落水圈是俯视画，平贴水面，引擎按 34° 俯角压扁。前 4 帧淡入（0.25、0.45、0.65、0.85），以免中心白沫在水柱底下多出一个白椭圆。
- 显存：两张各 1280×128 RGBA8，合计约 1.25 MiB。
- 验收图：`nk2-docs-validation/battle-fx-splash/compare_old_new.png`（同一落点逐帧放大，旧版和三条候选并排）、`battle_splash_real_b_s22421.png`（1080p 海战截图里四处不同帧）。

## 2. 生成

脚本在 `art_source/hd2d/battle/fx_splash/`。

1. `h3_splash.py first`：画首帧和纯黑尾帧（`first_crown.png`、`first_dot.png`、`black.png`）。首帧是纯黑底上刚溅起的小水冠，落点在画面下方正中。
2. `h3_splash.py run`：本地 MiniMax H3 图生视频，1344×768、2 秒、24 fps、20 步。服务器要在 video 模式。种子 22420–22423（海战特效段 22400–22449）。输出和来源记录在 `raw_video/`。
3. `h3_post.py <视频> <输出目录> --frames 10`：
   - 抽帧，用亮度当 alpha，再反乘出颜色；
   - 自动取水花亮度超过峰值 6% 的时间段，等距取 10 帧；
   - 以落点为底边中点，所有帧用同一个方形裁框，缩到 128。
   
   取用的参数记在 `post_real_b_s22421.json`。
4. `make_ring.py <输出>`：落水圈，取第一轮程序生成的半写实俯视圈（`ring/fx_gen_r1.py` 生成 `ring/splash_ring_b_2x.png`），缩成每帧 128，并做前 4 帧淡入。

## 3. 四条候选

| 候选 | 种子 | 首帧 / 尾帧 | 结论 |
|---|---|---|---|
| `splash_real_a` | 22420 | 小水冠 / 不限 | 约 20 帧水柱冲出画面顶边被截，没用 |
| **`splash_real_b`（入库）** | 22421 | 小水冠 / 纯黑 | 水柱、水线、回落、散成白沫再淡出都完整，只有 4 帧几颗水珠碰到顶边 |
| `splash_real_c` | 22423 | 入水白沫 / 纯黑 | 水线最多，但 18 帧被截顶，最后一帧泡沫发灰 |
| `splash_paint_a` | 22422 | 小水冠 / 不限 | 线条最干净，但没散尽，结尾还剩水柱 |

要换候选：对相应视频重跑 `h3_post.py`，把 `splash_sheet.png` 拷成 `content/art/hd2d/fx/splash.png`，再改清单里的 sha256 与 source。
