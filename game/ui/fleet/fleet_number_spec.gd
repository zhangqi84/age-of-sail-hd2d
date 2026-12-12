# A3 ⑩ 舰队人事一屏里的数量题（定稿帧 18 水手编组、20 酬金设定）：规则层照旧调 input_number，
# 一屏在场时交互层把这一问改成这张规格交给同一屏，就地用滑条与圆钮作答；答案就是数量，取消语义不变。
class_name FleetNumberSpec
extends MenuSpec

const MENU: StringName = &"fleet.panel.number"

var prompt: TextRef
var minimum: int = 0
var maximum: int = 0
var initial: int = 0
## 作答前刚说的那句（如会计问薪），面板代替对白框写出来；没有为空。
var spoken: String = ""


static func make_number(question: TextRef, low: int, high: int, start: int) -> FleetNumberSpec:
	var spec: FleetNumberSpec = FleetNumberSpec.new()
	spec.id = MENU
	spec.title = question
	spec.prompt = question
	spec.minimum = low
	spec.maximum = maxi(low, high)
	spec.initial = clampi(start, spec.minimum, spec.maximum)
	return spec
