# K05 时间 `core/rules/time/`、`core/flows/time/`

## 1. 职责与边界

负责：游戏日期与 tick；城市行动、休息、航行、战斗的时间成本；日、月、年周期处理的**固定执行顺序**；读档继续时不额外推进时间；酒馆人物年龄每年加 1。

不负责：周期里各步骤的业务（NPC 移动、国家结算、天气等由各领域服务提供）；画面计时与显示节奏（K15）。

## 2. 需求与研究来源

REQ-M04-CLOCK、REQ-M04-COST、REQ-M04-RETURN、REQ-M04-IO（时间部分）；MOD-04:EFFECTIVE:R01–R05。

## 3. 拥有的状态

`GameState.calendar`；`PubNpc.age` 的年度递增。

## 4. 规则

| 函数 | 说明 |
|---|---|
| `CalendarRules.add_ticks(cal, n)` | 推进 tick，返回跨越的日、月、年边界 |
| `CalendarRules.cost_of(kind)` | 各类行动的 tick 成本（来自原版） |
| `CalendarRules.battle_round_ticks(seq)` | 战斗内部序位：每 10×4 序位 tick 加 1 |
| `PubAgingRules.yearly(pub_npcs)` | 酒馆人物年龄 BYTE 递增（含回绕） |

## 5. 对外服务 `CalendarService`

```gdscript
class_name ActionCost extends RefCounted
enum Kind { CITY_BUILDING, CITY_REST, SEA_STEP, BATTLE_ROUND, CUSTOM }
var kind: Kind
var ticks: int
var source: StringName      # 发起方，如 &"economy.lodge.check_in"

class_name CalendarService extends RefCounted
func get_date() -> GameDate
func run_advance(ctx: FlowContext, cost: ActionCost) -> FlowResult
	# 推进时间，并按固定顺序执行到期的周期步骤；周期步骤可能引发剧情或海上事件，所以是流程方法
func battle_round(seq: int) -> bool          # 战斗用：返回本序位是否推进了 tick（不跑周期步骤，由战斗结束后统一处理）
func on_load_resume() -> void                # 读档继续：只恢复日期，不追加时间
```

## 6. 流程：周期处理

周期步骤表写在 `core/flows/time/periodic_flow.gd`，**一张有序列表**，每一步注明研究出处：

```gdscript
const DAILY_STEPS: Array[StringName] = [
	&"world.npc_day_slot",       # 出处：MOD-08 …
	&"world.weather_day",
	&"fleet.daily_consumption",
	# ……顺序照研究周期合同
]
```

每一步对应某个领域服务的一个方法。新增、删除、调整顺序都要走接口变更。

## 7. 事件

| 事件 | 数据 |
|---|---|
| `time.tick` | `date` |
| `time.day_changed` | `date` |
| `time.month_changed` | `date` |
| `time.year_changed` | `date` |

## 8. 关键规则约束

- 建筑行动先扣时间，再进入设施；在设施内反复进出子菜单不重复扣（REQ-M04-COST，MOD-11:EFFECTIVE:R04）。
- 取消不统一退还时间，照各流程的原版行为。
- 战斗内部每 10×4 序位 tick 加 1；海上父层仍可能再移动并 tick 加 1；夜幕入口不额外多打一轮（MOD-04:EFFECTIVE:R02）。
- 战斗返回“终止”时跳过父层玩家这一步，但日内战略追赶在终止检查之前执行（MOD-04:EFFECTIVE:R03）。
- 酒馆人物年龄按 BYTE 每年加 1 并保存（MOD-04:EFFECTIVE:R05）。
- 菜单等待只消耗随机，不推进时间。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| TM-1 | 日期、tick、日历换算与边界 |
| TM-2 | 行动成本、`run_advance` 骨架 |
| TM-3 | 周期步骤表（先接空实现，随各领域逐步接入） |
| TM-4 | 战斗与海上 tick、读档继续 |

## 10. 测试要求

- 跨日、跨月、跨年边界；年龄 BYTE 回绕。
- 研究验收案例 ACC-X-TIME-SEAM：出港/靠港、完整回合与夜幕入口、读档继续、终止时的 tick 计数。
- 周期步骤顺序用事件历史断言。

## M3-A TM-1~3 接入说明

- `CalendarService(state)` 与状态绑定；`GameDate` 为只读展示快照（日/月转为一基、显示年1501起）。`CalendarRules.add_ticks` 只做纯日历运算；实际业务用服务逐个日期边界执行，不预先推进整段日期。
- `cost_of(kind, rng, tick, is_open)`：开放建筑只抽一次 R3+2，关闭为0；休息推进到72并在日结后从24开始。调用者将已抽取值放入 `ActionCost`，子菜单不得重新抽取。
- 周期表以 `periodic_flow.gd` 的三个有序表为准：日结按 WORLD-MIDNIGHT；月结展开 MONTH-WORLD/NATION/REBUILD/PERSONNEL，父子步骤不重复调用；年结按 YEAR。每个外部回调接收 `FlowContext` 并返回可等待的 `FlowResult`。未来领域接入需按该回调协议提供适配方法，不能直接接入参数不同的规则函数。
- 未接入字段或方法跳过，每个服务实例每个步骤仅诊断一次；每次请求均发 `time.periodic_step(step, skipped)` 供验证。每日共享日计数归K05；年度Pub年龄按BYTE递增。退休先完成年度递增，再返回GAME_OVER(0x10)。
- 天气在日内按保存起步与tick门调用、NPC日内/日后战略追赶、海上父层/战斗时序以及读档继续属于TM-4，不伪装成午夜单次调用。本批不接入这些路径。
- 636个月的数值对照见 `tests/oracles/time/calendar.json`，仅含稳定ID、数值和来源SHA；来自已锁定 `time-catalog/dos-v1/clock/calendar.json`。

- TM4待查：周期回调中断时保留已发生写回，可能停在tick72等半结算状态，并发出time.periodic_resume_unwired。当前回调无此正常业务；后续接入可取消/继续的回调前须补恢复点协议，不能用返回CANCELLED假装整个行动已回滚。K13只能转移到读档或结束的新上下文。

## M5-A 实施状态（CONTRACT 16，PR #150）

- 年度步骤 `YEARLY_STEPS = [fleet.persons_yearly, calendar.pub_yearly]` 中的 `fleet.persons_yearly` 已由 K09 `FleetService.persons_yearly` 实装，不再跳过；顺序为人物年龄、酒馆年龄，退休判断在两者之后（ACC-M04-CLOCK-C02/C07）。
- 该步骤不抽随机、不发领域事件，只有既有的 `time.periodic_step` 调度通知；日历与三条随机流不变。
