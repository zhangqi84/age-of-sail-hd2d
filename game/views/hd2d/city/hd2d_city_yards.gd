# 减户（hd2d-city.md 9.29，用户 2026-11-03：“房屋太多了”）：分户后没有门的民居按 idle_keep 留一部分，
# 其余的占地改成院子。原版地图上这些格仍是墙格、走不进去（碰撞属规则层，不改），所以院子是围起来的：
# 朝空地的边立一圈粗木围栏，地面铺本区背街的土，里面按院子散列放 yard_themes 里的一套（菜园与甘蔗、
# 棕榈与香蕉、晾架等）。
# 院子格算作已接管（Hd2dCityHouses.covers），几何不再在上面立盒体、贴立面贴花。
class_name Hd2dCityYards
extends RefCounted

## 围栏：桩截面与高、两道横杆的高度与截面（米），离院子边线往里退的距离。
const POST: Vector3 = Vector3(0.12, 1.1, 0.12)
const RAILS: Array[float] = [0.45, 0.85]
const RAIL: float = 0.06
const INSET: float = 0.1
## 院子里摆件的间距（格）：菜园与晾架每 2 格、林子每 3 格。
const ROW_STEP: int = 2
const GROVE_STEP: int = 3
## 院子摆件的默认套样（分户规则没写 yard_themes 时用）：每套是 [种类:键, …]，种类为 prop 或 flora。
const THEMES: Array = [
	["prop:local_1", "flora:shrub"],
	["flora:tree_a", "flora:tree_b"],
	["prop:cassava_rack", "prop:local_2"],
]
## 并块后算“小户”的沿街宽上限（格）：码头楼等 8 格以上的户四周不动。
const HUT_WIDTH: int = 8
## 正立面前几行院子格不摆件、不栽树、不围（_before_facade）。
const FRONT_ROWS: int = 3


## 按 spec 的 idle_keep（0–1，默认 1 不减）留下没有门的民居：按户散列排序取前 round(n × idle_keep) 户，
## 其余从户表里去掉，占地记进 houses.yards。plan 末尾调用。idle_keep_maps 按地图号另给比例（补给港地图 100 的北欧、南欧
## 小港减户，hd2d-city.md 9.39），同区普通港不受影响。
static func thin(houses: Hd2dCityHouses) -> void:
	_cap_narrow(houses)
	Hd2dCityHouseModels.porch(houses)
	var keep: float = Hd2dSceneDesc.number(
		Hd2dSceneDesc.section(houses.spec, "idle_keep_maps"),
		str(houses.geometry.map.map_id),
		Hd2dSceneDesc.number(houses.spec, "idle_keep", 1.0)
	)
	# 换外部房屋模型的图：没有门的窄小块（并块深出来的一截）并进院子，不立压扁的模型（Hd2dCityHouseModels）。
	var dropped: Array[Hd2dCityHouses.House] = Hd2dCityHouseModels.small(houses)
	if keep >= 1.0 and dropped.is_empty():
		return
	if keep < 1.0:
		Hd2dCityHouseNative.open_up(houses)
		var idle: Array[Hd2dCityHouses.House] = []
		for house: Hd2dCityHouses.House in houses.houses:
			if _idle(house) and not dropped.has(house):
				idle.append(house)
		idle.sort_custom(
			func(a: Hd2dCityHouses.House, b: Hd2dCityHouses.House) -> bool:
				return Hd2dCityHouses._salted(a, 23) < Hd2dCityHouses._salted(b, 23)
		)
		dropped.append_array(idle.slice(roundi(idle.size() * keep)))
	for house: Hd2dCityHouses.House in dropped:
		houses.houses.erase(house)
		for y: int in range(house.z0, house.z1):
			for x: int in range(house.x0, house.x1):
				var cell: Vector2i = Vector2i(x, y)
				houses._covered.erase(cell)
				houses.yards[cell] = true
	_jambs(houses)
	# 贴着院子、不归任何户的留存建筑格（原来贴着被减掉的那户：墙、屋面等原版画的房子格）按四邻连通一并并进院子，
	# 不再立成白墙方柱、露出一截原版红瓦顶（巴拿马城 31,17 北边）；码头台沿等别的类别不并。
	var map: CityMapDef = houses.geometry.map
	var bounds: Rect2i = Rect2i(0, 0, map.width, map.height)
	var queue: Array = houses.yards.keys()
	if Hd2dSceneDesc.flag(houses.spec, "merge_blocks", false):
		queue.append_array(_hut_fringe(houses))
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if (
				bounds.has_point(next)
				and not houses.covers(next)
				and houses.geometry.is_solid(next)
				and houses.geometry.category(next) in Hd2dCityHouses.CATEGORIES
			):
				houses.yards[next] = true
				queue.append(next)


