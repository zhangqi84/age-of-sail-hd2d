# 验收：无（用户 2026-11-07：海上昼夜改连续渐变，规则不动；暴风雨、雾等天气也要短过渡）
# 画面时刻连续追规则 tick；光照在相邻时段预设之间插值，LUT 一起混合；港口夜灯随夜晚程度渐亮渐暗。
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func _presets() -> Dictionary:
	var table: Dictionary = {}
	var energies: Dictionary = {
		"night": 0.7, "morning": 1.0, "day": 1.4, "evening": 0.9, "storm": 0.45, "fog": 0.6
	}
	for key: String in energies:
		table[key] = {"sun_energy": energies[key], "sun_color": "#ffffff"}
	return {"presets": table}


func _daylight() -> Hd2dSeaDaylight:
	var daylight: Hd2dSeaDaylight = Hd2dSeaDaylight.new()
	daylight.presets = _presets()
	return daylight


func test_clock_follows_rule_tick_one_tick_per_step() -> void:
	var daylight: Hd2dSeaDaylight = _daylight()
	assert_true(daylight.advance(0.0, 10, 0.15, &""))
	assert_true(daylight.snapped, "第一次直接对上")
	assert_eq(daylight.clock, 10.0)
	daylight.advance(0.075, 11, 0.15, &"")
	assert_false(daylight.snapped)
	assert_almost_eq(daylight.clock, 10.5, 1e-4, "半个 tick 时长走半个 tick")
	daylight.advance(0.075, 11, 0.15, &"")
	assert_almost_eq(daylight.clock, 11.0, 1e-4)
	# 跨日：71 → 0 走最近的方向，不倒着走一整天
	daylight.advance(0.0, 71, 0.15, &"")
	daylight.advance(0.15, 0, 0.15, &"")
	assert_almost_eq(daylight.clock, 0.0, 1e-4)
	daylight.advance(0.0, 40, 0.15, &"")
	assert_true(daylight.snapped, "差太多（读档、进出港）直接对上")
	daylight.advance(0.0, 41, 0.0, &"")
	assert_eq(daylight.clock, 41.0, "关动画时直接对上")


func test_phase_blends_between_period_centres() -> void:
	var daylight: Hd2dSeaDaylight = _daylight()
	daylight.advance(0.0, 36, 0.15, &"")
	assert_almost_eq(daylight.preset().sun_energy, 1.4, 1e-4, "昼的中心就是昼")
	assert_eq(daylight.night_amount(), 0.0)
	daylight.advance(0.0, 0, 0.15, &"")
	assert_almost_eq(daylight.preset().sun_energy, 0.7, 1e-4, "夜的中心")
	assert_eq(daylight.night_amount(), 1.0)
	daylight.advance(0.0, 9, 0.15, &"")
	var dawn: Hd2dLightPreset = daylight.preset()
	assert_almost_eq(dawn.sun_energy, 0.85, 1e-4, "夜与晨之间正中")
	assert_almost_eq(daylight.night_amount(), 0.5, 1e-4)
	assert_eq(dawn.lut_from, &"hd2d:light:night")
	assert_eq(dawn.lut_to, &"hd2d:light:morning")
	# 规则段界（tick 12：夜 → 晨）两侧的光照只差一点，不再瞬间跳变
	var before: float = _energy_at(11)
	var after: float = _energy_at(12)
	assert_lt(absf(after - before), 0.05, "段界前后一 tick 只差一点")


func _energy_at(tick: int) -> float:
	var daylight: Hd2dSeaDaylight = _daylight()
	daylight.advance(0.0, tick, 0.15, &"")
	return daylight.preset().sun_energy


func test_weather_fades_in_and_out() -> void:
	var daylight: Hd2dSeaDaylight = _daylight()
	daylight.advance(0.0, 36, 0.15, &"")
	daylight.advance(Hd2dSeaDaylight.WEATHER_SECONDS * 0.5, 36, 0.15, &"storm")
	assert_almost_eq(daylight.weather_weight, 0.5, 1e-4, "暴风雨渐入")
	assert_almost_eq(daylight.preset().sun_energy, lerpf(1.4, 0.45, 0.5), 1e-4)
	daylight.advance(Hd2dSeaDaylight.WEATHER_SECONDS, 36, 0.15, &"storm")
	assert_eq(daylight.weather_weight, 1.0)
	# 暴风雨转雾：先渐出到 0，再换雾渐入
	daylight.advance(Hd2dSeaDaylight.WEATHER_SECONDS, 36, 0.15, &"fog")
	assert_eq(daylight.weather, &"fog")
	assert_eq(daylight.weather_weight, 0.0)
	daylight.advance(Hd2dSeaDaylight.WEATHER_SECONDS, 36, 0.15, &"fog")
	assert_eq(daylight.weather_weight, 1.0)
	daylight.advance(Hd2dSeaDaylight.WEATHER_SECONDS, 36, 0.15, &"")
	assert_eq(daylight.weather_weight, 0.0, "放晴渐出")
	assert_eq(Hd2dSeaDaylight.forced_key(&"calm"), &"", "无风不强制换光照")


