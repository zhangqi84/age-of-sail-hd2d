# 验收：无（RC38 实测反馈。直接检查交给海面着色器的航迹，异地落位不能连上旧船位。）
extends GutTest


class WakeTerrain:
	extends Hd2dSeaTerrain
	var water: ShaderMaterial = ShaderMaterial.new()

	func water_materials() -> Array[ShaderMaterial]:
		return [water]

	func all_water_materials() -> Array[ShaderMaterial]:
		return [water]


var sea: WakeTerrain
var surface: Hd2dSeaSurface


func before_each() -> void:
	sea = autofree(WakeTerrain.new())
	surface = autofree(Hd2dSeaSurface.new())
	surface.bind_terrain(sea)


func _move(point: Vector2, delta: float = Hd2dSeaSurface.TRAIL_STEP, speed: float = 1.0) -> void:
	surface.set_ship(point, Vector2.RIGHT, Hd2dSeaGround.SHIP_LENGTH, speed)
	surface.advance(delta)


func _points() -> Array[Vector4]:
	var n: int = sea.water.get_shader_parameter("trail_n")
	var data: Array[Vector4] = sea.water.get_shader_parameter("trail")
	return data.slice(0, n)


func test_jump_cannot_join_old_wake_even_between_samples() -> void:
	for tier: int in [Hd2dSeaQuality.LOW, Hd2dSeaQuality.MEDIUM, Hd2dSeaQuality.HIGH]:
		surface.set_tier(tier)
		_move(Vector2(718, 90))
		_move(Vector2(719, 90))
		_move(Vector2(1, 90), 0.01)
		var points: Array[Vector4] = _points()
		assert_eq(points[0].x, 1.0)
		for point: Vector4 in points:
			assert_eq(point.x, 1.0, "跨界后不能与旧坐标相连")
		_move(Vector2(1.5, 90))
		points = _points()
		assert_eq(points[-1].x, 1.0, "落位处就是新航迹起点")


func test_first_position_cannot_join_default_origin() -> void:
	surface.advance(0.01)
	_move(Vector2(1, 1), 0.01)
	for point: Vector4 in _points():
		assert_eq(point.y, 1.0)


func test_continuous_turn_stop_and_decay() -> void:
	_move(Vector2(10, 80))
	_move(Vector2(11, 80))
	_move(Vector2(11, 81))
	_move(Vector2(11, 81), 0.01, 0.0)
	var points: Array[Vector4] = _points()
	assert_eq(points.size(), 4)
	assert_eq(points[2].y, 80.0)
	assert_eq(points[3].x, 10.0)
	assert_eq(points[3].w, 1.0)
	_move(Vector2(11, 81), Hd2dSeaSurface.TRAIL_LIFE, 0.0)
	for point: Vector4 in _points():
		assert_eq(point.w, 0.0)


func test_separate_voyages_do_not_share_wake_even_in_nearby_cells() -> void:
	_move(Vector2(41, 52))
	surface.reset_trail()
	surface.advance(0.02)
	_move(Vector2(42, 52), 0.01)
	var points: Array[Vector4] = _points()
	assert_eq(points.size(), 2)
	for point: Vector4 in points:
		assert_eq(point.x, 42.0)


func test_fast_continuous_motion_does_not_break_between_samples() -> void:
	_move(Vector2(40, 52))
	for i: int in range(1, 5):
		_move(Vector2(40 + i, 52), 0.02)
	var points: Array[Vector4] = _points()
	assert_eq(points[-1].x, 40.0, "每次只走一格，不能按累计距离误判成跳位")


