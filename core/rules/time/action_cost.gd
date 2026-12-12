class_name ActionCost
extends RefCounted

enum Kind { CITY_BUILDING, CITY_REST, SEA_STEP, BATTLE_ROUND, CUSTOM }
var kind: Kind = Kind.CUSTOM
var ticks: int = 0
var source: StringName


## ticks 是已抽取成本；run_advance 不再次抽取，子菜单也不重复收费。
static func make(cost_kind: Kind, count: int, origin: StringName) -> ActionCost:
	var result: ActionCost = ActionCost.new()
	result.kind = cost_kind
	result.ticks = count
	result.source = origin
	return result
