class_name VoyageEnd
extends RefCounted
enum Kind { ARRIVED, LANDED, INTERRUPTED }
var kind: Kind = Kind.INTERRUPTED
var port_id: int = -1
var site_id: int = -1
var flow_result: FlowResult = FlowResult.make()


static func interrupted(result: FlowResult) -> VoyageEnd:
	var ending: VoyageEnd = VoyageEnd.new()
	ending.flow_result = result
	return ending
