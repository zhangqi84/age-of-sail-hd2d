# 需求：REQ-M13-PRESENT   验收：无（DEC-SEA-VILLAGE-DISCOVERY：海上村落发现制、点击村落自动导航登陆、快捷登陆钮与瞭望通知回归）
extends GutTest


class FastVoyage:
	extends VoyageService

	func get_actual_speed() -> int:
		return 40


class ShutdownOnUnreachable:
	extends ScriptedInteraction
	var target_calendar: CalendarService

	func show_text(text: TextRef) -> Choice:
		var choice: Choice = await super.show_text(text)
		if text != null and text.id == &"ui:voyage.point_unreachable" and target_calendar != null:
			target_calendar.replaced()
		return choice


class StubSeaInput:
	extends ScriptedInteraction
	var _sea_commands: Array[SeaCommand] = []

	func _init(
		sea_commands: Array[SeaCommand], answers: Array[Dictionary], fail_callback: Callable
	) -> void:
		super._init(answers, fail_callback)
		_sea_commands = sea_commands

	func sea_input() -> SeaCommand:
		if _sea_commands.is_empty():
			var cancelled: SeaCommand = SeaCommand.new()
			cancelled.cancelled = true
			return cancelled
		return _sea_commands.pop_front()


func _make_village_map(
	width: int = 32, height: int = 32, origin: Vector2i = Vector2i(14, 14), coastline: bool = false
) -> WorldMapDef:
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(width * height)
	tiles.fill(0x00)
	if coastline:
		for y: int in height:
			for x: int in range(origin.x, width):
				tiles[y * width + x] = 0x41
	tiles[origin.y * width + origin.x] = 0x7c
	tiles[origin.y * width + origin.x + 1] = 0x7d
	tiles[(origin.y + 1) * width + origin.x] = 0x7e
	tiles[(origin.y + 1) * width + origin.x + 1] = 0x7f
	return WorldMapDef.new(width, height, tiles)


func _make_context(
	sea_commands: Array[SeaCommand],
	answers: Array[Dictionary],
	ship_pos: Vector2i = Vector2i(10, 14),
	village_pos: Vector2i = Vector2i(14, 14),
	coastline: bool = false
) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data._world_map = _make_village_map(32, 32, village_pos, coastline)
	var graph: NpcGraph = NpcGraph.new()
	graph.nearest_last = 0
	graph.nodes = [
		{
			"x": ship_pos.x,
			"y": ship_pos.y,
			"neighbors": [65535, 65535, 65535, 65535],
			"costs": [0, 0, 0, 0]
		}
	]
	data._npc_graph = graph
	data.rows_for_test(&"discoveries")[0]["world_x"] = village_pos.x
	data.rows_for_test(&"discoveries")[0]["world_y"] = village_pos.y
	data.rows_for_test(&"discoveries")[0]["difficulty"] = 5
	for index: int in range(1, data.rows_for_test(&"discoveries").size()):
		data.rows_for_test(&"discoveries")[index]["difficulty"] = 0
	var state: GameState = GameState.from_dict(data.initial_state())
	state.world.current_port_id = -1
	state.world.charted_nodes.fill(true)
	var fleet: Fleet = state.player_fleet()
	fleet.world_x = ship_pos.x
	fleet.world_y = ship_pos.y
	fleet.heading = 2
	for desc: FleetShip in fleet.ships:
		if desc.activity == 1:
			desc.crew = 50
			desc.sails = 100
			desc.rudder = 100
			var inv: ShipInventory = ShipRules.inventory(state, desc.ship_uid)
			if inv != null:
				inv.food = 200
				inv.water = 200
				inv.sailing_crew_percent = 100
	state.voyage.anchored = false
	state.voyage.wind_direction = 2
	state.voyage.wind_speed = 7
	state.voyage.current_speed = 0
	for site: DiscoveryState in state.discoveries:
		site.excluded = true
		site.rumor = false
		site.discovered = false
	state.discoveries[0].excluded = false
	var events: EventBus = EventBus.new()
	var ui: Interaction = StubSeaInput.new(sea_commands, answers, fail_test)
	var services: Services = Services.for_state(state, data, events)
	services.voyage = FastVoyage.new(state, data, events)
	var ctx: FlowContext = FlowContext.new(state, data, ui, events, services)
	(services.world as WorldService).sea_origin = Vector2i(0, 0)
	return ctx


