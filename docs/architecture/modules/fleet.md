# K09 人物与船队 `core/rules/fleet/`、`core/flows/fleet/`

## 1. 职责与边界

负责：人物（伙伴、船长、航海士等）的名册、岗位、能力成长、经验、等级、工资、忠诚、离队；船只实例的取得、交换、释放、命名、改装和装备（炮）；船员人数、分配比例、健康；补给（水、粮、木材、炮弹）消耗；信息面板（估速除外的各项汇总）。

不负责：买船卖船的价格与交易（K08 调本模块服务）；海战中的伤亡计算（K12，结果经本模块服务写回）；疾病与鼠害的发生（K10，施效经本模块服务）。

## 2. 需求与研究来源

REQ-M07-PEOPLE、REQ-M07-SHIPS、REQ-M07-CONDITION、REQ-M07-SUMMARY；MOD-07:EFFECTIVE:R01–R06。

## 3. 拥有的状态

`Person` 全部；`Ship` 全部；`Fleet` 的船槽与船员分配；`ItemState` 的装备部分。

## 4. 规则

| 文件 | 内容 |
|---|---|
| `roster_rules.gd` | 名册上限（30）、岗位分配、离队条件 |
| `growth_rules.gd` | 经验、升级、能力成长 |
| `wage_rules.gd` | 工资报价（最小值按 unsigned16，MOD-07:EFFECTIVE:R02）、发薪 |
| `ship_rules.gd` | 船只实例生命周期、船槽、交换整理 |
| `crew_rules.gd` | 船员分配比例、健康、零船员健康显示 0 |
| `supply_rules.gd` | 每日补给消耗、缺水缺粮后果 |
| `summary_rules.gd` | 信息面板各项（逐阶段 16 位截断、符号与取整） |
| `equipment_rules.gd` | 炮菜单索引 0..6 对应炮型 1..7，0 表示未装备（R04） |

## 5. 对外服务 `FleetService`

```gdscript
class_name FleetService extends RefCounted
# 人物
func list_crew_members() -> Array[Person]               # 玩家队伍，原版顺序
func can_recruit() -> bool                              # 先查 30 人上限
func recruit(person_id: int, wage_tens: int) -> bool
func dismiss(person_id: int) -> void
func assign_post(person_id: int, post: Person.Post, ship_uid: int) -> void
func add_experience(person_id: int, kind: StringName, amount: int) -> Array[TextRef]   # 返回升级等提示
func pay_wages(ctx: FlowContext) -> void
# 船只
func acquire_ship(type_id: int, source: StringName) -> int   # 返回新船 uid
func release_ship(ship_uid: int) -> void
func rename_ship(ship_uid: int, name: String) -> void
func set_crew(ship_uid: int, sailors: int) -> void
func set_cannon(ship_uid: int, cannon_type: int, count: int) -> void
func repair(ship_uid: int, amount: int) -> void
func apply_damage(ship_uid: int, hull: int, crew_loss: int) -> void
# 补给与健康
func daily_consumption(rng: GameRng) -> Array[TextRef]
func apply_disease(kind: StringName, rng: GameRng) -> void   # 坏血病、鼠害等，由 K10 触发
func add_supplies(ship_uid: int, water: int, food: int, lumber: int, shot: int) -> void
# 查询
func get_fleet_summary() -> FleetSummary
```


### M3-D 战斗写回入口（CONTRACT 10）

K12 计算，K09 只校验 `uid` 与边界后按原版顺序写入；边界与 `ContentSpecs` 存档 schema 逐项一致，凡校验通过的值都能存档往返。

```gdscript
func commit_battle_ship(fleet_uid: int, descriptor_uid: int, ship_uid: int, values: Dictionary) -> bool
func commit_battle_inventory(ship_uid: int, values: Dictionary) -> bool
func commit_battle_person(person_id: int, values: Dictionary) -> bool
func capture_battle_ship(source_uid: int, slot: int, captain_id: int, condition: int, supplies: Dictionary) -> int
func commit_battle_disband(fleet_uid: int) -> bool      # 只清 duty/fleet 等字段，不删人物与实例
func release_battle_ship(ship_uid: int) -> bool         # 释放后保留 type_id=-1 记录
func commit_battle_goods(ship_uid: int, ids: Array, amounts: Array) -> bool
```

- 实例空槽真正被复用时，`ShipRules.retire_reused_instance` 结束旧 `uid`，新船分配新 `uid`；所有分配路径（船厂、剧情、俘获）共用这一步。旧描述符保留 raw 索引并变为悬空，不会指到新船（DEC-IDENTITY-REF）。

### M3-E 新增（CONTRACT 11）

