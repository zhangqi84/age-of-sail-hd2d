# K12 战斗 `core/rules/combat/`、`core/flows/combat/`

## 1. 职责与边界

负责：海战（初始化、部署、玩家 8 种命令、AI、移动、炮击、接舷、伤害、结束判定、结果码、俘获与战利品）与单挑（主动单挑、剧情单挑两类）。

不负责：战前战后剧情（K11 钩子）；战斗外的船只与人物状态维护（K09，结果经其服务写回）；NPC 之间的自动战（K10）。

## 2. 需求与研究来源

REQ-M10-INIT、REQ-M10-COMMAND、REQ-M10-RESULT、REQ-M10-DUEL；MOD-10:EFFECTIVE:R01–R06。规则合同版本：rules release-v7、outcomes release-v2、duel release-v3，按研究 integration.json 联合使用。

## 3. 拥有的状态

战斗是**临时状态** `BattleState`，不进存档（战斗中不能存档）：

```gdscript
class_name BattleState extends RefCounted
var sides: Array[BattleSide]      # 4 方，每方 10 个潜在槽
var map: BattleMap
var round_seq: int                # 内部序位，用于 tick（K05）
var log: Array[TextRef]
```

战斗结束后由本模块经 `fleet`、`economy`、`world` 服务把结果写回 `GameState`。

## 4. 规则

| 文件 | 内容 |
|---|---|
| `deploy_rules.gd` | 部署：失败重抽且**没有**重试上限；海岸转换先于占位；不新增“船员非零”或“盟友”条件（R03） |
| `order_rules.gd` | 槽序：节点低 4 位先为原船槽，旗舰重排后为战斗序号；旗舰初始命令覆盖此前普通命令（R02） |
| `command_rules.gd` | 玩家 8 种命令 |
| `ai_rules.gd` | 敌方 AI |
| `damage_rules.gd` | 炮击、接舷、伤亡 |
| `result_rules.gd` | 结果码：8 跳过结束奖励但允许后续外交和 A2；5/7 提前停止（R05） |
| `loot_rules.gd` | 补给战利品 `u16(multiplier * u16(free)) // 100`；货池、水粮换算按各自位宽（R04） |
| `duel_rules.gd` | 单挑：主动单挑返回 1 表示接受；独立的剧情单挑不自动走海战清算（R06） |

## 5. 对外服务 `CombatService`

```gdscript
class_name CombatService extends RefCounted
func run_battle(ctx: FlowContext, setup: BattleSetup) -> BattleOutcome
func run_duel(ctx: FlowContext, setup: DuelSetup) -> DuelOutcome
func get_battle_state() -> BattleState        # 表现层读取，战斗外为 null
func get_battle_unit(unit_id: int) -> BattleUnit         # M4-C；按 BattleUnit.id() 查，只读，未命中或战斗外为 null
func list_visible_units() -> Array[BattleUnit]             # M4-C；逻辑视窗内耐久 > 0 的单位
func get_terrain_class(cell: Vector2i) -> TerrainClass     # M4-C；enum TerrainClass { WATER, COAST, LAND }

class_name BattleOutcome extends RefCounted
var result_code: int          # 原版结果码，保留数值，便于对照研究
var kind: Kind                # 由结果码映射出的枚举
var flow_result: FlowResult
var pre_result: int           # 战前分支结果，经验基数用（M3-D）

class_name BattleSetup extends RefCounted
var attacker_fleet_uid: int
var defender_fleet_uid: int
var terrain_samples: PackedByteArray   # 可选 36 格；为空时由世界地图采样
```

- `run_battle` 与 `get_battle_state` 于 M3-D 实装；`run_duel` 于 M3-E（CB-5）实装，M3-D 登记的接舷路径单挑门跳过偏差随之消除，门槛按中文调用链为 R15/Rcrew（见 `docs/validation/m3-e.md`）。
- 随机只用 `rng.main`；原逻辑视窗内的命中动画额外消耗 R2（通常 2 次，远程 3 次）在规则层发生，表现层不得再消耗。
- `BattleState` 不进存档；持久结果由各领域写回入口提交。

### M3-E 单挑（CONTRACT 11）

