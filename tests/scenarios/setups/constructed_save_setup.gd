# 需求：REQ-M10-COMMAND、REQ-M13-INPUT   验收：无（#137批准6227319274构造存档基础设施）
# 构造存档，非自然开局，非原版oracle；派生存档只写隔离user目录。
class_name ConstructedSaveSetup
extends RefCounted

## RC8 验证夹具专用（主导 11-11 同意，make_verify_saves.gd）：只在 verify 为真时放行，路线与回归场景不用。
## 敌船耐久、水手（保证俘获、击沉各能打出一次）与开局钟点（若昂夜约直接到夜里）。
const VERIFY_PATTERNS: Array[String] = [
	"^/fleets/2/ships/[0-9]+/durability$",
	"^/fleets/2/ships/[0-9]+/crew$",
	"^/calendar/tick$",
]


static func build(
	data: GameData, setup: Array[Dictionary], directory: String, seed: int = 0, verify: bool = false
) -> Dictionary:
	if data == null or not directory.begins_with("user://m5a_constructed_"):
		return {"error": ERR_INVALID_PARAMETER}
	var failures: Array[String] = []
	var answers: Array[Dictionary] = [
		{"expect": "app.heroes", "choose": 0},
		{"expect": "confirm:ui:new_game.hero_confirm", "choose": 1},
		{"expect": "input_name:ui:new_game.name.0", "cancelled": true},
		{"expect": "input_name:ui:new_game.name.1", "cancelled": true},
		{"expect": "confirm:ui:new_game.name_confirm", "choose": 1}
	]
	var input: ScriptedInteraction = ScriptedInteraction.new(
		answers, func(message: String) -> void: failures.append(message)
	)
	var session: GameSession = GameSession.new(
		data, input, EventBus.new(), OS.get_environment("NEWKOUKAI2_DATA")
	)
	session.session_rng.main.seed_state = seed
	if not session.reset_title():
		return {"error": ERR_INVALID_DATA}
	var started: FlowResult = await NewGameFlow.run(session)
	if started.kind != FlowResult.Kind.OK or not failures.is_empty() or input.remaining() != 0:
		return {"error": ERR_INVALID_DATA, "failures": failures}
	if (
		session.ctx.state.player.hero_id != 0
		or session.ctx.state.fleets.size() <= 2
		or session.ctx.state.fleets[2] == session.ctx.state.player_fleet()
		or session.ctx.state.fleets[2].slot != 2
	):
		return {"error": ERR_INVALID_DATA, "reason": "仅支持若昂与既有NPC槽2"}
	var document: Dictionary = session.ctx.state.to_dict()
	var baseline: String = JSON.stringify(document, "", true).sha256_text()
	var rng_initial: Dictionary = document["rng"]
	var rng_before: Dictionary = rng_initial.duplicate(true)
	var modifications: Array[Dictionary] = []
	for change: Dictionary in setup:
		var path: String = change.get("path", "")
		var reason: String = change.get("reason", "")
		if reason.is_empty() or not change.has("old") or not change.has("new"):
			return {"error": ERR_INVALID_PARAMETER, "path": path}
		if not _allowed(path, verify) or not _apply(document, path, change["old"], change["new"]):
			return {"error": ERR_INVALID_DATA, "path": path}
		modifications.append(change.duplicate(true))
	if not EntrySelector._equal(rng_before, document["rng"]):
		return {"error": ERR_INVALID_DATA, "reason": "setup不得改变随机流"}
	var state: GameState = GameState.from_dict(document)
	if state == null:
		return {"error": ERR_INVALID_DATA}
	var store: SaveStore = SaveStore.new(UserDirSaveBackend.new(directory), data)
	var error: Error = store.save("slot_01", SaveData.capture(state, 0, &"manual", &"port"))
	var rng_after: Dictionary = document["rng"]
	return {
		"error": error,
		"slot_id": "slot_01",
		"directory": directory,
		"path": directory.path_join("slot_01.json"),
		"modifications": modifications,
		"baseline_digest": baseline,
		"rng_before": rng_before,
		"rng_after_setup": rng_after.duplicate(true)
	}


