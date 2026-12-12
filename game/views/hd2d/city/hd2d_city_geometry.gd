# hd2d.md §11.4 V1、hd2d-city.md 第 3、4 节：按图块组映射表把城市地图搭成 3D 几何。
# 地面类图块（水、岸、路、草）铺在一张地面上；立体类图块按 16×16 格分块、块内按类别与高度
# 合批成盒体（CityChunkBuilder，§7）。映射表只写材质、贴花、植被的键，按港口文化区解析成
# hd2d:city:{r}:mat|decal|flora:{key}；解析不到时退回类别占位色（严格模式下记入缺失清单）。
# 通行与门只读 core（CityMapRules）：人物会站上的格（两脚格）与门格不放盒体（V1 验收 1）。映射表只是表现信息。
class_name Hd2dCityGeometry
extends RefCounted

## 没有映射表的图块组（V2 之前）：不可站立格一律当作墙，高度与颜色如下。
const FALLBACK_HEIGHT: float = 1.5
const FALLBACK_BOX: Color = Color("8a8378")
const FALLBACK_GROUND: Color = Color("b9ab8c")
const UNKNOWN_COLOR: Color = Color("ff00ff")
## §7 预算：盒体按 16×16 格分块合批，每块每类别一个 MultiMesh，引擎按块做视锥剔除。
const CHUNK_CELLS: int = 16
## 低于此高度（米）的盒体（岸沿、船体）挡不住人物，不做遮挡半透明。
const FADE_MIN_HEIGHT: float = 1.5
const FADE_SHADER: Shader = preload("res://game/views/hd2d/common/hd2d_occluder_fade.gdshader")
## hd2d-city.md 第 2、4.1 节：64 像素/米；一张材质 128 像素覆盖 2 米。
const PIXELS_PER_METER: float = 64.0
const TILE_METERS: float = 2.0
## 贴花离墙面的距离（米），避免与墙面深度冲突。
const DECAL_GAP: float = 0.02
## 植被按 3×3 格的格点栽（树冠约 4–6 米宽，逐格栽会挤成一团）。
const FLORA_SPACING: int = 3
## 散布的立面贴花左右各留出的空墙格数。
const SCATTER_MARGIN: int = 2
## 图块道具本区缺图时回退的地域（十字、船台先只有南欧版）。
const TILE_PROP_FALLBACK_REGION: StringName = &"south_europe"
## 原版画了门、但不在 door_at 里的门用的贴花键（民居门）。
const DRAWN_DOOR_DECAL: String = "door_house"
## 挡住主角的树半透明丢掉的像素比例（RC-045，用户 2026-10-29 选 B）：比房子的 0.5 更淡，
## 夜里暗色树冠的网点不再糊住人物，树冠仍看得出形状。
const TREE_BOX_FADE: float = 0.75

var map: CityMapDef
var cell_size: float = 1.0
## 图块 id → {category, height, part}；空表表示占位回退。
var tiles: Dictionary = {}
var colors: Dictionary = {}
## 类别 → 映射表里的类别项（material、decal、flora 键）。
var category_rows: Dictionary = {}
## 盒体与贴花用的遮挡半透明材质；set_focus 统一更新。
var fade_materials: Array[ShaderMaterial] = []
## 低模树的材质：不用主角周围的圆，只随挡住视线的树与房子的包围盒淡出（set_focus 的 trees）。
var tree_fade_materials: Array[ShaderMaterial] = []
## 本区栽了低模树时已栽的树：[格, 世界 xz 位置, 冠幅半径, 树种, 世界包围盒]（Hd2dCityTrees.planted；
## 摆道具时避开树干，遮挡判定用包围盒）。
var tree_spots: Array = []
var art: ArtResolver
var region: StringName = &"south_europe"
## 道具摆放规则（content/hd2d/city_props.json），由视图给出；空表时不放道具。换规则时重建图块低模与港内船。
var prop_rules: Dictionary = {}:
	set(value):
		prop_rules = value
		_tile_models = null
		_moored = null
## 有效门位（左上格）→ 门贴花键，由视图按共用地图的门数据给出（不按图块号判断）。
var door_decals: Dictionary = {}
## 图块道具低模（墓地十字、钟楼十字，city_props.json 的 tile_models）：登记了部件表的键不再立公告板，
## 见 Hd2dCityTileModels；首次用时建。
var tile_models: Hd2dCityTileModels:
	get:
		if _tile_models == null:
			_tile_models = Hd2dCityTileModels.new(
				self, Hd2dSceneDesc.section(prop_rules, "tile_models")
			)
		return _tile_models
