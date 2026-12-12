# HD-2D 技术方案

依据：方向决策 D1（忠实 2D 与 HD-2D 两套并存）、DEC-HD2D-EARLY（HD-2D 从一开始纳入技术设计）、[多平台](platforms.md)。

**2026-11-20 起（规划 C1 第二步）：忠实 2D 视图（`views/classic/` 与 4 个 classic 阶段场景）和像素皮肤 b 已删除，表现层只有 HD-2D 一套。** 下文凡提到“两套实现”“classic”“`--view=classic`”的地方是当时的设计记录；`ViewSet` 现在恒为 hd2d，旧参数 `--view=classic` 忽略并记诊断 `view.option_retired`。

**2026-10-17 起（DEC-ART-RELEASE）：首发版本只用 HD-2D 与新制作的现代美术。** `views/hd2d/` 与 M5、M6 并行实现，M7、M8 发布前覆盖全部场景；`views/classic/` 只作为内部调试与规则验收的基线，不进发布包。下面的技术决定继续有效。

下面这些技术决定从第一天起生效，使忠实 2D 版的代码不需要为 HD-2D 返工。

## 1. 定位

| 项目 | 内容 |
|---|---|
| 画面构成 | 3D 场景（地形、建筑、海面）承载 2D 像素精灵（人物）与低模 3D 船模（用户 2026-10-20 定），配合现代光影与后处理（光照与阴影、泛光、景深或移轴、雾、水面） |
| 不做 | 人物的 3D 模型；任何改变规则结果的表现（D1）。船只改用 3D 船模，约定见下文“船模约定” |
| 覆盖范围 | 城市、海上（世界地图）、海战、单挑、剧情演出；标题与结局可做专门演出 |
| 共用部分 | 全部 `core/`；`Interaction` 协议；菜单、对话框、输入、文本、音频 |
| 切换 | 不再切换：忠实 2D 视图已在 C1 第二步删除（2026-11-20） |

## 2. 渲染器

| 平台 | 渲染方式 | 用途 |
|---|---|---|
| Windows、macOS | Forward+ | HD-2D 完整效果 |
| Android、iOS | Mobile | HD-2D 移动画质 |
| 老旧安卓（不支持 Vulkan） | Compatibility | HD-2D 低档（忠实 2D 已删，移动版上线前重议） |

- 用 Godot 项目设置的分平台渲染方式（`rendering/renderer/rendering_method` 与 `.mobile`）配置，不在代码里切换。
- HD-2D 用到的每个效果，必须在 Mobile 渲染器下有实现或有更便宜的替代（例如用自定义屏幕着色器做移轴模糊，代替原生景深）。效果清单见下表；本轮只证明 Windows 桌面两条渲染路径可用，手机性能仍需真机验收。

T13（#18）验证清单：

|效果|Forward+|Mobile|低成本替代与边界|
|---|---|---|---|
|公告板像素精灵、scissor/hash|已实现；Windows两种模式基准|已实现；Windows强制Mobile冒烟|默认scissor；hash留作边缘选择，不承诺所有GPU代价|
|昼夜色表与方向光|已实现|已实现|读取真实palette_select；降低环境亮度不替代色表|
|阴影|中/高开启|同一开关，桌面Mobile冒烟|低档关闭；移动真机待测|
|泛光|高档使用Environment glow|高档屏幕模糊亮区叠加替代|低/中关闭；替代不是原生HDR泛光|
|移轴|高档屏幕mipmap模糊|同一屏幕着色器|低/中关闭；不依赖原生景深|
|水面|网格顶点波动与着色器|同一实现，桌面Mobile冒烟|未用屏幕反射/折射，不要求昂贵反射缓冲|
|雨、雾|CPU粒子雨、普通深度雾|同一实现|低档400滴且无雾；不使用体积雾|

完整参数、原始结果摘要和未测平台见 [T13报告](../reports/hd2d-spike.md)。

### 后处理视觉要求（2026-10-16 用户提出，M9 正式场景必须落实）

HD-2D 的高级感主要来自后处理。正式场景统一用 `WorldEnvironment`（配合 `CameraAttributes`）配置，至少包括：

| 效果 | 目的 | 桌面 Forward+ | 移动端 Mobile |
|---|---|---|---|
| 辉光（Glow/Bloom） | 灯火、窗光、水面高光有散发感 | Environment glow | 屏幕亮区模糊叠加（T13 已验证） |
| 景深（Depth of Field） | 焦点对准主角，远景和近景模糊，形成电影感 | `CameraAttributes` 原生景深，焦点随主角 | 移轴屏幕着色器（T13 已验证），焦带对准主角所在行 |
| 雾（Fog） | 拉开空间纵深 | 深度雾；体积雾在桌面高档实测后再决定 | 深度雾 |

- 桌面原生景深在 T13 中还没有测，M9 开工时先补测性能，再定是否在高档使用；移动端用移轴替代。
- 三项都受画质档位控制（§7），低档可以关闭，但默认档位应开启，否则达不到 HD-2D 的观感。
- 每个场景的后处理参数（辉光强度与阈值、焦距、雾密度与颜色）放在 `content/hd2d/` 的场景描述中，不写在代码里，方便美术逐场景调整。

## 3. 视图抽象

```
game/
  ui/              共用：菜单、对话框、输入框、信息面板（CanvasLayer，叠加在任何视图之上）
  interaction/     GameInteraction：把 city_input、sea_input、battle_input、pick_on_map 转给当前视图
  views/
    common/        视图接口
    hd2d/          HD-2D 实现
```

每类场景一个视图接口（C1 之后只剩 hd2d 实现）：

```gdscript
class_name CityViewBase extends Node
func enter(port_id: int, walk: CityWalkState) -> void   # 搭建场景
func play_step(from: Vector2i, to: Vector2i, dir: int) -> void   # 协程：播放一步移动动画
func pick_cell(screen_pos: Vector2) -> Vector2i         # 触屏/鼠标点选 → 逻辑格子；无效返回 (-1, -1)
func focus_on(cell: Vector2i) -> void
func leave() -> void
```

同类接口：`SeaViewBase`、`BattleViewBase`、`DuelViewBase`、剧情演出层 `StoryPresenterBase`（#204 取代空的 `EventStageBase`，接口见 [剧情演出层](../story/presentation-format.md)）。接口方法在 K15 的 PR-1 中定稿。

规则：
- 视图只读游戏状态、只播放动画，不修改状态，不做规则判断。
- 视图之间不共享场景树内部节点；`GameInteraction` 只通过视图接口说话。
- 忠实 2D 版（M4 起）就按这个结构写。即使当时只有 `classic/` 一套实现，也不得把画面逻辑写进 `GameInteraction` 或 UI。

## 4. 坐标与空间

- **逻辑坐标只有一套**：城市用格子坐标，世界地图用原版整数坐标，海战用战斗格坐标，全部来自 `core/`。
- 视图负责把逻辑坐标映射到画面：
  - classic：格子 → 像素。
  - hd2d：格子 → 3D 位置（x, 高度, z）。高度来自 §5 的图块映射表。
- 两套视图必须表达同一套通行性：HD-2D 场景中看起来能走的地方，逻辑上必须能走，反之亦然；门、建筑入口在同一个格子上。HD-2D 场景生成工具从 `core` 用的同一份地图数据出发，不另建一套地图。
- 移动在逻辑上是一格一格的；视图之间的平滑插值只是动画。
- 视图只画 `core` 判定为可见的东西（未发现的地区、视野外的 NPC 舰队等），通过服务的只读查询（`list_visible_*`）获取。HD-2D 视野更宽时，也不得显示原版规则下玩家看不到的信息。

## 5. 美术资源分层

```
data/art/classic/      由原版素材生成（K03），不入库
content/art/hd2d/      新制作的 HD-2D 美术（项目自有资产，入库，大文件用 Git LFS）
content/art/shared/    两套画面共用的新美术，目前是对话立绘（入库，Git LFS）
content/hd2d/          HD-2D 场景描述：图块到 3D 方块的映射表、场景调整、灯光预设
art_source/            美术源档案：设定、母版、动作源帧、来源清单（入库，Git LFS；运行时不读取）
```

- **发布严格模式**（DEC-ART-RELEASE，#229 实现）：
  - `ArtResolver.strict` 打开时不读任何 classic 图像：请求 classic、或现代集里找不到时都返回 null，按 ID 逐项记 `Diagnostics.error(&"art.strict_missing")`，`strict_report()` 列出全部缺失（`reason` 为 `classic_forbidden` 或 `missing`）；导出包里另写引擎错误日志。hd2d 回退 shared 仍允许。
  - 开发、测试与调试导出默认关闭；发布导出由导出插件加 `art_release` 特性，运行时据此默认打开。
  - 导出：插件按 `content/art/export_manifest.json`（`tools/art/art_manifest.py` 生成，逐文件 SHA256）把现代美术原样打进包，四个预设都生效。**调试导出**（`--export-debug`）保留忠实 2D 所需的原版图像；**发布导出**（`--export-release`，或只导数据包的 `--export-pack`）排除 `data/images/` 全部与 `data/maps/` 下的 PNG，并改写包内 `data/manifest.json` 去掉这些条目。
  - 覆盖清单：`tools/art/release_inventory.json` 按稳定 ID 列出首发需要的素材，`tools/art/coverage.py` 统计已交付与缺失；`tools/art/export_check.py` 检查导出产物里的美术齐全、没有忠实 2D 用的原版图像目录（`data/images/` 等）。登记在 `content/art` 的原版派生素材按 DEC-ORIGINAL-ASSETS 视同现代美术，不受此限。
