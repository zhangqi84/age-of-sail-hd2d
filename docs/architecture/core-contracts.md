# 基础契约

所有模块共用的类型和接口。签名用 GDScript 4 写法，全部强类型。这里给出的是**公开接口**，私有成员由实现者自定。

契约版本：`CONTRACT_VERSION = 23`（变更见 [CHANGELOG](CHANGELOG.md)）

GDScript 每个文件只能有一个 `class_name`。同一代码块里列出的多个类，实现时各占一个文件，文件名为类名的蛇形写法（如 `GameRng` → `game_rng.gd`）。

---

## 1. 定宽整数 `core/foundation/int_ops.gd`

公式里有截断、回绕、有符号除法的地方必须用这些函数，不得手写位运算替代。字段本身用普通 `int` 存储。

```gdscript
class_name IntOps
static func u8(x: int) -> int
static func s8(x: int) -> int
static func u16(x: int) -> int
static func s16(x: int) -> int
static func u32(x: int) -> int
static func s32(x: int) -> int
static func div_trunc(a: int, b: int) -> int     # 向零取整的整数除法（原版有符号除法）
static func mod_trunc(a: int, b: int) -> int     # 与 div_trunc 配套，余数符号随被除数
static func clamp_range(x: int, lo: int, hi: int) -> int
```

规则：
- 研究合同写明“低 16 位乘积再除”的，就先 `u16(a * b)` 再除，不能先除后截断。
- GDScript 的 `/` 对负整数向零取整、`%` 的余数符号随被除数，与 x86 一致；但为了可读和评审，凡是移植自原版的除法一律写 `IntOps.div_trunc`。

## 2. 随机 `core/foundation/game_rng.gd`

保留原版随机算法和每处随机的取值范围，保证概率分布与原版一致。

```gdscript
class_name GameRng extends RefCounted
var seed_state: int                                   # 持久化
func roll(bound: int, tag: StringName) -> int         # 原版语义：bound==0 返回 0 且不推进；否则推进一次，返回 [0, bound)
func chance_percent(p: int, tag: StringName) -> bool  # 等价于 roll(100) < p，用于“百分之 p”判定，具体比较方式照各公式出处
func idle_draws(count: int) -> void                   # 菜单等待期间的消耗（DEC-RNG-INPUT），只由 UiPort 调用（见 §7）
func set_trace(on: bool) -> void
func trace() -> Array[RngTraceEntry]                  # 测试用

class_name RngSet extends RefCounted
var main: GameRng        # 普通随机：state = u32(state*0x41C64E6D + 0x3039)，取高位 15 位后对 bound 取余
var story: GameRng       # 剧情随机：独立状态与算法（乘数 0x5D588B65，细节以研究合同为准）
var ext: GameRng         # 扩展随机：只用于因扩展内容而发生的随机，算法同 main，状态随存档保存（extensibility.md §4）
```

- `tag` 是调用点名称（如 `&"economy.pub.gamble.dice"`），用于测试追踪与调试，不影响结果。
- 原版的“场景域”“声音域”只影响画面和音效，在表现层用引擎自带随机即可，不进规则层。

## 3. 文本引用 `core/foundation/text_ref.gd`

```gdscript
class_name TextRef extends RefCounted
var id: StringName          # 原版文案用研究 text_id；界面文案用 "ui:<键>"
var args: Array             # int、String（已是名字的原样文本，如船名）、或嵌套 TextRef
var line: int = -1          # -1整段；其他值取格式化后NEWLINE控制分隔的第N行（从0起）
static func of(id: StringName, args: Array = []) -> TextRef
static func ui(key: String, args: Array = []) -> TextRef
```

规则层只构造 `TextRef`。格式化由表现层的 `TextService` 按当前语言完成（见 [K04](modules/text.md)）。

`line` 越界时诊断并返回空串；分行发生在参数替换与控制位置重定位之后，不在原文字节上切分。#56 范围补充批准 6199131490。

## 4. 事件 `core/foundation/event_bus.gd`

```gdscript
class_name GameEvent extends RefCounted
var type: StringName        # <领域>.<事件>，如 &"economy.money_changed"
var data: Dictionary

class_name EventBus extends RefCounted
signal emitted(event: GameEvent)
func emit(type: StringName, data: Dictionary = {}) -> void
func history() -> Array[GameEvent]       # 测试用：本次会话的事件记录（可关闭）
func set_history_enabled(enabled: bool) -> void  # 只影响后续记录，不影响信号
func clear_history() -> void
```

公共事件：

| 事件 | 数据 | 含义 |
|---|---|---|
| `text.show` | `ref: TextRef`、`speaker: StringName` | 显示一段对话或旁白 |
| `audio.music` | `track: int`；港口选曲另带 `port_id: int` | 播放原版第 N 号乐曲（含“保持不变”请求）。`port_id` 只由 `PortFlow.port_music` 附带，供表现层按港口、交易区从原创配乐候选表挑曲（用户 2026-11-22 定：原曲与新曲轮换）；不改请求号、不取规则随机数 |
| `audio.sfx` | `id: int` | 效果音 |
| `audio.sfx_clear` | 空 | DEC-SFX：立即清除当前原版效果音，不受 CA4 bit08 门控 |
| `scene.change` | `scene: StringName`、`args: Dictionary` | 切换场景 |

## 5. 数据模型 `core/model/`

### 5.1 约定

```gdscript
class_name Person extends RefCounted          # 示例
var id: int                                  # 原版序号（0..119），也是存档中的键
var first_name: TextRef                      # 原版人名是文案；玩家改的名字存 String 于 custom_name
var custom_name: String
var leadership: int                          # 统率 0..100（范围出处见状态目录）
var seamanship: int
var knowledge: int
var intuition: int
var courage: int
var swordplay: int
var charm: int
var luck: int
var nav_level: int
var battle_level: int
var nav_exp: int
var battle_exp: int
var age: int
var loyalty: int
var fleet_link: FleetLink                    # NONE、FLEET、RESERVED_FE；见数据契约 §5
var fleet_uid: int                           # FLEET 时引用舰队 uid，其余为 -1（引用规则见 §5.3）
var port_id: int
var post: Post                               # 岗位枚举
var skills: Array[String]                # 已掌握技能（原版 5 种）
func to_dict() -> Dictionary
static func from_dict(d: Dictionary) -> Person
```

所有模型类都：
- 只含数据和简单的派生读取方法，**不含规则**（规则在 `core/rules/`）。
- 实现 `to_dict()` / `from_dict()`，用于存档和测试夹具。
- 字段在类里按研究状态目录的顺序排列，并在注释里写原字段 ID，方便核对。

### 5.2 GameState

```gdscript
class_name GameState extends RefCounted
var calendar: Calendar          # 日期、tick
var player: PlayerState         # 主角身份、资金；其他域独立建模
var persons: Array[Person]
var fleets: Array[Fleet]        # 玩家舰队与 NPC 舰队
var ships: Array[Ship]          # 船只实例
var ports: Array[PortState]     # 港口动态状态（归属、经济、投资）
var nations: Array[NationState]
var voyage: VoyageControl      # 天气与航行条件
var party: PartyState           # 随身物品与伙伴
var hero_fame: Array[HeroFame]   # 声望、关系与爵位
var inventories: Array[ShipInventory] # 每船货物与供应
var port_locations: Array[PortLocation] # 130港口缓存归属
var world: WorldState          # 图表与坐标事件日志
var discoveries: Array[DiscoveryState]
var items: Array[ItemState]
var story: StoryState           # 剧情进度、旗标、任务
var rng: RngSet
var meta: SaveMeta              # 规则/数据版本、主角编号等
static func new_game(data: GameData, hero: int) -> GameState
func to_dict() -> Dictionary
static func from_dict(d: Dictionary) -> GameState
```

新游戏初始状态由工具从原版初始数据（DATA1 第 15 号成员）转换成 `data/initial_state.json`，`new_game` 通过 `GameData.initial_state()` 取得，不在代码里写死初值。

### 5.3 实体身份与引用（DEC-IDENTITY-REF）

- **固定实体**（人物、国家、港口、发现物、物品、名人、酒馆人物）：`id` = 原版序号，终身不变。
- **槽位会重用的实体**（船只实例、船只库存、舰队）：有两个字段。
  - `slot`：原版槽位号，决定容量上限、显示顺序和整理顺序。
  - `uid`：新建时由分配器分配，**永不重复**（同一个 `slot` 被重新使用时得到新的 `uid`）。这就是 DEC-IDENTITY-REF 中“稳定实例 ID 加世代号”的实现方式：`uid` 本身已唯一，不再另存世代号。
- 空槽（原 ID=FF 等）不导出为实体、不分配 uid。固定实体 `id` 必须在各自数量范围内且集合完整；可重用实体 `slot` 必须在容量范围内，集合不超过容量，`next_uid` 从实际存在实体的最大 uid 派生。
- 扩展包中的固定实体：`id` 由包在 `pack.json` 中静态声明的区间分配，发布后永不改变、永不复用；0–999 保留给原版。另有字符串 `key` 供编写内容与诊断使用，运行时引用仍用 `_id`（[可扩展性](extensibility.md) §3）。
- 跨对象引用：指向固定实体的字段名以 `_id` 结尾，存 `id`；指向可重用实体的字段名以 `_uid` 结尾，存 `uid`。不存在“存槽位号的引用字段”。
- 分配器：`GameState.meta.next_uid: int`，所有可重用实体共用一个递增计数，随存档保存；读档后继续递增。新游戏时初始实体的 `uid` 按“类别基数 + slot”规则确定性生成（具体基数在数据契约 [data-schema.md](data-schema.md) 中定稿），`next_uid` 从最大值加 1 开始。
- `GameState.from_dict` 校验：所有 `_uid` 引用都能找到对象，`uid` 不重复，`next_uid` 大于现有最大 `uid`。

## 6. 静态数据 `core/data/`

```gdscript
class_name GameData extends RefCounted
static func load_from(dir: String) -> GameData
func data_version() -> String
func port(id: int) -> PortDef
func goods(id: int) -> GoodsDef
func ship_type(id: int) -> ShipTypeDef
func item(id: int) -> ItemDef
func person_template(id: int) -> PersonDef
func discovery(id: int) -> DiscoveryDef
func event_script(script_id: StringName) -> EventScript
func city_map(port_id: int) -> CityMapDef
func world_map() -> WorldMapDef
func table(name: StringName) -> Array[Dictionary]     # 其他原版数值表
func initial_state() -> Dictionary                    # data/initial_state.json 的内容（只读副本），供 GameState.new_game 使用
func name_part(nation: int, candidate: int, last: bool) -> StringName   # CONTRACT 11：NAME 姓名段索引，见下
```

- `name_part`（M3-E，CONTRACT 11）：按国家（6 国）、候选号（16 对）与姓/名返回已校验的原文文本 ID，查询不消费随机；索引来自三份文案 JSON 的 `name_parts`（原文 NAME 交错索引，不受简繁转换与校勘影响）。旧内容包缺索引时返回空 `StringName` 并只诊断一次（`data.name_parts_missing`），调用方跳过该再生者。

- 定义类（`*Def`）只读，字段名有业务含义，数值来自原版。
- 数据文件是 `data/` 下的 JSON（规则用）和 Godot 资源（图像、TileSet、音频，表现用），全部由 `tools/` 生成。

## 7. 交互 `core/app/`

分两层：

- `Interaction`（抽象）：只负责“向玩家提问并拿到回答”，以及报告玩家在这个提问上**等待了多少个计时单位**。游戏中由 `game/interaction/` 实现，测试中由 `ScriptedInteraction` 实现。它不持有游戏状态，也不碰随机。
- `UiPort`（`core/app/ui_port.gd`，具体类）：流程实际调用的对象（`ctx.ui`）。它转发给 `Interaction`，拿到回答后按等待单位调用 `rng.main.idle_draws(n)`，再把回答交给流程。菜单等待的随机消耗因此只在 `core/` 中发生，可复现、可测试。

```gdscript
class_name Interaction extends RefCounted     # 抽象
func choose(menu: MenuSpec) -> Choice                       # 协程；返回所选项或取消
func confirm(question: TextRef) -> Choice                   # 是1/否0；Esc等同否，cancelled恒为false
func input_number(prompt: TextRef, min_v: int, max_v: int) -> Choice
func input_name(prompt: TextRef, max_cells: int, initial: TextRef = null) -> Choice  # 按格数计（一个字符一格，拒绝 C0/C1 控制字符）：主角每段 6、船名 7、补给港 8（CONTRACT 14）；initial 预填当前名字，cancelled 且 value 4 表示“返回上一步”（新游戏引导，10-24）
func show_text(ref: TextRef) -> Choice                      # 协程；等玩家确认后返回（cancelled 恒为 false）
func append_text(ref: TextRef) -> void                      # CONTRACT 18：剧情 C8 追加文字，不等待确认
func wait_continue(page: Array[TextRef]) -> Choice          # CONTRACT 18：剧情 C7 继续标记并等待确认
func show_portrait(kind: DialogPortrait.Kind, id: int, slot: DialogPortrait.Slot) -> void  # 契约 29（ART-12）：对话说话人立绘；非抽象，默认忽略
func pick_on_map(spec: MapPickSpec) -> Choice               # 海图/城市地图上选点
func city_input() -> CityCommand                            # 城市漫步的每步操作（方向、打开菜单或空闲帧 idle）
func sea_input() -> SeaCommand                              # 航行中的每步操作
func battle_input(spec: BattleInputSpec) -> BattleCommand   # 海战每回合命令
func duel_input(spec: DuelInputSpec) -> DuelCommand

class_name UiPort extends RefCounted
func _init(interaction: Interaction, rng: RngSet) -> void
# 方法与 Interaction 一一对应、签名相同；流程只调用 UiPort

class_name MenuSpec extends RefCounted
var id: StringName              # 原版菜单号或新菜单键，如 &"menu:6"
var title: TextRef
var options: Array[MenuOption]
var cancellable: bool

class_name MenuOption extends RefCounted
var value: int
var label: TextRef
var enabled: bool

class_name Choice extends RefCounted
var cancelled: bool
var value: int
var text: String
var wait_units: int             # 记录的等待单位；18.2Hz与原版外层轮询换算待核
```

