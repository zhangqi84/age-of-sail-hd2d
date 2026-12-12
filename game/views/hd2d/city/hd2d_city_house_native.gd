# docs/art/americas-1520s.md 第 9 项：新大陆 C 类原住民屋型（Hd2dCityHouseMesh 调用，网格写进同一组缓冲）。
# 分户、门位凹口、挂牌都不变，只换屋面和墙脚：
# - 长屋（图皮式）：占地宽比进深大时，棕榈叶顶是沿长向的拱，北面和两端几乎落地，南面留到檐口露出门和挂牌；
# - 圆茅屋：占地近方时，圆锥顶一圈檐口同高，方墙藏在圆檐下；
# - 高脚屋（stilt_ports 里的港，马拉开波）：整屋抬高 STILT_HEIGHT（Hd2dCityHouseMesh.lift），下面立木桩、铺木平台，
#   门位凹口里一道木梯从地面接到门槛。人物仍站在地面的门位上，碰撞不变。
# 用户 2026-11-04：“原住民村落可以没有太多建筑”。open_buildings 里的设施不占屋（open_up）：房子拆掉，占地并进院子，
# 门位不动，门前一座四柱棕榈棚，挂牌挂在右前檐柱上（9.41，原立木杆）。
class_name Hd2dCityHouseNative
extends RefCounted

## 屋面切成的扇区数与从屋脊到檐口的环（占半径的比例）。
const SECTORS: int = 48
const RINGS: Array[float] = [0.0, 0.25, 0.45, 0.62, 0.76, 0.87, 0.95, 1.0]
## 占地宽比进深大到这个比例算长屋。
const LONG_RATIO: float = 1.7
## 檐口外框的超椭圆指数：长屋方一些，圆茅屋接近圆但要盖住方墙四角。
const LONG_SHAPE: float = 3.0
const ROUND_SHAPE: float = 2.6
## 屋面从屋脊到檐口的下垂指数：长屋鼓成拱，圆茅屋接近直坡。
const LONG_BULGE: float = 2.5
const ROUND_BULGE: float = 1.2
## 长屋北面和两端的檐口离地（米）、屋脊封顶高出檐口（米）；檐口立边高。
const LOW_EAVE: float = 0.6
const MAX_RISE: float = 3.4
const RIM: float = 0.12
## 抬高的高度、木桩边长与间距、平台厚与四周挑出、木梯宽与级数（米）。
const STILT_HEIGHT: float = 1.5
const POST: float = 0.16
const POST_PITCH: float = 1.6
const DECK: Vector2 = Vector2(0.15, 0.2)
const STAIR_WIDTH: float = 1.2
const STAIR_STEPS: int = 6
## 露天棚：顶宽、进深、顶高（屋脊）、檐高，木柱边长。
const SHELTER: Vector3 = Vector3(3.0, 2.4, 1.0)
const SHELTER_EAVE: float = 2.2
## 檐柱离棚中心的比例（棚宽、棚深各乘这个数）；挂牌挂在右前檐柱上（9.41）。
const SHELTER_CORNER: float = 0.42
## 挂牌的右前檐柱加高到这么高（米），伸出棚檐，铁臂按墙上同样的 3.05 米挂（用户 2026-11-09 定）。
const SHELTER_SIGN_POST: float = 3.1
const WOOD_COLOR: Color = Color("5e4330")
## 木桩、平台、木梯贴图偏灰，压成褐色（同木栅）。
const STILT_TINT: Color = Color(1.0, 0.82, 0.62)


## 这户是不是高脚屋。
static func on_stilts(owner: Hd2dCityHouses) -> bool:
	var raw: Variant = owner.spec.get("stilt_ports", [])
	var ports: Array = raw if raw is Array else []
	return ports.has(float(owner.geometry.map.map_id))


## 这户换不换棕榈叶拱顶、圆锥顶。
static func shaped(owner: Hd2dCityHouses, house: Hd2dCityHouses.House) -> bool:
	return (
		Hd2dSceneDesc.flag(owner.spec, "native_roof", false)
		and house.kind != &"palace"
		and not on_stilts(owner)
	)


## 占地宽比进深大的是长屋，否则是圆茅屋。
static func is_long(house: Hd2dCityHouses.House) -> bool:
	return house.wx1 - house.wx0 >= (house.wz1 - house.wz0) * LONG_RATIO


static func roof(mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House) -> void:
	var long: bool = is_long(house)
	var shape: float = LONG_SHAPE if long else ROUND_SHAPE
	var bulge: float = LONG_BULGE if long else ROUND_BULGE
	var over: float = maxf(house.overhang.w, 0.6)
	var a: float = (house.wx1 - house.wx0) * 0.5 + over
	var b: float = (house.wz1 - house.wz0) * 0.5 + over
	var spine: float = maxf(a - b, 0.0)
	var radius: float = minf(a, b)
	var center: Vector2 = Vector2(house.wx0 + house.wx1, house.wz0 + house.wz1) * 0.5
	var crest: float = _crest(house, long, shape, bulge, radius)
	var grid: Array[PackedVector3Array] = []
	for sector: int in SECTORS + 1:
		var angle: float = TAU * sector / SECTORS
		var u: float = _power(cos(angle), 2.0 / shape)
		var v: float = _power(sin(angle), 2.0 / shape)
		var eave: float = house.eave
		if long:
			eave = lerpf(LOW_EAVE, house.eave, smoothstep(0.2, 0.75, v))
		var ring: PackedVector3Array = []
		for reach: float in RINGS:
			var x: float = signf(u) * spine + u * radius * reach
			var y: float = eave + (crest - eave) * (1.0 - pow(reach, bulge))
			ring.append(Vector3(center.x + x, y, center.y + v * radius * reach))
		grid.append(ring)
	_skin(mesh, house, grid)


