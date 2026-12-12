# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-118（RCW-0061）：海上“指令→侦察”点画面上清楚可见的船，提示“连个船影都看不见”。
# 舰队格是 2×2 船位的左上格，船画在占地中心再加格内分数偏移，点船身按落点取整会落到相邻格；
# 地图选格改为点中画出来的船体时取那支舰队的格（Hd2dSeaFleetPick），点不到船时照旧按落点取格。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func _view(npc: Fleet) -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var state: GameState = session.ctx.state
	var player: Fleet = state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	state.fleets.append(npc)
	var world: WorldService = session.ctx.services.world
	world.lookout_radius = 8
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1.0)
	view.idle_steps = false
	view.enter(state)
	return view


func _npc() -> Fleet:
	var npc: Fleet = Fleet.new()
	npc.uid = 999
	npc.slot = 1
	npc.status_condition_0 = true
	npc.world_x = 17
	npc.world_y = 13
	# 格内分数偏右下（RCW-0061 静态核对：分数不小于 30 时船画到右下）
	npc.fraction_x = 50
	npc.fraction_y = 50
	return npc


func test_click_on_drawn_hull_picks_fleet_cell() -> void:
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	assert_true(view.fleets.drawn.has(npc.uid), "舰队可见")
	var camera: Camera3D = view.stage.camera()
	var ship: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	var hull: Vector2 = camera.unproject_position(ship.position)
	assert_ne(view.pick_cell(hull), Vector2i(17, 13), "按落点取整落到相邻格（改前的错位）")
	assert_eq(Hd2dSeaFleetPick.cell(view, hull), Vector2i(17, 13), "点船身取舰队格")
	var mast: Vector2 = camera.unproject_position(ship.position + Vector3.UP * 0.5)
	assert_eq(Hd2dSeaFleetPick.cell(view, mast), Vector2i(17, 13), "点帆也算点中")
	var sea: Vector2 = view.cell_screen_position(Vector2i(8, 6))
	assert_eq(Hd2dSeaFleetPick.cell(view, sea), view.pick_cell(sea), "点空海面照旧按落点取格")
	view.leave()


func test_scout_pick_answers_clicked_ship() -> void:
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"voyage.scout"
	for value: int in SeaScoutRules.WINDOW * SeaScoutRules.WINDOW:
		var point: Vector2i = SeaScoutRules.cell(view.origin, value)
		spec.options.append(
			MenuOption.make(value, TextRef.ui("voyage.scout.point", [point.x, point.y]))
		)
	var probe: Array[Choice] = []
	var wait: Callable = func() -> void: probe.append(await view.pick_on_map(spec))
	wait.call()
	var ship: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	var release: InputEventMouseButton = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = view.stage.camera().unproject_position(ship.position)
	view._unhandled_input(release)
	assert_eq(probe.size(), 1, "点船身即选定")
	if probe.size() == 1:
		var value: int = probe[0].value
		assert_eq(SeaScoutRules.cell(view.origin, value), Vector2i(17, 13), "侦察拿到舰队所在格")
	view.leave()


## RC-118（用户 2026-11-08 定）：点自己的旗舰取旗舰格，侦察规则在该格没有可侦察的船，流程改提示“那是我们自己的船”。
func test_click_on_own_flagship_picks_flagship_cell() -> void:
	var npc: Fleet = _npc()
	npc.world_x = 22
	npc.world_y = 18
	var view: Hd2dSeaView = _view(npc)
	var state: GameState = view.session.ctx.state
	var flagship: Fleet = state.player_fleet()
	var at: Vector2 = view.stage.camera().unproject_position(view.player.position)
	var cell: Vector2i = Hd2dSeaFleetPick.cell(view, at)
	assert_eq(cell, NpcRules.position(flagship), "点旗舰取旗舰格")
	assert_true(SeaScoutRules.fleets_at(state, cell).is_empty(), "侦察规则仍排除主角舰队")
	view.leave()


## 别的船投影盖住旗舰时（NPC 离旗舰 3 格），点旗舰仍判定旗舰。
func test_flagship_wins_when_hulls_overlap() -> void:
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	var flagship: Fleet = view.session.ctx.state.player_fleet()
	var camera: Camera3D = view.stage.camera()
	var at: Vector2 = camera.unproject_position(view.player.position)
	var other: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	var box: Rect2 = Hd2dSeaFleetPick.hull_rect(
		camera, other.position, other.length_cells * view.cell_size
	)
	assert_true(box.has_point(at), "夹具里 NPC 船的投影盖住旗舰")
	assert_eq(Hd2dSeaFleetPick.cell(view, at), NpcRules.position(flagship), "重叠时优先旗舰")
	view.leave()