`CityCommand`、`SeaCommand`、`BattleCommand`、`DuelCommand` 同样带 `wait_units`。

- 菜单项是否可选、数量上下限等都由规则层算好再放进 `MenuSpec`，UI 不做业务判断。
- 哪些提问类型会消耗等待随机、每个计时单位消耗几次，由 `UiPort` 内的一张表决定，表中每一行注明研究出处（MOD-13:EFFECTIVE:R03）。
- `ScriptedInteraction` 的每条应答写明 `wait_units`，因此测试可复现。
- 读档替换会话时，`GameFlow` 用新状态的 `RngSet` 新建 `UiPort` 和 `FlowContext`；`Interaction` 实例可以复用，因为它不持有随机源。
- **DEC-RNG-INPUT 的验收口径**：相同初始状态、相同玩家输入、相同的记录等待单位，结果完全相同。实际游玩中等待时长由真实时间决定，不承诺与原版逐次相同，只保证算法与取值方式相同。

M5-C 新增（CONTRACT 18）——剧情文字页与继续等待（#203，DEC-STORY-MODERN）：

- `append_text(ref)`：剧情 `C8`。只把文字追加到当前页，**不等待确认**，没有回答，不记等待单位、不消耗随机。连续多条 `C8`（中间没有 `C7` 或其他提问）拼接为同一页，中间不停顿、不插入换行。可以是协程（表现层打字动画），但不得等待玩家输入。
- `wait_continue(page)`：剧情 `C7`。显示“继续”标记并等待确认；`page` 是自上次边界以来 `append_text` 追加的文字，可能为空（原版 `C7` 前没有新文字时也会等待）。返回 `Choice`，`cancelled` 时剧情事件按取消结束（沿用旧 `C8` 显示取消的语义）。
- **页边界**由 `UiPort` 维护：`wait_continue` 结束一页；其他任何提问（`choose`、`confirm`、`show_text` 等）开始时也结束当前页，因此 `C8` 后直接 `E9` 时由确认框等待，不再多一次继续确认。页只是表现边界，不入存档。
- **等待随机**：`wait_continue` 的等待种类为 `&"continue"`，已核为**不抽随机**、不发诊断：中文 DOS 解释器分派表 3e09:5055 的 C7 项 3e09:510E 只调继续标记 2000:47AB（见 [input-wait-rng](../research/input-wait-rng.md) §4）。`append_text` 没有等待，不经 `_consume`。
- `ScriptedInteraction`：`append_text` 不消费应答，记入 `texts` 与 `appended`；`wait_continue` 消费一条应答，期望键为 `show_text:<页内最后一条文字 id>`，空页为 `continue`，并把页记入 `pages`。键名沿用旧录制的应答流：原版 4198/4275 条 `C8` 紧接 `C7`，旧语义下每条 `C8` 的确认点与新语义的 `C7` 确认点一一对应；不对应处会如实失配。
- 剧情原生 `C0/C3/C4/C5/CB/CC/CD` 不经 `UiPort`，只发事件（见下表），由表现层承接；窗口栈 `StoryWindowStack` 由 `EventRunner` 跨事件保留，只存内存，归属的 `GameState` 被替换后重建。

| 事件 | 载荷 | 来源 |
|---|---|---|
| `story.window` | `{op: "open", slot, pushed, stack}` | `C0 n`，n<4；已在栈中只重选，栈未满才压栈，栈满仍改当前窗口 |
| `story.window` | `{op: "select", slot, stack}` | `C5 n`，仅 n 在栈中时生效 |
| `story.window` | `{op: "pop", slot, current, restore_background, clear_text, stack}` | `C3`；`slot` 为弹出的编号，非零恢复底图、零号清文字区；空栈 `slot = -1` |
| `story.window` | `{op: "close_all", slot: -1, stack: []}` | `C4` |
| `story.portrait` | `{slot, member, source}` | `CC`（`source = "immediate"`）/`CD`（`"variable"`）；成员号是 KAO 成员，不是人物 ID，也不代表说话人；当前窗口为空时不发 |
| `story.illustration` | `{file, member, index, x, y}` | `CB`；`file = "event<主角+1>"`，`index` 为 45E3B0 累加基数 + member，文件号超出 0..6 时基数退 0 |
| `story.continue_wait` | `{}` | `C7`，在 `wait_continue` 之前发出 |

M4-C 新增（CONTRACT 15）：

```gdscript
class_name BattleInputSpec extends RefCounted
var unit_uid: int = -1          # 当前操船单位的 ship_uid；-1 表示无对应单位
```

- `unit_uid` 只是输入上下文，不改变 `options` 或规则。只有 `PlayerTurnFlow`（`combat.command`）和 `PlayerMoveFlow`（`combat.move`）填当前真实单位的 `ship_uid`，其他构造处保持 -1（#133，评论 6225286566 批准）。
- 视图按 `CombatService.get_battle_unit(unit_uid)` 读单位状态；`unit_uid = -1` 或查不到时不显示单位状态行，不得把任一可见船标为当前船。

M5-A 新增（CONTRACT 16）——表格、信息面板与物品菜单（`MenuSpec` 子类，仍经 `Interaction.choose(MenuSpec) -> Choice`）：

```gdscript
class_name TableMenuSpec extends MenuSpec
var columns: Array[TextRef] = []      # 列标题
var cells: Array[Array] = []          # 每行一组 TextRef，与 options 同序同量
var selectable: bool = true           # false：只读表，可聚焦、翻页，不提交行选择

class_name InfoPanelSpec extends MenuSpec
var fields: Array[Dictionary] = []    # 字段行
var sections: Array[Dictionary] = []  # 分节：可含 title: TextRef 与 fields
# _init 时 options 默认为一项 common.cancel（value 0）

class_name ItemMenuSpec extends TableMenuSpec
var row_metadata: Array[Dictionary] = []   # 与行同序：item_id、slot、equipped、category
var fields: Array[Dictionary] = []         # MENU33 同次显示的物品详情（#148 批准 6226925915）
```

- `MenuSpec` 原字段与 `make` 签名不变；本批不新增 `Interaction` 抽象方法，也不改既有 `Interaction`/`UiPort` 签名。
- 字段行格式：`key: StringName`、`label: TextRef` 或 null、`value: TextRef`，技能行另有 `active: bool`（false 只灰显文字，不改变焦点）。数值由 core 按明确格式放进 `TextRef` 参数，UI 不推断格式。
- `options.value` 是 core 事先定好的选择值；物品选择器的选择值是随身槽下标，同一物品 ID 占多槽时各占一行。`ItemMenuSpec` 的详情与动作菜单在同一次 `choose` 中显示，不另起 InfoPanel 等待。
- **等待种类**：`UiPort.choose` 对 `InfoPanelSpec`，或 `selectable == false` 的 `TableMenuSpec`，按面板 id 分类：`UiPort.PANEL_POLLED` 里的面板（原版看信息时停在列表或菜单轮询里）记 `&"panel_polled"`，每单位一次 R100；`UiPort.PANEL_CONTINUE` 里的面板（原版自带继续标记 47AB 或只等键）记 `&"panel_continue"`，不抽随机；航海日志 `fleet.information.log` 有翻页按钮时算前者，单页算后者。表外的面板记 `&"panel"`，不抽随机，发 `ui.wait_unverified {kind: &"panel", units}` 诊断。逐个面板的依据见 [input-wait-rng](../research/input-wait-rng.md) §5。其余仍记 `&"choose"`。
- 草案中的 `InfoPanelSpec.wait_kind` 字段未采用（等待种类按类型判定），已删除。
- `SeaCommand.action` 新增允许值 `&"info"`：海上 MENU26 情报入口，由 `VoyageFlow` 调 `InfoMenuFlow.run`，结束后回到同一航海输入步，不推进时间。港内不开放。
- `SeaCommand.action` 新增允许值 `&"command"`（#326）：海上 MENU28，见文末“海上玩家主动开战”。

## 8. 流程上下文与结果 `core/app/`

```gdscript
class_name FlowContext extends RefCounted
var state: GameState
var data: GameData
var rng: RngSet          # 等于 state.rng
var ui: UiPort            # 绑定本会话的 RngSet
var events: EventBus
var services: Services   # 各领域服务实例的集合，见 9
var sfx_wait: Callable   # DEC-SFX：可选协程 (irq: int) -> void；无绑定即时返回，不抽随机
var combat_presentation: Callable # DEC-SFX：可选协程 (cue: StringName, data: Dictionary) -> void

class_name FlowResult extends RefCounted
enum Kind { OK, CANCELLED, GAME_OVER, RETURN_TO_TITLE, LOAD_REQUESTED }
var kind: Kind
var value: int
var data: Dictionary
```

原版各种返回约定（AX、FF、零返回、G 终止、F0 继续……）在移植时逐一映射到 `FlowResult.Kind` 或流程内的分支，映射关系写在对应流程文件头注释里。

DEC-SFX：`AudioCues.sfx(ctx, id)` 统一按 `SessionSettings.enabled_option_3` 门控编号 0..7；`sfx_clear(ctx)` 无条件清除。`GameSession` 持有并在采用新状态时复制上述两个可选表现回调，等待后由调用流程检查上下文归属。IRQ 等待只延迟表现，不改变状态或随机。`combat_presentation` 的 `cannon_flight`、`duel_lead_in`、`duel_follow_through` 分隔发炮/命中及单挑第4帧；`data.frame_count` 是表现帧数，秒数由表现层决定。入港逐人升级的 `AudioCues.port_level_up(ctx)` 播放编号5、等待97 IRQ后清除；入港奖励生产者仍依赖 #152，不在音效任务中补造经验值。

## 9. 服务集合 `core/app/services.gd`

各领域对外的服务对象集中在这里，流程通过 `ctx.services.<领域>` 调用别的领域。服务及命令表位于 `core/flows/<领域>/`，与业务数据类和交互流程同层；`core/rules/<领域>/` 只放纯规则函数，不引用流程层。K08 交易对 ShipInventory 的修改委托 K09 `FleetCargoService`。

```gdscript
class_name Services extends RefCounted
var calendar: RefCounted      # K05
var city: RefCounted              # K06
var voyage: RefCounted          # K07
var economy: EconomyService        # K08
var fleet: RefCounted            # K09
var world: RefCounted            # K10
var story: RefCounted            # K11
var combat: RefCounted          # K12
```

服务的公开方法列在各模块文档里；新增或修改公开方法走接口变更流程。

M3-E 新增（CONTRACT 11）：

```gdscript
func get_duel_balance(ctx: FlowContext) -> int   # selector6 只读查询门
```

- 剧情规则（`StoryProjection`）只经此方法读取单挑余额，不识别具体战斗服务类型；`combat` 未装配或不是 `CombatService` 时诊断 `story.duel_unwired` 并返回 0。余额生命周期见 [K12](modules/combat.md) §5。
- `Services.for_state` 装配时调用 `WorldService.bind_domain_writers(fleet, economy)`，国家月结经 K08/K09 有界写入入口提交（见 [K10](modules/world.md) §5）。

M3-F 变化（CONTRACT 12）：

- `Services.for_state` 装配时另调用 `StoryService.bind_state(state)`，供 `list_tasks`、`get_route_progress` 等不带 `ctx` 的查询读当前状态（见 [K11](modules/story.md) §6）。`Services` 字段本身不变。
- 两项经批准的跨领域有界写入（登记于此，其他写入仍归原所有者）：
  - K07 自动到港：`AutoPilotRules.select_target(fleet, control, point, exact = false)` 把 K10 所有的 `Fleet.objective` 清为 0（原版 auto-port 清 +0x1B）；任意点选择（`exact = true`）不改 `objective`。
  - K11 `F4` 结局：只清 `SessionSettings.enabled_option_1`/`enabled_option_6`（CA4 的 02h/40h），CA5 及其余设置位仍归 K13。

M4-A 新增（CONTRACT 13）——应用会话与阶段机（K13，`core/app/`）：

```gdscript
class_name GameSession extends RefCounted
var ctx: FlowContext
var session_rng: RngSet          # 会话随机源，跨标题延续；persist_ext 恒为 true
var clock: Callable              # 注入的单调秒钟（游戏时长），core 不读 Time/OS
var timestamp_clock: Callable    # 注入的 unix 时间戳；缺省时存档写 0 并诊断
var thumbnail_provider: Callable # A2 城市帧 16（11-12）：注入的存档缩略图来源，无参返回 PNG 字节，可为空
var save_store: SaveStore
var resume_point: StringName     # &"port" / &"sea" / &"city"（DEC-CITY-SAVE，按 PORT 阶段进入）
func _init(data: GameData, interaction: Interaction, events: EventBus, directory: String = "", injected_clock: Callable = Callable()) -> void
func reset_title() -> bool       # 按中文 1C3A2 模板重建，保留会话随机源
func adopt(state: GameState) -> bool   # 读档或新游戏：采用状态并重建全部服务，旧 owner 失效
func sample_elapsed() -> int
func restart_elapsed(seconds: int = 0) -> void

class_name GameFlow
enum Phase { TITLE, NEW_GAME, PORT, SEA, ENDING, QUIT }
static func run(session: GameSession) -> FlowResult
```

