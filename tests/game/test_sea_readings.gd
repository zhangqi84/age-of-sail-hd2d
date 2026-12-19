# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 贴底条穿透、船模换旗与水面参数。遮罩另由实机像素用例逐档对照。
extends HdReleaseTest


func test_southwest_grid_and_disabled_chart() -> void:
	var travel := TravelInput.new()
	travel.sea = true
	add_child_autofree(travel)
	travel.waiting = true
	var targets: Array[Vector2] = []
	travel.target_selected.connect(func(point: Vector2) -> void: targets.append(point))
	var hud := GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	hud.set_phase(GameFlow.Phase.SEA)
	var bar: HdFleetBar = hud.fleet_bar
	bar.chart_button.disabled = true
	for window: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await use_size(window)
		hud._layout()
		await wait_process_frames(2)
		assert_eq(bar.size, Vector2(352, 58) if window.y == 1080 else Vector2(264, 46))
		assert_eq(bar.get_global_rect().end.y, float(window.y))
		var chart: Rect2 = bar.chart_button.get_global_rect()
		var toggle: Rect2 = bar.toggle_button.get_global_rect()
		var k: float = UiScale.factor / 1.5
		for y: int in range(window.y - roundi(176 * k), window.y, 8):
			for x: int in range(0, roundi(480 * k), 8):
				var point := Vector2(x, y)
				var button: bool = chart.has_point(point) or toggle.has_point(point)
				targets.clear()
				await RealInput.click(get_tree(), get_viewport(), point)
				if targets.size() != (0 if button else 1):
					fail_test("西南海面 %s @%s 目标数 %d" % [point, window, targets.size()])
					return
				bar.close_details()
		for button: Rect2 in [chart, toggle]:
			for x: float in [
				button.position.x - 1, button.position.x, button.end.x - 1, button.end.x
			]:
				var point := Vector2(x, button.get_center().y)
				targets.clear()
				await RealInput.click(get_tree(), get_viewport(), point)
				assert_eq(targets.size(), 0 if button.has_point(point) else 1, str(point))
				bar.close_details()
		assert_true(bar.collapsed)


func test_touch_steers_on_release_once_even_with_emulated_mouse() -> void:
	var travel := TravelInput.new()
	travel.sea = true
	add_child_autofree(travel)
	travel.waiting = true
	var targets: Array[Vector2] = []
	travel.target_selected.connect(func(point: Vector2) -> void: targets.append(point))
	var point := Vector2(111, 411)
	await RealInput.move(get_tree(), get_viewport(), point)
	for down: bool in [true, false]:
		var finger := InputEventScreenTouch.new()
		finger.position = point
		finger.pressed = down
		get_viewport().push_input(finger)
		var simulated := InputEventMouseButton.new()
		simulated.device = InputEvent.DEVICE_ID_EMULATION
		simulated.button_index = MOUSE_BUTTON_LEFT
		simulated.position = point
		simulated.pressed = down
		get_viewport().push_input(simulated)
		assert_eq(targets.size(), 0 if down else 1)


func test_short_arc_through_north_and_continuous_phase() -> void:
	var water := Hd2dSeaSurface.new()
	add_child_autofree(water)
	var wind := WindPennant.Wind.new()
	for direction: int in [7, 1]:
		wind.set_weather(direction, 6)
		water.set_current(direction, 6)
		var phase: float = water.current_phase
		water.advance(.1)
		wind.advance(.1)
		assert_gt(water.current_phase, phase)
	assert_almost_eq(water.current_dir, Vector2.UP, Vector2.ONE * .001)
	assert_almost_eq(Vector2.UP.rotated(wind.angle), Vector2.UP, Vector2.ONE * .001)
	var old: float = water.current_phase
	water.set_current(1, 2)
	water.advance(.016)
	assert_between(water.current_phase - old, 0., .016 * 1. / .6)
	water.set_current(0, 0)
	old = water.current_phase
	water.advance(.5)
	assert_eq(water.current_phase, old)


