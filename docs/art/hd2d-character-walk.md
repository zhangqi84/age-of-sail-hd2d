# 影子、呼吸与俯角：让纸片人站进港口

> 研究日期：2026-10-24。本报告综合四份研究笔记（`docs/art/hd2d-character-walk/notes/` 下的 `current-state.md`、`octopath-production.md`、`godot-techniques.md`、`walk-animation-and-generation.md`）。关于本作的事实一律引用仓库文件与行号（相对仓库根；标注"main"的行号以 `origin/main` 2026-10-24 `481a5a406` 为准，本工作树 `art/facilities-g3-6` 落后 main 57 个提交）；关于外部作品与引擎的事实附来源链接。凡是推断、未验证或笔记里没有数字的地方，都明确标出"推断"或"缺口"。

**结论先行。** 本作城市人物的"纸片感"主要不是精灵分辩率的问题，而是三个可以分别修的缺陷叠加：**第一，城市里的人物没有任何影子**——代码没有设置 `cast_shadow`，引擎截图里主角与 NPC 脚下既无投影也无接触影，而树和建筑都有清晰投影（`current-state.md` 问题 5；截图 `art_source/hd2d/npc/preview_south_europe_in_lisbon_street.png`）；**第二，人物静止时完全不动，走动时动画驱动有缺陷**——主角 idle 只有 1 帧，NPC 的 4 帧呼吸只由移动距离推进、站着时永远停在第 0 帧，路人走路因默认 128 像素/循环且每格回 idle 清零相位而只播帧 0–3（`game/views/hd2d/common/hd2d_sprite_animator.gd:29-41`、`hd2d_character.gd:7-8,50-53`，推断未实机验证）；**第三，几何与光照不协调**——竖直公告板在 44° 俯角下被透视压扁约 28%，而素材按 15° 俯角绘制；`shaded = true` 却没有法线信息，一盏方向光只能给整张贴图乘同一个系数（`content/hd2d/scenes/city.json`、`docs/art/hd2d-city.md:223（main）`、`hd2d_billboard.gd:15`）。《歧路旅人》的开发商 Acquire 自己承认像素角色"像平的纸片"，他们的解法不是把精灵做成立体，而是靶向上下文：精灵投出与 3D 物体一致的影子、接受同一组场景光、置于收窄视角与浅景深的微缩尺度里 ([Unreal Engine 开发者访谈 OT2](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style)；[Business 4Gamer UFE2018](https://business.4gamer.net/article/1810/18101801))。因此性价比最高的改进在引擎侧：给人物加影子、加时间驱动的待机动画、修正路人相位、让移轴焦带跟随主角；素材侧的补 idle 帧、统一步幅、重出底图是第二梯队；法线贴图精灵和按歧路旅人密度重做素材是贵而慢的第三梯队，需要业主拍板。

## 歧路旅人的人物本身就是平面逐帧图，立体感全靠场景上下文

把《歧路旅人》的人物精灵拆开看，它比本作的素材更"薄"，而不是更厚。CGWORLD 对《ゲームグラフィックス 2019》的摘录写明，场景人物的**基础尺寸是 18×32 像素**（儿童、成年男性、壮汉各差几个像素），**动画外接矩形最大 128×128**，打包时裁掉透明边 ([CGWORLD](https://cgworld.jp/feature/201908-gg2019-oct.html))。原画**只画正面、背面、侧面三个方向**，侧面镜像得到四向显示；动画制作是把基础姿势按关节拆件、用 Photoshop Puppet Warp 批量变形、再逐帧手修像素崩坏 ([CGWORLD](https://cgworld.jp/feature/201908-gg2019-oct.html)；[Business 4Gamer](https://business.4gamer.net/article/1810/18101801))。运行时用 UE4 的 Paper Flipbook 播放，Flipbook 数据以"每关键帧持续 N 帧"描述时序——也就是整像素、整帧保持的逐帧动画，没有亚像素插值、没有骨骼 ([Docswell 讲座原稿 第 105–117 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER))。团队早期考虑过 Spine 式骨骼动画，因"画面印象像 PS1 初期"而否决，追求的是"SFC 后期"质感 ([Business 4Gamer](https://business.4gamer.net/article/1810/18101801))。方向数在整个系列里都没有膨胀：Triangle Strategy 因镜头可旋转才画了 8 方向，而且只给了四名主角 ([Nintendo DREAM WEB](https://www.ndw.jp/trianglestrategy_pixelart-interview))；2024 年的 Dragon Quest III HD-2D 仍只有 4 方向行走图（粉丝观察，[note](https://note.com/komichi_akari/n/n8509f778d929)）。**缺口：没有任何一手来源给出歧路旅人走路/待机的帧数或 fps**，要得到数字只能自行抓帧测量。

既然精灵是平面，Acquire 怎么让它"不像纸"？他们的说法很直白：角色"像平的纸片（flat sheets of paper）"，与几乎全 3D 的背景"怎么看起来自然"是他们挣扎的核心，并且"在原版 Octopath 中，我们有时不得不在光照上做手脚让角色和背景看起来协调" ([Unreal Engine 开发者访谈 OT2](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style))。具体手段有四层。**尺度**：原型按普通 3D 游戏设视角觉得"画角太宽"，于是收窄 FOV 让透视放缓；与人物等比的房子"没有 2D 游戏味"，于是把房子缩小、沿用 FF6 式两头身小人；室外地图按 1/2 比例、进室内切回等身，门触发时同时切换光照、后处理、镜头距离与角色尺寸 ([Business 4Gamer](https://business.4gamer.net/article/1810/18101801)；[Docswell 第 66–67 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER))。**影子**：Live A Live 的讲座明确说室外用 DirectionalLight 让像素精灵投真实影子，室内没有方向光时精灵没影子、于是用贴花画圆形假影制造接地感，每张地图可调浓淡；歧路旅人战斗中则加点光源"让光能在环境上投出角色的影子" ([GameMakers](https://gamemakers.jp/article/2023_02_21_30973)；[Unreal Engine Spotlight](https://www.unrealengine.com/en-US/spotlights/octopath-traveler-s-hd-2d-art-style-and-story-make-for-a-jrpg-dream-come-true))。**受光**：精灵受场景光是 HD-2D 的特征，但暗图会让角色太暗，Live A Live 把精灵的自发光与受光成分比例做成公共值按地图调 ([GameMakers](https://gamemakers.jp/article/2023_02_21_30973))；Triangle Strategy 的像素美术则因 3D 光会打在精灵上，把白色压灰防过曝、轮廓最暗色用 RGB(24,24,24) 而非纯黑 ([NDW](https://www.ndw.jp/trianglestrategy_pixelart-interview))。**后处理**：全部用 UE4 PostProcessVolume 标配——色彩分级、Bloom、散景景深、镜头光晕、Ambient Cubemap、暗角，讲座展示"仅 BaseColor → +光照 → +后处理"对比并称"后处理是画面的关键" ([Docswell 第 45–52 页](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER))。

两个推断值得记下。其一，Unity 论坛的开发者观察到歧路旅人画面里精灵影子的角度与 3D 物体一致、没有"绕 X 轴倾斜去朝向镜头"带来的投影错位 ([Unity Discussions](https://discussions.unity.com/t/how-do-games-like-octopath-traveler-handle-the-angle-of-shadows-and-is-this-even-possible-in-unity-urp/246459))，加上歧路旅人行走镜头固定不旋转 ([Unreal Engine 开发者访谈 OT2](https://www.unrealengine.com/en-US/developer-interviews/octopath-traveler-ii-builds-a-bigger-bolder-world-in-its-stunning-hd-2d-style))，可推断场景中的精灵更可能是竖直放置的四边形——**但没有官方证实**，精灵是否带法线贴图、是否后仰、镜头俯角和 FOV 的具体度数也全是缺口。其二，系列演进方向是"更高像素密度 + 更强光照整合 + 更自由镜头"（歧路旅人 II 提高了背景分辩率并把角色画高、加入动态昼夜光照 ([Nintendo Everything](https://nintendoeverything.com/octopath-traveler-ii-devs-on-the-games-evolved-use-of-hd-2d-and-more/))），而不是"更多帧、更多方向"。

## 本作的人物是场景里唯一既受光又没有影子的平面

本作主角与 NPC 都是 `Sprite3D` 公告板：`Hd2dCharacter extends Hd2dBillboard extends Sprite3D`，`_init()` 固定设置 `billboard = BILLBOARD_FIXED_Y`（只绕竖轴朝镜头）、`texture_filter = NEAREST`、`shaded = true`、`double_sided = true`、`pixel_size = 1/64` (`game/views/hd2d/common/hd2d_billboard.gd:3-19`)，alpha 模式默认 `ALPHA_CUT_DISCARD` (`hd2d_billboard.gd:8-9,40-41`)。整个 `hd2d_billboard.gd` 与 `hd2d_character.gd` 都**没有设置 `cast_shadow`**，`grep -rn cast_shadow game/` 只命中盒体、挂牌、占位符、单挑精灵与海面分块 (`current-state.md` 问题 1)。人物材质没有法线贴图，`game/` 下 `normal_map` 只出现在海面着色器；规格只写"可选法线贴图以接受光照" (`docs/architecture/hd2d.md:116（main）`)。对照之下，**单挑**人物用 `QuadMesh + ShaderMaterial`、`cast_shadow = OFF`，并在脚下挂程序椭圆影子 `_blob_shadow()` (`game/views/hd2d/common/hd2d_indexed_sprite.gd:203-233`)，影子着色器 `unshaded, blend_mix, depth_draw_never`、`opacity 0.35`、`soft_from 0.6` (`game/views/hd2d/common/hd2d_blob_shadow.gdshader:1-15`)——**城市视图没有复用这个影子**（`grep blob game/views/hd2d/city` 无命中）。规格原文要求"不把脚下阴影画进图里，影子由引擎生成" (`docs/architecture/hd2d.md:118（main）`)，但引擎没有生成：疑似实拍的截图里主角与三个 NPC 脚下没有任何投影或接触阴影，树与建筑有清晰投影 (`art_source/hd2d/npc/preview_south_europe_in_lisbon_street.png`，1920×1080)。**缺口：`Sprite3D` 在 `ALPHA_CUT_DISCARD` 下是否真的向阴影贴图投影，代码未显式设置、仓库无记录，需实机确认。** Godot 文档的说法是 alpha scissor "比 Alpha 快、无排序问题"且可以投影，只有 `ALPHA_CUT_DISABLED` 的普通 alpha 混合不能投影 ([Godot 文档 Standard Material 3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html))，所以截图里没影子的原因可能在别处（档位 `SHADOWS = [false, true, true]`、`hd2d_stage.gd:12-16`；阴影 bias；或截图本身的档位），这是第一个要做的实机核对。

光照方面，精灵 `shaded = true` 接受方向光、环境光、深度雾与全局 LUT：昼预设 `sun_energy 1.4`、`sun_pitch -52`、`sun_yaw -35`、`ambient_energy 0.6` (`content/hd2d/light_presets.json`)。但贴图是纯色块 + 1 像素 `#422815` 描边、Alpha 只有 0/255、没有高光/阴影层 (`docs/art/characters.md:18-19（main）`)，竖直平面的法线水平朝镜头，方向光只能给整张贴图乘同一个 N·L，结果是整个人"统一变暗"而没有顶光侧光的明暗分布（推断）。Godot 社区对这一点的体验一致：4.2.1 用户为让精灵接影子开 `shaded`，结果"改变了精灵的颜色"守不住调色板，回复建议"在玩家脚下用 decal" ([Godot 论坛 75930](https://forum.godotengine.org/t/how-to-use-directionallight3d-to-cast-a-shadow-onto-a-sprite3d-without-compromising-color-consistency/75930))。另一个被忽略的交互是：挡住主角的盒体做有序抖动半透明时"阴影通道不丢弃" (`game/views/hd2d/common/hd2d_occluder_fade.gdshader:3-7`)，建筑投影会落在竖直的人物平面上切出一条锐利直线，进一步暴露平面感（推断）。

几何方面，城市镜头是透视投影、俯角 44°、竖直视野角 24°、距焦点 18.5 米，16:9 下横向 14 格 (`content/hd2d/scenes/city.json`)；`Hd2dBillboard` 只设 `BILLBOARD_FIXED_Y`、没有任何 `rotation` 调整，精灵竖直站立不随俯角后仰 (`hd2d_billboard.gd:12-19`)。按 1080p 估算，焦点平面竖向覆盖 2×18.5×tan(12°) ≈ 7.86 米，每米约 137 屏幕像素，**一个精灵像素约 2.15 屏幕像素宽、竖向再被 cos44° ≈ 0.72 压成约 1.5 屏幕像素**，不是整数倍（`current-state.md` 问题 4 推断）。最近邻过滤加非整数倍意味着同一帧里像素宽度 2/3 交替，移动时"游动"；而精灵世界位置用 `lerp` 连续值、只有镜头焦点做 1/64 米对齐 (`game/views/hd2d/common/hd2d_camera_rig.gd:81-85`、`game/views/hd2d/city/hd2d_city_view.gd:298`)，二者相对关系在移动中会产生亚像素抖动（推断；规格要求"精灵画在 d 处（取整到像素）" `docs/architecture/hd2d.md:121-135（main）`，代码只在选帧时取整）。更要紧的是素材与镜头的俯角不一致：NPC 姿势底图用 Blender 以**俯角 15°** 渲染，"与主角一致" (`docs/art/hd2d-city.md:223（main）`；`art_source/hd2d/npc3d_pilot/npc3d.py:1-33`)，而镜头俯角是 44°，画面里的人物比素材"更矮更扁"，脚和头的透视与四周 44° 的盒体建筑不一致（推断）。这与 Godot 社区两个 HD-2D 示例的几何是一致的——GSansigolo/SimpleHD2D 用 30° 俯角、PKGaspi/godot-HD2D 用 20° 俯角，角色都是不开 billboard 的直立精灵 ([GitHub SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D)；[GitHub godot-HD2D](https://github.com/PKGaspi/godot-HD2D))——本作 44° 的俯角比两者都陡，压扁更明显。

后处理方面，城市开了 filmic 色调映射、高档辉光 `glow_intensity 0.55`、深度雾 `0.0025`、移轴屏幕模糊 `tilt_strength 2.0`，原生景深关闭 (`content/hd2d/scenes/city.json`；`game/views/hd2d/common/hd2d_stage.gd:42-78,118-136`)。移轴着色器的焦带固定在屏幕竖向 `focus_center = 0.52`，注释自己写着"后续批次改为对准主角所在行" (`game/views/hd2d/common/hd2d_tilt_shift.gdshader:5-14`)——主角离开画面中心就被模糊，没有"焦点在主角"的电影感（推断）。用户 2026-10-16 对后处理的要求是"景深（焦点对准主角）" (`docs/architecture/hd2d.md:45-58（main）`)，这一条尚未落实。

## 动画驱动把平面感放大：静止全停、路人半循环、停步生硬

素材规格本身不差：主角 6 人与 9 文化区 NPC 都是 128×128 RGBA、64 像素/米、身高约 95–96 像素、4 方向、walk 8 帧 (`content/art/hd2d/characters/pietro/manifest.json`；`docs/art/hd2d-city.md:198-213（main）`)。按 64 像素/米换算，95 像素身高约 1.48 米，与建筑材质"128 像素 = 2 米" (`game/views/hd2d/common/hd2d_occluder_fade.gdshader:1`) 的密度一致。问题出在驱动和帧数分配。移动是逐格补间，每格 `0.8 / animation_speed` 秒、线性插值 (`game/views/hd2d/city/hd2d_city_view.gd:446-447`，main 511-512)，1 格 = 1 米 = 64 像素，即 80 像素/秒（推断）。帧号只由累计移动距离决定：`frame = posmod(floor(floor(d+0.5) / (per_cycle_px / count)), count)`，`advance()` 只累加距离、不看时间 (`game/views/hd2d/common/hd2d_sprite_animator.gd:37-41,59-63`)；`Hd2dCharacter` 没有 `_process`，帧只在 `advance(delta_px)` 时更新 (`hd2d_character.gd` 全文 82 行)。于是**站着不动时一帧都不动**：主角 idle 本来只有 1 帧（`index.json` 的 `original:person:{n}:idle:down` 都是 `frames: 1`），NPC 的 4 帧呼吸也永远停在第 0 帧——而 NPC 的 4 帧其实只有 2 张不同图（sha256 为 a,b,b,a 模式），"呼吸"只是把上半身整体下移 1 像素 (`content/art/hd2d/npc/south_europe/manifest.json`；`docs/art/hd2d-city.md:215（main）`)。像素动画教程对此的判断很直接：完全不动的角色"会被读成坏了"，哪怕 2 像素的竖直起伏就能让 idle 活起来 ([Wayline 精灵动画课](https://www.wayline.io/learn/sprite-animation/2))。

走动时的驱动还有三个具体缺陷。**路人只播半个循环**（推断，未实机验证）：NPC 在 `content/art/hd2d/index.json` 的条目只有 `dir/frames/baseline_px`、没有 `distance_per_cycle_px`，于是落到默认 `DEFAULT_CYCLE_PX = 128.0` (`hd2d_character.gd:7-8,50-53`)，每帧 16 像素，一格 64 像素只经过帧 0,1,2,3；main 上的 `_walk_actor()` 每格结束 `tween_callback(sprite.play.bind(IDLE, facing))`，下一格 `start(WALK)` 因状态变化把 `distance_px` 清零 (`hd2d_city_view.gd:285-307（main）`；`hd2d_sprite_animator.gd:29-34`)，所以帧 4–7 永远不显示，路人像在重复同一条腿的半步、滑行。**停步没有落帧**：`Hd2dCharacter.settle()` 直接 `play(IDLE, direction)`，没有调用 `Hd2dSpriteAnimator.settle()` 的"落到最近双脚着地帧"逻辑，`configure()` 只传 2 个参数、`rest_frames` 一直是默认 `[0]` (`hd2d_character.gd:50-53,62-64` 对比 `hd2d_sprite_animator.gd:44-56`)，规格写的"停在格子上时落到最近的双脚着地帧，再切换到静止" (`docs/architecture/hd2d.md:135（main）`) 没有实装。**步频不统一且偏快**：主角 `distance_per_cycle_px` 从 26（joao、ernst）到 40（catalina、otto）不等 (`content/art/hd2d/index.json`)，按 80 像素/秒换算 joao 约 24.6 帧/秒、每秒约 3.1 个循环即 6.2 步/秒，catalina 约 16 帧/秒（推断）。传统动画的参照是 Richard Williams 的节奏表：24 fps 下 12 帧/步（3 步/秒）是"利落的自然走"，6 帧/步已是慢跑或卡通走 ([Monmouth 动画教程](https://animation.monmouth.edu/instruct/?p=351))——6 步/秒的主角腿动得像在跑。节点 y 恒为 0、不做起伏 (`hd2d_city_view.gd:124-125,296-299`)，起伏只能画进帧里（NPC 允许 ≤4 像素，`docs/art/hd2d-city.md:219（main）`）。

像素行走循环的手艺规则给出了可直接对标的数字。Raymond Schlitter 的 3/4 俯视教程以 26×32 像素人形为例：**6 帧**是"经济与流畅的平衡点"，一个步幅的躯干起伏为"降 1 px、降 1 px、升 2 px"、上升快于下降，"头部起伏是运动的核心"，要用会弹的变速而不是等速正弦；idle 用偏置节奏——极限姿势停留更久、中间帧更短，"任何速率的均匀播放都显得机械"；次级运动如头发只在第 2、4 帧变化 ([Slynyrd Pixelblog 55](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation))。不滑步的条件可以从 Leadwerks 的做法推导：逐帧累加脚的前进位移得到 `total`，`perFrame = total / frameCount`，再按实际速度决定播放多少帧 ([Leadwerks 博客](https://www.leadwerks.com/community/blogs/entry/43-moving-without-foot-sliding))——本作的距离驱动架构已经是这个思路，缺的只是每个角色准确的 `distance_per_cycle_px` 和非均匀帧时长。这些规则针对 32–48 像素的精灵；本作 95 像素身高下起伏像素数要按比例放大，具体数字笔记没有、需试出来（缺口）。

## 本作 vs 歧路旅人对照表

| 项目 | 本作（事实，引用见上文） | 歧路旅人 / HD-2D 系列（来源性质） |
|---|---|---|
| 精灵基础尺寸与像素密度 | 128×128 画布、64 像素/米、身高约 95–96 px（≈1.48 m） | 身体基础 18×32 px、动画画布最大 128×128；OT2 更高但无数字（开发者一手，[CGWORLD](https://cgworld.jp/feature/201908-gg2019-oct.html)） |
| 方向 | 4 向；NPC 右向由左向镜像 | 原画 3 向、侧向镜像成 4 向；8 向仅 TS 四主角；DQ3 仍 4 向（开发者一手 + 粉丝观察） |
| 走路帧数与时序驱动 | 8 帧；帧号 = 累计移动距离 ÷ 每帧像素，等时长帧；主角每循环 26–40 px、NPC 默认 128 px | Paper Flipbook，每关键帧保持 N 帧的整帧逐帧播放；**帧数与 fps 无一手来源（缺口）** ([Docswell](https://www.docswell.com/s/EpicGamesJapan/KXPWY5-UE4_UFE2018_ACQUIRE_OCTOPATHTRAVELER)) |
| 待机 | 主角 1 帧；NPC 4 帧（2 张不同图）且站立时不推进 | **无来源（缺口）** |
| 公告板方式 | `Sprite3D` + `BILLBOARD_FIXED_Y`，不后仰 | 推断为竖直四边形（影子角度与 3D 一致、行走镜头固定），无官方证实 |
| 镜头俯角 / FOV | 透视、俯角 44°、竖直 FOV 24°、距 18.5 m | 透视、FOV 收窄、"望远设定"、固定俯视、关卡后高前低；**无角度数字（缺口）** ([Business 4Gamer](https://business.4gamer.net/article/1810/18101801)) |
| 精灵受光 | `shaded = true`、无法线、无边缘光；一盏方向光整体同系数 | 精灵受场景光；自发光/受光比例按地图调（LAL）；白色压灰、轮廓 RGB(24,24,24)（TS）；精灵法线贴图**无来源** |
| 影子 | 城市：无投影、无接触影；单挑：程序椭圆影 | 室外 DirectionalLight 真投影，室内圆形贴花假影（LAL）；战斗点光源造影（OT1） ([GameMakers](https://gamemakers.jp/article/2023_02_21_30973)) |
| 后处理 | filmic、辉光 0.55、深度雾、移轴屏幕模糊（焦带固定 0.52）、原生 DoF 关、LUT | ColorGrading、Bloom、散景 DoF、Lens Flare、Ambient Cubemap、Vignette、色散；DoF 强度随作品调整（OT 强、LAL/DQ3 弱） |

## Godot 侧能做什么：影子、受光、像素对齐与后处理的技术选项

**影子**是 Godot 侧最有把握的一项。要让 `Sprite3D` 投真实阴影，`alpha_cut` 必须不是 `ALPHA_CUT_DISABLED`——本作已是 `ALPHA_CUT_DISCARD`，文档说这是"最快、无排序问题"的模式且可投影，`ALPHA_CUT_OPAQUE_PREPASS` 边缘更平滑但"更慢" ([Godot 文档 SpriteBase3D](https://docs.godotengine.org/en/stable/classes/class_spritebase3d.html))。贴屏精灵的投影自 Godot 4.3 起按主相机朝向计算（PR #72638，修的是 #69026/#41420 "贴屏精灵阴影永远朝 0° 方向"），多相机下行为未定义 ([GitHub PR #72638](https://github.com/godotengine/godot/pull/72638))；本作用 Godot 4.7.2，已包含该修复。但要注意**开放 bug #106892**（4.4.1 与 4.5.dev4）：OmniLight/SpotLight 下相机移动而精灵静止时贴屏精灵的阴影贴图不刷新，临时解法是每帧给精灵极小位移或微旋 ([GitHub issue #106892](https://github.com/godotengine/godot/issues/106892))——该 bug 在 4.7 上的状态是缺口，城市用的是 `DirectionalLight3D`，是否受影响需实测。真投影的代价是观感：竖直人形在 -52° 太阳下会投出一张**被拉斜的剪影**，剪影方向永远随精灵朝向而非真实体积，这本身也是"纸片"的线索之一（`godot-techniques.md` 问题 2 推断）。替代方案是接触影：Godot 社区建议用 `Decal`，但 `Decal` **仅 Forward+ 与 Mobile 支持、Compatibility 不支持**，Mobile 每个网格最多 8 个贴花 ([Godot 文档 Decal](https://docs.godotengine.org/en/stable/classes/class_decal.html))；本作单挑已有的贴地 `QuadMesh` 椭圆影不受这些限制，直接可复用。SimpleHD2D 的实际参数可作起点：`DirectionalLight3D` `shadow_enabled = true`、`shadow_opacity = 0.72`、`shadow_blur = 3.66` ([GitHub SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D))。叠加方案（真投影 + `shadow_blur` 1.5–3 柔化 + 很淡的接触影补接地感）是笔记的推断性推荐。

**受光**有三档。最廉价是 `shaded = false` + `modulate` 做场景级环境色（SimpleHD2D 做法：角色不受光不投影，阴影只由场景几何产生），守得住调色板；第二档是维持 `shaded = true` 让精灵随昼夜/室内灯变暗（PKGaspi 做法：`shaded = true`、`alpha_cut = 2`），但一盏方向光下精灵整体同亮度，只有"融入环境"感没有体积感；第三档是法线精灵——`Sprite3D` **没有**法线贴图属性，一旦加 `material_override` 内建 billboard 失效，必须换成 `MeshInstance3D(QuadMesh)` + 自定义 spatial 着色器，自己处理贴屏矩阵、帧 UV、法线采样 ([Godot 论坛 Apply shader to Sprite3D](https://forum.godotengine.org/t/apply-shader-to-sprite3d-solved/74562)；[Godot 论坛 3D Sprites Normal mapping](https://forum.godotengine.org/t/3d-sprites-normal-mapping/79106))。Godot Shaders 上有现成的 "Sprite3D normal maps + billboard" 模板（CC0），但两份社区代码都直接写 `NORMAL` 而非 `NORMAL_MAP`、法线图用 `source_color` 而非 `hint_normal`，光照可能不对，需自测 ([Godot Shaders](https://godotshaders.com/shader/sprite3d-normal-maps-billboard/))。法线图可用 Laigter 等工具从像素图生成，Godot 需要 Y 向上（OpenGL 式）约定 ([Laigter itch.io 评论](https://azagaya.itch.io/laigter/comments?before=51))。Dead Cells 是法线精灵在发布游戏里的一手案例：3D 模型低分辩率渲染、每帧同时存 PNG 与法线图、交给卡通着色器，法线贴图被称为"精灵打光最高效的技巧之一" ([80.lv](https://80.lv/articles/case-study-dead-cells-character-art-pipeline/))。StandardMaterial3D 的 Rim 边缘光对贴屏精灵基本无用——正对相机的平面上 `dot(NORMAL, VIEW)` 几乎处处相同，菲涅耳只是均匀提亮（推断）。本作目前恰好处在第二档，而且因为素材没有画明暗、白色没有压灰，只拿到了这一档的缺点。Live A Live 的"自发光/受光比例"开关是可以直接套用的折中：在精灵材质里加一个 uniform 混合 `ALBEDO` 原色与受光结果，按光照预设调 ([GameMakers](https://gamemakers.jp/article/2023_02_21_30973))。

**像素对齐**没有现成方案。社区 3D 像素吸附做法是把相机吸附到纹素网格并用低分辨率 SubViewport 渲染，普遍仍有"pixel creep"；Godot 4.4 的 3D 物理插值能消除物理驱动的抖动，但要求所有移动在物理帧内驱动，Tween 在渲染帧里改变换会产生抖动 ([Godot 4.4 文档 物理插值](https://docs.godotengine.org/en/4.4/tutorials/physics/interpolation/using_physics_interpolation.html))。对 HD-2D 来说严格整屏吸附不是必需——歧路旅人本身就是高分辩率渲染低分辩率精灵——务实做法是让精灵世界位置按 1/64 米取整（规格已这样要求）、保持镜头到角色距离恒定使纹素接近整数倍（推断）。镜头距离若改动会改变 #338 定稿的 14 格构图，属于产品决策。**后处理**上，Godot 的景深住在 `CameraAttributesPractical`（`dof_blur_far_distance` 默认 10、`dof_blur_amount` 默认 0.1），仅 Forward+ 与 Mobile 支持，内建 DoF 做不出上下带状移轴 ([Godot 文档 CameraAttributesPractical](https://docs.godotengine.org/en/stable/classes/class_cameraattributespractical.html)；[Godot Shaders Depth based Tilt-shift](https://godotshaders.com/?p=6372))；SimpleHD2D 只开远模糊 `dof_blur_far_distance = 28.43`、`dof_blur_amount = 0.09`（相机距 6 米）([GitHub SimpleHD2D](https://github.com/GSansigolo/SimpleHD2D))。本作已有屏幕空间移轴，缺的只是焦带跟主角。

**素材生成管线**的可选路线，按成熟度排：已在发布游戏验证的非手绘路线只有 **3D 渲染→像素化**（Dead Cells）；商业产品但无公开发布案例的有 PixelLab 骨架动画（画布 16–256 px，8 向一次生成、单帧最大 168×168）与 Retro Diffusion rd-animation（固定版式换一致性，例 `four_angle_walking` 48×48）([PixelLab 文档](https://www.pixellab.ai/docs/tools/animate-with-skeleton)；[Replicate README](https://replicate.com/retro-diffusion/rd-animation/readme))；实验性的是 t2i 直接出精灵表（FLUX LoRA 经验：背面行与头饰最先崩 ([Hugging Face README](https://huggingface.co/svntax-dev/pixel_spritesheet_4walk_small_lora_v1/blob/main/README.md))）和图生视频→抽帧（Kling 官方：动作要慢要细，大动作会把像素糊掉；pixie.haus：用透明背景单张精灵、"seamless loop"、"static camera" 约束 ([Kling](https://kling.ai/topics/animate-pixel-art-ai)；[pixie.haus](https://pixie.haus/resources/creating-movement-engineering-pixel-art-animation-ai))）。本作已经同时走了后两条（主角视频抽帧、NPC Blender 底图→Qwen 重绘→PixelLab）并且已有 Blender 渲染底图的脚本 `art_source/hd2d/npc3d_pilot/npc3d.py`，所以"按真实俯角重渲底图"与"顺手输出法线图"都是在现有管线上加参数，而不是换路线。**缺口：没有任何 Steam/主机发布游戏公开承认用 PixelLab、Retro Diffusion 或 I2V 生产角色行走精灵。**

## 改进计划：先用引擎补影子与呼吸，再动素材，最后谈密度

下面两张表按"收益 ÷ 成本"从高到低排。收益指对"纸片感"的直接削弱程度；成本是实现与验收的工作量；风险列出已知的技术或观感副作用。带 **D** 编号的项目依赖后面的业主决策。

### （a）引擎 / 渲染侧

| 序 | 改动 | 预期视觉收益 | 成本 | 风险 | 依据 |
|---|---|---|---|---|---|
| E1 | 给城市 `Hd2dCharacter` 挂脚下接触影，复用单挑的 `_blob_shadow()` 与 `hd2d_blob_shadow.gdshader`（宽 1.0 m、深 0.5 m、不透明度 0.45 的单挑规格可直接起步） | **高**：人物与地面有接触线索，是"贴上去"最直接的解药 | 很低（现成代码） | 影子不随光源方向变化；与 E2 叠加时需调淡 | `hd2d_indexed_sprite.gd:203-233`、`hd2d_blob_shadow.gdshader:1-15`、`docs/art/hd2d-battle.md:152（main）`；LAL 室内贴花假影 ([GameMakers](https://gamemakers.jp/article/2023_02_21_30973)) |
| E2 | 实机核对 `Sprite3D` 在 `ALPHA_CUT_DISCARD` 下是否投影；显式设 `cast_shadow = ON`，调 `shadow_bias`/`shadow_normal_bias`，`shadow_blur` 1.5–3 柔化；检查 #106892 在 4.7 的表现 | **高**：影子方向与建筑一致（歧路旅人观感） | 低–中 | 斜拉剪影本身露平面；几十个 NPC 投影有性能成本；阴影缓存 bug 待验 | `hd2d_billboard.gd` 无 `cast_shadow`；[Godot 文档 Standard Material 3D](https://docs.godotengine.org/en/stable/tutorials/3d/standard_material_3d.html)；[PR #72638](https://github.com/godotengine/godot/pull/72638)；[issue #106892](https://github.com/godotengine/godot/issues/106892) → **决策 D1** |
| E3 | 修 NPC 走路相位：为 NPC 在 `index.json` 写入实测 `distance_per_cycle_px`；`_walk_actor` 连续走格时不每格回 idle、不清零 `distance_px` | **中–高**：路人不再只摆半步、滑行 | 低（需量出步长） | 需逐角色量步幅；未实机验证推断 | `hd2d_character.gd:7-8,50-53`、`hd2d_sprite_animator.gd:29-34`、`hd2d_city_view.gd:285-307（main）` |
| E4 | 时间驱动待机：`Hd2dCharacter` 加 `_process`，idle 按时间循环并支持每帧不等时长（极限帧停 1.5–2×）；NPC 现有 4 帧立即受益 | **中–高**：站着不再像贴纸 | 低（代码）；主角受益依赖 A1 | 主角当前只有 1 帧，无素材时无效 | `hd2d_character.gd` 无 `_process`；[Wayline](https://www.wayline.io/learn/sprite-animation/2)；[Slynyrd](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation) |
| E5 | 实装停步落帧：`Hd2dCharacter.settle()` 调 `Hd2dSpriteAnimator.settle()`，`configure()` 传入 `rest_frames`（双脚着地的 contact 帧） | 中：停走切换不跳 | 低 | 需标出每角色 contact 帧号 | `hd2d_character.gd:50-53,62-64` vs `hd2d_sprite_animator.gd:44-56`；`docs/architecture/hd2d.md:135（main）` |
| E6 | 移轴焦带跟随主角屏幕行（着色器已留 TODO），高档评估 `CameraAttributesPractical` 远模糊 | 中：焦点在主角的电影感 | 低 | 原生 DoF 仅 Forward+/Mobile | `hd2d_tilt_shift.gdshader:5-14`；`docs/architecture/hd2d.md:45-58（main）`；[Godot 文档 CameraAttributesPractical](https://docs.godotengine.org/en/stable/classes/class_cameraattributespractical.html) |
| E7 | 受光方式：加 Live A Live 式"原色/受光"混合 uniform（或改 `shaded = false` + `modulate` 由光照预设驱动） | 中：调色板不被整体压暗，夜晚仍能变色 | 低–中（需自定义材质，失去内建 billboard 要自己写 `vertex()`） | 自定义着色器后 `modulate` 需 `ALBEDO *= COLOR.rgb` | `hd2d_billboard.gd:15`；[GameMakers](https://gamemakers.jp/article/2023_02_21_30973)；[Godot 论坛 74562](https://forum.godotengine.org/t/apply-shader-to-sprite3d-solved/74562) → **决策 D4** |
| E8 | 视图层按行走相位加小幅 y 起伏（"降 1、降 1、升 2"比例） | 中：重量感 | 低 | 与素材内已画的起伏叠加会过量，需二选一 | `hd2d_city_view.gd:124-125,296-299`；[Slynyrd](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation) |
| E9 | 精灵世界位置按 1/64 m 取整（与镜头焦点同一网格）；评估镜头距离使精灵纹素在焦点平面接近整数屏幕像素 | 中：消除行走时像素游动与边缘闪烁 | 低（取整）/ 中（改镜头距离会动 #338 构图） | 取整后低速移动会一格一格跳 | `hd2d_camera_rig.gd:81-85`、`hd2d_city_view.gd:298`；[Godot 4.4 物理插值](https://docs.godotengine.org/en/4.4/tutorials/physics/interpolation/using_physics_interpolation.html) |
| E10 | 建筑投影落在人物上的处理：人物材质降低接收阴影强度或只接收柔化阴影 | 低–中：避免阴影在人物上切直线 | 低 | 与 E2 同一套 bias/blur 参数一起调 | `hd2d_occluder_fade.gdshader:3-7` |
| E11 | 法线精灵：改 `QuadMesh` + 自定义着色器，读每帧 `_n.png`，用 `NORMAL_MAP`/`hint_normal` 正确解码 | **高**（体积明暗，最接近"站进场景"） | **高**（引擎 + 素材两侧，放弃 `Sprite3D` 便利） | 社区模板有法线解码疑点；美术量翻倍 | [Godot 论坛 79106](https://forum.godotengine.org/t/3d-sprites-normal-mapping/79106)；[Godot Shaders](https://godotshaders.com/shader/sprite3d-normal-maps-billboard/)；[80.lv Dead Cells](https://80.lv/articles/case-study-dead-cells-character-art-pipeline/) → **决策 D4 选项 C** |

### （b）精灵素材侧

| 序 | 改动 | 预期视觉收益 | 成本 | 风险 | 依据 |
|---|---|---|---|---|---|
| A1 | 主角 idle 补到 2–4 帧（4 方向 × 6 人），第 0 帧 = 走路 contact 姿势，呼吸起伏按偏置节奏 | **高**（配合 E4） | 中 | 视频抽帧路线做小幅循环动作要按 Kling/pixie.haus 的约束 | `index.json` idle `frames: 1`；[Slynyrd](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation)；[Kling](https://kling.ai/topics/animate-pixel-art-ai) |
| A2 | 统一步幅/步频规范：逐角色量出每循环前进像素，重写 `distance_per_cycle_px`（主角 26–40 不等、NPC 缺失），目标接近 Williams "自然走"的每秒 2–3 步 | 中–高：步频一致、不再"腿动得像跑" | 低–中 | 若素材步幅天生过短，只能重出帧 | `index.json`；`manifest.json` 的 `distance_per_cycle_px`；[Monmouth](https://animation.monmouth.edu/instruct/?p=351)；[Leadwerks](https://www.leadwerks.com/community/blogs/entry/43-moving-without-foot-sliding) |
| A3 | NPC idle 真做 4 张不同图，加头发/衣物次级运动（只在第 2、4 帧变化） | 中 | 中（54 套 × 1 方向，站位人物只需朝下） | 需保持 ≤64 色与描边规格 | `south_europe/manifest.json` a,b,b,a；`docs/art/hd2d-city.md:213,215（main）`；[Slynyrd](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation) |
| A4 | 走路帧内起伏统一曲线（"降 1、降 1、升 2"按 95 px 身高放大，像素数需试）；或改由 E8 在引擎做、素材不画 | 中 | 中（主角视频抽帧难控、NPC PixelLab 生成后手修） | 与 E8 二选一 | `docs/art/hd2d-city.md:219（main）`；[Slynyrd](https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation) |
| A5 | 按真实俯角（40–48°）重渲 NPC Blender 姿势底图并重绘 | 中–高：人物透视与 44° 建筑一致，不再"更矮更扁" | 高（9 区 × 6 角色全部重走 Qwen→PixelLab 链；主角非 Blender 来源需另议） | 重绘一致性再次经受 Qwen/PixelLab 漂移 | `docs/art/hd2d-city.md:221-225（main）`、`npc3d.py:1-33` → **决策 D3** |
| A6 | 配色规则：若维持 `shaded = true`，白色压灰、轮廓最暗色不用纯黑；后腿暗一色阶、远肩压低 1 px | 低–中：防过曝、分出前后腿 | 中（手修） | 色板 ≤64 色约束 | [NDW](https://www.ndw.jp/trianglestrategy_pixelart-interview)；[Flowlab 论坛](https://community.flowlab.io/t/i-can-not-make-good-leg-movement-for-my-walk-cycle/41890) |
| A7 | 起步/停步/转向过渡帧 | 低–中 | 高 | 规格已允许"以后按需补充" | `docs/architecture/hd2d.md:135（main）` |
| A8 | 每帧法线图（Blender 底图可同时输出；视频抽帧来源需用 Laigter 估算） | **高**（配合 E11） | **高** | 主角路线无 3D 源，法线只能估算 | [80.lv](https://80.lv/articles/case-study-dead-cells-character-art-pipeline/)；[Laigter](https://azagaya.itch.io/laigter/comments?before=51) → **决策 D4 选项 C** |
| A9 | 按歧路旅人密度重做全部人物素材 | 不确定（见 D2） | **极高** | 与建筑 64 px/m 密度、"1 格 = 1 米"决策冲突 | → **决策 D2** |

### 需要业主拍板的决策

**决策 D1 —— 影子方案。** 选项 A：只做接触椭圆影（E1），不开真投影；最便宜、所有渲染器可用、与"公告板后仰"兼容，但影子不随太阳方向变化。选项 B：只开 `Sprite3D` 真投影（E2）；方向与建筑一致，但竖直人形在 -52° 太阳下是斜拉剪影，且需验证 4.7 的阴影缓存 bug 与几十个 NPC 的性能。选项 C（笔记推荐，推断）：真投影 + `shadow_blur` 柔化 + 很淡的接触影；观感最接近歧路旅人"真投影 + 柔边"，成本是 A+B 之和。无论选哪个，E1 都可先上线作为保底。

**决策 D2 —— 精灵密度。** 选项 A：保留 128×128 画布、64 像素/米、95 px 身高；与 6 主角、54 NPC 的现有素材和建筑贴图密度一致，所有改进在此基础上做。选项 B：按歧路旅人密度重做（身体约 18×32 至 32–48 px 量级）；像素颗粒更粗、更"SFC 后期"，但本作 1 格 = 1 米、建筑 64 px/m 的密度基准会与人物脱节，需同时重定尺度（歧路旅人靠两头身小人 + 缩小房子 + 室外 1/2 比例解决），等于推翻已定的城市尺度决策。选项 C：保留密度，只调头身比与身高（歧路旅人 II 的做法是把角色画高而不改脸部密度）；成本仍是全部重出。笔记明确指出"场景道具比例比精灵分辩率更要紧"，建议默认选 A，密度不是纸片感的主因。

**决策 D3 —— NPC 底图俯角。** 选项 A：维持 15° 底图不动，接受人物在 44° 镜头下被压扁约 28%，靠影子与动画补救。选项 B：按 40–48° 重渲底图并重绘 NPC（A5）；透视一致，但 54 套素材全部重走生成链，主角（视频来源）需另议。选项 C：素材不动，让公告板绕 X 后仰接近镜头俯角（像船台贴花"后仰 44°"的做法，`docs/validation/hd2d-region-props/README.md:36`）并调整脚底锚点；像素高度不再被压，但真投影会按后仰平面计算而变长错位，所以 C 只能配 D1 的选项 A。

**决策 D4 —— 精灵受光方式。** 选项 A：维持 `shaded = true`，素材侧白色压灰、轮廓避纯黑（A6），加"原色/受光"混合 uniform（E7）；最小改动。选项 B：改 `shaded = false` + `modulate` 由光照预设驱动（SimpleHD2D 做法）；调色板最稳，昼夜只做整体色温，人物不再被方向光压暗，也不再接收建筑阴影。选项 C：法线精灵（E11 + A8）；唯一能给人物体积明暗的方案，Dead Cells 验证过，但要放弃 `Sprite3D`、素材量翻倍，主角视频来源的法线只能估算。建议先做 A 或 B 看效果，C 留到前两梯队验收之后。

### 现状截图（供美术总监查看）

| 内容 | 路径 |
|---|---|
| 引擎街景，含主角 + NPC，1920×1080（人物脚下无影子的直接证据） | `art_source/hd2d/npc/preview_south_europe_in_lisbon_street.png`、`art_source/hd2d/npc/preview_south_europe_in_lisbon_harbor.png` |
| NPC 走路 GIF（8 帧） | `art_source/hd2d/npc/preview_south_europe_walk.gif`（1024×512）、`art_source/hd2d/npc/preview_south_europe_walk_compare.gif`（768×414） |
| NPC 联系表 | `art_source/hd2d/npc/preview_all_regions.png`（1070×1440）、`art_source/hd2d/npc/preview_{区}_sheet.png` |
| 城市视图整屏截图（疑似含主角，未逐张核对是否拍到行走帧） | `nk2-docs-validation/c4-r1/port_42_street.png`、`port_57_street.png`、`port_84_street.png`；`nk2-docs-validation/c4-r2/port_42_street.png`、`port_57_street.png`、`port_88_street.png`；`nk2-docs-validation/c3-materials/port_27_high.png`、`port_27_high_night.png`、`port_2_high.png`；`nk2-docs-validation/c5-r4/japan.png`、`china.png`、`india.png`；`nk2-docs-validation/city-sidebar/port_sidebar_hd2d_1920x1080.png` |
| 用户评"纸片感"的烟囱对比图（非人物，同一现象） | `nk2-docs-validation/c4-chimney/six_regions_compare.png`、`nk2-docs-validation/c4-chimney/lowpoly_compare.png` |
| 单挑视图（有程序脚影，可作对照） | `nk2-docs-validation/duel-px-joao/scene_a.png`、`nk2-docs-validation/duel-px-joao/attack_1.gif` |
| 原始素材帧 | `content/art/hd2d/characters/{joao,…}/walk/down/frame_000.png`；`content/art/hd2d/npc/south_europe/walker_a/walk/down/frame_000.png` |

## 结论

这项研究改变了问题的提法：本作与歧路旅人的差距不在"精灵做得不够立体"，而在"场景没有把精灵当作实体来对待"。歧路旅人的人物比本作更小、更少方向、同样是整帧逐帧的平面图；它之所以站得住，是因为引擎给了它影子、让它和建筑吃同一组光、把它放进收窄视角与浅景深的微缩尺度里。本作把这些上下文做了一半——有雾、有辉光、有移轴、有方向光——却偏偏漏掉了与人物直接相关的两件：影子和焦点。再加上一套只按距离推进、静止即停摆的动画驱动，人物自然读作"贴在地上的纸"。因此改进的正确顺序是先花最少的工程量把影子、呼吸、相位、焦带补齐（E1–E6 全部是低成本代码改动，且 E1 有现成实现），用实机截图与 `preview_south_europe_in_lisbon_street.png` 并排比，再决定是否值得为透视一致性重出 NPC 底图、为体积明暗上法线精灵。

还有两点对后续美术派单有实际含义。第一，本作的"1 格 = 1 米、64 像素/米"是一个比歧路旅人更写实的尺度基准，歧路旅人靠两头身小人和缩小的房子换取"2D 游戏味"；这意味着即使把影子和动画都做对，本作的人物也会比歧路旅人更像"真人比例的小像素人站在等比建筑旁"，这是尺度决策带来的风格差异而不是缺陷，业主应有意识地接受或推翻它（D2）。第二，所有素材侧改动都应先在引擎侧把动画驱动修到位再做——在路人只播半循环、停步不落帧的驱动上，再好的 8 帧走路也看不出来；反过来，`distance_per_cycle_px`、contact 帧号、每帧时长这三个数据字段一旦纳入 `index.json` 规范，之后无论走视频抽帧、Blender 渲染还是 PixelLab 哪条生成路线，产出都能直接被引擎正确播放。

## 决策记录（2026-10-24，用户拍板）

对比图由 `art_source/hd2d/npc3d_pilot/walk_decision_mock.py` 用现状截图合成（不是引擎实拍），存于 `docs/art/hd2d-character-walk/D1–D4.png`。

| 决策 | 选定 | 含义 |
|---|---|---|
| D1 影子 | **C 真投影 + 淡接触影** | E1 接触影先上（复用单挑 `_blob_shadow()`），E2 实机核对并打开 `Sprite3D` 真投影，两者叠加时接触影调淡 |
| D2 精灵密度 | **A 保留现密度** | 128 画布、64 像素/米、身高约 95 像素不变；A9 作废 |
| D3 NPC 底图俯角 | **A 维持 15°** | 素材不动，靠影子与动画补救；A5 搁置，等 E1–E6 上线后再看是否仍需重渲 |
| D4 精灵受光 | **A 维持受光** | 维持 `shaded = true`，加 E7 的"原色/受光"混合参数；素材侧按 A6 白色压灰、轮廓避纯黑；E11/A8 法线精灵不做 |

![](hd2d-character-walk/D1.png)
![](hd2d-character-walk/D2.png)
![](hd2d-character-walk/D3.png)
![](hd2d-character-walk/D4.png)

### 由此确定的工作顺序

- 引擎侧（主导）：E1 接触影 → E2 真投影实机核对与打开 → E3 NPC 走路相位修复 → E4 时间驱动待机 → E5 停步落帧 → E6 移轴焦带跟主角 → E7 受光混合参数 → E9 位置取整。
- 素材侧（美术）：A2 逐角色量步幅、补 NPC 的 `distance_per_cycle_px` → A1 主角 idle 补帧 → A3 NPC idle 真做 4 张 → A6 配色规则。

## 决策记录（2026-10-24，用户拍板）

D1–D4 的对比图由 `art_source/hd2d/npc3d_pilot/walk_decision_mock.py` 用现状截图合成（不是引擎实拍），存于 `docs/art/hd2d-character-walk/D1–D4.png`。

| 决策 | 选定 | 含义 |
|---|---|---|
| D1 影子 | **C 真投影 + 淡接触影** | E1 接触影先上（复用单挑 `_blob_shadow()`），E2 实机核对并打开 `Sprite3D` 真投影，两者叠加时接触影调淡 |
| D2 精灵密度 | **A 保留现密度** | 128 画布、64 像素/米、身高约 95 像素不变；A9 作废 |
| D3 NPC 底图俯角 | **B 按 44° 重渲底图重做**（先选 A，看过试产对比后改选 B） | 全部 NPC 底图改按游玩镜头 44° 渲染并重绘（A5 提到素材侧第一位）；走路帧批量生产走本地路线，不用 PixelLab（额度限制） |
| D4 精灵受光 | **A 维持受光** | 维持 `shaded = true`，加 E7 的"原色/受光"混合参数；素材侧按 A6 白色压灰、轮廓避纯黑；E11/A8 法线精灵不做 |

![](hd2d-character-walk/D1.png)
![](hd2d-character-walk/D2.png)
![](hd2d-character-walk/D3.png)
![](hd2d-character-walk/D4.png)

### D3 试产：南欧 walker_a 按 44° 重做与 15° 成品对比

做法与现有生产链相同，只改底图俯角：`npc3d.py --pitch 44 --scale 1.05 --res 1024` 渲待机 3 向（`art_source/hd2d/npc/pose44/`）→ Qwen 重绘（作业 `tools/art/comfyui/jobs/npc_south_europe_pitch44.json`，种子同成品 8710，提示词加了"保持 45° 俯视视角"，重绘在 `redraw44/`）→ `build_pitch44.py` 用生产脚本处理 → 走路左、正两向用 PixelLab 以 44° 待机成品帧生成（`pixellab44/`，4 次额度，仅试产）→ `compare_pitch44.py` 出对比。成品在 `art_source/hd2d/npc/out44/`，不进 `content/`。

![](hd2d-character-walk/pitch44/compare_sheet.png)

动图：`pitch44/walk_scene.gif`（街景原尺寸并排朝镜头走）、`pitch44/walk_left_4x.gif`、`pitch44/walk_down_4x.gif`。

观察：44° 版能看到头顶与肩，身体更短，与 44° 镜头下的建筑透视一致；15° 版在同一画面里像贴在地上的正视图。PixelLab 生成的 44° 侧走有一帧眯眼。

**本地走路路线（第三行"44° 本地"，用户要求省 PixelLab 额度后加做）**：Blender 44° 走路底图 → Qwen 写法 A 逐帧重绘 → `build_pitch44.py --local` 处理，成品在 `art_source/hd2d/npc/out44_local/`。过程中修了人偶两处问题：膝关节原来是反关节（小腿绕 x 取负值，用户 2026-10-24 指出），已改正；髋、膝、肘加了关节球，大腿小腿转动时不露缝。侧面走路新增 `--side-stride`（膝弯 45°、只在摆腿经过支撑腿时弯到最大、不晃身），正面沿用 `--big-stride`。
- 失败的做法：以同角色的 44° 待机重绘当参考图（无论放图 1 还是图 2），Qwen 都照抄待机站姿、背景变成杂纹（`npc_south_europe_pitch44_walk.json` 的 `walkb_*` 试样）。
- 可用的做法：写法 A（图 1 底图姿势、图 2 若昂画风、文字描述服装，加"保持 45° 俯视"）。偶发问题：侧走后半段脸转向镜头、正面后几帧照抄人偶的黑点眼睛；换种子并加强措辞补绘可修（`npc_south_europe_pitch44_walk_r.json`、`_r2.json`，左向 4–7 帧取 8720、正面 5–7 帧取 8721）。批量时每帧出 2 个种子再挑。
- 成本：每个路人待机 3 + 走路 16 张 Qwen 出图，约 5 分钟独占 GPU，无外部额度。

### 由此确定的工作顺序

- 引擎侧（主导）：E1 接触影 → E2 真投影实机核对与打开 → E3 NPC 走路相位修复 → E4 时间驱动待机 → E5 停步落帧 → E6 移轴焦带跟主角 → E7 受光混合参数 → E9 位置取整。
- 素材侧（美术）：A5 全部 NPC 按 44° 重做（底图 → Qwen 待机 → 走路用本地路线：先试 Blender 44° 大步幅走路底图 + 以 44° 待机成品为角色参考的 Qwen 逐帧重绘，与 WALK8 像素合成对比后定）→ A2 逐角色量步幅、写 `distance_per_cycle_px` → A1 主角 idle 补帧 → A3 NPC idle 真做 4 张 → A6 配色规则。主角 6 人是视频来源、没有 3D 底图，俯角问题另议。