国家月结的人物再生、链接与补船写回（K10 计算，K09 按允许字段整次校验后写入；NPC 模板不占玩家动态实例）：

```gdscript
func commit_world_person(person_id: int, values: Dictionary) -> bool
func commit_world_ship(fleet_uid: int, descriptor_uid: int, values: Dictionary) -> bool
func commit_world_admiral(fleet_uid: int, person_id: int) -> bool
func fill_world_ship(fleet_uid: int, slot: int, template_slot: int, cannon_type: int) -> bool   # ShipRules.fill_npc_template
func acquire_ship_at(type_id: int, slot: int, replace: bool = false, source: StringName = &"shipyard") -> int
```

- `acquire_ship_at` 增加兼容尾参 `source`，写入 `fleet.ship_acquired` 事件；造船厂默认 `shipyard`，王宫赠船传 `palace`。
- `charm`、`nav_level`、`battle_level` 的域改为 0..255，保留原版 BYTE（批准 6209957711、6210342008）；写入、验证与存档往返一致，其他属性仍为 0..100。charm 按原值显示、不钳 100；各业务公式自身的局部上限（如再生升级的 min100、成长阈值 min18）照旧，不等于持久字段上限。
- `fill_npc_template` 覆盖描述符后原动态实例可能保留，其回收/复用待 K09 合同，本批不擅自释放。

### M3-F 新增（CONTRACT 12）

```gdscript
func get_fleet_summary() -> FleetSummary   # FL-5 实装：SummaryRules.evaluate，只读、零随机，不刷新货舱缓存
func get_story_free_cargo() -> int          # 剧情 EE 只读查询
```

`FleetSummary`（`core/rules/fleet/fleet_summary.gd`，纯查询结果，不持久化）：

| 字段 | 含义（中文出处见代码注释） |
|---|---|
| `valid` | 引用缺失或炮型越界时为 false 并诊断 `fleet.summary_reference_invalid`；无玩家舰队返回默认值 |
| `battles` | 逐活动船 Battles 值之和，每船及总计取低 16 位（中文 22648..226A8；公式继承上游 fleet-info，待逐式重核，NR-M3F-01） |
| `crew`、`cannons` | 活动船船员、炮数 u16 累计 |
| `durability` | 活动船当前耐久最小值 |
| `health` | 健康加权：`u32(Σ crew×crew_health) / max(crew, 1)`，crew 为 0 时为 0 |
| `bottleneck_ship_uid`、`panel_speed`、`tacking`、`power` | 面板估速最低（严格小于才替换，平手保留首船）的限速船及其估速、逆风、动力；无活动船时 `-1`/`-1`/0/0 |

- 只统计 `activity == 1` 的描述符，按槽号顺序；炮表复用 K12 `CombatCoefficients`（中文 3DB3C/3DB4C），估速复用 `SpeedRules.panel_stages`。
- `get_story_free_cargo`：活动船（flags&0x30==0x10，即 `activity == 1`）逐船取实例容量减占用（`TradeRules.used_space`，水/粮按 s16），逐船 u16 累加；只读、零随机，不修正或写回异常库存（异常时诊断 `story.free_cargo_abnormal_inventory`）。替代原先误用的总乘员，见 [story-ops](../story-ops.md) `EE`。

## 6. 流程

| 流程 | 说明 |
|---|---|
| `CrewAssignFlow` | 调整各船船员比例：每按一次箭头立即写回，退出保留（MOD-07:EFFECTIVE:R03） |
| `PostAssignFlow` | 任命船长、航海士等 |
| `RenameShipFlow` | 船只命名（中文姓名输入规则见 K15） |
| `EquipFlow` | 装备炮与道具 |

## 7. 事件

`fleet.person_joined(id)`、`fleet.person_left(id)`、`fleet.level_up(id, kind)`、`fleet.ship_acquired(id)`、`fleet.ship_released(id)`、`fleet.supplies_low(kind)`、`fleet.crew_changed(ship_uid)`。

## 8. 关键规则约束

- 正常招募先检查 30 人上限；离队不套用相邻敌港人物的四门条件（MOD-07:EFFECTIVE:R02）。
- 付款、分配、命名可在改舱取消前就已提交（R03）。
- 面板估速、海战数、补给与健康遵守逐阶段 16 位截断、符号、取整（R05）。
- 交付后旧槽索引问题按 DEC-DEFECTS 修复为实体 `uid` 引用（R06 描述的是原版行为）。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| FL-1 | 名册、岗位、招募与离队 |
| FL-2 | 经验、成长、工资 |
| FL-3 | 船只实例、船槽、命名、装备 |
| FL-4 | 船员、健康、每日补给 |
| FL-5 | 信息面板汇总 |