## 分户建筑（hd2d-city.md 第 9 节，city_props.json 的 houses 段）：接管的格不立盒体、不贴立面与门贴花。
var houses: Hd2dCityHouses = Hd2dCityHouses.new(self, {})
## 紧贴各户的留存盒体（Hd2dCityLeftoverBoxes.attached：House → AABB），挡人淡出时并进那户的遮挡盒。
var leftover_boxes: Dictionary = {}
## 设施门框半宽（米）：键为 (门位凹口左格列, 户的 z1)，由 Hd2dCityHouseMesh 搭门框时写入，挂牌据此挂到门框外。
var gate_halves: Dictionary = {}
## 各户正面墙上的门窗洞（House → Array[Rect2]，u 为离户西端的米数、v 为高度），由 Hd2dCityHouseMesh 搭墙时写入，挂牌据此避开。
var openings: Dictionary = {}
## 门位 → 挂牌牌板东西两端（米，Vector2.ZERO 为没有），由 Hd2dCitySigns.bind_to 接上；开窗时让开。
var sign_slot: Callable = Callable()
## 不占屋的设施门（Hd2dCityHouseNative.open_up）：门位 → 真。
var open_doors: Dictionary = {}
## 画质档位（0 低档、1 中档、2 高档）：道具低模的圆形段数（hd2d_city_prop_models.gd）。
var detail: int = 2
## 道具低模在地面上的包围矩形（世界 x、z；build() 后有值，核查用）。
var prop_footprints: Array[Rect2] = []
## 不摆道具的格（RC-433：剧情单挑侧视取景里两人与镜头之间），格 → true；城市视图为空。
var prop_quiet: Dictionary = {}
## 按区取图查过但没登记的美术 id（Hd2dCityArt.texture，测试与缺图清单用，取代严格报告）。
var art_gaps: Dictionary = {}
## 门所在立面的左格 → 门贴花键（_decals 时按 door_decals 推出）。
var _door_faces: Dictionary = {}
## 稳定 ID → 贴图（解析不到为 null），同一次搭建内只解析一次。
var _textures: Dictionary = {}
## 格 → 按上下文换过的映射表行（isolated，见 _row）；首次查询时建。
var _context_rows: Dictionary = {}
## 表面材质缓存：颜色、贴图、是否半透明、是否贴花相同的盒体与贴花共用一个材质。
var _materials: Dictionary = {}
## 整片图块道具的簇：格 → {key, low, high}（见 _footprint_clusters）；首次用时建。
var _clusters: Dictionary = {}
var _clusters_ready: bool = false
## 港内停泊的船（sail、hull 格簇换成海上船模，见 Hd2dCityMooredShips）；_replaced_by_prop 首次用时建。
var _moored: Hd2dCityMooredShips
var _tile_models: Hd2dCityTileModels
var _memo: Hd2dCityCellMemo = Hd2dCityCellMemo.new()
var _paving: Dictionary = {}


func _init(
	source: CityMapDef,
	table: Dictionary = {},
	meters: float = 1.0,
	resolver: ArtResolver = null,
	culture: StringName = &"south_europe"
) -> void:
	map = source
	cell_size = meters
	art = resolver
	region = culture
	var categories: Dictionary = Hd2dSceneDesc.section(table, "categories")
	for raw_key: Variant in categories:
		var key: String = str(raw_key)
		var entry: Dictionary = Hd2dSceneDesc.section(categories, key)
		colors[key] = Hd2dSceneDesc.color(entry, "color", UNKNOWN_COLOR)
		category_rows[key] = entry
	var rows: Variant = table.get("tiles", [])
	if rows is Array:
		var list: Array = rows
		for raw: Variant in list:
			if raw is Dictionary:
				var row: Dictionary = raw
				var tile_id: int = int(Hd2dSceneDesc.number(row, "id", -1))
				tiles[tile_id] = row


func has_table() -> bool:
	return not tiles.is_empty()


func tile_at(cell: Vector2i) -> int:
	return map.tiles[cell.y * map.width + cell.x]


## 该格的映射表行：图块行带 isolated 且四邻按原行都不是立体盒体（part box、高于 0）时，
## 用 isolated 里的字段覆盖原行（如组 1 图块 53：贴着教堂屋顶时是钟楼尖顶，孤立在街面上时是墓地十字）。
func _row(cell: Vector2i) -> Dictionary:
	var base: Dictionary = tiles.get(tile_at(cell), {})
	if not base.has("isolated"):
		return base
	if _context_rows.has(cell):
		return _context_rows[cell]
	var row: Dictionary = base
	var lone: bool = true
	for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var next: Vector2i = cell + step
		if next.x < 0 or next.y < 0 or next.x >= map.width or next.y >= map.height:
			continue
		var near: Dictionary = tiles.get(tile_at(next), {})
		var box: bool = Hd2dSceneDesc.text(near, "part", "plane") == "box"
		lone = lone and not (box and Hd2dSceneDesc.number(near, "height", 0.0) > 0.0)
	if lone:
		row = base.duplicate()
		row.merge(Hd2dSceneDesc.section(base, "isolated"), true)
		row.erase("isolated")
	_context_rows[cell] = row
	return row


func category(cell: Vector2i) -> String:
	var row: Dictionary = _row(cell)
	return Hd2dSceneDesc.text(row, "category", "")


## 该格的美术键（material、top、decal）：地面分区（Hd2dCityPaving）优先，其次图块行同名字段，再次类别项。
func art_key(cell: Vector2i, field: String) -> String:
	if field == "material" and _paving.has(cell):
		return _paving[cell]
	var row: Dictionary = _row(cell)
	if row.has(field):
		return Hd2dSceneDesc.text(row, field, "")
	return Hd2dSceneDesc.text(Hd2dSceneDesc.section(category_rows, category(cell)), field, "")


## 该格的植被键列表（按格点轮换）；图块行有 flora 时覆盖类别项。
func flora_keys(cell: Vector2i) -> Array[String]:
	var row: Dictionary = _row(cell)
	var source: Dictionary = (
		row if row.has("flora") else Hd2dSceneDesc.section(category_rows, category(cell))
	)
	var keys: Array[String] = []
	var raw: Variant = source.get("flora", [])
	if raw is Array:
		var list: Array = raw
		for key: Variant in list:
			keys.append(str(key))
	return keys


## 按港口文化区解析城市构件贴图（kind 为 mat、decal、flora）；键为空或本区没有该图时为 null。
func art_texture(kind: String, key: String) -> Texture2D:
	if key.is_empty():
		return null
	var cache_key: String = kind + ":" + key
	if not _textures.has(cache_key):
		_textures[cache_key] = Hd2dCityArt.texture(
			self,
			StringName("hd2d:city:%s:%s" % [Hd2dCityPaving.mat_region(self, kind, key), cache_key])
		)
	return _textures[cache_key]


## 植被格：有植被键且解析到了贴图，盒体换成植被公告板（地面照常铺材质）。
func is_flora(cell: Vector2i) -> bool:
	var known: int = _memo.flag(Hd2dCityCellMemo.FLORA, cell)
	if known != 0:
		return known == 2
	for key: String in flora_keys(cell):
		if art_texture("flora", key) != null:
			return _memo.remember_flag(Hd2dCityCellMemo.FLORA, cell, true)
	return _memo.remember_flag(Hd2dCityCellMemo.FLORA, cell, false)