func _sea_camera(size: Vector2i) -> Camera3D:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = size
	add_child_autofree(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 14.0
	viewport.add_child(camera)
	var pitch: float = deg_to_rad(55.0)
	camera.look_at_from_position(
		Vector3(0, sin(pitch), cos(pitch)) * 138.4 + Vector3(20, 0, 30),
		Vector3(20, 0, 30),
		Vector3.UP
	)
	camera.current = true
	return camera


func test_village_layer_hides_excluded_and_undiscovered_and_reveals_on_lookout() -> void:
	var desc: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://content/hd2d/scenes/sea.json")
	)
	var layer: Hd2dSeaVillageLayer = Hd2dSeaVillageLayer.new()
	layer.configure(desc, 1.0)
	layer.sites = [
		{"id": 0, "cell": Vector2i(16, 28)},
		{"id": 1, "cell": Vector2i(20, 28)},
		{"id": 2, "cell": Vector2i(24, 28)},
	]
	layer.maker = func(placement: Dictionary) -> Node3D:
		var node: Node3D = Node3D.new()
		var local: Vector3 = placement["local"]
		node.position = local
		return node
	var camera: Camera3D = _sea_camera(Vector2i(1280, 720))
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	chunk.chunk = Vector2i(0, 0)
	chunk.rect = Rect2(Vector2(0, 0), Vector2(40, 40))
	chunk.core = Rect2(Vector2(0, 0), Vector2(40, 40))
	camera.get_parent().add_child(chunk)
	layer.attach_chunk(chunk)
	assert_eq(chunk.get_child_count(), 3)
	assert_eq(layer.screen_entries(camera).size(), 3, "未同步状态前保持兼容全部可见")

	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.discoveries[0].excluded = true
	state.discoveries[0].rumor = true
	state.discoveries[1].excluded = false
	state.discoveries[1].rumor = false
	state.discoveries[1].discovered = false
	state.discoveries[2].excluded = false
	state.discoveries[2].rumor = true
	layer.sync_state(state)
	var n0: Node3D = chunk.get_node("Village_0") as Node3D
	var n1: Node3D = chunk.get_node("Village_1") as Node3D
	var n2: Node3D = chunk.get_node("Village_2") as Node3D
	assert_false(n0.visible, "本局排除的空位/宝图挖掘点隐藏")
	assert_false(n1.visible, "激活但尚未发现的村落隐藏")
	assert_true(n2.visible, "激活且已发现（rumor）的村落显示")
	var entries_before: Array[Dictionary] = layer.screen_entries(camera)
	assert_eq(entries_before.size(), 1)
	var first_id: int = entries_before[0]["id"]
	assert_eq(first_id, 2)

	state.discoveries[1].rumor = true
	layer.sync_state(state)
	assert_true(n1.visible, "瞭望置位 rumor 后村落立即可见")
	assert_false(n0.visible, "排除位始终保持隐藏")
	assert_eq(layer.screen_entries(camera).size(), 2)


func test_arrival_rules_village_origin_and_nearest_reachable_berth() -> void:
	var origin: Vector2i = Vector2i(14, 14)
	var map: WorldMapDef = _make_village_map(32, 32, origin)
	assert_eq(ArrivalRules.village_origin(Vector2i(14, 14), map), origin)
	assert_eq(ArrivalRules.village_origin(Vector2i(15, 14), map), origin)
	assert_eq(ArrivalRules.village_origin(Vector2i(14, 15), map), origin)
	assert_eq(ArrivalRules.village_origin(Vector2i(15, 15), map), origin)
	assert_eq(ArrivalRules.village_origin(Vector2i(10, 10), map), Vector2i(-1, -1))

	var nearest: Vector2i = ArrivalRules.village_berth(origin, Vector2i(8, 14), map)
	assert_eq(nearest, Vector2i(12, 14), "西侧来船选西侧最近泊位")
	var skip_blocked: Vector2i = ArrivalRules.village_berth(
		origin, Vector2i(8, 14), map, func(cell: Vector2i) -> bool: return cell != Vector2i(12, 14)
	)
	assert_ne(skip_blocked, Vector2i(12, 14), "最近泊位不可达时改选次近可达泊位")
	assert_true(ArrivalRules.PORT_NEIGHBORS.has(skip_blocked - origin), "备选泊位仍在 PORT_NEIGHBORS 中")
	var already: Vector2i = ArrivalRules.village_berth(origin, Vector2i(16, 14), map)
	assert_eq(already, Vector2i(16, 14), "已在村落邻格泊位上时直接原地停靠")