- 事件：`app.phase_changed {phase}`、`app.game_started {hero}`、`app.autosaved {slot}`。
- `GameData.selectable_heroes() -> Array[Dictionary]`：从 persons 读可选主角（`id`、`hero_choice_text_id`），菜单序号映射到实体 ID，不写死人数（R9）。
- 新游戏写入序列经有界入口：`FleetService.initialize_new_game_luck(rng)`、`set_new_game_names(first, last)`；`WorldService.initialize_player_fleet_status`/`mark_new_game_port`/`initialize_new_game_discoveries`/`initialize_new_game_origin`/`initialize_new_game_chart`/`restore_saved_sea_origin`；`CalendarService.on_new_game_resume()`（只恢复调度缓存，不推进日期）。
- `EntrySelector` 参数比较为递归结构比较：int/float 数值相等，bool、字符串、null 按类型区分，键集合一致，数组按序（#112 批准）。
- `Person` 可选 `custom_first_name`/`custom_last_name`（各 ≤6 字，schema 与运行时都校验）；`World` 可选 `saved_sea_x`/`saved_sea_y`（旧档为 -1，读档时保守重建并诊断一次）。

M4-B 新增（CONTRACT 14）——表现层所需的只读查询与有界写入：

```gdscript
# K06
func CityService.is_walkable(cell: Vector2i) -> bool                    # 复用城市双脚通行规则
func CityService.get_palette_selection(clock: int, invert: bool = false) -> Vector2i   # 委托 ScenePaletteRules
# K07
func VoyageService.is_passable(position: Vector2i) -> bool              # 复用 MoveRules
# K05
func CalendarService.get_clock() -> int
# K10
func WorldService.list_visible_fleets() -> Array[Fleet]   # 24×24 视窗、瞭望半径、暴风/雾时隐藏
func WorldService.fleet_look(fleet_uid: int) -> Dictionary   # 只读外观 {ship_type, nation, affiliation}；LOOK_NATION/LOOK_PIRATE/LOOK_NONE，无船 LOOK_NO_SHIP、无国 LOOK_NO_NATION
func WorldService.get_sea_cell_kind(position: Vector2i) -> int
func WorldService.get_palette_selection(invert: bool = false) -> Vector2i   # 含海上天气分支
func WorldService.rename_supply_port(port_id: int, value: String) -> bool    # 8 格
func WorldService.commit_investment(port_id: int, controller: int) -> bool   # 投资后控制国、奖励、友好度（有界写入）
# K08
func EconomyService.bind_investment_writer(world: WorldService) -> void      # 弱引用
func EconomyService.commerce_invest_limit(port_id: int) -> int
func EconomyService.invest_commerce(port_id: int, amount: int) -> bool
func EconomyService.market_rate_rows(port_id: int, category: int) -> Array[Dictionary]
```

- `ScenePaletteRules`（`core/rules/world/`）：场景色表选择，城市与海上共用。中文 1E95A..1E9B3：C2D6 反色优先；港内按时刻表 `[0,1,2,2,3,0]`（clock/12）；海上（港号 FF）读天气低四位，1 取夜表、3 取雾表（1E97B）。表为中文 MAIN.EXE 292860 起的 5 张 48 字节表。
- 事件 `voyage.moved` 载荷新增 `moved: bool`，直接取自 `MoveRules.step`：只累积分数也算 true；被挡住为 false。
- 投资顺序：商业投资先扣款，再算支持度与控制国；工业投资相反。不合并两者的顺序。

M4-C 新增（CONTRACT 15）——海战/单挑只读查询、挂起保护与存读档界面协议：

```gdscript
# K12 CombatService
enum TerrainClass { WATER, COAST, LAND }
func get_battle_unit(unit_id: int) -> BattleUnit          # 按 BattleUnit.id()（fleet_ship_uid，未设退回 ship_uid）查本次海战单位；战斗外或未命中返回 null
func list_visible_units() -> Array[BattleUnit]              # 逻辑视窗内耐久 > 0 的单位（中文 149E3/FA0A），表现层不得扩展可见范围
func get_terrain_class(cell: Vector2i) -> TerrainClass      # 地形低 5 位：4 为陆，5..12 为岸，其余为水；战斗外或越界返回 WATER
# DuelFlow 具名常量（值不变）
const MAX_EXCHANGES: int = 20
const MAX_BALANCE: int = 200

# K13 GameSession（在 CONTRACT 13 基础上增加）
var step_input_kind: StringName  # &"city" / &"sea" / &""：组合根报告的逐步输入等待种类
var suspend_checked: bool        # 本进程是否已做过启动时挂起档检查
var suspend_written: bool        # 本次挂起是否写过 suspend 槽
func set_step_input(kind: StringName) -> void   # 只接受 &"city"/&"sea"，其他值记为 &""
func abandon_for_quit() -> void  # 退出用：以同一状态新建 FlowContext，旧上下文 state 置空令旧协程 owner 检查失效，再切到 QUIT

# K13 SaveEntryFlow（存读档入口，静态）
static func build_menu(session: GameSession, loading: bool) -> SaveMenuSpec
static func adopt_loaded(session: GameSession, loaded: SaveLoadResult) -> bool   # 普通读档与挂起恢复共用的采用步骤
static func load_failure(reason: StringName) -> TextRef

class_name SaveMenuSpec extends MenuSpec    # 沿用 MenuSpec 选项值与 choose 等待协议
var slots: Array[SaveSlotStatus]            # 与 options 同序
var saving: bool

# K13 SuspendFlow（DEC-PLATFORM-SUSPEND，静态）
static func write_protect(session: GameSession, resume_point: StringName) -> Error
static func clear(session: GameSession) -> void
static func on_resume(session: GameSession) -> void
static func offer(session: GameSession) -> FlowResult      # 协程；标题阶段启动时调用一次
```

- `combat.duel_started` 载荷 `{player_id, opponent_id, naval, mode, player_side}`，`player_side = 0 if mode == 1 else 1`，视图据此映射双方动作、名字和余额方向；`combat.duel_ended` 载荷 `{balance, result_code}`。两者都在 `run_duel` 内发出（重入或参数无效直接返回时不发）。
- `GameSession.reset_title()` 有上下文时删除 `suspend` 槽并清空 `step_input_kind`；`GameFlow.change()` 每次切换阶段清空逐步输入种类。`GameFlow.run` 在 TITLE 阶段先调 `SuspendFlow.offer`，进入 NEW_GAME 时清 `suspend`；会话进入 QUIT 后返回 `FlowResult(OK, 0x80)`，不再采用旧返回值重启阶段。
- `SaveEntryFlow.build_menu`：读档列 10 个手动槽加 `auto`，存档只列 10 个手动槽，均不列 `suspend`。存在但无效的槽按原因显示 `save.version_slot`（`save_version`）、`save.content_slot`（`content_packs`/`pack_initial_missing`/`pack_initial`）或 `save.corrupt_slot`，读档时不可选。存档时空槽确认用 `save.new_confirm`，已有档用 `save.write_confirm`。
- `adopt_loaded`：`session.adopt` 成功后恢复 `resume_point`、游戏时长，清 `from_port` 与逐步输入种类，恢复日历调度缓存、重置城市、恢复海上原点，最后删除 `suspend` 槽。
- DEC-CITY-SAVE（2026-10-30）：`SaveEntryFlow.save_resume(session)` 给出手动存档恢复点——SEA 阶段不在港为 `&"sea"`，PORT 阶段且 `CityService.capture_resume(port)` 非空为 `&"city"`，其余为空（`run(session, false)` 发 `app.save_point_rejected` 拒绝）。`write` 在 `&"city"` 时写 `SaveData.city`，取不到站位返回 `ERR_UNAVAILABLE`。`adopt_loaded` 重置城市后对 `&"city"` 调 `CityService.set_pending_resume(city)`；`CityService.run_walk` 在进港初始化、补给刷新与进港钩子之后套用，港口不符或站位不可通行时留在入口并发 `city.resume_rejected {port_id, saved_port}`。`CitySideMenuFlow` 的功能菜单经 `Services.application_session` 取会话，在菜单内置 `manual_save_open`，“储存档案”“取出存档”接 `SaveEntryFlow.run`。
- `load_failure` 把失败原因映射为文案：`save_version` → `save.load_version`；三种内容包原因 → `save.load_content`；`checksum` → `save.load_checksum`（存储后端预留，当前后端不产生）；`json`/`header`/`state`/`static_references`/`nation_events`/`save_version_invalid` → `save.load_corrupt`；其余 → `save.load_failed`。
- 挂起保护规则见 [多平台](platforms.md) §5 的 M4-C 实施细节。

M5-A 新增（CONTRACT 16）——情报、物品与人物年结：

```gdscript
# K09 FleetService
func list_information_people() -> Array[int]                       # 主角在前，其后名册中非空且有效的人物，保持名册顺序
func get_ship_info(ship_uid: int) -> Dictionary                    # 己船窗口字段（中文 213A3..21851），不刷新 load_cache
func get_person_info(person_id: int, own: bool = true) -> Dictionary   # own 对应原版 BX=1/0 两分支
func get_cargo_info(ship_uid: int) -> Dictionary                   # 单船有效货槽
func get_lord_info() -> Dictionary                                 # 金币/金块、三项名声、六国贡献
func get_fleet_info(fleet_uid: int) -> Dictionary                  # 原版六项汇总；敌队用原版 25/50 默认分工
func build_information_panel(id: StringName, info: Dictionary) -> InfoPanelSpec  # 海上与海战两处共用；info.valid 为 false 时返回 null
func persons_yearly(_ctx: FlowContext) -> FlowResult               # 年结步骤 fleet.persons_yearly
func equip_item(item_id: int) -> bool                              # ItemState.equipped 的唯一写入口

# K08 EconomyService
func remove_first_carried_item(item_id: int) -> bool               # 首个同 ID 随身槽置 -1
func active_facility() -> FacilitySession                         # 当前设施活对象或null；调用方不得写，只读facility/port_id；不创建、不告警、不发事件、不抽随机、不改状态（#267批准6248755447；评审6250208590补充）

# K10 WorldService
func run_items(ctx: FlowContext) -> FlowResult                     # 协程；海上与海战共用的物品父流程

# K12 CombatService（只读）
func list_information_fleets() -> Array[BattleSide]                # 非己方且有舰队的阵营；不按视窗过滤
func list_information_targets() -> Array[BattleUnit]               # 他方、在视窗内、未离脱（orders & 0x40 为 0）、耐久非 0；不检查船员数
func is_information_enabled(index: int, current_unit_id: int = -1) -> bool
func list_operation_rows() -> Array[Dictionary]                    # 玩家可行动船：unit/serial/flagship/orders/target
```

- 情报查询返回 `Dictionary`：通用字段 `valid: bool`、`title: TextRef`、`fields: Array[Dictionary]`（格式见 §7），部分另有 `ship_uid`/`person_id` 与内部核对用的数值 `stats`。引用无效时只返回 `{valid: false}`，由调用流程诊断，不编造字段。返回中的模型引用只能读。以上查询都不抽随机、不写状态、不发事件。
- `is_information_enabled`：第 5 项要求至少一艘可行动的情报目标；第 6 项从 `current_ship_uid` 之后的己方节点开始找可行动单位（中文 1039C..10457 的 bit40 语义，不是全队计数）；0..4 恒可选，越界为 false；战斗外为 false。
- `persons_yearly`：遍历全部实际 `persons`（含非玩家、未雇用和扩展人物，不按原版人数截断），年龄按 BYTE 加 1，255 回绕为 0（`PersonAgingRules.yearly`）；不抽随机、不发事件。由 `PeriodicFlow` 的 `YEARLY_STEPS` 在 `calendar.pub_yearly` 之前调用，退休判断在两者之后。
- `equip_item`：已装备则取下；否则按随身槽重建三组装备（同组只留一件，异常多件按槽序保留最后一件），未知位与非随身物不动。物品不存在、不在随身槽、或类别不可装备时返回 false 且不写。无随机。
- `remove_first_carried_item`：把 `party.item_ids` 中首个等于 `item_id` 的槽置 -1，不压缩；找不到返回 false 且不写；无随机（#148 批准 6226925915）。
- `run_items`：由 `ItemUseFlow.run(ctx, world)` 实现；不推进时间，海战中使用物品也不消耗行动。缺 `EconomyService` 时应急类物品在治疗和随机之前拒绝（`item.remove_unwired`，返回 CANCELLED）。香油的唯一 R6 抽取仍由既有 `apply_cure` 使用，未重复抽取；删除物品在 `show_text` 返回之后、且 owner 未变时才执行。
- `DuelSetup.player_side() -> int`（`mode == 1` 为 0，否则 1）取代原先两处重复表达式，`combat.duel_started.player_side` 载荷不变。
- 删除（相对 CONTRACT 15）：诊断 `combat.information_ui_unwired`、`combat.item_menu_unwired`（父流程已接入）；事件 `combat.information {kind}`（改为实际只读窗口交互，不再发此事件）；`PlayerTurnFlow.INFO_OFFSETS` 常量。`PlayerTurnFlow.information(session)` 保留为兼容包装，转调 `InformationFlow.run(session)`。
- 没有新增领域 `GameEvent` 类型或载荷字段。新增诊断：

