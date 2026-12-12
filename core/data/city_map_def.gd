# K06：已导入城市地图；装载时验证，调用者取得独立副本。
class_name CityMapDef
extends RefCounted

var id: int
var map_id: int
var tileset_id: int
var width: int = 96
var height: int = 96
var tiles: Array[int] = []
var collision_meta: Array[int] = []
var doors: Array[Dictionary] = []


static func from_dict(value: Dictionary) -> CityMapDef:
	if not _validate(value):
		return null
	var result: CityMapDef = CityMapDef.new()
	result.id = value["id"]
	result.map_id = value["map_id"]
	result.tileset_id = value["tileset_id"]
	result.width = value["width"]
	result.height = value["height"]
	var tiles_value: Array = value["tiles"]
	var meta_value: Array = value["collision_meta"]
	var doors_value: Array = value["doors"]
	result.tiles.assign(tiles_value)
	result.collision_meta.assign(meta_value)
	result.doors.assign(doors_value)
	return result


## #75：9216图块的整数检查批量执行，仍保留Schema全部头字段/门与完整错误诊断。
static func _validate(value: Dictionary) -> bool:
	var spec: Dictionary = ContentSpecs.CITY_MAP
	if spec.has("allOf") or spec.has("$ref") or spec.has("const"):
		return RecordValidation.check(value, spec, {})
	var properties: Dictionary = spec["properties"]
	var tile_spec: Dictionary = properties["tiles"]
	var scalar: Dictionary = tile_spec["items"]
	# 生成契约若增加约束，自动回退通用验证，不使优化成为跳过新校验的通道。
	if (
		tile_spec.size() != 4
		or scalar.size() != 3
		or tile_spec.get("type") != "array"
		or scalar.get("type") != "integer"
		or not tile_spec.has("minItems")
		or not tile_spec.has("maxItems")
		or not scalar.has("minimum")
		or not scalar.has("maximum")
		or not value.get("tiles") is Array
	):
		return RecordValidation.check(value, spec, {})
	var tiles_value: Array = value["tiles"]
	var minimum_size: int = tile_spec["minItems"]
	var maximum_size: int = tile_spec["maxItems"]
	if tiles_value.size() < minimum_size or tiles_value.size() > maximum_size:
		return RecordValidation.check(value, spec, {})
	var minimum: float = scalar["minimum"]
	var maximum: float = scalar["maximum"]
	for tile: Variant in tiles_value:
		if not tile is int and not tile is float:
			return RecordValidation.check(value, spec, {})
		var number: float = tile
		if not is_finite(number) or floor(number) != number or number < minimum or number > maximum:
			return RecordValidation.check(value, spec, {})
	var header: Dictionary = value.duplicate()
	header.erase("tiles")
	var header_spec: Dictionary = spec.duplicate(true)
	var header_properties: Dictionary = header_spec["properties"]
	var required: Array = header_spec["required"]
	header_properties.erase("tiles")
	required.erase("tiles")
	return RecordValidation.check(header, header_spec, {})
