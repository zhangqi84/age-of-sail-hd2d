# 单次只展示一个小群。由航行距离、离岸深度和纬度选取，和瞭望、事件、存档互相独立。
extends Node3D

const Life = preload("fauna.gd")
const Pelagic = preload("pelagic.gd")
const BREATH = preload("breath.gdshader")
const FOAM = preload("foam.gdshader")
# 初始纵向偏移、侧距、起跳延迟、体长。
const SCHOOL := [
	Vector4(-3.33, 2.51, .0, .87),
	Vector4(-1.96, 3.56, .43, .76),
	Vector4(-4.69, 3.89, .87, .79),
	Vector4(-.64, 2.22, 1.13, .69),
	Vector4(-6.0, 2.14, 1.57, .72)
]
# 海豚群的横向泳道偏移、出水时差、越水时长与游动周期。
const POD := [
	Vector4(.0, .28, .88, 2.08), Vector4(.78, .61, .81, 2.16), Vector4(-.78, 1.04, .77, 1.96)
]
const CROSSING_DISTANCE := 6.05
const DURATION := 6.4
var species: StringName
var members: Array[MeshInstance3D] = []
var elapsed := 0.0
var _last := Vector2.INF
var _distance := 0.0
var _origin := Vector2.ZERO
var _course := Vector2.RIGHT
var _crossing := Vector2.DOWN
var _foam: PlaneMesh
var _models: Dictionary[StringName,ArrayMesh] = {}
var _visits := 0
var _warmed := false
var _warm_spray := false
var _warm_in_flight_spray := false
var _warm_frames := 0
var _warm_batch: Node3D


func _exit_tree() -> void:
	_clear_warm()


func is_warmed(with_spray: bool = false) -> bool:
	return _warmed and (not with_spray or _warm_spray)


static func can_render_3d(node: Node3D) -> bool:
	if node == null or not node.is_inside_tree() or not node.is_visible_in_tree():
		return false
	var vp: Viewport = node.get_viewport()
	if vp == null or vp.disable_3d:
		return false
	if vp is SubViewport:
		var svp: SubViewport = vp
		if (
			svp.render_target_update_mode == SubViewport.UPDATE_DISABLED
			or svp.size.x <= 0
			or svp.size.y <= 0
		):
			return false
		var cur: Node = svp.get_parent()
		while cur != null:
			if (
				(cur is CanvasItem and not (cur as CanvasItem).visible)
				or (cur is CanvasLayer and not (cur as CanvasLayer).visible)
			):
				return false
			cur = cur.get_parent()
	return true


func reset() -> void:
	_last = Vector2.INF
	_distance = 0.0
	_stop()


func _stop() -> void:
	for item: MeshInstance3D in members:
		item.hide()
		item.queue_free()
	members.clear()
	species = &""


static func choose(distance: float, latitude: float, visit: int) -> StringName:
	if distance < 2.6:
		return &"gull"
	if distance >= 4.8 and (latitude > 0.62 or visit % 5 == 4):
		return &"whale"
	if latitude < 0.47 and visit % 2 == 1:
		return &"fish"
	return &"dolphin"


func advance(
	delta: float, center: Vector2, dir: Vector2, water: Hd2dSeaSurface, night: float
) -> void:
	if water.tier == Hd2dSeaQuality.LOW or water.kind not in [&"clear", &"calm"] or night > 0.46:
		if species != &"" or _last != Vector2.INF:
			reset()
		return
	if _last == Vector2.INF or center.distance_squared_to(_last) > 4:
		reset()
		_last = center
	var travel: float = center.distance_to(_last)
	_last = center
	if species == &"":
		_distance += travel
		if _distance < (1.8 if _visits == 0 else 23.0):
			return
		var depth: float = water.shore_distance(center)
		var kind := choose(depth, absf(center.y / 540.0 - 1.0), _visits)
		var launch := _safe_dir(dir, _course)
		if kind == &"dolphin":
			# 交会点落在岸边时，优先在另一侧的深水游过。
			var offset := launch * CROSSING_DISTANCE
			if (
				water.shore_distance(center + offset) < 1.5
				and water.shore_distance(center - offset) > 1.5
			):
				launch = -launch
		begin(kind, center, launch, water.tier)
		_visits += 1
		_distance = 0
	elapsed += delta
	if elapsed > DURATION:
		_stop()
		return
	pose(center, water)


