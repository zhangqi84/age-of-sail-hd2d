# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:prefix
class_name WorldState
extends RefCounted

## 中文1BAEA 海窗原点 DS1006/1008；写入者 K10
var saved_sea_x: int = -1
## 中文1BAEA 海窗原点 DS1006/1008；写入者 K10
var saved_sea_y: int = -1
## 中文 DS:C776 补给港沿用的上次普通港（原版不进存档，现代化改为存档）；写入者 K13
var supply_price_port_id: int = -1
## prefix:0A；写入者 K13
var current_port_id: int = 0
## prefix:0B；写入者 K13
var loaded_port_id: int = 0
## prefix:144；写入者 K10
var charted_cells: Array[bool] = []
## prefix:3A2；写入者 K10
var charted_nodes: Array[bool] = []
## prefix:36A；写入者 K10
var total_charted: int = 0
## prefix:36C；写入者 K10
var unreported_charted: int = 0
## prefix:36E；写入者 K10
var event_x: Array[int] = []
## prefix:370；写入者 K10
var event_y: Array[int] = []
## prefix:396；写入者 K10
var event_types: Array[int] = []
## prefix:3A0；写入者 K10
var event_cursor: int = 0


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	if saved_sea_x != -1:
		result["saved_sea_x"] = saved_sea_x
	if saved_sea_y != -1:
		result["saved_sea_y"] = saved_sea_y
	if supply_price_port_id != -1:
		result["supply_price_port_id"] = supply_price_port_id
	result["current_port_id"] = current_port_id
	result["loaded_port_id"] = loaded_port_id
	result["charted_cells"] = charted_cells.duplicate()
	result["charted_nodes"] = charted_nodes.duplicate()
	result["total_charted"] = total_charted
	result["unreported_charted"] = unreported_charted
	result["event_x"] = event_x.duplicate()
	result["event_y"] = event_y.duplicate()
	result["event_types"] = event_types.duplicate()
	result["event_cursor"] = event_cursor
	return result


static func from_dict(data: Dictionary) -> WorldState:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["WorldState"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: WorldState = WorldState.new()
	result.saved_sea_x = data.get("saved_sea_x", -1)
	result.saved_sea_y = data.get("saved_sea_y", -1)
	result.supply_price_port_id = data.get("supply_price_port_id", -1)
	result.current_port_id = data["current_port_id"]
	result.loaded_port_id = data["loaded_port_id"]
	var charted_cells_values: Array = data["charted_cells"]
	result.charted_cells.assign(charted_cells_values)
	var charted_nodes_values: Array = data["charted_nodes"]
	result.charted_nodes.assign(charted_nodes_values)
	result.total_charted = data["total_charted"]
	result.unreported_charted = data["unreported_charted"]
	var event_x_values: Array = data["event_x"]
	result.event_x.assign(event_x_values)
	var event_y_values: Array = data["event_y"]
	result.event_y.assign(event_y_values)
	var event_types_values: Array = data["event_types"]
	result.event_types.assign(event_types_values)
	result.event_cursor = data["event_cursor"]
	return result
