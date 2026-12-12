# hd2d-city.md 9.19：奥斯曼样式的清真寺（landmarks.church.mosque 为真的区，原版的教堂门面改搭）。
# 史料：Matrakci 细密画（约 1537）、Lorck 伊斯坦布尔全景（1559）、苏莱曼尼耶与 Rüstem Paşa 清真寺（16 世纪中叶，留存）。
# - 正殿：墙顶取平（Hd2dCityHouses 把它当四坡户算屋面下沿，墙不起山尖），上盖一块平顶；正中多边形鼓座托
#   铅皮半球大圆顶，四角各一个小圆顶，圆顶顶上一根铁尖饰；平顶是石板。
# - 宣礼塔（取代钟楼，立在正殿东北角）：方基座到檐口，上接多边形细塔身，近顶处一圈阳台（şerefe），
#   顶上铅皮铅笔形尖顶（高 = 塔宽 × CAP，原版图块道具按 Hd2dCityHouses.prop_anchor 移到尖顶）。
# 网格写进 Hd2dCityHouseMesh 同一组缓冲：墙用本户墙材质，圆顶、平顶、尖顶用本户屋面材质（roof_key，铅皮）。
class_name Hd2dCityHouseMosque
extends RefCounted

## 宣礼塔尖顶高与塔宽之比（铅笔形）。
const CAP: float = 2.5
## 大圆顶半径占正殿短边的比例、鼓座高（米）、圆顶的纬向与经向分段。
const DOME_SHARE: float = 0.42
const DRUM_HEIGHT: float = 1.0
const RINGS: int = 6
const SEGMENTS: int = 16
## 小圆顶半径占大圆顶的比例；正殿短边小于 SMALL_MIN 米时不加。
const SMALL_SHARE: float = 0.32
const SMALL_MIN: float = 8.0
## 平顶厚与挑出（米）。
const SLAB: float = 0.3
const SLAB_OUT: float = 0.2
## 宣礼塔：塔身多边形边数、阳台离塔顶的距离与挑出、阳台以上塔身收细的比例。
const SIDES: int = 12
const BALCONY_BELOW: float = 3.5
const BALCONY_OUT: float = 0.45
const UPPER_SHARE: float = 0.85
const IRON: Color = Hd2dCityHouseMesh.IRON_COLOR

var _mesh: Hd2dCityHouseMesh
var _owner: Hd2dCityHouses


func _init(mesh: Hd2dCityHouseMesh, owner: Hd2dCityHouses) -> void:
	_mesh = mesh
	_owner = owner


## 正殿的平顶、鼓座与圆顶（东北角让给宣礼塔，见 minaret）。
func roof(house: Hd2dCityHouses.House) -> void:
	var lead: String = "roof:%s" % house.roof_key
	var wall: String = "wall:%s" % house.wall_key
	var tint: Color = house.roof_tint
	tint.a = 1.0
	var stone: Color = house.wall_tint
	stone.a = 1.0
	var top: float = house.eave + SLAB
	# 平顶是石板（墙材质压暗一档），铅皮只包圆顶与尖顶。
	_mesh.box(
		wall,
		Vector3(house.wx0 - SLAB_OUT, house.eave, house.wz0 - SLAB_OUT),
		Vector3(house.wx1 + SLAB_OUT, top, house.wz1 + SLAB_OUT),
		Color(stone.r * 0.85, stone.g * 0.85, stone.b * 0.85),
		true
	)
	var center: Vector2 = Vector2(house.wx0 + house.wx1, house.wz0 + house.wz1) * 0.5
	var short: float = minf(house.wx1 - house.wx0, house.wz1 - house.wz0)
	var radius: float = short * DOME_SHARE
	_prism(wall, center, radius, top, top + DRUM_HEIGHT, stone, SEGMENTS)
	_dome(lead, Vector3(center.x, top + DRUM_HEIGHT, center.y), radius, tint)
	var apex: float = top + DRUM_HEIGHT + radius
	_mesh.box(
		"flat",
		Vector3(center.x - 0.06, apex - 0.1, center.y - 0.06),
		Vector3(center.x + 0.06, apex + 1.2, center.y + 0.06),
		IRON
	)
	if short < SMALL_MIN:
		return
	var small: float = radius * SMALL_SHARE
	var inset: float = small + 0.3
	# 东北角让给宣礼塔。
	for corner: Vector2 in [
		Vector2(house.wx0 + inset, house.wz0 + inset),
		Vector2(house.wx1 - inset, house.wz1 - inset),
		Vector2(house.wx0 + inset, house.wz1 - inset)
	]:
		_dome(lead, Vector3(corner.x, top, corner.y), small, tint)


