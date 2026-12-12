# 本作现状：HD-2D 城市地图上人物行走精灵的绘制与动画管线

> 调查范围：仓库 `<local-workspace> `art/facilities-g3-6`）。该工作树**落后 `origin/main` 57 个提交**（`git rev-list --count HEAD..origin/main` = 57）。凡与人物相关而两边不同的文件，下文都以 `origin/main`（2026-10-24，`481a5a406`）为准并标注"main"；与 main 完全相同的文件（`hd2d_billboard.gd`、`hd2d_character.gd`、`hd2d_sprite_animator.gd`、`content/hd2d/scenes/city.json`、`content/art/hd2d/npc/**`、`content/art/hd2d/characters/**`、`hd2d_city_geometry.gd`、`hd2d_blob_shadow.gdshader`、`hd2d_tilt_shift.gdshader`）直接按本工作树行号引用。只读文件，未运行 Godot。
>
> 行号格式：`路径:行号`。所有路径相对仓库根。

---

## 问题 1：行走精灵画在哪里、用什么节点、什么渲染参数

### Takeaway
主角与 NPC 都是 **`Sprite3D` 公告板**（`Hd2dCharacter extends Hd2dBillboard extends Sprite3D`），`BILLBOARD_FIXED_Y`（只绕竖轴朝镜头、竖直站立）、最近邻过滤、`shaded = true`（受场景光）、`double_sided`、`ALPHA_CUT_DISCARD`（alpha scissor）、`pixel_size = 1/64`，没有法线贴图、没有描边/边缘光着色器，`cast_shadow` 未设置（沿用引擎默认）。

### Cited Findings
- 人物类层次：`Hd2dCharacter extends Hd2dBillboard`，注释写明"hd2d.md §5：地图人物公告板。按'动作 × 方向'经 ArtResolver.resolve_frames 取帧序列（主角 original:person:{n}:{state}:{dir}，NPC hd2d:npc:{r}:{role}:{state}:{dir}），帧号由 Hd2dSpriteAnimator 按移动距离决定" — [game/views/hd2d/common/hd2d_character.gd:1-5](game/views/hd2d/common/hd2d_character.gd)
- `Hd2dBillboard extends Sprite3D`，`_init()` 里固定设置：`billboard = BaseMaterial3D.BILLBOARD_FIXED_Y`、`texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST`、`shaded = true`、`double_sided = true`、`centered = false`、`set_pixels_per_meter(64.0)` 即 `pixel_size = 1.0 / 64` — [game/views/hd2d/common/hd2d_billboard.gd:3-19](game/views/hd2d/common/hd2d_billboard.gd)
- Alpha 模式：`alpha_cut = SpriteBase3D.ALPHA_CUT_HASH if alpha_hash else SpriteBase3D.ALPHA_CUT_DISCARD`，`alpha_hash` 默认 `false`，注释"选 hash 时边缘更柔，但移动端代价未承诺（T13）；默认 scissor" — [game/views/hd2d/common/hd2d_billboard.gd:8-9,40-41](game/views/hd2d/common/hd2d_billboard.gd)
- 常量：`MODERN_PIXELS_PER_METER = 64.0`、`CLASSIC_PIXELS_PER_METER = 16.0`，注释"现代精灵 64 像素/米；回退的原版精灵（32 像素帧）按 16 像素/米，同样占 2 米" — [game/views/hd2d/common/hd2d_billboard.gd:2,6-7](game/views/hd2d/common/hd2d_billboard.gd)
- 锚点：`show_texture()` 把 `offset = Vector2(-宽/2, -(高 - baseline_px))`，即"底边中心锚点：节点位置就是脚底着地点"；`baseline_px` 来自素材索引（人物为 113） — [game/views/hd2d/common/hd2d_billboard.gd:31-37](game/views/hd2d/common/hd2d_billboard.gd)；`baseline_px: 113` 见 [content/art/hd2d/index.json](content/art/hd2d/index.json)（条目 `hd2d:npc:south_europe:walker_a:walk:down` = `{"dir": "npc/south_europe/walker_a/walk/down", "frames": 8, "baseline_px": 113}`；`original:person:0:walk:down` = `{"dir": "characters/joao/walk/down", "frames": 8, "baseline_px": 113, "distance_per_cycle_px": 26}`）
- `cast_shadow`：整个 `game/views/hd2d/common/hd2d_billboard.gd` 与 `hd2d_character.gd` 都**没有**设置 `cast_shadow`（`grep -rn cast_shadow game/` 只命中 `hd2d_city_geometry.gd:377`、`hd2d_city_signs.gd:177-197`、`hd2d_placeholder.gd:143`、`hd2d_indexed_sprite.gd:210,232`、`hd2d_sea_chunk.gd` 多处，均非人物公告板）。
- 法线贴图：`grep -rln "normal_map|法线"` 在 `game/` 下只命中海面着色器（`hd2d_sea_water.gdshader`、`hd2d_sea_ground.gdshader`）；人物材质无法线贴图。规格文档只写"可选法线贴图以接受光照" — [docs/architecture/hd2d.md:116（main）](docs/architecture/hd2d.md)；城市规格汇总写"法线贴图：首发不要求；材质可选附 `_n.png`，有则用" — [docs/art/hd2d-city.md:259（main）](docs/art/hd2d-city.md)
- 城市视图建主角：`hero = Hd2dCharacter.new()`，挂在 `stage.world` 下；NPC 同样 `Hd2dCharacter.new()` 挂在 `actors` 节点下 — [game/views/hd2d/city/hd2d_city_view.gd:72-78,236-247](game/views/hd2d/city/hd2d_city_view.gd)
- 缺图时的占位：`Hd2dPlaceholder.figure()` 程序画 128×128 的"身体矩形 + 头方块 + 描边"剪影 — [game/views/hd2d/common/hd2d_placeholder.gd:50-75](game/views/hd2d/common/hd2d_placeholder.gd)
- 对照：**单挑**人物不用 Sprite3D，而是 `QuadMesh + ShaderMaterial`（索引色着色器），`cast_shadow = OFF`，并在脚下挂程序椭圆影子 `_blob_shadow()` — [game/views/hd2d/common/hd2d_indexed_sprite.gd:203-233](game/views/hd2d/common/hd2d_indexed_sprite.gd)；影子着色器 `unshaded, blend_mix, depth_draw_never`，`opacity 0.35`、`soft_from 0.6` — [game/views/hd2d/common/hd2d_blob_shadow.gdshader:1-15](game/views/hd2d/common/hd2d_blob_shadow.gdshader)。**城市视图没有复用这个影子**（`grep blob game/views/hd2d/city` 无命中）。
- 城市盒体表面用自定义 spatial 着色器 `hd2d_occluder_fade.gdshader`（`diffuse_burley, specular_schlick_ggx`、`filter_nearest`），注释写"挂牌与人物不用此材质"；植被用"贴花模式加 billboard_y" — [game/views/hd2d/common/hd2d_occluder_fade.gdshader:1-12](game/views/hd2d/common/hd2d_occluder_fade.gdshader)

### Inferences
- 人物是场景里**唯一一类既受光又无自定义着色器**的公告板：`shaded = true` 让 Sprite3D 走引擎标准 PBR 路径，而贴图本身是硬边像素画 + 1 像素描边，没有法线/粗糙度信息，光照只能给整张贴图乘一个统一系数（竖直平面的法线朝向镜头，太阳方向固定），形成"一张被均匀照亮的纸"的观感。
- 建筑立面是 3D 盒体、树与道具已改低模或 billboard_y 贴花，人物却仍是最薄的一层——与 2026-10-20 用户对公告板烟囱的评语"全是纸片贴上的感觉"（[docs/validation/c4-chimney/README.md:7](docs/validation/c4-chimney/README.md)）是同一现象。

### Gaps
- `Sprite3D` 在 `ALPHA_CUT_DISCARD` 下是否真的向阴影贴图投影，代码没有显式设置，仓库里也没有记录；需实机确认（见问题 5 的截图观察）。

---

## 问题 2：精灵素材规格（目录、方向、帧数、尺寸、生成方式）

### Takeaway
主角 6 人与 9 文化区 NPC 都是 **128×128 RGBA、64 像素/米、身高约 95–96 像素、4 方向（上/右/下/左）、walk 8 帧、Alpha 只有 0/255、1 像素 #422815 描边、≤64 色共享色板、不画脚影**。主角 idle **1 帧**、run 8 帧（本地视频→选 8 关键帧）；NPC idle 4 帧（实际只有 2 张不同图）、无 run，walk 由 PixelLab 生成，右向由左向镜像。

### Cited Findings
**主角（original:person:0–5）**
- 目录 `content/art/hd2d/characters/{joao,catalina,otto,ernst,pietro,ali}/{idle,walk,run}/{down,left,right,up}/frame_NNN.png`；PIL 实测 pietro 目录 68 张 PNG 全为 `(128, 128) RGBA`；每方向 idle 1 帧、walk 8 帧、run 8 帧 — 实测 `content/art/hd2d/characters/pietro/`
- manifest：`"canvas": [128,128]`、`"pixels_per_meter": 64`、`"pixel_size": 0.015625`、`"anchor": [63.5, 112]`（"pixel-center baseline on grounded last opaque row 112"）、`"sprite_outline": {"width": 1, "rgb": [66,40,21]}`、`"frame_count": 68`、`"state_counts": {"idle": 4, "walk": 32, "run": 32}`、`"engineering_defaults": {"walk_pixels_per_second": 128, "run_pixels_per_second": 256}` — [content/art/hd2d/characters/pietro/manifest.json](content/art/hd2d/characters/pietro/manifest.json)
- 走路循环距离（index.json 的 `distance_per_cycle_px`）：joao walk 26 / run 48；catalina 40 / 64；otto 40 / 64；ernst 26 / 48；pietro 35 / 52；ali 36 / 65；idle 都是 `frames: 1` — [content/art/hd2d/index.json](content/art/hd2d/index.json)（`original:person:{n}:{walk|run|idle}:down` 条目）
- pietro walk 的 playback 说明："distance-driven uniform speed; equal duration frames; phase accumulates across cells; root=floor(d+0.5)"，源帧 `bbox_inclusive: [36, 17, 90, 112]`（头顶第 17 行、鞋底第 112 行） — [content/art/hd2d/characters/pietro/manifest.json](content/art/hd2d/characters/pietro/manifest.json)（`states.walk.directions[0]`）
- 制作方式："用本地视频流程生成，从连续帧里选 8 个关键帧；左右各自生成，不镜像。走路时手臂自然下垂摆动，跑步可以屈肘"；"Q 版像素人物，身高约 95 像素（头顶第 17 行、鞋底第 112 行），1 像素深棕描边，硬边，每人一套共享色板（≤64 色），不画脚下阴影" — [docs/art/characters.md:18-19（main）](docs/art/characters.md)；"地图沿已批准的本地视频→连续选帧→8相位路线" — [art_source/characters/20261017_six_heroes_runtime/readme.md](art_source/characters/20261017_six_heroes_runtime/readme.md)

**NPC（hd2d:npc:{区}:{角色}）**
- 9 区（africa、americas、china、india、islamic、japan、north_europe、south_europe、southeast_asia）× 6 角色（walker_a、walker_b、stand_0、stand_1、guard、stand_3）；每区 manifest：`walk` 段 8 个（2 个路人 × 4 向）、`idle` 段 12 个、`run` 段 0 个、walk 帧数 8、`canvas [128,128]`、`anchor [63.5,112]` — 实测 `content/art/hd2d/npc/*/manifest.json`
- 南欧实测 112 张 PNG 全为 `(128,128) RGBA`；`outline_rgb [66,40,21]`、`alpha_values [0,255]`；idle 4 帧的 sha256 为 a,b,b,a 模式（**只有 2 张不同图**）；walk 8 帧 8 张不同图；`right` 段 `mirrored_from: "left"` — [content/art/hd2d/npc/south_europe/manifest.json](content/art/hd2d/npc/south_europe/manifest.json)
- NPC 规格："完全沿用六主角的制作方案与规格……128×128 画布，64 像素/米，身高约 96 像素，底边中心锚点 [63.5, 112]，鞋底第 112 行，每人 ≤64 色共享色板，1 像素 #422815 描边，Alpha 只有 0/255，不画脚下阴影"；"帧数：idle 4 帧，walk 8 帧（与主角一致）；跑步不需要，NPC 不跑"；"站位人物只需朝下（面向镜头）" — [docs/art/hd2d-city.md:198-213（main）](docs/art/hd2d-city.md)
- 待机帧做法："每个方向只重绘第 0 帧。第 1、2 帧把腰部以上（人物高度的上 55%）下移 1 像素，表现呼吸；第 3 帧同第 0 帧" — [docs/art/hd2d-city.md:215（main）](docs/art/hd2d-city.md)
- 走路生成："用 PixelLab 付费接口生成，右向仍由左向镜像……接口 `animate-with-text-v3`：首帧、末帧都传该方向的待机帧，得到首尾闭合的 8 帧循环"；"正面、背面两臂会同时外张或同时前摆。由 `art_source/hd2d/npc/fix_front_arms.py` 逐帧手修"；"走路上下起伏最大 4 像素" — [docs/art/hd2d-city.md:216-219（main）](docs/art/hd2d-city.md)
- 制作流程："Blender 脚本 `npc3d_pilot/npc3d.py` 渲染姿势底图（俯角 15°，与主角一致）；Qwen 以姿势底图为参考图 1、若昂同方向待机帧为参考图 2 逐帧重绘（纯参考条件、去噪 1.0）；`build_npc.py` 依次完成：按 1/8 缩小，抠背景，身高对齐若昂（95 像素），共用 ≤64 色色板，加描边，接地到第 112 行，镜像补出右向" — [docs/art/hd2d-city.md:221-225（main）](docs/art/hd2d-city.md)；脚本头注释同述 — [art_source/hd2d/npc/build_npc.py:1-22](art_source/hd2d/npc/build_npc.py)；`npc3d.py` 用 Workbench 渲染、"材质纯色、工作室光照、无抗锯齿"，`PPM = 64`、`CANVAS = 128`、`GROUND_ROW = 112` — [art_source/hd2d/npc3d_pilot/npc3d.py:1-33](art_source/hd2d/npc3d_pilot/npc3d.py)；重绘参数（Qwen-image-2.1、1024²、40 步、种子表）见 [art_source/hd2d/npc/PARAMS.md](art_source/hd2d/npc/PARAMS.md)；ComfyUI 作业 `tools/art/comfyui/jobs/npc_*.json`；PixelLab 脚本 `tools/art/pixellab/{animate.py,batch_walk.py,pl.py}`
- 运行时读取：`ArtResolver.resolve_frames()` 按 `index.json` 的 `dir`/`frames` 逐张 `frame_%03d.png` 载入为 `Texture2D` 数组，并把条目（含 `baseline_px`、`distance_per_cycle_px`）原样复制进返回字典 — [game/art/art_resolver.gd:142-180](game/art/art_resolver.gd)

### Inferences
- 素材本身没有任何"体积信息"：纯色块 + 1 像素统一深棕描边、硬边 Alpha，没有高光/阴影层、没有法线、没有脚下接地阴影；靠 PBR 光照是补不出立体的。
- NPC 的待机"呼吸"只是把上半身整体下移 1 像素（2 张图），没有次级动作；主角 idle 只 1 帧。
- 主角走路由视频抽帧，NPC 走路由 PixelLab 生成后又手修手臂，两套来源，步幅/节奏并不一致（主角 `distance_per_cycle_px` 26–40 不等；NPC 清单未写此值，见问题 3）。

### Gaps
- 主角视频生成的具体模型/工具（PR #69 `production_workflow.md`）不在本工作树（`find art_source -name production_workflow.md` 无结果），只知道"本地视频流程"。

---

## 问题 3：动画播放方式（帧率、驱动方式、移动方式、速度、像素对齐、起伏）

### Takeaway
移动是**逐格补间**（每格 0.8 秒、线性插值、1.25 格/秒 = 80 像素/秒），帧号**只由累计移动距离决定**（`floor(floor(d+0.5) ÷ (每循环像素 ÷ 帧数)) mod 帧数`），没有时间驱动的动画：**站着不动时一帧都不动**（主角 idle 本来只有 1 帧，NPC 的 4 帧呼吸也永远停在第 0 帧）。精灵位置不对齐像素（只有镜头焦点对齐），精灵不上下起伏。NPC 用默认 128 像素/循环，一格只翻 4 帧，且每格结束就回 idle、下一格从第 0 帧重来。

### Cited Findings
- 步长时长：`step_duration()` 返回 `0.8 / animation_speed` — [game/views/hd2d/city/hd2d_city_view.gd:446-447](game/views/hd2d/city/hd2d_city_view.gd)（main 为 511-512）
- 主角走一格：`play_step()` → `hero.play(WALK, 方向)`，`create_tween().tween_method(_move_hero…, 0.0, 1.0, step_duration())`；`_move_hero` 里 `hero.position = start.lerp(target, weight)`，再 `hero.advance(位移米数 × 64)` — [game/views/hd2d/city/hd2d_city_view.gd:280-300](game/views/hd2d/city/hd2d_city_view.gd)（main 345-365）
- 一格的米数：`cell_size = 1.0`（`cell_meters` 1.0，"1 格 = 1 米"）；脚底点 `feet_point(cell) = Vector3((x+1)×cell, 0, (y+1.5)×cell)` — [game/views/hd2d/city/hd2d_city_view.gd:32-33,123-125](game/views/hd2d/city/hd2d_city_view.gd)；[content/hd2d/scenes/city.json](content/hd2d/scenes/city.json) `"cell_meters": 1.0`
- 帧号公式：`frame_for(distance, per_cycle_px, count)`：`drawn = floor(distance + 0.5)`，`per_frame = per_cycle_px / count`，`frame = posmod(floor(drawn / per_frame), count)`；`advance()` 只累加距离、不看时间 — [game/views/hd2d/common/hd2d_sprite_animator.gd:37-41,59-63](game/views/hd2d/common/hd2d_sprite_animator.gd)
- 状态切换时相位清零：`start()` 里 `if next_state != state: distance_px = 0.0` — [game/views/hd2d/common/hd2d_sprite_animator.gd:29-34](game/views/hd2d/common/hd2d_sprite_animator.gd)
- 主角跨格累计相位："不在这里落回 idle：连续走格时相位要跨格累计（§5），等待玩家输入时才停步" — [game/views/hd2d/city/hd2d_city_view.gd:303-307](game/views/hd2d/city/hd2d_city_view.gd)；等待输入时 `hero.settle()` — [game/views/hd2d/city/hd2d_city_view.gd:357-359](game/views/hd2d/city/hd2d_city_view.gd)
- `Hd2dCharacter.settle()` 直接 `play(IDLE, direction)`，**没有调用** `Hd2dSpriteAnimator.settle()` 的"落到最近双脚着地帧"逻辑；`configure()` 调用时只传 2 个参数，`rest_frames` 一直是默认 `[0]` — [game/views/hd2d/common/hd2d_character.gd:50-53,62-64](game/views/hd2d/common/hd2d_character.gd) 对比 [game/views/hd2d/common/hd2d_sprite_animator.gd:44-56](game/views/hd2d/common/hd2d_sprite_animator.gd)
- 缺 `distance_per_cycle_px` 时默认 `DEFAULT_CYCLE_PX = 128.0` — [game/views/hd2d/common/hd2d_character.gd:7-8,50-53](game/views/hd2d/common/hd2d_character.gd)；NPC 在 `content/art/hd2d/index.json` 的条目只有 `dir/frames/baseline_px`，**没有** `distance_per_cycle_px`（实测 `hd2d:npc:south_europe:walker_a:walk:down`）
- **main 上的 NPC 走格（CITY-20）**："路人走一格……时播 walk 并补间到新格"：`_walk_actor()` → `sprite.play(WALK, facing)`，`tween_method(_move_actor…, step_duration())`，然后 `tween_callback(sprite.play.bind(IDLE, facing))` — [game/views/hd2d/city/hd2d_city_view.gd:285-307（main）](game/views/hd2d/city/hd2d_city_view.gd)
- **本工作树（落后 main）** 的 NPC 只 `sprite.play(IDLE, facing)` 并直接 `sprite.position = feet_point(...)`，即瞬移、不播走路 — [game/views/hd2d/city/hd2d_city_view.gd:248-255](game/views/hd2d/city/hd2d_city_view.gd)
- `Hd2dCharacter` 没有 `_process`，帧只在 `advance(delta_px)` 时更新 — [game/views/hd2d/common/hd2d_character.gd](game/views/hd2d/common/hd2d_character.gd) 全文（82 行，无 `_process`/时间项）；`advance` 的唯一调用点是 `_move_hero`（及 main 的 `_move_actor`）— `grep -rn "\.advance(" game/`
- 规格原文："按距离驱动移动动画，匀速移动、等时长帧，允许轻微滑步……帧号 = floor(d ÷ (`distance_per_cycle_px` ÷ 帧数)) mod 帧数……精灵画在 d 处（取整到像素）"；"步频由行走表现速度决定……行走步长 13 像素左右时建议 1–1.25 格/秒（每秒约 5–6 步）"；"停在格子上时落到最近的双脚着地帧，再切换到静止；起步、停步、转向的过渡帧以后按需补充" — [docs/architecture/hd2d.md:121-135（main）](docs/architecture/hd2d.md)
- 像素对齐只做在镜头焦点：`Hd2dCameraRig.snap(point, per_meter)` = `(point × 64).round() / 64`，注释"焦点按像素网格对齐……避免镜头平移时像素精灵闪烁"；精灵位置本身用 `lerp` 连续值 — [game/views/hd2d/common/hd2d_camera_rig.gd:1-2,75,81-85](game/views/hd2d/common/hd2d_camera_rig.gd)；[game/views/hd2d/city/hd2d_city_view.gd:298](game/views/hd2d/city/hd2d_city_view.gd)
- 上下起伏：`_move_hero`/`_move_actor` 只在 XZ 面 lerp，y 恒为 0（`feet_point` 的 y = 0.0）；素材侧允许"走路上下起伏最大 4 像素"画进帧里 — [game/views/hd2d/city/hd2d_city_view.gd:124-125,296-299](game/views/hd2d/city/hd2d_city_view.gd)；[docs/art/hd2d-city.md:219（main）](docs/art/hd2d-city.md)

### Inferences
- 速度换算：一格 1 米 = 64 像素，0.8 秒走完 → 80 像素/秒（规格建议 1–1.25 格/秒，处在范围内）。
- 主角等效帧率因人而异：joao/ernst 每循环 26 像素 → 每帧 3.25 像素 → 一格翻约 19.7 帧 → 约 24.6 帧/秒、每秒 3.1 个循环（≈6.2 步/秒，腿动得很快）；catalina/otto 每循环 40 像素 → 每帧 5 像素 → 约 16 帧/秒；pietro 35 → 约 18 帧/秒。
- **NPC 走路实际只播半个循环**：默认 128 像素/循环 → 每帧 16 像素 → 一格 64 像素只经过帧 0,1,2,3（到 64 像素时瞬间到帧 4）→ 等效 5 帧/秒；而且每格结束 `tween_callback` 切回 idle，下一格 `start(WALK)` 时因状态变了把 `distance_px` 清零，所以**帧 4–7 永远不显示**，路人看起来像在重复同一条腿的半步、滑行（基于代码推断，未实机验证）。
- 静止时完全静止：主角 idle 1 帧；NPC idle 4 帧只靠 `advance` 推进，站着时 `advance` 不被调用 → 永远第 0 帧。Octopath 式"站立时持续呼吸/摆动"在本作等于零。
- 停步直接切 idle 第 0 帧，没有过渡；走路帧与 idle 帧之间若轮廓差异大，会产生"跳帧"。
- 精灵世界位置不对齐 1/64 米格，而镜头焦点对齐，二者相对关系会在移动中产生亚像素抖动/闪烁（规格说"精灵画在 d 处（取整到像素）"，代码只在选帧时取整）。

### Gaps
- 没有在仓库里找到任何实机帧率或滑步测量记录（`tests/game/test_hd2d_v1_city.gd`、`test_hd2d_views.gd` 引用了 `Hd2dSpriteAnimator`，但本调查未逐条读断言）。

---

## 问题 4：镜头

### Takeaway
城市镜头是**透视投影、俯角 44°、竖直视野角 24°、距焦点 18.5 米**，焦点对齐 1/64 米网格；精灵竖直站立（`BILLBOARD_FIXED_Y`），不随俯角后仰。1 格 = 1 米 = 64 精灵像素；按 1080p 估算一个精灵像素约 2.15 屏幕像素宽、竖向再被 cos44° 压成约 1.5 屏幕像素，不是整数倍。

### Cited Findings
- 场景描述：`"camera": {"projection": "perspective", "pitch_degrees": 44.0, "yaw_degrees": 0.0, "fov_degrees": 24.0, "distance": 18.5, "pixels_per_meter": 64.0}`，注释"默认游玩镜头按 #338 定稿：16:9 下横向 14 格、纵向约 8 格，主角居中，俯角 44°（规格 40–48°），视野角 24°（竖直）；距离 18.5 米由 2×18.5×tan(12°)×16/9 ≈ 14 米得出" — [content/hd2d/scenes/city.json](content/hd2d/scenes/city.json)
- 镜头实现：`camera.near = 0.5`、`far = 400`；`pitch_degrees` 夹在 10–90、`fov` 夹在 5–90；`_apply()` 中 `eye = target - view_direction() × distance`，`Basis.looking_at` — [game/views/hd2d/common/hd2d_camera_rig.gd:28-34,37-46,65-78](game/views/hd2d/common/hd2d_camera_rig.gd)
- 俯角定义："俯角：镜头视线与地平面的夹角" — [game/views/hd2d/common/hd2d_camera_rig.gd:10-11](game/views/hd2d/common/hd2d_camera_rig.gd)
- main 上 `Hd2dCameraRig` 多了 `keep_width`/`view_meters`（海上用），注释"城市不传这些字段时行为不变" — `git diff origin/main -- game/views/hd2d/common/hd2d_camera_rig.gd`；[docs/architecture/hd2d.md（main）§11.4 海上实施状态]
- 精灵不后仰：`Hd2dBillboard` 只设 `BILLBOARD_FIXED_Y`，没有任何 `rotation` 调整 — [game/views/hd2d/common/hd2d_billboard.gd:12-19](game/views/hd2d/common/hd2d_billboard.gd)；对照植被贴花"后仰 44°"的做法只用于船台等道具 — [docs/validation/hd2d-region-props/README.md:36](docs/validation/hd2d-region-props/README.md)
- 规格："镜头：俯视倾斜的透视镜头，视野角较小，接近正交的观感" — [docs/architecture/hd2d.md:150（main）](docs/architecture/hd2d.md)
- 3D 渲染缩放：`SCALE_3D = [0.6, 0.8, 1.0]`（低/中/高档），高档 `MSAA_2X` — [game/views/hd2d/common/hd2d_stage.gd:11,19-21,200-203](game/views/hd2d/common/hd2d_stage.gd)
- NPC 姿势底图用俯角 15° 渲（`--pitch 15`），与主角一致 — [docs/art/hd2d-city.md:223（main）](docs/art/hd2d-city.md)；[art_source/hd2d/npc/PARAMS.md](art_source/hd2d/npc/PARAMS.md)

### Inferences
- 焦点平面竖向覆盖 2×18.5×tan(12°) ≈ 7.86 米；1080p 下每米约 137 屏幕像素，每个精灵像素约 2.15 屏幕像素（最近邻过滤 + 非整数倍 → 同一帧里像素宽度 2/3 交替，移动时会"游动"）；中档 `scaling_3d_scale 0.8` 后约 1.7。
- 竖直公告板在 44° 俯角下被透视压扁约 cos44° ≈ 0.72（人物 95 像素高在屏幕上约 1.5 × 95 ≈ 145 像素），而素材是按 15° 俯角画的——画面里的人物比素材"更矮更扁"，脚和头的透视与四周 44° 的盒体建筑不一致。
- 1 米 = 64 精灵像素；建筑材质同样"128 像素 = 2 米"（[game/views/hd2d/common/hd2d_occluder_fade.gdshader:1](game/views/hd2d/common/hd2d_occluder_fade.gdshader)），密度一致，但建筑贴图经透视/倾斜采样而人物是正对镜头的平面，两者的像素"纹理"方向感不同。

### Gaps
- 没找到玩家可调镜头的实现（规格说"玩家可在小范围内调整"），城市视图里只有固定参数。

---

## 问题 5：光照、阴影、后处理

### Takeaway
精灵 `shaded = true` 接受方向光 + 环境光 + 深度雾 + 全局 LUT 调色，没有法线贴图、没有描边/边缘光着色器、**没有脚下影子（城市）**；代码未设置 `cast_shadow`，而现有引擎截图里人物脚下看不到投影。后处理：filmic 色调映射、高档辉光（`glow_intensity 0.55`）、移轴屏幕模糊（焦带在画面中心而非主角行）、深度雾 0.0025；原生景深关闭。

### Cited Findings
- 舞台：`Environment`（`BG_COLOR`、`AMBIENT_SOURCE_COLOR`、`TONE_MAPPER_FILMIC`、`glow_intensity 0.55`、`fog_density 0.006` 默认）、`CameraAttributesPractical`、一盏 `DirectionalLight3D`（`shadow_enabled = true`）、移轴 `CanvasLayer(-10)` 全屏 `ColorRect` — [game/views/hd2d/common/hd2d_stage.gd:42-78](game/views/hd2d/common/hd2d_stage.gd)
- 档位：`SHADOWS = [false, true, true]`、`SHADOW_ATLAS = [1024, 2048, 2048]`、`POST = [false, false, true]`、`FOG = [false, true, true]`；`native_dof` 默认关："桌面原生景深尚未实测（§2），默认关" — [game/views/hd2d/common/hd2d_stage.gd:12-16,118-136](game/views/hd2d/common/hd2d_stage.gd)；main 版本另加 SSAO、FXAA、曝光、`light.shadows` 开关，但 `city.json` 没有这些字段（`git diff origin/main -- game/views/hd2d/common/hd2d_stage.gd`）
- 城市后处理参数：`"post": {"enabled": true, "tilt_shift": true, "tilt_strength": 2.0, "focus_band": 0.16, "glow_intensity": 0.55, "glow_bloom": 0.0, "native_dof": false}`，`"fog": {"enabled": true, "density": 0.0025}` — [content/hd2d/scenes/city.json](content/hd2d/scenes/city.json)
- 移轴着色器：`focus_center = 0.52`、`focus_band = 0.16`，`band = smoothstep(focus_band, focus_band + 0.29, |SCREEN_UV.y − focus_center|)`，`textureLod(scene, uv, band × strength)`；注释"焦带随画面中心，后续批次改为对准主角所在行" — [game/views/hd2d/common/hd2d_tilt_shift.gdshader:5-14](game/views/hd2d/common/hd2d_tilt_shift.gdshader)
- 光照预设（昼）：`sun_color #fff1d6`、`sun_energy 1.4`、`sun_pitch -52`、`sun_yaw -35`、`ambient_color #b6cada`、`ambient_energy 0.6`、`fog_color #a8bccb`、`glow_threshold 1.2`；夜 `sun_energy 0.7`、黄昏 `sun_pitch -22` — [content/hd2d/light_presets.json](content/hd2d/light_presets.json)；应用在 `apply_light()` — [game/views/hd2d/common/hd2d_stage.gd:139-154](game/views/hd2d/common/hd2d_stage.gd)
- LUT：`hd2d:light:{key}` 1024×32 展开的 32³ 表，作为 `adjustment_color_correction`（色调映射之后） — [game/views/hd2d/common/hd2d_stage.gd:157-188](game/views/hd2d/common/hd2d_stage.gd)；[docs/art/hd2d-city.md:227-240（main）](docs/art/hd2d-city.md)
- 规格要求"影子由引擎生成"（素材不画） — [docs/architecture/hd2d.md:118（main）](docs/architecture/hd2d.md)；单挑规格则改为"脚影由程序画：锚点处平放一个半透明椭圆（宽 1.0 米、深 0.5 米，不透明度 0.45，边缘渐淡；用户 2026-10-22 定）" — [docs/art/hd2d-battle.md:152（main）](docs/art/hd2d-battle.md)
- 遮挡半透明：挡住主角的盒体按屏幕圆（半径 3.6 米，中心在脚上 0.75 米）有序抖动丢像素，"阴影通道不丢弃" — [game/views/hd2d/city/hd2d_city_view.gd:16-21,310-324](game/views/hd2d/city/hd2d_city_view.gd)；[game/views/hd2d/common/hd2d_occluder_fade.gdshader:3-7](game/views/hd2d/common/hd2d_occluder_fade.gdshader)
- 引擎截图观察（疑似 Godot 实拍：有移轴模糊与 3D 树影）：主角与 3 个 NPC 脚下**没有任何投影或接触阴影**，树与建筑有清晰投影；人物整体亮度均匀、硬边描边 — [art_source/hd2d/npc/preview_south_europe_in_lisbon_street.png](art_source/hd2d/npc/preview_south_europe_in_lisbon_street.png)（1920×1080，本调查用 Read 查看）
- T13 验证报告："角色最近邻……本轮未验证法线贴图和移动端有损压缩" — [docs/architecture/hd2d.md:141（main）](docs/architecture/hd2d.md)；[docs/reports/hd2d-spike.md:69](docs/reports/hd2d-spike.md)

