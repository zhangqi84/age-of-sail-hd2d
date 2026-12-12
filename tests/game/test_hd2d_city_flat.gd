# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-051 方向 B 的第二套（用户 2026-10-27）：伊斯坦布尔、特拉布宗以外的伊斯兰港是平顶白墙
# （local/ref-islamic/README.md 第二、三类）：平顶露台加女儿墙、白灰墙夹土黄石墙、马格里布方塔；
# 法马古斯塔 1571 年前属威尼斯，归南欧样式（hd2d-city.md 9.20）。先在阿尔及尔（港 4）试点。
extends GutTest

## 平顶白墙样式的伊斯兰港（用户 2026-10-27 认可阿尔及尔试点后推广）：伊斯坦布尔、特拉布宗是奥斯曼样式，
## 法马古斯塔归南欧。
const FLAT_PORTS: Array[int] = [4, 5, 18, 19, 20, 22, 72, 73, 74, 75, 76, 77, 78, 79, 80]


func _city(id: int) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map,
		reader.tileset(map.tileset_id),
		1.0,
		art,
		reader.culture_region("original:port:%d" % id)
	)
	geometry.door_decals = Hd2dCityView.door_decals(
		map, Hd2dCitySigns.new(reader.city_signs(), art)
	)
	geometry.prop_rules = reader.city_props()
	add_child_autofree(geometry.build())
	return geometry


func test_famagusta_is_south_europe() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	assert_eq(Hd2dCityHouseStyle.style_of(rules, 21, &"islamic"), &"south_europe", "法马古斯塔归南欧")
	assert_eq(Hd2dCityHouseStyle.style_of(rules, 4, &"islamic"), &"islamic", "阿尔及尔是平顶白墙")


func test_flat_roofs_and_square_minaret() -> void:
	var rules: Dictionary = Hd2dSceneDesc.new().city_props()
	for id: int in FLAT_PORTS:
		assert_eq(Hd2dCityHouseStyle.style_of(rules, id, &"islamic"), &"islamic", "港 %d 是平顶白墙" % id)
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var houses: Hd2dCityHouses = geometry.houses
		assert_gt(Hd2dSceneDesc.number(houses.spec, "parapet", 0.0), 0.0, "平顶加女儿墙")
		var landmarks: Dictionary = Hd2dSceneDesc.section(houses.spec, "landmarks")
		assert_true(
			Hd2dSceneDesc.flag(Hd2dSceneDesc.section(landmarks, "church"), "square_minaret", false),
			"马格里布方塔"
		)
		var flat: int = 0
		var storeys: Dictionary[int, int] = {}
		var walls: Dictionary[String, int] = {}
		for house: Hd2dCityHouses.House in houses.houses:
			if house.kind != &"house":
				continue
			assert_true(house.hip, "港 %d 平顶户墙顶取平" % id)
			assert_lt(house.slope, 0.06, "港 %d 近乎平顶（3° 以内，女儿墙挡得住）" % id)
			assert_eq(house.overhang, Vector4.ZERO, "港 %d 平顶不出檐" % id)
			assert_eq(house.roof_key, "roof_a", "港 %d 平顶用白灰屋面" % id)
			flat += 1
			storeys[house.storeys] = storeys.get(house.storeys, 0) + 1
			walls[house.wall_key] = walls.get(house.wall_key, 0) + 1
		gut.p("港 %d 平顶 %d 户，层数 %s，墙 %s" % [id, flat, storeys, walls])
		assert_gt(flat, 0, "港 %d 启用分户" % id)
		if id == 4:
			assert_gt(flat, 10, "阿尔及尔启用分户")
			assert_gt(storeys.size(), 1, "层数错落")
		var sight: Dictionary = Hd2dSceneDesc.section(houses.spec, "door_sight")
		for raw: Variant in geometry._door_faces:
			var face: Vector2i = raw
			var over: float = Hd2dCityDoorSight.worst(
				houses.houses, face, geometry.cell_size, sight
			)
			assert_lte(over, 0.01, "港 %d 门 %s 前不挡" % [id, face])
		_drop()


