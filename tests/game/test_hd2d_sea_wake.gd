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
