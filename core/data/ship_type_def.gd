# C-8：静态定义只读副本；字段来自数据契约。
class_name ShipTypeDef
extends RefCounted

var id: int:
	get:
		return _values["id"]

var name_text_id: String:
	get:
		return _values["name_text_id"]

var description_text_id: String:
	get:
		return _values["description_text_id"]

var industry_requirement_factor: int:
	get:
		return _values["industry_requirement_factor"]

var base_durability: int:
	get:
		return _values["base_durability"]

var base_rudder: int:
	get:
		return _values["base_rudder"]

var base_sails: int:
	get:
		return _values["base_sails"]

var max_crew_tens: int:
	get:
		return _values["max_crew_tens"]

var min_crew: int:
	get:
		return _values["min_crew"]

var capacity: int:
	get:
		return _values["capacity"]

var cannon_slots: int:
	get:
		return _values["cannon_slots"]

var wind_matrix_column: int:
	get:
		return _values["wind_matrix_column"]

var base_price_units: int:
	get:
		return _values["base_price_units"]

var key: String:
	get:
		return _values["key"]

var template_name_text_id: String:
	get:
		return _values["template_name_text_id"]

var template_material: int:
	get:
		return _values["template_material"]

var template_crew_capacity: int:
	get:
		return _values["template_crew_capacity"]

var template_wind_floor_disabled: bool:
	get:
		return _values["template_wind_floor_disabled"]

var template_navigation_condition_8: bool:
	get:
		return _values["template_navigation_condition_8"]

var template_navigation_condition_32: bool:
	get:
		return _values["template_navigation_condition_32"]

var template_navigation_condition_64: bool:
	get:
		return _values["template_navigation_condition_64"]

var template_navigation_condition_128: bool:
	get:
		return _values["template_navigation_condition_128"]

var name: TextRef:
	get:
		return TextRef.of(StringName(name_text_id))

var _values: Dictionary = {}


func _init(values: Dictionary = {}) -> void:
	_values = values.duplicate(true)


## MOD03:DOS-CH:FIELD:ship-types:04；原单位十人。
func max_crew_count() -> int:
	return max_crew_tens * 10