| 键 | 载荷 | 发出处与粒度 |
|---|---|---|
| `fleet.info_window_unwired` | `index` | `InfoMenuFlow`：第 5..9 项占位，或 0..4 项面板投影无效；同一次运行每项一次 |
| `combat.information_service_unwired` | 无 | `InformationFlow`：缺 `CombatService` 或 `FleetService`；每场海战一次 |
| `combat.item_world_unwired` | 无 | `PlayerTurnFlow`：缺 `WorldService`；每场海战一次，不消耗行动 |
| `combat.information_panel_unresearched` | `kind` | `InformationFlow`：面板投影无效（`build_information_panel` 返回 null）时改显只含名字的兜底面板；同一次情报流每种面板一次 |
| `combat.information_serial_unresearched` | 无 | `InformationPanelRules.status`：目标编号超出已核实的编号表；每次计算都发 |
| `combat.information_target_missing` | 无 | `InformationPanelRules.status`：orders 含 0x80 但目标不存在；每次计算都发 |
| `item.reference_missing` | `id` | `ItemUseFlow.picker`：随身槽物品无定义或无状态，该行跳过 |
| `item.measure_unwired` / `item.map_unwired` | 无 | `WorldService.warn_once`：测量仪器/地图未接入，零写入零随机 |
| `item.remove_unwired`（error） | 无 | `ItemUseFlow`：应急物品缺删除写入者 |
| ~~`voyage.menu28_unwired`~~ | — | — | #326 已删除：海上 `+` 改为提交 `&"command"` 打开 MENU28 |
| ~~`voyage.menu28_scout_unwired` / `voyage.menu28_negotiate_unwired`~~ | — | TIME-7/FLEET-4 已删除：侦察接 `SeaScoutFlow`、交涉接 `SeaNegotiateFlow` |
| `voyage.negotiate_combat_unwired` | 无 | `SeaNegotiateFlow`：对方来收拾主角（模式 11）要开战但 `Services.combat` 不是 `CombatService`，返回 `CANCELLED` |
| `voyage.attack_combat_unwired` | 无 | `SeaAttackFlow`：确认开战但 `Services.combat` 不是 `CombatService`，返回 `CANCELLED` |

- 流程与纯规则（实现接缝，登记备查）：`InfoMenuFlow.run(ctx) -> FlowResult`（`core/flows/fleet/`；海上与登陆开放，港内或缺 `FleetService` 时直接返回 OK；第 9 项占位诊断，其余已落地）；`InformationFlow.run(session: BattleSession, actor: BattleUnit = null) -> void`（`core/flows/combat/`，七分支，取消回到情报菜单或当前船，不提交行动）；`ItemUseFlow.run`/`picker(ctx) -> ItemMenuSpec`/`detail_fields(ctx, definition, item) -> Array[Dictionary]`/`action_menu(definition, fields) -> ItemMenuSpec`；`InformationRules.ship/person/cargo/lord/fleet`（参数含 `FleetService`，因此放在 `core/flows/fleet/`，不在 `core/rules/`）；`InformationPanelRules.status(row)`/`enemy_ship(state, data, unit, admiral_id)`；`ItemUseRules`（`action`/`effect`/`watch_time`/`grade`/`equipment_group`/`equipment_after_equip`/`item_state`/`refusal`/`category_text`/`grade_text`/`main_text`/`concat`）；`PersonAgingRules.yearly(persons)`。
- **返回类型例外**：`InformationText.person_first(person)`、`ship_name(ship)` 返回 `Variant`（自定义名字时为 `String`，否则为 `TextRef`），只用作嵌套文本参数；窗口字段的 `value` 仍严格为 `TextRef`。
- 扩展物品按 `category` 分派；原版 ID 专属效果用原版稳定 key 匹配，扩展内容不得冒用原版数值 ID（R9）。

## 10. 存档 `core/persist/`

```gdscript
class_name SaveData extends RefCounted
var save_version: int
var rules_version: String
var data_version: String
var kind: StringName              # &"manual" &"auto" &"ending" &"suspend"
var resume_point: StringName      # 读档后从哪里继续：&"port" &"sea" &"ending_choice"、&"city"
var city: Dictionary              # DEC-CITY-SAVE 可选：resume_point == &"city" 时必有，
                                  # {port_id, camera_x/y, relative_x/y, fraction_x/y (0..59), direction (0..3)}
var saved_at_unix: int            # 调用方传入，core不读取Time
var content_packs: Array[Dictionary]
var state: Dictionary             # GameState.to_dict()

class_name SaveStore extends RefCounted
func _init(backend: SaveBackend, data: GameData = null, events: EventBus = null, migrations: SaveMigrations = null) -> void
func save(slot: String, data: SaveData) -> Error        # 经后端原子写入，保留上一版本备份
func load(slot: String) -> SaveLoadResult               # 先完整读入并校验，失败不影响当前游戏
func list() -> Array[SaveSlotInfo]
```

存档只能在 DEC-SAVE-POINT 允许的时点进行，此时没有进行中的流程，所以只需保存 `GameState`。

应用偏好（M3-F，CONTRACT 12）与游戏存档分开，不进 `GameState`/`SaveData`：

```gdscript
class_name AppSettings extends RefCounted
const SETTINGS_VERSION: int = 1
const DIRECTORY: String = "user://settings"
const NAME: String = "settings"                 # 逻辑名；user:// 后端落在 user://settings/settings.json
func _init(backend: SaveBackend, migrations: AppSettingsMigrations = null) -> void
static func defaults() -> Dictionary
func load_settings() -> Dictionary              # 主文件损坏读 settings.bak，再失败回落默认值
func save_settings(document: Dictionary) -> Error   # 经 backend.write_atomic 原子写入

class_name AppSettingsMigrations extends RefCounted
func register(from_version: int, migration: Callable) -> bool
func migrate(document: Dictionary, from_version: int) -> Dictionary   # 失败返回空字典
```

细节见 [K14](modules/persist.md) §M3-F。

M4-A 变化（CONTRACT 13）：

- `SaveData.SAVE_VERSION = 2`，新增 `game_time_seconds`（非负，v1 迁移为 0）；`SaveSlotInfo` 增加 `port_id`、`port_name`、`game_time_seconds`。
- 读档恢复完整随机状态（main/story/ext 三流，DEC-M4-START 批准的差异）；`GameSession` 的随机源总是持久化 ext。
- `AppSettings.SETTINGS_VERSION = 2`，新增 `text_speed`、`anim_speed`（取值先校验整数，默认 1×）；v1 自动迁移。
- 表现层接口（`game/`，不属 core 契约，列此备查）：四个视图基类 `CityViewBase`/`SeaViewBase`/`BattleViewBase`/`DuelViewBase` 均 `extends Node`，提供只读的 `enter`/`leave`/`play_step`/`pick_cell`/`focus_on` 与对应 `request_input`；剧情演出层 `StoryPresenterBase`（`extends Node`，#204 取代空的 `EventStageBase`）只接受窗口、立绘、插图、镜头与文字页版式调用，由 `StoryDirector` 按 `story.*` 事件驱动；`PlatformServices`（`storage`/`supports_quit`/`button_layout`/`device_tier`/`on_suspend`/`on_resume`；CONTRACT 19 起 `show_text_input` 为协程并新增 `supports_text_input`，`device_tier` 编码 0/1/2，见 [platforms](platforms.md) §4）；`ArtResolver.resolve(id, art_set = &"classic") -> Resource`（按清单 SHA 与安全路径校验，shared/classic 回退；#229 起有发布严格模式 `strict` 与 `strict_report()`，见 [hd2d](hd2d.md) §5）。导出必须经 `tools/export_game.py`，原始 PNG 由编辑器插件按清单打包。

M4-C 变化（CONTRACT 15）：

```gdscript
class_name SaveSlotStatus extends RefCounted    # core/persist/；存在性与可读取性分开
var slot: String
var exists: bool
var valid: bool
var reason: StringName           # 无效时的失败原因
var info: SaveSlotInfo           # 仅 valid 时有值

func SaveStore.list_status() -> Array[SaveSlotStatus]   # 按 SLOTS 顺序（slot_01..slot_10、auto、suspend），保留空槽与损坏槽
```

- `list_status` 只读，不发 `persist.load_failed` 诊断与事件；`list()` 行为不变。
- `SaveStore` 读档版本检查拆成两类：`save_version` 不是非负整数时返回 `ERR_INVALID_DATA`、原因 `save_version_invalid`（归为损坏）；大于 `SaveData.SAVE_VERSION` 时返回 `ERR_FILE_UNRECOGNIZED`、原因 `save_version`（版本过新）。内容包不符仍为 `ERR_UNAVAILABLE`/`content_packs`。`checksum` 原因为后端预留。`SAVE_VERSION` 仍为 2，游戏存档格式不变。
- `AppSettings.SETTINGS_VERSION = 3`：新增 `ui_scale_percent`（80/100/125/150，默认 100，非整数或不在枚举内回退 100 并诊断一次）；`anim_speed` 与 `text_speed` 一样允许 0（立即）。v2→v3 迁移补 `ui_scale_percent = 100`。偏好仍不进 `GameState`。
- 内容清单 `manifest` 新增可选布尔字段 `synthetic`：合成测试内容置 true。`tools/export_game.py` 默认拒绝合成内容，只有 CI 显式传 `--allow-synthetic` 才放行。
- 界面文案键（`content/text/ui/`）：新增 `save.version_slot`、`save.content_slot`、`save.new_confirm`；`save.summary` 改为 6 个参数（去掉末尾的游戏秒数）；`save.write_confirm` 增加参数 `{0}`（槽名）；新增 `battle.status`（参数 0 为风向箭头，其后风力、回合）、`battle.unit_status`（参数 0 为船名，其后耐久、船员、弹药）、`duel.status`（参数 0、1 为双方人名，其后交换数、上限、双方动作、伤害）。
- 表现层接口（`game/`，不属 core 契约，列此备查）：
  - `CityViewBase`/`SeaViewBase.set_input_waiting(waiting: bool)`、`is_input_waiting() -> bool`：输入协程等待的生命周期，独立于画面、演出和偏好暂停；挂起保护点由它加 `phase` 加 `step_input_kind` 判定。
  - `BattleViewBase`/`DuelViewBase`：`var animation_speed: float`；`configure(owner: GameSession, art: ArtResolver, speed: float = 1.0)`、`configure_presentation(labeler: Callable, theme: Theme, layer: int)`、`set_input_paused(value: bool)`、`refresh_layout()`、`hide_view()`、`on_event(event: GameEvent)`（事件排队）、`drain_events()`（协程；输入与战斗内菜单显示前播完排队演出，不触碰随机）。`BattleViewBase` 另有 `pick_on_map(spec: MapPickSpec) -> Choice`。宿主 `CombatViewHost` 实例化 `battle.tscn`/`duel.tscn`，只依赖基类类型。
  - `PlatformServices.on_suspend(callback: Callable)`、`on_resume(callback: Callable)` 改为登记回调，`notify_suspend()`/`notify_resume()` 同步调用；新增 `MobilePlatformServices`（Android/iOS 共用，`supports_quit()` 为 false，`button_layout()` 为 `&"touch"`）。
  - `GameUi.is_menu_ready()`、`is_save_list_open()`、`release_for_quit()`；`GameTextBox.is_panel_visible()`、`release_for_quit()`。退出清理与导出冒烟只经这些公开方法，不读 UI 私有成员。

M5-A 变化（CONTRACT 16）：

- 存档：`SAVE_VERSION = 2`、`RULES_VERSION = "1"` 不变，无 SaveData/Schema/迁移改动；年龄、装备、删槽都写既有字段。
- 内容：`schema_version` 仍为 1，数据结构不变。生成器新增空文件 `data/maps/.gdignore`；`tools/content/manifest.py` 的 `payload_files(directory)` 只把 `images/.gdignore` 与 `maps/.gdignore` 两个**空**标记排除在载荷外，其他未列入白名单的文件仍报错。`data_version` 由输入指纹生成，本批为 `m2-288a740d30b6b61befc63950`（2069 个文件：2066 个载荷、manifest、两个空标记）。
- 导出：`data/images/` 与 `data/maps/` 带 `.gdignore`（保留原 PNG、不经导入转换），目录内文件也因此退出普通导出扫描。导出插件 `addons/raw_classic_export` 按 manifest 显式带入路径以 `images/` 或 `maps/` 开头的全部文件（含 JSON），其余目录只带入 `.png`；每个文件仍校验清单 SHA。`tools/verify_export_art.gd` 另逐个经 `ArtResolver.resolve_file` 载入 `maps/tilesets/*.png`。#229 起同一插件按 `content/art/export_manifest.json` 原样带入现代美术并跳过其引擎导入纹理；发布导出不带原版图像，并改写包内 `data/manifest.json`。
- 界面文案键（`content/text/ui/`，简繁各 18 个，均 `review: machine`）：`item.inventory`/`name`/`category`/`equipped`/`grade`/`description`/`empty`/`concat`/`refusal`/`prefix_object`/`prefix_shield`/`category_unverified`/`grade_unverified`/`description_unverified`、`sea.information`、`information.courage`/`swordplay`/`charm`。`item.concat`/`item.refusal` 模板为 `{0:s}{1:s}`；三个 `*_unverified` 是明确标出的非原版占位文案；`information.*` 三键是已核原字节的机器转录。原版 MENU/MESSAGE/MAIN 与 ITEM 描述继续用既有 `dos-zh` 引用。
- 表现层接口（`game/`，不属 core 契约，列此备查）：
  - `SeaViewBase.request_info() -> void`：请求海上情报（基类空实现，classic 在视图活动且未暂停时转为 `info` 输入）。协调器只经基类调用，不访问具体视图的控件（R8）。
  - `GameUi.get_ui_theme() -> Theme`：只读主题；`CombatViewHost` 不再读 `ui._root`。`GameUi.choose` 对 `InfoPanelSpec` 用 `InfoWindow`、对 `ItemMenuSpec` 用 `ItemPicker`、对其他 `TableMenuSpec` 用 `ListPanel`；`is_menu_ready()` 在表格面板打开时也为 true。
  - 共享列表组件 `ListPanel`：`signal answered(choice: Choice)`；`build(spec: TableMenuSpec, labeler: Callable)`、`fit_area(available: Vector2)`、`refresh_ui_scale()`、`page_count() -> int`、`turn_page(delta: int)`、`handle_event(event: InputEvent) -> bool`。`InfoWindow.build_info(spec: InfoPanelSpec, labeler: Callable)`；`ItemPicker.build` 与 `ListPanel.build` 同签名。列宽为等分，未复刻原版列宽。
  - `ClassicSeaOverlay`：`signal info_requested`（本地 UI 信号，不是 `GameEvent`）、`set_info_available(available: bool)`、`set_preferences_rect(value: Rect2)`、`refresh_ui_scale()`。协调器传入“显示偏好”按钮矩形，情报按钮据此避让。
  - `ClassicBattleFrame.capture(source: CombatService, message: GameEvent, terrain: PackedByteArray = [])`：新增可选第三参，传入开战时缓存的地形类别；为空时沿用 `capture_terrain(source)`。帧不再复制战场地图图块。
  - `ArtResolver`：公开 `resolve`/`resolve_file` 签名不变。classic 资源读取字节、计算实际 SHA-256 与清单比对，再 `load_png_from_buffer`（不再用 `Image.load`，导出后可用）；同一实例内按“路径 + SHA”缓存已校验的纹理，不重复计算。内容包在 resolver 生命周期内视为不可变，换包必须新建 resolver；新实例仍拒绝 SHA 不符，不用本地文件补救导出缺包。非 classic 美术集不做清单 SHA 校验。
  - 侧栏键位（`TravelInput.event_action`）：`/` 与小键盘 `/` 改为 `&"info"`（MENU26），手柄 BACK 也为 `&"info"`；`Tab`、`=` 仍为 `&"menu"`；#326 起 `*`/小键盘 `*`/F2 为 `&"organization"`（海上 MENU27），`+`/小键盘 `+`/Shift+=（及 `-`、F3 等侧栏2别名）为 `&"command"`（海上 MENU28），按中文 26208 海上侧栏第 10、11 行键码 2Ah/2Bh。城市中侧栏四个动作（`info`/`organization`/`command`/`menu`）在 #326 起提交 `CityCommand.action = &"side_menu"`，值 0..3（中文 20B3D 城市选择器第 8..11 行），经典与 HD-2D 城市视图接受；港内情报仍按 #291 关闭。键位依据 #148 批准 6226925915，不算产品差异。
  - 统一输入动作表（#206）：`GameInputActions` 是唯一键位来源，`register()` 幂等、`ensure()` 供静态查询前调用。新增动作 `app_dir_0..7`（北起顺时针 8 向，数字键与小键盘 8 9 6 3 2 1 4 7，正方向含方向键与十字键）、`app_destination`（5/小键盘 5、手柄 X）、`app_stop`（S、手柄 Y）、`app_info`（/、小键盘 /、F1、手柄 BACK）、`app_preferences`（F12、手柄 L3，本批只定义）、`app_fullscreen`（F11）、`app_sidebar_0..3`（`/ * + =` 与 F1..F4，中文版 `-` 等同 `+`；只定义，不绑定菜单）。F5..F10 不绑定。`TravelInput.event_action`/`direction_for` 改读 InputMap；`ClassicCombatOverlay` 取消改用 `app_cancel`。
  - `PlatformNotificationHook`：Android 返回键（`NOTIFICATION_WM_GO_BACK_REQUEST`）与可退出平台的关闭请求一样，先 `notify_suspend()` 再调用退出回调。
