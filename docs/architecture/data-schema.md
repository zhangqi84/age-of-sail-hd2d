# 数据契约

`data/` 下 JSON 文件的结构，以及原版字段到模型字段的映射。它是 K03（生成方）与 K02 及各领域（使用方）的共同契约，改动走[接口变更流程](../collaboration/interface-change.md)。

**M1-A 契约候选**：本批次以第 8 节及 [逐字段表](data-fields.md) 为执行版本，由 Claude 随批次 PR 审定。前期草案记录保留作审计；结构以第8节为准，逐字段类型、范围与唯一写入者以生成的 [data-fields.md](data-fields.md) 为唯一权威。

**T5a 草案进度（2026-10-15）**：已完成来源继承链核对与基础字段范围清点。
下列清单是待映射范围，不代表模型字段、合法范围或 Schema 已获批准。

## 1. 定稿时必须写出的内容

| 部分 | 内容 |
|---|---|
| 字段映射表 | 每个原版字段 → 模型类与字段名、类型、合法范围、单位、初值来源、研究出处；被拆分的位字段逐位列出 |
| 逐字段写入者 | 每个模型字段的唯一写入领域；其他领域需改动时调用的服务方法 |
| 引用 | 每个引用字段指向的实体类别、`_id` 或 `_uid`、“空引用”的表示（统一为 -1） |
| uid 初始化 | 可重用实体在新游戏中的 `uid` 生成规则（类别基数 + slot）与 `next_uid` 初值 |
| JSON Schema | `tools/schema/*.schema.json`：`initial_state`、各 `tables/*`、`manifest`；生成方输出前校验，使用方测试中校验 |
| 定义类 | `PortDef`、`GoodsDef`、`ShipTypeDef` 等的最终字段 |

## 2. 通用规则

- 键名用小写蛇形英文，与模型字段同名。
- 数值一律整数；不能用浮点表示原版整数。
- 枚举用小写字符串（如 `"post": "captain"`），枚举值清单写在本文档。
- 布尔用 `true/false`，不用 0/1。
- 文案字段存 text_id 字符串，不存文字本身。
- 每个文件顶层带 `"schema": "<名称>"`、`"schema_version": <整数>`。

## 3. 文件清单（待定稿）

| 文件 | 内容 | 使用方 |
|---|---|---|
| `data/initial_state.json` | 新游戏初始状态，结构与 `GameState.to_dict()` 相同 | K02 |
| `data/tables/ports.json` | `PortDef` | 全部 |
| `data/tables/goods.json` | `GoodsDef` | K08 |
| `data/tables/ship_types.json` | `ShipTypeDef` | K08、K09、K12 |
| `data/tables/items.json` | `ItemDef` | K08、K09 |
| `data/tables/persons.json` | `PersonDef` | K09 |
| `data/tables/discoveries.json` | `DiscoveryDef` | K10 |
| `data/tables/ending_sequences.json` | 原END文本引用、路线/历史/175D顺序与布局（不含原文） | K13、K15 |
| `data/tables/*.json` | 其他原版数值表 | 各领域 |
| `data/manifest.json` | 资源清单，见 [K03](modules/content.md) §4 | K03、K15 |

## 4. 研究来源与映射验收（草案）

### 4.1 来源优先级

1. 基础字段稳定 ID 与记录跨度来自 `state-catalog/dos-v1/fields.json`，
   SHA256 为 `0a856d4fe60fcceacd038c4e0ccf288a431930ad5a1504fb35b07e28518f2447`。
2. 按 `state-catalog/dos-v6/index.json` 的继承关系读取 dos-v1 至 dos-v5，
   再应用 dos-v6 的覆盖结论；不能只按 v1 的 `status` 决定是否建模。
   同时使用 index 指定的 `time-catalog/dos-v2`、`city-navigation/dos-v2`。
3. [研究缺口补充排查](../research-gap-closure-2026-10-15.md) 对废位、填充与惰性位的
   明确结论优先于早期“未知、保留原始字节”的研究阶段建议；逐项保留不建模的出处。