## 并块（merge_blocks）后小户（沿街宽不足 HUT_WIDTH 格）四邻里不归任何户的留存建筑格：原版屋块南沿错开时
## 并块按较浅的进深切，深出来的一两格会立成白墙方柱（补给港地图 100），这些格记进院子，再由 thin 的连通并院带走。
static func _hut_fringe(houses: Hd2dCityHouses) -> Array:
	var found: Array = []
	for house: Hd2dCityHouses.House in houses.houses:
		if house.kind != &"house" or house.x1 - house.x0 >= HUT_WIDTH:
			continue
		for y: int in range(house.z0 - 1, house.z1 + 1):
			for x: int in range(house.x0 - 1, house.x1 + 1):
				var cell: Vector2i = Vector2i(x, y)
				if (
					not houses.covers(cell)
					and not houses.yards.has(cell)
					and houses.geometry.is_solid(cell)
					and houses.geometry.category(cell) in Hd2dCityHouses.CATEGORIES
				):
					houses.yards[cell] = true
					found.append(cell)
	return found


## 窄户限层（spec 的 narrow_storeys：{below_width, storeys}，常经 map_rules 只给某张图）：沿街宽不足 below_width 格的民居
## 最多 storeys 层，檐口跟着降。补给港地图 100 原版占地只有 3 格宽，北欧、南欧按本区层数取会立成 3 米宽、8 米高的塔楼
## （主导转用户 2026-11-12），码头楼等宽户照旧。
static func _cap_narrow(houses: Hd2dCityHouses) -> void:
	var rule: Dictionary = Hd2dSceneDesc.section(houses.spec, "narrow_storeys")
	if rule.is_empty():
		return
	var below: int = int(Hd2dSceneDesc.number(rule, "below_width", 0))
	var most: int = maxi(1, int(Hd2dSceneDesc.number(rule, "storeys", 1)))
	for house: Hd2dCityHouses.House in houses.houses:
		if house.kind != &"house" or house.x1 - house.x0 >= below or house.storeys <= most:
			continue
		house.eave -= (house.storeys - most) * houses._storey_rise
		house.storeys = most


## 院子地面铺本区背街的土（paving 的 back 键，缺图时保留室内地砖）：改 layers 里院子格的层号。
static func ground(geometry: Hd2dCityGeometry, layers: Image, textures: Array[Texture2D]) -> void:
	# bare_yards（等比摆放空出的占地）同铺院子地面，但不进 houses.yards，不摆院子装饰、不栽树。
	var yards: Dictionary = geometry.houses.yards.merged(geometry.houses.bare_yards)
	# 改木栅的矮围墙格（Hd2dCityLowFence）也铺院子地面，不摆院子装饰。
	yards.merge(Hd2dCityLowFence.cells(geometry))
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	# yard：院子另铺的材质（非洲补给港照效果图铺草皮），没写时铺背街土。
	var dirt: Texture2D = geometry.art_texture(
		"mat", Hd2dSceneDesc.text(keys, "yard", Hd2dSceneDesc.text(keys, "back", ""))
	)
	_grass_around(geometry, layers, textures, keys)
	if yards.is_empty() or dirt == null:
		_lot_like_around(geometry, layers)
		return
	if not textures.has(dirt):
		textures.append(dirt)
	var layer: int = textures.find(dirt) + 1
	# 正立面前不围的院子格（并块的补给港）铺本区街面（paving 的 street 键），和街面连成一片，不露一块浅色院地。
	var street: Texture2D = geometry.art_texture(
		"mat", Hd2dSceneDesc.text(Hd2dCityPaving.keys_for(geometry), "street", "ground_dirt")
	)
	if street != null and not textures.has(street):
		textures.append(street)
	for key: Variant in yards.keys():
		var cell: Vector2i = key
		if _on_road(geometry, cell):
			continue
		var open: bool = street != null and _before_facade(geometry, cell)
		var at: int = textures.find(street) + 1 if open else layer
		layers.set_pixel(cell.x, cell.y, Color8(at, _street_flag(geometry) if open else 1, 0))
	if street != null:
		_pave_doorsteps(geometry, layers, textures.find(street) + 1)
	_lot_like_around(geometry, layers)


