# K11 剧情与任务 `tools/story/`、`core/rules/story/`、`core/flows/story/`

## 1. 职责与边界

负责：
- **离线转换**：把原版剧情脚本（SNR0–6）转换成项目自己的事件脚本 `data/events/*.json`。
- **运行时**：事件入口选择、事件执行器、剧情变量与旗标、六条主角路线和结局条件、商会公共任务（12 种模式）、战前战后剧情钩子。

不负责：剧情里调用的具体业务（给钱、加人、开战等，经各领域服务完成）；结局后的存档入口（K13、K14）。

## 2. 需求与研究来源

REQ-M09-BINDING、REQ-M09-VM、REQ-M09-ROUTES、REQ-M09-TASKS；MOD-09:EFFECTIVE:R01–R06；MOD-10:EFFECTIVE:R05（战前战后钩子顺序）。

规模：7 个脚本、48 章、186 节、745 个入口、24731 个节点、878 处绑定；12 种任务模式、47 个有序分支（R01）。

## 3. 拥有的状态

`StoryState`：公共变量槽 64 个、个人变量槽 64 个、旗标、当前路线进度、当前任务。`Notable` 中与剧情相关的字段。

## 4. 事件脚本格式（转换产物）

原版字节码一条指令对应一个节点，**不改变控制流结构**，只把“对象类型 + 序号 + 字节偏移”翻译成有名字的字段路径，把文本偏移翻译成 text_id：

```json
{
  "script": "snr0",
  "entries": [
    { "id": "snr0.c3.s2.e1", "trigger": { "kind": "port_entry", "port": 0 }, "scope": "public",
      "match": { "type_lt": 130 }, "start": "n0" }
  ],
  "nodes": {
    "n0": { "op": "if", "cond": { "field": "person[12].loyalty", "cmp": ">=", "value": 50 }, "then": "n1", "else": "n5" },
    "n1": { "op": "say", "text": "dos-zh:SNR0.MES:byte:0000123A", "speaker": "person[12]", "next": "n2" },
    "n2": { "op": "choose", "menu": "menu:12", "branches": ["n3", "n4"] },
    "n3": { "op": "call_service", "service": "economy.add_money", "args": [1000, "story"], "next": "n4" },
    "n4": { "op": "end" }
  }
}
```

- 指令集（`op` 清单）在 ST-1 中由转换工具作者定稿，写入 `docs/architecture/story-ops.md`，每个 `op` 注明对应的原版操作码和研究出处。
- 绑定表翻译不了的引用，转换工具**报错退出**，不得静默跳过或猜测。
- 转换结果是确定的：同样的输入得到逐字节相同的输出。

## 5. 规则与执行器

| 文件 | 内容 |
|---|---|
| `entry_selector.gd` | 入口选择：公共通配 type<130，个人 type<100；首个匹配后正文失败**不再**尝试下一条（R03） |
| `event_runner.gd`（流程） | 执行节点；`say`、`choose` 等经 `ctx.ui`；业务动作经 `ctx.services`；随机用 `ctx.rng.story` |
| `story_vars.gd` | 变量槽：数值与引用共用一个槽，写数值会覆盖原先的引用；进入入口时清 V63；F1 清 4 字节旗标（R02） |
| `exit_requests.gd` | 退出请求：F0/F1 只记录请求并继续执行，退出后先处理 F0 再处理 F1；F2 立即停止；F8 清返回控制并继续（R04） |
| `route_rules.gd` | 六路线与结局静态条件 |
| `task_rules.gd` | 12 种任务模式；运输任务先尝试装货再推进，货舱满时装入 0 也推进；目标国可为 7；奖惩按整数位宽回绕（R06） |

## 6. 对外服务 `StoryService`

