# HD-2D 海上视图的海面动态：浪涌（Hd2dSeaSwell）、航迹与船首浪、天气（风向风速、暴风海况），每帧交给各区块的海面材质。
# 船随浪起伏用 ship_pose()，与海面同一组浪。不建任何画面节点，只改 Hd2dSeaTerrain 里各区块的海面材质参数。
#
# 天气 kind 与 core 的 voyage.anomaly 对应：&"clear" 0 晴、&"storm" 1 暴风、&"calm" 2 无风、&"fog" 3 雾。
# 风向 wind_direction 为 0–7：0 北、顺时针每档 45°，指风吹去的方向；风速 wind_speed 0–7。
class_name Hd2dSeaSurface
extends Node

## 画面上的风向比原版 8 方位再顺时针偏 19°（第 2 版 demo 的风 (1, 0.35) 就是偏东 19°）：
## 风正好沿格子轴（东西南北）时，垂直于风的浪线、顺风的风痕会横平竖直，看着很机械
const VISUAL_SKEW: float = 0.3367
## 航迹记录间隔（秒）与保留时长（秒）
const TRAIL_STEP: float = 0.12
const TRAIL_LIFE: float = 2.0
## 与旗舰位置平滑共用的连续移动上限（格）。只比较相邻帧，正常快速航行可在一次采样间隔内走得更远。
const CONTINUOUS_CELLS: float = 2.0
## 海上浪整体抬高振幅和的这么多倍，浪谷不低于静水面（同城市港内 RC-113）：暴风浪谷原先沉到浅海海底下面，
## 露出海底纯色的硬边块（RC-352）。近岸按离岸距离衰减到 0，岸线不动。
const SWELL_REST: float = 1.0

## 用户定稿 12-19：浪距、每秒推进格数、后坡/前坡、白沫门槛（0 档不采样）。
const SPACING: Array[float] = [2.0, 2.0, 1.7, 1.4, 1.1, 0.9, 0.75, 0.6]
const SPEED: Array[float] = [0.0, 0.12, 0.22, 0.35, 0.5, 0.68, 0.84, 1.0]
const SLOPE: Array[float] = [1.0, 1.4, 1.7, 2.1, 2.5, 3.0, 3.5, 4.0]
const FOAM: Array[float] = [1.0, .686, .638, .609, .555, .512, .454, .355]

var current_dir: Vector2 = Vector2.UP
var current_strength: float = 0.0
var current_phase: float = 0.0
var terrain: Hd2dSeaTerrain = null
var swell: Hd2dSeaSwell = Hd2dSeaSwell.new()
var tier: int = Hd2dSeaQuality.HIGH
var kind: StringName = &"clear"
var wind_dir: Vector2 = Vector2(1, 0)
var wind01: float = 0.4  # 着色器的 wind（0–1）
var storm: float = 0.0
var glare_color: Color = Color(1.0, 0.85, 0.6)
var _current_target: int = 0
var _angle: float = 0.0
var _offset: float = 0.0
var _lateral: float = 0.0
var _shape: Vector4 = Vector4(2, 0, 1, 1)
var _goal: Vector4 = Vector4(2, 0, 1, 1)
var _blend_left: float = 0.0
var _has_ship: bool = false
var _spark_gain: float = 0.46
var _ship_pos: Vector2 = Vector2.ZERO
var _ship_fwd: Vector2 = Vector2(1, 0)
var _ship_len: float = 2.0
var _ship_speed: float = 0.0
var _trail: Array[Vector4] = []  # (x, z, 记录时刻, 速度比)
var _trail_t: float = 0.0
var _dirty: bool = true
var _reflections_dirty: bool = true


func bind_terrain(t: Hd2dSeaTerrain) -> void:
	LoadingPulse.beat()
	terrain = t
	terrain.chunk_ready.connect(func(_k: Vector2i) -> void: _dirty = true)


func set_tier(t: int) -> void:
	tier = Hd2dSeaQuality.clamp_tier(t)


func set_weather(k: StringName, wind_direction: int, wind_speed: int) -> void:
	kind = k
	var a: float = posmod(wind_direction, 8) * PI / 4.0 + VISUAL_SKEW
	wind_dir = Vector2(sin(a), -cos(a))
	var s: float = clampf(wind_speed / 7.0, 0.0, 1.0)
	storm = 1.0 if kind == &"storm" else 0.0
	match kind:
		&"storm":
			wind01 = 0.9
			# 长涌带着短浪前行。船和水面共同使用同一相位和静水抬高量。
			swell.configure(Hd2dSeaSwell.STORM, wind_dir, 1.0, 0.37)
		&"calm":
			wind01 = 0.1
			swell.configure(Hd2dSeaSwell.BECALMED, wind_dir, 1.0, 0.35)
		_:
			wind01 = lerpf(0.25, 0.55, s)
			swell.configure(Hd2dSeaSwell.CALM, wind_dir, lerpf(0.7, 1.3, s), 0.35)
	_dirty = true