4. 新游戏初值来自已核对的 DATA1 第 15 号成员及生命周期合同。
   **初始样本的最小值、最大值不能当作运行时合法范围**；范围需要字段或业务规则证据。

2026-10-15 按 `docs/inputs/research-exports.sha256` 逐文件核对以上状态目录六版及
两份依赖目录，共 514 份，缺失或 SHA 差异为 0。核对只证明材料身份，未替代字段语义审核。
原版及证据保持只读，本文不包含原版初始数据。

### 4.2 基础字段覆盖清单

定义类只保存静态数据。PersonDef、PortDef、ItemDef、DiscoveryDef 的动态字段（如fleet_uid、loyalty、visited、equipped）只放 initial_state，不在静态表复制状态真相。

| 研究记录族 | fields.json 记录数 | 待确定的输出归属 |
|---|---:|---|
| countries | 11 | NationState；静态/动态拆分逐字段确定 |
| discoveries | 5 | DiscoveryDef 与 DiscoveryState |
| fleets | 106 | Fleet；控制位逐位拆分 |
| items | 5 | ItemDef 与 ItemState |
| money-player-identity | 4 | PlayerState |
| notables | 6 | Notable |
| persons | 23 | PersonDef 与 Person |
| player-party-inventory | 5 | PartyState；伙伴与物品引用 |
| port-economy | 16 | PortState 的经济字段 |
| port-locations | 5 | PortDef 的静态位置与 PortLocation 动态状态 |
| port-NPCs | 5 | PubNpc；年龄与其他字段分开指定写入者 |
| protagonist-fame | 6 | HeroFame |
| region-aux | 2 | 依据覆盖合同确定，不以辅助区名称猜用途 |
| regions | 4 | TradeRegionDef；13条贸易区域表 |
| reserve-ship-slots | 8 | 船只槽位关系；需与库存/实例区分 |
| ship-instances | 6 | Ship |
| ship-inventory | 20 | ShipInventory；独立库存身份，通过所属FleetShip槽的shipID关联Ship |
| ship-types | 10 | ShipTypeDef |
| **合计** | **247** | **18 个记录族，尚未完成逐字段映射** |

最终映射以 `field_id` 为键，每项必须登记模型字段或不建模理由；位字段按掩码拆项。
以上 247 项不是全部运行时状态：前缀日期、设置、DailyState、VoyageControl、剧情变量、
随机状态及生命周期派生身份还需按各自合同补充清单，不能因为不在 fields.json 中而遗漏。

### 4.3 本草案尚未完成

- 各字段的最终英文名、类型、范围、单位、唯一写入者与引用目标。
- 动态实体 uid 类别基数、初始 next_uid 与空槽策略。
- 枚举及位标志的完整取值表。
- initial_state、各静态表与 manifest 的 JSON Schema 和手写最小样例校验。
- 模型清单与基础契约 §5 中 GameState 容器字段的一致性审核。

## 5. 人物标量字段映射（首批草案，待审定）

本表字段 ID 的共同前缀为 `MOD03:DOS-CH:FIELD:persons:`；写入领域统一为 K09，
依据 `modules/model.md` 的 Person 写入权。其他模块不得直接写这些字段。
初始值统一由 DATA1 第 15 号成员中人物记录对应字段读取，不从 EXE 地址硬编码。
以下范围来自字段合同的 notes/type，绝不使用 `initial_observed_range` 推导限制。
其中共同能力规则复用字段目录已接受的 Windows 原码证据与 DOS 字节映射，
不将这部分标成新完成的 DOS 原码核验。

