# K06 城市 `core/rules/city/`、`core/flows/city/`

## 1. 职责与边界

负责：进港后的城市漫步——主角位置、朝向、步伐；地图选择与碰撞判定；门与建筑入口；城市内可见人物的初始状态与位置；城市与出港的衔接（城市一侧）。

不负责：设施内部业务（K08）；设施父菜单（K13）；航行（K07）；绘制（K15，本模块只提供数据）。

## 2. 需求与研究来源

REQ-M05-CITY、REQ-M05-SEAMS（城市侧）；MOD-05:EFFECTIVE:R01–R04。

## 3. 拥有的状态

城市漫步是**临时状态** `CityWalkState`（主角坐标、朝向、步伐相位、可见人物位置），不进存档；存档只在港内允许时点进行，读档后从港口入口重新开始。原版港内父层写入的“位置缓存”（MOD-12:EFFECTIVE:R02）如有玩法影响，由本模块写入 `PlayerState` 对应字段。

## 4. 规则

| 函数 | 说明 |
|---|---|
| `CityMapRules.map_for_port(port: PortDef)` | 读取显式 map_id/tileset_id；原版范围规则只在离线导入时应用 |
| `CityMapRules.is_blocked(map, cell)` | 碰撞：右侧格满足 `right < meta[3] 且 (right < meta[1] 或 right >= meta[2])` 时可走，其余照合同 |
| `CityMapRules.door_at(map, cell)` | 无门返回 -1，否则返回建筑或出口编号 |
| `CityWalkRules.step(state, dir)` | 走一步：判碰撞、更新位置与相位 |
| `CityWalkRules.hero_frame(phase, dir)` | 相位先 XOR 0x280 再选帧（供表现层用） |

## 5. 对外服务 `CityService`

```gdscript
class_name CityService extends RefCounted
func run_walk(ctx: FlowContext, port_id: int) -> CityExit
	# 城市漫步直到走进建筑或码头出口
func get_walk_state() -> CityWalkState          # 表现层读取

class_name CityExit extends RefCounted
enum Kind { BUILDING, TO_SEA, INTERRUPTED }
var kind: Kind
var building_id: int
var flow_result: FlowResult      # INTERRUPTED 时（如剧情导致游戏结束、读档）的结果
```

## 6. 流程 `CityWalkFlow`

1. 进港：选地图、放置主角与人物；检查进港剧情（`story.run_port_entry_hooks`）。
2. 循环：`await ctx.ui.city_input()` 取一步方向 → `CityWalkRules.step` → 发 `city.moved`。
3. 碰到门：返回 `BUILDING`；K13检查营业资格后调用 `begin_visit(ctx, is_open)`。开放时先抽R3+2成本再主角Y加1，关闭时零成本且位置不变。门3也是港口设施，不直接出海。K13在设施完成出港确认后调用 `leave_port(ctx, parent_cost)`，先消费已解析成本，再返回 `TO_SEA`。

### M3-A 实施决策

- `CityCommand.action=move`、value=北0/东1/南2/西3；cancelled 表示上层中断。无鼠标矩形猜测（英文DOS矩形直接比较不可满足）。
- CityWalkState 保存地图、相机、相对位置、朝向和相位；GameData 按清单SHA装载并返回地图副本。PortDef 的两个选择字段为必填，旧导出需重建；扩展港可显式复用既有地图及门布局，不按ID区间猜测。
- hero_frame 的参数是翻转前的相位；step 调用一次，随后保存更新后的phase及已经算好的frame。表现层直接读取state.frame/city.moved.frame，不能再把更新后的phase送入hero_frame而二次翻转；碰壁也进入相同绘制尾部。
- `run_walk` 同港设施返回不重新初始化；K13 读档或重新到港时调用 `reset()`。港口进入剧情只在初始化时调用；未接入Story/Calendar服务按工作包跳过并一次诊断。
- CT-3 人物初态及其提示/随机更新不在 M3-A；当时 actors 为空并报告 city.actors_unwired（M3-F 已接入，见下）。不把当前几何行走测试称为自然城市完整播放。
- 侧向搜索最多19格，等距选第二侧，只移动一格；候选0..22、相机0..72、滚动阈值4/18沿用MOD-05 CITY-04。建筑门身份、两脚阈值及FF坐标保持原值。

### M3-F CT-3 人物与提示（CONTRACT 12）

```gdscript
class_name CityActor extends RefCounted   # 临时人物，不进 GameState；槽顺序即原 B469 更新顺序
var slot: int = -1
var type: int = -1
var direction: int = 2
var position: Vector2i
var frame: int = 0
func selector() -> int                    # 提示 selector：slot>=4 且 type==2 时为 7，否则 slot+1

# CityWalkState 新增/变更字段（均为临时状态，不存档）
var actors: Array[CityActor] = []         # 原为 Array[Vector2i]
var prompt_counter: int = 10              # 提示计数，进港初始化为 10
var prompt_selector: int = 0              # 本步命中的提示 selector，0 表示无提示；每次 step 先清 0
var daylight: bool = true                 # tick 12..59 为白天（中文 B35D..B371）
```

