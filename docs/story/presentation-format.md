# 剧情演出层与 A 级演出描述格式（M5-C T2）

对应 Issue #204，落实 [DEC-STORY-MODERN](../product-decisions.md)。事件分级见 [剧情事件分级清单](presentation-tiers.md)，美术需求见 [剧情美术需求](../art/story.md)。

## 1. 架构

```
core（不变，只发事件）                  game（表现层）
EventRunner / StoryNativeFlow
  ├─ story.event_started ─────────┐
  ├─ story.window {open/select/   │
  │   pop/close_all, stack}       ├──▶ StoryDirector（game/story/）
  ├─ story.portrait {slot,member} │      ├─ 找 content/story/presentation/<事件>.json
  ├─ story.illustration {file,…}  │      │    有 → A 级逐拍播放；无 → B 级
  ├─ story.continue_wait          │      ├─ 承接 C8/C7 文字页（封存、收起、跳过）
  └─ story.event_finished ────────┘      └─▶ StoryPresenterBase（game/views/common/）
UiPort.append_text / wait_continue                ├─ StoryOverlay（game/views/classic/，本批）
  └─▶ GameInteraction ──▶ StoryDirector           └─ HD-2D 实现（M9，同一接口替换，R8）
                                                   文字仍由 GameTextBox 打字（版式 story_*）
```

- 演出层叠在当前舞台（港口、城市、海上）之上，不切换舞台；`main.gd` 不再加载 `event.tscn`，空的 `EventStageBase` 已删除。
- 演出层只播放画面：不读写游戏状态、不做规则判断、不消耗随机。`C7` 等待不抽随机（CONTRACT 18），跳过只让 `C7` 立即返回，因此跳过与不跳过的规则结果相同；选择、确认等提问不跳过，仍交给玩家。
- 输入：确认动作 `app_confirm`（键盘 Enter/空格、手柄 A、鼠标左键，触屏经鼠标模拟）推进对话；A 级用 `app_cancel` 或“跳过”按钮跳过。等待确认时全屏点击热区拦截点击，跳过按钮最小 44pt。

## 2. B 级叠加演出

| 窗口槽 | 现代版式 | 依据（DOS 剧情数据统计） |
|---|---|---|
| 0 | 旁白：不显示立绘，对话框居中 | 687 次 `C0 0` 后面都直接是 `C8`，从不接头像 |
| 1 | 对方人物，立绘站右 | `C0 1` 后的头像 1450/1734 为非主角 |
| 2 | 主角一方，立绘站左 | `C0 2` 后的头像 1290/1721 为主角；线框要求主角固定在左 |
| 3 | 插图窗口，立绘站中 | 39 次 `C0 3` 后都紧接 `CB` |

- 进入事件整体压暗约 25%；说话窗口的立绘亮度 100%、放大 2%，其余 60%（[立绘站位线框](../art/wireframes/story_portraits.svg)）。
- 立绘经 `ArtResolver` 按 `original:portrait:<KAO 成员号>` 从 `shared` 套取图；缺图时显示中性占位（灰色渐变），不报错退出。
- 插图（`CB`）做成单独一层大图转场：由中心放大淡入，盖住立绘，台词以对话框叠在下方。美术 ID 为 `story:ev<n>_<成员>`（[story.md](../art/story.md) 第 3 节编号）。收起时机：弹出窗口 3（原版恢复底图）时淡出；**暂定**另在 `C4` 全部关闭或事件结束时淡出，研究定论后再改。

### 2.1 窗口变化时如何收起追加页（#213 裁定 4）

`C8` 追加的文字在 `C7` 确认前是“未确认页”。

| 指令 | 当前有未确认页时 |
|---|---|
| `C0`/`C5` 切到另一窗口 | 原版旧窗口的文字留在原处。现代版把这段文字封存为旧窗口站位上方的字幕，新窗口另起一页 |
| `C3` 弹出文字所在窗口 | 原版恢复底图或清文字区。现代版直接收起该页 |
| `C4` 全部关闭 | 收起该页 |
| 事件结束 | 保留到下一次提问再收起（与 #203 语义一致），之后文字框版式还原 |

## 3. A 级演出描述

