# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RCW-0041（RC2 用户：人物在城市行走时画面偶发闪烁）：挡住主角的房子原来一帧之内整片变成棋盘格、
# 离开后一帧变回实心。改为按秒渐升渐降（Hd2dCityFadeRamp），着色器按权重丢像素。
extends GutTest


func _box(x: float) -> AABB:
	return AABB(Vector3(x, 0.0, 0.0), Vector3(4.0, 6.0, 4.0))


func test_weight_ramps_in_and_out() -> void:
	var ramp: Hd2dCityFadeRamp = Hd2dCityFadeRamp.new()
	var house: AABB = _box(0.0)
	var wanted: Array[AABB] = [house]
	ramp.want(wanted)
	assert_eq(ramp.weights(ramp.boxes()), PackedFloat32Array([0.0]), "刚挡住时从 0 开始，不跳成整片")
	assert_true(ramp.advance(Hd2dCityFadeRamp.FADE_IN_SECONDS * 0.5))
	assert_almost_eq(ramp.weights(ramp.boxes())[0], 0.5, 0.001, "淡入一半")
	ramp.advance(Hd2dCityFadeRamp.FADE_IN_SECONDS)
	assert_eq(ramp.weights(ramp.boxes())[0], 1.0)
	assert_false(ramp.busy(), "到终态")
	ramp.want([] as Array[AABB])
	ramp.advance(Hd2dCityFadeRamp.FADE_OUT_SECONDS * 0.5)
	assert_almost_eq(ramp.weights(ramp.boxes())[0], 0.5, 0.001, "不再挡时渐降，不立刻变回实心")
	ramp.advance(Hd2dCityFadeRamp.FADE_OUT_SECONDS)
	assert_eq(ramp.boxes(), [] as Array[AABB], "降到 0 撤掉")
	assert_false(ramp.advance(0.1), "没有盒子时不再变")


func test_flicker_between_frames_does_not_reset() -> void:
	# 视线擦过包围盒边缘：一帧挡、一帧不挡。权重只随时间小步变化，不在 0 与 1 之间来回跳。
	var ramp: Hd2dCityFadeRamp = Hd2dCityFadeRamp.new()
	var house: AABB = _box(0.0)
	var on: Array[AABB] = [house]
	var off: Array[AABB] = []
	var previous: float = 0.0
	for frame: int in 30:
		ramp.want(on if frame % 2 == 0 else off)
		ramp.advance(1.0 / 60.0)
		var order: Array[AABB] = ramp.boxes()
		var weight: float = ramp.weights(order)[0] if not order.is_empty() else 0.0
		assert_lt(absf(weight - previous), 0.1, "第 %d 帧权重变化小" % frame)
		previous = weight


func test_wanted_boxes_come_first_and_capped() -> void:
	var ramp: Hd2dCityFadeRamp = Hd2dCityFadeRamp.new()
	var old: Array[AABB] = [_box(0.0), _box(10.0), _box(20.0), _box(30.0)]
	ramp.want(old)
	ramp.settle()
	var fresh: Array[AABB] = [_box(40.0)]
	ramp.want(fresh)
	ramp.advance(1.0 / 60.0)
	var order: Array[AABB] = ramp.boxes()
	assert_eq(order.size(), Hd2dCityOccluders.MAX_BOXES, "至多四个")
	assert_eq(order[0], fresh[0], "正挡着的排在前面")
