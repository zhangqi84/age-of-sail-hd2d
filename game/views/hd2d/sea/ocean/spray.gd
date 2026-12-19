# 只在外海暴风期间显示，采样同一组波的浪峰。低档和岸边不绘制。
extends MeshInstance3D

const SPRAY = preload("spray.gdshader")
var material := ShaderMaterial.new()
var last_wind := Vector2.INF
var last_swell_version: int = -1


func _init() -> void:
	visible = false
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build() -> void:
	var triangles := PackedVector3Array()
	var corners := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1919
	for i: int in 1250:
		var p := Vector3(rng.randf() * 8, rng.randf(), rng.randf() * 8)
		for v: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, 1)]:
			triangles.append(p)
			corners.append(v)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = triangles
	arrays[Mesh.ARRAY_TEX_UV] = corners
	var batch := ArrayMesh.new()
	batch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	material.shader = SPRAY
	material_override = material
	mesh = batch
	custom_aabb = AABB(Vector3(-6, -1, -6), Vector3(12, 4, 12))


func ensure_mesh() -> void:
	if mesh == null:
		_build()


func step(surface: Hd2dSeaSurface, center: Vector2) -> void:
	var amount := 0.0
	if surface.kind == &"storm" and surface.tier != Hd2dSeaQuality.LOW:
		amount = smoothstep(4.6, 5.8, surface.shore_distance(center))
	visible = amount > 0.0
	if not visible:
		return
	if mesh == null:
		_build()
	if surface.wind_dir != last_wind or surface.swell.version != last_swell_version:
		last_wind = surface.wind_dir
		last_swell_version = surface.swell.version
		material.set_shader_parameter("wind", last_wind)
		material.set_shader_parameter("waves", surface.swell.uniform_array())
		material.set_shader_parameter("rest", surface.swell.amp_sum)
	position = Vector3(center.x, 0, center.y)
	material.set_shader_parameter("strength", amount)
	material.set_shader_parameter("clock", surface.time())
