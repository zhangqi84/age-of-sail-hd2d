class_name Hd2dCityPalaceGate
extends RefCounted
## 王宫正门（RC-457，用户 12-06：“皇宫的大门不应该是一个黑洞”；主导 r14：门扇直接填满石拱龛）。
##
## gate.leaves 写了的门楼：门洞不再是“方洞＋洞底小门贴花”，石拱龛本身就是门框，门扇是一块拱顶面片，
## 下段是 open 给的方形（宽＝门洞宽，高＝open_height），上段是与拱龛同心的半圆（半径＝半宽），贴在门楼正面。
## gate.point 大于 0 时上段是双心尖拱（伊斯坦布尔）：两段圆弧圆心在拱脚线上、离中线 point×半宽，半径（1＋point）×半宽；
## 拱龛按同样的尖拱画（Hd2dCityCastleExtras.arch），门扇贴图也是同样的尖拱（美术 islamic palace_gate_leaves）。
## 门扇贴图取 leaves.art（本区 decal；leaves.from 写了区名时取那个区的）；没有时借 castle.art_from 的 castle_gate（北欧城堡门），
## 按 leaves.borrow_uv 只取门扇那一块（去掉贴图自带的白石框）。
## 进门触发与走格不归这里管，只是画面。

## 门扇贴在墙面前多远（米），压在拱龛券边后面、墙面前面。
const LEAVES_GAP: float = 0.02
## 门扇半圆分多少竖条。
const LEAVES_SLICES: int = 32
## 门槛：两侧宽出、厚、伸出门洞（米）。
const SILL: Vector3 = Vector3(0.2, 0.1, 0.3)


## 城堡贴图：castle.art_from 指定这张借别区的（{"castle_gate": "north_europe"}，castle_art 为假也借）；
## 没指定时取本区的，castle_art 为假时不取。
static func castle_art(
	geometry: Hd2dCityGeometry, castle: Dictionary, kind: String, key: String
) -> Texture2D:
	var borrow: String = Hd2dSceneDesc.text(Hd2dSceneDesc.section(castle, "art_from"), key, "")
	if not borrow.is_empty():
		return Hd2dCityArt.texture(geometry, StringName("hd2d:city:%s:%s:%s" % [borrow, kind, key]))
	if not Hd2dSceneDesc.flag(castle, "castle_art", true):
		return null
	return geometry.art_texture(kind, key)


## UX-052：普通屋面不受城堡专用图开关限制。指定借图时沿用城堡解析，none 仍表示纯色。
static func slate_art(geometry: Hd2dCityGeometry, castle: Dictionary) -> Texture2D:
	var key: String = Hd2dSceneDesc.text(castle, "slate", "roof_b")
	if key == "none":
		return null
	if not Hd2dSceneDesc.text(Hd2dSceneDesc.section(castle, "art_from"), key, "").is_empty():
		return castle_art(geometry, castle, "mat", key)
	return geometry.art_texture("mat", key)


## 往 kit 里放门扇要用的项：leaves（网格数组）、leaves_tex、leaves_uv（Rect2，0–1）、leaves_spring（拱脚在 uv
## 里的纵坐标，0–1）；没写 leaves 或取不到贴图时 leaves_tex 为空。顺带把门框半宽登记给挂牌（挂到拱龛外）。
static func prepare(kit: Dictionary, geometry: Hd2dCityGeometry, castle: Dictionary) -> void:
	kit["leaves"] = Hd2dCityCastle._arrays()
	kit["leaves_tex"] = null
	kit["leaves_point"] = 0.0
	var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
	var leaves: Dictionary = Hd2dSceneDesc.section(gate, "leaves")
	if leaves.is_empty():
		return
	var art: String = Hd2dSceneDesc.text(leaves, "art", "")
	var region: String = Hd2dSceneDesc.text(leaves, "from", "")
	var image: Texture2D = null
	if not art.is_empty():
		image = (
			geometry.art_texture("decal", art)
			if region.is_empty()
			else Hd2dCityArt.texture(geometry, StringName("hd2d:city:%s:decal:%s" % [region, art]))
		)
	var pixels: PackedFloat64Array = _numbers(leaves, "uv")
	if image == null:
		image = castle_art(geometry, castle, "decal", "castle_gate")
		pixels = _numbers(leaves, "borrow_uv")
	if image == null:
		return
	var size: Vector2 = image.get_size()
	# uv 写 [x0, y0, x1, y1, 拱脚 y]（像素）；没写时整张，拱脚按半圆推算。
	var box: Rect2 = Rect2(Vector2.ZERO, size)
	var spring: float = -1.0
	if pixels.size() >= 5:
		box = Rect2(pixels[0], pixels[1], pixels[2] - pixels[0], pixels[3] - pixels[1])
		spring = pixels[4]
	if spring < 0.0:
		spring = box.position.y + box.size.x * 0.5
	kit["leaves_tex"] = image
	kit["leaves_uv"] = Rect2(box.position / size, box.size / size)
	kit["leaves_spring"] = spring / size.y
	kit["leaves_point"] = Hd2dSceneDesc.number(gate, "point", 0.0)
	_register_halves(geometry, gate)


