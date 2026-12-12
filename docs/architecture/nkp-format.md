# 资源包 `.nkp` 格式

状态：已定（2026-11-07，主导通过草案并补充第 8 节分层规则；线 2 执笔）。上层设计见 [asset-packaging.md](asset-packaging.md) 第 5.2、9 节。

## 1. 范围

- `.nkp`（NewKoukai Pack）是运行时资源包的唯一格式：美术、单挑动作、数据表、事件和文本都用它。
- 只用 GDScript 读（P1）。写包和核对用 `tools/pack/`（Python）。
- 不加密（用户 2026-11-07 定方案 C）。整包签名由发布容器层负责（线 4），不在本格式里。
- 单挑动作包（`tools/hd2d/duel_pack.py`）用本格式，见第 7 节；原 `.nkd` 已于 2026-11-08 全部迁完删除。

## 2. 总体布局

整数一律小端。

```
文件头      40 字节，固定
包元数据    meta_length 字节，UTF-8 JSON 对象
数据区      各条目的存储字节，按索引顺序紧密排列，不对齐
索引        index_length 字节，位于 index_offset
```

- 索引放在文件末尾：写包时可以边写数据边记偏移，最后一次写出索引。
- 读包时只读文件头、包元数据和索引；条目按偏移单独读取。

## 3. 文件头（40 字节）

| 偏移 | 类型 | 字段 | 说明 |
|---|---|---|---|
| 0 | 8 字节 | magic | ASCII `NKPACK01` |
| 8 | u32 | version | 格式版本，本版为 `1` |
| 12 | u32 | flags | 保留，必须为 `0` |
| 16 | u32 | entry_count | 条目数 |
| 20 | u32 | meta_length | 包元数据字节数，可为 `0`（视为 `{}`） |
| 24 | u64 | index_offset | 索引起点（从文件开头算） |
| 32 | u32 | index_length | 索引字节数 |
| 36 | u32 | reserved | 必须为 `0` |

读包器遇到下列情况一律拒绝整包：魔数不符、版本不认识、flags 或 reserved 非零、索引越界、文件长度不等于 `index_offset + index_length`。

## 4. 包元数据

紧跟文件头的 UTF-8 JSON 对象，必须有下列键：

| 键 | 说明 |
|---|---|
| `pack` | 包 ID，小写 ASCII，例如 `art.hd2d.ui`、`data.tables`、`duel.joao.attack` |
| `kind` | 包类别：`art`、`frames`、`data`、`events`、`text`、`model`；读包器不依赖它，只给工具和核对用 |
| `root` | 条目挂载的子目录，**相对于包清单 `packs.json` 所在目录**，见第 6、8 节；例如美术包清单在 `content/art/`，`root` 为 `hd2d`；数据包清单在数据目录，`root` 为 `tables`。可为空串 |

- 其余键由各类包自定。例如单挑动作包把 `fps`、`facing`、`frame_list` 等动作头放在这里。
- 每条目的附加信息（帧偏移、钉脚点等）放在包元数据里，不放进二进制索引。

## 5. 索引

`entry_count` 条记录紧密排列，按条目 ID 的 UTF-8 字节序升序，ID 不得重复。

| 类型 | 字段 | 说明 |
|---|---|---|
| u16 | id_length | 条目 ID 的字节数，1..1024 |
| 字节 | id | 条目 ID，UTF-8 |
| u8 | codec | `0` 原样存放；`1` deflate（zlib 流，RFC 1950） |
| u8 | type | 内容类型，见下表 |
| u16 | reserved | 必须为 `0` |
| u64 | offset | 存储字节起点（从文件开头算），必须落在数据区内 |
| u32 | stored_length | 存储字节数 |
| u32 | raw_length | 解压后字节数；codec 为 `0` 时等于 stored_length |
| 32 字节 | sha256 | **解压后**内容的 SHA-256 原始字节 |

内容类型：

