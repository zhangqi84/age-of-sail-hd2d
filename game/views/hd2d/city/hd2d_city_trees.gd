# docs/art/prop-models.md 第 5 节：城市树木低模（主线二，用户 2026-10-26：“树木像纸片，模型互相压盖”）。
# 植被格不再立公告板，改按文化区的树种拼低模：树干台体 + 树冠几簇压扁的球体（带世界坐标平铺的叶、树皮材质），
# 与道具共用 Hd2dCityPropModels 的分块合批。摆放先挑点后栽：树与树按冠幅留间距，树冠不压进建筑，
# 门前与人物会站上的格不栽；成片植被按冠幅稀疏取样（密度比原来的 3 格格点低）。
# 树种表与开关在 city_props.json 的 trees 段，只对列出的文化区生效，其余区照旧立公告板。
# 用户 2026-10-27：橄榄约占一半、成年树尺寸；加少量平顶伞松；柏树只在路边成排种。
# 树种表里值为 grove 的植被键：贴着铺装路的格栽 roadside 树种，其余按 grove_mix 的权重散列挑。
class_name Hd2dCityTrees
extends RefCounted

## 树干偏移上限（米）：树干占地半宽 0.25 米（Hd2dCityPropModels.add_tree），再偏就伸进邻格（可能是落脚格）。
const JITTER_MAX: float = 0.24

## 树种 → 冠幅半径（米）。摆放间距、离墙距离都按它算。
const CROWN: Dictionary = {
	"olive": 1.6,
	"pine": 1.8,
	"oak": 1.8,
	"linden": 1.3,
	"cypress": 0.6,
	"cypress_tall": 0.5,
	"date_palm": 1.5,
	"baobab": 1.9,
	"coconut": 1.2,
	"coconut_tall": 1.6,
	"shrub": 0.45,
	"dry_shrub": 0.5
}
## 树种 → 贴墙时最多缩到的比例，再小就不栽。不小于 ADULT 的是成年乔木：不缩成小树，放不下时退成
## 本区 grove_mix 里冠幅最小的成年树，再不行改栽灌木。
const MIN_SCALE: Dictionary = {
	"olive": 0.9,
	"pine": 0.9,
	"oak": 0.9,
	"linden": 0.9,
	"cypress": 0.7,
	"cypress_tall": 0.9,
	"date_palm": 0.9,
	"baobab": 0.9,
	"coconut": 0.9,
	"coconut_tall": 0.9,
	"shrub": 0.7,
	"dry_shrub": 0.7
}
const ADULT: float = 0.9
## 橄榄、伞松部件按这个比例整体缩放（部件尺寸按冠幅 1.9、2.1 米写，城里地块窄，缩到 CROWN 的冠幅）。
const OLIVE_SCALE: float = 0.84
const PINE_SCALE: float = 0.86
## 椰子树部件按真实尺寸写，整体乘这个比例到游戏比例（用户 2026-11-08 选 A 档，顶高约 5 米）。
const COCONUT_SCALE: float = 0.61
## 印度普通港房边的高椰子树（主导 2026-11-14：全港镜头里像牙签）：在椰子树上再放大这么多倍，并按位置散列倾斜。
const TALL_COCONUT: float = 1.4
const TALL_LEAN_DEGREES: float = 9.0
## 路边判定看的格：上下左右各 ROAD_REACH 格。
const ROAD_REACH: int = 2
const ROAD_STEPS: Array[Vector2i] = [
	Vector2i(-1, 0),
	Vector2i(1, 0),
	Vector2i(0, -1),
	Vector2i(0, 1),
	Vector2i(-2, 0),
	Vector2i(2, 0),
	Vector2i(0, -2),
	Vector2i(0, 2)
]
## 墙角补种的树干离格心的距离（格，plant_corners）。
const CORNER_OFFSET: float = 0.35
## 补种格的植被键与图块类别（extra_spots）。
const EXTRA_KEY: String = "tree_a"
const EXTRA_CATEGORIES: Array[String] = ["grass", "ground"]
## 树种表里表示“按路边与权重挑”的值。
const GROVE: String = "grove"
## 冠幅以外再留的空隙（米）。
const GAP: float = 0.3
## 树冠可伸到墙边的比例：冠幅的这一份以内不能有建筑格。
const WALL_CLEAR: float = 0.8
## 门前不栽：门面格以南这么多行、门两侧各一列以内。
const DOOR_ROWS: int = 3

var geometry: Hd2dCityGeometry
## 已栽的树：[格, 世界 xz 位置, 冠幅半径, 树种, 世界包围盒]。道具摆放据此避开树干，遮挡判定用包围盒。
var planted: Array = []


