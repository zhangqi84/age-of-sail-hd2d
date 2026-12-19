# hd2d.md §11.4 V2-B：剧情直接单挑用的城市侧视取景（CitySideFraming）。
# 在当前港口取港务所门前的一段街道，裁出“门前街道一行往北若干行”的建筑做背景、往南几行铺平做前景地面，
# 用与城市视图相同的映射表、文化区美术、门贴花搭建（不建设施挂牌，RC-359）；城市视图不显示时也能单独搭建。
# 单挑中心（两名人物之间）在返回节点的原点，人物沿 x 轴相对站立，镜头从 +z 方向低俯角看过来。
# 不在港内（或当前港没有城市地图）时返回 null，由单挑视图退回甲板。只读状态，不抽随机。
class_name Hd2dCitySideFraming
extends RefCounted

## 港务所的建筑号（与 CityWalkRules.enter 的进港站位相同）。
const HARBOR_BUILDING: int = 3
## 单挑那一行以北保留的行数（背景建筑）。
const ROWS_BEHIND: int = 12
## 单挑那一行以南铺平的行数（镜头前的地面，不立盒体，免得挡住人物）。
const ROWS_FRONT: int = 5
## 单挑中心左右各保留的列数。
const HALF_WIDTH: int = 16
## RC-433：两人在单挑那一行占的列（相对左脚格）。最远站位 ±2.3 米加半个身宽，落在左脚格左 2 格到右 3 格。
const FIGHT_FROM: int = -2
const FIGHT_TO: int = 3
## 进港站位那一行站不开两人时，就近换行、换列找站位的范围（往南的行数、左右的列数）。
const SEARCH_ROWS: int = 3
const SEARCH_COLUMNS: int = 6


## 搭建当前港口的侧视取景；不在港内或没有地图时返回 null。at 给出时以该格为单挑那一行的左脚格
## （截图夹具对照别处的建筑用），缺省按港务所门前。
static func build(
	data: GameData,
	state: GameState,
	desc_reader: Hd2dSceneDesc,
	art: ArtResolver,
	at: Vector2i = Vector2i(-1, -1)
) -> Node3D:
	if data == null or state == null or state.world.current_port_id < 0:
		return null
	var port_id: int = state.world.current_port_id
	var map: CityMapDef = data.city_map(port_id)
	if map == null:
		return null
	var spot: Vector2i = at if at.x >= 0 else fight_cell(map)
	if spot.x < 0:
		return null
	var port: PortDef = data.port(port_id)
	var region: StringName = desc_reader.culture_region(port.key if port != null else "")
	var parts: Dictionary = {
		"map": map,
		"table": desc_reader.tileset(map.tileset_id),
		"reader": desc_reader,
		"art": art,
		"region": region,
	}
	var root: Node3D = _assemble(parts, spot, false)
	# RC-433：从单挑镜头实测原站位两人有没有被挡；不挡就不动（定过的画面不变），挡了才就近换到两人那一段
	# 整段可走的一行；找不到时仍用原站位，把那一段不能站的格铺成街面。
	var moved: bool = false
	var flattened: bool = false
	if at.x < 0:
		var camera: Dictionary = Hd2dSceneDesc.section(desc_reader.scene(&"duel"), "camera")
		if not Hd2dDuelSight.new(camera).occluders(root).is_empty():
			var near: Vector2i = nearest_clear(map, spot)
			moved = near.x >= 0
			flattened = not moved
			spot = near if moved else spot
			root.free()
			root = _assemble(parts, spot, flattened)
	root.set_meta(&"port_id", port_id)
	root.set_meta(&"region", region)
	root.set_meta(&"fight_cell", spot)
	root.set_meta(&"fight_moved", moved)
	root.set_meta(&"fight_flattened", flattened)
	return root


## 按单挑那一行的左脚格 spot 搭取景：裁段、搭几何，单挑中心落在返回节点的原点。
## parts：map、table（映射表）、reader（场景描述）、art、region。flatten 时两人那一段不能站的格铺成街面。
static func _assemble(parts: Dictionary, spot: Vector2i, flatten: bool) -> Node3D:
	var map: CityMapDef = parts["map"]
	var reader: Hd2dSceneDesc = parts["reader"]
	var art: ArtResolver = parts["art"]
	var region: StringName = parts["region"]
	var table: Dictionary = parts["table"]
	var origin: Vector2i = Vector2i(
		clampi(spot.x - HALF_WIDTH, 0, map.width - 1), maxi(0, spot.y - ROWS_BEHIND)
	)
	var part: CityMapDef = crop(map, spot, origin, flatten)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(part, table, 1.0, art, region)
	var local: Vector2i = spot - origin
	# 按整张图的格写的配置（伦敦、阿姆斯特丹城堡段 Hd2dCityCastle）按裁段原点平移。
	geometry.set_meta(Hd2dCityCastle.CROP_ORIGIN, origin)
	geometry.prop_quiet = quiet_cells(part, local)
	var sign_maker: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(part, sign_maker)
	Hd2dCitySigns.bind_to(sign_maker, geometry)
	geometry.prop_rules = reader.city_plan(geometry.art)
	var root: Node3D = Node3D.new()
	root.name = "CitySideFraming"
	var content: Node3D = Node3D.new()
	content.name = "Street"
	content.add_child(geometry.build())
	# RC-359（主导 11-23 选甲）：不建设施挂牌。单挑镜头下牌面在顶栏底板后面，只会露出一截金色下沿；
	# 门上贴花（door_decals）照旧，挂牌仍参与开窗让位（bind_to），城市行走不受影响。
	# 单挑中心：单挑那一行的格心，两脚格之间。
	content.position = -Vector3(local.x + 1.0, 0.0, local.y + 0.5)
	root.add_child(content)
	return root