func test_destination_click_visible_village_sails_to_berth_and_prompts_landing() -> void:
	var ctx: FlowContext = _make_context(
		[],
		[
			# 1) 未发现时点海岸村落：不按村落折算泊位，不设 auto_landing_cell
			{"expect": "pick_on_map:voyage.destination", "choose": 15 * 24 + 15},
			# 2) 本局排除位（即便 rumor=true）：同样不按村落折算泊位，不设 auto_landing_cell
			{"expect": "pick_on_map:voyage.destination", "choose": 15 * 24 + 15},
			# 3) 激活且已发现：点村落任一格（0x7f 右下格）都能折算到西侧泊位 (12, 14)
			{"expect": "pick_on_map:voyage.destination", "choose": 15 * 24 + 15},
			# 到达后自动弹出村落登陆确认 → 确认进入 → 选“等待”(index 4)
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.village", "choose": 4},
		],
		Vector2i(10, 14),
		Vector2i(14, 14),
		true
	)
	var voyage: VoyageService = ctx.services.voyage
	var fleet: Fleet = ctx.state.player_fleet()

	# 1) 未发现
	ctx.state.discoveries[0].excluded = false
	ctx.state.discoveries[0].rumor = false
	await AutoPilotFlow.destination(ctx, voyage)
	assert_eq(voyage.auto_landing_cell, Vector2i(-1, -1), "未发现村落不触发自动登陆")
	assert_ne(Vector2i(fleet.target_x, fleet.target_y), Vector2i(12, 14), "未发现村落不折算到村落泊位")

	# 2) 排除位
	ctx.state.discoveries[0].excluded = true
	ctx.state.discoveries[0].rumor = true
	await AutoPilotFlow.destination(ctx, voyage)
	assert_eq(voyage.auto_landing_cell, Vector2i(-1, -1), "本局排除位不触发自动登陆")
	assert_ne(Vector2i(fleet.target_x, fleet.target_y), Vector2i(12, 14), "本局排除位不折算到村落泊位")

	# 3) 已发现有效村落：自动驶往西侧泊位 (12, 14) 并在到达时弹出村落登陆
	ctx.state.discoveries[0].excluded = false
	ctx.state.discoveries[0].rumor = true
	await AutoPilotFlow.destination(ctx, voyage)
	assert_true(ctx.state.voyage.auto_navigation)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), Vector2i(12, 14))
	assert_eq(voyage.auto_landing_cell, Vector2i(14, 14))

	for _step: int in 40:
		if not ctx.state.voyage.auto_navigation:
			break
		await voyage.run_auto_step(ctx)
	var landed_events: Array[int] = []
	for ev: GameEvent in ctx.events.history():
		if ev.type == &"voyage.landed":
			var sid: int = ev.data.get("site_id", -1)
			landed_events.append(sid)
	assert_eq(voyage.get_player_position(), Vector2i(12, 14), "自动航行抵达村落旁泊位")
	assert_false(ctx.state.voyage.auto_navigation)
	assert_eq(voyage.auto_landing_cell, Vector2i(-1, -1), "到达后清空自动登陆目标")
	assert_eq(ctx.state.voyage.landing_kind, 3, "进入村落菜单并选等待进入村落待机")
	assert_eq(voyage.landing_site, 0)
	assert_eq(landed_events, [0] as Array[int])


func test_voyage_flow_auto_arrival_and_direct_site_landing_return_landed() -> void:
	# 路径 A：已在泊位上，点击村落 → 自动导航立即到达触发村落登陆 → 选等待返回 VoyageEnd.LANDED
	var dest_cmd: SeaCommand = SeaCommand.new()
	dest_cmd.action = &"destination"
	var ctx_a: FlowContext = _make_context(
		[dest_cmd],
		[
			{"expect": "pick_on_map:voyage.destination", "choose": 14 * 24 + 14},
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.village", "choose": 4},
		],
		Vector2i(12, 14),
		Vector2i(14, 14),
		true
	)
	ctx_a.state.discoveries[0].rumor = true
	var end_a: VoyageEnd = await VoyageFlow.run(ctx_a, ctx_a.services.voyage)
	assert_eq(end_a.kind, VoyageEnd.Kind.LANDED, "点击村落自动登陆选等待后正常切出 LANDED")
	assert_eq(end_a.site_id, 0)

	# 路径 B：快捷“登陆”钮（&"landing", value = site_id + 1）跳过八邻点选格直接弹村落确认
	var land_cmd: SeaCommand = SeaCommand.new()
	land_cmd.action = &"landing"
	land_cmd.value = 1
	var ctx_b: FlowContext = _make_context(
		[land_cmd],
		[
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.village", "choose": 4},
		],
		Vector2i(12, 14),
		Vector2i(14, 14),
		true
	)
	ctx_b.state.discoveries[0].rumor = true
	var end_b: VoyageEnd = await VoyageFlow.run(ctx_b, ctx_b.services.voyage)
	assert_eq(end_b.kind, VoyageEnd.Kind.LANDED, "快捷登陆钮直接进入村落并支持等待返回")
	assert_eq(end_b.site_id, 0)


