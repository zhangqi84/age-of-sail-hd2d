# RC-457 后四港王宫部件（docs/art/hd2d-city-palace-castle.md 第 8 节，主导 2026-12-06 开工）：
# 里斯本河岸宫（参照 Dirk Stoop 1662 年画、震前油画）的底层拱廊、方窗、四坡瓦顶、穹顶塔楼；
# 塞维利亚王宫（参照狮子门、外墙方塔、狩猎庭院佩德罗一世宫立面）的尖顶雉堞、红灰泥门墙、门前橙树花园。
# 几何都并进 Hd2dCityCastle 的批次（kit），材质由它统一给。
class_name Hd2dCityPalaceParts
extends RefCounted

## 拱廊：开间、高（米）、廊道进深（米）。拱肩（墩上墙板）厚、拱弧竖条数。
const ARCADE: Vector3 = Vector3(3.0, 3.8, 1.6)
const SPANDREL: float = 0.45
const ARCH_SLICES: int = 24
const PIER: float = 0.55
const ARCADE_BAND: float = 0.35
## 拱券外圈（券边）宽、凸出墙面（米），让每个拱在顺光、逆光下都读得出完整半圆。
const ARCHIVOLT: Vector2 = Vector2(0.2, 0.06)
## 一段拱廊至少这么宽（米）才排拱，不够的那段封成实墙。
const ARCADE_MIN: float = 2.4
## 圆弧楔块段数（半圆）与楔块往外伸的长度（米）。
const ARCH_RING: int = 32
const ARCH_WEDGE: float = 0.4
## 墙角石往侧面包进的深度（米）：翼楼比相邻门楼、宫体凸出时，侧墙那一窄条也是石头，不露出灰泥细线（主导 r9）。
const CORNER_WRAP: float = 1.2
## 拱廊后墙贴图：横向一张的宽（米）、下沿墙裙高（米）。方窗贴图里窗形的高（米，122 像素）。
const LOGGIA_TILE: float = 2.0
## 拱廊后墙在廊道阴影里，贴图再压暗一档。
const LOGGIA_TINT: Color = Color(0.56, 0.54, 0.52)
const LOGGIA_SKIRT: float = 0.4
const WINDOW_ART_HEIGHT: float = 122.0 / 64.0
## 方窗：玻璃宽高（米）、石框宽（米）。
const SQUARE_WINDOW: Vector2 = Vector2(1.0, 1.6)
const WINDOW_FRAME: float = 0.16
## 四坡顶出檐（米）。
const EAVE: float = 0.35
## 穹顶上的灯笼亭：半径、高（米），亭顶小尖顶高（米）。
const LANTERN: Vector3 = Vector3(0.8, 1.8, 0.9)
## 尖顶雉堞的四棱锥顶高（米）。
const TIP: float = 0.42
## 花园：围墙高、厚（米），绿篱宽、高（米），橙树干半径、高（米），树冠半径（米），果子半径（米）。
const GARDEN_WALL: Vector2 = Vector2(1.6, 0.5)
const HEDGE: Vector2 = Vector2(0.5, 0.7)
const TRUNK: Vector2 = Vector2(0.12, 1.2)
const CROWN: float = 0.95
const FRUIT: float = 0.1
## 条石横带：间距、带高（米）。柏树树冠缩放（瘦高）。
const STRIPE: Vector2 = Vector2(0.9, 0.42)
const CYPRESS: Vector3 = Vector3(0.55, 2.4, 0.55)
## 花园中心水池：池沿半径、高（米）。
const BASIN: Vector2 = Vector2(1.4, 0.45)


