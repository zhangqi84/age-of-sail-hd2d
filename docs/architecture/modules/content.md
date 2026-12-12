# K03 内容流水线与静态数据 `tools/`、`core/data/`

## 1. 职责与边界

负责：
- **离线流水线（`tools/`，Python 3）**：从原版文件生成项目自己的内容包 `data/`。图像、地图、字库、文案、数值表、初始状态和音乐都转换成现代格式，并带上稳定 ID。
- **运行时静态数据（`core/data/`）**：`GameData` 加载 `data/` 下的 JSON，提供只读定义类（`PortDef`、`GoodsDef`、`ShipTypeDef`……）。
- **Godot 资源导入**：把图像、TileSet、音频生成 Godot 可直接用的资源（`.png` + `.tres`、`.ogg`），供表现层使用。

不负责：剧情脚本转换（K11 的 `tools/story/`）；文案格式化与语言切换（K04）。

## 2. 需求与研究来源

REQ-M01-IDENTITY、REQ-M01-IMAGE、REQ-M01-MUSIC、REQ-M02-TEXT、REQ-M02-GLYPH、REQ-M02-ALIGNMENT；DEC-AUDIO、DEC-TEXT。

## 3. 拥有的状态

无运行时状态。拥有 `data/` 下全部生成物（剧情事件脚本除外）。

## 4. 离线流水线

统一入口：

```
python tools/build_content.py --project <输出项目根目录> --original <原版目录> --research <研究 exports 目录> [--only <步骤>] [--verify]
```

运行要求 Python 3.11 及以上。`--research` 指研究导出目录（协作机制 §9 表中的“研究导出”），不是研究交付目录。


### 4.1 输出位置

工具**只**写下面三个目录，全部相对 `--project` 给出的仓库根目录；写到其他位置视为缺陷。三个目录都在 `.gitignore` 中，**不入仓库**（私有仓库同样不提交原版素材及其生成物）。

| 目录 | 内容 |
|---|---|
| `build/` | 中间结果（解包成员、缓存），可随时删除 |
| `data/` | 运行时内容包（JSON、PNG、OGG、字库） |
| `game/assets/generated/` | Godot 资源（`.tres` 等） |

### 4.2 步骤

| 步骤 | 输入 | 输出 | 说明 |
|---|---|---|---|
| `ls` | 全部 `.LZW` | `build/members/` | LS10、LS11 容器解包（按文件头签名区分，两者共用目录/字典/回引用算法），校验成员 SHA |
| `images` | 各图像源 | `data/images/<类别>/<文件名>.png` + 清单条目 | 见 4.4 |
| `maps` | PORTMAP、PORTCHIP、CHIP_NO、WORLDMAP | `data/maps/city/<港号>.json`、`data/maps/tilesets/*.png`、`data/maps/world.json` | 城市图块、门、碰撞参数；世界地图可通行性 |
| `font` | 1.PAT、2.PAT | `data/font/original/` | 原版点阵字形（繁体原版字形模式用，DEC-TEXT） |
| `text` | MESSAGE、MENU、ITEM.MES、SNR*.MES、EXE 内嵌文本、图像文字 | `data/text/zh_hant_original.json`、`zh_hant.json`、`zh_hans.json` | 键为 text_id；见 K04 |
| `tables` | 原版数据与研究导出 | `data/tables/*.json` | 结构见[数据契约](../data-schema.md) |
| `initial` | DATA1 第 15 号成员 | `data/initial_state.json` | 结构见数据契约 |
| `music` | D2.MML、FMDRV 音色 | `data/music/track_NN.ogg`、`data/music/index.json` | OPL 模拟离线渲染（DEC-AUDIO），规格见 4.5 |
| `godot` | 以上图像与地图 | `game/assets/generated/` | TileSet、SpriteFrames 等 Godot 资源 |
| `manifest` | 以上全部 | `data/manifest.json` | 稳定 ID → 文件与参数；`DATA_VERSION`（按产出内容计算） |