| 值 | 类型 | 默认 codec |
|---|---|---|
| 0 | 二进制 | 1 |
| 1 | PNG | 0（本身已压缩） |
| 2 | L8 像素（逐行，每像素 1 字节，宽高见包元数据） | 1 |
| 3 | RGBA8 像素 | 1 |
| 4 | JSON（UTF-8） | 1 |
| 5 | 纯文本（UTF-8） | 1 |
| 6 | glTF 二进制（`.glb`） | 0 |
| 7 | 音频（Ogg、WAV） | 0 |

- 打包工具对 codec 为 `1` 的条目，压缩后不比原文小就改成 `0` 原样存放。读包器两种都要能读。
- 内容（解压后 SHA 与类型）相同的条目共用同一段数据：索引各记一行，偏移相同。重复帧这样去重；读包器不要求各条目的数据互不重叠。
- 条目可以为空（`raw_length` 为 0）。“镜像自某帧”这类引用关系不进索引，放在包元数据里由使用方解释。
- 新增类型只能追加值，不改已有值的含义。读包器遇到不认识的类型照样返回字节，由调用方决定怎么用。

## 6. 条目 ID

- 条目 ID 就是这个资源**打包前的相对路径**，相对于“清单目录/`root`”。例如 `content/art/hd2d/ui/hud/top_bar.png`，清单在 `content/art/`，`root` 为 `hd2d`，ID 是 `ui/hud/top_bar.png`；挂载后的完整路径仍是 `content/art/hd2d/ui/hud/top_bar.png`。
- 字符只允许小写 ASCII 字母、数字和 `_ . / -`。不以 `/` 开头，不含 `..` 和空段。
- 现有的 `index.json`（资源 ID → 相对路径）不用改：`ArtResolver` 先把资源 ID 映射成路径，再到已挂载的包里按路径找，找不到才读散放文件。**调用方用的资源 ID 不变。**
- 同一个 `root` 下的同一个 ID 只能出现在一个基础包里。扩展包和补丁包按挂载顺序覆盖（第 8 节）。

## 7. 单挑动作包

一个角色的一个动作一个包，`content/art/hd2d/duel/<slug>/<state>.nkp`。

- 包元数据：`pack` 为 `duel.<slug>.<state>`，`kind` 为 `frames`，`root` 为该动作目录 `hd2d/duel/<slug>/<state>`（动作包由 `manifest.json` 直接按文件名打开，不进 `packs.json`）；动作头的全部字段放进来（`fps`、`facing`、`height_px`、`loop`、`hit_frame` 等），`frame_list` 每行不带像素摘要（由索引记录）。
- 条目：
  - `palette.rgba`，类型 3（RGBA8），色板，序号 0 为透明；
  - `000.l8`、`001.l8` …，类型 2（L8），逐帧像素，宽高取 `frame_list[i].size`。
- 写包：`tools/hd2d/duel_pack.py migrate` 把逐帧 L8 PNG 打成包、改写 `manifest.json` 并逐帧回读核对；`duel_pack.py check` 核对全部包。
- 迁移记录：2026-11-08 原 `.nkd` 224 个包（10581 帧）经 `from-nkd` 转成 `.nkp`，逐帧逐字节一致后删除 `.nkd`、`from-nkd` 命令与 `ArtResolver` 的 `.nkd` 读取。
- 帧仍是“存压缩字节、播放时逐帧解压”，解压后按索引 SHA 校验。

## 8. 挂载与覆盖

- 运行时由 `PackFiles`（`core/foundation/pack_files.gd`）统一挂载：条目挂到“清单目录/`root`/条目 ID”这个完整路径上。读文件的地方一律经 `PackFiles`：先查已挂载的包，查不到再读散放文件。所以调用方的路径和资源 ID 都不变，打包与否对它们透明。
- 启动时按“基础 → 扩展 → 补丁”的顺序挂载包清单里的包，只读索引。
- 同一完整路径被多个包提供时，**后挂载的生效**。
- 包清单 `packs.json`（与包同目录）：每行 `{"file", "sha256", "size", "pack", "root", "entries", "layer"}`。`sha256` 是整包文件的摘要。发布核对（`--check-art` 等，线 4）核对清单与包文件；运行时不逐包读全文。
- `layer` 分三层，缺省为 `base`。一个清单里按 `base` → `ext` → `patch` 的顺序挂载，同层按清单顺序：

