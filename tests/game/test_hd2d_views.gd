# gdlint: disable=max-public-methods
# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §11.4 V0 验收 1–4
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")
const FORBIDDEN: Array[String] = ["resolve_file", "resolve_indexed", '&"classic"', "views/classic/"]


func after_each() -> void:
	UiScale.configure(1.0, 100)


func session_fixture() -> GameSession:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	return session


func walk_fixture(session: GameSession) -> CityWalkState:
	var walk: CityWalkState = CityWalkState.new()
	walk.map = CityMapDef.new()
	# 合成 48×48 空图不复用里斯本 map_id=0，避免继承 city_frontages.json 的里斯本区域镜头。
	walk.map.map_id = 999
	walk.map.width = 48
	walk.map.height = 48
	walk.map.tiles.resize(48 * 48)
	walk.map.tiles.fill(0)
	walk.map.collision_meta = [0, 4, 8, 12]
	walk.map.doors = [{"x": 12, "y": 9, "building_id": 3}]
	walk.port_id = 0
	walk.camera = Vector2i(4, 3)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	return walk


func combat_host(views: ViewSet) -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = views
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	return host


func _last_code() -> StringName:
	var history: Array[Dictionary] = Diagnostics.history()
	return history[-1]["code"] if not history.is_empty() else &""


func event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func test_view_set_is_always_hd2d_and_diagnoses_missing_stage() -> void:
	var views: ViewSet = ViewSet.new(true)
	Diagnostics.clear()
	for stage: StringName in [&"port", &"sea", &"battle", &"duel", &"ending"]:
		assert_eq(views.kind_for(stage), ViewSet.HD2D, stage)
		assert_true(views.scene_path(stage).begins_with("res://game/scenes/hd2d/"), stage)
	assert_eq(Diagnostics.history(), [], "各阶段都有 hd2d 场景，不记诊断")
	# 缺场景的阶段（防将来新增阶段漏登记）：发布路径记错误，场景退回标题。
	assert_eq(views.scene_path(&"missing_stage"), "res://game/scenes/title.tscn")
	assert_eq(_last_code(), &"view.hd2d_scene_missing")
	var history: Array[Dictionary] = Diagnostics.history()
	var level: StringName = history[-1]["level"]
	assert_eq(level, &"error", "发布路径缺场景记错误")
	var scene: Node = (load(ViewSet.HD2D_SCENES[&"ending"]) as PackedScene).instantiate()
	var script: Script = scene.get_node("View").get_script()
	assert_eq(script.resource_path, "res://game/views/common/ending_view.gd")
	scene.free()


## C1 第二步：忠实 2D 视图已删。--view=hd2d 照旧接受；--view=classic 等旧值忽略、记一条诊断。
func test_retired_view_option_is_ignored_with_diagnostic() -> void:
	Diagnostics.clear()
	ViewSet.check_args(PackedStringArray(["--view=hd2d", "--other"]))
	assert_eq(Diagnostics.history(), [], "hd2d 与无关参数不记诊断")
	ViewSet.check_args(PackedStringArray(["--view=classic"]))
	assert_eq(_last_code(), &"view.option_retired")
	var views: ViewSet = ViewSet.new()
	for stage: StringName in [&"port", &"sea", &"battle", &"duel"]:
		var expected: String = ViewSet.HD2D_SCENES[stage]
		assert_eq(views.scene_path(stage), expected)
	assert_eq(views.scene_path(&"title"), "res://game/scenes/title.tscn")
	assert_eq(ViewSet.stage_for_phase(GameFlow.Phase.NEW_GAME), &"title")
	assert_eq(ViewSet.stage_for_phase(GameFlow.Phase.SEA), &"sea")


func test_release_probe_loads_only_hd2d_views_in_a_fresh_process() -> void:
	var run: Dictionary = GodotSubprocess.run_script("res://tests/game/hd2d_release_probe.gd")
	var text: String = run["output"]
	var code: int = run["code"]
	var timed_out: bool = run["timed_out"]
	assert_false(timed_out, text)
	assert_eq(code, 0, text)
	var marker: String = "NK2_HD2D_RELEASE_PROBE "
	var start: int = text.find(marker)
	assert_gt(start, -1, text)
	if start < 0:
		return
	var line: String = text.substr(start + marker.length()).get_slice("\n", 0)
	var report: Dictionary = JSON.parse_string(line)
	var expected: Dictionary = {
		"port": "res://game/views/hd2d/city/hd2d_city_view.gd",
		"sea": "res://game/views/hd2d/sea/hd2d_sea_view.gd",
		"battle": "res://game/views/hd2d/battle/hd2d_battle_view.gd",
		"duel": "res://game/views/hd2d/duel/hd2d_duel_view.gd",
		"ending": "res://game/views/common/ending_view.gd",
	}
	var views: Dictionary = report["views"]
	var errors: Array = report["errors"]
	assert_eq(views, expected)
	var released: bool = report["release"]
	assert_true(released, "经 from_environment() 检出 art_release")
	assert_eq(errors, [])
	assert_false(text.contains("SCRIPT ERROR"), text)


