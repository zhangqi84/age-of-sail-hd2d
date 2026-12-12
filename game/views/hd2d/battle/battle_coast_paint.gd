# docs/art/hd2d-battle-coast-paintings.md：海战整张海岸绘制图。用户 2026-10-24 要“生成高清的效果图，直接整张图贴在海岸线上”。
# 按战场所在文化区取一种海岸地貌，东、西、北、南四个方位（hd2d:battle:coast:{biome}:{direction}:v{n}，每方位
# 最多 VARIANTS 张变体，按海战地点散列选一张，缺时退回 v1、再退回不带编号的旧图）里挑陆地方向那一张，
# 刚性平移铺在陆地上：横向按世界坐标减去画面里岸线的中位数，沿岸按世界坐标循环；不弯曲、不旋转、不混合，
# 原图的房屋在屏幕上不变形（用户 2026-10-24 指出按离岸距离弯曲取图会把房子拉斜）。岸线贴合交给规则陆地遮罩：
# 离岸 -1 到 0 格内淡出到海面；规则陆地落在图里的海上时压到画的沙滩带。图里已画好光影，平面用不受光着色。只读地形场，不读规则状态、不碰规则随机流。
class_name BattleCoastPaint
extends Node3D

const SHADER: Shader = preload("res://game/views/hd2d/battle/battle_coast_paint.gdshader")
const DIRECTIONS: Array[String] = ["east", "west", "north", "south"]
## 文化区 → 海岸地貌（§1）。
const BIOMES: Dictionary = {
	"south_europe": "mediterranean",
	"islamic": "arid",
	"north_europe": "nordic",
	"africa": "africa",
	"southeast_asia": "tropical",
	"india": "tropical",
	"china": "east_asia",
	"japan": "east_asia",
	"americas": "new_world",
}
const FALLBACK_BIOME: String = "mediterranean"
## 每个地貌、每个方位的变体张数（用户 2026-10-24：海岸图不能所有方位都一样，美术每方位出 v1–v3）。
const VARIANTS: int = 3
## 绘制图平面高出压平陆地的量（世界单位）。
const LIFT: float = 0.05
## 规则海格上绘制图必须完全透明：岸线距离（含规则陆地格收边）不超过这个值时不显示（与着色器 sea_clear 一致）。
const SEA_CLEAR: float = -0.2
## RC-308：超出画布的内陆从离岸这么多格起来回镜像取图（避开岸边过渡带与浪带）。
const INLAND_FROM: float = 3.0
## 侧岸沙色（各文化区岸图沙滩、石滩的中位色）：有的图岸边两格内只有水和礁石，取不到沙。
const SAND: Dictionary[String, Color] = {
	"africa": Color8(200, 150, 105),
	"arid": Color8(228, 190, 128),
	"east_asia": Color8(150, 143, 132),
	"mediterranean": Color8(220, 198, 160),
	"new_world": Color8(220, 195, 155),
	"nordic": Color8(125, 115, 112),
	"tropical": Color8(232, 212, 182),
}
const ROW_STEPS: int = 64
## PNG 文件头。海岸绘制图打包时不转 WebP（split_packs 的 LOSSLESS_SKIP_PREFIXES），包里一定是 PNG。
const PNG_MAGIC: PackedByteArray = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
const TILE_FROM: float = 7.0
const INLAND_TILE: float = 1.8
## 岸边交界的默认值（battle.json land.edge_*，用户 2026-10-24 要“贴图的边缘和海能够自然地融合”）：
## 淡入终点（岸线距离，格；起点为 SEA_CLEAR）、沿规则岸线补充浪沫白边的最大不透明度。
const EDGE_FADE: float = 0.3
const EDGE_FOAM: float = 0.0
## RC-450：海侧淡入加宽量的上限，以及淡入终点离岸边特征起点留的余量（格，见 shore_fade）。
const SHORE_FADE_MAX: float = 0.6
const SHORE_FADE_MARGIN: float = 0.1

## 找到了至少一张图并建出了平面。
var painted: bool = false
## 本战场用的地貌与找到的方位（测试与截图核对用）。
var biome: String = ""
var found: Array[String] = []
## 用的那一张与岸线位置（格；东西图为世界 x，南北图为世界 z）。
var chosen: String = ""
## 想用的变体（按海战地点散列，1 起）与实际用上的变体（缺图回退后；0 为不带编号的旧图）。
var variant: int = 1
var variant_used: int = 0
## 绘制图是否已压成显卡压缩格式（截图核对用）。
var compressed: bool = false
var coast: float = 0.0
## RC-450：挑中岸图的海侧淡入加宽量（格，着色器 shore_fade）。
var shore_fade_cells: float = 0.0