## 有门扇时画门扇面片并返回真：at.x 门洞中线，at.y 拱脚高（门洞方形部分的高），at.z 门楼正面 z；width 门洞宽。
static func leaves(kit: Dictionary, at: Vector3, width: float) -> bool:
	var image: Texture2D = kit.get("leaves_tex")
	if image == null:
		return false
	var box: Rect2 = kit["leaves_uv"]
	var spring_v: float = kit["leaves_spring"]
	var arrays: Dictionary = kit["leaves"]
	var vertices: PackedVector3Array = arrays["vertices"]
	var normals: PackedVector3Array = arrays["normals"]
	var uvs: PackedVector2Array = arrays["uvs"]
	var indices: PackedInt32Array = arrays["indices"]
	if not Hd2dMeshCheck.span_ok(width * 0.5, at.y, "王宫门扇"):
		return false
	var radius: float = width * 0.5
	var point: float = kit.get("leaves_point", 0.0)
	var apex: float = rise(0.0, radius, point)
	var z: float = at.z + LEAVES_GAP
	for index: int in LEAVES_SLICES:
		var share: Array[float] = [float(index) / LEAVES_SLICES, float(index + 1) / LEAVES_SLICES]
		var first: int = vertices.size()
		# 每条竖条四个高度：地面、拱脚、拱顶（两侧各一个）；下段方形、上段半圆分开映射 uv。
		for side: float in share:
			var u: float = box.position.x + box.size.x * side
			var offset: float = (side - 0.5) * width
			var height: float = rise(offset, radius, point)
			var top_v: float = spring_v - (spring_v - box.position.y) * height / apex
			for row: Vector2 in [
				Vector2(0.0, box.end.y), Vector2(at.y, spring_v), Vector2(at.y + height, top_v)
			]:
				vertices.append(Vector3(at.x + offset, row.x, z))
				normals.append(Vector3.BACK)
				uvs.append(Vector2(u, row.y))
		for band: int in 2:
			var a: int = first + band
			var b: int = first + 3 + band
			# 顺时针为正面（Godot），从南面看过去可见。
			indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
	return true


## 拱线在拱脚以上的高度：offset 离中线（米），half 半宽；point 为 0 是半圆，大于 0 是双心尖拱（见文件头）。
static func rise(offset: float, half: float, point: float) -> float:
	var shift: float = point * half
	var reach: float = absf(offset) + shift
	var radius: float = half + shift
	return sqrt(maxf(radius * radius - reach * reach, 0.0))


## 门扇网格节点（没有门扇时不出）。
static func node(geometry: Hd2dCityGeometry, kit: Dictionary) -> MeshInstance3D:
	var image: Texture2D = kit.get("leaves_tex")
	var round: Dictionary = kit.get("leaves", {})
	var vertices: PackedVector3Array = round.get("vertices", PackedVector3Array())
	if image == null or vertices.is_empty():
		return null
	var normals: PackedVector3Array = round["normals"]
	var uvs: PackedVector2Array = round["uvs"]
	var indices: PackedInt32Array = round["indices"]
	if not Hd2dMeshCheck.arrays_ok(vertices, normals, uvs, indices, "Castle_gate_leaves"):
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = round["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = round["uvs"]
	arrays[Mesh.ARRAY_INDEX] = round["indices"]
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var leaf: MeshInstance3D = MeshInstance3D.new()
	leaf.name = "Castle_gate_leaves"
	leaf.mesh = mesh
	leaf.material_override = geometry._surface_material(Color.WHITE, image, true, true, null)
	leaf.set_meta(&"chunk", "castle")
	return leaf


## 门槛：gate.sill 为真时在门脚下铺一条石门槛，伸出门楼正面 SILL.z 米、两侧各宽出 SILL.x 米。
## span：x 门洞中线，y 门扇所在 z，z 门楼正面 z；width 门洞宽（米）。
static func sill(kit: Dictionary, gate: Dictionary, span: Vector3, width: float) -> void:
	if not Hd2dSceneDesc.flag(gate, "sill", false):
		return
	var depth: float = span.z - span.y + SILL.z
	Hd2dCityCastle._box(
		Hd2dCityCastle._b(kit, "cap"),
		Vector3(span.x, SILL.y * 0.5, span.y + depth * 0.5),
		Vector3(width + SILL.x * 2.0, SILL.y, depth)
	)


## 挂牌挂到拱龛外（主导 r14：挂牌不压门扇中缝）：门楼矩形里每格都登记门框半宽（拱龛外径加该格到门洞中线的距离），
## Hd2dCitySigns 按门位往南 1–3 行查到就把挂牌挪到门框外。
static func _register_halves(geometry: Hd2dCityGeometry, gate: Dictionary) -> void:
	var size: float = geometry.cell_size
	var area: Rect2 = Hd2dCityCastle._meters(Hd2dCityCastle._rect(gate, "rect"), size)
	var span: PackedFloat64Array = _numbers(gate, "open")
	if span.size() < 2:
		return
	var middle: float = (span[0] + span[1]) * 0.5 * size
	var inner: float = Hd2dSceneDesc.number(gate, "niche_inner", (span[1] - span[0]) * size * 0.5)
	var outer: float = inner + Hd2dCityCastleExtras.ARCH.x
	for row: int in range(int(area.position.y / size), ceili(area.end.y / size) + 4):
		for column: int in range(int(area.position.x / size), ceili(area.end.x / size)):
			var half: float = outer + absf(middle - (column + 1.0) * size)
			var key: Vector2i = Vector2i(column, row)
			var known: float = geometry.gate_halves.get(key, 0.0)
			geometry.gate_halves[key] = maxf(known, half)


static func _numbers(source: Dictionary, key: String) -> PackedFloat64Array:
	var found: Variant = source.get(key, [])
	var list: Array = found if found is Array else []
	var result: PackedFloat64Array = PackedFloat64Array()
	for value: Variant in list:
		var number: float = value if value is float or value is int else 0.0
		result.append(number)
	return result
