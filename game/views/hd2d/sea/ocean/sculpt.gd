# 海洋模型用的截面放样。每个可动部件只有一个网格表面，不为鳍、羽毛等细节建节点。
extends RefCounted

var vertices := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()


func face(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var normal: Vector3 = (c - a).cross(b - a).normalized()
	for v: Vector3 in [a, b, c]:
		vertices.append(v)
		normals.append(normal)
		colors.append(col.srgb_to_linear())


func panel(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	face(a, b, c, col)
	face(a, c, d, col)


## 逐段平行移动截面的朝向，半径收至小值时封口。
func tube(
	path: Array[Vector3],
	radii: Array[float],
	col: Color,
	sides: int = 7,
	flat: float = 1.0,
	belly: Color = Color.TRANSPARENT
) -> void:
	var prev := PackedVector3Array()
	var u := Vector3.UP
	for i: int in path.size():
		var p: Vector3 = path[i]
		var t: Vector3 = (path[mini(i + 1, path.size() - 1)]) - path[maxi(0, i - 1)]
		t = t.normalized()
		if absf(u.dot(t)) > 0.99:
			u = Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.BACK
		var v: Vector3 = t.cross(u).normalized()
		u = v.cross(t)
		var ring := PackedVector3Array()
		for j: int in sides:
			var a: float = TAU * j / sides
			ring.append(p + (u * flat * cos(a) + v * sin(a)) * radii[i])
		for j: int in sides:
			var k: int = (j + 1) % sides
			if i > 0:
				var shade: Color = (
					belly if belly.a > 0.0 and cos(TAU * (j + 0.5) / sides) < -0.45 else col
				)
				panel(prev[j], ring[j], ring[k], prev[k], shade)
			if i == 0:
				face(p, ring[j], ring[k], col)
			elif i == path.size() - 1:
				face(p, ring[k], ring[j], col)
		prev = ring


func oval(p: Vector3, r: Vector3, c: Color, n: int = 8) -> void:
	var path: Array[Vector3] = []
	var widths: Array[float] = []
	for i: int in 7:
		var a: float = PI * (float(i) / 6.0 - 0.5)
		path.append(p + Vector3.RIGHT * sin(a) * r.x)
		widths.append(maxf(0.001, cos(a) * r.z))
	tube(path, widths, c, n, r.y / r.z)


func finish() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.64
	mesh.surface_set_material(0, mat)
	return mesh