func test_main_switches_through_injected_view_set() -> void:
	var main: GameMain = GameMain.new()
	main.views = ViewSet.new()
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	main.session = session_fixture()
	walk_fixture(main.session)
	main.switch_stage(GameFlow.Phase.PORT)
	assert_true(main.stage is Node3D)
	assert_true(main.interaction.city_view is Hd2dCityView)
	main.switch_stage(GameFlow.Phase.SEA)
	assert_true(main.interaction.sea_view is Hd2dSeaView)
	assert_null(main.interaction.city_view)
	main.switch_stage(GameFlow.Phase.TITLE)
	assert_eq(get_viewport().scaling_3d_scale, 1.0, "离开 3D 舞台后还原视口缩放")
	# 组合根在后台线程搭城市几何；刚进港就切走，弃置的任务要等它结束、回收后再结束测试。
	var deadline: int = Time.get_ticks_msec() + 10000
	while Hd2dCityBuildJob.abandoned_count() > 0 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	assert_eq(Hd2dCityBuildJob.abandoned_count(), 0, "弃置的城市几何任务已回收")


func test_square_picker_round_trips_every_visible_cell() -> void:
	var holder: SubViewport = SubViewport.new()
	holder.size = Vector2i(1280, 720)
	add_child_autofree(holder)
	var stage: Hd2dStage = Hd2dStage.new()
	holder.add_child(stage)
	stage.focus_on(Vector3(30, 0, 30))
	var bounds: Rect2i = Rect2i(0, 0, 64, 64)
	var checked: int = 0
	for y: int in bounds.size.y:
		for x: int in bounds.size.x:
			var cell: Vector2i = Vector2i(x, y)
			var center: Vector3 = Hd2dPicker.square_center(cell)
			if not Hd2dPicker.on_screen(stage.camera(), center):
				continue
			var screen: Vector2 = Hd2dPicker.screen_of(stage.camera(), center)
			assert_eq(Hd2dPicker.pick_square(stage.camera(), screen, bounds), cell)
			checked += 1
	assert_gt(checked, 200, "视窗内应有足够多的格子参与往返")
	assert_eq(Hd2dPicker.pick_square(stage.camera(), Vector2(-5, 10), bounds), Vector2i(-1, -1))


func test_hex_picker_round_trips_every_visible_cell_with_odd_column_offset() -> void:
	var holder: SubViewport = SubViewport.new()
	holder.size = Vector2i(900, 640)
	add_child_autofree(holder)
	var stage: Hd2dStage = Hd2dStage.new()
	holder.add_child(stage)
	stage.rig.configure({"pitch_degrees": 58.0, "distance": 30.0})
	stage.focus_on(Vector3(20, 0, 20))
	var bounds: Rect2i = Rect2i(0, 0, BattleMap.WIDTH, BattleMap.HEIGHT)
	assert_eq(Hd2dPicker.hex_center(Vector2i(3, 4)), Vector3(3.5, 0, 5.0))
	assert_eq(Hd2dPicker.hex_center(Vector2i(2, 4)), Vector3(2.5, 0, 4.5))
	var checked: int = 0
	for y: int in bounds.size.y:
		for x: int in bounds.size.x:
			var cell: Vector2i = Vector2i(x, y)
			var center: Vector3 = Hd2dPicker.hex_center(cell)
			if not Hd2dPicker.on_screen(stage.camera(), center):
				continue
			var screen: Vector2 = Hd2dPicker.screen_of(stage.camera(), center)
			assert_eq(Hd2dPicker.pick_hex(stage.camera(), screen, bounds), cell)
			checked += 1
	assert_gt(checked, 150)


func test_orthogonal_projection_and_pixel_snap() -> void:
	var rig: Hd2dCameraRig = Hd2dCameraRig.new()
	add_child_autofree(rig)
	rig.configure({"projection": "orthogonal", "ortho_size": 20.0, "pixels_per_meter": 64.0})
	assert_eq(rig.camera.projection, Camera3D.PROJECTION_ORTHOGONAL)
	assert_eq(rig.camera.size, 20.0)
	assert_eq(Hd2dCameraRig.snap(Vector3(1.004, 0, 2.502), 64.0), Vector3(1.0, 0, 2.5))
	rig.focus_on(Vector3(10.003, 0, 4))
	var target: Vector3 = rig.camera.position + rig.view_direction() * rig.distance
	assert_almost_eq(target.x, 10.0, 0.0001)