## 建图用的岸线距离场（无头检查 sea_leaks 用）。
var signed_image: Image
var hex_image: Image

var _terrain: BattleTerrain
var _material: ShaderMaterial


## 整张画不受光：按光照预设的 sprite_tint 乘色（暴风、夜里跟着变暗）。
func set_tint(tint: Color) -> void:
	if _material != null:
		_material.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))


## RC-419：靠海边缘的淡入段随噪声扭动。amount 为幅度（格，不超过 0.15；地面在岸线距离约 1.3 格内都在水面下，
## 见 BattleTerrainFields.PAINT_GROUND_SHELF），freq 为噪声空间频率（每世界单位，与海面浅水带同一噪声）。规则海格上仍完全透明。
func set_edge_warp(amount: float, freq: float) -> void:
	if _material != null:
		_material.set_shader_parameter("edge_warp", clampf(amount, 0.0, 0.15))
		_material.set_shader_parameter("edge_warp_freq", freq)


## focus 为画面所见的世界范围（规则视窗），方位与岸线位置按这一块取；preferred 为建图前按规则地形选定的方位；
## edge 为 battle.json 的 land 段（取 edge_fade、edge_foam）；hex 为细格上到最近规则海格的距离
## （BattleTerrainFields.fields_for 的 "hex"），岸线与过渡带按它收进规则陆地格；wanted 为按海战地点选的变体（variant_for）。
func build(
	terrain: BattleTerrain,
	signed: Image,
	art: ArtResolver,
	region_key: StringName,
	focus: Rect2 = Rect2(),
	preferred: String = "",
	edge: Dictionary = {},
	hex: Image = null,
	wanted: int = 1,
	prepared: Dictionary = {}
) -> void:
	variant = wanted
	var picked: Dictionary = pick_keys(art, region_key, wanted)
	biome = picked["biome"]
	var keys: Dictionary = picked["keys"]
	var used: Dictionary = picked["used"]
	if keys.is_empty() or signed == null:
		return
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("signed_tex", ImageTexture.create_from_image(signed))
	material.set_shader_parameter("region_pos", terrain.region.position)
	material.set_shader_parameter("region_size", terrain.region.size)
	signed_image = signed
	hex_image = hex
	if hex != null:
		material.set_shader_parameter("hex_tex", ImageTexture.create_from_image(hex))
		material.set_shader_parameter("has_hex", true)
		material.set_shader_parameter("hex_inset", BattleTerrain.PAINT_INSET)
	material.set_shader_parameter("sea_clear", SEA_CLEAR)
	material.set_shader_parameter("inland_from", INLAND_FROM)
	material.set_shader_parameter("cell", terrain.projection.cell_size)
	for direction: String in DIRECTIONS:
		if keys.has(direction):
			found.append(direction)
	# 刚性铺法：整张图只用一张、只平移。方位取规则陆地相对画面的方向，岸线位置取画面里岸线的中位数。
	# 只载入挑中的那张，其余几张不进显存。
	var window: Rect2 = focus if focus.has_area() else terrain.region
	window = window.grow(terrain.projection.cell_size * 2.0)
	chosen = (
		preferred if found.has(preferred) else pick(land_direction(terrain, signed, window), found)
	)
	coast = coast_line(terrain, signed, window, chosen)
	var chosen_key: StringName = keys[chosen]
	# RC-369：地形后台作业已按同一张图解码、取好行色（prepared）时直接用，开战那一帧不再解码大图。
	var painting: Image = null
	var profile: Image = null
	var path: String = art.asset_path(chosen_key, &"hd2d") if art != null else ""
	if not path.is_empty() and prepared.get("path", "") == path:
		var ready_painting: Variant = prepared.get("painting")
		var ready_profile: Variant = prepared.get("profile")
		if ready_painting is Image and ready_profile is Image:
			painting = ready_painting
			profile = ready_profile
	if painting == null or profile == null:
		var decoded_at: int = FrameLog.begin()
		painting = art.load_image(chosen_key, &"hd2d") if art != null else null
		if painting == null:
			return
		profile = row_profile(painting, DIRECTIONS.find(chosen))
		FrameLog.lap(&"battle_coast_decode", decoded_at)
	material.set_shader_parameter("sand_color", SAND.get(biome, SAND["mediterranean"]))
	material.set_shader_parameter("row_tex", ImageTexture.create_from_image(profile))
	var textured_at: int = FrameLog.begin()
	var texture: ImageTexture = to_texture(painting)
	FrameLog.lap(&"battle_coast_texture", textured_at)
	compressed = texture.get_format() == Image.FORMAT_DXT1
	variant_used = used[chosen]
	material.set_shader_parameter("paint_" + chosen, texture)
	material.set_shader_parameter("has_" + chosen, true)
	material.set_shader_parameter("direction", DIRECTIONS.find(chosen))
	material.set_shader_parameter("coast_line", coast)
	shore_fade_cells = shore_fade(shore_start_of(art, chosen_key))
	material.set_shader_parameter("shore_fade", shore_fade_cells)
	material.set_shader_parameter("fade_to", Hd2dSceneDesc.number(edge, "edge_fade", EDGE_FADE))
	material.set_shader_parameter("foam", Hd2dSceneDesc.number(edge, "edge_foam", EDGE_FOAM))
	var plane: MeshInstance3D = MeshInstance3D.new()
	plane.name = "Painting"
	var mesh: PlaneMesh = PlaneMesh.new()
	mesh.size = terrain.region.size
	# 细分到每格约两段：海上部分在顶点着色器里压到贴水面（不挡船）。
	var cells: Vector2 = terrain.region.size / terrain.projection.cell_size
	mesh.subdivide_width = ceili(cells.x * 2.0)
	mesh.subdivide_depth = ceili(cells.y * 2.0)
	plane.mesh = mesh
	material.set_shader_parameter("sea_drop", BattleTerrain.PAINTED_LAND + LIFT)
	_terrain = terrain
	_material = material
	# 半透明排序：先画绘制图，选中圈、浪花等再叠在上面。
	material.render_priority = -1
	plane.material_override = material
	plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.position = Vector3(
		terrain.region.get_center().x,
		BattleTerrain.PAINTED_LAND + LIFT,
		terrain.region.get_center().y
	)
	add_child(plane)
	painted = true