## quiet 列的矩形 [x, z, 宽, 深] 里的所有格（不论实心与否；裁段里按原点平移）：王宫区不散放道具的格，如堤道两侧
## 原版脚下判定站不上的草边（RC-457 里斯本、塞维利亚，第 2 轮堤道上冒出陶罐木桶）。
static func quiet(geometry: Hd2dCityGeometry, spec: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	var origin: Vector2i = Hd2dCityCastle._origin(geometry)
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	for rect: Rect2i in Hd2dCityCastle._rects(Hd2dCityCastle.rules(spec), "quiet"):
		for z: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				var cell: Vector2i = Vector2i(x, z) - origin
				if bounds.has_point(cell):
					found[cell] = true
	return found


## 宫前石板（aprons 列的矩形，原版格）：里斯本宫前一格宽的土边铺成石板，只是一层 3 厘米的面，走格不变。
static func aprons(kit: Dictionary, castle: Dictionary, size: float) -> void:
	for rect: Rect2i in Hd2dCityCastle._rects(castle, "aprons"):
		var slab: Rect2 = Hd2dCityCastle._meters(rect, size)
		Hd2dCityCastle._box(
			Hd2dCityCastle._b(kit, "apron"),
			Vector3(slab.get_center().x, 0.015, slab.get_center().y),
			Vector3(slab.size.x, 0.03, slab.size.y)
		)


## 只在这些批次里有几何时才取贴图（没用到的不去查，不记成本区缺图：伊斯坦布尔没有 prop_leaf 等）。
static func _used(
	geometry: Hd2dCityGeometry, kit: Dictionary, parts: Array[String], key: String
) -> Texture2D:
	if key == "prop_leaf" and not str(kit.get("leaf_from", "")).is_empty():
		return null
	for part: String in parts:
		if not Hd2dCityCastle._b(kit, part).is_empty():
			return geometry.art_texture("mat", key)
	return null


## 花园与染色墙的材质：castle.paints 每项 [本区贴图名, 颜色]（塞维利亚狮子门的红灰泥、里斯本的白灰泥墙）。
static func materials(
	geometry: Hd2dCityGeometry,
	nodes: Array[MeshInstance3D],
	kit: Dictionary,
	paints: Dictionary,
	tile: float
) -> void:
	for name: Variant in paints:
		var raw: Variant = paints[name]
		var pair: Array = raw if raw is Array else []
		var texture: Texture2D = (
			geometry.art_texture("mat", str(pair[0])) if pair.size() > 0 else null
		)
		var color: Color = Color(str(pair[1])) if pair.size() > 1 else Color.WHITE
		Hd2dCityCastle._add(
			nodes,
			kit,
			"paint_" + str(name),
			Hd2dCityCastle._stone(geometry, color, color, texture, texture, tile)
		)
	var leaf: Texture2D = _used(geometry, kit, ["leaf", "conifer"], "prop_leaf")
	# 本区没有树叶贴图时借 leaf_from（完整美术 id，伊斯坦布尔借南欧的），不记缺图。
	var borrowed: String = kit.get("leaf_from", "")
	if not borrowed.is_empty() and leaf == null:
		leaf = Hd2dCityArt.texture(geometry, StringName(borrowed))
	Hd2dCityCastle._add(
		nodes,
		kit,
		"leaf",
		Hd2dCityCastle._stone(geometry, Color("7fa36a"), Color.WHITE, leaf, leaf)
	)
	Hd2dCityCastle._add(
		nodes, kit, "fruit", Hd2dCityEspadana.material(geometry, Color("e98a1e"), null)
	)
	var stripe: Color = kit["stripe_color"]
	Hd2dCityCastle._add(
		nodes, kit, "stripe", Hd2dCityCastle._stone(geometry, stripe, stripe, null, null)
	)
	Hd2dCityCastle._add(
		nodes,
		kit,
		"conifer",
		Hd2dCityCastle._stone(geometry, Color("4f6b45"), Color.WHITE, leaf, leaf)
	)
	var textures: Dictionary = kit["decal_tex"]
	for key: Variant in textures:
		var image: Texture2D = textures[key]
		Hd2dCityCastle._add(
			nodes,
			kit,
			"decal_" + str(key),
			geometry._surface_material(Color.WHITE, image, true, true, null)
		)
	var loggia: Texture2D = kit["loggia_tex"]
	var loggia_arrays: Dictionary = kit["loggia"]
	var tint: Color = kit["loggia_tint"]
	var wall: MeshInstance3D = Hd2dCityCastle._uv_node(
		geometry, loggia_arrays, loggia, tint, LOGGIA_TILE
	)
	if wall != null:
		wall.name = "Castle_loggia"
		nodes.append(wall)
	var leaves: MeshInstance3D = Hd2dCityPalaceGate.node(geometry, kit)
	if leaves != null:
		nodes.append(leaves)
	var square: Texture2D = _used(geometry, kit, ["apron"], "ground_square")
	Hd2dCityCastle._add(
		nodes,
		kit,
		"apron",
		Hd2dCityCastle._stone(geometry, Color.WHITE, Color.WHITE, square, square)
	)
	var earth: Texture2D = _used(geometry, kit, ["garden_ground"], "ground_earth")
	Hd2dCityCastle._add(
		nodes,
		kit,
		"garden_ground",
		Hd2dCityCastle._stone(geometry, Color.WHITE, Color.WHITE, earth, earth)
	)


## 带拱廊方块的墙身（主导 12-06：拱洞要有进深）：拱廊高 high 以上整块，以下往后退 deep 米留出廊道；
## part 是墙身批次。没有拱廊段时整块。
static func body(kit: Dictionary, area: Rect2, tall: float, part: String, spec: Dictionary) -> void:
	var batch: Hd2dMeshBatch = Hd2dCityCastle._b(kit, part)
	var middle: Vector2 = area.get_center()
	if spec.is_empty():
		Hd2dCityCastle._box(
			batch, Vector3(middle.x, tall * 0.5, middle.y), Vector3(area.size.x, tall, area.size.y)
		)
		return
	var high: float = Hd2dSceneDesc.number(spec, "height", ARCADE.y)
	var deep: float = minf(Hd2dSceneDesc.number(spec, "deep", ARCADE.z), area.size.y - 0.5)
	Hd2dCityCastle._box(
		batch,
		Vector3(middle.x, (high + tall) * 0.5, middle.y),
		Vector3(area.size.x, tall - high, area.size.y)
	)
	var inner: float = area.size.y - deep
	Hd2dCityCastle._box(
		batch,
		Vector3(middle.x, high * 0.5, area.position.y + inner * 0.5),
		Vector3(area.size.x, high, inner)
	)


## 王宫段的南欧专用贴图（主导 12-06 核过的美术 art/rc457-palace-b1）：castle.window_decal（方窗）、
## castle.loggia_mat（拱廊后墙）与门楼 crest_decal（纹章匾）写了才去取，没写的城不查（不记缺图）。
## 返回给 Hd2dCityCastle 的 kit 起始项：decal_tex（键 → 贴图）、每张贴花一个批次 decal_<键>、loggia 网格数组。
static func prepare(geometry: Hd2dCityGeometry, castle: Dictionary) -> Dictionary:
	var kit: Dictionary = {
		"decal_tex": {},
		"loggia": Hd2dCityCastle._arrays(),
		"window_key": Hd2dSceneDesc.text(castle, "window_decal", ""),
		"window_all": Hd2dSceneDesc.flag(castle, "window_all", false),
		"fronts": _fronts(geometry.cell_size, castle)
	}
	var keys: Array[String] = [
		Hd2dSceneDesc.text(castle, "window_decal", ""),
		Hd2dSceneDesc.text(Hd2dSceneDesc.section(castle, "gate"), "crest_decal", "")
	]
	var textures: Dictionary = kit["decal_tex"]
	for key: String in keys:
		var image: Texture2D = null if key.is_empty() else geometry.art_texture("decal", key)
		if image != null:
			textures[key] = image
			kit["decal_" + key] = Hd2dMeshBatch.new()
	var loggia: String = Hd2dSceneDesc.text(castle, "loggia_mat", "")
	kit["loggia_tex"] = null if loggia.is_empty() else geometry.art_texture("mat", loggia)
	# loggia_tint：后墙压暗的程度（热那亚 r8：拱洞里的晒亮后墙要更暗）；不写用 LOGGIA_TINT（里斯本）。
	kit["loggia_tint"] = Color(
		Hd2dSceneDesc.text(castle, "loggia_tint", LOGGIA_TINT.to_html(false))
	)
	Hd2dCityPalaceGate.prepare(kit, geometry, castle)
	return kit


## 贴一张朝南贴花（按贴图原尺寸，每米 64 像素，图形在画布内底边居中），图形底边中点在 bottom；没有这张图时返回假。
static func decal(kit: Dictionary, key: String, bottom: Vector3) -> bool:
	var textures: Dictionary = kit["decal_tex"]
	if not textures.has(key):
		return false
	var image: Texture2D = textures[key]
	Hd2dCityCastle._decal(Hd2dCityCastle._b(kit, "decal_" + key), image, bottom)
	return true


## 拱廊后墙贴 loggia_mat（主导 12-06：只横向无缝、下沿 0.4 米墙裙）：横向每 2 米一张；竖向下沿 LOGGIA_SKIRT 米
## 对贴图下沿那一段，以上整段拉伸贴图上部，不重复出第二道墙裙。两面都出三角（朝南可见）。
static func _loggia_wall(kit: Dictionary, x0: float, x1: float, z: float, high: float) -> void:
	if not Hd2dMeshCheck.size_ok(Vector3(x1 - x0, high, 1.0), "王宫拱廊后墙贴图面"):
		return
	var arrays: Dictionary = kit["loggia"]
	var vertices: PackedVector3Array = arrays["vertices"]
	var normals: PackedVector3Array = arrays["normals"]
	var uvs: PackedVector2Array = arrays["uvs"]
	var indices: PackedInt32Array = arrays["indices"]
	var tile: float = LOGGIA_TILE
	var rows: Array[Vector2] = [
		Vector2(0.0, tile), Vector2(LOGGIA_SKIRT, tile * 0.8), Vector2(high, 0.0)
	]
	var first: int = vertices.size()
	for row: Vector2 in rows:
		for x: float in [x0, x1]:
			vertices.append(Vector3(x, row.x, z))
			normals.append(Vector3.BACK)
			uvs.append(Vector2(x, row.y))
	for band: int in 2:
		var a: int = first + band * 2
		indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 2, a + 1, a + 3]))
		indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 2, a + 3, a + 1]))