| 层 | 包 ID | 规则 |
|---|---|---|
| `base` | 任意 | 原版与现代基础内容 |
| `ext` | 必须以 `ext_` 开头（[extensibility.md](extensibility.md)） | **只能新增**：任一条目的路径已由已挂载的包或散放文件提供时，整包拒绝挂载并诊断 `pack.ext_override` |
| `patch` | 任意 | 可以覆盖任何已有路径，最后挂载 |

- 扩展包里的美术、文案 ID 仍按 extensibility.md 以包 ID 为前缀；条目路径落在扩展包自己的目录下，天然不与原版冲突。

## 9. 读包器约定（GDScript）

`core/foundation/nkp_reader.gd`（`NkpReader`），另有挂载表 `PackFiles`（`mount_catalog`、`exists`、`read_bytes`、`read_text`、`sha256`、`packed_under`）：

| 方法 | 说明 |
|---|---|
| `open(path) -> bool` | 读文件头、包元数据、索引；任一校验不过返回 false |
| `meta() -> Dictionary` | 包元数据 |
| `has(id) -> bool` | |
| `ids() -> PackedStringArray` | 按索引顺序 |
| `read(id) -> PackedByteArray` | 按偏移读取，需要时解压，校验 SHA；不符返回空 |
| `read_stored(id) -> PackedByteArray` | 只读存储字节，不解压（单挑帧这类播放时才解压的用） |
| `verify(id, raw) -> bool` | 对调用方自己解压的内容校验 SHA |

- `codec_of`、`type_of`、`raw_size`、`sha256_of` 只查索引，不读数据。
- 读包器只持有索引和打开的文件句柄，不缓存条目内容；缓存仍由 `ArtResolver` 现有的缓存负责。
- 读包器放在 `core/`，因为数据表和事件包在无头运行时也要读。

## 10. 打包工具（`tools/pack/`）

### 10.1 通用（`nkp.py`）

| 命令 | 说明 |
|---|---|
| `nkp.py pack <源目录> <输出.nkp> --pack <包 ID> --kind <类别> --root <根>` | 把目录下的文件按相对路径打成一个包 |
| `nkp.py list <包>` | 列出条目 |
| `nkp.py check <包>` | 逐条解压并核对 SHA |
| `nkp.py extract <包> <目录>` | 解出全部条目（评审对比图从这里生成） |

打包结果是确定的：相同输入得到逐字节相同的包（条目按 ID 排序，压缩级别固定为 9，元数据 JSON 按键排序、无多余空白）。这样包入库后，diff 和复验都稳定。

### 10.2 数据目录（`pack_data.py`）

| 命令 | 说明 |
|---|---|
| `pack_data.py pack <数据目录> [--keep-loose]` | `tables`、`events`、`maps`、`images` 各打一个包（`root` 即类别目录），写 `packs.json`，删除已打包的散放文件 |
| `pack_data.py check <数据目录>` | 核对整包 SHA，并逐个核对 `manifest.json` 里由包提供的文件 |
| `pack_data.py unpack <数据目录>` | 解回散放文件（重跑构建步骤前用） |
| `pack_data.py tree <目录> --pack <包 ID>` | 整个目录打成一个包，`root` 为空，条目 ID 即原相对路径（`content/story` 演出元数据用） |

- 不打包：`manifest.json`、`initial_state.json`、`packs.json`，以及 `text`（文本包归线 3）、`music`、`sfx`、`font`、`packs`（扩展包源）。
- `manifest.json` 的路径与 SHA 不变：包内条目的 SHA 就是原文件的 SHA，`GameData` 照旧按路径校验。
- 发布导出排除原版图时，去掉 `images`、`maps` 两个包即可（线 4 导出插件）。
- 实测（main 11-07 数据）：2130 个文件 → 78 个，134 MB → 98 MB，打包约 1 秒。