## 画的浅海铺在规则海上的部分随浪起伏：每帧取海面浪涌参数（同选中圈）。
func _process(_delta: float) -> void:
	if _material == null or not is_instance_valid(_terrain):
		return
	var waves: Dictionary = _terrain.wave_uniforms()
	for key: String in waves:
		_material.set_shader_parameter(key, waves[key])


## 无头检查（用户 2026-10-24：船不能进到贴图的过渡带）：每个规则海格的格心与六条边的中点，按着色器同样的
## 取法算岸线距离，超过 SEA_CLEAR（绘制图有任何显示）的点数。应为 0。
static func sea_leaks(
	terrain: BattleTerrain, signed: Image, hex: Image, classes: PackedByteArray
) -> int:
	var leaks: int = 0
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			if classes[y * BattleMap.WIDTH + x] != CombatService.TerrainClass.WATER:
				continue
			var cell: Vector2i = Vector2i(x, y)
			var points: Array[Vector2] = [terrain.projection.center_2d(cell)]
			var corners: PackedVector3Array = terrain.projection.corners(cell)
			for index: int in corners.size():
				var a: Vector3 = corners[index]
				var b: Vector3 = corners[(index + 1) % corners.size()]
				points.append(Vector2(a.x + b.x, a.z + b.z) * 0.5)
			for point: Vector2 in points:
				if reach(terrain, signed, hex, point) > SEA_CLEAR:
					leaks += 1
	return leaks


## 着色器 reach() 的同一算法：平滑离岸距离与“到规则海格距离减收边”取小（线性取样，像素中心对齐）。
static func reach(terrain: BattleTerrain, signed: Image, hex: Image, point: Vector2) -> float:
	var uv: Vector2 = (point - terrain.region.position) / terrain.region.size
	var value: float = _bilinear(signed, uv)
	if hex != null:
		value = minf(value, _bilinear(hex, uv) - BattleTerrain.PAINT_INSET)
	return value


