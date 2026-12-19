# 十六世纪街坊。按门切开宽地块，按实测门线布置门廊和屋面。米制、+Z 朝街。
class_name Hd2dCityFrontage
extends RefCounted


## 一端有门、另一端空出至少三格的大户，分成临门主屋和独立侧屋。
## 不跨门分割，不改门格或通行。相邻小屋有自己的遮挡框。
static func divide(spans: Array[Vector2i], columns: Array[int]) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for span: Vector2i in spans:
		var center: int = -1
		for column: int in columns:
			if column >= span.x and column < span.y:
				if center >= 0:
					center = -1
					break
				center = column + 1
		var cut: int = center * 2 - (span.x if center * 2 < span.x + span.y else span.y)
		if center > 0 and mini(cut - span.x, span.y - cut) >= 3:
			result.append(Vector2i(span.x, cut))
			result.append(Vector2i(cut, span.y))
		else:
			result.append(span)
	return result


## 从门扇中部向南拉 44° 视线，连挂牌一侧一起留空。按真正的门面行计算。
static func limit(h: Hd2dCityHouses.House, g: Hd2dCityGeometry) -> float:
	var cap: float = INF
	for key: Variant in g._door_faces:
		var face: Vector2i = key
		if face.x - 1 >= h.x1 or face.x + 4 <= h.x0 or face.y >= h.z0:
			continue
		cap = minf(cap, 1.0 + (h.z0 - face.y - 1) * g.cell_size * tan(deg_to_rad(44.0)))
	return cap


## 对带门户先固定门轴。GLB 门中心是局部 x=0，门前踏步居中。
static func axis(h: Hd2dCityHouses.House, cell: float) -> float:
	if not h.notches.is_empty():
		return (h.notches[0] + 1) * cell
	for x: int in h.door_keys:
		if h.door_keys[x] != Hd2dCityGeometry.DRAWN_DOOR_DECAL:
			return (x + 1) * cell
	return (h.wx0 + h.wx1) * 0.5


## 一体烘焙的模型只含一个表面。门框以内保留基本人尺度，左右墙各自适配。
## 进深不够让视线越过时先把北缘往南退，仍然不足的地块使用低檐型号。
static func fit(
	node: MeshInstance3D,
	h: Hd2dCityHouses.House,
	g: Hd2dCityGeometry,
	entry: Dictionary,
	lift: float
) -> void:
	var original: Mesh = node.mesh
	var box: AABB = original.get_aabb()
	var wide: float = h.wx1 - h.wx0
	var deep: float = h.wz1 - h.wz0
	var door: float = axis(h, g.cell_size)
	# 双门共顶时按两个实际门轴分段适配，避免只对齐第一扇门。
	var second: float = Hd2dSceneDesc.number(entry, "second_axis", 0.0)
	var spacing: float = 0.0
	if second > 0.0 and second < box.end.x and h.notches.size() == 2:
		door = (mini(h.notches[0], h.notches[1]) + 1) * g.cell_size
		spacing = absi(h.notches[1] - h.notches[0]) * g.cell_size
	var ht: float = Hd2dSceneDesc.number(entry, "height", box.size.y)
	var unit: float = clampf(wide / box.size.x, 0.79, 1.08)
	var tall: float = minf(ht, box.size.y * unit)
	var clearance: float = limit(h, g)
	var sight: Dictionary = Hd2dSceneDesc.section(g.houses.spec, "door_sight")
	if sight.has("enabled") and not Hd2dSceneDesc.flag(sight, "enabled", true):
		clearance = INF
	var setback: float = clampf((tall - clearance) / 0.96568, 0.0, maxf(0, deep - 3.1))
	tall = minf(tall, maxf(2.92, clearance + setback * 0.96568))
	var xscale: float = minf(1.07, minf(door - h.wx0, h.wx1 - door) / 1.07)
	var left: float = door - h.wx0 - 0.025
	var right: float = h.wx1 - door - 0.025
	var zscale: float = (deep - setback - 0.04) / box.size.z
	var knee: float = minf(2.25, box.size.y * 0.72)
	var door_high: float = minf(knee * 1.02, tall * 0.78)
	var source_arrays: Array = ModelCpuData.surface_arrays(original, 0)
	if source_arrays.size() <= Mesh.ARRAY_VERTEX:
		return
	var arrays: Array = source_arrays.duplicate()
	var source_points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var points: PackedVector3Array = source_points.duplicate()
	for i: int in points.size():
		var p: Vector3 = points[i]
		var reach: float = box.end.x if p.x > 0.0 else -box.position.x
		var side: float = right if p.x > 0.0 else left
		var core: float = minf(0.76, side * 0.69)
		var half: float = core * xscale
		var x: float = absf(p.x)
		if spacing > 0.0 and p.x > 0.0:
			x = x * (spacing / second) if x <= second else remap(x, second, reach, spacing, side)
		else:
			x = x * xscale if x <= core else remap(x, core, reach, half, side)
		var y: float = p.y - box.position.y
		y = (
			remap(y, 0.0, knee, 0.0, door_high)
			if y <= knee
			else remap(y, knee, box.size.y, door_high, tall)
		)
		points[i] = Vector3(signf(p.x) * x, y, (p.z - box.end.z) * zscale)
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	node.mesh = mesh
	node.transform = Transform3D(Basis.IDENTITY, Vector3(door, lift, h.wz1 - 0.02))
	h.eave = tall
	h.slope = 0.0
	h.set_meta(&"street_door", node.position)
	if spacing > 0.0:
		h.set_meta(&"second_door", node.position + Vector3.RIGHT * spacing)
	h.set_meta(&"street_box", node.transform * mesh.get_aabb())


