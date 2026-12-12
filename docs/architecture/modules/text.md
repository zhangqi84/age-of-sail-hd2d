# K04 文本与多语言 `core/text/`

## 1. 职责与边界

负责：把 `TextRef` 按当前语言格式化成字符串；按原版格式化语义处理数字参数；解析文中控制符（等待、换色、换行等）；语言包装载、切换和缺译回退；界面文案（`ui:` 前缀）；简体转换与复核流程的工具和词表。

不负责：决定显示哪段文案（领域负责）；字体渲染与打字机效果（K15）。

`TextService` 放在 `core/text/` 是为了能无头测试；运行时只有表现层调用它，规则层只构造 `TextRef`（规则 R4）。

## 2. 需求与研究来源

REQ-M02-TEXT、REQ-M02-GLYPH、REQ-M13-PRESENT（格式化与 ESC 控制部分，MOD-13:EFFECTIVE:R03）；DEC-TEXT。

## 3. 拥有的状态

当前语言。存在应用偏好 `AppSettings`（`user://settings/settings.json` 的 `locale` 字段，取值 `zh_hans`/`zh_hant`）里，不进游戏存档，见 [K14](persist.md) §M3-F。

## 4. 语言包

| 语言代码 | 内容 | 地位 |
|---|---|---|
| `zh_Hans` | 简体中文：由修正版繁体逐条转换，人工复核 | **默认** |
| `zh_Hant` | 繁体中文：原版文字加校勘修正 | 可切换 |
| `zh_Hant_original` | 原版逐字转录，不改错字 | 只作回退和对照，不在设置里提供 |
| `en`、`ja`…… | 以后增加 | 结构已支持，加文件即可 |

文件 `data/text/<语言代码小写>.json`（如 `zh_hans.json`）：

```json
{
  "locale": "zh_Hans",
  "based_on": "zh_Hant",
  "entries": {
    "dos-zh:MESSAGE.DAT:byte:00002D5F": {
      "text": "只告诉你一个人，我今年{0:d}岁。",
      "controls": [],
      "review": "approved"
    }
  }
}
```

界面文案（原版没有、本项目新增的，如帮助、设置项）由人工编写，存放在仓库的 `content/text/ui/<语言代码小写>.json`，键为 `ui:<键>`；流水线把它复制进 `data/text/ui/`。简体复核结果存在 `content/text/review/`（`batches.json` 批次划分、`records/<批次>.json` 逐条 `approved` 记录，记复核人、批次、日期与条目指纹），不随 `data/` 丢失；`text` 步骤把指纹匹配的记录合进 `data/text`，条目写成 `"review": "approved"` 并带 `review_record`，覆盖统计写进 `data/text/index.json` 的 `counts.review`。细则见 [简体文案复核](../../text/review.md)（DEC-TEXT-REVIEW）。

- 占位符写成 `{序号:格式}`，格式与原版 `%d %s %5d` 等一一对应，由流水线从原版控制序列转换。译者只能改文字和占位符的位置，不能改格式和数量。
- `review` 取值 `machine`（未复核）或 `approved`（已复核）。发布构建要求默认语言全部为 `approved`。

## 5. 对外接口

```gdscript
class_name TextControl extends RefCounted
enum Kind { WAIT, COLOR, NEWLINE, CLEAR, POSITION, OTHER }
var kind: Kind
var at: int          # 在格式化结果中的字符位置
var value: int       # 如等待时长（原版计时单位 = 12×CA5）

class_name FormattedText extends RefCounted
var text: String
var controls: Array[TextControl]

class_name TextService extends RefCounted
static func load_from(dir: String) -> TextService
func available_locales() -> Array[StringName]
func set_locale(locale: StringName) -> void
func locale() -> StringName
func format(ref: TextRef) -> FormattedText
func plain(ref: TextRef) -> String              # 去掉控制符，供日志、测试和无障碍朗读
```

## 6. 流程

无。

## 7. 事件

`text.locale_changed(locale)`（由 K15 发出，界面刷新用）。

## 8. 关键规则约束

- 数字格式化照原版：参数按 16 位或 32 位解释，宽度和精度按原版字节数计量（不是 Unicode 字符数，也不是把宽度截为 8 位），有符号负数在对应参数槽原地取负（MOD-13:EFFECTIVE:R03；9394/94B1/94D7/9548）。
- 等待控制只给出原版计时单位数，换算成实际时长由 K15 按显示节奏决定。
- 缺译回退顺序：当前语言 → `zh_Hant` → `zh_Hant_original`，每次回退写诊断。
- 简体统一用词（人名、地名、物品名、度量）由 `content/text/glossary.json` 管理；不做全局自动繁简转换后直接发布。

## 9. 子任务

| 子任务 | 内容 |
|---|---|
| T-1 | 原版格式化语义与测试向量 |
| T-2 | 语言包装载、回退、界面文案 |
| T-3 | 简体转换工具、词表、复核清单：机检 `tools/text/checks.py`、复核记录 `tools/text/review.py`、预审导出 `tools/text/export_review.py`、译名对照表草案 `tools/text/glossary.py`（M6-A #234） |

## 10. 测试要求

- 格式化：按研究给出的样例逐条比对（负数、宽度、32 位参数）。
- 语言包：每个 text_id 在三个中文包里都存在；占位符数量和格式与原版一致。