| ID 后缀 | 模型字段 | 类型与范围 | 单位或语义 | 写入者 |
|---|---|---|---|---|
| 1C | Person.leadership | int，0..100 | 统率能力点 | K09 |
| 1D | Person.seamanship | int，0..100 | 航海能力点 | K09 |
| 1E | Person.knowledge | int，0..100 | 知识能力点 | K09 |
| 1F | Person.intuition | int，0..100 | 直感能力点 | K09 |
| 20 | Person.courage | int，0..100 | 勇气能力点 | K09 |
| 21 | Person.swordplay | int，0..100 | 剑技能力点 | K09 |
| 22 | Person.charm | int，0..100 | 魅力能力点 | K09 |
| 23 | Person.luck | int，0..100 | 幸运能力点 | K09 |
| 24 | Person.nav_level | int，0..100 | 航海等级 | K09 |
| 25 | Person.battle_level | int，0..100 | 战斗等级 | K09 |
| 26 | Person.nav_exp | int，-32768..32767 | 原 s16 经验；保留带符号比较与回绕 | K09 |
| 28 | Person.battle_exp | int，-32768..32767 | 原 s16 经验；保留带符号比较与回绕 | K09 |
| 2A | Person.age | int，0..255（表示范围） | 年龄；更窄正常域未在本表确认 | K09 |
| 2B | Person.loyalty | int，0..100 | 忠诚/招募前好感，共用原字段 | K09 |
| 2C | Person.fleet_link、Person.fleet_uid | FleetLink 枚举与 int | 三态映射见下文；非 FLEET 的 uid 为 -1 | K09 |
| 2D | Person.port_id | int，-1 或 0..129 | 固定港口 ID；FF→-1 | K09 |
| 2E | Person.post | 枚举，见下表 | 不存原数值哨兵 | K09 |

`nav_exp` 和 `battle_exp` 的范围是原合同明确的 s16 表示，不擅自夹为非负经验。
按 Issue #9 评论 6186265587 的建模裁决，将原字段拆成三态与引用：

| 原值 | fleet_link / 枚举 | fleet_uid |
|---|---|---|
| 0..69 | fleet / FLEET | 通过初态 slot→uid 表或运行时对象查找得到的 Fleet.uid |
| FF | none / NONE | -1 |
| FE | reserved_fe / RESERVED_FE | -1 |

不得制造 slot=254 的舰队，也不得把 RESERVED_FE 合并为 NONE。
原程序“== FF”只对应 NONE；原区间判断“>=46”包含 RESERVED_FE。
出处：MAIN 1FEA:8984、8C4E、A838 与 2FD9:6270、8CEB 一带的等值比较；
1FEA:8EBE–8ED9、2FD9:62C4–62CE、8D5F–8D69 的区间比较（Claude 在上述评论核验）。
初态人物69–78为FE，但业务命名与剧情写入仍待研究，不推断为“尚未登场”。
Schema 只能检查三态与 uid 的结构一致性；FLEET 引用是否存在必须由状态级校验器检查。

`tools/schema/person-fleet-link.schema.json` 是此局部关系的可复用 Schema，
不是完整 Person 或 initial_state Schema；其 `$defs/person_fleet_link` 可被最终人物结构引用。

岗位枚举是原值的直接映射，不改变岗位规则：

| 原值 | JSON / 枚举名 | 含义 |
|---:|---|---|
| 0 | unemployed / UNEMPLOYED | 未雇用 |
| 1 | admiral / ADMIRAL | 提督 |
| 2 | captain / CAPTAIN | 船长 |
| 3 | first_mate / FIRST_MATE | 副长 |
| 4 | accountant / ACCOUNTANT | 主计长 |
| 5 | chief_navigator / CHIEF_NAVIGATOR | 主席航海士 |
| 6 | unassigned / UNASSIGNED | 已雇用未分工 |

此表只覆盖人物族 17 条标量/引用字段；姓名、头像和三个标志字节尚未完成拆分，
不据此生成完整 Person Schema。人物技能字节 30 的 E0 掩码按补充排查不建模，
低五位仍须补齐技能名与映射，不以“其余位”或裸整数掩码替代有名字段。

## 6. 船型定义字段映射（草案）

共同字段 ID 前缀为 `MOD03:DOS-CH:FIELD:ship-types:`，出处为 §4 锁定的字段目录。
这些字段属于只读 ShipTypeDef，由 K03 导出，运行时没有业务写入者。
范围先使用合同给出的 u8/s16 表示域，不用初态观测范围收窄。

