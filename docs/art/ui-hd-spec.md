# HD 界面规范（A0，A 版羊皮纸）

本文件是 HD 皮肤界面的正式规范。A2～A4 各批界面出图、还原、评审都按它。用户 2026-11-10 在 A、B 两版里选定 A，2026-11-11 选定木色次按钮“提亮”。

- **样式总表**：[ui-hd-spec-sheet-a.jpg](ui-hd-spec-sheet-a.jpg)，即用户选定的 A 版，原图在主导机器 `local/ui-spec/A0_样式总表_A.png`。
- **共用组件**：`game/ui/widgets/hd/`（#1201）。陈列页在 `tests/visual/capture_a0_widgets.gd`，截图见 [ui-hd-spec-widgets.jpg](ui-hd-spec-widgets.jpg)。截图拍于木钮提亮（#1200）之前，木钮比现在暗一档。
- **切图**：`content/art/shared/ui_hd2d/`，id 前缀 `ui:hd2d.`。美术清单原件在主导机器 `local/ui-spec/A0-切图清单.md`（#1194 入库）。
- **与旧规格的关系**：[ui-hd2d.md](ui-hd2d.md)（B 深色木框黄铜，10-21）是上一套方向。深色木框黄铜那套不再新增，现有画面在各批重新设计时换成本规范；两者冲突时以本文件为准。颜色、字体等本文件没写到的，仍沿用 ui-hd2d.md。

## 1. 总则

### 1.1 用哪种框体

| 框体 | 用在哪里 |
|---|---|
| **羊皮纸**（纸面、深棕木边、黄铜角饰、红蜡封） | 信息、列表、购买与买卖柜台、分配、设施菜单、情报档案、设置、存读档、单挑、战利品、通知卡片、游戏内的问句（确认卡） |
| **深底金线**（深蓝黑底、细金线框） | 只留两处：海战指令菜单（第 1 款），以及系统级确认框（退出游戏、覆盖存档、恢复默认设置） |
| 细条（顶栏、目标条、操作提示条） | 城市与海上共用，不算面板 |

- 同一屏最多两种框体：羊皮纸面板，加顶栏、提示条这类细条。
- 深色木框黄铜（`hd2d.panel.frame`、`hd2d.button.*` 那套）不再用于新画面。

### 1.2 硬约束

1. **选中态禁止白字或浅色字**（用户 10-18）。纸面上的文字一律深墨色，选中靠底色和金框区分。
2. **字号下限**：1280×720 下正文不小于 16 像素，即 1920 设计值不小于 24（`TextFit.MIN_DESIGN_SIZE`）。标题等大字照给定值。
3. **文字不折成半个词**；放不下时按第 4 节的溢出规则处理，禁止“只裁不加省略号”（会无声丢字）。
4. **界面元素和框体是一体的**：控件放在面板里，不出现悬浮的裸控件。
5. **只用鼠标、只用手柄都能操作**：所有可点的东西都有明显的悬停态和焦点态。行内的小控件（◁ ▷、进度条）自己接鼠标，不能被整行或列表吞掉（RC-279）。
6. **立绘下沿必须被面板遮住**，不露出截断边。

### 1.3 尺度

- 版式与字号都按 **1920×1080 设计值**写。组件接收界面倍率 `k`（画面 ÷ 1920×1080 取小），实际像素 = 设计值 × k。
- 切图按 2560 尺度画（1920 × 4/3），九宫边距按源像素写。引擎线性过滤，不用最近邻。
- 文字一律由引擎渲染，不烤进切图；按键帽 `keycap.*` 是唯一例外。

### 1.4 颜色（纸面）

| 用途 | 常量 | 色值 |
|---|---|---|
| 正文、按钮字、选中行字 | `ParchmentSkin.INK` | `#3B2416` |
| 次要字（分区小标题、说明栏） | `ParchmentSkin.MUTED` | `#6E4C2C` |
| 禁用字（纸上） | `ParchmentSkin.OFF` | `#967D5F` |
| 细线 | `ParchmentSkin.LINE` | `#967040` |
| 木钮上的字 | `ParchmentSkin.WOOD_TEXT` | `#F0E2C4` |
| 增多、减少（表格 ▲▼ 及差值） | `HdTable.UP` / `HdTable.DOWN` | `#26682E` / `#963224` |