func _part(mesh: Mesh, parent: Node3D) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = mesh
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(obj)
	return obj


# 在海图加载期间建好全部海洋生态与飞沫网格及材质，给渲染器留出管线编译时间。低档和占位海面不建。
func prepare_models(
	center: Vector2, spray_mesh: Mesh = null, spray_material: Material = null
) -> void:
	_prepare(&"whale")
	_prepare(&"fish")
	_prepare(&"dolphin")
	_prepare(&"gull")
	var need_spray: bool = spray_mesh != null and spray_material != null
	if DisplayServer.get_name() == "headless":
		_warmed = true
		if need_spray:
			_warm_spray = true
		return
	if _warmed and (not need_spray or _warm_spray):
		return
	if not can_render_3d(self):
		return
	if _warm_batch != null and is_instance_valid(_warm_batch):
		if not need_spray or _warm_in_flight_spray:
			return
		_clear_warm()
	_warm_batch = _build_warm_batch(center, spray_mesh, spray_material)
	add_child(_warm_batch)
	_warm_in_flight_spray = need_spray
	_warm_frames = 2
	if not RenderingServer.frame_post_draw.is_connected(_on_warm_post_draw):
		RenderingServer.frame_post_draw.connect(_on_warm_post_draw)


func _build_warm_batch(
	center: Vector2, spray_mesh: Mesh = null, spray_material: Material = null
) -> Node3D:
	# Metal 与 Vulkan 都要到首帧真正提交绘制才会建立管线。加载时在水面下极小尺度提交两帧，
	# 覆盖鲸/飞鱼（pelagic）、海豚/海鸥（含不透明与半透）、呼吸水柱、水花圈与风暴飞沫。
	var batch := Node3D.new()
	batch.name = "OceanWarmBatch"
	batch.position = Vector3(center.x, -1.0, center.y)
	batch.scale = Vector3.ONE * 0.01
	var parts: Array[MeshInstance3D] = [
		_part(_models[&"whale"], batch),
		_part(_models[&"fish"], batch),
		_part(_models[&"dolphin"], batch),
		_part(_models[&"dolphin"], batch),
		_part(_models[&"gull"], batch),
		_part(_models[&"wing"], batch),
		_part(_models[&"spray"], batch),
		_part(_foam, batch),
	]
	parts[1].transparency = 0.5
	parts[3].transparency = 0.5
	parts[5].transparency = 0.5
	if spray_mesh != null and spray_material is ShaderMaterial:
		var storm := _part(spray_mesh, batch)
		var warm_mat := ShaderMaterial.new()
		warm_mat.shader = (spray_material as ShaderMaterial).shader
		warm_mat.set_shader_parameter("strength", 0.0)
		storm.material_override = warm_mat
		parts.append(storm)
	for obj: MeshInstance3D in parts:
		obj.extra_cull_margin = 16384.0
	return batch


func _on_warm_post_draw() -> void:
	if not can_render_3d(self):
		return
	_warm_frames -= 1
	if _warm_frames <= 0:
		_warmed = true
		if _warm_in_flight_spray:
			_warm_spray = true
		_clear_warm()


func _clear_warm() -> void:
	if RenderingServer.frame_post_draw.is_connected(_on_warm_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_warm_post_draw)
	if _warm_batch != null and is_instance_valid(_warm_batch):
		_warm_batch.queue_free()
	_warm_batch = null
	_warm_in_flight_spray = false
	_warm_frames = 0


