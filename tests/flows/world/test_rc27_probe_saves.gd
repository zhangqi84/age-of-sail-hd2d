# 验收：无（RC27 第 02 批复测用构造存档的产出与读档自检；RC-339、RC-334、RC-270，需 NEWKOUKAI2_DATA）
# 用 RcProbeSaves 摆出三份海上档，经 SaveStore 写入并读回（与游戏读档同一校验），读回的状态装进新会话后：
#   rc339：读档那一刻敌舰不在同格；原地等与向西南开船两种走法下，海盗都会在一天内追上来袭。
#   rc334：读档那一刻国家舰队不在同格、两格内；原地等半天内来袭；旗舰两格货、现金带金块。
#   rc270：海盗与援军都在主动攻击范围内；原地等半天海盗不来袭；玩家攻海盗时援军选中葡萄牙舰队、站攻方。
# 来袭判定把战斗服务置空，靠 world.encounter_skipped 事件记下第一次遭遇的时刻，不真打。
# 存档字节写到 user://rc27_probe_saves/<种类>/slot_10.json（服务器作业另写进 _logs），并打印绝对路径与
# SHA-256，供拷到 D:\nk2-rc。
extends GutTest

const SLOT: String = "slot_10"
const OUT: String = "user://rc27_probe_saves"
const LOGS: String = "res://_logs"
## 一天 72 个时刻。
const DAY_TICKS: int = 72
const SOUTHWEST: int = 5


func _data() -> GameData:
	return GameData.load_from(OS.get_environment("NEWKOUKAI2_DATA"))


func _skip() -> bool:
	if OS.get_environment("NEWKOUKAI2_DATA").is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return true
	return false


## 摆档→写入→读回；断言失败时返回 null。
func _save_and_load(data: GameData, kind: String) -> Dictionary:
	var built: Dictionary = RcProbeSaves.build(data, kind)
	assert_false(built.has("error"), "%s 摆档：%s" % [kind, built.get("error", "")])
	if built.has("error"):
		return {}
	var state: GameState = built["state"]
	var saved: SaveData = SaveData.capture(
		state, int(Time.get_unix_time_from_system()), &"manual", &"sea"
	)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	assert_eq(store.save(SLOT, saved), OK, "%s 写档校验" % kind)
	var loaded: SaveLoadResult = store.load(SLOT)
	assert_eq(loaded.error, OK, "%s 读回" % kind)
	if loaded.error != OK:
		return {}
	assert_eq(loaded.data.resume_point, &"sea", "%s 恢复点在海上" % kind)
	_write(kind, backend.files[SLOT])
	built["loaded"] = loaded.state
	return built


## 服务器 rgut 作业跑完会清 appdata，作业目录有 _logs 时另写一份进去（随日志取回）。
func _write(kind: String, bytes: PackedByteArray) -> void:
	_write_to(OUT, kind, bytes)
	if DirAccess.dir_exists_absolute(LOGS):
		_write_to(LOGS.path_join("rc27_probe_saves"), kind, bytes)


func _write_to(root: String, kind: String, bytes: PackedByteArray) -> void:
	var folder: String = root.path_join(kind)
	DirAccess.make_dir_recursive_absolute(folder)
	var path: String = folder.path_join(SLOT + ".json")
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	var digest: HashingContext = HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(bytes)
	gut.p(
		(
			"RC27_PROBE_SAVE %s %s sha256=%s"
			% [kind, ProjectSettings.globalize_path(path), digest.finish().hex_encode()]
		)
	)


## 读回的状态装进新会话（同 RC-443 用例的海上初始化），战斗服务置空只记遭遇。
func _session(data: GameData, state: GameState) -> GameSession:
	var session: GameSession = GameSession.new(data, FacilityInteraction.new(), EventBus.new())
	session.adopt(GameState.from_dict(state.to_dict()))
	session.ctx.services.combat = null
	var world: WorldService = session.ctx.services.world
	world.refresh_charted_nodes()
	world.refresh_lookout()
	world.initialize_sea_view()
	return session


## 逐时刻跑（可选每步先朝 heading 开船），返回第一次与 enemy 遭遇时已过的时刻数，没有返回 -1。
func _first_encounter(session: GameSession, enemy: int, ticks: int, heading: int = -1) -> int:
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var hits: Array[int] = []
	var elapsed: Array[int] = [0]
	ctx.events.emitted.connect(
		func(event: GameEvent) -> void:
			if (
				event.type == &"world.encounter_skipped"
				and enemy in [event.data.get("attacker_uid"), event.data.get("target_uid")]
				and hits.is_empty()
			):
				hits.append(elapsed[0])
	)
	state.voyage.anchored = heading < 0
	if heading >= 0:
		state.player_fleet().heading = heading
	var world: WorldService = ctx.services.world
	var voyage: VoyageService = ctx.services.voyage
	for tick: int in ticks:
		elapsed[0] = tick
		var prepared: FlowResult = await ctx.services.calendar.prepare_action(ctx)
		if prepared.kind != FlowResult.Kind.OK:
			gut.p("RC27_PROBE prepare stop tick=%d kind=%d" % [tick, prepared.kind])
			break
		if heading >= 0:
			voyage.move()
		await world.run_sea_step(ctx)
		await VoyageFlow.finish_step(ctx, voyage)
		if not hits.is_empty() or state.world.current_port_id >= 0:
			break
	return hits[0] if not hits.is_empty() else -1


