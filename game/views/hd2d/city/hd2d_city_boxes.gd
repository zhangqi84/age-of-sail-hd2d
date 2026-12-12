# 分户没接管的格立成的盒体（原版墙格、屋面格）：按 16×16 分块、类别、高度成组，每组一个 MultiMesh（从
# Hd2dCityGeometry 拆出）。分户规则开了 leftover_match 时，紧贴某户的留存格（Hd2dCityLeftoverBoxes.owners）
# 改用那户的墙面材质，顶面用那户的屋面材质（hd2d-city.md 9.28，新大陆：门旁的白墙红瓦方柱和房子不是一种样式）。
class_name Hd2dCityBoxes
extends RefCounted

## 往外沿用材质只进这么高以上的留存格（米）：码头、岸沿等矮格不刷成户墙。
const SPREAD_MIN_HEIGHT: float = 2.0
const STEPS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]


## 本城要换材质的留存格 → 所贴的户；分户规则没开 leftover_match 时为空。
## 北欧、南欧、伊斯兰（hd2d-city.md 9.42，用户 2026-12-05）另有两条：leftover_same_skip 为真时，所贴户的墙面
## 贴图和这格原来的通用墙面是同一张的格整格不换（阿姆斯特丹木筋户旁的残列只换顶面，红瓦平顶反而显眼）；
## leftover_spread 给步数时，不贴任何户的高留存格离已换的格不超过这么多步（四邻相连）就沿用最近那格的户，
## 更远的成片大块（城墙、王宫）不动（里斯本门洞中间那列）。
static func owners(geometry: Hd2dCityGeometry) -> Dictionary:
	var spec: Dictionary = geometry.houses.spec
	if not Hd2dSceneDesc.flag(spec, "leftover_match", false):
		return {}
	var found: Dictionary = Hd2dCityLeftoverBoxes.owners(geometry)
	var skipped: Dictionary = {}
	# leftover_strip_only（RC-455，主导 12-07）：只换“民居之间一格宽的窄墙”——墙类、SPREAD_MIN_HEIGHT 以上、所在的
	# 高墙留存片宽或深只有 1 格。屋顶类、码头类等非墙格，矮盒，成片的墙一律保持原材质，被跳过的格也不往外沿用。
	if Hd2dSceneDesc.flag(spec, "leftover_strip_only", false):
		var loose: bool = Hd2dSceneDesc.flag(spec, "leftover_freestanding", false)
		for cell: Vector2i in found.keys():
			if (
				not _strip(geometry, cell)
				or not (loose or _embedded(geometry, cell))
				or _joined(geometry, cell)
			):
				found.erase(cell)
				skipped[cell] = true
	if Hd2dSceneDesc.flag(spec, "leftover_same_skip", false):
		for cell: Vector2i in found.keys():
			var house: Hd2dCityHouses.House = found[cell]
			var own: Texture2D = geometry.art_texture("mat", geometry.art_key(cell, "material"))
			if own != null and own == geometry.art_texture("mat", house.wall_key):
				found.erase(cell)
				skipped[cell] = true
	var limit: int = int(Hd2dSceneDesc.number(spec, "leftover_spread", 0))
	if limit > 0:
		_spread(geometry, found, skipped, limit)
	return found


