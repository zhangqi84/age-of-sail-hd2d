# 城市港内水面（hd2d-city.md §1.3：复用 H3 水面贴图与着色器；审计 HD2D-18、ART-22）。
# 把映射表里 water、hull、sail 三类格（船底下也是水）连成一张网格，挂海上视图的 hd2d_sea_water.gdshader：
# - 离岸距离：按地图算每个水格到最近非水格的近似欧氏距离（倒角距离），再三次插值放大 DEPTH_UPSAMPLE 倍
#   写成着色器的 depth_tex，近岸泛白与浪线随距离等值线走，不显出格子方块（用户 10-22 验收要求平滑）；
# - 海色：读港口所在的海上区块，在港口那一格取 pw_* 六项，港内与出海后的海面同色；区块读不到时用默认海色；
# - 尺度：海上 1 格 = 1 米、船长约 2 格；城市 1 格 = 1 米、港内船约 10 米。水面按 CELL_METERS 米一格算浪与水纹。
# 地面平面上的水格仍是类别占位色，水面略高一点盖在上面。build 可在后台线程调用（城市几何的后台搭建）。
class_name Hd2dCityHarbor
extends RefCounted

const WATER_SHADER: Shader = preload("res://game/views/hd2d/sea/runtime/hd2d_sea_water.gdshader")
## 算作水面的类别：船体与帆的格下面也是水（造船厂船台上的船除外，见 Hd2dCitySlipways.covers）。
const WATER_CATEGORIES: Array[String] = ["water", "hull", "sail"]
const CELL_METERS: float = 5.0
## 水面比地面高出的米数（盖住地面的占位色，又不碰到码头岸沿）。
const LIFT: float = 0.03
## 细格水面每格切成 FINE×FINE（与 tools/hd2d/water_masks.py 的 4×4 掩码一致）。
const FINE: int = 4
## 离岸距离图相对地图的放大倍数（每格 4×4 像素，三次插值）。
const DEPTH_UPSAMPLE: int = 4
const PALETTE_KEYS: Array[String] = [
	"pw_open", "pw_deep", "pw_shore", "pw_lagoon", "pw_misc", "pw_river"
]
## 区块读不到时的海色（RGBA；A 通道为参数，含义见 hd2d_sea_water.gdshader 的 pw_* 注释）。
const DEFAULT_PALETTE: Dictionary = {
	"pw_open": Color(0.16, 0.42, 0.55, 0.18),
	"pw_deep": Color(0.09, 0.27, 0.4, 0.25),
	"pw_shore": Color(0.3, 0.6, 0.64, 0.5),
	"pw_lagoon": Color(0.4, 0.68, 0.68, 0.3),
	"pw_misc": Color(0.5, 0.0, 0.0, 1.0),
	"pw_river": Color(0.25, 0.45, 0.4, 0.1),
}
## 港内的风（风去的方向）：与海上视图同样偏开格子轴，浪线不横平竖直。
const WIND: Vector2 = Vector2(0.94, 0.33)
## 岸线平滑可以改动水陆的平面类别（见 smooth_radius）；草岸（北欧、南欧大量草地直接挨水）一并平滑。
const SMOOTH_CATEGORIES: Array[String] = ["water", "shore", "ground", "grass"]
## 找露底水格的陆地邻格：先四邻，再斜邻。
const BANK_STEPS: Array[Vector2i] = [
	Vector2i(0, -1),
	Vector2i(-1, 0),
	Vector2i(1, 0),
	Vector2i(0, 1),
	Vector2i(-1, -1),
	Vector2i(1, -1),
	Vector2i(-1, 1),
	Vector2i(1, 1)
]

var chunk_root: String = ""
## 港口所在的世界格（海上地图坐标）。
var port_cell: Vector2i = Vector2i(-1, -1)
var normal_texture: Texture2D
## 着色器 detail：0 低档、1 中档、2 高档（随画质档位）。
var detail: int = 2
var material: ShaderMaterial
var swell: Hd2dSeaSwell = Hd2dSeaSwell.new()
var palette: Dictionary = DEFAULT_PALETTE


## 城市视图的港内水面（RC-409 从 Hd2dCityView 挪来，视图文件到行数上限）：港口所在的海上区块取海色，画质档位定
## 着色器 detail，法线贴图同海上（hd2d:sea:water:normal）。
static func for_port(
	session: GameSession, port_id: int, resolver: ArtResolver, tier: int
) -> Hd2dCityHarbor:
	var cell: Vector2i = Vector2i(-1, -1)
	var port: PortDef = session.ctx.data.port(port_id) if session != null else null
	if port != null:
		cell = Vector2i(port.world_x, port.world_y)
	var root: String = Hd2dSeaGround.chunk_root(Hd2dSeaView.chunk_root, resolver)
	var result: Hd2dCityHarbor = Hd2dCityHarbor.new(root, cell, tier)
	if resolver != null:
		result.normal_texture = resolver.resolve(&"hd2d:sea:water:normal", &"hd2d") as Texture2D
	return result


