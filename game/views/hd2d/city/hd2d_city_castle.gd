# RC-457（用户 2026-12-05 选 B 伦敦塔式灰白石灰岩，docs/art/hd2d-city-palace-castle.md）：伦敦、阿姆斯特丹
# 原版王宫是石砌城堡（圆塔、垛口幕墙、门楼拱门）加大道两侧带垛口的厚城墙，分户会把它切成一排民居。分户规则的
# castle 段（按地图写在 map_rules 里）给出布局：claim 里的实心格归城堡，不分户、不立盒体；几何按段里的方块、
# 圆塔、门楼、前庭城墙搭。坐标都是原版格（1 格 = cell_size 米），x 向东、z 向南；碰撞与门位不动（仍按原版格）。
class_name Hd2dCityCastle
extends RefCounted

## 雉堞：宽、高、厚（米），雉堞之间空 GAP 米，中线离墙外沿 EDGE 米（外面与墙面齐平）；按 B 向效果图比例
## （主导 2026-12-05：原 0.8×0.9 米像比主角头还大的白方块）。雉堞立在一道连续的矮护墙（女儿墙）上，
## PARAPET 为护墙高、厚：垛口缺口落在护墙顶，墙顶读成两道护墙夹着的走道。
const MERLON: Vector3 = Vector3(0.6, 0.8, 0.4)
const GAP: float = 0.5
const EDGE: float = 0.2
const PARAPET: Vector2 = Vector2(0.5, 0.4)
## 门洞石框：框宽、凸出墙面（米），用垛口石材，门洞读成有框的门。
const FRAME: Vector2 = Vector2(0.35, 0.12)
## 压檐、腰线：高、凸出墙面（米），用垛口石材；压檐压在方块、门楼南面顶沿，腰线按 courses 给的高度比例。
const CORNICE: Vector2 = Vector2(0.3, 0.14)
## 圆塔火把偏向门楼一侧的角度（弧度，从正南起）；圆塔旗杆从圆心往南挪的半径比例（插在塔顶靠南一侧）。
const TORCH_TURN: float = 0.9
const FLAG_SHIFT: float = 0.75
## 圆塔旗：杆短、旗面大（门前一屏里看得见塔顶的旗，主导 2026-12-05）。
const TOWER_POLE: float = 1.4
const TOWER_FLAG: Vector2 = Vector2(1.3, 0.85)
## 棱堡正中的大旗：杆高、旗面（米）。
## 门贴图（castle_gate）画布里门的像素尺寸（底边居中，每米 64 像素）：门洞比画的门矮时按比例缩小贴图。
const GATE_ART: Vector2 = Vector2(166.0, 208.0)
## 门上方王室徽章板：国旗贴图的宽、高，外圈石框宽（米）。
const CREST: Vector2 = Vector2(0.8, 0.55)
const CREST_RIM: float = 0.08
## 圆塔上的尖拱窗贴花缩放：5 米以下的塔用原尺寸（1.8 米高）太大，画面边上还显得斜插（r4 自审）。
const TOWER_WINDOW: float = 0.8
## 尖拱窗宽、直段高；十字箭孔臂长、臂宽；贴花离墙面距离（米）。
const LANCET: Vector2 = Vector2(0.9, 1.3)
const CROSS: Vector2 = Vector2(0.8, 0.18)
const FACE_GAP: float = 0.03
## 火把：托架长、火苗尺寸；旗杆高、旗面尺寸（米）。
const BRACKET: float = 0.45
const FLAME: Vector3 = Vector3(0.16, 0.22, 0.16)
## 火苗内芯与火盆（米）：外焰橙、内芯黄，转 45° 不显方块（r4 自审：远看是两块纯黄方块）。
const FLAME_CORE: Vector3 = Vector3(0.09, 0.2, 0.09)
const BRAZIER: Vector3 = Vector3(0.24, 0.1, 0.24)
const POLE: float = 2.8
const FLAG: Vector2 = Vector2(1.6, 1.0)
const GLASS: Color = Color("2f4c7c")
## 门楼正面纵向长幡：宽、高（米），顶边默认在门楼高减 BANNER_DROP 米。镜头俯角 44°、竖直视野 24°，主角站门前时
## 王宫正面只有离地约 5.7 米以下进画（2026-12-05 自审），所以城堡按游戏比例收小（门楼 4 米、圆塔 5 米，主导定），
## 王宫的标志（门与拱券、徽章、长幡、火把、塔顶旗）都落在这一段里。
const BANNER: Vector2 = Vector2(0.8, 1.8)
const BANNER_DROP: float = 0.4
const DARK: Color = Color("1d1b19")
## 拱廊里的背阴墙（不是门洞那种黑洞，主导第四版暗洞太死；里斯本拱廊）。
const RECESS: Color = Color("5c544b")
## 方窗深色玻璃（主导 12-06：不要亮蓝）。
const PANE: Color = Color("2e3338")
const WOOD: Color = Color("6a4a30")
const FIRE: Color = Color("ff7a1a")
const FIRE_CORE: Color = Color("ffe07a")
const ROUND_SEGMENTS: int = 24
## 裁过的地图（剧情单挑侧视取景 Hd2dCitySideFraming 只裁一段，地图号不变）在几何上记 crop_origin：
## 城堡段写的是整张图的格，要按裁段原点平移，否则会立在裁段的错误位置（RC-433 视线用例）。
const CROP_ORIGIN: StringName = &"crop_origin"


## 本城城堡段；没有时为空。
static func rules(spec: Dictionary) -> Dictionary:
	return Hd2dSceneDesc.section(spec, "castle")


static func _origin(geometry: Hd2dCityGeometry) -> Vector2i:
	var origin: Variant = geometry.get_meta(CROP_ORIGIN, Vector2i.ZERO)
	return origin if origin is Vector2i else Vector2i.ZERO


## 城堡占的格：claim 列的矩形 [x, z, 宽, 深] 里的实心格（走得到的格不占）；裁段里按原点平移、只留段内的格。
static func claim(geometry: Hd2dCityGeometry, spec: Dictionary) -> Dictionary:
	var found: Dictionary = {}
	var origin: Vector2i = _origin(geometry)
	var bounds: Rect2i = Rect2i(0, 0, geometry.map.width, geometry.map.height)
	for rect: Rect2i in _rects(rules(spec), "claim"):
		for z: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				var cell: Vector2i = Vector2i(x, z) - origin
				if bounds.has_point(cell) and geometry.is_solid(cell):
					found[cell] = true
	return found


