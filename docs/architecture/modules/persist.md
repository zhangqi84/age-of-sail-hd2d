# K14 存档 `core/persist/`

## 1. 职责与边界

负责：存档文件的写入、读取、校验、列表、版本迁移；手动存档槽、自动存档槽、结局存档；应用偏好文件（`AppSettings`，与存档分开）。

不负责：何时可以存档（K13 决定入口）；状态内容（K02 序列化）。

## 2. 需求与研究来源

REQ-M12-LEGACY、REQ-M12-RESTORE、REQ-M12-F4；MOD-12:EFFECTIVE:R01–R06；DEC-SAVE-POINT。

当前版本：游戏存档 `SaveData.SAVE_VERSION = 2`，规则版本 `1`；本机偏好 `AppSettings.SETTINGS_VERSION = 4`。下文各历史批次的版本说明保留时点，现行自动槽与偏好规则见末尾 M5-B 补充。

原版存档格式（10 槽、151 字节头、中文主体 32116 字节等）**不沿用**，新存档为 JSON。原版的“只看标签首字节判断有无存档”“短读残留旧字节”等属于原版 I/O 机制，不复制。

## 3. 拥有的状态

`user://saves/` 下的存档文件；`user://settings/` 下的应用偏好文件（`settings.json` 及备份）。

## 4. 文件与格式

存档文件经[平台服务](../platforms.md) §4 的 `SaveBackend` 读写，下表的名字是逻辑名；四个主要平台都落在 `user://saves/`。

| 逻辑名 | 内容 |
|---|---|
| `suspend` | 系统挂起时的保护存档，成功采用后由K13删除；PS-5已接入，保护点与删除时机见平台文档 §5 |
| `slot_01` … `slot_10` | 手动存档，10 个，与原版槽数一致 |
| `auto_1`、`auto_2`、`auto_3` | 进港自动存档三槽；由 `SaveStore.AUTO_SLOTS` 声明顺序，实际为各槽 `.json` 文件 |
| 旧 `auto` | 只作为单自动档兼容输入，不在正常槽表/列表；按 M5-B 迁移到 `auto_1` |
| 旧 `auto.bak` | 迁移后永久保留的孤立备份，不显示、不从它恢复自动档（批准6230864539） |
| `user://saves/*.bak` | 每个槽保留上一版本 |
| `settings`（独立后端实例，目录 `user://settings`） | 应用偏好，落在 `user://settings/settings.json`，上一版本为 `settings.bak`；字段见下文 M3-F 补充 |
| `story_gallery`（独立后端实例，目录 `user://settings`） | 回想画廊解锁记录（#220），落在 `user://settings/story_gallery.json`，上一版本为 `story_gallery.bak`；见下文 M5-D 补充 |

存档内容见[基础契约](../core-contracts.md) §10 的 `SaveData`，另带列表显示用的摘要（主角、日期、所在港、游戏时长）。

原版存档主体中的五项设置（MOD-13:EFFECTIVE:R04）属于游戏状态，放在 `GameState.settings`（`SessionSettings`）里随存档保存，与原版一致；不放进应用偏好。注意 `SessionSettings.text_delay` 对应 CA5 记录偏移 0x01（DS:CA5），是 ESC W 计时系数，不是文字速度。

## 5. 对外接口