func _init(root: String = "", cell: Vector2i = Vector2i(-1, -1), tier: int = 2) -> void:
	chunk_root = root
	port_cell = cell
	detail = clampi(tier, 0, 2)
	swell.configure(Hd2dSeaSwell.CALM, WIND.normalized(), 0.8, 0.35)
	# 海色在构造时（视图在主线程建港内水面）就取好：build() 跑在城市后台搭建线程里，在工作线程里
	# ResourceLoader.load 区块文件每次漏一个引擎内部对象（#567；带窗口长跑每进一次港 +1）。
	palette = sample_palette(chunk_root, port_cell)


## 港内水面节点；地图上没有水格时返回 null。
func build(geometry: Hd2dCityGeometry) -> MeshInstance3D:
	var map: CityMapDef = geometry.map
	var water: PackedByteArray = water_cells(geometry)
	if water.count(1) == 0:
		return null
	material = ShaderMaterial.new()
	material.shader = WATER_SHADER
	var meters: Vector2 = Vector2(map.width, map.height) * geometry.cell_size
	material.set_shader_parameter(&"cell_meters", CELL_METERS)
	material.set_shader_parameter(&"fleck_scale", CELL_METERS)
	material.set_shader_parameter(&"region_size", meters / CELL_METERS)
	material.set_shader_parameter(&"tile_off", Vector3.ZERO)
	material.set_shader_parameter(&"clamp_outside", true)
	# 各档都保留原图水线，低档只省去岸线平滑。
	var fine: PackedByteArray = fine_cells(geometry, detail > 0)
	var depth: Image = smoothed(shore_depth(water, map.width, map.height))
	var tuning: Dictionary = smooth_tuning(geometry)
	if detail > 0 and smooth_radius(geometry) > 0:
		# 岸线平滑的港：离岸距离按平滑后的细格岸线算（已是每格 FINE 像素，不再放大），浪线与沙边同一条曲线。
		# depth_offset（格）：细格的岸边像素离岸只有半个细格，近岸碎浪带比整格时宽；北欧多运河，往外推回整格时的样子。
		depth = shore_depth(
			fine,
			map.width * FINE,
			map.height * FINE,
			1.0 / FINE,
			Hd2dSceneDesc.number(tuning, "depth_offset", 0.0)
		)
	material.set_shader_parameter(&"depth_tex", ImageTexture.create_from_image(depth))
	material.set_shader_parameter(&"normal_tex", normal_texture)
	for key: String in PALETTE_KEYS:
		var color: Color = palette[key]
		var pixel: Image = Image.create(1, 1, false, Image.FORMAT_RGBA8)
		pixel.set_pixel(0, 0, color)
		material.set_shader_parameter(StringName(key), ImageTexture.create_from_image(pixel))
	if not tuning.is_empty() and Hd2dSceneDesc.flag(tuning, "surf_map", true):
		var shore: Color = palette["pw_shore"]
		var surf: Image = _surf_map(geometry, water, tuning, shore)
		material.set_shader_parameter(&"pw_shore", ImageTexture.create_from_image(surf))
	material.set_shader_parameter(
		&"line_min_surf", Hd2dSceneDesc.number(tuning, "line_min_surf", 0.0)
	)
	material.set_shader_parameter(&"detail", detail)
	material.set_shader_parameter(&"wind_dir", WIND.normalized())
	material.set_shader_parameter(&"wind", 0.35)
	material.set_shader_parameter(&"storm", 0.0)
	material.set_shader_parameter(&"wake_on", false)
	material.set_shader_parameter(&"waves", swell.uniform_array())
	material.set_shader_parameter(&"wave_n", swell.waves.size())
	material.set_shader_parameter(&"wave_amp_sum", swell.amp_sum)
	# 浪谷不低于静水面：水面只比地面高 LIFT，离岸远处整片浪谷原先沉到地面层水格占位色下面（RC-113）。
	material.set_shader_parameter(&"swell_rest", 1.0)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "HarborWater"
	node.mesh = _mesh(
		water,
		map.width,
		map.height,
		geometry.cell_size,
		Hd2dCityGround.APRON_M / geometry.cell_size,
		fine,
		detail == 0,
		geometry
	)
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = Vector3(0.0, LIFT, 0.0)
	return node


## 搭好水面挂到几何根节点下（没有水格时什么也不加）。
func add_to(root: Node3D, geometry: Hd2dCityGeometry) -> void:
	var water: MeshInstance3D = build(geometry)
	if water != null:
		root.add_child(water)


## 推进浪的时钟（视图每帧调用）。
func advance(delta: float) -> void:
	swell.time += delta
	if material != null:
		material.set_shader_parameter(&"wave_time", swell.time)


## 每格是否为水（1 是 0 否），按行排列。
static func water_cells(geometry: Hd2dCityGeometry) -> PackedByteArray:
	var map: CityMapDef = geometry.map
	var result: PackedByteArray = PackedByteArray()
	result.resize(map.width * map.height)
	if not geometry.has_table():
		return result
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if (
				geometry.category(cell) in WATER_CATEGORIES
				and not Hd2dCitySlipways.covers(geometry, cell)
			):
				result[y * map.width + x] = 1
	return result