- **同一个稳定 ID 对应两套美术**：`ArtResolver.get(id: StringName, art_set: StringName) -> Resource`。查找顺序：所选美术套 → `shared` → `classic`。HD-2D 缺某个资源时回退到 classic 版本（像素精灵直接放进 3D 场景），这样 HD-2D 可以逐场景、逐资源地替换（只限开发与调试；发布严格模式不回退 classic，hd2d 视图也不主动请求 classic，见 §11.2）。美术 ID 用实体的稳定 key（如 `original:person:<id>`）加用途后缀，不用文件路径。
- **精灵规格**（DEC-ART-MODERN，2026-10-16 修订）：
  - 用 Sprite3D 做朝向镜头的公告板，最近邻过滤，alpha scissor 或 alpha hash 解决深度排序；可选法线贴图以接受光照。
  - **城市人物的俯角补偿**（2026-10-25 用户批准，五格对比中选第 5 种：接触影 + 投影 + 拉伸；对比见主导机器 `local/npc44-ingame/shading/compare.mp4` 与贴墙截图 `wall_compare.png`）：人物公告板仍只绕竖轴转，不后仰（后仰贴墙站时会插进背后的墙）；主绘制的竖直方向按 1 / cos(俯角) 拉伸，抵消 44° 素材竖立后再被俯角压扁一次（44° 时约 1.39 倍），影子按竖直原高投射。倍数由 `Hd2dCharacter` 按当前镜头逐帧计算，俯角变化的场景随之更新；cos 下限 0.2。开关为城市场景描述 `sprites.lean`（`stretch` 缺省，`off` 不补偿）。拉伸后人物站在门旁挂牌正下方时，牌板会挡住脸；挂牌因此单独以主角拉伸后的头部为圆心做小圆遮挡半透明（`Hd2dCityView.SIGN_FADE_HEAD_M`、`SIGN_FADE_RADIUS_METERS`，视深余量 0.3 米），站在门口旁边时不受影响（2026-10-25 主导定）。
  - **城市人物的像素画抗锯齿与像素对齐**（2026-10-25 主导定，用户反映路人走路时描边闪、发虚）：游戏镜头下每个贴图像素占 1.43（720p）到 2.15（1080p）个屏幕像素，最近邻取样时贴图像素轮流画成 1 或 2 个屏幕像素宽，人一动描边粗细就跳。人物材质改为：贴图像素内部取原色，只在交界处用 `fwidth` 做约 1 个屏幕像素宽的过渡（贴图线性过滤取样）；边缘仍按裁切阈值硬切（不用 alpha to coverage：实测会让人物半透明）；主绘制时把节点原点对齐到屏幕整像素。开关为城市场景描述 `sprites.pixel_aa`、`sprites.pixel_snap`（缺省都开），阴影绘制都不做。人物在屏幕上不足 1 倍（小窗口或拉远镜头）时描边仍会丢像素，见 #556。验收录像一律 1920×1080、默认镜头距离。（以上倍率是 18.5 米镜头时的数值，D 档见下文。）
  - **人物不受移轴模糊（用户 10-25 选定）**：城市场景描述 `post.sprite_sharp` 缺省开。视图每帧把主角与路人当前帧贴图及其在屏幕上的矩形交给移轴着色器，着色器按贴图 alpha（外扩约 1 个屏幕像素）只让人物本身不模糊，人物方框里的背景照常模糊。人物被屋顶等挡住时，挡在前面的那部分也按人物轮廓清晰（已知局限）。
  - HD-2D 人物像素密度 **64 像素/米**（`pixel_size = 1/64`），单帧画布 128×128，底边中心锚点，人物身高约 96 像素。占地与原版 32×32 帧相同（2 米 × 2 米）。同一场景内的新制作精灵统一用这个密度；回退到 classic 的原版精灵按 16 像素/米显示，同样占 2 米。
  - **城市镜头 D 档（用户 10-25 选定）**：
    - 来由：用户对比《歧路旅人》后觉得城市镜头太近（原镜头一屏约 5.4 个人高），在四档原型（0 档现状 18.5 米；A 档只拉远到 35.9 米；C 档 35.9 米并把人物贴图减半；D 档 27 米并把人物贴图减半）中选定 D 档。原型截图在主导机器 `local/city-scale/presets/`。
    - 镜头：俯角 44°、视野 24° 不变（改俯角要重做 44° 行走帧），距离 27 米（`scenes/city.json` 的 `camera.distance`），16:9 下横向约 20 格、一屏约 8 个人高。
    - 人物帧：城市人物（六主角与九区路人的待机、走路、跑步帧）在导出阶段减半为 **32 像素/米**，显存随之减半；单挑人物不变。减半后的帧是 64×64 加四周 1 像素透明边，画布 66×66（透明边防止线性过滤取样时贴图边缘卷入对边颜色）；锚点按像素中心换算 (x + 0.5) ÷ 2 − 0.5 再加边宽：(63.5, 112) → (32.5, 57)，着地下沿第 58 行。贴图密度经帧序列条目的 `pixels_per_meter` 交给 `Hd2dCharacter`（缺省与程序剪影按 64）。
    - 减半方法（`tools/hd2d/halve_city_sprites.py`，美术 10-25 建议的面积平均）：2×2 按预乘 alpha 求平均，四格里至少两格不透明（平均 alpha ≥ 127.5，鞋底行与下面透明行同格时不丢）算不透明；颜色量化回这一帧原图里出现过的颜色；再按清单描边色重画 1 像素内描边；最后加透明边。隔行取样会把剑、长矛这类斜细线打成断点，1 像素的眼睛逐帧随机丢失，走路时闪，所以不用。
    - 运动量：`distance_per_cycle_px`（以及 `advance()` 的像素数、表现速度的像素/秒）仍按**每米 64 个单位**计，是距离量，与贴图密度无关；清单数值不随减半改动。
    - 入库产线：美术按 64 像素/米出母版 → `check_npc.py` 对 64 母版检查（它按 128 画布编写）→ `halve_city_sprites.py` 原地减半并改写清单（画布、锚点、每米像素、sha256；已是 32 的清单跳过）→ 依次重跑 `tools/art/art_manifest.py`、`tools/hd2d/build_art_index.py`、`tools/hd2d/build_desc_index.py` 并各加 `--check` 核对 → 入库。`halve_city_sprites.py --check` 报告还有哪些清单未减半。
    - 贴图像素倍率（每个贴图像素占的屏幕像素，1080p 高档 / 720p 中档 / 720p 低档）：由 2.15 / 1.15 / 0.86 变为 2.94 / 1.57 / 1.18，各档描边都不丢。判据是 3D 渲染高度 ≥ 2 × 27 × tan 12° × 32 ≈ 368 像素；低档（3D 缩放 0.6）窗口高度低于约 613 像素时原本会丢。#556 起（2026-10-26 主导定）城市场景描述写 `camera.sprite_pixels_per_meter`（32），`Hd2dStage.render_scale()` 按镜头距离、竖向视野和窗口高度算出这条下限，低档缩放抬到刚好够（最高 1.0），窗口尺寸变化时重算；窗口矮到 368 像素以下时，即使缩放为 1 仍会丢，桌面版窗口下限另定。
    - 移轴随距离缩放：场景描述 `post.tilt_reference_distance` 给了基准距离（城市为 18.5 米）时，`Hd2dStage.configure` 把强度乘 基准 ÷ 距离，使模糊相对物体大小与原镜头一致；焦带乘 距离 ÷ 基准，拉远后多看到的建筑留在焦带里，上限 0.3（`TILT_BAND_MAX`）。D 档下强度 2.0 → 1.37，焦带 0.16 → 0.23。只在 configure 时算一次。
    - 不随距离调整的：遮挡淡出圈与挂牌淡出圈的半径以米计，屏幕上随人物同比例缩小。挂牌牌面（64×48 贴在 1.2 米宽的板上，约 53 像素/米）在 D 档 720p 中、低档每像素约 0.94、0.71 个屏幕像素，主导 10-25 定不调整。
  - Alpha 只有 0 与 255；每个角色一套共享色板，1 像素描边；不把脚下阴影画进图里，影子由引擎生成。
  - **动画按状态共享，不按帧号共享**：两套画面共用的是“方向 + 动作状态”（静止、行走、跑步……），由视图从 `core` 状态和输入节奏得出。每个美术套自行定义各状态的帧数与时长（HD-2D 用素材清单里的时序）。classic 套仍用原版四方向×双相位帧，帧号按 `CityWalkRules.hero_frame` 选取。
  - 跑步只是表现：只加快画面上的移动动画与输入节奏，逻辑仍按格移动，时间消耗等规则结果与原版相同（D1）。
  - **按距离驱动移动动画，匀速移动、等时长帧，允许轻微滑步**（2026-10-16 用户确认；同日修订两次：先按“保持 Q 版比例”改为支撑脚定位，后因逐帧前进量不均导致节奏忽快忽慢，改为本方案）：
    - **步长按 Q 版腿长定**：行走每步约 12–16 像素，跑步每步约 24–32 像素（允许双脚腾空）。`distance_per_cycle_px` 取使支撑脚滑动最小的整数（见下文），行走一般 20–40，跑步 40–72，**不强求整除一格**；引擎让循环相位在格与格之间连续累计，停下时落到最近的双脚着地帧，并在一帧内缓入格子中心。
    - **引擎驱动**：逻辑仍逐格移动。视图让精灵在世界中按表现速度**匀速**移动，按累计移动距离 d 选帧：帧号 = floor(d ÷ (`distance_per_cycle_px` ÷ 帧数)) mod 帧数，因此每帧显示时长相同。精灵画在 d 处（取整到像素），不再使用逐帧 `root_x`。
    - **循环距离的取法**：清单为每帧写 `stance_foot`（`left`/`right`/`none`，可按动作设计相位标注）和 `contact_x`（该帧支撑脚落在第 112 行的不透明像素的水平中点，取自最终像素；脚跟、中底、鞋尖轮流着地形成的自然滚动计入漂移；支撑脚在第 112 行没有像素的帧标 unknown，不参与计算，每个支撑段至少 2 帧可测）。工具在候选整数中选出使各支撑期内“`contact_x[i]` + i × 每帧前进量”的最大值与最小值之差最小的 `distance_per_cycle_px`。以上按朝右写；朝左时 x 取反。朝上、朝下两个方向只验收下面第 2、4、5 条。
    - **自动验收**：
      1. 按匀速合成后，每个支撑期内支撑脚接触点的世界 x 漂移 ≤ 6 像素（2026-10-17 用户决定由 ≤2 放宽，包含脚跟到脚尖的自然滚动；第 5 条步长对称不放宽）。按引擎实际绘制的整数像素位置计，即精灵位置取 floor(d + 0.5)；连续值只作诊断（2026-10-16 恩斯特样板评审裁定）；
      2. 支撑脚鞋底最底行 = 112，摆动脚不低于 112；
      3. 循环首尾衔接：末帧到首帧按同样规则计算也满足第 1 条；
      4. 头发、饰品、手臂允许 ±1 像素抖动，不计入滑步；
      5. **左右对称**：左、右两步的步长相差 ≤ 2 像素；对应相位的两帧（第 i 帧与第 i + 半循环帧）身体高度（以头顶或眼睛行计）相差 ≤ 1 像素。不满足时画面会像跛行。
      审计脚本输出以上各项的逐帧数值，不通过的帧列出帧号。
    - **允许的后处理**（不必重新生成，应尽量少改）：① 整帧整数纵向平移，幅度 ≤ 2 像素，且不得破坏第 5 条的高度对称；② 局部修鞋：只在 y ≥ 104 的鞋底与小腿区域，补齐或削去鞋底像素使着地鞋底落在 112，或把同一只鞋水平挪动 ≤ 2 像素以减小滑步；须沿用原色板与 1 像素描边，每帧附修改前后对比图与改动像素数。不再整条腿平移。超出以上范围的问题属于源动作缺陷，需要重新制作。
    - **预览**：移动预览按等时长帧制作，GIF 每帧延时不得低于 20 毫秒（浏览器会把 10 毫秒及以下的延时改成约 100 毫秒，造成假卡顿）；需要更细时间精度时改用 APNG 或网页画布预览。
    - **步频**由行走表现速度决定（每秒步数 = 速度（像素/秒）÷ 步长），在 M4 竖切片中按观感调整，行走步长 13 像素左右时建议 1–1.25 格/秒（每秒约 5–6 步）；不影响素材。
    - 停在格子上时落到最近的双脚着地帧，再切换到静止；起步、停步、转向的过渡帧以后按需补充。
    - 实装细节（hd2d-character-walk.md E3–E5、E9，2026-10-24）：
      - 停步：先在最近的双脚着地帧停 0.1 秒，再切 idle。着地帧取帧序列条目的 `rest_frames`；没有时，偶数帧且不少于 4 帧的 walk、run 取首帧与半程帧。条目 `motion` 为 `as_drawn` 时照画的样子走：不加代码起伏，换帧完全跟位移、不受每秒循环上限。
      - 路人：走完一格后先在 walk 留一个格步的宽限期，期间来了下一步就接着累计相位；宽限期过了才停步。
      - idle：按时间轮帧，默认每帧 0.25 秒；条目可给 `frame_durations`（各帧秒数）。时钟乘动画速度，速度为 0 时不动。
      - 位置：补间中的人物位置按 1/64 米取整，和镜头焦点同一网格。
    - 城市人物的表现（hd2d-character-walk.md E1、E2、E6、E7；2026-10-24 用户决定 D1 真投影加淡接触影、D4 维持受光）：
      - 材质：人物换用 `hd2d_character_sprite.gdshader`，绕竖轴朝向主镜头；阴影绘制时也朝主镜头，所以影子是人物正面的剪影。
      - 受光：`unlit_mix` 份原色不受光，夜晚由光照预设的 `sprite_tint` 调色。
      - 投影与接触影：人物投影，脚下另挂一块淡椭圆接触影（复用单挑的 `blob_shadow`）。
      - 参数位置：都在 `scenes/city.json` 的 `sprites` 段；阳光阴影的 bias、blur 在 `shadow` 段。
      - 移轴焦带：对准主角身体所在的画面行，限在 0.2–0.8。