- 验收追溯：`tests/acceptance/<族>.json` 格式与 `tools/ci/acc_trace.py` 规则见 [K16](modules/testing.md) §11。


## M1-A 实施补充（批次 #28 预授权）

- 完整字段以 [data-fields.md](data-fields.md) 为准，以上模型列举并非全集。人物运行时使用 Person.FleetLink 与 Person.Post 强类型枚举；JSON 使用受 Schema 约束的小写字符串，from_dict 显式转换并拒绝未知值。`fleet_link` 为 none/fleet/reserved_fe；非 fleet 的 uid 必须为 -1。
- `ContentSpecs` 位于 `core/data/content_specs.gd`，由生成器产出纯 Schema；K03 不引用 K02 的模型或引用校验器。`GameData` 只校验内容包结构与静态表，`GameState.from_dict` 校验模型，`new_game` 再绑定内容并核验静态引用。定义类仅含静态字段，动态字段只存在于 initial_state。
- `GameState.duplicate_state() -> GameState` 深复制；`alloc_uid() -> int` 分配身份；`person(id)`、`port(id)`、`fleet(uid)`、`ship(uid)` 找不到返回 null；`player_fleet() -> Fleet` 由主角的 FLEET 链接查找。静态表自身关系由 GameData 包级校验；模型到静态表的引用在 new_game 绑定内容后检查，单独 from_dict 尚未绑定静态内容。
- `FlowContext._init(state: GameState, data: GameData, interaction: Interaction, events: EventBus, services: Services)` 保证 rng 与 state.rng 相同并新建 UiPort；读档必须重建上下文，不能只替换 state。
- 尚未接入的 Services 字段暂为 RefCounted/null；经济字段已是 EconomyService。后续模块接入时替换具体类型，不建立可误调用的假服务。
- `FlowResult.make(kind: Kind = Kind.OK, value: int = 0)`；`Choice.answer(value: int = 0, waits: int = 0)`、`Choice.cancel(waits: int = 0)`；`MenuOption.make(value, label: TextRef, enabled: bool = true)`；`MenuSpec.make(id: StringName, options: Array[MenuOption] = [])` 提供创建入口。
- 各 Command 暂含 action:StringName、value:int、wait_units:int、cancelled:bool；各 InputSpec 暂含 id:StringName、options:Array[MenuOption]。动作语义由后续模块补充，本批不解释未实现动作。
- 等待表（依据见 [input-wait-rng](../research/input-wait-rng.md)）：`choose`、`confirm`、`input_name` 和海上选格（`voyage.destination`、`voyage.landing`，内部记为 `map_select`）按记录等待单位，每单位消费一次 R100（MOD-13:EFFECTIVE:R03）。原版这些输入都走取键例程 1fea:336c“先 R100、再取键”的轮询。`confirm` 仅返回 value=1（是）或 0（否），Esc 归否，cancelled 恒为 false。海战命令/移动/转向（`battle_input`）、单挑攻防（`duel_input`）和全部地图选格（海战选格同样记为 `map_select`）也走菜单或列表轮询，按同样规则消费。数字输入、`show_text`、海上输入、剧情 C7 继续和城市输入已核为不取随机，静默不消费（城市只在空闲帧的人物更新里取随机）。只读面板按 id 分类，见上文 `choose` 的等待种类。18.2Hz 与外层轮询单位的真实换算仍待核：原版轮询没有定时，按机器速度空转。不能把引擎帧数当作 wait_units。
- `wait_units` 的含义与下限：对菜单、是/否、姓名、地图选格这四类，`wait_units` 表示原版取键轮询转了几轮。原版取键例程 1fea:336c 全程序只有六处调用，都在“先 R100、再取键，取不到就跳回”的轮询里（1fea:3572、3EE0、5A24、5ED6 及其子例程 5553、5754）；键已在缓冲里也要转一轮。所以这四类的**合法值至少为 1**。海战命令/移动/转向与单挑攻防同样进菜单轮询（1fea:4684、4571→442D），也适用这一下限。正式界面 `GameInteraction._stamp_polled`（海战与单挑经 `_polled_units`）把按 18.2Hz 换算出的单位最低记 1；关程序时撤掉的等待不算作答，不保底（`timing_abandoned`）。测试和场景录像里写的 0 只是简写，表示“不额外等待”；`UiPort` 照单消费，不再补 1（主导 10-29 定方案 B）。按 DEC-RNG-INPUT，录像回放与真实游玩的随机序列本来就不承诺逐次对应。
- `ScriptedInteraction(answers: Array[Dictionary], failure: Callable)` 的 failure 在 GUT 中传 `fail_test`，顺序不符或应答耗尽立即使测试失败。expect 使用菜单id或方法名:TextRef.id；所有应答可带 wait_units。`remaining()` 用于检查未消费输入。
- 流程层只构造 UI 文本键。原文映射及姓名编码由 K04 接入，未输出成品中文台词。


## 契约 22：R5 城市侧栏与学者设施接缝（#291、#293、PR #297）

```gdscript
func CityService.set_side_menu(index: int, handler: Callable, guard: Callable = Callable()) -> void

class_name CitySideMenuFlow extends RefCounted
static func bind(session: GameSession) -> void
static func run(ctx: FlowContext, index: int) -> FlowResult

class_name NotableFacilityFlow extends RefCounted
static func run(ctx: FlowContext, port_id: int) -> FlowResult
```

- `CityService.set_side_menu` 保持两参数调用兼容，可选尾参 `guard` 为无参数同步只读 `Callable -> bool`。服务把处理器与守卫分别注入城市循环；守卫拒绝或已失效时，在调用处理器前跳过该输入，不触发保留方向移动。重绑省略或传无效守卫时清除旧守卫；空处理器卸载时同时移除守卫。守卫仅为当前服务装配状态，不入存档，领域城市循环不依赖具体应用编排类。
- `CitySideMenuFlow.bind` 在生产组合根及港口父流程装配四个侧栏处理器；每次采用新上下文、重建服务后重新绑定，不捕获旧会话。索引 0..3 对应中文版 MENU26、MENU27、MENU28、选项；其他索引返回 `CANCELLED`。
- MENU26（情报）按 10-21 产品决定港内开放（取代 #291 的关闭政策）：`run(ctx, 0)` 进 `InfoMenuFlow.run`，不再注入关闭守卫。港内第 7 项海图禁用；第 9 项海港地图（原版 231AF）规格未立，选中先显示 `ui:information.harbor_map_unavailable`。MENU27/28 按原版掩码启用（#317，见契约 25），港内手动存读禁用。
- 正常子菜单返回 `OK`/`CANCELLED` 后沿用既有侧栏返回合同；非正常结果（含 `RETURN_TO_TITLE`、`GAME_OVER`、`LOAD_REQUESTED`）原样向父层传播。比例设置与其他组织菜单分支遵循相同规则；上下文状态身份被替换时返回 `LOAD_REQUESTED`。
- `NotableFacilityFlow.run` 选择首个同港居民：类别 0 复用收藏家流程，类别 1 复用制图流程。找不到居民显示原消息 933；其他类别只诊断，不猜教学实现。已有居民时建立 `scholar` 设施会话，返回前关闭；状态身份变化返回 `LOAD_REQUESTED`，否则传播子流程结果。

| 诊断代码 | 级别 | 上下文字段 | 条件与处理 |
|---|---|---|---|
| ~~`city.information_closed`~~ | — | — | 已删除：港内情报按 10-21 产品决定开放 |
| ~~`city.menu27_unwired`~~ | — | — | #317 已删除，第 4、5 项接入 |
| ~~`city.menu28_unwired`~~ | — | — | #317 已删除，第 3–5 项接入；前三项仍按港内掩码禁用 |
| `app.notable_category_unwired` | warn | `resident_id: int`、`category: int` | 居民类别尚未接教学流程，保留状态并正常退出设施 |

本节按主导第二轮评审 6254975717 的明确授权登记为契约 22；存档、规则与内容格式版本不变。

## 契约 23：R6 输入偏好与共用整行表现（#303、#298、#299、#302）

本节由正式工作包#303明确授权。规则、游戏存档、内容格式与AppSettings版本均不递增；#300五篇研究的建议接缝尚未实施，不视为已存在的服务接口。

```gdscript
static func AppSettings.normalize_keymaps(value: Variant) -> Dictionary
static func GameInputBindings.actions() -> Array[StringName]
static func GameInputBindings.apply(value: Variant) -> Dictionary
static func GameInputBindings.rebind(value: Variant, action: StringName,
    device_kind: String, event: InputEvent) -> Dictionary
static func GameInputBindings.reset() -> Dictionary
static func GameInputBindings.binding_text(action: StringName, device_kind: String,
    text: TextService = null) -> String
static func GameInputActions.pressed(event: InputEvent, action: StringName,
    allow_echo: bool = false) -> bool
static func GameInputActions.matches(event: InputEvent, action: StringName) -> bool
```

- AppSettings v5既有`keymaps`保留槽现存稀疏覆盖。`null`及空字典表示默认；每个动作可有`keyboard`、`gamepad`。键盘描述为`{kind:"key", code:int, physical:bool, shift:bool, ctrl:bool, alt:bool, meta:bool}`，手柄为`{kind:"button", button:int}`；JSON读回的整数规范化为int。结构损坏整组默认并诊断，应用动作名/冲突等语义由game层验证，core不引用InputMap或game。
- `apply`返回实际应用的规范化覆盖；启动和保存偏好时写回内存偏好，仍经同一SaveBackend写偏好文件，不进游戏存档槽。重建AppSettings并应用读回值可恢复映射；不把这项测试称为硬件或导出程序重启验收。
- 动作取唯一`GameInputActions`表。正方向菜单/航行动作及info/sidebar0为既有别名，只同步默认共有键；原8/小键盘等独有快捷键保留并参与冲突检查。其他动作每设备一条覆盖，鼠标/滚轮、固定左摇杆不改；F11/fullscreen为系统保留。跨动作冲突比较主键及全部修饰位，消费点亦用exact_match，默认Shift+=和=不互相冲突。纯修饰键、未知动作、非采集设备与非法偏好不得使确认键不可达。
- `rebind`返回`{ok:bool,keymaps:Dictionary,error:String,conflict:StringName}`，错误为`reserved`/`unsupported`/`conflict`；成功后由调用者`apply`并保存。按键设置触屏可打开、取消采集、复原默认和返回；触摸本身不改绑。采集任何设备时Esc/手柄B固定取消且不写偏好。界面键名经简繁文案键，不显示引擎调试键名。
- 键盘采集与偏好恢复共用键身份校验；未知键码、保留孔洞、raw修饰位及非法Unicode不得覆盖默认确认。已定义的国际键、功能/媒体/小键盘键保留，不把按键身份与另一个unicode文本输入字段混用。
- 菜单和现代面板在原生GUI前消费app动作及其释放，旧ui_accept/方向键不得绕过覆盖；帮助显示当前映射。所有改动只影响表现输入，不改业务选择值、时间、随机或游戏状态。