```gdscript
class_name StoryService extends RefCounted
func run_port_entry_hooks(ctx: FlowContext, port_id: int) -> FlowResult
func run_building_hooks(ctx: FlowContext, port_id: int, building_id: int) -> FlowResult
func run_pre_battle_hooks(ctx: FlowContext, battle: BattleSetup) -> FlowResult     # 个人 A1 再公共 A1
func run_post_battle_hooks(ctx: FlowContext, outcome: BattleOutcome) -> FlowResult  # 公共 A2 再个人 A2
func run_periodic_hooks(ctx: FlowContext) -> FlowResult                             # 由 K05 周期表调用
func list_tasks(port_id: int) -> Array[TaskOffer]
func run_task_accept(ctx: FlowContext, port_id: int) -> FlowResult
func run_task_report(ctx: FlowContext, port_id: int) -> FlowResult
func get_route_progress() -> RouteProgress
```


### M3-D 新增（CONTRACT 10）

```gdscript
func run_sea_day_entry(ctx: FlowContext) -> void   # A0：海上日入口、首个 G 门之前；同日只一次
func adopt_current_day(state: GameState) -> void   # 读档恢复与非零 tick：采用当天，不补跑
func reset_battle_diplomacy_story(ctx: FlowContext) -> void   # 仅公共章/节与 16..18 旗标
```

- 同日去重标记存于 `StoryState.runtime_slots` 的保留键 `system:sea_day_entry`（seen/year/month/day，缺省为 0），写入权属于 K11；time 域只调用上面两个方法。
- 包 ID `system` 为保留字，`ContentPackLoader` 拒绝同名扩展包。
- 战前战后钩子：个人 A1 → 公共 A1；公共 A2 → 个人 A2；A1 返回 FFFF 时战斗以结果 8 结算。每个 bank 只有一个原版脚本（实现以此为前提）。

### M3-E 新增（CONTRACT 11）

- 原生操作 `E8`（直接单挑）接入 `CombatService.run_duel`：参数 `scenario` 是原版人物号（中文 37577→ADF8 person getter，字段名为旧导入兼容保留），不领奖，不把中点布尔改成海战 6/7 或剧情返回值；战斗服务未装配时按未接入诊断。
- `selector6`（单挑余额）由 `StoryProjection` 经 `Services.get_duel_balance(ctx)` 读取，不再出现具体战斗服务类型；余额生命周期见 [K12](combat.md) §5。全部中文 SNR 的 5 处 selector6 都由紧邻 E8 支配，不增加存档余额字段。

### M3-F 新增（CONTRACT 12）

```gdscript
func bind_state(state: GameState) -> void                               # Services.for_state 装配时调用；换状态清临时结局记录
func list_tasks(port_id: int) -> Array[TaskOffer]                       # 只读三行快照
func run_task_accept(ctx: FlowContext, port_id: int) -> FlowResult      # 商会 job（中文 32001）
func run_task_report(ctx: FlowContext, port_id: int) -> FlowResult      # 公共 selector6 报告
func run_palace_tasks(ctx: FlowContext, port_id: int) -> FlowResult     # 王宫觐见的任务部分（中文 2F723）
func get_route_progress() -> RouteProgress

class_name TaskOffer extends RefCounted     # 瞬时查询结果，不是持久任务副本
var row: int = 0                            # 0..2
var mode: int = 0                           # 任务模式 = u8(V[row]) + 1
var seed_snapshot: int = 0                  # V[row+3]
var port_id: int = -1

class_name RouteProgress extends RefCounted # 瞬时只读投影，不存档
var hero_id: int = -1
var chapter: int = 0                        # personal_phase 低字节
var section: int = 0                        # personal_phase 高字节
var ending_node: String = ""                # 该主角的中文 F4 节点 ID
var ending_kind: int = -1                   # 0..5，与 story.ending 的 kind 一致
var at_ending_node: bool = false            # 仅当本状态实际执行到该 F4 节点；phase 相等不算
```

