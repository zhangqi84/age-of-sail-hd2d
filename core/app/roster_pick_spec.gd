# A3 ⑩ 人事（定稿帧 16 船长变更；人事变更同一版式）：人事子菜单、选船（或选职务）、选人三层并排，
# 底下一句问句。规则层照旧一问一答（选船 → 选人），这里只多带展示字段；排版归界面，经典皮肤退回文字菜单。
class_name RosterPickSpec
extends MenuSpec

const SHIP: StringName = &"ship"
const POST: StringName = &"post"
const PERSON: StringName = &"person"

## 这一层是哪一栏：选船、选职务或选人。
var stage: StringName = SHIP
## 每行的展示字段，与 options 同序；缺的键不画：
## {"ship_type": int 船图（ShipArt 线稿）, "person": Person 头像, "name": TextRef 全名（行首字，缺则用选项名）,
##  "sub": TextRef 次行小字（“船长：××”“现任：××”）, "tag": TextRef 右端纸签（“白鸥号船长”“大副”）}
var rows: Array[Dictionary] = []
## 底部问句（“要让谁做白鸥号的船长？”）；可空。
var ask: TextRef
## 左边留着的人事子菜单（刚才作答的那一份）与所选项。
var side: MenuSpec
var side_value: int = -1
## 选人这一层：左边那一栏（选船或选职务）与选中的行值，照原样留在画面上。
var parent: RosterPickSpec
var parent_value: int = -1


static func make_roster(
	key: StringName, entries: Array[MenuOption], kind: StringName, data: Array[Dictionary]
) -> RosterPickSpec:
	var spec: RosterPickSpec = RosterPickSpec.new()
	spec.id = key
	spec.title = TextRef.ui("menu." + String(key))
	spec.options = entries.duplicate()
	spec.stage = kind
	spec.rows = data
	return spec


## 第 index 行的展示字段；没给就是空字典。
func row(index: int) -> Dictionary:
	return rows[index] if index >= 0 and index < rows.size() else {}