func test_city_view_builds_placeholders_walks_and_picks_through_3d() -> void:
	var session: GameSession = session_fixture()
	var walk: CityWalkState = walk_fixture(session)
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1000.0)
	view.enter(0, walk)
	assert_eq(view.hero.position, view.feet_point(walk.position()))
	var lead: Vector3 = Vector3(0, 0, Hd2dCityView.CAMERA_LEAD_M)
	assert_eq(view.stage.rig.focus, view.hero.position - lead, "镜头对准主角以北")
	var old: Vector2i = walk.position()
	assert_true(CityWalkRules.step(walk, 1))
	view.refresh()
	await view.play_step(old, walk.position(), walk.direction)
	assert_eq(view.hero.position, view.feet_point(walk.position()))
	var bounds: Rect2i = Rect2i(0, 0, walk.map.width, walk.map.height)
	var checked: int = 0
	for y: int in bounds.size.y:
		for x: int in bounds.size.x:
			var cell: Vector2i = Vector2i(x, y)
			var center: Vector3 = Hd2dPicker.square_center(cell, view.cell_size)
			if Hd2dPicker.on_screen(view.stage.camera(), center):
				assert_eq(view.pick_cell(view.cell_screen_position(cell)), cell)
				checked += 1
	assert_gt(checked, 60)
	var probe: Array[CityCommand] = []
	var wait: Callable = func() -> void: probe.append(await view.request_input())
	wait.call()
	await get_tree().process_frame
	view._target(view.cell_screen_position(walk.position() + Vector2i(1, 0)))
	assert_eq(probe.size(), 1)
	assert_eq(probe[0].action, &"move")
	assert_eq(probe[0].value, 1)
	view.leave()


func test_city_light_follows_core_palette_selection() -> void:
	var session: GameSession = session_fixture()
	walk_fixture(session)
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, null, 0.0)
	view.refresh()
	var city: CityService = session.ctx.services.city
	var selection: Vector2i = city.get_palette_selection(session.ctx.services.calendar.get_clock())
	assert_eq(view.stage.light.key, Hd2dLightPreset.key_for(selection))


func test_sea_view_draws_only_visible_fleets_and_picks_map_option() -> void:
	var session: GameSession = session_fixture()
	var world: WorldService = session.ctx.services.world
	var player: Fleet = session.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	# 格内分数 30 时船落在整格船位（RC-098：海上按“整格 + 分数”连续摆放）
	player.fraction_x = 30
	player.fraction_y = 30
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1000.0)
	view.enter(session.ctx.state)
	assert_eq(view.visible_fleet_count(), world.list_visible_fleets().size())
	assert_eq(view.player.position, view.ship_point(Vector2i(14, 12)))
	player.world_x = 15
	view.refresh()
	await view.play_step(Vector2i(14, 12), Vector2i(15, 12), 2)
	assert_eq(view.player.position, view.ship_point(Vector2i(15, 12)))
	var spec: MapPickSpec = MapPickSpec.new()
	spec.options = [MenuOption.make(19, TextRef.ui("map.cell", [5, 4]))]
	var choices: Array[Choice] = []
	var wait: Callable = func() -> void: choices.append(await view.pick_on_map(spec))
	wait.call()
	var screen: Vector2 = view.cell_screen_position(Vector2i(5, 4))
	assert_eq(view.pick_cell(screen), Vector2i(5, 4))
	var release: InputEventScreenTouch = InputEventScreenTouch.new()
	release.position = screen
	release.pressed = false
	view._unhandled_input(release)
	assert_eq(choices.size(), 1)
	assert_eq(choices[0].value, 19)
	view.leave()


