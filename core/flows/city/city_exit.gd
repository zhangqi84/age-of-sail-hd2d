class_name CityExit
extends RefCounted
enum Kind { BUILDING, TO_SEA, INTERRUPTED }
var kind: Kind = Kind.INTERRUPTED
var building_id: int = -1
var flow_result: FlowResult


static func interrupted(result: FlowResult) -> CityExit:
	var exit: CityExit = CityExit.new()
	exit.flow_result = result
	return exit