### Inferences
- 受光但无法线：竖直公告板的法线水平朝镜头，昼光 pitch −52°/yaw −35° 给整张贴图乘上同一个 N·L（约 0.5），再加环境光——结果是整个人"统一变暗"，没有顶光/侧光的明暗分布；与 Octopath 里人物有明显来自画面上方的受光面与脚下阴影的观感相反。
- 若引擎确实不为该 Sprite3D 投影（截图所见），人物就与地面没有任何接触线索——这是"纸片贴在地上"最直接的来源；单挑视图已经有现成的椭圆影子节点可以复用。
- 建筑投影会落在人物身上且边缘锐利（阴影通道不丢弃），人物又是竖直平面，建筑阴影会在人物上切出一条直线，进一步暴露平面感。
- 移轴焦带固定在画面竖向 0.52 处，不跟主角行，主角在画面偏上/偏下时会被模糊。

### Gaps
- `Sprite3D` + `ALPHA_CUT_DISCARD` 的投影行为未在仓库记录，截图只能作为旁证；需实机验证。
- 没有找到城市视图里的 LUT 素材是否已到位（`light/` 目录存在，但未核对 6 个键是否齐全）。

---

## 问题 6：可供美术总监查看的截图与预览

### Takeaway
引擎实拍的人物截图集中在 `art_source/hd2d/npc/preview_*` 与 `docs/validation/` 的城市街景；NPC 联系表与走路 GIF 也在 `art_source/hd2d/npc/`。