## 王宫各方块与门楼的平面（米），排拱廊时用来找被前排方块挡住的区段。
static func _fronts(size: float, castle: Dictionary) -> Array[Rect2]:
	var fronts: Array[Rect2] = []
	var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
	var items: Array = castle.get("blocks", [])
	for item: Variant in items + ([gate] if not gate.is_empty() else []):
		var piece: Dictionary = item if item is Dictionary else {}
		fronts.append(Hd2dCityCastle._meters(Hd2dCityCastle._rect(piece, "rect"), size))
	return fronts


## 拱廊的区段（主导 12-06 r8：用户说门楼两侧拱洞只有半边）：长条宫体前面压着更靠前的翼楼、塔楼和门楼，
## 原先按整段等分的拱在它们边上被切成半个，墩和拱还插进翼楼的廊道里。现只在没被挡住的区段排拱，返回各段 [x0, x1]。
static func spans(kit: Dictionary, area: Rect2) -> Array[Vector2]:
	var result: Array[Vector2] = [Vector2(area.position.x, area.end.x)]
	var fronts: Array = kit.get("fronts", [])
	for item: Variant in fronts:
		var other: Rect2 = item
		if other == area or other.end.y < area.end.y or other.end.y <= area.position.y:
			continue
		var cut: Array[Vector2] = []
		for span: Vector2 in result:
			if other.end.x <= span.x or other.position.x >= span.y:
				cut.append(span)
				continue
			if other.position.x > span.x:
				cut.append(Vector2(span.x, other.position.x))
			if other.end.x < span.y:
				cut.append(Vector2(other.end.x, span.y))
		result = cut
	return result


## 一段拱廊的墩心 x：两端各一墩贴着段端，墩间等距，拱在两墩正中；段宽不够 ARCADE_MIN 时返回空（封实墙）。
static func piers(span: Vector2, bay: float, pier: float = PIER) -> PackedFloat64Array:
	var result: PackedFloat64Array = []
	var width: float = span.y - span.x
	if width < ARCADE_MIN:
		return result
	var count: int = maxi(1, floori(width / bay))
	for index: int in count + 1:
		result.append(span.x + pier * 0.5 + (width - pier) * index / count)
	return result