## 城堡各块（方块、门楼、前庭城墙、圆塔外接方）的包围，包成户只给遮挡判定用：主角走到前庭城墙北侧时，
## 挡在镜头与主角之间的那块整块半透明（同民居 RC-073），不掀顶（掀顶高度取墙高）。
static func parts(geometry: Hd2dCityGeometry, spec: Dictionary) -> Array[Hd2dCityHouses.House]:
	var found: Array[Hd2dCityHouses.House] = []
	var castle: Dictionary = rules(spec)
	if castle.is_empty():
		return found
	var size: float = geometry.cell_size
	var shift: Vector2 = Vector2(_origin(geometry)) * size
	var pieces: Array = _list(castle, "blocks").duplicate()
	var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
	if not gate.is_empty():
		pieces.append(gate)
	for item: Variant in pieces:
		var piece: Dictionary = item if item is Dictionary else {}
		var area: Rect2 = _meters(_rect(piece, "rect"), size)
		if area.has_area():
			var tall: float = Hd2dSceneDesc.number(piece, "height", 8.0)
			var crown: float = maxf(PARAPET.x + MERLON.y, Hd2dSceneDesc.number(piece, "roof", 0.0))
			found.append(_part(Rect2(area.position - shift, area.size), tall + crown))
	for item: Variant in _list(castle, "towers"):
		var tower: Dictionary = item if item is Dictionary else {}
		var spot: Array = _list(tower, "at")
		if spot.size() < 2:
			continue
		var radius: float = Hd2dSceneDesc.number(tower, "radius", 3.5)
		var center: Vector2 = Vector2(_real(spot[0]), _real(spot[1])) * size - shift
		var tall: float = Hd2dSceneDesc.number(tower, "height", 11.0)
		var square: Rect2 = Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		found.append(_part(square, tall + PARAPET.x + MERLON.y))
	return found


static func _part(area: Rect2, tall: float) -> Hd2dCityHouses.House:
	var part: Hd2dCityHouses.House = Hd2dCityHouses.House.new()
	part.kind = &"castle"
	part.wx0 = area.position.x
	part.wx1 = area.end.x
	part.wz0 = area.position.y
	part.wz1 = area.end.y
	part.eave = tall
	part.slope = 0.0
	return part


## 城堡网格（石墙、垛口与压檐、宫殿屋顶、窗、箭孔与门洞、木门、火苗、旗杆、旗面各一个）；没有城堡段时为空。
static func build(geometry: Hd2dCityGeometry, spec: Dictionary) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	var castle: Dictionary = rules(spec)
	if castle.is_empty():
		return nodes
	var kit: Dictionary = Hd2dCityPalaceParts.prepare(geometry, castle)
	for part: String in Hd2dCityCastleExtras.BATCHES.split(" "):
		kit[part] = Hd2dMeshBatch.new()
	kit.merge(
		{
			"round": _arrays(),
			"disc": _arrays(),
			"stripe_color": Hd2dSceneDesc.color(castle, "stripe_color", Color("55585d")),
			"leaf_from": Hd2dSceneDesc.text(castle, "leaf_from", ""),
			"tip": Hd2dSceneDesc.text(castle, "merlon_style", "")
		}
	)
	var paints: Dictionary = Hd2dSceneDesc.section(castle, "paints")
	for name: Variant in paints:
		kit["paint_" + str(name)] = Hd2dMeshBatch.new()
	var decals: Dictionary = {}
	for key: String in ["castle_window", "castle_slit", "castle_gate"]:
		decals[key] = Hd2dCityPalaceGate.castle_art(geometry, castle, "decal", key)
	kit["decals"] = decals
	var size: float = geometry.cell_size
	for item: Variant in _list(castle, "blocks"):
		var block: Dictionary = item if item is Dictionary else {}
		_block(kit, block, size)
	Hd2dCityCastleMoat.build(kit, castle, size)
	Hd2dCityPalaceParts.aprons(kit, castle, size)
	for item: Variant in _list(castle, "gardens"):
		var garden: Dictionary = item if item is Dictionary else {}
		Hd2dCityPalaceParts.garden(kit, garden, size)
	var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
	if not gate.is_empty():
		_gate(kit, gate, size)
	for item: Variant in _list(castle, "towers"):
		var tower: Dictionary = item if item is Dictionary else {}
		Hd2dCityPalaceOttoman.tower(kit, tower, size)
	Hd2dCityPalaceOttoman.planters(kit, castle, size)
	var wall: Texture2D = _wall(geometry, castle)
	var walk: Texture2D = _or(
		Hd2dCityPalaceGate.castle_art(geometry, castle, "mat", "castle_walk"), wall
	)
	var cap: Texture2D = _or(
		Hd2dCityPalaceGate.castle_art(geometry, castle, "mat", "castle_cap"), wall
	)
	var tint: Color = _tint(geometry, castle)
	var shade: Color = Hd2dSceneDesc.color(castle, "shade", Color.WHITE)
	var tile: float = Hd2dSceneDesc.number(castle, "tile_meters", 0.0)
	_add(nodes, kit, "stone", _stone(geometry, tint, shade, wall, walk, tile))
	var cap_shade: Color = Hd2dSceneDesc.color(castle, "cap_shade", shade)
	_add(nodes, kit, "cap", _stone(geometry, tint, cap_shade, cap, cap, tile))
	var keep_shade: Color = Hd2dSceneDesc.color(castle, "keep_shade", shade)
	_add(nodes, kit, "white", _stone(geometry, tint, keep_shade, wall, walk, tile))
	var lead_name: String = Hd2dSceneDesc.text(castle, "slate", "roof_b")
	var lead: Texture2D = null if lead_name == "none" else geometry.art_texture("mat", lead_name)
	var slate_shade: Color = Hd2dSceneDesc.color(castle, "slate_shade", Color("7a7f8a"))
	# slate_color：没有石板贴图（slate 写 none）时的纯色，伦敦白塔穹顶要铅灰不要黑（主导第四版）。
	var slate_color: Color = Hd2dSceneDesc.color(castle, "slate_color", Color("4a4e55"))
	_add(nodes, kit, "slate", _stone(geometry, slate_color, slate_shade, lead, lead))
	var brick: Texture2D = geometry.art_texture("mat", "chimney")
	var brick_top: Texture2D = _or(geometry.art_texture("mat", "chimney_cap"), brick)
	_add(nodes, kit, "chimney", _stone(geometry, Color("8a4a3a"), Color.WHITE, brick, brick_top))
	_add(nodes, kit, "banner", _cloth(_flag_texture(geometry, castle)))
	var slate: Texture2D = geometry.art_texture("mat", Hd2dSceneDesc.text(castle, "roof", "roof_a"))
	_add(nodes, kit, "roof", _stone(geometry, tint, shade, wall, _or(slate, cap)))
	var sides: Dictionary = kit["round"]
	var round: MeshInstance3D = _uv_node(geometry, sides, wall, tint * shade, tile)
	if round != null:
		round.name = "Castle_round"
		nodes.append(round)
	var tops: Dictionary = kit["disc"]
	var disc: MeshInstance3D = _uv_node(geometry, tops, walk, tint * shade, tile)
	if disc != null:
		disc.name = "Castle_disc"
		nodes.append(disc)
	for part: String in ["window", "slit", "gate"]:
		var image: Texture2D = decals["castle_" + part]
		_add(nodes, kit, part, geometry._surface_material(Color.WHITE, image, true, true, null))
	_add(nodes, kit, "glass", Hd2dCityEspadana.material(geometry, GLASS, null))
	_add(nodes, kit, "dark", Hd2dCityEspadana.material(geometry, DARK, null))
	_add(nodes, kit, "recess", Hd2dCityEspadana.material(geometry, RECESS, null))
	_add(nodes, kit, "pane", Hd2dCityEspadana.material(geometry, PANE, null))
	var timber: Texture2D = geometry.art_texture("mat", "timber")
	_add(nodes, kit, "wood", Hd2dCityEspadana.material(geometry, WOOD, timber))
	_add(nodes, kit, "fire", _unshaded(FIRE, null))
	_add(nodes, kit, "core", _unshaded(FIRE_CORE, null))
	_add(nodes, kit, "pole", Hd2dCityEspadana.material(geometry, DARK, null))
	_add(nodes, kit, "flag", _unshaded(Color.WHITE, _flag_texture(geometry, castle)))
	Hd2dCityPalaceParts.materials(geometry, nodes, kit, paints, tile)
	nodes.append_array(Hd2dCityCastleMoat.nodes(geometry, castle))
	var origin: Vector2i = _origin(geometry)
	for node: MeshInstance3D in nodes:
		node.position = -Vector3(origin.x, 0.0, origin.y) * size
	return nodes