## 中央门楼也走民居的预热、材质和幽灵通路，跨场景裁切时按地图原点平移。
static func gate(owner: Hd2dCityHouses, entries: Array[Dictionary]) -> Array:
	for item: Dictionary in entries:
		if Hd2dSceneDesc.text(item, "fit", "") != "palace":
			continue
		var geo: Hd2dCityGeometry = owner.geometry
		var id: String = Hd2dSceneDesc.text(item, "model", "")
		var scene: PackedScene = Hd2dCityHouseModels._scene(geo.art, id)
		if scene == null:
			return []
		var shift: Vector2 = Vector2(Hd2dCityCastle._origin(geo)) * geo.cell_size
		var x: float = Hd2dSceneDesc.number(item, "center", 0) - shift.x
		var z: float = Hd2dSceneDesc.number(item, "front", 0) - shift.y
		var scale: float = Hd2dSceneDesc.number(item, "meters", 1.0)
		var box: AABB = Hd2dCityHouseModels.model_box(geo.art, id, item)
		var area: Rect2 = Rect2(
			x + box.position.x * scale,
			z - box.size.z * scale,
			box.size.x * scale,
			box.size.z * scale
		)
		var h: Hd2dCityHouses.House = Hd2dCityCastle._part(area, box.size.y * scale)
		h.x0 = floori(area.position.x)
		h.z0 = floori(area.position.y)
		h.set_meta(Hd2dCityHouseModels.PICK_META, id)
		owner.castle_parts.append(h)
		return [h, item, scene]
	return []


## 北面城外的三排远景只在扩展取景范围内可见。禁行边界、寻路和门牌都留在原地图。
static func skyline(owner: Hd2dCityHouses, entries: Array[Dictionary], out: Array) -> void:
	var geo: Hd2dCityGeometry = owner.geometry
	if geo.has_meta(Hd2dCityCastle.CROP_ORIGIN):
		return
	for entry: Dictionary in entries:
		if Hd2dSceneDesc.text(entry, "fit", "") != "skyline":
			continue
		var ids: Array[String] = Hd2dCityHouseModels.model_ids(entry)
		for row: int in 3:
			for i: int in range(-1, ceili(geo.map.width / 7.0) + 1):
				var id: String = ids[posmod(i + row, ids.size())]
				var scene: PackedScene = Hd2dCityHouseModels._scene(geo.art, id)
				if scene == null:
					continue
				var left: float = 7.0 * i + 2.8 * row
				var high: float = 5.0 + posmod(i * 7 + row, 4) * 0.8
				var area: Rect2 = Rect2(left, -10.0 - row * 9, 6.9, 6.3)
				var h: Hd2dCityHouses.House = Hd2dCityCastle._part(area, high)
				h.set_meta(Hd2dCityHouseModels.PICK_META, id)
				out.append([h, {"model": id, "height": high}, scene])


## 整城美术层按地图米制原点导出，庭院、树和市集共用地图的地块坐标。
static func sites(owner: Hd2dCityHouses, entries: Array[Dictionary], out: Array) -> void:
	# 侧视截取后街面已重新清场。整城合批的摊棚和树木不能再覆盖到演员前面。
	if owner.geometry.has_meta(Hd2dCityCastle.CROP_ORIGIN):
		return
	for entry: Dictionary in entries:
		if Hd2dSceneDesc.text(entry, "fit", "") != "site":
			continue
		var id: String = Hd2dSceneDesc.text(entry, "model", "")
		var scene: PackedScene = Hd2dCityHouseModels._scene(owner.geometry.art, id)
		if scene == null:
			continue
		var box: AABB = Hd2dCityHouseModels.model_box(owner.geometry.art, id, entry)
		var rect: Rect2 = Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		var part: Hd2dCityHouses.House = Hd2dCityCastle._part(rect, box.size.y)
		part.set_meta(Hd2dCityHouseModels.PICK_META, id)
		out.append([part, entry, scene])


