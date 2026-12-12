# 验收：无（RC30 复测用构造存档的产出与读档自检；#1837 进港耗时专测，需 NEWKOUKAI2_DATA）
# 用 Rc30ProbeSaves 摆出四份港外档（长崎 99、河内 96、果阿 85、棉兰老 108），经 SaveStore 写入并读回
# （与游戏读档同一校验），读回的状态装进新会话后断言：恢复点在海上、港口已知、近窗内没有别的舰队、没有异常天气，
# 粮水够；站在原地发一次“靠港”（VoyageService.port_call，确认答“是”）就进了该港。
# 存档字节写到 user://rc30_probe_saves/<种类>/slot_10.json（服务器作业另写进 _logs），并打印绝对路径与
# SHA-256，供拷到 D:\nk2-rc。
extends GutTest

const SLOT: String = "slot_10"
const OUT: String = "user://rc30_probe_saves"
const LOGS: String = "res://_logs"
## 粮水至少够这么多天（远超读档到进港所需）。
const MIN_SUPPLY_DAYS: int = 20


func _data() -> GameData:
	return GameData.load_from(OS.get_environment("NEWKOUKAI2_DATA"))


func _skip() -> bool:
	if OS.get_environment("NEWKOUKAI2_DATA").is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return true
	return false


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
			"RC30_PROBE_SAVE %s %s sha256=%s"
			% [kind, ProjectSettings.globalize_path(path), digest.finish().hex_encode()]
		)
	)


func _check_port(kind: String) -> void:
	if _skip():
		return
	var data: GameData = _data()
	var built: Dictionary = Rc30ProbeSaves.build(data, kind)
	assert_false(built.has("error"), "%s 摆档：%s" % [kind, built.get("error", "")])
	if built.has("error"):
		return
	var port_id: int = built["port"]
	var built_state: GameState = built["state"]
	var saved: SaveData = SaveData.capture(
		built_state, int(Time.get_unix_time_from_system()), &"manual", &"sea"
	)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	assert_eq(store.save(SLOT, saved), OK, "%s 写档校验" % kind)
	var loaded: SaveLoadResult = store.load(SLOT)
	assert_eq(loaded.error, OK, "%s 读回" % kind)
	if loaded.error != OK:
		return
	assert_eq(loaded.data.resume_point, &"sea", "%s 恢复点在海上" % kind)
	var bytes: PackedByteArray = backend.files[SLOT]
	_write_to(OUT, kind, bytes)
	if DirAccess.dir_exists_absolute(LOGS):
		_write_to(LOGS.path_join("rc30_probe_saves"), kind, bytes)
	var state: GameState = loaded.state
	var spot: Vector2i = built["spot"]
	assert_eq(state.world.current_port_id, -1, "%s 在海上" % kind)
	assert_eq(NpcRules.position(state.player_fleet()), spot, "%s 停在靠港格" % kind)
	assert_true(NationDomain.location(state, port_id).known, "%s 港口已知" % kind)
	assert_eq(state.voyage.anomaly, 0, "%s 没有异常天气" % kind)
	assert_eq(state.voyage.balm_days, Rc30ProbeSaves.BALM_DAYS, "%s 有香油效果" % kind)
	assert_eq(
		Vector2i(state.world.saved_sea_x, state.world.saved_sea_y),
		SeaViewRules.initialize(spot),
		"%s 海上视窗原点对着船位" % kind
	)
	var nearby: Array[int] = Rc30ProbeSaves.fleets_near(state, spot)
	assert_true(nearby.is_empty(), "%s 近窗内没有别的舰队 %s" % [kind, nearby])
	var departure: Dictionary = HarborRules.departure(state)
	gut.p("RC30_PROBE %s departure=%s" % [kind, departure])
	var days: int = departure["days"]
	assert_gte(days, MIN_SUPPLY_DAYS, "%s 粮水够 %d 天" % [kind, days])
	var interaction: FacilityInteraction = FacilityInteraction.new()
	interaction.choices = [Choice.answer(1)]
	var session: GameSession = GameSession.new(data, interaction, EventBus.new())
	session.adopt(GameState.from_dict(state.to_dict()))
	var entered: int = await session.ctx.services.voyage.port_call(session.ctx, true)
	gut.p(
		(
			"RC30_PROBE %s port=%d spot=%s port_cell=%s days=%d moved=%s entered=%d"
			% [kind, port_id, spot, built["port_cell"], days, built["moved"], entered]
		)
	)
	assert_eq(entered, port_id, "%s 一个靠港指令即进港" % kind)
	assert_eq(session.ctx.state.world.current_port_id, port_id, "%s 进港后在港内" % kind)


func test_port99_nagasaki() -> void:
	await _check_port("port99_nagasaki")


func test_port96_hanoi() -> void:
	await _check_port("port96_hanoi")


func test_port85_goa() -> void:
	await _check_port("port85_goa")


func test_port108_mindanao() -> void:
	await _check_port("port108_mindanao")