### 4.2a 多套美术

`data/images/`、`data/maps/tilesets/` 构成 **classic 美术套**。HD-2D 美术套是项目自制资产，放在入库的 `content/art/hd2d/`，与 classic 共用稳定 ID，由 K15 的 `ArtResolver` 按“稳定 ID + 美术套”解析（[HD-2D 技术方案](../hd2d.md) §5）。城市地图导出必须保留每格的图块编号与碰撞元数据，供 HD-2D 场景生成工具使用。

### 4.3 文件命名

- 稳定 ID（如 `dos-zh:MESSAGE.DAT:byte:00002D5F`）**只作为清单和 JSON 里的键**，不直接当文件名。
- 文件名 = 稳定 ID 转小写，把 `[a-z0-9_-]` 以外的每个字符换成 `_`。转换后重名时工具报错退出，不自动加后缀。
- 语言代码在 JSON 内容和 API 中写 `zh_Hans`、`zh_Hant`（BCP 47 风格）；对应的文件名一律小写：`zh_hans.json`、`zh_hant.json`、`zh_hant_original.json`。`TextService` 负责两者的对应。

### 4.4 图像交付格式（K03 → K15）

每个图像资源在 `data/images/` 下交付**两份**，并在清单里写明参数：

| 文件 | 内容 | 用途 |
|---|---|---|
| `<文件名>.png` | RGBA PNG：已按默认调色板上色、已合成遮罩（遮罩处 alpha=0）、已按组合参数拼好 | 表现层直接使用 |
| `<文件名>.idx.png` | 8 位索引色 PNG（原始调色板索引，遮罩另存为调色板外的透明索引） | 需要换调色板的效果（如昼夜、闪烁）与核对 |

清单条目：

```json
{
  "id": "<稳定ID>",
  "file": "images/port/xxx.png",
  "indexed_file": "images/port/xxx.idx.png",
  "size": [64, 32],
  "origin": [0, 0],
  "palette_id": "<默认调色板稳定ID>",
  "mask": "applied",
  "composition": { "source": "<来源成员>", "params": {} },
  "sha256_rgba": "...",
  "sha256_indexed": "..."
}
```

- 调色板选择、遮罩合成、组合参数都遵守研究图像合同；**不**从诊断用灰度图推测配色。
- 正式批量导出前，先用一个受控合成夹具（`tools/tests/fixtures/images/`，人工构造，不含原版素材）验证：生成方的输出被 K15 的加载代码读出后，像素和透明区域与夹具期望一致。这个夹具测试是 T9 的完成标准之一。

### 4.5 音乐（T12 前置）

开工前需要在 T12 的 Issue 中确定：D2.MML、FMDRV 的版本与 SHA、研究音乐合同出处；OPL 模拟器与编码器（及其许可证）；曲目覆盖、循环点、尾音处理、采样率、响度。验收分两层：**事件层**（音符、音色、循环点与研究合同一致）和 **PCM 层**（同一工具版本重复渲染结果一致）；不以 OGG 文件字节一致作为标准。

### 4.6 其他约定

- 只读原版目录；输出可完全由输入重建。
- 每步都支持 `--verify`，对照研究导出的 SHA、尺寸、像素抽样核对。
- 越界或不存在的资源请求不生成假资源，在清单 `exceptions` 中登记。
- CI 只用合成夹具与 `tests/oracles/`（只含数值与 ID 的对照数据）；真实素材的全量核对由持有原版文件的一方在本地执行，并把报告贴进 PR。

## 5. 运行时接口

`GameData` 见[基础契约](../core-contracts.md) §6。定义类示例：

