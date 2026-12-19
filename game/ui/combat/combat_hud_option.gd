# 战斗界面面板的一项指令（docs/art/ui-hd2d.md §6.8、§6.9）。文字由视图按当前语言格式化好；
# 面板按下后把 action、value 原样经 HdCombatHud.command 交回视图，视图再走原有的命令通道。
class_name CombatHudOption
extends RefCounted

var text: String = ""
var action: StringName = &""
var value: int = 0
var hint: Array[TextRef] = []
var enabled: bool = true
## 图标键（清单 id 去掉 "icon." 前缀，如 "combat.attack"）；空串时面板按 action 取默认，缺图留空位。
var icon_key: String = ""


static func make(
	label: String, command: StringName, number: int, usable: bool = true, icon: String = ""
) -> CombatHudOption:
	var option: CombatHudOption = CombatHudOption.new()
	option.text = label
	option.action = command
	option.value = number
	option.enabled = usable
	option.icon_key = icon
	return option
