# hd2d-city.md 第 9 节：城市建筑分户（B1 试样 2026-10-25；第二轮按 9.11 节真实房屋构造改，2026-10-26）。
# 选中的建筑簇（city_props.json 的 houses 段：maps 按地图号列出门的建筑号；all 为真时取全部）不再按格立盒体，
# 而是沿正面（门所在的南面）按门切成一户一户。本文件只做规划：选簇、分户、每户的层数、檐口高、屋顶朝向与坡度、
# 挑檐、户色；部件网格见 Hd2dCityHouseMesh。
# B2（2026-10-26）：任意形状的簇先补平（门位凹口、被包住走不进去的空地），再按列切成矩形块（同一段上下沿的相邻列
# 归一块，L 形、拐角、阶梯形都由此拆开），每块按矩形规则分户；拐角处两块各成户，屋顶各按自己的宽窄定走向。
# 块里有放不下的门（门不在南沿一行，也不是南沿凹口）时整块照旧按格立盒体；不足 2×2 格的块也照旧。
# 墙面齐占地边线。可走格与门格上方：门格 2.6 米以上补门楣（Q5），外推窗扇等小部件 2.2 米以上可挑出 0.5 米（Q7），
# 屋檐在 3.5 米以上挑出到街上（Q2）；更低处不放几何。每户参数按（地图号、簇键、户序号）散列，不抽随机：
# 簇键取簇里门的最小建筑号（没有门时取簇左上格），剧情单挑侧视裁出的地图与城市里结果一致。
class_name Hd2dCityHouses
extends RefCounted

## 参与成簇的类别（第 9.3 节 1）。
const CATEGORIES: Array[String] = ["wall", "door", "window", "sign", "arch", "roof"]
## 烟囱离山墙（界墙）的距离（米），见 chimney_spot。
const CHIMNEY_INSET: float = 0.6


## 一户：占地格范围与生成参数。
class House:
	extends RefCounted
	var x0: int
	var x1: int
	var z0: int
	var z1: int
	## 西、东两侧是簇的外沿（否则是与邻户共用的界墙，不出檐）。
	var west_open: bool
	var east_open: bool
	## 北（后檐）、南（街侧）一侧没有贴着别的块，可以挑檐。
	var north_open: bool = true
	var south_open: bool = true
	## 户的种类：house（民居）、church（教堂：山墙朝街加钟楼）、palace（宫殿：长立面）。
	var kind: StringName = &"house"
	## 立面点缀（9.12.2，按户散列）：百叶窗颜色、关着的窗是否用彩色百叶、蓝瓷砖、阳台、底层店面雨棚。
	var shutter_tint: Color = Color.WHITE
	var painted: bool = false
	var azulejo: bool = false
	var balcony: bool = false
	var shop: bool = false
	## 阶梯山墙（Hd2dCityHouseStyle，只做山墙朝街的户）。
	var stepped: bool = false
	## 教堂钟楼的中心（xz，米）；其他户为 NAN。原版簇里有铁十字图块时 cross 为真（正殿山尖也立十字）。
	var tower: Vector2 = Vector2(NAN, NAN)
	var cross: bool = false
	## 层数（1–3）与檐口高（米）。
	var storeys: int = 1
	var eave: float
	## 屋脊沿东西向（檐口朝街）；否则沿南北向（山墙朝街）。hip：四坡顶（奥斯曼样式），四面都是檐口。
	var ridge_x: bool
	var hip: bool = false
	## 坡度的正切。
	var slope: float
	var roof_key: String
	var roof_tint: Color
	var wall_key: String
	var wall_tint: Color
	## 门位凹口的左列、原版画的门（贴在正面墙上）的左列；列 → 门贴花键。凹口深 notch_depth 行（Hd2dCityNotches）。
	var notches: Array[int] = []
	var notch_depth: int = 1
	var drawn: Array[int] = []
	var door_keys: Dictionary = {}
	## 屋顶在西、东、北、南越过占地边线的距离；bites 为屋顶要让出的凹口左列。
	var overhang: Vector4 = Vector4.ZERO
	var bites: Array[int] = []
	## 每户的散列，部件（窗扇开合、铁栅等）按它取。
	var mix: int
	## 墙面（米），齐占地边线。
	var wx0: float
	var wx1: float
	var wz0: float
	var wz1: float
	var ridge: float


## 所属几何。几何把本对象存在 houses 里，这里只存弱引用（同 Hd2dCityTileModels），否则两者互相持有，
## 每建一次城市几何就漏一整套材质与贴图。
## 设施石拱门贴花的实际外框（门格 → Vector2(不透明部分宽, 高)，米），Hd2dCityHouseMesh 搭门时写入；悬停描边
## 按它贴着石框外沿画（主导 2026-11-21 A2 重核：写死 2.7×3.3 米时描边比石框窄、拱形对不上）。
var gate_frames: Dictionary[Vector2i, Vector2] = {}
## 悬停与点击每帧查门，分户完成后按门格记下凹口后壁，避免逐门遍历全城。
var notch_backs: Dictionary[Vector2i, float] = {}
var geometry: Hd2dCityGeometry:
	get:
		var source: Hd2dCityGeometry = _geometry.get_ref()
		return source
