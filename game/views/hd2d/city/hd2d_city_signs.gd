# hd2d-city.md §4.5、用户 2026-10-19 选定方案 B：门旁铁架挂牌。参数全部来自 content/hd2d/city_signs.json。
# 门位（core 的 CityMapDef.doors）→ 建筑号 → 设施键（FacilityMenuFlow.BUILDINGS、FacilityView.icon_key）。
# 2026-10-20 用户要求改为 3D 低模（docs/art/sign-models.md）：铁臂、斜撑、横条、吊链、吊环与有厚度的木牌板，
# 牌面图贴在正反两面，铁件与侧边用世界坐标平铺材质；受光、投影，随主角与建筑一起半透明。不改任何规则状态。
class_name Hd2dCitySigns
extends RefCounted

const FALLBACK_TEXTURE_SIZE: int = 64
## 遮挡半透明的视深余量（米）：城市视图以主角头部为圆心给挂牌单独做小圆淡出（Hd2dCityView.SIGN_FADE_HEAD_M），
## 牌板比头部近出这么多且盖到头部附近时淡出。2026-10-25 起人物按俯角拉伸，站在挂牌正下方时牌板挡脸，
## 由原来的 3.5（只在人物走到房子后面时淡出）改为 0.08。墙与烟囱用着色器默认的 0.5。
const FADE_DEPTH_MARGIN: float = 0.08
## 牌板两侧都放不下时，铁臂离户角至少这么远（米）。
const WALL_MARGIN: float = 0.15
## 9.41 挂点搜索：铁臂根部离门洞或门框外沿至少这么远（米）。
const ROOT_GAP: float = 0.15
## 9.41 挂点搜索的步长与往外最多再放的距离（米）。
const OFFSET_STEP: float = 0.1
const OUTWARD_MAX: float = 1.5
## 墙顶要比铁臂高出这么多（米）；露天棚铁臂贴檐口下沿也留这么多。
const ARM_HEADROOM: float = 0.05

var desc: Dictionary
var resolver: ArtResolver
var cell_size: float = 1.0
## 门位 → 挂牌所在墙面的 z（米）；由城市几何给出（见 Hd2dCityGeometry.sign_wall_front），未给时按两脚格南沿。
var wall_front: Callable = Callable()
## 设施门框半宽（米），键为 (门位凹口左格列, 户的 z1)；由城市几何给出（Hd2dCityGeometry.gate_halves），
## 挂牌挂在门框外（主导转用户 2026-10-27：挂牌压在门框右半边上，门框看着偏左）。
var gate_halves: Dictionary = {}
## 门位 → 门所在那户正面墙的东西两端（米）；由城市几何给出（Hd2dCitySigns.house_span 绑定城市几何），未给时不限位。
var wall_span: Callable = Callable()
## 门位 → 挂牌离地高度（米）；由城市几何给出（Hd2dCityHouseNative.sign_height），未给时为 0。
var wall_height: Callable = Callable()
## (门位, 铁臂根部 x) → Vector2(墙面前沿 z, 墙顶高)，没有墙时为 NAN（Hd2dCitySignWall.face 绑定城市几何）；
## 未给时不查墙（9.41：铁臂根部必须落在墙上）。
var wall_at: Callable = Callable()
## 门位 → 门所在模型户配置项里的 sign 段（Hd2dCitySigns.model_sign 绑定城市几何）；未给或没写时为空表。
## 中国 A 推广（主导 2026-11-20：码头屋窄，锚牌压住门左窗）：side 为 left／right（门左、门右 offset_m 米）或
## corner（挂在本户较宽一侧的墙角里 WALL_MARGIN），lift_m 抬高挂点；不写 sign 的户照原规则。
var sign_rule: Callable = Callable()
## 露天棚的门位（Hd2dCityGeometry.open_doors，与几何共用同一个字典）：挂牌挂在棚右前檐柱上（9.41）。
var open_doors: Dictionary = {}
## 遮挡半透明材质列表；城市视图传入挂牌专用的列表（以主角头部为圆心），侧视取景传入城市几何的列表。
var fade_materials: Array[ShaderMaterial] = []
## 材质缓存：iron、wood 与各牌面键共用一份。
var _materials: Dictionary = {}


func _init(params: Dictionary, art: ArtResolver, meters: float = 1.0) -> void:
	desc = params
	resolver = art
	cell_size = meters