| 诊断 | 级别 | 条件及处理 |
|---|---|---|
| `settings.keymaps_invalid` | warn | 偏好结构损坏，整组回默认 |
| `input.keymaps_invalid` | warn | 动作未知、别名不一致、保留键或冲突等语义无效，InputMap与返回值整组默认 |

```gdscript
class_name FrameScrollController extends Node2D
static func row_pitch(design_height: float, scale_factor: float) -> int
func bind(scroll: ScrollContainer, rows: VBoxContainer, frame: Control,
    art: ArtResolver, gate: Callable) -> void
func layout(scale_factor: float, uniform_pitch: float = 0.0) -> void
func refresh(value: float = 0.0) -> void
func reveal(row: Control) -> void
func turn_page(direction: int) -> void
func handle_event(event: InputEvent) -> bool
func reset_pointer() -> void
```

- `row_pitch=max(1,roundi(height*scale))`同时用于固定行实际高度、滚动步长和容量；80%不再出现55px行高与54px步长混用。可变行取容器实际行起止，不假设68px。完整行须`encloses`且alpha>0；部分行保留几何但透明并禁触点，原生滑轨隐藏。
- 80/90%均经真实AppSettings偏好和UiScale路径；90新增为可选比例，不更改偏好格式版本。1280设施批准区域408设计像素，边距62、行68；无固定返回可显示五行，有返回则显示四行及返回，不能用测试手设高度冒充生产容量。
- 用户决定6257374057：八族整行按钮的普通、悬停、按压及禁用皮肤为空，保留焦点A金框/深底/左箭头；鼠标悬停迁移唯一焦点，禁用灰字且不夺焦点。所有透明热区至少44pt；多列表格保列对齐，固定对话框等非整行按钮不由此统一改变。
- 第二轮评审6258643991：整行按钮文字统一左对齐；纯视觉投影不受滚动交互门限制。复合存档、交易表、情报菜单的根级返回、入口及选项仍投影纯文字/焦点A/灰禁用，只处理当前拥有者直接按钮，不递归接管内部列表的裁切、命中或焦点。表格列Label保原对齐语义。
- 复合菜单的返回固定在外层正文滚动区外；按真实标题、提示、主题边距和返回高度预算内部列表。`SaveSlotList.fit_area(available: Vector2)`与表格采用相同宿主预算入口；独立存档页仍用视口回退。重布局清除先建菜单阶段遗留的设施单行滚动高度，正文、返回与内部边框必须通过祖先裁切包围核验；不改选择值、保存协议或正文三行语义。
- 只有纯内层内容移除外层重复箭头边栏；情报根级选项、回想/偏好入口仍保外层边栏，并逐按钮聚焦检查真实箭头落在全部裁切祖先内。切回普通菜单恢复主题默认边栏。
- `FrameScrollController.reveal_later(row: Control)`延迟时只入队实例ID，执行时重新检查有效性和当前行拥有者；表格、存档、改键统一使用，重建或释放旧行不把悬空对象交给typed延迟参数转换。同步`reveal`语义不变。
- 改键页明示Esc/手柄B固定取消、不能改绑；手机用精简说明及并排页尾保正文容量，字号12pt与热区44pt底线不变。重新打开先清旧采集会话，不写偏好、不发changed；尺寸变化不重建采集会话。
- 组件作为Node2D附在frame，避免参与容器布局；宿主注入门控Callable、可选固定`footer`和`extra_buttons`。框外额外按钮可指定`extra_buttons_frame:Control`作为命中边界，默认仍用frame。改键frame是包住ScrollContainer的PanelContainer，整页标题与设备/返回按钮不影响铆扣位置。框扣页翻、指针捕获/释放/取消/横拖/多指、焦点滚入共用一个实现。滑条/编辑框保留原生拖动。按钮原值和业务回答由宿主拥有，组件只在同一完整可见按钮正常松手时发出pressed。
- 表格/存档注入可选`page_handler=turn_page`、`wheel_pages=true`以保原整页滚轮/框扣语义，其他族默认逐行。显式翻页事务内暂停滚动信号回写；短表按原逻辑环绕，长表夹取。非菜单姓名Grid/文本保持原生follow_focus，不交给整行机关。
- 页脚、模态开关和同步重建不得留下旧拖动；pressed可能重建宿主，事件处理先保存Viewport。表格及存档保留page/rows_per_page/turn_page业务兼容窗口，但实际行常驻共用ScrollContainer；屏外焦点确认先滚入并在两帧后重新核验，再回答一次，换页/失活/销毁则丢弃旧确认。
- 移出场景树后排队的几何回调先检查门控；初始屏外Button恢复显隐前的mouse_filter，保留原生hover/tooltip。机关热区可向安全区内平移，图片中心通常固定在原框体，仅原位置将裁切图片时按实际图半宽/半高限入安全区；热区与实际两贴图矩形分别核验。表头及详情另留真实间隔并计入列表容量，不让图或44pt热区覆盖正文。
- `FacilityView.open_facility`新增可选末参`money_separator:String=","`；coordinator从`TextRef.ui("facility.status.money_separator")`注入。称呼用数据`ui:facility.speaker.variants`按设施键选择TextRef；精确项优先，未知用显式other引用，缺other才沿既有`text.variant_missing`诊断并空。不从画像猜实名，不在coordinator写palace二选一。
- `SaveSlotInfo.from_loaded(name,loaded,data:GameData=null)`追加兼容尾参，`rank_label:TextRef`由已读HeroFame及`InformationText.rank_name`派生；与信息窗口共用原表，特殊人物通过稳定key判别，未改存档内容。手机有效槽使用`save.summary_rows`保留原六参数并追加爵位，三语义行不自动折开日期时间；字号仍至少12pt，按钮仍至少44pt。
- 机关继续使用#283方案1稳定ID；未交付的正式图继续标placeholder。12pt文字/44pt热区物理下限保留。RichText帮助正文、物品详情段落、姓名选字网格各保留其文本/二维滚动语义，不能当作整行命令列表。

## 契约 24：R7 已核规则接入（#315）

正式工作包授权本节新增接缝及诊断。`SaveData.SAVE_VERSION=3`，规则版本1、偏好v5及内容schema不变；不登记游戏存档跨内容版本兼容关系。PR325完整评审6266790592明确授权将#311合法经验及既有派生Story种子导致的11处摘要一次写回正式场景JSON，默认runner直接严格验证；移除外部基线投影工具及profile，不忽略任何状态字段或放宽diagnostic/reward门。逐检查点完整深差见`docs/validation/codex-r7-review1-baseline.json`及首交全态审计。

- `VoyageControl.current_landing_site_id:int=-1` 是可选现代持久字段，范围-1..2147483647；默认值省略序列化，非-1必须引用已存在的DiscoveryState，包含已安装扩展地点。生成器为可选外键显式登记default，缺字段只采用声明默认，必填外键不跳过校验。K07登陆流程提交、服务重建读回，不按坐标反推地点。v2→v3缺字段补-1，已有登陆kind时诊断 `voyage.saved_landing_site_legacy`；畸形state/voyage对象拒绝。水域仍不恢复，`voyage.saved_landing_water_pending` 保留旧早退，spring重入重抽，不保存临时值。
- 入港接受后，主角优先再按原名册槽序调用既有 `FleetService.add_experience`；主角/船长/大副按70日上限双倍平方，其余按100日平方。增长、属性上限、每次升级4+3个R3及main/ext随机域复用既有服务。中古库存仍委托原服务LRU；未闭合入港钩子、库存适配分别诊断，不能把这两项称作业务完整实现。
- `StoryService.run_pub_treat_hint(ctx,port_id)->FlowResult` 只读公共提示，`data.handled` 明确抑制后续邀请/传闻。任务12种中文提示和旧指针仍保留诊断；不得调用会提交任务的action代替提示。`PubGossipFlow.run(ctx,port_id,person_id)` 是酒馆/旅馆唯一普通传闻，保留R8→R4和首个合格人物；饮品名来自实际饮品表。
- 提示/邀请服务的非OK/CANCELLED终态原样透传；身份失效优先LOAD。TaskUi消息、TaskNativeFlow确认/提交、RoyalInvitationFlow每个append及最终continue均绑定原Calendar及CalendarService实例，不能只等外层退出后才发现已写flag/地图/现金/任务值。PubMeetFlow.person_menu返回FlowResult，根人物列表透传子流程终态；Hire确认后重验所有权再提交，合法确认前R20/R3不回滚。
- 请客公共提示只检查public_phase低BYTE（D5E）非零；女侍任务话题检查同WORD的D5E/D5F两BYTE均非零，不用V6替代高BYTE。只读门不改高位或任务值；R6原指令证据复用，不新增原件逆向。
- `FleetService.run_pub_investigation(ctx,npc_id)->FlowResult` 调用只读舰队报告流程。`EconomyService.investigation_npc(npc_id)->PubNpc` 查询与 `commit_pub_investigation(npc_id,target,category,days)->bool` 为K08提交接口；target/category同时-1对应原FF，days范围0..255。普通请求0..6国、0..2类，类别组槽1..4/5..6/7..9；取消不抽业务随机，成功仅一次R3。完成报告逐原槽，不改舰队目标、世界图或时间；每次await验证状态、服务与日历所有权，替换立即LOAD且不清旧请求。
- `InformationAdviceProjection.goods/best_port/speakers/discoveries/chart_selection_allowed` 均只读；货物按首次槽序WORD汇总，报价仅visited且signed WORD严格更高更新，同价保先；主角会计优先，否则名册所有post4会计逐项显示。发现物按flags和ID升序，原100与扩展集合分别识别；海图2×2为任一格OR门，不增加测绘计数。7的完整交互、8/9和港内入口继续诊断/关闭。
- `InfoPanelSpec.discovery_id/discovery_content` 默认-1，仅表现元数据。离线 `colony_names` 行追加可选 `description_text_id`；`StoryTextContext.colony_names/colony_descriptions` 为地点ID到文本ID映射，运行期不计算177字节偏移，`DiscoveryPresentation.project(id,names,descriptions)` 返回title/fields。名称和说明按site.id，不用宝图content作索引。InfoWindow显示真实说明与图片未提供提示；KAO色表未绑定，不生成猜测图或声称完整原卡复刻。
- `FacilityView.open_facility` 末尾追加兼容 `heading_caption:String=""`；coordinator注入当前语言格式化标题，旧调用经既有标题键回退。`SaveSlotList` 的时长/保存时间改走 `save.duration/save.timestamp`，不改三语义行、时区、游戏日期或状态；小时以字符串传入保留超WORD值。

| 新增/接管诊断 | 范围与处理 |
|---|---|
| `voyage.saved_landing_site_legacy`、`voyage.saved_landing_water_pending` | 旧档缺地点/水域未核；不猜字段 |
| `voyage.arrival_person_missing` | 缺人物跳过（原 `voyage.arrival_hook_pending` 已核为 20FF1 重算已探明航路节点，RC-143/144 起实现并删除；原 `voyage.arrival_stock_adaptation_pending` 已按 DOS-EN 21070..211BB 改为普通港进港即刷新中古船 LRU，RC-326 起删除） |
| `pub.treat_target_missing`、`pub.treat_fleet_domain_missing`、`pub.gossip_port_domain_missing` | 不猜坐标/人物/原版域，不揭图或改任务 |
| `pub.waitress_job_port_missing`、`pub.waitress_job_goods_missing` | 女侍“工作的情报”目标港或商品缺数据，跳过该句（STORY-27） |
| `fleet.investigation_request_invalid`、`fleet.investigation_fleet_missing`、`fleet.investigation_person_missing`、`fleet.investigation_goods_missing`、`fleet.investigation_port_missing` | 请求或引用不完整，不杜撰报告；未完整报告不清请求 |
| `world.discovery_text_unbound`（id/field） | 名称或说明缺映射，明确提示并保地点身份 |
| `world.discovery_picture_unbound`（id/reason） | KAO缺已核色表，界面明确图片未提供 |

固定返回与设施滚动正文另留双方44pt透明热区的扩展量之和，并计入实际行预算；保68设计行距/48选择框，手机必要时少一可见行。真实触屏事件注入核最后动作下沿与返回中心各只回答一次；该离屏配置不是移动硬件或OS DPI验收。

上述为warn，不吞掉引擎错误。`fleet.info_window_unwired` 的诊断域缩为7..9，7已有数据门不等于完整交互；原其他未实现诊断不删。新局部R7测试ID只映射到既有验收族，不改冻结研究目录的blocked状态，也不把结构覆盖算语义完成率。

### R7复审补记（6266790592）

C09普通Gossip、C10普通女侍与调查、DISPATCH-C12普通getter已接并由生产路径测试覆盖。剩余独立缺口：特殊旧女侍指针生命周期、AskInfo十二任务完整提示仍仅诊断，不由上述covered覆盖。只读情报卡不发`world.discovery_card`，该事件仍只属登陆发现；宝图content不作为图片索引。新增缺物品/发现定义、扩展港、非法commerce/objective诊断用于拒绝未知，不编造业务。

普通港库存miss仍只诊断、不抽3+2次原库存随机；延后至造船厂取用造成已知顺序偏差。补给港奖励不触库存；已有缓存hit仅LRU且不报miss。`current_landing_site_id`读档只完成字段及VoyageEnd地点恢复，`landing_water=-1`仍阻止玩法重入，不能视为已恢复同地点玩法。

## 契约 25：线 2 规则补缺（#326）

### #318 敌对入港与王宫拒入

研究见 [hostile-entry-palace](../research/hostile-entry-palace.md)。

