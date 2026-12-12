# §6.14 航海日志窗口的一页：InfoPanelSpec 之外再带当前页与总页数，供表现层画页码、把没有的翻页按钮置灰。
# 每条字段另带 "kind"（VoyageLogRules 的条目类别），表现层据此取条目图标。只读投影，不进规则。
class_name VoyageLogSpec
extends InfoPanelSpec

## 从 0 起。
var page: int = 0
var pages: int = 1
## 全部条目（旧在前），每条 {"date": Vector3i(年, 月, 日), "value": 记事 TextRef 或空串, "kind": 类别}。
## A4 志-1 B：HD 日志本一摊看 12 条、打开总看到最近的，由表现层自己分摊；原版每页 6 条的 fields 照留。
var entries: Array[Dictionary] = []
