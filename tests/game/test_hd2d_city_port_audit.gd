# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-10-27 派单（先交付能正常游玩的版本）：六位主角起始港与六条路线高频港逐港核查 HD-2D 城市。
# 每港按真实地图、本区映射表与美术搭城市几何：
# - 人物会站上的格（落脚格）没有盒体，也没有被道具低模的占地压到（低模比一格大时要转向或缩小）；
# - 从码头门下进城处出发，人物走得到的门；走不到的列出来（原版地图本身的问题不算本视图的错）。
extends GutTest

## 六位主角起始港（0、1、2、8、29、33）、六条路线的高频港与已启用分户建筑的南欧、北欧、伊斯兰全部港。
const PORTS: Array[int] = [
	0,
	1,
	2,
	3,
	4,
	5,
	6,
	7,
	8,
	9,
	10,
	11,
	12,
	13,
	14,
	15,
	16,
	17,
	18,
	19,
	20,
	21,
	22,
	23,
	24,
	26,
	27,
	28,
	29,
	30,
	31,
	32,
	33,
	34,
	35,
	36,
	37,
	38,
	39,
	40,
	41,
	42,
	50,
	72,
	73,
	74,
	75,
	76,
	77,
	78,
	79,
	80,
	98,
	99,
	103
]


func _map(port: int) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % port)
	if directory.is_empty() or not PackFiles.exists(path):
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func test_route_ports() -> void:
	if OS.get_environment("NEWKOUKAI2_DATA").is_empty():
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var art: ArtResolver = ArtResolver.new()
	var violations: Array[String] = []
	for port: int in PORTS:
		var map: CityMapDef = _map(port)
		assert_not_null(map, "港 %d 有城市地图" % port)
		if map == null:
			continue
		var region: StringName = reader.culture_region("original:port:%d" % port)
		var table: Dictionary = reader.tileset(map.tileset_id)
		assert_false(table.is_empty(), "港 %d 组 %d 有映射表" % [port, map.tileset_id])
		var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, table, 1.0, art, region)
		geometry.prop_rules = reader.city_props()
		var root: Node3D = geometry.build()
		assert_gt(root.get_child_count(), 0, "港 %d 搭出几何" % port)
		var before: int = violations.size()
		var feet: Dictionary = _feet(map)
		for cell: Vector2i in feet:
			if geometry.is_solid(cell):
				violations.append("港 %d 落脚格 %s 有盒体" % [port, cell])
		var props: int = root.get_node("Props").get_child_count() if root.has_node("Props") else 0
		for rect: Rect2 in geometry.prop_footprints:
			for cell: Vector2i in _covered(rect):
				if feet.has(cell):
					violations.append("港 %d 道具低模压到落脚格 %s" % [port, cell])
		var lost: Array[int] = _unreachable(map)
		gut.p(
			(
				"NK2_PORT %d region=%s tileset=%d props=%d models=%d unreachable_doors=%s"
				% [port, region, map.tileset_id, props, geometry.prop_footprints.size(), lost]
			)
		)
		for index: int in range(before, violations.size()):
			gut.p("NK2_VIOLATION %s" % violations[index])
		root.free()
	assert_eq(violations, [] as Array[String])


## 人物两脚所在的格（左上格的下一行两格）：能站的左上格与门格。
func _feet(map: CityMapDef) -> Dictionary:
	var feet: Dictionary = {}
	for y: int in map.height - 1:
		for x: int in map.width - 1:
			var top_left: Vector2i = Vector2i(x, y)
			if CityMapRules.is_blocked(map, top_left) and CityMapRules.door_at(map, top_left) < 0:
				continue
			feet[top_left + Vector2i(0, 1)] = true
			feet[top_left + Vector2i(1, 1)] = true
	return feet


## 包围矩形压进去超过道具容差的格。
func _covered(rect: Rect2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var slack: float = Hd2dCityPropModels.FIT_SLACK + 0.01
	var inner: Rect2 = rect.grow(-slack)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return cells
	for y: int in range(floori(inner.position.y), ceili(inner.end.y)):
		for x: int in range(floori(inner.position.x), ceili(inner.end.x)):
			cells.append(Vector2i(x, y))
	# 道具自己的格（矩形中心所在格）不算。
	var own: Vector2i = Vector2i(floori(rect.get_center().x), floori(rect.get_center().y))
	cells.erase(own)
	return cells


## 从第一道门出发、按四邻走能站的左上格，走不到的门的建筑号。
func _unreachable(map: CityMapDef) -> Array[int]:
	var lost: Array[int] = []
	if map.doors.is_empty():
		return lost
	# 进城站在码头（建筑 3）门下一格（CityWalkRules.enter）；没有码头门时从第一道门出发。
	var first: Dictionary = map.doors[0]
	for door: Dictionary in map.doors:
		var building: int = door["building_id"]
		if building == 3:
			first = door
			break
	var start_x: int = first["x"]
	var start_y: int = first["y"]
	var start: Vector2i = Vector2i(start_x, start_y + 1)
	var seen: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if seen.has(next):
				continue
			var door: bool = CityMapRules.door_at(map, next) >= 0
			if CityMapRules.is_blocked(map, next) and not door:
				continue
			seen[next] = true
			queue.append(next)
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		var cell: Vector2i = Vector2i(x, y)
		if cell.x >= 0 and cell.x < map.width and not seen.has(cell):
			lost.append(building)
	return lost