```gdscript
# K10 WorldService
func get_hero_relation(nation: int) -> int                  # 主角对该国友好度；越界-1并诊断 world.battle_commit_rejected
func commit_hero_relation(nation: int, value: int) -> bool  # 有界0..200，复用 BattleWorldCommit.set_friendliness
# K13 HostileEntryFlow（静态，core/app/hostile_entry_flow.gd）
static func warn(ctx: FlowContext, nation: int) -> void         # 838 警告，调用方照常进入设施
static func port_event(ctx: FlowContext, nation: int) -> void   # 207C1；R150；被捕没收3/4现金、友好度+20
static func palace_event(ctx: FlowContext, nation: int) -> void # 2FAE8；R150；被捕没收4/5现金与存款、友好度=100
```

- 行为更正：普通设施关系不足且未触发事件时，原版显示838后**照常进入设施**；旧实现显示346并拒入，已改正。随机顺序 R3→R100 不变，事件内追加一次 R150（标签 `app.city.hostile_escape` / `app.palace.hostile_escape`）。
- 王宫敌对无论被捕或逃脱都不进王宫菜单，也不再检查爵位/本国旗标。
- 现金经 `EconomyService.add_money`，存款经 `apply_world_bank`，友好度经 `commit_hero_relation`；全部在最后一条消息等待返回、且 owner 未变后才提交。
- 删除诊断：`app.hostile_entry_unwired`、`app.palace_hostility_unwired`。新增诊断 `app.hostile_entry_hero_missing`、`app.palace_hostility_hero_missing`（缺主角人物时跳过事件，不改状态）。
- 未覆盖：头像、国王像、淡入淡出与延时只在原版表现层，核心不发事件。

### #319 建筑 7 教学

研究见 [scholar-teaching](../research/scholar-teaching.md)。

```gdscript
# K10 SkillTeachingFlow（静态，core/flows/world/skill_teaching_flow.gd）
static func is_resident_category(category: int) -> bool   # 2 测量、3 炮术
static func cartography(dialog: WorldDialog) -> void      # 菜单25第1项 32B3A
static func resident(dialog: WorldDialog, category: int) -> void   # 32FB6 / 330F5
# K10 TeachingRules（纯函数）
static func price(charm: int) -> int                      # min(u16((5000/(charm/5+1)+200)*100), 60000)
static func first_shortfall(hero: Person, abilities: Array[StringName], minimums: Array[int]) -> int
static func with_skill(skills: Array[String], skill: String) -> Array[String]
```

- 无随机。现金经 `EconomyService.add_money(-学费, &"world.teaching")`，技能经 `FleetService.commit_world_person`。
- 删除诊断：`world.cartography_learning_unwired`；`app.notable_category_unwired` 只剩类别 >3（原 far 表外）。新增诊断 `world.teaching_hero_missing`（缺主角或 FleetService 时不进入教学）。

### #320 测量仪器与地图道具

研究见 [measure-and-map-items](../research/measure-and-map-items.md)。

```gdscript
# K10 ItemUseRules（纯函数）
static func measure_reading(position: Vector2i, rating: int, error: int) -> Dictionary   # latitude/longitude/latitude_message/longitude_message
static func map_fragment_origin(position: Vector2i) -> Vector2i                           # 2×2世界图块左上，列按90回绕
```

- 测量（类别7，2EAA5）：在港只显示756；主角会测量或从名册（槽序）选到会测量的人则误差0；取消或名册为空时主角自测，抽一次 R100（标签 `world.item.measure_error`），误差 draw+1。读数页为纬度/经度两段 `ui:item.concat`。选人菜单 id `item.measure.person`，选项值为人物ID。
- 地图（类别12，22F76）：发出只读事件 `world.map_fragment {item_id, site_id, column, row}` 后 `ui.wait_continue()`；不改测绘、不抽随机。表现层据此绘制 2×2 图块（每块24×24格，不检查测绘位图）。
- 删除诊断：`item.measure_unwired`、`item.map_unwired`。新增诊断：`item.measure_context_missing`（缺主角/舰队或精度≤0）、`item.map_site_missing`（宝图地点不存在）。

### #321 航海日志

研究见 [voyage-log](../research/voyage-log.md)。

```gdscript
# K02 模型（tools/schema/model_contract.py 生成 core/model/voyage_log_entry.gd）
class VoyageLogEntry: date_code, kind, subject, detail, price_low, quantity   # 均为 u16，对应原条目 +0..+10
var GameState.voyage_log: Array[VoyageLogEntry]                              # 0..48 条，按写入先后
# K10 WorldService
func append_voyage_log(kind: int, subject: int, detail: int = 0, price_low: int = 0, quantity: int = 0) -> void
func initialize_new_game_voyage_log() -> void
# K10 VoyageLogRules（纯函数）
static func date_code(calendar: Calendar) -> int; static func date_parts(code: int) -> Vector3i
static func append(log: Array[VoyageLogEntry], entry: VoyageLogEntry) -> void   # 满48丢最旧
static func last_page(count: int) -> int; static func fleet_class(slot: int) -> int
# K09 VoyageLogFlow（MENU26第8项）
static func available(state: GameState) -> bool; static func run(ctx: FlowContext, title: TextRef) -> FlowResult
```

- **存档**：`SAVE_VERSION` 3→4。`SaveMigrations._version_four` 在旧档 `state` 缺 `voyage_log` 时补 `[]`（原版新游戏初值 768 字节全 FF），已有字段不覆盖，重复套用结果相同。`GameState.to_dict` 在日志为空时省略该键，保持旧快照形状。
- **数据**：初态 schema 新增可选 `voyage_log`（数组，最多 48 项，`VoyageLogEntry` 六个 u16 字段）；导入器写 `[]`，因此 `data_version` 改变。
- **写入点**：入港（`VoyageService.port_call` 接受后，kind0）、出航（`HarborSailFlow` 确认后，kind1）、瞭望发现港口（`LookoutFlow`，kind9，先于置已知位）、购买（`BuyFlow` 成交，kind12）、海战终局（`OutcomeFlow.terminal`，kind2，结果 8 与 5/7 不写）。
- **行为更正**：海战结果 9 改为先返港、再写日志、再显示 566（原码 15A47..15A97）。
- **事件**：新增 `world.voyage_logged`（载荷为条目字典）。
- **显示**：每页一个 `InfoPanelSpec`（id `fleet.information.log`），字段 `label` 为日期文本、`value` 为正文（未知 kind 为空串）；有前页/后页时选项值分别为 -1/1，单页只有默认取消项。空日志时 MENU26 第 8 项禁用。
- 删除诊断：`combat.persistent_log_unwired`、`app.new_game.auxiliary_log_unwired`；`fleet.info_window_unwired` 不再对第 8 项发出。新增诊断：`combat.voyage_log_world_missing`、`combat.voyage_log_admiral_missing`、`fleet.voyage_log_battle_out_of_table`、`fleet.voyage_log_goods_missing`、`fleet.voyage_log_port_missing`。

### RC-121 航海图（MENU26 第 7 项）

研究见 [sea-chart-window](../research/sea-chart-window.md)。

```gdscript
# core/rules/world/sea_chart_rules.gd
static func start_cell(position: Vector2i) -> Vector2i       # 旗舰所在测绘格，行夹到 0..43
static func cell_value(cell: Vector2i) -> int; static func cell_of(value: int) -> Vector2i
static func viewable(world: WorldState, cell: Vector2i) -> bool        # 2×2 任一格已测绘，列不回绕
static func quadrants(world: WorldState, cell: Vector2i) -> Array[bool] # 细图四象限，列按 90 回绕
# core/flows/fleet/sea_chart_flow.gd
static func run(ctx: FlowContext, title: TextRef) -> FlowResult
```

- **显示**：每屏一个 `SeaChartSpec`（`InfoPanelSpec` 子类）。全图 id `fleet.information.chart`，回答 `cell_value(所选单元)`，取消退出；细图 id `fleet.information.chart_detail`，任意回答回到全图。规格带光标单元、旗舰世界坐标、测绘位图副本、细图四象限、已知港口世界坐标与 `WorldMapDef`。
- **等待**：全图按网格选择器 1B014 计（`PANEL_POLLED`，每单位一次 R100）；细图 183F9 只等键（`PANEL_CONTINUE`，不取随机）。
- **流程**：2×2 四格都没测绘时不提示，回到选择器，光标退回上一次看过的单元；看完细图光标停在该单元。只读：不写测绘、计数与舰队，不推进时间。
- **已定位缺陷**：原版旗舰在第 44 行（Y ≥ 1056）时 2×2 判定越界读，这里把起始行夹到 43。
- **现代补充**（主导 2026-10-30）：全图与细图标出已知港口点（`PortLocation.known`），细图也画旗舰。照原版不写任何字，不显示港名（用户 2026-10-30）。
- **诊断**：`fleet.info_window_unwired` 不再对第 7 项发出，只剩第 9 项（海港地图）。
- `WorldMapDef.bytes()`：整张地形码只读访问，供表现层上传成贴图。

### #317 港内 MENU27/28

研究见 [menu27-28-city](../research/menu27-28-city.md)。

```gdscript
# K09 流程（均返回 FlowResult；读档使旧 owner 失效时返回 LOAD_REQUESTED）
ScrapShipFlow.run(ctx)                 # MENU27-4，菜单 id city.sidebar.scrap.ship，选项值 ship_uid
ShipCargoAllocateFlow.run_city(ctx)    # MENU27-5，空暂存区进入；复用 shipyard.cargo.* 菜单
FormationFlow.run(ctx)                 # MENU28-3，菜单 id city.sidebar.formation.ship，选项值为当前槽号，标题为消息218（参数为舰号）
RationFlow.run(ctx)                    # MENU28-4，InfoPanelSpec id city.sidebar.rations，选项 RationFlow.Key 0..3
WageSetFlow.run(ctx)                   # MENU28-5，菜单 id city.sidebar.wage.person，选项值为人物ID
# K10 规则
static func FormationRules.remaining(original: Array[int], picked: Array[int]) -> Array[int]
static func FormationRules.swap_plan(original: Array[int], picked: Array[int]) -> Array[Vector2i]
static func WageRules.speaker(state: GameState) -> int
static func WageRules.raised_loyalty(loyalty: int, old_wage: int, new_wage: int) -> int
# K09 FleetService 写入口
func rewrite_cargo(uid: int, aboard: ShipCargoPool) -> bool      # 事件 economy.cargo_changed
func apply_formation(order: Array[int]) -> bool                  # 事件 fleet.slots_changed
func set_rations(water: int, food: int) -> bool                  # 事件 fleet.rations_changed {water, food}
func set_wage(person_id: int, slot: int, wage_tens: int, loyalty: int) -> bool   # 事件 fleet.wage_changed {person_id, slot}
```

- 掩码：MENU27 第 4、5 项随活动船启用；MENU28 港内禁 0..2，第 3、4 项随活动船、第 5 项随伙伴启用。
- 积载分配（船厂与城市共用）：选中一行后无论数量是否成交都写回船行并重算载重缓存（24E26 无条件调用 24A51）；水粮按份调整，个位留在船上，不照原版截掉（DEC-CARGO-KEEP-UNITS）。
- 酬金设定：发言人询问用 `UiPort.append_text`（不等键）接数字输入，输入提示为“（现薪～2000）”。
- 删除诊断：`city.menu27_unwired`、`city.menu28_unwired`。新增诊断：`fleet.scrap_captainless_active`（退出销毁时仍有活动但无船长的船，原版会只清描述）。
- 存档、规则与内容格式版本不变。


### 登陆父流程与死代码清理

研究见 [landing-parent](../research/landing-parent.md)。

- `SeaPhaseFlow.run`：收到 `VoyageEnd.LANDED`（登陆菜单“等待”后的步末）时，用同一上下文再次 `run_voyage(ctx, -1)` 继续航海，不切换阶段、不发 `app.phase_changed`（中文 261C4/3A2B7）。旧实现返回 `CANCELLED`，会被 `GameFlow` 按 `app.phase_unhandled_result` 送回标题。
- 删除 `VoyageService.accepted_landing`（无生产调用者的交接接缝）；登陆点判定由 `SeaLandingFlow` 调 `ArrivalRules.landing_site_at`。
- 删除诊断：`app.landing_parent_unwired`、`app.building_seven_unwired`（建筑表无空项，不可达）、`app.facility_unwired`、`voyage.sea_menu_unwired`、`voyage.landing_world_unwired`。
- 新增诊断（error，调用方错误）：`app.facility_unknown {facility}`（`FacilityMenuFlow.run` 收到未登记设施；建筑7应先转 `NotableFacilityFlow`）、`voyage.sea_command_unknown {action}`（`SeaCommand.action` 不在 move/menu/info/command/port_call/landing/destination/stop 中）、`voyage.landing_world_missing`（`SeaLandingFlow` 缺 `WorldService` 或世界图）。
- 存档、规则与内容格式版本不变。

### #322 D1 的 C2EA 调度上下文

研究见 [c2ea-dispatch-context](../research/c2ea-dispatch-context.md)。

```gdscript
# K10 WorldService
var dispatch_slot: int = -1      # 原 DS:C2EA，不存档；-1 未知
# K10 StoryFleetOrder
static func apply(state: GameState, data: GameData, fleet: Fleet, dispatch_slot: int = -1) -> StringName
static func dispatch_blocked(state: GameState, dispatch_slot: int) -> int   # 38A4E：1 成立、0 不成立、-1 未知
```

- 写入：`NpcFlow.near` 每个槽先写本槽（2021E/20390），遭遇返回后与正常扫完都置 -1；`NpcFlow.daily` 先写候选槽（20529/20582）。
- D1 在 40h 未置时：`dispatch_blocked` 为 1 则目标=0、目标参数=母港、等待=5 并返回；为 0 则继续原有分支；为 -1 仍返回 `story.fleet_order_dispatch_context_pending`。
- 存档、规则与内容格式版本不变。

### #322 引用转原地址

研究见 [reference-address](../research/reference-address.md)。

