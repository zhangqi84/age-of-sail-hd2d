# K02：由 tools/schema/generate_models.py 生成；字段来源见 data-fields.md。
# 原记录族：MOD03:DOS-CH:FIELD:fleets
class_name Fleet
extends RefCounted

## 现代身份/派生；写入者 K07
var slot: int = 0
## 现代身份/派生；写入者 K07
var uid: int = 0
## fleets:00；写入者 K07
var world_x: int = 0
## fleets:02；写入者 K07
var world_y: int = 0
## fleets:04；写入者 K07
var target_x: int = 0
## fleets:06；写入者 K07
var target_y: int = 0
## fleets:08；写入者 K07
var waypoint_x: int = 0
## fleets:0A；写入者 K07
var waypoint_y: int = 0
## fleets:0E；写入者 K07
var step_error: int = 0
## fleets:0C；写入者 K07
var route_slot: int = 0
## fleets:0C；写入者 K07
var route_filled: Array[bool] = []
## fleets:0C；写入者 K07
var route_reserved_a: bool = false
## fleets:0C；写入者 K07
var route_view_preserved: bool = false
## fleets:0C；写入者 K07
var reset_step: bool = false
## fleets:0C；写入者 K07
var route_reserved_b: bool = false
## fleets:0C；写入者 K07
var route_reaches_destination: bool = false
## fleets:0C；写入者 K07
var route_reserved_c: bool = false
## fleets:0C；写入者 K07
var exact_target: bool = false
## fleets:0C；写入者 K07
var rebuild_route: bool = false
## fleets:0C；写入者 K07
var waypoint_active: bool = false
## fleets:10；写入者 K07
var route_nodes: Array[int] = []
## fleets:18；写入者 K07
var fraction_x: int = 0
## fleets:19；写入者 K07
var fraction_y: int = 0
## fleets:1A；写入者 K07
var heading: int = 0
## fleets:1B；写入者 K10
var objective: int = 0
## fleets:1C；写入者 K10
var objective_argument: int = 0
## fleets:1D；写入者 K10
var item_ids: Array[int] = []
## fleets:21；写入者 K10
var goods_id: int = 0
## fleets:22；写入者 K10
var goods_amount: int = 0
## fleets:24；写入者 K10
var money_hundreds: int = 0
## fleets:26；写入者 K10
var home_port_id: int = 0
## fleets:27；写入者 K10
var port_wait_days: int = 0
## fleets:28；写入者 K10
var strength: int = 0
## fleets:2A；写入者 K09
var admiral_id: int = 0
## fleets:29；写入者 K10
var status_condition_0: bool = false
## fleets:29；写入者 K10
var status_condition_1: bool = false
## fleets:29；写入者 K10
var status_condition_2: bool = false
## fleets:29；写入者 K10
var status_condition_3: bool = false
## fleets:29；写入者 K10
var status_condition_4: bool = false
## fleets:29；写入者 K10
var status_condition_5: bool = false
## fleets:29；写入者 K10
var status_condition_6: bool = false
## fleets:29；写入者 K10
var status_condition_7: bool = false
## fleets:2B；写入者 K09
var ships: Array[FleetShip] = []