- **对话立绘**：两种画面模式都用新立绘取代原版小头像，放在 `content/art/shared/portraits/`；源图为 1024 像素，入库时按界面需要导出运行时尺寸。没有新立绘的人物回退原版 KAO 头像。
- **城市 3D 场景生成**：
  - 原版有 7 个图块组。为每组人工编写一张映射表 `content/hd2d/tileset_<n>.json`，写明每个图块的类别（海、地面、墙、屋顶、门……）、高度和 3D 部件。
  - `tools/hd2d/build_city_scenes.py` 结合港口地图生成基础 3D 布局。逐港修饰不另设覆盖目录（RC-321，2026-11-21 退役 `content/hd2d/ports/<港号>/`）：城市专属配置一律写在 `content/hd2d/city_props.json`（按地图号的 `map_rules`、`maps` 列表等），文化区归属写在 `content/hd2d/culture_regions.json`。
  - 101 张城市地图按图块组共享规则，量产成本可控。
- T13精灵实测规格（技术验证当时的规格，正式规格以上文 DEC-ART-MODERN 为准）：16像素/逻辑格（每格1米），人物使用原四方向×双相位帧，Sprite3D最近邻、可受光、默认alpha scissor。hash作为对照，不以本机结果推断移动端。程序船帆是32×32技术占位，非正式资源。暂存像素纹理保持无损；本轮未验证法线贴图和移动端有损压缩。
- 图块表格式定为 `tiles: [{id, category, height, part, note}]`，类别和高度为表现信息；通行与门始终从共用地图读取，建筑几何不能盖住通行的双脚格或入口。T13只手写图块组0，不推定其他组分类。
- **纹理压缩**：大面积 3D 纹理在移动端使用 ETC2/ASTC 压缩；像素精灵和界面保持无损，避免压缩伪影。

## 6. 画面比例、镜头与界面