func test_hd2d_battle_overlay_accepts_commands_and_picks_hex_cells() -> void:
	var host: CombatViewHost = combat_host(ViewSet.new(true))
	host.on_event(event(&"combat.started"))
	assert_true(host.battle is Hd2dBattleView)
	assert_eq(host.battle.scene_file_path, "res://game/scenes/hd2d/battle.tscn")
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var combat: CombatService = host.session.ctx.services.combat
	assert_eq(view.units.size(), combat.list_visible_units().size())
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.move"
	spec.unit_uid = view.units[0].id()
	var commands: Array[BattleCommand] = []
	var wait: Callable = func() -> void: commands.append(await host.interaction.battle_input(spec))
	wait.call()
	await get_tree().process_frame
	assert_true(view.is_menu_waiting())
	assert_true(view.submit_command(&"undo", 0))
	await get_tree().process_frame
	assert_eq(commands.size(), 1)
	assert_eq(commands[0].action, &"undo")
	await get_tree().process_frame
	# 鼠标点两格外的海面：寻路发出第一步（Hd2dBattleClickMove，主导 2026-10-27）。
	var here: Vector2i = combat.get_battle_unit(spec.unit_uid).position
	var far: Vector2i = Vector2i(-1, -1)
	var route: PackedByteArray = PackedByteArray()
	for first: int in 6:
		var middle: Vector2i = CombatGeometry.neighbor(here, first)
		var next: Vector2i = CombatGeometry.neighbor(middle, first)
		if far.x < 0 and view._battle.map.available(middle) and view._battle.map.available(next):
			far = next
			route = PackedByteArray([first, first])
	view._clicks.on_preview({"reach": {far: route}})
	wait.call()
	await get_tree().process_frame
	var press: InputEventMouseButton = InputEventMouseButton.new()
	press.position = view.cell_screen_position(far)
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	view._unhandled_input(press)
	await get_tree().process_frame
	assert_eq(commands.size(), 2, "点远处格发出一步")
	assert_eq(commands[1].action, &"step")
	await get_tree().process_frame
	var viewport: Rect2i = combat.get_battle_state().viewport
	var checked: int = 0
	for y: int in viewport.size.y:
		for x: int in viewport.size.x:
			var cell: Vector2i = viewport.position + Vector2i(x, y)
			var screen: Vector2 = view.cell_screen_position(cell)
			if view.board.get_global_rect().has_point(screen):
				assert_eq(view.pick_cell(screen), cell)
				checked += 1
	assert_gt(checked, 0)
	var target: int = view.units[0].id()
	host.on_event(event(&"combat.shot", {"attacker": target, "target": target, "damage": 3}))
	await view.drain_events()
	host.clear()
	await get_tree().process_frame


