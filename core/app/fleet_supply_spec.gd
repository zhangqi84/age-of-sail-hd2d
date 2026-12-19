# 码头全舰队一键补给。一个回答携带目标天数和模式，取消与查看明细均不成交。
class_name FleetSupplySpec
extends MenuSpec

const MENU: StringName = &"harbor.fleet_supply"
const DEFAULT_DAYS: int = 30
var plan: FleetSupplyPlan


static func create(snapshot: FleetSupplyPlan) -> FleetSupplySpec:
	var spec: FleetSupplySpec = FleetSupplySpec.new()
	spec.id = MENU
	spec.title = TextRef.ui("harbor.quick.title")
	spec.plan = snapshot
	return spec


static func answer(mode: int, days: int) -> int:
	return days * FleetSupplyPlan.Mode.size() + mode