- HD-2D 原生 16:9。其他比例以加宽或收窄视野适配，不留边；界面锚定安全区。
- 镜头：俯视倾斜的透视镜头，视野角较小，接近正交的观感。镜头参数按场景类型预设，玩家可在小范围内调整。原版设置中的“镜头”项（CA9）含义以研究为准，与 HD-2D 镜头调整分开处理。
- **城市取景限位**（2026-10-25 主导定，和原版城市窗口限位的做法一致）：镜头拉远后主角靠近地图边时，画面会露出地图外（130 张城市地图里，27 米镜头下左右最多露出 12.4 米、北 9.1 米、南 6.3 米，18.5 米时也有）。`Hd2dCameraRig.bounds` 给了地面范围时，镜头实际对准的点限制在“画面四角射向地面的交点都落在范围内”的区域：余量每次取景时按当前俯角、视野、距离和视口宽高比现算，宽屏也成立；范围比画面窄的方向取中线。城市视图把范围设为整张地图，窗口尺寸变化时重新取景。`focus` 仍记主角位置；移轴焦带、遮挡与挂牌淡出都按主角在屏幕上的实际位置，不受影响。主角靠边时不再居中。画面是梯形（27 米镜头下上沿左右各约 13.4 米、主角所在行约 10.2 米），130 港里多数港的可走格一直到地图边，只按四角限位会把贴边的主角推出画面，所以主角可见优先：主角要留在画面安全框里（主导 10-25 定：画面先扣掉界面占用——顶栏、右侧命令列，城市视图每次取景时从 `GameHud.reserved_rects()` 取——剩下的可用区四边各留 15%；某一边留这么多会让主角在地图中部没法居中时（如 4:3 窗口的右边），缩到刚好能居中，但至少留 5%；上沿按头部算，另留约 4.5 米地面当量；`Hd2dCameraRig.SAFE_FRACTION`、`SAFE_FRACTION_MIN`、`HEAD_GROUND_M`、`insets`；左右边按主角所在那一行的画面宽度。主角在地图中部时总是居中，限位只在贴边时起作用），两者冲突时画面边上露出一块地图外（四种窗口下最多约 12 米，多在右侧命令列底下）；城市地面平面因此向外各延伸 16 米（`Hd2dCityGround.APRON_M`），地图外取最近的边缘格，贴边的港内水面也同样外延（海面着色器 `clamp_outside` 取地图边的离岸距离，不在地图边出现深浅分界），看到的是边缘地面和海面的延续。GUT 锁住：四种窗口尺寸下，主角在地图中部时屏幕位置就是画面中心（1 像素内），走遍地图四边与四角时脚和头都在安全框里，安全框每边至少留界面占用加可用区的 5%。
- **界面两种布局**：
  - `classic`：按原版画面中的相对位置排布，作为可选的“原版版式”；不再固定 640×400、不留边（DEC-ART-MODERN）。
  - `modern`：按锚点排布，供 HD-2D 和移动端使用。
  - 同一套 UI 组件、同一套 `MenuSpec`，只是布局不同。
- 界面与文字按设备原生分辨率渲染，与 3D 画面的渲染分辨率无关；像素风格的界面元素按整数倍或像素平滑方式放大。

## 7. 性能预算与画质档位

| 目标 | HD-2D |
|---|---|
| 桌面 | 60 FPS（1080p/1440p，高画质） |
| 中端手机（约近三年主流机型） | 60 FPS（中画质） |
| 低端手机 | 30 FPS 下限（低画质） |

- 画质档位：低、中、高。档位开关阴影、景深或移轴、泛光、雾、3D 多重采样（只有高档开 2×），以及 3D 渲染分辨率比例；`PlatformServices.device_tier()` 给默认档位，玩家可改。
  - 方向光阴影图集：开阴影的中、高档用 2048²（引擎默认 4096²，`Hd2dStage.SHADOW_ATLAS`），2026-10-21 因海上高档显存超预算下调。
- T13采用整城地面一个网格、按高度分组的MultiMesh建筑；海岸一个MultiMesh。正式场景应按可见区分块合并，不采用逐格节点。
- 初始内容预算（工程门槛，不是已测容量）：每可见区不超过16个静态合并批次；1个带阴影方向光、0个实时局部阴影光；像素人物/船只先限32个可见实例；引擎报告的整机显存按档位限：桌面高档 384 MiB、中档 256 MiB，低档与移动 160 MiB（主导 2026-10-21 定；1080p 下高档的 2× MSAA 约占 100 MiB，中、低档不开 MSAA，见 `Hd2dStage.MSAA`）。超过预算必须附目标设备压力测试；T13只测单个主体精灵，不能把32写成实测上限。手机预算及中端60FPS目标待真机校准。
- 档位实际参数：低/中/高3D缩放0.6/0.8/1.0，阴影关/开/开，MSAA 关/关/2×，移轴与泛光关/关/开，海雾关/开/开，雨粒子400/1200/2500（粒子寿命1.2秒、发射范围比画面大，同屏可见只占一部分；海上视图实测，见 `Hd2dSeaQuality.RAIN`）。
- 每个 HD-2D 场景提交时附带性能基准数据（目标设备上的帧时间与显存），CI 每晚在基准场景上运行。

## 8. 时序

- HD-2D 的动画可能比原版长。流程只在玩家输入时继续，动画时长由视图决定，不影响规则。
- 文字与动画速度设置对两套视图都有效（DEC-PRESENT-TIME）。
- 菜单等待随机按等待计时单位计算（`UiPort`），与画面播放多久无关。

## 9. 技术验证（T13）

在 M1–M2 期间与地基工作并行完成，结论在 K15 开工（M4）前写回本文档。验证只为确认技术可行性与定下约束，代码与临时美术都不进入正式游戏。

| 项目 | 内容 |
|---|---|
| 城市 | 里斯本：用原版图块数据和一张手写的图块映射表生成 3D 场景；若昂精灵在其中按格行走（使用 `core` 的通行判定或其桩）；昼夜光照、泛光、移轴 |
| 海上 | 一小片世界地图：水面着色器、海岸、一艘船的精灵、天气（雨、雾） |
| 界面 | 共用菜单以 `modern` 布局叠加在 3D 场景上；触屏点选格子 |
| 平台 | Windows、macOS、一台中端安卓、一台 iPhone |
| 交付 | 报告：帧率、帧时间分布、显存、安装包增量；可用效果清单；渲染器与导入设置；场景预算；遇到的问题 |
| 约束 | 已冻结的里斯本 HD-2D 原型只作参考，不复用其代码（D3）；验证代码放在 `prototypes/hd2d_spike/`，不进入 `game/` |

### T13 本批次结论

独立工程位于 `prototypes/hd2d_spike/`，不连接正式业务、不复用冻结原型。Windows官方4.7.2标准版正式导出已通过：81次3D拾取往返、共用碰撞桩、步行动画、动画中拒绝切换、昼夜、2D/3D状态共享与场景边界切换；Forward+和桌面Mobile路径有冒烟记录。城市scissor/hash与海上三组均提供每档60秒可复跑基准，详见[T13报告](../reports/hd2d-spike.md)。§3签名无需修改。

Android/iPhone真机未测，macOS/iOS导出和macOS基准交Claude评审复核。鼠标与触屏使用同一路径，但未把鼠标验证算作触屏真机验收；不据RTX4090帧率承诺手机60FPS。正式美术、正常游戏可见性、完整K06和正式ArtResolver不在技术验证内。

## 10. 对各模块的要求汇总

| 模块 | 从一开始要做的事 |
|---|---|
| K03 | 城市地图导出时保留每格的图块编号与碰撞元数据，供 HD-2D 场景生成；资源清单支持多套美术 |
| K06、K07、K10、K12 | 对外提供可见实体的只读查询；逻辑坐标只用整数格子 |
| K15 | 视图抽象（§3）、UI 两种布局（§6）、`ArtResolver`、输入动作映射；忠实 2D 只是第一套视图实现 |
| K16 | 性能基准场景与每晚运行 |

## 11. 正式视图分批方案

DEC-HD2D-FIRST（2026-10-18）确认首发的城市、海上、海战、单挑全部用 HD-2D，`game/views/hd2d/` 成为 M7 的关键路径。本节把视图代码拆成可以逐个领取的批次；美术需求与稳定 ID 见 [hd2d-city.md](../art/hd2d-city.md)（H2）、[hd2d-sea.md](../art/hd2d-sea.md)（H3）、[hd2d-battle.md](../art/hd2d-battle.md)（H4），已登记进 `tools/art/release_inventory.json`。表现细节的用户决定见 DEC-HD2D-DETAILS（2026-10-18）。

### 11.1 现状与目标

- 现状：`game/scenes/{port,sea,battle,duel}.tscn` 直接绑定 `game/views/classic/*`。发布严格模式下 classic 读图全部返回 null，画面空白：
  - `city_view.gd:84` 读原版图块组贴图（`resolve_file`）；
  - `city_view.gd:101` 读主角原版帧，`:110` 读 NPC 原版帧（`resolve_indexed`）；
  - `sea_overlay.gd:105` 以 `&"classic"` 请求事件插图；
  - 海上、海战、单挑的 classic 画面本身是占位色块与三角形，不是可发布的画面。
- 目标：
  1. 发布导出（`art_release` 特性）**只实例化 hd2d 视图**，任何场景都不加载 `game/views/classic/` 的脚本，`ArtResolver.strict_report()` 在若昂切片全流程中为空；
  2. 开发与调试导出可以切回 classic 作规则验收基线，但 classic 不进发布路径；
  3. hd2d 视图只依赖 `game/views/common/` 的视图接口与共用件，不依赖 `game/views/classic/`。

### 11.2 目录与类结构

