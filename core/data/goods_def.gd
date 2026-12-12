# C-8：商品的类别与名称；价格依贸易区域和港口变化，不设虚构统一基价。
class_name GoodsDef
extends RefCounted

var id: int:
	get:
		return _values["id"]
var key: String:
	get:
		return _values["key"]
var category: int:
	get:
		return _values["category"]
var name: TextRef:
	get:
		var identifier: String = _values["name_text_id"]
		return TextRef.of(StringName(identifier))

var _values: Dictionary = {}


func _init(values: Dictionary = {}) -> void:
	_values = values.duplicate(true)
