# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/world-map.md §4.5、§4.6；DEC-HD2D-DETAILS 第 6 条；审计 NAV-17、HD2D-8、HD2D-27。
# 海上港名牌：规则视窗内或被点选的港口显示名牌，同屏最多 4 个、按离旗舰远近取；暴风、浓雾只显示被点选的港；
# 未知港显示“？”，补给港改名后显示自定名；鼠标点名牌驶往该港。自动航行时在舰队目标格画目的地标记，关掉自动位即隐藏。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func _entries(cells: Array[Vector2i]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for index: int in cells.size():
		result.append({"id": index, "cell": cells[index]})
	return result


func test_choose_takes_window_ports_nearest_first_up_to_limit() -> void:
	var ports: Array[Dictionary] = _entries(
		[
			Vector2i(10, 10),
			Vector2i(12, 10),
			Vector2i(20, 20),
			Vector2i(30, 10),
			Vector2i(11, 11),
			Vector2i(5, 5),
			Vector2i(26, 26),
		]
	)
	# 视窗 (5,5) 起 24×24：编号 3（x=30）与 6（26,26 在边上，含）各在内外。
	var chosen: Array[int] = Hd2dSeaPortLabels.choose(
		ports, Vector2i(5, 5), 24, Vector2i(10, 10), 0, -1, false, 4
	)
	assert_eq(chosen, [0, 4, 1, 5] as Array[int], "视窗内按离旗舰远近取前 4 个")
	chosen = Hd2dSeaPortLabels.choose(ports, Vector2i(5, 5), 24, Vector2i(10, 10), 0, 3, false, 4)
	assert_eq(chosen[0], 3, "被点选的港排第一，视窗外也显示")
	assert_eq(chosen.size(), 4)
	chosen = Hd2dSeaPortLabels.choose(ports, Vector2i(5, 5), 24, Vector2i(10, 10), 0, 2, true, 4)
	assert_eq(chosen, [2] as Array[int], "暴风、浓雾只显示被点选的港")
	chosen = Hd2dSeaPortLabels.choose(ports, Vector2i(5, 5), 24, Vector2i(10, 10), 0, -1, true, 4)
	assert_true(chosen.is_empty())


func test_choose_wraps_east_west() -> void:
	var ports: Array[Dictionary] = _entries([Vector2i(2, 10), Vector2i(90, 10)])
	# 地图宽 100，视窗从 x=90 起 24 格，跨过东西接缝到 x=13。
	var chosen: Array[int] = Hd2dSeaPortLabels.choose(
		ports, Vector2i(90, 0), 24, Vector2i(98, 10), 100, -1, false, 4
	)
	assert_eq(chosen, [0, 1] as Array[int], "接缝另一侧的港在视窗内，离旗舰 4 格最近")
	assert_eq(Hd2dSeaPortLabels._nearest(-96, 100), 4)
	assert_eq(Hd2dSeaPortLabels._nearest(96, 100), -4)


func test_text_hides_unknown_and_prefers_custom_name() -> void:
	var labels: Hd2dSeaPortLabels = Hd2dSeaPortLabels.new()
	labels.labeler = func(ref: TextRef) -> String: return "名:" + String(ref.id)
	var location: PortLocation = PortLocation.new()
	location.name_text_id = "dos-zh:PORT:0"
	assert_eq(labels.text_of(location), "？", "未知港")
	assert_eq(labels.text_of(null), "？")
	location.known = true
	assert_eq(labels.text_of(location), "名:dos-zh:PORT:0")
	location.custom_name = "新港"
	assert_eq(labels.text_of(location), "新港", "补给港改名")
	labels.free()