```gdscript
class_name PortDef extends RefCounted
var id: int                    # 0..129
var name: TextRef
var region_id: int
var map_id: int                # 城市地图；100..129 共用 map100
var tileset_id: int
var world_pos: Vector2i
var facilities: PackedInt32Array
var is_supply_port: bool

class_name GoodsDef extends RefCounted
var id: int
var name: TextRef
var base_price: int
var category: int

class_name ShipTypeDef extends RefCounted
var id: int
var name: TextRef
var industry_requirement_factor: int
var base_durability: int
var base_rudder: int
var base_sails: int
var capacity: int
var min_crew: int
var max_crew_tens: int
var cannon_slots: int
var wind_matrix_column: int
var base_price_units: int
func max_crew_count() -> int  # 只读派生：max_crew_tens * 10，出处 ship-types:04
# 材质影响耐久属于规则层；没有证据的 material 默认字段不保留。
```

所有定义类字段名由 T5a 在[数据契约](../data-schema.md)中定稿后再实现。

## 6. 流程

无。

## 7. 事件

无。

## 8. 关键规则约束

- 稳定 ID 用研究的 DOS 主 ID；Windows 旧 ID 只作别名。
- 数值表中的每个数都来自原版，不做“修正”或“平衡”（产品决策：平衡不变）。
- 文案原字节、已核转录、校勘修正、各语言译文分层保存，原字节永远可回溯。

## 9. 子任务

| 子任务 | 内容 | 可并行 |
|---|---|---|
| C-1 | LS10/LS11 解包与成员校验 | 是 |
| C-2 | 图像、调色板、遮罩合成 | C-1 后 |
| C-3 | 城市地图、门、碰撞；世界地图 | C-1 后 |
| C-4 | 原版字库导出与越界字码处理 | 是 |
| C-5 | 文案导出（三个中文层，见 K04） | 是 |
| C-6a | 与 K02 共同定稿数据契约（T5a） | C-1 后 |
| C-6 | 数值表、初始状态 JSON 导出（T5） | C-6a 后 |
| C-7 | 音乐离线渲染 | 是 |
| C-8 | `GameData` 加载与定义类 | C-6 后 |
| C-9 | Godot 资源生成（TileSet、SpriteFrames） | C-2、C-3 后 |

## 10. 测试要求

- 流水线：每类资源与研究导出逐项比对（SHA 或像素）。
- 运行时：清单中每个 ID 都能解析；定义类抽样与研究表一致。
- CI 只跑基于合成夹具的测试。


## M1-A 内容包现状

已实现 ls、tables、initial 注册步骤；initial 同时写 manifest，不需另调尚未实现的 manifest 步骤。
本批实际表为 ports(130)、persons(120)、items(100)、discoveries(100)、ship_types(25)、trade_regions(13)、goods(46)。
生成后先校验 Schema；GameData 再校验文件 SHA、模型结构、枚举、重复身份、动态与静态外键，失败返回 null，不发布部分包。
DATA_VERSION 由输入指纹、字段Schema、导入器与静态表内容共同计算（M1 时的做法，已于 2026-10-17 改为按产出内容计算，见本文末“数据版本”一节）。name_text_id 是稳定定位符，尚未验证 K04 文本表存在性。
地图与剧情接口保持具体返回类型，但本批返回 null 并给出诊断，不能当作已生成资源。
本地实际数据验收入口见 tests/flows/economy/verify_lisbon.gd；它显式补入合成配装，不能视为已完成原版主角初始化。

## M2-A 内容包补充

新增maps、images、font、text、music步骤。包含initial的同次流水线在全部步骤成功后统一收口manifest，覆盖data下JSON/PNG/OGG；不把媒体文件解析为数值表。数据版本绑定规范化LF的导入器/Schema/依赖锁/人工词表及全部来源SHA，媒体文件另有逐项SHA。地图运行时接口和C-9仍留给后续表现接入，不把离线JSON生成冒充场景实现。

无色表视图、M014外部色表和KAO raw-format2组件按 #34 裁决登记例外，build保留索引/掩码/原始组合表示，不能从诊断图制造默认配色。音乐严格离线编译固定版本工具，不成为游戏依赖。复现命令、完整数量、待查边界见 [M2验证记录](../../validation/m2-a.md) 与 [内容构建说明](../../validation/content-build.md)。