## 10. 测试要求

- ACC-M07-PEOPLE、ACC-M07-SHIPS、ACC-M07-CONDITION、ACC-M07-SUMMARY 全部用例。
- 补给与面板公式的截断边界。


## M3-A FL-1 / FL-3 接入边界与决策

- `FleetService(state, data, events)`；名册提交接收上层已确认的工资（十金币单位），不在提交时重抽报价。报价、招募分数、工资月结和离队劝阻是后续设施/FL-2，`dismiss` 是共同离队提交入口，不冒充港口劝阻流程。
- `acquire_ship` 创建实例/描述符/空货舱；ShipTypeDef 的必填 template_* 字段携带名称、材质、船员容量及保留位，原版导入器从实例40..64提取，扩展包显式提供，不从型号最大人数猜容量，也不要求向动态ships初态塞模板。来源参数用于事件追踪；新订单、二手付款/估价、剧情赠船、捕获各自上层协议由所属模块调用本内核完成，不能仅凭来源字符串推定副作用。共同货舱比例25/50，复用槽保留未被原创建函数初始化的crew_health。
- swap_slots参数使用逻辑0..39，current描述符局部0..9、reserve描述符局部0..29；库存slot始终是逻辑0..39。转换集中在ShipSlotRules，不把储备局部slot当成库存slot。
- 当前船槽10、实例容量40、储备槽30是原版容量常量。满实例拒绝创建，按DEC-DEFECTS避免覆盖实例0。释放删除现代有效实体，uid永不复用；复用非活动描述符槽保留旧实例，符合B03的局部保留语义。
- `swap_slots/compact_slots` 成对移动描述符和货舱，以uid关联实例；当前孔允许非活动/建造中，储备孔不覆盖建造中，仅活动船向前移动。列表保持槽序。交付上层必须保留uid，整理后不得继续使用旧槽索引。
- 岗位流程分为 `PostAssignFlow.run`（三岗位）与 `run_captains`（船长、主角出菜单门）；命名以K04字节长度计量，中文上限14字节。普通改名取消返回，不回滚此前提交。购买时必须完成命名的外层协议由K08重试。
- `EquipFlow.run(ctx, fleet, ship_uid, unit_prices)` 接收K08已计算并筛选的炮型单价，菜单索引映射存储类型1..7，资金经EconomyService写入；同型增量、换型替换。该参数不是硬编码新价格表。炮型供应、稀有性、报价生成和道具装备界面留所属设施/后续任务，本批没有伪造这些业务。
- 本批新增菜单/提示提供稳定 `ui:fleet.*` 文案引用；最终K15界面文案装配未实现，与既有交易所流程的表现层边界一致。
- 测试覆盖名册满员、重复项、岗位拒绝/互换、取消、中文长度、同型累加/换型、付款后取消保留、槽复用、成对整理及序列化回读。FL-2/4/5的工资、成长、健康、补给与面板验收不属于本批。

## M5-A 实施状态（CONTRACT 16，PR #150）

- 情报只读投影（#143/#146）：`list_information_people`、`get_ship_info`、`get_person_info(person_id, own)`、`get_cargo_info`、`get_lord_info`、`get_fleet_info`，以及海上与海战共用的 `build_information_panel(id, info) -> InfoPanelSpec`。计算在 `core/flows/fleet/information_projection.gd`（`InformationProjection`，参数含 `FleetService`，因此不放 `core/rules/`）；文案构造在 `core/rules/fleet/information_text.gd`。不抽随机、不写状态、不刷新 `load_cache`。
- 海上情报 MENU26：`InfoMenuFlow.run`，海上与登陆开放，港内不开放；0 舰队、1 船只、2 人物、3 主公、4 货物已落地，第 5 项选货后的报价/技能提示与 6..9 项占位并诊断 `fleet.info_window_unwired`。
- 年结（#144）：`persons_yearly` 经 `PersonAgingRules.yearly` 让全体实际人物年龄按 BYTE 加 1（255→0），不按原版人数截断，扩展人物同规则；无随机、无事件。退休后继不在本批。
- 装备（#145）：`equip_item(item_id)` 为 `ItemState.equipped` 唯一写入口，已装备则取下，否则按随身槽重建三组；无随机。
- 战力公式 `SummaryRules.battles` 已按中文 22648..226A8 核对（低 16 位乘积、CWD、有符号商、无符号 min）；`fleet.summary_battles_research_pending` 诊断按工作包保留。
- #163：只读编排投影已命名为 `InformationProjection`，仍放在流程层。