## 门位对应的挂牌键；没有挂牌（如建筑 7、未登记的键）时返回空。
func key_for(building_id: int, tileset: int) -> StringName:
	if building_id < 0 or building_id >= FacilityMenuFlow.BUILDINGS.size():
		return &""
	var key: StringName = FacilityView.icon_key(FacilityMenuFlow.BUILDINGS[building_id], tileset)
	var keys: Variant = desc.get("keys", [])
	if keys is Array:
		var listed: Array = keys
		if listed.has(String(key)):
			return key
	return &""


## 有效门位：在地图内（含人物两脚所在的下一行）且 core 的首匹配就是该建筑。
## 原版无效门记为 0/0 或含 FF（如 255,255），door_at 仍会精确匹配，须先排除：地图外坐标，以及 0/0（补给港地图
## 只有码头是真门，其余都写 0/0，首匹配的交易所曾在海港地图上标到左上角框外）。
static func is_valid_door(map: CityMapDef, cell: Vector2i, building: int) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x + 1 >= map.width or cell.y + 1 >= map.height:
		return false
	if cell == Vector2i.ZERO:
		return false
	return CityMapRules.door_at(map, cell) == building


## 门位挂点（米）：人物站门位时两脚之间的水平中心；墙面取挂牌那一列建筑的实际前沿（门两侧墙比门面
## 往南凸出时挂在凸出的墙面上，不嵌进墙里），没有几何时按两脚格的南沿。
func anchor(door: Vector2i) -> Vector3:
	if open_doors.has(door):
		return _shed_anchor(door)
	var front: float = (door.y + 2.0) * cell_size
	if wall_front.is_valid():
		front = wall_front.call(door)
	if wall_at.is_valid():
		var wall: Vector2 = wall_at.call(door, (door.x + 1.0) * cell_size + _side_offset(door))
		if not is_nan(wall.x):
			front = wall.x
	var height: float = 0.0
	if wall_height.is_valid():
		height = wall_height.call(door)
	height += Hd2dSceneDesc.number(_rule(door), "lift_m", 0.0)
	return Vector3((door.x + 1.0) * cell_size, height, front)


## 门所在模型户的 sign 段（没有时为空表）。
func _rule(door: Vector2i) -> Dictionary:
	if not sign_rule.is_valid():
		return {}
	var found: Variant = sign_rule.call(door)
	return found if found is Dictionary else {}


func build(map: CityMapDef) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Signs"
	if desc.is_empty():
		return root
	for door: Dictionary in map.doors:
		var x: int = door["x"]
		var y: int = door["y"]
		var building: int = door["building_id"]
		if not is_valid_door(map, Vector2i(x, y), building):
			continue
		var key: StringName = key_for(building, map.tileset_id)
		if key.is_empty():
			continue
		var sign: Node3D = build_one(key, anchor(Vector2i(x, y)), _side_offset(Vector2i(x, y)))
		sign.name = "Sign_%d_%s" % [building, key]
		sign.set_meta(&"building_id", building)
		sign.set_meta(&"key", key)
		root.add_child(sign)
	return root


## 一块挂牌：以挂点为原点，+x 向右、+z 朝镜头（墙外）。尺寸见 docs/art/sign-models.md。
## 挂点右偏（米）：默认 hang.side_offset_m；门有石拱门框时牌板内沿离门框外沿 hang.frame_gap_m。
func _side_offset(door: Vector2i) -> float:
	if open_doors.has(door):
		return Hd2dCityHouseNative.SHELTER.x * Hd2dCityHouseNative.SHELTER_CORNER * cell_size
	var hang: Dictionary = Hd2dSceneDesc.section(desc, "hang")
	var offset: float = Hd2dSceneDesc.number(hang, "side_offset_m", 1.6)
	var rule: Dictionary = _rule(door)
	if not rule.is_empty():
		var custom: float = Hd2dSceneDesc.number(rule, "offset_m", offset)
		match Hd2dSceneDesc.text(rule, "side", ""):
			"left":
				return -custom
			"right":
				return custom
			"corner":
				return _corner(door, custom)
	var frame: float = 0.0
	for rise: int in range(1, 4):
		var half: float = gate_halves.get(Vector2i(door.x, door.y + rise), 0.0)
		frame = maxf(frame, half)
	var board: float = Hd2dSceneDesc.number(Hd2dSceneDesc.section(hang, "board"), "width_m", 1.2)
	if frame > 0.0:
		offset = maxf(offset, frame + Hd2dSceneDesc.number(hang, "frame_gap_m", 0.1) + board * 0.5)
	var fitted: float = _fit_wall(door, offset, board)
	var placed: float = _on_wall(door, fitted, maxf(frame, cell_size) + ROOT_GAP)
	if frame > cell_size and not _holds_any(door, placed):
		# 门框比户墙还宽（伊斯兰大拱门）：门框外放不下时挂在门框所在的墙面上，只让开门洞。
		placed = _on_wall(door, fitted, cell_size + ROOT_GAP)
	return placed


