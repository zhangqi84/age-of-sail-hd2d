# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：A2 海上整屏视图侧 7 样（主导 2026-11-11 派线 1；接口 local/ui-spec/A2-线1海上视图侧接口.md）：
# 点船命中、目标船圈、目的地与航线、港名牌挂点、侦察框、登陆点；缺省关。夹具同 test_hd2d_sea_rc118_scout_pick。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")

var _was: bool = false


func before_each() -> void:
	_was = Hd2dSeaWayfinding.enabled
	Hd2dSeaWayfinding.enabled = true


func after_each() -> void:
	Hd2dSeaWayfinding.enabled = _was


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
	return npc


## 1、2：点船身得舰队 uid，空海面为 -1；目标船圈套在那艘船的船体投影框上。
func test_fleet_at_and_target_ring() -> void:
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	assert_not_null(way, "开关开着时挂上 Wayfinding")
	var ship: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	var hull: Vector2 = view.stage.camera().unproject_position(ship.position)
	assert_eq(way.fleet_at(hull), npc.uid, "点船身")
	assert_eq(way.fleet_at(view.cell_screen_position(Vector2i(6, 5))), -1, "空海面")
	way.show_target_ring(npc.uid, true)
	way._process(0.0)
	assert_true(way.overlay.ring.has_point(hull), "船圈套住船体")
	assert_true(way.overlay.ring_hostile)
	assert_true(way.overlay.moored.is_empty())
	npc.status_condition_4 = true
	view.refresh()
	way._fill([])
	assert_eq(way.overlay.moored.size(), 1, "停港舰队显示小锚")
	way.hide_target_ring()
	way._process(0.0)
	assert_eq(way.overlay.ring, Rect2())
	view.leave()


## 5：侦察框按左上角与边长画：7 格见方时四角投到屏幕，内格线 6 条横 6 条竖（成对端点 24 个）；收起后清空。
func test_scout_window() -> void:
	var view: Hd2dSeaView = _view(_npc())
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	way.show_scout_window(Vector2i(11, 9), 7)
	way._process(0.0)
	assert_eq(way.overlay.scout.size(), 4)
	assert_eq(way.overlay.scout_lines.size(), 24)
	way.hide_scout_window()
	way._process(0.0)
	assert_eq(way.overlay.scout.size(), 0)
	view.leave()


## 定稿帧 09：侦察选格时鼠标停在框内的船上套金圈；框外的船、没在选格时都不套。
func test_scout_hover_ring() -> void:
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	var ship: Hd2dSeaShip = view.fleets.ship_of(npc.uid)
	var hull: Vector2 = view.stage.camera().unproject_position(ship.position)
	way._pointer = hull
	way._process(0.0)
	assert_false(way.overlay.ring.has_area(), "没在选格不套圈")
	way.show_scout_window(Vector2i(11, 9), 7)
	way._process(0.0)
	assert_eq(way.scout_target(hull), npc.uid, "框内的船")
	assert_true(way.overlay.ring.has_point(hull), "金圈套住框内的船")
	assert_false(way.overlay.ring_hostile, "侦察用金圈")
	way._pointer = view.cell_screen_position(Vector2i(6, 5))
	way._process(0.0)
	assert_false(way.overlay.ring.has_area(), "移到空海面圈收起")
	way.show_scout_window(Vector2i(0, 0), 7)
	way._pointer = hull
	way._process(0.0)
	assert_eq(way.scout_target(hull), -1, "框外的船不算")
	assert_false(way.overlay.ring.has_area(), "框外的船不套圈")
	view.leave()