## 该格立体部分的高度（米）；0 表示地面片。
func height(cell: Vector2i) -> float:
	var known: float = _memo.height(cell)
	return known if not is_nan(known) else _memo.remember_height(cell, _height(cell))


func _height(cell: Vector2i) -> float:
	if not has_table():
		return 0.0 if stands_on(cell) else FALLBACK_HEIGHT
	var row: Dictionary = _row(cell)
	if Hd2dSceneDesc.text(row, "part", "plane") != "box" or is_flora(cell):
		return 0.0
	if _replaced_by_prop(cell):
		return 0.0
	return Hd2dSceneDesc.number(row, "height", 0.0) * cell_size


## 人物会站上的格：某个可站位置（左上格）的两脚格，或门位的两脚格（CityMapRules.is_blocked）。
func stands_on(cell: Vector2i) -> bool:
	var known: int = _memo.flag(Hd2dCityCellMemo.STANDS, cell)
	if known != 0:
		return known == 2
	for offset: Vector2i in [Vector2i(0, 1), Vector2i(1, 1)]:
		var top_left: Vector2i = cell - offset
		if top_left.x < 0 or top_left.y < 0:
			continue
		if not CityMapRules.is_blocked(map, top_left) or CityMapRules.door_at(map, top_left) >= 0:
			return _memo.remember_flag(Hd2dCityCellMemo.STANDS, cell, true)
	return _memo.remember_flag(Hd2dCityCellMemo.STANDS, cell, false)


## 会放盒体的格：立体图块，且不是人物会站上的格。
func is_solid(cell: Vector2i) -> bool:
	var known: int = _memo.flag(Hd2dCityCellMemo.SOLID, cell)
	if known != 0:
		return known == 2
	var solid: bool = height(cell) > 0.0 and not stands_on(cell)
	return _memo.remember_flag(Hd2dCityCellMemo.SOLID, cell, solid)


func _ground_color(cell: Vector2i) -> Color:
	if not has_table():
		return FALLBACK_GROUND
	# 换成港内船模的帆、船体格下面是水（帆的米白占位色不再露在海面没盖到的地方）；岸上船台的船下面铺码头。
	var key: String = category(cell)
	if _moored != null:
		key = _moored.ground_key(cell, key)
	return colors.get(key, UNKNOWN_COLOR)


func build() -> Node3D:
	_memo.begin(map.width, map.height)
	_moored = Hd2dCityMooredShips.new(self)
	houses = Hd2dCityHouses.new(
		self,
		Hd2dCityHouseStyle.house_rules(
			Hd2dSceneDesc.section(prop_rules, "houses"),
			Hd2dCityHouseStyle.style_of(prop_rules, map.map_id, region),
			map.map_id,
			art
		)
	)
	LoadTrace.step("geo.plan")
	houses.plan()
	Hd2dCityEspadana.strip_towers(houses)
	houses.lower_leftovers(_memo)
	leftover_boxes = Hd2dCityLeftoverBoxes.attached(self)
	_paving = Hd2dCityPaving.zones(self)
	var root: Node3D = Node3D.new()
	root.name = "CityGeometry"
	var image: Image = Image.create(map.width, map.height, false, Image.FORMAT_RGB8)
	var layers: Image = Image.create(map.width, map.height, false, Image.FORMAT_RGB8)
	var ground_textures: Array[Texture2D] = []
	var groups: Dictionary = {}
	var owners: Dictionary = Hd2dCityBoxes.owners(self)
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			image.set_pixel(x, y, _ground_color(cell))
			var surface: Texture2D = null
			if (not is_solid(cell) and not _moored.covers(cell)) or _moored.on_berth(cell):
				surface = art_texture("mat", _moored.ground_key(cell, art_key(cell, "material")))
			if surface != null:
				if not ground_textures.has(surface):
					ground_textures.append(surface)
				var layer: int = ground_textures.find(surface) + 1
				layers.set_pixel(x, y, Color8(layer, Hd2dCityPaving.stone(self, cell), 0))
			if not is_solid(cell) or houses.covers(cell):
				continue
			var key: String = Hd2dCityBoxes.key(self, cell, owners)
			var cells: Array = groups.get_or_add(key, [])
			cells.append(cell)
	LoadTrace.step("geo.ground")
	Hd2dCityHarbor.paint_banks(self, image, layers)
	# 盒体脚下（掀顶时露出的房内地面）固定铺本区广场地砖（庭院），缺图时取最近街面（主导 2026-10-29）。
	var yard: Texture2D = art_texture(
		"mat", Hd2dSceneDesc.text(Hd2dCityPaving.keys_for(self), "square", "")
	)
	if yard != null and not ground_textures.has(yard):
		ground_textures.append(yard)
	var yard_layer: int = ground_textures.find(yard) + 1 if yard != null else 0
	Hd2dCityGround.fill_indoor(
		layers, func(cell: Vector2i) -> bool: return is_solid(cell), yard_layer
	)
	Hd2dCityYards.ground(self, layers, ground_textures)
	root.add_child(Hd2dCityGround.for_city(self, image, layers, ground_textures))
	LoadTrace.step("geo.boxes")
	var chunks: Dictionary = {}
	Hd2dCityBoxes.build(self, root, chunks, groups, owners)
	var extras: Array[GeometryInstance3D] = []
	extras.append_array(_decals())
	LoadTrace.step("geo.houses")
	extras.append_array(houses.build())
	for extra: GeometryInstance3D in extras:
		_chunk(root, chunks, str(extra.get_meta(&"chunk"))).add_child(extra)
	LoadTrace.step("geo.chimneys")
	var chimneys: Node3D = (
		Hd2dCityChimneys.new(self, Hd2dSceneDesc.section(prop_rules, "chimneys")).build()
	)
	LoadTrace.step("geo.tile_models")
	var models: Node3D = tile_models.build()
	var props: Hd2dCityProps = Hd2dCityProps.new(self)
	LoadTrace.step("geo.yards")
	var yards: Node3D = Hd2dCityYards.build(self)
	var flora: Node3D = _flora(props)
	for extra: Node3D in [
		_tile_props(),
		models,
		flora,
		props.build(),
		props.models,
		chimneys,
		yards,
		Hd2dCityPalisade.build(self),
		Hd2dCityEspadana.build(self),
		Hd2dCityKeep.build(self),
		Hd2dCityHouseNative.shelters(self, 1.6)
	]:
		if extra.get_child_count() > 0:
			root.add_child(extra)
		else:
			extra.free()
	LoadTrace.step("geo.finish")
	prop_footprints = props.footprints()
	_memo.end()
	return root


