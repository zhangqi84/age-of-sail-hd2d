# K13 应用编排 `core/app/`

## 1. 职责与边界

负责：顶层阶段机 `GameFlow`；`FlowContext`、`Interaction`、`FlowResult`、`MenuSpec` 等公共流程类型；`Services` 组装；标题菜单、新游戏、港口父流程（城市 → 建筑 → 设施父菜单 → 命令 → 回环）、出港衔接；四个原版存读档入口与自动存档时点；结局后的交接；退出。

不负责：设施命令本身（K08）；存档文件读写（K14）；画面（K15）。

## 2. 需求与研究来源

REQ-M11-APP、REQ-M11-PARENT、REQ-M11-PERSIST；MOD-11:EFFECTIVE:R01–R06；DEC-SAVE-POINT。

## 3. 拥有的状态

`PlayerState` 中的主角身份（仅新游戏时写入）。会话对象 `GameSession`（当前阶段、`FlowContext`），不进存档。

## 4. 阶段机

```
TITLE ─新游戏─► NEW_GAME ─► PORT ◄──────────────┐
  │                          │ 出港             │ 靠港
  └─读档─► (按 resume_point) ─► SEA ─────────────┘
                             │ 结局
                             ▼
                          ENDING ─► TITLE
```

```gdscript
class_name GameFlow extends RefCounted
enum Phase { TITLE, NEW_GAME, PORT, SEA, ENDING, QUIT }
func run(session: GameSession) -> void      # 顶层循环：按阶段 await 对应流程，根据 FlowResult 切换阶段
```

## 5. 公共类型

见[基础契约](../core-contracts.md) §7–§9。读档成功后，`GameFlow` 用新状态重建 `UiPort` 与 `FlowContext`。另有测试用的 `ScriptedInteraction`：

```gdscript
class_name ScriptedInteraction extends Interaction
func _init(answers: Array[Dictionary], failure: Callable) -> void
	# 每个应答形如 {"expect": "menu:6", "choose": 2, "wait_units": 3}
	# failure 传 GutTest.fail_test；expect 不符时测试失败
func remaining() -> int
```

## 6. 流程

| 流程 | 要点 |
|---|---|
| `TitleFlow` | 开始菜单取消时继续等待；子流程完整返回 0 才重新选择（MOD-11:EFFECTIVE:R02） |
| `NewGameFlow` | 选主角、输入姓名；第一次确认前已写主角身份，第二次拒绝只恢复姓名，不回滚整个世界（R03） |
| `PortFlow` | 进港自动存档（DEC-SAVE-POINT）→ `city.run_walk` → 进入建筑：**先扣建筑时间成本**再进入设施，占卜先扣款（R04）→ `FacilityMenuFlow` → 按真实返回值回环 |
| `FacilityMenuFlow` | 显示设施父菜单 → `economy.run_facility_command` → 按返回决定留在菜单、回城市或出港 |
| `SaveEntryFlow` | 四个原版入口：开始菜单读档、航行中存档、航行中读档、中文结局 F4 存档（R06）；读档成功后从保存的日期继续，不额外推进时间（R05） |
| `EndingFlow` | 接 `story.ending`：结局存档机会（取消仍继续结局）→ 结局演出 → 回标题 |

读档在流程中途发生时（航行中读档），当前流程返回 `FlowResult.LOAD_REQUESTED`，`GameFlow` 丢弃当前会话，用新状态从 `resume_point` 重新开始。

## 7. 事件

`app.phase_changed(phase)`、`app.autosaved(slot)`、`app.game_started(hero)`。

## 8. 关键规则约束

- 原版普通设施的菜单选择返回值和子函数返回值是两套协议（R02），映射到 `FlowResult` 时分开处理，映射表写在 `FacilityMenuFlow` 文件头。
- 读档统一“先完整读入并校验，成功后再替换当前状态”（产品默认），失败时当前游戏不受影响。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| AP-1 | `FlowContext`、`Interaction`、`UiPort`（含等待随机消耗表）、`FlowResult`、`MenuSpec`、`ScriptedInteraction` |
| AP-2 | `Services` 组装、`GameSession`、`GameFlow` 阶段机 |
| AP-3 | 标题、新游戏 |
| AP-4 | 港口父流程与设施父菜单 |
| AP-5 | 存读档入口、自动存档、结局交接 |

## 10. 测试要求

- ACC-M11-APP、ACC-M11-PARENT、ACC-M11-PERSIST。
- 用 `ScriptedInteraction` 跑通：新游戏 → 进港 → 进交易所买货 → 出港 → 靠港。

## M4-A 实施状态（CONTRACT 13，PR #118）

- 已实装：AP-2 `GameSession`、AP-3 `GameFlow` 六阶段（标题、新游戏、港口、海上、结局交接、退出），标题四命令与原版五项设置，新游戏六主角选择、两次确认、姓名局部回滚和原版写入序列（不手工补钱配船）；AP-4 港口父流程、设施父菜单与补给港父层、建筑成本先扣；AP-5 进港自动存档（`auto` 槽）、开始菜单读档、海上“功能”菜单存读档（中文 MAIN 2612E，MENU.DAT 0044D/00679）、读档继续。
- 会话随机源跨标题延续；读档采用存档中的 main/story/ext 三流（DEC-M4-START）。
- 回归运行器 TS-4：`tests/scenarios/scenario_runner.gd`，三条若昂冻结切片（11/652/671 应答），读档一致性以 `persist.saved` 时刻的内存快照为基准。
- 未做：结局流程（M5）、挂起保护存档 PS-5（M4-C）、交易所投资与行情接入（#119）。

## M4-C 实施状态（CONTRACT 15，PR #139）