func test_hd2d_duel_overlay_plays_rounds_and_accepts_choice() -> void:
	var host: CombatViewHost = combat_host(ViewSet.new(true))
	host.speed = 0.0
	host.on_event(
		event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	assert_true(host.duel is Hd2dDuelView)
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	host.on_event(
		event(
			&"combat.duel_round",
			{"exchange": 0, "balance": 120, "actor": 0, "actions": [1, 2], "damage": 4}
		)
	)
	await view.drain_events()
	assert_eq(view.exchange, 1)
	assert_eq(view.balance.value, 120.0)
	assert_almost_eq(view.fighters[0].position.x, Hd2dDuelView.STANDS[0], 0.0001, "演出后回到站位")
	var spec: DuelInputSpec = DuelInputSpec.new()
	spec.options = [MenuOption.make(2, TextRef.ui("common.yes"))]
	var commands: Array[DuelCommand] = []
	var wait: Callable = func() -> void: commands.append(await view.request_input(spec))
	wait.call()
	await get_tree().process_frame
	assert_true(view.submit_choice(2))
	await get_tree().process_frame
	assert_eq(commands[0].value, 2)
	host.clear()
	await get_tree().process_frame


func test_animator_selects_frames_by_distance_and_settles_on_rest_frame() -> void:
	assert_eq(Hd2dSpriteAnimator.frame_for(0.0, 32.0, 8), 0)
	assert_eq(Hd2dSpriteAnimator.frame_for(3.6, 32.0, 8), 1, "按引擎绘制的整数像素取 floor(d+0.5)")
	assert_eq(Hd2dSpriteAnimator.frame_for(33.0, 32.0, 8), 0)
	var animator: Hd2dSpriteAnimator = Hd2dSpriteAnimator.new()
	animator.configure(8, 32.0, [0, 4])
	animator.start(Hd2dSpriteAnimator.WALK, &"right")
	assert_eq(animator.advance(12.0), 3)
	assert_eq(animator.settle(), 4)
	assert_eq(animator.advance(4.0), 4, "相位在格与格之间连续累计")
	assert_eq(Hd2dSpriteAnimator.direction_name(3), &"left")


func test_billboard_anchors_at_bottom_centre_with_modern_density() -> void:
	var sprite: Hd2dBillboard = Hd2dBillboard.new()
	add_child_autofree(sprite)
	sprite.show_texture(Hd2dPlaceholder.figure(Color.WHITE))
	assert_eq(sprite.pixel_size, 1.0 / 64.0)
	await get_tree().process_frame
	var box: AABB = sprite.get_aabb()
	assert_almost_eq(box.position.y, 0.0, 0.0001, "脚底在节点原点")
	assert_almost_eq(box.position.x + box.size.x * 0.5, 0.0, 0.0001, "水平居中")
	assert_almost_eq(box.size.y, 2.0, 0.0001, "128 像素画布 = 2 米")


func test_scene_descriptions_are_indexed_and_reject_tampering() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	for scene: StringName in [&"city", &"sea", &"battle", &"duel"]:
		assert_false(reader.scene(scene).is_empty(), scene)
	assert_false(reader.read(Hd2dLightPreset.FILE).is_empty())
	var root: String = "user://hd2d_desc_tamper"
	DirAccess.make_dir_recursive_absolute(root + "/scenes")
	var file: FileAccess = FileAccess.open(root + "/scenes/city.json", FileAccess.WRITE)
	file.store_string('{"schema": 1}')
	file.close()
	file = FileAccess.open(root + "/index.json", FileAccess.WRITE)
	file.store_string('{"files": {"scenes/city.json": "%s"}}' % "0".repeat(64))
	file.close()
	Diagnostics.clear()
	assert_eq(Hd2dSceneDesc.new(root).scene(&"city"), {})
	assert_eq(_last_code(), &"view.hd2d_desc_sha_mismatch")
	assert_push_error("index.json 不符", "RC-282：校验不符打 ERROR，不静默")
	assert_eq(Hd2dSceneDesc.new(root).scene(&"sea"), {})
	assert_eq(_last_code(), &"view.hd2d_desc_unlisted")


func test_committed_descriptions_pass_field_schema() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	for scene: StringName in [&"city", &"sea", &"battle", &"duel"]:
		var desc: Dictionary = reader.read("scenes/%s.json" % scene)
		assert_eq(Hd2dDescSchema.check_scene(scene, desc), [] as Array[String], scene)
	assert_false(reader.lights().is_empty())


func test_schema_rejects_missing_wrong_type_and_out_of_range_fields() -> void:
	var desc: Dictionary = Hd2dSceneDesc.new().read("scenes/city.json").duplicate(true)
	desc.erase("cell_meters")
	desc["camera"]["pitch_degrees"] = 60.0
	desc["post"]["enabled"] = "yes"
	desc["camera"]["projection"] = "fisheye"
	var problems: Array[String] = Hd2dDescSchema.check_scene(&"city", desc)
	assert_has(problems, "cell_meters: missing")
	assert_has(problems, "camera.pitch_degrees: out of range 40.0..48.0")
	assert_has(problems, "post.enabled: not a bool")
	assert_eq(problems.size(), 4, str(problems))
	var root: String = "user://hd2d_desc_schema"
	DirAccess.make_dir_recursive_absolute(root + "/scenes")
	var text: String = JSON.stringify(desc)
	var file: FileAccess = FileAccess.open(root + "/scenes/city.json", FileAccess.WRITE)
	file.store_string(text)
	file.close()
	file = FileAccess.open(root + "/index.json", FileAccess.WRITE)
	var sha: String = PackFiles.sha256(root + "/scenes/city.json")
	file.store_string(JSON.stringify({"files": {"scenes/city.json": sha}}))
	file.close()
	Diagnostics.clear()
	assert_eq(Hd2dSceneDesc.new(root).scene(&"city"), {}, "校验不过整份拒绝")
	assert_eq(_last_code(), &"view.hd2d_desc_field")


func test_light_presets_cover_every_core_palette_table_and_storm() -> void:
	var presets: Dictionary = Hd2dSceneDesc.new().read(Hd2dLightPreset.FILE)
	var table: Dictionary = presets["presets"]
	for key: StringName in Hd2dLightPreset.TABLE_KEYS.values():
		assert_true(table.has(String(key)), key)
	assert_true(table.has("storm"))
	var night: Hd2dLightPreset = Hd2dLightPreset.from_desc(presets, &"night")
	var day: Hd2dLightPreset = Hd2dLightPreset.from_desc(presets, &"day")
	assert_lt(night.sun_energy, day.sun_energy)
	assert_eq(Hd2dLightPreset.key_for(Vector2i(ScenePaletteRules.FOG, 0)), &"fog")
	assert_eq(Hd2dLightPreset.key_for(Vector2i(ScenePaletteRules.NIGHT, 0), true), &"storm")


func test_quality_tier_prefers_setting_then_device() -> void:
	assert_eq(Hd2dStage.tier_from("low", Hd2dStage.TIER_HIGH), Hd2dStage.TIER_LOW)
	assert_eq(Hd2dStage.tier_from(null, Hd2dStage.TIER_MEDIUM), Hd2dStage.TIER_MEDIUM)
	assert_eq(Hd2dStage.tier_from("bogus", 9), Hd2dStage.TIER_HIGH)
	var stage: Hd2dStage = Hd2dStage.new()
	add_child_autofree(stage)
	stage.set_tier(Hd2dStage.TIER_LOW)
	assert_false(stage.sun.shadow_enabled)
	assert_false(stage.tilt.visible)
	assert_almost_eq(get_viewport().scaling_3d_scale, 0.6, 0.0001)
	stage.set_tier(Hd2dStage.TIER_HIGH)
	assert_true(stage.sun.shadow_enabled)
	assert_eq(get_viewport().scaling_3d_scale, 1.0)


## #556：城市人物贴图 32 像素/米，镜头 27 米、竖向视野 24°，每个贴图像素至少占 1 个 3D 渲染像素：
## 渲染高度下限 2×27×tan(12°)×32 ≈ 367.3 像素，低档 0.6 缩放在矮窗口下抬高，不超过 1。
func test_low_tier_render_floor_keeps_sprite_texels() -> void:
	var needed: float = 2.0 * 27.0 * tan(deg_to_rad(12.0)) * 32.0
	assert_almost_eq(Hd2dStage.floor_scale(0.6, 720.0, 27.0, 24.0, 32.0), 0.6, 0.0001, "720p 低档已够")
	assert_almost_eq(Hd2dStage.floor_scale(0.6, 540.0, 27.0, 24.0, 32.0), needed / 540.0, 0.0001)
	assert_almost_eq(Hd2dStage.floor_scale(0.6, 300.0, 27.0, 24.0, 32.0), 1.0, 0.0001, "不超过 1")
	assert_almost_eq(Hd2dStage.floor_scale(0.6, 540.0, 27.0, 24.0, 0.0), 0.6, 0.0001, "未给密度不变")
	var stage: Hd2dStage = Hd2dStage.new()
	add_child_autofree(stage)
	stage.configure(Hd2dSceneDesc.new().scene(&"city"))
	stage.set_tier(Hd2dStage.TIER_LOW)
	var height: float = get_viewport().get_visible_rect().size.y
	var scale: float = get_viewport().scaling_3d_scale
	assert_almost_eq(scale, Hd2dStage.floor_scale(0.6, height, 27.0, 24.0, 32.0), 0.0001)
	assert_true(scale >= 1.0 or height * scale >= needed - 0.01, "城市低档渲染高度不低于下限")


func test_hd2d_sources_never_request_original_images_or_classic_views() -> void:
	var pending: Array[String] = ["res://game/views/hd2d", "res://game/scenes/hd2d"]
	var scanned: int = 0
	while not pending.is_empty():
		var folder: String = pending.pop_back()
		for child: String in DirAccess.get_directories_at(folder):
			pending.append(folder.path_join(child))
		for file: String in DirAccess.get_files_at(folder):
			if file.get_extension() not in ["gd", "tscn", "gdshader"]:
				continue
			var path: String = folder.path_join(file)
			var source: String = PackFiles.read_text(path)
			scanned += 1
			for pattern: String in FORBIDDEN:
				assert_false(source.contains(pattern), "%s 含 %s" % [path, pattern])
			var classic: RegEx = RegEx.create_from_string("\\bClassic[A-Z]\\w*")
			assert_null(classic.search(source), path)
	assert_gt(scanned, 10)


## 取景限位（hd2d.md §6）：城市镜头 27 米、44°、视野 24°，地图 96×96 米，三种宽高比各测一次：
## 主角离边 10–12 米（安全框不起作用时）画面四角射向地面的点都落在地图内；正中时镜头对准主角。
func test_camera_rig_keeps_view_inside_bounds() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1024, 768), Vector2i(2520, 1080)]:
		var holder: SubViewport = SubViewport.new()
		holder.size = size
		add_child_autofree(holder)
		var stage: Hd2dStage = Hd2dStage.new()
		holder.add_child(stage)
		stage.rig.configure({"pitch_degrees": 44.0, "fov_degrees": 24.0, "distance": 27.0})
		stage.rig.bounds = Rect2(0, 0, 96, 96)
		for point: Vector3 in [
			Vector3(12, 0, 10), Vector3(84, 0, 10), Vector3(12, 0, 88), Vector3(84, 0, 88)
		]:
			stage.focus_on(point)
			for corner: Vector2 in [
				Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), Vector2(size)
			]:
				var hit: Vector3 = _ground_hit(stage.camera(), corner)
				assert_between(hit.x, -0.05, 96.05, "%s %s 角 x" % [size, point])
				assert_between(hit.z, -0.05, 96.05, "%s %s 角 z" % [size, point])
		stage.focus_on(Vector3(48, 0, 48))
		var middle: Vector3 = _ground_hit(stage.camera(), Vector2(size) * 0.5)
		assert_almost_eq(middle.x, 48.0, 0.05, "地图中部不限位，主角居中")
		assert_almost_eq(middle.z, 48.0, 0.05)
		assert_eq(stage.rig.focus, Vector3(48, 0, 48), "focus 仍记主角位置")