## 方块南面底层的拱廊：墙身已后退 deep 米（body），前沿一排石墩、墩上半圆拱（拱肩按竖条拼出圆弧）、拱外一圈
## 凸出的券边、拱上一道横带，廊道后墙压暗。每段两端的墩做满进深，把廊道封住。spec：height、bay、deep（米）。
static func arcade(kit: Dictionary, area: Rect2, spec: Dictionary) -> void:
	var high: float = Hd2dSceneDesc.number(spec, "height", ARCADE.y)
	var bay: float = Hd2dSceneDesc.number(spec, "bay", ARCADE.x)
	var deep: float = minf(Hd2dSceneDesc.number(spec, "deep", ARCADE.z), area.size.y - 0.5)
	# pointed：等边尖拱（热那亚门廊），拱高是半径的 √3 倍。pier：墩宽（米，热那亚 12-06 主导要窄而高的拱、粗墩）。
	var pointed: bool = Hd2dSceneDesc.flag(spec, "pointed", false)
	var pier: float = Hd2dSceneDesc.number(spec, "pier", PIER)
	var front: float = area.end.y
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	for span: Vector2 in spans(kit, area):
		var row: PackedFloat64Array = piers(span, bay, pier)
		if row.is_empty():
			_solid(
				cap,
				Vector3((span.x + span.y) * 0.5, high * 0.5, front - deep * 0.5),
				Vector3(span.y - span.x, high, deep),
				"王宫拱廊实墙段"
			)
			continue
		var x0: float = row[0]
		var x1: float = row[row.size() - 1]
		var low_x: float = x0 - pier * 0.5
		var high_x: float = x1 + pier * 0.5
		if kit.get("loggia_tex") != null:
			_loggia_wall(kit, low_x, high_x, front - deep + 0.02, high)
		else:
			_solid(
				Hd2dCityCastle._b(kit, "recess"),
				Vector3((low_x + high_x) * 0.5, high * 0.5, front - deep + 0.02),
				Vector3(high_x - low_x, high, 0.04),
				"王宫拱廊后墙"
			)
		# dark_floor：廊内地面也压暗（热那亚 r7：拱洞里露出晒亮的地面，拱洞读成“鲨鱼鳍”；r8b 用 recess 色晒后仍偏亮，改 dark）。
		# 宫前石板 aprons 顶面在 y=0.03，廊内暗地面顶面抬到 y=0.06（高出 3 厘米）避免共面深度冲突闪烁。里斯本不写，保持原样。
		if Hd2dSceneDesc.flag(spec, "dark_floor", false):
			_solid(
				Hd2dCityCastle._b(kit, "dark"),
				Vector3((low_x + high_x) * 0.5, 0.03, front - deep * 0.5),
				Vector3(high_x - low_x, 0.06, deep - 0.04),
				"王宫拱廊廊内地面"
			)
		for index: int in row.size():
			var end: bool = index == 0 or index == row.size() - 1
			var depth: float = deep if end else SPANDREL
			_solid(
				cap,
				Vector3(row[index], high * 0.5, front - depth * 0.5),
				Vector3(pier, high, depth),
				"王宫拱廊墩"
			)
		for index: int in row.size() - 1:
			var middle: float = (row[index] + row[index + 1]) * 0.5
			var pitch: Vector2 = Vector2(row[index + 1] - row[index], pier)
			_arch(cap, Vector3(middle, high, front), pitch, pointed)
		_solid(
			cap,
			Vector3((low_x + high_x) * 0.5, high + 0.08, front - SPANDREL * 0.5 + 0.08),
			Vector3(high_x - low_x + 0.1, 0.22, SPANDREL + 0.16),
			"王宫拱廊横带"
		)


## 一个拱：拱脚落在两侧墩顶（at：x 拱中线、y 拱廊高、z 前沿；pitch：x 墩心距、y 墩宽），拱顶在中线正上方。主导 12-06 r9：竖条拼的拱肩下沿是
## 台阶状，现在竖条底边一律抬到拱线以上，拱线本身用按角度旋转的楔块贴出（内沿是贴着拱线的折线，看不出台阶）；
## 外圈券边也按同样的楔块排，凸出墙面 ARCHIVOLT.y。pointed 为真时是等边尖拱（热那亚门廊）：左右两段圆弧，
## 半径等于跨度、圆心在对侧拱脚，拱高是半跨的 √3 倍。
static func _arch(cap: Hd2dMeshBatch, at: Vector3, pitch: Vector2, pointed: bool) -> void:
	var middle: float = at.x
	var high: float = at.y
	var front: float = at.z
	var radius: float = (pitch.x - pitch.y) * 0.5
	# 墩心距不大于墩宽时拱半径为零或负，整个拱跳过（自检报错，不交给网格）。
	if not Hd2dMeshCheck.span_ok(radius, high, "王宫拱廊拱（墩心距 %s）" % pitch.x):
		return
	var rise: float = radius * sqrt(3.0) if pointed else radius
	var spring: float = high - ARCADE_BAND - rise
	var slice: float = radius * 2.0 / ARCH_SLICES
	for part: int in ARCH_SLICES:
		var u: float = -radius + slice * (part + 0.5)
		var near: float = maxf(absf(u) - slice * 0.5, 0.0)
		var low: float = spring + sqrt(maxf(radius * radius - near * near, 0.0))
		if pointed:
			var span: float = radius + near
			low = spring + sqrt(maxf(4.0 * radius * radius - span * span, 0.0))
		if high - low > 0.01:
			_solid(
				cap,
				Vector3(middle + u, (low + high) * 0.5, front - SPANDREL * 0.5),
				Vector3(slice + 0.01, high - low, SPANDREL),
				"王宫拱肩竖条"
			)
	var reach: float = minf(ARCH_WEDGE, pitch.y - 0.05)
	var rim: float = minf(ARCHIVOLT.x, pitch.x * 0.5 - radius)
	if pointed:
		var crown: Vector3 = Vector3(middle, spring, radius)
		_pointed_ring(cap, crown, reach, Vector2(front - SPANDREL * 0.5, SPANDREL))
		_pointed_ring(cap, crown, rim, Vector2(front + ARCHIVOLT.y * 0.5, ARCHIVOLT.y))
		return
	var arc: Array = [Vector2(middle, spring), radius, Vector2(0.0, PI)]
	_ring(cap, arc, reach, front - SPANDREL * 0.5, SPANDREL)
	_ring(cap, arc, rim, front + ARCHIVOLT.y * 0.5, ARCHIVOLT.y)


