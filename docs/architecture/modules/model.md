# K02 数据模型 `core/model/`

## 1. 职责与边界

负责：游戏状态的类型化模型（`GameState` 及各实体类）、序列化（`to_dict` / `from_dict`）、新游戏初始状态装载、实体稳定 ID。

不负责：字段的业务修改规则（归各领域）；存档文件格式与读写（K14）；静态数据（K03）。

## 2. 需求与研究来源

REQ-M03-STATE、REQ-M03-LIFETIME。字段名、取值范围、初值来自研究状态目录（`state-catalog/dos-v6`）和 DATA1 第 15 号成员。

## 3. 模型类与写入权

模型只含数据。以下为概览，**逐字段以 [data-fields.md](../data-fields.md) 为准**；该生成表是唯一逐字段写入权权威。其他领域通过拥有者服务修改，表现层只读。

| 模型或字段范围 | 内容概览 | 写入边界 |
|---|---|---|
| Calendar、days_at_sea | 日期、tick、航行日计数 | K05；其他领域经时间服务 |
| PlayerState / PartyState / SessionSettings | 资金、身份、随身物品、设置 | 按逐字段表区分 K08、K13，不能按类笼统授权 |
| Person | 能力、等级、经验、忠诚、岗位、舰队、技能 | K09 |
| HeroFame / Notable / DiscoveryState / NationState | 声望、名人、发现物、国家状态 | 按逐字段表的拥有者 |
| PubNpc | 年龄、状态、港口、调查条件 | 年龄 K05，其余按逐字段表 |
| Fleet | NPC调度、玩家位置/控制、船槽 | NPC调度 K10；玩家位置/控制 K07；船槽 K09，逐字段划分 |
| Ship / FleetShip | 船模板/实例、舰队或备用船槽动态字段 | K09；保留两类区别 |
| ShipInventory | 水、粮、木材、炮弹、货槽、船长与交付港 | 全部 K09；K08交易调用 FleetCargoService，航行日耗经 K09补给规则 |
| PortState / PortLocation | 港口经济与归属缓存 | 经济 K08；其他字段按逐字段表 |
| ItemState | 物品动态位置与装备状态 | 按逐字段表区分 K08、K09 |
| DailyState | 当日条件布尔 | 原位0x01、0x02、0x40归K08，0x80暂归K10；业务名字仍待查 |
| VoyageControl | 航行控制 | K07 |
| WorldState.current_port_id | 当前港口 | K13；进出港流程经拥有者服务修改 |
| StoryState | 剧情变量、旗标、任务 | K11 |

DailyState 的每日重置由 K05 周期步骤调用各拥有者 `reset_daily()`；K05 不直接清零其他领域拥有的位。

研究判定为废位、保留字节、填充的部分（见[研究缺口补充排查](../../research-gap-closure-2026-10-15.md)）不建模。原版每个位标志拆成有名字的布尔或枚举字段。

## 4. 规则

无业务规则。只有：

- `GameState.new_game(data, hero)`：从 `data.initial_state()` 取初始数据，构造实际存在的模型；本批显式使用测试种子0/1，不声称已实现原版主角初始化。初始数据的字段结构由[数据契约](../data-schema.md)规定。
- 反序列化拒绝非法类型、范围、身份及引用；不通过通用 clamp 修正。业务写入由字段拥有者按原规则截断、回绕或限幅。
- 固定实体 id 受各自数量范围约束，集合须完整；可重用实体 slot 与集合长度受容量约束，FF空槽不构造实体或分配uid。
- Person.nation_id 保留 persons:31 的低四位表示0..15，包含合成头像bank选择，不作为 nations 外键；不可收窄为0..6。
- K03 的 ContentSpecs 是 core/data 下生成的纯Schema；K02据此校验模型，不让GameData反向依赖K02。

## 5. 对外接口

```gdscript
class_name GameState extends RefCounted
# 字段见基础契约 §5.2
static func new_game(data: GameData, hero: int) -> GameState
func to_dict() -> Dictionary
static func from_dict(d: Dictionary) -> GameState     # 结构或范围不合法时返回 null 并写诊断
func duplicate_state() -> GameState                   # 深拷贝，供测试与“先校验后提交”使用

# 便捷查询（只读）
func person(id: int) -> Person
func fleet(uid: int) -> Fleet
func ship(uid: int) -> Ship
func port(id: int) -> PortState
func player_fleet() -> Fleet
```

### 实体身份

见[基础契约](../core-contracts.md) §5.3。本模块实现 `uid` 分配器（`GameState.alloc_uid() -> int`）和引用校验。

## 6. 流程

无。

## 7. 事件

无。

## 8. 关键规则约束

- 字段的取值范围、初值一律来自研究或原版数据，禁止凭感觉写常量。
- 原版字段被拆成多个模型字段时，在模型类注释中写明原字段 ID 与位，方便评审对照。
- `from_dict` 必须完整校验（类型、范围、引用的 id 存在），失败不修改任何现有状态。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| S-1 | 全部模型类与字段定义（按研究状态目录） |
| S-2 | 序列化与校验 |
| S-3 | 新游戏初始装载（依赖 K03 生成 `initial_state.json`） |

## 10. 测试要求

- 模板状态抽查：每类实体首、中、末记录与 DATA1 M015及字段合同一致。六国1952/788/1340/352/782/868、海盗1013属于后续正常初始化结果，不冒充模板初值。
- 序列化往返后完全相等。
- 损坏的字典（缺字段、越界、悬空 id）被拒绝且不抛异常。

M1-A 的字段结构、额外模型及预先决定以 [数据契约第 8 节](../data-schema.md#8-m1-a-执行契约) 为准。模型反序列化拒绝越界；不以通用 clamp 修改原版回绕结果，业务写入按各规则出处处理。
