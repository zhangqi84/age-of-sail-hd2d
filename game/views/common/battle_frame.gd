# #133：同步领域事件的画面快照，防止下一事件提交状态后覆盖待播画面。
class_name BattleFrame
extends RefCounted
var event: GameEvent
var battle: BattleState
var units: Array[BattleUnit] = []
## 视窗外敌舰所在格（方位箭头）。
var offscreen_enemies: Array[Vector2i] = []
var terrain_classes: PackedByteArray = []


static func capture(
	source: CombatService, message: GameEvent, terrain: PackedByteArray = []
) -> BattleFrame:
	var frame: BattleFrame = BattleFrame.new()
	frame.event = message
	var state: BattleState = source.get_battle_state()
	if state == null:
		return frame
	frame.terrain_classes = capture_terrain(source) if terrain.is_empty() else terrain
	frame.battle = BattleState.new()
	frame.battle.viewport = state.viewport
	frame.battle.wind_direction = state.wind_direction
	frame.battle.wind_strength = state.wind_strength
	frame.battle.round_seq = state.round_seq
	frame.battle.round_number = state.round_number
	frame.offscreen_enemies = source.list_offscreen_enemy_cells()
	# 可见判定只在core查询中执行；这里仅复制表现用字段。
	for source_unit: BattleUnit in source.list_visible_units():
		var unit: BattleUnit = BattleUnit.new()
		unit.ship_uid = source_unit.ship_uid
		unit.fleet_ship_uid = source_unit.fleet_ship_uid
		unit.position = source_unit.position
		unit.direction = source_unit.direction
		unit.side = source_unit.side
		unit.ordinal = source_unit.ordinal
		unit.durability = source_unit.durability
		unit.crew = source_unit.crew
		unit.ammunition = source_unit.ammunition
		frame.units.append(unit)
	return frame


static func capture_terrain(source: CombatService) -> PackedByteArray:
	var classes: PackedByteArray = []
	classes.resize(BattleMap.WIDTH * BattleMap.HEIGHT)
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			classes[y * BattleMap.WIDTH + x] = source.get_terrain_class(Vector2i(x, y))
	return classes
