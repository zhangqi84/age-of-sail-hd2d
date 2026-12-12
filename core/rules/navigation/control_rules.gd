# MOD05:R05 controls/contracts.json：保留opaque0100，不建全局废位/40写入口。
class_name ControlRules
extends RefCounted


static func manual(control: VoyageControl, fleet: Fleet, heading: int) -> bool:
	if heading < 0 or heading > 7:
		return false
	control.anchored = false
	control.auto_navigation = false
	fleet.heading = heading
	return true


static func toggle_anchor(control: VoyageControl) -> void:
	if control.anchored:
		control.anchored = false
	else:
		control.anchored = true
		control.auto_navigation = false


static func view_reset(fleet: Fleet) -> void:
	# 原整word=(old&0100)|4000，坐标/路线节点不属于该word。
	fleet.route_slot = 0
	fleet.route_filled = [false, false, false, false]
	fleet.reset_step = false
	fleet.route_reaches_destination = false
	fleet.exact_target = false
	fleet.rebuild_route = true
	fleet.waypoint_active = false
	fleet.route_reserved_a = false
	fleet.route_reserved_b = false
	fleet.route_reserved_c = false


static func route_cursor(fleet: Fleet) -> int:
	if fleet.route_slot < 0 or fleet.route_slot > 3:
		Diagnostics.warn(&"navigation.invalid_route_cursor", {"slot": fleet.route_slot})
		return -1
	return fleet.route_slot
