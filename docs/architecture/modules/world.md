# K10 世界模拟 `core/rules/world/`、`core/flows/world/`

## 1. 职责与边界

负责：NPC 舰队的目标、调度、移动、停港、投资交易与 NPC 之间的自动战；国家外交、港口归属与周期结算；风、洋流、天气、疾病与鼠害；海上事件（10 类处理）；探索、发现物、报告、宝图；主角名声的统一写入；国家情报。

不负责：玩家航行（K07）；玩家参与的海战（K12）；剧情（K11）。

## 2. 需求与研究来源

REQ-M08-NPC、REQ-M08-NATION、REQ-M08-WEATHER、REQ-M08-EXPLORE；MOD-08:EFFECTIVE:R01–R06。

## 3. 拥有的状态

NPC `Fleet`；`NationState`；`PortState` 的归属与状态；`RegionState`；`DiscoveryState`；`HeroFame`（统一由本模块写入）；`Notable`（与 K11 共有，按字段划分）；`DailyState` 中属于世界的布尔。

## 4. 规则

| 文件 | 内容 |
|---|---|
| `npc_rules.gd` | 近处逐 tick、远处按日时隙、停港等待各自的门（R02）；投资交易用低 16 位乘积和有符号长除法（R03） |
| `auto_battle_rules.gd` | NPC 之间自动战：预算取双方入口强度；退场目标仍可反击（R03） |
| `nation_rules.gd` | 外交按原顺序使用已更新的值（R02）；月度结算 |
| `weather_rules.gd` | 天气预告、开始、损耗、结束分阶段取随机（R04） |
| `sea_event_rules.gd` | 事件队列：先清坐标、施效、补队列再跳过瞭望；40 条读完后坐标 0、类型保留旧值、BYTE 游标继续回绕（R05） |
| `explore_rules.gd` | 登陆、发现判定、报告；中文版探索类型 1/5 共同伤亡；宝图取首个 80..89，两次 R2 先于确认和资金门（R06） |
| `fame_rules.gd` | 名声增减与上限 |

## 5. 对外服务 `WorldService`

```gdscript
class_name WorldService extends RefCounted
# 周期步骤（由 K05 周期表调用）
func npc_day_slot(ctx: FlowContext) -> FlowResult        # 可能引发 NPC 与玩家遭遇
func weather_day(rng: GameRng) -> void
func nation_month(rng: GameRng) -> void
# 航行中
func run_sea_step(ctx: FlowContext) -> FlowResult        # 天气、局部 NPC 与遭遇判定（海上事件与瞭望在 INC 与追赶之后，见 sailing-core）
func run_weather(ctx: FlowContext) -> FlowResult         # 环境回调（K05 DaySchedule.environment）
func run_daily_disease(ctx: FlowContext) -> FlowResult
func rename_supply_port(port_id: int, value: String) -> bool
func run_landing(ctx: FlowContext, site_id: int) -> FlowResult
# 查询与修改
func get_port_owner(port_id: int) -> int
func set_port_owner(port_id: int, nation: int, cause: StringName) -> void
func get_relation(a: int, b: int) -> int
func add_fame(kind: StringName, delta: int, source: StringName) -> void
func get_national_info(nation: int) -> NationalInfo       # 读缓存，不现场重算
func list_npc_fleets_near(pos: Vector2i, radius: int) -> Array[Fleet]
func mark_discovered(discovery_id: int) -> void
```


### M3-D 战斗写回入口（CONTRACT 10）

`get_relation(a, b)` 由诊断桩改为实装，签名不变。新增（均返回 bool，无效 `uid`/越界拒绝并诊断）：

```gdscript
func commit_battle_relation(a: int, b: int, value: int) -> bool
func commit_battle_friendliness(nation: int, value: int) -> bool
func commit_battle_fame(values: Dictionary) -> bool
func commit_battle_fleet(fleet_uid: int, values: Dictionary) -> bool   # goods_amount 按 s16 写入
func send_battle_fleet_home(fleet_uid: int) -> bool                    # 只复用 NpcMissionRules.home
```