## 单挑那一行的左脚格：进港站位（港务所门位下一行）人物的两脚所在行；没有港务所门时为 (-1, -1)。
static func fight_cell(map: CityMapDef) -> Vector2i:
	for door: Dictionary in map.doors:
		if door["building_id"] != HARBOR_BUILDING:
			continue
		var x: int = door["x"]
		var y: int = door["y"]
		var cell: Vector2i = Vector2i(x, y)
		if not Hd2dCitySigns.is_valid_door(map, cell, HARBOR_BUILDING):
			break
		return Vector2i(cell.x, mini(cell.y + 2, map.height - 1))
	return Vector2i(-1, -1)


## RC-433：从 entry 起就近（往南 SEARCH_ROWS 行、左右 SEARCH_COLUMNS 列，按挪动格数由近到远）找两人那一段
## 整段可走的左脚格；找不到为 (-1, -1)。
static func nearest_clear(map: CityMapDef, entry: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_cost: int = -1
	for dy: int in SEARCH_ROWS + 1:
		for dx: int in range(-SEARCH_COLUMNS, SEARCH_COLUMNS + 1):
			var cost: int = dy + absi(dx)
			var spot: Vector2i = entry + Vector2i(dx, dy)
			if (best_cost < 0 or cost < best_cost) and fight_clear(map, spot):
				best = spot
				best_cost = cost
	return best


## 两人站位那一段（左脚格的 FIGHT_FROM～FIGHT_TO 列）都能走，镜头前还留得下铺平的 ROWS_FRONT 行。
static func fight_clear(map: CityMapDef, spot: Vector2i) -> bool:
	if spot.y + ROWS_FRONT >= map.height:
		return false
	for x: int in range(spot.x + FIGHT_FROM, spot.x + FIGHT_TO + 1):
		if blocked(map, Vector2i(x, spot.y)):
			return false
	return true


## 这一格人站不上去：城市行走按两脚成对判定，这一格当左脚、当右脚都站不住才算（地图外算站不上）。
static func blocked(map: CityMapDef, cell: Vector2i) -> bool:
	var head: Vector2i = cell + Vector2i(0, -1)
	return (
		CityMapRules.is_blocked(map, head) and CityMapRules.is_blocked(map, head + Vector2i(-1, 0))
	)


## 不摆道具的格：两人站的那一段与镜头前铺平的各行（段内坐标）。
static func quiet_cells(part: CityMapDef, local: Vector2i) -> Dictionary:
	var cells: Dictionary = {}
	for x: int in range(local.x + FIGHT_FROM, local.x + FIGHT_TO + 1):
		cells[Vector2i(x, local.y)] = true
	for y: int in range(local.y + 1, part.height):
		for x: int in part.width:
			cells[Vector2i(x, y)] = true
	return cells


## 裁出 origin 起、到单挑那一行以南 ROWS_FRONT 行为止的一段地图；单挑那一行以南全部铺成单挑格的图块
## （街面），门位只保留落在段内的、坐标平移到段内。碰撞元数据不变，可走判定与原图一致。
static func crop(
	map: CityMapDef, spot: Vector2i, origin: Vector2i, flatten: bool = false
) -> CityMapDef:
	var last_x: int = mini(map.width - 1, spot.x + 1 + HALF_WIDTH)
	var last_y: int = spot.y + ROWS_FRONT
	var part: CityMapDef = CityMapDef.new()
	part.id = map.id
	part.map_id = map.map_id
	part.tileset_id = map.tileset_id
	part.width = last_x - origin.x + 1
	part.height = last_y - origin.y + 1
	part.collision_meta = map.collision_meta.duplicate()
	var street: int = map.tiles[spot.y * map.width + spot.x]
	for y: int in range(origin.y, last_y + 1):
		for x: int in range(origin.x, last_x + 1):
			var inside: bool = y <= spot.y and y < map.height
			# RC-433 兜底（flatten）：就近找不到整段可走的站位时，两人那一段不能站的格也铺成街面。
			var fight: bool = y == spot.y and x >= spot.x + FIGHT_FROM and x <= spot.x + FIGHT_TO
			if flatten and fight and blocked(map, Vector2i(x, y)):
				inside = false
			part.tiles.append(map.tiles[y * map.width + x] if inside else street)
	for door: Dictionary in map.doors:
		var door_x: int = door["x"]
		var door_y: int = door["y"]
		var cell: Vector2i = Vector2i(door_x, door_y) - origin
		if cell.x < 0 or cell.y < 0 or cell.x + 1 >= part.width or cell.y + 1 >= part.height:
			continue
		part.doors.append({"building_id": door["building_id"], "x": cell.x, "y": cell.y})
	return part
