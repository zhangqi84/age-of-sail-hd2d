# hd2d-city.md 第 9 节：分户建筑的双坡屋顶（Hd2dCityHouseMesh 调用，网格写进同一组缓冲）。
# 屋面 UV 以米计、顺坡（着色器 use_uv_tiling）；脊瓦与檐口立边并进屋面材质（B2 合并材质，2026-10-26）；
# 檐口挑出处贴一排筒瓦圆口 eave_row。
class_name Hd2dCityHouseRoof
extends RefCounted

const EPSILON: float = Hd2dCityHouseMesh.EPSILON
const GAP: float = Hd2dCityHouseMesh.GAP
## 檐口筒瓦圆口贴花键（hd2d:city:{区}:decal:eave_row）。
const EAVE_ROW: String = "eave_row"
## 屋檐底面、檐口立边的亮度。
const UNDER_SHADE: float = 0.42
const EDGE_SHADE: float = 0.5
## eave_row 贴图：一张横向 2 米、竖向 0.5 米；瓦口带中线在贴图自上而下 0.484 处。
const EAVE_ROW_METERS: Vector2 = Vector2(2.0, 0.5)
const EAVE_ROW_MIDDLE: float = 0.484
## 女儿墙厚（米）；墙顶一条石压顶（单独纯色，不延用墙面贴图），厚与两侧挑出。
const PARAPET_THICK: float = 0.18
const COPING_HEIGHT: float = 0.07
const COPING_OUT: float = 0.03
const COPING_COLOR: Color = Color("cfc4b2")
## 女儿墙的顶点色 alpha（与 hd2d_occluder_fade.gdshader 的 parapet 判断对应）：内侧面朝着掀顶盒里面，
## 不标记时被当成邻户的墙留下，掀顶后飘着一圈线（蒙巴萨试点）。
const PARAPET_ALPHA: float = 0.6

var _mesh: Hd2dCityHouseMesh
var _owner: Hd2dCityHouses
var _cell: float
var _thick: float
## 平顶露台一圈女儿墙的高（米，分户规则 parapet；0 为不加）。
var _parapet: float


func _init(mesh: Hd2dCityHouseMesh, owner: Hd2dCityHouses) -> void:
	_mesh = mesh
	_owner = owner
	_cell = owner.cell_meters
	_thick = owner.thick
	_parapet = Hd2dSceneDesc.number(owner.spec, "parapet", 0.0)


## 双坡屋顶：屋面按占地加挑檐分成若干列，让出凹口的列退到凹口底面，过屋脊处折开；
## 每块有上表面、底面与四周立边，屋脊上加脊瓦。四坡顶（House.hip）与清真寺圆顶另搭。
func build(house: Hd2dCityHouses.House) -> void:
	if house.kind == &"church" and _owner.mosque:
		Hd2dCityHouseMosque.new(_mesh, _owner).roof(house)
		return
	if house.kind == &"palace":
		Hd2dCityHouseMosque.new(_mesh, _owner).palace_domes(house)
	if Hd2dCityHouseNative.shaped(_owner, house):
		Hd2dCityHouseNative.roof(_mesh, house)
		return
	if house.hip:
		_hip(house)
		return
	var material: String = "roof:%s" % house.roof_key
	var edge: String = material
	var xa: float = house.x0 * _cell - house.overhang.x
	var xb: float = house.x1 * _cell + house.overhang.y
	var za: float = house.z0 * _cell - house.overhang.z
	var zb: float = house.z1 * _cell + house.overhang.w
	var back: float = (house.z1 - house.notch_depth) * _cell
	var stops: Array[float] = [xa, xb]
	for bite: int in house.bites:
		stops.append(bite * _cell)
		stops.append((bite + 2) * _cell)
	if not house.ridge_x:
		stops.append(house.ridge)
	stops = Hd2dCityHouseMesh.unique(stops)
	var ends: Array[float] = []
	for index: int in stops.size() - 1:
		var middle: float = (stops[index] + stops[index + 1]) * 0.5
		var end: float = zb
		for bite: int in house.bites:
			if middle > bite * _cell and middle < (bite + 2) * _cell:
				end = back
		ends.append(end)
	for index: int in ends.size():
		var left: float = stops[index]
		var right: float = stops[index + 1]
		var end: float = ends[index]
		if house.ridge_x and end > house.ridge:
			_roof_patch(house, material, Rect2(left, za, right - left, house.ridge - za))
			_roof_patch(house, material, Rect2(left, house.ridge, right - left, end - house.ridge))
		else:
			_roof_patch(house, material, Rect2(left, za, right - left, end - za))
		_fascia(house, edge, Vector2(left, za), Vector2(right, za), Vector3.FORWARD)
		_fascia(house, edge, Vector2(left, end), Vector2(right, end), Vector3.BACK)
		if house.ridge_x and house.overhang.z > EPSILON:
			_eave_row(house, Vector2(left, za), Vector2(right, za), Vector3.FORWARD)
		if house.ridge_x and end == zb and house.overhang.w > EPSILON:
			_eave_row(house, Vector2(left, end), Vector2(right, end), Vector3.BACK)
		var before: float = ends[index - 1] if index > 0 else za
		if before < end:
			_fascia(house, edge, Vector2(left, before), Vector2(left, end), Vector3.LEFT)
		var after: float = ends[index + 1] if index + 1 < ends.size() else za
		if after < end:
			_fascia(house, edge, Vector2(right, after), Vector2(right, end), Vector3.RIGHT)
	if not house.ridge_x and house.overhang.x > EPSILON:
		_eave_row(house, Vector2(xa, za), Vector2(xa, zb), Vector3.LEFT)
	if not house.ridge_x and house.overhang.y > EPSILON:
		_eave_row(house, Vector2(xb, za), Vector2(xb, zb), Vector3.RIGHT)
	var crest: Color = house.roof_tint * 0.8
	crest.a = 1.0
	var height: float = (
		house.eave
		+ (
			house.slope
			* ((house.wz1 - house.wz0) * 0.5 if house.ridge_x else (house.wx1 - house.wx0) * 0.5)
		)
	)
	var low: float = height + _thick - 0.05
	if house.ridge_x:
		_mesh.box(
			edge,
			Vector3(xa, low, house.ridge - 0.12),
			Vector3(xb, low + 0.15, house.ridge + 0.12),
			crest,
			true
		)
	else:
		var reach: float = zb
		for bite: int in house.bites:
			if house.ridge > bite * _cell and house.ridge < (bite + 2) * _cell:
				reach = back
		_mesh.box(
			edge,
			Vector3(house.ridge - 0.12, low, za),
			Vector3(house.ridge + 0.12, low + 0.15, reach),
			crest,
			true
		)


