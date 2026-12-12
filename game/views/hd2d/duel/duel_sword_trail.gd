# 单挑剑影（docs/art/hd2d-duel-trail.md，用户 2026-10-29 定“直剑＋引擎剑影”）：挂在单挑精灵下，
# 每个输出帧（24 fps，按动画速度计时；命中顿帧时精灵不动但输出帧照走）记下当前剑身，留最近几帧的历史，
# 相邻剑身之间插值，取剑身外段扫过的带画成白色半透明三角带：越旧越淡、越靠刀尖越窄，刀尖移动慢时不画。
# 剑身量不准的帧（清单 blade 为 null）在这里断开。只是画面，不碰规则与事件时序。
class_name DuelSwordTrail
extends MeshInstance3D

const SHADER: Shader = preload("res://game/views/hd2d/duel/duel_sword_trail.gdshader")
const FPS: float = 24.0
## 剑影寿命（输出帧）、最浓不透明度、新剑影内缘（剑身比例）、内缘收窄指数、透明度衰减指数、径向分条。
const LIFE: float = 2.2
const ALPHA: float = 0.95
const INNER: float = 0.55
const NARROW: float = 0.5
const FADE: float = 1.6
const STRIPS: int = 4
## 刀尖每输出帧移动的精灵像素：低于 SPEED_MIN 不画，到 SPEED_FULL 全浓。文档原定 6；引擎按原速逐帧播（没有 A+ 的
## 蓄力慢放），若昂 attack_1 蓄力时刀尖每帧 9–14 像素会画出淡拖影，主导 10-29 要求刀前不画，调到 16（出刀起 20 以上）。
const SPEED_MIN: float = 16.0
const SPEED_FULL: float = 30.0
## 插值步长：每步角度、刀尖位移的上限（精灵像素）。
const STEP_DEGREES: float = 5.0
const STEP_PIXELS: float = 12.0
## 步数取整时容许的浮点误差（正好 90° 不多插一步）。
const ROUNDING: float = 0.001
## 代替 1.2 像素高斯模糊：刀尖外与内缘内各补一圈透明度渐到 0 的边（精灵像素）。
const FEATHER: float = 1.5

## 动画速度倍率（设置里的动画速度）；0 时不走输出帧。
var speed: float = 1.0
var sprite: Hd2dIndexedSprite
## 输出帧历史：{k, valid, root, tip}（精灵像素，精灵局部平面内 x 向右、y 向上）。
var history: Array[Dictionary] = []
var _k: int = 0
var _clock: float = 0.0
var _material: ShaderMaterial


func _init(owner: Hd2dIndexedSprite = null) -> void:
	sprite = owner
	name = "SwordTrail"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = ShaderMaterial.new()
	_material.shader = SHADER
	# 盖在人物之上，在命中火花（render_priority 3）之下。
	_material.render_priority = 2
	material_override = _material
	mesh = ArrayMesh.new()


func _process(delta: float) -> void:
	advance(delta)


## 按时间推进输出帧（测试直接调用）。
func advance(delta: float) -> void:
	if speed <= 0.0 or sprite == null:
		return
	_clock += delta * speed * FPS
	var stepped: bool = false
	while _clock >= 1.0:
		_clock -= 1.0
		_record(sprite.blade_points())
		stepped = true
	if stepped:
		_rebuild()


## 记下一个输出帧的剑身（空表示这一帧没有剑身，剑影断开）。
func _record(points: PackedVector2Array) -> void:
	_k += 1
	var entry: Dictionary = {"k": _k, "valid": points.size() == 2}
	if points.size() == 2:
		entry["root"] = points[0]
		entry["tip"] = points[1]
	history.append(entry)
	while not history.is_empty() and _k - _frame_of(history[0]) > LIFE + 1.0:
		history.pop_front()


func _rebuild() -> void:
	var array_mesh: ArrayMesh = mesh as ArrayMesh
	array_mesh.clear_surfaces()
	var built: Dictionary = build(history, _k)
	var points: PackedVector2Array = built["points"]
	if points.is_empty():
		return
	var meters: float = sprite.pixel_meters()
	var vertices: PackedVector3Array = PackedVector3Array()
	vertices.resize(points.size())
	for index: int in points.size():
		vertices[index] = Vector3(points[index].x * meters, points[index].y * meters, 0.0)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = built["colors"]
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


