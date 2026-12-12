# 模块目录

每个模块一份接口文档。模块是**代码归属和任务派发的单位**。每个模块有一个负责人（见 [协作机制](../../collaboration/README.md)），模块内部可以再拆成子任务并行开发。

## 模块清单

| 编号 | 模块 | 代码目录 | 研究来源 | 需求 ID | 文档 |
|---|---|---|---|---|---|
| K01 | 基础 | `core/foundation/` | MOD-03 | REQ-M03-RNG | [foundation.md](foundation.md) |
| K02 | 数据模型 | `core/model/` | MOD-03 | REQ-M03-STATE、REQ-M03-LIFETIME | [model.md](model.md) |
| K03 | 内容流水线与静态数据 | `tools/`、`core/data/` | MOD-01、MOD-02 | REQ-M01-*、REQ-M02-* | [content.md](content.md) |
| K04 | 文本与多语言 | `core/text/` | MOD-02、MOD-13 | REQ-M02-TEXT、REQ-M13-PRESENT（格式化） | [text.md](text.md) |
| K05 | 时间 | `core/rules/time/`、`core/flows/time/` | MOD-04 | REQ-M04-* | [time.md](time.md) |
| K06 | 城市 | `core/rules/city/`、`core/flows/city/` | MOD-05 | REQ-M05-CITY、REQ-M05-SEAMS | [city.md](city.md) |
| K07 | 航行 | `core/rules/navigation/`、`core/flows/navigation/` | MOD-05 | REQ-M05-NAV、REQ-M05-SEAMS | [navigation.md](navigation.md) |
| K08 | 经济与设施 | `core/rules/economy/`、`core/flows/economy/` | MOD-06 | REQ-M06-* | [economy.md](economy.md) |
| K09 | 人物与船队 | `core/rules/fleet/`、`core/flows/fleet/` | MOD-07 | REQ-M07-* | [fleet.md](fleet.md) |
| K10 | 世界模拟 | `core/rules/world/`、`core/flows/world/` | MOD-08 | REQ-M08-* | [world.md](world.md) |
| K11 | 剧情与任务 | `tools/story/`、`core/rules/story/`、`core/flows/story/` | MOD-09 | REQ-M09-* | [story.md](story.md) |
| K12 | 战斗 | `core/rules/combat/`、`core/flows/combat/` | MOD-10 | REQ-M10-* | [combat.md](combat.md) |
| K13 | 应用编排 | `core/app/` | MOD-11 | REQ-M11-* | [app.md](app.md) |
| K14 | 存档 | `core/persist/` | MOD-12 | REQ-M12-* | [persist.md](persist.md) |
| K15 | 表现层 | `game/` | MOD-13 | REQ-M13-* | [presentation.md](presentation.md) |
| K16 | 测试与回归 | `tests/`、CI | 全部 | ACC-* | [testing.md](testing.md) |

## 领域模块的内部结构

K05–K12 是“规则领域”，内部按以下位置分工：

| 部分 | 位置 | 内容 | 谁能调用 |
|---|---|---|---|
| 规则 | `core/rules/<领域>/*_rules.gd` | 静态函数，一条原版公式一个函数，不交互 | 只有本领域 |
| 服务 | `core/flows/<领域>/<领域>_service.gd` | 本领域对外公开的方法 | 任何领域的流程，经 `ctx.services.<领域>` |
| 命令与业务数据 | `core/flows/<领域>/` | 命令分发及领域内部数据对象，不放在纯规则层 | 本领域 |
| 流程 | `core/flows/<领域>/*_flow.gd` | `await` 协程，向玩家提问，调用规则和服务 | 本领域、`core/app` |

服务方法分两类，命名上区分：

- **计算方法**：同步，不交互，形如 `price_of(...)`、`add_money(...)`。参数是模型、静态数据、`GameRng`。
- **流程方法**：可能需要玩家参与（例如开战、触发剧情），一律以 `run_` 开头，签名为 `func run_xxx(ctx: FlowContext, ...) -> FlowResult`，调用方必须 `await`。