func test_view_labels_window_ports_and_marks_auto_destination() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var port: PortDef = null
	for row: Dictionary in data.table(&"ports"):
		var candidate: PortDef = PortDef.new(row)
		if candidate.world_x >= 0 and candidate.world_y >= 0:
			port = candidate
			break
	assert_not_null(port, "合成数据里有带坐标的港口")
	if port == null:
		return
	var cell: Vector2i = Vector2i(port.world_x, port.world_y)
	var state: GameState = session.ctx.state
	var flagship: Fleet = state.player_fleet()
	flagship.world_x = cell.x + 3
	flagship.world_y = cell.y + 3
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, ArtResolver.new(), 1000.0)
	view.set_label_resolver(func(ref: TextRef) -> String: return String(ref.id))
	var world: WorldService = session.ctx.services.world
	world.sea_origin = cell - Vector2i(5, 5)
	view.enter(state)
	assert_true(view.port_labels.shown_ids().has(port.id), "视窗内的港显示名牌")
	var location: PortLocation = null
	for entry: PortLocation in state.port_locations:
		if entry.id == port.id:
			location = entry
	var plate: PanelContainer = view.port_labels.plates[port.id]
	var label: Label = plate.get_child(0)
	if location != null:
		location.known = false
		view.refresh()
		assert_eq(label.text, "？", "未知港显示问号")
		location.known = true
		location.custom_name = "补给一号"
		view.refresh()
		assert_eq(label.text, "补给一号")
	assert_eq(plate.mouse_filter, Control.MOUSE_FILTER_IGNORE, "名牌不挡海面点选")
	# 鼠标点名牌（徽标）：按那个港的格驶往并靠港（主导 2026-10-27：只用鼠标能玩通）。
	view.port_labels.place(view.stage.camera())
	var on_plate: Vector2 = Rect2(plate.position, plate.size).get_center()
	assert_eq(view.port_labels.hit_cell(on_plate), cell, "点中名牌取港口格")
	watch_signals(view.controls)
	view.controls.waiting = true
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.position = on_plate
	click.global_position = on_plate
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true  # 海上按下就算点击（DEC-MOVE-CONTINUOUS）
	view.controls._unhandled_input(click)
	assert_signal_emitted_with_parameters(view.controls, "answered", [&"destination", 0])
	assert_eq(view._queued_pick, cell, "目的地是港口格，到达后按原版靠港")
	# 视窗挪开后淡出；暴风时只有自动航行的目标港显示。
	world.sea_origin = cell + Vector2i(100, 100)
	view.refresh()
	assert_false(view.port_labels.shown_ids().has(port.id), "离开视窗淡出")
	state.voyage.anomaly = WorldService.ANOMALY_STORM
	AutoPilotRules.select_target(flagship, state.voyage, cell + Vector2i(1, 0), false)
	view.refresh()
	assert_eq(view.port_labels.shown_ids(), [port.id] as Array[int], "暴风只显示被点选的港")
	assert_true(view.markers.destination.visible, "自动航行画目的地标记")
	assert_eq(view.markers.destination.position.x, view.ship_point(cell + Vector2i(1, 0)).x)
	AutoPilotRules.stop(flagship, state.voyage)
	view.refresh()
	await get_tree().process_frame
	assert_false(view.markers.destination.visible, "停止自动航行后隐藏")
	assert_true(view.port_labels.shown_ids().is_empty())
	view.leave()