## 等边尖拱的一圈楔块（主导 12-06 r7：两段弧的楔块在拱尖交叉，冒出一个“人”字小凸起）：每段弧排到楔块外角
## 刚好碰到中线为止，拱尖留下的小缺口用一块拱心石补上，外沿在拱尖收成一点。crown：x 拱中线、y 拱脚高、z 半跨；
## slab：x 楔块中心 z、y 厚。
static func _pointed_ring(cap: Hd2dMeshBatch, crown: Vector3, reach: float, slab: Vector2) -> void:
	var radius: float = crown.z
	var size: float = radius * 2.0
	var stop: float = acos(clampf(radius / (size + reach), -1.0, 1.0))
	_ring(
		cap, [Vector2(crown.x - radius, crown.y), size, Vector2(0.0, stop)], reach, slab.x, slab.y
	)
	_ring(
		cap,
		[Vector2(crown.x + radius, crown.y), size, Vector2(PI - stop, PI)],
		reach,
		slab.x,
		slab.y
	)
	var gap: float = radius * reach / (size + reach)
	var low: float = crown.y + sqrt(maxf(size * size - (radius + gap) * (radius + gap), 0.0))
	var high: float = crown.y + sqrt(maxf((size + reach) * (size + reach) - radius * radius, 0.0))
	_solid(
		cap,
		Vector3(crown.x, (low + high) * 0.5, slab.x),
		Vector3(gap * 2.0 + 0.04, high - low, slab.y),
		"尖拱拱心石"
	)


## 沿一段圆弧（arc：圆心、半径、[起角, 止角]）排楔块，块数按弧长与 ARCH_RING 块半圆同密度：每块内沿是这一段的
## 弦，往外伸 reach 米。
static func _ring(cap: Hd2dMeshBatch, arc: Array, reach: float, z: float, depth: float) -> void:
	var pivot: Vector2 = arc[0]
	var radius: float = arc[1]
	var sweep: Vector2 = arc[2]
	if not Hd2dMeshCheck.span_ok(radius, reach, "王宫拱楔块"):
		return
	var count: int = maxi(2, ceili(ARCH_RING * (sweep.y - sweep.x) / PI))
	var step: float = (sweep.y - sweep.x) / count
	var chord: float = 2.0 * radius * sin(step * 0.5) + 0.02
	var inner: float = radius * cos(step * 0.5)
	if not Hd2dMeshCheck.size_ok(Vector3(reach, chord, depth), "王宫拱楔块"):
		return
	for part: int in count:
		var angle: float = sweep.x + step * (part + 0.5)
		var axis: Vector2 = Vector2(cos(angle), sin(angle))
		var spot: Vector2 = pivot + axis * (inner + reach * 0.5)
		cap.append(
			Hd2dCityCastle._cube(Vector3(reach, chord, depth)),
			Transform3D(Basis(Vector3.BACK, angle), Vector3(spot.x, spot.y, z))
		)


## 王宫部件的盒体：尺寸先过自检（零尺寸、负尺寸、非有限数跳过并报错）。
static func _solid(batch: Hd2dMeshBatch, at: Vector3, size: Vector3, label: String) -> void:
	if Hd2dMeshCheck.size_ok(size, label) and at.is_finite():
		Hd2dCityCastle._box(batch, at, size)


## 立面壁柱（拱廊以上、按拱廊开间对齐；两端加宽当墙角石）。
static func pilasters(kit: Dictionary, area: Rect2, tall: float, spec: Dictionary) -> void:
	var low: float = Hd2dSceneDesc.number(spec, "height", 0.0)
	var bay: float = Hd2dSceneDesc.number(spec, "bay", ARCADE.x)
	var spots: Array[Vector2] = [
		Vector2(area.position.x + 0.4, 0.8), Vector2(area.end.x - 0.4, 0.8)
	]
	for span: Vector2 in spans(kit, area):
		var row: PackedFloat64Array = piers(span, bay)
		for x: float in row.slice(1, maxi(1, row.size() - 1)):
			spots.append(Vector2(x, 0.42))
	for spot: Vector2 in spots:
		var corner: bool = spot.y > 0.5
		var width: float = spot.y
		var x: float = spot.x
		var from: float = 0.0 if corner else low
		var wrap: float = minf(CORNER_WRAP, area.size.y) if corner else 0.0
		if corner:
			# 墙角石比墙面两侧各宽出 0.015 米，把侧墙那一面也包成石头。
			x += 0.015 * signf(x - area.get_center().x)
			width += 0.03
		Hd2dCityCastle._box(
			Hd2dCityCastle._b(kit, "cap"),
			Vector3(x, (from + tall) * 0.5, area.end.y + 0.07 - wrap * 0.5),
			Vector3(width, tall - from, 0.14 + wrap)
		)


