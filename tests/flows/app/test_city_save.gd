# 需求：REQ-M11-PERSIST、REQ-M05-CITY   验收：ACC-M11-PERSIST、ACC-X-SAVE-RECOVER
# DEC-CITY-SAVE（RC-133，用户 2026-10-30）：港内漫步可手动存读档，读回照完整进港流程后放回站位。
extends GutTest

const WalkInput = preload("res://tests/support/city_walk_fixture_input.gd")
const SAVED_FRACTION: Vector2i = Vector2i(12, 47)
const SAVED_DIRECTION: int = 1


## city_input 应答带 poke 时先改写漫步站位（模拟玩家已走到别处），带 inspect 时记下此刻站位；
## 两者都按 cancelled 应答，漫步流程直接继续等待，不推进时间、不抽随机。
class Snapshot:
	extends RefCounted
	var position: Vector2i
	var camera: Vector2i
	var fraction: Vector2i
	var direction: int
	var actors: int


class CityProbe:
	extends WalkInput
	var walk_seen: Array[Snapshot] = []

	func city_input() -> CityCommand:
		var head: Dictionary = _answers[0] if not _answers.is_empty() else {}
		var ctx: FlowContext = _context.get_ref() if _context != null else null
		if ctx != null and head.get("expect", "") == "city_input":
			var walk: CityWalkState = ctx.services.city.get_walk_state()
			if head.get("poke", false) and walk != null:
				walk.relative = _walkable_target(walk)
				walk.fraction = SAVED_FRACTION
				walk.direction = SAVED_DIRECTION
			if head.get("inspect", false) and walk != null:
				var shot: Snapshot = Snapshot.new()
				shot.position = walk.position()
				shot.camera = walk.camera
				shot.fraction = walk.fraction
				shot.direction = walk.direction
				shot.actors = walk.actors.size()
				walk_seen.append(shot)
		return await super.city_input()

	## 离入口最近、可通行且不是入口格的一格（相对镜头），保证读回后位置与入口不同。
	func _walkable_target(walk: CityWalkState) -> Vector2i:
		var start: Vector2i = walk.position()
		for radius: int in range(1, 8):
			for dy: int in range(-radius, radius + 1):
				for dx: int in range(-radius, radius + 1):
					var cell: Vector2i = start + Vector2i(dx, dy)
					if cell != start and not CityMapRules.is_blocked(walk.map, cell):
						return cell - walk.camera
		return walk.relative