func test_notice_feed_produces_village_and_port_lookout_cards() -> void:
	var text_service: TextService = TextService.load_from("res://content/text")
	var label: Callable = func(ref: TextRef) -> String: return text_service.format(ref).text
	var ctx: FlowContext = _make_context([], [])
	var feed: NoticeFeed = NoticeFeed.new()

	var village_ev: GameEvent = GameEvent.new()
	village_ev.type = &"world.lookout_notice"
	village_ev.data = {"id": 0, "port": false}
	var village_card: Dictionary = feed.content(ctx, label, village_ev)
	var v_title: String = village_card.get("title", "")
	var v_merge: String = village_card.get("merge", "")
	var v_seal: String = village_card.get("seal", "")
	assert_eq(v_title, "发现村落")
	assert_eq(v_merge, "lookout_village")
	assert_eq(v_seal, "notice.seal.report")
	var v_detail: Array = village_card.get("detail", [])
	assert_eq(v_detail.size(), 1)
	var v_line: String = v_detail[0][0]
	assert_eq(v_line, "附近海岸发现了一处村落")

	var port_ev: GameEvent = GameEvent.new()
	port_ev.type = &"world.lookout_notice"
	port_ev.data = {"id": 0, "port": true}
	var port_card: Dictionary = feed.content(ctx, label, port_ev)
	var p_title: String = port_card.get("title", "")
	var p_merge: String = port_card.get("merge", "")
	var p_seal: String = port_card.get("seal", "")
	assert_eq(p_title, "发现港口")
	assert_eq(p_merge, "lookout_port")
	assert_eq(p_seal, "notice.seal.report")
	var p_detail: Array = port_card.get("detail", [])
	assert_gte(p_detail.size(), 1)
	var p_line: String = p_detail[0][0]
	assert_true(p_line.begins_with("附近海域发现"))


func test_real_save_excluded_site_87_stays_hidden_while_active_village_has_berth() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置")
		return
	var data: GameData = GameData.load_from(directory)
	var state: GameState = GameState.from_dict(data.initial_state())
	var site87: DiscoveryState = state.discoveries[87]
	site87.excluded = true
	site87.rumor = false
	var def87: DiscoveryDef = data.discovery(87)
	assert_eq(
		ArrivalRules.visible_village_at(Vector2i(def87.world_x, def87.world_y), state, data),
		-1,
		"排除的 87 号挖掘点不视作可见村落"
	)
	var def0: DiscoveryDef = data.discovery(0)
	state.discoveries[0].excluded = false
	state.discoveries[0].rumor = true
	var origin0: Vector2i = Vector2i(def0.world_x, def0.world_y)
	assert_eq(ArrivalRules.visible_village_at(origin0, state, data), 0)
	var berth0: Vector2i = ArrivalRules.village_berth(
		origin0, origin0 + Vector2i(0, 6), data.world_map()
	)
	assert_true(berth0.x >= 0 and MoveRules.passable(data.world_map(), berth0), "真实有效村落均有可通行泊位")


func test_sea_quick_link_land_button_click_and_village_hover_tip() -> void:
	GameInputActions.register()
	var saved_size: Vector2i = get_tree().root.size
	var saved_art: ArtResolver = HdMenuLayout.art
	get_tree().root.size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	HdMenuLayout.art = ArtResolver.new()

	var ctx: FlowContext = _make_context([], [], Vector2i(12, 14), Vector2i(14, 14))
	var session: GameSession = GameSession.new(ctx.data, null, ctx.events)
	session.ctx = ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text_box: GameTextBox = GameTextBox.new()
	add_child_autofree(text_box)
	var view: Hd2dSeaView = Hd2dSeaView.new()
	add_child_autofree(view)
	await wait_process_frames(2)

	view.villages.enabled = true
	view.villages.maker = func(placement: Dictionary) -> Node3D:
		var node: Node3D = Node3D.new()
		var local: Vector3 = placement["local"]
		node.position = local
		return node
	view.session = session
	view.enter(ctx.state)
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	chunk.chunk = Vector2i(0, 0)
	chunk.rect = Rect2(Vector2(0, 0), Vector2(32, 32))
	chunk.core = Rect2(Vector2(0, 0), Vector2(32, 32))
	view.stage.world.add_child(chunk)
	view.villages.attach_chunk(chunk)
	await wait_process_frames(2)

	var coordinator: GameUiCoordinator = GameUiCoordinator.new()
	coordinator.session = session
	coordinator.ui = ui
	coordinator.text_box = text_box
	coordinator.view = view
	add_child_autofree(coordinator)
	var link: SeaQuickLink = SeaQuickLink.attach(coordinator)
	await wait_process_frames(2)

	# 1) 村落尚未发现：节点隐藏、不显示“登陆”快捷钮
	var village_node: Node3D = chunk.get_node("Village_0") as Node3D
	assert_false(village_node.visible, "未发现前村落隐藏")
	assert_false(link.land.visible, "未发现前不显示登陆快捷钮")

	# 2) 瞭望发现（rumor=true + world.lookout_notice）：视图立即显现村落、命中点击、且相邻时浮出“登陆”钮
	ctx.state.discoveries[0].rumor = true
	var lookout_ev: GameEvent = GameEvent.new()
	lookout_ev.type = &"world.lookout_notice"
	lookout_ev.data = {"id": 0, "port": false}
	view.on_event(lookout_ev)
	await wait_process_frames(2)
	assert_true(village_node.visible, "收到 world.lookout_notice 后村落立即显现")
	var v_rect: Rect2 = Hd2dSeaClick.village_rect(view, 0)
	assert_true(v_rect.has_area(), "已发现村落有有效屏幕投影框")
	assert_eq(
		Hd2dSeaClick.point_cell(view, v_rect.get_center(), Vector2i(-1, -1)),
		Vector2i(14, 14),
		"点击可见村落屋群折算回村落原点格"
	)
	assert_true(link.land.visible, "旗舰位于村落邻格时浮出快捷登陆钮")
	assert_eq(link.land.text, "登陆")

	# 3) 真实点击快捷“登陆”钮 → 排队 (&"landing", site_id + 1)
	var queued: Array = []
	view.controls.answered.connect(
		func(action: StringName, value: int) -> void: queued.append([action, value])
	)
	view.controls.waiting = true
	await RealInput.press(self, link.land)
	await wait_process_frames(2)
	assert_eq(queued.size(), 1, "点击登陆钮发出一次海上指令")
	var queued_action: StringName = queued[0][0]
	var queued_value: int = queued[0][1]
	assert_eq(queued_action, &"landing")
	assert_eq(queued_value, 1, "携带 site_id + 1 直达该村落登陆")

	# 4) 船离远后“登陆”钮收起，鼠标悬停在可见村落上浮出“点击驶往 村落”纸签
	ctx.state.player_fleet().world_x = 8
	ctx.state.player_fleet().world_y = 14
	view.refresh()
	await wait_process_frames(2)
	assert_false(link.land.visible, "离开邻格后收起登陆快捷钮")
	var far_rect: Rect2 = Hd2dSeaClick.village_rect(view, 0)
	assert_true(far_rect.has_area())
	link._keys = false
	await RealInput.move(get_tree(), get_viewport(), far_rect.get_center())
	await wait_process_frames(3)
	assert_true(is_instance_valid(link._tip) and link._tip.visible, "悬停远处可见村落显示点击驶往纸签")
	var tip_text: String = link._tip_key[0]
	assert_eq(tip_text, "点击驶往 村落")

	HdMenuLayout.art = saved_art
	get_tree().root.size = saved_size
	await wait_process_frames(2)