```gdscript
func run_duel(ctx: FlowContext, setup: DuelSetup) -> DuelOutcome
func get_duel_balance(ctx: FlowContext) -> int

class_name DuelSetup extends RefCounted      # 临时入口参数
var player_id: int = -1
var opponent_id: int = -1
var mode: int = 1              # 1：玩家在边 0；0：玩家在边 1
var naval: bool = false        # 海战接舷单挑时为 true，须同时给出 battle 与 target
var battle: BattleState
var target: BattleUnit

class_name DuelFighter extends RefCounted    # 中文 17690 双方 7 字节装备与 1666D 人物属性的只读快照
var person_id: int
var swordplay: int
var battle_level: int
var family: int
var weapon: int
var armor: int

class_name DuelOutcome extends RefCounted
var balance: int = 100         # 余额与海战胜负分开
var exchanges: int = 0         # 最多 20 次交换；超时不等于胜利
var midpoint_success: bool = false
var result_code: int = 0       # 原结果 6/7 交既有海战结算
var flow_result: FlowResult
```

- 两类单挑：剧情直接单挑（E8/selector6）与海战接舷单挑。入口先校验 setup、人物、装备与写回服务，再消耗随机；重入、无效 mode、缺人物、海战缺 fleet 服务均返回 `CANCELLED` 的 `DuelOutcome` 并诊断。
- 武器表用中文 `17698`，护具用 `176B3/176B7/176B9` 分支（`DuelEquipment`）；装备缓存属于单挑会话，读档或退出后失效。随机只用 `rng.main`，UiPort 不得多消费。
- 接舷单挑门（`DuelChallengeFlow.attempt`）：`AttackFlow.run(..., player_command: bool = false)` 与 `DuelChallengeFlow.attempt(..., player_command: bool = false)` 为兼容尾参，唯一传 true 的是 `PlayerTurnFlow`。玩家门只在 `player_command` 为真且出手者是玩家旗舰、目标是敌方旗舰时进入（770 确认 → 玩家门随机，失败 771）；玩家僚舰即使显式传 true 也不进入玩家门，AI 控制的玩家方舰船走普通接舷，不弹 770、不抽单挑门。敌方旗舰接舷玩家旗舰时走敌方门，单挑前后余额按 `u8(200 - balance)` 反向（中文 13BE9）。
- `get_duel_balance` 生命周期：新服务为 0；直接单挑开始置 100；海战 setup 开始置 100，同一海战换对手再置 100，同对手沿用；运行中返回本次交换后的实时值；结束后同一状态会话保留最近余额。余额和对手缓存都不入存档；查询时 `ctx.state`、`ctx.state.calendar` 或 `ctx.services` 与开始时不同即返回 0。这是现代会话失效策略，不声称原版加载器清零（中文 DS:9C2A 不在存档主体内）。
- 全部 7 个中文 SNR 的 5 处 selector6 读取都由紧邻 E8 支配，所以不在存档 schema 增加余额字段（证据见 `docs/validation/m3-e-review-evidence.md`）。剧情只经 `Services.get_duel_balance(ctx)` 读取（[基础契约](../core-contracts.md) §9）。
- 本批战斗/援军分类与 `NationRivals` 三处槽判断共用 `BattleFleetRoles`（`original`/`national_front`/`rear_voyager`）；main 既有分散判断由 #94 跟进。

## 6. 流程 `BattleFlow`

1. 援军选择：每选中一支即显示援军提示（中文 MESSAGE 57D6 / 57F3）并等待，先于全部初始化随机。
2. 初始化与部署（中文实际调用顺序为初始化先于 A1，M3-D 更正）。
3. `story.run_pre_battle_hooks`（个人 A1 再公共 A1）。取消时置 8 并返回 FFFF；V63 任一路径都绕过遭遇对话（`M10-B-PRE-ROUTES`）。
4. 遭遇对话：防守方可逃跑（Luck+航海 > R150 置 3）或投降（按国籍与海盗门槛 1000/10000 处理金钱与货物，置 9）（`M10-B-PRE-FLEE-SURRENDER`）。这一段由 K10 `EncounterFlow` 判定触发后进入，属于 K12（#67 裁决 6205181812）。
5. 每回合：`await ctx.ui.battle_input(spec)` 取命令 → AI → 移动、炮击、接舷 → `calendar.battle_round(seq)`。
6. 结束判定 → 结果码。
7. 俘获与战利品：分阶段提交，后面的取消**不**撤销前面已提交的钱、物、船（R06）。
8. 写回 `fleet`、`economy`、`world`（名声）。
9. `story.run_post_battle_hooks`（公共 A2 再个人 A2）。

清算的完整顺序以中文 15DDF（对应英文 16040）为准：剩弹回写 → 5/7 终止 → 失船与经验 → 终局显示 → G 检查 → 外交 → 舰队重算与非玩家解散 → 公共 A2 → 个人 A2 → 对手末尾台词。结果 8 只跳过终局显示、名望与战利品。