func _chunk(root: Node3D, chunks: Dictionary, key: String) -> Node3D:
	if not chunks.has(key):
		var chunk: Node3D = Node3D.new()
		chunk.name = "Chunk_%s" % key
		root.add_child(chunk)
		chunks[key] = chunk
	return chunks[key]


## 立面贴花：原版立面是一行行图块画的竖直墙，3D 里只露最南一行的南面。某格往南数到立面底行共 k 行，
## 贴花就贴在那一面离地约 k 米处；上下两行同一贴花算一扇，贴在两行之间，放不下时压到墙顶以下。同一行连续、
## 同键、同立面的格算一段，按贴花宽度（64 像素/米）均匀排开，太短太矮时等比缩小；门扇列不贴。每块 16×16 格每键一个 MultiMesh。
func _decals() -> Array[MultiMeshInstance3D]:
	var groups: Dictionary = {}
	_door_faces = _door_face_map()
	for y: int in map.height:
		var x: int = 0
		while x < map.width:
			var cell: Vector2i = Vector2i(x, y)
			var key: String = _facade_decal(cell)
			if key.is_empty():
				x += 1
				continue
			var face: int = _face_row(cell)
			var stacked: bool = _stacked(cell, key)
			var run: int = 1
			while x + run < map.width:
				var next: Vector2i = Vector2i(x + run, y)
				if (
					_facade_decal(next) != key
					or _face_row(next) != face
					or _stacked(next, key) != stacked
				):
					break
				run += 1
			_add_run(groups, cell, run, key, face, stacked)
			x += run
	_scatter_facade(groups)
	for face: Vector2i in _door_faces:
		var door_key: String = _door_faces[face]
		if not houses.covers(face):
			_add_door_decal(groups, face, door_key)
	var nodes: Array[MultiMeshInstance3D] = []
	for group: String in groups:
		var parts: PackedStringArray = group.split("|")
		var texture: Texture2D = art_texture("decal", parts[1])
		var quad: QuadMesh = QuadMesh.new()
		quad.size = Vector2(texture.get_size()) / PIXELS_PER_METER
		var multi: MultiMesh = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = quad
		var list: Array = groups[group]
		multi.instance_count = list.size()
		for index: int in list.size():
			var placed: Transform3D = list[index]
			multi.set_instance_transform(index, placed)
		var node: MultiMeshInstance3D = MultiMeshInstance3D.new()
		node.name = "Decals_%s" % parts[1]
		node.multimesh = multi
		node.material_override = _surface_material(Color.WHITE, texture, true, true, null)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.set_meta(&"chunk", parts[0])
		nodes.append(node)
	return nodes


func _add_run(
	groups: Dictionary, cell: Vector2i, run: int, key: String, face: int, stacked: bool
) -> void:
	var texture: Texture2D = art_texture("decal", key)
	var size: Vector2 = Vector2(texture.get_size()) / PIXELS_PER_METER
	var wall: float = height(Vector2i(cell.x, face))
	var scale: float = minf(1.0, minf(wall / size.y, run * cell_size / size.x))
	var count: int = maxi(1, floori(run * cell_size / (size.x * scale)))
	var span: float = run * cell_size / count
	var half: float = size.y * scale * 0.5
	var lift: float = half
	if _decal_centered(key):
		var rows: float = (face - cell.y) + (1.0 if stacked else 0.5)
		lift = clampf(rows * cell_size, half, wall - half)
	for index: int in count:
		var along: float = cell.x * cell_size + span * (index + 0.5)
		var at: Vector3 = Vector3(along, lift, (face + 1) * cell_size + DECAL_GAP)
		var chunk: String = "%d_%d" % [floori(along / cell_size) / CHUNK_CELLS, face / CHUNK_CELLS]
		var group: String = "%s|%s" % [chunk, key]
		if not groups.has(group):
			groups[group] = []
		var list: Array = groups[group]
		list.append(Transform3D(Basis.from_scale(Vector3(scale, scale, 1.0)), at))


