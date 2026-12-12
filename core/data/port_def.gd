# C-8：静态定义只读副本；字段来自数据契约。
class_name PortDef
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

var key: String:
	get:
		return _values["key"]

var map_id: int:
	get:
		return _values["map_id"]

var tileset_id: int:
	get:
		return _values["tileset_id"]

var _values: Dictionary = {}


func _init(values: Dictionary = {}) -> void:
	_values = values.duplicate(true)