static func _arrays() -> Dictionary:
	return {
		"vertices": PackedVector3Array(),
		"normals": PackedVector3Array(),
		"uvs": PackedVector2Array(),
		"indices": PackedInt32Array()
	}


## 石墙材质（同 _surface_material、参加淡出）乘 shade：灰白石灰岩贴图在城市日光下几乎打成纯白（实拍幕墙
## 取色约 210、垛口 225），shade 压回 B 向效果图的幕墙取色（约 172,165,155）；墙顶走道、垛口同乘。不走材质缓存。
## tile 大于 0 时按它平铺（米一张；主导 r7：灰白石的砖块在门前显得太大，城堡墙面与垛口改密）。
static func _stone(
	geometry: Hd2dCityGeometry,
	tint: Color,
	shade: Color,
	side: Texture2D,
	top: Texture2D,
	tile: float = 0.0
) -> ShaderMaterial:
	var surface: ShaderMaterial = geometry._new_material(tint, side, false, top)
	var base: Color = Color.WHITE if side != null else tint
	surface.set_shader_parameter(&"albedo", base * shade)
	if tile > 0.0:
		surface.set_shader_parameter(&"tile_meters", tile)
	geometry.fade_materials.append(surface)
	return surface


## 方块：幕墙、内主楼、宫殿、后墙、侧墙。rect [x, z, 宽, 深]，height 米；merlons 给要立雉堞的边（north、south、
## east、west），slits 给南面十字箭孔的 x，windows 给南面尖拱窗的 x（窗在 window_at × 高处，window_at 给数组时
## 每个比例一排）；courses 给南面腰线的高度比例；南面顶沿一道压檐；roof 给东西向双坡屋顶的脊高（米，宫殿用）。
static func _block(kit: Dictionary, block: Dictionary, size: float) -> void:
	var area: Rect2 = _meters(_rect(block, "rect"), size)
	var tall: float = Hd2dSceneDesc.number(block, "height", 8.0)
	var body: String = "white" if Hd2dSceneDesc.flag(block, "white", false) else "stone"
	body = _paint_part(kit, block, body)
	var arcade: Dictionary = Hd2dSceneDesc.section(block, "arcade")
	Hd2dCityPalaceParts.body(kit, area, tall, body, arcade)
	for side: Variant in _list(block, "merlons"):
		_edge_merlons(_b(kit, "cap"), area, str(side), tall, _tips(kit))
	for side: Variant in _list(block, "parapets"):
		_edge_parapet(_b(kit, "cap"), area, str(side), tall)
	var front: float = area.end.y
	for x: Variant in _list(block, "slits"):
		_slit(kit, Vector3(_real(x) * size, tall * 0.55, front + FACE_GAP))
	var scale: float = Hd2dSceneDesc.number(block, "window_scale", 1.0)
	var framed: bool = Hd2dSceneDesc.flag(block, "window_frames", false)
	var square: bool = Hd2dSceneDesc.text(block, "window_style", "") == "square"
	for at: float in _shares(block, "window_at", 0.75):
		for x: Variant in _list(block, "windows"):
			var spot: Vector3 = Vector3(_real(x) * size, tall * at, front + FACE_GAP)
			if square:
				Hd2dCityPalaceParts.window(kit, spot, scale)
				continue
			_window(kit, spot, Vector3.BACK, scale)
			if framed:
				# 浅色石窗框（阿姆斯特丹红砖立面，主导 r7）：窗贴花后面一块略大的石板。
				var frame: Vector3 = Vector3(LANCET.x * 1.1, LANCET.y * 1.55, 0.06) * scale
				_box(_b(kit, "cap"), spot + Vector3(0.0, 0.0, -0.01), frame)
	_bands(_b(kit, "cap"), area, tall, _shares(block, "courses", -1.0))
	if not arcade.is_empty():
		Hd2dCityPalaceParts.arcade(kit, area, arcade)
	if Hd2dSceneDesc.flag(block, "flag", false):
		# 方块顶正中插旗（塞维利亚中央方塔，主导 r7：门楼旗在门前一屏只露半截）。
		var top: float = tall + Hd2dSceneDesc.number(block, "roof", 0.0)
		_flag(kit, Vector3(area.get_center().x, top, area.get_center().y), TOWER_POLE, TOWER_FLAG)
	if Hd2dSceneDesc.flag(block, "pilasters", false):
		Hd2dCityPalaceParts.pilasters(kit, area, tall, arcade)
	Hd2dCityPalaceParts.trims(kit, block, area, tall)
	var dome: Dictionary = Hd2dSceneDesc.section(block, "dome")
	if not dome.is_empty():
		Hd2dCityPalaceParts.dome(kit, area, tall, dome)
	var turrets: Variant = block.get("turrets", false)
	if turrets is Dictionary or (turrets is bool and turrets):
		var spec: Dictionary = turrets if turrets is Dictionary else {}
		Hd2dCityCastleExtras.turrets(kit, area, tall, spec)
	var ridge: float = Hd2dSceneDesc.number(block, "roof", 0.0)
	if ridge <= 0.0:
		return
	var gables: int = roundi(Hd2dSceneDesc.number(block, "gables", 0.0))
	if Hd2dSceneDesc.flag(block, "hip", false):
		Hd2dCityPalaceParts.hip(
			kit, area, tall, ridge, Hd2dSceneDesc.text(block, "roof_part", "roof")
		)
	elif gables > 0:
		Hd2dCityCastleExtras.stepped_gables(kit, area, tall, ridge, gables)
	else:
		var roof: PrismMesh = PrismMesh.new()
		roof.size = Vector3(area.size.y + 0.4, ridge, area.size.x + 0.4)
		var place: Vector3 = Vector3(area.get_center().x, tall + ridge * 0.5, area.get_center().y)
		_b(kit, "roof").append(roof, Transform3D(Basis(Vector3.UP, PI * 0.5), place))
	var stacks: Array = []
	for x: Variant in _list(block, "chimneys"):
		stacks.append(_real(x) * size)
	Hd2dCityCastleExtras.chimneys(kit, area, tall, ridge, stacks)


