# 座头鲸和飞鱼。沿脊柱与各片鳍的截面建一次索引网格，顶点着色器负责游动。
extends RefCounted

enum Part { BODY, FLUKE, FLIPPER, WING, FIN, DETAIL }
const SKIN = preload("pelagic.gdshader")
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _parts := PackedVector2Array()
var _indices := PackedInt32Array()
var _whale := false


func whale() -> ArrayMesh:
	_whale = true
	# 横剖面由尾柄向吻端排列。分别控制背线、腹线和半宽，吻端低而宽。
	_body(
		[
			Vector4(-.435, 0, 0, 0),
			Vector4(-.426, .012, -.018, .009),
			Vector4(-.405, .022, -.03, .021),
			Vector4(-.36, .032, -.041, .025),
			Vector4(-.31, .043, -.05, .03),
			Vector4(-.26, .056, -.056, .043),
			Vector4(-.19, .076, -.063, .061),
			Vector4(-.13, .096, -.071, .078),
			Vector4(-.075, .105, -.08, .093),
			Vector4(.005, .119, -.092, .11),
			Vector4(.08, .128, -.099, .119),
			Vector4(.145, .129, -.102, .123),
			Vector4(.208, .126, -.1, .121),
			Vector4(.252, .119, -.097, .114),
			Vector4(.276, .112, -.093, .113),
			Vector4(.306, .093, -.087, .111),
			Vector4(.348, .078, -.076, .107),
			Vector4(.392, .07, -.063, .098),
			Vector4(.443, .063, -.043, .082),
			Vector4(.474, .056, -.029, .062),
			Vector4(.494, .048, -.012, .037),
			Vector4(.503, .037, .005, .015),
			Vector4(.505, .023, .023, 0)
		],
		28
	)
	# 低背隆起上的小镰状背鳍。
	_fin(
		[
			Vector4(-.148, .076, 0, .072),
			Vector4(-.15, .099, 0, .04),
			Vector4(-.158, .12, 0, .019),
			Vector4(-.172, .134, 0, .009),
			Vector4(-.185, .143, 0, 0)
		],
		Part.FIN,
		0,
		Color("344f66")
	)
	for side: float in [-1.0, 1.0]:
		# 两叶独立的弯尾，叶尖后掠、中央留缺口。
		_fin(
			[
				Vector4(-.416, 0, 0, .032),
				Vector4(-.428, .001, .021, .044),
				Vector4(-.433, .005, .046, .059),
				Vector4(-.443, .012, .074, .061),
				Vector4(-.453, .021, .106, .055),
				Vector4(-.463, .031, .136, .048),
				Vector4(-.481, .037, .166, .037),
				Vector4(-.496, .041, .19, .024),
				Vector4(-.521, .039, .213, .012),
				Vector4(-.542, .034, .228, 0)
			],
			Part.FLUKE,
			side,
			Color("385875")
		)
		_fin(
			[
				Vector4(.145, .006, .091, .044),
				Vector4(.124, .004, .135, .046),
				Vector4(.098, .008, .17, .04),
				Vector4(.064, .012, .205, .044),
				Vector4(.031, .011, .237, .041),
				Vector4(-.004, .008, .268, .044),
				Vector4(-.041, .005, .299, .038),
				Vector4(-.081, .005, .329, .036),
				Vector4(-.116, .009, .353, .025),
				Vector4(-.149, .014, .367, .014),
				Vector4(-.18, .024, .376, 0)
			],
			Part.FLIPPER,
			side,
			Color("c2dcd9")
		)
		_spot(Vector3(.262, .115, .012 * side), Vector3(.018, .006, .006), Color("0d202b"))
		_spot(Vector3(.246, .007, .113 * side), Vector3(.019, .014, .007), Color("75929b"))
		_spot(Vector3(.248, .009, .117 * side), Vector3(.011, .01, .006), Color("081422"))
		for i: int in 5:
			var u := i / 4.0
			_spot(
				Vector3(.323 + .149 * u, .071 - .027 * u, (.071 - .031 * u) * side),
				Vector3(.009, .008, .008),
				Color("748f9b")
			)
	return _finish()


