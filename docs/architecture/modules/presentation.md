# K15 表现层 `game/`

## 1. 职责与边界

负责：Godot 场景、UI、像素画面、字体与文字显示、音乐与音效、输入（键盘、鼠标、手柄）、显示节奏；实现 `Interaction` 接口；订阅事件更新画面；设置界面。

不负责：任何游戏规则判断。菜单项是否可选、数值上下限等全部由流程放进 `MenuSpec`，表现层只显示和收集选择。

## 2. 需求与研究来源

REQ-M13-INPUT、REQ-M13-NAME、REQ-M13-PRESENT、REQ-M13-AUDIO、REQ-M13-HELP；MOD-13:EFFECTIVE:R01–R06；“忠实 2D：原版画面 + 现代操作”、DEC-TEXT、DEC-AUDIO、DEC-PRESENT-TIME、DEC-HELP-POLICY。

## 3. 拥有的状态

画面临时状态（动画、光标位置等），不进存档。应用偏好经 K14 `AppSettings` 保存。

## 4. 目录与组成

| 目录 | 内容 |
|---|---|
| `game/main.tscn`、`game/main.gd` | 入口：加载 `GameData`、`TextService`，创建 `GameSession`，启动 `GameFlow.run` |
| `game/interaction/game_interaction.gd` | `Interaction` 的游戏实现：菜单类请求交给 UI，`city_input`、`sea_input`、`battle_input`、`pick_on_map` 交给当前视图；返回带 `wait_units` 的 `Choice` |
| `game/views/common/` | 视图接口：`CityViewBase`、`SeaViewBase`、`BattleViewBase`、`DuelViewBase`、剧情演出层 `StoryPresenterBase`（见 [HD-2D 技术方案](../hd2d.md) §3；#204 取代空的 `EventStageBase`）；场景选择 `ViewSet`；与画风无关的部件 `CombatOverlay`、`BattleFrame`、`BattleGridNavigation`、`SeaOverlay`，以及剧情演出叠加层 `StoryOverlay`（B 级叠加、A 级全屏过场）（V0 由 classic 迁来） |
| `game/story/` | 剧情导演组件 `StoryDirector`（监听 `story.*` 事件、承接 C8/C7 文字页、选 A/B 级）与 A 级演出描述 `StoryPresentation`/`StoryBeat`（#204，[格式](../../story/presentation-format.md)） |
| `game/views/hd2d/` | HD-2D 视图：`common/` 基础件（舞台、镜头、光照预设、公告板、动画器、拾取器、场景描述），`city/`、`sea/`、`battle/`、`duel/` 各一个视图（V0 为占位几何，按 hd2d.md §11.4 分批落地） |
| `game/scenes/` | 阶段场景：`title`、`port`、`facility`、`sea`、`battle`、`ending`；每个场景装载当前美术风格对应的视图。剧情不切换舞台，由演出层叠在当前舞台上（DEC-STORY-MODERN） |
| `game/ui/` | 菜单、对话框、数字输入、中文姓名输入、信息面板、设置、帮助；同一组件支持 `classic` 与 `modern` 两种布局 |
| `game/art/art_resolver.gd` | `ArtResolver`：稳定 ID + 美术套（classic / hd2d）→ 资源，缺失时回退 classic |
| `game/render/` | 原生分辨率渲染、按屏幕比例调整视野、原版素材整数倍缩放与像素平滑、像素对齐、调色板效果（如需要用着色器） |
| `game/text/` | 文字框、打字机效果、控制符处理（等待、换色） |
| `game/ui/portrait/` | 对话立绘：经 `ArtResolver` 取 `shared` 套立绘，缺失时回退原版 KAO 头像；`classic` 与 `modern` 两种布局各自为立绘留位（DEC-ART-MODERN） |
| `game/audio/` | 按曲号播放 OGG、效果音、开关、淡出 |
| `game/input/` | 输入映射：键盘、鼠标、手柄、触屏统一成动作 |
| `game/platform/` | 平台服务（见[多平台](../platforms.md) §4） |
| `game/assets/generated/` | K03 生成的 Godot 资源（不入库） |

场景与阶段一一对应：`GameFlow` 切阶段时发 `scene.change`，`main` 负责切换场景；`GameInteraction` 把请求交给当前场景的 UI。

## 5. 对外接口