func test_cross_chunk_margin_villages_mount_without_seam_duplication() -> void:
	var desc: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://content/hd2d/scenes/sea.json")
	)
	var layer: Hd2dSeaVillageLayer = Hd2dSeaVillageLayer.new()
	layer.configure(desc, 1.0)
	layer.sites = [
		{"id": 25, "cell": Vector2i(738, 538)},
		{"id": 96, "cell": Vector2i(1762, 676)},
		{"id": 87, "cell": Vector2i(8, 166)},
	]
	layer.maker = func(placement: Dictionary) -> Node3D:
		var node: Node3D = Node3D.new()
		var local: Vector3 = placement["local"]
		node.position = local
		return node

	# 区块 (3,4) 覆盖 y=540..675，北边距 40 格到 y=500，应覆盖 25 号 (738,538)
	var c34: Hd2dSeaChunk = autofree(Hd2dSeaChunk.new())
	c34.chunk = Vector2i(3, 4)
	c34.core = Rect2(Vector2(720, 540), Vector2(240, 135))
	c34.rect = Rect2(Vector2(680, 500), Vector2(320, 215))
	layer.attach_chunk(c34)
	assert_not_null(c34.get_node_or_null("Village_25"), "25 号在 (3,4) 北边距内应挂载")

	# 区块 (2,3) 覆盖 x=480..720，东边距 40 格到 x=760，2.2× 远眺 (718,538) 也能看到 25 号
	var c23: Hd2dSeaChunk = autofree(Hd2dSeaChunk.new())
	c23.chunk = Vector2i(2, 3)
	c23.core = Rect2(Vector2(480, 405), Vector2(240, 135))
	c23.rect = Rect2(Vector2(440, 365), Vector2(320, 215))
	layer.attach_chunk(c23)
	assert_not_null(c23.get_node_or_null("Village_25"), "25 号在 (2,3) 东边距内应挂载")

	# 区块 (7,4) 覆盖 y=540..675，南边距 40 格到 y=715，应覆盖 96 号 (1762,676)
	var c74: Hd2dSeaChunk = autofree(Hd2dSeaChunk.new())
	c74.chunk = Vector2i(7, 4)
	c74.core = Rect2(Vector2(1680, 540), Vector2(240, 135))
	c74.rect = Rect2(Vector2(1640, 500), Vector2(320, 215))
	layer.attach_chunk(c74)
	assert_not_null(c74.get_node_or_null("Village_96"), "96 号在 (7,4) 南边距内应挂载")

	# 大西洋接缝并排的 col 0（西侧无边距，平移 +2160）与 col 8（东侧无边距）：87 号 (8,166) 只挂在 col 0，不双画
	var c01: Hd2dSeaChunk = autofree(Hd2dSeaChunk.new())
	c01.chunk = Vector2i(0, 1)
	c01.core = Rect2(Vector2(2160, 135), Vector2(240, 135))
	c01.rect = Rect2(Vector2(2160, 95), Vector2(280, 215))
	var c81: Hd2dSeaChunk = autofree(Hd2dSeaChunk.new())
	c81.chunk = Vector2i(8, 1)
	c81.core = Rect2(Vector2(1920, 135), Vector2(240, 135))
	c81.rect = Rect2(Vector2(1880, 95), Vector2(280, 215))
	layer.attach_chunk(c01)
	layer.attach_chunk(c81)
	assert_not_null(c01.get_node_or_null("Village_87"), "接缝东侧 col 0 挂 87 号")
	assert_null(c81.get_node_or_null("Village_87"), "接缝西侧 col 8 不重复挂 87 号")


