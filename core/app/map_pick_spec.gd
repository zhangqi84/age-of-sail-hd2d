# K13 AP-1：后续领域模块补充约束；当前仅提供强类型交互边界。
class_name MapPickSpec
extends RefCounted
## 地图选格作答点中了画出来的船时，Choice.text 写成本前缀加舰队 uid（RC-118 RCW-0209：同一格多支舰队、
## 港口格上的停港船，侦察据此认出点的是哪一艘）；没点中船时 text 为空。
const FLEET: String = "fleet:"
var id: StringName
var options: Array[MenuOption] = []


## 作答里点中的舰队 uid；没有为 -1。
static func fleet_uid(answer: Choice) -> int:
	if answer == null or not answer.text.begins_with(FLEET):
		return -1
	var tail: String = answer.text.substr(FLEET.length())
	return tail.to_int() if tail.is_valid_int() else -1