范围限于中文 15B84..15DDF 的战斗结算；投资、月度结算、港口归属仍属 WD-2/WD-3。

### M3-E 国家月结、NPC 经济与设施入口（CONTRACT 11）

`get_port_owner`、`set_port_owner`、`get_national_info`、`nation_month` 由桩改为实装，签名不变；三者读写同一 `NationState`/`PortLocation` 状态，不另建关系副本，情报查询读缓存、不抽随机。`set_port_owner` 对无效港口或国家（超出 `NationDomain.PIRATES`）诊断并不改。

```gdscript
# 装配：由 Services.for_state 调用；不反向持有 Services，避免 RefCounted 循环
func bind_domain_writers(fleet_service: FleetService, economy_service: EconomyService) -> void
func domain_context() -> FlowContext          # 只含 world/fleet/economy 的领域上下文
func nation_month(rng: GameRng) -> void        # 中文 MONTH-NATION 子链；缺 writer 时一次诊断并跳过
# 周期步骤（K05 周期表按名调用，均为 func <name>(ctx: FlowContext) -> FlowResult）
#   日：ports_daily、special_ports_daily
#   月：season_items_monthly、bank_monthly、ports_monthly、nation_profit_monthly、
#       nation_strategy_monthly、relations_monthly、merchant_rebuild_monthly、
#       convoy_rebuild_monthly、voyager_rebuild_monthly、commander_activate_monthly、
#       aid_monthly、free_personnel_monthly、rival_growth_monthly、ships_monthly
# 王宫 / 旅馆有界入口（K08 设施流程调用）
func request_lodge_rest() -> void                       # 只提交过夜标记，时间由父流程推进
func palace_nation(port_id: int) -> NationState         # 以所在首都决定宫廷国家，不用主角国籍
func consume_palace_gold(nation_id: int, expected: int) -> bool
func consume_palace_ship(nation_id: int) -> bool
func palace_defect(port_id: int) -> bool                # 改国保留身份高位、爵位及赠船次数
```

- 周期表中 `bank_monthly`、`ports_monthly`、`free_personnel_monthly`、`rival_growth_monthly`、`ships_monthly` 由 `economy.*`/`fleet.*` 改为 `world.*` 步骤；K10 计算，再经 K08/K09 有界写入入口提交（`EconomyService.apply_world_*`、`FleetService.commit_world_*`）。
- 国家 `1D1BC` 按所有目标 → 所有策略 → 所有目的港三轮执行；关系按升序原位更新。利润存 u16、消费按 s16。港口归属只在支持 writer 成功后改变并发事件，拒绝时保持原归属并诊断。
- 人物再生用 `GameData.name_part`；缺 NAME 索引只跳过该再生者（已装配 `WorldService` 按会话 `warn_once`），后续人员移港与随机继续。扩展港没有原版 ordinal 时跳过，不挤入原版 6 国 / 70 舰队 / 120 人物随机域。
- 舰队重启直接写舰队坐标，登记为本批 K07 边界例外。
- `EncounterFlow.run(ctx, world, attacker, target, remote: bool = false, rng: GameRng = null)`：增加 `rng` 尾参，由调用流传入；NPC 互战（`NpcAutoBattle`）为空时按攻击者域选流（原版域 `rng.main`，扩展舰队 `rng.ext`）。NPC 互战不进入玩家海战，不发 `world.npc_battle` 表现事件，只用既有领域事件与 `FlowResult` 标志。
- 停港流程由 `NpcPortRules` 移为 `core/flows/world/npc_port_flow.gd` 的 `NpcPortFlow`（UID 保留），整备 / 投资 / 交易 / 降序槽自动战顺序不变；规则目录不再引用流程层。`NationPlan`/`NationProfit` 只依赖纯 `NationDomain`。
- `last_dispatch_nation` 不持久化，读档后为 -1，异常分支随机序列可能不同（NR-M3E-05）。

