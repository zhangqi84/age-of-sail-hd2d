# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-457，用户 2026-12-05 批准王宫区镜头拉远（DEC-CITY-CAMERA-ZONE）。城市镜头区域（Hd2dCityCameraZoom）：
# 走进区域平滑拉远到 zoom 倍、离开拉回；离开要走出 rect 外扩 margin 格（回差）；没有配置时不碰镜头。
# 移轴随距离重算（Hd2dStage.set_distance）。
extends GutTest


func _zoom(zones: Array[Dictionary]) -> Hd2dCityCameraZoom:
	var zoom: Hd2dCityCameraZoom = Hd2dCityCameraZoom.new()
	zoom.configure(zones, 27.0)
	return zoom


func _palace() -> Array[Dictionary]:
	return [{"rect": [10, 10, 5, 20], "zoom": 1.6, "seconds": 0.6, "margin": 1.5}]


func test_no_zones_never_changes() -> void:
	var zoom: Hd2dCityCameraZoom = _zoom([])
	for frame: int in 30:
		assert_false(zoom.step(Vector2(12, 15), 1.0 / 60.0), "没有区域不动镜头")
	assert_eq(zoom.factor, 1.0)


func test_enter_eases_to_zoom_in_given_seconds() -> void:
	var zoom: Hd2dCityCameraZoom = _zoom(_palace())
	var last: float = 1.0
	var frames: int = 0
	while zoom.step(Vector2(12, 15), 1.0 / 60.0):
		frames += 1
		assert_true(zoom.factor >= last, "拉远单调，不跳回")
		assert_lt(zoom.factor - last, 0.05, "每帧变化小，不跳")
		last = zoom.factor
	assert_almost_eq(zoom.factor, 1.6, 0.0001)
	assert_between(frames, 34, 38, "约 0.6 秒到位（60 帧/秒）")


func test_hysteresis_at_edge_then_leave() -> void:
	var zoom: Hd2dCityCameraZoom = _zoom(_palace())
	for frame: int in 60:
		zoom.step(Vector2(12, 15), 1.0 / 60.0)
	# 刚走出 rect（x 15.5），还在回差里：不拉回。
	for frame: int in 30:
		assert_false(zoom.step(Vector2(15.5, 15), 1.0 / 60.0), "回差内不动")
	assert_eq(zoom.active, 0)
	# 走出回差：拉回 1 倍。
	for frame: int in 60:
		zoom.step(Vector2(17.0, 15), 1.0 / 60.0)
	assert_eq(zoom.active, -1)
	assert_almost_eq(zoom.factor, 1.0, 0.0001)
	# 再从外面走进回差带（还没进 rect）：不算进区域。
	assert_false(zoom.step(Vector2(15.5, 15), 1.0 / 60.0), "回差只管离开，进入按 rect")


func test_reverse_midway_is_smooth() -> void:
	var zoom: Hd2dCityCameraZoom = _zoom(_palace())
	for frame: int in 15:
		zoom.step(Vector2(12, 15), 1.0 / 60.0)
	var midway: float = zoom.factor
	assert_between(midway, 1.0, 1.6)
	zoom.step(Vector2(20, 15), 1.0 / 60.0)
	assert_lt(absf(zoom.factor - midway), 0.05, "半途掉头从当前倍数接着走，不跳")


func test_stage_retilts_with_distance() -> void:
	var stage: Hd2dStage = Hd2dStage.new()
	var holder: SubViewport = SubViewport.new()
	holder.size = Vector2i(1920, 1080)
	add_child_autofree(holder)
	holder.add_child(stage)
	var desc: Dictionary = {
		"camera": {"distance": 27.0, "fov_degrees": 24.0, "pitch_degrees": 44.0},
		"post": {"tilt_strength": 2.0, "focus_band": 0.16, "tilt_reference_distance": 18.5}
	}
	stage.configure(desc)
	var material: ShaderMaterial = stage.tilt.material as ShaderMaterial
	var near: float = material.get_shader_parameter("strength")
	assert_almost_eq(near, 2.0 * 18.5 / 27.0, 0.0001, "configure 与原来逐值一致")
	stage.set_distance(27.0 * 1.6, false)
	var far: float = material.get_shader_parameter("strength")
	assert_almost_eq(far, 2.0 * 18.5 / (27.0 * 1.6), 0.0001, "拉远后移轴按距离减弱，远处不糊成一片")
	assert_almost_eq(stage.rig.distance, 27.0 * 1.6, 0.0001)
	stage.set_distance(27.0, true)
	var back: float = material.get_shader_parameter("strength")
	assert_almost_eq(back, near, 0.0001, "拉回逐值还原")
	stage.set_distance(27.0 * 1.45, false, 0.6)
	var softer: float = material.get_shader_parameter("strength")
	assert_almost_eq(softer, 0.6 * 2.0 * 18.5 / (27.0 * 1.45), 0.0001, "拉远时移轴再收一档")
	stage.set_distance(27.0, true)
	var reset: float = material.get_shader_parameter("strength")
	assert_almost_eq(reset, near, 0.0001, "缺省系数 1 逐值还原")


