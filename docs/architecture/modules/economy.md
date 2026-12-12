# K08 经济与设施 `core/rules/economy/`、`core/flows/economy/`

## 1. 职责与边界

负责：11 个设施菜单下 40 个命令，以及补给港的出航、补给、改名 3 个变体；价格、货舱、投资、银行、王宫资助、造船厂订单与改造、酒馆服务、赌博、占卜、教会、旅馆、道具店；玩家资金和货物。

不负责：设施父菜单的显示与回环、建筑时间成本（K13）；人物与船只的创建和删除（K09，经服务）；国家情报的生成（K10）；任务（K11）。

## 2. 需求与研究来源

REQ-M06-DISPATCH、REQ-M06-TRADE、REQ-M06-BANK、REQ-M06-SHIPYARD、REQ-M06-SERVICE；MOD-06:EFFECTIVE:R01–R06。

## 3. 拥有的状态

`PlayerState.money`、货物；`PortState` 的经济部分（价格、货舱、投资、补给）；`PubNpc` 的服务相关字段；`ItemState` 的商店部分；`DailyState` 中属于设施的布尔。

## 4. 规则（按设施分文件）

`trade_rules.gd`、`bank_rules.gd`、`shipyard_rules.gd`、`pub_rules.gd`、`palace_rules.gd`、`lodge_rules.gd`、`guild_rules.gd`、`item_shop_rules.gd`、`church_rules.gd`、`fortune_rules.gd`、`supply_rules.gd`。

每个函数一条原版公式，例如：

```gdscript
static func ship_sell_value(ship: Ship, type_def: ShipTypeDef) -> int   # 估值辅助结果再除 2（MOD-06:EFFECTIVE:R02）
static func national_info_fee() -> int                                  # 先扣 100 再读缓存（MOD-06:EFFECTIVE:R06）
```

## 5. 对外服务 `EconomyService`

```gdscript
class_name EconomyService extends RefCounted
func get_money() -> int
func add_money(delta: int, source: StringName) -> void   # 按原版字段位宽写回，溢出照合同
func can_pay(amount: int) -> bool
func load_cargo(goods_id: int, amount: int) -> int       # 返回实际装入量，可能为 0（运输任务依赖，MOD-09:EFFECTIVE:R06）
func unload_cargo(goods_id: int, amount: int) -> int
func list_cargo() -> Array[CargoEntry]
func get_price(port_id: int, goods_id: int) -> int
func monthly_update(port_id: int, rng: GameRng) -> void  # 由周期步骤调用
func run_facility_command(ctx: FlowContext, facility: StringName, command: StringName, port_id: int) -> FlowResult
```


### M3-D 新增（CONTRACT 10）

`func add_battle_item(item_id: int) -> bool`：经 `GameData` 查表校验物品 ID，写入首个空背包槽（原版 20 槽常量，见代码出处）；满或无效时不写、不清除敌方来源、不消耗随机。

### M3-E 新增（CONTRACT 11）

国家月结写回入口（K10 计算，K08 只校验后写入，不抽随机、不改其他领域）：

```gdscript
func apply_world_port(port_id: int, values: Dictionary) -> bool     # 有界港口写回
func apply_world_bank(hundreds: int, remainder: int) -> bool        # hundreds 为 s16、remainder 为 0..255；不改现金、不重编码余数
func expire_world_permits() -> void                                 # 换季清 20 槽中 23h..28h 许可证，其他物品不动
func advance_world_investigations() -> void                         # PubNpc 调查天数：0/255 保持，其余按日减 1（中文 +11h）
```

设施会话与道具店（EC-7）：

```gdscript
func begin_facility(kind: StringName, port_id: int) -> FacilitySession
func end_facility() -> void
func facility_session(kind: StringName, port_id: int) -> FacilitySession   # 未 begin 时一次诊断并补建
func item_shop_offers(port_id: int) -> Array[int]     # 每港三件普通商品，tick 6..11 加秘密品；FF 过滤
func bag_items() -> Array[int]
func item_state(id: int) -> ItemState
func item_purchase_failure(id: int) -> StringName     # &"" 可买；否则 &"missing"/&"full"/&"duplicate"/&"money"
func buy_item(port_id: int, id: int) -> bool
func sell_item(id: int, quote: int) -> bool           # 清首个同 ID 槽；报价 0 有效；资金按 s32(u32(...)) 封顶 600000000
```

