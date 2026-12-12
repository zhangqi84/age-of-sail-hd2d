# 总体架构

本目录是项目的**接口契约**。所有 agent 写代码前必须先读本目录；代码与本目录不一致时以本目录为准：先走接口变更流程改文档（见 [协作机制](../collaboration/README.md)），再改代码。

| 文档 | 内容 |
|---|---|
| 本文 | 实现原则、分层、核心设计模式、目录结构 |
| [基础契约](core-contracts.md) | 所有模块共用的类型与接口：数据模型、静态数据、规则服务、交互流程、事件、随机、文本、存档 |
| [数据契约](data-schema.md) | `data/` 下 JSON 的结构、字段映射、实体引用与逐字段写入者（由 T5a 定稿） |
| [模块目录](modules/README.md) | 每个模块的职责、对外接口、依赖、对应需求 |
| [多平台](platforms.md) | 主要平台（Win、macOS、Android、iOS；Switch 备选）、平台约束 P1–P10、平台服务接口、挂起处理 |
| [资源打包](asset-packaging.md) | 运行时资源包 `.nkp`、按用途分包的发布容器、扩展包与补丁签名、分阶段计划（2026-11-07 定） |
| [HD-2D 技术方案](hd2d.md) | 渲染器、视图抽象、坐标映射、美术分层、镜头与界面布局、性能预算、技术验证 |
| [新游戏引导](new-game-flow.md) | 从“新开始游戏”到进港的五步交互（选主角、起名、出航确认、开场过渡），2026-10-24 用户确认 |
| [可扩展性](extensibility.md) | 内容包、扩展实体 ID 分配、原版集合与扩展集合、`ext` 随机源、存档内容包清单 |
| [变更记录](CHANGELOG.md) | `CONTRACT_VERSION` 历次变更 |

## 1. 实现原则

**以原版为基线，用现代引擎的常规方式实现游戏机制；体验与交互按现代游戏改进，原版逻辑严重过时的地方可以优化**（DEC-MODERNIZE，2026-11-01，取代此前“必须与原版一致”的要求）。

下表左列是默认照原版的部分：没有改进理由就照做；要改则按 DEC-MODERNIZE 分类处理，涉及数值或玩法的由用户决定。

| 默认照原版（改动按 DEC-MODERNIZE） | 不保留（用现代方式重新实现） |
|---|---|
| 全部数值：初始数据、价格、船型参数、人物能力、事件条件阈值 | 原版的内存字节布局、近指针、段地址 |
| 全部计算公式，包括公式本身的整数截断、取整、回绕、除法方向 | 寄存器返回值协议（AX、FF 哨兵等），改为枚举和结果对象 |
| 随机数算法（同一线性同余公式）与每处随机的取值范围、判定方式 | 原版菜单轮询、计时器中断、DOS 文件 I/O |
| 游戏流程：哪些步骤、什么顺序、哪一步之后算已提交、取消后保留什么 | 原版剧情字节码解释器：离线转换成现代事件脚本 |
| 全部内容：文案、地图、图像、音乐（DEC-AUDIO、DEC-TEXT） | 原版画面绘制方式：用 Godot 场景、TileMap、Control |

判断标准：**没有登记差异的地方，同样的游戏状态加同样的玩家选择，结果（数值、成败、获得物）应与原版一致**。实现手段可以完全不同。登记过的现代化改动以差异记录为准。

每条移植的公式都要在代码注释中标注研究出处（需求 ID 或合同 ID），评审按出处核对。

## 2. 分层

```
┌──────────────────────────────────────────────────────────────┐
│ game/  表现层：Godot 场景、UI、TileMap、动画、音频、输入        │
│        实现 Interaction 接口；订阅事件更新画面                  │
├──────────────────────────────────────────────────────────────┤
│ core/flows/  交互流程：协程函数，按原版步骤顺序调用规则服务，     │
│              通过 Interaction 向玩家提问                        │
├──────────────────────────────────────────────────────────────┤
│ core/rules/  纯规则：纯函数，输入模型与参数，输出结果；         │
│              全部公式与数值在这里                               │
├──────────────────────────────────────────────────────────────┤
│ core/model/  数据模型：GameState 及各实体类（有名字段）          │
│ core/data/   静态数据：港口、商品、船型、事件脚本等（只读）      │
├──────────────────────────────────────────────────────────────┤
│ core/foundation/  定宽整数、随机、事件总线、诊断                 │
└──────────────────────────────────────────────────────────────┘
tools/  离线工具：原版文件 → Godot 可用的数据、资源、事件脚本
```

