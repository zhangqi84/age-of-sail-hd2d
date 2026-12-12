# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：主导 2026-11-19 印度三港验收：原版地图几乎全是空地，按直路长度分区时整张图成了主街，看不出路；
# 至少设施门前与主干道要看得出路。door_roads：从进城处连到各门的路网铺砖路，其余空地是土。
# 主导 2026-11-20：第乌 81、科泽科德 92 与三港统一地面，一并覆盖。
extends GutTest


func _port(id: int) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new()
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"india"
	)
	geometry.prop_rules = reader.city_props()
	return geometry


func test_india_roads_link_every_door() -> void:
	for id: int in [81, 82, 83, 85, 92]:
		var geometry: Hd2dCityGeometry = _port(id)
		if geometry == null:
			return
		add_child_autofree(geometry.build())
		var map: CityMapDef = geometry.map
		var road: String = "ground_street"
		var street: Dictionary = {}
		var open: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				var key: String = geometry.art_key(cell, "material")
				if key == road:
					street[cell] = true
				if key == road or key == "ground_dirt":
					open += 1
		var start: Vector2i = Vector2i(-1, -1)
		var fronts: Array[Vector2i] = []
		for door: Dictionary in map.doors:
			var x: int = door["x"]
			var y: int = door["y"]
			if x >= map.width or y + 1 >= map.height:
				continue
			var front: Vector2i = Hd2dCityRoads._front(geometry, Vector2i(x, y + 1))
			if not street.has(front):
				continue
			fronts.append(front)
			if door["building_id"] == 3:
				start = front
		assert_gt(start.x, -1, "港 %d 进城处在路上" % id)
		assert_gt(fronts.size(), 3, "港 %d 多数门前在路上" % id)
		# 路连成一片：从进城处沿砖路走得到每道在路上的门前。
		var seen: Dictionary = {start: true}
		var queue: Array[Vector2i] = [start]
		while not queue.is_empty():
			var cell: Vector2i = queue.pop_back()
			for step: Vector2i in Hd2dCityRoads.DIRS:
				var near: Vector2i = cell + step
				if street.has(near) and not seen.has(near):
					seen[near] = true
					queue.append(near)
		for front: Vector2i in fronts:
			assert_true(seen.has(front), "港 %d 门前 %s 连到进城处" % [id, front])
		# 是路不是满铺：砖路只占可铺地面的一小部分。
		assert_lt(street.size() * 100, open * 35, "港 %d 砖路不到地面的 35%%" % id)
		assert_gt(street.size() * 100, open * 3, "港 %d 砖路多于地面的 3%%" % id)
		gut.p("港 %d 砖路 %d 格 / 地面 %d 格，门前 %d 处" % [id, street.size(), open, fronts.size()])


## 主导 2026-11-19：果阿入口近景的棕榈挡画面，trees.entry_clear 让港务所门前一片不栽树。
func test_entry_front_has_no_trees() -> void:
	for id: int in [81, 82, 83, 85, 92]:
		var geometry: Hd2dCityGeometry = _port(id)
		if geometry == null:
			return
		add_child_autofree(geometry.build())
		var entry: Vector2i = Vector2i(-1, -1)
		for door: Dictionary in geometry.map.doors:
			if door["building_id"] == 3:
				var x: int = door["x"]
				var y: int = door["y"]
				entry = Vector2i(x, y)
				break
		assert_gt(entry.x, -1, "港 %d 有港务所门" % id)
		var clear: Rect2i = Rect2i(entry + Vector2i(-11, 1), Vector2i(24, 11))
		for tree: Array in geometry.tree_spots:
			var cell: Vector2i = tree[0]
			assert_false(clear.has_point(cell), "港 %d 进城处近景 %s 不栽树" % [id, cell])