`GameInteraction` 实现[基础契约](../core-contracts.md) §7 的全部方法。另外表现层只读：

- `GameState` 及其模型（绘制信息面板、地图上的舰队）；
- 各服务以 `get_`、`is_`、`list_` 开头的查询方法；
- `CityService.get_walk_state()`、`CombatService.get_battle_state()`。

## 6. 交互规范

| 项目 | 规范 |
|---|---|
| 菜单 | 原版布局与顺序；键盘、鼠标、手柄、触屏都可操作，且**只用手柄或只用触屏**都能完成全部操作（多平台 P7）；取消：Esc、右键、手柄取消键、触屏返回按钮（原版 Esc 与 0 取消） |
| 画面适配 | 原生分辨率、按屏幕比例铺满不留边，视野随比例调整，只显示 `core` 判定可见的内容；遵守安全区；原版素材不能整数倍时用像素平滑着色器（见[多平台](../platforms.md) §3） |
| 手柄键位 | 按平台和手柄惯例映射确认与取消，按键提示图标随设备切换 |
| 确认 | 原版空格确认，另加回车、鼠标左键、手柄确认键、触屏点击 |
| 数字输入 | 原版方式加鼠标滚轮与直接键入 |
| 中文姓名输入 | 按原版选字界面与规则：空提交不复制、第二个字段取消保留第一个已提交字段（MOD-13:EFFECTIVE:R02）；另提供系统输入法直接输入，长度上限照原版 |
| 菜单等待计时 | 每个回答带上 `wait_units`（实际等待时长按 18.2 Hz 换算）；随机消耗由 core 的 `UiPort` 完成，表现层不碰随机 |
| 文字节奏 | 原版等待单位 × 18.2 Hz 基准，叠加玩家的文字速度设置（DEC-PRESENT-TIME） |
| 字体 | 简体、繁体使用有授权的像素字体；繁体可选原版点阵字形（DEC-TEXT） |
| 设置 | 原版五项（显示、音乐、鼠标、镜头、海上等待）写入游戏状态；语言、窗口、音量、按键写入应用偏好 |

## 7. 事件

订阅全部领域事件用于画面；自己发出 `text.locale_changed`、`ui.*`（仅界面内部使用）。

## 8. 关键规则约束

- 不在表现层写业务判断；发现缺少数据时，向流程负责人提接口变更，不自己算。
- 不用原版的绘制方式（平面合成、遮罩 AND/OR）：资源已由 K03 转成透明 PNG 与 TileSet。
- 从 M4 起按视图抽象编写：画面逻辑只放在视图里，不写进 `GameInteraction` 或 UI；HD-2D（M9）只是新增 `views/hd2d/` 一套实现（[HD-2D 技术方案](../hd2d.md)）。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| PR-1 | 主场景、分辨率与缩放、场景切换、视图接口定稿、`ArtResolver` |
| PR-2 | 菜单、对话框、数字输入（`GameInteraction` 基础方法） |
| PR-3 | 文字框与控制符、字体 |
| PR-4 | 中文姓名输入 |
| PR-5 | 城市场景（TileMap、主角与人物精灵） |
| PR-6 | 海上场景（世界地图、舰队、天气效果） |
| PR-7 | 海战与单挑场景 |
| PR-8 | 音乐与音效 |
| PR-9 | 设置与帮助 |
| PR-10 | 输入动作映射、触屏操作层（虚拟方向键、点选）、手柄焦点导航 |
| PR-11 | 平台服务接口与桌面/移动实现（存储后端、软键盘、挂起通知） |

## 10. 测试要求

- ACC-M13-INPUT、ACC-M13-NAME、ACC-M13-AUDIO、ACC-M13-HELP 中可自动化的部分。
- `GameInteraction` 的每个方法在场景测试中可被模拟输入驱动并返回正确的 `Choice`。
- 截图对比只用于人工评审，不作为 CI 门槛。

## M4-A 实施状态（PR #118）

