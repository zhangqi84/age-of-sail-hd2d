# K13 AP-1：回答与外层输入轮询次数；不持有随机源。
class_name Choice
extends RefCounted
var cancelled: bool = false
var value: int = 0
var text: String = ""
var wait_units: int = 0
## RC-447：界面“返回标题画面”确认后交的回答，只有不认取消的菜单（村落、陆地登陆）认它，直接回标题。
## 玩家的取消键不会产生它。
var leave_title: bool = false
## 点击可见父栏时，子层仍按取消处理。只在本次退层期间用于回到原选择器。
var return_menu: StringName


static func answer(selected: int = 0, waits: int = 0) -> Choice:
	var result: Choice = Choice.new()
	result.value = selected
	result.wait_units = waits
	return result


## RC-447：只供返回标题退层用的回答（见 leave_title）。
static func to_title() -> Choice:
	var result: Choice = cancel()
	result.leave_title = true
	return result


static func cancel(waits: int = 0) -> Choice:
	var result: Choice = answer(0, waits)
	result.cancelled = true
	return result