- **任务主体仍在 SNR0**：12 种模式由真实转换脚本和既有 `EventRunner`/`StoryVars`/`ExitRequests` 推进，不另建任务状态机。`list_tasks` 消费进建筑 selector6 已生成的 V0..5，不重新播种；有活动任务或 16/17 旗标同时为真时返回空。`run_task_accept` 选中后按当次 V3+r 写 V8，再走公共 selector6；活动任务改走帮助/线索原生分支。
- **王宫**：所在港国低 4 位与主角国相同且 flag17 时先走公共 selector5（原生接受），然后个人 21 → 公共 21；普通 MENU55 国王对话由 K13/K15 接手（返回 `data.ruler_menu_ready`）。
- **王宫邀请 flag17（#236）**：剧本只清不置，原生写入由 `RoyalInvitationFlow` 承担，经 `run_pub_invitation`（K08 请客回答之后，中文 2B048..2B071）与 `run_harbor_invitation`（K13 普通港码头离队劝阻之后、菜单之前，中文 2DB31..2DBB2）调用。共同门为公共 phase 低字节 0、flag16 或 flag17 为真且 flag18 为假（`TaskRules.invitation_armable`）；码头另要求 `(港口国 AND 7) XOR 主角国` 低 4 位为 0。通过后 409/410+国/416 追加到同一页、等待一次，然后置 flag17；不抽随机。请客回答之后的顺序（`PubTreatFlow`）：先走 2AE01 任务线索（`StoryService.run_pub_treat_hint` → `PubTreatHintFlow`，只读任务门、不写任务；接手了就结束），再走邀请段；没有被邀请且商业值大于 0 时走 2B074 七国传闻（`PubTreatRumorFlow`）。原先的 `pub.treat_quest_unwired` 诊断已不再使用。
- **随机流**：脚本内用 `ctx.rng.story`，原生讨债/买图/线索用 `ctx.rng.main`；原版抽样域 42/58 港口与 79+R41 人物具名为 `TaskRules.ORIGINAL_*`，扩展实体不进入原抽样（n=1 仍抽一次，中文 31F21→09FC4）。
- **酒馆**：K08 `PubMeetFlow` 交谈/招募与饮酒在普通业务前经 `TaskNativeFlow.matches/action` 截取（CH2B6A0/2B908、2B583），饮费先付、拒买图不退款。
- **结局 `F4`**：`kind` 为数字 0..5（取代原先的字符串 `normal`）；只清 `SessionSettings.enabled_option_1/6`（CA4 02h/40h，经批准的跨领域写入，见[基础契约](../core-contracts.md) §9）；发 `story.ending({hero: 当前主角 ID, kind})`，返回 `RETURN_TO_TITLE`（`data.reason = "ending"`），终止 VM，不提交延迟的 F0/F1。参数为 0F 等 0..5 之外的值时只诊断 `story.f4_save_branch_pending` 并回标题，不伪装第七结局（保存支线属 K13）。
- **事件语义**：`story.task_completed(task)` 表示观察到公共 phase 低字节由非零变为零，拒绝、放弃、逾期也会触发，不等同成功领奖；`story.task_accepted(task)` 只在商会接受后发出，王宫原生接受不补发；B1（11-03）起 `task_accepted` 另带接委托港 `port`，`task_completed` 另带 `port`、交差前的 `TaskRules.current` 快照 `snapshot` 与交差前后现金差 `reward`（委托卡片用，只读）；另有 `story.task_location(port_id)`。`run_task_report` 与建筑 selector6 共享公共报告语义，父层不得无条件重复调用。
- **替换保护**：`EventRunner`、原生 choose/C9/E9 在 UI 返回后先检查 `GameState` 与 `Services` 是否仍为原对象，否则返回 `LOAD_REQUESTED`，不写回答案。
- **格式缓冲（#191）**：原 4702C8 是共享 scratch，C8/D4/FA 经 43E1D0、C9 经 43E440 覆盖；E9 不格式化，询问沿用最近一次格式结果。`EventRunner.last_formatted_ref` 跨事件保留这一结果，只在内存、归属当前 `GameState`，新游戏或读档换状态即失效，不进存档（原版缓冲也不在存档主体）。会话内无前值时（原版沿用进程残留，内容不定）E9 改问现代兜底句 `ui:story.confirm_fallback`，答是照原版放弃（现代化改动，RC-200，用户 11-03 选 B；ACC-M09-TASKS-C35）。
- **演出指令（#203，CONTRACT 18）**：C8 经 `UiPort.append_text` 只追加文字、不等待；C7 经 `UiPort.wait_continue` 显示继续标记并等待，连续 C8 拼成一页。C0/C3/C4/C5 由 `StoryWindowStack` 维护当前窗口与最多 2 层的窗口栈，CC/CD 头像、CB 插图只发 `story.window`/`story.portrait`/`story.illustration` 事件，由表现层承接。窗口栈跨事件保留、只在内存，归属的 `GameState` 被替换即重建。载荷见 [基础契约](../core-contracts.md) §7 M5-C。
- `EE` 改为可用货舱查询（`FleetService.get_story_free_cargo`），见 [story-ops](../story-ops.md)。