## 2. 部件与切图 id

每个部件只有一种样式，也只有一个入口。新代码一律经 `HdWidgets` 和同目录组件搭，不再各自贴切图或手写色值。

| 部件 | 唯一样式 | 切图 id（`ui:hd2d.` 后） | 九宫边距（源像素） | 组件入口 |
|---|---|---|---|---|
| 面板·大 | 羊皮纸 | `parchment.panel` | 128,128,128,128 | `HdWidgets.panel(art, &"l", k, framed)` |
| 面板·中 | 同一张图按 0.75 缩 | `parchment.panel` | 96（缩放后） | `HdWidgets.panel(art, &"m", k, framed)` |
| 面板·小 | 大面板缩一半，角饰同比 | `panel.s` | 64,64,64,64 | `HdWidgets.panel(art, &"s", k, framed)` |
| 木框加雕花角 | 深棕木框外加四个雕花黄铜角 | `panel.frame`、`panel.corner_carved.tl/tr/bl/br`（`loot.corner_*` 是别名） | 角 85×85 不拉伸 | `panel(..., framed = true)` 或 `HdWidgets.frame()` |
| 面板标题 | 卷轴式标题栏，两端卷轴不拉伸，深墨粗体 34 | `panel.title_scroll` | 88,0,88,0 | `HdWidgets.title()` |
| 分区小标题 | 淡墨粗体 26，下接细分隔线 | `parchment.rule` | — | `HdWidgets.section()`、`rule()` |
| 主按钮（金） | 哑光黄铜、直角双线框，深墨字 | `parchment.primary.normal/hover/pressed/disabled` | 现有 | `HdWidgets.button(..., &"primary", ...)` |
| 次按钮（木，提亮） | 木色（11-11 提亮一档），奶油色字；禁用为去饱和压暗木纹，不是黑块 | `parchment.step.normal/hover/pressed/disabled` | 24,24,24,24 | `HdWidgets.button(..., &"secondary", ...)` |
| 圆钮 | 黄铜圆钮；悬停、按下、禁用由引擎做（金色外光、压暗、去色） | `button.round.*`（复用单挑 `round_button`，别名待登记）；未登记时回落到木色小方钮 `parchment.big.*` | 不拉伸 | `HdWidgets.button(..., &"round", ...)` |
| 文字钮 | 深墨字加细线框，悬停底色深一档，禁用时字和框都降为淡墨（主导 11-11） | 无切图（引擎画） | — | `HdWidgets.button(..., &"quiet", ...)` |
| 列表行·普通 | 就是面板纸面，不另画底 | — | — | `HdListRow.make()` |
| 列表行·悬停 | 浅纸面加细金边 | `list.row.hover` | 24,20,24,20 | 同上 |
| 列表行·选中 | 深一档金底、金框、左侧金三角（在左边距内），**文字仍是深墨色** | `list.row.selected` | 56,20,24,20 | `row.selected = true` |
| 列表行·禁用 | 底不变，文字降为淡墨 | — | — | `row.disabled = true` |
| 分列表格 | 表头底条、固定列宽、数字右对齐、▲▼ 标记列 | `table.header` | 24,12,24,12 | `HdTable.make()` |
| 数量调节 | 木色小方钮“−”“＋”夹浅色数量框，下接滑条 | `parchment.big.*`、`parchment.field`、`parchment.slider.track/fill/knob` | 现有 | `HdStepper.make()` |
| 页签 | 选中页黄铜、未选页纸面，两张同高，深墨字 | `tab.selected`、`tab.idle` | 28,24,28,24 | `HdTabs.make()` |
| 确认卡（游戏内问句） | 羊皮纸中面板加木框、红蜡封、问句、可列条目；金“是”、木“否”同大 | 面板同上，火漆沿用通知卡片 | — | `HdConfirm.card()` |
| 系统确认框 | 深底金线，焦点钮金底、其余深底（用户 11-19 定） | `system.*`（现有） | 现有 | `HdConfirmLayout` / `QuitPrompt` 自建，`UiSkinHd.style_choices_by_focus()` |
| 说明栏 | 面板底部一行：上方细线、淡墨小字 24、按词折行 | `parchment.rule` | — | `HdWidgets.note()` |
| 提示标签·纸条 | 小纸条，深墨字 | `tag.paper` | 24,20,24,20 | `HdWidgets.tag(..., &"paper", ...)` |
| 提示标签·效果 | 紫色，浅字 | `tag.effect`（复用单挑 `trigger_tag`，别名待登记；未登记时用纸条压紫） | 40,0,40,0 | `tag(..., &"effect", ...)` |
| 提示标签·警示 | 深红，浅字 | `tag.warn` | 40,0,40,0 | `tag(..., &"warn", ...)` |
| 进度条（舱位、耐久） | 底槽加彩色填充 | `progress.track`、`progress.fill.<色>` | 现有 | `HdProgressBar` |
| 拉锯条 | 底槽两端不拉伸，我方金、对方红 | `progress.tug_track`（复用单挑 `tug_bar`，别名待登记）、`progress.tug_fill_self/tug_fill_foe` | 90,0,90,0；填充 8,6,8,6 | 待建（A3 单挑批） |
| 头像方框 | 内腔透明，头像垫在下面 | `portrait.frame_square` | 不拉伸 | 待建（A2 起按画面接） |
| 店员圆像章 | 内腔透明 | `portrait.medal_round` | 不拉伸 | 同上 |
| 名牌卷轴 | 卷轴底 | `portrait.nameplate`（复用单挑 `nameplate`，别名待登记） | 150,0,70,0 | 同上 |
| 顶栏 | 城市与海上共用一条羊皮纸细条，只横向拉伸 | `topbar.parchment` | 64,0,64,0 | `HdTopBar`（A2 换皮） |
| 操作提示条按键帽 | 字烤进图 | `keycap.a/b/x/y/lb/rb/q/e/esc/enter` | 不拉伸 | 待建 `HdKeyHints`（A2） |

