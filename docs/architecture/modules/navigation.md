# K07 航行 `core/rules/navigation/`、`core/flows/navigation/`

## 1. 职责与边界

负责：玩家舰队在世界地图上的手动与自动航行；风和洋流对速度的影响；航点与自动航行路径；海上菜单（委任、停船/出航、靠港、登陆、随身物品、功能等）；到港和登陆判定；玩家舰队的航行控制状态。

不负责：天气与海上事件的生成（K10）；补给消耗和健康（K09）；遭遇后的战斗（K12）；探索与发现（K10）。

## 2. 需求与研究来源

REQ-M05-NAV、REQ-M05-SEAMS（海上侧）；MOD-05:EFFECTIVE:R04–R05；MOD-04:EFFECTIVE:R02（海上菜单；中文版为 6 项，`MAIN 2612E..261EC`，英文版 8 项不适用）。

## 3. 拥有的状态

`VoyageControl`（自动航行、停船等布尔）；玩家 `Fleet` 的位置、航向、航点、控制位。

## 4. 规则

| 函数 | 说明 |
|---|---|
| `SpeedRules.actual_speed(fleet, region, wind, current)` | 实际移动速度，照研究位宽与取整 |
| `SpeedRules.panel_estimate(fleet)` | 信息面板的估速——与实际速度是**两套**计算（MOD-07:EFFECTIVE:R05） |
| `MoveRules.step(fleet, world_map, heading)` | 移动一步，判可通行 |
| `AutoPilotRules.next_heading(fleet, control, graph, map)` | 自动航行；照原版算法，不保证最短、不保证局部可通（M3-F 签名，见 §5 补充） |
| `ArrivalRules.port_at(pos)`、`landing_site_at(pos)` | 到港、登陆判定 |
| `ControlRules.*` | 四个舰队控制位的初始化、保留、清除与合法游标 0..3 投影（MOD-05:EFFECTIVE:R05） |

## 5. 对外服务 `VoyageService`

```gdscript
class_name VoyageService extends RefCounted
func run_voyage(ctx: FlowContext, from_port: int) -> VoyageEnd
func get_player_position() -> Vector2i
func move(course: Vector2i = Vector2i.ZERO) -> bool
func get_panel_speed() -> int
func is_at_sea() -> bool

class_name VoyageEnd extends RefCounted
enum Kind { ARRIVED, LANDED, INTERRUPTED }
var kind: Kind
var port_id: int
var site_id: int
var flow_result: FlowResult
```

### 手动自由转舵（#1904，DEC-SEA-STEERING）

仅手动移动指令可指定 `SeaCommand.course`。零向量和自动导航走原八向路径。非零时输入层以主轴绝对值 1024 表示弧段中点的朝向，`value` 仍为步末最接近的八向，用于风速表与存档。`MoveRules.step` 取主轴原航速，次轴按比例用整数四舍五入，叠加海流后交原有 `attempt`，受阻后仍按原顺序尝试相邻方向。角度与弧线插值在表现层完成。规则版本 2 兼容读取版本 1，未增加航海存档字段。

### M3-F NV-3 自动航行（CONTRACT 12）

```gdscript
# VoyageService
func run_auto_step(ctx: FlowContext) -> FlowResult   # VoyageFlow 在 auto_navigation 时替代 move()

# AutoPilotRules（core/rules/navigation/auto_pilot_rules.gd，纯规则，零随机）
class EdgeResult: var hit: bool; var target: Vector2i
class PlayerGraph extends NpcGraph                   # 只允许已探索节点（charted_nodes）
static func player_graph(source: NpcGraph, charted: Array[bool]) -> NpcGraph
static func select_target(fleet: Fleet, control: VoyageControl, point: Vector2i, exact: bool) -> void
static func stop(fleet: Fleet, control: VoyageControl) -> void
static func part_edge(source: Vector2i, target: Vector2i) -> EdgeResult
static func local(fleet: Fleet, map: WorldMapDef, area: Rect2i, target: Vector2i, turn: bool = true) -> bool
static func prepare(fleet: Fleet, control: VoyageControl, graph: NpcGraph, map: WorldMapDef) -> bool
static func heading(fleet: Fleet, graph: NpcGraph) -> int
static func next_heading(fleet: Fleet, control: VoyageControl, graph: NpcGraph, map: WorldMapDef) -> int   # 失败返回 8
static func retry(fleet: Fleet, control: VoyageControl, map: WorldMapDef) -> void

# AutoPilotFlow（core/flows/navigation/auto_pilot_flow.gd）
static func qualified(state: GameState) -> bool                              # 队伍首个 FIRST_MATE 具 survey
static func auto_port(ctx: FlowContext, voyage: VoyageService) -> FlowResult   # 海上菜单 auto：已知港 ID 升序菜单
static func destination(ctx: FlowContext, voyage: VoyageService) -> FlowResult # 任意点：23×23 选点，步幅 24
```