var spec: Dictionary
var houses: Array[House] = []
var cell_meters: float
var thick: float
## 门格上方补门楣的最低高度（Q5）。
var lintel_min: float
## 小部件挑到可走格上方的最低高度与最大挑出（Q7）。
var overhang_part_min: float
var overhang_part_max: float
var window_rules: Dictionary
var trim: Color
## 墙脚带高度（米）。
var foot_band: float
## 夜里亮烛光的开窗洞底材质（Hd2dCityHouseMesh 建材质时登记，set_glow 按光照预设开关）。
var glow_materials: Array[ShaderMaterial] = []
## 教堂按清真寺搭（landmarks.church.mosque）：平顶正殿加铅皮圆顶，钟楼换宣礼塔（Hd2dCityHouseMosque）。
var mosque: bool = false
## 减户后改成院子的格（Hd2dCityYards）→ 真；也算已接管。
var yards: Dictionary = {}
## 王宫城堡占的格（Hd2dCityCastle，分户规则 castle 段，RC-457）→ 真；也算已接管，不分户、不立盒体。
var castle: Dictionary = {}
## 王宫护城河的水格（Hd2dCityCastleMoat，RC-457）→ 真；并进港内水面。
var moat: Dictionary = {}
## 压成矮墙墩的独立高柱格（Hd2dCityLeftoverPiers，RC-455 后续）→ 所贴的户；也算已接管，不立盒体。
var piers: Dictionary = {}
## 王宫段 quiet 区里的格（含原版脚下判定站不上的非实心格，如大道两侧草边）→ 真；不散放道具（RC-457）。
var castle_quiet: Dictionary = {}
## 城堡各块的包围（只给遮挡判定用，不搭网格，Hd2dCityCastle.parts）。
var castle_parts: Array[House] = []
## 只铺院子地面、不摆院子装饰与树的格（等比摆放后模型盖不住的占地，主导 2026-11-20 选 B）→ 真。
var bare_yards: Dictionary = {}
## 等比摆放换上同名大门洞变体（_door）的户：户西北角格 → [原件, 变体]（Hd2dCityHouseEven.choose）。
var door_swaps: Dictionary = {}
## 等比摆放门洞不达标或过高、回退按占地贴满的户：户西北角格 → [原件, 试过的件]（列给美术补门洞）。
var door_short: Dictionary = {}
## 本区列了树种时院子林子里栽低模树的格（Hd2dCityYards 记下，Hd2dCityTrees 栽）。
var grove_spots: Array[Vector2i] = []
## 照效果图指定栽在院子里的树：[格, 树种]（模型配置项 yard_tree，Hd2dCityHouseModels）；栽时不按离墙缩小。
var yard_trees: Array = []

var _geometry: WeakRef
## 被接管的格 → 所在的户。
var _covered: Dictionary = {}
var _min_width: int
var _max_width: int
var _door_width: int
var _eave: float
var _steps: Array[float] = []
var _storey_rise: float
var _storey_weights: Array[float] = []
var _street_overhang: float
var _back_overhang: float
var _verge: float
var _hip_roof: bool
var _overhang_min: float
var _pitch_eave: float
var _pitch_gable: float
var _narrow: float
var _gable_every: int
var _door_top: float
var _door_top_tall: float
var _roof_keys: Array[String] = []
var _roof_tints: Array[Color] = []
var _wall_keys: Array[String] = []
var _wall_tints: Array[Color] = []
var _accent_tints: Array[Color] = []
var _accent_every: int
var _max_depth: int
## 门位凹口离块边至少几列（door_safe 的样式为 0：门洞一侧的墙分在邻块里也接管，巴拿马城 31,17）。
var _wall: int = 1
var _shutter_tints: Array[Color] = []
var _ornaments: Dictionary
var _landmark_rules: Dictionary
## 门面 → 公共建筑种类（church、palace），按地图上门的建筑号查设施。
var _landmarks: Dictionary = {}
## 已放过铁十字的教堂（prop_anchor 只给第一个道具格）；整块宫殿的零头格（Hd2dCityPalaceBody.rest）。
var _anchored: Dictionary = {}
var _palace_rest: Dictionary = {}


func _init(source: Hd2dCityGeometry, rules: Dictionary) -> void:
	_geometry = weakref(source)
	spec = rules
	cell_meters = geometry.cell_size
	_min_width = int(Hd2dSceneDesc.number(spec, "min_width", 4))
	_max_width = int(Hd2dSceneDesc.number(spec, "max_width", 8))
	_door_width = int(Hd2dSceneDesc.number(spec, "door_house_width", 6))
	thick = Hd2dSceneDesc.number(spec, "roof_thickness", 0.12)
	_eave = Hd2dSceneDesc.number(spec, "eave", 0.0)
	_steps = _numbers("eave_steps", [0.0, 0.5])
	_storey_rise = Hd2dSceneDesc.number(spec, "storey_rise", 3.0)
	_storey_weights = _numbers("storey_weights", [1.0])
	_street_overhang = Hd2dSceneDesc.number(spec, "street_overhang", 0.5)
	_back_overhang = Hd2dSceneDesc.number(spec, "back_overhang", 0.3)
	_verge = Hd2dSceneDesc.number(spec, "verge", 0.1)
	_hip_roof = Hd2dSceneDesc.flag(spec, "hip_roof", false)
	_overhang_min = Hd2dSceneDesc.number(spec, "street_overhang_min_height", 3.5)
	_pitch_eave = Hd2dSceneDesc.number(spec, "pitch_degrees", 25.0)
	_pitch_gable = Hd2dSceneDesc.number(spec, "gable_pitch_degrees", 32.0)
	_narrow = Hd2dSceneDesc.number(spec, "gable_max_width", 5.0)
	_gable_every = maxi(1, int(Hd2dSceneDesc.number(spec, "gable_every", 3)))
	_door_top = Hd2dSceneDesc.number(spec, "door_top", 2.3)
	_door_top_tall = Hd2dSceneDesc.number(spec, "door_top_tall", 2.6)
	lintel_min = Hd2dSceneDesc.number(spec, "lintel_min_height", 2.6)
	overhang_part_min = Hd2dSceneDesc.number(spec, "part_overhang_min_height", 2.2)
	overhang_part_max = Hd2dSceneDesc.number(spec, "part_overhang_max", 0.5)
	foot_band = Hd2dSceneDesc.number(spec, "foot_band", 0.6)
	window_rules = Hd2dSceneDesc.section(spec, "window")
	trim = Hd2dSceneDesc.color(spec, "trim_color", Color("ece4d6"))
	_roof_tints = _colors("roof_tints")
	_wall_tints = _colors("wall_tints")
	_accent_tints = _colors("accent_tints")
	_accent_every = maxi(1, int(Hd2dSceneDesc.number(spec, "accent_every", 4)))
	_max_depth = maxi(2, int(Hd2dSceneDesc.number(spec, "max_depth", 10)))
	_wall = 0 if Hd2dSceneDesc.flag(spec, "door_safe", false) else 1
	_shutter_tints = _colors("shutter_tints")
	_ornaments = Hd2dSceneDesc.section(spec, "ornaments")
	_landmark_rules = Hd2dSceneDesc.section(spec, "landmarks")
	mosque = Hd2dSceneDesc.flag(Hd2dSceneDesc.section(_landmark_rules, "church"), "mosque", false)