## 方窗（朝南，主导 12-06：照伦敦窗的做法，石框、分格、深色玻璃）：四边石框、十字窗棂、窗台、窗楣，中心在 at。
static func window(kit: Dictionary, at: Vector3, scale: float = 1.0) -> void:
	# 有方窗贴图时按原尺寸贴（主导 12-06：图形 72×122 像素约 1.1×1.9 米，不横向拉伸），窗心对准 at。
	var key: String = kit.get("window_key", "")
	if decal(kit, key, at + Vector3(0.0, -WINDOW_ART_HEIGHT * 0.5, 0.03)):
		return
	var size: Vector2 = SQUARE_WINDOW * scale
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	var bar: float = WINDOW_FRAME
	var z: float = 0.06
	Hd2dCityCastle._box(
		Hd2dCityCastle._b(kit, "pane"), at + Vector3(0.0, 0.0, 0.02), Vector3(size.x, size.y, 0.04)
	)
	for side: float in [-1.0, 1.0]:
		Hd2dCityCastle._box(
			cap,
			at + Vector3(side * (size.x + bar) * 0.5, 0.0, z),
			Vector3(bar, size.y + bar * 2.0, 0.12)
		)
		Hd2dCityCastle._box(
			cap, at + Vector3(0.0, side * (size.y + bar) * 0.5, z), Vector3(size.x, bar, 0.12)
		)
	Hd2dCityCastle._box(cap, at + Vector3(0.0, 0.0, 0.05), Vector3(0.08, size.y, 0.06))
	Hd2dCityCastle._box(cap, at + Vector3(0.0, size.y * 0.12, 0.05), Vector3(size.x, 0.08, 0.06))
	var rim: Vector2 = size + Vector2.ONE * bar * 2.0
	Hd2dCityCastle._box(
		cap, at + Vector3(0.0, -rim.y * 0.5 - 0.06, 0.1), Vector3(rim.x + 0.2, 0.12, 0.2)
	)
	Hd2dCityCastle._box(
		cap, at + Vector3(0.0, rim.y * 0.5 + 0.14, 0.1), Vector3(rim.x + 0.3, 0.16, 0.22)
	)


## 门楼三角山花（主导 12-06：正门要是全立面最大的一处）：门楼顶上一道压檐加一个朝南的三角山花，两侧壁柱。
static func pediment(kit: Dictionary, area: Rect2, tall: float, height: float) -> void:
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	var front: float = area.end.y
	Hd2dCityCastle._box(
		cap,
		Vector3(area.get_center().x, tall + 0.1, front - 0.2),
		Vector3(area.size.x + 0.4, 0.2, 0.6)
	)
	var gable: PrismMesh = PrismMesh.new()
	gable.size = Vector3(area.size.x + 0.2, height, 0.5)
	Hd2dCityCastle._b(kit, "stone").append(
		gable,
		Transform3D(Basis(), Vector3(area.get_center().x, tall + 0.2 + height * 0.5, front - 0.25))
	)
	for x: float in [area.position.x + 0.35, area.end.x - 0.35]:
		Hd2dCityCastle._box(cap, Vector3(x, tall * 0.5, front + 0.1), Vector3(0.7, tall, 0.2))


## 四坡顶（脊高 ridge，出檐 EAVE）：长向一段双坡加两端各一个四棱锥（锥面与坡面同坡度）；方形时就是四棱锥顶。
## 批次 part（缺省屋瓦）。
static func hip(
	kit: Dictionary, area: Rect2, tall: float, ridge: float, part: String = "roof"
) -> void:
	var batch: Hd2dMeshBatch = Hd2dCityCastle._b(kit, part)
	var along_x: bool = area.size.x >= area.size.y
	var long: float = maxf(area.size.x, area.size.y) + EAVE * 2.0
	var short: float = minf(area.size.x, area.size.y) + EAVE * 2.0
	var run: float = long - short
	var center: Vector3 = Vector3(area.get_center().x, tall + ridge * 0.5, area.get_center().y)
	var axis: Vector3 = Vector3.RIGHT if along_x else Vector3.BACK
	if run > 0.01:
		var prism: PrismMesh = PrismMesh.new()
		prism.size = Vector3(short, ridge, run)
		var turn: Basis = Basis(Vector3.UP, PI * 0.5) if along_x else Basis()
		batch.append(prism, Transform3D(turn, center))
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = short / sqrt(2.0)
	cone.height = ridge
	cone.radial_segments = 4
	cone.rings = 1
	cone.cap_bottom = false
	var square: Basis = Basis(Vector3.UP, PI * 0.25)
	for side: float in [-1.0, 1.0]:
		var spot: Vector3 = center + axis * side * maxf(run, 0.0) * 0.5
		batch.append(cone, Transform3D(square, spot))
		if run <= 0.01:
			return


## 方塔顶的穹顶（铅灰，slate 批次）加灯笼亭与亭顶小尖顶，尖顶插旗。spec：height（穹顶高，米）、scale（穹径占
## 方块短边的比例）。
static func dome(kit: Dictionary, area: Rect2, tall: float, spec: Dictionary) -> void:
	var radius: float = (
		minf(area.size.x, area.size.y) * 0.5 * Hd2dSceneDesc.number(spec, "scale", 0.9)
	)
	var high: float = Hd2dSceneDesc.number(spec, "height", radius)
	var base: Vector3 = Vector3(area.get_center().x, tall, area.get_center().y)
	var shell: SphereMesh = SphereMesh.new()
	shell.radius = 1.0
	shell.height = 2.0
	shell.is_hemisphere = true
	shell.radial_segments = 20
	shell.rings = 8
	var stretch: Basis = Basis.from_scale(Vector3(radius, high, radius))
	Hd2dCityCastle._b(kit, "slate").append(shell, Transform3D(stretch, base))
	var lantern: CylinderMesh = CylinderMesh.new()
	lantern.top_radius = LANTERN.x
	lantern.bottom_radius = LANTERN.x
	lantern.height = LANTERN.y
	lantern.radial_segments = 8
	lantern.rings = 1
	var seat: Vector3 = base + Vector3.UP * (high * 0.92 + LANTERN.y * 0.5)
	Hd2dCityCastle._b(kit, "cap").append(lantern, Transform3D(Basis(), seat))
	var spire: CylinderMesh = CylinderMesh.new()
	spire.top_radius = 0.0
	spire.bottom_radius = LANTERN.x + 0.15
	spire.height = LANTERN.z
	spire.radial_segments = 8
	spire.rings = 1
	var peak: Vector3 = seat + Vector3.UP * (LANTERN.y * 0.5 + LANTERN.z * 0.5)
	Hd2dCityCastle._b(kit, "slate").append(spire, Transform3D(Basis(), peak))
	Hd2dCityCastle._flag(
		kit,
		peak + Vector3.UP * LANTERN.z * 0.4,
		Hd2dCityCastle.TOWER_POLE,
		Hd2dCityCastle.TOWER_FLAG
	)