```gdscript
# K09 StoryProjection
var reference_addresses: Dictionary = {}   # 剧本 reference_addresses：类别 → {base, stride, fields{字段: 原偏移}}
func reference_address(reference: Dictionary) -> int   # u16(base + u16(stride×u8(原序号)) + offset)；未登记返回 -1
```

- 内容格式：剧本可选键 `reference_addresses`（`tools/story/schema.py`）。本批只登记类别 8 舰队的 `Fleet.world_x`、`Fleet.world_y`（中文MAIN 3710B 跳表 371D4..371DF），偏移取自模型合同。
- `EventRunner._arithmetic`：`reference_cases` 无匹配时按地址表换成数值，作为左操作数继续运算并写回数值；`reference_address` 返回 -1（类别、字段未登记，多字段视图，实体缺失，或剧本无表）时仍报 `story.reference_shift_unmatched`，不改槽，不回退成 0。
- 这是 [story-ops](story-ops.md) “运行时不计算字节地址”的唯一例外：只在无匹配分支、且组合经研究核实时，把地址当普通数值，之后不再解引用。
- 存档与规则格式版本不变；数据只多出上述键，`data_version` 随内容哈希变化。

### 库存槽残留健康度（航行自然通关发现）

研究见 [inventory-slot-health](../research/inventory-slot-health.md)。

```gdscript
# K02 GameState
var inventory_slot_health: Array[int] = []   # 逻辑库存槽无有效库存时的原 +1C；槽数取自数据包开局表
# K09 ShipRules
static func slot_health(state: GameState, slot: int) -> int          # 超出表时 0 并诊断 fleet.inventory_slot_health_missing
static func remember_slot_health(state: GameState, slot: int, health: int) -> void
```

- `acquire_at`：同槽有库存沿用其 `crew_health`，否则取 `slot_health`（中文 2FD9:AF82 不写 +1C）。
- `release`：删除库存前写回残留值；`ShipSlotRules.swap`：交换两槽残留值（255E9 整条互换）。
- 开局数据：`initial_state.inventory_slot_health`（可选键，`tools/content/state_tables.py` 取模板各槽 +1C）。
- 存档版本 4 → 5：迁移只升版本；`SaveStore` 读档时缺表按当前数据包开局表补齐，已有不覆盖。
- `data_version` 随内容哈希变化。

### #326 海上玩家主动开战（MENU28“战斗”）

研究见 [sea-player-attack](../research/sea-player-attack.md)。

```gdscript
# K13 SeaCommand
action = &"command"   # 海上侧栏 MENU28；VoyageFlow 调 CommandMenuFlow.run(ctx, &"sea.menu28")，关闭后回到同一航海输入步，不推进时间
# K09 流程（读档使旧 owner 失效时返回 LOAD_REQUESTED）
CommandMenuFlow.enabled(ctx) -> Array[bool]          # 26051..26079：港内禁 0..2；无活动船禁 3、4；无伙伴禁 5
CommandMenuFlow.run(ctx, key: StringName) -> FlowResult   # 港内 key = city.sidebar.menu28（CitySideMenuFlow 改为调用它），海上 key = sea.menu28
SeaAttackFlow.run(ctx) -> FlowResult                 # MENU28-2；data.battle_result 为战斗结果码
SeaAttackFlow.choose_target(ctx) -> Fleet            # 菜单 id sea.attack.target（选项值为候选序号，标签为船长姓名）；InfoPanelSpec id sea.attack.person；确认问题为船长姓名
# K10 SeaAttackRules（纯函数）
static func daytime(calendar: Calendar) -> bool      # 时刻 15..59
static func in_range(hero: Fleet, other: Fleet) -> bool   # |dx|<=2 且 |dy|<=2，不绕东西接缝
static func candidates(state: GameState) -> Array[Fleet]  # 按槽序；活动、未置 10h、船长非主角且存在、在范围内
static func compatriot(state: GameState, target: Person) -> bool   # raw_fleet_index/10 == 主角国籍且主角非海盗
```

- 文本：夜间 781、无候选 778、同胞 782（`SeaAttackFlow.MESSAGES`）。开战经 `CombatService.run_battle`，攻方为玩家舰队，战前对话走 `PreBattleFlow.dialogue` 既有玩家攻方分支。
- 战斗项返回后 MENU28 关闭（260BA→2609F）；侦察、交涉、队形、粮食、酬金返回后留在菜单。
- `WorldService.dispatch_slot` 不改写（入口闭包无 C2EA 写者）。
- 按键入口：`TravelInput` 侧栏2（`+`/小键盘 `+`/Shift+=/`-`/F3）提交 `&"command"`；原版海上侧栏 `/ * + =` 依次为 MENU26..29（26208 记录键码 2F/2A/2B/3D），#148 当时把 `*`、`+` 都接到 MENU29 是 MENU27/28 海上未接时的权宜映射。经典与 HD-2D 海上视图接受 `command`。
- 海上 MENU27：`SeaCommand.action = &"organization"`，`VoyageFlow` 调 `OrganizationMenuFlow.run(ctx, &"sea.menu27")`，关闭后回到同一航海输入步。`OrganizationMenuFlow.enabled/menu/run/run_ratios` 为 MENU27 港内、海上共用实现（中文 25F6C 无港号分支），`CitySideMenuFlow` 改为调用它。
- 点击入口：`SeaOverlay.SIDEBAR_ACTIONS = [info, organization, command, menu]`，`sidebar_buttons` 一列四个按钮（第 0 个即 `info_button`），新信号 `sidebar_requested(action)`；`SeaViewBase.request_sidebar(action)` 与键位提交同一旅行动作，`request_info()` 等价于 `request_sidebar(&"info")`。
- 存档、规则与内容格式版本不变。

## 契约 26：登陆水域持久化（NAV-20）

研究见 [codex-r6-saved-landing](../research/codex-r6-saved-landing.md)。

- 新增 `VoyageControl.current_landing_water:int=-1`，可选现代持久字段，范围 -1..1（1 有水、0 沙漠），默认值省略序列化。对应中文 DSB8DE：原 WORD 在存档块外，现代档把它持久化。
- 写入：`LandingFlow.run` 在提交 `current_landing_site_id` 时同时写入水域；首次确认被拒时与地点一起清为 -1。读回：`VoyageService` 构造时从模型恢复 `landing_water`。
- `SaveData.SAVE_VERSION = 6`。v5→v6：登陆中（`landing_kind≠0`）缺水域时按 kind 补齐，沙漠 2 为 0，普通 1 与村落 3 为 1（中文 3A21D 默认置 1，只有选中 59h 沙漠才置 0），并诊断 `voyage.saved_landing_water_legacy`；kind 为 0 不补。
- 效果：登陆中存档、读档后经海上菜单“登陆”会重开登陆菜单并按存档水域重抽泉水，不再早退。`voyage.saved_landing_water_pending` 只在仍缺水域时出现（正常存档不会）。
- 规则与内容格式版本不变。

## 契约 27：海战单位身份（COMBAT-21，#421）

- NPC 舰队的船槽按原版共用模板船记录（`ShipRules.npc_template`，同一 `ship_uid`），海战单位因此不能用 `ship_uid` 区分。
- 新增 `BattleUnit.id() -> int`：`fleet_ship_uid ≥ 0` 时返回它，否则（测试夹具）退回 `ship_uid`。
- 单位身份全部改用 `id()`：
  - `BattleUnit.target_ship_uid` 改名 `target_uid`，存目标的 `id()`；
  - `CommandRules.clear_target(battle, uid)`、`CombatService.get_battle_unit(unit_id)`、`is_information_enabled(index, current_unit_id)`、`BattleInputSpec.unit_uid` 都按 `id()`；
  - 目标、俘获、情报菜单选项的值是 `id()`，文字仍按 `ship_uid` 取船名；
  - 事件 `combat.moved`/`combat.ship_sunk` 的 `id`，`combat.shot`/`combat.boarded`/`cannon_flight` 的 `attacker`、`target` 都是 `id()`。
- 船记录的读写（船型、货舱、弹药、释放）仍按 `ship_uid`。
- `FleetService.capture_battle_ship` 新增可选参数 `source_desc_uid`：给出时按船槽 uid 取来源船槽，不再取同一模板的别的船槽。
- 表现层（经典与 HD-2D 海战视图）按 `id()` 建立和查找单位。

## 契约 28：发现物与海上事件的图片 ID（NAV-12、HD2D-33）

规格见 [发现物与海上事件插图](../art/discoveries.md) 3.1。

- `DiscoveryDef.picture_id: StringName`（只读，由 key 推出）：原版条目 `original:discovery:{id}` 为 `discovery:{id}`，内容包条目为 `{key}:card`，不写死 0..99（R9）。
- 事件 `world.discovered`、`world.discovery_chest`、`world.discovery_card` 新增载荷 `picture_id`。
- `SeaEventFlow.PICTURE_KEYS` 与 `SeaEventFlow.picture_id(kind)`：事件 `world.sea_event` 新增载荷 `picture_id = sea_event:{key}`，key 依处理器顺序为 sirens、kraken、vanishing_ship、manta_ray、st_elmo_fire、phoenix、tornado、dragon、whales、ghost_ship。原版海上事件没有图，这是用户已批准的现代新增。
- 图片怎么显示由表现层决定（线 4）；核心只给 ID，不检查图片文件是否存在。
- 存档、规则与内容格式版本不变。

## 契约 29：对话说话人立绘（ART-12）

依据：[原版头像调用点总表](../research/portrait-callsites.md)（#607，133 处）。原版在对话窗前先画说话人头像，关窗（`1000:796D`）时头像随之消失。核心只说明“画谁、画在哪”，取哪张图由表现层决定。

- `DialogPortrait`（`core/app/dialog_portrait.gd`）：
  - `enum Kind { NONE, HERO, PERSON, KING, RESIDENT, FACE, RANDOM, REGION, ADVISOR_MATE_FIRST, ADVISOR_ACCOUNTANT_FIRST }`，覆盖总表第五节的全部类别；新类别只在末尾追加。`id`：`HERO` 不用；`PERSON` 与两种参谋为人物 id；`KING` 为国家（取名人第 国+10 条，即 7E60 的 `5C08(国+10)`）；`RESIDENT` 为名人 id；`FACE`/`RANDOM` 为脸谱号（高两位 `C000h` 为随机脸）；`REGION` 为地区图序号。
  - `enum Slot { LOWER_RIGHT, UPPER_LEFT }`：7ED8、7DF5 在左上，其余在右下；两处可同时显示，各自用 `NONE` 收起。
  - `advisor(state, kind)`：9010 按岗位顺序取名册首人；会计优先（9076，4→3→5→2→6）即 `WageRules.speaker`，副官优先（909B，3→4→5→2→6）用 `WageRules.speaker_by(state, MATE_FIRST)`。参谋由核心选好，表现层只当人物显示。
  - `random_face(rng, tag)`：7DF5/7E15 先抽主随机 `R(3FFFh)`（1000:4DC4）再置 `C000h`。**会消耗随机**，所以由流程在原版画头像的位置抽好，再作为 `RANDOM` 的 id。
  - 便捷：`show_advisor(ctx, kind, slot)`、`show_person(ctx, id, slot, tag)`（查不到此人时按 7F06 的 ≥78h 分支改画随机脸并抽一次随机）、`close(ctx, slot)`。
- `Interaction.show_portrait(kind, id, slot)`：非抽象，默认什么也不做；`UiPort.show_portrait(kind, id = -1, slot = LOWER_RIGHT)` 直接转发，本身不等待、不记等待单位、不抽随机、不改状态。
- 调用约定：在总表“之后第一句文本”之前调用；在“关窗”列的位置调用 `NONE`；“函数内无”的按调用方关窗处收起。立绘在菜单、数字输入、确认题期间都留着；回到城市、航行、海战、单挑输入、地图选点或换阶段时表现层一并收起，防止漏关。总表写明不画头像的地方（8F03 设施与大臣文本、敌方开场与投降、普通传闻、侦察结果等）不接。每个调用点注释写明总表地址。
- 已接入（第一批）：敌对入港 207C8/2080E/2089B；王宫敌对 2FB2F/2FB66/2FC21/2FC4C；王宫形势 2F419、私掠许可 2F4D9/2F543、免税 2F5E5/2F66A/2F6EC、归顺 2F805；海上交涉 25366/25384/253C7；酬金 25B76/25B9F/25BFC；酒馆见面 2BB1E（对方在场到子菜单返回）、请客 2AFF1（随机脸）、招募水手前提示 2A6A1/2A6CC；测量、炮术居民 32FD0/3310F。其余按总表分批接入。
- 随机：请客 2AFF1 现按原版在扣款后、24h 之前抽 `R(3FFFh)`（标签 `pub.treat.portrait`），此后请客尾部的随机顺序整体后移一位。
- `ScriptedInteraction.portraits` 记录 `[kind, id, slot, 调用时 texts.size()]`，测试据此核对立绘与正文的先后。
- 表现层（`game/`，列此备查）：`DialogPortraits`（`game/ui/portrait/dialog_portraits.gd`，CanvasLayer 12）两个 `PortraitSlot`：右下框画在对白框内右上角（设施里贴设施对白框，由组合根注入 `anchor`），`GameTextBox.reserve_right` 让正文让出同宽，避开各视图右侧侧栏；左上框在顶栏之下，垫一块沿用当前对白框样式的底板（组合根注入 `plate_style`）；说话人是最近画出且仍在场的那位，`speaker_changed` 通知设施名签改显示他的名字（人物取首名、国王与居民取名人记录名、随机脸无名不显示名牌），没有立绘说话人时回到设施称呼；`GameInteraction.portraits` 与 `portrait_key: Callable(kind, id) -> StringName` 由组合根注入，按当前状态现算 `PortraitIds.dialog`（人物槽位会换人换脸，不缓存）。国王窗暂画在右下框，名字与国王窗版式待美术。
- 存档、规则与内容格式版本不变。