func _colors(field: String) -> Array[Color]:
	var found: Array[Color] = []
	var raw: Variant = spec.get(field, [])
	if raw is Array:
		var list: Array = raw
		for item: Variant in list:
			found.append(Color.from_string(str(item), Color.WHITE))
	if found.is_empty():
		found.append(Color.WHITE)
	return found


func _numbers(field: String, fallback: Array[float]) -> Array[float]:
	var found: Array[float] = []
	var raw: Variant = spec.get(field, [])
	if raw is Array:
		var list: Array = raw
		for item: Variant in list:
			found.append(real(item))
	return found if not found.is_empty() else fallback


## 判遮挡用的户：民居、教堂、宫殿，加城堡各块（挡住主角时整块半透明，同民居）。
func occluder_houses() -> Array[House]:
	var found: Array[House] = houses.duplicate()
	found.append_array(castle_parts)
	return found


## 该格的立体盒体由本模块接管（几何不再立盒体、贴立面贴花与门贴花）。
func covers(cell: Vector2i) -> bool:
	return _covered.has(cell) or yards.has(cell) or castle.has(cell) or piers.has(cell)


## 立面贴花能不能贴：格本身已接管，或这一列的立面底行（face）是矮墙墩格时不贴——原版画在高柱正面的
## 门窗贴花随柱一起去掉，不悬在矮墩上方（RC-455 后续，主导 12-07）。
func covers_face(cell: Vector2i, face: int) -> bool:
	return covers(cell) or piers.has(Vector2i(cell.x, face))


## 挂牌所在墙面相对格南沿退进的距离；墙面齐占地边线，恒为 0（保留给挂牌的接口）。
func front_recess(_cell: Vector2i) -> float:
	return 0.0


## 该格归教堂、宫殿（不放烟囱）。
func landmark(cell: Vector2i) -> bool:
	var house: House = _covered.get(cell)
	return house != null and house.kind != &"house"


## 归户的图块道具（钟楼铁十字）的新位置：教堂的第一个道具格移到钟楼尖顶，其余为 NAN（不立）。
func prop_anchor(cell: Vector2i) -> Vector3:
	var house: House = _covered.get(cell)
	if house == null or house.kind != &"church" or is_nan(house.tower.x) or _anchored.has(house):
		return Vector3(NAN, NAN, NAN)
	_anchored[house] = true
	return Vector3(house.tower.x, tower_top(house) + tower_spire(house), house.tower.y)


## 钟楼墙顶高（米）与尖顶高。
func tower_top(house: House) -> float:
	var rule: Dictionary = Hd2dSceneDesc.section(_landmark_rules, "church")
	return maxf(house.eave + 4.0, Hd2dSceneDesc.number(rule, "tower_height", 12.0))


func tower_size() -> float:
	return Hd2dSceneDesc.number(Hd2dSceneDesc.section(_landmark_rules, "church"), "tower_size", 3.0)


func tower_spire(_house: House) -> float:
	return tower_size() * (Hd2dCityHouseMosque.CAP if mosque else 0.6)


## 该格中心的屋面高度（米，烟囱立在这里）；未接管的格为 NAN。
func roof_top(cell: Vector2i) -> float:
	if not _covered.has(cell):
		return NAN
	var house: House = _covered[cell]
	var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * cell_meters
	return under(house, center) + thick


## 夜景窗光（9.13.7）：开着的窗按户散列与窗位取 1/every 扇，洞底换成会发光的 glow 材质。
func lit(house: House, hole: Rect2) -> bool:
	var rules: Dictionary = Hd2dSceneDesc.section(spec, "night_windows")
	var every: int = int(Hd2dSceneDesc.number(rules, "every", 0))
	if every <= 0:
		return false
	var mix: int = Hd2dCityGeometry.cell_hash(
		Vector2i(house.mix, roundi(hole.position.x * 10.0) * 31 + roundi(hole.position.y * 10.0))
	)
	return posmod(mix, every) == 0


## 按光照预设（night、evening 等）点亮或熄灭窗里的烛光：亮度取 night_windows.energy 里该预设的值，没有时熄灭。
func set_glow(preset_key: StringName) -> void:
	var rules: Dictionary = Hd2dSceneDesc.section(spec, "night_windows")
	var color: Color = Color(Hd2dSceneDesc.text(rules, "color", "#ffb466"))
	var energy: float = Hd2dSceneDesc.number(
		Hd2dSceneDesc.section(rules, "energy"), String(preset_key), 0.0
	)
	var glow: Color = color * energy
	glow.a = 1.0
	# 着色器里是带 source_color 的 vec3，要传 Color；传 Vector3 渲染端不认，按缺省 0 处理。
	for material: ShaderMaterial in glow_materials:
		material.set_shader_parameter(&"emission_color", glow)