### 依赖规则（评审必查）

| 规则 | 说明 |
|---|---|
| R1 自下而上 | 上层可用下层，下层不得引用上层；`core/` 不得引用 `game/`。 |
| R2 纯规则不依赖流程 | `core/rules/` 只放纯规则函数，不引用领域服务、命令表或流程，不等待、不发 UI 请求；服务、命令表、业务数据类与交互步骤放在 `core/flows/<领域>/`。 |
| R3 规则层无引擎时间与随机 | `core/` 不用 `Time`、`OS`、`randi()`；随机只经 `GameRng`，时间只经 `CalendarService`。 |
| R4 无成品字符串 | `core/` 只产出 `TextRef`（文案 ID + 参数），由表现层按当前语言格式化。 |
| R5 领域之间经服务接口 | 一个领域的流程可以调用其他领域的**公开服务方法**，不得直接改其他领域拥有的模型字段（逐字段唯一权威见 [data-fields.md](data-fields.md)）。 |
| R6 core 可无头运行 | `core/` 不继承 `Node`、不依赖 SceneTree，可在 Godot headless 下单独测试。 |
| R7 平台无关 | 遵守[多平台](platforms.md)约束 P1–P10：只用 GDScript、规则只用整数、存储经后端接口、只用触屏能玩通；平台差异只出现在 `game/platform/` 与 `game/input/`。 |
| R9 内容可扩展 | 遵守[可扩展性](extensibility.md) §4：不写死实体数量、不用 ID 区间表达类别、不用定长实体数组；遍历或随机抽取实体时限定集合；只因扩展内容发生的随机用 `ext` 随机源。 |
| R8 视图可替换 | 画面逻辑只在 `game/views/` 中，经视图接口与 `GameInteraction` 交互；表现层只有 HD-2D 一套（[HD-2D 技术方案](hd2d.md)；忠实 2D 视图已在 C1 第二步删除，2026-11-20）。 |

## 3. 核心设计模式

### 3.1 数据模型

- 游戏状态是一组**有名字段的 GDScript 类**（`Person`、`Ship`、`Fleet`、`Port`、`Nation`、`Discovery`……），统一挂在 `GameState` 下。
- 字段名、取值范围、初始值来自研究的状态目录，但**不再按原版字节存储**。原版的位标志拆成布尔或枚举字段；被研究判定为废位、保留字节的原版字段直接不建模。
- 字段的整数宽度只在公式需要时体现：公式里有截断，就在公式里用 `IntOps` 截断；字段本身存普通 `int`；装载拒绝非法类型和范围，业务写入按原规则截断、回绕或限幅，不加通用夹取。
- 存档就是 `GameState` 的序列化（JSON），见 DEC-SAVE-POINT。

### 3.2 纯规则与领域服务

```gdscript
# core/rules/economy/trade_rules.gd
class_name TradeRules
static func sell_price(port: Port, goods: GoodsDef, rng: GameRng) -> int:
	# REQ-M06-TRADE：<合同出处>
	...
```

- `core/rules/<领域>/` 只含纯规则函数，输入模型、静态数据和随机源，输出结果或更新显式传入的计算数据。
- `core/flows/<领域>/` 放领域服务、命令表、业务数据类与流程；服务可组合规则、持有状态、委托字段拥有者写入，并提供 `run_` 协程入口。
- 一条原版公式对应一个函数，函数名表达业务含义，注释写出处。
- 单元测试直接调这些函数，用研究给出的算例做期望值。

领域模块的内部位置如下：

| 内容 | 位置 | 依赖边界 |
|---|---|---|
| 纯规则函数 | `core/rules/<领域>/*_rules.gd` | 不引用流程层 |
| 领域服务与命令表 | `core/flows/<领域>/` | 组合规则、流程及字段拥有者服务 |
| 业务数据类与交互流程 | `core/flows/<领域>/` | 交互使用ctx.ui，跨领域写入经拥有者服务 |

K03 的 `ContentSpecs` 位于 `core/data/content_specs.gd`，由字段声明生成纯 Schema，不依赖 K02。`GameData` 校验内容包自身的 Schema 与静态表；模型与动态引用校验由 K02 `GameState.from_dict` / `new_game` 负责。

### 3.3 交互流程（协程）