## 一块平面屋面（在屋脊一侧）：上表面高出下沿 roof_thickness，底面朝下。UV 以米计：u 沿屋脊方向，
## v 为从屋脊顺坡向下的坡面距离（贴图上方对着屋脊，瓦垄顺坡）。
func _roof_patch(house: Hd2dCityHouses.House, material: String, area: Rect2) -> void:
	if area.size.x < EPSILON or area.size.y < EPSILON:
		return
	var corners: Array[Vector2] = [
		area.position,
		Vector2(area.end.x, area.position.y),
		area.end,
		Vector2(area.position.x, area.end.y)
	]
	var center: Vector2 = area.get_center()
	var normal: Vector3
	if house.ridge_x:
		normal = Vector3(0, 1, -house.slope if center.y < house.ridge else house.slope)
	else:
		normal = Vector3(-house.slope if center.x < house.ridge else house.slope, 1, 0)
	normal = normal.normalized()
	var stretch: float = sqrt(1.0 + house.slope * house.slope)
	var top: PackedVector3Array = []
	var bottom: PackedVector3Array = []
	var coords: PackedVector2Array = []
	for corner: Vector2 in corners:
		var under: float = _owner.under(house, corner)
		top.append(Vector3(corner.x, under + _thick, corner.y))
		bottom.append(Vector3(corner.x, under, corner.y))
		if house.ridge_x:
			coords.append(Vector2(corner.x, absf(corner.y - house.ridge) * stretch))
		else:
			coords.append(Vector2(corner.y, absf(corner.x - house.ridge) * stretch))
	var tint: Color = house.roof_tint
	var shade: Color = tint * UNDER_SHADE
	shade.a = 1.0
	_mesh.quad(material, top, normal, [tint], coords)
	_mesh.quad(material, bottom, -normal, [shade], coords)


## 屋面立边（檐口与山墙边）：沿 from–to 的竖直窄条，从下沿到上表面，压暗；过屋脊时折开。
func _fascia(
	house: Hd2dCityHouses.House, material: String, from: Vector2, to: Vector2, normal: Vector3
) -> void:
	var points: Array[Vector2] = [from]
	var lo: float = from.y if house.ridge_x else from.x
	var hi: float = to.y if house.ridge_x else to.x
	if house.ridge > minf(lo, hi) + EPSILON and house.ridge < maxf(lo, hi) - EPSILON:
		points.append(from.lerp(to, (house.ridge - lo) / (hi - lo)))
	points.append(to)
	var shade: Color = house.roof_tint * EDGE_SHADE
	shade.a = 1.0
	for index: int in points.size() - 1:
		var a: Vector2 = points[index]
		var b: Vector2 = points[index + 1]
		var ya: float = _owner.under(house, a)
		var yb: float = _owner.under(house, b)
		_mesh.quad(
			material,
			[
				Vector3(a.x, ya, a.y),
				Vector3(b.x, yb, b.y),
				Vector3(b.x, yb + _thick, b.y),
				Vector3(a.x, ya + _thick, a.y)
			],
			normal,
			[shade],
			[
				Vector2(_along(a), 0.0),
				Vector2(_along(b), 0.0),
				Vector2(_along(b), _thick),
				Vector2(_along(a), _thick)
			]
		)


