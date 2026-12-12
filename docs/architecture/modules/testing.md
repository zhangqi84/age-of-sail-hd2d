# K16 测试与回归 `tests/`、CI

## 1. 职责与边界

负责：测试框架、测试目录约定、对照数据（oracle）的生成与管理、流程测试工具、整局回归脚本、CI 流水线、代码风格检查。

不负责：各模块自己的测试用例（由模块负责人写）。

## 2. 需求与研究来源

全部 ACC-* 验收用例：模块验收矩阵（`docs/research/有效目录/spec/验收矩阵.json`）与重点跨模块案例（`重点验收案例.json`）。

## 3. 测试框架

- **GUT**（Godot Unit Test，纯 GDScript，支持命令行无头运行）。具体版本在 T3 的 Issue 中由主导 agent 批准并锁定，放在 `addons/gut/`。
- 风格检查：`gdtoolkit`（`gdlint`、`gdformat --check`），版本锁定在 `tools/requirements.txt`；pytest、ruff 同样锁定版本，均在 T3 的 Issue 中批准。
- 项目设置把“未声明类型”“不安全的属性访问”“不安全的方法调用”等警告设为错误，保证全部强类型。

## 4. 测试分类

| 类别 | 位置 | 对象 | 期望值来源 |
|---|---|---|---|
| 规则单元测试 | `tests/unit/<模块>/` | `core/rules/` 的函数 | 研究合同算例；或 `tools/reference/` 的独立 Python 参考实现 |
| 流程测试 | `tests/flows/<模块>/` | `core/flows/` | 用 `ScriptedInteraction` 驱动，断言状态、事件、随机追踪 |
| 数据测试 | `tests/data/` | `GameData`、语言包 | 研究统计（数量、ID 范围） |
| 回归脚本 | `tests/scenarios/` | 从新游戏开始的整段操作 | 第一次人工确认后保存的状态摘要 |
| 工具测试 | `tools/tests/`（pytest） | Python 流水线与转换工具 | 合成夹具 |
| 场景测试 | `tests/game/` | `game/` 的 `GameInteraction` | 模拟输入 |

### 测试进程与用户目录（#179）

GUT 的 pre-run 钩子在测试前把 `user://` 切到每次进程唯一的
`NewKoukai2-tests/<pid>-<usec>`，隔离存档、设置和画廊等读写；创建或路径核验失败时，
必须 `push_error` 并以非零退出，不能把零条测试当作通过。隔离目录暂保留用于失败诊断。
`ScriptedInteraction` 应答耗尽表示测试脚本不完整，会记录失败、退出整个测试进程
（退出码 1）并挂起当前协程，避免同步重试忙循环；这会提前终止本轮其余用例。
单纯应答不匹配仍沿用既有取消语义。

### 期望值的硬规则

- **不得用被测代码自己的输出当期望值。** 期望值来自研究合同、研究算例或独立参考实现。
- 每个测试文件按 §11 标注文件头 `# 需求：REQ-M06-TRADE   验收：ACC-M06-TRADE、ACC-X-STAGED-CANCEL`；展开族用函数前 `## ACC-M06-TRADE-C01` 建立用例追溯。
- 随机相关测试固定种子，并断言随机追踪（标签与次数），以发现取随机顺序的变化。

## 5. 对照数据

`tools/build_oracles.py` 从研究交付目录生成 `tests/oracles/*.json`：只含数值与 ID，不含原版素材，可以入库。研究合同更新时重新生成，变化由评审确认。

## 6. 回归脚本

```json
{
  "name": "joao_lisbon_first_trade",
  "seed": 12345,
  "hero": 0,
  "answers": [ {"expect": "menu:title", "choose": 0}, {"expect": "input_name", "text": "若昂"} ],
  "checkpoints": [ {"after": 12, "digest": "<GameState 摘要哈希>"} ]
}
```

规则行为改变（`RULES_VERSION` 递增）时，受影响的回归脚本摘要要重新确认，PR 里写明原因。

## 7. CI（GitHub Actions）