func test_landing_wait_click_village_and_different_site_reenter() -> void:
	# 1) 初始在无人陆地待机 (landing_kind=1) 或村落待机 (landing_kind=3) 下点击村落，新设自动登陆目标不能被 leave_landing_wait 误清
	for initial_kind: int in [1, 3]:
		var dest_cmd: SeaCommand = SeaCommand.new()
		dest_cmd.action = &"destination"
		var ctx: FlowContext = _make_context(
			[dest_cmd],
			[
				{"expect": "pick_on_map:voyage.destination", "choose": 14 * 24 + 14},
				{"expect": "confirm:ui:world.confirm", "choose": 1},
				{"expect": "world.village", "choose": 4},
			],
			Vector2i(12, 14),
			Vector2i(14, 14),
			true
		)
		ctx.state.discoveries[0].rumor = true
		ctx.state.voyage.anchored = true
		ctx.state.voyage.landing_kind = initial_kind
		ctx.state.voyage.current_landing_site_id = -1 if initial_kind == 1 else 0
		ctx.state.voyage.current_landing_water = 1
		ctx.services.voyage.landing_site = ctx.state.voyage.current_landing_site_id
		ctx.services.voyage.landing_water = 1
		var ended: VoyageEnd = await VoyageFlow.run(ctx, ctx.services.voyage)
		assert_eq(
			ended.kind, VoyageEnd.Kind.LANDED, "初始待机 kind=%d 点击村落仍弹出确认并切出 LANDED" % initial_kind
		)
		assert_eq(ended.site_id, 0)

	# 2) 无人陆地待机（landing_site=-1）旁点相邻已知村落的快捷登陆钮：应向村落发起确认而非重开 world.land；答否保留原待机
	var ctx_diff: FlowContext = _make_context(
		[],
		[{"expect": "confirm:ui:world.confirm", "choose": 0}],
		Vector2i(12, 14),
		Vector2i(14, 14),
		true
	)
	ctx_diff.state.discoveries[0].rumor = true
	ctx_diff.state.voyage.anchored = true
	ctx_diff.state.voyage.landing_kind = 1
	ctx_diff.state.voyage.current_landing_site_id = -1
	ctx_diff.state.voyage.current_landing_water = 1
	ctx_diff.services.voyage.landing_site = -1
	ctx_diff.services.voyage.landing_water = 1
	await SeaLandingFlow.run_site(ctx_diff, ctx_diff.services.voyage, 0)
	assert_eq(ctx_diff.state.voyage.landing_kind, 1, "切不同村落答否时保留原有无人陆地待机")
	assert_eq(ctx_diff.state.voyage.current_landing_water, 1, "答否时恢复原待机水域")


func test_pick_destination_cross_strip_and_atlantic_wrap_arms_seam() -> void:
	var ctx: FlowContext = _make_context([], [], Vector2i(10, 14), Vector2i(14, 14))
	var full_tiles: PackedByteArray = PackedByteArray()
	full_tiles.resize(2160 * 200)
	full_tiles.fill(0x00)
	ctx.data._world_map = WorldMapDef.new(2160, 200, full_tiles)
	ctx.state.player_fleet().world_x = 2158
	ctx.state.player_fleet().world_y = 168
	var session: GameSession = GameSession.new(ctx.data, null, ctx.events)
	session.ctx = ctx
	var view: Hd2dSeaView = Hd2dSeaView.new()
	add_child_autofree(view)
	await wait_process_frames(2)
	view.session = session
	view._position = Vector2i(2158, 168)
	view.origin = Vector2i(2136, 156)

	var picked_choices: Array[Choice] = []
	view.picked.connect(func(choice: Choice) -> void: picked_choices.append(choice))
	# 1) 大西洋 2160 东西环绕缝：x=2158 点东侧 x=8 应挂起 seam 远目标并向东，绝不夹回西侧 x=2136
	Hd2dSeaClick.pick_destination(view, Vector2(640, 360), Vector2i(8, 166))
	assert_true(view.seam.active(), "选点态跨 2160 环绕缝应挂起 seam 接管")
	assert_eq(view.seam.target, Vector2i(8, 166))
	assert_eq(picked_choices.size(), 1)
	assert_true(
		MapPickSpec.is_seam_handoff(picked_choices[0]), "通过专用交接取消退出 pick，再由 request_input 走 seam"
	)
	var step_atlantic: SeaCommand = view.seam.next(view)
	assert_not_null(step_atlantic)
	assert_eq(step_atlantic.action, &"move")
	assert_eq(step_atlantic.value, 2, "2158 → 8 最短环绕方向应向东（heading=2）")

	# 2) 普通 720 格分段缝：x=718 点 x=738 同样挂起 seam 向东过段
	picked_choices.clear()
	view.seam.clear()
	view._position = Vector2i(718, 168)
	view.origin = Vector2i(696, 156)
	Hd2dSeaClick.pick_destination(view, Vector2(640, 360), Vector2i(738, 166))
	assert_true(view.seam.active(), "选点态跨 720 分段缝应挂起 seam 接管")
	assert_eq(view.seam.target, Vector2i(738, 166))
	assert_eq(picked_choices.size(), 1)
	assert_true(MapPickSpec.is_seam_handoff(picked_choices[0]))

	# 3) 接受登陆待机（voyage.landed）后清除尚未消费的跨缝目标，避免“等待”后船开走
	var landed_ev: GameEvent = GameEvent.new()
	landed_ev.type = &"voyage.landed"
	landed_ev.data = {"site_id": 0}
	view.on_event(landed_ev)
	assert_false(view.seam.active(), "进入登陆待机后立即撤销残留的跨缝移动")