func test_night_lamps_dim_under_storm() -> void:
	var daylight: Hd2dSeaDaylight = _daylight()
	daylight.advance(0.0, 0, 0.15, &"storm")
	assert_eq(daylight.night_amount(), 0.0, "暴风雨预设下不点灯（同原来）")


func test_mix_interpolates_every_field() -> void:
	var a: Hd2dLightPreset = Hd2dLightPreset.new()
	a.key = &"night"
	a.sun_color = Color.BLACK
	a.exposure = 1.0
	a.shadows = false
	var b: Hd2dLightPreset = Hd2dLightPreset.new()
	b.key = &"day"
	b.sun_color = Color.WHITE
	b.exposure = 2.0
	var mixed: Hd2dLightPreset = Hd2dLightPreset.mix(a, b, 0.25)
	assert_almost_eq(mixed.sun_color.r, 0.25, 1e-4)
	assert_almost_eq(mixed.exposure, 1.25, 1e-4)
	assert_eq(mixed.key, &"night", "键与阴影开关取比重大的一边")
	assert_false(mixed.shadows)
	assert_eq(mixed.lut_main(), &"hd2d:light:night")
	var again: Hd2dLightPreset = Hd2dLightPreset.mix(mixed, b, 0.8)
	assert_eq(again.lut_from, &"hd2d:light:night", "再混合时取前一次比重大的 LUT")


## LUT 混合档：黑到白，第 k 档约为 (k + 0.5) / 档数。
func test_lut_blend_strips_are_evenly_spaced() -> void:
	var black: Image = Image.create(64, 8, false, Image.FORMAT_RGB8)
	black.fill(Color.BLACK)
	var white: Image = Image.create(64, 8, false, Image.FORMAT_RGB8)
	white.fill(Color.WHITE)
	var steps: int = Hd2dStage.LUT_BLEND_STEPS
	var strips: Array[Image] = Hd2dStage.lut_blend_strips(black, white, steps)
	assert_eq(strips.size(), steps)
	for step: int in steps:
		var expected: float = (step + 0.5) / steps
		var pixel: Color = strips[step].get_pixel(7, 3)
		assert_almost_eq(pixel.r, expected, 2.0 / 255.0, "第 %d 档" % step)
		assert_eq(strips[step].get_size(), Vector2i(64, 8))


func test_port_lamps_follow_night_amount() -> void:
	var ports: Hd2dPortMarkerLayer = Hd2dPortMarkerLayer.new()
	add_child_autofree(ports)
	ports.set_night_amount(1.0)
	var full: float = ports.lamp_energy()
	assert_true(ports.night)
	ports.set_night_amount(0.25)
	assert_almost_eq(ports.lamp_energy(), full * 0.25, 1e-4, "灯随天色渐暗")
	assert_true(ports.night)
	ports.set_night_amount(0.0)
	assert_false(ports.night, "天亮关灯")
	ports.set_night(true)
	assert_eq(ports.night_amount, 1.0, "旧的开关接口照用")


## 海上视图：段界附近光照是两段预设的混合，港口夜灯按夜晚程度点亮。
func test_sea_view_mixes_light_near_period_boundary() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	session.ctx.state.calendar.tick = 9
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(session, null, 1.0)
	view.idle_steps = false
	view.enter(session.ctx.state)
	assert_eq(view.daylight.clock, 9.0)
	assert_ne(view.stage.light.lut_to, &"", "段界附近是两段预设的混合")
	assert_almost_eq(view.ports.night_amount, 0.5, 0.01)
	view.leave()


func test_cpu_lut_keeps_every_slice() -> void:
	var strip: Image = Image.create(64, 8, false, Image.FORMAT_RGB8)
	for y: int in 8:
		for x: int in 64:
			strip.set_pixel(x, y, Color(x / 64.0, y / 8.0, (x % 8) / 8.0))
	var slices: Array[Image] = Hd2dStage.lut_image_slices(strip)
	assert_eq(slices.size(), 8)
	for z: int in 8:
		assert_eq(slices[z].get_data(), strip.get_region(Rect2i(z * 8, 0, 8, 8)).get_data())