- `FacilitySession` 是访问旗标（如一次访问一次祈祷），不是每日存档标志；父设施入退场由 K13 显式 `begin_facility`/`end_facility`。
- 使用既有 20 槽背包，不新增第二背包。
- `EconomyCommands` 新增 17 条分派：旅馆 `check_in`/`gossip`/`port_info`，王宫 `meet_ruler`/`gold`/`ship`/`defect`，商会 `job`/`country_info`，道具店 `buy`/`sell`，教会 `pray`/`donate`，占卜 `life`/`career`/`love`/`mates`。每个命令文件标明提交与取消语义；王宫觐见、商会任务（ST5）只提供入口并一次诊断 unimplemented（M3-F 已接入 K11，见下）。
- 王宫赠船调用 `FleetService.acquire_ship_at(..., source = &"palace")`；王宫国籍、金币、赠船次数、改国走 `WorldService` 的王宫入口；旅馆过夜走 `WorldService.request_lodge_rest()`。
- 中文版卖价 0 是有效报价（M3E-VERSION-ZERO-SALE，与英文不同）。

### M3-F 任务入口接入（CONTRACT 12）

- 商会 `job`（`GuildJobFlow`）改为分派 `StoryService.run_task_accept`，王宫 `meet_ruler`（`PalaceMeetRulerFlow`）的任务部分改为分派 `StoryService.run_palace_tasks`；任务状态归 K11。剧情服务未装配时诊断 `story.service_unwired` 并返回 `OK` + `data.unimplemented`，与上一版本一样不等于任务完成。
- 酒馆 `meet`（`PubMeetFlow`）薄接入公共任务原生分支（批准 6214349146）：交谈/招募（值 1、2）在普通业务前经 `TaskNativeFlow.matches/action` 截取（中文 2B6A0/2B908）；饮酒先付饮费再判任务（中文 2B583），之后拒绝买图也不退款、不加普通忠诚。不再诊断 `pub.person_quest_unwired`。普通招募、交流保持原样。
- 等待 UI 期间若 `GameState` 或 `Services` 被替换，`PubMeetFlow` 返回 `LOAD_REQUESTED` 或直接退出，不写回。

## 6. 流程

每个命令一个流程文件：`core/flows/economy/<设施>/<命令>_flow.gd`，入口 `static func run(ctx: FlowContext, port_id: int) -> FlowResult`。命令表 `economy_commands.gd` 把（设施，命令）映射到流程。

| 设施 | 命令 |
|---|---|
| 交易所 market | `buy` `sell` `invest` `rate` |
| 酒馆 pub | `recruit_crew` `dismiss_crew` `treat` `meet` `waitress` `gamble` |
| 造船厂 shipyard | `new_ship` `used_ship` `repair` `sell` `remodel` `invest` |
| 码头 harbor | `sail` `supply` `moor` |
| 旅馆 lodge | `check_in` `gossip` `port_info` |
| 王宫 palace | `meet_ruler` `defect` `gold` `ship` |
| 商会 guild | `job` `country_info` |
| 银行 bank | `deposit` `withdraw` `borrow` `repay` |
| 道具店 item_shop | `buy` `sell` |
| 教会 church | `pray` `donate` |
| 占卜 fortune | `life` `career` `love` `mates` |
| 补给港 supply_port | `sail` `supply` `rename` |

每个流程文件头注释写明：步骤顺序、每一步的提交点、每个取消点保留什么、原版返回约定如何映射到 `FlowResult`。

## 7. 事件

`economy.money_changed(delta, balance, source)`、`economy.cargo_changed`、`economy.ship_ordered`、`economy.ship_delivered`、`economy.investment(port_id, amount)`。

## 8. 关键规则约束

