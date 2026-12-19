# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：A2 城市整屏分镜第 6 节（主导 2026-11-11）：线 1 视图侧四样——门与挂牌的悬停命中、设施名签挂点、
# 画面外目标的指引标、落点圈（Hd2dCityWayfinding，11-18 起 hd 皮肤下缺省开）。合成地图同 test_hd2d_city_click。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const WALL: int = 9
const DOOR: Vector2i = Vector2i(12, 9)

var _was_enabled: bool = false


func before_each() -> void:
	_was_enabled = Hd2dCityWayfinding.enabled
	Hd2dCityWayfinding.enabled = true


func after_each() -> void:
	Hd2dCityWayfinding.enabled = _was_enabled


func _fixture() -> Array:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	_fill(walk.map, Rect2i(9, 6, 7, 4))
	walk.map.doors = [{"x": DOOR.x, "y": DOOR.y, "building_id": 3}]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1000.0)
	view.idle_frames = false
	view.enter(0, walk)
	return [session, walk, view]


func _fill(map: CityMapDef, rows: Rect2i) -> void:
	for y: int in range(rows.position.y, rows.end.y):
		for x: int in range(rows.position.x, rows.end.x):
			map.tiles[y * map.width + x] = WALL


func _click(view: Hd2dCityView, point: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = false
	view.controls._unhandled_input(event)


func _wait_input(view: Hd2dCityView, probe: Array[CityCommand]) -> void:
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame


## 悬停命中与左键点选同一套规则：门格与门洞内框命中这道门；门洞外的侧墙、屋顶与空地不算（反馈 #5）。
func test_hover_hits_door_and_its_house_only() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	assert_not_null(view.wayfinding, "开关开着时视图建了 Wayfinding")
	var door_point: Vector2 = view.cell_screen_position(DOOR)
	assert_eq(Hd2dCityWayfinding.door_at_screen(view, door_point), DOOR, "门格")
	var doorway: Vector2 = view.stage.camera().unproject_position(
		view.door_front(DOOR) + Vector3(0, 1.2, 0)
	)
	assert_eq(Hd2dCityWayfinding.door_at_screen(view, doorway), DOOR, "门洞内框命中这道门")
	var side_wall: Vector2 = view.cell_screen_position(Vector2i(13, 7))
	var roof: Vector2 = view.cell_screen_position(Vector2i(12, 7))
	assert_eq(
		Hd2dCityWayfinding.door_at_screen(view, side_wall), Hd2dCityWayfinding.NO_DOOR, "门洞外的侧墙不算门"
	)
	assert_eq(
		Hd2dCityWayfinding.door_at_screen(view, roof), Hd2dCityWayfinding.NO_DOOR, "门洞上方的屋顶不算门"
	)
	var ground: Vector2 = view.cell_screen_position(view.walk.position() + Vector2i(3, 2))
	assert_eq(Hd2dCityWayfinding.door_at_screen(view, ground), Hd2dCityWayfinding.NO_DOOR, "空地")
	var events: Array = []
	view.wayfinding.hover_changed.connect(
		func(door: Vector2i, building: int) -> void: events.append([door, building])
	)
	view.wayfinding.update(door_point)
	view.wayfinding.update(door_point)
	assert_eq(events, [[DOOR, 3]], "悬停到门只发一次")
	view.wayfinding.update(ground)
	var last: Array = events.back()
	assert_eq(last, [Hd2dCityWayfinding.NO_DOOR, -1], "移开即收")
	view.wayfinding.update(door_point, false)
	assert_eq(view.wayfinding.hovered, Hd2dCityWayfinding.NO_DOOR, "菜单开着（不可悬停）时不命中")
	# 主导 11-20：居中确认卡在场时门牌进入提示、名签、指引标整层收起，卡关了再出来。
	ConfirmCardView.centered_open = true
	view.wayfinding.update(door_point)
	assert_eq(view.wayfinding.hovered, Hd2dCityWayfinding.NO_DOOR, "确认卡在场不命中门")
	assert_false(view.wayfinding._layer.visible, "确认卡在场时指引层收起")
	ConfirmCardView.centered_open = false
	view.wayfinding.update(door_point)
	assert_true(view.wayfinding._layer.visible, "卡关了指引层回来")
	view.leave()


## 名签挂点：门洞中线、离地 TAG_HEIGHT_M；在画面里时投到屏幕上，且位于门格上方。
func test_tag_anchor_sits_above_door() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	var anchor: Vector3 = Hd2dCityWayfinding.tag_anchor(view, DOOR)
	assert_almost_eq(anchor.x, (DOOR.x + 1.0) * view.cell_size, 0.001)
	assert_almost_eq(anchor.y, Hd2dCityWayfinding.TAG_HEIGHT_M, 0.001)
	var screen: Dictionary = Hd2dCityWayfinding.screen_anchor(view, anchor)
	var shown: bool = screen["visible"]
	assert_true(shown, "门在画面里")
	var tag: Vector2 = screen["point"]
	assert_lt(tag.y, view.cell_screen_position(DOOR).y, "名签在门格上方")
	view.leave()


## 指引标：目标在安全框里不画；在外面时贴到框边（内缩），朝向指向目标。
func test_edge_marker_clamps_to_safe_box() -> void:
	var box: Rect2 = Rect2(0, 0, 1000, 600)
	var right: Vector2 = Hd2dCityWayfinding.clamp_to_edge(box.get_center(), Vector2(10, 0), box)
	assert_eq(right, Vector2(1000, 300))
	var corner: Vector2 = Hd2dCityWayfinding.clamp_to_edge(box.get_center(), Vector2(-5, -3), box)
	assert_almost_eq(corner.x, 0.0, 0.01)
	assert_almost_eq(corner.y, 0.0, 0.01)
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	var camera: Camera3D = view.stage.camera()
	var size: Vector2 = view.get_viewport().get_visible_rect().size
	var safe: Rect2 = Rect2(Vector2.ZERO, size)
	var near: Dictionary = Hd2dCityWayfinding.edge_marker(
		camera, Hd2dCityWayfinding.tag_anchor(view, DOOR), safe
	)
	var near_inside: bool = near["inside"]
	assert_true(near_inside, "门在画面里不画指引标")
	var far_world: Vector3 = view.feet_point(view.walk.position()) + Vector3(200, 0, 0)
	var far: Dictionary = Hd2dCityWayfinding.edge_marker(camera, far_world, safe)
	var far_inside: bool = far["inside"]
	assert_false(far_inside)
	var point: Vector2 = far["point"]
	assert_almost_eq(point.x, Hd2dCityWayfinding.edge_box(safe).end.x, 0.5, "贴右边（内缩）")
	var angle: float = far["angle"]
	assert_lt(absf(angle), PI / 2.0, "朝右")
	# UX-001：点击画面外目标方向牌（纸签或箭头）直接解析为目标门格；重叠牌视觉上层优先；
	# 离街（父 CanvasLayer 隐藏，即使子节点 visible 仍为 true）与叠层隐藏均不劫持点击。
	var k: float = Hd2dCityWayfindingOverlay.scale_k()
	var mbox: Rect2 = Rect2(Vector2(24.0, 120.0), Vector2(180.0, 63.0) * k)
	view.wayfinding.overlay.visible = true
	view.wayfinding.overlay.markers = [
		{"name": "码头", "icon": null, "door": Vector2i(1, 1), "angle": 0.0, "box": mbox},
		{"name": "王宫", "icon": null, "door": DOOR, "angle": 0.0, "box": mbox},
	]
	assert_eq(Hd2dCityWayfinding.click_goal(view, mbox.get_center()), DOOR, "重叠方向牌按视觉上层优先命中")
	var arrow_pt: Vector2 = Vector2(
		mbox.end.x + Hd2dCityWayfindingOverlay.arrow_reach(k) * 0.5, mbox.get_center().y
	)
	assert_eq(Hd2dCityWayfinding.click_goal(view, arrow_pt), DOOR, "点方向牌箭头也命中目标门")
	view.wayfinding.leave_street()
	assert_true(view.wayfinding.overlay.visible, "leave_street 只藏父 CanvasLayer")
	assert_eq(
		view.wayfinding.marker_door_at(mbox.get_center()),
		Hd2dCityWayfinding.NO_DOOR,
		"父层隐藏/离街后绝不劫持点击"
	)
	view.wayfinding.back_on_street()
	view.wayfinding._layer.visible = true
	view.wayfinding.overlay.visible = false
	assert_eq(
		view.wayfinding.marker_door_at(mbox.get_center()), Hd2dCityWayfinding.NO_DOOR, "叠层隐藏不劫持点击"
	)
	view.leave()


## 落点圈：点地成功出现，换成拒绝或走到即收；开局目标设施的门位从 OpeningGoal 取（合成存档没有目标时为空）。
func test_goal_ring_follows_click() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	var probe: Array[CityCommand] = []
	await _wait_input(view, probe)
	var target: Vector2i = walk.position() + Vector2i(3, 2)
	_click(view, view.cell_screen_position(target))
	var ring: MeshInstance3D = view.wayfinding.get_node("GoalRing")
	assert_true(ring.visible, "点地后出现落点圈")
	assert_almost_eq(ring.position.x, view.feet_point(target).x, 0.001)
	view.stop_path()
	view.wayfinding.update(Vector2(-1, -1))
	assert_false(ring.visible, "寻路取消后收起")
	assert_eq(Hd2dCityWayfinding.target_doors(view), [] as Array[Vector2i])
	view.leave()


## A 版名签：走近 3 格内出现、离门 1 格加“进入”行；悬停时有门描边；远了不出。
func test_tags_near_door_and_outline_on_hover() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	assert_eq(Hd2dCityWayfinding.door_distance(DOOR + Vector2i(0, 1), DOOR), 0)
	assert_eq(Hd2dCityWayfinding.door_distance(DOOR + Vector2i(1, 2), DOOR), 1)
	assert_eq(Hd2dCityWayfinding.door_distance(DOOR + Vector2i(-3, 4), DOOR), 3)
	var overlay: Hd2dCityWayfindingOverlay = view.wayfinding.overlay
	walk.camera = Vector2i(4, 3)
	walk.relative = DOOR + Vector2i(0, 2) - walk.camera
	view.wayfinding.near_tags = false
	view.wayfinding.update(Vector2(-1, -1))
	assert_eq(overlay.tags.size(), 0, "鼠标：走近不出名签，靠悬停")
	# 键盘、手柄走近 3 格内出名签（A2 分镜第 3 帧）。
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	view.wayfinding._input(key)
	assert_true(view.wayfinding.near_tags, "按键后算键盘")
	view.wayfinding.update(Vector2(-1, -1))
	assert_eq(overlay.tags.size(), 1, "离门 1 格：出名签")
	if overlay.tags.is_empty():
		view.leave()
		return
	var enter: bool = overlay.tags[0]["enter"]
	assert_true(enter, "离门 1 格：加“进入”行")
	assert_eq(overlay.outline.size(), 0, "没悬停不描边")
	view.wayfinding.update(view.cell_screen_position(DOOR))
	assert_gt(overlay.outline.size(), 2, "悬停描边")
	walk.relative = DOOR + Vector2i(0, 8) - walk.camera
	view.wayfinding.update(Vector2(-2, -2))
	assert_eq(overlay.tags.size(), 0, "远了不出")
	view.leave()


## 缺省开（主导 2026-11-18）：总开关的初值为真，即 active。
func test_enabled_by_default() -> void:
	assert_true(_was_enabled, "总开关缺省为真")
	assert_true(Hd2dCityWayfinding.active())


## 开关关着：视图不建 Wayfinding，与原来完全一样。
func test_disabled_builds_nothing() -> void:
	Hd2dCityWayfinding.enabled = false
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	assert_null(view.wayfinding)
	assert_null(view.stage.world.get_node_or_null("Wayfinding"))
	view.leave()


## 指引标整块：贴右边时箭头一端贴着贴边点，整块收进框；压到 HUD 占用区时沿右边上下滑开，取近的一侧。
func test_marker_box_hugs_edge_and_avoids_reserved() -> void:
	var box: Rect2 = Rect2(48, 48, 904, 504)
	var size: Vector2 = Vector2(260, 64)
	var placed: Rect2 = Hd2dCityWayfinding.marker_box(
		Vector2(952, 400), 0.0, size, box, [] as Array[Rect2]
	)
	assert_almost_eq(placed.end.x, 952.0, 0.01, "箭头一端贴右边")
	assert_almost_eq(placed.get_center().y, 400.0, 0.01, "竖向以贴边点为中")
	var left: Rect2 = Hd2dCityWayfinding.marker_box(
		Vector2(48, 300), PI, size, box, [] as Array[Rect2]
	)
	assert_almost_eq(left.position.x, 48.0, 0.01, "朝左时箭头一端贴左边")
	var hud: Rect2 = Rect2(700, 380, 300, 60)
	var moved: Rect2 = Hd2dCityWayfinding.marker_box(
		Vector2(952, 400), 0.0, size, box, [hud] as Array[Rect2]
	)
	assert_false(moved.intersects(hud), "避开占用区")
	assert_almost_eq(moved.end.x, 952.0, 0.01, "仍贴右边")
	assert_lt(moved.end.y, hud.position.y + 0.01, "往上滑（离原位近）")
	assert_true(box.encloses(moved), "仍在框内")
	var reach: float = 30.0
	var spaced: Rect2 = Hd2dCityWayfinding.marker_box(
		Vector2(952, 400), 0.0, size, box, [hud] as Array[Rect2], reach
	)
	assert_false(spaced.intersects(hud.grow(reach)), "箭头伸出的长度也算进避让，箭尖不顶到占用区")
	var corner: Rect2 = Hd2dCityWayfinding.marker_box(
		Vector2(952, 552), PI / 4.0, size, box, [] as Array[Rect2]
	)
	assert_true(box.encloses(corner), "贴角时整块收进框")


## 指引标从主角往目标方向贴边：主角在画面偏下时，正右方的目标贴在右边偏下（不从画面中心算）。
func test_edge_marker_starts_from_hero() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	var camera: Camera3D = view.stage.camera()
	var size: Vector2 = view.get_viewport().get_visible_rect().size
	var safe: Rect2 = Rect2(Vector2.ZERO, size)
	var hero: Vector2 = Vector2(size.x * 0.5, size.y * 0.7)
	var far_world: Vector3 = view.feet_point(view.walk.position()) + Vector3(200, 0, 0)
	var from_center: Dictionary = Hd2dCityWayfinding.edge_marker(camera, far_world, safe)
	var from_hero: Dictionary = Hd2dCityWayfinding.edge_marker(camera, far_world, safe, hero)
	var a: Vector2 = from_center["point"]
	var b: Vector2 = from_hero["point"]
	assert_gt(b.y, a.y, "从偏下的主角起算，贴边点更靠下")
	view.leave()


## 点地不可达：开关开着时红叉挂在 Wayfinding 下、渐隐后删掉；缺图（夹具）时退回原来的红叉。
func test_blocked_mark_fades() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	view.wayfinding.mark_blocked(view.cell_screen_position(view.walk.position() + Vector2i(2, 1)))
	var marks: Array[Node] = view.stage.world.find_children("ClickRefused", "", true, false)
	assert_eq(marks.size(), 1, "放了一个红叉")
	await wait_seconds(Hd2dCityWayfinding.BLOCKED_SECONDS + 0.8)
	marks = view.stage.world.find_children("ClickRefused", "", true, false)
	var alive: int = 0
	for mark: Node in marks:
		if not mark.is_queued_for_deletion():
			alive += 1
	assert_eq(alive, 0, "渐隐后删掉")
	view.leave()


## 用户 2026-11-19：小三角贴边时看不出往右上还是右下。箭头宽不小于纸签高的六成，按方位角连续转，
## 从纸签朝目标那一侧伸出。
func test_arrow_is_big_and_leaves_plate_toward_target() -> void:
	var k: float = 1.0
	var shape: PackedVector2Array = Hd2dCityWayfindingOverlay.arrow_shape(k)
	var top: float = INF
	var bottom: float = -INF
	var tip: float = -INF
	for point: Vector2 in shape:
		top = minf(top, point.y)
		bottom = maxf(bottom, point.y)
		tip = maxf(tip, point.x)
	assert_gte(bottom - top, Hd2dCityWayfindingOverlay.MARKER_HEIGHT * 0.6, "箭头宽不小于纸签高的六成")
	assert_gt(tip, bottom - top, "带尾箭头比宽长")
	var plate: Rect2 = Rect2(100, 100, 300, 64)
	var gap: float = 4.0
	var right_up: Vector2 = Hd2dCityWayfindingOverlay.arrow_base(plate, deg_to_rad(-35.0), gap)
	assert_eq(right_up, Vector2(404, 132), "右上：从右端伸出")
	var left_down: Vector2 = Hd2dCityWayfindingOverlay.arrow_base(plate, deg_to_rad(140.0), gap)
	assert_eq(left_down, Vector2(96, 132), "左下：从左端伸出")
	var up: Vector2 = Hd2dCityWayfindingOverlay.arrow_base(plate, deg_to_rad(-90.0), gap)
	assert_eq(up, Vector2(250, 96), "正上：从上沿伸出")
	var down: Vector2 = Hd2dCityWayfindingOverlay.arrow_base(plate, deg_to_rad(85.0), gap)
	assert_eq(down, Vector2(250, 168), "近乎正下：从下沿伸出")
	# 右上与右下的箭尖必须分在根部上下两侧，一眼分得开。
	var tip_up: Vector2 = right_up + Vector2(tip, 0).rotated(deg_to_rad(-35.0))
	var tip_down: Vector2 = right_up + Vector2(tip, 0).rotated(deg_to_rad(35.0))
	assert_lt(tip_up.y, right_up.y - 20.0, "右上箭尖明显在根部上方")
	assert_gt(tip_down.y, right_up.y + 20.0, "右下箭尖明显在根部下方")


## 进港时视图先挂进树（_ready 里建指引），之后 configure 才给美术解析器（主导 2026-11-21 A2 重核：名签木牌、
## 指引标火漆纸签、落点圈全退回代码占位）。configure 后叠层与落点圈要换用新解析器取到切图。
func test_configure_after_ready_reaches_overlay_art() -> void:
	var parts: Array = _fixture()
	var session: GameSession = parts[0]
	var art: ArtResolver = ArtResolver.new()
	if not FacilityView.indexed(art, &"ui:hd2d.city.nameplate.normal"):
		pending("美术索引里没有 C1 木牌切图")
		return
	# 同 main.switch_stage：先挂进树，再 configure。
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	assert_null(view.wayfinding.overlay.art, "_ready 时还没有解析器")
	view.configure(session, art, 1000.0)
	assert_eq(view.wayfinding.overlay.art, art, "叠层换用 configure 给的解析器")
	assert_not_null(view.wayfinding.overlay._texture(&"city.nameplate.normal"), "木牌切图")
	assert_not_null(view.wayfinding.overlay._texture(&"wayfind.offscreen.plate"), "指引标纸签切图")
	var ring: StandardMaterial3D = view.wayfinding._ring.material_override
	assert_not_null(ring.albedo_texture, "落点圈用金环切图")


## RC-347：城市流程不在等走路输入（进设施触发剧情、设施界面）一小会儿后整层收起；回到街上（又在等输入）再出来。
func test_layer_hides_off_street() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	walk.camera = Vector2i(4, 3)
	walk.relative = DOOR + Vector2i(0, 2) - walk.camera
	view.wayfinding.update(Vector2(-1, -1), true, true)
	assert_true(view.wayfinding._layer.visible, "街上：指引层显示")
	view.wayfinding._street_msec = Time.get_ticks_msec() - Hd2dCityWayfinding.STREET_GAP_MS - 50
	view.wayfinding.update(view.cell_screen_position(DOOR), true, false)
	assert_false(view.wayfinding._layer.visible, "设施剧情中：整层收起")
	assert_eq(view.wayfinding.hovered, Hd2dCityWayfinding.NO_DOOR, "不留悬停描边")
	view.wayfinding.update(Vector2(-1, -1), true, true)
	assert_true(view.wayfinding._layer.visible, "回街：再出来")
	view.leave()


## RC-347（RCW-0204 补样本：伦敦四处首次剧情、奥托酒馆剧情→教学→门前单挑→回酒馆、若昂里斯本教会主教对白）：
## 设施、剧情、单挑都在城市行走流程交出走路命令之后才跑（CityService.walk → CityWalkFlow 返回出口），
## 那时 controls.waiting 已为假。按真实帧（视图 _process）核：等走路输入时整层在；交出命令后过了宽限就收起，
## 之后整段剧情、单挑期间一直不出来；流程再要走路输入才回来。
func test_layer_hidden_through_facility_story_frames() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	walk.relative = DOOR + Vector2i(0, 2) - walk.camera
	view.controls.waiting = true
	await wait_physics_frames(3)
	assert_true(view.wayfinding._layer.visible, "街上等走路输入：指引层在")
	view.controls.submit(&"move", 0)
	assert_false(view.controls.waiting, "交出走路命令后不在等输入")
	await wait_seconds(0.3)
	assert_false(view.wayfinding._layer.visible, "进设施、剧情对白中：整层收起")
	await wait_seconds(0.3)
	assert_false(view.wayfinding._layer.visible, "对白翻页、单挑入场时仍收着")
	assert_eq(view.wayfinding.hovered, Hd2dCityWayfinding.NO_DOOR, "不留悬停描边")
	view.controls.waiting = true
	await wait_physics_frames(3)
	assert_true(view.wayfinding._layer.visible, "回街再等走路输入：再出来")
	view.leave()


## RC-347（RCW-0204 补样本：长安学者／收藏家从结局槽 10 读档直接进设施）：读档后港口视图刚进场、
## 城市流程从没要过走路输入（进港剧情钩子、续存档设施），第一帧起指引层就不出来。
func test_layer_hidden_when_loaded_straight_into_facility() -> void:
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	assert_false(view.controls.waiting, "读档进场：流程还没要走路输入")
	await wait_physics_frames(2)
	assert_false(view.wayfinding._layer.visible, "第一句对白时就没有门牌、门框")
	await wait_seconds(0.3)
	assert_false(view.wayfinding._layer.visible, "对白稳定后仍收着")
	view.leave()


## RC-347（RC23 复测：若昂 1522/05/17 里斯本点府邸，剧情第一屏同时有公爵夫人对白与“府邸 ▶进入”门牌、金门框）：
## 进门（city.door）、剧情开始（story.event_started）当帧就收起整层，不等 STREET_GAP_MS；
## 即使 controls 那一帧仍报在等输入也收着，直到交互层再来要走路输入（set_input_waiting(true)）才放出来。
func test_layer_hides_same_frame_on_door_and_story() -> void:
	var parts: Array = _fixture()
	var walk: CityWalkState = parts[1]
	var view: Hd2dCityView = parts[2]
	walk.relative = DOOR + Vector2i(0, 2) - walk.camera
	var at_door: Vector2 = view.cell_screen_position(DOOR)
	for kind: StringName in [&"city.door", &"story.event_started"]:
		view.wayfinding.update(at_door, true, true)
		assert_true(view.wayfinding._layer.visible, "%s 前：街上指引层在" % kind)
		var event: GameEvent = GameEvent.new()
		event.type = kind
		event.data = {"building_id": 3}
		view.on_event(event)
		assert_false(view.wayfinding._layer.visible, "%s 当帧：整层收起" % kind)
		assert_eq(view.wayfinding.hovered, Hd2dCityWayfinding.NO_DOOR, "%s 当帧：不留悬停" % kind)
		view.wayfinding.update(at_door, true, true)
		assert_false(view.wayfinding._layer.visible, "%s 后流程仍报等输入：照样收着" % kind)
		view.set_input_waiting(true)
		view.wayfinding.update(at_door + Vector2(1, 0), true, true)
		assert_true(view.wayfinding._layer.visible, "%s 后流程再要走路输入：再出来" % kind)
		view.set_input_waiting(false)
	view.leave()


## 名签按定稿 1:1（主导 2026-11-21）：单行高 60（设计像素乘 k），双行更高；石拱门的名签挂在拱顶之上留空隙。
func test_tag_matches_final_size_and_sits_above_arch() -> void:
	var k: float = 1.0
	var single: Vector2 = Hd2dCityWayfindingOverlay.tag_size("交易所", false, k)
	assert_almost_eq(single.y, Hd2dCityWayfindingOverlay.TAG_MIN_HEIGHT * k, 0.5, "单行高 60")
	var double: Vector2 = Hd2dCityWayfindingOverlay.tag_size("交易所", true, k)
	assert_gt(double.y, single.y, "双行更高")
	var parts: Array = _fixture()
	var view: Hd2dCityView = parts[2]
	if view.geometry == null:
		view.leave()
		return
	view.geometry.houses.gate_frames[DOOR] = Vector2(3.0, 3.6)
	var anchor: Vector3 = Hd2dCityWayfinding.tag_anchor(view, DOOR)
	assert_almost_eq(anchor.y, 3.6 + Hd2dCityWayfinding.TAG_GAP_M, 0.001, "拱顶之上")
	view.leave()


## 主导 2026-11-21：双行目标版火漆与单行同径、整枚在金框内侧、竖直居中，文字不压火漆。
func test_tall_goal_seal_inside_frame_and_clear_of_text() -> void:
	for k: float in [1.0, 4.0 / 3.0, 2.0]:
		for name: String in ["府邸", "交易所", "造船厂"]:
			var size: Vector2 = Hd2dCityWayfindingOverlay.tag_size(name, true, k, "▶ 进入", true)
			var box: Rect2 = Rect2(Vector2(100, 200), size)
			var seal: Rect2 = Hd2dCityWayfindingOverlay.tall_seal_rect(box, k)
			var frame: Rect2 = box.grow(-Hd2dCityWayfindingOverlay.TAG_FRAME * k)
			var label: String = "%s k=%.2f" % [name, k]
			assert_almost_eq(
				seal.size.x, Hd2dCityWayfindingOverlay.TAG_SEAL_SIDE * k, 0.01, "同单行直径 " + label
			)
			assert_true(frame.encloses(seal), "火漆在金框内 " + label)
			assert_almost_eq(seal.get_center().y, box.get_center().y, 0.01, "竖直居中 " + label)
			var text: Rect2 = Hd2dCityWayfindingOverlay.tag_text_rect(
				name, true, k, box, "▶ 进入", true
			)
			assert_true(box.encloses(text), "文字在牌内 " + label)
			assert_lt(text.end.x, seal.position.x, "文字不与火漆相交 " + label)