```
game/views/
  common/                       视图接口（已有）+ 两套视图共用、与画风无关的部件
    city_view_base.gd …         CityViewBase / SeaViewBase / BattleViewBase / DuelViewBase（已有，不改签名）
    view_set.gd                 ViewSet：按导出特性与调试开关决定 classic / hd2d，给出各阶段场景路径
    combat_overlay.gd           由 classic/combat_overlay.gd 迁来：海战与单挑的菜单、状态文字（界面层）
    battle_frame.gd             由 classic/battle_frame.gd 迁来：事件画面快照（与画风无关）
    battle_grid_navigation.gd   由 classic 迁来：手柄/键盘选格
    sea_overlay.gd              由 classic/sea_overlay.gd 迁来：海上文字与事件插图面板（插图改按稳定 ID 走 shared 集）
  hd2d/
    common/
      hd2d_stage.gd             Hd2dStage：3D 场景根节点；WorldEnvironment、CameraAttributes、画质档位（§7）
      hd2d_camera_rig.gd        Hd2dCameraRig：俯角、视野角、跟随与焦带（桌面景深 / 移动端移轴）
      hd2d_light_preset.gd      Hd2dLightPreset：palette_selection → hd2d:light:* LUT 与 content/hd2d/light_presets.json
      hd2d_billboard.gd         Hd2dBillboard：Sprite3D 公告板统一设置（最近邻、alpha scissor、pixel_size、锚点）
      hd2d_sprite_animator.gd   Hd2dSpriteAnimator：按距离驱动的帧选择（§5 防滑步规则）、状态 × 方向
      hd2d_picker.gd            Hd2dPicker：屏幕点 → 地平面射线 → 逻辑格（城市/海上方格、海战列错位六边格）
      hd2d_scene_desc.gd        读 content/hd2d/ 的场景描述（后处理参数、映射表、覆盖调整），带 SHA 校验
      hd2d_occluder_fade.gd     挡住主角的建筑半透明（已定，不剖切）
    city/
      hd2d_city_view.gd         Hd2dCityView extends CityViewBase
      city_chunk_builder.gd     图块映射表（按图块组）+ 文化区（按港）+ 地图 → 分块合并网格（MultiMesh / ArrayMesh）、贴花与道具
      city_side_framing.gd      剧情直接单挑用的侧视取景：在当前城市场景里取一段街道，给单挑视图使用
      city_actor_layer.gd       主角与 NPC 公告板；只读 CityWalkState
    sea/
      hd2d_sea_view.gd          Hd2dSeaView extends SeaViewBase
      world_terrain_chunker.gd  world.json → 地形区块网格、生物群系权重、海岸距离场
      hd2d_sea_fleet_layer.gd   list_visible_fleets → 每支舰队一艘 Hd2dSeaShip（旗舰船型、航向、国别旗色）
      hd2d_sea_ship.gd          一艘船：载入 3D 船模、按航向转向、旗帜着色；无船模时占位剪影
      sea_weather_fx.gd         暴风、雾、无风、夜的特效与 LUT 切换
      hd2d_port_marker_layer.gd 港口 logo 木板（挂牌徽标，用户已定）挂在区块上、夜灯；港名在靠近或点选时由界面层显示
    battle/
      hd2d_battle_view.gd       Hd2dBattleView extends BattleViewBase
      battle_hex_projection.gd  战斗格 ↔ 3D 位置（奇数列下移半格）
      battle_unit_layer.gd      list_visible_units → 3D 船模（复用 Hd2dSeaShip 的船模与约定，方向 d 见 V5）、识别环
      battle_fx_player.gd       combat.* 事件 → 特效序列；只播放，不改状态
      battle_fx_sheets.gd       特效缺图时的同规格程序序列帧
      battle_terrain.gd         战场海面与地表：复用海上区块着色器，几何贴图按战场格现算
      battle_shore_town.gd      岸上城镇：近岸陆地按散列摆低模房屋，用城市文化区材质
      battle_grid.gd            格子贴花（范围内格线、范围、路径、目标、光标），一个平面画完
    duel/
      hd2d_duel_view.gd         Hd2dDuelView extends DuelViewBase
      duel_stage.gd             舞台：海战接舷用甲板；剧情直接单挑借用 city_side_framing 的城市侧视取景
      duel_fighter_3d.gd        侧视人物公告板；combat.duel_round → attack_n / defend_n / hit
game/scenes/
  port.tscn sea.tscn battle.tscn duel.tscn            （保留，绑定 classic）
  hd2d/port.tscn hd2d/sea.tscn hd2d/battle.tscn hd2d/duel.tscn   （新增，绑定 hd2d）
```

- 场景选择集中在 `ViewSet`：`GameMain.switch_stage` 与 `CombatViewHost` 不再写死场景路径，改向 `ViewSet.scene_for(stage)` 取。规则：`art_release` 特性存在时恒为 hd2d，且不接受切换；否则默认 hd2d（对应视图批次落地后），命令行 `--view=classic` 或调试设置可以切到 classic。C1 第二步（2026-11-20）起恒为 hd2d，`--view=classic` 忽略并记诊断。
- 标题、结局、剧情演出层不在本节范围（H5），但同样经 `ViewSet` 取场景，避免以后再改入口。
- hd2d 视图实现 `common/` 里的基类全部方法；基类签名不改（T13 结论：§3 签名无需修改）。新增需要的查询走 `core` 服务的只读接口，不在视图里复制规则。
- 美术读取一律 `ArtResolver.resolve(id, &"hd2d")`（回退 shared）。**hd2d 视图里不得调用 `resolve_file`、`resolve_indexed` 或以 `&"classic"` 请求**，由静态检查保证（V0 验收第 4 条）。
- 缺图的开发期占位：非严格模式下，缺失的现代素材用程序生成的灰盒、纯色贴图与箭头占位，并 `Diagnostics.warn(&"view.hd2d_placeholder")`；严格模式下照常记 `art.strict_missing`。占位不读原版图像。占位警告只在真的用了占位时记（按占位键各记一次，例如缺图的挂牌、海战贴花与特效、甲板舞台、城市图块组映射表），视图进入时不再无条件记一条；缺失的素材 ID 另由 `ArtResolver` 记 `art.missing`。

### 11.3 若昂切片

每一批都先在若昂切片上跑通，再推广到全部内容：

| 场景 | 切片范围 | 依据 |
|---|---|---|
| 城市 | 里斯本（港 0）、塞维利亚（港 1）、休达（港 26），三港都是图块组 0 | `docs/validation/m4-b-route.md` |
| 海上 | 三港之间的伊比利亚南部与直布罗陀海峡 | `tests/scenarios/joao_loop_ceuta_seville.json` |
| 自然流程 | 新游戏 → 里斯本 → 出港 → 塞维利亚 → 存读档 | `tests/scenarios/joao_e2e_save_load_no_battle.json` |
| 海战、单挑 | 构造存档 | `tests/scenarios/joao_constructed_battle.json`、`joao_constructed_duel.json`（#137） |

### 11.4 批次

“无头”指 `godot --headless` 下运行的 GUT 与场景脚本；“截图”指 Codex 在 Windows 带窗口运行的截图证据（主导在 macOS 复核时也须先征得用户同意才带窗口渲染）。每批 PR 附严格模式报告（`strict_report()` 导出）与 `tools/art/coverage.py` 输出。

#### V0 视图切换与 HD-2D 基础件（无美术依赖）

- 内容：`ViewSet` 与四个 hd2d 场景骨架；`GameMain.switch_stage`、`CombatViewHost` 改经 `ViewSet` 取场景；把 `combat_overlay`、`battle_frame`、`battle_grid_navigation`、`sea_overlay` 从 classic 迁到 common（classic 继续引用新位置）；`sea_overlay` 的事件插图改按稳定 ID 请求 `&"shared"`；`hd2d/common/` 全部基础件（舞台、镜头、LUT 预设、公告板、动画器、拾取器、场景描述读取）；画质档位接 `PlatformServices.device_tier()`。
- 验收：
  1. 无头：模拟 `art_release` 特性时，PORT、SEA 阶段与 `combat.started`、`combat.duel_started` 实例化的都是 hd2d 视图，且整个运行期没有加载 `res://game/views/classic/` 下的脚本（检查已加载资源）；
  2. 无头：不带特性时默认场景与 `--view=classic` 切换都可用，现有 classic 相关测试全部通过；
  3. 无头：`Hd2dPicker` 对方格与列错位六边格做“格 → 屏幕 → 格”往返，视窗内全部格子一致；
  4. 静态检查（加进现有 lint 脚本）：`game/views/hd2d/` 下没有 `resolve_file`、`resolve_indexed`、`&"classic"`；
  5. 现有全量 GUT 通过。

- 实施状态（V0 PR）：以上内容已落地，见 [presentation.md](modules/presentation.md)「HD-2D V0 实施状态」。验收 1 由独立进程探针 `tests/game/hd2d_release_probe.gd` 检查（GUT 同进程里其他测试会先加载 classic，不能用已加载资源判断）；验收 3 在 `tests/game/test_hd2d_views.gd`。V0 的 hd2d 视图是占位几何，当时开发默认仍为 classic；2026-10-24 起（HD2D-36）开发默认与发布一致为 hd2d，`--view=classic` 可切回忠实 2D 调试；一个逻辑格暂按 1 米（场景描述 `cell_meters`），V1 与美术核对后定稿。

#### V1 城市视图：若昂切片（美术 C1）