## 分户接管后剩下的屋面类高盒体（连同贴着它们的拱类格）（9.13.5：水池平台的围框、穹顶轮廓等原版画成“屋顶”的图块）
## 压成 leftover_height 米的矮台沿，不再立成整片平顶高板。几何在 plan 之后、盒体分组之前调用，
## 写进 build 期间的逐格缓存（盒体、烟囱、道具都读到压低后的高度）。没有户时不动。
func lower_leftovers(memo: Hd2dCityCellMemo) -> void:
	if houses.is_empty():
		return
	var low: float = Hd2dSceneDesc.number(spec, "leftover_height", 0.6)
	var map: CityMapDef = geometry.map
	var lowered: Array[Vector2i] = []
	var arches: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if covers(cell) or not geometry.is_solid(cell) or geometry.height(cell) <= low:
				continue
			match geometry.category(cell):
				"roof":
					lowered.append(cell)
				"arch":
					arches.append(cell)
	# 拱类只在贴着压低的屋面格时一起压（穹顶基座）；宫殿门洞的拱不动。
	for cell: Vector2i in arches:
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if lowered.has(cell + step):
				memo.remember_height(cell, low)
				break
	for cell: Vector2i in lowered:
		memo.remember_height(cell, low)
	Hd2dCityPalaceBody.lower(geometry, memo, _palace_rest)
	# 独立高柱压矮墩（RC-455 后续）：在压低之后、留存盒并进户遮挡框之前定格，与换材质普查看到的高度一致。
	piers = Hd2dCityLeftoverPiers.cells(geometry)


## 烟囱位置（9.13.4）：该格所在户的屋脊上、贴近较近的一端山墙或界墙（往里 CHIMNEY_INSET 米），
## 底面中心为那里的屋面高；格不归户时为 NAN。烟囱不再立在两户之间的墙头或檐口边上。
func chimney_spot(cell: Vector2i) -> Vector3:
	if not _covered.has(cell):
		return Vector3(NAN, NAN, NAN)
	var house: House = _covered[cell]
	var at: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * cell_meters
	var spot: Vector2
	if house.ridge_x:
		var west: bool = at.x - house.wx0 < house.wx1 - at.x
		spot = Vector2(
			house.wx0 + CHIMNEY_INSET if west else house.wx1 - CHIMNEY_INSET,
			(house.wz0 + house.wz1) * 0.5
		)
	else:
		var north: bool = at.y - house.wz0 < house.wz1 - at.y
		spot = Vector2(
			(house.wx0 + house.wx1) * 0.5,
			house.wz0 + CHIMNEY_INSET if north else house.wz1 - CHIMNEY_INSET
		)
	return Vector3(spot.x, under(house, spot) + thick, spot.y)


## 选簇、分户、定每户参数。几何的 build 开头调用（盒体分组之前）。王宫段 end_piers（矮墙墩，RC-455）的格在分户之后
## 才并进 castle：分户与每户的样式种子（mix 按簇与户序号取）不受影响，改墩不牵动邻近各户（主导 12-07 验收口径）。
func plan() -> void:
	_plan()
	notch_backs.clear()
	for house: House in houses:
		for column: int in house.notches:
			var door: Vector2i = Vector2i(column, house.z1 - 2)
			notch_backs[door] = (house.z1 - house.notch_depth) * cell_meters
	castle.merge(Hd2dCityCastleExtras.pier_cells(geometry, spec))


func _plan() -> void:
	houses.clear()
	_covered.clear()
	yards.clear()
	_anchored.clear()
	_palace_rest.clear()
	piers.clear()
	castle = Hd2dCityCastle.claim(geometry, spec)
	moat = Hd2dCityCastleMoat.cells(geometry, spec)
	castle_quiet = Hd2dCityPalaceParts.quiet(geometry, spec)
	castle_parts = Hd2dCityCastle.parts(geometry, spec)
	var map: CityMapDef = geometry.map
	var all: bool = Hd2dSceneDesc.flag(spec, "all", false)
	var wanted: Array = []
	var buildings: Variant = Hd2dSceneDesc.section(spec, "maps").get(str(map.map_id), [])
	if buildings is Array:
		wanted = buildings
	elif str(buildings) == "all":
		all = true
	if not all and wanted.is_empty():
		return
	# 材质只在有户可搭时解析（严格模式下没登记的键会记入缺失清单）。
	_roof_keys = _resolved("roof_materials", ["roof_a", "roof_b"])
	_wall_keys = _resolved("wall_materials", ["wall_a"])
	var faces: Dictionary = geometry._door_face_map()
	_landmarks.clear()
	for door: Dictionary in map.doors:
		var cell: Vector2i = _door_cell(door)
		var building: int = door["building_id"]
		if cell.x < 0 or building < 0 or building >= FacilityMenuFlow.BUILDINGS.size():
			continue
		var facility: StringName = FacilityMenuFlow.BUILDINGS[building]
		if _landmark_rules.has(String(facility)):
			_landmarks[geometry.door_face(cell)] = facility
	var seen: Dictionary = {}
	var seeds: Array[Vector2i] = []
	if all:
		for y: int in map.height:
			for x: int in map.width:
				seeds.append(Vector2i(x, y))
	else:
		for door: Dictionary in map.doors:
			var building: int = door["building_id"]
			var cell: Vector2i = _door_cell(door)
			if cell.x >= 0 and (wanted.has(building) or wanted.has(float(building))):
				seeds.append(geometry.door_face(cell))
	for seed: Vector2i in seeds:
		if seed.y < 0 or seen.has(seed) or not _member(seed):
			continue
		_plan_cluster(_flood(seed, seen), faces)
	Hd2dCityYards.thin(self)


## 材质键列表里能解析到贴图的键（保持顺序）；都解析不到时改用 <field>_fallback 的列表（B2 专用贴图未到时
## 用旧贴图），仍解析不到时为 [""]（用类别占位色）。
func _resolved(field: String, fallback: Array[String]) -> Array[String]:
	var found: Array[String] = []
	for name: String in [field, field + "_fallback"]:
		var raw: Variant = spec.get(name, fallback if name == field else [])
		if raw is Array:
			var list: Array = raw
			for key: Variant in list:
				if geometry.art_texture("mat", str(key)) != null:
					found.append(str(key))
		if not found.is_empty():
			return found
	found.append("")
	return found


func _member(cell: Vector2i) -> bool:
	var map: CityMapDef = geometry.map
	if cell.x < 0 or cell.y < 0 or cell.x >= map.width or cell.y >= map.height:
		return false
	return (
		geometry.is_solid(cell)
		and not castle.has(cell)
		and CATEGORIES.has(geometry.category(cell))
		and geometry.tile_prop(cell).is_empty()
		and not geometry.is_flora(cell)
	)


