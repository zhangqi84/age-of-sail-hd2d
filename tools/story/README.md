# 剧情离线转换（#16 / ST-1）

`convert_snr.py` 是独立入口，`build_content.py --only ...,text,story --verify` 是正式流水线。输入原版和研究目录由参数提供；输出只写指定项目下 data/events 和 build。先生成文案包，再运行 story。

转换流程：SHA 锁定原件 → 独立解码 → 入口可达性 → 路径引用分析 → 命名字段/数组/数值位投影 → 事件图 → Schema 与图校验 → 可选研究逐项对照。研究 nodes/entries/binding CSV 不作为生成输入；转换失败汇总全部错误，不发布事件图。

- decode/inventory/verify：源格式、稳定 ID、文本 ID、独立对照。
- flow/array_lowering/audit：捕获实体引用、覆盖与复制、路径关联、无观察数组位移证明；直接 persons:2C 清单保留原始来源但不推断意义。
- fields/projection：有名属性、位宽、枚举、位域读写。原偏移只用于离线解析，不进入执行表达式。
- compiler：一条原指令一个节点，原 special 保留 native；引用算术转换成命名字段迁移或数组选取。跨入口未知下标必须类型/边界检查，不猜域。compile_human 将内容 key 经唯一 entity_ref 解析成 _id。
- reachability：按执行器口径审计 745 个入口的触发、前置旗标、推进与主线链（#230），输出 tests/oracles/story/reachability.json 与 docs/story/reachability.md：`python -m tools.story.reachability --data <构建 data 目录> --json tests/oracles/story/reachability.json --doc docs/story/reachability.md`。
- schema：机器格式与图校验；人工夹具见 examples/human_event.json。执行器仍属于后续 ST-2/ST-3。

```powershell
python tools/story/convert_snr.py --project <内容输出> --original <原件目录> --research <研究exports目录> --verify
python -m pytest tools/story/tests -q
python -m tools.story.schema
```

详细语义与保守边界见 docs/architecture/story-ops.md；实际验证见 docs/validation/m2-b.md。静态成功不代表游戏运行成功，也不代表历史别名闭包已核完。原件、派生 JSON/图像及本机审计中间文件不得提交。