- **亮金按钮弃用**：战利品清单样张里的亮金按钮（`loot` 那套 320×90）不并入，主按钮以 `parchment.primary.*` 为准，全游戏一套。
- **别名待登记**：表中标“别名待登记”的四项复用单挑切图，还没在 `shared/index.json` 里登成 `ui:hd2d.*`。组件缺切图时自动回落，不出空白；登记由美术随下一批切图一起做。

## 3. 组件用法

组件都在 `game/ui/widgets/hd/`，尺寸参数一律给 1920 设计值，组件内部乘 `k`。

| 组件 | 入口 | 主要参数与默认值（1920 设计值） | 备注 |
|---|---|---|---|
| `HdWidgets.panel` | `panel(art, size, k, framed)` → `PanelContainer` | 内边距：大 48×36、中 36×28、小 24×20（让开角饰） | `framed` 加木框与雕花角，角边长 64 |
| `HdWidgets.title` | `title(parent, art, text, k, size = 34)` | 左右内边距 96，上 10、下 14 | 切图缺时只写字 |
| `HdWidgets.button` | `button(parent, art, text, kind, k, minimum)` | 字号：主、次、圆 30，文字钮 26 | `kind` 只能是 `primary / secondary / round / quiet` |
| `HdWidgets.note` | `note(parent, art, text, k)` | 字号 24，`TextFit.WRAP` | 自带上方细线 |
| `HdWidgets.tag` | `tag(parent, art, text, kind, k)` | 宽度随文字 | `kind` 只能是 `paper / effect / warn` |
| `HdListRow` | `HdListRow.make(art, text, k, trail = "")` | 行高 72，左让 56（金三角），名字与附注间距 24，字号 28 | 名字 `ELLIPSIS`；右侧附注（金额、数量）右对齐，不挤名字 |
| `HdTable` | `HdTable.make(art, headers, rows, k)` | 字号 26，列距 18，左右内边距 24 | 第一列（名字）左对齐占满剩余宽度、放不下省略；其余每列宽取表头与各行里最宽的一格，各行与表头同一套列宽；增减拆成标记列（`▲` / `▼` 开头）和差值列，相同时两格留空占位 |
| `HdStepper` | `HdStepper.make(art, k, low, high, start)` | 钮 56×56，数量框 96×56，滑条 260×40 | 夹在上下限之间，到头的那颗钮禁用；滑条与数字同步；只在数值变化时发 `changed(value)`；只管显示与取值，不提交 |
| `HdTabs` | `HdTabs.make(art, labels, k, start = 0)` | 每页 200×72，字号 26，页距 6 | 鼠标点与左右键都能切，发 `changed(index)` |
| `HdConfirm` | `card(art, question, items, yes, no, k, width = 720)`、`system(art, question, yes, no, k, width = 720)` → `[面板, “是”, “否”]` | 钮 170×62 | 回答由调用方接两颗钮的 `pressed` |
| `TextFit` | 见第 4 节 | | |