## sign.side=corner：铁臂根部挂在本户较宽一侧的墙角里 WALL_MARGIN；不知道户墙两端时按 fallback 挂门右。
func _corner(door: Vector2i, fallback: float) -> float:
	if not wall_span.is_valid():
		return fallback
	var span: Vector2 = wall_span.call(door)
	if is_inf(span.x) or is_inf(span.y):
		return fallback
	var center: float = (door.x + 1.0) * cell_size
	var east: float = span.y - center
	var west: float = center - span.x
	if east >= west:
		return east - WALL_MARGIN
	return -(west - WALL_MARGIN)


## 9.41：铁臂根部要落在墙上，墙顶高过铁臂（不悬在户角外、不落在岸沿或矮拱上）。原挂点不行时先在同侧往门收、
## 再往外放，再换另一侧，每步 OFFSET_STEP 米；离门中心不小于 nearest（门框或门洞外沿再留 ROOT_GAP）。都不行时照旧。
func _on_wall(door: Vector2i, offset: float, nearest: float) -> float:
	if not wall_at.is_valid() or _holds(door, offset):
		return offset
	var start: float = absf(offset)
	var first: float = signf(offset) if offset != 0.0 else 1.0
	for sign: float in [first, -first]:
		var steps: Array[float] = []
		var inward: float = start
		while inward >= nearest - 0.001:
			steps.append(inward)
			inward -= OFFSET_STEP
		for index: int in range(1, int(OUTWARD_MAX / OFFSET_STEP) + 1):
			steps.append(start + index * OFFSET_STEP)
		for reach: float in steps:
			if _holds(door, sign * reach):
				return sign * reach
	return offset


func _holds_any(door: Vector2i, offset: float) -> bool:
	return not wall_at.is_valid() or _holds(door, offset)


## 挂点右偏 offset 时铁臂根部落在墙上，且墙顶不低于铁臂。
func _holds(door: Vector2i, offset: float) -> bool:
	var wall: Vector2 = wall_at.call(door, (door.x + 1.0) * cell_size + offset)
	if is_nan(wall.x):
		return false
	var arm: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(desc, "hang"), "arm")
	return wall.y >= Hd2dSceneDesc.number(arm, "height_m", 3.05) + ARM_HEADROOM


## 露天棚：挂点在棚右前檐柱的南面；这根柱加高伸出棚檐（Hd2dCityHouseNative.SHELTER_SIGN_POST），
## 铁臂和墙上一样按 3.05 米挂（用户 2026-11-09 定）。
func _shed_anchor(door: Vector2i) -> Vector3:
	var post: float = (
		door.y * cell_size
		+ Hd2dCityHouseNative.SHELTER.y * Hd2dCityHouseNative.SHELTER_CORNER * cell_size
		+ Hd2dCityHouseNative.POST * 0.5
	)
	return Vector3((door.x + 1.0) * cell_size, 0.0, post)


## 挂牌与城市几何互相接上：挂牌取几何给的墙面、门框与户墙两端；几何开窗前取挂牌的牌板范围（sign_slot），
## 窗让开牌板（主导转用户 2026-11-04：巴拿马城挂牌压住半扇窗）。几何 build 之前调用；sign_slot 不持有 maker，
## 后台搭建时调用方要保住 maker（Hd2dCityView._slot_maker）。
static func bind_to(maker: Hd2dCitySigns, geometry: Hd2dCityGeometry) -> void:
	maker.wall_front = geometry.sign_wall_front
	maker.gate_halves = geometry.gate_halves
	maker.wall_span = house_span.bind(geometry)
	maker.wall_height = Hd2dCityHouseNative.sign_height.bind(geometry)
	maker.wall_at = Hd2dCitySignWall.face.bind(geometry)
	maker.sign_rule = model_sign.bind(geometry)
	maker.open_doors = geometry.open_doors
	geometry.sign_slot = maker.board_range