## 立边沿边的米数（屋面材质平铺用）：立边都与坐标轴平行，x 与 z 之和即沿边坐标（差一个常数）。
static func _along(point: Vector2) -> float:
	return point.x + point.y


## 檐口一排筒瓦圆口：沿屋面边沿 from–to 的竖直贴花，离立边 GAP 朝外，瓦口带中线对着立边中线；
## u 取沿边的世界坐标（与坡面瓦垄对齐），缺图时不加。
func _eave_row(house: Hd2dCityHouses.House, from: Vector2, to: Vector2, normal: Vector3) -> void:
	if _owner.geometry.art_texture("decal", EAVE_ROW) == null or from.distance_to(to) < EPSILON:
		return
	var y: float = _owner.under(house, from) + _thick * 0.5
	var top: float = y + EAVE_ROW_METERS.y * EAVE_ROW_MIDDLE
	var low: float = top - EAVE_ROW_METERS.y
	var push: Vector3 = normal * GAP
	var a: Vector3 = Vector3(from.x, 0.0, from.y) + push
	var b: Vector3 = Vector3(to.x, 0.0, to.y) + push
	var along_x: bool = absf(to.x - from.x) > absf(to.y - from.y)
	var ua: float = (from.x if along_x else from.y) / EAVE_ROW_METERS.x
	var ub: float = (to.x if along_x else to.y) / EAVE_ROW_METERS.x
	_mesh.quad(
		"decal:%s" % EAVE_ROW,
		[
			Vector3(a.x, low, a.z),
			Vector3(b.x, low, b.z),
			Vector3(b.x, top, b.z),
			Vector3(a.x, top, a.z)
		],
		normal,
		[Color.WHITE],
		[Vector2(ua, 1), Vector2(ub, 1), Vector2(ub, 0), Vector2(ua, 0)]
	)


## 四坡顶（奥斯曼样式，hd2d-city.md 9.19）：屋面下沿高 = 檐口高 + 到最近一面墙的距离 × 坡度（Hd2dCityHouses.under）。
## 挑檐外框按“到本面墙最近”裁成四片凸多边形，每片是一个平面；上表面、底面，外框四边加立边，
## 有挑檐的边加筒瓦圆口，长向屋脊加脊瓦。UV 以米计：u 沿檐口，v 从屋脊顺坡向下。
func _hip(house: Hd2dCityHouses.House) -> void:
	var material: String = "roof:%s" % house.roof_key
	var outer: PackedVector2Array = [
		Vector2(house.wx0 - house.overhang.x, house.wz0 - house.overhang.z),
		Vector2(house.wx1 + house.overhang.y, house.wz0 - house.overhang.z),
		Vector2(house.wx1 + house.overhang.y, house.wz1 + house.overhang.w),
		Vector2(house.wx0 - house.overhang.x, house.wz1 + house.overhang.w)
	]
	# 每面墙的距离函数 d(p) = x·p.x + y·p.y + z：西、东、北、南。
	var sides: Array[Vector3] = [
		Vector3(1, 0, -house.wx0),
		Vector3(-1, 0, house.wx1),
		Vector3(0, 1, -house.wz0),
		Vector3(0, -1, house.wz1)
	]
	var peak: float = minf(house.wx1 - house.wx0, house.wz1 - house.wz0) * 0.5
	var stretch: float = sqrt(1.0 + house.slope * house.slope)
	var tint: Color = house.roof_tint
	var shade: Color = tint * UNDER_SHADE
	shade.a = 1.0
	for index: int in sides.size():
		var side: Vector3 = sides[index]
		var face: PackedVector2Array = outer
		for other: int in sides.size():
			if other != index:
				face = _clip(face, side - sides[other])
		if face.size() < 3:
			continue
		var normal: Vector3 = (
			Vector3(-house.slope * side.x, 1.0, -house.slope * side.y).normalized()
		)
		var top: PackedVector3Array = []
		var bottom: PackedVector3Array = []
		var coords: PackedVector2Array = []
		for point: Vector2 in face:
			var reach: float = side.x * point.x + side.y * point.y + side.z
			var under: float = house.eave + reach * house.slope
			top.append(Vector3(point.x, under + _thick, point.y))
			bottom.append(Vector3(point.x, under, point.y))
			if _parapet > EPSILON:
				# 平顶露台：整户一套 UV（从西北角起），四片之间不出接缝。
				coords.append(point - Vector2(house.wx0, house.wz0))
			else:
				coords.append(
					Vector2(side.x * point.y - side.y * point.x, (peak - reach) * stretch)
				)
		_fan(material, top, normal, tint, coords)
		_fan(material, bottom, -normal, shade, coords)
	var normals: Array[Vector3] = [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]
	var overhangs: Array[float] = [
		house.overhang.z, house.overhang.y, house.overhang.w, house.overhang.x
	]
	for index: int in outer.size():
		var a: Vector2 = outer[index]
		var b: Vector2 = outer[(index + 1) % outer.size()]
		_fascia(house, material, a, b, normals[index])
		if overhangs[index] > EPSILON:
			_eave_row(house, a, b, normals[index])
	if _parapet > EPSILON:
		_parapets(house)
		return
	var crest: Color = house.roof_tint * 0.8
	crest.a = 1.0
	var middle: Vector2 = Vector2(house.wx0 + house.wx1, house.wz0 + house.wz1) * 0.5
	var low: float = house.eave + house.slope * peak + _thick - 0.05
	var half: Vector2 = (
		Vector2(house.wx1 - house.wx0, house.wz1 - house.wz0) * 0.5 - Vector2(peak, peak)
	)
	half = half.max(Vector2(0.12, 0.12))
	_mesh.box(
		material,
		Vector3(middle.x - half.x, low, middle.y - half.y),
		Vector3(middle.x + half.x, low + 0.15, middle.y + half.y),
		crest,
		true
	)


