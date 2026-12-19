# 航行专用。现有 canvas 合并多帆，没有逐帆的桁端约束，宝船又用 linen，
# 无法保证鼓胀后仍贴合索具，因此保留原帆。旗根、其他国别旗均来自船模原面。
class_name WindPennant
extends MeshInstance3D

const CLOTH: Shader = preload("wind_pennant.gdshader")
const SEGMENTS: Array[int] = [6, 10, 16]
const FREQUENCY: Array[float] = [0.0, 1.3, 1.7, 3.0, 3.4, 5.5, 6.6, 8.0]
const TILT: Array[float] = [0.0, 35.0, 45.0, 75.0, 85.0, 95.0, 97.0, 100.0]
const EXTENT: Array[float] = [0.32, 0.51, 0.58, 0.77, 0.86, 0.96, 1.0, 1.0]


## 每个航行视图一个风场。同色船共用材质，转船不转风，换速不重置波相位。
class Wind:
	extends RefCounted
	var tier: int = Hd2dSeaQuality.HIGH
	var angle: float = 0.0
	var level: float = 0.0
	var phase: float = 0.0
	var _target: Vector2i = Vector2i(-1, -1)
	var _from: Vector2
	var _elapsed: float = 0.0
	var _paints: Dictionary[Color, ShaderMaterial] = {}
	var _damping: float = 1.0

	func sync(
		voyage: VoyageControl, water: Hd2dSeaSurface, fleets: Hd2dSeaFleetLayer, focus: Vector2i
	) -> void:
		set_weather(voyage.wind_direction, voyage.wind_speed)
		if water != null:
			water.set_current(voyage.current_direction, voyage.current_speed)
		fleets.focus_cell = focus
		fleets.wind = self if tier > Hd2dSeaQuality.LOW else null

	func set_weather(direction: int, speed: int) -> void:
		var valid: bool = direction >= 0 and direction < 8
		var next := Vector2i(direction if valid else 0, clampi(speed, 0, 7) if valid else 0)
		if next == _target:
			return
		if _target.y < 0:
			level = next.y
		if _target.y < 0 or level == 0.0:
			angle = next.x * PI / 4.0
		_from = Vector2(angle, level)
		_elapsed = 0.0
		_target = next
		advance(0.0)

	func advance(delta: float) -> void:
		if _target.y < 0:
			return
		_elapsed += delta
		angle = lerp_angle(_from.x, _target.x * PI / 4.0, minf(_elapsed / 0.2, 1.0))
		level = lerpf(_from.y, _target.y, minf(_elapsed / 0.25, 1.0))
		_damping = move_toward(_damping, 0.6 if delta > 0.04 else 1.0, delta * 2.0)
		phase = fposmod(phase + delta * _sample(FREQUENCY) * _damping, 1.0)
		for paint: ShaderMaterial in _paints.values():
			_apply(paint)

	func paint_for(color: Color) -> ShaderMaterial:
		if not _paints.has(color):
			var paint := ShaderMaterial.new()
			paint.shader = CLOTH
			paint.set_shader_parameter(&"flag_color", color)
			_apply(paint)
			_paints[color] = paint
		return _paints[color]

	func _sample(table: Array[float]) -> float:
		return lerpf(table[floori(level)], table[ceili(level)], fposmod(level, 1.0))

	func _apply(paint: ShaderMaterial) -> void:
		paint.set_shader_parameter(&"wind_dir", Vector2.UP.rotated(angle))
		paint.set_shader_parameter(&"wind_strength", level / 7.0)
		paint.set_shader_parameter(
			&"shape", Vector4(deg_to_rad(_sample(TILT)), _sample(EXTENT), phase, _damping)
		)
		paint.set_shader_parameter(&"flutter", tier == Hd2dSeaQuality.HIGH)


class Rig:
	extends RefCounted
	var surface: int = -1
	var root: Vector3
	var others: ArrayMesh
	var pieces: int = 0


static var _rigs: Dictionary[Mesh, Rig] = {}
static var _strips: Dictionary[int, ArrayMesh] = {}
static var _hidden: StandardMaterial3D
var _source: MeshInstance3D
var _surface: int
var _original: Material