- 内容：图块组 0 正式映射表 `content/hd2d/tileset_0.json`（字段见 [hd2d-city.md](../art/hd2d-city.md) 第 3 节，以 T13 手写表为起点，由主导核对）；`CityChunkBuilder`（按可见区分块合并，§7 预算）；`Hd2dCityView` 全部接口：`enter`、`play_step`（距离驱动动画，§5）、`pick_cell`、`focus_on`、`leave`、`request_input`、输入等待门；主角用 `hero_sprite`，NPC 用 `hd2d:npc:*`，设施门格挂 `hd2d:city:sign:*`；材质、贴花、地域道具、植被与 NPC 按港口文化区解析（`content/hd2d/culture_regions.json`，9 区）；LUT 随 `get_palette_selection()`；遮挡半透明。
- 验收：
  1. 无头：三港逐格检查通行一致——可走格与门格上没有盒体、道具或植被；门格位置与 `CityMapRules.door_at` 一致；
  2. 无头：严格模式下跑 `joao_e2e_save_load_no_battle.json` 的城市部分，`strict_report()` 中城市相关条目为空（C1 美术已入库时），流程摘要与 classic 运行逐字节相同（视图不影响规则）；
  3. 无头：`pick_cell` 对视窗内每个可见格往返一致，点击 NPC、门、道具所在格都返回正确的逻辑格；
  4. 截图：里斯本白天、夜晚，塞维利亚、休达白天，各附帧时间与显存（§7 档位中档）；
  5. 手柄、键盘、触屏（鼠标模拟）都能在里斯本走到每个设施门口。

- 实施状态（V1 第一步，主导 2026-10-20 派的六项）：已落地图块组 0 映射表 `content/hd2d/tileset_0.json`（T13 起点，高度改为米，船体与码头岸沿另分类，待主导对照原版核对）、按映射表生成城市几何（`Hd2dCityGeometry`：地面类画进逐格着色的地面贴图，立体类按类别与高度合批）、遮挡半透明（`hd2d_occluder_fade.gdshader`，主角周围屏幕圆内棋盘格丢弃，挂牌与人物不受影响）、设施铁架挂牌（`Hd2dCitySigns`，参数 `content/hd2d/city_signs.json`，图标 `hd2d:city:sign:*`）、#338 定稿游玩镜头（俯角 44°、视野角 24°、主角所在行横向 14 格）。验收 1 的通行一致检查覆盖图块组 0 全部 18 张地图（`tests/game/test_hd2d_v1.gd`）。
- 实施状态（V1 第二步）：主角用 `hero_sprite`（`ArtResolver.resolve_frames` 读帧序列，`content/art/hd2d/index.json` 由 `tools/hd2d/build_art_index.py` 生成）；NPC 按港口文化区请求 `hd2d:npc:{r}:{role}:*`（文化区表 `content/hd2d/culture_regions.json`），缺图退回剪影；`Hd2dCityGeometry` 按 16×16 格分块（CityChunkBuilder）。验收 2：严格模式下场景流程摘要与 classic 相同，`strict_report()` 只剩南欧 NPC 12 项（#295 未合并）；验收 4：里斯本、塞维利亚、休达中档截图；验收 5：里斯本建筑 0–10 均可走到。见 [V1 第二步验证记录](../validation/hd2d-v1b/README.md)。尚未做：文化区材质、贴花、道具、植被（等 C1 美术 #288、#324 合并）；城市几何仍是按类别着色的占位盒体。
- 实施状态（V1 第三步）：C1 南欧美术与 9 区城市 NPC 接入（#358）：映射表按类别给材质、顶面、贴花、植被键，按文化区解析；地面逐格平铺材质；立面贴花按离立面底行的行数换算墙面高度；门贴花只按共用地图的有效门位推导（设施 `door_gate`、其余 `door_house`）；门窗图块按原版地图上下文改正；树为竖轴公告板；光照 LUT 挂到 `Environment.adjustment_color_correction`。验收 2 的 `strict_report()` 为空。见 [V1 第三步验证记录](../validation/hd2d-v1c/README.md)。
- 实施状态（V1 第四步）：城市道具按 `content/hd2d/city_props.json` 的规则摆放（只放在人物不会站上的地面类格与码头岸沿顶上，按格散列取样并保持间隔）；遮挡半透明改为有序抖动渐变，无硬边；海战按海上选色接 LUT，单挑用昼预设接 LUT。验收 1 扩到道具与植被（图块组 0 全部 18 张地图），验收 3 补点选 NPC、门、道具所在格，验收 4 中档截图附帧时间与显存。见 [V1 第四步验证记录](../validation/hd2d-v1d/README.md)。尚未做：映射表里的图块道具 `cross`、`slipway`（缺美术，暂仍为盒体）。

#### V2 城市视图：全部 101 张地图（美术 C2–C5）

- 内容：图块组 1–6 映射表；文化区表覆盖全部 130 港（图块组 3 拆为新大陆、非洲、南洋）；`CitySideFraming`（给 V6 的剧情单挑用，城市视图不显示时也能单独搭建当前港的一段场景）；逐港修饰走 `city_props.json` 的 `map_rules` 等按地图号的配置（原定的覆盖目录 `content/hd2d/ports/<map>/` 已于 2026-11-21 退役，RC-321）；`tools/hd2d/` 下的映射表检查与全图预览工具（检查“可走格无几何”“每个用到的图块都有映射”）。
- 验收：
  1. 无头：130 港全部能 `enter` 并生成场景，无错误；逐图通行一致检查全部通过；每港都能解析出文化区，且该区的材质键齐全；
  2. 工具：7 张映射表覆盖每组实际用到的图块（组 0–6 分别为 235、230、229、234、167、182、151 个）；
  3. 截图：每个文化区至少一港白天、夜晚各一张，另交一张侧视取景截图；
  4. 性能：每组最大地图在中档下满足 §7 预算，附基准。

- 实施状态（V2-A 第一批）：映射表工具 `tools/hd2d/draft_tileset.py`（按地图上下文生成底稿，`--calibrate` 在组 0 上报告准确率）、`tile_context.py`（上下文拼图与门位统计）；图块组 1、2 底稿 `content/hd2d/tileset_1.json`、`tileset_2.json`（规则生成后人工改正，待主导核对）；通行一致检查扩到组 0–2 共 51 张地图，另检查全部城市地图都能建出几何。见 [V2-A 第一批验证记录](../validation/hd2d-v2a/README.md)。V2-B：剧情单挑的城市侧视取景 `Hd2dCitySideFraming`（`game/views/hd2d/city/hd2d_city_side_framing.gd`），见 [V2-B 验证记录](../validation/hd2d-v2b/README.md)；单挑视图在 V6 接入。第二批：图块组 3 底稿 `content/hd2d/tileset_3.json`（新大陆、非洲、东南亚与补给港共 68 个地图文件），通行一致检查扩到组 0–3 共 119 个地图文件，见 [V2-A 第二批验证记录](../validation/hd2d-v2a3/README.md)。第三批：图块组 4（中国）、5（日本）、6（印度）底稿 `tileset_4.json`–`tileset_6.json`，七组映射表齐全，通行一致检查覆盖全部 130 个城市地图文件，见 [V2-A 第三批验证记录](../validation/hd2d-v2a456/README.md)。

#### V3 海上视图：若昂切片（美术 S1）

- 内容：`WorldTerrainChunker`（区块网格、生物群系、海岸距离场，规则写在 `content/hd2d/world_biomes.json`）；水面着色器（由 T13 正式化，近岸色渐变、浪花线、风向浪）；`SeaFleetLayer`（只画 `list_visible_fleets()` 与玩家旗舰，航向 → 方位 `(6 − 3h) mod 24`，国别旗色）；`PortMarkerLayer`（档位读主导按原版港口数据定的 `content/hd2d/port_sizes.json`；港名在旗舰靠近或点选港口时由界面层显示）；`SeaWeatherFx`（暴风、雾、无风、夜；暴风镜头摇晃默认关闭，偏好里可开启）；`pick_cell`、`pick_on_map`、触屏目的地标记；`request_info` 与 `sea_overlay` 接入。
- 验收：
  1. 无头：严格模式下跑 `joao_loop_ceuta_seville.json` 的海上部分，海上相关 `strict_report()` 为空（S1 美术已入库时），流程摘要与 classic 相同；
  2. 无头：暴风、雾时舰队层为空；可见舰队集合与 `list_visible_fleets()` 逐帧一致（不多画视窗外舰队）；
  3. 无头：`pick_cell` 与 `pick_on_map` 往返一致；可航行判定只来自 `VoyageService`；
  4. 截图：切片航线白天、夜晚、暴风、雾四张，附帧时间与显存。