- **缺切图回落**：每个组件在切图缺失时回落到现有切图（例如页签回落到主次木钮），不出空白。新增 id 时先入库、跑美术索引三件套，再在组件里接。
- **测试**：`tests/game/test_hd_widgets.gd` 核对各部件的切图、状态与溢出规则；改组件要跑它。用例里改了皮肤、窗口尺寸、`UiScale` 的，必须在 `after_each` 还原，不然会污染同一分片后面的用例。

## 4. 文字溢出、换行与宽度（规划 C3）

以前各处在七种规则里各挑一种，现在只留四种策略，由 `TextFit.apply(label, mode)` 设置；文字改过之后调 `TextFit.refresh(label)`。

| 策略 | 用于 | 行为 |
|---|---|---|
| `CLIP` | 名字一类可以裁的短文 | 裁掉放不下的部分，悬停给完整提示 |
| `ELLIPSIS` | 列表名字、按钮文字、表格第一列 | 结尾加省略号，悬停给完整提示；放得下时不挂提示 |
| `SHRINK` | 地点、标题这类不宜省略的单行字 | 先按比例缩字号（默认缩到原字号的 0.75 为止），到下限仍放不下再加省略号并给完整提示；尺寸变化时自动重算 |
| `WRAP` | 说明、问句、多行正文 | 按词折行。**先定宽度再设文字**，避免定尺寸前折出错误的行数 |

按钮单行文字用 `TextFit.apply_button(button)`（只有省略号一种），文字改过之后调 `TextFit.refresh_button(button)`；放不下才挂完整提示，别处设的提示（禁用原因等）不覆盖，不改鼠标过滤。

宽度与字号规则：

1. **宽度**一律取 `clamp(内容宽 + 两侧内边距, 最小宽, 最大宽)`，用 `TextFit.width(content, padding, minimum, maximum)` 算；最大宽不设时取安全区宽。
2. **字号**用 `TextFit.font_size(design, k)`：正文类不低于设计值 24（1280×720 下 16 像素），大字照给定值。
3. **禁止**：只裁不加省略号；用绝对 `Rect2` 摆文字（改用容器加最小、最大宽度）；不经 `TextFit` 自己算省略。
4. 单行文字在容器里要能被压窄时，必须用 `CLIP`、`ELLIPSIS` 或 `SHRINK`。不裁的 Label 最小宽等于全文宽，会把容器撑开，而且永远缩不了字。

## 5. 评审与验收

- 界面 PR 附 1920×1080 与 1280×720 两档整屏截图，与用户确认稿并排比，并检查多尺寸自适应。
- 画面类回归用例一律用 HD 皮肤（`UiSkin.set_variant(&"hd")`）；鼠标类用例走真实点击路径（经视口分发的鼠标事件），不只注入 `pressed`。
- 选中、悬停、焦点、禁用四态都要截到或测到；选中态字色查是否为深墨色。

## 6. 现状迁移

- 现有画面到各组件的对应关系见线 4 的对应表（主导机器 `local/line4-review/A0-现状到A版组件对应表.md`）。各画面在 A2～A4 对应批次重新设计时换成本规范的组件，不单独做“只换皮”的批量改动。
- 保留、不并入：海战指令菜单（第 1 款）与金线海图格子；深底金线的系统确认框（由 `HdConfirmLayout`、`QuitPrompt` 自建）。
- 像素皮肤 b 计划退役，不做对应。