static func mount(
	model: Node3D, wind: Wind, color: Color, override_point: Vector3 = Vector3.INF
) -> WindPennant:
	var nodes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		nodes.push_front(model)
	for node: MeshInstance3D in nodes:
		if node.mesh == null:
			continue
		var rig: Rig = inspect(node.mesh)
		if rig.surface < 0:
			continue
		var flag := WindPennant.new()
		flag.name = "WindPennant"
		flag.position = override_point if override_point.is_finite() else rig.root
		flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flag.custom_aabb = AABB(-Vector3.ONE * 0.35, Vector3.ONE * 0.7)
		flag.mesh = strip(wind.tier)
		flag.material_override = wind.paint_for(color)
		flag._source = node
		flag._surface = rig.surface
		flag._original = node.get_surface_override_material(rig.surface)
		if rig.others != null:
			var rest := MeshInstance3D.new()
			rest.mesh = rig.others
			rest.material_override = node.get_active_material(rig.surface)
			flag.add_child(rest)
			rest.position = -flag.position
		node.add_child(flag)
		if _hidden == null:
			_hidden = StandardMaterial3D.new()
			_hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			_hidden.albedo_color = Color.TRANSPARENT
		node.set_surface_override_material(rig.surface, _hidden)
		return flag
	return null


func unmount() -> void:
	_source.set_surface_override_material(_surface, _original)
	_source.remove_child(self)


static func strip(tier: int) -> ArrayMesh:
	if not _strips.has(tier):
		var count: int = SEGMENTS[tier]
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i: int in count:
			for corner: int in [0, 1, 2, 2, 1, 3]:
				var uv := Vector2(float(i + (corner & 1)) / count, corner >> 1)
				tool.set_uv(uv)
				tool.add_vertex(Vector3(uv.x, uv.y, 0.0))
		_strips[tier] = tool.commit()
	return _strips[tier]


static func inspect(source: Mesh) -> Rig:
	if _rigs.has(source):
		return _rigs[source]
	var rig := Rig.new()
	_rigs[source] = rig
	var spars := PackedVector3Array()
	var surface: int = -1
	for i: int in source.get_surface_count():
		var mat: Material = source.surface_get_material(i)
		if mat == null:
			continue
		if mat.resource_name == "flag":
			surface = i
		elif mat.resource_name in ["spar", "bamboo", "oak"]:
			var poles: PackedVector3Array = ModelCpuData.surface_arrays(source, i)[
				Mesh.ARRAY_VERTEX
			]
			spars.append_array(poles)
	if surface < 0:
		return rig
	var arrays: Array = ModelCpuData.surface_arrays(source, surface).duplicate()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if indices.is_empty():
		indices = PackedInt32Array(range(points.size()))
	var groups: Dictionary = _islands(points, indices)
	rig.pieces = groups.size()
	var highest: float = -INF
	var chosen: int = -1
	for key: int in groups:
		var group: PackedInt32Array = groups[key]
		for index: int in group:
			if points[index].y > highest:
				highest = points[index].y
				chosen = key
	if chosen < 0 or spars.is_empty():
		return rig
	# 在最高一片上沿找离桅杆最近的顶点。坐标留在网格局部系，继承整条父变换链。
	var nearest: float = INF
	var keep := PackedInt32Array()
	for key: int in groups:
		if key != chosen:
			var other: PackedInt32Array = groups[key]
			keep.append_array(other)
			continue
		for index: int in groups[key]:
			var vertex: Vector3 = points[index]
			if vertex.y < highest - 0.008:
				continue
			for tip: Vector3 in spars:
				var d: float = vertex.distance_squared_to(tip)
				if d < nearest:
					nearest = d
					rig.root = vertex
	if not keep.is_empty():
		arrays[Mesh.ARRAY_INDEX] = keep
		rig.others = ArrayMesh.new()
		rig.others.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	rig.surface = surface
	return rig


## 按位置焊接 UV 断缝，合并共享任一顶点的三角形。保留原始索引与所有贴图属性。
static func _islands(points: PackedVector3Array, indices: PackedInt32Array) -> Dictionary:
	var ids: Dictionary[Vector3i, int] = {}
	var roots := PackedInt32Array()
	for p: Vector3 in points:
		var cell := Vector3i((p * 10000.0).round())
		if not ids.has(cell):
			ids[cell] = roots.size()
		roots.append(ids[cell])
	for i: int in range(0, indices.size(), 3):
		var root: int = roots[indices[i]]
		for j: int in [1, 2]:
			var other: int = roots[indices[i + j]]
			if other != root:
				for v: int in roots.size():
					if roots[v] == other:
						roots[v] = root
	var groups: Dictionary = {}
	for index: int in indices:
		var key: int = roots[index]
		var group: PackedInt32Array = groups.get(key, PackedInt32Array())
		group.append(index)
		groups[key] = group
	return groups