func session_for(answers: Array[Dictionary], store: SaveStore = null) -> GameSession:
	var input: CityProbe = CityProbe.new(answers, fail_test)
	var session: GameSession = GameSession.new(
		GameData.load_from(CityFixture.package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.world.current_port_id = 0
	# 模板状态的船队坐标在海图外，读档时重建的海上原点会越界；给一个合法的已存原点。
	session.ctx.state.world.saved_sea_x = 0
	session.ctx.state.world.saved_sea_y = 0
	session.phase = GameFlow.Phase.PORT
	session.save_store = store if store != null else SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 1
	input.bind_context(session.ctx)
	return session


func save_answers() -> Array[Dictionary]:
	return [
		{"expect": "city_input", "cancelled": true, "poke": true},
		{"expect": "city_input", "action": "side_menu", "choose": 3},
		{"expect": "city.sidebar.options", "choose": 5},
		{"expect": "city.sidebar.functions", "choose": 1},
		{"expect": "app.save", "choose": 0},
		{"expect": "city.sidebar.functions", "cancelled": true},
		{"expect": "city.sidebar.options", "cancelled": true},
		{"expect": "city_input", "cancelled": true, "inspect": true},
		{"expect": "city_input", "stop_walk": true}
	]


func _pair(mark: Dictionary, prefix: String) -> Vector2i:
	var x: int = mark[prefix + "_x"]
	var y: int = mark[prefix + "_y"]
	return Vector2i(x, y)


func entrance(session: GameSession) -> Vector2i:
	var walk: CityWalkState = CityWalkRules.enter(session.data.city_map(0), 0)
	return walk.position()


## ACC-M11-PERSIST-C23
## 港内功能菜单“储存档案”“取出存档”开放；存档写 resume_point=city 与站位，回功能菜单，不推进时间也不抽随机。
func test_city_function_menu_saves_walk_position_without_time_or_random() -> void:
	var session: GameSession = session_for(save_answers())
	var tick: int = session.ctx.state.calendar.tick
	await PortFlow.run(session)
	var input: CityProbe = session.interaction
	assert_eq(input.remaining(), 0)
	for menu: MenuSpec in input.menus:
		if menu.id == &"city.sidebar.functions":
			assert_true(menu.options[1].enabled)
			assert_true(menu.options[2].enabled)
	assert_false(session.manual_save_open, "离开功能菜单即关闭保存点")
	var loaded: SaveLoadResult = session.save_store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_eq(loaded.data.kind, &"manual")
	assert_eq(loaded.data.resume_point, &"city")
	var mark: Dictionary = loaded.data.city
	var seen: Snapshot = input.walk_seen[0]
	var camera: Vector2i = seen.camera
	var position: Vector2i = seen.position
	var port_id: int = mark["port_id"]
	assert_eq(port_id, 0)
	assert_eq(_pair(mark, "camera"), camera)
	assert_eq(_pair(mark, "relative"), position - camera)
	assert_eq(_pair(mark, "fraction"), SAVED_FRACTION)
	var direction: int = mark["direction"]
	assert_eq(direction, SAVED_DIRECTION)
	assert_ne(position, entrance(session), "存的是走动后的站位")
	assert_eq(session.ctx.state.calendar.tick, tick)


## ACC-M11-PERSIST-C23
## 读城内档：照完整进港流程（先写进港自动档、路人按进港初态摆放），最后放回存档站位、格内位置与朝向。
func test_city_save_load_roundtrip_restores_position_after_full_entry() -> void:
	var first: GameSession = session_for(save_answers())
	await PortFlow.run(first)
	var saved: Snapshot = (first.interaction as CityProbe).walk_seen[0]
	var store: SaveStore = first.save_store
	var second: GameSession = session_for(
		[
			{"expect": "city_input", "cancelled": true, "inspect": true},
			{"expect": "city_input", "stop_walk": true}
		],
		store
	)
	second.ctx.state.world.current_port_id = -1
	second.phase = GameFlow.Phase.SEA
	assert_true(SaveEntryFlow.adopt_loaded(second, store.load("slot_01")))
	assert_eq(second.resume_point, &"city")
	second.phase = GameFlow.Phase.PORT
	(second.interaction as CityProbe).bind_context(second.ctx)
	await PortFlow.run(second)
	var input: CityProbe = second.interaction
	assert_eq(input.remaining(), 0)
	var restored: Snapshot = input.walk_seen[0]
	assert_eq(restored.position, saved.position)
	assert_eq(restored.camera, saved.camera)
	assert_eq(restored.fraction, SAVED_FRACTION)
	assert_eq(restored.direction, SAVED_DIRECTION)
	assert_gt(restored.actors, 0, "路人按进港初态重摆")
	var auto: SaveLoadResult = store.load("auto_1")
	assert_eq(auto.error, OK, "读城内档照常写进港自动档")
	if auto.error == OK:
		assert_eq(auto.data.resume_point, &"port")


## ACC-M11-PERSIST-C23
## 港内功能菜单“取出存档”：读档成功交回 GameFlow 按恢复点重进（LOAD_REQUESTED）。
func test_city_function_menu_load_hands_back_load_requested() -> void:
	var first: GameSession = session_for(save_answers())
	await PortFlow.run(first)
	var second: GameSession = session_for(
		[
			{"expect": "city_input", "action": "side_menu", "choose": 3},
			{"expect": "city.sidebar.options", "choose": 5},
			{"expect": "city.sidebar.functions", "choose": 2},
			{"expect": "app.load", "choose": 0},
			{"expect": "confirm:ui:save.load_confirm", "choose": 1}
		],
		first.save_store
	)
	var result: FlowResult = await PortFlow.run(second)
	assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
	assert_eq(second.resume_point, &"city")
	assert_eq((second.interaction as CityProbe).remaining(), 0)


## ACC-M11-PERSIST-C23
## 旧档（resume_point=port、没有 city 字段）照旧读取，从港口入口开始。
func test_legacy_port_save_without_city_field_starts_at_entrance() -> void:
	var first: GameSession = session_for([])
	var document: Dictionary = SaveData.capture(first.ctx.state, 1, &"manual", &"port").to_dict()
	assert_false(document.has("city"))
	assert_eq(first.save_store.save("slot_02", SaveData.from_dict(document)), OK)
	var second: GameSession = session_for(
		[
			{"expect": "city_input", "cancelled": true, "inspect": true},
			{"expect": "city_input", "stop_walk": true}
		],
		first.save_store
	)
	assert_true(SaveEntryFlow.adopt_loaded(second, second.save_store.load("slot_02")))
	assert_eq(second.resume_point, &"port")
	second.phase = GameFlow.Phase.PORT
	(second.interaction as CityProbe).bind_context(second.ctx)
	await PortFlow.run(second)
	var seen: Snapshot = (second.interaction as CityProbe).walk_seen[0]
	assert_eq(seen.position, entrance(second))
	assert_eq(seen.direction, CityWalkState.new().direction)


## ACC-M11-PERSIST-C23
## 城内站位与恢复点成对：city 字段缺失或多出、取值越界都按损坏拒绝。
func test_city_mark_must_pair_with_city_resume_point() -> void:
	var session: GameSession = session_for([])
	var mark: Dictionary = {
		"port_id": 0,
		"camera_x": 1,
		"camera_y": 2,
		"relative_x": 12,
		"relative_y": 13,
		"fraction_x": 30,
		"fraction_y": 30,
		"direction": 2
	}
	var good: Dictionary = (
		SaveData.capture(session.ctx.state, 1, &"manual", &"city", {}, mark).to_dict()
	)
	assert_not_null(SaveData.from_dict(good))
	var missing: Dictionary = good.duplicate(true)
	missing.erase("city")
	assert_null(SaveData.from_dict(missing))
	var stray: Dictionary = good.duplicate(true)
	stray["resume_point"] = "port"
	assert_null(SaveData.from_dict(stray))
	var wild: Dictionary = good.duplicate(true)
	var wild_mark: Dictionary = wild["city"]
	wild_mark["fraction_x"] = 60
	assert_null(SaveData.from_dict(wild))


## ACC-M11-PERSIST-C23
## 城市漫步挂起保护档同样记录站位（组合根仍传 port，由 SuspendFlow 改写为 city）。
func test_city_suspend_records_walk_position() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "cancelled": true, "poke": true},
			{"expect": "city_input", "cancelled": true, "inspect": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	await PortFlow.run(session)
	# stop_walk 只换了 owner；漫步状态仍在，按逐步等待写保护档。
	session.set_step_input(&"city")
	assert_eq(SuspendFlow.write_protect(session, &"port"), OK)
	var loaded: SaveLoadResult = session.save_store.load("suspend")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	assert_eq(loaded.data.resume_point, &"city")
	var seen: Snapshot = (session.interaction as CityProbe).walk_seen[0]
	var position: Vector2i = seen.position
	var mark: Dictionary = loaded.data.city
	assert_eq(_pair(mark, "camera") + _pair(mark, "relative"), position)


## ACC-M11-PERSIST-C23
## 设施菜单里没有存档入口：保存点只在港内功能菜单打开时开放，设施中途调用存档一律拒绝。
func test_save_rejected_while_inside_facility() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "cancelled": true, "poke": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	await PortFlow.run(session)
	# 漫步状态仍在（设施返回保留站位），但功能菜单没开：
	assert_eq(SaveEntryFlow.save_resume(session), &"city")
	session.manual_save_open = false
	Diagnostics.clear()
	var result: FlowResult = await SaveEntryFlow.run(session, false)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(session.save_store.list().size(), 1, "只有进港自动档")
	var rejected: int = 0
	for record: Dictionary in Diagnostics.history():
		if record.code == &"app.save_point_rejected":
			rejected += 1
	assert_eq(rejected, 1)


## ACC-M11-PERSIST-C23
## 读回的站位不可通行（内容包改了地图）或港口不符时留在入口并申报，不把主角放进墙里。
func test_rejected_city_mark_stays_at_entrance() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "cancelled": true, "inspect": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	session.ctx.services.city.set_pending_resume(
		{
			"port_id": 1,
			"camera_x": 0,
			"camera_y": 0,
			"relative_x": 0,
			"relative_y": 0,
			"fraction_x": 30,
			"fraction_y": 30,
			"direction": 0
		}
	)
	Diagnostics.clear()
	await PortFlow.run(session)
	var seen: Snapshot = (session.interaction as CityProbe).walk_seen[0]
	assert_eq(seen.position, entrance(session))
	var codes: Array[StringName] = []
	for record: Dictionary in Diagnostics.history():
		var code: StringName = record.code
		codes.append(code)
	assert_has(codes, &"city.resume_rejected")


## 城内读档与清门漫步路人避让（反馈第 2 批）：若存档站位恰好落在清门后某漫步路人的落点上，
## 读档保留合法主角站位、格内分数与朝向，且仅确定性挪开同格漫步路人（站位 NPC 不动、零额外随机）。
func test_city_save_resume_on_cleared_walker_cell_separates_walker_deterministically() -> void:
	var directory: String = CityFixture.package()
	var map_path: String = directory.path_join("maps/city/000.json")
	var doc: Dictionary = JSON.parse_string(PackFiles.read_text(map_path))
	var doors: Array = doc["doors"]
	for index: int in 5:
		var entry: Dictionary = doors[index]
		if entry["building_id"] != 3:
			entry["x"] = 20 + index * 10
			entry["y"] = 20
	var file: FileAccess = FileAccess.open(map_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc))
	file.close()
	var manifest_path: String = directory.path_join("manifest.json")
	var manifest: Dictionary = JSON.parse_string(PackFiles.read_text(manifest_path))
	for row: Dictionary in manifest["files"]:
		if row["path"] == "maps/city/000.json":
			row["sha256"] = PackFiles.sha256(map_path)
	file = FileAccess.open(manifest_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	var input: CityProbe = CityProbe.new(
		[
			{"expect": "city_input", "cancelled": true, "inspect": true},
			{"expect": "city_input", "stop_walk": true}
		],
		fail_test
	)
	var session: GameSession = GameSession.new(GameData.load_from(directory), input, EventBus.new())
	assert_true(session.reset_title())
	session.ctx.state.world.current_port_id = 0
	session.ctx.state.world.saved_sea_x = 0
	session.ctx.state.world.saved_sea_y = 0
	session.phase = GameFlow.Phase.PORT
	session.save_store = SaveStore.new(MemorySaveBackend.new())
	session.timestamp_clock = func() -> int: return 1
	input.bind_context(session.ctx)
	var map: CityMapDef = session.data.city_map(0)
	var base_walk: CityWalkState = CityWalkRules.enter(map, 0)
	var preview: Array[CityActor] = CityActorRules.initial_actors(map)
	CityActorRules.clear_door_zones(map, preview, base_walk.position())
	var target: Vector2i = preview[2].position
	assert_false(CityMapRules.is_blocked(map, target), "2 号路人清门落点可通行")
	var cam: Vector2i = Vector2i(clampi(target.x - 12, 0, 72), clampi(target.y - 13, 0, 72))
	var rel: Vector2i = target - cam
	session.ctx.state.calendar.tick = 30
	session.ctx.services.city.set_pending_resume(
		{
			"port_id": 0,
			"camera_x": cam.x,
			"camera_y": cam.y,
			"relative_x": rel.x,
			"relative_y": rel.y,
			"fraction_x": SAVED_FRACTION.x,
			"fraction_y": SAVED_FRACTION.y,
			"direction": SAVED_DIRECTION
		}
	)
	var rng_before: int = session.ctx.rng.main.seed_state
	await PortFlow.run(session)
	var walk: CityWalkState = session.ctx.services.city.get_walk_state()
	assert_eq(walk.position(), target, "保留合法存档站位")
	assert_eq(walk.fraction, SAVED_FRACTION, "保留格内分数")
	assert_eq(walk.direction, SAVED_DIRECTION, "保留朝向")
	assert_eq(session.ctx.rng.main.seed_state, rng_before, "读档避让零额外随机")
	assert_eq(CityActorRules.occupied(walk, target), 0, "读档后主角格不被路人重叠占据")
	for slot: int in 4:
		assert_ne(walk.actors[slot].position, target, "漫步路人槽 %d 不与主角同格" % slot)
		assert_gt(
			CityActorRules.nearest_door_distance(map, walk.actors[slot].position),
			CityActorRules.DOOR_KEEP_OUT_RADIUS,
			"漫步路人槽 %d 仍在门前 2 格外" % slot
		)
	for slot: int in range(4, 8):
		assert_eq(walk.actors[slot].position, preview[slot].position, "站位 NPC 槽 %d 不动" % slot)


## RCW-0271：城内读档恢复站位后必须先发出 city.resumed，再弹出首次城市引导；被拒的旧站位不发该事件。
func test_city_resume_emits_city_resumed_before_guide_and_skips_when_rejected() -> void:
	var session: GameSession = session_for(
		[
			{"expect": "city_input", "cancelled": true, "inspect": true},
			{"expect": "city_input", "stop_walk": true}
		]
	)
	var trace: Array[String] = []
	session.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type in [&"city.entered", &"city.resumed"]:
				trace.append(str(event.type))
	)
	session.ctx.city_guide = func() -> void: trace.append("city_guide")
	var base: Vector2i = entrance(session)
	var saved_cell: Vector2i = base + Vector2i(1, 0)
	var cam: Vector2i = Vector2i(clampi(saved_cell.x - 12, 0, 72), clampi(saved_cell.y - 13, 0, 72))
	session.ctx.services.city.set_pending_resume(
		{
			"port_id": 0,
			"camera_x": cam.x,
			"camera_y": cam.y,
			"relative_x": saved_cell.x - cam.x,
			"relative_y": saved_cell.y - cam.y,
			"fraction_x": SAVED_FRACTION.x,
			"fraction_y": SAVED_FRACTION.y,
			"direction": SAVED_DIRECTION
		}
	)
	await PortFlow.run(session)
	assert_eq(
		trace,
		["city.entered", "city.resumed", "city_guide"] as Array[String],
		"读档落位须在首次城市引导前发出 city.resumed"
	)
	# 港口不符导致读档站位被拒时，不发 city.resumed。
	var rejected_session: GameSession = session_for([{"expect": "city_input", "stop_walk": true}])
	var rejected_trace: Array[String] = []
	rejected_session.events.emitted.connect(
		func(event: GameEvent) -> void:
			if event.type == &"city.resumed":
				rejected_trace.append(str(event.type))
	)
	rejected_session.ctx.services.city.set_pending_resume(
		{"port_id": 1, "camera_x": 0, "camera_y": 0, "relative_x": 0, "relative_y": 0}
	)
	await PortFlow.run(rejected_session)
	assert_true(rejected_trace.is_empty(), "被拒的城内读档标记不得发出 city.resumed")