文件：`content/story/presentation/<脚本小写>_<偏移>.json`。事件键 `SNR1:00000032` 对应 `snr1_00000032.json`；路径只用小写 ASCII，所以冒号换成下划线。Schema：`tools/schema/story-presentation.schema.json`。JSON 用 2 空格缩进，键按字母序。

```json
{
  "beats": [
    {"cue": "start", "music": "story.joao_opening", "camera": {"kind": "hold"}},
    {"cue": "text", "text_id": "dos-zh:SNR1.MES:byte:00001962",
     "camera": {"kind": "push_in", "to_scale": 1.08, "seconds": 6.0},
     "text": {"key": "story:modern.snr1_00000032.mission",
              "of": "dos-zh:SNR1.MES:byte:00001962", "source": "rewrite"}},
    {"cue": "text", "text_id": "dos-zh:SNR1.MES:byte:00001AB8",
     "illustration": "story:xa1_1", "transition": "zoom", "seconds": 0.6},
    {"cue": "end", "hide_illustration": true, "seconds": 1.0}
  ],
  "event": "SNR1:00000032",
  "format": 1,
  "skippable": true,
  "tier": "A"
}
```

| 字段 | 含义 |
|---|---|
| `format` | 固定为 1 |
| `event` | 事件键 `SNRn:偏移`，必须与文件名一致 |
| `tier` | 固定为 `A`；B、C 级不写描述 |
| `skippable` | 是否可跳过，默认 true |
| `backdrop` | A 级底幕，可选：`stage`（默认）沿用当前舞台再压暗约 55%；`black` 全黑底幕。RC-049，2026-10-28 用户定 |
| `beats[].cue` | `start`：事件开始；`text`：执行到 `text_id` 那条 `C8` 时，先应用本拍再显示文字；`end`：事件结束 |
| `beats[].text_id` | 只用于 `text` 拍：原版文本节点 ID（`C8` 的 `text_id`）。同一节点经过几次就应用几次 |
| `illustration` | 插图美术 ID（`story:ev1_0`、`story:xa1_1` 等），经 `ArtResolver` 取 `shared` 套，缺图显示占位 |
| `hide_illustration` | 淡出当前插图 |
| `transition`、`seconds` | 转场：`cut`、`fade`、`crossfade`、`zoom`（压黑后由中心放大）；`seconds` 为时长 |
| `camera` | 镜头：`kind` 为 `hold`、`push_in`、`pull_out`、`pan`；`to_scale` 为推拉终点倍率，`offset` 为平移量（相对画面宽高），`seconds` 为时长 |
| `music` | 配乐提示 ID（`story.xxx`）。导演组件发 `music_cue`，组合根交给 `MusicPlayer.play_cue`：按交响版索引 `content/music/remaster/index.json` 里 ID 为 `STORY:xxx` 的行播放（RC-313），不改写原版音乐请求的当前曲；曲目没交付时保持当前音乐、只警告一次。发过提示的事件结束时发 `music_cue_ended`，渐停剧情配乐并接回原版当前曲；剧情中原版脚本自己发了音乐请求则以原版为准 |
| `text` | 改写：`key` 必须是 `story:modern.` 前缀的新文本键（剧情改写文本包，见 3.1），`source` 固定为 `rewrite`，`of` 必须等于本拍的 `text_id`。改写沿用原句的参数，原版文本不动 |
| `note` | 编写说明，运行时忽略 |

- 导演组件在事件开始时按事件键找描述；找不到退回 B 级。格式错误也退回 B 级，并发 `story.presentation_invalid` 诊断。扩展内容包的事件没有原版事件键，始终走 B 级。
- 改写文本写在剧情改写文本包（3.1），每条带 `rewrite_of`（原版文本 ID）与 `source_note`（标明“现代改写，非原版”及来源）。规则相关文本（数值、选项含义、条件提示）不得改写含义。
- A 级画面：默认沿用当前舞台（港口、城市、海上）再压暗约 55%，不再整屏盖黑；描述写 `backdrop: "black"` 的用全黑底幕，目前只有若昂开场 `SNR1:00000032`（RC-049，2026-10-28 用户定；室内 HD-2D 场景交付后换实景）。对话框改为字幕条（版式 `story_caption`），显示“跳过”按钮。HD-2D 舞台与人物走位见 3.2。