## around_models（格数）：换模型的户四周这么多格内、不归户也不是院子的地面格铺 yard 材质（非洲补给港屋周的草皮，
## 主导 2026-11-14 照效果图），户自己的占地也铺；没写时不动。around_share（0–1，默认 1）：户外的格按格散列只铺这么多，
## 印度普通港照效果图 B 只在墙根、屋角零星几簇枯草（主导 2026-11-14：不要整圈绿地毯）。
static func _grass_around(
	geometry: Hd2dCityGeometry, layers: Image, textures: Array[Texture2D], keys: Dictionary
) -> void:
	var reach: int = int(Hd2dSceneDesc.number(keys, "around_models", 0))
	var grass: Texture2D = geometry.art_texture("mat", Hd2dSceneDesc.text(keys, "yard", ""))
	if reach <= 0 or grass == null:
		return
	if not textures.has(grass):
		textures.append(grass)
	var at: int = textures.find(grass) + 1
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	var share: int = roundi(
		clampf(Hd2dSceneDesc.number(keys, "around_share", 1.0), 0.0, 1.0) * 100.0
	)
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		# 铺地面时模型还没挑定（Hd2dCityHouseModels 在搭房屋网格时才挑），按配置项匹配户。
		if not Hd2dCityHouseModels.listed(geometry.houses, house):
			continue
		var own: Rect2i = Rect2i(house.x0, house.z0, house.x1 - house.x0, house.z1 - house.z0)
		for y: int in range(house.z0 - reach, house.z1 + reach):
			for x: int in range(house.x0 - reach, house.x1 + reach):
				var cell: Vector2i = Vector2i(x, y)
				# 户自己的占地也铺：模型正面有凹进（印度 f_hall 左翼退后约一格）时露出草皮，不露原版墙格的暗底。
				if _on_road(geometry, cell):
					continue
				if own.has_point(cell):
					layers.set_pixel(x, y, Color8(at, 1, 0))
				elif (
					bounds.has_point(cell)
					and posmod(Hd2dCityGeometry.cell_hash(cell + Vector2i(7, 11)), 100) < share
					and not geometry.houses.covers(cell)
					and (
						geometry.category(cell) in Hd2dCityPaving.GROUND
						or geometry.category(cell) == Hd2dCityPaving.GRASS
					)
				):
					layers.set_pixel(x, y, Color8(at, 1, 0))