func _init(source: Hd2dCityGeometry) -> void:
	geometry = source


## 本区的树种表（flora 键 → 树种）；本区没列出时为空（照旧立公告板）。
static func species_table(rules: Dictionary, region: StringName) -> Dictionary:
	var regions: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(rules, "trees"), "regions"
	)
	return Hd2dSceneDesc.section(regions, String(region))


## 在 spots（植被格，按簇给出）里挑点栽树：按格坐标散列定顺序，逐个检查间距、离墙与门前。
func plant(maker: Hd2dCityPropModels, spots: Array[Vector2i], table: Dictionary) -> void:
	# 照效果图指定的院子树（非洲码头楼侧院的猴面包树，主导 2026-11-14）先栽，不按离墙缩小。
	# 房边棕榈（flank_trees）也走这里：进城处近景范围（trees.entry_clear）照样不栽。
	var clear: Dictionary = {}
	_entry_clear(clear)
	for item: Array in geometry.houses.yard_trees:
		var at: Vector2i = item[0]
		if clear.has(at):
			continue
		_try(maker, at, str(item[1]), true)
	var blocked: Dictionary = _door_fronts()
	var order: Array[Vector2i] = spots.duplicate()
	order.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool:
			return Hd2dCityGeometry.cell_hash(a) < Hd2dCityGeometry.cell_hash(b)
	)
	# 先栽成年乔木（冠幅大、最难放），再栽路边成排的树，最后用灌木补空。
	var passes: Array[Array] = [[], [], []]
	# 灌木那一轮栽的树种：本区 shrub 键（印度为枯色矮灌木 dry_shrub），没写时为 shrub。
	var low: String = Hd2dSceneDesc.text(table, "shrub", "shrub")
	for cell: Vector2i in order:
		if blocked.has(cell):
			continue
		var keys: Array[String] = geometry.flora_keys(cell)
		if keys.is_empty():
			keys = [EXTRA_KEY]
		var key: String = keys[posmod(Hd2dCityGeometry.cell_hash(cell) / 7, keys.size())]
		var species: String = _species(cell, key, table)
		var rank: int = 0 if _adult(species) else (2 if species == low else 1)
		passes[rank].append([cell, species])
	var small: String = _smallest_adult(table)
	for rank: int in passes.size():
		for entry: Array in passes[rank]:
			var cell: Vector2i = entry[0]
			var species: String = entry[1]
			if _try(maker, cell, species) or rank != 0:
				continue
			# 成年树放不下：先退成本区冠幅最小的成年树，再不行留给灌木那一轮。
			if small != species and _try(maker, cell, small):
				continue
			# 伊斯兰平顶港（9.25）：沙地上退成的孤零零灌木像一个个绿球，写了 shrub_fallback 为假时不退。
			if Hd2dSceneDesc.flag(table, "shrub_fallback", true):
				passes[2].append([cell, low])


static func _adult(species: String) -> bool:
	var least: float = MIN_SCALE.get(species, 0.0)
	return least >= ADULT


## 本区 grove_mix 里冠幅最小的成年树种；没有时为空。
static func _smallest_adult(table: Dictionary) -> String:
	var best: String = ""
	for raw: Variant in Hd2dSceneDesc.section(table, "grove_mix"):
		var name: String = str(raw)
		if not _adult(name):
			continue
		var crown: float = CROWN[name]
		var best_crown: float = CROWN.get(best, INF)
		if best.is_empty() or crown < best_crown:
			best = name
	return best


## 原版地图没有树格的港补种（用户 2026-10-27：伦敦、阿姆斯特丹少量种橡树、椴树，只种在教堂墙边、
## 大宅院墙内和部分草地，不占路、不挡门）：树种表 extra_maps 列出的港，在主角站不上的草地、空地格里
## 按格散列每 extra_every 格取一格，交给 plant 按冠幅、离墙与门前规则挑点，植被键按 EXTRA_KEY 取树种。
## 院子林子的格（houses.grove_spots，Hd2dCityYards 记下）各港都一并交出；院子格不算离墙判定的建筑格。
static func extra_spots(geometry: Hd2dCityGeometry, table: Dictionary) -> Array[Vector2i]:
	var found: Array[Vector2i] = geometry.houses.grove_spots.duplicate()
	var raw: Variant = table.get("extra_maps", [])
	var maps: Array = raw if raw is Array else []
	if not maps.has(str(geometry.map.map_id)):
		return found
	var every: int = maxi(1, int(Hd2dSceneDesc.number(table, "extra_every", 6)))
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var cell: Vector2i = Vector2i(x, y)
			if geometry.is_solid(cell) or geometry.stands_on(cell) or geometry.is_flora(cell):
				continue
			if geometry.category(cell) not in EXTRA_CATEGORIES:
				continue
			if posmod(Hd2dCityGeometry.cell_hash(cell + Vector2i(5, 3)), every) == 0:
				found.append(cell)
	return found.filter(func(cell: Vector2i) -> bool: return not near_slipway(geometry, cell))