- 实施状态（V3 骨架）：`Hd2dSeaView` 由四层拼成，海图会话的正式模块已迁入 `game/views/hd2d/sea/runtime/`。
  - 地面 `Hd2dSeaGround`：有区块数据时用正式的 `Hd2dSeaTerrain`（区块流式加载）与 `Hd2dSeaSurface`（浪涌、航迹），没有时退回占位 `Hd2dSeaPlaceholderTerrain`；区块数据入库方式待定。
  - 天气 `Hd2dSeaWeatherFx`：雨、雨幕、闪电、雾层；雾天另由视图打开距离雾；暴风镜头摇晃默认关。
  - 舰队 `Hd2dSeaFleetLayer`：方位 `(6 − 3h) mod 24`。
  - 港口 `Hd2dPortMarkerLayer`：档位表待定；有区块地形时画挂牌徽标（见下条）。
  - core 新增只读 `WorldService.sea_weather()`；截图脚本 `tests/visual/capture_hd2d_sea.gd`（`--chunks` 指定区块目录）。
  - 见 [V3 骨架验证记录](../validation/hd2d-v3-skeleton/README.md)。
- 实施状态（迁自航行 demo，主导 2026-10-22）：
  - 光照按船所在处的地貌插值（HD2D-28）：`Hd2dSeaBiomeLight` 读全世界地貌权重场 `hd2d:sea:biome_w:{0..2}` 与 `sea.json` 的 `biome_light` 档案，每 0.5 秒按船位重算目标，每帧平滑靠过去；修正阳光、环境、背景色、曝光、饱和度、阳光强度、景深强度、逆光（视图的加色层与海面逆光色）与晴天距离雾，算法与航行 demo 的 `_env_apply` 相同。权重图缺失时不修正。
  - 港口徽标与夜灯：有区块地形时 `Hd2dPortMarkerLayer.attach_chunk` 把挂牌徽标 `hd2d:sea:port:plaque` 与暖色点光挂到区块节点下（随区块显示、环绕平移），光照预设为 night 时点亮（饱和橙色 #ff8c2a、柔和强度 2.5、半径 3 格，木板前沿左右另有两盏小灯笼；夜间 LUT 会把 3D 最亮处压成偏蓝的灰，所以另用 `Hd2dSeaPortGlow`（runtime/，demo 共用）在 3D 之后的 2D 层按港口屏幕位置叠一束柔和暖光（平台半径内均匀照亮整块木板徽标，使其偏暖、锚形清楚，外围柔和渐隐；加色强度 0.3，徽标不发白；用户 2026-10-22 要求柔光照亮整个图标、不要光圈），参数 `ports.night_light.halo`；用户 2026-10-22 要求夜里港口有明显暖光，demo 同步）。船停港时只改表现位置、不改逻辑坐标：船的 2×2 占地中心离徽标太近、会重叠时，`Hd2dPortMarkerLayer.berth` 在 4 格内找最近的可航行格（`MoveRules.passable`），且船与徽标互不重叠，船画在那里（旗舰与其他舰队都按此处理；用户 2026-10-22 要求船的模型不和港口重叠）。徽标样式与位置不变；占位地形仍用占位标记。
  - 目的地标记与选格光标（NAV-17）：`Hd2dSeaMarkers` 用 `hd2d:sea:marker:{destination,cursor}`（2 帧闪烁）；目的地为点海面寻路的终点，自动航行开启时为舰队目标格（`Fleet.target_x/target_y`），停航即隐藏。港名牌（NAV-17、HD2D-8）：`Hd2dSeaPortLabels` 在规则视窗内与被点选（目的地或选点光标 2 格内）的港口徽标上方画屏幕空间名牌，同屏最多 4 个、按离旗舰远近取，浓雾只显示被点选的港（暴风雨照平时规则，2026-11-21 对定稿 22 更正）；未知港为“？”，补给港改名后显示自定名；参数在 `sea.json` 的 `port_labels` 段，文字经界面层 `GameUi.label` 格式化。
  - 无输入步与点海面航行（NAV-8、NAV-18）：`request_input` 等待超过海上速度（CA6 `sea_delay`）× 0.1 秒仍无输入时交空命令，core 按原版当作无输入步（航向保持续航、锚泊过时、自动航行推进一步）；有输入提前结束，暂停时不计，`idle_steps` 可关。原版计时单位研究未定，每级 0.1 秒是临时映射，待定是否登记为产品差异。点规则选框（`sea_origin` 起 23×23）内的海面等于“打开任意点航行 + 选中这一格”，走 `AutoPilotFlow.destination`（Q4-A）；选框外不接受，不再用现代 BFS 逐格寻路。
  - 镜头跟随（HD2D-26、APP-16）：镜头对准规则视窗中心（`sea_origin` 起相对 11 格处），视窗由 core 的 `SeaViewRules.follow` 按海上移動值（CA9）留边距跟随旗舰；镜头偏移按一步一格的速度平滑靠向视窗中心。默认边距 0 时视窗与旗舰同步，画面与旗舰居中相同。
  - 载入遮罩：区块在旗舰处未载好时盖纯色（`loading` 段），载好后再留 3 帧。实际游玩进入海上时先见遮罩，地形与光照就绪后才揭幕。画面就绪后 `Hd2dSeaView` 发 `presentation_ready` 一次，并把 `presented` 置真（每次 `enter` 清零）；就绪指遮罩已揭、旗舰处区块已载好、地貌光照已靠到目标。截图与自动化要等它再拍，不能固定等帧数。海战、单挑叠层整屏盖住海上舞台期间（主视口 `disable_3d`，见 `Hd2dOverlayViewport.arrange`），视图释放全部区块（`Hd2dSeaTerrain.suspend`），叠层离开后按焦点重新载入，载好前盖着遮罩；`reload_ms` 记下重载耗时。共享网格与地表图集等共用纹理（`Hd2dSeaShared`，几 MiB）保留，不随区块释放。闪电时曝光倍数 `1 + 闪光量 × weather.flash_exposure`。
  - 镜头与画面和航行 demo 统一（用户 2026-10-20 第 5 版确认的航行镜头，2026-10-22 要求正式画面与 demo 一致）：俯角 55°、视野角 14°、按画面宽度取景 34 格（`Hd2dCameraRig` 新增 `keep_width`、`view_meters`）；海上专用光照预设在 `sea.json` 的 `lights` 段（覆盖 `light_presets.json` 同名键，含曝光 `exposure` 与是否投影 `shadows`）；高档用原生景深代替移轴（画面高度超过 `post.native_dof_max_height` 即 1200 像素时关，1440p 及以上不开）、SSAO、泛光屏幕混合、对比度 1.05、暗角；高档抗锯齿按 `post.antialias` 用 FXAA 代替 2× 多重采样（城市、海战仍用多重采样；见 DEC-SEA-HIGH-QUALITY）；树扇区运行时切成 8 格小块分别剔除（`Hd2dSeaChunk.TREE_SPLIT`）；阳光阴影两层；各天气距离雾按“系数 ÷ 镜头距离”；船随浪纵摇横摇。城市不传这些字段时行为不变。
  - 见 `tests/game/test_hd2d_sea_demo_port.gd`。

#### 船模约定（海上 V3/V4 与海战 V5 共用）

用户 2026-10-20 决定船只用 3D 船模，替代 PR #218 的 24 方位精灵。

- 文件：`content/art/hd2d/sea/ships/ship_{nn}.glb`（`{nn}` 两位数船型号 00–24），ID `original:ship_type:{n}:model`，登记在 `content/art/hd2d/sea/manifest.json`，经 `ArtResolver.resolve_model()` 读取。目录带 `.gdignore`，不经编辑器导入；运行时用 `GLTFDocument` 读原字节，打包为 `PackedScene` 缓存。glb 走 Git LFS。
- 朝向与尺度：船头朝模型 +X，船长 1 个模型单位，水线在 y=0。显示长度把 `length_m` 表里最短到最长的设计船长线性压到 `min_cells`–`max_cells` 格（用户 2026-10-22 定为 1.5–3.5 格：10 米轻木帆船 1.5 格、30 米 2.5 格、50 米大型轮船 3.5 格；起因是航行时船模整体偏小，要放大、保留大小差别；航行 demo 同值；只改海上视图，海战尺寸归海战视图）（场景描述 `content/hd2d/scenes/sea.json` 的 `ships` 段）。
- 航向：规则航向 h（0 为北、顺时针每 45°，+Z 为南）对应绕 Y 轴角度 `atan2(cos(hπ/4), sin(hπ/4))`，即 h=2（东）不转、h=0 船头转到 −Z。实现见 `Hd2dSeaShip.yaw_for`；海战方向 d 同理，把 π/4 换成 π/3。
- 国别：材质名为 `flag` 的面是素白旗帜，视图复制材质后按 `nation_flags[nation]` 着色；帆面不着色。国别色表暂为示意，待用户定。
- 没有船模（测试环境、素材缺失）时显示占位剪影公告板，接口不变；严格模式下记入 `strict_report()`。

#### V4 海上视图：全世界（美术 S2–S3）