- PR-1：`game/main.tscn` 为主场景，启动装载（缺内容包时从 `res://content/text/ui` 显示提示）、阶段场景切换、缩放（只对 2D 阶段场景生效）、五个视图基类（`extends Node`，classic 空实现）、`ArtResolver`、桌面 `PlatformServices`、Windows/macOS 导出预设；导出只经 `tools/export_game.py`。冻结的里斯本原型移到 `prototypes/`。
- PR-2：菜单、确认、数字输入（回车/手柄提交）、姓名直接输入；键盘、手柄、鼠标与触屏按钮。
- PR-3：文字框、打字机、控制符 COLOR/POSITION/WAIT，运行时字体（#243 起为 Fusion Pixel 12px）经 `FontConfig` 单一配置；界面文案包 `content/text/ui/`（项目自有文案，引用原 text_id）。
- 未做：PR-4 选字姓名、PR-5 城市、PR-6 海上、PR-10 触屏层（M4-B），PR-7 海战、存读档界面、PS-5（M4-C）。

## M4-B 实施状态（PR #130）

- PR-4：中文姓名选字界面（117 个 selector，容量 6/7/8 格，Esc/0 在字类区与候选区之间切换）；字类 10..29 目前用合成候选，界面标“非原版字表”，来源待查（#129）。
- PR-5：城市 classic，运行时从 `data/maps/` 生成 TileSet，主角与城市人物帧，昼夜色表着色器；宽屏只扩大地图投影，人物仍只画 core 给出的 24 格窗口内角色。
- PR-6：海上 classic，24×24 视窗投影扩到全屏，可见舰队只读查询，天气覆盖层，地图点选沿用 `MenuOption` 协议。DATA1 海图图块与舰船精灵映射待查，目前是按场景色表换色的三色占位。
- PR-10 子集：虚拟方向键（城市 4 向、海上 8 向）、点击目的地（逐步发方向，`moved=false` 或遇非移动结果即停）、手柄，触控控件放在安全区内。
- 界面协调：`game/ui/game_ui_coordinator.gd` 负责覆盖层、避让、港名、偏好布局与暂停，`main.gd` 只做装配。
- 未做：DPI 统一缩放（#131）；头像、事件、海战图像色表（#129）。

## M4-C 实施状态（PR #139）

- PR-4：中文姓名选字改用核验过的原字表与实际翻页图（20 类 227 页）；13136 个码中 2052 个已绑定 Unicode，其余只显示原字形且不可选（#129）。
- PR-7：classic 海战与单挑视图（占位图块），逻辑视窗与交错选格、八命令、六向移动、撤销、转向、地图目标，单挑攻防与余额。宿主 `CombatViewHost` 按 `combat.started`/`combat.duel_started` 实例化 `battle.tscn`/`duel.tscn`，只依赖 `BattleViewBase`/`DuelViewBase`；视图基类新增 `animation_speed`、`configure`、`configure_presentation`、`set_input_paused`、`refresh_layout`、`hide_view`、`on_event`（排队）与 `drain_events`（输入前播完）。当前船只按 `BattleInputSpec.unit_uid` 标出。
- 存读档界面：`game/ui/save/save_slot_list.gd` 消费 `SaveMenuSpec`，分页显示摘要、损坏/版本过新/缺内容包状态。
- PR-11 挂起：`PlatformServices.on_suspend/on_resume(callback)` 登记回调，`PlatformNotificationHook` 转发系统通知，`MobilePlatformServices` 供 Android/iOS；`CityViewBase`/`SeaViewBase.set_input_waiting()`/`is_input_waiting()` 标记逐步输入等待。`GameShutdown` 负责退出时展开等待链，只经 `GameUi.is_menu_ready()`/`is_save_list_open()`/`release_for_quit()` 与 `GameTextBox.is_panel_visible()`/`release_for_quit()` 访问界面。
- 界面缩放（#131）：`game/ui/ui_scale.gd` 统一设备系数与玩家档位（`AppSettings.ui_scale_percent`），触控最小 44pt、字号下限，已有控件跨档位刷新，窄窗换行与滚动。
- 导出：Windows/macOS 导出到标题画面的 CI 冒烟、Android 调试 APK 导出；合成内容经 `manifest.synthetic` 标记，正式导出默认拒绝。
- 未做：海战图块、舰船与单挑逐帧及色表绑定（证据不足，保持占位）；实际系统 DPI 切换、实体触屏与手柄、输入法、音乐、Android/iOS 真机。

## M5-A 实施状态（CONTRACT 16，PR #150）