## 比例表：键是数组时取每一项，是数时取它，缺时取 fallback（fallback 为负时为空表）。
static func _shares(source: Dictionary, key: String, fallback: float) -> Array[float]:
	var found: Array[float] = []
	var raw: Variant = source.get(key, fallback)
	if raw is Array:
		var items: Array = raw
		for item: Variant in items:
			found.append(_real(item))
	elif raw is float or raw is int:
		var single: float = _real(raw)
		if single >= 0.0:
			found.append(single)
	return found


## 南面顶沿一道压檐，再按 shares 各加一道腰线（矩形 area 的南面，墙高 tall）。
static func _bands(batch: Hd2dMeshBatch, area: Rect2, tall: float, shares: Array[float]) -> void:
	var heights: Array[float] = [tall - CORNICE.x * 0.5]
	for share: float in shares:
		heights.append(tall * share)
	for y: float in heights:
		_box(
			batch,
			Vector3(area.get_center().x, y, area.end.y + CORNICE.y * 0.5),
			Vector3(area.size.x + CORNICE.y * 2.0, CORNICE.x, CORNICE.y)
		)


## 门楼：rect 整块，open 给门洞东西两沿的 x（原版格），open_height 门洞高（含拱），deep 门洞进深（米）；
## 门洞两侧与上方是石墙，洞口一圈凸出的石框，洞底一扇木门，洞口上方一个暗色半圆当拱；南面一排尖拱窗（windows 给 x）。
## 门洞要浅（约 0.35 米）：镜头 44° 俯视，洞深 2 米时门楣挡掉门贴图上半、拱券看不见，门成黑洞（主导 2026-12-05）。
static func _gate(kit: Dictionary, gate: Dictionary, size: float) -> void:
	var area: Rect2 = _meters(_rect(gate, "rect"), size)
	var tall: float = Hd2dSceneDesc.number(gate, "height", 10.0)
	var span: Array = _list(gate, "open")
	var west: float = _real(span[0]) * size if span.size() > 1 else area.get_center().x - 0.9
	var east: float = _real(span[1]) * size if span.size() > 1 else area.get_center().x + 0.9
	var high: float = Hd2dSceneDesc.number(gate, "open_height", 3.4)
	var deep: float = Hd2dSceneDesc.number(gate, "deep", 2.0)
	var width: float = east - west
	var portal: Texture2D = _decal_image(kit, "castle_gate")
	# 有门贴图时门洞是方洞、门贴花贴在洞底（拱和门扇都画在贴图里）；没有时洞顶留半圆拱位。
	var leaf: bool = kit.get("leaves_tex") != null
	var spring: float = high if portal != null or leaf else high - width * 0.5
	var back: float = area.end.y - deep
	var stone: Hd2dMeshBatch = _b(kit, _paint_part(kit, gate, "stone"))
	var behind: Rect2 = Rect2(area.position, Vector2(area.size.x, back - area.position.y))
	_box(
		stone,
		Vector3(behind.get_center().x, tall * 0.5, behind.get_center().y),
		Vector3(behind.size.x, tall, behind.size.y)
	)
	var band_z: float = back + deep * 0.5
	_box(
		stone,
		Vector3((area.position.x + west) * 0.5, tall * 0.5, band_z),
		Vector3(west - area.position.x, tall, deep)
	)
	_box(
		stone,
		Vector3((east + area.end.x) * 0.5, tall * 0.5, band_z),
		Vector3(area.end.x - east, tall, deep)
	)
	_box(
		stone,
		Vector3((west + east) * 0.5, (spring + tall) * 0.5, band_z),
		Vector3(width, tall - spring, deep)
	)
	var middle: float = (west + east) * 0.5
	var face: float = area.end.y + FRAME.y * 0.5
	var cap: Hd2dMeshBatch = _b(kit, "cap")
	# 门洞上沿：niche 为真时是一圈大拱龛（外径约门宽 1.6 倍，主导 r7），否则是方石框。
	var lintel: float = spring + FRAME.x
	if Hd2dSceneDesc.flag(gate, "niche", false):
		var inner: float = Hd2dSceneDesc.number(gate, "niche_inner", width * 0.5 + 0.25)
		var point: float = Hd2dSceneDesc.number(gate, "point", 0.0)
		lintel = Hd2dCityCastleExtras.arch(kit, middle, area.end.y, inner, spring, point)
	else:
		for x: float in [west - FRAME.x * 0.5, east + FRAME.x * 0.5]:
			_box(
				cap,
				Vector3(x, (spring + FRAME.x) * 0.5, face),
				Vector3(FRAME.x, spring + FRAME.x, FRAME.y)
			)
		_box(
			cap,
			Vector3(middle, spring + FRAME.x * 0.5, face),
			Vector3(width + FRAME.x * 2.0, FRAME.x, FRAME.y)
		)
	if Hd2dCityPalaceGate.leaves(kit, Vector3(middle, spring, area.end.y), width):
		pass
	elif portal != null:
		var fit: float = minf(
			width / (GATE_ART.x / Hd2dCityGeometry.PIXELS_PER_METER),
			high / (GATE_ART.y / Hd2dCityGeometry.PIXELS_PER_METER)
		)
		_decal(_b(kit, "gate"), portal, Vector3(middle, 0.0, back + FACE_GAP), minf(fit, 1.0))
	else:
		_box(
			_b(kit, "wood"), Vector3(middle, spring * 0.5, back + 0.05), Vector3(width, spring, 0.1)
		)
		_half_disc(_b(kit, "dark"), Vector3(middle, spring, area.end.y + FACE_GAP), width * 0.5)
	Hd2dCityPalaceGate.sill(kit, gate, Vector3(middle, back, area.end.y), width)
	# merlons 写 false 的门楼（里斯本河岸宫，宫殿不是城堡）不立雉堞。
	for side: String in Hd2dCityCastleExtras.merlon_sides(gate):
		_edge_merlons(_b(kit, "cap"), area, side, tall, _tips(kit))
	_bands(_b(kit, "cap"), area, tall, _shares(gate, "courses", -1.0))
	var banner_top: float = Hd2dSceneDesc.number(gate, "banner_top", tall - BANNER_DROP)
	for x: Variant in _list(gate, "banners"):
		_banner(kit, Vector3(_real(x) * size, banner_top, area.end.y + FACE_GAP * 2.0))
	var bay: Dictionary = Hd2dSceneDesc.section(gate, "oriel")
	if not bay.is_empty():
		Hd2dCityCastleExtras.oriel(kit, middle, area.end.y, bay)
	if Hd2dSceneDesc.flag(gate, "crest", false):
		var crest: Vector2 = CREST
		var given: Array = _list(gate, "crest_size")
		if given.size() >= 2:
			crest = Vector2(_real(given[0]), _real(given[1]))
		var crest_y: float = lintel + (crest.y + CREST_RIM * 2.0) * 0.5 + 0.15
		if Hd2dSceneDesc.flag(gate, "crest_in_arch", false):
			# 门楼压到 7 米时（主导 r8），纹章板放进拱龛门上方的拱心，凸窗挪到拱顶以上。
			crest_y = spring + (crest.y + CREST_RIM * 2.0) * 0.5 + 0.05
		var front: Vector3 = Vector3(middle, crest_y, area.end.y + 0.06)
		var art: String = Hd2dSceneDesc.text(gate, "crest_decal", "")
		if not Hd2dCityPalaceParts.decal(kit, art, front - Vector3.UP * crest.y * 0.5):
			var rim: Vector2 = crest + Vector2.ONE * CREST_RIM * 2.0
			_box(cap, Vector3(middle, crest_y, area.end.y + 0.04), Vector3(rim.x, rim.y, 0.08))
			var plate: QuadMesh = QuadMesh.new()
			plate.size = crest
			var plate_at: Vector3 = Vector3(middle, crest_y, area.end.y + 0.09)
			# crest_plain：素面石匾（贴图未到时的占位，主导 12-06）。
			var plain: bool = Hd2dSceneDesc.flag(gate, "crest_plain", false)
			_b(kit, "white" if plain else "banner").append(plate, Transform3D(Basis(), plate_at))
	var at: float = Hd2dSceneDesc.number(gate, "window_at", 0.68)
	for x: Variant in _list(gate, "windows"):
		_window(kit, Vector3(_real(x) * size, tall * at, area.end.y + FACE_GAP), Vector3.BACK)
	for x: Variant in _list(gate, "flags"):
		var pole: Vector3 = Vector3(_real(x) * size, tall, area.end.y - 0.5)
		_flag(kit, pole, Hd2dSceneDesc.number(gate, "flag_pole", TOWER_POLE), TOWER_FLAG)
	var gable: float = Hd2dSceneDesc.number(gate, "pediment", 0.0)
	if gable > 0.0:
		Hd2dCityPalaceParts.pediment(kit, area, tall, gable)