- 内容：全图区块流式加载与卸载；全部生物群系；130 港的港口木板徽标；25 种船型。
- 验收：
  1. 无头：沿世界四角与三段接缝航行的脚本无错误，区块加载数受限（§7 预算）；
  2. 无头：25 种船模都能加载，每个航向的旋转正确（`tests/game/test_hd2d_sea_ships.gd`）；
  3. 截图：寒带、温带、热带、沙漠、东亚各一张；
  4. 性能：中档与低档基准，附移动端 Mobile 渲染路径冒烟。

#### V5 海战视图（美术 B1，依赖 V3 的地形与船只）

- 内容：`BattleHexProjection`；战场地形由 `get_terrain_class` 与世界位置的生物群系生成；`BattleUnitLayer`（3D 船模按下文“船模约定”，方向 d 0 为上、顺时针每 60°，绕 Y 轴角度 `atan2(cos(dπ/3), sin(dπ/3))`；识别环、旗舰标记）；格子贴花（范围、路径、目标、光标）；`BattleFxPlayer` 按 `combat.move_preview`、`moved`、`shot`、`boarded`、`ship_sunk` 播放，`drain_events` 等待演出；`pick_on_map`；风向标；耐久低时冒烟、着火（`hd2d:fx:damage_smoke`、`fire`，阈值写在场景描述里，只读 `durability`）；`combat_overlay` 菜单与记录。
- 验收：
  1. 无头：严格模式下跑 `joao_constructed_battle.json`，海战相关 `strict_report()` 为空（B1 与 S1 已入库时），结果与 classic 运行一致；
  2. 无头：演出期间不消费随机、不改状态（对比演出前后状态 SHA 与三个随机流）；动画速度 0 时立即完成；
  3. 无头：画面单位集合与 `list_visible_units()` 一致；选格往返一致；
  4. 截图：炮击、接舷、沉没各一张；
  5. 手柄、键盘、触屏都能完成移动、炮击、接舷命令。
- 实现（线 5，2026-10-22）：
  - 比例：`battle.json` 的 `cell_meters` 为 2.5，一个战斗格 2.5 世界单位。海面、地表着色器的噪声与纹理按世界单位取，船模长度先按海上同一“米/单位”（15.333）换算，再封顶，船长限在 2.3–2.7 单位（约 1 格），按原版“一艘船占一格”的比例（用户 2026-10-22 否决船过大的第三轮效果图，第四轮效果图船长约等于列距）；镜头俯角 34°、正交投影（ortho_size 23.6），焦点向南 0.6 格，13×12 规则视窗一屏放全、不滚动（用户 2026-10-24 定，原话“俯角 34°、保持一屏放全”；同日改透视为正交，见 DEC-HD2D-BATTLE-VIEW 修订）。陆地默认用整张海岸绘制图（`land.profile = painted`，BattleCoastPaint），本文化区缺图时退回 `land.fallback` 的程序地形（岩岸、台地、林冠、BattleCliffs 岩壁、小镇）。格线只在移动范围与射程内淡淡画出，范围外不画格（用户 2026-10-22 看 #441）。
  - 六边格：列错位、奇数列下移半格的“压扁”平顶六边形（宽 4/3 格、高 1 格）；拾取按最近格心（纵轴拉成正六边形后比较），与画面格线一致。船头朝向沿邻格心连线（`BattleHexProjection.heading`），因为格子压扁，斜向不是正好 60°。
  - 地形（`BattleTerrain`）：海图区块是按世界格烘焙的，对不上 52×48 的规则格。几何类贴图（高度、离岸距离、水深）在后台线程按 `get_terrain_class` 现算；地貌调色（`pw_*`、`pg_*`、`biome`）取 `BattleSide.world_position` 所在区块那一点的参数，铺满整片战场；地表纹理数组与海面法线取区块共用资源。没有区块数据时退回纯色占位。海水色按 `battle.json` 的 `water.grade_*`（线性 RGB 系数）压成效果图第四轮的深青蓝，只用于海战，海上视图不变。内陆地势随离岸格数升高，形成岸后山坡。
  - 岸上城镇（`BattleShoreTown`，纯画面）：离岸 1 到 `town.band_cells` 格的陆地按格点散列摆低模房屋（墙盒加坡顶或平顶），墙面、屋顶用离战场最近港口所在文化区的城市材质（`hd2d:city:{区}:mat:wall_*`、`roof_*`），按世界坐标平铺；两种墙、两种顶共 6 个 MultiMesh。原版战场陆地没有建筑，这里只为城镇感。
  - 格子贴花（`BattleGrid`）：一个平面、一次绘制，各格状态写进 52×48 状态贴图，随浪起伏。移动时只标下一步可通行的邻格（预算、风向由 core 在提交时判断）；炮击选格的射程用 `CombatGeometry.can_shoot` 只读计算。
  - 特效（`BattleFxPlayer`）：B1 的 `hd2d:fx:*` 未入库时用同规格的程序序列帧（`BattleFxSheets`），入库后自动换用。冒烟、着火阈值在 `battle.json` 的 `damage` 段，用整数百分比比较。
  - HD 面板：HD 皮肤下宿主挂上线 4 的 `HdBattleHud`，视图整份转发 `BattleHudState`；指令菜单只列八项，名称用 `battle.hud.action.*`（移动、炮击、情报、信号、命令、待机、道具、撤退，与 #453 确认稿一致），取消走右键或取消键；旧面板隐藏、画面铺满整屏；“显示偏好”收成右上角齿轮（`PreferenceGear`），放在顶栏下、指令框左侧，不获焦点。
  - 暂缺：风向标贴花（`grid:wind`）放进界面层；夜、雾、暴风目前只换光照与海面浪况，不叠加海上的雨、雾天气层。

#### V6 单挑视图（美术 B2；剧情单挑依赖 V1 与 V2 的 `CitySideFraming`）

- 内容：`DuelStage`：海战接舷单挑（`DuelSetup.naval`）用甲板舞台，背景复用海面与船只；剧情直接单挑用当前港口城市的一段侧视取景（`CitySideFraming`），不在港内时退回甲板。`DuelFighter3D`（左玩家面朝右、右对手面朝左；对手 8 个原型，按对手国籍地域选择，殖民地三区共用 `rival_3`）；`combat.duel_started`、`duel_round`、`duel_ended` → `idle`、`attack_n`、`defend_n`、`hit`、`down`、`victory`；余额条与攻防菜单沿用界面层。
- 验收：
  1. 无头：严格模式下跑 `joao_constructed_duel.json`，单挑相关 `strict_report()` 为空（B2 已入库时），结果与 classic 一致；
  2. 无头：每次 `duel_round` 播放的动作与事件的 `actor`、`actions`、`damage` 对应；演出不消费随机；
  3. 无头：剧情直接单挑在里斯本时搭建的是里斯本的城市侧视场景，严格模式下不缺图（C1 已入库时）；
  4. 截图：甲板与城市侧视各一张交换中，另一张结束画面。

#### V7 发布收口

- 原阻塞项（V0 评审记录）：结局尚无 hd2d 场景，发布路径下 `ViewSet` 退回 classic `ending_view.gd` 并记错误。2026-10-22 已解除：结局过场只用现代美术，脚本挪到 `game/views/common/ending_view.gd`，新增 `game/scenes/hd2d/ending.tscn` 登记进 `HD2D_SCENES`。classic 与 hd2d 共用同一脚本，发布探针也覆盖了结局阶段。结局的 HD 界面版式（ui-hd2d.md 尚无结局一节）另行定。
- 内容：严格模式下的全阶段走查脚本；移除发布导出里的 `game/views/classic/` 与 `game/scenes/*.tscn`（classic 场景）——用导出过滤器排除，调试导出保留；`tools/art/export_check.py` 增加“发布包里没有 classic 视图脚本”检查；四平台画质档位基准。
- 验收：
  1. 发布导出（Windows、macOS）中没有 `game/views/classic/`；`export_check.py` 通过；
  2. 发布包运行若昂切片（自然流程 + 构造海战与单挑），引擎错误日志里没有 `art.strict_missing`；
  3. `coverage.py --strict` 对 H2–H4 组为 100%（其余组按 H5、H6 进度另计）。

### 11.5 依赖与并行

```
V0 ─┬─► V1 城市切片 ─► V2 城市全量
    ├─► V3 海上切片 ─► V4 海上全量
    │        └──────► V5 海战 ─► V6 单挑 ◄── V1/V2（剧情单挑的城市侧视取景）
    └────────────────────────────────────► V7 收口（V2、V4、V6 之后）
```

- V1 与 V3 可以并行（不同目录，共用 V0 的基础件）；V5 依赖 V3 的地形与船只层；V6 的甲板部分只依赖 V0 与 B2 美术，可与 V5 并行；剧情单挑部分要等 V1（切片港）与 V2 的 `CitySideFraming`。
- 美术与代码并行：缺图时代码用占位推进；每批验收里“`strict_report()` 为空”一项以对应美术批次入库为前提，美术未到时该项记为待定，不算通过。
- 映射表 `tileset_<n>.json` 需要对照原版图块填写（原版只在主导机器上），由主导或美术会话产出后交给 V1、V2。