| 作业 | 内容 | 门槛 |
|---|---|---|
| `lint` | gdlint、gdformat 检查；Python ruff | 必须通过 |
| `unit` | Godot 4.7.2 无头运行 `tests/unit`、`tests/flows`、`tests/data`（合成数据） | 必须通过 |
| `tools` | pytest | 必须通过 |
| `perf-nightly` | 每晚在HD-2D 性能基准场景上记录帧时间与显存，超出 hd2d.md §7 预算时报警 | 自 T13 起运行 |
| `export-smoke` | Windows、macOS、Android 导出，并启动到标题画面（合成数据）；iOS 每晚构建 | 自 M3 起必须通过 |
| `scenarios` | 需要原版数据，CI 不跑，由主导 agent 在本地运行并把结果贴进 PR | 合并前人工确认 |

## 8. 子任务

| 子任务 | 内容 |
|---|---|
| TS-1 | 选定并接入 GUT、项目警告设置、示例测试 |
| TS-2 | CI 工作流 |
| TS-3 | 对照数据生成工具 |
| TS-4 | 回归脚本运行器 |
| TS-5 | 验收追溯：文件头、展开用例、生成追溯表与 CI 检查 |

## 9. 测试要求

框架本身：示例测试能在 CI 中失败和通过；回归运行器对 `expect` 不符给出清晰报错。

## 11. 验收追溯与用例展开

### 11.1 测试标注

所有 `tests/**/test_*.gd` 与 `tools/tests/test_*.py` 均须标注，不设白名单。
GDScript 在第一个连续注释块写 `# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-WIDTH`；
Python 在模块 docstring 首行写同样内容（省略 `#`）。REQ 可选，验收编号用中文顿号分隔。
既有 `# gdlint: disable=...` 必须继续放第一行，需求/验收行紧随其后；检查器读取整个首个连续注释块，不要求GDScript验收必须是第一行。
基础设施自检写 `验收：无（测试运行器自检）`，必须填写具体原因。
原 Issue 号等注释保留在验收行之后。文件级引用仅说明范围，不代表该族语义完成。

已展开族的测试函数前用连续文档注释 `## ACC-M07-SUMMARY-C03` 标注具体用例。
一个函数可写多个编号，一个用例可由多个函数覆盖。Python 注释放在装饰器之前；
函数体字符串或与函数分离的注释不能作为 covered 证据。存量文件的文件头迁移不改变断言，
尚未建立函数级映射的用例仍保持 pending，后续完成对应业务测试时逐项回填。

### 11.2 展开文件与七个维度

一族一文件 `tests/acceptance/<族编号小写>.json`；文件名小写 ASCII，文件内 `family` 和用例 `id` 保留大写。
格式由 `tools/schema/acceptance_case.schema.json` 校验：根字段 `family`、`cases`；每个用例具有：

| 字段 | 约定 |
|---|---|
| `id` | `<族ID>-Cnn`，至少两位流水号；只增不重排 |
| `title` | 描述等价类、分支或边界和预期行为 |
| `dimensions` | 1..7 的非空不重复序号数组 |
| `source` | 研究文件路径及键或中文地址；版本、原件 SHA 的绑定沿用该来源 |
| `expect_source` | `contract`、`oracle:tests/oracles/<路径>` 或 `hand:<独立推导>`；不可来自被测实现 |
| `status` | `covered`、`pending`、`not_applicable`、`blocked` |
| `reason` | 非 covered 必填具体原因 |
| `notes` | 全量范围、约束、例外、版本差异和待核说明 |

先从 requirements.json 的 behavior、numeric_semantics、limits 及有效模块合同取全量范围，
按有效值域等价类 × 来源分支 × 边界展开；剔除不可能组合并记录约束。逐族核对七维：

1. 成功、每种拒绝、取消和部分提交。
2. 最小/最大、0/1、哨兵及整数阶段边界。
3. 字段写入前后、身份与代次变化。
4. 随机调用域、顺序和次数，含拒绝或取消选择。
5. 模拟时间与宿主计时分别核验。
6. 资源/文案外键及真实版本差异。
7. 允许边界的存档、读档和后续继续。