func _flood(seed: Vector2i, seen: Dictionary) -> Array[Vector2i]:
	var found: Array[Vector2i] = []
	var queue: Array[Vector2i] = [seed]
	seen[seed] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		found.append(cell)
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if not seen.has(next) and _member(next):
				seen[next] = true
				queue.append(next)
	return found


## 一簇：先补平走不进去的空地，再补平南沿门位凹口（Hd2dCityNotches，凹口格记下，不归户），按南沿对齐切成矩形块，每块分户。
func _plan_cluster(cells: Array[Vector2i], faces: Dictionary) -> void:
	var inside: Dictionary = {}
	for cell: Vector2i in cells:
		inside[cell] = true
	var filled: Dictionary = inside.duplicate()
	for cell: Vector2i in _enclosed(filled):
		filled[cell] = true
	var notched: Dictionary = Hd2dCityNotches.fill(inside, filled, faces)
	var kind: StringName = &"house"
	var gate: Vector2i = Vector2i(-1, -1)
	for face: Vector2i in _landmarks:
		if inside.has(face):
			kind = _landmarks[face]
			gate = face
	var before: int = houses.size()
	var rest: Dictionary = filled
	var rule: Dictionary = Hd2dSceneDesc.section(_landmark_rules, String(kind))
	if kind == &"palace" and Hd2dSceneDesc.flag(rule, "whole", false):
		var whole: Dictionary = Hd2dCityPalaceBody.absorb(geometry, filled)
		var body: Rect2i = Hd2dCityPalaceBody.rect(whole, gate)
		if body.size.x >= 2 and body.size.y >= 2:
			_plan_block(body, inside, whole, notched, faces, kind)
			_palace_rest.merge(Hd2dCityPalaceBody.rest(inside, body, rule))
			rest = {}
	for rect: Rect2i in Hd2dCityBlocks.cut(rest, Hd2dSceneDesc.flag(spec, "merge_blocks", false)):
		if rect.size.x < 2 or rect.size.y < 2:
			continue
		# 不切开门前几行只在开了 door_safe 的样式里做（新大陆），其他区的分户不变。
		var guard: Dictionary = faces if Hd2dSceneDesc.flag(spec, "door_safe", false) else {}
		for part: Rect2i in Hd2dCityHouseDepth.door_safe(
			geometry, rect, kind, inside, _max_depth, guard
		):
			_plan_block(part, inside, filled, notched, faces, kind)
	if kind == &"church":
		_church(cells, filled, notched, before)
	# 整簇同一种墙面、屋面（mix_per_cluster；分块时已按块挑过，这里按簇的第一户再挑一次）。
	Hd2dCityHouseStyle.dress(houses.slice(before), spec, geometry)


## 教堂（9.12.1）：门所在的块是正殿（山墙朝街、高檐口、陡坡，一整户），簇里其余的格（原版画的钟楼
## 阶梯山墙、钟楼顶的铁十字图块）都归正殿，不再立盒体；钟楼立在正殿后部正中，北邻有归簇的格时
## 骑在正殿北墙上。正殿以外的块已按民居分户的，改归正殿（拆掉）。
func _church(cells: Array[Vector2i], filled: Dictionary, notched: Dictionary, before: int) -> void:
	var nave: House = null
	for index: int in range(before, houses.size()):
		if houses[index].kind == &"church":
			nave = houses[index]
	if nave == null:
		return
	var kept: Array[House] = []
	for index: int in range(before, houses.size()):
		if houses[index] == nave:
			kept.append(nave)
	houses.resize(before)
	houses.append_array(kept)
	var low: Vector2i = cells[0]
	var high: Vector2i = cells[0]
	for cell: Vector2i in filled:
		low = low.min(cell)
		high = high.max(cell)
	# 簇外包框外扩一格：原版钟楼顶的铁十字图块不算簇的成员，常在簇北沿外一格。
	for y: int in range(low.y - 1, high.y + 2):
		for x: int in range(low.x - 1, high.x + 2):
			var cell: Vector2i = Vector2i(x, y)
			if notched.has(cell):
				continue
			var prop: String = geometry.tile_prop(cell)
			var inner: bool = x >= low.x and x <= high.x and y >= low.y and y <= high.y
			if (
				filled.has(cell)
				or (geometry.is_solid(cell) and not prop.is_empty() and (inner or prop == "cross"))
			):
				_covered[cell] = nave
				nave.cross = nave.cross or prop == "cross"
	var north: bool = _covered.get(Vector2i((nave.x0 + nave.x1) / 2, nave.z0 - 1)) == nave
	var tower: float = tower_size()
	nave.tower = Vector2(
		(nave.wx0 + nave.wx1) * 0.5, nave.wz0 + (0.0 if north else tower * 0.5 + 0.5)
	)


## 簇外包框里四周全被本簇的格围住的可站格（原版的屋顶天台等；被围住的水面不算）。能经由不属于本簇的格
## 连到框外的不算；被围住、但区域里挨着道具（船台等）的也不算，那是院子：用户 2026-10-26 指出 B2 在里斯本
## 造船厂院子上搭了一排长条房子，像多了一道围墙。
func _enclosed(filled: Dictionary) -> Array[Vector2i]:
	var keys: Array = filled.keys()
	var low: Vector2i = keys[0]
	var high: Vector2i = keys[0]
	for cell: Vector2i in keys:
		low = low.min(cell)
		high = high.max(cell)
	low -= Vector2i.ONE
	high += Vector2i.ONE
	var reached: Dictionary = {}
	var queue: Array[Vector2i] = []
	for y: int in range(low.y, high.y + 1):
		for x: int in range(low.x, high.x + 1):
			if x == low.x or x == high.x or y == low.y or y == high.y:
				reached[Vector2i(x, y)] = true
				queue.append(Vector2i(x, y))
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if (
				next.x <= low.x
				or next.y <= low.y
				or next.x >= high.x
				or next.y >= high.y
				or reached.has(next)
				or filled.has(next)
			):
				continue
			reached[next] = true
			queue.append(next)
	var holes: Dictionary = {}
	for y: int in range(low.y + 1, high.y):
		for x: int in range(low.x + 1, high.x):
			var cell: Vector2i = Vector2i(x, y)
			if not filled.has(cell) and not reached.has(cell) and geometry.stands_on(cell):
				holes[cell] = true
	# 按连通区域取舍：区域里任何一格挨着不属于本簇的实心格（船台等道具）就整块不补，那是院子不是天台。
	var found: Array[Vector2i] = []
	var seen: Dictionary = {}
	for start: Vector2i in holes:
		if seen.has(start):
			continue
		var region: Array[Vector2i] = [start]
		var yard: bool = false
		seen[start] = true
		var index: int = 0
		while index < region.size():
			var cell: Vector2i = region[index]
			index += 1
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var next: Vector2i = cell + step
				if holes.has(next):
					if not seen.has(next):
						seen[next] = true
						region.append(next)
				elif not filled.has(next) and geometry.is_solid(next):
					yard = true
		if not yard:
			found.append_array(region)
	return found