## 单挑档：海盗在旁边一格、在攻击候选里，没有援军；我方旗舰船员至少是敌旗舰的两倍；原地等半天海盗不来袭。
func test_duel_pirate() -> void:
	if _skip():
		return
	var data: GameData = _data()
	var kind: String = Rc30ProbeSaves.DUEL
	var built: Dictionary = Rc30ProbeSaves.build(data, kind)
	assert_false(built.has("error"), "%s 摆档：%s" % [kind, built.get("error", "")])
	if built.has("error"):
		return
	var built_state: GameState = built["state"]
	var saved: SaveData = SaveData.capture(
		built_state, int(Time.get_unix_time_from_system()), &"manual", &"sea"
	)
	var backend: MemorySaveBackend = MemorySaveBackend.new()
	var store: SaveStore = SaveStore.new(backend, data)
	assert_eq(store.save(SLOT, saved), OK, "写档校验")
	var loaded: SaveLoadResult = store.load(SLOT)
	assert_eq(loaded.error, OK, "读回")
	if loaded.error != OK:
		return
	assert_eq(loaded.data.resume_point, &"sea", "恢复点在海上")
	var bytes: PackedByteArray = backend.files[SLOT]
	_write_to(OUT, kind, bytes)
	if DirAccess.dir_exists_absolute(LOGS):
		_write_to(LOGS.path_join("rc30_probe_saves"), kind, bytes)
	var state: GameState = loaded.state
	var enemy: int = built["enemy"]
	var pirate: Fleet = state.fleet(enemy)
	assert_not_null(pirate, "读档后这支海盗舰队还在")
	if pirate == null:
		return
	var player: Fleet = state.player_fleet()
	assert_true(pirate.status_condition_0, "海盗舰队在役（没被解散）")
	assert_ne(pirate.admiral_id, -1, "海盗提督还在")
	var parked: Vector2i = built["enemy_cell"]
	assert_eq(NpcRules.position(pirate), parked, "海盗仍停在若昂旁边的海面上")
	var gap: int = maxi(
		absi(pirate.world_x - player.world_x), absi(pirate.world_y - player.world_y)
	)
	assert_eq(gap, 1, "海盗在旁边一格")
	assert_eq(state.person(pirate.admiral_id).nation_id, Rc30ProbeSaves.PIRATE_NATION, "海盗国籍")
	assert_true(SeaAttackRules.daytime(state.calendar), "白天可主动开战")
	var candidates: Array[int] = []
	for fleet: Fleet in SeaAttackRules.candidates(state):
		candidates.append(fleet.uid)
	assert_has(candidates, enemy, "攻击候选有这支海盗")
	var support: Array[int] = SupportRules.choose(state, player, pirate)
	assert_eq(support[0], -1, "我方没有援军")
	assert_eq(support[1], -1, "敌方没有援军")
	var own: int = Rc30ProbeSaves.flagship(player).crew
	var foe: int = Rc30ProbeSaves.flagship(pirate).crew
	gut.p(
		(
			"RC30_PROBE duel enemy=%d slot=%d cell=%s crew=%d enemy_crew=%d before=%d candidates=%s"
			% [
				enemy,
				pirate.slot,
				built["enemy_cell"],
				own,
				foe,
				built["enemy_crew_before"],
				candidates
			]
		)
	)
	assert_gte(own, foe * 2, "我方旗舰船员至少是敌旗舰的两倍，单挑门必过")
	var hull: Ship = state.ship(Rc30ProbeSaves.flagship(player).ship_uid)
	assert_eq(hull.type_id, Rc30ProbeSaves.DUEL_SHIP_TYPE, "若昂旗舰换成测试船型")
	assert_eq(own, hull.crew_capacity, "若昂旗舰满员")
	assert_eq(Rc30ProbeSaves.flagship(player).cannons, 0, "若昂旗舰不装炮")
	var captain: int = ShipRules.inventory(state, hull.uid).captain_id
	assert_eq(captain, state.player.hero_id, "若昂仍是旗舰船长")
	for supply: StringName in [&"food", &"water"]:
		var left: int = SupplyRules.days_left(state, supply, 100, false)
		assert_gte(left, MIN_SUPPLY_DAYS, "单挑档 %s 够 %d 天" % [supply, left])
	var cargo: ShipInventory = ShipRules.inventory(state, hull.uid)
	assert_lte(TradeRules.used_space(cargo), hull.cargo_capacity, "单挑档粮水不超货舱")
	var bunks: int = state.ship(Rc30ProbeSaves.flagship(pirate).ship_uid).crew_capacity
	assert_gt(foe, IntOps.div_trunc(bunks * 40, 100), "敌旗舰船员高于撤退线（船舱 40%）")
	assert_eq(Rc30ProbeSaves.active_slots(pirate), [0] as Array[int], "海盗舰队只剩旗舰（护卫已移除）")
	gut.p("RC30_PROBE duel removed=%s" % [built["removed"]])