## 屋脊高：长屋要让后墙角也埋在屋面下；圆茅屋按屋面坡度。都不超过 MAX_RISE。
static func _crest(
	house: Hd2dCityHouses.House, long: bool, shape: float, bulge: float, radius: float
) -> float:
	var top: float = house.eave + MAX_RISE
	if not long:
		return minf(top, house.eave + radius * house.slope)
	var corner: float = pow(2.0, 1.0 / shape) * (house.wz1 - house.wz0) * 0.5 / radius
	var need: float = (house.eave + 0.1 - LOW_EAVE) / maxf(1.0 - pow(corner, bulge), 0.1)
	return minf(top, LOW_EAVE + need)


## 屋面四边形与檐口立边。UV 以米计：u 沿檐口，v 从屋脊顺坡向下。
static func _skin(
	mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House, grid: Array[PackedVector3Array]
) -> void:
	var material: String = "roof:%s" % house.roof_key
	var tint: Color = house.roof_tint
	var along: float = 0.0
	for sector: int in SECTORS:
		var left: PackedVector3Array = grid[sector]
		var right: PackedVector3Array = grid[sector + 1]
		var last: int = RINGS.size() - 1
		var wide: float = left[last].distance_to(right[last])
		var down: float = 0.0
		for ring: int in last:
			var step: float = left[ring].distance_to(left[ring + 1])
			var corners: PackedVector3Array = [
				left[ring], right[ring], right[ring + 1], left[ring + 1]
			]
			var normal: Vector3 = (
				(corners[2] - corners[0]).cross(corners[3] - corners[1]).normalized()
			)
			if normal.y < 0.0:
				normal = -normal
			var coords: PackedVector2Array = [
				Vector2(along, down),
				Vector2(along + wide, down),
				Vector2(along + wide, down + step),
				Vector2(along, down + step)
			]
			mesh.quad(material, corners, normal, [tint], coords)
			down += step
		var drop: Vector3 = Vector3.DOWN * RIM
		var edge: PackedVector3Array = [
			left[last], right[last], right[last] + drop, left[last] + drop
		]
		var out: Vector3 = Vector3(edge[0].x - grid[0][0].x, 0.0, edge[0].z - grid[0][0].z)
		mesh.quad(material, edge, out.normalized(), [tint * 0.7])
		along += wide


## 高脚屋的下部（Hd2dCityHouseMesh.lift 已把本户抬高，这里 y 为负才落到地面）：木平台、木桩和门位凹口里的木梯。
static func stilts(mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House) -> void:
	var edge: float = DECK.y
	var back: float = (house.z1 - house.notch_depth) * mesh._cell
	var low: float = -DECK.x
	mesh.box(
		"wall:stilt",
		Vector3(house.wx0 - edge, low, house.wz0 - edge),
		Vector3(house.wx1 + edge, 0.0, back),
		STILT_TINT
	)
	var spans: Array[Vector2] = [Vector2(house.wx0 - edge, house.wx1 + edge)]
	for notch: int in house.notches:
		var door: Vector2 = Vector2(notch, notch + 2) * mesh._cell
		var kept: Array[Vector2] = []
		for span: Vector2 in spans:
			if door.x > span.x:
				kept.append(Vector2(span.x, minf(door.x, span.y)))
			if door.y < span.y:
				kept.append(Vector2(maxf(door.y, span.x), span.y))
		spans = kept
		_stair(mesh, door, back, house.wz1)
	for span: Vector2 in spans:
		var near: Vector3 = Vector3(span.x, low, back)
		mesh.box("wall:stilt", near, Vector3(span.y, 0.0, house.wz1 + edge), STILT_TINT)
		_posts(mesh, Vector2(span.x + POST, house.wz1), Vector2(span.y - POST, house.wz1))
	_posts(mesh, Vector2(house.wx0, house.wz0), Vector2(house.wx1, house.wz0))
	_posts(mesh, Vector2(house.wx0, house.wz0), Vector2(house.wx0, house.wz1))
	_posts(mesh, Vector2(house.wx1, house.wz0), Vector2(house.wx1, house.wz1))


## 一排木桩：from 到 to（xz），按 POST_PITCH 均分。
static func _posts(mesh: Hd2dCityHouseMesh, from: Vector2, to: Vector2) -> void:
	var count: int = maxi(1, roundi(from.distance_to(to) / POST_PITCH))
	var half: float = POST * 0.5
	for index: int in count + 1:
		var at: Vector2 = from.lerp(to, float(index) / count)
		mesh.box(
			"wall:stilt",
			Vector3(at.x - half, -STILT_HEIGHT, at.y - half),
			Vector3(at.x + half, -DECK.x, at.y + half),
			STILT_TINT
		)