## 雉堞顶上的四棱锥尖（塞维利亚王宫外墙那种尖顶雉堞），底面贴合雉堞截面；place 是雉堞的变换。
static func tip(batch: Hd2dMeshBatch, place: Transform3D) -> void:
	var cone: CylinderMesh = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = sqrt(0.5)
	cone.height = TIP
	cone.radial_segments = 4
	cone.rings = 1
	cone.cap_bottom = false
	var merlon: Vector3 = Hd2dCityCastle.MERLON
	var shape: Basis = (
		place.basis
		* Basis.from_scale(Vector3(merlon.x, 1.0, merlon.z))
		* Basis(Vector3.UP, PI * 0.25)
	)
	var spot: Vector3 = place.origin + Vector3.UP * (merlon.y + TIP) * 0.5
	batch.append(cone, Transform3D(shape, spot))


## 燕尾雉堞（热那亚格里马尔迪纳塔）：一个雉堞拆成左右两瓣，中间开 V 口；place 是雉堞的变换。
static func fork(batch: Hd2dMeshBatch, place: Transform3D) -> void:
	var merlon: Vector3 = Hd2dCityCastle.MERLON
	var half: Vector3 = Vector3(merlon.x * 0.38, merlon.y + TIP * 0.6, merlon.z)
	for side: float in [-1.0, 1.0]:
		var shift: Vector3 = place.basis * Vector3(side * merlon.x * 0.31, TIP * 0.3, 0.0)
		batch.append(Hd2dCityCastle._cube(half), Transform3D(place.basis, place.origin + shift))


## 方块的饰面（热那亚）：stripes 为真时南、东、西三面每 STRIPE 米一道深色条石横带（黑白条石）；corbel 为真时
## 墙头下一圈外挑的托檐带（格里马尔迪纳塔）；flag 为真时顶上正中插旗。
static func trims(kit: Dictionary, block: Dictionary, area: Rect2, tall: float) -> void:
	if Hd2dSceneDesc.flag(block, "stripes", false):
		var batch: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "stripe")
		var y: float = STRIPE.x * 1.5
		while y + STRIPE.y < tall - 0.4:
			var mid: float = y + STRIPE.y * 0.5
			Hd2dCityCastle._box(
				batch,
				Vector3(area.get_center().x, mid, area.end.y + 0.012),
				Vector3(area.size.x + 0.02, STRIPE.y, 0.024)
			)
			for x: float in [area.position.x - 0.012, area.end.x + 0.012]:
				Hd2dCityCastle._box(
					batch,
					Vector3(x, mid, area.get_center().y),
					Vector3(0.024, STRIPE.y, area.size.y + 0.02)
				)
			y += STRIPE.x
	if Hd2dSceneDesc.flag(block, "corbel", false):
		var band: Rect2 = area.grow(0.35)
		Hd2dCityCastle._box(
			Hd2dCityCastle._b(kit, "cap"),
			Vector3(band.get_center().x, tall - 0.35, band.get_center().y),
			Vector3(band.size.x, 0.5, band.size.y)
		)
	if Hd2dSceneDesc.flag(block, "flag", false):
		var top: float = tall + Hd2dSceneDesc.number(block, "roof", 0.0)
		Hd2dCityCastle._flag(
			kit,
			Vector3(area.get_center().x, top, area.get_center().y),
			Hd2dCityCastle.TOWER_POLE,
			Hd2dCityCastle.TOWER_FLAG
		)


## 门前花园（塞维利亚王宫：原版前庭厚墙的占格改成围起来的橙树花园）：一圈矮围墙（paint 给染色名时用那种
## 灰泥），十字小路把园子分成四块，每块绿篱围边、里面成行的橙树，十字路口一座圆水池。spec：rect（原版格）、
## spacing（树距，米）、paint。
static func garden(kit: Dictionary, spec: Dictionary, size: float) -> void:
	var area: Rect2 = Hd2dCityCastle._meters(Hd2dCityCastle._rect(spec, "rect"), size)
	if not area.has_area():
		return
	var wall_part: String = Hd2dCityCastle._paint_part(kit, spec, "stone")
	var wall: Hd2dMeshBatch = Hd2dCityCastle._b(kit, wall_part)
	var cap: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "cap")
	var inner: Rect2 = area.grow(-0.3)
	var thick: float = GARDEN_WALL.y
	var high: float = GARDEN_WALL.x
	var corners: Array[Vector2] = [
		inner.position,
		Vector2(inner.end.x, inner.position.y),
		inner.end,
		Vector2(inner.position.x, inner.end.y)
	]
	for index: int in 4:
		var a: Vector2 = corners[index]
		var b: Vector2 = corners[(index + 1) % 4]
		var middle: Vector2 = (a + b) * 0.5
		var span: Vector2 = (b - a).abs() + Vector2.ONE * thick
		Hd2dCityCastle._box(
			wall, Vector3(middle.x, high * 0.5, middle.y), Vector3(span.x, high, span.y)
		)
		Hd2dCityCastle._box(
			cap, Vector3(middle.x, high + 0.08, middle.y), Vector3(span.x + 0.1, 0.16, span.y + 0.1)
		)
	var yard: Rect2 = inner.grow(-thick * 0.5 - 0.6)
	var ground: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "garden_ground")
	Hd2dCityCastle._box(
		ground,
		Vector3(inner.get_center().x, 0.03, inner.get_center().y),
		Vector3(inner.size.x, 0.06, inner.size.y)
	)
	var path: float = 1.6
	var center: Vector2 = yard.get_center()
	var half: Vector2 = (yard.size - Vector2.ONE * path) * 0.5
	var spacing: float = Hd2dSceneDesc.number(spec, "spacing", 3.2)
	var tree_index: int = 0
	for qx: int in 2:
		for qz: int in 2:
			var origin: Vector2 = Vector2(
				yard.position.x if qx == 0 else center.x + path * 0.5,
				yard.position.y if qz == 0 else center.y + path * 0.5
			)
			var bed: Rect2 = Rect2(origin, half)
			_hedge_ring(kit, bed)
			tree_index = _orange_rows(
				kit,
				bed.grow(-HEDGE.x - 0.4),
				spacing,
				tree_index,
				Hd2dSceneDesc.text(spec, "kind", "")
			)
	var basin: CylinderMesh = CylinderMesh.new()
	basin.top_radius = BASIN.x
	basin.bottom_radius = BASIN.x
	basin.height = BASIN.y
	basin.radial_segments = 8
	basin.rings = 1
	var pool: Vector3 = Vector3(center.x, BASIN.y * 0.5, center.y)
	cap.append(basin, Transform3D(Basis(), pool))
	var water: CylinderMesh = CylinderMesh.new()
	water.top_radius = BASIN.x - 0.2
	water.bottom_radius = BASIN.x - 0.2
	water.height = 0.04
	water.radial_segments = 8
	water.rings = 1
	Hd2dCityCastle._b(kit, "glass").append(
		water, Transform3D(Basis(), pool + Vector3.UP * (BASIN.y * 0.5 + 0.02))
	)
	var jet: CylinderMesh = CylinderMesh.new()
	jet.top_radius = 0.18
	jet.bottom_radius = 0.28
	jet.height = 1.1
	jet.radial_segments = 8
	jet.rings = 1
	cap.append(jet, Transform3D(Basis(), pool + Vector3.UP * 0.55))


