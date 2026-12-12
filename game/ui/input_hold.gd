# RC-384：模态面板（退出问句、设置、回想画廊）开着时，菜单与正文框的 active 一律压着。
# 流程在面板下自己打开的菜单、正文只记下来，面板全关后才生效；不能按面板打开前的旧值还原——
# 片头中点 ×、片头结束才出的标题菜单会抢走输入，答“否”后又被旧值关掉。
class_name InputHold
extends RefCounted

var _owners: Dictionary[StringName, bool] = {}
var _wanted: bool = false


## 宿主 active 的 setter 经此：压着时只记下，返回 false。
func filter(value: bool) -> bool:
	if _owners.is_empty():
		return value
	_wanted = value
	return false


## 宿主是否有内容在等（active，或被压着、放开后会 active）。
func waits(active: bool) -> bool:
	return active if _owners.is_empty() else _wanted


## target 为带 active 的菜单或正文框；同一面板重复压着无妨。
func take(target: Node, owner: StringName) -> void:
	var active: bool = target.get(&"active")
	var current: bool = waits(active)
	if _owners.is_empty():
		target.set(&"active", false)
	_owners[owner] = true
	_wanted = current


func release(target: Node, owner: StringName) -> void:
	if not _owners.erase(owner) or not _owners.is_empty():
		return
	target.set(&"active", _wanted)