| ID 后缀 | 定义字段草案 | 类型与表示范围 | 原单位及用途 |
|---|---|---|---|
| 00 | industry_requirement_factor | int，0..255 | 工业门槛因子；比较时乘10，不把原值误作实际工业门槛 |
| 01 | base_durability | int，0..255 | 基础耐久；材质乘数/10在规则层计算 |
| 02 | base_rudder | int，0..255 | 基础舵性能 |
| 03 | base_sails | int，0..255 | 基础帆性能 |
| 04 | max_crew_tens | int，0..255 | 最大船员容量的十分之一；规则使用时乘10 |
| 05 | min_crew | int，0..255 | 最小船员舱与操船基数 |
| 06 | capacity | int，-32768..32767 | 原s16总舱容；正常值域需由规则合同继续核对 |
| 08 | cannon_slots | int，0..255 | 最大炮位 |
| 09 | wind_matrix_column | int，0..7 | 风向性能矩阵列；不猜帆型名称枚举 |
| 0A | base_price_units | int，-32768..32767 | 基本船价单位；报价另乘行情与10，不直接等于金币 |

PR #25 评论6186385669已批准以上原单位命名，并授权同步K03示例。
定义类保持原单位存储；只读派生方法 `max_crew_count() -> int` 返回 `max_crew_tens * 10`，
出处为 ship-types:04。材质影响耐久等规则不放进派生方法。
示例中的 `material` 没有对应证据，已删除，不生成假默认值。

船型表草案结构为 `schema="ship_types"`、`schema_version=1`、`entries` 数组。
每条以 `id` 为稳定船型号，`name_text_id` 为文案ID，再加上本表十个原单位字段。
`tools/schema/ship-types.schema.json` 检查结构、表示范围及未知键；
ID唯一性、完整船型数与name_text_id引用存在性留给内容包级校验，不能由局部Schema假称已核。

## 7. Schema 验证进度

依赖按 Issue #9 批准固定于 `tools/requirements.txt`，仅用于离线校验。
运行 `python -m pytest tools/schema -q` 可执行当前的手写合成样例。
`person-fleet-link.schema.json` 已通过 Draft 2020-12 元模式检查和三种合法状态、
缺失字段、错误类型、状态与 uid 不一致等反例测试，共14项。
此结果仅覆盖人物舰队链接局部约束，不代表人物完整结构、跨实体引用或全量初态验收。

## 8. M1-A 执行契约

字段、范围、原偏移、逐字段唯一写入者见 [data-fields.md](data-fields.md)；
247 个研究父字段的全部去向见 [data-field-coverage.json](data-field-coverage.json)。
生成声明为 `tools/schema/model_contract.py`，Schema 由 `python -m tools.schema.generate` 重建。
全部数值保持原单位；浮点仅在 JSON 输入验证边界用于判断是否为整数，不用于规则计算。

### 结构与身份

- `initial_state.json` 包含 `schema=initial_state`、`schema_version=1`、单例 player/party/calendar/daily/voyage/settings/world/story、模型集合、rng、meta。
- 资金是 PlayerState.money 的 u32 表示；银行保持有符号百金与余数两个字段。
- 固定实体 id 等于原序号，限制在各自数量范围并校验完整集合；可重用实体 slot 限制在容量范围，集合长度不超过容量。
- 初态中实际存在的实体采用确定类别基数加slot：fleets=1000、ships=2000、inventories=3000、舰队船槽=4000+fleet_slot*10+slot、备用船槽=5000+slot。原FF空槽不导出为实体、不分配uid；next_uid按实际存在实体最大uid加1计算，后续单调分配。上述基数为现代身份方案，不声称是原版数值。
- 船只实例区的 40..64 是共享模板，仍以确定的 uid 查找；不能把这些记录当可出售的玩家独立船。K09 新建实际船时须复制模板并分配新 uid。
- 库存逻辑槽i关联对应FleetShip槽内记录的shipID，再解析为Ship.uid；不得假定ShipInventory[i]对应Ship[i]。
- 船员、耐久等属于 FleetShip（舰队船槽或备用船槽），Ship 保存船名、型号、材质和舱容；ShipInventory 保存独立供应、货槽与船长。保持三者区别，不把同一船模板的多个 NPC 船槽合成一条船。
- 空外键统一 -1；人物 FE 为 reserved_fe/-1，FF 为 none/-1。船库存的船长字节拆成 captain_id 或 delivery_port_id，不将订单港口当人物。
- JSON 枚举使用小写字符串，具体合法值见字段表与 Schema。不可将原初值的最小/最大值当有效范围。