## RC-282：船台（含滑道）与岸上船台的船四周一格内不补种，免得树冠盖住船台上的船（北欧船台修好后阿姆斯特丹露出）。
static func near_slipway(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var next: Vector2i = cell + Vector2i(dx, dy)
			var berth: bool = geometry._moored != null and geometry._moored.on_berth(next)
			if Hd2dCitySlipways.covers(geometry, next) or berth:
				return true
	return false


## 植被键 key 在 cell 处栽的树种：grove 键在路边按 roadside_share 栽 roadside，否则按 grove_mix 权重散列挑。
func _species(cell: Vector2i, key: String, table: Dictionary) -> String:
	var species: String = Hd2dSceneDesc.text(table, key, "")
	if species != GROVE:
		return species
	# 路边格按 roadside_share 的份额栽路边树种（柏树只出现在路边），其余照常按权重挑。
	var share: float = Hd2dSceneDesc.number(table, "roadside_share", 1.0)
	var roll: float = posmod(Hd2dCityGeometry.cell_hash(cell + Vector2i(7, 13)), 100) / 100.0
	if roll < share and _roadside(cell):
		return Hd2dSceneDesc.text(table, "roadside", "")
	var mix: Dictionary = Hd2dSceneDesc.section(table, "grove_mix")
	var total: int = 0
	for name: Variant in mix:
		total += int(Hd2dSceneDesc.number(mix, str(name), 0))
	if total <= 0:
		return ""
	var pick: int = posmod(Hd2dCityGeometry.cell_hash(cell + Vector2i(11, 2)), total)
	for name: Variant in mix:
		pick -= int(Hd2dSceneDesc.number(mix, str(name), 0))
		if pick < 0:
			return str(name)
	return ""


## 路边的植被格：上下左右 ROAD_REACH 格以内有街道、广场或码头铺装格（见 Hd2dCityPaving；没有分区的港
## 看图块类别）。路与树之间常隔一排草，只看紧邻一格时码头那排树会漏掉（2026-10-27 补拍发现）。
func _roadside(cell: Vector2i) -> bool:
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	var back: String = Hd2dSceneDesc.text(keys, "back", "")
	for step: Vector2i in ROAD_STEPS:
		var near: Vector2i = cell + step
		if near.x < 0 or near.y < 0 or near.x >= geometry.map.width:
			continue
		if near.y >= geometry.map.height or geometry.is_solid(near):
			continue
		if geometry._paving.has(near):
			if geometry._paving[near] != back:
				return true
		elif geometry.category(near) == Hd2dCityPaving.PAVED:
			return true
	return false


## 在 cell 栽一棵 species：查离墙与冠幅间距，放得下就栽并返回真；free 为真时不按离墙缩小（指定的院子树）。
func _try(maker: Hd2dCityPropModels, cell: Vector2i, species: String, free: bool = false) -> bool:
	if not CROWN.has(species):
		return false
	var at: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size) + jitter(geometry, cell)
	var flat: Vector2 = Vector2(at.x, at.z)
	var mix: int = Hd2dCityGeometry.cell_hash(cell + Vector2i(3, 5))
	var low: float = 0.95 if _adult(species) else 0.85
	var size: float = low + 0.15 * float(posmod(mix, 100)) / 99.0
	var crown: float = CROWN[species]
	var least: float = MIN_SCALE[species]
	if not free:
		size = minf(size, _wall_room(flat, crown))
	if size < least:
		return false
	var radius: float = crown * size * geometry.cell_size
	if _crowded(flat, radius):
		return false
	var box: AABB = maker.add_tree(species, cell, at, size, float(posmod(mix, 360)) * PI / 180.0)
	planted.append([cell, flat, radius, species, box])
	return true


## 树干在格内的散列偏移（米）：trees.jitter 的 maps 里列出的地图（补给港 100）才偏，最多 meters（不超过 JITTER_MAX）；
## 拉远看时树不再排成格点。其余地图为零，画面不变。
static func jitter(geometry: Hd2dCityGeometry, cell: Vector2i) -> Vector3:
	var spec: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(geometry.prop_rules, "trees"), "jitter"
	)
	var maps: Array = spec.get("maps", [])
	if not maps.has(str(geometry.map.map_id)):
		return Vector3.ZERO
	var reach: float = (
		minf(Hd2dSceneDesc.number(spec, "meters", 0.0), JITTER_MAX) * geometry.cell_size
	)
	var dx: float = posmod(Hd2dCityGeometry.cell_hash(cell + Vector2i(17, 29)), 201) / 100.0 - 1.0
	var dz: float = posmod(Hd2dCityGeometry.cell_hash(cell + Vector2i(31, 19)), 201) / 100.0 - 1.0
	return Vector3(dx * reach, 0.0, dz * reach)