## 释放最近搭的城市（逐港循环时不让场景越积越多）。
func _drop() -> void:
	var last: Node = get_child(get_child_count() - 1)
	remove_child(last)
	last.free()


## 用户选 B：平顶港地面深一档土色。
## RC-051 第二轮（用户 11-22 定 a：街道与空地分开）：伊斯坦布尔街道改深一档铺石。
func test_ground_keys_by_style() -> void:
	var algiers: Hd2dCityGeometry = _city(4)
	if algiers == null:
		return
	var keys: Dictionary = Hd2dCityPaving.keys_for(algiers)
	assert_eq(Hd2dSceneDesc.text(keys, "street", ""), "ground_street", "阿尔及尔主街深土色")
	assert_eq(Hd2dSceneDesc.text(keys, "back", ""), "ground_earth", "阿尔及尔背街深土色")
	var istanbul: Hd2dCityGeometry = _city(2)
	var kept: Dictionary = Hd2dCityPaving.keys_for(istanbul)
	assert_eq(Hd2dSceneDesc.text(kept, "street", ""), "ground_street", "伊斯坦布尔街道深一档铺石（RC-051 第二轮）")
	assert_eq(Hd2dSceneDesc.text(kept, "back", ""), "ground_paving", "伊斯坦布尔空地仍为铺石")
	var walls: Dictionary[String, int] = {}
	for house: Hd2dCityHouses.House in algiers.houses.houses:
		if house.kind == &"house":
			walls[house.wall_key] = walls.get(house.wall_key, 0) + 1
	gut.p("阿尔及尔墙 %s" % walls)
	var ochre: int = walls.get("wall_b", 0)
	assert_gte(ochre * 3, algiers.houses.houses.size(), "土黄石墙约占一半")


## 墙面贴图按每面墙起算（主导转用户 2026-10-27：贴图越过建筑边界）：竖直面 u 从面的起点算、v 向下为高，
## 相邻户按散列错开起点。
func test_wall_uv_per_face() -> void:
	var corners: PackedVector3Array = [
		Vector3(10, 0, 5), Vector3(13, 0, 5), Vector3(13, 4, 5), Vector3(10, 4, 5)
	]
	var coords: PackedVector2Array = Hd2dCityHouseStyle.face_coords(
		corners, Vector3.BACK, Vector3(10, 0, 5)
	)
	assert_almost_eq(absf(coords[1].x - coords[0].x), 3.0, 0.001, "u 沿墙按米")
	assert_almost_eq(coords[0], Vector2.ZERO, Vector2(0.001, 0.001), "从面的起点算")
	assert_almost_eq(coords[3].y, -4.0, 0.001, "v 向下为高")
	var a: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	var b: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	a.mix = 1 << 7
	b.mix = 5 << 7
	assert_ne(Hd2dCityHouseStyle.wall_shift(a), Hd2dCityHouseStyle.wall_shift(b), "相邻户起点错开")