## 原始规则方向。换向时沿短弧绕船位旋转波列，同时补偿浪距变化带来的相位差。
func set_current(direction: int, speed: int) -> void:
	var level: int = clampi(speed, 0, 7) if direction >= 0 and direction < 8 else 0
	if level == _current_target and (level == 0 or is_equal_approx(_angle, direction * PI / 4.0)):
		return
	_angle = direction * PI / 4.0 if level else 0.0
	_goal = Vector4(SPACING[level], SPEED[level], SLOPE[level], FOAM[level])
	if level == 0 or _current_target == 0:
		current_dir = Vector2.UP.rotated(_angle)
		_shape = _goal
		_blend_left = 0.0
	else:
		_blend_left = 0.25
	current_strength = level / 7.0
	_current_target = level
	_dirty = true


func _advance_current(delta: float) -> void:
	if current_strength <= 0.0:
		return
	if _blend_left > 0.0:
		var before: Vector2 = current_dir / _shape.x
		var side: Vector2 = current_dir.orthogonal()
		_shape = _shape.lerp(_goal, minf(1.0, delta / _blend_left))
		var left: float = _blend_left - 0.05
		if left > 0.0:
			var angle: float = lerp_angle(
				Vector2.UP.angle_to(current_dir), _angle, minf(1.0, delta / left)
			)
			current_dir = Vector2.UP.rotated(angle)
		_offset += _ship_pos.dot(current_dir / _shape.x - before)
		_lateral += _ship_pos.dot(side - current_dir.orthogonal())
		_blend_left = maxf(0.0, _blend_left - delta)
	current_phase += delta * _shape.y / _shape.x


## 稳定时避免每帧向所有常驻区块重传波浪参数。新块仍通过 chunk_ready 首次更新。
func set_reflections(c: Color, gain: float) -> void:
	if glare_color.is_equal_approx(c) and is_equal_approx(_spark_gain, gain):
		return
	glare_color = c
	_spark_gain = gain
	_reflections_dirty = true


## 换场或直接落位时从新船位重新采样，不把停留时间以内的两段航路连起来。
func reset_trail() -> void:
	_has_ship = false
	_trail.clear()
	_trail_t = 0.0


## 船：cell_point 为船中心的世界格坐标，heading 为航向单位向量（+x 东、+z 南），length_cells 船长（格），speed01 速度比 0–1
func set_ship(cell_point: Vector2, heading: Vector2, length_cells: float, speed01: float) -> void:
	if _ship_pos.distance_squared_to(cell_point) > CONTINUOUS_CELLS * CONTINUOUS_CELLS:
		reset_trail()
	_has_ship = true
	_ship_pos = cell_point
	if heading.length_squared() > 1e-6:
		_ship_fwd = heading.normalized()
	_ship_len = length_cells
	_ship_speed = clampf(speed01, 0.0, 1.0)


## 船随浪：返回（浮起高度，纵摇，横摇），角度为弧度；纵摇绕船的横轴（船头抬起为正），横摇绕船的纵轴。
## 与海面顶点起伏同一算法：浪加整体抬高（SWELL_REST），再乘近岸衰减（离岸 0.4–2.5 格渐起）。RC-456：原先船按
## 整幅浪起落而近岸水面几乎不动，暴风浪谷时船身沉到水面下，只剩帆和缆绳。低档海面没有顶点起伏，船不升降只摇摆。
func ship_pose(cell_point: Vector2, heading: Vector2, length_cells: float) -> Vector3:
	var bob: Vector3 = Vector3(
		0.0, sin(swell.time * 0.9 + 1.0) * 0.006, sin(swell.time * 1.3) * 0.01
	)
	var att: float = smoothstep(0.4, 2.5, shore_distance(cell_point))
	var p: Vector3 = swell.ship_pose(cell_point, heading.normalized(), length_cells) * att
	if Hd2dSeaQuality.WATER_DETAIL[tier] < 1:
		return Vector3(0.0, p.y, p.z) + bob
	return Vector3(p.x + swell.amp_sum * SWELL_REST * att, p.y, p.z) + bob