static func _bilinear(image: Image, uv: Vector2) -> float:
	var size: Vector2 = Vector2(image.get_width(), image.get_height())
	var at: Vector2 = uv * size - Vector2(0.5, 0.5)
	var base: Vector2i = Vector2i(floori(at.x), floori(at.y))
	var t: Vector2 = at - Vector2(base)
	var values: Array[float] = []
	for offset: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var pixel: Vector2i = (base + offset).clamp(Vector2i.ZERO, Vector2i(size) - Vector2i.ONE)
		values.append(image.get_pixelv(pixel).r)
	return lerpf(lerpf(values[0], values[1], t.x), lerpf(values[2], values[3], t.x), t.y)


## 陆地相对画面的方向（世界 xz，北为 -z）：window 内陆地样本与海样本重心之差。
static func land_direction(terrain: BattleTerrain, signed: Image, window: Rect2) -> Vector2:
	var size: Vector2i = Vector2i(signed.get_width(), signed.get_height())
	var step: Vector2 = terrain.region.size / Vector2(size)
	var land: Vector2 = Vector2.ZERO
	var sea: Vector2 = Vector2.ZERO
	var land_n: int = 0
	var sea_n: int = 0
	for y: int in size.y:
		for x: int in size.x:
			var point: Vector2 = (
				terrain.region.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * step
			)
			if not window.has_point(point):
				continue
			if signed.get_pixel(x, y).r > 0.0:
				land += point
				land_n += 1
			else:
				sea += point
				sea_n += 1
	if land_n == 0 or sea_n == 0:
		return Vector2.RIGHT
	return (land / land_n - sea / sea_n).normalized()


## RC-308：着色器 fold_inland 的同一算法（离岸格数，正向内陆）。东西图画布往内陆到 12.9 格、南北图到 12.4 格，
## 更远的陆地在 [INLAND_FROM, 上限] 里来回镜像取图，不再夹到画布边缘一列拉成条纹。
static func fold_inland(a: float, direction: String) -> float:
	var inland_to: float = 12.9 if direction in ["east", "west"] else 12.4
	if a <= inland_to:
		return a
	var span: float = maxf(inland_to - INLAND_FROM, 0.5)
	var folded: float = fposmod(a - INLAND_FROM, 2.0 * span)
	return INLAND_FROM + span - absf(folded - span)


## RC-308（RCW-0217）：陆地在挑中岸线上没有断开（或整块在海那一侧）时，改用内陆平铺的权重（同着色器）。
## a 为按挑中岸线算的离岸格数（正向内陆），d 为规则岸线距离（陆上为正）。挑中岸线附近 a 与 d 相当，权重为 0。
static func behind_weight(a: float, d: float, shift: float = 0.5) -> float:
	var fade: float = 1.0 - smoothstep(INLAND_FROM, INLAND_FROM + 1.0, a)
	return smoothstep(0.4, 0.8, d + shift - a) * fade


## 内陆平铺的取图格数：[TILE_FROM, TILE_FROM + INLAND_TILE) 内正向循环，不镜像。
static func inland_tile(a: float) -> float:
	return fposmod(a - INLAND_FROM, INLAND_TILE) + TILE_FROM


## 规则岸线与挑中岸线错开时改走颜色淡入淡出的权重（同着色器 apart）：相符处为 0，照原样取图。
## same 为 1 表示这段岸与挑中岸线同向：参差一格以内照原样。
static func side_weight(a: float, d: float, same: float, shift: float = 0.5) -> float:
	return smoothstep(lerpf(0.4, 0.9, same), lerpf(0.9, 1.3, same), absf(d + shift - a))


## RC-424：错开处从沙边回到内陆图的权重（同着色器 rim，不含噪声）：只留约 0.2 格细沙边，内陆图画到边上。
## 阈值不随朝向变（拐点两条边连续，不出尖）。
static func side_rim(d: float, shift: float = 0.5) -> float:
	return smoothstep(0.35, 0.55, d + shift)


## RC-419（第三轮）：与挑中岸线同向（same）、规则岸线比挑中岸线更靠海的直岸，按规则岸线距离取完整过渡带的权重
## （同着色器 keep）。a、d 同 behind_weight。
static func behind_keep(a: float, d: float, same: float, shift: float = 0.5) -> float:
	return same * smoothstep(0.4, 0.8, d + shift - a)