## 设施门的拱圈与壁柱不伸出本户墙的左右边和檐口（主导转用户 2026-10-27：阿尔及尔门框外的石墙贴图超出建筑）；
## 伊斯坦布尔用同一套门框，一起查。
func test_gate_frame_inside_wall() -> void:
	for id: int in FLAT_PORTS + [2, 25]:
		var before: int = get_child_count()
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var points: PackedVector3Array = []
		var stack: Array[Node] = []
		# 只收本港新搭的场景（上一港的还挂着）。
		for index: int in range(before, get_child_count()):
			stack.append(get_child(index))
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			for child: Node in node.get_children():
				stack.append(child)
			if node is MeshInstance3D and _is_gate(node):
				var instance: MeshInstance3D = node
				var vertices: PackedVector3Array = instance.mesh.surface_get_arrays(0)[
					Mesh.ARRAY_VERTEX
				]
				for point: Vector3 in vertices:
					points.append(instance.global_transform * point)
		# 每个门框顶点都要落在某个有设施门的户的立面和墙宽以内（同排邻户立面 z 相同，按户找）。
		var gated: Array[Hd2dCityHouses.House] = []
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			for notch: int in house.notches:
				if house.door_keys.get(notch, "") == "door_gate":
					gated.append(house)
					break
		var checked: int = 0
		for point: Vector3 in points:
			var owner: Hd2dCityHouses.House = null
			var facing: bool = false
			for house: Hd2dCityHouses.House in gated:
				if absf(point.z - house.wz1 - _gate_plane(geometry)) > 0.001:
					continue
				facing = true
				if point.x >= house.wx0 - 0.001 and point.x <= house.wx1 + 0.001:
					owner = house
			for house: Hd2dCityHouses.House in gated:
				var back: float = (house.z1 - 1) * geometry.cell_size + Hd2dCityHouseMesh.GAP
				if absf(point.z - back) < 0.001 and point.x >= house.wx0 and point.x <= house.wx1:
					facing = false
			if not facing:
				continue
			checked += 1
			assert_not_null(owner, "港 %d 门框顶点 %s 在墙宽以内" % [id, point])
			if owner != null:
				assert_lte(point.y, owner.eave + 0.001, "港 %d 门框不高过檐口" % id)
		gut.p("港 %d 核对门框顶点 %d" % [id, checked])
		if id == 4 or id == 2:
			assert_gt(checked, 0, "港 %d 有设施门框" % id)
		_drop()


## 门框以门为中：每座设施门两侧门框伸出门洞的宽度相等（用户 2026-10-27：阿尔及尔门框没有居中）。
func test_gate_frame_centered() -> void:
	var checked: int = 0
	for id: int in FLAT_PORTS:
		checked += _centered_gates(id)
	assert_gt(checked, 0, "平顶港有设施门")


## 港 id 每座设施门的门框左右对称，返回核对的门数。
func _centered_gates(id: int) -> int:
	var before: int = get_child_count()
	var geometry: Hd2dCityGeometry = _city(id)
	if geometry == null:
		return 0
	var points: PackedVector3Array = []
	var stack: Array[Node] = []
	for index: int in range(before, get_child_count()):
		stack.append(get_child(index))
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child: Node in node.get_children():
			stack.append(child)
		if node is MeshInstance3D and _is_gate(node):
			var instance: MeshInstance3D = node
			for point: Vector3 in instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				points.append(instance.global_transform * point)
	var checked: int = 0
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		for notch: int in house.notches:
			if house.door_keys.get(notch, "") != "door_gate":
				continue
			var middle: float = (notch + 1.0) * geometry.cell_size
			var face: float = house.wz1 + _gate_plane(geometry)
			var low: float = INF
			var high: float = -INF
			for point: Vector3 in points:
				if absf(point.z - face) > 0.001:
					continue
				if point.x < house.wx0 - 0.001 or point.x > house.wx1 + 0.001:
					continue
				if _nearest_gate(geometry, house, point.x) != notch:
					continue
				if _in_notch_back(geometry, point):
					continue
				low = minf(low, point.x)
				high = maxf(high, point.x)
			assert_almost_eq(middle - low, high - middle, 0.01, "港 %d 门 %d 门框左右对称" % [id, notch])
			checked += 1
	_drop()
	return checked


## 门旁不再露出一块白台阶（主导 2026-10-27）：不属于任何户的可走门格铺门前的地面，门位凹口地面不变。
func test_stray_door_cells_paved() -> void:
	var geometry: Hd2dCityGeometry = _city(4)
	if geometry == null:
		return
	var front: String = geometry.art_key(Vector2i(53, 88), "material")
	assert_eq(geometry.category(Vector2i(53, 87)), "door", "市场门旁的零散门格")
	assert_false(geometry.houses.covers(Vector2i(53, 87)), "不属于任何户")
	assert_eq(geometry.art_key(Vector2i(53, 87), "material"), front, "铺门前那格的地面")
	assert_eq(geometry.art_key(Vector2i(50, 87), "material"), "wall_a", "门位凹口地面不变")


