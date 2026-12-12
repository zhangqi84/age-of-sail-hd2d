# hd2d-city.md 9.14、docs/art/hd2d-city-ground.md：城市地面分区（用户 2026-10-26 定方案 A）。
# 16 世纪南欧港城只有主商业街、广场、码头铺石，其余是土和碎石。按原版地图把可铺地面的格分成四区，
# 每区换一种地面材质（city_props.json 的 paving 段，按文化区给键）：
# - 码头 quay：映射表铺石类（paving）格，quay_radius 格内有水、岸沿或码头石岸；本区写了 quay_ground 时
#   近水的地面类格也算（伊斯兰各港原版没有铺石格）；
# - 广场 square：其余铺石类格里横竖都连着不少于 square_run 格的成片铺石（宫殿前等）；窄的铺石路算主街；
# - 主街 street：地面类格（ground、shore）所在的一条直路（横或竖，连着的可铺格）不短于 main_run 格；
# - 背街 back：其余地面类格（短支路、房前屋后、空地）。
# 本港地面键写了 door_roads（路宽）时，主街改为从进城处连到各门的路网（Hd2dCityRoads），草地上也铺。
# 草地照映射表，只有贴着房子（wall_margin 格内有建筑格）的草地格归背街：门前、墙根是夯土，不是草。
# 盒体格不铺。只读几何的公有查询；本区缺某区贴图时该区保留映射表的材质。
# 石材三区（码头、广场、主街）与别的地面分界是直边加一圈收边石，只有夯土与草地之间是噪声软边（stone()）。
class_name Hd2dCityPaving
extends RefCounted

const GROUND: Array[String] = ["ground", "shore"]
const PAVED: String = "paving"
const WET: Array[String] = ["water", "coast", "quay"]
const GRASS: String = "grass"
const BUILDING: Array[String] = ["door", "wall", "window", "roof", "arch", "sign"]
const STONE_ZONES: Array[String] = ["quay", "square", "street"]


## 本港四区的地面材质键：paving.regions 先按港的样式键（Hd2dCityHouseStyle.style_of，伊斯坦布尔为 ottoman），
## 没有再按文化区。map_regions 按地图号另给一套（补给港地图 100：主街、广场改土路，不铺砖），先于 regions；
## 那一套写了 requires 而美术索引里缺键时跳过。
static func keys_for(geometry: Hd2dCityGeometry) -> Dictionary:
	var paving: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "paving")
	var regions: Dictionary = Hd2dSceneDesc.section(paving, "regions")
	var style: StringName = Hd2dCityHouseStyle.style_of(
		geometry.prop_rules, geometry.map.map_id, geometry.region
	)
	var own: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(paving, "map_regions"), str(geometry.map.map_id)
	)
	for name: String in [String(style), String(geometry.region)]:
		if own.get(name) is Dictionary:
			var found: Dictionary = own[name]
			# requires（中国 A 推广）：美术键缺任何一个时这一套不用，照没写（本港没有别的地面套时不铺地，画面不变）。
			if Hd2dCityHouseStyle.available(geometry.art, found):
				return found
	var keys: Dictionary = Hd2dSceneDesc.section(regions, String(style))
	return keys if not keys.is_empty() else Hd2dSceneDesc.section(regions, String(geometry.region))


## 构件贴图按哪个文化区解析：本港地面键（keys_for）的 mat_from 给 {材质键: 文化区} 时借别区的材质
## （补给港非洲照效果图铺绿草皮，借南洋的 ground_grass），其余照本港文化区。
static func mat_region(geometry: Hd2dCityGeometry, kind: String, key: String) -> String:
	if kind == "mat" and geometry.map != null:
		var borrow: Dictionary = Hd2dSceneDesc.section(keys_for(geometry), "mat_from")
		if borrow.get(key) is String:
			return str(borrow[key])
	return String(geometry.region)


