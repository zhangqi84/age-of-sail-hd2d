# #76批准6207376700；中文15B84..15DDF。仅提交K12已算出的战斗结果。
class_name BattleWorldCommit
extends RefCounted


static func bounded(values: Dictionary, fields: Dictionary) -> bool:
	if values.is_empty():
		return false
	for key: Variant in values:
		if not fields.has(key) or not values[key] is int:
			return false
		var limits: Vector2i = fields[key]
		if values[key] < limits.x or values[key] > limits.y:
			return false
	return true


static func nation(state: GameState, identifier: int) -> NationState:
	for row: NationState in state.nations:
		if row.id == identifier:
			return row
	return null


static func fame(state: GameState) -> HeroFame:
	for row: HeroFame in state.hero_fame:
		if row.id == state.player.hero_id:
			return row
	return null


static func reject() -> bool:
	Diagnostics.warn(&"world.battle_commit_rejected")
	return false


static func relation(state: GameState, a: int, b: int) -> int:
	var row: NationState = nation(state, a)
	if row == null or b < 0 or b >= row.relations.size():
		reject()
		return 0
	return row.relations[b]


static func set_relation(state: GameState, a: int, b: int, value: int) -> bool:
	var left: NationState = nation(state, a)
	var right: NationState = nation(state, b)
	if (
		left == null
		or right == null
		or a < 0
		or b < 0
		or a >= right.relations.size()
		or b >= left.relations.size()
		or value < 0
		or value > 200
	):
		return reject()
	left.relations[b] = value
	right.relations[a] = value
	return true


static func set_fame(state: GameState, values: Dictionary) -> bool:
	var row: HeroFame = fame(state)
	var fields: Dictionary = {"piracy": Vector2i(0, 50000), "rank": Vector2i(0, 255)}
	if row == null or not bounded(values, fields):
		return reject()
	for key: String in values:
		row.set(key, values[key])
	return true


static func set_friendliness(state: GameState, identifier: int, value: int) -> bool:
	var row: HeroFame = fame(state)
	if (
		row == null
		or identifier < 0
		or identifier >= row.relations.size()
		or value < 0
		or value > 200
	):
		return reject()
	row.relations[identifier] = value
	return true


static func fleet(state: GameState, uid: int, values: Dictionary) -> bool:
	var row: Fleet = state.fleet(uid)
	var fields: Dictionary = {
		"strength": Vector2i(0, 255),
		# 中文战利品F22是s16；与Fleet schema一致，K12在边界前回绕。
		"goods_amount": Vector2i(-32768, 32767),
		"goods_id": Vector2i(-1, 2147483647),
		"objective": Vector2i(0, 255),
		"objective_argument": Vector2i(0, 255)
	}
	var numeric: Dictionary = values.duplicate()
	if numeric.has("status_condition_0"):
		if not numeric["status_condition_0"] is bool:
			return reject()
		numeric.erase("status_condition_0")
	if (
		row == null
		or values.is_empty()
		or (not numeric.is_empty() and not bounded(numeric, fields))
	):
		return reject()
	for key: String in values:
		row.set(key, values[key])
	return true
