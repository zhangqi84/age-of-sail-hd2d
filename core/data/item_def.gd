# C-8：静态定义只读副本；字段来自数据契约。
class_name ItemDef
extends RefCounted

var id: int:
	get:
		return _values["id"]

var name_text_id: String:
	get:
		return _values["name_text_id"]

var image_selector: int:
	get:
		return _values["image_selector"]

var price_hundreds: int:
	get:
		return _values["price_hundreds"]

var category: int:
	get:
		return _values["category"]

var key: String:
	get:
		return _values["key"]

var permit_nation_id: int:
	get:
		return _values["permit_nation_id"]

var name: TextRef:
	get:
		return TextRef.of(StringName(name_text_id))

var _values: Dictionary = {}


func _init(values: Dictionary = {}) -> void:
	_values = values.duplicate(true)