## 圆塔：at [x, z] 圆心（原版格），radius、height 米；塔顶一道压檐、一圈雉堞、插旗（旗杆往南挪，正面机位看得到）；
## 南面两层尖拱窗；torch 给 east 或 west 时，两层窗之间朝门楼那一侧斜出一支火把（门两侧火把，照 B 向效果图）。
static func _tower(kit: Dictionary, tower: Dictionary, size: float) -> void:
	var spot: Array = _list(tower, "at")
	if spot.size() < 2:
		return
	var center: Vector3 = Vector3(_real(spot[0]) * size, 0.0, _real(spot[1]) * size)
	var radius: float = Hd2dSceneDesc.number(tower, "radius", 3.5)
	var tall: float = Hd2dSceneDesc.number(tower, "height", 11.0)
	_cylinder(kit, center, radius, tall)
	var plinth: float = Hd2dSceneDesc.number(tower, "plinth", 0.0)
	if plinth > 0.0:
		# 塔脚外撇的斜坡基座（主导第四版：细塔填不满原版大塔的占格，用基座补）。
		var base: CylinderMesh = CylinderMesh.new()
		base.top_radius = radius
		base.bottom_radius = radius + plinth
		base.height = 1.4
		base.radial_segments = ROUND_SEGMENTS
		base.rings = 1
		base.cap_bottom = false
		_b(kit, "cap").append(base, Transform3D(Basis(), center + Vector3.UP * 0.7))
	var cone: float = Hd2dSceneDesc.number(tower, "cone", 0.0)
	if cone > 0.0:
		Hd2dCityCastleExtras.cone(kit, center, radius, tall, cone)
	else:
		_ring_merlons(_b(kit, "cap"), center + Vector3.UP * tall, radius, 0.0, TAU)
	var cornice: CylinderMesh = CylinderMesh.new()
	cornice.top_radius = radius + CORNICE.y
	cornice.bottom_radius = radius + CORNICE.y
	cornice.height = CORNICE.x
	cornice.radial_segments = ROUND_SEGMENTS
	cornice.rings = 1
	cornice.cap_top = false
	cornice.cap_bottom = false
	_b(kit, "cap").append(
		cornice, Transform3D(Basis(), center + Vector3.UP * (tall - CORNICE.x * 0.5 - 0.03))
	)
	var face: Vector3 = center + Vector3(0.0, 0.0, radius + FACE_GAP)
	var shares: Array[float] = _shares(tower, "window_at", -1.0)
	if shares.is_empty():
		shares = [0.3, 0.68]
	for share: float in shares:
		_window(kit, face + Vector3.UP * tall * share, Vector3.BACK, TOWER_WINDOW)
	var side: String = Hd2dSceneDesc.text(tower, "torch", "")
	if side == "east" or side == "west":
		var turn: float = TORCH_TURN if side == "east" else -TORCH_TURN
		var out: Vector3 = Vector3(sin(turn), 0.0, cos(turn))
		var holder: Vector3 = center + out * (radius + FACE_GAP) + Vector3.UP * tall * 0.52
		var lean: Basis = Basis(Vector3.UP, turn)
		_b(kit, "dark").append(
			_cube(Vector3(0.1, 0.1, BRACKET)), Transform3D(lean, holder + out * BRACKET * 0.5)
		)
		var tip: Vector3 = holder + out * BRACKET
		var turned: Basis = Basis(Vector3.UP, PI * 0.25)
		_box(_b(kit, "dark"), tip + Vector3.UP * BRAZIER.y * 0.5, BRAZIER)
		var flame: Vector3 = tip + Vector3.UP * (BRAZIER.y + FLAME.y * 0.5)
		_b(kit, "fire").append(_cube(FLAME), Transform3D(turned, flame))
		var core: Vector3 = tip + Vector3.UP * (BRAZIER.y + FLAME.y * 0.35 + FLAME_CORE.y * 0.5)
		_b(kit, "core").append(_cube(FLAME_CORE), Transform3D(turned, core))
	if Hd2dSceneDesc.flag(tower, "flag", true):
		var pole: Vector3 = center + Vector3(0.0, tall, radius * FLAG_SHIFT)
		if cone > 0.0:
			pole = center + Vector3.UP * (tall + cone - 0.2)
		_flag(kit, pole, TOWER_POLE, TOWER_FLAG)