## 7. 结局

中文版六个普通结局（F4）先给一次存档机会（DEC-SAVE-POINT 的结局存档），取消存档不取消结局；然后进入结局演出，结束后回标题（R05，MOD-12:EFFECTIVE:R05）。由本模块发出 `story.ending(hero, kind)`，K13 接手。

## 8. 事件

`story.event_started(entry)`、`story.event_finished(entry)`、`story.var_changed(slot)`、`story.task_accepted(task)`、`story.task_completed(task)`、`story.ending(hero, kind)`。M3-F 起 `story.ending` 的 `kind` 为数字 0..5，并增加 `story.task_location(port_id)`；任务事件语义见 §6 M3-F 补充。

## 9. 子任务

| 子任务 | 内容 | 依赖 |
|---|---|---|
| ST-1 | 转换工具：解析、绑定翻译、指令集定稿、全量转换与统计校验 | 研究绑定合同 |
| ST-2 | 入口选择与变量槽 | K02 |
| ST-3 | 事件执行器（流程）与退出请求 | ST-1、ST-2 |
| ST-4 | 战前战后钩子、周期钩子 | ST-3、K12 |
| ST-5 | 公共任务 12 种模式 | ST-3、K08 |
| ST-6 | 六路线与结局 | ST-3 |

## 10. 测试要求

- 转换：节点、入口、绑定数量与研究统计一致（24731 / 745 / 878）；每个节点都可达或登记为不可达。
- ACC-M09-BINDING、ACC-M09-VM、ACC-M09-ROUTES、ACC-M09-TASKS；ACC-X-STORY-STATIC；ACC-X-NATURAL-ROUTES。
- 执行器：入口不重试、变量槽覆盖、退出请求顺序各有专门用例。

## M5-B F4/CA 接入（替代上文 M3-F 阶段占位）

- F4参数0..5或0F返回`GAME_OVER(value=kind,data.reason="ending")`并终止VM；0..5清CA4的02/40，0F仅清02保留40。其他参数诊断并取消，不伪造普通结局。父调用链必须原样上抛，在CalendarService忙/关闭守卫前保留结局返回，catch_up不继续消费后续时段。CAF=82仅原地图缓存失效，不新增存档字段。
- CA按中文处理器发`audio.music`请求；瞬态播放器current/dirty不入GameState。`story.f4_save_branch_pending`与CA未接线诊断已被真实流程替代。出处及版本SHA见[M5-B研究](../../validation/m5-b-research.md)。

- 结束后的表现由core固定spec投影和GameSession.ending_presenter统一驱动；主线与生涯均可替换EndingStageBase.play。未绑定逐文本等待保持UiPort原随机语义；绑定返回false仅诊断并回标题，不重放。退休保留1016并新增保存/只读现代统计，属于6230592924批准差异，不反推为原MAIN行为。

表现等待后owner已替换时，优先返回LOAD_REQUESTED并保留新state；该分支不因presenter返回false而回标题。
