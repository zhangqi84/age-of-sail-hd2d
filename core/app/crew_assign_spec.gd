# RC-155 C 打磨 V2：酒馆招募后分配水手的整屏画面（产品差异 DEC-CREW-ASSIGN-SCREEN）。
# 把原版招募输数（2A9D6 招募模式：2A8EB 面板加 AB2A 输数）与舰队“水手比例”（1fea:F49D）合在一屏，
# 规则不变：只定这条船的总人数，三个岗位按比例自动算。作答走 UiPort.choose：
# - value ≥ 0：确定总人数（等同原版输数，不取随机）；
# - value < 0：比例箭头（ratio_answer 编码），规则层即时写回比例后再问一次（等同 F49D 菜单，取随机）；
# - 取消：不改人数，回选船；已改的比例保留（与原版一样，比例每按一次就写回）。
# 数值都是整数，界面负责排版；随总人数变化的岗位人数、待分配人数用本类的纯函数算，不在界面里写规则。
class_name CrewAssignSpec
extends MenuSpec

const MENU: StringName = &"pub.crew.assign"
## 岗位行：驾驶、瞭望、甲板（同 CrewRules.ratios 的次序）。
const ROWS: int = 3

var ship_uid: int = -1
## 船型 ID 与船型名：界面取船图（缺图只画羊皮纸），剖面图标题写船型名。
var ship_type: int = -1
var ship_type_name: TextRef
## 剖面图依次试用的船型（ui-hd2d.md §6.5.1 回退规则）：本船型 → 帆型相同、最多船员最接近的
## （一样接近取小号）→ 西班牙大帆船。界面取第一个有剖面图的，借图连锚点一起用，标题仍写本船型名。
var profile_candidates: Array[int] = []
## 船长（中文 48248“船长:{0:s}”）；没有船长为 null。
var captain: TextRef
## 这条船现有水手、可设范围（0 到 min(船容量, 现有 + 待分配)）、船容量上限与船型最少水手（4827F）。
var current: int = 0
var minimum: int = 0
var maximum: int = 0
var capacity: int = 0
var required: int = 0
## 进画面时还没分到船上的新雇水手。
var pool: int = 0
## 驾驶、瞭望、甲板的比例（%），三者和为 100。
var ratios: Array[int] = [0, 0, 100]
## 经典皮肤退回原版样式：面板加输数（prompt 作流程标识，同 input_number 的问句）。
var prompt: TextRef
var panel: InfoPanelSpec


static func make_assign(name: TextRef) -> CrewAssignSpec:
	var spec: CrewAssignSpec = CrewAssignSpec.new()
	spec.id = MENU
	spec.title = name
	return spec


## 比例箭头作答：row 为岗位行，direction 为 -1 或 1。
static func ratio_answer(row: int, direction: int) -> int:
	return -2 - (row * 2 + (1 if direction > 0 else 0))


## 解出比例箭头：返回 [row, direction]；不是比例作答返回空数组。
static func ratio_of(value: int) -> Array[int]:
	var code: int = -2 - value
	if code < 0 or code >= ROWS * 2:
		return []
	return [IntOps.div_trunc(code, 2), 1 if code % 2 == 1 else -1]


## 比例滑条直接设值作答：row 为岗位行（0..2），percent 为 0..100，与总人数（≥0）和单步箭头（-2..-7）互斥。
static func ratio_set_answer(row: int, percent: int) -> int:
	return -1000 - row * 1000 - clampi(percent, 0, 100)


## 解出比例滑条直接设值：返回 [row, percent]；不是直接设值返回空数组。
static func ratio_set_of(value: int) -> Array[int]:
	for row: int in ROWS:
		var high: int = -1000 - row * 1000
		var low: int = high - 100
		if value >= low and value <= high:
			return [row, high - value]
	return []


## 总人数为 total 时三个岗位的人数（驾驶、瞭望取整，甲板拿余数）。
func counts(total: int) -> Array[int]:
	return CrewRules.split(total, ratios[0], ratios[1])


## 总人数为 total 时还剩多少新雇水手没分配。
func remaining(total: int) -> int:
	return pool + current - total