func _prepare(kind: StringName) -> void:
	if not _models.has(kind):
		match kind:
			&"gull":
				_models[kind] = Life.bird()
				_models[&"wing"] = Life.wing()
			&"fish":
				_models[kind] = Pelagic.new().flying_fish()
			&"whale":
				_models[kind] = Pelagic.new().whale()
				_models[&"spray"] = _plume()
			_:
				_models[kind] = Life.dolphin()
	if _foam == null and kind in [&"fish", &"whale", &"dolphin"]:
		_foam = PlaneMesh.new()
		var mat := ShaderMaterial.new()
		mat.shader = FOAM
		_foam.material = mat


func begin(kind: StringName, center: Vector2, dir: Vector2, tier: int) -> void:
	_stop()
	_origin = center
	_last = center
	species = kind
	elapsed = 0
	_course = _safe_dir(dir, _course)
	if kind == &"dolphin":
		# 相遇时确定横穿方向，之后不再用船的实时朝向、位移或速度修正路线。
		_crossing = Vector2(-_course.y, _course.x) * (1. if _visits % 3 != 1 else -1.)
	_prepare(kind)
	var count: int = 3 if tier == Hd2dSeaQuality.HIGH else 2
	if kind == &"whale":
		count = 1
	if kind == &"fish":
		count = SCHOOL.size() if tier == Hd2dSeaQuality.HIGH else 3
	for i: int in count:
		var item := _part(_models[kind], self)
		members.append(item)
		if kind == &"gull":
			for side: float in [-1.0, 1.0]:
				_part(_models[&"wing"], item).scale.z = side
		elif kind == &"whale":
			var jet := _part(_models[&"spray"], item)
			jet.custom_aabb = AABB(Vector3(-1.4, 0, -.85), Vector3(2.4, 2, 1.7))
		if kind in [&"fish", &"whale", &"dolphin"]:
			_part(_foam, item)
			item.extra_cull_margin = .8


func pose(center: Vector2, water: Hd2dSeaSurface) -> void:
	var right := Vector2(-_course.y, _course.x)
	var t: float = elapsed
	var alpha: float = smoothstep(0.0, 0.54, t) * (1 - smoothstep(DURATION - 0.85, DURATION, t))
	for i: int in members.size():
		var item := members[i]
		if species == &"dolphin":
			_swim(i, item, center, water, alpha)
			continue
		var p: Vector2
		var lift := 0.0
		var size := 0.95
		var pitch := 0.0
		var bearing := _course
		var roll := 0.0
		match species:
			&"gull":
				size = 0.49
				# 初遇前方的固定海域。每只鸥绕行不同的椭圆，沿切线侧倾，间歇振翅。
				var a := t * (.88 - .026 * i) + i * .71
				var rx := 4.2 + .28 * i
				var ry := 2.32 - .22 * i
				p = _origin + _course * 3.6 + Vector2(rx * cos(a), ry * sin(a) - 1.45)
				bearing = Vector2(-rx * sin(a), ry * cos(a))
				lift = 1.32 + .31 * cos(i + t * 1.53)
				roll = .14 + .32 * cos(a) * cos(a)
				var flap := smoothstep(-.25, .62, sin(2.65 * t + 1.58 * i))
				var stroke := .09 + .55 * flap * sin(t * 10.8 + i)
				for j: int in 2:
					(item.get_child(j) as Node3D).rotation.x = (1 - 2 * j) * stroke
			&"whale":
				size = 3.32
				p = _origin + right * (3.68 - .21 * t) + _course * (t * 1.16 - 3.24)
				bearing = _course - .181 * right
				lift = -.49 + .67 * smoothstep(.0, 1.31, t) - 1.5 * smoothstep(3.08, 6.26, t)
				pitch = .23 * (1.0 - smoothstep(.2, 1.73, t)) - .66 * smoothstep(3.12, 5.6, t)
				roll = .139 * sin(t * 1.64)
				item.set_instance_shader_parameter(&"motion", Vector2(t, 1))
			&"fish":
				var f: Vector4 = SCHOOL[i]
				size = f.w
				var age := t - f.z
				var duration := 2.17 + .19 * sin(i * 7.1)
				var cycle := clampf(age / duration, 0, 2)
				var leap := sin(PI * fposmod(cycle, 1.0))
				var glide := smoothstep(.05, .64, leap)
				var angle := i * 2.38 + cycle * 1.6
				# 从航线侧前方斜掠而过，鱼头随实际速度转动，船改向不改变鱼群轨迹。
				p = (
					_origin
					+ _course * (4.75 + f.x + 1.55 * t + .18 * sin(angle * 1.4))
					+ right * (f.y + 1.3 - 1.43 * t + .4 * sin(angle))
				)
				var rate := 1.6 / duration
				bearing = (
					_course * (1.55 + .18 * 1.4 * rate * cos(angle * 1.4))
					+ right * (-1.43 + .4 * rate * cos(angle))
				)
				var peak := .93 + .15 * cos(i * 3.0)
				lift = -.19 + leap * peak
				var vertical := peak * PI / duration * cos(PI * fposmod(cycle, 1.0))
				pitch = atan2(vertical, bearing.length())
				roll = .35 * sin(angle * 2.1)
				item.set_instance_shader_parameter(&"motion", Vector2(age, glide))
				item.visible = cycle > 0 and cycle < 2
				if not item.visible:
					continue
		var height := 0.0
		var opacity := alpha
		if species != &"gull":
			var depth := water.shore_distance(p)
			if species == &"fish":
				opacity *= smoothstep(.5, 1., depth) * smoothstep(1.38, 2., p.distance_to(center))
				item.visible = opacity > 0.
			else:
				item.visible = depth > size * 0.57 and p.distance_squared_to(center) > 1.9
				if not item.visible:
					continue
			height = _sea_height(water, p, depth)
		item.position = Vector3(p.x, height + lift, p.y)
		item.rotation = Vector3(0, -bearing.angle(), pitch)
		item.rotate_object_local(Vector3.RIGHT, roll)
		item.scale = Vector3.ONE * size
		item.transparency = 1 - opacity
		if species == &"whale" or species == &"fish":
			_waterline(item, height, lift, bearing)
		for child: Node in item.get_children():
			(child as MeshInstance3D).transparency = 1 - opacity