## 6：登陆点按格画；点到可登陆格发 landing_picked，点到不可登陆格不发。
func test_landing_pick() -> void:
	var view: Hd2dSeaView = _view(_npc())
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	var ok: Vector2i = Vector2i(15, 12)
	var blocked: Vector2i = Vector2i(13, 12)
	way.show_landing({ok: true, blocked: false} as Dictionary[Vector2i, bool])
	way._process(0.0)
	assert_eq(way.overlay.landing.size(), 2)
	var picked: Array[Vector2i] = []
	way.landing_picked.connect(func(cell: Vector2i) -> void: picked.append(cell))
	for cell: Vector2i in [blocked, ok]:
		var release: InputEventMouseButton = InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		release.pressed = false
		var at: Dictionary = way.project(way.cell_center(cell))
		release.position = at["point"]
		way._unhandled_input(release)
	assert_eq(picked, [ok] as Array[Vector2i], "只认可登陆格")
	view.leave()


## 点船：quick_pick 开着时按下左键点中他国船发 fleet_clicked；关着、点自己的船或空海面都不发。
func test_quick_pick_emits_fleet_clicked() -> void:
	var npc: Fleet = _npc()
	var view: Hd2dSeaView = _view(npc)
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	var clicked: Array[int] = []
	way.fleet_clicked.connect(func(uid: int, _point: Vector2) -> void: clicked.append(uid))
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = view.stage.camera().unproject_position(view.fleets.ship_of(npc.uid).position)
	way._unhandled_input(press)
	assert_eq(clicked.size(), 0, "没在等航行输入时不拦")
	way.quick_pick = true
	way._unhandled_input(press)
	assert_eq(clicked, [npc.uid] as Array[int])
	press.position = view.stage.camera().unproject_position(view.player.position)
	way._unhandled_input(press)
	press.position = view.cell_screen_position(Vector2i(6, 5))
	way._unhandled_input(press)
	assert_eq(clicked.size(), 1, "自己的船和空海面照旧")
	view.leave()


func test_destination_marker_centered() -> void:
	var point: Vector2 = Vector2(640, 360)
	for k: float in [1.0, 2.0 / 3.0]:
		var box: Rect2 = Hd2dSeaWayfindingOverlay.dest_rect(point, k)
		assert_almost_eq(box.get_center(), point, Vector2(0.01, 0.01), "圆心落在目的地点上")
		assert_almost_eq(box.size, Vector2(64, 56) * k, Vector2(0.01, 0.01), "按切图原比例")


func test_route_curve_arcs_upward() -> void:
	var start: Vector2 = Vector2(200, 600)
	var end: Vector2 = Vector2(1000, 500)
	var curve: PackedVector2Array = Hd2dSeaWayfindingOverlay.route_curve(start, end, 1.0)
	assert_almost_eq(curve[0], start, Vector2(0.01, 0.01), "起点落在船上")
	assert_almost_eq(curve[curve.size() - 1], end, Vector2(0.01, 0.01), "终点落在圆心")
	var middle: Vector2 = curve[curve.size() >> 1]
	var rise: float = (start + end).y * 0.5 - middle.y
	assert_gt(rise, 40.0, "朝屏幕上方拱起")
	assert_lte(rise, Hd2dSeaWayfindingOverlay.ROUTE_ARC_MAX + 0.01, "拱高有上限")
	# 反过来走同一条线，弧仍在同一侧；竖直线不拱，过竖直时不跳边。
	var back: PackedVector2Array = Hd2dSeaWayfindingOverlay.route_curve(end, start, 1.0)
	assert_almost_eq(back[back.size() >> 1], middle, Vector2(0.01, 0.01))
	var upright: PackedVector2Array = Hd2dSeaWayfindingOverlay.route_curve(
		Vector2(500, 100), Vector2(500, 700), 1.0
	)
	assert_almost_eq(upright[upright.size() >> 1].x, 500.0, 0.01)


func test_route_dashes_evenly_spaced() -> void:
	var curve: PackedVector2Array = Hd2dSeaWayfindingOverlay.route_curve(
		Vector2(200, 600), Vector2(1000, 500), 1.0
	)
	var dashes: Array[PackedVector2Array] = Hd2dSeaWayfindingOverlay.route_dashes(curve, 10.0, 8.0)
	assert_gt(dashes.size(), 30)
	assert_almost_eq(dashes[0][0], curve[0], Vector2(0.01, 0.01), "第一段从船起")
	for index: int in dashes.size() - 1:
		var dash: PackedVector2Array = dashes[index]
		var length: float = 0.0
		for at: int in dash.size() - 1:
			length += dash[at].distance_to(dash[at + 1])
		assert_almost_eq(length, 10.0, 0.05, "每段等长")
		var next: PackedVector2Array = dashes[index + 1]
		assert_almost_eq(dash[dash.size() - 1].distance_to(next[0]), 8.0, 0.2, "间隔等距")