## 散布贴花规则（city_props.json 的 decal_scatter）中 on 为指定面的条目，保持文件里的顺序。
func _scatter_rules(on: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var raw: Variant = prop_rules.get("decal_scatter", [])
	if not raw is Array:
		return found
	var list: Array = raw
	for item: Variant in list:
		if item is Dictionary:
			var rule: Dictionary = item
			if Hd2dSceneDesc.text(rule, "on", "") == on:
				found.append(rule)
	return found


## 散布规则是否取这一格：类别在规则里，按格坐标散列（每条规则错开）取 1/every，与同规则已放位置的
## 切比雪夫距离不小于 spacing。
func _scatter_pick(rule: Dictionary, salt: int, cell: Vector2i, placed: Array[Vector2i]) -> bool:
	var categories: Array = rule.get("categories", [])
	if not categories.has(category(cell)):
		return false
	var every: int = maxi(1, int(Hd2dSceneDesc.number(rule, "every", 1)))
	if posmod(cell_hash(cell + Vector2i(101 * salt, 37 * salt)), every) != 0:
		return false
	return not _crowded(placed, cell, int(Hd2dSceneDesc.number(rule, "spacing", 1)))


## 原版没有对应图块的立面贴花（on 为 facade，如墙面装饰、阳台）：只放在规则类别的盒体格上，
## 以该格起向东取贴花宽度那么多格，这些格与左右留空都是空墙（见 _facade_free）；
## min_row 为离立面底行的最少行数（阳台只放二层以上），且所在行要在墙高以内。高度与窗一样按所在行换算；
## 同一立面上各条规则的散布贴花（连同留空）互不重叠。
func _scatter_facade(groups: Dictionary) -> void:
	var rules: Array[Dictionary] = _scatter_rules("facade")
	# 立面底行 → 已被散布贴花（连同留空）占用的列；各条规则共用，互不重叠。
	var used: Dictionary = {}
	for index: int in rules.size():
		var rule: Dictionary = rules[index]
		var key: String = Hd2dSceneDesc.text(rule, "decal", "")
		var texture: Texture2D = art_texture("decal", key)
		if texture == null:
			continue
		var width: int = ceili(texture.get_width() / PIXELS_PER_METER / cell_size)
		var min_row: int = int(Hd2dSceneDesc.number(rule, "min_row", 0))
		var categories: Array = rule.get("categories", [])
		var placed: Array[Vector2i] = []
		for y: int in map.height:
			for x: int in map.width - width:
				var cell: Vector2i = Vector2i(x, y)
				if not is_solid(cell) or not _scatter_pick(rule, index + 1, cell, placed):
					continue
				var face: int = _face_row(cell)
				var row: int = face - y
				if row < min_row or (row + 1) * cell_size > height(cell):
					continue
				if not _facade_free(cell, width, face, categories):
					continue
				var columns: Dictionary = used.get(face, {})
				var taken: bool = false
				for column: int in range(x - SCATTER_MARGIN, x + width + SCATTER_MARGIN):
					taken = taken or columns.has(column)
				if taken:
					continue
				for column: int in range(x - SCATTER_MARGIN, x + width + SCATTER_MARGIN):
					columns[column] = true
				used[face] = columns
				placed.append(cell)
				_add_run(groups, cell, width, key, face, false)


## 从 cell 起向东 width 格可放散布贴花：这些格连同左右各 SCATTER_MARGIN 格都是同一立面、规则类别里的
## 盒体格，没有图块贴花，也不在门扇列（离窗、门、招牌都留出空墙）。
func _facade_free(cell: Vector2i, width: int, face: int, categories: Array) -> bool:
	for offset: int in range(-SCATTER_MARGIN, width + SCATTER_MARGIN):
		var next: Vector2i = cell + Vector2i(offset, 0)
		if next.x < 0 or next.x >= map.width or not is_solid(next) or _face_row(next) != face:
			return false
		if houses.covers_face(next, face):
			return false
		if not categories.has(category(next)) or not art_key(next, "decal").is_empty():
			return false
		if is_door_leaf(Vector2i(next.x, face)):
			return false
	return true


## 该格所在立面的底行：往南一直是盒体就继续，直到南邻不是盒体。
func _face_row(cell: Vector2i) -> int:
	var row: int = cell.y
	while row + 1 < map.height and is_solid(Vector2i(cell.x, row + 1)):
		row += 1
	return row


## 上一行同列是同一贴花（两行一扇窗的下半）。
func _stacked(cell: Vector2i, key: String) -> bool:
	var north: Vector2i = cell - Vector2i(0, 1)
	return north.y >= 0 and is_solid(north) and art_key(north, "decal") == key


## 该格立面上的贴花键：盒体格、贴花已解析到、不是两行一扇窗的上半、所在列的立面底行
## 不是门扇；否则为空。
func _facade_decal(cell: Vector2i) -> String:
	if not is_solid(cell) or houses.covers_face(cell, _face_row(cell)):
		return ""
	var key: String = art_key(cell, "decal")
	if key.is_empty() or art_texture("decal", key) == null:
		return ""
	var south: Vector2i = cell + Vector2i(0, 1)
	if south.y < map.height and is_solid(south) and art_key(south, "decal") == key:
		return ""
	if is_door_leaf(Vector2i(cell.x, _face_row(cell))):
		return ""
	return key


## 门所在立面的左格 → 门贴花键：有效门位按 door_decals；原版画了门、但不在 door_at 里的门用民居门，
## 同一立面已有 door_at 门时不重复贴。
func _door_face_map() -> Dictionary:
	var faces: Dictionary = {}
	for door: Vector2i in door_decals:
		var face: Vector2i = door_face(door)
		if face.y >= 0:
			faces[face] = door_decals[door]
	for leaf: Vector2i in drawn_doors():
		var drawn: Vector2i = door_face(leaf)
		if drawn.y >= 0 and not faces.has(drawn):
			faces[drawn] = DRAWN_DOOR_DECAL
	return faces


## 门所在的立面：门位与其上一行都可以走进去（原版门图块的下半在脚下一行），
## 从门位一行起往北找第一行两格中有盒体的，门贴在这一行的南面；找不到（如门在地图边缘）为 y = -1。
func door_face(door: Vector2i) -> Vector2i:
	for row: int in range(door.y, maxi(-1, door.y - 3), -1):
		if is_solid(Vector2i(door.x, row)) or is_solid(Vector2i(door.x + 1, row)):
			return Vector2i(door.x, row)
	return Vector2i(door.x, -1)


## 原版地图上画的门：映射表 door_leaf 为 left 的格、右邻为 right，且下一行不再是左半门扇（取一列门扇的最下一行）。
## 返回各门最下一行左半门扇的格；从这里用 door_face 推出门所在立面，与 door_at 门同法。
func drawn_doors() -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width - 1:
			var cell: Vector2i = Vector2i(x, y)
			if _door_leaf(cell) != "left" or _door_leaf(cell + Vector2i(1, 0)) != "right":
				continue
			if y + 1 < map.height and _door_leaf(cell + Vector2i(0, 1)) == "left":
				continue
			found.append(cell)
	return found


## 该格图块的门扇标记（left、right 或空）。
func _door_leaf(cell: Vector2i) -> String:
	var row: Dictionary = _row(cell)
	return Hd2dSceneDesc.text(row, "door_leaf", "")


## 门旁挂牌所在墙面的 z（米）：挂牌在门东侧第二格那一列，从门所在立面那一行起往南连续是盒体就继续，
## 取最后一格的南沿；那一格归某户时只走到本户为止，不越过户的南墙走进院子或邻户（巴拿马城 31,17）。
## 那一列在门面行不是盒体（门在墙角）时按两脚格南沿。
func sign_wall_front(door: Vector2i) -> float:
	var column: int = door.x + 2
	var row: int = door_face(door).y
	if column >= map.width or row < 0 or not is_solid(Vector2i(column, row)):
		return (door.y + 2.0) * cell_size
	var owner: Variant = houses._covered.get(Vector2i(column, row))
	while row + 1 < map.height and is_solid(Vector2i(column, row + 1)):
		var next: Vector2i = Vector2i(column, row + 1)
		if houses.yards.has(next) or (owner != null and houses._covered.get(next) != owner):
			break
		row += 1
	return (row + 1.0) * cell_size - houses.front_recess(Vector2i(column, row))


## 门所在立面上门扇占的两格（不再贴图块贴花）。
func is_door_leaf(cell: Vector2i) -> bool:
	return _door_faces.has(cell) or _door_faces.has(cell - Vector2i(1, 0))


## 门贴花：落地，水平居中于门位两格，贴在门所在立面的南面；墙比贴花矮时等比缩小。
func _add_door_decal(groups: Dictionary, face: Vector2i, key: String) -> void:
	var texture: Texture2D = art_texture("decal", key)
	if texture == null:
		return
	var size: Vector2 = Vector2(texture.get_size()) / PIXELS_PER_METER
	var wall: float = maxf(height(face), height(face + Vector2i(1, 0)))
	var scale: float = minf(1.0, wall / size.y)
	var at: Vector3 = Vector3(
		(face.x + 1) * cell_size, size.y * scale * 0.5, (face.y + 1) * cell_size + DECAL_GAP
	)
	var group: String = "%d_%d|%s" % [(face.x + 1) / CHUNK_CELLS, face.y / CHUNK_CELLS, key]
	if not groups.has(group):
		groups[group] = []
	var list: Array = groups[group]
	list.append(Transform3D(Basis.from_scale(Vector3(scale, scale, 1.0)), at))


## 门、拱类贴花（manifest 锚点 bottom_center）落地；窗类居墙面中部。
func _decal_centered(key: String) -> bool:
	return not (key.begins_with("door") or key == "arch")


## 植被公告板：植被格按 FLORA_SPACING 格点栽，键按格点轮换；连成一片却没碰上格点的小簇在
## 首格栽一棵；成片植被按 city_props.json 的 flora 稀疏取样。公告板只绕竖轴转（hd2d.md §5），
## 底边中心落在格中心；挡住主角时与墙面一样半透明。
func _flora(props: Hd2dCityProps) -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "Flora"
	var flora_rule: Dictionary = Hd2dSceneDesc.section(prop_rules, "flora")
	var planted: Dictionary = {}
	var spread: Hd2dCityFloraSpread = Hd2dCityFloraSpread.new(self)
	# 本区列了树种时改栽低模（Hd2dCityTrees）：全部植被格交给它挑点，不再按格点立公告板。
	var species: Dictionary = Hd2dCityTrees.species_table(
		prop_rules, Hd2dCityHouseStyle.style_of(prop_rules, map.map_id, region)
	)
	var candidates: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if planted.has(cell) or not is_flora(cell) or stands_on(cell):
				continue
			var cluster: Array[Vector2i] = _cluster(cell, planted)
			if not species.is_empty():
				candidates.append_array(cluster)
				continue
			var spots: Array[Vector2i] = []
			# 成片植被（丛林）格点太多：超过 large_cluster_cells 格的簇按格坐标散列只留 1/large_cluster_every。
			var thin: int = 1
			if (
				cluster.size()
				> int(Hd2dSceneDesc.number(flora_rule, "large_cluster_cells", 1 << 30))
			):
				thin = maxi(1, int(Hd2dSceneDesc.number(flora_rule, "large_cluster_every", 1)))
			for member: Vector2i in cluster:
				if member.x % FLORA_SPACING == 1 and member.y % FLORA_SPACING == 1:
					if posmod(cell_hash(member), thin) == 0:
						spots.append(member)
			if spots.is_empty():
				spots.append(cluster[0])
			for spot: Vector2i in spread.spots(cluster, spots):
				var keys: Array[String] = flora_keys(spot)
				var key: String = keys[
					(spot.x / FLORA_SPACING + spot.y / FLORA_SPACING) % keys.size()
				]
				var texture: Texture2D = art_texture("flora", key)
				if texture == null:
					texture = art_texture("flora", keys[0])
				var tall: float = (
					texture.get_size().y / PIXELS_PER_METER if texture != null else 0.0
				)
				if Hd2dCityHouseModels.shades(self, spot, tall):
					continue
				var at: Vector3 = Hd2dPicker.square_center(spot, cell_size)
				var scale: float = spread.fit(at, texture)
				if scale <= 0.0:
					continue
				var label: String = "Flora_%d_%d" % [spot.x, spot.y]
				var tree: MeshInstance3D = upright(label, texture, at)
				tree.scale = Vector3.ONE * scale
				spread.shade(tree.material_override as ShaderMaterial)
				holder.add_child(tree)
				spread.add_contact(at, texture, scale)
	var contacts: MultiMeshInstance3D = spread.contacts()
	if contacts != null:
		holder.add_child(contacts)
	if not species.is_empty():
		candidates.append_array(Hd2dCityTrees.extra_spots(self, species))
		var trees: Hd2dCityTrees = Hd2dCityTrees.new(self)
		trees.plant(props.maker(), candidates, species)
		trees.plant_corners(props.maker(), species)
		tree_spots = trees.planted
	return holder


## 映射表图块行的道具键（prop），没有时为空。
func tile_prop(cell: Vector2i) -> String:
	var row: Dictionary = _row(cell)
	return Hd2dSceneDesc.text(row, "prop", "")


## 图块道具的摆法（city_props.json 的 tile_props）；未登记时为空表。regions.{区} 逐项覆盖（伊斯兰区船台 5 行）。
func tile_prop_spec(key: String) -> Dictionary:
	var spec: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(prop_rules, "tile_props"), key
	)
	var own: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(spec, "regions"), String(region)
	)
	return spec if own.is_empty() else spec.merged(own, true)