## 横穿航路的浅弧。s 是沿横轴游过的格数，船只在初遇时决定这两根坐标轴。
func _dolphin_point(s: float, lane: float) -> Vector2:
	return _origin + _crossing * s + _course * (CROSSING_DISTANCE + lane + .08 * s - .048 * s * s)


func _tangent(s: float) -> Vector2:
	return _crossing + _course * (.08 - .096 * s)


func _swim(
	i: int, item: MeshInstance3D, center: Vector2, water: Hd2dSeaSurface, alpha: float
) -> void:
	var path: Vector4 = POD[i]
	var speed := 1.92 - .045 * i
	var s := (elapsed - 2.59) * speed - .46 * i
	var p := _dolphin_point(s, path.x)
	var velocity := speed * _tangent(s)
	# 空中按恒定重力抛物线跃出，水下继续前游。两段在水线处高度、垂直速度都连续。
	var phase := fposmod(elapsed - path.y, path.w)
	var upward := 1.94 - .13 * i
	var lift: float
	var vertical: float
	var airborne := phase < path.z
	if airborne:
		lift = upward * phase * (1. - phase / path.z)
		vertical = upward * (1. - 2. * phase / path.z)
	else:
		var duration := path.w - path.z
		var angle := PI * (phase - path.z) / duration
		lift = -upward * duration / PI * sin(angle)
		vertical = -upward * cos(angle)
	var depth := water.shore_distance(p)
	var size := .97 - i * .055
	item.position = Vector3(p.x, _sea_height(water, p, depth) + lift, p.y)
	item.rotation = Vector3(0., -velocity.angle(), atan2(vertical, velocity.length()))
	item.scale = Vector3.ONE * size
	# 靠岸或与船相遇时只压低可见度，水下路线和时钟不断。
	var clearance := smoothstep(.6, 1.25, depth) * smoothstep(1.38, 2., p.distance_to(center))
	item.visible = clearance > 0.
	item.transparency = 1. - alpha * clearance
	if not item.visible:
		return
	item.set_instance_shader_parameter(&"stroke", Vector2(elapsed - path.y, maxf(lift, 0.)))
	# 水圈留在破水点，随浪抬落、向外扩散，不随海豚一起平移或俯仰。
	var foam := item.get_child(0) as MeshInstance3D
	var age := phase if airborne else phase - path.z
	if elapsed < path.y or age >= .56:
		foam.hide()
		return
	var contact := s - speed * age
	var hit := _dolphin_point(contact, path.x)
	var shore := water.shore_distance(hit)
	foam.visible = shore > .75
	if not foam.visible:
		return
	var radius := .23 + .67 * age
	var level := Basis(Vector3.UP, -_tangent(contact).angle()).scaled_local(
		Vector3(radius, 1., .72 * radius)
	)
	var surface := Vector3(hit.x, _sea_height(water, hit, shore) + .05, hit.y)
	foam.transform = item.transform.affine_inverse() * Transform3D(level, surface)
	var strength := (.69 if airborne else 1.) * (1. - smoothstep(.04, .56, age))
	foam.set_instance_shader_parameter(&"wash", Vector3(age, strength, 0.))
	foam.transparency = item.transparency