- `CityActorRules`（纯规则）：`initial_actors(map, special)` 由 12 对门生成 8 个人物（中文 DD3B..DE53；130 港 1040 人物与冻结 oracle 全量核对）；`update(state, map, rng)` 逐步更新，随机取 `ctx.rng.main`，取用顺序照中文 B469..B6C6；另有 `door`、`daylight`、`hostile_at_harbor`、`walking_frame`、`visible`、`occupied`。
- DEC-CITY-SAVE（2026-10-30）：`CityService.capture_resume(port_id)` 给出城内存档站位（镜头、相对格、格内分数、朝向），`set_pending_resume(mark)` 在读档采用后设置；`run_walk` 在进港初始化、补给刷新与进港钩子之后套用。港口不符或站位不可通行时留在入口，发 `city.resume_rejected {port_id, saved_port}`。路人不存。
- `CityActorFlow.initialize(ctx, walk)`：`CityService.run_walk` 新建步行会话时调用（取代 `city.actors_unwired` 诊断）。首次入场的 G/K 前缀由 K13 生产，这里只诊断 `city.native_entry_prefix_unverified`，不猜随机预热（NR-M3F-02）。
- `CityWalkRules.step`：方向越界判定在提示门之前；目标格有人物且 `prompt_counter >= 10` 时写 `prompt_selector`、计数清 0、本步不移动，且**不改**方向、帧、相位（原版 B959 直接跳 BC61）。计数低于 10 时人物按挡路处理，进入旁路搜索；旁路侧格有人物则放弃该侧，侧格前方有人物视为挡住继续 d+1，侧格前方坐标越界（`SIDE_SEARCH_COORD_LIMIT = 95`）则放弃该侧。
- `CityWalkFlow`：`prompt_selector != 0` 时经 `CityPromptFlow.messages(ctx, port_id, selector)` 取提示文本逐条 `show_text`，然后继续下一次输入，本步不做人物随机更新、不判门。8 种 selector 使用原 MESSAGE 稳定 ID（`CityText`），选择本身零随机；45E63 与已导入的 48403 同字节，复用后者，别名由构建时逐字节校验。没有单独的 `CityWalkResult` 类型，表现层读 `CityWalkState` 与 `city.moved` 事件。
- `CityService`：同港设施返回保留同一步行会话（含人物和提示计数）；`reset()` 或换港重建。`run_walk` 进入前检查月/日/tick 三个 BYTE 都小于 240（中文 2059A..205B5，年不参与），否则诊断 `city.invalid_entry_date` 并以 `CANCELLED` 中断。
- 人物、提示计数、selector 都不存档；读档后从港口入口重新开始。

### #189 侧栏输入行8..11（契约申请）

- `CityCommand.action=side_menu`、value=侧栏序号0..3（输入行8..11）。`CityWalkFlow.side_menus: Dictionary[int, Callable]` 由 `CityService.set_side_menu(index, handler)` 注入，处理器签名 `func(ctx: FlowContext) -> FlowResult`；空 Callable 撤销。
- 返回合同（menu-table.json#MOD05:DOS-EN:MENU:0..3，mod05-city.md）：子菜单的 OK/CANCELLED 与返回值不作城市成本，也不改保留方向（AL=FF）；保留方向在每次 `run` 开始清空，只由合法 `move` 改写；返回后先查 `current_port_id == -1`、月/日/tick 任一 ≥240，命中以 `CANCELLED` 中断；通过且有保留方向时走一步并照常判门。读档换状态返回 `LOAD_REQUESTED`，其他非 OK/CANCELLED 结果原样中断。
- 中文版行8..11对应的菜单没有研究绑定，服务不自带默认菜单；未注入时诊断 `city.side_menu_unwired`（每会话每序号一次），不打开、不移动。越界序号诊断 `city.command_unsupported`。

### 空闲帧（中文 1fea:BAC6/BC39）

- `CityCommand.action=idle`：玩家没有输入时，视图每 `CityActorRules.IDLE_FRAME_MSEC`（132 毫秒）发一次。`CityWalkFlow` 只调用一次 `CityActorRules.update`（原版 B469(−1)），不走步、不判门、不出提示，不改保留方向，发 `city.idle`。夜间照常重置人物初态，零随机。
- `UiPort.city_input` 对空闲帧不按 `wait_units` 取随机、不发 `ui.wait_unverified`。脚本化用例与场景录像不发空闲帧。
- 帧长依据（CA4 bit01 置位取 8 个 F1 单位，FMDRV 一单位约 16.58 毫秒）见 [城市空闲帧](../../research/city-idle-frame.md)。

## 7. 事件

`city.entered(port_id)`、`city.moved(pos, dir, phase)`、`city.door(building_id)`、`city.idle()`（空闲帧更新了人物，表现层只需重读 `CityWalkState.actors`）。

## 8. 关键规则约束

- 港号与地图、图块组的对应照 MOD-05:EFFECTIVE:R02。
- 出港先消费城市父层成本，再进入海上分支（MOD-05:EFFECTIVE:R04）。
- 画面合成（四分块图像加遮罩、AND/OR 合成）属于原版绘制方式，新实现用透明 PNG 精灵，不照搬；但帧选择规则照原版。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| CT-1 | 地图选择、碰撞、门（纯函数） |
| CT-2 | 城市漫步流程 |
| CT-3 | 城市人物初态与位置 |

## 10. 测试要求

- 130 个港的地图选择全部覆盖；碰撞判定按研究元数据边界逐项测试。
- 1560 个门全部能解析到建筑或出口。