func test_detail_esc_touch_and_safe_area() -> void:
	var previous: Callable = UiScale.touch_probe
	UiScale.touch_probe = func() -> bool: return true
	var hud := GameHud.new()
	add_child_autofree(hud)
	hud.set_skin(Theme.new(), ArtResolver.new())
	hud.set_phase(GameFlow.Phase.SEA)
	var bar: HdFleetBar = hud.fleet_bar
	bar.set_tags([["暴风雨", true], ["停船", false]])
	bar.place_in(Rect2(42, 18, 1200, 680), 2. / 3.)
	assert_eq(bar.position, Vector2(42, 652))
	for button: Button in [bar.chart_button, bar.toggle_button]:
		assert_gte(button.size.x, 40.)
		assert_gte(button.size.y, 44.)
		assert_true(bar.get_global_rect().encloses(button.get_global_rect()))
	await RealInput.press(self, bar.toggle_button)
	assert_false(bar.collapsed)
	for child: Control in bar.find_children("*", "Control", true, false):
		assert_eq(
			child.mouse_filter,
			Control.MOUSE_FILTER_STOP if child is Button else Control.MOUSE_FILTER_IGNORE,
			str(child.name)
		)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	Input.parse_input_event(esc)
	await wait_process_frames(2)
	assert_true(bar.collapsed)
	UiScale.touch_probe = previous


func test_all_rigs_cached_and_released() -> void:
	var resolver := ArtResolver.new()
	var wind := WindPennant.Wind.new()
	wind.set_weather(7, 5)
	var index: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://content/art/hd2d/sea/manifest.json")
	)
	var assets: Dictionary = index["assets"]
	var count: int = 0
	var ship := Hd2dSeaShip.new()
	add_child_autofree(ship)
	var before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for entry: Dictionary in assets.values():
		var id: String = entry["id"]
		if not id.begins_with("original:ship_type:") or not id.ends_with(":model"):
			continue
		count += 1
		ship.show_type(resolver, {}, id.get_slice(":", 2).to_int(), Color.RED)
		assert_null(ship.pennant)
		ship.set_wind(wind)
		assert_not_null(ship.pennant, id)
		if ship.pennant == null:
			continue
		var source: MeshInstance3D = ship.pennant.get_parent()
		var rig: WindPennant.Rig = WindPennant.inspect(source.mesh)
		assert_same(rig, WindPennant.inspect(source.mesh))
		assert_gt(rig.root.y, .35, id)
		assert_lt(absf(rig.root.z), .02, id)
		assert_eq(ship.pennant.get_child_count(), 1 if rig.pieces > 1 else 0)
		assert_ne(
			source.get_active_material(rig.surface), source.mesh.surface_get_material(rig.surface)
		)
		ship.opacity = .4
		assert_almost_eq(ship.pennant.transparency, .6, .001)
		ship.set_wind(null)
		assert_eq(
			(source.get_active_material(rig.surface) as StandardMaterial3D).albedo_color, Color.RED
		)
		for tier: int in 3:
			wind.tier = tier
			ship.set_wind(wind)
			assert_same(ship.pennant.mesh, WindPennant.strip(tier))
		var old: WeakRef = weakref(ship.pennant)
		ship.drop_model()
		assert_true(old.get_ref() == null)
		assert_null(ship.pennant)
	assert_gte(count, 26)
	assert_eq(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)), before)


func test_no_depth_no_current_and_valid_raw_direction() -> void:
	var sea := WakeFixture.new()
	autofree(sea)
	var water := Hd2dSeaSurface.new()
	add_child_autofree(water)
	water.bind_terrain(sea)
	for level: int in 8:
		water.set_current(5, level)
		water.advance(.3)
		var dry: float = sea.dry.get_shader_parameter("current_strength")
		assert_eq(dry, 0.)
		var wet: float = sea.wet.get_shader_parameter("current_strength")
		assert_almost_eq(wet, level / 7., .0001)
		if level > 0:
			var axis: Vector2 = sea.wet.get_shader_parameter("current_dir")
			assert_almost_eq(axis, Vector2(-1, 1).normalized(), Vector2.ONE * .001)


class WakeFixture:
	extends Hd2dSeaTerrain
	var dry := ShaderMaterial.new()
	var wet := ShaderMaterial.new()

	func _init() -> void:
		wet.set_shader_parameter(
			"depth_tex", ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_R8))
		)

	func water_materials() -> Array[ShaderMaterial]:
		return [wet, dry]

	func all_water_materials() -> Array[ShaderMaterial]:
		return [wet, dry]