## 7. 事件

`combat.preparing(attacker, defender)`、`combat.started(attacker, defender)`、`combat.round(seq)`、`combat.shot(attacker, target, damage)`、`combat.boarded`、`combat.ship_sunk(id)`、`combat.ended(result_code)`、`combat.duel_round`、`combat.duel_started(player_id, opponent_id, naval, mode, player_side)`、`combat.duel_ended(balance, result_code)`（后两个为 M4-C 新增）。

`combat.preparing` 在初始化完成、战前剧情与对话之前发，海上视图据此停航；`combat.started` 在战前对话选定交战之后、低忠诚离队之前才发，表现层据此切进海战画面。战前逃跑、投降、取消（结果 3/9/8）以及对方认输（结果 2）都不发 `combat.started`，只发 `combat.ended`（A2 海上 12，现代化改动：被袭三选在海上视图里选）。只改事件时机，不改规则与取随机。

## 8. 关键规则约束

见第 4 节各条出处。战斗中每 10×4 序位 tick 加 1（K05）。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| CB-1 | 初始化、部署、槽序 |
| CB-2 | 8 种命令、移动、炮击、接舷、伤害 |
| CB-3 | 敌方 AI |
| CB-4 | 结果码、俘获、战利品、写回 |
| CB-5 | 单挑两类 |

## 10. 测试要求

- ACC-M10-INIT、ACC-M10-COMMAND、ACC-M10-RESULT、ACC-M10-DUEL。
- 部署重抽在固定种子下的次数与位置；战利品公式位宽边界。

## M4-C 补充（CONTRACT 15，PR #139）

- `BattleInputSpec.unit_uid`（默认 -1）：只由 `PlayerTurnFlow`/`PlayerMoveFlow` 填当前操船单位的 `ship_uid`；-1 表示无对应单位，视图不得标为当前船（#133，评论 6225286566 批准）。
- 只读查询 `get_battle_unit`、`list_visible_units`、`get_terrain_class` 均不消耗随机、不写状态。`get_terrain_class` 只解码地形低 5 位（中文 13E77..13FDC 地形 4..12：4 为陆，5..12 为岸）；弃船标记（15DDF 只改高位 0x80）不会被当作海岸，也不返回占船等状态。
- `combat.duel_started` 的 `player_side = 0 if mode == 1 else 1`；视图按它映射双方动作、名字与余额方向。
- `DuelFlow.MAX_EXCHANGES = 20`、`MAX_BALANCE = 200` 只是把原有字面量具名，规则与数值不变。
- 表现层（K15）经 `CombatViewHost` 按事件实例化 `battle.tscn`/`duel.tscn`，演出排队在输入前播完；立即（0）与 1 倍演出不改变规则结果与随机轨迹。

## M5-A 补充（CONTRACT 16，PR #150）

- 情报命令（命令 2，#146）：`InformationFlow.run(session, actor = null)` 七分支——0 本队、1 人物、2 本队船、3 敌队汇总、4 敌队人物（多支敌队时先选舰队，可取消）、5 敌船（只在视窗内选格，打开 `enemy_ship` 面板）、6 作战指示一览（只读表）。只读，不提交行动；取消回情报菜单或当前船。`PlayerTurnFlow.information(session)` 保留为兼容包装。
- 只读查询：`list_information_fleets`（非己方且有舰队，不按视窗过滤）、`list_information_targets`（他方、视窗内、未离脱、耐久非 0，不检查船员数）、`is_information_enabled(index, current_ship_uid)`（第 5 项要可行动目标；第 6 项从当前船之后的己方节点找可行动单位）、`list_operation_rows`。均不抽随机、不写状态。
- 物品命令（命令 6）：调用 `WorldService.run_items`，用后回到本船命令，不消耗行动（中文 1091B 固定返回 0）；缺 `WorldService` 时诊断一次 `combat.item_world_unwired`。
- `DuelSetup.player_side()` 统一求值，`combat.duel_started.player_side` 载荷不变。
- 删除：诊断 `combat.information_ui_unwired`、`combat.item_menu_unwired`，事件 `combat.information{kind}`，常量 `PlayerTurnFlow.INFO_OFFSETS`。新增诊断 `combat.information_service_unwired`、`combat.information_panel_unresearched`、`combat.information_serial_unresearched`、`combat.information_target_missing`（见[基础契约](../core-contracts.md) §9 M5-A）。
- 仍未知：原面板的随机关系、分页截断与地图取消标记；诊断保守，不扩大研究结论。