## x 处的门框顶点归同一立面上最近的那座设施门（同户几座门、或邻户门框落在共用墙线上时），
## 返回它在 house 里的门位凹口左格号，不属于 house 时为 -1。
func _nearest_gate(geometry: Hd2dCityGeometry, house: Hd2dCityHouses.House, x: float) -> int:
	var best: int = -1
	var distance: float = INF
	for other: Hd2dCityHouses.House in geometry.houses.houses:
		if absf(other.wz1 - house.wz1) > 0.001:
			continue
		for notch: int in other.notches:
			if other.door_keys.get(notch, "") != "door_gate":
				continue
			var gap: float = absf((notch + 1.0) * geometry.cell_size - x)
			if gap < distance:
				distance = gap
				best = notch if other == house else -1
	return best


## 该点是不是别的户门位凹口底面的门贴花（前后排相接时，后排立面与前排凹口底面同一 z）。
func _in_notch_back(geometry: Hd2dCityGeometry, point: Vector3) -> bool:
	var cell: float = geometry.cell_size
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		var back: float = (house.z1 - 1) * cell + Hd2dCityHouseMesh.GAP
		if absf(point.z - back) > 0.001:
			continue
		for notch: int in house.notches:
			if point.x >= notch * cell - 0.001 and point.x <= (notch + 2) * cell + 0.001:
				return true
	return false


## 挂牌挂在门框外，不压门框（主导转用户 2026-10-27：牌板压住门框右半边，门框看着偏左）；
## 门框放不下时整套按比例缩小，不再一侧裁一侧不裁。
func test_sign_outside_gate_frame() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var board: float = Hd2dSceneDesc.number(
		Hd2dSceneDesc.section(Hd2dSceneDesc.section(reader.city_signs(), "hang"), "board"),
		"width_m",
		1.2
	)
	var checked: int = 0
	for id: int in FLAT_PORTS + [2, 0]:
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var maker: Hd2dCitySigns = Hd2dCitySigns.new(
			reader.city_signs(), ArtResolver.new("user://missing-data")
		)
		maker.wall_front = geometry.sign_wall_front
		maker.gate_halves = geometry.gate_halves
		var signs: Node3D = maker.build(geometry.map)
		for sign: Node in signs.get_children():
			var building: int = sign.get_meta(&"building_id")
			for door: Dictionary in geometry.map.doors:
				var owner: int = door["building_id"]
				if owner != building:
					continue
				var x: int = door["x"]
				var y: int = door["y"]
				var at: Vector2i = Vector2i(x, y)
				var half: float = 0.0
				for rise: int in range(1, 4):
					var value: float = geometry.gate_halves.get(Vector2i(at.x, at.y + rise), 0.0)
					half = maxf(half, value)
				if half <= 0.0:
					continue
				var node: Node3D = sign
				var inner: float = node.position.x - board * 0.5 - maker.anchor(at).x
				assert_gte(inner, half, "港 %d 建筑 %d 牌板内沿在门框外" % [id, building])
				checked += 1
		signs.free()
		_drop()
	gut.p("核对挂牌 %d 块" % checked)
	assert_gt(checked, 0, "有设施门挂牌")


## 设施门门楼凸出墙面的深度（没有门楼时为 0，门框贴在墙面上）。
func _porch_depth(geometry: Hd2dCityGeometry) -> float:
	var spec: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "gate_porch")
	return Hd2dSceneDesc.number(spec, "depth", 0.0)