## 细格水面（hd2d-city.md 9.13.3）：每格切成 FINE×FINE 小格，按行排列（宽 width×FINE）。
## 图块行有 water_mask（tools/hd2d/water_masks.py 按原版像素生成）时按掩码，否则水类格整格是水；船台格不算。
static func fine_cells(geometry: Hd2dCityGeometry, smooth: bool = true) -> PackedByteArray:
	var map: CityMapDef = geometry.map
	var stride: int = map.width * FINE
	var result: PackedByteArray = PackedByteArray()
	result.resize(stride * map.height * FINE)
	if not geometry.has_table():
		return result
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var mask: String = geometry.art_key(cell, "water_mask").replace("|", "")
			var whole: bool = (
				geometry.category(cell) in WATER_CATEGORIES
				and not Hd2dCitySlipways.covers(geometry, cell)
			)
			# 盒体格（岸沿 coast 等）的掩码看不见（水压在盒体下面）：有水就当整格，省掉细格的面数。
			if mask.length() == FINE * FINE and geometry.is_solid(cell):
				whole = mask.contains("#")
				mask = ""
			if mask.length() != FINE * FINE and not whole:
				continue
			for index: int in FINE * FINE:
				if mask.length() == FINE * FINE and mask[index] != "#":
					continue
				result[(y * FINE + index / FINE) * stride + x * FINE + index % FINE] = 1
	var radius: int = smooth_radius(geometry)
	if smooth and radius > 0:
		result = smooth_fine(geometry, result, radius)
	return result


## 岸线平滑（city_props 的 coast_smooth，主导 2026-11-20 印度港海岸阶梯锯齿）：原版岸线是一格一级的台阶，
## 图块里也没画斜边（整格水直接挨沙地），按图块掩码修不掉。开着的港里细格水面先做两遍方框模糊（半径
## radius_fine 个细格，近似高斯）再按 0.5 取阈值，岸线变成穿过台阶中点的斜线；只改 editable_cells 认可的格。
## 按区开（regions：文化区 → 是否开，用户 2026-11-20 同意推广到所有港，逐区打开），maps 另列单港。
## 返回细格半径，没开时为 0。
static func smooth_radius(geometry: Hd2dCityGeometry) -> int:
	var rule: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "coast_smooth")
	var maps: Array = rule.get("maps", [])
	var regions: Dictionary = Hd2dSceneDesc.section(rule, "regions")
	# 值可为 true／false，或地图号列表：只开本区这几张图（南欧普通港是原版掩码曲线岸、已验收不动，只开补给港
	# 地图 100，主导 2026-11-20）。
	var value: Variant = regions.get(str(geometry.region), false)
	var on: bool = false
	if value is bool:
		on = value
	if value is Array:
		var listed: Array = value
		for item: Variant in listed:
			# JSON 读进来的数是浮点，按字符串转整数比。
			on = on or str(item).to_float() == float(geometry.map.map_id)
	if not on and not maps.has(str(geometry.map.map_id)):
		return 0
	return maxi(roundi(Hd2dSceneDesc.number(rule, "radius_fine", 4.0)), 0)


## 岸线平滑的本区画面参数（coast_smooth.tuning.{文化区}，主导 2026-11-20 北欧返修：多运河，参数不能照搬印度）：
## depth_offset（格）、surf（开阔水面浪花与浪线的倍数）、calm_width（不超过这么宽的水面算静水，不画浪花与浪线）。
## 三项效果各有开关（默认开）：surf_map（逐格浪花，calm 开着时静水不画）、guard_props（水面不长上道具与石材格）、
## keep_feet（可走格格心不露水）；另有默认关的 guard_stone（只护石材格）与 hard_calm（人造直边旁不画碎沫，
## 见 _hard_edges，calm_locked 开着时锁定不平滑的岸也算）。伊斯兰（用户 2026-11-20 选整条平滑成斜线、铺石岸带白沫）只开 keep_feet；
## 新大陆、非洲、东南亚（用户选沙岸平滑、石堤边不加白沫）开 surf_map（calm 关、surf_floor 0.95）、hard_calm、guard_stone、keep_feet。
## line_min_surf：浪花量低于它的近岸不画浪线（北欧 0.5，主导 2026-11-21 斯德哥尔摩 37 静水面淡色弧线）。
## 没写时为空表，水面照旧（印度）。
static func smooth_tuning(geometry: Hd2dCityGeometry) -> Dictionary:
	if smooth_radius(geometry) <= 0:
		return {}
	var rule: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "coast_smooth")
	return Hd2dSceneDesc.section(Hd2dSceneDesc.section(rule, "tuning"), str(geometry.region))