## 主导 2026-11-19：果阿入口砖路上嵌着方形草皮、路中间出现成对的收边线。路网格不铺院子与屋周草皮；
## 同一街面材质的相邻两格石材标记一致，收边只出现在路与土地、草地的交界。
func test_road_has_no_grass_and_no_inner_curbs() -> void:
	for id: int in [81, 82, 83, 85, 92]:
		var geometry: Hd2dCityGeometry = _port(id)
		if geometry == null:
			return
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		var layers: Image = _layers(root)
		assert_not_null(layers, "港 %d 找得到地面层号图" % id)
		if layers == null:
			continue
		var map: CityMapDef = geometry.map
		var street: int = -1
		var grass_on_road: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				if Hd2dCityPaving.stone(geometry, cell) != 255:
					continue
				var pixel: Color = layers.get_pixel(x, y)
				if pixel.g < 0.5:
					grass_on_road += 1
				elif street < 0:
					street = roundi(pixel.r * 255.0)
		assert_eq(grass_on_road, 0, "港 %d 路网格都还是砖路（没被草皮盖掉）" % id)
		var inner: int = 0
		for y: int in map.height - 1:
			for x: int in map.width - 1:
				var here: Color = layers.get_pixel(x, y)
				if roundi(here.r * 255.0) != street:
					continue
				for next: Vector2i in [Vector2i(x + 1, y), Vector2i(x, y + 1)]:
					var other: Color = layers.get_pixel(next.x, next.y)
					if roundi(other.r * 255.0) == street and (other.g > 0.5) != (here.g > 0.5):
						inner += 1
						if inner <= 6:
							gut.p(
								(
									"港 %d 收边错位 %s(%s) | %s(%s)"
									% [
										id,
										Vector2i(x, y),
										geometry.category(Vector2i(x, y)),
										next,
										geometry.category(next)
									]
								)
							)
		assert_eq(inner, 0, "港 %d 同为街面的相邻格石材标记一致（路内部不画收边）" % id)


func _layers(root: Node) -> Image:
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = node
		var material: ShaderMaterial = mesh.material_override as ShaderMaterial
		if material == null:
			continue
		var texture: Variant = material.get_shader_parameter(&"cell_layers")
		if texture is Texture2D:
			var image: Texture2D = texture
			return image.get_image()
	return null


## 主导 2026-11-19：路网里夹着一两格宽的土条、草条，近看像路中间的方框。两段路之间的空地宽不超过
## GAP_CELLS 时补成路。
func test_no_narrow_strips_between_roads() -> void:
	for id: int in [81, 82, 83, 85, 92]:
		var geometry: Hd2dCityGeometry = _port(id)
		if geometry == null:
			return
		add_child_autofree(geometry.build())
		var map: CityMapDef = geometry.map
		var roads: Dictionary = Hd2dCityRoads.network(geometry, 3)
		var strips: int = 0
		for y: int in map.height:
			for x: int in map.width:
				var cell: Vector2i = Vector2i(x, y)
				if roads.has(y * map.width + x) or not Hd2dCityRoads._passable(geometry, cell):
					continue
				for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
					if (
						Hd2dCityRoads._road_within(roads, map, cell, step)
						and Hd2dCityRoads._road_within(roads, map, cell, -step)
					):
						strips += 1
		assert_eq(strips, 0, "港 %d 路与路之间没有两格以内的夹缝" % id)


## 主导 2026-11-20（用户指第乌码头门“像被压褶了”）：印度五港港务所户一律用木阳台楼 f_balcony，
## 不用民居件（第乌原配平顶民居 house_flat，进深拉到 1.34 倍、高到 1.16 倍，正面又高又窄）。
func test_harbor_house_uses_balcony_model() -> void:
	for id: int in [81, 82, 83, 85, 92]:
		var geometry: Hd2dCityGeometry = _port(id)
		if geometry == null:
			return
		add_child_autofree(geometry.build())
		var found: bool = false
		for door: Dictionary in geometry.map.doors:
			if door["building_id"] != 3:
				continue
			var x: int = door["x"]
			var y: int = door["y"]
			for house: Hd2dCityHouses.House in geometry.houses.houses:
				if x < house.x0 or x >= house.x1 or y < house.z0 or y > house.z1:
					continue
				if not Hd2dCityHouseModels.has(house):
					continue
				var picked: Variant = house.get_meta(Hd2dCityHouseModels.PICK_META, "")
				assert_eq(str(picked), "hd2d:city:india:model:f_balcony", "港 %d 港务所用木阳台楼" % id)
				found = true
		assert_true(found, "港 %d 找到港务所的模型户" % id)