func test_menu_anchor_quick_cancel_hidden_site_and_unreachable_shutdown_guards() -> void:
	# 1) P2-1a：菜单停船清除 auto_landing_cell
	var anchor_index: int = SeaMenuFlow.ACTIONS.find(&"anchor")
	var ctx_menu: FlowContext = _make_context(
		[], [{"expect": "sea.29", "choose": anchor_index}], Vector2i(10, 14), Vector2i(14, 14)
	)
	ctx_menu.services.voyage.auto_landing_cell = Vector2i(14, 14)
	await SeaMenuFlow.run(ctx_menu, ctx_menu.services.voyage)
	assert_eq(ctx_menu.services.voyage.auto_landing_cell, Vector2i(-1, -1), "菜单停船同步清除自动登陆目标")

	# 2) P2-1b：自动航行中触发快捷登陆后答否，保留原自动航行与村落自动登陆目标
	var ctx_cancel: FlowContext = _make_context(
		[],
		[{"expect": "confirm:ui:world.confirm", "choose": 0}],
		Vector2i(12, 14),
		Vector2i(14, 14),
		true
	)
	ctx_cancel.state.discoveries[0].rumor = true
	ctx_cancel.state.voyage.auto_navigation = true
	ctx_cancel.services.voyage.auto_landing_cell = Vector2i(14, 14)
	await SeaLandingFlow.run_site(ctx_cancel, ctx_cancel.services.voyage, 0)
	assert_true(ctx_cancel.state.voyage.auto_navigation, "快捷登陆答否不中断原自动航行")
	assert_eq(ctx_cancel.services.voyage.auto_landing_cell, Vector2i(14, 14), "快捷登陆答否保留原村落自动登陆目标")

	# 3) P2-2：run_site 复核本局可见性，未发现与排除地点不弹出确认
	var ctx_hidden: FlowContext = _make_context([], [], Vector2i(12, 14), Vector2i(14, 14), true)
	ctx_hidden.state.discoveries[0].excluded = false
	ctx_hidden.state.discoveries[0].rumor = false
	await SeaLandingFlow.run_site(ctx_hidden, ctx_hidden.services.voyage, 0)
	ctx_hidden.state.discoveries[0].excluded = true
	ctx_hidden.state.discoveries[0].rumor = true
	await SeaLandingFlow.run_site(ctx_hidden, ctx_hidden.services.voyage, 0)
	assert_eq(ctx_hidden.state.voyage.landing_kind, 0, "未发现与排除地点调用 run_site 静默返回")

	# 4) P2-3：不可达提示期间退出/关闭日历后返回 LOAD_REQUESTED，不继续读空状态
	var base_shut: FlowContext = _make_context([], [], Vector2i(10, 14), Vector2i(14, 14), true)
	var shutdown_ui: ShutdownOnUnreachable = (
		ShutdownOnUnreachable
		. new(
			[
				{"expect": "pick_on_map:voyage.destination", "choose": 14 * 24 + 18},
				{"expect": "show_text:ui:voyage.point_unreachable"},
			],
			fail_test
		)
	)
	shutdown_ui.target_calendar = base_shut.services.calendar
	var ctx_shut: FlowContext = FlowContext.new(
		base_shut.state, base_shut.data, shutdown_ui, base_shut.events, base_shut.services
	)
	var res_shut: FlowResult = await AutoPilotFlow.destination(ctx_shut, ctx_shut.services.voyage)
	assert_eq(res_shut.kind, FlowResult.Kind.LOAD_REQUESTED, "不可达提示期间日历失效返回中断")