func to_dict() -> Dictionary:
	var result: Dictionary = {}
	result["slot"] = slot
	result["uid"] = uid
	result["world_x"] = world_x
	result["world_y"] = world_y
	result["target_x"] = target_x
	result["target_y"] = target_y
	result["waypoint_x"] = waypoint_x
	result["waypoint_y"] = waypoint_y
	result["step_error"] = step_error
	result["route_slot"] = route_slot
	result["route_filled"] = route_filled.duplicate()
	result["route_reserved_a"] = route_reserved_a
	result["route_view_preserved"] = route_view_preserved
	result["reset_step"] = reset_step
	result["route_reserved_b"] = route_reserved_b
	result["route_reaches_destination"] = route_reaches_destination
	result["route_reserved_c"] = route_reserved_c
	result["exact_target"] = exact_target
	result["rebuild_route"] = rebuild_route
	result["waypoint_active"] = waypoint_active
	result["route_nodes"] = route_nodes.duplicate()
	result["fraction_x"] = fraction_x
	result["fraction_y"] = fraction_y
	result["heading"] = heading
	result["objective"] = objective
	result["objective_argument"] = objective_argument
	result["item_ids"] = item_ids.duplicate()
	result["goods_id"] = goods_id
	result["goods_amount"] = goods_amount
	result["money_hundreds"] = money_hundreds
	result["home_port_id"] = home_port_id
	result["port_wait_days"] = port_wait_days
	result["strength"] = strength
	result["admiral_id"] = admiral_id
	result["status_condition_0"] = status_condition_0
	result["status_condition_1"] = status_condition_1
	result["status_condition_2"] = status_condition_2
	result["status_condition_3"] = status_condition_3
	result["status_condition_4"] = status_condition_4
	result["status_condition_5"] = status_condition_5
	result["status_condition_6"] = status_condition_6
	result["status_condition_7"] = status_condition_7
	var ships_rows: Array[Dictionary] = []
	for entry: FleetShip in ships:
		ships_rows.append(entry.to_dict())
	result["ships"] = ships_rows
	return result


static func from_dict(data: Dictionary) -> Fleet:
	var spec: Dictionary = ContentSpecs.DEFINITIONS["Fleet"]
	if not RecordValidation.check(data, spec, ContentSpecs.DEFINITIONS):
		return null
	var result: Fleet = Fleet.new()
	result.slot = data["slot"]
	result.uid = data["uid"]
	result.world_x = data["world_x"]
	result.world_y = data["world_y"]
	result.target_x = data["target_x"]
	result.target_y = data["target_y"]
	result.waypoint_x = data["waypoint_x"]
	result.waypoint_y = data["waypoint_y"]
	result.step_error = data["step_error"]
	result.route_slot = data["route_slot"]
	var route_filled_values: Array = data["route_filled"]
	result.route_filled.assign(route_filled_values)
	result.route_reserved_a = data["route_reserved_a"]
	result.route_view_preserved = data["route_view_preserved"]
	result.reset_step = data["reset_step"]
	result.route_reserved_b = data["route_reserved_b"]
	result.route_reaches_destination = data["route_reaches_destination"]
	result.route_reserved_c = data["route_reserved_c"]
	result.exact_target = data["exact_target"]
	result.rebuild_route = data["rebuild_route"]
	result.waypoint_active = data["waypoint_active"]
	var route_nodes_values: Array = data["route_nodes"]
	result.route_nodes.assign(route_nodes_values)
	result.fraction_x = data["fraction_x"]
	result.fraction_y = data["fraction_y"]
	result.heading = data["heading"]
	result.objective = data["objective"]
	result.objective_argument = data["objective_argument"]
	var item_ids_values: Array = data["item_ids"]
	result.item_ids.assign(item_ids_values)
	result.goods_id = data["goods_id"]
	result.goods_amount = data["goods_amount"]
	result.money_hundreds = data["money_hundreds"]
	result.home_port_id = data["home_port_id"]
	result.port_wait_days = data["port_wait_days"]
	result.strength = data["strength"]
	result.admiral_id = data["admiral_id"]
	result.status_condition_0 = data["status_condition_0"]
	result.status_condition_1 = data["status_condition_1"]
	result.status_condition_2 = data["status_condition_2"]
	result.status_condition_3 = data["status_condition_3"]
	result.status_condition_4 = data["status_condition_4"]
	result.status_condition_5 = data["status_condition_5"]
	result.status_condition_6 = data["status_condition_6"]
	result.status_condition_7 = data["status_condition_7"]
	var ships_values: Array = data["ships"]
	for entry: Dictionary in ships_values:
		result.ships.append(FleetShip.from_dict(entry))
	return result