## 先按南沿对齐切块：每轮对剩下的格取每列最下面一段，南沿同一行的相邻列并成一组，组的北沿取各列段北沿里
## 最靠南的一行（矩形整块都在簇里）；只有一列宽的组并进左右两边北沿、南沿都被它包住的组（多出的格留到下一轮）。
## 不足 2×2 的组这一轮的格丢掉（照旧立盒体）。切下的块从剩下的格里去掉，反复到剩下的格切不出块为止。
## 一块：门面都在南沿一行（原版画的门）或其北、与南沿之间都是门位凹口，才接管；否则照旧按格立盒体。
func _plan_block(
	rect: Rect2i,
	inside: Dictionary,
	filled: Dictionary,
	notched: Dictionary,
	faces: Dictionary,
	kind: StringName = &"house"
) -> void:
	var front: int = rect.end.y - 1
	var house_doors: Dictionary = {}
	var notches: Array[int] = []
	var depths: Dictionary = {}
	var drawn: Array[int] = []
	for face: Vector2i in faces:
		var left: bool = rect.has_point(face)
		var right: bool = rect.has_point(face + Vector2i.RIGHT)
		if not left and not right:
			continue
		var real: bool = faces[face] != Hd2dCityGeometry.DRAWN_DOOR_DECAL
		if left != right:
			if real:
				return
			continue
		var deep: int = Hd2dCityNotches.depth(face, front, inside, notched)
		if face.y == front:
			drawn.append(face.x)
		elif deep > 0 and face.x >= rect.position.x + _wall and face.x + 2 <= rect.end.x - _wall:
			notches.append(face.x)
			depths[face.x] = deep
		elif real:
			return
		else:
			# 原版画在立面中间的装饰门（不是地图上的门）：放不下就不画，块照样接管。
			continue
		house_doors[face.x] = faces[face]
	for y: int in range(rect.position.y, rect.end.y):
		for x: int in range(rect.position.x, rect.end.x):
			var cell: Vector2i = Vector2i(x, y)
			if inside.has(cell) or (filled.has(cell) and not notched.has(cell)):
				continue
			if not notched.has(cell) or not (notches.has(x) or notches.has(x - 1)):
				return
	var columns: Array[int] = notches + drawn
	columns.sort()
	# 教堂只在门所在的块成正殿；宫殿每块一户（长立面不切）。
	var landmark: StringName = &"house"
	if kind == &"palace":
		landmark = kind
	elif kind == &"church":
		for face: Vector2i in _landmarks:
			if _landmarks[face] == kind and rect.has_point(face):
				landmark = kind
	var spans: Array[Vector2i] = (
		[Vector2i(rect.position.x, rect.end.x)] as Array[Vector2i]
		if landmark != &"house" or Hd2dSceneDesc.flag(spec, "whole_plot", false)
		else _split(rect.position.x, rect.end.x, columns)
	)
	if landmark == &"house" and Hd2dSceneDesc.flag(spec, "street_split", false):
		spans = Hd2dCityFrontage.divide(spans, columns)
	var cluster_key: int = _cluster_key(rect)
	var wall_height: float = 0.0
	for x: int in range(rect.position.x, rect.end.x):
		var cell: Vector2i = Vector2i(x, front)
		if inside.has(cell) and geometry.category(cell) != "roof":
			wall_height = maxf(wall_height, geometry.height(cell))
	var open: Vector4i = _open_sides(rect, filled)
	if wall_height <= 0.0:
		# 南沿一行全是屋面类图块（原版的水池围栏、屋顶轮廓）：不是房子。

		return
	var base: float = _eave if _eave > 0.0 else wall_height
	var created: Array[House] = []
	var previous: Vector4i = Vector4i(-1, -1, -1, -1)
	for index: int in spans.size():
		var span: Vector2i = spans[index]
		var house: House = House.new()
		house.mix = Hd2dCityGeometry.cell_hash(
			Vector2i(geometry.map.map_id * 7919 + cluster_key, index * 104729 + 13)
		)
		house.x0 = span.x
		house.x1 = span.y
		house.z0 = rect.position.y
		house.z1 = rect.end.y
		house.west_open = span.x == rect.position.x and open.x == 1
		house.east_open = span.y == rect.end.x and open.y == 1
		house.north_open = open.z == 1
		house.south_open = open.w == 1
		house.storeys = _storeys(house.mix, previous.w)
		var level: int = _pick(house.mix, _steps.size(), previous.x)
		var roof: int = _pick(house.mix >> 4, _roof_keys.size() * _roof_tints.size(), previous.y)
		var tint: int = _pick(house.mix >> 9, _wall_tints.size(), previous.z)
		previous = Vector4i(level, roof, tint, house.storeys)
		house.eave = base + _steps[level] + (house.storeys - 1) * _storey_rise
		house.roof_key = _roof_keys[roof % _roof_keys.size()]
		house.roof_tint = _roof_tints[roof / _roof_keys.size()]
		house.wall_key = _wall_keys[0]
		house.wall_tint = _wall_tints[tint]
		# 每 accent_every 户约一户刷赭红或土黄（第二种墙材质，没有时只换色）。
		if posmod(house.mix >> 13, _accent_every) == 0:
			house.wall_tint = _accent_tints[posmod(house.mix >> 17, _accent_tints.size())]
			house.wall_key = _wall_keys[_wall_keys.size() - 1]
		_decorate(house, landmark, base)
		for column: int in columns:
			if column >= span.x and column < span.y:
				if notches.has(column):
					house.notches.append(column)
					house.notch_depth = depths[column]
				else:
					house.drawn.append(column)
				house.door_keys[column] = house_doors[column]
		created.append(house)
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(span.x, span.y):
				if not notched.has(Vector2i(x, y)):
					_covered[Vector2i(x, y)] = house
	_orient(created)
	Hd2dCityHouseStyle.dress(created, spec, geometry)
	var sight: Dictionary = Hd2dSceneDesc.section(spec, "door_sight")
	Hd2dCityDoorSight.clear(created, faces, cell_meters, _storey_rise, sight)
	for house: House in created:
		_shape(house)
		houses.append(house)