- AP-5 存读档界面：`SaveEntryFlow.build_menu` 返回 `SaveMenuSpec`（10 个手动槽，读档另加 `auto`；`slots` 与选项同序），区分版本过新、缺内容包、损坏三类无效槽；存档时空槽用 `save.new_confirm`，已有档用 `save.write_confirm`。普通读档与挂起恢复共用 `SaveEntryFlow.adopt_loaded`，失败文案由 `load_failure(reason)` 统一映射。
- PS-5 挂起保护（与 K14 协作）：`SuspendFlow.write_protect`/`clear`/`on_resume`/`offer`；`GameSession.step_input_kind`、`suspend_checked`、`suspend_written`、`set_step_input()`；`GameFlow` 在标题阶段先询问挂起档，进入新游戏时删除，`change()` 清空逐步输入种类；`reset_title()` 删除 `suspend`。规则见[多平台](../platforms.md) §5。
- 退出：`GameSession.abandon_for_quit()` 以同一状态新建上下文、令旧协程 owner 检查失效并切到 QUIT；`GameFlow.run` 在 QUIT 后返回 `FlowResult(OK, 0x80)`，不再采用旧返回值。
- 未做：结局流程（M5）；含自然海战的端到端回归（待产品决定，#137）。

## M5-A 实施状态（CONTRACT 16，PR #150）

- `TableMenuSpec`/`InfoPanelSpec`/`ItemMenuSpec` 加入 `core/app/`，仍走 `Interaction.choose`；`UiPort.choose` 对信息面板与不可选表记 `panel` 等待，不抽随机，只诊断 `ui.wait_unverified`。`SeaCommand.action` 新增 `info`。
- 构造存档回归（T8，#137 追加授权）：`tests/scenarios` 新增 `origin = constructed_save` 入口、`ConstructedSaveSetup` 与只读 `ConstructedRunAudit`；白名单只有 NPC 槽 2 的 `world_x`/`world_y`/`objective`/`status_condition_6` 四个字段，拒绝日历、其他状态、玩家能力、财物与随机。两条新冻结场景：构造海战 590 条应答（含存读档），构造单挑 584 条应答（只覆盖敌方主动单挑败亡）。生产 `Interaction` 与领域服务契约不变。
- 旧五条冻结场景的 `data_version` 与 20 个摘要迁移到新内容包，应答、seed、expect 不变。七条冻结场景（11/652/671/990/807/590/584）运行方式见 [K16](testing.md)。

## M5-B 实施状态（契约待主导登记）

- `EndingFlow.run(session, trigger)` 接收主线0..5、爵位到顶0F、退休10及失败18/19/1A；主线、0F与退休先给一次手动保存机会；退休先保留原1016消息，新增保存是用户6230592924批准的现代差异。取消或写失败仍继续演出。结束返回标题，现代差异见产品决策；未绑定的结局图像、头像与音乐不猜补。
- `SaveEntryFlow.ending_save` 与普通保存共用10个手动槽；`app.ending_saved(mode,slot,error)`只报告结果。`adopt_loaded` 成功采用完整状态与三随机流后发`app.loaded(music)`，音乐仅重同步开关，不恢复曲目位置。
- A4 结局演出（2026-11-14）：`SaveEntryFlow.ending_save` 返回是否写成，结局前保存面板沿用存档菜单、只换标题与说明栏（`SaveMenuSpec.note`）。主线与爵位到顶结局前存过档时，`EndingFlow` 置 `GameSession.title_notice`，`TitleFlow` 进标题时发 `app.title_notice(text)` 后清空。结局 spec 带 `key`（`main_<参数>`、`ennobled`、`retired`），演出放完发 `app.ending_seen(key)`，组合根记进应用偏好 `endings_seen`（设置第 9 版）；生涯结局 spec 另带 `card`（`EndingFlow.career_card`：主角、爵位、日期句与“项目—数值”行）。结局对白名牌经 `StageResolver.ending_line(state, image)` 认人。
- 自动档为auto_1..3，读档13槽、手动写档10槽；最新标记、迁移与孤立备份规则见[persist](persist.md)。
- 音乐开关通过会话传入的只读瞬态`music_can_toggle`查询执行原协议；核心不读取引擎播放器。标题、港口、失败与CA的已核请求由领域时点发`audio.music`，未绑定海上/战斗/单挑仅诊断。

- 用户6230969507批准 `GameSession.ending_presenter:Callable`（默认空）；组合根装配 `EndingStageBase.play(spec)->bool`。spec仅kind/param/hero/lines，每行仅text:TextRef、layout、image字符串key，不含game类型或路径；main/career共用。空绑定逐行UiPort.show_text，同owner false发一次ending.presentation_interrupted并直接回标题，不重放、不额外改状态。
- 生涯统计是现代新增，只读已有姓名/爵位、钱、银行存款与欠款（分行）、已发现记录数、玩家有效船数及初始日历至结束日的完整年月；不增加存档字段、不取业务随机。临时结局视图黑底显示原文，未来动画只替换play实现。

表现等待后owner已替换时，优先返回LOAD_REQUESTED并保留新state；该分支不因presenter返回false而回标题。

## ART-12 对话说话人立绘（契约 29）

- 流程在原版画头像处调用 `ctx.ui.show_portrait(kind, id, slot)` 或 `DialogPortrait.show_advisor/show_person`，原版关窗处 `DialogPortrait.close`。约定、类别与首批接入清单见 [基础契约](../core-contracts.md) 契约 29，依据 [头像调用点总表](../../research/portrait-callsites.md)。
- 随机脸会消耗主随机，必须在原版位置抽（`DialogPortrait.random_face`）。
