# C-8：静态定义只读副本；字段来自数据契约。
class_name DiscoveryDef
extends RefCounted

var id: int:
	get:
		return _values["id"]

var world_x: int:
	get:
		return _values["world_x"]

var world_y: int:
	get:
		return _values["world_y"]

var difficulty: int:
	get:
		return _values["difficulty"]

var category: int:
	get:
		return _values["category"]

var key: String:
	get:
		return _values["key"]

## NAV-12 / HD2D-33：发现卡图片 ID（docs/art/discoveries.md 3.1）。原版条目 original:discovery:{id}
## 用 discovery:{id}；内容包条目用 {key}:card，不写死 0..99（R9）。
var picture_id: StringName:
	get:
		if key == "original:discovery:%d" % id:
			return StringName("discovery:%d" % id)
		return StringName("%s:card" % key)

var _values: Dictionary = {}


func _init(values: Dictionary = {}) -> void:
	_values = values.duplicate(true)
