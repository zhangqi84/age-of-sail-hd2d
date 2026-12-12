# 剧情操作约定（ST-1）

本表记录 DOS 中文版的 69 个已观测操作码和项目事件数据格式。转换器已生成命名字段、文本 ID 与节点图；执行器仍属于后续 ST-2/ST-3，静态转换成功不等于剧情可玩。

## 共同规则

- 数值和有名引用共用剧情槽；写数值覆盖引用，不能套用 Windows 的独立 P/V 槽。
- 原版类型码、字段字节偏移及原始字节仅在导入器与元数据中使用。中间层的 binding_type、field_offset、text_index 必须在发布前消除。
- 一条原指令对应一个节点，分支与顺序不改。F2 为 end，FE 为 jump，special 共 18398 节点保持 native；F4 的空后继按 DOS 合同保留。
- `bound_field` 只在构建中间层出现。最终的 `reference_value` 从捕获实体的命名视图读写，`reference_cases` 按当前字段与整数操作数选择新字段，保留捕获所有者；运行时不计算字节地址。不匹配候选必须诊断失败，不回退成内存访问。唯一例外：引用跨入口携带、又没有匹配分支时，按剧本 `reference_addresses` 表把引用换成原 u16 地址值，当普通数值继续运算；只限表里登记的类别和字段，其他组合报 `story.reference_shift_unmatched`，见[契约 25 #322 引用转原地址](core-contracts.md#322-引用转原地址)。
- BYTE 读入共享槽须零扩展为 WORD；间接 BYTE 写入仍为 BYTE。比较两侧各按自己的宽度读取，然后无符号比较；不能把 WORD 一侧一起截成 BYTE。
- 结构已知而完整业务语义未核的 native 带 semantics=needs-research 和 diagnostic。字段映射失败属于构建错误，两者不能混淆。

## 操作码表

操作数字节均为无符号；两字节立即数按大端读取。D 是目标槽/旗标号，S 是源槽/立即数，目标引用使用 bound_field；角色/实体引用随后由集中 entity_ref 函数生成。

研究出处路径均相对于 `exports/story-code-contract/`，已按仓库 SHA 清单核对。`MOD09:A:*` 是 DOS 中文原码合同；`interpreter-contract.json` 是已继承的 Windows 通用解释规则，表中明确写出数组下标与 opcode 键，不把其中 Windows 地址当 DOS 地址。D0/DC、共享槽宽度与 F4 按 DOS 覆盖；字段/服务的待查边界仍保留。69 行均能定位到实际存在的条目或键，定位核验不等于新增业务语义证明。

|原操作码|项目操作|操作数与位宽|语义摘要|承接服务|研究出处|
|---|---|---|---|---|---|
|`00`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；WORD数值或引用复制|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `00` 位模式）|
|`04`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；WORD数值或引用复制|StoryService|`dos-v1/families/binding/opcode-contracts.json` → `MOD09:A:opcode:04`|
|`05`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；BYTE读取；共享槽目标零扩展为WORD|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `05` 位模式）|
|`0C`|`assign`|D:u8, S:u16be|共享槽/有名字段赋值；WORD数值或引用复制|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `0c` 位模式）|
|`0D`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；BYTE读取；共享槽目标零扩展为WORD|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `0d` 位模式）|
|`0F`|`assign / assign_text`|D:u8, S:u8|共享槽/有名字段赋值；状态选择器或格式化文本拷贝|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `0f` 位模式）；`interpreter-contract.json.state_selectors`（键 `0`..`7`）|
|`10`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；WORD数值或引用复制|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `10` 位模式）|
|`11`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；BYTE读取；共享槽目标零扩展为WORD|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `11` 位模式）|
|`14`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；WORD数值或引用复制|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `14` 位模式）|
|`1C`|`assign`|D:u8, S:u16be|共享槽/有名字段赋值；WORD数值或引用复制|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `1c` 位模式）|
|`1D`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；BYTE读取；共享槽目标零扩展为WORD|StoryService|`dos-v1/families/binding/opcode-contracts.json` → `MOD09:A:opcode:1D`|
|`1F`|`assign / assign_text`|D:u8, S:u8|共享槽/有名字段赋值；状态选择器或格式化文本拷贝|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `1f` 位模式）；`interpreter-contract.json.state_selectors`（键 `0`..`7`）|
|`2C`|`assign`|D:u8, S:u8|共享槽/有名字段赋值；旗标设置|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:assignment-widths.instructions`；`MOD09:A:native:source-selector` / `destination-selector`（opcode `2c` 位模式）|
|`40`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|加；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-contracts.json` → `MOD09:A:opcode:40`|
|`41`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|减；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `41` 的目标/来源/低两位模式）|
|`42`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|乘；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `42` 的目标/来源/低两位模式）|
|`43`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|无符号除；除零写FFFF并诊断；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `43` 的目标/来源/低两位模式）|
|`4C`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|加；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-contracts.json` → `MOD09:A:opcode:4C`|
|`4D`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|减；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `4d` 的目标/来源/低两位模式）|
|`4E`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|乘；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `4e` 的目标/来源/低两位模式）|
|`4F`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|无符号除；除零写FFFF并诊断；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `4f` 的目标/来源/低两位模式）|
|`6C`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|按位或；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `6c` 的目标/来源/低两位模式）|
|`6D`|`arithmetic`|D:u8, S:u8（立即数或槽号）；WORD回绕|按位与；共享槽中若为引用需单独降为有名字段选择，不能作原地址运算|StoryService|`dos-v1/families/binding/opcode-native-evidence.json` → `MOD09:A:native:arithmetic.instructions`（opcode `6d` 的目标/来源/低两位模式）|
|`80`|`if`|D:u8, S:u8, false_target:u16be|无符号等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[26]`（opcode=80，继承通用比较规则）|
|`81`|`if`|D:u8, S:u8, false_target:u16be|无符号不等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[27]`（opcode=81，继承通用比较规则）|
|`82`|`if`|D:u8, S:u8, false_target:u16be|无符号大于等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[28]`（opcode=82，继承通用比较规则）|
|`83`|`if`|D:u8, S:u8, false_target:u16be|无符号小于等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[29]`（opcode=83，继承通用比较规则）|
|`8C`|`if`|D:u8, S:u8, false_target:u16be|无符号等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[30]`（opcode=8c，继承通用比较规则）|
|`8D`|`if`|D:u8, S:u8, false_target:u16be|无符号不等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[31]`（opcode=8d，继承通用比较规则）|
|`8E`|`if`|D:u8, S:u8, false_target:u16be|无符号大于等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[32]`（opcode=8e，继承通用比较规则）|
|`8F`|`if`|D:u8, S:u8, false_target:u16be|无符号小于等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[33]`（opcode=8f，继承通用比较规则）|
|`92`|`if`|D:u8, S:u8, false_target:u16be|无符号大于等于；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[34]`（opcode=92，继承通用比较规则）|
|`AC`|`if`|D:u8, false_target:u16be|旗标等于0；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[35]`（opcode=ac，继承通用比较规则）|
|`AD`|`if`|D:u8, false_target:u16be|旗标等于1；真分支顺序执行，假分支转节点|StoryService|`interpreter-contract.json` → `execution_contract.condition`；`observed_opcode_variants[36]`（opcode=ad，继承通用比较规则）|
|`C0`|`native`|presentation:u8|窗口 n<4 选择或新开：已在栈中只重选，栈未满（最多 2 层）才压栈，栈满仍改当前窗口；n≥4 不生效。发 `story.window{op:open}`（#203）|StoryNativeFlow / StoryWindowStack|`interpreter-contract.json` → `special_operations[0]`（opcode=c0）；`parallel/snr-display-context.md`（43D0E0）|
|`C3`|`native`|无|弹出窗口栈一层：弹出编号非零才恢复底图，零号窗口清文字区；再选下层或置空。空栈只诊断。发 `story.window{op:pop}`（#203）|StoryNativeFlow / StoryWindowStack|`interpreter-contract.json` → `special_operations[1]`（opcode=c3）；`parallel/snr-display-context.md`（43D160）；`parallel/story-portrait-binding-domains-errata.md` §2|
|`C4`|`native`|无|清空窗口栈，当前窗口为空。发 `story.window{op:close_all}`（#203）|StoryNativeFlow / StoryWindowStack|`interpreter-contract.json` → `special_operations[2]`（opcode=c4）；`parallel/snr-display-context.md`（43D1F0）|
|`C7`|`native`|无|显示继续标记并等待输入（`UiPort.wait_continue`）；不清窗口、不清头像；取消结束事件。发 `story.continue_wait`（#203）|StoryNativeFlow / UiPort|`interpreter-contract.json` → `special_operations[4]`（opcode=c7）；`parallel/snr-display-context.md`（4386F0）|
|`C8`|`native`|text_index:u16|格式化当前脚本 MES 文本并追加到当前页（`UiPort.append_text`），**本身不等待**；连续 C8 拼接为同一页（#203）|TextService / UiPort|`interpreter-contract.json` → `special_operations[5]`（opcode=c8）；`parallel/snr-display-context.md`（C8 本身不自动等待）|
|`C9`|`native`|destination_slot:u8, text_index:u16|从 MES 构建选择并写回变量槽|待 M3|`interpreter-contract.json` → `special_operations[6]`（opcode=c9）|
|`CA`|`native`|track:u8|选择音乐；0x15 另有驱动调用，保留可能的等待；dos-v1 music-command|待 M3|`interpreter-contract.json` → `special_operations[7]`（opcode=ca）|
|`CB`|`native`|first_value:u16, second_value:u16, argument:u8|插图：x、y 与成员号；文件为 EVENT(当前主角+1)，全局序号 = 45E3B0 累加基数 + 成员，文件号超出 0..6 时只把基数退为 0。DOS 39 处均为 (112,24)，共 25 种（文件，成员）。发 `story.illustration`（#203）|StoryNativeFlow|`interpreter-contract.json` → `special_operations[8]`（opcode=cb）；`parallel/story-event-resource-findings.md`|
|`CC`|`native`|value:u16|立即 WORD 作 KAO 成员号画入当前窗口；当前窗口为空不画。成员号不是人物 ID，也不代表说话人。发 `story.portrait`（#203）|StoryNativeFlow|`interpreter-contract.json` → `special_operations[9]`（opcode=cc）；`parallel/portrait-resource-consumer-static.md`|
|`CD`|`native`|value_slot:u8|取共享槽执行时的值低 16 位作 KAO 成员号画入当前窗口；槽内不是数值时只诊断。发 `story.portrait`（#203）|StoryNativeFlow|`interpreter-contract.json` → `special_operations[10]`（opcode=cd）；`parallel/portrait-resource-consumer-static.md`|
|`D0`|`native`|destination_slot:u8, binding_type:u8, entity_slot:u8, field_offset:u8|捕获实体槽的低 BYTE，写入同一共享槽的有名引用|StoryService|`dos-v1/families/binding/opcode-contracts.json` → `MOD09:A:opcode:D0-DC`|
|`D1`|`native`|entity_slot:u8|由变量槽选择实体的业务调用；TODO(needs-research)|待 M3|`interpreter-contract.json` → `special_operations[12]`（opcode=d1）|
|`D4`|`native`|text_index:u16|仅格式化 MES 到文本上下文，不显示|TextService|`interpreter-contract.json` → `special_operations[13]`（opcode=d4）|
|`DC`|`native`|destination_slot:u8, binding_type:u8, entity:u8, field_offset:u8|捕获即时实体，写入同一共享槽的有名引用|StoryService|`dos-v1/families/binding/opcode-contracts.json` → `MOD09:A:opcode:D0-DC`|
|`E2`|`native`|goods_slot:u8, amount_slot:u8|装货，同货优先，不写数量槽；frozen_pending异常容量边界保留；TODO(needs-research)|待 M3|`interpreter-contract.json` → `special_operations[15]`（opcode=e2）|
|`E3`|`native`|goods_slot:u8, amount_slot:u8|卸货，数量槽先清零再WORD累加卸后总库存；frozen_pending边界保留；TODO(needs-research)|待 M3|`interpreter-contract.json` → `special_operations[16]`（opcode=e3）|
|`E4`|`native`|value_slot:u8|现金设置；保留 s16 输入转换和上限规则|待 M3|`interpreter-contract.json` → `special_operations[17]`（opcode=e4）|
|`E6`|`native`|value_slot:u8|现金增加；保留 s16 输入转换和上限规则|待 M3|`interpreter-contract.json` → `special_operations[18]`（opcode=e6）|
|`E7`|`native`|value_slot:u8|现金扣除；保留原有符号转换次序|待 M3|`interpreter-contract.json` → `special_operations[19]`（opcode=e7）|
|`E8`|`native`|scenario:u8|脚本战斗入口，返回后读取消耗/结果|待 M3|`interpreter-contract.json` → `special_operations[20]`（opcode=e8）|
|`E9`|`native`|flag:u8|选择成功置位；失败只清该字节从最低位到目标位的前缀|StoryService|`interpreter-contract.json` → `special_operations[21]`（opcode=e9）|
|`EA`|`native`|destination_slot:u8|s32现金除10000向零取整，再u16写槽；frozen_pending版本边界保留；TODO(needs-research)|待 M3|`interpreter-contract.json` → `special_operations[22]`（opcode=ea）|
|`EB`|`native`|destination_slot:u8, upper_bound:u16|剧情随机写槽；上界为零写零且不消费 seed|StoryService|`interpreter-contract.json` → `special_operations[23]`（opcode=eb）|
|`EC`|`native`|value_slot:u8|s16 槽值左移八位写剧情 seed|StoryService|`interpreter-contract.json` → `special_operations[24]`（opcode=ec）|
|`ED`|`native`|destination_slot:u8|剧情 seed 逻辑右移八位并截断为 WORD 写槽|StoryService|`interpreter-contract.json` → `special_operations[25]`（opcode=ed）|
|`EE`|`native`|destination_slot:u8|活动船（flags&0x30==0x10）可用货舱：实例容量 +0x14 减占用，逐船 u16 累加，只读|`FleetService.get_story_free_cargo`（M3-F）|`interpreter-contract.json` → `special_operations[26]`（opcode=ee）|
|`F0`|`native`|无|设置下一节请求并继续，退出时先处理节请求|StoryService|`interpreter-contract.json` → `special_operations[27]`（opcode=f0）|
|`F1`|`native`|无|设置下一章请求并继续；章切换清前四字节旗标|StoryService|`interpreter-contract.json` → `special_operations[28]`（opcode=f1）|
|`F2`|`end`|无|立即终止当前事件|StoryService|`interpreter-contract.json` → `special_operations[29]`（opcode=f2）|
|`F4`|`native`|hero:u8|中文版普通结局：一次存档机会后结局演出并回标题；无普通后继。M3-F：清 CA4 02h/40h（`enabled_option_1/6`），`story.ending` 的 kind 为数字 0..5，终止 VM，不提交延迟 F0/F1；0..5 之外（如 0F）只诊断|StoryService|`interpreter-contract.json` → `special_operations[30]`（opcode=f4）；DOS覆盖：`dos-v1/families/dispatch/endings.json` → `[0..5].terminal_contract = DOS-normal-F4-terminal`|
|`F8`|`native`|无|清返回控制并继续|StoryService|`interpreter-contract.json` → `special_operations[31]`（opcode=f8）|
|`F9`|`native`|ship_type:u8, unused_argument:u8|只传第一个操作数；第二个消耗但不传入业务调用；TODO(needs-research)|待 M3|`interpreter-contract.json` → `special_operations[32]`（opcode=f9）|
|`FA`|`native`|unused_argument:u8, text_index:u16|格式化船名并激活预留船槽|待 M3|`interpreter-contract.json` → `special_operations[33]`（opcode=fa）|
|`FB`|`native`|person:u8（发布为人物实体引用）|有空名册写首FF；满表仍写岗位6/舰队/港口|待 M3|`../people-fleet/dos-v1/families/people/contracts.json` → `MOD07-A:script-join-reuse`（继承Windows已核合同，DOS偏移等价未声明）|
|`FE`|`jump`|target:u16be（发布后改为节点键）|跳到指定节点|StoryService|`interpreter-contract.json` → `special_operations[36]`（opcode=fe）|

## 特殊边界与待查

- `C5`（DOS 原脚本 0 处）不在 69 个已观测操作码中。#204 起转换器按 Windows 43D260 合同把它登记进 `NATIVES` 与 schema，参数名与执行器一致（`presentation:u8`），因此操作码目录为 69 + 1 = 70 项；执行器仅当编号在窗口栈中时切换当前窗口，发 `story.window{op:select}`。
- 窗口栈、头像与插图只发事件，窗口几何、底图像素与头像持久显示由表现层决定（#204 演出层，见 [剧情演出层](../story/presentation-format.md)）。#204 起转换器的 C0/C3/C4/C5/CB/CC/CD 不再带 `semantics=needs-research`（#213 裁定 2），重建数据后执行器不再为这些节点发 `story.needs_research`。
- `CA` 音乐调用已有 dos-v1 `music-command` 合同，不再按不明的单参数业务调用处理；驱动等待与音频设备的状态不假定为纯函数。
- `F9` 第二个操作数消耗但不传入业务调用；不能给它补业务含义。
- `F4` 中文版采用 story.md §7 的结局存档裁决；DOS 英文版没有同样存档路径，版本不能混写。
- 类型 18 为共享殖民地临时文本，重复加载改变同一上下文；类型 19 为商品名称引用单元，绑定不隐式解引用。
- location_bridge_semantic_warning 是一条 83 字符字符串，不是 83 个节点；57 个未配对 DOS 节点仍按 DOS 原件处理。

## 有名数值投影（构建阶段）

`tools/story/projection.py` 以模型字段和命名位域生成数值读写描述；运行时不需要原版记录偏移。布尔值用其位域掩码装配，不能把 `true` 直接当作位值 1；有符号模型数值读回 BYTE/WORD 时仍按原版无符号位模式处理。BYTE 写入 WORD 字段只改低八位，保留其余位。

原版有 25 处从 `persons:31`（十六进制，十进制 49）读取 WORD 后，立即对同一槽执行常量 AND。其高位在下一节点前没有任何业务消费者；构建器记录读取节点、掩码、消费节点，只投影掩码保留的有名字段位。两个节点和边仍然保留，最终执行器不可在中间引入等待、服务调用或用于业务的临时槽观察。证明只接受唯一紧邻后继，不跨过调用、不寻找更远的掩码。其他缺少命名位的读取仍报错。这是数值投影的局部证明，不能替代引用算术与跨入口来源转换。

MOD03 的已核保留要求补入七个 `unresolved_condition_*` 字段；位的意义未知，读写描述保留 `semantics: needs-research` 和诊断文字，最终执行器使用时须经 `Diagnostics.warn` 显示边界。不能据此建立新的业务条件。研究来源是 SHA 锁定的 `state-catalog/dos-v5/fields/units.json`（对应 discoveries:06:0008、items:13:0020/0040/0080、port-NPCs:12:0002/0004/0080）。

## 事件数据格式与执行边界

机器契约见 [event-script.schema.json](schemas/event-script.schema.json)，由 `python -m tools.story.schema` 生成。`validate_script` 另外检查入口/后继悬空、重复入口及执行字段中混入原版偏移。`metadata` 可整个删除，不能影响运行时选择或图结构。节点 ID 是图键，可使用原稳定 ID；不能从其字符串解析原地址。

- `format_version=1`，`script` 是内容标识；`entries` 按原目录顺序保存，必须首个匹配，不重试正文失败的入口；`nodes` 是任意字符串到节点的映射，`successors` 是有序节点键，条件顺序为真、假。
- `trigger.kind` 包含 `town_context`、`sea_day`、`battle_before`、`battle_after`，人工内容可添加新 kind。城镇参数是 `port` 实体和 `activity` 上下文，不是原版类型字节。`town_activity_n` 是暂定稳定活动键，同一键可能由建筑、商会接受或王宫刷新发出，不能按一个选择器值推断唯一业务。通配省略参数；公共/个人通配域由各自分派器遵守原合同，不把公共130和个人100当成实体数量上限。
- `variable` 用命名变量，转换原内容使用 v0..v63；新内容可以用任意名字。`flag` 同样用名字。数值赋值覆盖引用；引用复制保持捕获的实体和当前字段。`state` 只使用已列出的有名状态选择器。
- D0/DC 仍为 `native`，参数为 `target/entity/view`。实体常量由唯一 `entity_ref` 输出 `_id`；动态实体使用同一函数输出捕获变量和低8位截断，绑定后改变输入变量不重选实体。特殊所有者策略沿用 `owner_policy`，不能把当前舰队槽号当作全局 UID。
- `reference_value.cases` 按 `when_fields` 匹配当前视图，用 `field_bits/field_update` 的命名属性装配/拆分位域。带 `needs-research` 的保留位，后续执行器须 `Diagnostics.warn`，不能赋予业务含义。文本用 `field_text`，必须区分文本与名称引用单元。
- `arithmetic.reference_cases` 是离线证明的有限字段迁移，例如名声三个字段、人物连续能力及数组游标。数字仍按原 unsigned WORD 计算；引用只走字段迁移。例外同第 10 行：跨入口携带的引用无匹配分支时，按 `reference_addresses` 换成原 u16 地址值，仅限登记的类别和字段，否则报 `story.reference_shift_unmatched`（[契约 25 #322 引用转原地址](core-contracts.md#322-引用转原地址)）。`[length]` 是命名数组末后游标，不可解引用；原有循环退出仍由原节点完成。不能把字段迁移表反向还原成内存布局。
- 连续同一下标的两个 BYTE 位移仅在无其他入口、无其他前驱、没有中间观察的证明下变成 `capture_array_index` 和 `select_array_element` 两节点；捕获当前下标后选择命名数组，仍保留所有原后继。BYTE 数组是一个选择节点。WORD 下标按32768、BYTE按65536取模，等价保留原16位位移回绕；再检查实际数组长度。不得重新读取已经变化的下标，也不得在两节点之间插入业务观察。
- 跨入口保留输入的完整历史域没有被本转换器证明。上述数组选择必须验证整数类型与实际长度；无效输入诊断失败，不猜有效元素、不消费额外随机数。构建报告逐处登记这一保守边界；不宣称全局别名闭包已完成。
- 紧邻同槽 AND 的过读消除仅使用报告中 `read_mask_proofs`。投影可只装配后继真正保留的位，但后继 AND 节点仍存在；两节点之间不可产生可观察业务动作。
- `say(text_id)`、`choose(options,target)`、`call_service(service,method,args)` 是人工内容的高层操作；原版 special 仍保留 native，不强行归并成这些高层操作。调用服务须由执行器显式白名单注册，不按任意字符串反射调用引擎。

## 人工内容示例

完整示例在 `tools/story/examples/human_event.json`，测试会实际校验 Schema 与图引用。它使用 `example_greeting` 新触发条件，依次问候、选择、条件分支、调用 `EconomyService.add_money`，没有原版偏移、原槽号或原实体数量。示例 text_id 由未来内容包提供，当前只是格式夹具，不作为已有文案发布。

```json
{"op":"call_service","service":"EconomyService","method":"add_money","args":{"delta":100,"source":"example_greeting"},"successors":["done"]}
```

新增实体 key 由 `entity_ref` 验证类别并查询内容包注册表，再输出 `_id`；未知 key 直接报错，不按字符串猜编号。新剧情从 `data/events/index.json` 的脚本清单加载，不固定七份。

## M3-B 执行适配补充

E2/E3 方向与写回分别以 `callee-reconciliation/operations.json` 条目8/9为准，EA以条目11为准；沿用 frozen_pending 的版本/异常边界，运行时对待查节点仍发诊断。FB 使用 `entity_ref("person", ...)`，不读取同编号变量，不改工资/忠诚。审批：#60 评论6199402865。

美元参数按已继承的 `interpreter-contract.json` native_sources 43E1D0：`$dNN` 是当前共享槽 unsigned16 十进制；`$rNN` 必须是字符串引用，type19单元须先显式加载；`$n/$s` 是主角运行时名/姓。名称文本保持 text_id；不递归展开替换值内的美元标记。type18 名称索引由离线转换生成，共享上下文不存档，未重新加载时读取失败。