## 宫殿屋面上的铅皮小圆顶（landmarks.palace.domes，Lorck 1559 全景、Matrakçı 约 1537 画的托普卡帕宫：长排瓦顶上
## 点缀小圆顶与亭子）：檐口朝街（东西向屋脊的双坡或四坡）时，在临街坡上离南檐 from_eave_m 米的一线，每 every_m 米
## 一座，半径 radius 米，铅灰 tint（用户 2026-10-30 选 C 后要求：圆顶挪到靠街一侧、鼓座压低、改铅灰，游玩镜头里
## 能看到整个圆顶）。鼓座从坡面下插到格心坡面以上 drum 米；镜头在南边，圆顶后半截没进坡面看不到。
## 没写 domes 或屋脊沿南北向时不搭。
func palace_domes(house: Hd2dCityHouses.House) -> void:
	var rules: Dictionary = Hd2dSceneDesc.section(_owner.spec, "landmarks")
	var spec: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(rules, "palace"), "domes")
	if spec.is_empty() or not (house.ridge_x or house.hip):
		return
	var half: float = (house.wz1 - house.wz0) * 0.5
	if house.hip:
		half = minf(house.wx1 - house.wx0, house.wz1 - house.wz0) * 0.5
	var radius: float = Hd2dSceneDesc.number(spec, "radius", 1.8)
	var drum: float = Hd2dSceneDesc.number(spec, "drum", 0.3)
	var every: float = maxf(radius * 3.0, Hd2dSceneDesc.number(spec, "every_m", 14.0))
	var lead: String = "roof:%s" % Hd2dSceneDesc.text(spec, "material", "roof_slope_b")
	var tint: Color = Hd2dSceneDesc.color(spec, "tint", Color("#9aa1a6"))
	# 离南檐的距离不超过半个进深（过了屋脊就落到背街坡上）。
	var inward: float = clampf(
		Hd2dSceneDesc.number(spec, "from_eave_m", radius + 1.5), radius, half
	)
	var z: float = house.wz1 - inward
	var level: float = house.eave + inward * house.slope
	var front: float = house.eave + (inward - radius) * house.slope
	var from: float = house.wx0 + maxf(inward if house.hip else 0.0, radius) + radius
	var to: float = house.wx1 - maxf(inward if house.hip else 0.0, radius) - radius
	var count: int = maxi(1, floori((to - from) / every) + 1)
	for index: int in count:
		var x: float = (
			(from + to) * 0.5 if count == 1 else lerpf(from, to, float(index) / (count - 1))
		)
		# 鼓座与圆顶同一铅皮材质与色调，连成一体（用户 2026-10-30：鼓座改铅灰）。
		_prism(lead, Vector2(x, z), radius, front - 0.2, level + drum, tint, SEGMENTS)
		_dome(lead, Vector3(x, level + drum, z), radius, tint)
		var apex: float = level + drum + radius
		_mesh.box(
			"flat",
			Vector3(x - 0.05, apex - 0.1, z - 0.05),
			Vector3(x + 0.05, apex + 0.8, z + 0.05),
			IRON
		)