## 主角可见优先（hd2d.md §6）：按正式城市镜头与港内 HUD 的占用（顶栏 16–88、右侧命令列 1384 起，按 1080p
## 写、随高度缩放），四种窗口下：
## - 主角在地图中部时屏幕位置正是画面中心（1 像素内），限位只在贴边时起作用；
## - 安全框每边至少留界面占用加可用区的 5%；
## - 主角走遍地图四边（可走格最远到第 0、94 列与行）与四个角，脚与头（拉伸后约 2.8 米）都在安全框里。
func test_camera_rig_keeps_hero_on_screen_along_map_edges() -> void:
	var camera_desc: Dictionary = Hd2dSceneDesc.new().scene(&"city")["camera"]
	var sizes: Array[Vector2i] = [
		Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(2520, 1080)
	]
	for size: Vector2i in sizes:
		var holder: SubViewport = SubViewport.new()
		holder.size = size
		add_child_autofree(holder)
		var stage: Hd2dStage = Hd2dStage.new()
		holder.add_child(stage)
		stage.rig.configure(camera_desc)
		stage.rig.bounds = Rect2(0, 0, 96, 96)
		var k: float = size.y / 1080.0
		var hud: Array[Rect2] = [
			Rect2(16 * k, 16 * k, size.x - 32 * k, 72 * k),
			Rect2(size.x - 536 * k, 240 * k, 400 * k, 520 * k)
		]
		var insets: Vector4 = Hd2dCameraRig.insets_from(hud, Vector2(size))
		stage.rig.insets = insets
		var centre: Vector3 = Vector3(48, 0, 48.5)
		stage.focus_on(centre)
		var middle: Vector2 = stage.camera().unproject_position(centre)
		assert_almost_eq(middle.x, size.x * 0.5, 1.0, "%s 地图中部主角居中（横）" % size)
		assert_almost_eq(middle.y, size.y * 0.5, 1.0, "%s 地图中部主角居中（纵）" % size)
		var area: Rect2 = stage.rig.safe_area()
		var safe: Rect2 = Rect2(
			Vector2((area.position.x + 1.0) * 0.5 * size.x, (1.0 - area.end.y) * 0.5 * size.y),
			Vector2(area.size.x * 0.5 * size.x, area.size.y * 0.5 * size.y)
		)
		var usable: Vector2 = Vector2(size) - Vector2(insets.x + insets.z, insets.y + insets.w)
		var least: Vector2 = usable * Hd2dCameraRig.SAFE_FRACTION_MIN
		assert_gte(safe.position.x, insets.x + least.x - 0.5, "%s 左边距" % size)
		assert_gte(size.x - safe.end.x, insets.z + least.x - 0.5, "%s 右边距" % size)
		assert_gte(safe.position.y, insets.y + least.y - 0.5, "%s 上边距" % size)
		assert_gte(size.y - safe.end.y, insets.w + least.y - 0.5, "%s 下边距" % size)
		var cells: Array[Vector2i] = []
		for index: int in 95:
			cells.append_array(
				[Vector2i(index, 0), Vector2i(index, 94), Vector2i(0, index), Vector2i(94, index)]
			)
		var failures: int = 0
		for cell: Vector2i in cells:
			var feet: Vector3 = Vector3(cell.x + 1.0, 0.0, cell.y + 1.5)
			stage.focus_on(feet)
			var at: Vector2 = stage.camera().unproject_position(feet)
			var head: Vector2 = stage.camera().unproject_position(feet + Vector3(0, 2.8, 0))
			var inside: bool = (
				at.x >= safe.position.x - 2.0
				and at.x <= safe.end.x + 2.0
				and at.y <= safe.end.y + 2.0
				and head.y >= safe.position.y - 2.0
			)
			if not inside:
				failures += 1
				if failures <= 3:
					fail_test("%s 格 %s：脚 %s、头 %s 不在安全框 %s 内" % [size, cell, at, head, safe])
		assert_eq(failures, 0, "%s 四边四角主角都在安全框里" % size)