### 3.2 第 2 版：HD-2D 舞台与人物走位（剧情 HD 演出 S0，2026-10-22）

`format` 为 2 时，拍里另有三个字段。第 1 版文件照常有效，但不得出现这三个字段。

| 字段 | 含义 |
|---|---|
| `stage` | 换到 HD-2D 舞台：`kind`（`port` 港口外景、`sea` 海上预设、`interior` 室内场景）与 `key` 必填；`port` 的键为 `port:<港口号>`，`sea`、`interior` 为预设或场景键。可选 `time`（`day`/`evening`/`night`）、`weather`（`clear`/`overcast`/`rain`/`storm`/`fog`）、`framing`（`side` 侧视、`overview` 俯视）、`focus`（焦点格） |
| `actors` | 人物走位，数组。每项 `id` 必填：`hero`、`person:<人物号>` 或 `npc:<键>`。可选 `at`（站位格）、`facing`（`left`/`right`/`up`/`down`）、`walk_to`（走到某格）、`action`、`hide` |
| `hide_stage` | 收起舞台，回到底幕，同时清掉人物 |

- **与插图的关系**（用户 2026-10-22 定）：3D 实景只用在没有插图的镜头。有插图的拍照旧显示插图。HD-2D 实现在有插图盖着时，只记下舞台与人物请求，不加载舞台；插图淡出、镜头没有插图时，才搭舞台并摆好人物（主导 10-22 提醒：被整屏盖住的舞台不要加载，省一份开销）。
- **动作**（用户 2026-10-22 定）：只用现成的。地图精灵用 `idle` 待机、`walk` 走路；有单挑精灵的人物还可以播 `attack_1`–`attack_3`、`defend_1`–`defend_3`、`hit`、`down`、`victory`。不新增动画需求。
- 演出层接口：`StoryPresenterBase.show_stage`、`hide_stage`、`place_actors`。
  - 2D 实现 `StoryOverlay` 只记录请求（快照的 `stage`、`actors`），画面仍是底幕；
  - HD-2D 实现在 S1 接上：港口外景复用城市视图与侧视取景，海上预设复用海上视图；室内场景在 S2，要等用户在低模拼装和 2.5D 背景板两条路线中选定。
- 拆批与分工见主导共享笔记 `line1-story-hd2d-batches.md`：S0 格式与接口 → S1 港口与海上 → S3 补齐 42 段描述（2026-10-24 线 1 直接写完，第 1 版格式），S2 室内美术并行。

### 3.1 剧情改写文本包（#220）

#216 评审裁定 3：正式 A 级内容另建剧情改写包，样例的 `ui:story.modern.*` 一并迁出 UI 包。

| 项 | 约定 |
|---|---|
| 位置 | `content/text/story_modern/zh_hans.json`、`zh_hant.json`，格式同 UI 包（`locale` + `entries`），Schema `tools/schema/story-text.schema.json` |
| 键 | 只收 `story:` 前缀：`story:modern.<事件>.<名>` 为改写台词，`story:gallery.title.<事件>` 为画廊标题，`story:gallery.hero.<主角>` 为画廊分组名。`TextService` 加载时拒绝其他前缀（`text.invalid_pack_key`），因此不能覆盖原版文本或界面键 |
| 条目 | `text`、`controls`、`review`、`source_note` 必填；改写条目（`source_note` 以“现代改写”开头）必须有 `rewrite_of`（原版文本 ID），新增条目（“现代新增”）不得有。两种语言键集与占位符一致 |
| 构建 | `tools/content/text.py` 的 `text` 步骤把它复制到 `data/text/story_modern/`（与 UI 包同理），`TextService.load_from` 自动加载；`data/text/ui` 缺失时整体退回 `res://content/text`。导出预设已包含 `content/text/story_modern/*` |
| 原版文本 | 不动。改写只在 A 级描述的 `text` 拍里按原文 ID 替换显示，参数沿用原句 |

## 4. 样例

`snr1_00000032.json`：若昂开场（[分级清单](presentation-tiers.md) 3.1）。图片 `xa1_1` 未交付，运行时显示中性占位。台词改写两条（命令出海、任命教官），均为剧情改写文本包的新键。