## 宣礼塔：挪到正殿东北角（Hd2dCityHouses 按钟楼放在北墙正中，正好藏在大圆顶后面）。附属件比屋顶先搭，
## 这里改写 house.tower，原版图块道具的锚点（prop_anchor，在全部网格之后才取）也跟着用。
func minaret(house: Hd2dCityHouses.House) -> void:
	if is_nan(house.tower.x):
		return
	var inset: float = _owner.tower_size() * 0.5 + 0.2
	house.tower = Vector2(house.wx1 - inset, house.wz0 + inset)
	var wall: String = "wall:%s" % house.wall_key
	var lead: String = "roof:%s" % house.roof_key
	var stone: Color = house.wall_tint
	stone.a = 1.0
	var tint: Color = house.roof_tint
	tint.a = 1.0
	var size: float = _owner.tower_size()
	var half: float = size * 0.5
	var top: float = _owner.tower_top(house)
	var base: float = minf(house.eave + 0.5, top - BALCONY_BELOW - 1.0)
	var at: Vector2 = house.tower
	var rule: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(_owner.spec, "landmarks"), "church"
	)
	if Hd2dSceneDesc.flag(rule, "square_minaret", false):
		_square_minaret(house, at, size, top)
		return
	_mesh.box(
		wall, Vector3(at.x - half, 0.0, at.y - half), Vector3(at.x + half, base, at.y + half), stone
	)
	var shaft: float = half * 0.8
	var balcony: float = top - BALCONY_BELOW
	_prism(wall, at, shaft, base, balcony, stone, SIDES)
	_prism(wall, at, shaft + BALCONY_OUT, balcony, balcony + 0.25, stone * 0.9, SIDES, true)
	var upper: float = shaft * UPPER_SHARE
	_prism(wall, at, upper, balcony + 0.25, top, stone, SIDES)
	_prism(lead, at, upper + 0.08, top, top + 0.2, tint, SIDES, true)
	var apex: Vector3 = Vector3(at.x, top + 0.2 + size * CAP, at.y)
	_cone(lead, Vector3(at.x, top + 0.2, at.y), upper + 0.08, apex, tint)
	_mesh.box(
		"flat",
		Vector3(apex.x - 0.05, apex.y - 0.1, apex.z - 0.05),
		Vector3(apex.x + 0.05, apex.y + 0.8, apex.z + 0.05),
		IRON
	)


## 马格里布式方塔（平顶白墙样式，hd2d-city.md 9.20）：方塔身直到塔顶，顶上一圈略宽的檐台，
## 再立一座半宽的小灯笼塔，上盖小圆顶（屋面材质，白灰）与铁尖饰。
func _square_minaret(house: Hd2dCityHouses.House, at: Vector2, size: float, top: float) -> void:
	var wall: String = "wall:%s" % house.wall_key
	var roof: String = "roof:%s" % house.roof_key
	var stone: Color = house.wall_tint
	stone.a = 1.0
	var tint: Color = house.roof_tint
	tint.a = 1.0
	var half: float = size * 0.5
	_mesh.box(
		wall, Vector3(at.x - half, 0.0, at.y - half), Vector3(at.x + half, top, at.y + half), stone
	)
	var ledge: float = half + 0.2
	var shade: Color = Color(stone.r * 0.88, stone.g * 0.88, stone.b * 0.88)
	_mesh.box(
		wall,
		Vector3(at.x - ledge, top - 0.3, at.y - ledge),
		Vector3(at.x + ledge, top, at.y + ledge),
		shade
	)
	var lantern: float = half * 0.55
	var crown: float = top + size * 1.2
	_mesh.box(
		wall,
		Vector3(at.x - lantern, top, at.y - lantern),
		Vector3(at.x + lantern, crown, at.y + lantern),
		stone
	)
	_dome(roof, Vector3(at.x, crown, at.y), lantern * 1.05, tint)
	var apex: float = crown + lantern * 1.05
	_mesh.box(
		"flat",
		Vector3(at.x - 0.05, apex - 0.1, at.y - 0.05),
		Vector3(at.x + 0.05, apex + 0.8, at.y + 0.05),
		IRON
	)