## 该格的盒体被道具替换：整片道具（footprint）的簇，或立在地面上的道具（ground，如墓地十字），
## 且道具解析到了贴图；缺图时保留映射表的盒体作占位。
func _replaced_by_prop(cell: Vector2i) -> bool:
	if _moored == null:
		_moored = Hd2dCityMooredShips.new(self)
	if _moored.covers(cell):
		return true
	var entry: Dictionary = _footprint_clusters().get(cell, {})
	if entry.is_empty():
		var key: String = tile_prop(cell)
		var mount: String = Hd2dSceneDesc.text(tile_prop_spec(key), "mount", "")
		return mount == "ground" and (tile_models.has_model(key) or tile_prop_texture(key) != null)
	var key: String = entry["key"]
	return tile_prop_texture(key) != null


## 图块道具贴图：先取本区 hd2d:city:{r}:prop:{key}，缺图时回退南欧版（摆法写 region_fallback: false 的不回退，
## 如尺寸各区不同的船台）；两者都缺时为 null（保留盒体）。
func tile_prop_texture(key: String) -> Texture2D:
	var texture: Texture2D = art_texture("prop", key)
	if texture != null or art == null or region == TILE_PROP_FALLBACK_REGION:
		return texture
	if not Hd2dSceneDesc.flag(tile_prop_spec(key), "region_fallback", true):
		return null
	var id: StringName = StringName("hd2d:city:%s:prop:%s" % [TILE_PROP_FALLBACK_REGION, key])
	if not _textures.has(id):
		_textures[id] = Hd2dCityArt.texture(self, id)
	return _textures[id]