func test_camera_rig_insets_from_hud_rects() -> void:
	var size: Vector2 = Vector2(1920, 1080)
	var rects: Array[Rect2] = [
		Rect2(16, 16, 1888, 72), Rect2(1384, 240, 400, 520), Rect2(12, 852, 484, 192)
	]
	var insets: Vector4 = Hd2dCameraRig.insets_from(rects, size)
	assert_eq(insets, Vector4(496, 88, 536, 0), "顶栏算上边，右列算右边，左下的舰队栏算左边")
	var none: Array[Rect2] = []
	assert_eq(Hd2dCameraRig.insets_from(none, size), Vector4.ZERO)


# A2 城市（线 4 11-12 实拍）：底边居中的操作提示条（宽 700，不过半屏）跨过画面中线，算底栏；
# 原来按中心落在左半边算左列，安全框左缘被推到 1310，主角平时就在 x≈1349，开菜单让位后只到 838。
func test_camera_rig_insets_treat_centred_bars_as_top_or_bottom() -> void:
	var size: Vector2 = Vector2(1920, 1080)
	var hints: Rect2 = Rect2(610, 990, 700, 60)
	var insets: Vector4 = Hd2dCameraRig.insets_from([hints] as Array[Rect2], size)
	assert_eq(insets, Vector4(0, 0, 0, 90), "跨中线的窄条算底栏，不算左列")
	var banner: Rect2 = Rect2(700, 16, 520, 64)
	assert_eq(Hd2dCameraRig.insets_from([banner] as Array[Rect2], size), Vector4(0, 80, 0, 0))