原版玩法大量是“菜单 → 选择 → 部分提交 → 再选择 → 可能取消”。用 GDScript 4 的 `await` 写成顺序代码：

```gdscript
# core/flows/economy/buy_goods_flow.gd
static func run(ctx: FlowContext, port_id: int) -> FlowResult:
	var goods := await ctx.ui.choose(MenuSpec.goods_for_sale(ctx, port_id))
	if goods.cancelled:
		return FlowResult.cancelled()
	var amount := await ctx.ui.input_number(TextRef.ui("ask_amount"), 0, TradeRules.max_buy(ctx.state, port_id, goods.value))
	if amount.cancelled:
		return FlowResult.cancelled()
	ctx.services.economy.buy(port_id, ship_uid, goods.value, amount.value, price) # 此处提交；货舱委托K09
	ctx.events.emit(&"economy.goods_bought", {...})
	return FlowResult.ok()
```

- `ctx.ui` 是 `Interaction` 接口：游戏中由表现层实现（显示菜单、等待玩家点击）；测试中由脚本化实现（按预设答案立即返回）。
- 流程中状态写入立即生效，提交时机照原版步骤；取消只撤销原版会撤销的部分。
- 流程只能在已批准的存档入口暂停到磁盘（DEC-SAVE-POINT），所以协程不需要序列化。

### 3.4 事件

规则和流程通过 `EventBus` 发出事件（金钱变化、显示文案、播放音乐……）。表现层订阅事件更新画面；测试用事件断言。事件不用来驱动规则逻辑。

### 3.5 游戏阶段

顶层是一个阶段机 `GameFlow`：标题 → 新游戏/读档 → 港口 → 设施 → 出港航行 → 海上事件/战斗 → 剧情事件 → 结局。每个阶段对应一个流程函数和一个表现层场景。

### 3.6 剧情

原版剧情脚本（SNR0–6，24731 个节点）**离线转换**成现代事件脚本格式（`data/events/*.json`）：条件用有名字段表达，动作用高层指令（显示文案、选择、改字段、给物品、开战、切路线……）。运行时用一个简单的事件执行器跑这些脚本。转换工具负责把原版“对象类型 + 序号 + 字节偏移”的读写翻译成有名字段，翻译表来自研究的绑定合同。

## 4. 目录结构

```
core/
  foundation/   IntOps、GameRng、EventBus、TextRef、Diagnostics
  model/        GameState 与各实体模型、序列化
  data/         静态数据加载（GameData）、生成的ContentSpecs与只读定义类
  text/         TextService、语言包（供表现层使用，放在 core 便于无头测试）
  rules/<领域>/  纯规则函数：time city navigation economy fleet world story combat
  flows/<领域>/  领域服务、命令表、业务数据类与交互流程
  app/          GameFlow 阶段机、FlowContext、Interaction 接口、存档入口
  persist/      存档读写
game/
  scenes/       各阶段场景（title port facility sea battle event ending）
  ui/           菜单、对话框、数字/姓名输入等，实现 Interaction
  render/       像素画面、调色板、字体
  audio/        音乐与音效播放
  views/        视图接口与 hd2d 实现（common/ 共用件）
  art/          ArtResolver（稳定 ID + 美术套 → 资源）
  input/        输入动作映射（键盘、鼠标、手柄、触屏）
  platform/     平台服务接口与各平台实现（存储后端、软键盘、挂起通知）
content/        人工编写、需要入库的内容：界面文案、简体复核记录、词表、HD-2D 美术与场景描述
prototypes/     技术验证代码（如 HD-2D 验证），不被 game/ 引用
data/           工具生成的资源（图像、地图、文案、事件脚本、数值表、音乐）；不入库
build/          工具中间结果；不入库
tools/          离线转换与校验工具（Python）：内容流水线、剧情转换、对照数据、参考实现
tests/
  unit/<模块>/  规则服务单元测试
  flows/        流程测试（脚本化 Interaction）
  fixtures/     测试用存档与数据片段（不含原版素材）
```

## 5. 版本号

| 版本 | 含义 |
|---|---|
| `CONTRACT_VERSION` | 本目录接口契约版本，接口变更提案合并时递增 |
| `RULES_VERSION` | 规则行为版本，任何改变结果的修改（含已批准差异）递增 |
| `DATA_VERSION` | 数据包版本与指纹 |
| `SAVE_VERSION` | 存档格式版本 |