func test_fade_by_night_amount() -> void:
	assert_almost_eq(Hd2dSeaWayfindingOverlay.fade(0.0, 0.9, 0.7), 0.9, 0.001, "白天浓")
	assert_almost_eq(Hd2dSeaWayfindingOverlay.fade(1.0, 0.9, 0.7), 0.7, 0.001, "夜间淡")
	assert_almost_eq(Hd2dSeaWayfindingOverlay.fade(0.5, 1.0, 0.78), 0.89, 0.001, "晨昏线性过渡")
	assert_almost_eq(Hd2dSeaWayfindingOverlay.fade(3.0, 1.0, 0.78), 0.78, 0.001)


## 开关关着：海上视图不挂 Wayfinding。
func test_switch_off_detaches() -> void:
	Hd2dSeaWayfinding.enabled = false
	var view: Hd2dSeaView = _view(_npc())
	assert_null(Hd2dSeaWayfinding.of(view))
	view.leave()


## 定稿帧 09 目标圈（主导 11-21 要求数值证）：真实海上镜头、真实船模（船型 0），朝北、朝东、东北三种朝向，
## 金圈矩形与船模顶点投影外接框的上下、左右留白之差都在圈高、圈宽的 10% 以内（船在圈里居中）。
func test_target_ring_centers_real_ship_model() -> void:
	var size: Vector2i = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	var view: Hd2dSeaView = _view(_npc())
	var ship: Hd2dSeaShip = view.player
	ship.show_type(ArtResolver.new(), view._ships_desc, 0, Color.WHITE)
	assert_not_null(ship.model, "真实船模")
	var camera: Camera3D = view.stage.camera()
	for heading: int in [0, 2, 1]:
		ship.model.rotation.y = Hd2dSeaShip.yaw_for(heading)
		var ring: Rect2 = Hd2dSeaFleetPick.ring_rect(camera, ship, 1.0)
		var hull: Rect2 = Rect2()
		var first: bool = true
		for mesh: VisualInstance3D in ship.model.find_children(
			"*", "VisualInstance3D", true, false
		):
			for local: Vector3 in Hd2dSeaFleetPick._points_of(mesh):
				var point: Vector2 = camera.unproject_position(mesh.global_transform * local)
				hull = Rect2(point, Vector2.ZERO) if first else hull.expand(point)
				first = false
		var top: float = hull.position.y - ring.position.y
		var bottom: float = ring.end.y - hull.end.y
		var left: float = hull.position.x - ring.position.x
		var right: float = ring.end.x - hull.end.x
		gut.p(
			(
				"RING heading=%d ring=%s hull=%s 上=%.1f 下=%.1f 左=%.1f 右=%.1f"
				% [heading, ring, hull, top, bottom, left, right]
			)
		)
		assert_true(ring.encloses(hull), "圈包住船 %d" % heading)
		assert_lt(absf(top - bottom), ring.size.y * 0.1, "上下居中 %d" % heading)
		assert_lt(absf(left - right), ring.size.x * 0.1, "左右居中 %d" % heading)
	view.leave()
	get_tree().root.size = size