## 错开处回到内陆图的权重（同着色器 rim，不含噪声）：keep 为 0 时同 side_rim（细沙边），为 1 时规则岸线内
## 0.6～1.2 格才回到内陆图。
static func shore_rim(d: float, keep: float, shift: float = 0.5) -> float:
	return lerpf(side_rim(d, shift), smoothstep(1.1, 1.7, d + shift), keep)


## RC-450：岸图的岸边特征起点（格，正向内陆）。读与图同目录的 manifest.json（随包发布）里该图的 shore_start_cells，
## 由 tools/hd2d/coast_shore_start.py 量取，只有对齐线外没画浅水渐变的图才记；没有记录时为 -INF。
static func shore_start_of(art: ArtResolver, key: StringName) -> float:
	if art == null:
		return -INF
	var path: String = art.asset_path(key, &"hd2d")
	if path.is_empty():
		return -INF
	var parsed: Variant = JSON.parse_string(
		PackFiles.read_text(path.get_base_dir().path_join("manifest.json"))
	)
	if not parsed is Dictionary:
		return -INF
	var doc: Dictionary = parsed
	var listed: Variant = doc.get("assets", {})
	if not listed is Dictionary:
		return -INF
	var assets: Dictionary = listed
	for raw: Variant in assets.values():
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		if str(row.get("id", "")) == String(key):
			return Hd2dSceneDesc.number(row, "shore_start_cells", -INF)
	return -INF


## RC-450：海侧淡入加宽量 = clamp(起点 − 余量, 0, 上限)：淡入终点不越过礁石、崖脚的起点（淡入不吃特征）。
## 着色器淡入段之后按规则距离取图 rule = d − 0.2，起点 start 落在规则距离 start + 0.2 处，原淡入终点 fade_to 为 0.3。
static func shore_fade(start: float) -> float:
	if is_inf(start):
		return 0.0
	return clampf(start - SHORE_FADE_MARGIN, 0.0, SHORE_FADE_MAX)


## 按陆地方向挑一张：取与方向最接近的、已找到的那张。
static func pick(direction: Vector2, available: Array[String]) -> String:
	var axes: Dictionary = {
		"east": Vector2.RIGHT, "west": Vector2.LEFT, "north": Vector2.UP, "south": Vector2.DOWN
	}
	var best: String = available[0] if not available.is_empty() else "east"
	var score: float = -INF
	for key: String in available:
		var axis: Vector2 = axes[key]
		var value: float = axis.dot(direction)
		if value > score:
			score = value
			best = key
	return best


## 画面里岸线位置的中位数（格）：东图逐行从西往东找第一个陆地样本，其余同理。
static func coast_line(
	terrain: BattleTerrain, signed: Image, window: Rect2, direction: String
) -> float:
	var size: Vector2i = Vector2i(signed.get_width(), signed.get_height())
	var step: Vector2 = terrain.region.size / Vector2(size)
	var cell: float = terrain.projection.cell_size
	var hits: Array[float] = []
	var vertical: bool = direction == "east" or direction == "west"
	var lines: int = size.y if vertical else size.x
	var span: int = size.x if vertical else size.y
	for line: int in lines:
		var previous: float = -INF
		for index: int in span:
			var walk: int = index if direction in ["east", "south"] else span - 1 - index
			var pixel: Vector2i = Vector2i(walk, line) if vertical else Vector2i(line, walk)
			var point: Vector2 = (
				terrain.region.position + (Vector2(pixel) + Vector2(0.5, 0.5)) * step
			)
			if not window.has_point(point):
				continue
			var value: float = signed.get_pixelv(pixel).r
			if previous <= 0.0 and value > 0.0 and previous > -INF:
				# 线性插到 0 的位置。
				var t: float = -previous / (value - previous)
				var axis: float = point.x if vertical else point.y
				var back: float = step.x if vertical else step.y
				var towards: float = 1.0 if direction in ["east", "south"] else -1.0
				hits.append((axis - towards * back * (1.0 - t)) / cell)
				break
			previous = value
	if hits.is_empty():
		var middle: Vector2 = window.get_center() / cell
		return middle.x if vertical else middle.y
	hits.sort()
	return hits[hits.size() >> 1]