## 逐格的浪花量贴图（替换 pw_shore 的 1×1 贴图，A 通道为 surf/2）：运河、水池等静水面（不通地图边，或横竖
## 连着的水不超过 calm_width 格）为 0，只削岸形不画碎沫与浪线；其余按 surf 倍数。线性过滤，交界处渐变。
static func _surf_map(
	geometry: Hd2dCityGeometry, water: PackedByteArray, tuning: Dictionary, base: Color
) -> Image:
	var map: CityMapDef = geometry.map
	var calm_width: int = roundi(Hd2dSceneDesc.number(tuning, "calm_width", 3.0))
	var surf: float = Hd2dSceneDesc.number(tuning, "surf", 1.0)
	# surf_floor：海区浪花量下限（A 通道存 surf/2）。浪花量取自港口所在海区块，非洲港 65 只有 0.15、
	# 别处约 1.0，同一口径下沙岸白沫一深一淡（主导 2026-11-20 核出）；开了就不低于这个量。
	var floor_alpha: float = Hd2dSceneDesc.number(tuning, "surf_floor", 0.0) * 0.5
	base.a = maxf(base.a, floor_alpha)
	var calm: bool = Hd2dSceneDesc.flag(tuning, "calm", true)
	var hard: PackedByteArray = _hard_edges(geometry, water, tuning)
	var open: PackedByteArray = _open_water(water, map)
	var image: Image = Image.create(map.width, map.height, false, Image.FORMAT_RGBA8)
	for y: int in map.height:
		for x: int in map.width:
			var at: int = y * map.width + x
			var factor: float = surf
			if (
				calm
				and water[at] == 1
				and (open[at] == 0 or _narrow(water, map, Vector2i(x, y), calm_width))
			):
				factor = 0.0
			if hard[at] == 1:
				factor = 0.0
			image.set_pixel(x, y, Color(base.r, base.g, base.b, clampf(base.a * factor, 0.0, 1.0)))
	return image


## hard_calm 开着时贴着人造直边的水格与直边格本身为 1（主导转用户 2026-11-20 热带三区：沙岸平滑带白沫，石堤、石砌码头保持
## 干净水线不长白沫带）：八邻里有不可平滑的陆地格（码头、岸沿、墙等），或 guard_stone 开着时有码头石材格（quay_stone）。
## 这两类直边都不被平滑（前者锁定、后者 guard_stone 护住），岸形不变，只去掉沿边碎沫。
static func _hard_edges(
	geometry: Hd2dCityGeometry, water: PackedByteArray, tuning: Dictionary
) -> PackedByteArray:
	var map: CityMapDef = geometry.map
	var result: PackedByteArray = PackedByteArray()
	result.resize(water.size())
	if not Hd2dSceneDesc.flag(tuning, "hard_calm", false):
		return result
	var stone: bool = Hd2dSceneDesc.flag(tuning, "guard_stone", false)
	# calm_locked：锁定不平滑的陆地格也算直边（日本堺 98 的沙色岸是铺地类图块，连同旁边被锁定圈带住的岸格都
	# 保持台阶，主导 2026-11-20 定 A：维持锁定、不画碎沫）。
	var locked: PackedByteArray = PackedByteArray()
	if Hd2dSceneDesc.flag(tuning, "calm_locked", false):
		locked = editable_cells(geometry)
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if water[y * map.width + x] == 1:
				continue
			var hard: bool = (
				not smoothable(geometry, cell) or (stone and quay_stone(geometry, cell))
			)
			if not locked.is_empty() and locked[y * map.width + x] == 0:
				hard = true
			if not hard:
				continue
			# 直边这一格本身也记 1：浪花量贴图按格线性过滤，陆地格保留浪花量时会渗进只有一格宽的水道
			# （长崎 99 码头间的运河，主导 2026-11-20 核图）。
			result[y * map.width + x] = 1
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					var near: Vector2i = cell + Vector2i(dx, dy)
					if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
						continue
					if water[near.y * map.width + near.x] == 1:
						result[near.y * map.width + near.x] = 1
	return result


