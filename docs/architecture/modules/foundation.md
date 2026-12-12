# K01 基础 `core/foundation/`

## 1. 职责与边界

负责：定宽整数运算、随机、文本引用、事件总线、诊断。所有模块都依赖它，它不依赖任何模块。

不负责：任何游戏业务规则；游戏状态（K02）；时间推进（K05）。

## 2. 需求与研究来源

REQ-M03-RNG（MOD-03:EFFECTIVE:R01）；DEC-RNG-INPUT。

## 3. 拥有的状态

无。随机状态 `GameRng.seed_state` 挂在 `GameState.rng` 下，由 K02 负责序列化。

## 4. 公开类型（每个一个文件）

| 文件 | 类 | 说明 |
|---|---|---|
| `int_ops.gd` | `IntOps` | 定宽截断与除法，见[基础契约](../core-contracts.md) §1 |
| `game_rng.gd` | `GameRng` | 单个随机源，见基础契约 §2 |
| `rng_set.gd` | `RngSet` | `main`、`story` 两个随机源 |
| `rng_trace_entry.gd` | `RngTraceEntry` | 来源（main/story）、标签、bound、调用前后状态、返回值 |
| `text_ref.gd` | `TextRef` | 文本引用，见基础契约 §3 |
| `game_event.gd`、`event_bus.gd` | 事件 | 见基础契约 §4 |
| `diagnostics.gd` | `Diagnostics` | 静态的 `warn(code, data)`、`error(code, data)`，测试中可断言“没有诊断” |

`GameRng` 内部实现两种算法（main 与 story），由构造参数选择：

`Diagnostics.history() -> Array[Dictionary]` 返回诊断副本，条目为
`level: StringName`（warning/error）、`code: StringName`、`data: Dictionary`；
`Diagnostics.clear() -> void` 清空记录。诊断不直接触发引擎错误，由调用方根据结果停止操作。
`EventBus` 默认记录历史，`set_history_enabled(false)` 停止追加但不清空已有记录；
`clear_history()` 显式清空。载荷中的数组和字典在提交时复制；嵌套 RefCounted 引用按只读约定使用。

```gdscript
static func create_main(seed_state: int) -> GameRng
static func create_story(seed_state: int) -> GameRng
```

## 5. 对外服务

无（只提供类型）。

## 6. 流程

无。

## 7. 事件

不发事件，只提供 `EventBus`。

## 8. 关键规则约束

- `roll(0)` 返回 0 且不推进状态；`roll(1)` 推进一次并返回 0。
- main：`state = u32(state * 0x41C64E6D + 0x3039)`，输出取高位 15 位后对 bound 无符号取余（MOD-03:EFFECTIVE:R01）。
- story：独立状态，乘数 0x5D588B65；完整公式、取位和初值照研究随机合同，实现 PR 必须附合同出处。
- `idle_draws(n)` 只由 `UiPort` 调用；等价于连续调用 n 次 `roll(100)` 并丢弃结果（MOD-13:EFFECTIVE:R03“菜单等待消费 R100”）。
- 随机调用必须带标签；同一个公式里多次取随机的先后顺序照原版，这是保持概率分布与原版一致的前提。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| F-1 | `IntOps` 全部函数与边界测试 |
| F-2 | `GameRng`（两种算法）、`RngSet`、追踪，附参考序列测试 |
| F-3 | `TextRef`、`EventBus`、`Diagnostics` |

## 10. 测试要求

- `IntOps`：每个函数覆盖 0、最大值、最大值+1、负数、符号边界；`div_trunc` 覆盖四种符号组合。
- 随机：从固定种子起各输出至少 1000 个值，期望序列由 `tools/reference/rng.py`（独立的 Python 参考实现）生成，不能用被测代码生成。
- 覆盖 `roll(0)` 不推进、`idle_draws` 与 n 次 `roll(100)` 等价。