## 伦敦、阿姆斯特丹的王宫大道配了镜头区域，倍数在 1.4–1.8；其他港没有。
func test_palace_ports_have_zone() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var props: Dictionary = reader.city_props()
	var houses: Dictionary = Hd2dSceneDesc.section(props, "houses")
	for map_id: int in [29, 33, 27, 0]:
		var style: StringName = Hd2dCityHouseStyle.style_of(props, map_id, &"north_europe")
		var spec: Dictionary = Hd2dCityHouseStyle.house_rules(houses, style, map_id, null)
		var zones: Array = spec.get("camera_zones", [])
		if map_id in [29, 33]:
			assert_eq(zones.size(), 1, "港 %d 有王宫镜头区域" % map_id)
			var zone: Dictionary = zones[0]
			assert_between(Hd2dSceneDesc.number(zone, "zoom", 0.0), 1.4, 1.8)
		else:
			assert_eq(zones.size(), 0, "港 %d 没有镜头区域" % map_id)


## lead：焦点往北移与倍数同一条缓动；离开后回到 0。没写 lead 时为 0（原来逐值不变）。
func test_lead_follows_zoom() -> void:
	var zones: Array[Dictionary] = [
		{"rect": [10, 10, 5, 20], "zoom": 1.45, "lead": 4.0, "seconds": 0.6}
	]
	var zoom: Hd2dCityCameraZoom = _zoom(zones)
	for frame: int in 18:
		zoom.step(Vector2(12, 15), 1.0 / 60.0)
	assert_between(zoom.lead, 0.5, 3.5, "半途")
	for frame: int in 60:
		zoom.step(Vector2(12, 15), 1.0 / 60.0)
	assert_almost_eq(zoom.lead, 4.0, 0.0001)
	for frame: int in 60:
		zoom.step(Vector2(30, 15), 1.0 / 60.0)
	assert_almost_eq(zoom.lead, 0.0, 0.0001)
	var plain: Hd2dCityCameraZoom = _zoom(_palace())
	for frame: int in 60:
		plain.step(Vector2(12, 15), 1.0 / 60.0)
	assert_eq(plain.lead, 0.0, "没写 lead 不挪焦点")


## 换港时清除王宫区的取景偏移。
func test_new_zone_resets_camera_lead() -> void:
	var zoom: Hd2dCityCameraZoom = Hd2dCityCameraZoom.new()
	zoom.lead = 4.0
	zoom.configure([], 20.0)
	assert_eq(zoom.lead, 0.0)


## 进港首帧与读档落位直接落到所属区域终态（不吃旧区回差），避免静置时从 1.0 漂移到区域倍数。
func test_snap_sets_initial_zone_immediately() -> void:
	var zones: Array[Dictionary] = [
		{"rect": [10, 10, 12, 12], "zoom": 1.6, "lead": 4.2, "tilt": 0.5, "seconds": 0.8}
	]
	var zoom: Hd2dCityCameraZoom = _zoom(zones)
	assert_true(zoom.snap(Vector2(15, 15)))
	assert_eq(zoom.active, 0)
	assert_almost_eq(zoom.factor, 1.6, 0.0001)
	assert_almost_eq(zoom.lead, 4.2, 0.0001)
	assert_almost_eq(zoom.tilt, 0.5, 0.0001)
	assert_almost_eq(zoom.progress, 1.0, 0.0001)
	assert_false(zoom.step(Vector2(15, 15), 1.0 / 60.0), "到位后同区静置不再推进")
	assert_true(zoom.snap(Vector2(22.5, 15)), "读档／传送落到区外回差带时也不应吃旧区回差")
	assert_eq(zoom.active, -1)
	assert_almost_eq(zoom.factor, 1.0, 0.0001)
	assert_almost_eq(zoom.lead, 0.0, 0.0001)
	assert_almost_eq(zoom.tilt, 1.0, 0.0001)