## 凸多边形按半平面 f.x·x + f.y·y + f.z ≤ 0 裁剪（Sutherland–Hodgman）。
static func _clip(polygon: PackedVector2Array, f: Vector3) -> PackedVector2Array:
	var kept: PackedVector2Array = []
	for index: int in polygon.size():
		var a: Vector2 = polygon[index]
		var b: Vector2 = polygon[(index + 1) % polygon.size()]
		var fa: float = f.x * a.x + f.y * a.y + f.z
		var fb: float = f.x * b.x + f.y * b.y + f.z
		if fa <= EPSILON:
			kept.append(a)
		if (fa < -EPSILON and fb > EPSILON) or (fa > EPSILON and fb < -EPSILON):
			kept.append(a.lerp(b, fa / (fa - fb)))
	return kept


## 凸多边形按扇形切成三角形写进屋面缓冲。
func _fan(
	material: String,
	corners: PackedVector3Array,
	normal: Vector3,
	shade: Color,
	coords: PackedVector2Array
) -> void:
	for index: int in range(1, corners.size() - 1):
		_mesh.quad(
			material,
			[corners[0], corners[index], corners[index + 1]],
			normal,
			[shade],
			[coords[0], coords[index], coords[index + 1]]
		)


## 平顶露台的女儿墙（伊斯兰区平顶白墙样式，hd2d-city.md 9.20）：沿四面墙顶一圈 PARAPET_THICK 厚的矮墙，墙顶一条石压顶，
## 高出檐口 _parapet 米，墙材质、户色；相邻户各自一圈，高低错落处露出墙头与阴影。
func _parapets(house: Hd2dCityHouses.House) -> void:
	var wall: String = "wall:%s" % house.wall_key
	var tint: Color = house.wall_tint
	tint.a = PARAPET_ALPHA
	var coping: Color = COPING_COLOR
	coping.a = PARAPET_ALPHA
	var low: float = house.eave
	var high: float = house.eave + _parapet - COPING_HEIGHT
	var t: float = PARAPET_THICK
	var runs: Array[Rect2] = [
		Rect2(house.wx0, house.wz0, house.wx1 - house.wx0, t),
		Rect2(house.wx0, house.wz1 - t, house.wx1 - house.wx0, t),
		Rect2(house.wx0, house.wz0 + t, t, house.wz1 - house.wz0 - 2.0 * t),
		Rect2(house.wx1 - t, house.wz0 + t, t, house.wz1 - house.wz0 - 2.0 * t)
	]
	for run: Rect2 in runs:
		_mesh.box(
			wall,
			Vector3(run.position.x, low, run.position.y),
			Vector3(run.end.x, high, run.end.y),
			tint
		)
		var grown: Rect2 = run.grow(COPING_OUT)
		_mesh.box(
			"flat",
			Vector3(grown.position.x, high, grown.position.y),
			Vector3(grown.end.x, high + COPING_HEIGHT, grown.end.y),
			coping
		)