- **共用路径**：FIFO 图、局部 flood、压缩、clip、航向算术全部复用 NPC 实现，不用 A*；玩家图每步按当前 `world.charted_nodes` 重建快照，揭图或读档后立即生效。
- **控制字**：`select_target` 写目标、经 `ControlRules.view_reset` 清 0100、`route_view_preserved=false`、`exact_target=exact`，清锚位并置 `auto_navigation`。`destination` 入口先置锚（中文 363A2），取消选点保留锚但不改旧目标/auto。实际速度先看自动位：`anchored` 只约束手动路径（中文 368B4/368BB）。`stop` 只清 `auto_navigation`，有效航向 8，不改已存 `heading`、不伪造永久锚定。
- **跨领域写入**：自动到港（`exact=false`）清 K10 所有的 `Fleet.objective=0`（原 auto-port 清 +0x1B），任意点不改 `objective`；登记见[基础契约](../core-contracts.md) §9。
- **fill 失败按原版继续**：`prepare` 调 `NpcRouteRules.fill` 后不检查返回（中文 29352/29355），继续用旧缓存 resolve → local → part_edge → clip，全部失败才 `stop`。与原码等价，不再保留现代提前停船（NR-M3F-03）。
- **part_edge**：返回分支是否命中（EN 0x297bc），写回值恰好等于原目标时仍为命中，不能用“值有没有变”判断。
- **retry**：只做 flood + waypoint（中文 29468→28C97）；成功只改航点坐标，不重置 0200；失败保留 auto 与原航点。`_move` 未移动且处于自动时调用。
- **到达**：位置与目标完全相等时尝试入港（`port_call`）；拒绝后清 auto，仍在海上则重开任意点选择。等待港口确认或选点期间若 `GameState`、`Services` 或 Calendar 被替换，返回 `LOAD_REQUESTED`，不写目标。
- **停止条件**：原版自动航行位（中文 DS:1005 bit80）只有五处清除：手动转向或停船（261F0）、到达（368E4）、寻路失败（3691E）、登陆待机（39F3A/3A044）。遭遇、暴风、缺粮都不停自动航行；入港相关的置锚（20F2C/2126E）不影响，因为 368B4 先查 C0。实现与之一致，不另设停止门。

## 6. 流程 `VoyageFlow`

每一步：
1. `await ctx.ui.sea_input()` → 方向、帆、停船或打开海上菜单。
2. 打开海上菜单：`SeaMenuFlow`（中文版 6 项，菜单 29 或 46，由锚位决定）。
3. 移动一步；`ctx.services.calendar.run_advance(SEA_STEP)`（期间可能发生天气、事件、剧情）。
4. `ctx.services.world.run_sea_step(ctx)`：天气、海上事件、NPC 遭遇；遭遇时可能 `ctx.services.combat.run_battle(...)`。
5. 每日：`ctx.services.fleet.daily_consumption(...)`（由周期步骤触发）。
6. 到港 → `ARRIVED`；登陆 → `LANDED`（由 `world` 处理发现）。

步骤顺序照研究合同，上面只是概要。

## 7. 事件

`voyage.departed(port_id)`、`voyage.moved(pos, heading)`、`voyage.arrived(port_id)`、`voyage.landed(site_id)`、`voyage.speed_changed(value)`。

## 8. 关键规则约束

- 实际速度与面板估速不能互相替代。
- 出港成本先扣；靠港时仍完成当前海上这一步的剩余阶段；读档继续先中断后续（MOD-05:EFFECTIVE:R04）。
- 航行控制中“40 位”只读不写；研究标注的废位不建模（研究缺口补充排查）。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| NV-1 | 可通行判定、实际速度、面板估速 |
| NV-2 | 手动航行流程 |
| NV-3 | 自动航行与路径 |
| NV-4 | 海上菜单、靠港、登陆衔接 |

## 10. 测试要求

- 速度公式逐项测试位宽与取整；面板估速单独测试。
- ACC-X-TIME-SEAM 中的出港、靠港部分。

## M5-A 实施状态（CONTRACT 16，PR #150）

- `SeaCommand.action = &"info"`：`VoyageFlow` 调 K09 `InfoMenuFlow.run`，关闭后继续等待同一航海步输入，不推进时间；非 OK/CANCELLED 结果按中断返回。
- 海上菜单的“物品”项改为调用 `WorldService.run_items`，不再诊断 `voyage.items_unwired`；设置项仍是空接缝。
- 键位：`/`、小键盘 `/`、手柄 BACK 与海上触屏情报按钮发 `info`；`+`/小键盘 `+`/Shift+= 仍打开海上菜单，并在每个输入实例首次按下时诊断 `voyage.menu28_unwired`（MENU28 未接入）。