## 设施门是凸出墙面的石砌门楼（用户 2026-10-27：门框像补丁贴在墙上）：门楼正面以门为中、左右对称，
## 不出墙角，上沿到檐口；门楼范围内不开窗；石材按户墙同一系列。
func test_gate_porch() -> void:
	var checked: int = 0
	for id: int in [4, 2] + FLAT_PORTS.slice(1, 4):
		var before: int = get_child_count()
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var depth: float = _porch_depth(geometry)
		assert_gt(depth, 0.15, "港 %d 门楼凸出墙面" % id)
		var stone: Dictionary[float, Array] = {}
		var decals: PackedVector3Array = []
		var stack: Array[Node] = []
		for index: int in range(before, get_child_count()):
			stack.append(get_child(index))
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			for child: Node in node.get_children():
				stack.append(child)
			if node is MeshInstance3D and _is_gate(node):
				var gate: MeshInstance3D = node
				for point: Vector3 in gate.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					decals.append(gate.global_transform * point)
			if node is MeshInstance3D and String(node.name).begins_with("Houses_wall_ashlar"):
				var instance: MeshInstance3D = node
				for point: Vector3 in instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					var world: Vector3 = instance.global_transform * point
					var key: float = snappedf(world.z, 0.01)
					if not stone.has(key):
						stone[key] = []
					stone[key].append(world)
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			for notch: int in house.notches:
				if house.door_keys.get(notch, "") != "door_gate":
					continue
				var middle: float = (notch + 1.0) * geometry.cell_size
				var plane: float = snappedf(house.wz1 + depth, 0.01)
				var front: Array = stone[plane] if stone.has(plane) else []
				var low: float = INF
				var high: float = -INF
				var top: float = 0.0
				for raw: Variant in front:
					var point: Vector3 = raw
					if point.x < house.wx0 - 0.001 or point.x > house.wx1 + 0.001:
						continue
					low = minf(low, point.x)
					high = maxf(high, point.x)
					top = maxf(top, point.y)
				assert_lt(low, INF, "港 %d 门 %d 有门楼正面" % [id, notch])
				assert_almost_eq(
					middle - low, high - middle, 0.01, "港 %d 门 %d 门楼左右对称" % [id, notch]
				)
				assert_gte(low, house.wx0 - 0.001, "门楼不出左墙角")
				assert_lte(high, house.wx1 + 0.001, "门楼不出右墙角")
				assert_almost_eq(top, house.eave, 0.01, "港 %d 门 %d 门楼上沿到檐口" % [id, notch])
				# 门楼正面只贴拱门（拱圈外缘半径 80 像素，门框贴图半宽 128 像素），外圈方石与浮雕横带不贴。
				var reach: float = 0.0
				for point: Vector3 in decals:
					if (
						absf(point.z - house.wz1 - _gate_plane(geometry)) < 0.01
						and absf(point.x - middle) < 3.0
					):
						reach = maxf(reach, absf(point.x - middle))
				assert_gt(reach, 0.0, "港 %d 门 %d 门楼上贴了拱门" % [id, notch])
				assert_lte(reach, (high - middle) * 0.64, "港 %d 门 %d 不贴外圈方石" % [id, notch])
				checked += 1
		_drop()
	gut.p("核对门楼 %d 座" % checked)
	assert_gt(checked, 0, "有设施门门楼")


## 设施门拱门（或门框贴花）正面离墙面的距离：有门楼时为门楼凸出加拱石凸出，没有时为贴花间隙。
func _gate_plane(geometry: Hd2dCityGeometry) -> float:
	var spec: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "gate_porch")
	var arch: Dictionary = Hd2dSceneDesc.section(spec, "arch")
	if arch.is_empty():
		return _porch_depth(geometry) + Hd2dCityHouseMesh.GAP
	return _porch_depth(geometry) + Hd2dSceneDesc.number(arch, "relief", 0.03)


func _is_gate(node: Node) -> bool:
	var name: String = String(node.name)
	return name == "Houses_decal_door_gate" or name == "Houses_relief_door_gate"