## 码头石材格（guard_stone、hard_calm 认的人造直边）：铺的是本城码头区的石材。主街、广场虽也登记成石材
## （stone 为 255），热带港里画的是土色，岸边要照沙土岸平滑带白沫（主导 2026-11-20 港 46、52 核出）。
static func quay_stone(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	if Hd2dCityPaving.stone(geometry, cell) != 255:
		return false
	var keys: Dictionary = Hd2dCityPaving.keys_for(geometry)
	var key: String = Hd2dSceneDesc.text(keys, "quay", "")
	# 码头和主街、空地同一种地面（非洲港 65 全是土）时不算石材：游戏里按样式取到的键与无头测试不同，
	# 只比材质会把整片沙地当成码头护住，岸线退回台阶（主导 2026-11-20 港 65 核出）。
	for other: String in ["street", "back"]:
		if Hd2dSceneDesc.text(keys, other, "") == key:
			return false
	return not key.is_empty() and geometry.art_key(cell, "material") == key


## 连到地图边的水格（外海那片）为 1；地图里围起来的水池、内河为 0。
static func _open_water(water: PackedByteArray, map: CityMapDef) -> PackedByteArray:
	var open: PackedByteArray = PackedByteArray()
	open.resize(water.size())
	var queue: Array[Vector2i] = []
	for y: int in map.height:
		for x: int in map.width:
			var edge: bool = x == 0 or y == 0 or x == map.width - 1 or y == map.height - 1
			if edge and water[y * map.width + x] == 1:
				open[y * map.width + x] = 1
				queue.append(Vector2i(x, y))
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var near: Vector2i = cell + step
			if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
				continue
			var at: int = near.y * map.width + near.x
			if water[at] == 1 and open[at] == 0:
				open[at] = 1
				queue.append(near)
	return open


## 平滑时真正可以改的格（1 可改，按行排列；主导 2026-11-20 推广约束）：
## - 本格可平滑（smoothable：水、岸、地面、草平面格，不是盒体、不在船台上）；
## - 离锁定格不到 lock_cells 格（切比雪夫距离）的不改，码头、石岸、铺石堤岸、墙、船这类直边与直角保持原样；
##   锁定格＝不可平滑的格、带原版像素掩码（water_mask，池岸、河岸曲线已按原版画好）的格、窄水道的水格；
## - 窄水道：横向或竖向连着的水不超过 narrow_cells 格（不碰地图边）的水格，免得河道、运河被磨窄磨断。
static func editable_cells(geometry: Hd2dCityGeometry) -> PackedByteArray:
	var map: CityMapDef = geometry.map
	var rule: Dictionary = Hd2dSceneDesc.section(geometry.prop_rules, "coast_smooth")
	var reach: int = maxi(roundi(Hd2dSceneDesc.number(rule, "lock_cells", 1.0)), 0)
	var narrow: int = maxi(roundi(Hd2dSceneDesc.number(rule, "narrow_cells", 2.0)), 0)
	var water: PackedByteArray = water_cells(geometry)
	var locked: PackedByteArray = PackedByteArray()
	locked.resize(map.width * map.height)
	var result: PackedByteArray = PackedByteArray()
	result.resize(map.width * map.height)
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var at: int = y * map.width + x
			if smoothable(geometry, cell):
				result[at] = 1
			var masked: bool = not geometry.art_key(cell, "water_mask").is_empty()
			if result[at] == 0 or masked or (water[at] == 1 and _narrow(water, map, cell, narrow)):
				locked[at] = 1
	for y: int in map.height:
		for x: int in map.width:
			if locked[y * map.width + x] == 0:
				continue
			for dy: int in range(-reach, reach + 1):
				for dx: int in range(-reach, reach + 1):
					var near: Vector2i = Vector2i(x + dx, y + dy)
					if near.x >= 0 and near.y >= 0 and near.x < map.width and near.y < map.height:
						result[near.y * map.width + near.x] = 0
	# 水面只往空地上扩（主导 2026-11-20 伦敦：白沫压到水边木箱与砖地）：人站不上去的陆地格（道具、堆货摆在这类格上）、
	# 铺石材的路面格、映射表图块道具格保持原样，水面只在水格里收、不往它们上面长。配了 tuning 的区才这样，
	# 印度（用户已认可的开阔海岸）照旧。
	var tuning: Dictionary = smooth_tuning(geometry)
	if tuning.is_empty():
		return result
	# guard_stone：只护码头石材格（热带三区石堤保持直边，沙土岸照常平滑）。
	if not Hd2dSceneDesc.flag(tuning, "guard_props", true):
		if Hd2dSceneDesc.flag(tuning, "guard_stone", false):
			for at: int in result.size():
				var spot: Vector2i = Vector2i(at % map.width, at / map.width)
				if water[at] == 0 and quay_stone(geometry, spot):
					result[at] = 0
		return result
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			var at: int = y * map.width + x
			if result[at] == 0 or water[at] == 1:
				continue
			if (
				not geometry.stands_on(cell)
				or Hd2dCityPaving.stone(geometry, cell) == 255
				or not geometry.tile_prop(cell).is_empty()
			):
				result[at] = 0
	return result


## 水格横向或竖向连着的水段不超过 limit 格、且两头都挨着陆地（不碰地图边）。
static func _narrow(water: PackedByteArray, map: CityMapDef, cell: Vector2i, limit: int) -> bool:
	for step: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
		var run: int = 1
		var open: bool = false
		for side: int in [-1, 1]:
			var at: Vector2i = cell + step * side
			while true:
				if at.x < 0 or at.y < 0 or at.x >= map.width or at.y >= map.height:
					open = true
					break
				if water[at.y * map.width + at.x] == 0:
					break
				run += 1
				at += step * side
		if not open and run <= limit:
			return true
	return false


## 平滑时可以改动水陆的格：水、岸、地面、草平面格（不是盒体、不在船台上）。
static func smoothable(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	return (
		geometry.category(cell) in SMOOTH_CATEGORIES
		and not geometry.is_solid(cell)
		and not Hd2dCitySlipways.covers(geometry, cell)
	)


## 细格水面按方框模糊两遍后取 0.5 阈值；不可改动的格保留原值。
static func smooth_fine(
	geometry: Hd2dCityGeometry, fine: PackedByteArray, radius: int
) -> PackedByteArray:
	var map: CityMapDef = geometry.map
	var width: int = map.width * FINE
	var height: int = map.height * FINE
	var field: PackedFloat32Array = PackedFloat32Array()
	field.resize(fine.size())
	for index: int in fine.size():
		field[index] = fine[index]
	for _pass: int in 2:
		field = _box(field, width, height, radius, Vector2i(1, 0))
		field = _box(field, width, height, radius, Vector2i(0, 1))
	var result: PackedByteArray = fine.duplicate()
	var editable: PackedByteArray = editable_cells(geometry)
	# 配了 tuning 的区：可走的陆地格平滑后格心周围半格（中间 2×2 细格）要是地面，否则这格保持原样
	# （主导 2026-11-20 卑尔根：岬角尖削圆后人物像踩在水里）。
	var tuning: Dictionary = smooth_tuning(geometry)
	var guard: bool = not tuning.is_empty() and Hd2dSceneDesc.flag(tuning, "keep_feet", true)
	var water: PackedByteArray = water_cells(geometry) if guard else PackedByteArray()
	for y: int in map.height:
		for x: int in map.width:
			if editable[y * map.width + x] == 0:
				continue
			if guard and water[y * map.width + x] == 0 and geometry.stands_on(Vector2i(x, y)):
				var center: int = (y * FINE + FINE / 2) * width + x * FINE + FINE / 2
				if (
					field[center - width - 1] >= 0.5
					or field[center - width] >= 0.5
					or field[center - 1] >= 0.5
					or field[center] >= 0.5
				):
					continue
			for index: int in FINE * FINE:
				var at: int = (y * FINE + index / FINE) * width + x * FINE + index % FINE
				result[at] = 1 if field[at] >= 0.5 else 0
	return result


## 一维方框模糊（沿 axis），地图边外取边上的值（边上的水接着外海）。
static func _box(
	field: PackedFloat32Array, width: int, height: int, radius: int, axis: Vector2i
) -> PackedFloat32Array:
	var result: PackedFloat32Array = PackedFloat32Array()
	result.resize(field.size())
	var lines: int = height if axis.x == 1 else width
	var length: int = width if axis.x == 1 else height
	var span: float = 2.0 * radius + 1.0
	for line: int in lines:
		var sum: float = 0.0
		for k: int in range(-radius, radius + 1):
			sum += field[_at(line, clampi(k, 0, length - 1), width, axis)]
		for k: int in length:
			result[_at(line, k, width, axis)] = sum / span
			var leaving: int = clampi(k - radius, 0, length - 1)
			var entering: int = clampi(k + radius + 1, 0, length - 1)
			sum += field[_at(line, entering, width, axis)] - field[_at(line, leaving, width, axis)]
	return result


static func _at(line: int, along: int, width: int, axis: Vector2i) -> int:
	return line * width + along if axis.x == 1 else along * width + line


## 岸线平滑的港：挨岸水格的地面占位色与材质层照抄陆地邻格（平滑后露出的一角是沙土或路，不是水的占位色）。
## geometry 逐格写完地面后、院子与房内地面之前调用。
static func paint_banks(geometry: Hd2dCityGeometry, image: Image, layers: Image) -> void:
	if smooth_radius(geometry) <= 0:
		return
	for y: int in geometry.map.height:
		for x: int in geometry.map.width:
			var bank: Vector2i = bank_cell(geometry, Vector2i(x, y))
			if bank.x >= 0:
				image.set_pixel(x, y, image.get_pixelv(bank))
				layers.set_pixel(x, y, layers.get_pixelv(bank))


## 岸线平滑的港里，挨着陆地的水格平滑后可能露出一角地面：取相邻陆地格的地面材质（沙土、砖路），
## 不露水的占位色。返回取材质的那个陆地邻格，不需要时返回 (-1, -1)。
static func bank_cell(geometry: Hd2dCityGeometry, cell: Vector2i) -> Vector2i:
	if geometry.category(cell) != "water" or not smoothable(geometry, cell):
		return Vector2i(-1, -1)
	var map: CityMapDef = geometry.map
	for step: Vector2i in BANK_STEPS:
		var near: Vector2i = cell + step
		if near.x < 0 or near.y < 0 or near.x >= map.width or near.y >= map.height:
			continue
		if geometry.category(near) != "water" and smoothable(geometry, near):
			return near
	return Vector2i(-1, -1)


## 离岸距离图：每格一像素（RF），R = 到最近非水格的距离（换成着色器的格，CELL_METERS 米一格）/ 6。
## 地图边上的水格视为接着外海，不算岸。距离用 8 邻域倒角（直走 1、斜走 √2）两遍扫描，近似欧氏距离，
## 等值线不再是曼哈顿步数的菱形台阶；没有陆地时整张当外海（1.0）。
## scale：每像素的格数（细格图为 1 / FINE）；offset：水像素的离岸距离统一加上的格数。
static func shore_depth(
	water: PackedByteArray, width: int, height: int, scale: float = 1.0, offset: float = 0.0
) -> Image:
	var far: float = 6.0 * CELL_METERS / scale
	var distance: PackedFloat32Array = PackedFloat32Array()
	distance.resize(width * height)
	for index: int in water.size():
		distance[index] = far if water[index] == 1 else 0.0
	var diagonal: float = sqrt(2.0)
	var forward: Array[Vector3i] = [
		Vector3i(-1, 0, 0), Vector3i(0, -1, 0), Vector3i(-1, -1, 1), Vector3i(1, -1, 1)
	]
	var backward: Array[Vector3i] = [
		Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 1), Vector3i(-1, 1, 1)
	]
	for y: int in height:
		for x: int in width:
			_relax(distance, width, height, x, y, forward, diagonal)
	for y: int in range(height - 1, -1, -1):
		for x: int in range(width - 1, -1, -1):
			_relax(distance, width, height, x, y, backward, diagonal)
	var image: Image = Image.create(width, height, false, Image.FORMAT_RF)
	for index: int in distance.size():
		var cells: float = distance[index] * scale + (offset if water[index] == 1 else 0.0)
		var value: float = clampf(cells / CELL_METERS / 6.0, 0.0, 1.0)
		image.set_pixel(index % width, index / width, Color(value, 0.0, 0.0))
	return image


## 倒角扫描的一步：取已扫过的邻格距离加步长，比自己小就换上。
static func _relax(
	distance: PackedFloat32Array,
	width: int,
	height: int,
	x: int,
	y: int,
	steps: Array[Vector3i],
	diagonal: float
) -> void:
	var at: int = y * width + x
	for step: Vector3i in steps:
		var other: Vector2i = Vector2i(x + step.x, y + step.y)
		if other.x < 0 or other.y < 0 or other.x >= width or other.y >= height:
			continue
		var cost: float = diagonal if step.z == 1 else 1.0
		var candidate: float = distance[other.y * width + other.x] + cost
		if candidate < distance[at]:
			distance[at] = candidate


## 离岸距离图三次插值放大 DEPTH_UPSAMPLE 倍：着色器再做线性采样，近岸泡沫与浪线的边缘是圆滑曲线。
static func smoothed(depth: Image) -> Image:
	var result: Image = depth.duplicate() as Image
	result.resize(
		depth.get_width() * DEPTH_UPSAMPLE,
		depth.get_height() * DEPTH_UPSAMPLE,
		Image.INTERPOLATE_CUBIC
	)
	return result


## 港口那一格的海色：读所在海上区块的 pw_* 贴图取一个像素；读不到时用 DEFAULT_PALETTE。
static func sample_palette(root: String, cell: Vector2i) -> Dictionary:
	if root.is_empty() or cell.x < 0:
		return DEFAULT_PALETTE
	var source: Hd2dSeaChunkSource = Hd2dSeaChunkSource.new(root)
	var path: String = source.path(Hd2dSeaChunkSource.chunk_of(Vector2(cell)))
	if not ResourceLoader.exists(path):
		return DEFAULT_PALETTE
	var resource: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
	var data: Dictionary = resource.get_meta("chunk", {}) if resource != null else {}
	var textures: Dictionary = data.get("tex", {})
	var rect_value: Variant = data.get("rect")
	if not rect_value is Rect2i or not textures.has_all(PALETTE_KEYS):
		return DEFAULT_PALETTE
	var rect: Rect2i = rect_value
	var local: Vector2 = (
		(Vector2(cell) + Vector2(0.5, 0.5) - Vector2(rect.position)) / Vector2(rect.size)
	)
	var result: Dictionary = {}
	for key: String in PALETTE_KEYS:
		var bytes: PackedByteArray = textures[key]
		var image: Image = Image.new()
		if image.load_png_from_buffer(bytes) != OK:
			return DEFAULT_PALETTE
		var at: Vector2i = Vector2i(
			clampi(int(local.x * image.get_width()), 0, image.get_width() - 1),
			clampi(int(local.y * image.get_height()), 0, image.get_height() - 1)
		)
		result[key] = image.get_pixelv(at)
	return result


## 水格连成的网格：顶点为格点（浪在顶点上起伏），整格是水的格出两个三角形；
## 其余挨着水的格按细格出（fine，见 fine_cells 与 _fine），没给 fine 时水格一律当整格。
## apron：地图边上的水格向外延伸的格数（取景限位的兜底，与地面延伸同宽，hd2d.md §6）；
## 着色器把地图外当外海，延伸部分的浪与地图内连成一片。
static func _mesh(
	water: PackedByteArray,
	width: int,
	height: int,
	cell: float,
	apron: float = 0.0,
	fine: PackedByteArray = PackedByteArray(),
	compact: bool = false,
	geometry: Hd2dCityGeometry = null
) -> ArrayMesh:
	var vertices: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var indices: PackedInt32Array = PackedInt32Array()
	var slot: PackedInt32Array = PackedInt32Array()
	slot.resize((width + 1) * (height + 1))
	slot.fill(-1)
	var cover: PackedByteArray = _coverage(water, fine, width, height, geometry)
	for y: int in height:
		for x: int in width:
			var index: int = y * width + x
			if cover[index] != 1:
				continue
			# 低档着色器不抬升顶点，同一行的连续水格共用一块平面。
			var run: int = 1
			if compact:
				if x > 0 and cover[index - 1] == 1:
					continue
				while x + run < width and cover[index + run] == 1:
					run += 1
			var corners: Array[int] = []
			for corner: Vector2i in [
				Vector2i(0, 0), Vector2i(run, 0), Vector2i(0, 1), Vector2i(run, 1)
			]:
				var point: Vector2i = Vector2i(x, y) + corner
				var key: int = point.y * (width + 1) + point.x
				if slot[key] < 0:
					slot[key] = vertices.size()
					vertices.append(Vector3(point.x * cell, 0.0, point.y * cell))
					normals.append(Vector3.UP)
				corners.append(slot[key])
			indices.append_array(
				[corners[0], corners[1], corners[2], corners[1], corners[3], corners[2]]
			)
	if not fine.is_empty():
		_fine(fine, cover, Vector3(width, height, cell), vertices, normals, indices)
	if apron > 0.0:
		for y: int in height:
			for x: int in width:
				if water[y * width + x] == 1:
					_apron(
						vertices,
						normals,
						indices,
						Vector2i(x, y),
						Vector2i(width, height),
						apron,
						cell
					)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## 0 干地，1 整格水，2 半湿岸。全干格不受邻格倒角影响，平滑也不能把水推上可走路面。
static func _coverage(
	water: PackedByteArray,
	fine: PackedByteArray,
	width: int,
	height: int,
	geometry: Hd2dCityGeometry
) -> PackedByteArray:
	if fine.is_empty():
		return water
	var result: PackedByteArray = PackedByteArray()
	result.resize(width * height)
	var stride: int = width * FINE
	for y: int in height:
		for x: int in width:
			var wet: int = 0
			for index: int in FINE * FINE:
				wet += fine[(y * FINE + index / FINE) * stride + x * FINE + index % FINE]
			if wet == 0:
				continue
			var cell: Vector2i = Vector2i(x, y)
			if (
				geometry != null
				and water[y * width + x] == 0
				and geometry.category(cell) != "shore"
			):
				if geometry.stands_on(cell):
					continue
			result[y * width + x] = 1 if wet == FINE * FINE else 2
	return result


## 半湿岸格按细格出：水细格按行连成段、每段一块，陆地细格相邻两边（如北、西）都是水时补那半块三角（倒角），
## 水岸沿原版图块里画的曲线走，斜处是 45° 而不是台阶。
static func _fine(
	fine: PackedByteArray,
	cover: PackedByteArray,
	size: Vector3,
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	indices: PackedInt32Array
) -> void:
	var width: int = int(size.x)
	var height: int = int(size.y)
	var step: float = size.z / FINE
	var stride: int = width * FINE
	# 每个角：两侧邻格方向与三角的三个点（与整格两个三角同样的绕序）。
	var corners: Array[Array] = [
		[Vector2i(0, -1), Vector2i(-1, 0), [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)]],
		[Vector2i(0, -1), Vector2i(1, 0), [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)]],
		[Vector2i(0, 1), Vector2i(-1, 0), [Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]],
		[Vector2i(0, 1), Vector2i(1, 0), [Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]],
	]
	var square: Array[Vector2] = [
		Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)
	]
	for y: int in height:
		for x: int in width:
			if cover[y * width + x] != 2:
				continue
			for index: int in FINE * FINE:
				var at: Vector2i = Vector2i(x * FINE + index % FINE, y * FINE + index / FINE)
				var points: Array = []
				if fine[at.y * stride + at.x] == 1:
					# 同一行连着的水细格并成一块，从这一段的第一块出。
					if index % FINE > 0 and fine[at.y * stride + at.x - 1] == 1:
						continue
					var run: int = 1
					while index % FINE + run < FINE and fine[at.y * stride + at.x + run] == 1:
						run += 1
					for corner: Vector2 in square:
						points.append(Vector2(corner.x * run, corner.y))
				else:
					for corner: Array in corners:
						var side_a: Vector2i = corner[0]
						var side_b: Vector2i = corner[1]
						var triangle: Array = corner[2]
						var rows: int = height * FINE
						if (
							_wet(fine, stride, rows, at + side_a)
							and _wet(fine, stride, rows, at + side_b)
						):
							points.append_array(triangle)
				for point: Vector2 in points:
					indices.append(vertices.size())
					vertices.append(Vector3((at.x + point.x) * step, 0.0, (at.y + point.y) * step))
					normals.append(Vector3.UP)


