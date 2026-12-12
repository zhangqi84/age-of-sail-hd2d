# A3 ⑩ 舰队人事四帧（用户 11-20 批准定稿；定稿帧 17 队形变更、18 水手编组、20 酬金设定）：
# 规则层照旧一问一答，这里只多带展示字段（只读、不改语义）；排版归界面，缺切图时退回文字菜单。
class_name FleetPanelSpec
extends MenuSpec

## 哪一帧：水手编组、酬金设定、队形变更。
const CREW: StringName = &"crew"
const WAGE: StringName = &"wage"
const FORMATION: StringName = &"formation"

var kind: StringName = CREW
## 每行的展示字段，与 options 同序；缺的键不画。
## 水手编组：{"ship_type": int 船图, "crew": int 现有, "capacity": int 定员}
## 酬金设定：{"person": Person 头像, "name": TextRef 全名, "post": TextRef 职务（无则缺）, "wage": int 现薪}
var rows: Array[Dictionary] = []
## 队形变更：每行 {"ship_type": int 船图, "name": TextRef 船名}；lineup 为已排的 1..k 号舰（同样字段）。
var lineup: Array[Dictionary] = []
## 队形变更：舰位总数（参与排序的船数）。
var places: int = 0
## 水手编组：待分配人数。
var pool: int = 0
## 面板标题（人事、指令子菜单里那一项的名字）；空时用 title。
var heading: TextRef
## 顶栏“港名－根菜单”的根菜单名（人事、指令）；空时顶栏不改。
var section: TextRef


static func make_panel(
	key: StringName, entries: Array[MenuOption], panel: StringName, data: Array[Dictionary]
) -> FleetPanelSpec:
	var spec: FleetPanelSpec = FleetPanelSpec.new()
	spec.id = key
	spec.options = entries.duplicate()
	spec.kind = panel
	spec.rows = data
	return spec


## 第 index 行的展示字段；没给就是空字典。
func row(index: int) -> Dictionary:
	return rows[index] if index >= 0 and index < rows.size() else {}