不适用维度单列 not_applicable 用例并说明理由，不静默省略。原版固定数量标明出处，扩展内容另列。
covered 仅表示已有测试函数的明确映射，测试是否通过仍须附实际执行结果；
pending 为尚待测试/映射，blocked 记录具体阻塞，二者均不伪装成覆盖，不因 pending 使 CI 失败。
删除用例应改为 not_applicable 并给原因，保留稳定编号。部分范围之外的族内容显式 pending，不能宣称全族已完成。

### 11.3 生成和检查

运行 `python tools/ci/acc_trace.py --write-doc` 更新 `docs/architecture/acc-trace.md`，禁止手改生成表。
`--root` 可指向隔离夹具，`--output <文件>` 输出 JSON 报告和统计；无 `--output` 输出到标准输出。
CI 的 tools 作业运行 `python tools/ci/acc_trace.py`，同时检查：

1. 族和用例引用均在48族矩阵、13个重点族及展开文件中存在。
2. 所有测试都有文件头或带原因的基础设施标注。
3. covered 必须被测试函数引用，函数引用的用例必须为 covered。
4. 展开文件符合 Schema，编号唯一且属于本族，文件名与族编号小写一致。
5. 生成文档与提交内容一致；排序固定、相同输入输出逐字节相同。

追溯表列出61族的展开状态、各状态数和引用文件数；展开族列到用例/函数，未展开族只列文件引用。
工具只检查一致性，不运行测试，不把结构覆盖、单样本或静态映射当作全族语义或实际平台验收完成。


### M5-A 构造场景的独立自检

这两项不在CI的四个GUT目录中，也不计入业务GUT总数。先设置 `NEWKOUKAI2_DATA=<完整内容包目录>`，使用官方Godot运行：

```
godot --headless --path <仓库目录> -s addons/gut/gut_cmdln.gd -gtest=res://tests/scenarios/setups/test_constructed_save_setup.gd -gexit
godot --headless --path <仓库目录> -s addons/gut/gut_cmdln.gd -gtest=res://tests/scenarios/test_scenario_responses.gd -gexit
```

七条冻结场景逐个设置 `NEWKOUKAI2_SCENARIO=<仓库目录>/tests/scenarios/<场景>.json`，执行 `godot --headless --path <仓库目录> --script res://tests/scenarios/scenario_runner.gd`。也可以让 `NEWKOUKAI2_SCENARIO` 指向 `tests/scenarios/` 目录：同一进程内按文件名顺序依次运行全部场景，逐条打印 `SCENARIO_RESULT <文件> <退出码>`，最后以最差的退出码退出。macOS 上每次启动 Godot 都会抢占前台焦点，本机验证应优先用这种批量方式，并在已导入的检出上设置 `NEWKOUKAI2_SKIP_IMPORT=1`，跳过 `run_tests.sh` 的重复导入。构造场景只允许NPC2实际使用的四字段，结束成功或失败时清理本次创建的隔离user目录；不删除现有玩家存档。未提供真实数据时构造器自检会pending，不可算通过。

## M5-A 实施状态（CONTRACT 16，PR #150）

- 验收追溯（T1）：§11 的标注、展开文件格式（`tests/acceptance/<族>.json`，Schema `tools/schema/acceptance_case.schema.json`）与 `tools/ci/acc_trace.py` 检查已落地，CI tools 作业运行，生成表 `docs/architecture/acc-trace.md`。合并时 214 个测试文件、61 族、10 族展开共 173 例：77 covered、77 pending、19 not_applicable；这是映射统计，不是语义完成率。
- 待改映射（已记入 #152）：`tests/unit/test_world_fleet_writes.gd` 按函数归到 M07 的船只、人物、状态族；`tests/data/test_world_map.gd` 归到 ACC-M01-IMAGE 与航行相关族，不再标 ACC-M05-CITY。
- 冻结场景增至七条（11/652/671/990/807/590/584），构造场景的独立自检见上节。
- 留到后续（#150 评审建议）：C30 测试不改私有字段 `_tables`；`UiScale` 恢复移到 `after_each`。
