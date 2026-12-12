# A3 码-04 补给表一屏（定稿帧 15）：每条船一行，淡水、食物、资材、炮弹四格写现有份数，行尾舱位条；
# 表头下一行单价；顶部“装上｜卸下”页签；右下“本次花费　现金”。规则层照旧逐格作答：选格交回格号（与
# options 同序），点页签交回 TOGGLE；选格后的数量框、成交与原版一样逐笔提交。只影响表现，经典皮肤或
# 没有接管的界面照旧画成文字菜单（options 与原来一字不差）。
class_name SupplyTableSpec
extends MenuSpec

const MENU: StringName = &"harbor.supply"
## 切换装上／卸下的作答值（与原文字菜单第一行同值）。
const TOGGLE: int = -2
## 预设钮（定稿帧 15 左下，分镜问题 7 用户选 A）：淡水补满、食物补到与淡水同天数；只在装上页出现，
## 经典皮肤不会答出。规则层照逐格同一算式代填数字、逐船逐笔成交。
const PRESET_WATER: int = -3
const PRESET_FOOD: int = -4

## 卸下模式（原版的丢弃）。
var dumping: bool = false
## 每格一行，下标即作答值：HarborSupplyFlow.table 的字段
## {uid, kind, stock_units, unit, price, max_count, free_space, crew}。
var cells: Array[Dictionary] = []
## 每船一行：{uid, ship_type, type_name（TextRef，没取名的船为 null）, used, capacity}。
var ships: Array[Dictionary] = []
## 进补给以来花掉的金币（进场现金减现在现金，卸下不退钱）。
var spent: int = 0
## 现在的现金。
var money: int = 0
## 上次选的格（回到表上时焦点留在这里）；-1 为第一格。
var focus: int = -1


static func make_table(options: Array[MenuOption]) -> SupplyTableSpec:
	var spec: SupplyTableSpec = SupplyTableSpec.new()
	spec.id = MENU
	# 标题与原文字菜单相同（MenuSpec.make 的口径），场景的文字检查不受影响。
	spec.title = TextRef.ui("menu." + String(MENU))
	spec.options = options.duplicate()
	return spec


## 某船某项的格号；没有返回 -1。
func cell_index(uid: int, kind: StringName) -> int:
	for index: int in cells.size():
		var cell: Dictionary = cells[index]
		if cell.get("uid", -1) == uid and cell.get("kind", &"") == kind:
			return index
	return -1