## 门位挂牌牌板的东西两端（米）；不限位（新大陆以外）时为 Vector2.ZERO，开窗不让。
func board_range(door: Vector2i) -> Vector2:
	if not wall_span.is_valid():
		return Vector2.ZERO
	var span: Vector2 = wall_span.call(door)
	if is_inf(span.y):
		return Vector2.ZERO
	var hang: Dictionary = Hd2dSceneDesc.section(desc, "hang")
	var half: float = (
		Hd2dSceneDesc.number(Hd2dSceneDesc.section(hang, "board"), "width_m", 1.2) * 0.5
	)
	var x: float = anchor(door).x + _side_offset(door)
	return Vector2(x - half, x + half)


## 门所在那户正面墙的东西两端（米，x 为西端、y 为东端）；门不归户或分户规则没开 door_safe（新大陆以外）时不限位，
## 门所在那户换成外部模型时例外（_model_house_at）。
static func house_span(door: Vector2i, geometry: Hd2dCityGeometry) -> Vector2:
	var house: Hd2dCityHouses.House = _house_at(door, geometry)
	return Vector2(-INF, INF) if house == null else Vector2(house.wx0, house.wx1)


## 门所在那户换成了外部模型、且模型配置项写了 sign 段时返回那一段，否则空表。
static func model_sign(door: Vector2i, geometry: Hd2dCityGeometry) -> Dictionary:
	var house: Hd2dCityHouses.House = _house_at(door, geometry)
	if house == null or not Hd2dCityHouseModels.has(house):
		return {}
	var entry: Variant = house.get_meta(Hd2dCityHouseModels.META)
	var table: Dictionary = entry if entry is Dictionary else {}
	return Hd2dSceneDesc.section(table, "sign")


## 门所在那户正面墙上各门窗洞的东西两端（米）；门不归户或没开 door_safe 时为空。
static func house_openings(door: Vector2i, geometry: Hd2dCityGeometry) -> Array[Vector2]:
	var found: Array[Vector2] = []
	var house: Hd2dCityHouses.House = _house_at(door, geometry)
	if house == null or not geometry.openings.has(house):
		return found
	var holes: Array[Rect2] = geometry.openings[house]
	for hole: Rect2 in holes:
		found.append(Vector2(house.wx0 + hole.position.x, house.wx0 + hole.end.x))
	return found


static func _house_at(door: Vector2i, geometry: Hd2dCityGeometry) -> Hd2dCityHouses.House:
	if not Hd2dSceneDesc.flag(geometry.houses.spec, "door_safe", false):
		return _model_house_at(door, geometry)
	var row: int = geometry.door_face(door).y
	for column: int in [door.x + 2, door.x - 1]:
		var cell: Vector2i = Vector2i(column, row)
		if geometry.houses._covered.has(cell):
			var house: Hd2dCityHouses.House = geometry.houses._covered[cell]
			return house
	return null


## 没开 door_safe 的样式里，门所在那户换成了外部模型（Hd2dCityHouseModels）时也按户限位（主导 2026-11-20，
## 澳门中国 A 试产：码头屋窄，挂牌右偏 1.6 米挂到了右邻那户墙前）：取盖住门两格（门位与右一列）的户，
## 门所在行与门上一行都找；不是模型户时照旧不限位，程序盒体各区的挂牌不变。
static func _model_house_at(door: Vector2i, geometry: Hd2dCityGeometry) -> Hd2dCityHouses.House:
	var covered: Dictionary = geometry.houses._covered
	for row: int in [geometry.door_face(door).y, door.y, door.y - 1]:
		for column: int in [door.x, door.x + 1]:
			var cell: Vector2i = Vector2i(column, row)
			if not covered.has(cell):
				continue
			var house: Hd2dCityHouses.House = covered[cell]
			if Hd2dCityHouseModels.has(house):
				return house
	return null