## 格是不是一格宽的高窄墙：墙类、不低于 SPREAD_MIN_HEIGHT，且与它四邻相连的同类高墙留存格（不归户）合起来，
## 外框的宽或深为 1 格。
static func _strip(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	if not _tall_wall(geometry, cell):
		return false
	var low: Vector2i = cell
	var high: Vector2i = cell
	var seen: Dictionary = {cell: true}
	var queue: Array[Vector2i] = [cell]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		low = Vector2i(mini(low.x, at.x), mini(low.y, at.y))
		high = Vector2i(maxi(high.x, at.x), maxi(high.y, at.y))
		for step: Vector2i in STEPS:
			var next: Vector2i = at + step
			if not seen.has(next) and _tall_wall(geometry, next):
				seen[next] = true
				queue.append(next)
	return mini(high.x - low.x, high.y - low.y) == 0


## 窄墙是不是嵌在别的实心体之间（主导 12-07 定甲）：东西两侧都贴实心格（户、盒、王宫），或南北两侧都贴，或四邻里
## 至少三面贴实心格。南欧“北贴户、三面是路”的独立高柱换成户墙反而更扎眼，不换；北欧（leftover_freestanding）的
## 砖墙、木筋户旁的独立窄墙换后能融进去，照换。
static func _embedded(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	var held: Array[bool] = []
	for step: Vector2i in STEPS:
		held.append(_held(geometry, cell + step))
	var count: int = held.count(true)
	return (held[0] and held[1]) or (held[2] and held[3]) or count >= 3


## 窄墙的顶面是不是与相邻留存盒连成一条（主导 12-07：港 3 (50,16) 只换顶面，一条小瓦屋面被切成大瓦、小瓦两截，
## 多出一道接缝）：四邻里有不归户的留存盒，与这格同高、顶面同一张贴图时，整格不换。
static func _joined(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	var top: String = geometry.art_key(cell, "top")
	for step: Vector2i in STEPS:
		var next: Vector2i = cell + step
		if not _held(geometry, next) or geometry.houses.covers(next):
			continue
		if (
			is_equal_approx(geometry.height(next), geometry.height(cell))
			and geometry.art_key(next, "top") == top
		):
			return true
	return false


static func _held(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	return bounds.has_point(cell) and geometry.is_solid(cell)


static func _tall_wall(geometry: Hd2dCityGeometry, cell: Vector2i) -> bool:
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	return (
		bounds.has_point(cell)
		and geometry.is_solid(cell)
		and not geometry.houses.covers(cell)
		and geometry.has_table()
		and geometry.category(cell) == "wall"
		and geometry.height(cell) >= SPREAD_MIN_HEIGHT
	)


## 从已换的格按四邻往外走 limit 步，沿用来路那格的户；只走分户没接管、立盒体、不低于 SPREAD_MIN_HEIGHT、
## 没被同贴图规则跳过的格。每层按格序推进，结果不依赖字典顺序。
static func _spread(
	geometry: Hd2dCityGeometry, found: Dictionary, skipped: Dictionary, limit: int
) -> void:
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	var layer: Array[Vector2i] = []
	for cell: Vector2i in found.keys():
		layer.append(cell)
	for step: int in limit:
		layer.sort_custom(_before)
		var next: Array[Vector2i] = []
		for cell: Vector2i in layer:
			for offset: Vector2i in STEPS:
				var target: Vector2i = cell + offset
				if found.has(target) or skipped.has(target) or not bounds.has_point(target):
					continue
				if geometry.houses.covers(target) or not geometry.is_solid(target):
					continue
				if geometry.height(target) < SPREAD_MIN_HEIGHT:
					continue
				found[target] = found[cell]
				next.append(target)
		layer = next


static func _before(a: Vector2i, b: Vector2i) -> bool:
	return a.y < b.y or (a.y == b.y and a.x < b.x)


## 盒体格的成组键：分块|类别|高度|所贴户的墙面+屋面（不换材质时为空）。
static func key(geometry: Hd2dCityGeometry, cell: Vector2i, owners: Dictionary) -> String:
	var look: String = ""
	if owners.has(cell):
		var house: Hd2dCityHouses.House = owners[cell]
		look = "%s+%s" % [house.wall_key, house.roof_key]
	return (
		"%d_%d|%s|%.2f|%s"
		% [
			cell.x / Hd2dCityGeometry.CHUNK_CELLS,
			cell.y / Hd2dCityGeometry.CHUNK_CELLS,
			geometry.category(cell) if geometry.has_table() else "",
			geometry.height(cell),
			look
		]
	)


## 每组一个 MultiMesh，挂进所在分块。
static func build(
	geometry: Hd2dCityGeometry,
	root: Node3D,
	chunks: Dictionary,
	groups: Dictionary,
	owners: Dictionary
) -> void:
	var size_m: float = geometry.cell_size
	# 改木栅的矮围墙格（Hd2dCityLowFence）不立方块。
	var low: Dictionary = Hd2dCityLowFence.cells(geometry)
	for group: String in groups:
		var cells: Array = groups[group]
		var first: Vector2i = cells[0]
		if low.has(first):
			continue
		# box_mats 里写了 hide 的类别不画（日本 B：模型户门前原版门格下半截，换模型后露成一摊白斑）。
		if Hd2dSceneDesc.flag(model_look(geometry, geometry.category(first)), "hide", false):
			continue
		var size: Vector3 = Vector3(size_m, geometry.height(first), size_m)
		var transforms: Array[Transform3D] = []
		for cell: Vector2i in cells:
			var center: Vector3 = Hd2dPicker.square_center(cell, size_m, size.y * 0.5)
			transforms.append(Transform3D(Basis.IDENTITY, center))
		var color: Color = (
			Hd2dCityGeometry.FALLBACK_BOX
			if not geometry.has_table()
			else geometry.colors.get(geometry.category(first), Hd2dCityGeometry.UNKNOWN_COLOR)
		)
		var surface: Texture2D = geometry.art_texture("mat", geometry.art_key(first, "material"))
		var top: Texture2D = geometry.art_texture("mat", geometry.art_key(first, "top"))
		if owners.has(first):
			var house: Hd2dCityHouses.House = owners[first]
			var wall: Texture2D = geometry.art_texture("mat", house.wall_key)
			var roof: Texture2D = geometry.art_texture("mat", house.roof_key)
			surface = wall if wall != null else surface
			top = roof if roof != null else top
		var look: Dictionary = model_look(geometry, geometry.category(first))
		if not look.is_empty():
			var side: Texture2D = geometry.art_texture(
				"mat", Hd2dSceneDesc.text(look, "material", "")
			)
			var cap: Texture2D = geometry.art_texture("mat", Hd2dSceneDesc.text(look, "top", ""))
			surface = side if side != null else surface
			top = cap if cap != null else top
		var node: MultiMeshInstance3D = Hd2dPlaceholder.boxes(transforms, color, size)
		var fade: bool = size.y >= Hd2dCityGeometry.FADE_MIN_HEIGHT
		if surface != null or fade:
			node.material_override = geometry._surface_material(color, surface, fade, false, top)
		var parts: PackedStringArray = group.split("|")
		node.name = "Boxes_%s_%s" % [parts[1], parts[2].replace(".", "_")]
		if not parts[3].is_empty():
			# 同一分块里同类同高、换了材质的组另起名，免得重名被引擎改成 @ 开头的名字。
			node.name += "_" + parts[3].replace("+", "_")
		geometry._chunk(root, chunks, parts[0]).add_child(node)


## 本图换了外部房屋模型、模型段写了 box_mats 时，残留盒体（挂在模型户旁的残列、原版矮围墙等）按类别改用的
## 材质键 {material, top}（日本 B，主导 2026-12-08：残列不再回退成图块组的灰瓦白墙，矮围墙顶不再是草）。
## 模型段没生效（requires 缺件）时为空表，画面同未配置。
static func model_look(geometry: Hd2dCityGeometry, kind: String) -> Dictionary:
	if geometry.houses == null:
		return {}
	var models: Dictionary = Hd2dSceneDesc.section(geometry.houses.spec, "models")
	if not Hd2dSceneDesc.flag(models, "enabled", false):
		return {}
	return Hd2dSceneDesc.section(Hd2dSceneDesc.section(models, "box_mats"), kind)