## 墙角补种（伊斯兰平顶港，用户 2026-11-03 选 B，9.25）：树种表写了 corner_max 时，在主角能走、贴着民居外墙的
## 地面格里栽 corner 树种，树干从格心往墙那边挪 CORNER_OFFSET 米（主角沿格心走，不穿树干）；门前不栽，
## 树冠不压进比 corner_eave 米高的户，与已栽的树留冠幅间距；按格散列取，每港至多 corner_max 棵。
func plant_corners(maker: Hd2dCityPropModels, table: Dictionary) -> void:
	var limit: int = int(Hd2dSceneDesc.number(table, "corner_max", 0))
	var species: String = Hd2dSceneDesc.text(table, "corner", "")
	if limit <= 0 or not CROWN.has(species) or geometry.houses == null:
		return
	var tallest: float = Hd2dSceneDesc.number(table, "corner_eave", 4.5)
	var blocked: Dictionary = _door_fronts()
	var found: Array[Array] = []
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var cell: Vector2i = Vector2i(x, y)
			if blocked.has(cell) or geometry.is_solid(cell) or not geometry.stands_on(cell):
				continue
			if geometry.category(cell) not in EXTRA_CATEGORIES:
				continue
			for side: Vector2i in [Vector2i.UP, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN]:
				var eave: float = _house_eave(cell + side)
				if eave > 0.0 and eave <= tallest:
					found.append([Hd2dCityGeometry.cell_hash(cell + Vector2i(7, 1)), cell, side])
					break
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var crown: float = CROWN[species]
	var radius: float = crown * geometry.cell_size
	var count: int = 0
	for entry: Array in found:
		if count >= limit:
			return
		var cell: Vector2i = entry[1]
		var side: Vector2i = entry[2]
		var mix: int = entry[0]
		var at: Vector3 = Hd2dPicker.square_center(cell, geometry.cell_size)
		at += Vector3(side.x, 0.0, side.y) * CORNER_OFFSET * geometry.cell_size
		var flat: Vector2 = Vector2(at.x, at.z)
		if _crowded(flat, radius):
			continue
		var yaw: float = float(posmod(mix, 360)) * PI / 180.0
		var box: AABB = maker.add_tree(species, cell, at, 1.0, yaw)
		planted.append([cell, flat, radius, species, box])
		count += 1


## 格 cell 所在民居的檐口高（米）；不是民居格时为 0。
func _house_eave(cell: Vector2i) -> float:
	if not Rect2i(Vector2i.ZERO, Vector2i(geometry.map.width, geometry.map.height)).has_point(cell):
		return 0.0
	if not geometry.is_solid(cell):
		return 0.0
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * geometry.cell_size
	for house: Hd2dCityHouses.House in geometry.houses.houses:
		if house.kind != &"house":
			continue
		if (
			center.x > house.wx0
			and center.x < house.wx1
			and center.y > house.wz0
			and center.y < house.wz1
		):
			return house.eave
	return 0.0


## 与已栽的树冠幅相交（含空隙）时为真。
func _crowded(flat: Vector2, radius: float) -> bool:
	for tree: Array in planted:
		var other: Vector2 = tree[1]
		var reach: float = tree[2]
		if flat.distance_to(other) < radius + reach + GAP * geometry.cell_size:
			return true
	return false


## 冠幅 crown（米，未缩放）的树在 flat 处最多能放多大（比例）：冠幅的 WALL_CLEAR 以内不能有建筑格。
func _wall_room(flat: Vector2, crown: float) -> float:
	var cell: float = geometry.cell_size
	var reach: int = ceili(crown * WALL_CLEAR) + 1
	var center: Vector2i = Vector2i(floori(flat.x / cell), floori(flat.y / cell))
	var nearest: float = INF
	for dy: int in range(-reach, reach + 1):
		for dx: int in range(-reach, reach + 1):
			var near: Vector2i = center + Vector2i(dx, dy)
			if near.x < 0 or near.y < 0 or near.x >= geometry.map.width:
				continue
			if near.y >= geometry.map.height:
				continue
			if not geometry.is_solid(near) and geometry.height(near) <= 0.5:
				continue
			if geometry.houses.yards.has(near):
				continue
			var box: Rect2 = Rect2(Vector2(near) * cell, Vector2.ONE * cell)
			var closest: Vector2 = flat.clamp(box.position, box.end)
			nearest = minf(nearest, flat.distance_to(closest))
	return 1.0 if is_inf(nearest) else nearest / (crown * WALL_CLEAR * cell)