## 正多边形棱柱的侧面（xz 中心 center、外接圆半径 radius，从 low 到 high），capped 时加顶面。
## UV 以米计：u 沿周长，v 为高。
func _prism(
	material: String,
	center: Vector2,
	radius: float,
	low: float,
	high: float,
	shade: Color,
	sides: int,
	capped: bool = false
) -> void:
	shade.a = 1.0
	var edge: float = 2.0 * radius * sin(PI / sides)
	for index: int in sides:
		var a: Vector2 = center + Vector2.from_angle(TAU * index / sides) * radius
		var b: Vector2 = center + Vector2.from_angle(TAU * (index + 1) / sides) * radius
		var middle: Vector2 = (a + b) * 0.5 - center
		var normal: Vector3 = Vector3(middle.x, 0.0, middle.y).normalized()
		_mesh.quad(
			material,
			[
				Vector3(a.x, low, a.y),
				Vector3(b.x, low, b.y),
				Vector3(b.x, high, b.y),
				Vector3(a.x, high, a.y)
			],
			normal,
			[shade],
			[
				Vector2(index * edge, high - low),
				Vector2((index + 1) * edge, high - low),
				Vector2((index + 1) * edge, 0.0),
				Vector2(index * edge, 0.0)
			]
		)
		if capped:
			_mesh.quad(
				material,
				[
					Vector3(center.x, high, center.y),
					Vector3(a.x, high, a.y),
					Vector3(b.x, high, b.y)
				],
				Vector3.UP,
				[shade],
				[center, a, b]
			)


## 半球圆顶（球心 center、半径 radius）：RINGS 圈纬向带，每带 SEGMENTS 块，顶上一圈收成三角形。
## UV 以米计：u 沿赤道弧长，v 从顶点沿经线向下的弧长（瓦垄顺坡）。
func _dome(material: String, center: Vector3, radius: float, shade: Color) -> void:
	for ring: int in RINGS:
		var low: float = PI * 0.5 * ring / RINGS
		var high: float = PI * 0.5 * (ring + 1) / RINGS
		for index: int in SEGMENTS:
			var west: float = TAU * index / SEGMENTS
			var east: float = TAU * (index + 1) / SEGMENTS
			var corners: PackedVector3Array = [
				_sphere(center, radius, low, west),
				_sphere(center, radius, low, east),
				_sphere(center, radius, high, east)
			]
			var coords: PackedVector2Array = [
				Vector2(west * radius, (PI * 0.5 - low) * radius),
				Vector2(east * radius, (PI * 0.5 - low) * radius),
				Vector2(east * radius, (PI * 0.5 - high) * radius)
			]
			if ring < RINGS - 1:
				corners.append(_sphere(center, radius, high, west))
				coords.append(Vector2(west * radius, (PI * 0.5 - high) * radius))
			var middle: Vector3 = _sphere(center, radius, (low + high) * 0.5, (west + east) * 0.5)
			_mesh.quad(material, corners, (middle - center).normalized(), [shade], coords)


static func _sphere(center: Vector3, radius: float, latitude: float, longitude: float) -> Vector3:
	var flat: float = cos(latitude) * radius
	return center + Vector3(cos(longitude) * flat, sin(latitude) * radius, sin(longitude) * flat)


## 正多边形锥（底面中心 base、底半径 radius、尖 apex）的侧面。
func _cone(material: String, base: Vector3, radius: float, apex: Vector3, shade: Color) -> void:
	var slant: float = Vector2(radius, apex.y - base.y).length()
	var edge: float = 2.0 * radius * sin(PI / SIDES)
	for index: int in SIDES:
		var a: Vector3 = (
			base + Vector3(cos(TAU * index / SIDES), 0.0, sin(TAU * index / SIDES)) * radius
		)
		var b: Vector3 = (
			base
			+ Vector3(cos(TAU * (index + 1) / SIDES), 0.0, sin(TAU * (index + 1) / SIDES)) * radius
		)
		var normal: Vector3 = (b - a).cross(apex - a).normalized()
		if normal.y < 0.0:
			normal = -normal
		_mesh.quad(
			material,
			[a, b, apex],
			normal,
			[shade],
			[
				Vector2(index * edge, slant),
				Vector2((index + 1) * edge, slant),
				Vector2((index + 0.5) * edge, 0.0)
			]
		)