```gdscript
class_name SaveStore extends RefCounted
func _init(backend: SaveBackend, data: GameData = null, events: EventBus = null, migrations: SaveMigrations = null) -> void
func save(slot: String, data: SaveData) -> Error
	# 序列化 → 经 backend.write_atomic 原子写入；保留上一版本为 <槽>.bak
func load(slot: String) -> SaveLoadResult
	# 读入 → JSON 解析 → 版本检查与迁移 → GameState.from_dict 校验；任何一步失败都返回错误，不改变当前游戏
func list() -> Array[SaveSlotInfo]
func list_status() -> Array[SaveSlotStatus]
func next_auto_slot() -> String
func latest_auto_status() -> SaveSlotStatus   # 无有效自动档返回null
func migrate_legacy_auto() -> Error
func delete(slot: String) -> Error

class_name SaveMigrations extends RefCounted
func register(from_version: int, migration: Callable) -> bool
func migrate(d: Dictionary, from_version: int) -> Dictionary   # 每升一次 SAVE_VERSION 加一个迁移函数

class_name AppSettings extends RefCounted   # M3-F 实装，签名见 core-contracts §10
func _init(backend: SaveBackend, migrations: AppSettingsMigrations = null) -> void
static func defaults() -> Dictionary
func load_settings() -> Dictionary
func save_settings(document: Dictionary) -> Error
```

## 6. 流程

无（入口流程在 K13）。

## 7. 事件

`persist.saved(slot)`、`persist.load_failed(slot, reason)`。

## 8. 关键规则约束

- 读档成功后从保存的日期继续，不额外推进时间（MOD-12:EFFECTIVE:R04，K05 `on_load_resume`）。
- 结局存档：中文版六个普通结局先给存档机会，取消继续结局（R05）；爵位到顶也有保存机会。退休按用户批准6230592924现代增补一次手动槽保存机会，原MESSAGE1016照常显示，随后进入生涯结束画面并回标题。
- `RULES_VERSION` 或 `DATA_VERSION` 与存档不一致时照常读取但写诊断；`SAVE_VERSION` 更新时必须提供迁移。
- 导入原版 DOS 存档不在当前范围；如以后需要，作为 `tools/` 下的独立转换工具。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| PS-1 | `SaveStore` 写入、读取、校验、备份 |
| PS-2 | 槽列表与摘要 |
| PS-3 | 版本迁移框架 |
| PS-4 | 应用偏好 |
| PS-5 | 挂起存档业务（决策已确认，依赖K13恢复入口） |

## 10. 测试要求

- ACC-M12-RESTORE、ACC-M12-F4、ACC-X-SAVE-RECOVER。
- 写入中途失败（用测试后端模拟）不损坏原存档；损坏文件读档失败且当前游戏不变。
- 后端配额不足时返回错误并提示，不写半个文件。

## M3-A 实施补充

- SaveBackend 抽象类在 `core/persist/`，user:// 实现在 `game/platform/user_dir_save_backend.gd`。写临时文件并flush，备份旧主文件到 `<slot>.bak` 后rename替换主文件；不复制DOS短读/标签机制，不承诺突然断电的硬件持久性。
- SaveData.capture 接受调用方提供的Unix秒时间戳，不在core取系统时间；包含状态、版本、kind、resume_point、saved_at_unix、content_packs。时长留给K13。摘要以玩家人物ID/自定义姓名、日期及人物当前港口为准，sea恢复点显式显示-1。
- SaveStore.load 完整解析头、版本迁移、比较包清单、只新增并入包初态、GameState及静态引用校验，成功返回独立候选。任何失败都不替换会话；K13成功采用时须重建FlowContext和Services。
- GameData 额外保留已校验的各包初态片段（pack_initial返回副本），避免从已合并状态反推来源。无GameData参数仅支持不含扩展包的独立测试/工具上下文；正式应用必须传入已装载的GameData。
- 规则/数据版本不一致记录诊断，不拒绝结构仍有效的旧档；载入候选的meta版本/包清单同步为当前值，保存输入与原文件不修改。新增内容碰撞或缺包/主版本不符会失败。
- M3-A历史版本为 `SAVE_VERSION=1`、无生产迁移；当前为2，v1→v2见M4-A。迁移器按实例注册，测试假迁移不污染正式服务。列表按固定槽顺序返回成功校验的摘要，损坏槽记录诊断并跳过；delete删除主文件、保留备份，挂起成功采用后的清理属于K13。
- 本批无PS-4偏好/PS-5挂起触发/结局保存流程；这些业务不能由SaveStore推测。