## 纵向长幡（国旗贴图，朝南贴在墙前），顶边中点在 top，上沿一根横杆。
static func _banner(kit: Dictionary, top: Vector3) -> void:
	var cloth: QuadMesh = QuadMesh.new()
	cloth.size = BANNER
	_b(kit, "banner").append(cloth, Transform3D(Basis(), top - Vector3.UP * BANNER.y * 0.5))
	var rod: Vector3 = top + Vector3(0.0, 0.05, 0.03)
	_box(_b(kit, "pole"), rod, Vector3(BANNER.x + 0.3, 0.08, 0.08))


## 受光的布面材质（长幡）：不同于旗面的不受光，贴在墙上随墙明暗。
## 有贴图时它和旗面都按 alpha 裁剪（阈值默认 0.5）：旗贴图透明像素带颜色，不裁会漏边（RC-457 第二批，主导 12-06）。
static func _cloth(texture: Texture2D) -> StandardMaterial3D:
	var surface: StandardMaterial3D = StandardMaterial3D.new()
	surface.albedo_color = Color.WHITE if texture != null else Color("c8102e")
	surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.roughness = 1.0
	if texture != null:
		surface.albedo_texture = texture
		surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	return surface


## 旗杆与旗面（旗面朝南，挂在杆东侧）；pole 杆高、cloth 旗面尺寸（米）。
static func _flag(
	kit: Dictionary, base: Vector3, pole: float = POLE, cloth_size: Vector2 = FLAG
) -> void:
	_box(_b(kit, "pole"), base + Vector3.UP * pole * 0.5, Vector3(0.08, pole, 0.08))
	var cloth: QuadMesh = QuadMesh.new()
	cloth.size = cloth_size
	var at: Vector3 = (
		base + Vector3(cloth_size.x * 0.5 + 0.04, pole - cloth_size.y * 0.5 - 0.1, 0.0)
	)
	_b(kit, "flag").append(cloth, Transform3D(Basis(), at))


## 矩形一条边上的矮护墙与雉堞（north、south、east、west），转角处都是雉堞；雉堞立在护墙顶上。
static func _edge_merlons(
	batch: Hd2dMeshBatch, area: Rect2, side: String, top: float, tip: String = ""
) -> void:
	var a: Vector2
	var b: Vector2
	match side:
		"north":
			a = Vector2(area.position.x, area.position.y + EDGE)
			b = Vector2(area.end.x, area.position.y + EDGE)
		"south":
			a = Vector2(area.position.x, area.end.y - EDGE)
			b = Vector2(area.end.x, area.end.y - EDGE)
		"west":
			a = Vector2(area.position.x + EDGE, area.position.y)
			b = Vector2(area.position.x + EDGE, area.end.y)
		"east":
			a = Vector2(area.end.x - EDGE, area.position.y)
			b = Vector2(area.end.x - EDGE, area.end.y)
		_:
			return
	var along: Vector2 = (b - a).normalized()
	var turn: Basis = Basis(Vector3.UP, -atan2(along.y, along.x))
	_parapet(batch, a, b, top)
	var length: float = a.distance_to(b) - MERLON.x
	if length <= 0.0:
		return
	var count: int = maxi(1, roundi(length / (MERLON.x + GAP)))
	var high: float = top + PARAPET.x + MERLON.y * 0.5
	for index: int in count + 1:
		var spot: Vector2 = a + along * (MERLON.x * 0.5 + length * index / count)
		var place: Transform3D = Transform3D(turn, Vector3(spot.x, high, spot.y))
		if tip == "swallowtail":
			Hd2dCityPalaceParts.fork(batch, place)
			continue
		batch.append(_merlon(), place)
		if tip == "pointed":
			Hd2dCityPalaceParts.tip(batch, place)


## 矩形一条边上只立矮护墙（走道内沿，设计依据第一条：外沿垛口、内沿矮护墙）。
static func _edge_parapet(batch: Hd2dMeshBatch, area: Rect2, side: String, top: float) -> void:
	var inset: float = EDGE
	match side:
		"north":
			_parapet(
				batch,
				Vector2(area.position.x, area.position.y + inset),
				Vector2(area.end.x, area.position.y + inset),
				top
			)
		"south":
			_parapet(
				batch,
				Vector2(area.position.x, area.end.y - inset),
				Vector2(area.end.x, area.end.y - inset),
				top
			)
		"west":
			_parapet(
				batch,
				Vector2(area.position.x + inset, area.position.y),
				Vector2(area.position.x + inset, area.end.y),
				top
			)
		"east":
			_parapet(
				batch,
				Vector2(area.end.x - inset, area.position.y),
				Vector2(area.end.x - inset, area.end.y),
				top
			)


## a–b 一段矮护墙（墙顶 top 起 PARAPET.x 高、PARAPET.y 厚，中线 a–b）。
static func _parapet(batch: Hd2dMeshBatch, a: Vector2, b: Vector2, top: float) -> void:
	var length: float = a.distance_to(b)
	if length <= 0.0:
		return
	var along: Vector2 = (b - a) / length
	var middle: Vector2 = (a + b) * 0.5
	var wall: BoxMesh = BoxMesh.new()
	wall.size = Vector3(length, PARAPET.x, PARAPET.y)
	var place: Vector3 = Vector3(middle.x, top + PARAPET.x * 0.5, middle.y)
	batch.append(wall, Transform3D(Basis(Vector3.UP, -atan2(along.y, along.x)), place))


## 圆周上 from–to（弧度，0 朝东，PI/2 朝南）一段的矮护墙与雉堞，离外沿 EDGE 米；雉堞切向排、沿弧等距。
static func _ring_merlons(
	batch: Hd2dMeshBatch,
	center: Vector3,
	radius: float,
	from: float,
	to: float,
	pitch: float = MERLON.x + GAP
) -> void:
	var ring: float = radius - EDGE
	var count: int = maxi(2, roundi(ring * (to - from) / pitch))
	var closed: bool = is_equal_approx(to - from, TAU)
	var steps: int = count if closed else count + 1
	var at: Vector2 = Vector2(center.x, center.z)
	var bend: int = ROUND_SEGMENTS * 2
	for index: int in bend:
		var a0: float = from + (to - from) * index / bend
		var a1: float = from + (to - from) * (index + 1) / bend
		var p0: Vector2 = Vector2(cos(a0), sin(a0)) * ring
		var p1: Vector2 = Vector2(cos(a1), sin(a1)) * ring
		var grow: Vector2 = (p1 - p0).normalized() * PARAPET.y * 0.25
		_parapet(batch, at + p0 - grow, at + p1 + grow, center.y)
	var high: float = PARAPET.x + MERLON.y * 0.5
	for index: int in steps:
		var angle: float = from + (to - from) * index / count
		var spot: Vector3 = center + Vector3(cos(angle) * ring, high, sin(angle) * ring)
		batch.append(_merlon(), Transform3D(Basis(Vector3.UP, -angle + PI * 0.5), spot))