- 共享列表组件（T2）：`game/ui/widgets/list_panel.gd`（`ListPanel`）消费 `TableMenuSpec`，分页、等分列宽（未复刻原版列宽）、禁用行的子 Label 实际灰显；`InfoWindow` 消费 `InfoPanelSpec`（单一关闭按钮、滚轮与容量），`ItemPicker` 消费 `ItemMenuSpec`（每页行数扣除详情区）。`GameUi.choose` 按类型分派，`GameUi.get_ui_theme()` 供 `CombatViewHost` 读主题。
- 海上情报入口（T3）：`SeaViewBase.request_info()` 基类公开入口，协调器只经基类调用；`ClassicSeaOverlay` 的情报按钮（`info_requested` 信号、`set_info_available`）只在海上阶段显示，并按 `set_preferences_rect` 传入的“显示偏好”矩形与事件图片面板避让。960×640、150% 缩放下三块不相交，真实 `ScreenTouch` 单按钮链通过（自动化断言；截图只在 Codex 本机）。
- 键位：`/`、小键盘 `/`、手柄 BACK 打开 MENU26；`+` 保持打开海上菜单并诊断一次 `voyage.menu28_unwired`。
- `ArtResolver` 读字节校验 SHA 后 `load_png_from_buffer`，同一实例内缓存已校验纹理；M4-C 遗留的 `Image.load` “导出后不可用”警告由此消除。导出插件显式带入 `data/maps/`（见 [content](content.md)）。
- `ClassicBattleFrame.capture` 增加可选地形参数，正式 `BattleView` 传开战缓存；旧两参调用行为不变。
- Android 返回键与关闭请求一样先挂起再退出（`PlatformNotificationHook`）。
- 未做或未测：MENU26 第 5 项后续与 6..9；原生 `ScreenTouch` 在 T8 step110 的文本过渡错位；海战显示偏好遮挡侧栏首行一部分；右键取消覆盖；实体触屏与手柄、输入法、音乐、移动真机、实际系统 DPI。
- 留到后续（#150 评审建议）：`sea_overlay.gd` 三个候选位置都放不下时的兜底或隐藏并诊断；`ListPanel._scroll_contains` 判空；列表等分列宽写入决策记录。

## HD-2D V0 实施状态（hd2d.md §11.4 V0）

- 场景选择集中到 `ViewSet`（`game/views/common/view_set.gd`）：`GameMain.switch_stage` 与 `CombatViewHost` 只经 `ViewSet.load_scene(stage)` 取场景。`art_release` 特性存在时恒为 hd2d、不接受切换；开发与调试按阶段默认（V0 全部仍为 classic，对应批次落地后改为 hd2d），命令行 `--view=classic|hd2d` 可整体切换。标题与结局尚无 hd2d 场景，退回 classic 并诊断 `view.hd2d_scene_missing`（发布时记错误，开发时记警告；结局列为 V7 阻塞项）。C1 第二步（2026-11-20）起忠实 2D 视图已删，`ViewSet` 恒为 hd2d；阶段缺场景时退回标题场景并照旧诊断，`--view=classic` 忽略并记 `view.option_retired`。
- `ClassicCombatOverlay`、`ClassicBattleFrame`、`ClassicBattleGridNavigation`、`ClassicSeaOverlay` 迁到 `game/views/common/`，类名去掉 `Classic` 前缀；`StoryOverlay` 同迁 common（类名不变）。业务逻辑不变；`SeaOverlay` 的事件插图改按稳定 ID 请求 `&"shared"`。
- `game/views/hd2d/common/`：`Hd2dStage`（WorldEnvironment、CameraAttributes、方向光、画质档位低/中/高与移轴屏幕着色器）、`Hd2dCameraRig`（透视小视野角或正交、俯角、像素对齐）、`Hd2dLightPreset`（palette selection → `content/hd2d/light_presets.json`）、`Hd2dBillboard`（64 像素/米、底边中心锚点、alpha scissor）、`Hd2dSpriteAnimator`（按距离选帧、停步落双脚着地帧）、`Hd2dPicker`（方格与列错位六边格的屏幕↔逻辑格往返）、`Hd2dSceneDesc`（读 `content/hd2d/`，按 `index.json` 校验 SHA-256）、`Hd2dPlaceholder`（程序生成的灰盒与剪影，诊断 `view.hd2d_placeholder`）、`Hd2dOverlayViewport`（海战、单挑的独立 3D 子视口）。
- core 只读查询（视图不复制规则）：`WorldService.is_storm()`，常量 `WorldService.SEA_VIEW_CELLS`（24）、`MAP_PICK_CELLS`（23）、`ANOMALY_STORM`；`ScenePaletteRules.MORNING`、`EVENING`。数值不变，不升 `RULES_VERSION`。
- 场景描述字段校验：`Hd2dDescSchema` 检查必填、类型与范围（城市镜头俯角 40–48°），读取时不过整份拒绝并记 `view.hd2d_desc_field`；GUT 校验全部入库文件。
- 画质档位：组合根按偏好 `quality_tier` 优先、否则 `PlatformServices.device_tier()`，写入 `Hd2dStage.preferred_tier`。
- 静态检查：`tools/ci/lint.py` 禁止 `game/views/hd2d/`、`game/scenes/hd2d/` 出现 `resolve_file`、`resolve_indexed`、`&"classic"`、`views/classic/` 与 `Classic*` 类名；并检查 `content/hd2d/index.json` 是否最新（`tools/hd2d/build_desc_index.py`）。