## 挂牌挂在门所在那户的墙上（主导转用户 2026-11-04：巴拿马城挂牌伸出户角）：先求整块牌板落在本户墙前（东侧优先），
## 再求铁臂落在本户墙上、牌板伸出户角；两侧铁臂都落不到墙上时挂在墙面较宽的一侧，铁臂收进户角里 WALL_MARGIN。
## 门窗反过来让开牌板（board_range）。
func _fit_wall(door: Vector2i, offset: float, board: float) -> float:
	if not wall_span.is_valid():
		return offset
	var span: Vector2 = wall_span.call(door)
	var center: float = (door.x + 1.0) * cell_size
	var east: float = span.y - center
	var west: float = center - span.x
	for reach: float in [offset + board * 0.5, offset + WALL_MARGIN]:
		if reach <= east:
			return offset
		if reach <= west:
			return -offset
	if east >= west:
		return minf(offset, east - WALL_MARGIN)
	return -minf(offset, west - WALL_MARGIN)


func build_one(key: StringName, at: Vector3, side: float = NAN) -> Node3D:
	var hang: Dictionary = Hd2dSceneDesc.section(desc, "hang")
	var arm: Dictionary = Hd2dSceneDesc.section(hang, "arm")
	var brace: Dictionary = Hd2dSceneDesc.section(hang, "brace")
	var bar: Dictionary = Hd2dSceneDesc.section(hang, "crossbar")
	var chains: Dictionary = Hd2dSceneDesc.section(hang, "chains")
	var rings: Dictionary = Hd2dSceneDesc.section(hang, "rings")
	var board: Dictionary = Hd2dSceneDesc.section(hang, "board")
	var node: Node3D = Node3D.new()
	var offset: float = Hd2dSceneDesc.number(hang, "side_offset_m", 1.6) if is_nan(side) else side
	node.position = at + Vector3(offset, 0, 0)
	var iron: ShaderMaterial = _tiled("iron", Hd2dSceneDesc.color(arm, "color", Color("2e2620")))
	var arm_length: float = Hd2dSceneDesc.number(arm, "length_m", 0.95)
	var arm_thick: float = Hd2dSceneDesc.number(arm, "thickness_m", 0.05)
	var arm_height: float = Hd2dSceneDesc.number(arm, "height_m", 3.05)
	node.add_child(
		_bar(
			Vector3(arm_thick, arm_thick, arm_length),
			Vector3(0, arm_height, arm_length * 0.5),
			iron,
			"Arm"
		)
	)
	# 斜撑：从墙面 from_height 斜向上接到铁臂，中点在两端之间，绕 x 轴转 angle_rad。
	var brace_length: float = Hd2dSceneDesc.number(brace, "length_m", 0.75)
	var brace_thick: float = Hd2dSceneDesc.number(brace, "thickness_m", 0.035)
	var angle: float = Hd2dSceneDesc.number(brace, "angle_rad", 0.6)
	var low: float = Hd2dSceneDesc.number(brace, "from_height_m", 2.55)
	var high: float = Hd2dSceneDesc.number(brace, "to_height_m", 3.05)
	var reach: float = sqrt(maxf(0.0, brace_length * brace_length - (high - low) * (high - low)))
	var strut: MeshInstance3D = _bar(
		Vector3(brace_thick, brace_thick, brace_length),
		Vector3(0, (low + high) * 0.5, reach * 0.5),
		iron,
		"Brace"
	)
	strut.rotation.x = -angle
	node.add_child(strut)
	# 横条：离墙 out 处挂在铁臂下沿，沿 x 向；吊链从横条下沿垂下，链下端吊环。
	var out: float = Hd2dSceneDesc.number(board, "out_from_wall_m", 0.8)
	var bar_thick: float = Hd2dSceneDesc.number(bar, "thickness_m", 0.04)
	var bar_bottom: float = arm_height - arm_thick * 0.5 - bar_thick
	node.add_child(
		_bar(
			Vector3(Hd2dSceneDesc.number(bar, "length_m", 1.2), bar_thick, bar_thick),
			Vector3(0, bar_bottom + bar_thick * 0.5, out),
			iron,
			"Crossbar"
		)
	)
	var chain_length: float = Hd2dSceneDesc.number(chains, "length_m", 0.18)
	var chain_thick: float = Hd2dSceneDesc.number(chains, "thickness_m", 0.02)
	var ring_radius: float = Hd2dSceneDesc.number(rings, "outer_diameter_m", 0.096) * 0.5
	var ring_section: float = Hd2dSceneDesc.number(rings, "section_m", 0.014)
	var offsets: Variant = chains.get("x_offsets_m", [])
	if offsets is Array:
		var list: Array = offsets
		for index: int in list.size():
			var dx: float = list[index]
			node.add_child(
				_bar(
					Vector3(chain_thick, chain_length, chain_thick),
					Vector3(dx, bar_bottom - chain_length * 0.5, out),
					iron,
					"Chain%d" % index
				)
			)
			var ring: MeshInstance3D = MeshInstance3D.new()
			ring.name = "Ring%d" % index
			var torus: TorusMesh = TorusMesh.new()
			torus.outer_radius = ring_radius
			torus.inner_radius = maxf(0.001, ring_radius - ring_section)
			torus.rings = 12
			torus.ring_segments = 4
			ring.mesh = torus
			ring.material_override = iron
			# 环面平行于牌面（xy 面）：圆环默认躺在 xz 面，绕 x 轴竖起来。
			ring.rotation.x = PI / 2.0
			ring.position = Vector3(dx, bar_bottom - chain_length - ring_radius, out)
			node.add_child(ring)
	node.add_child(_board(key, board, out))
	return node