func test_seam_handoff_aborts_pending_arrival_and_real_cancel_preserves_it() -> void:
	# 1) 旧航线恰好停在村落泊位 (12,14) 待处理到站；本拍按 5 改点跨缝（SEAM_HANDOFF）：
	#    不得再弹旧村确认，直接中止旧自动航行并回到 sea_input 执行跨段首步向西离开。
	var dest_cmd: SeaCommand = SeaCommand.new()
	dest_cmd.action = &"destination"
	var west_cmd: SeaCommand = SeaCommand.new()
	west_cmd.action = &"move"
	west_cmd.value = 6
	var stop_cmd: SeaCommand = SeaCommand.new()
	stop_cmd.action = &"return_title"
	var ctx_handoff: FlowContext = _make_context(
		[dest_cmd, west_cmd, stop_cmd],
		[
			{
				"expect": "pick_on_map:voyage.destination",
				"cancelled": true,
				"text": MapPickSpec.SEAM_HANDOFF,
			}
		],
		Vector2i(12, 14),
		Vector2i(14, 14),
		true
	)
	ctx_handoff.state.discoveries[0].rumor = true
	var fleet_h: Fleet = ctx_handoff.state.player_fleet()
	fleet_h.target_x = 12
	fleet_h.target_y = 14
	ctx_handoff.state.voyage.auto_navigation = true
	ctx_handoff.services.voyage.auto_landing_cell = Vector2i(14, 14)
	await VoyageFlow.run(ctx_handoff, ctx_handoff.services.voyage)
	assert_false(ctx_handoff.state.voyage.auto_navigation, "跨缝交接立即中止旧自动航行")
	assert_eq(ctx_handoff.services.voyage.auto_landing_cell, Vector2i(-1, -1), "跨缝交接清除旧村落目标")
	assert_lt(fleet_h.world_x, 12, "未弹旧确认，本拍直接执行向西跨段移动")

	# 2) 对照：同一到站间隙按 5 后普通取消（非跨缝交接），保留旧航线并正常弹出村落确认、选等待后锚泊
	var cancel_dest: SeaCommand = SeaCommand.new()
	cancel_dest.action = &"destination"
	var ctx_real_cancel: FlowContext = _make_context(
		[cancel_dest],
		[
			{"expect": "pick_on_map:voyage.destination", "cancelled": true},
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.village", "choose": 4},
		],
		Vector2i(12, 14),
		Vector2i(14, 14),
		true
	)
	ctx_real_cancel.state.discoveries[0].rumor = true
	var fleet_c: Fleet = ctx_real_cancel.state.player_fleet()
	fleet_c.target_x = 12
	fleet_c.target_y = 14
	ctx_real_cancel.state.voyage.auto_navigation = true
	ctx_real_cancel.services.voyage.auto_landing_cell = Vector2i(14, 14)
	var end_cancel: VoyageEnd = await VoyageFlow.run(
		ctx_real_cancel, ctx_real_cancel.services.voyage
	)
	assert_eq(end_cancel.kind, VoyageEnd.Kind.LANDED, "普通取消保留旧到站并正常进入村落等待")
	assert_true(ctx_real_cancel.state.voyage.anchored)
	assert_eq(ctx_real_cancel.state.voyage.landing_kind, 3)


func test_shortcut_sail_out_stops_old_autopilot_and_stale_wait_requires_adjacency() -> void:
	# 1) P2-1：前往远处村落的自动航行途中，经邻村快捷登陆答是再选“出航”后，停止原自动航行且清除旧村目标
	var ctx_sail: FlowContext = _make_context(
		[],
		[
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "world.village", "choose": 3},
			{"expect": "confirm:ui:world.confirm", "choose": 1},
		],
		Vector2i(12, 14),
		Vector2i(14, 14),
		true
	)
	ctx_sail.state.discoveries[0].rumor = true
	ctx_sail.state.voyage.auto_navigation = true
	ctx_sail.services.voyage.auto_landing_cell = Vector2i(4, 14)
	await SeaLandingFlow.run_site(ctx_sail, ctx_sail.services.voyage, 0)
	assert_false(ctx_sail.state.voyage.auto_navigation, "真正进村再出航后中止旧自动航行")
	assert_eq(ctx_sail.services.voyage.auto_landing_cell, Vector2i(-1, -1))
	assert_false(ctx_sail.state.voyage.anchored, "出航后解除锚泊")

	# 2) P2-2：船位与过期待机记录不一致（远离村落），run_site 经邻接复核拦截、不得远程重开村落菜单
	var ctx_stale: FlowContext = _make_context([], [], Vector2i(5, 14), Vector2i(14, 14), true)
	ctx_stale.state.discoveries[0].rumor = true
	ctx_stale.state.voyage.landing_kind = 3
	ctx_stale.state.voyage.current_landing_site_id = 0
	ctx_stale.state.voyage.current_landing_water = 1
	ctx_stale.services.voyage.landing_site = 0
	ctx_stale.services.voyage.landing_water = 1
	await SeaLandingFlow.run_site(ctx_stale, ctx_stale.services.voyage, 0)
	assert_eq(ctx_stale.services.voyage.get_player_position(), Vector2i(5, 14), "非邻接位不远程重开村落菜单")