## M3-E 补充（CONTRACT 11）

- 旧档兼容：`NationState.event_port_ids` 缺失时，`SaveStore` 按同 ID 国家从当前 `GameData.initial_state()` 补齐，不填统一零；初态缺该国数据时诊断 `persist.nation_events_initial_missing` 并拒绝载入。该补齐规则未升级版本；M3-E时版本为1，当前为2。
- `charm`、`nav_level`、`battle_level` 存档域为 0..255。单挑余额不入存档。

## M3-F 补充（CONTRACT 12）

- **位置**：`AppSettings.DIRECTORY = "user://settings"`、`AppSettings.NAME = "settings"`，由 `UserDirSaveBackend.new(AppSettings.DIRECTORY, [AppSettings.NAME])` 创建**独立的** `SaveBackend` 实例，实际文件为 `user://settings/settings.json`。偏好不写入存档槽，存档后端也看不到偏好文件。
- **后端兼容**：`UserDirSaveBackend._init(directory = "user://saves", allowed_names = SaveStore.SLOTS)` 增加允许逻辑名尾参（只接受 `^[a-z0-9_]+$`）。当前 `read("<名>.bak")` / `remove("<名>.bak")` 按基础逻辑名校验白名单；`write_atomic`仍只接受基础逻辑名，不接受带点备份名，不允许目录穿越。`SaveBackend` 抽象签名不变。游戏存档实例另兼容旧`auto`，自定义settings白名单不因此扩权。
- **文档格式**：JSON，`settings_version`当前为10；`locale`（`zh_hans`/`zh_hant`，默认 `zh_hans`）、`quality_tier`（null 或 `low`/`medium`/`high`，null 表示由 K15 按设备档位决定）保持既有语义。M3-F时只有v1字段；后续加入文字/动画速度、界面缩放，以及M5-B的音量和窗口。当前仅`view_mode`、`keymaps`、`scale`继续保留null空槽。未知字段保留但只诊断，不映射到 `GameState`。
- **读取与回落**：主文件解析失败读 `settings.bak`（诊断 `settings.backup_restored`），再失败回落 `defaults()`；版本非法或迁移失败用默认值覆盖已知字段；非法字段值逐项回落；诊断按实例只发一次。
- **迁移**：`AppSettingsMigrations` 是偏好专用的独立实例，不与 `SaveMigrations` 共享注册；每步迁移必须把 `settings_version` 升 1，否则视为失败。v10 去掉旧的繁体原版点阵字形开关 `zh_hant_original_glyphs`（DEC-NO-ORIGINAL-GLYPHS，用户 2026-11-18 定不做）。
- 原版五项设置仍在 `GameState.settings`（`SessionSettings`），见 §4。M3-F旧摘要曾将K11 F4结局写成清`enabled_option_1/6`（CA4 02h/40h）；此为历史描述，不能继续套用所有分支。M5-B已复核0F受封链只清02h、保留40h，其他结局分支按M5-B研究合同分别处理，见[基础契约](../core-contracts.md) §9。
- M3-F没有加入人物、提示、自动航行、任务快照等临时状态，当时`SAVE_VERSION`仍为1；当前版本变化仅按M4-A记录。
- 偏好实际生效由K15承担；窗口与音量现按M5-B接入，不把NR-M3F-07历史待办视为当前未实现。

## M4-A 变化（CONTRACT 13，PR #118）

- `SAVE_VERSION = 2`：新增 `game_time_seconds`，v1 迁移为 0；`SaveSlotInfo` 增加港口 ID/名称与游戏时长。存档时间戳由 `GameSession.timestamp_clock` 注入，缺省写 0 并诊断。
- `Person.custom_first_name`/`custom_last_name`（各 ≤6 字，生成器透传 `maxLength`，读档校验）；`World.saved_sea_x`/`saved_sea_y`，旧档为 -1 时保守重建并只诊断一次。
- `AppSettings` v2：`text_speed`、`anim_speed`（默认 1×，先校验整数）。M4-A时动画速度仅保存和显示；当前表现节奏及0立即按M5-B生效。