static func _wet(fine: PackedByteArray, stride: int, rows: int, at: Vector2i) -> bool:
	if at.x < 0 or at.y < 0 or at.x >= stride or at.y >= rows:
		return false
	return fine[at.y * stride + at.x] == 1


## 地图边上的水格向外延伸：贴边的每一侧补一条 apron 格宽的长条，贴两条边的角格再补一块角。
static func _apron(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	indices: PackedInt32Array,
	at: Vector2i,
	size: Vector2i,
	apron: float,
	cell: float
) -> void:
	var spans_x: Array[Vector2] = [Vector2(at.x, at.x + 1)]
	var spans_y: Array[Vector2] = [Vector2(at.y, at.y + 1)]
	if at.x == 0:
		spans_x.append(Vector2(-apron, 0))
	if at.x == size.x - 1:
		spans_x.append(Vector2(size.x, size.x + apron))
	if at.y == 0:
		spans_y.append(Vector2(-apron, 0))
	if at.y == size.y - 1:
		spans_y.append(Vector2(size.y, size.y + apron))
	for i: int in spans_x.size():
		for j: int in spans_y.size():
			if i == 0 and j == 0:
				continue
			var a: Vector2 = spans_x[i] * cell
			var b: Vector2 = spans_y[j] * cell
			var base: int = vertices.size()
			for corner: Vector2 in [
				Vector2(a.x, b.x), Vector2(a.y, b.x), Vector2(a.x, b.y), Vector2(a.y, b.y)
			]:
				vertices.append(Vector3(corner.x, 0.0, corner.y))
				normals.append(Vector3.UP)
			indices.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