static func _merlon() -> BoxMesh:
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(MERLON.x, MERLON.y, MERLON.z)
	return box


## 窗：有 castle_window 贴图时贴花（底边在窗直段下沿），没有时用尖拱窗几何。
static func _window(kit: Dictionary, at: Vector3, normal: Vector3, scale: float = 1.0) -> void:
	# castle.window_all（伊斯坦布尔）：塔窗等也用本城 window_decal 正式窗贴图，按 scale 缩放、窗心对准 at。
	var key: String = kit.get("window_key", "") if kit.get("window_all", false) else ""
	var textures: Dictionary = kit.get("decal_tex", {})
	if textures.has(key):
		var art: Texture2D = textures[key]
		var tall: float = art.get_size().y / Hd2dCityGeometry.PIXELS_PER_METER * scale
		_decal(_b(kit, "decal_" + key), art, at - Vector3.UP * tall * 0.5, scale)
		return
	var image: Texture2D = _decal_image(kit, "castle_window")
	if image == null:
		# 没有窗贴图的城（南欧各王宫）用深色玻璃（主导 12-06：不要亮蓝）。
		_lancet(_b(kit, "pane"), at, normal)
		return
	_decal(_b(kit, "window"), image, at - Vector3.UP * LANCET.y * 0.5 * scale, scale)


## 十字箭孔：有 castle_slit 贴图时贴花（十字在画布内底边居中、CROSS.x 米见方，中心对准 at），没有时用暗色十字几何。
static func _slit(kit: Dictionary, at: Vector3) -> void:
	var image: Texture2D = _decal_image(kit, "castle_slit")
	if image == null:
		_cross(_b(kit, "dark"), at)
		return
	_decal(_b(kit, "slit"), image, at - Vector3.UP * CROSS.x * 0.5)


## 朝南的贴花方片：按贴图原尺寸（每米 64 像素）乘 scale，底边中点在 bottom。
static func _decal(
	batch: Hd2dMeshBatch, image: Texture2D, bottom: Vector3, scale: float = 1.0
) -> void:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = image.get_size() / Hd2dCityGeometry.PIXELS_PER_METER * scale
	batch.append(quad, Transform3D(Basis(), bottom + Vector3.UP * quad.size.y * 0.5))


## 尖拱窗：直段方块加上方半圆（贴在 normal 朝向的墙面上，只做朝南）。
static func _lancet(batch: Hd2dMeshBatch, at: Vector3, _normal: Vector3) -> void:
	_box(batch, at, Vector3(LANCET.x, LANCET.y, 0.04))
	_half_disc(batch, at + Vector3.UP * LANCET.y * 0.5, LANCET.x * 0.5)


## 十字箭孔（朝南墙面）。
static func _cross(batch: Hd2dMeshBatch, at: Vector3) -> void:
	_box(batch, at, Vector3(CROSS.y, CROSS.x, 0.04))
	_box(batch, at + Vector3.UP * CROSS.x * 0.15, Vector3(CROSS.x * 0.7, CROSS.y, 0.04))


## 竖立的薄半圆（圆心在 at，朝南，上半圆）。
static func _half_disc(batch: Hd2dMeshBatch, at: Vector3, radius: float) -> void:
	var disc: CylinderMesh = CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.04
	disc.radial_segments = 16
	disc.rings = 1
	# 圆柱轴转到南北向；下半截藏在直段或墙里，看起来是半圆。
	batch.append(disc, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), at))


## 圆柱（圆塔）：侧面自己出网格（_arc_side），顶面是一片薄圆盘，并进石墙（墙顶走道贴图）。
static func _cylinder(kit: Dictionary, base: Vector3, radius: float, tall: float) -> void:
	_arc_side(kit, base, radius, tall, 0.0, TAU, false)
	_disc(kit, base + Vector3.UP * tall, radius)


## 圆顶面铺走道石板：贴图坐标取世界 x、z（米），和墙顶走道同一套石板（r9 自审：按极坐标铺远看像树桩年轮）；
## 法线一律朝上（主导 r7：圆塔顶不再有放射状三角明暗）。
static func _disc(kit: Dictionary, center: Vector3, radius: float) -> void:
	var disc: Dictionary = kit["disc"]
	var vertices: PackedVector3Array = disc["vertices"]
	var normals: PackedVector3Array = disc["normals"]
	var uvs: PackedVector2Array = disc["uvs"]
	var indices: PackedInt32Array = disc["indices"]
	var rings: int = maxi(1, ceili(radius / 1.2))
	var first: int = vertices.size()
	for ring: int in rings + 1:
		var reach: float = maxf(0.05, radius * ring / rings)
		for index: int in ROUND_SEGMENTS + 1:
			var angle: float = TAU * index / ROUND_SEGMENTS
			var spot: Vector3 = center + Vector3(cos(angle), 0.0, sin(angle)) * reach
			vertices.append(spot)
			normals.append(Vector3.UP)
			uvs.append(Vector2(spot.x, spot.z))
	var row: int = ROUND_SEGMENTS + 1
	for ring: int in rings:
		for index: int in ROUND_SEGMENTS:
			var a: int = first + ring * row + index
			var b: int = a + row
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	disc["vertices"] = vertices
	disc["normals"] = normals
	disc["uvs"] = uvs
	disc["indices"] = indices


## 圆柱面一段（from–to 弧度，0 朝东、PI/2 朝南）：贴图坐标按周长展开（米），砖缝和平墙一样水平，不用世界坐标
## 投影（投到圆柱面上砖缝会斜）。inward 为真时面朝圆心（前庭矮墙的内侧）。
static func _arc_side(
	kit: Dictionary, base: Vector3, radius: float, tall: float, from: float, to: float, inward: bool
) -> void:
	var round: Dictionary = kit["round"]
	var vertices: PackedVector3Array = round["vertices"]
	var normals: PackedVector3Array = round["normals"]
	var uvs: PackedVector2Array = round["uvs"]
	var indices: PackedInt32Array = round["indices"]
	var first: int = vertices.size()
	var steps: int = maxi(2, ceili(ROUND_SEGMENTS * (to - from) / TAU))
	for index: int in steps + 1:
		var angle: float = from + (to - from) * index / steps
		var out: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		for y: float in [0.0, tall]:
			vertices.append(base + out * radius + Vector3.UP * y)
			normals.append(-out if inward else out)
			uvs.append(Vector2(radius * angle, -(base.y + y)))
	for index: int in steps:
		var a: int = first + index * 2
		if inward:
			indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 2, a + 1, a + 3]))
		else:
			indices.append_array(PackedInt32Array([a, a + 2, a + 1, a + 2, a + 3, a + 1]))
	round["vertices"] = vertices
	round["normals"] = normals
	round["uvs"] = uvs
	round["indices"] = indices