## 门前的格：每道门面格往南 DOOR_ROWS 行、门两格及左右各一列。
func _door_fronts() -> Dictionary:
	var found: Dictionary = {}
	for raw: Variant in geometry._door_faces:
		var face: Vector2i = raw
		for dy: int in range(1, DOOR_ROWS + 1):
			for dx: int in range(-1, 3):
				found[face + Vector2i(dx, dy)] = true
	_entry_clear(found)
	return found


## trees.entry_clear：列出的地图里，进城处（港务所门，同 CityWalkRules.enter）门格加 rect（[dx, dy, 宽, 高]，格）
## 范围内不栽树，进城第一眼的近景不被树冠挡住（主导 2026-11-19，果阿入口棕榈）。
func _entry_clear(found: Dictionary) -> void:
	var rule: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(geometry.prop_rules, "trees"), "entry_clear"
	)
	var maps: Array = rule.get("maps", [])
	var rect: Array = rule.get("rect", [])
	if not maps.has(str(geometry.map.map_id)) or rect.size() != 4:
		return
	for door: Dictionary in geometry.map.doors:
		if door["building_id"] != 3:
			continue
		var x: int = door["x"]
		var y: int = door["y"]
		var x0: int = roundi(Hd2dCityHouses.real(rect[0]))
		var y0: int = roundi(Hd2dCityHouses.real(rect[1]))
		for dy: int in roundi(Hd2dCityHouses.real(rect[3])):
			for dx: int in roundi(Hd2dCityHouses.real(rect[2])):
				found[Vector2i(x + x0 + dx, y + y0 + dy)] = true
		return


## 拼一棵树的部件（记进 maker 的 _staged）；t 的原点在格心地面。
static func build(maker: Hd2dCityPropModels, species: String, t: Transform3D) -> void:
	match species:
		"olive":
			_olive(maker, t.scaled_local(Vector3.ONE * OLIVE_SCALE))
		"pine":
			_pine(maker, t.scaled_local(Vector3.ONE * PINE_SCALE))
		"oak":
			_oak(maker, t)
		"linden":
			_linden(maker, t)
		"cypress_tall":
			_cypress_tall(maker, t)
		"cypress":
			_cypress(maker, t)
		"date_palm":
			_date_palm(maker, t)
		"baobab":
			_baobab(maker, t)
		"coconut":
			_coconut(maker, t)
		"coconut_tall":
			_coconut_tall(maker, t)
		"shrub":
			_shrub(maker, t)
		"dry_shrub":
			_dry_shrub(maker, t)