## 映射表图块道具（本区缺图回退南欧版，仍缺时保留盒体）：ground、box_top 立竖轴公告板（Hd2dCityUprightProps）；
## footprint 每簇一块后仰 tilt_degrees 的公告板，高度按行数拉伸，摆法有 ramp 段时下铺木滑道（Hd2dCitySlipways）。
func _tile_props() -> Node3D:
	var holder: Node3D = Node3D.new()
	holder.name = "TileProps"
	Hd2dCityUprightProps.add_to(self, holder)
	var done: Dictionary = {}
	var clusters: Dictionary = _footprint_clusters()
	for cell: Vector2i in clusters:
		var entry: Dictionary = clusters[cell]
		var low: Vector2i = entry["low"]
		var high: Vector2i = entry["high"]
		var key: String = entry["key"]
		var texture: Texture2D = tile_prop_texture(key)
		if done.has(low) or texture == null:
			continue
		done[low] = true
		var spec: Dictionary = tile_prop_spec(key)
		var rows: int = high.y - low.y + 1
		var size: Vector2 = Vector2(texture.get_size()) / PIXELS_PER_METER
		size.y *= rows / Hd2dSceneDesc.number(spec, "rows", rows)
		var node: MeshInstance3D = MeshInstance3D.new()
		node.name = "TileProp_%s_%d_%d" % [key, low.x, low.y]
		var quad: QuadMesh = QuadMesh.new()
		quad.size = size
		quad.center_offset = Vector3(0.0, size.y * 0.5, 0.0)
		node.mesh = quad
		node.material_override = _surface_material(Color.WHITE, texture, true, true, null)
		node.position = Vector3(
			(low.x + high.x + 1) * 0.5 * cell_size, 0.0, (high.y + 1) * cell_size
		)
		node.rotation.x = -deg_to_rad(Hd2dSceneDesc.number(spec, "tilt_degrees", 0.0))
		holder.add_child(node)
		var slipway: Hd2dCitySlipways = Hd2dCitySlipways.plan(self, entry, spec)
		if slipway != null:
			node.position.y = slipway.top_at(node.position.z)
			var timber: Texture2D = Hd2dCitySlipways.timber(self, spec)
			var wood: Color = colors.get("hull", FALLBACK_BOX)
			holder.add_child(slipway.node(_surface_material(wood, timber, false, false, null)))
	if _moored != null and not (_moored.clusters.is_empty() and _moored.berths.is_empty()):
		holder.add_child(_moored.build(self))
	return holder


## 整片（footprint）图块道具的簇：格 → {key, low, high}，见 Hd2dFootprintClusters；首次用时建。
func _footprint_clusters() -> Dictionary:
	if not _clusters_ready:
		_clusters_ready = true
		_clusters = Hd2dFootprintClusters.find(self)
	return _clusters


## 格坐标的整数散列（非负），只用于道具取样，与规则随机数无关。
static func cell_hash(cell: Vector2i) -> int:
	return absi((cell.x * 73856093) ^ (cell.y * 19349663))


func _crowded(placed: Array[Vector2i], cell: Vector2i, spacing: int) -> bool:
	for other: Vector2i in placed:
		if absi(other.x - cell.x) < spacing and absi(other.y - cell.y) < spacing:
			return true
	return false


## 竖立公告板（植被、图块道具、还没有低模的道具）：底边中心落在 at，只绕竖轴朝向镜头，挡住主角时半透明。
func upright(label: String, texture: Texture2D, at: Vector3) -> MeshInstance3D:
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = label
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(texture.get_size()) / PIXELS_PER_METER
	quad.center_offset = Vector3(0.0, quad.size.y * 0.5, 0.0)
	node.mesh = quad
	node.material_override = _upright_material(texture)
	node.position = at
	return node


func _upright_material(texture: Texture2D) -> ShaderMaterial:
	var cache_key: String = "flora|%d" % texture.get_instance_id()
	if _materials.has(cache_key):
		return _materials[cache_key]
	var material: ShaderMaterial = _new_material(Color.WHITE, texture, true, null)
	material.set_shader_parameter(&"billboard_y", true)
	_materials[cache_key] = material
	fade_materials.append(material)
	return material