## 圆柱侧面网格与材质（墙身贴图按网格坐标平铺，同民居墙面）；没有圆柱时为空。
static func _uv_node(
	geometry: Hd2dCityGeometry, round: Dictionary, wall: Texture2D, tint: Color, tile: float
) -> MeshInstance3D:
	var vertices: PackedVector3Array = round["vertices"]
	if vertices.is_empty():
		return null
	var normals: PackedVector3Array = round["normals"]
	var uvs: PackedVector2Array = round["uvs"]
	var indices: PackedInt32Array = round["indices"]
	if not Hd2dMeshCheck.arrays_ok(vertices, normals, uvs, indices, "Castle_uv"):
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = round["normals"]
	arrays[Mesh.ARRAY_TEX_UV] = round["uvs"]
	arrays[Mesh.ARRAY_INDEX] = round["indices"]
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var surface: ShaderMaterial = ShaderMaterial.new()
	surface.shader = Hd2dCityGeometry.FADE_SHADER
	surface.set_shader_parameter(&"albedo", tint)
	surface.set_shader_parameter(&"use_texture", false)
	surface.set_shader_parameter(&"use_uv_tiling", wall != null)
	surface.set_shader_parameter(&"use_mesh_uv", false)
	surface.set_shader_parameter(&"use_vertex_color", false)
	if wall != null:
		surface.set_shader_parameter(&"albedo_texture", wall)
		var meters: float = Hd2dCityGeometry.TILE_METERS * geometry.cell_size
		surface.set_shader_parameter(&"tile_meters", tile if tile > 0.0 else meters)
		Hd2dCityGrazing.apply(surface, wall)
		Hd2dCityGrazing.apply_mipmaps(surface, wall)
	geometry.fade_materials.append(surface)
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = surface
	node.set_meta(&"chunk", "castle")
	return node


static func _box(batch: Hd2dMeshBatch, at: Vector3, size: Vector3) -> void:
	batch.append(_cube(size), Transform3D(Basis(), at))


static func _cube(size: Vector3) -> BoxMesh:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	return box


static func _add(
	nodes: Array[MeshInstance3D], kit: Dictionary, part: String, surface: Material
) -> void:
	var batch: Hd2dMeshBatch = kit[part]
	if batch.is_empty():
		return
	if not batch.check("Castle_" + part):
		return
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Castle_" + part
	node.mesh = batch.commit()
	node.material_override = surface
	node.set_meta(&"chunk", "castle")
	nodes.append(node)


## 墙身贴图：本区 castle_wall；没有时用 stone_fallback（完整美术 id，临时替代）。
static func _wall(geometry: Hd2dCityGeometry, castle: Dictionary) -> Texture2D:
	var named: String = Hd2dSceneDesc.text(castle, "wall_mat", "")
	if not named.is_empty() and geometry.art_texture("mat", named) != null:
		return geometry.art_texture("mat", named)
	var texture: Texture2D = Hd2dCityPalaceGate.castle_art(geometry, castle, "mat", "castle_wall")
	if texture != null:
		return texture
	var fallback: String = Hd2dSceneDesc.text(castle, "stone_fallback", "")
	if fallback.is_empty():
		return null
	return Hd2dCityArt.texture(geometry, StringName(fallback))


## 墙色：正式贴图到了用原色；临时替代贴图乘 stone_tint（调成灰白）。
static func _tint(geometry: Hd2dCityGeometry, castle: Dictionary) -> Color:
	var named: String = Hd2dSceneDesc.text(castle, "wall_mat", "")
	if not named.is_empty() and geometry.art_texture("mat", named) != null:
		return Color.WHITE
	if Hd2dCityPalaceGate.castle_art(geometry, castle, "mat", "castle_wall") != null:
		return Color.WHITE
	return Hd2dSceneDesc.color(castle, "stone_tint", Color.WHITE)


## 城堡专用贴图（castle_* 墙、走道、压檐与窗、箭孔、门贴花）：castle_art 写 false 的城（南欧各王宫，本区没有
## 这套图）不去查，直接用 stone_fallback、几何窗与木门，不记缺图。
static func _or(texture: Texture2D, fallback: Texture2D) -> Texture2D:
	return texture if texture != null else fallback


static func _flag_texture(geometry: Hd2dCityGeometry, castle: Dictionary) -> Texture2D:
	var id: String = Hd2dSceneDesc.text(castle, "flag", "")
	if id.is_empty() or geometry.art == null:
		return null
	return geometry.art.resolve(StringName(id), &"shared") as Texture2D


static func _unshaded(color: Color, texture: Texture2D) -> StandardMaterial3D:
	var surface: StandardMaterial3D = StandardMaterial3D.new()
	surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.albedo_color = color
	surface.cull_mode = BaseMaterial3D.CULL_DISABLED
	if texture != null:
		surface.albedo_texture = texture
		surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	return surface


static func _decal_image(kit: Dictionary, key: String) -> Texture2D:
	var decals: Dictionary = kit["decals"]
	return decals[key]


## 本城雉堞样式（castle.merlon_style：pointed 尖顶，塞维利亚；swallowtail 燕尾，热那亚；空为方垛）。
static func _tips(kit: Dictionary) -> String:
	var tip: String = kit.get("tip", "")
	return tip


## 染色批次名：source 写了 paint（castle.paints 里的名字）且有那一批时取 paint_名，否则 fallback。
static func _paint_part(kit: Dictionary, source: Dictionary, fallback: String) -> String:
	var name: String = Hd2dSceneDesc.text(source, "paint", "")
	var part: String = "paint_" + name
	return part if not name.is_empty() and kit.has(part) else fallback


static func _b(kit: Dictionary, part: String) -> Hd2dMeshBatch:
	return kit[part]


static func _list(source: Dictionary, key: String) -> Array:
	var raw: Variant = source.get(key, [])
	return raw if raw is Array else []


static func _real(value: Variant) -> float:
	if value is float:
		var real: float = value
		return real
	if value is int:
		var whole: int = value
		return whole
	return 0.0


static func _rect(source: Dictionary, key: String) -> Rect2i:
	var raw: Array = _list(source, key)
	if raw.size() < 4:
		return Rect2i()
	return Rect2i(int(_real(raw[0])), int(_real(raw[1])), int(_real(raw[2])), int(_real(raw[3])))


static func _rects(source: Dictionary, key: String) -> Array[Rect2i]:
	var found: Array[Rect2i] = []
	for item: Variant in _list(source, key):
		var raw: Array = item if item is Array else []
		if raw.size() >= 4:
			found.append(
				Rect2i(
					int(_real(raw[0])), int(_real(raw[1])), int(_real(raw[2])), int(_real(raw[3]))
				)
			)
	return found


static func _meters(cells: Rect2i, size: float) -> Rect2:
	return Rect2(Vector2(cells.position) * size, Vector2(cells.size) * size)
