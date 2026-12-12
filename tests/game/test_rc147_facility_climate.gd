# 验收：无（RC-147 寒带补给港背景与守备兵按气候表切换，界面显示回归）
# 北方补给港（port_climate.json 登记为 cold）用寒带背景与守备兵，其余补给港仍用原图；
# 背景按规则色表时段换黄昏、夜景，寒带缺某个时段时用寒带白天图，不退回热带。
extends GutTest


func test_climate_table_marks_northern_supply_ports_cold() -> void:
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	assert_true(desc.listed("port_climate.json"), "气候表已登记进 index.json")
	assert_eq(desc.port_climate("original:port:127"), &"cold", "圣约翰（RCW-0074）")
	assert_eq(desc.port_climate("original:port:101"), &"cold", "纳尔维克")
	assert_eq(desc.port_climate("original:port:123"), &"cold", "丘吉尔")
	assert_eq(desc.port_climate("original:port:102"), &"", "开普敦沿用原图")
	assert_eq(desc.port_climate("original:port:118"), &"", "瓦胡岛沿用原图")
	assert_eq(desc.port_climate("original:port:0"), &"", "普通港不在表里")


func test_background_picks_climate_and_time_variants() -> void:
	var art: ArtResolver = ArtResolver.new()
	var base: StringName = FacilityView.background_key(&"supply_port", 3)
	assert_eq(base, &"facility:supply_port_3")
	assert_eq(FacilityView.background_variant(art, base, &"", &"day"), base)
	assert_eq(
		FacilityView.background_variant(art, base, &"", &"dusk"), &"facility:supply_port_3_dusk"
	)
	assert_eq(
		FacilityView.background_variant(art, base, &"cold", &"day"), &"facility:supply_port_3_cold"
	)
	assert_eq(
		FacilityView.background_variant(art, base, &"cold", &"dusk"),
		&"facility:supply_port_3_cold_dusk"
	)
	assert_eq(
		FacilityView.background_variant(art, base, &"cold", &"night"),
		&"facility:supply_port_3_cold_night"
	)


func test_missing_variant_falls_back_climate_first() -> void:
	var art: ArtResolver = ArtResolver.new()
	# 港务所没有寒带版：寒带夜里用普通夜景。
	assert_eq(
		FacilityView.background_variant(art, &"facility:harbor_0", &"cold", &"night"),
		&"facility:harbor_0_night"
	)
	# 王宫没有时段变体：用原图。
	var palace: StringName = FacilityView.background_key(&"palace", 0, &"original:port:0")
	assert_eq(FacilityView.background_variant(art, palace, &"", &"night"), palace)
	assert_eq(
		FacilityView.background_variant(art, &"facility:no_such", &"cold", &"dusk"),
		&"facility:no_such"
	)


func test_guard_portrait_follows_climate() -> void:
	var art: ArtResolver = ArtResolver.new()
	assert_eq(
		FacilityView.clerk_variant(art, "supply_port", 3, &"original:port:127", &"cold"),
		&"modern:clerk:supply_port:3_cold"
	)
	assert_eq(
		FacilityView.clerk_variant(art, "supply_port", 3, &"original:port:102", &""),
		FacilityView.clerk_key(art, "supply_port", 3, &"original:port:102")
	)
	# 没有寒带版的店员照常取本组立绘。
	assert_eq(
		FacilityView.clerk_variant(art, "market", 0, &"original:port:0", &"cold"),
		FacilityView.clerk_key(art, "market", 0, &"original:port:0")
	)


func test_lighting_follows_palette_period() -> void:
	assert_eq(FacilityView.lighting_for(Vector2i(ScenePaletteRules.NIGHT, 0)), &"night")
	assert_eq(FacilityView.lighting_for(Vector2i(ScenePaletteRules.EVENING, 0)), &"dusk")
	assert_eq(FacilityView.lighting_for(Vector2i(ScenePaletteRules.DAY, 1)), &"day")
	assert_eq(FacilityView.lighting_for(Vector2i(ScenePaletteRules.MORNING, 0)), &"day")
	assert_eq(FacilityView.lighting_for(Vector2i(ScenePaletteRules.FOG, 0)), &"day")


func test_open_facility_switches_background_and_guard() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var art: ArtResolver = ArtResolver.new()
	view.climate = &"cold"
	view.lighting = &"night"
	view.open_facility(art, &"supply_port", 3, "", "", "", 0, &"original:port:127")
	assert_eq(view.background_id, &"facility:supply_port_3_cold_night")
	assert_eq(view.clerk_id, &"modern:clerk:supply_port:3_cold")
	assert_not_null(view.background.texture)
	assert_not_null(view.clerk.texture)
	view.climate = &""
	view.lighting = &"day"
	view.open_facility(art, &"supply_port", 3, "", "", "", 0, &"original:port:102")
	assert_eq(view.background_id, &"facility:supply_port_3", "换港换气候后重新取图")
	assert_ne(view.clerk_id, &"modern:clerk:supply_port:3_cold")


func test_portraits_take_time_of_day_tint() -> void:
	var desc: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var lights: Dictionary = desc.lights()
	assert_eq(FacilityView.tint_for(desc, &"day"), Color.WHITE)
	assert_eq(
		FacilityView.tint_for(desc, &"dusk"),
		Hd2dLightPreset.from_desc(lights, &"evening").sprite_tint,
		"黄昏与城市傍晚人物同色"
	)
	var night: Color = FacilityView.tint_for(desc, &"night")
	assert_eq(night, Hd2dLightPreset.from_desc(lights, &"night").sprite_tint)
	assert_lt(night.v, 0.9, "夜里立绘压暗")
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	view.climate = &"cold"
	view.lighting = &"night"
	view.light_tint = night
	view.open_facility(ArtResolver.new(), &"supply_port", 3, "", "", "", 0, &"original:port:127")
	assert_eq(view.clerk.self_modulate, night)
	assert_eq(view.clerk.modulate, Color.WHITE, "压暗老板用的 modulate 不受影响")