## RCW-0274：港徽标靠视口右/上边缘时，长港名牌夹回安全边距内，末字与边框不被裁切，点击仍命中该港。
func test_edge_port_nameplate_clamped_inside_viewport() -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	add_child_autofree(vp)
	var labels: Hd2dSeaPortLabels = Hd2dSeaPortLabels.new()
	vp.add_child(labels)
	var camera: Camera3D = Camera3D.new()
	vp.add_child(camera)
	camera.position = Vector3(0.0, 20.0, 20.0)
	camera.look_at(Vector3.ZERO, Vector3.UP)
	await get_tree().process_frame
	var viewport: Vector2 = labels.get_viewport_rect().size
	assert_gt(viewport.x, 100.0)
	var ray_origin: Vector3 = camera.project_ray_origin(Vector2(viewport.x - 4.0, 6.0))
	var ray_dir: Vector3 = camera.project_ray_normal(Vector2(viewport.x - 4.0, 6.0))
	var anchor: Vector3 = ray_origin + ray_dir * 25.0
	labels._cells[33] = Vector2i(216, 248)
	labels.show_ports([33] as Array[int], {33: "阿姆斯特丹"}, {33: anchor})
	labels.place(camera)
	var plate: PanelContainer = labels.plates[33]
	assert_gte(plate.position.x, 0.0, "不越左缘")
	assert_lte(plate.position.x + plate.size.x, viewport.x + 0.5, "长港名不越右缘")
	assert_gte(plate.position.y, 0.0, "不越顶缘")
	assert_lte(plate.position.y + plate.size.y, viewport.y + 0.5, "不越底缘")
	assert_eq(
		labels.hit_cell(Rect2(plate.position, plate.size).get_center()),
		Vector2i(216, 248),
		"夹回屏内后点击仍命中阿姆斯特丹"
	)
	# 同边两港夹边时互不叠压，点击各自中心都能命中对应港口（按视觉绘制反序拾取）。
	var ray1: Vector3 = (
		camera.project_ray_origin(Vector2(640.0, 1.0))
		+ camera.project_ray_normal(Vector2(640.0, 1.0)) * 25.0
	)
	var ray2: Vector3 = (
		camera.project_ray_origin(Vector2(640.0, 49.0))
		+ camera.project_ray_normal(Vector2(640.0, 49.0)) * 25.0
	)
	labels._cells[34] = Vector2i(220, 248)
	labels.show_ports([33, 34] as Array[int], {33: "阿姆斯特丹", 34: "汉堡"}, {33: ray1, 34: ray2})
	labels.place(camera)
	var p1: PanelContainer = labels.plates[33]
	var p2: PanelContainer = labels.plates[34]
	var r1: Rect2 = Rect2(p1.position, p1.size)
	var r2: Rect2 = Rect2(p2.position, p2.size)
	assert_false(r1.intersects(r2), "同边夹回的两块港名牌互相避让不重叠")
	assert_eq(labels.hit_cell(r1.get_center()), Vector2i(216, 248), "点第一牌命中 33 号港")
	assert_eq(labels.hit_cell(r2.get_center()), Vector2i(220, 248), "点第二牌命中 34 号港")
	# 紧邻两牌本体优先于扩充容错区：点上牌底缘内侧 1 像素仍命中上牌，反序展示同样准确。
	var near_y: float = r1.end.y + r2.size.y + 2.5
	var ray_near: Vector3 = (
		camera.project_ray_origin(Vector2(640.0, near_y))
		+ camera.project_ray_normal(Vector2(640.0, near_y)) * 25.0
	)
	labels.show_ports([33, 34] as Array[int], {33: "阿姆斯特丹", 34: "汉堡"}, {33: ray1, 34: ray_near})
	labels.place(camera)
	r1 = Rect2(p1.position, p1.size)
	r2 = Rect2(p2.position, p2.size)
	var inner_rim: Vector2 = Vector2(r1.get_center().x, r1.end.y - 1.0)
	assert_eq(labels.hit_cell(inner_rim), Vector2i(216, 248), "上牌底缘内侧 1px 不被下牌扩充区抢走")
	assert_eq(labels.hit_cell(r2.get_center()), Vector2i(220, 248), "下牌中心仍命中 34 号港")
	labels.show_ports([34, 33] as Array[int], {33: "阿姆斯特丹", 34: "汉堡"}, {33: ray1, 34: ray_near})
	labels.place(camera)
	r1 = Rect2(p1.position, p1.size)
	r2 = Rect2(p2.position, p2.size)
	assert_eq(
		labels.hit_cell(Vector2(r1.get_center().x, r1.end.y - 1.0)),
		Vector2i(216, 248),
		"反序排列时上牌内缘仍命中 33 号港"
	)
	assert_eq(labels.hit_cell(r2.get_center()), Vector2i(220, 248), "反序排列时下牌中心命中 34 号港")