## M4-C 变化（CONTRACT 15，PR #139）

- PS-2 槽状态：`SaveSlotStatus`（`slot`/`exists`/`valid`/`reason`/`info`）与 `SaveStore.list_status()`，按 `SLOTS` 顺序返回全部槽，空槽与损坏槽都保留；M4-C时12槽，M5-B扩为14槽。只读，不发 `persist.load_failed`；`list()`仍只返回有效摘要。
- 失败原因：`save_version` 非非负整数 → `ERR_INVALID_DATA`/`save_version_invalid`（损坏）；大于 `SAVE_VERSION` → `ERR_FILE_UNRECOGNIZED`/`save_version`（版本过新）；内容包不符 → `ERR_UNAVAILABLE`/`content_packs`，内容包初态缺失或不符为 `pack_initial_missing`/`pack_initial`；`checksum` 为存储后端预留，当前后端不产生。`SAVE_VERSION` 仍为 2，游戏存档格式不变。
- PS-5 挂起存档：`suspend` 槽的写入与删除由 K13 `SuspendFlow` 负责（见[多平台](../platforms.md) §5），`SaveStore` 不推测业务时点。
- `AppSettings` v3：新增 `ui_scale_percent`（80/100/125/150，默认 100，非法值回退 100 并诊断一次）；`anim_speed` 允许 0（立即）；v2→v3 迁移补 `ui_scale_percent = 100`。界面缩放已在 K15 生效（设备系数 × 玩家档位，触控最小 44pt）。

## M5-B 三自动槽与迁移（#159，批准6230864539）

- 正常槽顺序固定为十个手动槽、`AUTO_SLOTS`三个自动槽、`suspend`；读取菜单显示13槽，保存菜单仅显示十个手动槽。进港自动保存是现代补充，不占用原版开始Load、Options Save、Options Load、中文F4 Save四入口；不改游戏存档格式或版本。
- `next_auto_slot()`先选第一个不存在的自动槽，再选第一个无效槽（损坏、未来版本、缺包均属于无效），否则选有效档中Unix时间最小者；相等取靠前槽。`latest_auto_status()`只比较有效自动档，取时间最大者，相等同样取靠前槽。系统时钟回拨可能扰动覆盖先后；本批不加入序号字段。
- 自动写入仍走现有`SaveEntryFlow.write`及`.bak`原子替换；一次失败不改选其他槽重试。`app.autosaved{slot}`携带实际自动槽名；失败仍`app.autosave_failed`及原现代提示。自动保存时点仍只有进港。
- 启动创建SaveStore后、进入主流程前调用`migrate_legacy_auto()`。目标不存在时，完整校验旧auto，写auto1，再核回字节一致与完整可载入；成功只删除旧auto。无效旧档原样保留并诊断`persist.legacy_auto_invalid{reason}`，正常列表不会显示它。
- 目标已存在且字节不同，或即使字节相同但原件无法完整校验：保留两者，诊断`persist.legacy_auto_kept`。只有字节相同且完整校验通过才作为上次已写入的证明，重启只重试删除旧auto，不再写auto1。写、读回或删除auto失败诊断`persist.legacy_auto_failed{error}`，不阻止标题流程。
- 批准6230864539取代原“两文件都删”的要求：旧`auto.bak`永久保留，不显示、不从孤立bak恢复。后端逐项删除无法保证两删除原子性，故不会先删备份。此差异及RED/GREEN见M5-B验证。
- 用户批准6230592924扩大结局表现：退休也有存档机会；生涯结束统计只读既有状态，不加存档字段。主角姓名/爵位、现金、银行存款/欠款分行、已发现记录数、船队船数、从开局到结束的航海年月属于现代统计；没有现成查询的项由决策记录说明后省略。结局本批仅提供可替换的视图接口与黑底原文临时视图，高清过场另批。