static func _allowed(path: String, verify: bool = false) -> bool:
	# 本场景仅NPC槽2；玩家若昂槽0永不进入白名单，不开放能力/财物/事件/随机。
	if (
		path
		in [
			"/fleets/2/world_x",
			"/fleets/2/world_y",
			"/fleets/2/objective",
			"/fleets/2/status_condition_6"
		]
	):
		return true
	if not verify:
		return false
	for pattern: String in VERIFY_PATTERNS:
		if RegEx.create_from_string(pattern).search(path) != null:
			return true
	return false


## RC8 验证夹具专用：存档那一刻改玩家旗舰的炮（开局玩家还没有船，只能在出港后改）。
## count 为 0 时卸光（RC-077 零炮门）；否则按造船厂装炮同一规则 ShipRules.set_cannon 装上（RC-066/067 要能击沉）。
static func set_flagship_cannons(state: GameState, cannon_type: int, count: int) -> bool:
	var fleet: Fleet = state.player_fleet()
	if fleet == null or count < 0:
		return false
	for desc: FleetShip in fleet.ships:
		if desc.slot != 0:
			continue
		desc.cannons = 0
		desc.cannon_type = 0
		return count == 0 or ShipRules.set_cannon(state, desc.ship_uid, cannon_type, count)
	return false


## RC14 验证夹具专用：存档那一刻给玩家旗舰补弹药（若昂出港时没有弹药，海战开不了炮）。
static func set_flagship_ammunition(state: GameState, amount: int) -> bool:
	var fleet: Fleet = state.player_fleet()
	if fleet == null or amount < 0:
		return false
	for desc: FleetShip in fleet.ships:
		if desc.slot != 0:
			continue
		for row: ShipInventory in state.inventories:
			if row.ship_uid == desc.ship_uid:
				row.ammunition = amount
				return true
	return false


## RC14 验证夹具专用（RCW-0212、RC-334）：存档那一刻把旗舰第一格已装的货改成 amount 单位，并按
## 原版公式重算载重缓存；超过载货量或旗舰没有货时返回假，交给调用方报失败。
static func set_flagship_cargo(state: GameState, data: GameData, amount: int) -> bool:
	var fleet: Fleet = state.player_fleet()
	if fleet == null or amount <= 0:
		return false
	for desc: FleetShip in fleet.ships:
		if desc.slot != 0:
			continue
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		var ship: Ship = state.ship(desc.ship_uid)
		var weight: int = data.gun_cargo_weight(desc.cannon_type)
		if inventory == null or ship == null or weight < 0:
			return false
		for index: int in inventory.cargo_goods_ids.size():
			if inventory.cargo_goods_ids[index] == -1 or inventory.cargo_amounts[index] <= 0:
				continue
			var before: int = inventory.cargo_amounts[index]
			inventory.cargo_amounts[index] = amount
			var load: int = ShipLoadRules.calculate(inventory, desc, weight)
			if load > ship.cargo_capacity:
				inventory.cargo_amounts[index] = before
				return false
			inventory.load_cache = load
			return true
		return false
	return false


static func _apply(document: Dictionary, path: String, old: Variant, value: Variant) -> bool:
	var parts: PackedStringArray = path.trim_prefix("/").split("/")
	var cursor: Variant = document
	for index: int in parts.size() - 1:
		if cursor is Dictionary:
			var mapping: Dictionary = cursor
			if not mapping.has(parts[index]):
				return false
			cursor = mapping[parts[index]]
		elif cursor is Array and parts[index].is_valid_int():
			var rows: Array = cursor
			var ordinal: int = parts[index].to_int()
			if ordinal < 0 or ordinal >= rows.size():
				return false
			cursor = rows[ordinal]
		else:
			return false
	if not cursor is Dictionary:
		return false
	var target: Dictionary = cursor
	var key: String = parts[-1]
	if not target.has(key) or not EntrySelector._equal(target[key], old):
		return false
	target[key] = value
	return true