func _distance(state: GameState, uid: int) -> int:
	var fleet: Fleet = state.fleet(uid)
	var player: Fleet = state.player_fleet()
	return maxi(absi(fleet.world_x - player.world_x), absi(fleet.world_y - player.world_y))


func test_rc339_pirate_chases_after_waypoint() -> void:
	if _skip():
		return
	var data: GameData = _data()
	var built: Dictionary = _save_and_load(data, "rc339")
	if built.is_empty():
		return
	var state: GameState = built["loaded"]
	var enemy: int = built["enemy"]
	var start: int = _distance(state, enemy)
	assert_eq(start, RcProbeSaves.CHASE_DISTANCE, "读档时海盗在 %d 格外，不同格" % start)
	assert_eq(
		NpcRules.target_fleet(state, state.fleet(enemy).objective_argument),
		state.player_fleet(),
		"海盗的追击目标是若昂"
	)
	assert_true(SeaAttackRules.daytime(state.calendar), "白天")
	var still: int = await _first_encounter(_session(data, state), enemy, DAY_TICKS)
	var sailing: int = await _first_encounter(_session(data, state), enemy, DAY_TICKS, SOUTHWEST)
	gut.p("RC27_PROBE rc339 start=%d still=%d sailing_sw=%d" % [start, still, sailing])
	assert_gt(still, 0, "原地等：海盗一天内追上，且不是读档当刻")
	assert_gt(sailing, 0, "向西南开船：海盗一天内追上，且不是读档当刻")


func test_rc334_national_fleet_attacks_with_cargo() -> void:
	if _skip():
		return
	var data: GameData = _data()
	var built: Dictionary = _save_and_load(data, "rc334")
	if built.is_empty():
		return
	var state: GameState = built["loaded"]
	var enemy: int = built["enemy"]
	var navy: Fleet = state.fleet(enemy)
	assert_true(BattleFleetRoles.national(navy.slot), "国家舰队")
	assert_false(BattleFleetRoles.pirate(navy.slot), "不是海盗")
	assert_eq(BattleFleetRoles.nation(navy.slot), RcProbeSaves.SPAIN, "西班牙")
	var start: int = _distance(state, enemy)
	assert_eq(start, RcProbeSaves.NATIONAL_DISTANCE, "读档时在两格外，不同格")
	assert_eq(state.player.money, RcProbeSaves.SURRENDER_MONEY, "现金带金块")
	var filled: int = 0
	for desc: FleetShip in state.player_fleet().ships:
		var inventory: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
		for index: int in inventory.cargo_goods_ids.size():
			if inventory.cargo_goods_ids[index] >= 0 and inventory.cargo_amounts[index] > 1:
				filled += 1
		assert_lte(inventory.load_cache, state.ship(desc.ship_uid).cargo_capacity, "不超载")
	assert_gte(filled, RcProbeSaves.CARGO_SLOTS, "至少两格货")
	var tick: int = await _first_encounter(_session(data, state), enemy, DAY_TICKS / 2)
	gut.p(
		(
			"RC27_PROBE rc334 slot=%d start=%d cargo=%d first=%d"
			% [navy.slot, start, built["cargo"], tick]
		)
	)
	assert_gt(tick, 0, "原地等半天内来袭，且不是读档当刻")


func test_rc270_player_attacks_with_ally() -> void:
	if _skip():
		return
	var data: GameData = _data()
	var built: Dictionary = _save_and_load(data, "rc270")
	if built.is_empty():
		return
	var state: GameState = built["loaded"]
	var enemy: int = built["enemy"]
	var ally: int = built["ally"]
	assert_eq(_distance(state, enemy), 1, "海盗在旁边一格")
	assert_lte(_distance(state, ally), 2, "援军在两格内")
	assert_true(SeaAttackRules.daytime(state.calendar), "白天可主动开战")
	var candidates: Array[int] = []
	for fleet: Fleet in SeaAttackRules.candidates(state):
		candidates.append(fleet.uid)
	assert_has(candidates, enemy, "攻击候选有海盗")
	var support: Array[int] = SupportRules.choose(state, state.player_fleet(), state.fleet(enemy))
	gut.p(
		(
			"RC27_PROBE rc270 enemy=%d ally=%d candidates=%s support=%s"
			% [enemy, ally, candidates, support]
		)
	)
	assert_eq(support[0], ally, "玩家攻海盗：援军站攻方")
	assert_eq(support[1], -1, "防守方没有援军")
	var tick: int = await _first_encounter(_session(data, state), enemy, DAY_TICKS / 2)
	assert_eq(tick, -1, "原地等半天海盗不来袭（不会读档即进防守分支）")