## 世界格坐标处的离岸距离（格，0–6，海面着色器同一张图）；没有地形时当外海
func shore_distance(cell_point: Vector2) -> float:
	return terrain.shore_distance(cell_point) if terrain != null else 6.0


## 浪的时钟（秒）；画面别处（如浮冰起伏）要与浪同步时用
func time() -> float:
	return swell.time


func _process(delta: float) -> void:
	# RC-443：逐帧日志分段 sea_surface（日志关着时不记）
	var started: int = FrameLog.begin()
	_process_body(delta)
	FrameLog.lap(&"sea_surface", started)


func _process_body(delta: float) -> void:
	advance(delta)


## 推进浪的时钟并把参数交给海面材质（_process 每帧调用；跑测时可以手动调）
func advance(delta: float) -> void:
	swell.time += delta
	var update_shape: bool = _dirty or _blend_left > 0.0
	_advance_current(delta)
	_trail_t -= delta
	if _has_ship and _trail_t <= 0.0:
		_trail_t = TRAIL_STEP
		_trail.push_front(Vector4(_ship_pos.x, _ship_pos.y, swell.time, _ship_speed))
		while _trail.size() > Hd2dSeaQuality.TRAIL_POINTS[tier]:
			_trail.pop_back()
	if terrain == null:
		return
	var arr: Array[Vector4] = [Vector4(_ship_pos.x, _ship_pos.y, 0.0, _ship_speed)]
	for p: Vector4 in _trail:
		var age: float = clampf((swell.time - p.z) / TRAIL_LIFE, 0.0, 1.0)
		if age >= 1.0 or arr.size() >= Hd2dSeaQuality.TRAIL_POINTS[tier]:
			break
		arr.append(Vector4(p.x, p.y, age, p.w))
	var n: int = arr.size()
	while arr.size() < 16:
		arr.append(Vector4.ZERO)
	# 天气与浪的参数只在变化时（或新块载入时）设给全部区块；每帧变的只设给显示中的区块
	if _dirty:
		_reflections_dirty = true
		_dirty = false
		var waves: Array[Vector4] = swell.uniform_array()
		for wm: ShaderMaterial in terrain.all_water_materials():
			wm.set_shader_parameter(
				"current_strength",
				current_strength if wm.get_shader_parameter("depth_tex") != null else 0.0
			)
			wm.set_shader_parameter("waves", waves)
			wm.set_shader_parameter("wave_n", swell.waves.size())
			wm.set_shader_parameter("wave_amp_sum", swell.amp_sum)
			wm.set_shader_parameter("wind_dir", wind_dir)
			wm.set_shader_parameter("wind", wind01)
			wm.set_shader_parameter("storm", storm)
			wm.set_shader_parameter("swell_rest", SWELL_REST)
			# 只给航行视图设置，港内、海战仍使用各自的水面参数。
			wm.set_shader_parameter("spark_focus", 2.2)
			wm.set_shader_parameter("lagoon_width", 1.12)
			wm.set_shader_parameter("lagoon_sat", 0.80)
			wm.set_shader_parameter("wake_on", true)
	# 晨昏渐变只更新这两项，不反复打包和上传整组波浪。
	if _reflections_dirty:
		_reflections_dirty = false
		var gc: Vector3 = Vector3(glare_color.r, glare_color.g, glare_color.b)
		for wm: ShaderMaterial in terrain.all_water_materials():
			wm.set_shader_parameter("glare_sea_col", gc)
			wm.set_shader_parameter("spark_gain", _spark_gain)
	if update_shape and current_strength > 0.0:
		for wm: ShaderMaterial in terrain.all_water_materials():
			wm.set_shader_parameter("current_lateral", _lateral)
			wm.set_shader_parameter("current_dir", current_dir)
			wm.set_shader_parameter("current_shape", _shape)
	for wm: ShaderMaterial in terrain.water_materials():
		if current_strength > 0.0:
			wm.set_shader_parameter("current_phase", current_phase + _offset)
		wm.set_shader_parameter("wave_time", swell.time)
		wm.set_shader_parameter("trail", arr)
		wm.set_shader_parameter("trail_n", n)
		wm.set_shader_parameter("ship_pos", _ship_pos)
		wm.set_shader_parameter("ship_fwd", _ship_fwd)
		wm.set_shader_parameter("ship_len", _ship_len)
		wm.set_shader_parameter("ship_speed", _ship_speed)