## 门连路（paving 的 door_roads）的路网格：院子草皮、屋周草皮都不铺在路上，否则砖路上嵌一块块方形草皮，
## 着色器还会给每块草皮画一圈收边（主导 2026-11-19 果阿入口）。没开门连路的港不受影响。
static func _on_road(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	if Hd2dSceneDesc.number(Hd2dCityPaving.keys_for(geometry), "door_roads", 0.0) <= 0.0:
		return false
	return Hd2dCityPaving.stone(geometry, cell) == 255


## 门洞贴着户边（door_safe 的样式里门洞一侧的墙分在了邻块，巴拿马城 31,17）：把门外侧那一列整列并进本户，
## 门两侧都是本户的墙、挂牌贴在本户墙上。那一列各格须是院子或不归任何户的留存墙格，否则不并（邻户的墙已经在那）。
static func _jambs(houses: Hd2dCityHouses) -> void:
	if not Hd2dSceneDesc.flag(houses.spec, "door_safe", false):
		return
	for house: Hd2dCityHouses.House in houses.houses:
		for notch: int in house.notches:
			var side: int = 0
			if notch + 2 == house.x1:
				side = 1
			elif notch == house.x0:
				side = -1
			if side == 0:
				continue
			var column: int = house.x1 if side > 0 else house.x0 - 1
			var cells: Array[Vector2i] = []
			for z: int in range(house.z0, house.z1):
				var cell: Vector2i = Vector2i(column, z)
				var free: bool = (
					houses.yards.has(cell)
					or (not houses._covered.has(cell) and houses.geometry.is_solid(cell))
				)
				if not free:
					cells.clear()
					break
				cells.append(cell)
			if cells.is_empty():
				continue
			for cell: Vector2i in cells:
				houses.yards.erase(cell)
				houses._covered[cell] = house
			if side > 0:
				house.x1 += 1
			else:
				house.x0 -= 1
			houses._shape(house)


## 院子的围栏与摆件；没有院子时为空节点。
static func build(geometry: Hd2dCityGeometry) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Yards"
	var yards: Dictionary = geometry.houses.yards
	Hd2dCityLowFence.build(geometry, root)
	if yards.is_empty():
		return root
	_fence(geometry, root, yards)
	var keep: Rect2i = Hd2dCityKeep.rect(geometry)
	var seen: Dictionary = {}
	for start: Variant in yards.keys():
		var cell: Vector2i = start
		if seen.has(cell):
			continue
		_dress(geometry, root, _region(cell, yards, seen), keep)
	return root


## 院子朝外（邻格既不是院子也不归户）的每条格边立一段围栏：两端立桩、中间两道横杆；立了木栅的边不立。
static func _fence(geometry: Hd2dCityGeometry, root: Node3D, yards: Dictionary) -> void:
	var size: float = geometry.cell_size
	var posts: Dictionary = {}
	var rails: Array[Transform3D] = []
	var stockade: Dictionary = Hd2dCityPalisade.edges(geometry)
	for key: Variant in yards.keys():
		var cell: Vector2i = key
		# 正立面前的院子格不围（并块的补给港）：正面直接临街，门窗不被木栅挡住；换模型、配了 yard 的户照效果图围成门旁小院。
		if _before_facade(geometry, cell) and not Hd2dCityHouseModels.fenced(geometry, cell):
			continue
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if yards.has(next) or geometry.houses.covers(next) or stockade.has([cell, step]):
				continue
			# 这条边的两端（米），往院子里退 INSET。
			var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * size
			var out: Vector2 = Vector2(step) * (size * 0.5 - INSET)
			var along: Vector2 = Vector2(-step.y, step.x) * size * 0.5
			var a: Vector2 = center + out - along
			var b: Vector2 = center + out + along
			for end: Vector2 in [a, b]:
				posts["%.2f,%.2f" % [end.x, end.y]] = end
			var middle: Vector2 = (a + b) * 0.5
			var length: float = a.distance_to(b)
			var scale: Vector3 = (
				Vector3(length, RAIL, RAIL) if step.y != 0 else Vector3(RAIL, RAIL, length)
			)
			for height: float in RAILS:
				rails.append(
					Transform3D(Basis.from_scale(scale), Vector3(middle.x, height, middle.y))
				)
	var uprights: Array[Transform3D] = []
	for key: String in posts:
		var end: Vector2 = posts[key]
		uprights.append(Transform3D(Basis.from_scale(POST), Vector3(end.x, POST.y * 0.5, end.y)))
	# 粗木杆，深褐纯色（木板贴图偏浅，围出来像现代白栅栏）。
	var color: Color = Color("5e4330")
	for part: Array in [["YardPosts", uprights], ["YardRails", rails]]:
		var transforms: Array[Transform3D] = part[1]
		if transforms.is_empty():
			continue
		var node: MultiMeshInstance3D = Hd2dPlaceholder.boxes(transforms, color, Vector3.ONE)
		node.name = part[0]
		node.material_override = geometry._surface_material(color, null, false, false, null)
		root.add_child(node)


## 院子格在某户正立面前 FRONT_ROWS 行内（x 落在户宽里）：摆件、树放在这里会挡住门窗（主导 2026-11-13：
## 前院正中的树挡掉正立面一大半），改放院角、屋侧。只在并块的补给港（merge_blocks）这样摆，普通港不变。
static func _before_facade(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	if not Hd2dSceneDesc.flag(geometry.houses.spec, "merge_blocks", false):
		return false
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if cell.x >= house.x0 and cell.x < house.x1 and cell.y >= house.z1:
			if cell.y < house.z1 + FRONT_ROWS:
				return true
	return false


## 并块的补给港：没有门的小屋正立面前，原版门槛、铺地格（door、paving 类、走得进去）改铺街面，不留一块浅色门前铺地。
static func _pave_doorsteps(geometry: Hd2dCityGeometry, layers: Image, at: int) -> void:
	if not Hd2dSceneDesc.flag(geometry.houses.spec, "merge_blocks", false):
		return
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind != &"house" or not house.notches.is_empty():
			continue
		for y: int in range(house.z1, house.z1 + FRONT_ROWS):
			for x: int in range(house.x0, house.x1):
				var cell: Vector2i = Vector2i(x, y)
				if (
					not geometry.houses.covers(cell)
					and not geometry.is_solid(cell)
					and geometry.category(cell) in ["door", "paving"]
				):
					layers.set_pixel(x, y, Color8(at, _street_flag(geometry), 0))


## 院子格改铺街面时的石材标记（层号图 G 通道）：门连路的港砖路是石材，改铺的格也标石材，和路连成一片、
## 中间不画收边（主导 2026-11-19：收边只画在路网外轮廓）；其余港照旧标非石材（G = 1）。
static func _street_flag(geometry: Hd2dCityGeometry) -> int:
	if Hd2dSceneDesc.number(Hd2dCityPaving.keys_for(geometry), "door_roads", 0.0) <= 0.0:
		return 1
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	var zones: Array = keys.get("stone_zones", Hd2dCityPaving.STONE_ZONES)
	return 255 if zones.has("street") else 1


## 没有门的民居（可减、可并进院子）。
static func _idle(house: Hd2dCityHouses.House) -> bool:
	return house.kind == &"house" and house.notches.is_empty() and house.drawn.is_empty()


## 与 start 四邻相连的院子格，记入 seen。
static func _region(start: Vector2i, yards: Dictionary, seen: Dictionary) -> Array[Vector2i]:
	var region: Array[Vector2i] = []
	var queue: Array[Vector2i] = [start]
	seen[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		region.append(cell)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if yards.has(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return region


## 一块院子按左上格散列取 yard_themes 里的一套（默认：菜园与甘蔗、棕榈与香蕉、晾架），林子（套里全是 flora 的）
## 每 GROVE_STEP 格一件、其余每 ROW_STEP 格一件，套里的件轮着放；本区缺图的件跳过，方塔堡占的格不放。
static func _dress(
	geometry: Hd2dCityGeometry, root: Node3D, region: Array[Vector2i], keep: Rect2i
) -> void:
	var corner: Vector2i = region[0]
	for cell: Vector2i in region:
		if cell.y < corner.y or (cell.y == corner.y and cell.x < corner.x):
			corner = cell
	var raw: Variant = geometry.houses.spec.get("yard_themes", THEMES)
	var themes: Array = THEMES
	if raw is Array:
		var listed: Array = raw
		if not listed.is_empty():
			themes = listed
	var theme: Variant = themes[posmod(
		Hd2dCityGeometry.cell_hash(corner * 31 + Vector2i(7, 3)), themes.size()
	)]
	var picks: Array[Texture2D] = []
	var grove: bool = true
	var items: Array = []
	if theme is Array:
		items = theme
	for item: Variant in items:
		var entry: String = str(item)
		var kind: String = entry.get_slice(":", 0)
		grove = grove and kind == "flora"
		var texture: Texture2D = geometry.art_texture(kind, entry.get_slice(":", 1))
		if texture != null:
			picks.append(texture)
	# 本区列了树种的林子（西非村落，9.37）：格子交给 Hd2dCityTrees 栽低模，不立公告板。
	var trees: bool = (
		grove
		and not (
			Hd2dCityTrees
			. species_table(
				geometry.prop_rules,
				Hd2dCityHouseStyle.style_of(
					geometry.prop_rules, geometry.map.map_id, geometry.region
				)
			)
			. is_empty()
		)
	)
	if picks.is_empty() and not trees:
		return
	var step: int = GROVE_STEP if grove else ROW_STEP
	# yard_step 放稀摆件：C 类村落院子大，按默认间距摆满太挤（用户 2026-11-04“没有太多建筑”）。
	step = maxi(step, int(Hd2dSceneDesc.number(geometry.houses.spec, "yard_step", 0)))
	var placed: int = 0
	for cell: Vector2i in region:
		if (
			posmod(cell.x - corner.x, step) != step / 2
			or posmod(cell.y - corner.y, step) != step / 2
			or keep.has_point(cell)
			or _before_facade(geometry, cell)
		):
			continue
		if trees:
			geometry.houses.grove_spots.append(cell)
			continue
		var texture: Texture2D = picks[posmod(cell.x / step + cell.y / step, picks.size())]
		var at: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size)
		root.add_child(geometry.upright("Yard_%d_%d" % [cell.x, cell.y], texture, at))
		placed += 1
	if (
		placed == 0
		and not trees
		and not keep.has_point(corner)
		and not _before_facade(geometry, corner)
	):
		var at: Vector3 = Hd2dPicker.square_center(corner, geometry.cell_size)
		root.add_child(geometry.upright("Yard_%d_%d" % [corner.x, corner.y], picks[0], at))


## 模型配置 lot_ground 为 around 时（主导 2026-11-22，补给港南洋高脚屋：等比后屋后、屋下露出一块颜色不同的
## 矩形占地底板），换模型户的整块占地铺紧邻占地外的地面（层号与石材标记照抄，不按户内压暗），和四周连成一片。
static func _lot_like_around(geometry: Hd2dCityGeometry, layers: Image) -> void:
	var spec: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "models")
	if Hd2dSceneDesc.text(spec, "lot_ground", "") != "around":
		return
	var cell: float = geometry.houses.cell_meters
	var size: Vector2i = layers.get_size()
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if not Hd2dCityHouseModels.listed(geometry.houses, house):
			continue
		var lot: Rect2i = Rect2i(
			floori(house.wx0 / cell),
			floori(house.wz0 / cell),
			ceili(house.wx1 / cell) - floori(house.wx0 / cell),
			ceili(house.wz1 / cell) - floori(house.wz0 / cell)
		)
		for z: int in range(lot.position.y, lot.end.y):
			for x: int in range(lot.position.x, lot.end.x):
				var source: Color = _outside(layers, lot, Vector2i(x, z), size)
				if source.r > 0.0:
					layers.set_pixel(x, z, Color(source.r, source.g, 0.0))


## 离 at 最近、在占地 lot 外、有地面层号且不是户内的格的层号像素（先南、再东西、再北，逐圈外扩）；找不到时为黑。
static func _outside(layers: Image, lot: Rect2i, at: Vector2i, size: Vector2i) -> Color:
	var reach: int = maxi(lot.size.x, lot.size.y) + 2
	for ring: int in range(1, reach + 1):
		var spots: Array[Vector2i] = [
			Vector2i(at.x, lot.end.y - 1 + ring),
			Vector2i(lot.position.x - ring, at.y),
			Vector2i(lot.end.x - 1 + ring, at.y),
			Vector2i(at.x, lot.position.y - ring)
		]
		for spot: Vector2i in spots:
			if spot.x < 0 or spot.y < 0 or spot.x >= size.x or spot.y >= size.y:
				continue
			var pixel: Color = layers.get_pixelv(spot)
			if pixel.r > 0.0 and pixel.b == 0.0:
				return pixel
	return Color.BLACK