### 依据研究修正的示意字段

- regions 是 13 条贸易区域价格表，输出 trade_regions；不再称天气 RegionState。天气归 VoyageControl。
- region-aux 是三条二手船库存缓存 UsedShipStock，尾部保留字不建模。
- protagonist-fame:0C 是对海盗的第七项关系，不是国籍。依据固定上游 friendship 的七国关系合同及中文版模板 0x125A 各条 +06..+0C；国籍由 Person.nation_id 表达。
- GoodsDef 无统一 base_price；价格来自地区买卖表或港口特产表。类别阈值是中文版 DS0784 的十字节，读取指令 MAIN 文件2962D（38848407），阈值 6/10/17/21/26/31/33/36/40/46，与英文 29E94 的共同选择规则一致。
- PortDef 本批只交付静态位置与名称；港口动态状态只放initial_state。地图、设施和tileset由后续资源批次补充，不造默认资源。

### 初态与完整性

只读取 DATA1 M015（32117 字节），与生命周期 SHA 及研究全部记录原字节逐条核对。
模板不是主角确认后的可玩新游戏：模板现金为 0、队伍为空，国家行会收益也尚未经过正常初始化。
因此 1952/788/1340/352/782/868/1013 不能冒充模板中已有值。
`new_game(data, hero)` 装载模板，保留 hero 参数于 meta；不擅自执行 K13 的确认主角及重算缓存流程。
main/story 种子0/1为本批显式占位与可复现测试输入，未获得原版初始化种子出处；保留 TODO(needs-research)，后续由K13接入实际初始化。

输出前 Schema 校验；包清单列出全部 JSON 的 SHA。加载失败返回 null 并记录诊断。
GameData只校验内容包Schema、静态表结构与自身关系，不依赖K02。生成的ContentSpecs位于core/data/content_specs.gd，由tools/schema/model_contract.py声明生成纯Schema。
GameState.from_dict负责模型字段、范围、枚举、集合尺寸、id/slot边界、重复身份、悬空动态引用和next_uid；new_game绑定GameData后再校验模型到静态表的引用。
通过完整校验后才发布新对象。静态定义返回只读字段和数组副本，初态/table 返回深副本。

### 待查清单与不建模部分

- 人物 FE 的业务意义仍待查；保留独立状态，不猜作未出生或未分配。
- Notable 契约条件、Fleet 状态条件、Ship 航行条件、FleetShip 设备条件、DailyState 动作条件和 SessionSettings 选项的部分业务名字尚未统一；保留逐条件布尔，不驱动新行为。相关规则接入时写 TODO(needs-research) 和诊断。
- StoryState 本批只保留模板数字值与旗标，不建立原版字节码解释器。K11 转换后的引用类型及变量用途随后接入。
- 已确认废位/填充、DOS 窗口描述与相机绘制缓存不建模；图表已探索位仍以布尔数组保留。
- 名称只输出 text_id，不复制原文。船型暂用稳定实体键 ship_type:N，K04 负责语言映射。
- 本清单区分表示覆盖与语义闭合，247 个父字段均有去向不代表所有条件的业务名已核清。


### M1-A 补充核验