跨领域只能调服务方法。一个领域的规则函数、私有流程和内部类型，其他领域不得引用。

## 依赖矩阵

“✓”表示行模块可以引用列模块，未标记的一律禁止。

| 模块 ＼ 可用 | K01 | K02 | K03 | K04 | 其他领域服务 | K13 |
|---|---|---|---|---|---|---|
| K01 基础 | — | | | | | |
| K02 数据模型 | ✓ | — | ✓（`GameData`） | | | |
| K03 静态数据 | ✓ | | — | | | |
| K04 文本 | ✓ | | ✓ | — | | |
| K05–K12 领域 | ✓ | ✓ | ✓ | 只构造 `TextRef` | ✓（经服务） | 只用 `FlowContext`、`Interaction`、`FlowResult`、`MenuSpec` |
| K13 应用编排 | ✓ | ✓ | ✓ | 只构造 `TextRef` | ✓ | — |
| K14 存档 | ✓ | ✓ | ✓（版本） | | | |
| K15 表现层 | ✓ | 只读 | ✓ | ✓ | 只读查询 | ✓ |
| K16 测试 | 全部 | | | | | |

K03 只依赖 K01；生成的纯 Schema `ContentSpecs` 位于 `core/data/`，不得通过 `ModelSpecs`、模型类或状态引用校验器反向依赖 K02。动态引用及绑定内容后的模型检查由 `GameState` 承担。

表现层只能**读**模型、调用服务的只读查询方法（以 `get_`、`is_`、`list_` 开头），任何状态修改都必须通过流程完成。

## 跨领域服务总表

方法签名写在提供方的模块文档里。新增或修改服务的公开方法要走接口变更流程。

| 服务 | 提供方 | 主要调用方 | 用途 |
|---|---|---|---|
| `calendar` | K05 | 全部领域 | 读日期；扣行动时间（可能触发周期事件，故为 `run_advance`） |
| `city` | K06 | K13 | 进港、城市漫步、门与建筑入口 |
| `voyage` | K07 | K13、K11 | 出港、海上航行、靠港/登陆 |
| `economy` | K08 | K09 K10 K11 K12 | 资金与港口经济；交易货物装卸委托 K09 |
| `fleet` | K09 | K07 K08 K10 K11 K12 | 人物、船只、船员、库存与补给；本批最小边界为 FleetCargoService |
| `world` | K10 | K05 K07 K08 K11 K12 | 国家、港口归属、NPC 舰队、天气、海上事件、发现物 |
| `story` | K11 | K05 K06 K07 K08 K12 K13 | 剧情入口检查、战前战后钩子、任务 |
| `combat` | K12 | K07 K10 K11 | 发起海战、单挑 |

## 状态归属

每个模型字段只有一个领域有权写入；唯一逐字段权威为 [data-fields.md](../data-fields.md)，K02 模块表只是概览。评审时按此检查“谁在写”。其他领域需要改，就调用拥有者的服务方法。

Fleet 的 NPC 调度字段归 K10、玩家位置与控制归 K07、船槽归 K09；ShipInventory 全部字段归 K09。DailyState 的 0x01/0x02/0x40 归 K08、0x80 暂归 K10，业务名仍待查；K05 周期步骤调用各拥有者的 `reset_daily()`，不直接清零。`days_at_sea` 归 K05，`world.current_port_id` 归 K13，其他领域经对应服务请求修改。

## 每份模块文档的固定结构

1. 职责与边界：负责什么，明确不负责什么
2. 需求与研究来源
3. 拥有的状态：模型类与字段
4. 规则：主要规则函数清单（内部，供实现者参考）
5. 对外服务：公开方法签名
6. 流程：入口、步骤顺序、提交点、取消语义
7. 事件
8. 关键规则约束：必须照研究合同实现的要点
9. 子任务拆分
10. 测试要求