## 一块花坛四边的绿篱。
static func _hedge_ring(kit: Dictionary, bed: Rect2) -> void:
	var leaf: Hd2dMeshBatch = Hd2dCityCastle._b(kit, "leaf")
	var y: float = HEDGE.y * 0.5
	var w: float = HEDGE.x
	for z: float in [bed.position.y + w * 0.5, bed.end.y - w * 0.5]:
		Hd2dCityCastle._box(
			leaf, Vector3(bed.get_center().x, y, z), Vector3(bed.size.x, HEDGE.y, w)
		)
	for x: float in [bed.position.x + w * 0.5, bed.end.x - w * 0.5]:
		Hd2dCityCastle._box(
			leaf, Vector3(x, y, bed.get_center().y), Vector3(w, HEDGE.y, bed.size.y - w * 2.0)
		)


## 花坛里成行的橙树（树干、圆树冠、冠面几颗橙子），返回续用的树序号（橙子位置按序号错开）。
## kind 为 cypress 时栽柏树（伊斯坦布尔第二庭院）：瘦高树冠、不结果。
static func _orange_rows(
	kit: Dictionary, bed: Rect2, spacing: float, first: int, kind: String = ""
) -> int:
	var cypress: bool = kind == "cypress"
	if not bed.has_area():
		return first
	var columns: int = maxi(1, floori(bed.size.x / spacing) + 1)
	var rows: int = maxi(1, floori(bed.size.y / spacing) + 1)
	var step: Vector2 = Vector2(
		bed.size.x / maxf(1.0, columns - 1.0), bed.size.y / maxf(1.0, rows - 1.0)
	)
	var trunk: CylinderMesh = CylinderMesh.new()
	trunk.top_radius = TRUNK.x
	trunk.bottom_radius = TRUNK.x * 1.3
	trunk.height = TRUNK.y
	trunk.radial_segments = 6
	trunk.rings = 1
	var crown: SphereMesh = SphereMesh.new()
	crown.radius = CROWN
	crown.height = CROWN * 1.8
	crown.radial_segments = 10
	crown.rings = 6
	var fruit: SphereMesh = SphereMesh.new()
	fruit.radius = FRUIT
	fruit.height = FRUIT * 2.0
	fruit.radial_segments = 6
	fruit.rings = 3
	var index: int = first
	for row: int in rows:
		for column: int in columns:
			var x: float = bed.position.x + (step.x * column if columns > 1 else bed.size.x * 0.5)
			var z: float = bed.position.y + (step.y * row if rows > 1 else bed.size.y * 0.5)
			var foot: Vector3 = Vector3(x, 0.0, z)
			Hd2dCityCastle._b(kit, "wood").append(
				trunk, Transform3D(Basis(), foot + Vector3.UP * TRUNK.y * 0.5)
			)
			var top: Vector3 = foot + Vector3.UP * (TRUNK.y + CROWN * 0.7)
			if cypress:
				var tall: Basis = Basis.from_scale(CYPRESS)
				var middle: Vector3 = foot + Vector3.UP * (TRUNK.y * 0.5 + CROWN * CYPRESS.y * 0.9)
				Hd2dCityCastle._b(kit, "conifer").append(crown, Transform3D(tall, middle))
				index += 1
				continue
			Hd2dCityCastle._b(kit, "leaf").append(crown, Transform3D(Basis(), top))
			for seed: int in 4:
				var angle: float = 0.9 + seed * 1.7 + index * 0.6
				var lift: float = 0.15 + 0.25 * float((seed + index) % 3)
				var spot: Vector3 = (
					top + Vector3(cos(angle) * CROWN * 0.9, lift, sin(angle) * CROWN * 0.9)
				)
				Hd2dCityCastle._b(kit, "fruit").append(fruit, Transform3D(Basis(), spot))
			index += 1
	return index
