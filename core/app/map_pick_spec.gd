# K13 AP-1：后续领域模块补充约束；当前仅提供强类型交互边界。
class_name MapPickSpec
extends RefCounted
## 地图选格作答点中了画出来的船时，Choice.text 写成本前缀加舰队 uid（RC-118 RCW-0209：同一格多支舰队、
## 港口格上的停港船，侦察据此认出点的是哪一艘）；没点中船时 text 为空。
const FLEET: String = "fleet:"
## 海上任意点点击画面内选框外目标格时，Choice.text 写成本前缀加 "x,y"（世界格）。
const WORLD_CELL: String = "cell:"
## 海上任意点选点态点到跨 720 格分段/东西环绕目标时，取消选点并交由视图 seam 逐步过段。
const SEAM_HANDOFF: String = "seam_handoff"
var id: StringName
var options: Array[MenuOption] = []


## 作答里点中的舰队 uid；没有为 -1。
static func fleet_uid(answer: Choice) -> int:
	if answer == null or not answer.text.begins_with(FLEET):
		return -1
	var tail: String = answer.text.substr(FLEET.length())
	return tail.to_int() if tail.is_valid_int() else -1


## 编码世界格为 Choice.text。
static func encode_world_cell(cell: Vector2i) -> String:
	return "%s%d,%d" % [WORLD_CELL, cell.x, cell.y]


## 作答里点中的世界格；没有或格式无效返回 (-1, -1)。
static func world_cell(answer: Choice) -> Vector2i:
	if answer == null or not answer.text.begins_with(WORLD_CELL):
		return Vector2i(-1, -1)
	var parts: PackedStringArray = answer.text.substr(WORLD_CELL.length()).split(",")
	if parts.size() != 2 or not parts[0].is_valid_int() or not parts[1].is_valid_int():
		return Vector2i(-1, -1)
	return Vector2i(parts[0].to_int(), parts[1].to_int())


## 是否为跨分段选点交接（与普通取消区分：普通取消保留原自动航行，跨段交接须中止旧航线并转入逐步跨段）。
static func is_seam_handoff(answer: Choice) -> bool:
	return answer != null and answer.cancelled and answer.text == SEAM_HANDOFF