## 由历史剑身算剑影三角形（精灵像素）：points 每三个一个三角形，colors 与之对应（白色，透明度按年龄、速度与分条）。
static func build(entries: Array[Dictionary], now: int) -> Dictionary:
	var points: PackedVector2Array = PackedVector2Array()
	var colors: PackedColorArray = PackedColorArray()
	for index: int in range(1, entries.size()):
		var older: Dictionary = entries[index - 1]
		var newer: Dictionary = entries[index]
		if not _valid(older) or not _valid(newer):
			continue
		var frames: int = _frame_of(newer) - _frame_of(older)
		var tip_a: Vector2 = older["tip"]
		var tip_b: Vector2 = newer["tip"]
		var root_a: Vector2 = older["root"]
		var root_b: Vector2 = newer["root"]
		var velocity: float = tip_a.distance_to(tip_b) / maxf(1.0, float(frames))
		if velocity < SPEED_MIN:
			continue
		var strength: float = clampf((velocity - SPEED_MIN) / (SPEED_FULL - SPEED_MIN), 0.0, 1.0)
		var angle_a: float = (tip_a - root_a).angle()
		var turn: float = wrapf((tip_b - root_b).angle() - angle_a, -PI, PI)
		var length_a: float = root_a.distance_to(tip_a)
		var length_b: float = root_b.distance_to(tip_b)
		var steps: int = maxi(
			1,
			maxi(
				ceili(absf(rad_to_deg(turn)) / STEP_DEGREES - ROUNDING),
				ceili(tip_a.distance_to(tip_b) / STEP_PIXELS - ROUNDING)
			)
		)
		var age_a: float = float(now - _frame_of(older))
		var age_b: float = float(now - _frame_of(newer))
		for step: int in steps:
			var t0: float = float(step) / steps
			var t1: float = float(step + 1) / steps
			var age0: float = lerpf(age_a, age_b, t0)
			var age1: float = lerpf(age_a, age_b, t1)
			if age0 >= LIFE and age1 >= LIFE:
				continue
			var root0: Vector2 = root_a.lerp(root_b, t0)
			var root1: Vector2 = root_a.lerp(root_b, t1)
			var dir0: Vector2 = Vector2.from_angle(angle_a + turn * t0)
			var dir1: Vector2 = Vector2.from_angle(angle_a + turn * t1)
			var len0: float = lerpf(length_a, length_b, t0)
			var len1: float = lerpf(length_a, length_b, t1)
			var inner0: float = _inner(age0)
			var inner1: float = _inner(age1)
			var alpha0: float = _alpha(age0) * strength
			var alpha1: float = _alpha(age1) * strength
			# 刀尖外与内缘内的羽化边，再按径向分条，刀尖一侧最亮。
			var feather0: float = FEATHER / maxf(1.0, len0)
			var feather1: float = FEATHER / maxf(1.0, len1)
			_band(
				points,
				colors,
				[root0, dir0, len0, inner0 - feather0, inner0, 0.0, alpha0 * _strip(0)],
				[root1, dir1, len1, inner1 - feather1, inner1, 0.0, alpha1 * _strip(0)]
			)
			for strip: int in STRIPS:
				var from0: float = lerpf(inner0, 1.0, float(strip) / STRIPS)
				var to0: float = lerpf(inner0, 1.0, float(strip + 1) / STRIPS)
				var from1: float = lerpf(inner1, 1.0, float(strip) / STRIPS)
				var to1: float = lerpf(inner1, 1.0, float(strip + 1) / STRIPS)
				var weight: float = _strip(strip)
				_band(
					points,
					colors,
					[root0, dir0, len0, from0, to0, alpha0 * weight, alpha0 * weight],
					[root1, dir1, len1, from1, to1, alpha1 * weight, alpha1 * weight]
				)
			_band(
				points,
				colors,
				[root0, dir0, len0, 1.0, 1.0 + feather0, alpha0 * _strip(STRIPS - 1), 0.0],
				[root1, dir1, len1, 1.0, 1.0 + feather1, alpha1 * _strip(STRIPS - 1), 0.0]
			)
	return {"points": points, "colors": colors}


static func _frame_of(entry: Dictionary) -> int:
	var value: int = entry["k"]
	return value


static func _valid(entry: Dictionary) -> bool:
	var value: bool = entry["valid"]
	return value


## 一段四边形：a、b 为相邻两条剑身 [刀根, 方向, 长度, 起点比例, 终点比例, 起点透明度, 终点透明度]。
static func _band(points: PackedVector2Array, colors: PackedColorArray, a: Array, b: Array) -> void:
	var a0: Vector2 = _along(a, 3)
	var a1: Vector2 = _along(a, 4)
	var b0: Vector2 = _along(b, 3)
	var b1: Vector2 = _along(b, 4)
	var ca0: Color = Color(1, 1, 1, _number(a, 5))
	var ca1: Color = Color(1, 1, 1, _number(a, 6))
	var cb0: Color = Color(1, 1, 1, _number(b, 5))
	var cb1: Color = Color(1, 1, 1, _number(b, 6))
	points.append_array(PackedVector2Array([a0, a1, b1, a0, b1, b0]))
	colors.append_array(PackedColorArray([ca0, ca1, cb1, ca0, cb1, cb0]))


## 剑身上第 slot 项比例处的点。
static func _along(blade: Array, slot: int) -> Vector2:
	var root: Vector2 = blade[0]
	var direction: Vector2 = blade[1]
	return root + direction * _number(blade, 2) * _number(blade, slot)


static func _number(values: Array, slot: int) -> float:
	var value: float = values[slot]
	return value


## 内缘位置（剑身比例）：越旧越靠近刀尖，拖尾收窄成月牙。
static func _inner(age: float) -> float:
	return INNER + (1.0 - INNER) * pow(clampf(age / LIFE, 0.0, 1.0), NARROW)


## 按年龄衰减的透明度（年龄以输出帧计）。
static func _alpha(age: float) -> float:
	return ALPHA * pow(maxf(0.0, 1.0 - age / LIFE), FADE)


## 径向第 strip 条的亮度倍数，刀尖一侧最亮。
static func _strip(strip: int) -> float:
	return 0.25 + 0.75 * pow(float(strip + 1) / STRIPS, 1.5)