## M3-E 内容补充（CONTRACT 11）

- 三份文案 JSON 增加 `name_parts` 索引（原文 NAME：6 国 × 16 对，每半段 13 字节交错；共 96 行），运行时经 `GameData.name_part(nation, candidate, last)` 查询，见[基础契约](../core-contracts.md) §6。索引按原文建立，不受简繁转换与校勘影响；缺索引的旧内容包返回空并诊断，扩展人物不借用原版姓名池。
- `initial_state` 的国家记录增加 `event_port_ids`（7 项，0..255），人物 `charm`、`nav_level`、`battle_level` 域为 0..255；字段说明由 `tools/schema/` 生成到 [data-fields.md](../data-fields.md)。
- 与 M3-D 相比 320 个文件逐字节相同，差异为 initial_state、manifest 与三份文案 JSON；`data_version = m2-d330934f89571ad9aebae008`，逐文件 SHA 见 `docs/validation/m3-e-content.sha256`。

## M4-C 内容补充（CONTRACT 15）

- `manifest` 新增可选布尔字段 `synthetic`（Schema 由 `tools/schema/generate.py` 生成）。CI 合成夹具置 true；`tools/export_game.py` 默认拒绝合成内容，只有显式 `--allow-synthetic` 的测试导出放行。
- `data_version = m2-b9dc9ee0bc09c8d512304d3c`，2068 个文件逐文件 SHA 见 `docs/validation/m4-c-data-sha256.txt`。

## M5-A 内容补充（CONTRACT 16）

- 生成器新增空文件 `data/maps/.gdignore`（与 `images/.gdignore` 一样阻止引擎导入转换）；`manifest.py` 的 `payload_files` 只排除这两个空标记，其他非白名单文件仍报错。导出插件按清单显式带入 `images/` 与 `maps/` 下全部文件。
- 界面文案新增 18 键（简繁各一份，`review: machine`），清单见[基础契约](../core-contracts.md) §10 M5-A。没有新增原版素材。
- `data_version = m2-288a740d30b6b61befc63950`；2069 个文件（2066 个载荷、manifest、两个空标记）逐文件 SHA 见 `docs/validation/m5-a-data-sha256.txt`。内容 `schema_version` 仍为 1。

## M6-A 内容补充（#234，DEC-TEXT-REVIEW）

- `text` 步骤读取 `content/text/review/`：把指纹匹配的 approved 记录合进简体包、`ui/zh_hans.json` 与 `story_modern/zh_hans.json`（条目 `review: approved` 并加 `review_record`），未复核条目保持 `review: machine`；记录格式错误、重复或指向不存在的文本时报错。
- `data/text/index.json` 与构建报告的 `counts.review` 增加复核覆盖统计（总数、approved、machine、stale、批次状态与逐批计数）。
- 本任务未新增任何复核记录，文案内容不变；与 M5-D 的构建相比只有 `text/index.json`、`initial_state.json`（版本号）与 `manifest.json` 不同，`data_version = m2-3089a071774d9725d9f4bd83`。

## 数据版本（2026-10-17 修订，#176）

- `data_version = "m2-" + SHA-256(来源 SHA、全部载荷文件的路径与 SHA、去掉版本字段后的 initial_state、步骤列表)` 的前 24 位，由 `tools/content/manifest.py::content_version` 计算。
- **只由产出内容决定**：导入器源码的格式化、注释、重构，只要不改变产物，版本就不变。`music/index.json` 含有机器编译路径，不参与计算。
- 冻结场景的检查点摘要不包含 `meta.data_version`（`scenario_runner.gd::state_digest`）。版本号不同时运行器只打印 `SCENARIO_DATA_VERSION` 提示，不拒绝运行；内容变化是否影响玩法，由检查点摘要判定。
- 因此冻结场景只在**玩法状态真的改变**时才需要重新确认摘要，届时按评审流程说明原因并重录。