### M3-F 跨领域写入登记（CONTRACT 12）

- `Fleet.objective` 归本模块所有。经批准的唯一例外：K07 自动到港 `AutoPilotRules.select_target(..., exact = false)` 把玩家舰队 `objective` 清 0（原 auto-port 清 +0x1B）；任意点选择不写 `objective`，其临时投影只在副本上清零。见[基础契约](../core-contracts.md) §9、[K07](navigation.md) §5。
- 王宫任务入口（`StoryService.run_palace_tasks`）读取 `NationDomain.location` 的港国判断宫廷归属，不写本模块状态。
- #94：任务、反应、外交、NPC 编排里的原版舰队身份改用 `BattleFleetRoles`/`NationDomain` 具名谓词（`position`、`national`、`class_range`、`selector_shift`、`reactive_pirate`、`rear_position`、`convoy_position`、`NationDomain.fleet_slot`），随机取用次数与遍历顺序不变；`DaySchedule.ORIGINAL_SCHEDULE_SLOTS = 70` 是原调度游标上界，不是实体数量上界。

## 6. 流程

| 流程 | 说明 |
|---|---|
| `SeaEventFlow` | 海上事件的玩家可见部分（提示、选择） |
| `EncounterFlow` | 遭遇**判定**：NPC 舰队的 mode4→5 写入、玩家 rank0 时攻击方回家（exchange tick 18..53 门）、触发后调用 `combat.run_battle`；双方都不是玩家时转 `NpcAutoBattle`（M3-E）。遭遇对话、逃跑、投降属于 MOD10 战前阶段，由 K12 实现（#67 裁决 6205181812） |
| `LandingFlow` | 登陆探索、发现、报告 |
| `TreasureMapFlow` | 宝图 |

## 7. 事件

`world.weather_changed(region)`、`world.sea_event(kind)`、`world.port_owner_changed(port, nation)`、`world.discovered(id)`、`world.fame_changed(kind, value)`、`world.npc_battle(a, b, result)`。

## 8. 关键规则约束

- 见第 4 节各条出处。另：同一夜新生成的鼠害、坏血病当夜就施效（R04）。
- NPC 与国家的处理顺序决定结果，必须照周期合同；不得为了“效率”合并或重排。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| WD-1 | NPC 舰队调度与移动 |
| WD-2 | NPC 投资交易、自动战 |
| WD-3 | 国家外交、港口归属、月度结算、情报缓存 |
| WD-4 | 风、洋流、天气、疾病 |
| WD-5 | 海上事件 10 类 |
| WD-6 | 探索、发现、报告、宝图 |

## 10. 测试要求

- ACC-M08-NPC、ACC-M08-NATION、ACC-M08-WEATHER、ACC-M08-EXPLORE 全部用例。
- 事件队列 40 条读完后的回绕行为。

## M5-A 实施状态（CONTRACT 16，PR #150）

- 物品父流程（#145）：`WorldService.run_items(ctx)` 由 `ItemUseFlow.run(ctx, world)` 实现，海上菜单（中文 261CD）与海战命令 6（中文 1091B）共用；不推进时间，海战中不消耗行动。
- 选择器 `ItemUseFlow.picker` 返回 `ItemMenuSpec`，选择值为随身槽下标，同一 ID 多槽各占一行；物品详情（MENU33）与动作菜单同次显示（#148 批准 6226925915）。
- 已接入效果：怀表（20/40 分钟格式）、远眼、猫、鼠药、香油、酸橙汁。香油仍只由既有 `apply_cure` 抽一次 R6；应急物品在 `show_text` 返回之后经 K08 `remove_first_carried_item` 删首个同 ID 槽。缺 K08 时在治疗与随机之前拒绝（`item.remove_unwired`）。
- 未核的测量仪器与地图保守诊断 `item.measure_unwired`/`item.map_unwired`，零写入零随机；ID 专属效果按原版稳定 key 匹配，扩展物品按类别分派。
- `world.saved_sea_origin_unwired` 只修正过时注释，键保留。