## 四个方位的权重：normal 为指向内陆的岸线法线（世界 xz，北为 -z），取正分量平方后归一。
## 刚性铺法不混合方位，这里留给以后补斜向图时用。
static func weights(normal: Vector2) -> Dictionary:
	var raw: Dictionary = {
		"east": maxf(normal.x, 0.0),
		"west": maxf(-normal.x, 0.0),
		"north": maxf(-normal.y, 0.0),
		"south": maxf(normal.y, 0.0),
	}
	var total: float = 0.0
	for key: String in raw:
		var value: float = raw[key]
		raw[key] = value * value
		total += value * value
	if total > 0.0:
		for key: String in raw:
			var value: float = raw[key]
			raw[key] = value / total
	return raw


## 先只查哪些方位有图（不解码、不进显存）：本地貌有任一方位就用本地貌，否则退回地中海。
## 返回 biome（用上的地貌）、keys（方位 → 美术键）、used（方位 → 用上的变体）。
static func pick_keys(art: ArtResolver, region_key: StringName, wanted: int) -> Dictionary:
	var biome_name: String = BIOMES.get(String(region_key), FALLBACK_BIOME)
	var keys: Dictionary = {}
	var used: Dictionary = {}
	for candidate: String in [biome_name, FALLBACK_BIOME]:
		for direction: String in DIRECTIONS:
			if keys.has(direction):
				continue
			for index: int in variant_order(wanted):
				var key: StringName = key_of(candidate, direction, index)
				if art != null and not art.asset_path(key, &"hd2d").is_empty():
					keys[direction] = key
					used[direction] = index
					break
		if not keys.is_empty():
			biome_name = candidate
			break
	return {"biome": biome_name, "keys": keys, "used": used}


## 主线程：建图前按陆地方位预先定下要用的那张图的文件路径（build 时 preferred 有图就一定用它）；没有图返回空。
static func expected_path(
	art: ArtResolver, region_key: StringName, wanted: int, direction: String
) -> String:
	var keys: Dictionary = pick_keys(art, region_key, wanted)["keys"]
	if not keys.has(direction):
		return ""
	var key: StringName = keys[direction]
	return art.asset_path(key, &"hd2d")


## 后台线程（RC-369）：读出并解码绘制图、取侧岸行色。只读文件字节、只做 Image 运算，不建节点、不碰显卡、
## 不载入资源，也不调需要主线程配合的同步接口。失败返回空字典，build 时照旧在主线程载入。
## 夜跑 12-10 崩溃（工作线程 GDScript 虚拟机取到坏字节码，当时主线程正在 ArtResolver 里载 glb）后止血：
## 这里只认 PNG、直接用引擎解码，不调 ArtResolver.decode_image，工作线程里不执行 ArtResolver 的脚本代码。
## 不是 PNG（比如将来误把岸图转成 WebP）就报错、返回空，由 build 在主线程照旧载入。
static func prepare(path: String, direction: String) -> Dictionary:
	if path.is_empty() or not DIRECTIONS.has(direction):
		return {}
	var bytes: PackedByteArray = PackFiles.read_bytes(path)
	if bytes.is_empty():
		return {}
	if bytes.slice(0, PNG_MAGIC.size()) != PNG_MAGIC:
		push_error("海岸绘制图不是 PNG，后台不解码，改由主线程载入：" + path)
		return {}
	var painting: Image = Image.new()
	if painting.load_png_from_buffer(bytes) != OK:
		return {}
	return {
		"path": path,
		"painting": painting,
		"profile": row_profile(painting, DIRECTIONS.find(direction)),
	}


## 这个文化区、这个方位有没有绘制图（本地貌或退回地貌，任一变体）。只查文件，不解码。
static func available(art: ArtResolver, region_key: StringName, direction: String) -> bool:
	if art == null:
		return false
	for candidate: String in [BIOMES.get(String(region_key), FALLBACK_BIOME), FALLBACK_BIOME]:
		for index: int in variant_order(1):
			if not art.asset_path(key_of(candidate, direction, index), &"hd2d").is_empty():
				return true
	return false


## 海战地点（战场所在世界格）→ 变体（1–VARIANTS）。只由坐标做整数散列，同一地点每次相同；
## 不用、也不消耗规则随机流。
static func variant_for(world_cell: Vector2i) -> int:
	var h: int = (world_cell.x * 73856093) ^ (world_cell.y * 19349663)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return 1 + posmod(h, VARIANTS)


## 取图顺序：想要的变体 → v1 → 不带编号的旧图（0）；都缺时调用方退回程序地形。
static func variant_order(wanted: int) -> Array[int]:
	var order: Array[int] = []
	if wanted > 1:
		order.append(wanted)
	order.append(1)
	order.append(0)
	return order