## 格 → 地面材质键；地图（maps 里写地图号字符串）或文化区没登记时为空表。
static func zones(geometry: Hd2dCityGeometry) -> Dictionary:
	var result: Dictionary = {}
	var rules: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "paving")
	var maps: Array = rules.get("maps", [])
	var keys: Dictionary = keys_for(geometry)
	if keys.is_empty() or not geometry.has_table() or not maps.has(str(geometry.map.map_id)):
		return result
	var margin: int = int(Hd2dSceneDesc.number(rules, "wall_margin", 1))
	var main_run: int = int(Hd2dSceneDesc.number(rules, "main_run", 12))
	var radius: int = int(Hd2dSceneDesc.number(rules, "quay_radius", 3))
	var square_run: int = int(Hd2dSceneDesc.number(rules, "square_run", 4))
	# 本港没有铺石类格时（伊斯兰各港），quay_ground 让近水的地面类格也归码头区。
	var quay_ground: bool = Hd2dSceneDesc.flag(keys, "quay_ground", false)
	# grass_back（格数）：矮围墙格这么多格内的原版草地归背街（日本 B，用户 12-08：堺造船厂门前一摊绿斑改土地；
	# 主导 12-08：只改矮墙周边，别处草地照旧）。
	var grass_back: int = int(Hd2dSceneDesc.number(keys, "grass_back", 0))
	var map: CityMapDef = geometry.map
	var open: PackedByteArray = PackedByteArray()
	open.resize(map.width * map.height)
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var kind: String = geometry.category(cell)
			if (kind in GROUND or kind == PAVED) and not geometry.is_solid(cell):
				open[y * map.width + x] = 1
	# door_roads（路宽，格）：按门连路分主街（Hd2dCityRoads），不再按直路长度。
	var road_width: int = int(Hd2dSceneDesc.number(keys, "door_roads", 0))
	var roads: Dictionary = Hd2dCityRoads.network(geometry, road_width) if road_width > 0 else {}
	var across: PackedInt32Array = _runs(open, map.width, map.height, Vector2i(1, 0))
	var down: PackedInt32Array = _runs(open, map.width, map.height, Vector2i(0, 1))
	for y: int in map.height:
		for x: int in map.width:
			var index: int = y * map.width + x
			var cell: Vector2i = Vector2i(x, y)
			var zone: String = "back"
			if open[index] == 0:
				if roads.has(index):
					zone = "street"
				elif (
					grass_back > 0
					and geometry.category(cell) == GRASS
					and not geometry.is_solid(cell)
					and Hd2dCityLowFence.near(geometry, cell, grass_back)
				):
					zone = "back"
				elif not _by_wall(geometry, cell, margin):
					continue
			elif geometry.category(cell) == PAVED:
				zone = "street"
				if _near_wet(geometry, cell, radius):
					zone = "quay"
				elif road_width > 0:
					# 门连路时原版零散的铺石格不连到任何门，不单独成一截悬空的路（主导 2026-11-19 果阿）。
					zone = "street" if roads.has(index) else "back"
				elif mini(across[index], down[index]) >= square_run:
					zone = "square"
			elif quay_ground and _near_wet(geometry, cell, radius):
				zone = "quay"
			elif road_width > 0:
				if roads.has(index):
					zone = "street"
			elif maxi(across[index], down[index]) >= main_run:
				zone = "street"
			var key: String = Hd2dSceneDesc.text(keys, zone, "")
			if not key.is_empty() and geometry.art_texture("mat", key) != null:
				result[cell] = key
	_stray_doors(geometry, result)
	return result