## 户的种类与立面点缀（9.12.1–9.12.2）。教堂、宫殿按 landmarks 段定檐口、层数、墙色；民居按散列
## 取百叶窗颜色，约 1/painted_every 户关着的窗用彩色百叶，约 1/azulejo_every 户贴蓝瓷砖，
## 约 1/balcony_every 户在楼上一扇窗下挑阳台，约 1/shop_every 户底层开店面挂雨棚。
func _decorate(house: House, landmark: StringName, base: float) -> void:
	house.kind = landmark
	house.shutter_tint = _shutter_tints[posmod(_salted(house, 1), _shutter_tints.size())]
	if landmark != &"house":
		var rule: Dictionary = Hd2dSceneDesc.section(_landmark_rules, String(landmark))
		house.storeys = maxi(1, int(Hd2dSceneDesc.number(rule, "storeys", 1)))
		house.eave = maxf(
			base + (house.storeys - 1) * _storey_rise, Hd2dSceneDesc.number(rule, "eave", 0.0)
		)
		house.wall_tint = Hd2dSceneDesc.color(rule, "wall_tint", house.wall_tint)
		house.wall_key = _wall_keys[0]
		house.roof_key = Hd2dSceneDesc.text(rule, "roof_key", _roof_keys[0])
		house.roof_tint = _roof_tints[0]
		house.painted = Hd2dSceneDesc.flag(rule, "painted", true)
		return
	house.painted = _every(house, 2, "painted_every", 2)
	house.azulejo = _every(house, 3, "azulejo_every", 3)
	house.balcony = _every(house, 4, "balcony_every", 3)
	house.shop = _every(house, 5, "shop_every", 4)


func _every(house: House, salt: int, field: String, fallback: int) -> bool:
	var every: int = int(Hd2dSceneDesc.number(_ornaments, field, fallback))  # 0 为不放
	return every > 0 and posmod(_salted(house, salt), every) == 0


static func _salted(house: House, salt: int) -> int:
	return Hd2dCityGeometry.cell_hash(Vector2i(house.mix, salt * 7349))


## 块的西、东、北、南四边是否整边没有贴着簇里别的格（1 为空，可以挑檐）。
static func _open_sides(rect: Rect2i, filled: Dictionary) -> Vector4i:
	var sides: Vector4i = Vector4i.ONE
	for y: int in range(rect.position.y, rect.end.y):
		if filled.has(Vector2i(rect.position.x - 1, y)):
			sides.x = 0
		if filled.has(Vector2i(rect.end.x, y)):
			sides.y = 0
	for x: int in range(rect.position.x, rect.end.x):
		if filled.has(Vector2i(x, rect.position.y - 1)):
			sides.z = 0
		if filled.has(Vector2i(x, rect.end.y)):
			sides.w = 0
	return sides


## 层数：按 storey_weights 散列取，同簇相邻户最多差一层。
func _storeys(mix: int, previous: int) -> int:
	var total: float = 0.0
	for weight: float in _storey_weights:
		total += weight
	var pick: float = posmod(mix >> 21, 1000) / 1000.0 * total
	var storeys: int = _storey_weights.size()
	for index: int in _storey_weights.size():
		pick -= _storey_weights[index]
		if pick < 0.0:
			storeys = index + 1
			break
	if previous > 0:
		storeys = clampi(storeys, previous - 1, previous + 1)
	return storeys


## 屋顶朝向（9.11.4）：户宽大于 gable_max_width 的檐口朝街；不大于它的窄户约 1/gable_every 山墙朝街，
## 一簇里有两户以上窄户却一户都没选中时，取第一户窄户。坡度：檐口朝街 pitch_degrees，山墙朝街 gable_pitch_degrees。
func _orient(created: Array[House]) -> void:
	var narrow: Array[House] = []
	var chosen: bool = false
	for house: House in created:
		house.ridge_x = house.kind != &"church"
		if house.kind != &"house":
			continue
		if (house.x1 - house.x0) * cell_meters <= _narrow + 0.001:
			narrow.append(house)
			if posmod(house.mix >> 25, _gable_every) == 0:
				house.ridge_x = false
				chosen = true
	if not chosen and narrow.size() >= 2:
		narrow[0].ridge_x = false
	for house: House in created:
		house.slope = tan(deg_to_rad(_pitch_eave if house.ridge_x else _pitch_gable))
		if house.kind == &"church":
			var rule: Dictionary = Hd2dSceneDesc.section(_landmark_rules, "church")
			house.slope = tan(deg_to_rad(Hd2dSceneDesc.number(rule, "pitch_degrees", 35.0)))


## JSON 数值（整数或浮点）转浮点；不是数值时为 0。
static func real(value: Variant) -> float:
	return Hd2dSceneDesc.number({"value": value}, "value", 0.0)