### Cited Findings（均为实测存在的文件，尺寸由 PIL 读取）
- 引擎街景（含主角 + NPC，1920×1080）：[art_source/hd2d/npc/preview_south_europe_in_lisbon_street.png](art_source/hd2d/npc/preview_south_europe_in_lisbon_street.png)、[art_source/hd2d/npc/preview_south_europe_in_lisbon_harbor.png](art_source/hd2d/npc/preview_south_europe_in_lisbon_harbor.png)
- NPC 走路 GIF（8 帧）：[art_source/hd2d/npc/preview_south_europe_walk.gif](art_source/hd2d/npc/preview_south_europe_walk.gif)（1024×512）、[art_source/hd2d/npc/preview_south_europe_walk_compare.gif](art_source/hd2d/npc/preview_south_europe_walk_compare.gif)（768×414）
- NPC 联系表：[art_source/hd2d/npc/preview_all_regions.png](art_source/hd2d/npc/preview_all_regions.png)（1070×1440）、`preview_{区}_sheet.png`（1280×2560，南欧 2068×4828）
- 城市视图整屏截图（以主角位置取景，疑似含主角精灵，未逐张查看）：[nk2-docs-validation/c4-r1/port_42_street.png](nk2-docs-validation/c4-r1/port_42_street.png)、`port_57_street.png`、`port_84_street.png`；[nk2-docs-validation/c4-r2/port_42_street.png](nk2-docs-validation/c4-r2/port_42_street.png)、`port_57_street.png`、`port_88_street.png`；[nk2-docs-validation/c3-materials/port_27_high.png](nk2-docs-validation/c3-materials/port_27_high.png)、`port_27_high_night.png`、`port_2_high.png`；[nk2-docs-validation/c5-r4/japan.png](nk2-docs-validation/c5-r4/japan.png)、`china.png`、`india.png`；[nk2-docs-validation/city-sidebar/port_sidebar_hd2d_1920x1080.png](nk2-docs-validation/city-sidebar/port_sidebar_hd2d_1920x1080.png)（另有 1280×720、2400×1080）
- 用户评"纸片感"的对比图（烟囱，非人物）：[nk2-docs-validation/c4-chimney/six_regions_compare.png](nk2-docs-validation/c4-chimney/six_regions_compare.png)、[nk2-docs-validation/c4-chimney/lowpoly_compare.png](nk2-docs-validation/c4-chimney/lowpoly_compare.png)
- 单挑（有程序脚影，可作对照）：[nk2-docs-validation/duel-px-joao/scene_a.png](nk2-docs-validation/duel-px-joao/scene_a.png)、`attack_1.gif`
- 主角素材帧：`content/art/hd2d/characters/{joao,…}/walk/down/frame_000.png` 等（128×128）；NPC：`content/art/hd2d/npc/south_europe/walker_a/walk/down/frame_000.png` 等