## 门位凹口里的木梯：从凹口南沿的地面升到门槛。door 为门洞东西两端。
static func _stair(mesh: Hd2dCityHouseMesh, door: Vector2, back: float, front: float) -> void:
	var middle: float = (door.x + door.y) * 0.5
	var run: float = (front - back) / STAIR_STEPS
	var rise: float = STILT_HEIGHT / STAIR_STEPS
	var half: float = STAIR_WIDTH * 0.5
	for index: int in STAIR_STEPS:
		var z: float = front - run * (index + 1)
		var y: float = -STILT_HEIGHT + rise * (index + 1)
		mesh.box(
			"wall:stilt",
			Vector3(middle - half, y - 0.06, z),
			Vector3(middle + half, y, z + run),
			STILT_TINT
		)


## 本户抬高的米数。
static func lift(owner: Hd2dCityHouses) -> float:
	return STILT_HEIGHT if on_stilts(owner) else 0.0


## 门位挂牌的离地高度：归高脚屋的门跟着抬高，露天棚的立在地上。
static func sign_height(door: Vector2i, geometry: Hd2dCityGeometry) -> float:
	return 0.0 if geometry.open_doors.has(door) else lift(geometry.houses)


## 分户之后调用：门属于 open_buildings 的户拆掉，占地并进院子，门记进 open_doors。
static func open_up(houses: Hd2dCityHouses) -> void:
	var raw: Variant = houses.spec.get("open_buildings", [])
	var listed: Array = raw if raw is Array else []
	if listed.is_empty():
		return
	var geometry: Hd2dCityGeometry = houses.geometry
	for door: Dictionary in geometry.map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if not listed.has(float(building)) or not geometry.door_decals.has(cell):
			continue
		for house: Hd2dCityHouses.House in houses.houses.duplicate():
			if house.kind == &"house" and house.notches.has(x):
				if y == house.z1 - 1 - house.notch_depth:
					_clear(houses, house)
					geometry.door_decals.erase(cell)
					geometry.open_doors[cell] = true


static func _clear(houses: Hd2dCityHouses, house: Hd2dCityHouses.House) -> void:
	houses.houses.erase(house)
	for y: int in range(house.z0, house.z1):
		for x: int in range(house.x0, house.x1):
			var cell: Vector2i = Vector2i(x, y)
			if houses._covered.get(cell) == house:
				houses._covered.erase(cell)
				houses.yards[cell] = true


## 露天棚；没有时为空节点。挂牌挂在右前檐柱上（Hd2dCitySigns，9.41），这根柱加高伸出棚檐，不再另立木杆；
## _side 已不用。
static func shelters(geometry: Hd2dCityGeometry, _side: float) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Shelters"
	if geometry.open_doors.is_empty():
		return root
	var wood: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var thatch: Hd2dMeshBatch = Hd2dMeshBatch.new()
	var size: float = geometry.cell_size
	for key: Variant in geometry.open_doors.keys():
		var door: Vector2i = key
		var at: Vector3 = Vector3((door.x + 1.0) * size, 0.0, door.y * size)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var post: Vector3 = (
				at + Vector3(corner.x * SHELTER.x, 0, corner.y * SHELTER.y) * SHELTER_CORNER
			)
			var tall: float = SHELTER_SIGN_POST if corner == Vector2(1, 1) else SHELTER_EAVE
			_pole(wood, post + Vector3(0, tall * 0.5, 0), tall, POST)
		var top: PrismMesh = PrismMesh.new()
		top.size = Vector3(SHELTER.x, SHELTER.z, SHELTER.y)
		var y: float = SHELTER_EAVE + SHELTER.z * 0.5
		thatch.append(top, Transform3D(Basis(), at + Vector3(0, y, 0)))
	var tint: Color = Color.WHITE
	var palm: Texture2D = geometry.art_texture("mat", "roof_palm")
	var listed: Variant = geometry.houses.spec.get("roof_tints", [])
	if listed is Array:
		var tints: Array = listed
		if not tints.is_empty():
			tint = Color(str(tints[0]))
	_add(root, "ShelterRoofs", thatch, Hd2dCityEspadana.material(geometry, tint, palm))
	_add(root, "ShelterPosts", wood, Hd2dCityEspadana.material(geometry, WOOD_COLOR, null))
	return root


static func _pole(batch: Hd2dMeshBatch, at: Vector3, tall: float, thick: float) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(thick, tall, thick)
	batch.append(box, Transform3D(Basis(), at))


static func _add(root: Node3D, name: String, batch: Hd2dMeshBatch, surface: ShaderMaterial) -> void:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = name
	node.mesh = batch.commit()
	node.material_override = surface
	root.add_child(node)


## 保号的幂：sign(x)·|x|^p。
static func _power(value: float, power: float) -> float:
	return signf(value) * pow(absf(value), power)