## 变体的美术键：hd2d:battle:coast:{地貌}:{方位}:v{n}；index 为 0 时是不带编号的旧键（当作 v1）。
static func key_of(set_name: String, direction: String, index: int) -> StringName:
	if index <= 0:
		return StringName("hd2d:battle:coast:%s:%s" % [set_name, direction])
	return StringName("hd2d:battle:coast:%s:%s:v%d" % [set_name, direction, index])


## 按规则地形类别算陆地相对 window（世界 xz）的方位，在主线程建图前用（选图、判断要不要退回程序地形）。
static func direction_of(
	classes: PackedByteArray, projection: BattleHexProjection, window: Rect2
) -> String:
	var land: Vector2 = Vector2.ZERO
	var sea: Vector2 = Vector2.ZERO
	var land_n: int = 0
	var sea_n: int = 0
	for y: int in BattleMap.HEIGHT:
		for x: int in BattleMap.WIDTH:
			var point: Vector2 = projection.center_2d(Vector2i(x, y))
			if window.has_area() and not window.has_point(point):
				continue
			if classes[y * BattleMap.WIDTH + x] == CombatService.TerrainClass.WATER:
				sea += point
				sea_n += 1
			else:
				land += point
				land_n += 1
	if land_n == 0 or sea_n == 0:
		return "east"
	return pick((land / land_n - sea / sea_n).normalized(), DIRECTIONS)


## 载入挑中的那张（线 6 10-25 显存：2048² 未压缩占 16 MiB）：图里只用颜色，去掉透明通道；显卡支持 S3TC 时
## 运行时压成 BC1，分辨率不变、显存降到 1/8。无头运行、Compatibility 渲染器（没有 RenderingDevice）或显卡
## 不支持时用未压缩原图。导出模板没有 BC 压缩函数，调 compress() 必报 ERROR 且图不变（RC-368），也直接用原图。
## 贴图不进解析器缓存，地形释放时随材质放掉。
## 手机档以后改 ASTC（先做桌面版）。
## 岸图每一行（按离岸格数 -2～2）沿岸的平均色，ROW_STEPS × 1：侧岸的沙滩过渡用，没有沿岸纹理可拉。
static func row_profile(image: Image, direction: int) -> Image:
	var vertical: bool = direction >= 2
	var strip: Image = image
	if vertical:
		strip = image.get_region(Rect2i(0, 0, image.get_width(), image.get_height()))
		strip.rotate_90(CLOCKWISE)
	var scale: float = 72.0 if vertical else 128.0
	# 旋转后北、南图的行变成列：第 y 行落在 x = 高 - 1 - y。
	var zero: float = [384.0, 1664.0, 900.0, 124.0][direction]
	if vertical:
		zero = image.get_height() - 1.0 - zero
	var inland: float = 1.0 if direction == 0 or direction == 2 else -1.0
	var left: int = int(zero - 2.0 * scale)
	var width: int = int(4.0 * scale)
	var rows: Image = strip.get_region(Rect2i(left, 0, width, strip.get_height()))
	rows.convert(Image.FORMAT_RGB8)
	var height: int = rows.get_height()
	while height > 1:
		height = maxi(height / 2, 1)
		rows.resize(width, height, Image.INTERPOLATE_BILINEAR)
	rows.resize(ROW_STEPS, 1, Image.INTERPOLATE_BILINEAR)
	if inland < 0.0:
		rows.flip_x()
	return rows


static func paint_texture(art: ArtResolver, key: StringName) -> ImageTexture:
	var image: Image = art.load_image(key, &"hd2d") if art != null else null
	return to_texture(image) if image != null else null


static func to_texture(image: Image) -> ImageTexture:
	if compressible():
		image.convert(Image.FORMAT_RGB8)
		image.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	return ImageTexture.create_from_image(image)


static func compressible() -> bool:
	return can_compress(
		OS.has_feature("template"),
		BattleFxParticles.headless(),
		RenderingServer.get_rendering_device() != null,
		RenderingServer.has_os_feature("s3tc")
	)


## 能不能在运行时压 BC1：导出包（template）一律不压（RC-368）。
static func can_compress(template: bool, headless: bool, has_device: bool, s3tc: bool) -> bool:
	return not template and not headless and has_device and s3tc