## 橄榄（成年）：粗短歪扭的两段树干、两根侧枝，树冠六簇压扁的球，外圈低、偏暗，
## 冠幅约 3.8 米、顶高约 4 米（整体再乘 OLIVE_SCALE）。
static func _olive(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._cyl("bark", t, 0.2, 0.32, 1.3, Vector3(0, 0.65, 0), Basis(Vector3.BACK, 0.16))
	maker._cyl("bark", t, 0.13, 0.2, 1.2, Vector3(0.16, 1.75, 0.02), Basis(Vector3.BACK, -0.32))
	maker._cyl("bark", t, 0.09, 0.14, 1.0, Vector3(-0.3, 1.8, 0.12), Basis(Vector3.BACK, 0.62))
	maker._cyl("bark", t, 0.08, 0.12, 0.9, Vector3(0.1, 1.75, -0.32), Basis(Vector3.RIGHT, -0.55))
	maker._ball("leaf", t, Vector3(1.2, 0.7, 1.1), Vector3(0.05, 3.1, 0))
	for index: int in 5:
		var angle: float = TAU * index / 5.0 + 0.4
		var spot: Vector3 = Vector3(cos(angle) * 1.1, 2.55 + 0.15 * (index % 2), sin(angle) * 1.0)
		var part: String = "leaf_dark" if index % 2 == 0 else "leaf"
		maker._ball(part, t, Vector3(0.78, 0.52, 0.72), spot)


## 伞松（意大利石松）：细高、略歪的光树干，顶上一大片平顶伞形树冠，冠幅约 4.2 米、顶高约 5.6 米（整体再乘 PINE_SCALE）。
static func _pine(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._cyl("bark", t, 0.14, 0.22, 2.4, Vector3(0, 1.2, 0), Basis(Vector3.BACK, 0.08))
	maker._cyl("bark", t, 0.1, 0.14, 1.9, Vector3(0.17, 3.3, 0), Basis(Vector3.BACK, -0.14))
	maker._cyl("bark", t, 0.06, 0.09, 1.2, Vector3(-0.35, 4.0, 0.1), Basis(Vector3.BACK, 0.9))
	maker._ball("leaf_dark", t, Vector3(1.95, 0.42, 1.8), Vector3(0.1, 4.75, 0))
	maker._ball("leaf", t, Vector3(1.5, 0.38, 1.4), Vector3(0.15, 5.1, 0.05))
	for index: int in 3:
		var angle: float = TAU * index / 3.0 + 0.9
		var spot: Vector3 = Vector3(cos(angle) * 1.15, 4.85, sin(angle) * 1.05)
		maker._ball("leaf", t, Vector3(0.8, 0.3, 0.75), spot)


## 橡树（北欧）：粗壮直立的树干分出三根粗枝，树冠是七簇大小不一的圆球，宽而蓬松、底部偏暗，
## 冠幅约 3.6 米、顶高约 5 米。
static func _oak(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._cyl("bark", t, 0.22, 0.34, 1.8, Vector3(0, 0.9, 0))
	maker._cyl("bark", t, 0.1, 0.17, 1.3, Vector3(0.35, 2.2, 0), Basis(Vector3.BACK, -0.6))
	maker._cyl("bark", t, 0.1, 0.17, 1.3, Vector3(-0.3, 2.25, 0.15), Basis(Vector3.BACK, 0.55))
	maker._cyl("bark", t, 0.09, 0.15, 1.2, Vector3(0, 2.3, -0.3), Basis(Vector3.RIGHT, -0.5))
	maker._ball("leaf", t, Vector3(1.15, 0.95, 1.1), Vector3(0, 3.85, 0))
	for index: int in 6:
		var angle: float = TAU * index / 6.0 + 0.3
		var lift: float = 2.95 + 0.35 * (index % 2)
		var spot: Vector3 = Vector3(cos(angle) * 1.15, lift, sin(angle) * 1.05)
		var part: String = "leaf_dark" if index % 2 == 0 else "leaf"
		maker._ball(part, t, Vector3(0.82, 0.68, 0.78), spot)


## 椴树（北欧，路边常栽成排）：笔直的树干，树冠是上尖下圆的卵形，三段叠起，冠幅约 2.6 米、顶高约 5.6 米。
static func _linden(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._cyl("bark", t, 0.14, 0.22, 2.0, Vector3(0, 1.0, 0))
	maker._ball("leaf_dark", t, Vector3(1.25, 0.95, 1.2), Vector3(0, 2.9, 0))
	maker._ball("leaf", t, Vector3(1.05, 0.95, 1.0), Vector3(0.05, 3.85, 0))
	maker._ball("leaf", t, Vector3(0.65, 0.8, 0.62), Vector3(0, 4.8, 0.03))


## 柏树：短树干上三段收窄的柱状树冠，冠幅约 1.2 米、高约 4.6 米。
static func _cypress(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._cyl("bark", t, 0.09, 0.12, 0.6, Vector3(0, 0.3, 0))
	maker._ball("leaf_dark", t, Vector3(0.55, 1.2, 0.55), Vector3(0, 1.5, 0))
	maker._ball("leaf", t, Vector3(0.46, 1.05, 0.46), Vector3(0, 2.75, 0))
	maker._ball("leaf", t, Vector3(0.3, 0.75, 0.3), Vector3(0, 3.8, 0))


## 奥斯曼细高柏树（伊斯坦布尔，主导 2026-10-27：柱形、高宽比 4:1 以上、约为民居檐口的 1.5 倍）：
## 短树干上四段收窄的柱状树冠，冠幅约 1 米、高约 6.8 米；按成年乔木栽，放不下不缩成小树。
static func _cypress_tall(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._cyl("bark", t, 0.08, 0.11, 0.6, Vector3(0, 0.3, 0))
	maker._ball("leaf_dark", t, Vector3(0.5, 1.6, 0.5), Vector3(0, 1.9, 0))
	maker._ball("leaf", t, Vector3(0.42, 1.4, 0.42), Vector3(0, 3.6, 0))
	maker._ball("leaf", t, Vector3(0.3, 1.0, 0.3), Vector3(0, 5.1, 0))
	maker._ball("leaf_dark", t, Vector3(0.16, 0.6, 0.16), Vector3(0, 6.2, 0))


## 椰枣树（伊斯兰平顶港，hd2d-city-islamic-r2.md 第 7 项）：细长微弯的树干分四段（上细下粗、越往上越偏），
## 顶上十片下垂的羽状叶（每片内外两段压扁的长椭球，外段垂得更低），叶下挂三串橙褐果；顶高约 7 米、冠幅约 3 米。
## 朝向与弯向按位置散列，成排栽时不一模一样。
static func _date_palm(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	var turn: float = fposmod(t.origin.x * 1.7 + t.origin.z * 2.3, TAU)
	var spin: Transform3D = t * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
	var top: Vector3 = Vector3.ZERO
	var lean: float = 0.0
	for index: int in 4:
		lean += 0.035 + 0.015 * index
		var tall: float = 1.6
		var radius: float = 0.17 - 0.012 * index
		var tilt: Basis = Basis(Vector3.BACK, -lean)
		var middle: Vector3 = top + tilt * Vector3(0, tall * 0.5, 0)
		maker._cyl("bark", spin, radius - 0.012, radius, tall + 0.04, middle, tilt)
		top += tilt * Vector3(0, tall, 0)
	maker._ball("bark", spin, Vector3(0.2, 0.22, 0.2), top + Vector3(0, 0.05, 0))
	for index: int in 10:
		var yaw: float = TAU * index / 10.0 + 0.3 * (index % 2)
		var base: Transform3D = spin * Transform3D(Basis(Vector3.UP, yaw), top + Vector3(0, 0.1, 0))
		var part: String = "leaf" if index % 3 != 0 else "leaf_dark"
		var inner: Transform3D = (
			base * Transform3D(Basis(Vector3.RIGHT, -0.15 + 0.1 * (index % 2)), Vector3.ZERO)
		)
		maker._ball(part, inner, Vector3(0.2, 0.05, 0.75), Vector3(0, 0, 0.7))
		var outer: Transform3D = (
			inner * Transform3D(Basis(Vector3.RIGHT, 0.75), Vector3(0, 0, 1.35))
		)
		maker._ball(part, outer, Vector3(0.16, 0.04, 0.6), Vector3(0, 0, 0.5))
	for index: int in 3:
		var angle: float = TAU * index / 3.0 + 0.5
		var spot: Vector3 = top + Vector3(cos(angle) * 0.28, -0.3, sin(angle) * 0.28)
		maker._ball("date", spin, Vector3(0.14, 0.2, 0.14), spot)


## 猴面包树（西非，用户 2026-11-07 认可效果图 local/west-africa/compare.png）：瓶状粗树干（下宽上收），
## 顶上六根粗短的枝斜着伸出，枝梢挂小簇叶；顶高约 5.4 米、冠幅约 3.8 米。树皮用 baobab_bark
## （本区 prop_baobab_bark 贴图，美术交付前借木纹压浅）。朝向按位置散列。
static func _baobab(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	var turn: float = fposmod(t.origin.x * 1.3 + t.origin.z * 1.9, TAU)
	var spin: Transform3D = t * Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO)
	maker._ball("baobab_bark", spin, Vector3(0.95, 1.55, 0.95), Vector3(0, 1.45, 0))
	maker._cyl("baobab_bark", spin, 0.42, 0.7, 1.1, Vector3(0, 3.0, 0))
	for index: int in 6:
		var yaw: float = TAU * index / 6.0 + 0.25 * (index % 2)
		var reach: float = 1.35 + 0.25 * (index % 3)
		var base: Transform3D = spin * Transform3D(Basis(Vector3.UP, yaw), Vector3(0, 3.45, 0))
		var tilt: Basis = Basis(Vector3.RIGHT, 0.95 - 0.12 * (index % 2))
		maker._cyl("baobab_bark", base, 0.08, 0.16, reach, tilt * Vector3(0, reach * 0.5, 0), tilt)
		var tip: Vector3 = tilt * Vector3(0, reach, 0)
		var part: String = "leaf" if index % 2 == 0 else "leaf_dark"
		maker._ball(part, base, Vector3(0.45, 0.24, 0.42), tip + Vector3(0, 0.12, 0))
		maker._ball("leaf", base, Vector3(0.28, 0.16, 0.26), tip * 0.7 + Vector3(0.2, 0.25, 0))


## 椰子树（南洋、新大陆，美术 #1128，用户 2026-11-08 定按游戏比例 A 档）：部件尺寸照 Blender 样张
## （art_source/hd2d/city_props3d/palm_preview/render_palm.py 的 coconut）写真实尺寸，整体乘 COCONUT_SCALE，
## 顶高约 5 米、冠幅约 1.2 米。根部略鼓，五段越往上越细、越偏；顶上十四片拱形羽叶（内段略上扬、外段下垂，
## 每三片一片暗叶），冠下挂六个青褐相间的椰子。朝向与弯向按位置散列。
static func _coconut(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	var turn: float = fposmod(t.origin.x * 2.1 + t.origin.z * 1.4, TAU)
	var spin: Transform3D = (
		t
		* Transform3D(Basis(Vector3.UP, turn), Vector3.ZERO).scaled_local(
			Vector3.ONE * COCONUT_SCALE
		)
	)
	maker._ball("palm_bark", spin, Vector3(0.26, 0.35, 0.26), Vector3(0, 0.25, 0))
	var top: Vector3 = Vector3(0, 0.1, 0)
	var lean: float = 0.0
	for index: int in 5:
		lean += 0.05 + 0.02 * index
		var tall: float = 1.55
		var radius: float = 0.19 - 0.015 * index
		var tilt: Basis = Basis(Vector3.BACK, -lean)
		var middle: Vector3 = top + tilt * Vector3(0, tall * 0.5, 0)
		maker._cyl("palm_bark", spin, radius - 0.015, radius, tall + 0.04, middle, tilt)
		top += tilt * Vector3(0, tall, 0)
	maker._ball("palm_bark", spin, Vector3(0.17, 0.2, 0.17), top)
	for index: int in 14:
		var yaw: float = TAU * index / 14.0 + 0.22 * (index % 2)
		var base: Transform3D = (
			spin * Transform3D(Basis(Vector3.UP, yaw), top + Vector3(0, 0.12, 0))
		)
		var part: String = "frond" if index % 3 != 0 else "frond_dark"
		var inner: Transform3D = (
			base * Transform3D(Basis(Vector3.RIGHT, -0.12 + 0.07 * (index % 3)), Vector3.ZERO)
		)
		maker._ball(part, inner, Vector3(0.2, 0.05, 0.75), Vector3(0, 0, 0.7))
		var outer: Transform3D = (
			inner * Transform3D(Basis(Vector3.RIGHT, 0.5 + 0.08 * (index % 2)), Vector3(0, 0, 1.35))
		)
		maker._ball(part, outer, Vector3(0.15, 0.04, 0.9), Vector3(0, 0, 0.75))
	for index: int in 6:
		var angle: float = TAU * index / 6.0 + 0.3
		var spot: Vector3 = top + Vector3(cos(angle) * 0.26, -0.38, sin(angle) * 0.26)
		maker._ball("nut_a" if index % 2 == 1 else "nut_b", spin, Vector3(0.15, 0.17, 0.15), spot)


## 灌木：三簇低矮的球，冠幅 0.9 米以内、高约 0.9 米。
static func _shrub(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._ball("leaf_dark", t, Vector3(0.42, 0.42, 0.4), Vector3(0, 0.4, 0))
	maker._ball("leaf", t, Vector3(0.28, 0.3, 0.26), Vector3(0.14, 0.5, 0.1))
	maker._ball("leaf", t, Vector3(0.26, 0.26, 0.24), Vector3(-0.14, 0.38, -0.08))


## 高椰子树（印度普通港房边，flank_trees）：椰子树整体放大 TALL_COCONUT 倍，绕按位置散列的水平轴倾斜
## 3°～TALL_LEAN_DEGREES，不再根根笔直。
static func _coconut_tall(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	var mix: float = fposmod(t.origin.x * 3.7 + t.origin.z * 2.3, TAU)
	var axis: Vector3 = Vector3(cos(mix), 0.0, sin(mix))
	var lean: float = deg_to_rad(3.0 + (TALL_LEAN_DEGREES - 3.0) * fposmod(mix * 1.7, 1.0))
	var tilted: Transform3D = Transform3D(t.basis * Basis(axis, lean), t.origin)
	_coconut(maker, tilted.scaled_local(Vector3.ONE * TALL_COCONUT))


## 枯色矮灌木（印度普通港，主导 2026-11-14：亮绿圆球太跳）：和枯草同色系的橄榄色，四簇压扁、高低错落，
## 冠幅约 1 米、高约 0.6 米。
static func _dry_shrub(maker: Hd2dCityPropModels, t: Transform3D) -> void:
	maker._ball("leaf_olive_dark", t, Vector3(0.46, 0.24, 0.38), Vector3(0, 0.22, 0))
	maker._ball("leaf_olive", t, Vector3(0.3, 0.2, 0.26), Vector3(0.22, 0.32, 0.08))
	maker._ball("leaf_olive", t, Vector3(0.26, 0.16, 0.3), Vector3(-0.2, 0.26, -0.1))
	maker._ball("leaf_olive_dark", t, Vector3(0.2, 0.14, 0.2), Vector3(0.05, 0.4, -0.18))