## 门扇轮廓与拱洞轮廓一致（用户 2026-10-27 验收硬标准）：门扇那一面的每个顶点都落在同一深度的洞壁轮廓
## 顶点上；门扇下沿落地，上沿到拱顶。
func test_door_matches_arch() -> void:
	var checked: int = 0
	for id: int in FLAT_PORTS + [2, 25]:
		var before: int = get_child_count()
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var spec: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "gate_porch")
		var arch: Dictionary = Hd2dSceneDesc.section(spec, "arch")
		var back: float = Hd2dSceneDesc.number(arch, "door_back", 0.8)
		var doors: Dictionary = {}
		var walls: Dictionary = {}
		var stack: Array[Node] = []
		for index: int in range(before, get_child_count()):
			stack.append(get_child(index))
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			for child: Node in node.get_children():
				stack.append(child)
			if not node is MeshInstance3D:
				continue
			var instance: MeshInstance3D = node
			var name: String = String(node.name)
			var target: Dictionary = {}
			if name == "Houses_relief_door_gate":
				target = doors
			elif name.begins_with("Houses_wall_ashlar"):
				target = walls
			else:
				continue
			for point: Vector3 in instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				target[(instance.global_transform * point).snapped(Vector3.ONE * 0.001)] = true
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			for notch: int in house.notches:
				if house.door_keys.get(notch, "") != "door_gate":
					continue
				var plane: float = house.wz1 + _porch_depth(geometry) - back
				var middle: float = (notch + 1.0) * geometry.cell_size
				var door: Array[Vector3] = _near(doors, plane, middle)
				var hole: Array[Vector3] = _near(walls, plane, middle)
				assert_gt(door.size(), 10, "港 %d 门 %d 有门扇面" % [id, notch])
				var low: float = INF
				var high: float = 0.0
				for point: Vector3 in door:
					assert_true(hole.has(point), "港 %d 门 %d 门扇顶点 %s 在拱洞轮廓上" % [id, notch, point])
					low = minf(low, point.y)
					high = maxf(high, point.y)
				var top: float = 0.0
				for point: Vector3 in hole:
					top = maxf(top, point.y)
				assert_almost_eq(low, 0.0, 0.002, "门扇下沿落地")
				assert_almost_eq(high, top, 0.002, "门扇上沿到拱顶")
				checked += 1
		_drop()
	gut.p("核对门扇与拱洞 %d 座" % checked)
	assert_gt(checked, 0, "有设施门")


## points 里 z 在 plane（±2 毫米）、离 middle 两米内的点。
func _near(points: Dictionary, plane: float, middle: float) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for raw: Variant in points:
		var point: Vector3 = raw
		if absf(point.z - plane) < 0.002 and absf(point.x - middle) < 2.0:
			found.append(point)
	return found


## RC-051 复看（主导 2026-11-22）：主角站在设施门侧前方、拱券落进主角身边的屏幕淡出圈时，拱石被抖动淡掉一段
## （伊斯坦布尔酒馆门，主角在 56,56）。门上拱石、小柱与门扇的材质不参加屏幕圆淡出，整栋挡人的半透明盒照旧。
func test_gate_arch_not_in_circle_fade() -> void:
	var checked: int = 0
	for id: int in [2, 4]:
		var before: int = get_child_count()
		var geometry: Hd2dCityGeometry = _city(id)
		if geometry == null:
			return
		var stack: Array[Node] = []
		for index: int in range(before, get_child_count()):
			stack.append(get_child(index))
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			for child: Node in node.get_children():
				stack.append(child)
			if not node is MeshInstance3D or not _is_gate(node):
				continue
			var instance: MeshInstance3D = node
			var material: ShaderMaterial = instance.material_override as ShaderMaterial
			assert_not_null(material, "港 %d 门拱有材质" % id)
			if material == null:
				continue
			var circle: bool = material.get_shader_parameter(&"circle_fade")
			assert_false(circle, "港 %d %s 不参加屏幕圆淡出" % [id, node.name])
			assert_true(geometry.fade_materials.has(material), "港 %d 门拱仍登记在淡出材质里（整栋挡人照旧半透明）" % id)
			checked += 1
		_drop()
	assert_gt(checked, 0, "核对到门拱材质")