## 5. 验证

- `tests/game/test_story_director.gd`：真实 `EventRunner` 执行合成事件 → 演出层状态（窗口、立绘、插图的出现与关闭顺序）；逐拍与文本节点同步；跳过与不跳过的最终状态（存档字典、已应用的拍、演出层快照）一致；与脚本化交互相比不额外消耗随机；键盘、手柄、触屏都能推进。
- `tools/tests/test_story_presentation.py`：schema、文件名、改写来源；配置 `NEWKOUKAI2_DATA` 时核对每个 `text` 拍绑定的文本节点确实在该事件的可达 `C8` 上。

## 6. 未做

- A 级描述 49 段已齐（2026-10-24 补齐其余五位主角的 42 段）：按[分级清单](presentation-tiers.md)第 3 节的演出设想定拍点；原版显示插图处配 `evN_M`，设想里的新插画配 `xaN_K`；插图拍镜头轻推，收起时复位。都是第 1 版格式，没有台词改写。插图未交付时显示中性占位。
- HD-2D 场景走位：格式与接口见 3.2（S0），画面在 S1、S2 接上；49 段的 `stage`、`actors` 等那时一起补。回想画廊见第 7 节（#220）。
- 名牌：原版台词已带〔姓名〕，KAO 成员号不代表说话人，本批不另做名牌。
- 长按快进；新增旁白（格式只支持改写已有文本节点）；专门配乐接线。
- C 级（STORY-22）：`content/story/tier_c.json` 列出分级清单第 4 节的 576 个 C 级事件键（`tools/story/build_tier_c.py` 生成，`--check` 校验）。导演组件按它定级：有 A 级描述为 A，在清单里为 C，其余为 B。C 级与 B 级共用版式，但不压暗、说话人不轻推。

## 7. 回想画廊（#220）

- **入口**：标题菜单末尾追加现代入口“回想”（`GameUi.GALLERY_MENUS = [app.title]`），排在“设置”之前。与 T5 的“设置”入口（#215）同一做法：按钮不提交 `Choice`，只发 `gallery_requested`；原版四个选项的编号与顺序不变，按原版回答的选项编号不受影响。
- **清单**：`StoryGalleryCatalog` 每次打开画廊时扫描 `content/story/presentation/` 下格式有效的描述文件，事件只来自这些文件；主角分组、组内顺序与标题键取自 A 级元数据 `content/story/tiers.json`（Schema `tools/schema/story-tiers.schema.json`，与[分级清单](presentation-tiers.md)第 3 节的 49 个事件逐条一致，pytest 核对）。元数据里没有的描述文件按脚本号归入对应主角、排在后面并显示事件键；不写死事件数量（R9）。
- **解锁**：A 级演出按描述播放完一次（跳过也算）后，导演组件把事件键写入本地偏好 `user://settings/story_gallery.json`（经 `SaveBackend`，P4；不写存档、不进 GameState），格式见 [persist](../architecture/modules/persist.md) M5-D 补充。未解锁的事件显示“？？？”且不可选。
- **重看**：`StoryReplay` 只按描述独立播放：开始拍 → 每个文本拍（先应用插图、转场、镜头，再显示台词）→ 结束拍。台词取改写键或原版文本 ID，参数取解锁时记下的值。不运行剧情 VM，不读写 GameState，不碰 main、story、ext 随机源；没有窗口、立绘指令，所以只有全屏底幕、插图与镜头。重看总是可跳过，结束后回到画廊，焦点回到该事件。
- **界面与输入**：现代面板（`StoryGallery`，挂在 GameUi 根节点下），按主角分组列出按钮，最小 44pt，带“返回”按钮。方向键/十字键移动焦点，确认动作选择，`app_cancel`（Esc、0、手柄 B、鼠标右键）返回；Android 返回键在画廊中等于返回、重看中等于跳过。重看中键盘 Enter/空格、手柄 A、鼠标左键或触屏点击推进，`app_cancel` 或“跳过”按钮结束。画廊与重看期间标题菜单隐藏且不接收输入，偏好面板不响应。
- **未做**：分支未经过的文本拍没有记录参数，重看时占位符为空；专门配乐（`music` 提示）在重看中同样不接线；B、C 级事件不进画廊。