func test_clip_polyline_trims_far_offscreen_route() -> void:
	# RCW-0262 回归：长距离委任航行（如澳门至果阿）目标港投影到几十万像素屏外时，
	# 裁剪到视口扩展框内再切虚线，只产生几十段可见虚线，不再每帧切出上万段屏外折线。
	var bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(1920, 1080)).grow(24.0)
	var far_curve: PackedVector2Array = Hd2dSeaWayfindingOverlay.route_curve(
		Vector2(960, 540), Vector2(-500000, 300000), 1.0
	)
	var runs: Array[PackedVector2Array] = Hd2dSeaWayfindingOverlay.clip_polyline(far_curve, bounds)
	assert_eq(runs.size(), 1, "从屏幕内伸向远处的航线裁成一段可见连续折线")
	var dash_count: int = 0
	for run: PackedVector2Array in runs:
		assert_almost_eq(run[0], Vector2(960, 540), Vector2(0.01, 0.01), "可见段仍从船位置起")
		for point: Vector2 in run:
			assert_true(bounds.grow(0.5).has_point(point), "裁剪后顶点全在扩展框内")
		dash_count += Hd2dSeaWayfindingOverlay.route_dashes(run, 10.0, 8.0).size()
	assert_gt(dash_count, 20, "屏内仍有正常可见虚线")
	assert_lt(dash_count, 200, "远距离委任航线裁剪后虚线段数有界，不再切出上万段")
	var outside: PackedVector2Array = PackedVector2Array(
		[Vector2(-5000, -5000), Vector2(-4000, -4000)]
	)
	assert_eq(Hd2dSeaWayfindingOverlay.clip_polyline(outside, bounds).size(), 0, "全屏外裁为空")
	var inside: PackedVector2Array = Hd2dSeaWayfindingOverlay.route_curve(
		Vector2(200, 600), Vector2(1000, 500), 1.0
	)
	var inside_runs: Array[PackedVector2Array] = Hd2dSeaWayfindingOverlay.clip_polyline(
		inside, bounds
	)
	assert_eq(inside_runs.size(), 1, "屏内折线保持整段")
	assert_eq(inside_runs[0].size(), inside.size(), "屏内顶点不丢")


func test_route_dashes_phase_stable_with_offset() -> void:
	# 回归：从静止目的地往船画虚线并带裁剪弧长相位，屏外裁剪后屏内虚线位置与未裁剪整段一致，航行时不爬行闪烁。
	var bounds: Rect2 = Rect2(Vector2.ZERO, Vector2(1920, 1080)).grow(24.0)
	var curve: PackedVector2Array = Hd2dSeaWayfindingOverlay.route_curve(
		Vector2(-400, 500), Vector2(960, 540), 1.0
	)
	var runs: Array[Dictionary] = Hd2dSeaWayfindingOverlay.clip_polyline_with_offset(curve, bounds)
	assert_eq(runs.size(), 1)
	var run_offset: float = runs[0]["offset"]
	var run_pts: PackedVector2Array = runs[0]["points"]
	assert_gt(run_offset, 100.0, "记录屏外已走弧长相位")
	var dashes: Array[PackedVector2Array] = Hd2dSeaWayfindingOverlay.route_dashes(
		run_pts, 10.0, 8.0, run_offset
	)
	assert_gt(dashes.size(), 20, "带相位裁剪后屏内虚线段正常")


func test_route_stays_visible_when_destination_covered_by_hud() -> void:
	# 回归：目的地落在 HUD 占用区内时只隐藏目的地圆标，航线虚线不整条熄灭闪烁。
	var view: Hd2dSeaView = _view(_npc())
	var water := PackedByteArray()
	water.resize(10000)
	view.session.ctx.data._world_map = WorldMapDef.new(100, 100, water)
	view.markers.configure({}, null, view.cell_size)
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	var fleet: Fleet = view.session.ctx.state.player_fleet()
	fleet.target_x = fleet.world_x - 3
	fleet.target_y = fleet.world_y + 2
	view.session.ctx.state.voyage.auto_navigation = true
	view.refresh()
	var end: Vector2 = (
		way
		. project(
			Vector3(view.markers.destination.position.x, 0.0, view.markers.destination.position.z)
		)["point"]
	)
	var reserved: Array[Rect2] = [Rect2(end - Vector2(40, 40), Vector2(80, 80))]
	way._fill(reserved)
	assert_lt(way.overlay.destination.x, 0.0, "被 HUD 遮住的目的地圆标隐藏")
	assert_eq(way.overlay.route.size(), 2, "航线弧线保持绘制，不因端点落入 HUD 整条闪烁消失")
	view.leave()