### Gaps
- `docs/validation/` 下的城市截图哪些确实拍到了行走中的帧，本调查没有逐张打开核对；`docs/validation/README` 里也没有专门的"人物行走"验证目录。

---

## 问题 7：文档里关于精灵扁平/行走质量/改进计划的既有记录

### Takeaway
仓库里**没有**专门讨论人物"纸片感"的 Issue 或文档；相关的只有：规格留的"可选法线贴图""影子由引擎生成""过渡帧以后按需补充"等口子、用户对公告板烟囱/挂牌的否决（已改低模）、移轴焦带未对准主角的 TODO。

### Cited Findings
- "用 Sprite3D 做朝向镜头的公告板，最近邻过滤，alpha scissor 或 alpha hash 解决深度排序；可选法线贴图以接受光照" — [docs/architecture/hd2d.md:116（main）](docs/architecture/hd2d.md)
- "Alpha 只有 0 与 255；每个角色一套共享色板，1 像素描边；不把脚下阴影画进图里，影子由引擎生成" — [docs/architecture/hd2d.md:118（main）](docs/architecture/hd2d.md)
- "停在格子上时落到最近的双脚着地帧，再切换到静止；起步、停步、转向的过渡帧以后按需补充" — [docs/architecture/hd2d.md:135（main）](docs/architecture/hd2d.md)
- 用户 2026-10-20 对公告板烟囱的原话："全是纸片贴上的感觉，如果你要做烟囱，那就做3D建模和建筑模型拼接好，再放贴图" — [docs/validation/c4-chimney/README.md:7](docs/validation/c4-chimney/README.md)、[docs/art/chimney-models.md:3](docs/art/chimney-models.md)；挂牌同样改 3D — [docs/validation/sign-3d/README.md:27](docs/validation/sign-3d/README.md)；墓地十字改低模 — [docs/validation/hd2d-cross-3d/README.md:35-38](docs/validation/hd2d-cross-3d/README.md)
- 移轴 TODO："焦带随画面中心，后续批次改为对准主角所在行" — [game/views/hd2d/common/hd2d_tilt_shift.gdshader:5](game/views/hd2d/common/hd2d_tilt_shift.gdshader)
- 后处理视觉要求（用户 2026-10-16）："HD-2D 的高级感主要来自后处理……辉光、景深（焦点对准主角）、雾……默认档位应开启，否则达不到 HD-2D 的观感" — [docs/architecture/hd2d.md:45-58（main）](docs/architecture/hd2d.md)
- "法线贴图：首发不要求；材质可选附 `_n.png`，有则用" — [docs/art/hd2d-city.md:259（main）](docs/art/hd2d-city.md)
- 原版 T13 验证时的精灵规格："16像素/逻辑格……Sprite3D最近邻、可受光、默认alpha scissor……本轮未验证法线贴图" — [docs/architecture/hd2d.md:141（main）](docs/architecture/hd2d.md)
- NPC 制作历史："此前试过的做法（3D 底图加 Qwen 重绘、WALK8 合成等）与用户意见见 `art_source/hd2d/npc/PARAMS.md`"；"用户 2026-10-19：上下身拼接撕裂感强，不再拼接" — [docs/art/hd2d-city.md:220（main）](docs/art/hd2d-city.md)；[art_source/hd2d/npc/build_npc.py:4-6](art_source/hd2d/npc/build_npc.py)