## RCW-0270：船首浪与航迹按旗舰实际船长缩放（大明郑和宝船 3.5 格，小帆船 2.0 格），不再锁死 2.0 格导致船首浪被船体遮没。
func test_flagship_length_scales_wake_and_clears_baochuan_hull() -> void:
	var ships_desc: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().scene(&"sea"), "ships")
	var baochuan_ship: Hd2dSeaShip = autofree(Hd2dSeaShip.new())
	baochuan_ship.ship_type = 1000
	var small_ship: Hd2dSeaShip = autofree(Hd2dSeaShip.new())
	small_ship.ship_type = 7
	var tiny_ship: Hd2dSeaShip = autofree(Hd2dSeaShip.new())
	tiny_ship.ship_type = 0
	var baochuan_len: float = Hd2dSeaGround.ship_length(baochuan_ship, ships_desc)
	var small_len: float = Hd2dSeaGround.ship_length(small_ship, ships_desc)
	var tiny_len: float = Hd2dSeaGround.ship_length(tiny_ship, ships_desc)
	assert_almost_eq(baochuan_len, 3.5, 0.001, "郑和宝船船长应取 3.5 格")
	assert_almost_eq(small_len, 2.0, 0.001, "小帆船（7 号）船长应取 2.0 格")
	assert_almost_eq(tiny_len, 1.5, 0.001, "最小船型（0 号）船长应取 1.5 格")
	assert_almost_eq(
		Hd2dSeaGround.ship_length(null, ships_desc), Hd2dSeaGround.SHIP_LENGTH, 0.001, "无旗舰时回落默认船长"
	)
	var ground: Hd2dSeaGround = autofree(Hd2dSeaGround.new())
	ground.surface = surface
	ground.set_ship(Vector2(894.0, 458.0), Vector2.DOWN, 1.0, baochuan_len)
	surface.advance(Hd2dSeaSurface.TRAIL_STEP)
	var shader_len: float = sea.water.get_shader_parameter("ship_len")
	assert_almost_eq(shader_len, 3.5, 0.001, "海面着色器 ship_len 必须跟随宝船 3.5 格")
	# 着色器船首浪外缘在 e = 1.25 + 0.35 * speed = 1.60 处，必须清晰超出宝船船首（+0.5*3.5=1.75）与船宽（0.143*3.5=0.50）。
	var bow_outer_reach: float = shader_len * 0.5 * 1.60
	var side_outer_reach: float = shader_len * 0.13 * 1.60
	assert_gt(bow_outer_reach, baochuan_len * 0.5 + 0.8, "船首浪前方须明显露出宝船船头外")
	assert_gt(side_outer_reach, baochuan_len * 0.143 + 0.15, "船首浪两侧须明显露出宝船舷外")
	ground.set_ship(Vector2(894.0, 458.0), Vector2.LEFT, 1.0, small_len)
	surface.advance(Hd2dSeaSurface.TRAIL_STEP)
	var small_shader_len: float = sea.water.get_shader_parameter("ship_len")
	assert_almost_eq(small_shader_len, 2.0, 0.001, "切换小帆船后回到 2.0 格")


## RCW-0270：真实 Hd2dSeaView 切换宝船（1000）与小帆船（7）旗舰时，把各自船长传入海面着色器 ship_len。
func test_sea_view_pushes_actual_flagship_length_for_baochuan_and_small_ship() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.adopt(state))
	var packed: PackedScene = load("res://game/scenes/hd2d/sea.tscn")
	var stage_root: Node = packed.instantiate()
	add_child_autofree(stage_root)
	var view: Hd2dSeaView = stage_root.get_node("View") as Hd2dSeaView
	var flagship_type: Array[int] = [1000]
	view.look = func(_uid: int) -> Dictionary: return {"ship_type": flagship_type[0]}
	view.configure(session, ArtResolver.new("user://missing-hd2d"), 1.0)
	view.ground.terrain = sea
	view.ground.surface = surface
	view.enter(state)
	surface.advance(Hd2dSeaSurface.TRAIL_STEP)
	var view_baochuan_len: float = sea.water.get_shader_parameter("ship_len")
	assert_almost_eq(view_baochuan_len, 3.5, 0.001, "宝船旗舰进海即把 3.5 格船长写入海面着色器")
	# 模拟切换旗舰为 7 号小帆船，刷新后 ship_len 立即同步为 2.0 格。
	flagship_type[0] = 7
	view.refresh()
	surface.advance(Hd2dSeaSurface.TRAIL_STEP)
	var view_small_len: float = sea.water.get_shader_parameter("ship_len")
	assert_almost_eq(view_small_len, 2.0, 0.001, "换回 7 号小帆船旗舰后 ship_len 同步为 2.0 格")
	view.leave()


func test_reflection_change_keeps_wave_data_and_reaches_new_chunks() -> void:
	surface.set_weather(&"clear", 2, 4)
	surface.advance(0.016)
	var gain: float = sea.water.get_shader_parameter("spark_gain")
	assert_eq(gain, 0.46)
	# 哨兵值检测渐变过程是否误写波浪参数。新块仍需完整初始化。
	sea.water.set_shader_parameter("wave_n", -1)
	surface.set_reflections(Color("85a8e3"), 0.28)
	surface.advance(0.016)
	var count: int = sea.water.get_shader_parameter("wave_n")
	gain = sea.water.get_shader_parameter("spark_gain")
	assert_eq(count, -1)
	assert_eq(gain, 0.28)
	sea.water = ShaderMaterial.new()
	sea.chunk_ready.emit(Vector2i(2, 3))
	surface.advance(0.016)
	gain = sea.water.get_shader_parameter("spark_gain")
	count = sea.water.get_shader_parameter("wave_n")
	var width: float = sea.water.get_shader_parameter("lagoon_width")
	assert_eq(gain, 0.28)
	assert_eq(width, 1.12)
	assert_eq(count, surface.swell.waves.size())