- 售船和换购信用：估值辅助结果再除 2；特殊船型 22 材料 Steel（索引 5）、耐久参数 13（MOD-06:EFFECTIVE:R02）。
- 改舱超载返回选船且不扣改装费；船价数字取消恢复原报价后仍可付款（R03）。
- 新造订单交付前不占用空闲船长岗位；换购保留旧实例（R04）。交船后用旧槽索引的内存类缺陷按 DEC-DEFECTS 修复：改用实体 `id`，显示顺序照原版。
- 补给港沿用既存普通港的经济记录（R05）。
- 银行用有符号“百金 + 余数”表示。月利润欧洲只计一次（R06）。
- 赌博骰子取消后的越界写入按 DEC-DEFECTS 修复。
- 各步骤分别提交，**不得**做成整体事务回滚：已付的钱、已分配的人、已命名的船在后续取消时保留（MOD-07:EFFECTIVE:R03）。

## 9. 子任务（按设施拆，可多人并行）

| 子任务 | 内容 | 依赖 |
|---|---|---|
| EC-1 | 命令表、资金、货物 | K01、K02 |
| EC-2 | 交易所 4 命令、价格与库存 | EC-1 |
| EC-3 | 银行 4 命令 | EC-1 |
| EC-4 | 造船厂 6 命令 | EC-1、K09 船只服务 |
| EC-5 | 酒馆 6 命令 | EC-1、K09 人物服务 |
| EC-6 | 码头、补给港 6 命令 | EC-1、K07 |
| EC-7 | 旅馆、王宫、商会、道具店、教会、占卜 | EC-1、K10 |

## 10. 测试要求

- 每个命令覆盖：正常完成、每个取消点、资金不足、满载或满员。
- 研究验收案例 ACC-X-STAGED-CANCEL（议价取消、改舱取消后已提交的钱和实例）、ACC-X-WIDTH（低 16 位乘积、奇数半价）。


## M1-A EC-1/EC-2 接口补充

`EconomyService(state: GameState, data: GameData, events: EventBus)` 绑定会话。
市场没有库存数量；`get_price(port_id, goods_id)` 明确返回卖价。买价由 `offers(port_id) -> Array[MarketOffer]` 返回，条目含 goods_id/base_price/price/category/available。

流程所需公开方法：

```gdscript
func cargo_ships() -> Array[ShipInventory]
func inventory_for(ship_uid: int) -> ShipInventory
func free_space(ship_uid: int) -> int
func cargo_slot(inventory: ShipInventory, goods_id: int) -> int
func buy(port_id: int, ship_uid: int, goods_id: int, amount: int, price: int) -> bool
func sell(port_id: int, ship_uid: int, slot: int, amount: int) -> bool
func bargain_rank(port_id: int) -> int
func hero() -> Person
func accountant() -> Person
```

`CargoEntry` 包含 ship_uid/slot/goods_id/amount；此 slot 是该船货槽编号，不是对象引用。
`buy` 的 price 由同一流程的已核议价产生；不是供外部UI随意传价的接口。
`load_cargo/unload_cargo` 按活动舰队船序处理，返回实际变更数量；没有市场存量或自动创建船只。
`EconomyCommands.run(ctx, facility, command, port_id)` 当前只分派 market/buy、market/sell，其余诊断并返回 CANCELLED。

共同规则来源为 dos-v1/economy/contracts.json 的 COMMAND:00/01；v2未覆盖这些买卖算术。
卖出全市场降幅必须用选类下降后重新报价的低16位乘积；文字简表省略了此顺序，以机器合同为准。
议价按英文已核2A254–2A2D7保留谈判者切换：会计仅有交涉技能时第二次低报价才成功。
卖出表按船序/槽序紧凑展示，不搬迁持久化货槽；选择值映射到稳定船uid和货槽。
本批不实现 invest/rate，不接 K10 月调度，`monthly_update` 仅可独立调用测试。

## M5-A 接口补充（CONTRACT 16，PR #150）

`func remove_first_carried_item(item_id: int) -> bool`：把 `party.item_ids` 中首个等于 `item_id` 的槽置 -1，不压缩、不抽随机；找不到返回 false 且不写（中文 2EA35..2EA48，#148 批准 6226925915）。由 K10 物品父流程在应急物品使用后调用。