func flying_fish() -> ArrayMesh:
	_body(
		[
			Vector4(-.394, 0, 0, 0),
			Vector4(-.376, .019, -.019, .012),
			Vector4(-.31, .035, -.034, .025),
			Vector4(-.205, .057, -.054, .039),
			Vector4(-.09, .081, -.072, .058),
			Vector4(.047, .103, -.095, .083),
			Vector4(.181, .112, -.103, .099),
			Vector4(.276, .106, -.096, .096),
			Vector4(.339, .092, -.08, .085),
			Vector4(.394, .063, -.058, .067),
			Vector4(.459, .029, -.026, .036),
			Vector4(.481, .008, .004, 0)
		],
		16
	)
	for side: float in [-1.0, 1.0]:
		# 两对展开的鳍膜。前缘拱起，末端向尾部收拢。
		_fin(
			[
				Vector4(.144, .006, .061, .071),
				Vector4(.091, .029, .137, .116),
				Vector4(.018, .06, .212, .144),
				Vector4(-.065, .078, .294, .158),
				Vector4(-.135, .089, .367, .154),
				Vector4(-.209, .098, .432, .13),
				Vector4(-.284, .102, .491, .089),
				Vector4(-.355, .099, .527, .045),
				Vector4(-.428, .087, .544, 0)
			],
			Part.WING,
			side,
			Color("57c4db")
		)
		_fin(
			[
				Vector4(-.121, -.03, .033, .035),
				Vector4(-.193, -.019, .117, .069),
				Vector4(-.264, -.011, .18, .053),
				Vector4(-.352, .005, .233, 0)
			],
			Part.WING,
			side,
			Color("8acede")
		)
		_spot(Vector3(.322, .033, .073 * side), Vector3(.047, .046, .024), Color("fbd973"))
		_spot(Vector3(.323, .036, .081 * side), Vector3(.035, .036, .023), Color("061526"))
		_spot(Vector3(.337, .052, .094 * side), Vector3(.011, .011, .01), Color.WHITE)
	# 下叶较长的垂直叉尾。
	_fin(
		[
			Vector4(-.596, -.223, 0, 0),
			Vector4(-.538, -.154, 0, .038),
			Vector4(-.462, -.075, 0, .057),
			Vector4(-.399, 0, 0, .06),
			Vector4(-.444, .061, 0, .059),
			Vector4(-.494, .121, 0, .04),
			Vector4(-.536, .157, 0, 0)
		],
		Part.FIN,
		0,
		Color("ed9d31")
	)
	_fin(
		[Vector4(-.179, .044, 0, .092), Vector4(-.176, .097, 0, .049), Vector4(-.204, .134, 0, 0)],
		Part.FIN,
		0,
		Color("206697")
	)
	return _finish()


func _body(profiles: Array[Vector4], n: int) -> void:
	for i: int in profiles.size():
		var p := profiles[i]
		for j: int in n:
			var a := TAU * j / n
			var v := Vector3(p.x, lerpf(p.z, p.y, .5 + .5 * cos(a)), p.w * sin(a))
			_point(v, Vector2(cos(a), sin(a)), Part.BODY, Color.WHITE)
	_join(profiles.size(), n)


func _fin(path: Array[Vector4], part: Part, side: float, color: Color) -> void:
	var n := 12
	for i: int in path.size():
		var p := path[i]
		var u := float(i) / (path.size() - 1)
		for j: int in n:
			var a := TAU * j / n
			var chord := sin(a) if side == 0 else -side * sin(a)
			var v := Vector3(p.x + chord * p.w, p.y, p.z * side)
			if part == Part.FLIPPER:
				v.x += .008 * sin(u * PI * 7.0) * smoothstep(.15, 1.0, chord)
			if part == Part.FLUKE:
				v.x += .006 * sin(u * PI * 6.0) * smoothstep(.15, 1.0, -chord)
			if side == 0:
				v.z += p.w * .24 * cos(a)
			else:
				v.y += p.w * (.11 if part == Part.WING else .29) * cos(a)
				v.y += p.w * .16 * chord
				if part == Part.WING:
					v.y += .052 * u * u + p.w * .11 * (1.0 - chord * chord)
			_point(v, Vector2(u, chord), part, color)
	_join(path.size(), n)


func _spot(pos: Vector3, r: Vector3, color: Color) -> void:
	for i: int in 5:
		var a := PI * (i / 4.0 - .5)
		for j: int in 12:
			var b := TAU * j / 12
			_point(
				pos + r * Vector3(sin(a), cos(a) * cos(b), cos(a) * sin(b)),
				Vector2.ZERO,
				Part.DETAIL,
				color
			)
	_join(5, 12)


func _point(v: Vector3, uv: Vector2, part: Part, color: Color) -> void:
	_points.append(v)
	_colors.append(color.srgb_to_linear())
	_uv.append(uv)
	_parts.append(Vector2(part, float(_whale)))


# 相邻的经线与纬线给出平滑法线。端点收束时用内侧截面确定切线。
func _join(rows: int, n: int) -> void:
	var first := _points.size() - rows * n
	for i: int in rows:
		var ring := first + i * n
		for j: int in n:
			var k := ring + j
			var next := ring + (j + 1) % n
			var offset := n if i == 0 else (-n if i == rows - 1 else 0)
			var around := _points[next + offset] - _points[ring + (j + n - 1) % n + offset]
			var along := _points[k + (n if i < rows - 1 else 0)] - _points[k - (n if i > 0 else 0)]
			_normals.append(around.cross(along).normalized())
			if i < rows - 1:
				_indices.append_array(PackedInt32Array([k, k + n, next, next, k + n, next + n]))


func _finish() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _parts
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = SKIN
	mesh.surface_set_material(0, mat)
	return mesh
