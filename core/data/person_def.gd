# C-8：静态定义只读副本；字段来自数据契约。
class_name PersonDef
extends RefCounted

var id: int:
	get:
		return _values["id"]

var key: String:
	get:
		return _values["key"]

var _values: Dictionary = {}


func _init(values: Dictionary = {}) -> void:
	_values = values.duplicate(true)
