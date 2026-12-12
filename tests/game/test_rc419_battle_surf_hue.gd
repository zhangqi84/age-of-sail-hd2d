# 需求：HD-2D 海战海面（docs/art/hd2d-battle-coast-paintings.md §5）   验收：无（RC-419 第二轮回归）
# 出处：RC21 东侧纵岸黄昏一条褐红颗粒带：海面着色器的成簇碎浪是白色反照率，被黄昏橙光照成粉褐；贴岸青色浅水
# 也被照灰、再被 sprite_tint 压强度，只剩一线。修法：绘制岸图海战给碎浪与浅水带的反照率乘色相补偿（白天光色 /
# 当前光色，各按亮度归一），只拉回色相、不提亮；浅水带强度少压一些。白天补偿恰为 1，海上视图默认值不变。
extends GutTest


func _presets() -> Dictionary:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var desc: Dictionary = reader.scene("battle")
	return BattleLook.merged_presets(
		reader.lights(), Hd2dSceneDesc.section(desc, "light_overrides")
	)


func _preset(key: StringName) -> Hd2dLightPreset:
	return Hd2dLightPreset.from_desc(_presets(), key)


func _luma(value: Vector3) -> float:
	return value.dot(Vector3(0.2126, 0.7152, 0.0722))


func test_sea_view_defaults_unchanged() -> void:
	var code: String = Hd2dSeaShared.WATER_SHADER.code
	assert_string_contains(code, "uniform vec3 surf_hue = vec3(1.0);", "默认不补偿")
	assert_string_contains(code, "uniform float shore_dim_mix = 1.0;", "默认浅水压暗照旧")
	assert_string_contains(code, "uniform float surf_gain = 1.0;", "默认碎浪明度照旧")
	for path: String in [
		"res://game/views/hd2d/sea/runtime/hd2d_sea_chunk.gd",
		"res://game/views/hd2d/city/hd2d_city_harbor.gd",
		"res://game/views/hd2d/sea/hd2d_sea_view.gd",
	]:
		var source: String = (load(path) as GDScript).source_code
		for key: String in ["surf_hue", "shore_dim_mix", "hue_comp", "surf_gain"]:
			assert_false(source.contains(key), "%s 不设 %s" % [path, key])


func test_day_is_exactly_one() -> void:
	var day: Hd2dLightPreset = _preset(&"day")
	assert_eq(BattleWaterLook.hue_comp(day, day, 1.0), Vector3.ONE, "白天画面不变")
	assert_eq(BattleWaterLook.hue_comp(_preset(&"evening"), day, 0.0), Vector3.ONE, "keep 0 照旧")


## 黄昏、夜里、暴风（雨天）：补偿后白浪受光的色相回到白天，亮度与不补偿时相同（不提亮），且仍比白天暗。
func test_dusk_night_storm_keep_hue_without_brightening() -> void:
	var day: Hd2dLightPreset = _preset(&"day")
	var day_hue: Vector3 = BattleWaterLook.hue_of(day)
	for key: StringName in [&"evening", &"night", &"storm"]:
		var preset: Hd2dLightPreset = _preset(key)
		var comp: Vector3 = BattleWaterLook.hue_comp(preset, day, 1.0)
		var lit: Vector3 = comp * BattleWaterLook.hue_of(preset)
		for axis: int in 3:
			assert_almost_eq(lit[axis], day_hue[axis], 0.02, "%s 第 %d 通道色相回到白天" % [key, axis])
		assert_almost_eq(_luma(lit), _luma(BattleWaterLook.hue_of(preset)), 0.001, "%s 不提亮" % key)


func test_battle_json_tunes_and_terrain_applies_to_painted_only() -> void:
	var look: BattleWaterLook = BattleWaterLook.from_desc({"hue_keep": 0.5, "shore_dim_mix": 0.2})
	assert_almost_eq(look.hue_keep, 0.5, 0.0001)
	assert_almost_eq(look.shore_dim_mix, 0.2, 0.0001)
	var source: String = (
		(load("res://game/views/hd2d/battle/battle_terrain.gd") as GDScript).source_code
	)
	var at: int = source.find('set_shader_parameter("surf_hue"')
	assert_gt(at, 0, "海战设色相补偿")
	var guard: int = source.rfind('land_desc.get("profile", "") == "painted"', at)
	assert_gt(guard, at - 300, "只在绘制岸图时设")


## 碎浪明度跟岸图：白天为 1；follow 1 时受光后的明度比（相对白天）等于 sprite_tint 的明度比；follow 0 照旧。
func test_surf_gain_follows_paint_brightness() -> void:
	var day: Hd2dLightPreset = _preset(&"day")
	assert_eq(BattleWaterLook.surf_gain(day, day, 1.0), 1.0, "白天画面不变")
	for key: StringName in [&"evening", &"night", &"storm"]:
		var preset: Hd2dLightPreset = _preset(key)
		assert_eq(BattleWaterLook.surf_gain(preset, day, 0.0), 1.0, "%s follow 0 照旧" % key)
		var gain: float = BattleWaterLook.surf_gain(preset, day, 1.0)
		var sea: float = BattleWaterLook.lit_luma(preset) / BattleWaterLook.lit_luma(day)
		var tint: Color = preset.sprite_tint.srgb_to_linear()
		var paint: float = Vector3(tint.r, tint.g, tint.b).dot(BattleWaterLook.LUMA)
		assert_almost_eq(gain * sea, paint, 0.01, "%s 碎浪与岸图同亮" % key)
		assert_lt(paint, 1.0, "%s 岸图本身比白天暗，碎浪仍压暗" % key)