func test_camera_rig_centres_bounds_smaller_than_view() -> void:
	var holder: SubViewport = SubViewport.new()
	holder.size = Vector2i(1920, 1080)
	add_child_autofree(holder)
	var stage: Hd2dStage = Hd2dStage.new()
	holder.add_child(stage)
	stage.rig.configure({"pitch_degrees": 44.0, "fov_degrees": 24.0, "distance": 27.0})
	stage.rig.bounds = Rect2(0, 0, 10, 96)
	stage.focus_on(Vector3(2, 0, 48))
	var middle: Vector3 = _ground_hit(stage.camera(), Vector2(960, 540))
	assert_almost_eq(middle.x, 5.0, 0.05, "比画面窄的方向取中线")
	stage.rig.bounds = Rect2()
	stage.focus_on(Vector3(2, 0, 48))
	middle = _ground_hit(stage.camera(), Vector2(960, 540))
	assert_almost_eq(middle.x, 2.0, 0.05, "不给 bounds 时不限位")


## 城市地面向地图外各延伸 APRON_M 米（取景限位的兜底，hd2d.md §6），中心仍对准地图中心。
func test_city_ground_extends_past_map_edges() -> void:
	var colors: Image = Image.create(4, 3, false, Image.FORMAT_RGB8)
	var layers: Image = Image.create(4, 3, false, Image.FORMAT_R8)
	var empty: Array[Texture2D] = []
	var ground: MeshInstance3D = Hd2dCityGround.build(colors, layers, empty, Vector2(4, 3), 2.0)
	autofree(ground)
	var plane: PlaneMesh = ground.mesh
	assert_eq(plane.size, Vector2(4, 3) + Vector2.ONE * Hd2dCityGround.APRON_M * 2.0)
	assert_eq(ground.position, Vector3(2.0, 0.0, 1.5))
	var material: ShaderMaterial = ground.material_override
	var apron: float = material.get_shader_parameter(&"apron_meters")
	var meters: Vector2 = material.get_shader_parameter(&"map_meters")
	assert_eq(apron, Hd2dCityGround.APRON_M)
	assert_eq(meters, Vector2(4, 3))


func _ground_hit(camera: Camera3D, screen: Vector2) -> Vector3:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var normal: Vector3 = camera.project_ray_normal(screen)
	return origin + normal * (-origin.y / normal.y)


func test_tilt_shift_scales_with_camera_distance() -> void:
	var holder: SubViewport = SubViewport.new()
	holder.size = Vector2i(1280, 720)
	add_child_autofree(holder)
	var stage: Hd2dStage = Hd2dStage.new()
	holder.add_child(stage)
	var material: ShaderMaterial = stage.tilt.material as ShaderMaterial
	var post: Dictionary = {"tilt_strength": 2.0, "focus_band": 0.16}
	stage.configure({"camera": {"distance": 27.0}, "post": post})
	var strength: float = material.get_shader_parameter("strength")
	assert_almost_eq(strength, 2.0, 0.001, "没给基准距离不缩放")
	post["tilt_reference_distance"] = 18.5
	stage.configure({"camera": {"distance": 27.0}, "post": post})
	# 城市镜头 D 档：强度 × 18.5/27，焦带 × 27/18.5（hd2d.md §5）。
	strength = material.get_shader_parameter("strength")
	var band: float = material.get_shader_parameter("focus_band")
	assert_almost_eq(strength, 2.0 * 18.5 / 27.0, 0.001)
	assert_almost_eq(band, 0.16 * 27.0 / 18.5, 0.001)
	stage.configure({"camera": {"distance": 60.0}, "post": post})
	band = material.get_shader_parameter("focus_band")
	assert_almost_eq(band, Hd2dStage.TILT_BAND_MAX, 0.001, "焦带有上限")