## HD-2D V1 第一步实施状态（hd2d.md §11.4 V1）

- 城市几何：`Hd2dCityGeometry`（`game/views/hd2d/city/`）读 `content/hd2d/tileset_<n>.json`（经 `Hd2dSceneDesc.tileset()`，未登记的图块组退回 V0 占位）。地面类图块画进一张逐格着色的地面贴图；立体类按类别与高度（米）合批为 MultiMesh。人物会站上的格（可站位置与门位的两脚格，`CityMapRules.is_blocked`、`door_at`）一律不放盒体。
- 遮挡半透明：1.5 米以上的城市盒体用 `hd2d_occluder_fade.gdshader`，视图每次跟随主角时更新主角的屏幕位置与视深；比主角近且在主角周围屏幕圆内的像素按棋盘格丢弃。阴影通道不丢弃。
- 设施挂牌：`Hd2dCitySigns` 按 `CityMapDef.doors` 的建筑号 → `FacilityMenuFlow.BUILDINGS` → `FacilityView.icon_key`（伊斯兰教会）取键，建筑 7 没有挂牌；尺寸全部来自 `content/hd2d/city_signs.json`；图标经 `ArtResolver` 请求 `hd2d:city:sign:{key}`（`content/art/hd2d/index.json`），缺图时退回 `ui:icon.facility.{key}`。
- 海战与单挑：`Hd2dCombatPanels` 给 `CombatOverlay` 补两样东西，不改其业务逻辑：状态文字垫 UI 皮肤的羊皮纸框（深色字在浅底上）；右栏下半为信息栏——海战显示正在下令的船（▶）与己方其余船只的耐久、船员、弹药，单挑显示对阵双方；其下为最近 6 条已播放的记录（海战为 `combat.log` 文字，单挑为每次交锋的状态行）。没有待选命令时命令框隐藏、信息栏占整栏。classic 视图不变。

## HD-2D V1 第二步实施状态

- 帧序列：`ArtResolver.resolve_frames(id, art_set)` 读 `index.json` 中值为字典的条目（`dir`、`frames`、`baseline_px`、`distance_per_cycle_px`），帧文件 `frame_000.png` 起连续编号；查找 art_set → shared，不回退 classic；缺任一帧按缺失诊断（严格模式记入 `strict_report()`）。单图 `resolve` 跳过字典条目。
- `Hd2dCharacter`（`game/views/hd2d/common/`）：地图人物公告板，按“动作 × 方向”取帧序列，帧号由 `Hd2dSpriteAnimator` 按移动距离决定，鞋底基线放在脚底着地点；缺序列时 run → walk → idle 退让，全缺用剪影。城市视图的主角为 `original:person:{hero_id}`，连续走格时相位跨格累计，等待输入时停步回 idle。
- NPC：槽 0–3 为路人 `walker_a/b`（按槽号奇偶，朝向取 core），槽 4–7 为站位人物 `stand_0/stand_1/guard/stand_3`（按类型，只朝下）；前缀 `hd2d:npc:{文化区}:{role}`；节点按槽号复用。
- 文化区：`Hd2dSceneDesc.culture_region(port_key)` 读 `content/hd2d/culture_regions.json`（带字段校验），未登记时用调用方给的默认值。
- 无效门：`Hd2dCitySigns.is_valid_door` 排除地图外坐标（原版无效门含 FF），挂牌与门标记共用。