static func far_ground(width: float, margin: float, texture: Texture2D) -> MeshInstance3D:
	var floor_mesh: BoxMesh = BoxMesh.new()
	floor_mesh.size = Vector3(width, 0.14, margin)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = Color("8e846f")
	material.albedo_texture = texture
	material.uv1_scale = Vector3(width / 4.0, margin / 4.0, 1.0)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Castle_court"
	node.set_meta(&"chunk", "castle")
	node.mesh = floor_mesh
	node.material_override = material
	node.position = Vector3(width / 2, -0.08, -margin / 2)
	return node


## 合并绘制的景观按单棵树或单个摊位做遮挡，裁段地图仍取原城坐标。
static func plant(geometry: Hd2dCityGeometry) -> bool:
	var plots: Variant = geometry.houses.spec.get("planted_site")
	if not plots is Array:
		return false
	if geometry.has_meta(Hd2dCityCastle.CROP_ORIGIN):
		return true
	var shift: Vector2 = Vector2(Hd2dCityCastle._origin(geometry))
	for row: Array in plots:
		var start: Vector2 = (
			Vector2(Hd2dCityHouses.real(row[0]), Hd2dCityHouses.real(row[1])) - shift
		)
		var end: Vector2 = Vector2(Hd2dCityHouses.real(row[2]), Hd2dCityHouses.real(row[3])) - shift
		var flat: Vector2 = (start + end) * 0.5
		var box: AABB = AABB(
			Vector3(start.x, 0.0, start.y),
			Vector3(end.x - start.x, Hd2dCityHouses.real(row[4]), end.y - start.y)
		)
		geometry.tree_spots.append(
			[Vector2i(flat), flat, maxf(box.size.x, box.size.z) * 0.5, "site", box]
		)
	return true


static func offset(geometry: Hd2dCityGeometry) -> Vector3:
	var origin: Vector2i = Hd2dCityCastle._origin(geometry)
	return Vector3(origin.x, 0.0, origin.y) * geometry.cell_size


static func finish_castle(
	nodes: Array[MeshInstance3D],
	geometry: Hd2dCityGeometry,
	spec: Dictionary,
	origin: Vector2i,
	size: float,
	walk: Texture2D
) -> void:
	var margin: float = Hd2dSceneDesc.number(spec, "north_margin", 0)
	if margin > 0 and origin == Vector2i.ZERO:
		nodes.append(far_ground(geometry.map.width * size, margin, walk))
	for node: MeshInstance3D in nodes:
		node.position -= Vector3(origin.x, 0.0, origin.y) * size


static func append_fixed(owner: Hd2dCityHouses, entries: Array[Dictionary], out: Array) -> void:
	var palace: Array = gate(owner, entries)
	if not palace.is_empty():
		out.append(palace)
		skyline(owner, entries, out)
	sites(owner, entries, out)


static func place_part(
	node: MeshInstance3D,
	house: Hd2dCityHouses.House,
	geometry: Hd2dCityGeometry,
	entry: Dictionary,
	lift: float,
	at: Transform3D
) -> Array[ShaderMaterial]:
	var fit_kind: String = Hd2dSceneDesc.text(entry, "fit", "")
	if fit_kind == "street":
		fit(node, house, geometry, entry, lift)
	elif fit_kind == "site":
		node.transform = at
		node.position -= offset(geometry)
	return geometry.tree_fade_materials if fit_kind == "site" else geometry.fade_materials


static func sight_blocked(
	house: Hd2dCityHouses.House, entry: Dictionary, houses: Hd2dCityHouses
) -> bool:
	if not entry.has("sight_below") or houses == null:
		return false
	return limit(house, houses.geometry) >= Hd2dSceneDesc.number(entry, "sight_below", 0)


static func rig_bounds(map: CityMapDef, cell_size: float, spec: Dictionary) -> Rect2:
	var margin: float = Hd2dSceneDesc.number(spec, "north_margin", 0.0)
	return Rect2(0, -margin, map.width * cell_size, map.height * cell_size + margin)


static func sign_wall_front(geometry: Hd2dCityGeometry, door: Vector2i) -> float:
	var column: int = door.x + 2
	var face: Vector2i = geometry.door_face(door)
	var row: int = face.y
	var house: Hd2dCityHouses.House = geometry.houses._covered.get(face)
	if house != null and column == house.x1 and door.x > house.x0:
		column = door.x - 1
	if column >= geometry.map.width or row < 0 or not geometry.is_solid(Vector2i(column, row)):
		return (door.y + 2.0) * geometry.cell_size
	var owner: Variant = geometry.houses._covered.get(Vector2i(column, row))
	while row + 1 < geometry.map.height and geometry.is_solid(Vector2i(column, row + 1)):
		var next: Vector2i = Vector2i(column, row + 1)
		if (
			geometry.houses.yards.has(next)
			or (owner != null and geometry.houses._covered.get(next) != owner)
		):
			break
		row += 1
	return (row + 1.0) * geometry.cell_size - geometry.houses.front_recess(Vector2i(column, row))