## RC-118（RC11 路线 E，DEC-MODERNIZE）：刚出里斯本，港口徽标旁那圈停港船（10h 置位）点得中，原版侦察不认、
## 报“连个船影都看不见”。侦察选格改为也认停港舰队；规则默认参数仍照原版排除。
func test_docked_fleet_is_scoutable() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var npc: Fleet = _npc()
	for person: Person in state.persons:
		if person.id != state.player.hero_id:
			npc.admiral_id = person.id
			break
	npc.status_condition_4 = true
	state.fleets.append(npc)
	var cell: Vector2i = NpcRules.position(npc)
	assert_true(SeaScoutRules.fleets_at(state, cell).is_empty(), "原版条件排除停港舰队")
	assert_eq(SeaScoutRules.fleets_at(state, cell, true), [npc] as Array[Fleet], "侦察选格认停港舰队")


## RC-118（RCW-0209）：侦察窗口 24 格比 23 格选框多一列一行；点最右一列、最下一行的格也作答（改前点了没反应）。
func test_scout_pick_accepts_window_edge_cells() -> void:
	var view: Hd2dSeaView = _view(_npc())
	var edge: Array[Vector2i] = [
		Vector2i(SeaScoutRules.WINDOW - 1, 5), Vector2i(4, SeaScoutRules.WINDOW - 1)
	]
	for offset: Vector2i in edge:
		var spec: MapPickSpec = MapPickSpec.new()
		spec.id = &"voyage.scout"
		for value: int in SeaScoutRules.WINDOW * SeaScoutRules.WINDOW:
			var point: Vector2i = SeaScoutRules.cell(view.origin, value)
			spec.options.append(
				MenuOption.make(value, TextRef.ui("voyage.scout.point", [point.x, point.y]))
			)
		var probe: Array[Choice] = []
		var wait: Callable = func() -> void: probe.append(await view.pick_on_map(spec))
		wait.call()
		view._select_pointer_cell(view.origin + offset)
		assert_eq(probe.size(), 1, "窗口边上的格 %s 也作答" % offset)
		if probe.size() == 1:
			assert_eq(SeaScoutRules.cell(view.origin, probe[0].value), view.origin + offset)
	view.leave()


## RC-118（RCW-0209）：船头朝屏幕上下时，点船尾下半截也算点中（命中框并上船模实际投影）。
func test_hit_rect_covers_stern_when_ship_points_up() -> void:
	var size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	var ship: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	ship.model = Node3D.new()
	ship.add_child(ship.model)
	ship.model.rotation.y = Hd2dSeaShip.yaw_for(0)
	ship.model.scale = Vector3.ONE * 2.0
	var hull: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.0, 0.3, 0.3)
	hull.mesh = box
	ship.model.add_child(hull)
	var camera: Camera3D = view.stage.camera()
	var xf: Transform3D = hull.global_transform
	var bow: Vector2 = camera.unproject_position(xf * Vector3(0.48, 0, 0))
	var stern: Vector2 = camera.unproject_position(xf * Vector3(-0.48, 0, 0))
	var low: Vector2 = stern if stern.y > bow.y else bow
	var old: Rect2 = Hd2dSeaFleetPick.hull_rect(
		camera, ship.position, ship.length_cells * view.cell_size
	)
	assert_false(old.has_point(low), "改前：船尾下半截在命中框外 %s %s" % [old, low])
	assert_eq(Hd2dSeaFleetPick.cell(view, low), NpcRules.position(npc), "点船尾下半截取舰队格")
	view.leave()
	get_tree().root.size = size


## RC-118（RCW-0209）：游戏里海上点击按下就经 _target 作答（TravelInput）；这条路也按船体命中，
## 取舰队格并带上舰队 uid（原来只按落点取格，点停港船报看不见船）。
func test_press_path_answers_clicked_ship_with_uid() -> void:
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	var spec: MapPickSpec = MapPickSpec.new()
	spec.id = &"voyage.scout"
	for value: int in SeaScoutRules.WINDOW * SeaScoutRules.WINDOW:
		var point: Vector2i = SeaScoutRules.cell(view.origin, value)
		spec.options.append(
			MenuOption.make(value, TextRef.ui("voyage.scout.point", [point.x, point.y]))
		)
	var probe: Array[Choice] = []
	var wait: Callable = func() -> void: probe.append(await view.pick_on_map(spec))
	wait.call()
	var ship: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	var at: Vector2 = view.stage.camera().unproject_position(ship.position)
	assert_ne(view.pick_cell(at), Vector2i(17, 13), "前提：按落点取整落到相邻格")
	view._target(at)
	assert_eq(probe.size(), 1, "按下即作答")
	if probe.size() == 1:
		assert_eq(SeaScoutRules.cell(view.origin, probe[0].value), Vector2i(17, 13), "取舰队格")
		assert_eq(MapPickSpec.fleet_uid(probe[0]), npc.uid, "带上点中的舰队")
	view.leave()