static func _sea_height(water: Hd2dSeaSurface, p: Vector2, depth: float) -> float:
	return (
		(water.swell.at(p).z + water.swell.amp_sum * Hd2dSeaSurface.SWELL_REST)
		* smoothstep(.4, 2.5, depth)
	)


func _waterline(item: MeshInstance3D, height: float, lift: float, bearing: Vector2) -> void:
	var whale := species == &"whale"
	var foam := item.get_child(1 if whale else 0) as MeshInstance3D
	var strength := 1.0 - smoothstep(.09, .32, absf(lift))
	if whale:
		strength = .76 * smoothstep(.14, .75, elapsed) * (1.0 - smoothstep(4.62, 5.56, elapsed))
	foam.visible = strength > .01
	var level := Basis(Vector3.UP, -bearing.angle())
	var inv := item.transform.affine_inverse()
	if foam.visible:
		var radius := Vector3(1.92, 1, .74) if whale else Vector3(.47, 1, .29)
		var surface := Vector3(item.position.x, height + .062, item.position.z)
		if whale:
			var shift := (
				.58 * (1.0 - smoothstep(.42, 1.5, elapsed)) - .96 * smoothstep(3.43, 4.78, elapsed)
			)
			surface += level.x * shift
			radius.x *= 1.0 - .49 * smoothstep(3.65, 4.86, elapsed)
		foam.transform = inv * Transform3D(level.scaled_local(radius), surface)
		foam.set_instance_shader_parameter(&"wash", Vector3(elapsed, strength, float(whale)))
	if whale:
		var jet := item.get_child(0) as MeshInstance3D
		jet.visible = elapsed > 1.19 and elapsed < 3.6
		if jet.visible:
			jet.transform = Transform3D(inv.basis * level, Vector3(.262, .118, 0))
			jet.set_instance_shader_parameter(&"breath", elapsed - 1.19)


static func _safe_dir(dir: Vector2, fallback: Vector2) -> Vector2:
	if dir.length_squared() > 1e-8:
		return dir.normalized()
	return fallback.normalized() if fallback.length_squared() > 1e-8 else Vector2.RIGHT


func _plume() -> ArrayMesh:
	var pts := PackedVector3Array()
	var uv := PackedVector2Array()
	for i: int in 128:
		for corner: Vector2 in [
			Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.ZERO, Vector2.ONE, Vector2.DOWN
		]:
			pts.append(Vector3(float(i) / 128.0, 0, 0))
			uv.append(corner)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = pts
	arrays[Mesh.ARRAY_TEX_UV] = uv
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = BREATH
	mesh.surface_set_material(0, mat)
	return mesh
