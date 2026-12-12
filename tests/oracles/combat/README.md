# M3-D 海战数值对照与来源

这里只提交数值、稳定 ID、SHA 和自有提取器，不含原始字节、反汇编、文案、图片或声音。读取原件与冻结证据，不运行原程序或旧探针。

## 来源锁与范围

| 来源 | SHA256 |
|---|---|
| 中文 MAIN.EXE（主基准） | `5854c3fc79c53e7cdb7c6ed70ed5eb01d251786a886060c6846d468453a499bc` |
| 英文 DOS MAIN.EXE（共同规则参考） | `6a02745af59b9a95918b42c2e5f8fe249a05f2d48bb33a6d54599536cb1a3eeb` |
| Windows KOUKAI2.EXE（冻结两种子观测） | `6c2739bb452178416472a61940ac67f672e7d8e6a1b6f1d8c25d67cafd60beaf` |

研究合同：`exports/combat/dos-v1/rules/` release-v7、`mod10-outcomes/release-v2`、MOD-10:EFFECTIVE:R01–R05。原件与目录按 `docs/inputs/` 的锁校验；Windows共同规则仍标明版本，不改标签为DOS。

| 任务族 | 中文 MAIN 文件偏移（十六进制） | 对照范围 |
|---|---|---|
| ORDERS / FLAGSHIP | 142C6–14459 | R50、严格最大耐久、主角旗舰和物理槽0回退 |
| COEFFICIENTS / UNITS | 14459–14768 | 具名单位投影、每单位抽样、8炮型与距离系数 |
| SUPPORT / NEARBY | 16068–1617E / 1819C–18248 | 原70槽扫描、距离2、主副队优先序 |
| POSITIONS | 1483B–149E3 | 无重试上限、R16对及R8、占位 |
| TERRAIN / COAST | 14005–14222 / 13DCE–14005 | 6×6→48×48、52宽边界、256海岸选择器 |
| 六邻表 / AI16 | 46F56 / 45FE6 | 六组signed16邻格、五入口十六命令分组 |
| 炮型表 | 3DB3C / 3DB4C | 八项WORD射程/强度 |
| 转向 / 移动预算 | 12945–129F9 | 原始航海属性、风权重、BYTE费用、撤销 |
| 炮击 / 白刃 | 12B5E–12D20 | 炮击除后截WORD、白刃乘后截WORD再除 |
| 附损R19 / R7 | 13982 / 139EA | 两表、先前随机不得优化消除 |
| 属性合并 | 12619–126E4 | 主角合并大副/航海长，航海/自身等级保持原值 |
| 视窗 / 玩家移动 | 149E3 / FA0A | 13×12逻辑窗口，兼容命中动画R2消费 |
| 普通终局 | F55E–F5CD | 已有非零结果优先；side0先于side1；只产生2/3/4/5 |
| 战前 / 释放 | 14A9E–14EF9 / AFEB–B0C4 | 对话、逃跑投降、低忠诚、保留实例 |
| 结算 / 外交 | 15DDF–15FDE / 15B84–15DDF | 十结果清算顺序、外交、解散、A2 |
| 俘获 / 剩货提示 | 15238 / 24EF7–24F9C | 先提交后命名，211/219，九WORD合计 |
| 国名数组 | DS08DE，文件3D58D起 | 七项；状态7无已核名称，诊断而不读邻接技能 |

更详细的外部静态核验输出为 `m3-d-init-binding-v2`、`m3-d-commands-binding/final`、`m3-d-outcomes-binding/final`，存于本机研究工具目录，包含原字节的文件不得提交。中文全部绑定经只读批量核对，不声称这些静态核对等价于完整业务运行。

## 仓库文件的证据级别

- `zh_initial_tables.json`：中文256海岸分支数值、稳定ID与函数跨度SHA。
- `zh_tables.json`：直接读取中文八炮型表、六邻signed16表、R19/R7 near跳表及叶节点掩码、AI16 far16分派表。风权重明确为原公式派生，含14229/14236随机调用、1423C乘5、14243除7与14247写入位置；不冒充静态六字节表。已删除手写海岸重复表与对应自证断言；海岸主核验仍由zh_initial_tables.json承担。
- `mixed_terrain.json`：两个独立Python合同算例（42/7），36采样、2496格结果、抽样数、末seed；**不是原指令运行观测**。
- `rng_vectors.json`：冻结 Windows 的4条首轮及4条多轮链（active8/9×seed42/7），只提取 bound/before；value由已核LCG导出，逐次核下一seed。完整原证据SHA写入文件。**它验证随机链，不是完整AI输入/输出回放**。
- GUT合成全回合固定种子重复验证，与上述原观测随机链分别报告，不能互相冒充。

完整AI原版回合对照尚缺同一帧的地图2496字节、风、命令/冲锋/弹药/系数、人物合并属性/经验等初态。已有冻结坐标中部分是回合结束状态，不能当初始化位置。Claude评论6207122196撤销第三种子要求，未因此把缺初态的两种子提升为完整回放。此项如实列入本批未完成验收。

## 复现

```powershell
python tests/oracles/combat/extract_oracles.py --source <中文MAIN.EXE> --evidence-dir <DK2-Rebuild/artifacts/evidence> --output-dir <新空目录>
```

提取器只用Python标准库。输入SHA不符或输出非空即拒绝。三份重建JSON可与仓库文件逐字节比较；`test_source_oracles.gd`读取提取数值验证炮型、附损和六邻实际常量、六种旋转风权重及AI16同目标分组的实际选择器行为；后者验证分组等价，不声称覆盖五个选择器全部语义。另对每条随机链与两个全地图合同算例逐项核验。

已确认版本差异：中文船实例22字节、英文24字节；战斗单位24字节是另一结构。中文海岸mask1/4/32/128均为8C，英文为8B/8B/89/88。R19中文/英文实测均与Windows相同，旧上游文字分组错误不能当版本差异。余货提示中文211/219。


## 评审追加：两种子炮击子链的严格范围

全部八条保留链均没有连续bound `[25,10,5,3]`，不能为满足期望编造一条原观测。提取器改为选择两种子中真实存在的 `[35,5,5,3]`，并要求第三抽gate非0，五段匹配均保存原case ID、draw_index、before/after/value；种子42与7各有覆盖。`test_damage.gd`实际调用DamageRules.cannon_amount及apply_cannon并核对四抽、末seed与伤害后船员/耐久/帆/舵。

测试输入明确为**合成**：crew2、combat_share100、cannons2、firepower1，leader100、battle_level100、swordplay70、own_battle_level10，令炮击伤害为1；于是bound35/5进入炮击公式，非零gate5旁路附损，crew3成为第四抽。输入不代表原版船只、人物或完整战斗初态；只有连续随机段来自原冻结观测。数值damage=1由独立整数计算得出，而非调用待测GDScript生成。完整AI原回合回放仍未完成。

R19表13982的19个WORD与R7表139EA的7个WORD均为CS内near目标，提取器读取叶目标的BYTE立即数；AI16的45FE6是16项`offset,segment`远指针，共64字节，不能误读成16项WORD。六邻46F56读取6×3 signed16，共36字节。复跑须使用新空输出目录，本轮仅更新仓库自有数值zh_tables，不复制原码或冻结证据。