## 与 start 四邻相连的植被格，记入 planted。
func _cluster(start: Vector2i, planted: Dictionary) -> Array[Vector2i]:
	var cluster: Array[Vector2i] = []
	var queue: Array[Vector2i] = [start]
	planted[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		cluster.append(cell)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if next.x < 0 or next.y < 0 or next.x >= map.width or next.y >= map.height:
				continue
			if planted.has(next) or not is_flora(next) or stands_on(next):
				continue
			planted[next] = true
			queue.append(next)
	return cluster


## 盒体与贴花的表面材质；top 为顶面材质（可为 null）。
## fade 为真时登记到 fade_materials，随主角位置做遮挡半透明。
func _surface_material(
	color: Color, surface: Texture2D, fade: bool, decal: bool, top: Texture2D
) -> ShaderMaterial:
	var cache_key: String = (
		"%s|%d|%d|%s|%s"
		% [
			color.to_html(),
			surface.get_instance_id() if surface != null else 0,
			top.get_instance_id() if top != null else 0,
			fade,
			decal
		]
	)
	if _materials.has(cache_key):
		return _materials[cache_key]
	var material: ShaderMaterial = _new_material(color, surface, decal, top)
	_materials[cache_key] = material
	if fade:
		fade_materials.append(material)
	return material


func _new_material(color: Color, surface: Texture2D, decal: bool, top: Texture2D) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = FADE_SHADER
	# 有材质时取材质原色，占位色只在缺图时用。
	material.set_shader_parameter(&"albedo", Color.WHITE if surface != null else color)
	material.set_shader_parameter(&"use_texture", surface != null and not decal)
	material.set_shader_parameter(&"use_mesh_uv", surface != null and decal)
	material.set_shader_parameter(&"use_top", surface != null and top != null and not decal)
	if surface != null:
		material.set_shader_parameter(&"albedo_texture", surface)
		material.set_shader_parameter(&"tile_meters", TILE_METERS * cell_size)
	if top != null:
		material.set_shader_parameter(&"top_texture", top)
	return material


## 主角在屏幕上的位置（0–1）、半径（屏幕高度为 1）与视深；半径为 0 时关闭遮挡半透明。
## boxes 为挡住主角、要整栋半透明的房子包围盒（Hd2dCityOccluders，RC-073）；trees 为挡住主角的树的包围盒，
## 只给树的材质（树先占位，盒内的墙面不跟着透）。weights、tree_weights 为各盒权重（0–1，
## Hd2dCityFadeRamp 渐升渐降，RCW-0041），缺的按 1。cuts 为房子各盒的掀顶高度（世界 y，以上整片隐去），
## 缺的不掀顶；树不掀顶。
func set_focus(
	uv: Vector2,
	radius: float,
	depth: float,
	boxes: Array[AABB] = [],
	trees: Array[AABB] = [],
	weights: PackedFloat32Array = PackedFloat32Array(),
	tree_weights: PackedFloat32Array = PackedFloat32Array(),
	cuts: PackedFloat32Array = PackedFloat32Array()
) -> void:
	for material: ShaderMaterial in fade_materials + tree_fade_materials:
		material.set_shader_parameter(&"focus_uv", uv)
		material.set_shader_parameter(&"focus_radius", radius)
		material.set_shader_parameter(&"focus_depth", depth)
	var with_trees: Array[AABB] = trees.duplicate()
	with_trees.append_array(boxes)
	var house_weights: PackedFloat32Array = _filled(weights, boxes.size())
	var all_weights: PackedFloat32Array = _filled(tree_weights, trees.size())
	all_weights.append_array(house_weights)
	var house_cuts: PackedFloat32Array = _filled(cuts, boxes.size(), Hd2dCityOccluders.NO_CUT)
	var all_cuts: PackedFloat32Array = _filled(
		PackedFloat32Array(), trees.size(), Hd2dCityOccluders.NO_CUT
	)
	all_cuts.append_array(house_cuts)
	_set_boxes(fade_materials, boxes, house_weights, house_cuts)
	_set_boxes(tree_fade_materials, with_trees, all_weights, all_cuts)


## values 截取或补足到 count 个，缺的按 fill。
static func _filled(
	values: PackedFloat32Array, count: int, fill: float = 1.0
) -> PackedFloat32Array:
	var result: PackedFloat32Array = values.slice(0, count)
	while result.size() < count:
		result.append(fill)
	return result


## 把整片淡出的包围盒与权重（至多 Hd2dCityOccluders.MAX_BOXES 个）交给一组材质。
static func _set_boxes(
	materials: Array[ShaderMaterial],
	boxes: Array[AABB],
	weights: PackedFloat32Array,
	cuts: PackedFloat32Array
) -> void:
	var count: int = mini(boxes.size(), Hd2dCityOccluders.MAX_BOXES)
	var lows: PackedVector3Array = []
	var highs: PackedVector3Array = []
	var strengths: PackedFloat32Array = []
	var tops: PackedFloat32Array = []
	lows.resize(Hd2dCityOccluders.MAX_BOXES)
	highs.resize(Hd2dCityOccluders.MAX_BOXES)
	strengths.resize(Hd2dCityOccluders.MAX_BOXES)
	tops.resize(Hd2dCityOccluders.MAX_BOXES)
	for index: int in count:
		lows[index] = boxes[index].position
		highs[index] = boxes[index].end
		strengths[index] = weights[index]
		tops[index] = cuts[index]
	for material: ShaderMaterial in materials:
		material.set_shader_parameter(&"fade_box_count", count)
		material.set_shader_parameter(&"fade_box_min", lows)
		material.set_shader_parameter(&"fade_box_max", highs)
		material.set_shader_parameter(&"fade_box_weight", strengths)
		material.set_shader_parameter(&"fade_box_cut", tops)