## 牌板：有厚度的木板，侧边用木纹材质，正反两面各贴一张牌面图（反面绕竖轴转 180°，不是镜像）。
func _board(key: StringName, board: Dictionary, out: float) -> Node3D:
	var width: float = Hd2dSceneDesc.number(board, "width_m", 1.2)
	var tall: float = Hd2dSceneDesc.number(board, "height_m", 0.9)
	var thick: float = Hd2dSceneDesc.number(board, "thickness_m", 0.05)
	var holder: Node3D = Node3D.new()
	holder.name = "Board"
	holder.position = Vector3(0, Hd2dSceneDesc.number(board, "center_height_m", 2.35), out)
	var shadow: GeometryInstance3D.ShadowCastingSetting = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if Hd2dSceneDesc.flag(board, "cast_shadow", true)
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	var wood: ShaderMaterial = _tiled(
		"wood", Hd2dSceneDesc.color(board, "edge_color", Color("6b4a2c"))
	)
	var edge: MeshInstance3D = _bar(Vector3(width, tall, thick), Vector3.ZERO, wood, "Edge")
	edge.cast_shadow = shadow
	holder.add_child(edge)
	var face_key: String = "face:%s" % key
	if not _materials.has(face_key):
		_materials[face_key] = _face_material(face_texture(key))
	var face: ShaderMaterial = _materials[face_key]
	for side: int in 2:
		var plate: MeshInstance3D = MeshInstance3D.new()
		plate.name = "Front" if side == 0 else "Back"
		var quad: QuadMesh = QuadMesh.new()
		quad.size = Vector2(width, tall)
		plate.mesh = quad
		plate.material_override = face
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var gap: float = thick * 0.5 + 0.001
		plate.position = Vector3(0, 0, gap if side == 0 else -gap)
		plate.rotation.y = 0.0 if side == 0 else PI
		holder.add_child(plate)
	return holder


## 牌面图：face.id（64×48 的 3D 牌面）；缺图时退回旧图标（见 texture）。
func face_texture(key: StringName) -> Texture2D:
	if resolver != null:
		var face: Dictionary = Hd2dSceneDesc.section(desc, "face")
		var id: String = Hd2dSceneDesc.text(face, "id", "").replace("{key}", String(key))
		if not id.is_empty():
			var found: Texture2D = resolver.resolve(StringName(id), &"hd2d") as Texture2D
			if found != null:
				return found
	return texture(key)


## 挂牌图标：hd2d 集的正式图；缺图时用 shared 集的设施图标，再缺时用程序占位。
func texture(key: StringName) -> Texture2D:
	var icon: Dictionary = Hd2dSceneDesc.section(desc, "icon")
	var result: Texture2D = null
	if resolver != null:
		var id: String = Hd2dSceneDesc.text(icon, "id", "").replace("{key}", String(key))
		result = resolver.resolve(StringName(id), &"hd2d") as Texture2D
		var fallback: String = Hd2dSceneDesc.text(icon, "fallback_id", "")
		if result == null and not fallback.is_empty():
			result = (
				resolver.resolve(StringName(fallback.replace("{key}", String(key))), &"shared")
				as Texture2D
			)
	if result == null:
		Hd2dPlaceholder.warn(StringName("sign:%s" % key), {"stage": &"port"})
		result = Hd2dPlaceholder.figure(
			Color("d6a64a"), Vector2i(FALLBACK_TEXTURE_SIZE, FALLBACK_TEXTURE_SIZE)
		)
	return result