- WorldState 额外保存十条事件坐标的 event_x/event_y/event_types 与替换游标；依据缺口补充中的 DS1012–1044。坐标交错步长只存在于导入器，运行时使用有名数组。
- Person.nation_id 保留persons:31低四位0..15表示，兼有合成头像bank选择，不是nations外键。初态120条样本核对与运行时表示范围须分别记录，不能用初态观测值收窄合法域。
- Schema的 allOf 条件也在运行时校验，RESERVED_FE 不允许悬挂舰队uid。
- 模板和静态表经真实中文版全量导入、GameData加载、GameState往返核验；这不等于完整游戏初始化或全部字段语义已闭合。
- 旧 §7 的14项为局部Schema建立时的历史结果；最终批次验证统一见验证报告。


### 唯一写入权与保留位裁决（PR #29）

- 逐字段拥有者只认 [data-fields.md](data-fields.md)，模块说明仅为概览。Fleet按字段划分；ShipInventory全部归K09，K08经FleetCargoService装卸，航行补给日耗经K09。
- DailyState原位0x01/0x02/0x40归K08，0x80暂归K10，业务名待核；K05调用owner.reset_daily()，不直接清位。days_at_sea归K05，world.current_port_id归K13。
- coverage每个父字段及各位均写明保留或不建模理由与出处。countries关系矩阵0x40/0x80无废位证据，按中性布尔保留；不得沿用批量相同的笼统不建模理由。
- ShipInventory.captain_id与delivery_port_id互斥；PubNpc调查字段FF以-1表达。已核的废位/填充继续按逐项证据不建模。


## M2-A #30 引用与唯一归属补充

PR #29 合并裁决生效：原码 writer 已确认的属性只在动态模型，无 writer 的属性只在定义表；逐字段以 data-fields.md 为准。尤其港口名称有剧情写入者，不能与坐标一并归为静态。PersonDef 目前只保留身份键。

人物 fleet_link 增加 dangling（与 reserved_fe 独立），fleet_uid=-1，并由 raw_fleet_index 保留源字节。FleetShip 使用 ship_link=ship/dangling，后者 ship_uid=-1，raw_ship_index 保留原值；不丢弃悬空船槽，也不据此创建不存在的库存。manifest.exceptions 逐处登记实体、字段和原值；该类已登记例外不是校验失败，运行时仍有诊断。原版对此的业务行为待查，不推断。


## M2-A 地图

city-map.schema.json：130港各一份，96×96逐格tile；collision_meta四字节原值，门按0..11原顺序保存，FF/FF和00/00不擅自删除。building_id对应设施分派，码头选择并不等价直接出海。
world-map.schema.json：三份720×1080原生part，共2160×1080；每部分保留360×540元图块及最终terrain，passable表示单格tile<0x34。舰队2×2足迹、发现状态和动态行为由后续领域服务处理；不把可见性硬编码进静态地形。
默认城市图块图集为日间正常色表，另保留完整昼夜色表。索引采用研究的高位面优先表示，必须搭配对应反位序色表，不得直接套物理DAC顺序。

## 9. M3-0 内容包结构（#42 / #44）

在第8节模型之上，通用实体集合取消固定长度与原版 ID 上界；原版完整性独立校验。`tools/schema/pack.schema.json` 定义包头，包文件路径/SHA、依赖版本、ID区间与登记必须一致。扩展表和初态只新增；原交易区只接受本包新商品的 sell_prices 追加项。

静态六类定义新增 key；items 新增 permit_nation_id；trade_regions 的 sell_prices 从46个整数变成按 goods_id 排序的对象数组。原版二进制解码、价格数值与迭代顺序不变。动态原版初态结构不变，仅 data_version 更新；rng.ext 与 meta.content_packs 为新游戏写入的可选兼容字段。详见[扩展实施细节](extensibility.md#10-m3-0-执行细节44-裁决)。

包目录中的 initial_state.json 是片段，没有完整状态头；tables 使用 schema/schema_version/entries，针对既有区域的条目只带 id 与 sell_prices。两语言文案是 text_id→文本的映射，服务调用仅允许已登记签名，不允许任意美术文件。数据源与运行时持久字段的位宽区别以新生成的 data-fields.md 为准。