## 门位的格；落在地图外（无效门，如 255,255）时为 (-1, -1)。
func _door_cell(door: Dictionary) -> Vector2i:
	var x: int = door["x"]
	var y: int = door["y"]
	if x < 0 or y < 0 or x + 1 >= geometry.map.width or y >= geometry.map.height:
		return Vector2i(-1, -1)
	return Vector2i(x, y)


## 散列取 0..count-1，与上一户相同时顺延一位（相邻户不重复）。
static func _pick(mix: int, count: int, previous: int) -> int:
	var value: int = posmod(mix, maxi(1, count))
	if value == previous and count > 1:
		value = (value + 1) % count
	return value


## 簇键：簇里门的最小建筑号（裁出的侧视地图与城市一致）；没有门时取簇左上格的散列。
func _cluster_key(rect: Rect2i) -> int:
	var key: int = -1
	for door: Dictionary in geometry.map.doors:
		var cell: Vector2i = _door_cell(door)
		if cell.x < 0:
			continue
		var face: Vector2i = geometry.door_face(cell)
		if rect.has_point(face):
			var building: int = door["building_id"]
			key = building if key < 0 else mini(key, building)
	return key if key >= 0 else 1000 + Hd2dCityGeometry.cell_hash(rect.position) % 100000


## 沿正面分户：相邻两门之间居中切开；超过 max_width 的段把门所在的一户取 door_house_width 宽，
## 其余无门段等分；不足 min_width 的并入前一户（第一户并入后一户）。
func _split(start: int, end: int, doors: Array[int]) -> Array[Vector2i]:
	var cuts: Array[int] = [start]
	for index: int in range(1, doors.size()):
		cuts.append(floori((doors[index - 1] + doors[index] + 2) / 2.0))
	cuts.append(end)
	var spans: Array[Vector2i] = []
	for index: int in cuts.size() - 1:
		var low: int = cuts[index]
		var high: int = cuts[index + 1]
		if doors.is_empty():
			spans.append_array(_even(low, high))
		elif high - low <= _max_width:
			spans.append(Vector2i(low, high))
		else:
			var left: int = clampi(
				doors[index] + 1 - floori(_door_width / 2.0), low, high - _door_width
			)
			spans.append_array(_even(low, left))
			spans.append(Vector2i(left, left + _door_width))
			spans.append_array(_even(left + _door_width, high))
	var merged: Array[Vector2i] = []
	for span: Vector2i in spans:
		var narrow: bool = span.y - span.x < _min_width
		var previous: Vector2i = (
			merged[merged.size() - 1] if not merged.is_empty() else Vector2i.ZERO
		)
		if not merged.is_empty() and (narrow or previous.y - previous.x < _min_width):
			var last: Vector2i = merged.pop_back()
			merged.append(Vector2i(last.x, span.y))
		else:
			merged.append(span)
	return merged


func _even(low: int, high: int) -> Array[Vector2i]:
	var parts: Array[Vector2i] = []
	if high <= low:
		return parts
	var count: int = ceili(float(high - low) / _max_width)
	for index: int in count:
		parts.append(
			Vector2i(
				low + floori((high - low) * index / float(count)),
				low + floori((high - low) * (index + 1) / float(count))
			)
		)
	return parts


## 墙面（齐占地边线）、屋脊与挑檐。檐口一侧：南（街）挑 street_overhang、北挑 back_overhang；
## 山墙一侧收瓦边挑 verge；界墙不挑。挑到街上的部分不低于 street_overhang_min_height，不够时少挑。
func _shape(house: House) -> void:
	house.wx0 = house.x0 * cell_meters
	house.wx1 = house.x1 * cell_meters
	house.wz0 = house.z0 * cell_meters
	house.wz1 = house.z1 * cell_meters
	house.ridge = (house.wz0 + house.wz1) * 0.5 if house.ridge_x else (house.wx0 + house.wx1) * 0.5
	var street: float = clampf((house.eave - _overhang_min) / house.slope, 0.0, _street_overhang)
	var back: float = clampf((house.eave - _overhang_min) / house.slope, 0.0, _back_overhang)
	house.hip = _hip_roof and (house.kind == &"house" or (mosque and house.kind == &"church"))
	if house.hip:
		back = street
	street = street if house.south_open else 0.0
	back = back if house.north_open else 0.0
	var side: float = back if house.hip or not house.ridge_x else _verge
	var west: float = side if house.west_open else 0.0
	var east: float = side if house.east_open else 0.0
	if house.ridge_x or house.hip:
		house.overhang = Vector4(west, east, back, street)
	else:
		# 山墙朝街：南北两端是山墙（收瓦边），东西两侧是檐口。
		house.overhang = Vector4(west, east, minf(_verge, back), minf(_verge, street))
	# 门位凹口：屋顶南沿低于门楣下限时让出凹口（只在很矮的户出现）。
	if house.eave - house.overhang.w * house.slope < lintel_min:
		house.bites = house.notches.duplicate()
		house.hip = false


## 屋面下沿高度：从墙面（檐口高）往屋脊按坡度升高，墙外按坡度降低。
func under(house: House, point: Vector2) -> float:
	var inward: float
	if house.hip:
		inward = minf(
			minf(point.x - house.wx0, house.wx1 - point.x),
			minf(point.y - house.wz0, house.wz1 - point.y)
		)
	elif house.ridge_x:
		inward = minf(point.y - house.wz0, house.wz1 - point.y)
	else:
		inward = minf(point.x - house.wx0, house.wx1 - point.x)
	return house.eave + inward * house.slope


func door_top_of(house: House) -> float:
	return _door_top_tall if house.storeys > 1 else _door_top


## 搭出全部户的网格：每个分块每种材质一个 MeshInstance3D（meta chunk 为分块键）。
func build() -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = Hd2dCityHouseMesh.new(self).build()
	nodes.append_array(Hd2dCityCastle.build(geometry, spec))
	return nodes


## 记下设施石拱门的实际外框（见 gate_frames；width 为门框外沿全宽，tall 为拱门贴花高，米）。
func note_gate(door: Vector2i, width: float, tall: float) -> void:
	if width > 0.0 and tall > 0.0:
		gate_frames[door] = Vector2(width, tall)