func _bar(size: Vector3, center: Vector3, material: Material, label: String) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = label
	node.mesh = mesh
	node.material_override = material
	node.position = center
	return node


## 世界坐标平铺材质（materials 的 wood 或 iron，与墙同一着色器）；缺图时用纯色。随主角半透明。
func _tiled(kind: String, color: Color) -> ShaderMaterial:
	if _materials.has(kind):
		return _materials[kind]
	var id: String = Hd2dSceneDesc.text(Hd2dSceneDesc.section(desc, "materials"), kind, "")
	var image: Texture2D = null
	if resolver != null and not id.is_empty():
		image = resolver.resolve(StringName(id), &"hd2d") as Texture2D
	var material: ShaderMaterial = _shaded(Color.WHITE if image != null else color)
	material.set_shader_parameter(&"use_texture", image != null)
	if image != null:
		material.set_shader_parameter(&"albedo_texture", image)
		material.set_shader_parameter(&"tile_meters", Hd2dCityGeometry.TILE_METERS * cell_size)
	_materials[kind] = material
	return material


## 牌面：按网格 UV 贴整张图（与立面贴花同一着色器的贴花模式），受光、随主角半透明。
func _face_material(image: Texture2D) -> ShaderMaterial:
	var material: ShaderMaterial = _shaded(Color.WHITE)
	material.set_shader_parameter(&"use_mesh_uv", true)
	material.set_shader_parameter(&"albedo_texture", image)
	return material


func _shaded(color: Color) -> ShaderMaterial:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	material.set_shader_parameter(&"albedo", color)
	material.set_shader_parameter(&"roughness", 0.8)
	material.set_shader_parameter(&"depth_margin", FADE_DEPTH_MARGIN)
	material.set_shader_parameter(&"fade_max", 0.8)
	fade_materials.append(material)
	return material


## 牌板（以 x 为中心、宽 board）与各门窗洞横向不重叠（贴边不算）。
static func _clear(x: float, board: float, holes: Array[Vector2]) -> bool:
	for hole: Vector2 in holes:
		if x - board * 0.5 < hole.y - 0.01 and x + board * 0.5 > hole.x + 0.01:
			return false
	return true


## 户正面墙上挂牌牌板占的几段（米）：该户各设施门的 sign_slot；开窗时整段（上下各层）让开。开窗早于搭门框，
## 设施拱门的门框半宽（gate_halves）在这里先按 Hd2dCityGatePorch._span 记上，牌板才按门框外的位置算。
static func window_blocks(mesh: Hd2dCityHouseMesh, house: Hd2dCityHouses.House) -> Array[Vector2]:
	var found: Array[Vector2] = []
	var geometry: Hd2dCityGeometry = mesh._owner.geometry
	if not geometry.sign_slot.is_valid():
		return found
	for notch: int in house.notches:
		var door: Vector2i = Vector2i(notch, house.z1 - 1 - house.notch_depth)
		if geometry.door_decals.get(door, "") != "door_gate":
			continue
		if house.door_keys.get(notch, "") == Hd2dCityHouseMesh.GATE:
			var art: Dictionary = mesh._door_art(house, Hd2dCityHouseMesh.GATE)
			if not art.is_empty():
				var span: Dictionary = Hd2dCityGatePorch._span(mesh, house, notch, art)
				geometry.gate_halves[Vector2i(notch, house.z1)] = span["half"]
		var slot: Vector2 = geometry.sign_slot.call(door)
		if slot.y > slot.x:
			found.append(slot)
	return found


## 牌板中心投到主角头部附近才增强轮廓，背后的挂牌不参与。
static func covers_head(root: Node3D, camera: Camera3D, head: Vector3, feet_z: float) -> bool:
	if root == null or not root.is_inside_tree():
		return false
	var space: Transform3D = camera.global_transform.affine_inverse()
	var target: Vector3 = space * head
	for sign: Node in root.get_children():
		var board: Node3D = sign.get_node_or_null("Board") as Node3D
		if board == null or board.global_position.z <= feet_z:
			continue
		var p: Vector3 = space * board.global_position
		if p.z >= 0.0 or p.z <= target.z + FADE_DEPTH_MARGIN:
			continue
		var delta: Vector3 = p * (target.z / p.z) - target
		if delta.length() < Hd2dCityView.SIGN_FADE_RADIUS_METERS:
			return true
	return false