## 不属于任何户、也不是门位凹口的可走建筑格（拆户后剩下的门格、挂牌格）原先用墙面材质铺地，
## 平顶白墙港里成了门旁一块白台阶（主导 2026-10-27）：改铺门前那格（南邻）的地面，没有时取背街。
## 门位凹口的地面保持原样，宽同门洞、以门为中；分户规则开了 notch_ground 时凹口也一样改铺。
static func _stray_doors(geometry: Hd2dCityGeometry, result: Dictionary) -> void:
	if geometry.houses == null:
		return
	var notches: Dictionary = {}
	# notch_ground 的样式（新大陆：门格原版地面是白灰，凹口里露一块白）凹口也改铺门前的地面。
	var repaint: bool = Hd2dSceneDesc.flag(geometry.houses.spec, "notch_ground", false)
	# 换了外部房屋模型的图（日本 B，12-08 v5 实拍）：模型段写 notch_ground 时同样改铺，原版门格白地不再露成一摊白斑。
	var models: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "models")
	if (
		Hd2dSceneDesc.flag(models, "enabled", false)
		and Hd2dSceneDesc.flag(models, "notch_ground", false)
	):
		repaint = true
	for house: Hd2dCityHouses.House in [] if repaint else geometry.houses.houses:
		for notch: int in house.notches:
			for row: int in range(house.z1 - house.notch_depth, house.z1):
				notches[Vector2i(notch, row)] = true
				notches[Vector2i(notch + 1, row)] = true
	var back: String = Hd2dSceneDesc.text(keys_for(geometry), "back", "")
	var map: CityMapDef = geometry.map
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if (
				result.has(cell)
				or notches.has(cell)
				or not geometry.category(cell) in BUILDING
				or geometry.is_solid(cell)
				or geometry.houses.covers(cell)
			):
				continue
			var key: String = result.get(cell + Vector2i(0, 1), back)
			if not key.is_empty() and geometry.art_texture("mat", key) != null:
				result[cell] = key


## 地面着色器的石材标记（层号图 G 通道）：该格是本城登记的石材区（码头、广场、主街）贴图时为 255，
## 着色器在石材格与别的地面之间画直边与收边石；其余为 0（噪声软边）。没登记的城市全为 0，画面不变。
static func stone(geometry: Hd2dCityGeometry, cell: Vector2i) -> int:
	var rules: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "paving")
	var maps: Array = rules.get("maps", [])
	if not maps.has(str(geometry.map.map_id)):
		return 0
	var keys: Dictionary = keys_for(geometry)
	var key: String = geometry.art_key(cell, "material")
	# stone_zones：只把这几区当石材（补给港只有码头是石，土路与草地之间照常软边）。
	var zones: Array = keys.get("stone_zones", STONE_ZONES)
	for zone: Variant in zones:
		if not key.is_empty() and Hd2dSceneDesc.text(keys, str(zone), "") == key:
			return 255
	return 0


## 不是盒体的草地格，margin 格内（八邻）有建筑格。
static func _by_wall(geometry: Hd2dCityGeometry, cell: Vector2i, margin: int) -> bool:
	if geometry.category(cell) != GRASS or geometry.is_solid(cell):
		return false
	var map: CityMapDef = geometry.map
	for dy: int in range(-margin, margin + 1):
		for dx: int in range(-margin, margin + 1):
			var near: Vector2i = cell + Vector2i(dx, dy)
			if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
				continue
			if geometry.category(near) in BUILDING:
				return true
	return false


## 每格所在的一段连着的可铺格的长度（沿 step 方向）。
static func _runs(
	open: PackedByteArray, width: int, height: int, step: Vector2i
) -> PackedInt32Array:
	var result: PackedInt32Array = PackedInt32Array()
	result.resize(width * height)
	var lines: int = height if step.x == 1 else width
	var length: int = width if step.x == 1 else height
	for line: int in lines:
		var start: int = 0
		while start < length:
			var at: int = _index(line, start, width, step)
			if open[at] == 0:
				start += 1
				continue
			var end: int = start
			while end < length and open[_index(line, end, width, step)] == 1:
				end += 1
			for k: int in range(start, end):
				result[_index(line, k, width, step)] = end - start
			start = end
	return result


static func _index(line: int, along: int, width: int, step: Vector2i) -> int:
	return line * width + along if step.x == 1 else along * width + line


static func _near_wet(geometry: Hd2dCityGeometry, cell: Vector2i, radius: int) -> bool:
	var map: CityMapDef = geometry.map
	for dy: int in range(-radius, radius + 1):
		for dx: int in range(-radius, radius + 1):
			var near: Vector2i = cell + Vector2i(dx, dy)
			if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
				continue
			if geometry.category(near) in WET:
				return true
	return false
