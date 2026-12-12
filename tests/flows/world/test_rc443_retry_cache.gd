# 验收：无（RC-443 回归：近窗 NPC 被挡重算局部航点按舰队记忆，开关缓存 900 tick 全舰队轨迹与随机状态逐 tick 一致）
# 新开局若昂，旗舰停在里斯本港外海面（线 7 定位离港长帧的同一处），逐 tick 跑近窗 NPC、日历结算与每日调度；
# 开缓存、关缓存各跑一遍，比较每 tick 全部舰队记录与三条随机流状态；并打印两遍 NpcFlow.near 的耗时。
# 需要真实内容：服务器 rgut 设 NEWKOUKAI2_DATA。
extends GutTest

const TICKS: int = 900


func after_each() -> void:
	NpcRouteRules.retry_cache = true
	NpcRouteRules.clear_retry_memo()


func _session() -> GameSession:
	var data: GameData = GameData.load_from(OS.get_environment("NEWKOUKAI2_DATA"))
	# 遇到剧情、遭遇等提问时按测试替身的默认应答走（两遍一致即可），不中断。
	var session: GameSession = GameSession.new(data, FacilityInteraction.new(), EventBus.new())
	session.adopt(GameState.new_game(data, 0))
	var hero_id: int = data.selectable_heroes()[0]["id"]
	session.ctx.state.player.hero_id = hero_id
	session.ctx.state.meta.hero = hero_id
	NewGameFlow.commit(session)
	var state: GameState = session.ctx.state
	# 构造：若昂开局没有船（要去造船厂取），补一条合法船让舰队能出海（同线 7 探针）。
	if state.player_fleet().ships.is_empty():
		var uid: int = session.ctx.services.fleet.acquire_ship(4, &"rc443")
		ShipRules.inventory(state, uid).captain_id = hero_id
	for member: FleetShip in state.player_fleet().ships:
		member.activity = 1
		var hull: Ship = state.ship(member.ship_uid)
		if hull != null:
			member.crew = maxi(member.crew, hull.crew_capacity)
	for inventory: ShipInventory in state.inventories:
		inventory.food = 200
		inventory.water = 200
		inventory.sailing_crew_percent = 100
	# 构造：出港停在里斯本外海（下锚），近窗固定在离港那一段。
	state.world.current_port_id = -1
	state.world.loaded_port_id = -1
	var port: PortDef = data.port(0)
	var center: Vector2i = Vector2i(port.world_x, port.world_y)
	var map: WorldMapDef = data.world_map()
	var best: Vector2i = Vector2i(-1, -1)
	for y: int in 11:
		for x: int in 11:
			var cell: Vector2i = center - Vector2i(5, 5) + Vector2i(x, y)
			if not MoveRules.passable(map, cell):
				continue
			if best.x < 0 or cell.distance_squared_to(center) < best.distance_squared_to(center):
				best = cell
	state.player_fleet().world_x = best.x
	state.player_fleet().world_y = best.y
	state.voyage.anchored = true
	var world: WorldService = session.ctx.services.world
	world.refresh_charted_nodes()
	world.refresh_lookout()
	world.initialize_sea_view()
	return session


## 返回每 tick 的摘要（全部舰队记录与随机状态）、NpcFlow.near 总微秒、最长微秒。
func _run(cache: bool) -> Dictionary:
	NpcRouteRules.retry_cache = cache
	NpcRouteRules.clear_retry_memo()
	NpcRouteRules.retry_hits = 0
	var session: GameSession = _session()
	var ctx: FlowContext = session.ctx
	var state: GameState = ctx.state
	var world: WorldService = ctx.services.world
	var voyage: VoyageService = ctx.services.voyage
	var digests: PackedStringArray = []
	var total: int = 0
	var worst: int = 0
	for tick: int in TICKS:
		var prepared: FlowResult = await ctx.services.calendar.prepare_action(ctx)
		if prepared.kind != FlowResult.Kind.OK:
			gut.p("RC443 prepare stop tick=%d kind=%d" % [tick, prepared.kind])
			break
		var t0: int = Time.get_ticks_usec()
		var near: FlowResult = await world.run_sea_step(ctx)
		var spent: int = Time.get_ticks_usec() - t0
		total += spent
		worst = maxi(worst, spent)
		var done: FlowResult = await VoyageFlow.finish_step(ctx, voyage)
		var rows: Array = []
		for fleet: Fleet in state.fleets:
			rows.append(fleet.to_dict())
		rows.append(
			[state.rng.main.seed_state, state.rng.story.seed_state, state.rng.ext.seed_state]
		)
		digests.append(JSON.stringify(rows, "", true).sha256_text())
		if near.kind != FlowResult.Kind.OK or done.kind != FlowResult.Kind.OK:
			gut.p(
				(
					"RC443 stop tick=%d near=%d done=%d data=%s"
					% [tick, near.kind, done.kind, done.data]
				)
			)
			break
		if state.world.current_port_id >= 0:
			break
	if cache:
		_report_stuck(ctx)
	return {"digests": digests, "total": total, "worst": worst, "hits": NpcRouteRules.retry_hits}


func test_retry_cache_keeps_every_tick_identical() -> void:
	if OS.get_environment("NEWKOUKAI2_DATA").is_empty():
		pending("需要真实内容（NEWKOUKAI2_DATA）")
		return
	var off: Dictionary = await _run(false)
	var on: Dictionary = await _run(true)
	var a: PackedStringArray = off["digests"]
	var b: PackedStringArray = on["digests"]
	gut.p(
		(
			"RC443 ticks off=%d on=%d near_ms off=%.1f(max %.2f) on=%.1f(max %.2f) hits=%d"
			% [
				a.size(),
				b.size(),
				off["total"] / 1000.0,
				off["worst"] / 1000.0,
				on["total"] / 1000.0,
				on["worst"] / 1000.0,
				on["hits"]
			]
		)
	)
	assert_eq(a.size(), b.size(), "两遍跑的 tick 数相同")
	var first: int = -1
	for index: int in mini(a.size(), b.size()):
		if a[index] != b[index]:
			first = index
			break
	assert_eq(first, -1, "开关缓存逐 tick 全舰队轨迹与随机状态一致")
	var hits: int = on["hits"]
	assert_gt(hits, 0, "缓存确实命中（有舰队被挡后原地重算）")


## 第②项对照：列出记忆里有航点的舰队（近窗内三向被挡过），看是不是原版的两种死锁（角点，或洪泛失败留原始点）。
func _report_stuck(ctx: FlowContext) -> void:
	var state: GameState = ctx.state
	var map: WorldMapDef = ctx.data.world_map()
	var area: Rect2i = NpcRules.window(NpcRules.position(state.player_fleet()))
	for fleet: Fleet in state.fleets:
		if not NpcRouteRules._retry_memo.has(fleet.uid):
			continue
		var pos: Vector2i = NpcRules.position(fleet)
		var point: Vector2i = Vector2i(fleet.waypoint_x, fleet.waypoint_y)
		var failed: bool = NpcLocalRoute.flood(map, area, pos, point).is_empty()
		(
			gut
			. p(
				(
					"RC443 stuck uid=%d pos=%s waypoint=%s corner=%s flood_failed=%s target=%d,%d area=%s"
					% [
						fleet.uid,
						pos,
						point,
						point == area.position,
						failed,
						fleet.target_x,
						fleet.target_y,
						area
					]
				)
			)
		)