## M5-B 本机偏好v4（#161）

- v1/v2/v3按独立迁移链升级至v4。`volume = {music:80,sfx:80}`，值为0..100整数且步长10；`window = {mode:"windowed",size:null}`，模式为windowed/fullscreen，尺寸null表示工程默认。音量与窗口不进入GameState；仅`view_mode`、`keymaps`、`scale`保留null。
- 类型错误或越界逐项回落并诊断，主文件损坏仍先读`.bak`。窗口尺寸至少640×400；JSON读回的整值数通过整数域校验后转为int，跨重启保持平台尺寸契约。平台按当前屏幕可用区再校验，超屏回null并诊断，明确恢复工程默认尺寸，必要时约束至可用区。桌面预设、持久化与移动端隐藏规则见[平台服务](../platforms.md) §4。
- 音量作用于Music/Sfx播放总线；0静音不改原版`enabled_option_2`音乐开关。按批准6230592924，本批有代码合成的现代光标移动、确认、取消、错误/拒绝音效及Sfx音量控制；不再沿用工作包“暂无音效”的旧限制。原版bit08效果音门及九音色仍不在本批。文字和动画速度0表示立即，只影响表现等待，不改变规则时间/随机协议。

## M5-D 回想画廊解锁（#220，DEC-STORY-MODERN）

- 解锁记录是本机偏好，不是游戏进度：`StoryGalleryStore`（`game/story/`）经 `UserDirSaveBackend.new(AppSettings.DIRECTORY, [StoryGalleryStore.NAME])` 创建的独立后端写 `user://settings/story_gallery.json`，与 `settings.json` 同目录、各自白名单，互不覆盖。不进 `GameState`、不写存档槽、不改 `SAVE_VERSION` 与 `SETTINGS_VERSION`，冻结场景摘要不受影响。
- 格式：`{"format": 1, "unlocked": {"SNR1:00000032": {"args": {"<文本 ID>": [参数…]}}}}`，事件键升序。`args` 是该次播放中描述各文本拍的格式化参数（字符串、整数原样，`TextRef` 记为 `{ref,args,line}`），供画廊重看还原主角名等占位符；分支未经过的拍没有记录，重看时参数为空。
- 写入时点：A 级演出按描述播放完一次（`story.event_finished`，跳过也算）。内容不变不写盘；写失败诊断 `story.gallery_write_failed`，不影响游戏。主文件损坏时读 `.bak`，仍失败按未解锁处理并诊断 `story.gallery_corrupt`。

## A2 城市帧 16：存档列表的金币与缩略图（2026-11-12）

- `SaveSlotInfo.gold: int`：存档时 `state.player.money` 原值。金钱本来就在状态里，旧档也有真实值。界面按 `DisplayFormat` 拆成金块与金币，与顶栏同一口径。
- `SaveSlotInfo.thumbnail: PackedByteArray`：存档缩略图的 PNG 字节，旧档或没有缩略图时为空，界面不显示。
- 来源：表现层注入 `GameSession.thumbnail_provider`，无参，返回 PNG 字节，约 320×180。`SaveEntryFlow.write` 在每次存档时调用它，手动、自动、挂起都走这一处。没注入、无头运行或返回空时不写缩略图。不是 PNG 或超过 `SaveData.THUMBNAIL_MAX_BYTES`（192 KiB）时丢弃并诊断，存档本身照写。
- 格式：存档 JSON 的可选键 `thumbnail`，存 base64，不升 `SAVE_VERSION`，沿用 `city`、`ending` 可选键的做法。旧档没有此键照常读取。读回时解不开或不是 PNG，就当作没有并诊断，不拒读整份存档。存档仍是单文件、原子写入，存储后端接口不变。