### Gaps
- `grep "纸片"` 在 `docs/` 只命中烟囱相关 3 处，没有针对人物的记录；GitHub Issue 不在本地仓库范围内，未查。

---

## 与 Octopath 式精灵的具体差异（供美术总监决策，按代码事实推断）

> 以下左列是本作代码/素材的事实（引用见上文），右列是可落地的改法方向；Octopath 一侧的做法由其他研究笔记提供，这里只列本作缺什么。

| # | 本作现状（事实） | 导致的观感 | 可行动方向 |
|---|---|---|---|
| 1 | 城市人物**无任何脚下阴影**：代码未设 `cast_shadow`，截图里也无投影；单挑视图已有程序椭圆影子但城市未复用（`hd2d_indexed_sprite.gd:221-233` vs `hd2d_city_view.gd`） | 人物与地面脱离，"贴上去的" | 给 `Hd2dCharacter` 挂同款椭圆接触影；或确认/打开 Sprite3D 投影（竖直公告板投影会是斜拉的剪影，通常仍需接触影打底） |
| 2 | `shaded = true` 但无法线贴图、素材纯色块 + 统一描边（`hd2d_billboard.gd:15`，`characters.md:18`） | 整张贴图被同一系数变暗，没有体积明暗 | 二选一：改 `shaded = false` 让画师把光画进帧里（并加 LUT/雾保持融入）；或为每帧配法线/深度贴图接受顶光与边缘光 |
| 3 | 精灵竖直站立（`BILLBOARD_FIXED_Y`），镜头俯角 44°，素材按 15° 俯角绘制（`city.json`、`PARAMS.md`） | 人物被透视压扁约 28%，与 44° 的建筑透视不匹配 | 要么按 40–48° 俯角重出素材，要么让公告板后仰（像船台贴花"后仰 44°"）或改用完整朝向镜头的 billboard 并调整脚底锚点 |
| 4 | 每精灵像素 ≈ 2.15 屏幕像素（非整数），精灵位置不对齐像素、只镜头焦点对齐（`hd2d_camera_rig.gd:81-85`，`hd2d_city_view.gd:298`） | 行走时像素"游动"、边缘闪烁 | 选定镜头距离使焦点平面精灵像素为整数倍，或在着色器里做像素对齐/用 `alpha_hash`+MSAA 柔化 |
| 5 | **静止时完全不动**：主角 idle 1 帧；NPC idle 4 帧但只由移动距离驱动，站立时停在帧 0（`hd2d_character.gd` 无时间更新） | 站着像贴纸 | 增加时间驱动的 idle 循环（呼吸、眨眼、摆动），主角补 idle 帧 |
| 6 | NPC 走路用默认 128 像素/循环，一格只翻帧 0–3，每格结束回 idle 并清零相位（main `hd2d_city_view.gd:301-307` + `hd2d_sprite_animator.gd:30-32`） | 路人只摆半个循环、滑行 | 在 `index.json` 给 NPC 写 `distance_per_cycle_px`（素材由 PixelLab 生成，需量出步长），路人跨格累计相位、不要每格回 idle |
| 7 | 停步直接切 idle 帧 0，没有落到双脚着地帧（`Hd2dCharacter.settle()` 不调用 `Hd2dSpriteAnimator.settle()`），没有起步/停步/转向过渡帧（规格 §5 承认"以后按需补充"） | 停走切换生硬 | 实装 rest-frame 落帧；补 1–2 帧过渡 |
| 8 | 无上下起伏：节点 y 恒 0，起伏只能画在帧里（NPC 允许 ≤4 像素，主角由视频抽帧） | 走路缺乏重量感 | 在视图层按相位加小幅 y 偏移，或在素材里统一起伏曲线 |
| 9 | 主角与 NPC 两套生成来源（视频抽帧 vs Blender 底图→Qwen→PixelLab），`distance_per_cycle_px` 26–40 不等，等效 16–25 帧/秒、每秒 2–3 个循环 | 不同人物步频差异大、有的腿动得过快 | 统一步长/步频规范，按人重算 `distance_per_cycle_px` |
| 10 | 移轴焦带固定在屏幕 0.52 处（`hd2d_tilt_shift.gdshader:8`），原生景深关 | 主角离中心就糊，没有"焦点在主角"的电影感 | 焦带跟随主角屏幕行；高档评估原生 DoF |
| 11 | 建筑投影落在人物上（阴影通道不丢弃），人物是平面 | 阴影在人物上切直线 | 人物材质降低接收阴影强度或改为只接收柔化阴影 |

---

## 本工作树与 main 的差异（调查时必须区分）

- 本工作树 `art/facilities-g3-6` 落后 main 57 个提交。与人物相关的差异：
  - **NPC 走格动画（CITY-20）只在 main**：main 的 `hd2d_city_view.gd:285-325` 有 `_walk_actor/_move_actor/_stop_walk/_is_walking`；本工作树 `hd2d_city_view.gd:248-255` 路人瞬移 + idle。
  - main 的 `hd2d_stage.gd` 多了 SSAO/FXAA/曝光/`shadows` 开关，`hd2d_light_preset.gd` 多了 `exposure`、`shadows` 字段（main 第 27、29 行）；但 `content/hd2d/scenes/city.json` 两边相同，城市不用这些新字段。
  - `hd2d_billboard.gd`、`hd2d_character.gd`、`hd2d_sprite_animator.gd`、`hd2d_tilt_shift.gdshader`、`hd2d_blob_shadow.gdshader`、`hd2d_city_geometry.gd`、全部人物与 NPC 素材、`city.json`：两边相同。
  - `docs/architecture/hd2d.md` 在 main 上多出海上/海战实施状态段落，§5 精灵规格两边一致。