func test_voyage_moved_does_not_snap_camera_ahead() -> void:
	# 回归：voyage.moved 换步时 refresh(false) 不把镜头单帧瞬移到未平滑的规则格位置，
	# 避免每 tick 港名牌与航线单帧跳动闪烁。
	var view: Hd2dSeaView = _view(_npc())
	var fleet: Fleet = view.session.ctx.state.player_fleet()
	fleet.target_x = fleet.world_x - 5
	fleet.target_y = fleet.world_y + 2
	view.session.ctx.state.voyage.auto_navigation = true
	for step: int in 4:
		fleet.world_x -= 1
		var moved: GameEvent = GameEvent.new()
		moved.type = &"voyage.moved"
		moved.data = {"heading": 6, "moved": true}
		var before_focus: Vector3 = view.stage.rig.focus
		view.on_event(moved)
		var jump: float = view.stage.rig.focus.distance_to(before_focus)
		assert_lt(jump, view.cell_size * 0.6, "第 %d 步换步当帧镜头不瞬移到规则格（实测跳动 %.3f）" % [step, jump])
	view.leave()


func test_route_projects_waypoint_and_wrapped_slots_in_order() -> void:
	var view: Hd2dSeaView = _view(_npc())
	var water := PackedByteArray()
	water.resize(10000)
	view.session.ctx.data._world_map = WorldMapDef.new(100, 100, water)
	view.markers.configure({}, null, view.cell_size)
	var way: Hd2dSeaWayfinding = Hd2dSeaWayfinding.of(view)
	var ctx: FlowContext = view.session.ctx
	var fleet: Fleet = ctx.state.player_fleet()
	ctx.data._npc_graph = NpcGraph.new()
	ctx.data._npc_graph.nodes = [{"x": 18, "y": 10}, {"x": 16, "y": 10}]
	fleet.route_nodes = [0, 0, 0, 1]
	fleet.route_slot = 3
	fleet.route_reaches_destination = true
	fleet.route_filled = [true, false, false, true]
	fleet.waypoint_active = true
	fleet.waypoint_x = 14
	fleet.waypoint_y = 10
	fleet.exact_target = false
	fleet.target_x = 18
	fleet.target_y = 12
	ctx.state.voyage.auto_navigation = true
	view.refresh()
	way._fill([])
	assert_eq(way.overlay.route.size(), 5)
	for i: int in 3:
		var point: Vector2 = way.project(view.ship_point(Vector2i(14 + 2 * i, 10)))["point"]
		assert_eq(way.overlay.route[i + 1], point)
	view.leave()


func test_world_wind_and_current_transition_across_north() -> void:
	var view: Hd2dSeaView = _view(_npc())
	var voyage: VoyageControl = view.session.ctx.state.voyage
	voyage.wind_direction = 7
	voyage.wind_speed = 5
	view.refresh()
	view.wind.advance(.3)
	assert_almost_eq(
		Vector2.UP.rotated(view.wind.angle), Vector2(-1, -1).normalized(), Vector2.ONE * .001
	)
	var water := Hd2dSeaSurface.new()
	add_child_autofree(water)
	water.set_current(7, 4)
	water.advance(.5)
	var phase: float = water.current_phase
	assert_almost_eq(phase, .25 / 1.1, .001)
	water.set_current(1, 7)
	assert_eq(water.current_phase, phase)
	water.advance(.1)
	assert_almost_eq(water.current_dir, Vector2.UP, Vector2.ONE * .001)
	water.advance(.15)
	assert_almost_eq(water.current_dir, Vector2(1, -1).normalized(), Vector2.ONE * .001)
	water.set_current(-1, 6)
	assert_eq(water.current_strength, 0.)
	phase = water.current_phase
	water.advance(1.)
	assert_eq(water.current_phase, phase)
	view.leave()
