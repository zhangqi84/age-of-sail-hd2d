# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city-palace-castle.md 第 9 节（RC-457 后四港第二批）。热那亚王宫按总督府、伊斯坦布尔王宫按托普卡帕宫
# 搭（Hd2dCityCastle 加 Hd2dCityPalaceParts）：碰撞与门位照原版不动，立起来的形体不压主角踩得到的格。
extends GutTest

const GENOA: int = 8
const ISTANBUL: int = 2

## 最近一次 _port 搭出的城市几何根节点。
var _root: Node3D


func _port(map_id: int) -> Hd2dCityGeometry:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % map_id)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var map: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new()
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var region: StringName = reader.culture_region("original:port:%d" % map_id)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, region
	)
	var signs: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, signs)
	Hd2dCitySigns.bind_to(signs, geometry)
	geometry.prop_rules = reader.city_props()
	_root = geometry.build()
	add_child_autofree(_root)
	return geometry


func _nodes(part: String) -> int:
	return _root.find_children(part, "MeshInstance3D", true, false).size()


## 走格对照（主导 12-06：碰撞与走格照原版一格不改）：用核心碰撞 CityMapRules.is_blocked 从门前大道出发
## 四向连通，求出主角走得到的全部站位，站位两脚所在的格就是“踩得到的格”。立起来的形体（方块、花园）与河面只能
## 压在踩不到的格上；门楼只许压门位那几格（门洞）。
func _trodden(geometry: Hd2dCityGeometry) -> Dictionary:
	var map: CityMapDef = geometry.map
	var start: Vector2i = _start(geometry.map.map_id)
	var seen: Dictionary = {start: true}
	var queue: Array[Vector2i] = [start]
	var feet: Dictionary = {}
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		feet[at + Vector2i(0, 1)] = true
		feet[at + Vector2i(1, 1)] = true
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = at + step
			if not seen.has(next) and not CityMapRules.is_blocked(map, next):
				seen[next] = true
				queue.append(next)
	return feet


func test_shapes_stay_off_trodden_cells() -> void:
	for map_id: int in [GENOA, ISTANBUL]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var trodden: Dictionary = _trodden(geometry)
		assert_gt(trodden.size(), 1000, "港 %d 从大道走得到全城" % map_id)
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		var gate_spec: Dictionary = castle.get("gate", {})
		var gate: Rect2i = Hd2dCityCastle._rect(gate_spec, "rect")
		var shapes: Array[Rect2i] = []
		for key: String in ["blocks", "gardens"]:
			for item: Variant in castle.get(key, []):
				var piece: Dictionary = item
				shapes.append(Hd2dCityCastle._rect(piece, "rect"))
		for rect: Rect2i in shapes:
			for z: int in range(rect.position.y, rect.end.y):
				for x: int in range(rect.position.x, rect.end.x):
					var at: Vector2i = Vector2i(x, z)
					assert_false(trodden.has(at), "港 %d 形体格 %s 踩不到" % [map_id, at])
		for cell: Variant in geometry.houses.moat.keys():
			assert_false(trodden.has(cell), "港 %d 水格 %s 踩不到" % [map_id, cell])
		for cell: Variant in trodden.keys():
			var at: Vector2i = cell
			if gate.has_point(at):
				continue
			assert_false(geometry.houses.castle.has(at), "港 %d 踩得到的格 %s 不归王宫" % [map_id, at])
		var road: int = 49 if map_id == GENOA else 32
		for z: int in range(20, 30):
			assert_true(trodden.has(Vector2i(road, z)), "港 %d 门前大道 (%d,%d) 走得通" % [map_id, road, z])


func _start(map_id: int) -> Vector2i:
	return Vector2i(48, 15) if map_id == GENOA else Vector2i(32, 20)


func test_palaces_replace_houses() -> void:
	for map_id: int in [GENOA, ISTANBUL]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		assert_false(castle.is_empty(), "港 %d 有王宫段" % map_id)
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			assert_ne(house.kind, &"palace", "港 %d 不再有宫殿长房" % map_id)
		assert_gt(geometry.houses.castle.size(), 900, "港 %d 王宫占格" % map_id)
		# 窗用正式贴图（主导 12-06 第二批：热那亚南欧方窗 palace_window、伊斯坦布尔伊斯兰尖拱格窗 window_large）。
		var window: String = (
			"Castle_decal_" + ("palace_window" if map_id == GENOA else "window_large")
		)
		for part: String in ["Castle_cap", "Castle_flag", window, "Castle_gate_leaves"]:
			assert_eq(_nodes(part), 1, "港 %d 有 %s" % [map_id, part])


## 热那亚：黑白条石、燕尾垛口、尖拱门廊、托檐方塔，挂意大利势力旗（主导 12-06）。
func test_genoa_ducal_palace() -> void:
	var geometry: Hd2dCityGeometry = _port(GENOA)
	if geometry == null:
		return
	var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
	assert_eq(Hd2dSceneDesc.text(castle, "flag", ""), "ui:hd2d.flag.italy", "意大利势力旗")
	assert_eq(Hd2dSceneDesc.text(castle, "merlon_style", ""), "swallowtail", "燕尾垛口")
	# 用户 12-06 否决黑白条石（“不要这种像斑马似的黑白条纹”），立面改素面石材。
	assert_eq(_nodes("Castle_stripe"), 0, "不再有黑白条石")
	# 主导 12-06：门楼两侧门廊对称，各至少三跨。
	var left: int = 0
	var right: int = 0
	for item: Variant in castle.get("blocks", []):
		var block: Dictionary = item
		if Hd2dSceneDesc.section(block, "arcade").is_empty():
			continue
		var rect: Rect2i = Hd2dCityCastle._rect(block, "rect")
		if rect.end.x == 46 and rect.end.y == 13:
			left = rect.size.x
		if rect.position.x == 53 and rect.end.y == 13:
			right = rect.size.x
	assert_eq(left, right, "门楼两侧紧邻的拱廊段等宽")
	assert_gt(left, 8, "门楼两侧拱廊段够排三跨以上")
	var corbels: int = 0
	for item: Variant in castle.get("blocks", []):
		var block: Dictionary = item
		corbels += 1 if Hd2dSceneDesc.flag(block, "corbel", false) else 0
	assert_eq(corbels, 1, "一座托檐方塔")


## 伊斯坦布尔：双塔夹门、铅灰尖锥、墙内铅皮穹顶，前庭柏树庭院，挂奥斯曼旗。
func test_istanbul_topkapi() -> void:
	var geometry: Hd2dCityGeometry = _port(ISTANBUL)
	if geometry == null:
		return
	var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
	assert_eq(Hd2dSceneDesc.text(castle, "flag", ""), "ui:hd2d.flag.turkey", "奥斯曼旗")
	var towers: Array = castle.get("towers", [])
	assert_eq(towers.size(), 2, "门两侧两座塔")
	# 主导 r7：门顶只留南侧一排垛口；第 22 行“白墙＋灰色四坡顶”方块改成栽柏树的花坛。
	var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
	assert_eq(Hd2dCityCastleExtras.merlon_sides(gate), ["south"] as Array[String], "门顶一排垛口")
	var trees: int = 0
	for item: Variant in castle.get("planters", []):
		var bed: Dictionary = item
		trees += 1 if Hd2dSceneDesc.flag(bed, "tree", false) else 0
	assert_eq(trees, 6, "第 22 行六个花坛各栽一棵柏树")
	for item: Variant in castle.get("blocks", []):
		var block: Dictionary = item
		var rect: Rect2i = Hd2dCityCastle._rect(block, "rect")
		assert_ne(rect.position.y, 22, "第 22 行不再有方块 %s" % rect)
	# RC-455（主导 12-07 选 3）：王宫南面 z34、z36–38 原版柱子格归王宫段，立成矮墙端头墩，不再是 3.2 米白方墩。
	var piers: Array = castle.get("end_piers", [])
	assert_eq(piers.size(), 12, "z34 六对、z36–38 四处端头墩")
	for cell: Vector2i in [Vector2i(27, 34), Vector2i(3, 37), Vector2i(15, 38)]:
		assert_true(geometry.houses.castle.has(cell), "%s 归王宫段" % cell)
	for part: String in ["Castle_slate", "Castle_conifer"]:
		assert_eq(_nodes(part), 1, "有 %s" % part)
	# UX-052：禁用城堡专用图时，穹顶和四坡帽仍必须借到带立缝的铅皮。
	var slate: MeshInstance3D = _root.find_child("Castle_slate", true, false)
	var roof: ShaderMaterial = slate.material_override
	var lead: Texture2D = Hd2dCityArt.texture(geometry, &"hd2d:city:islamic:mat:roof_slope_b")
	assert_not_null(lead)
	var textured: bool = roof.get_shader_parameter(&"use_texture")
	assert_true(textured)
	var has_top: bool = roof.get_shader_parameter(&"use_top")
	assert_true(has_top)
	var side_tex: Texture2D = roof.get_shader_parameter(&"albedo_texture")
	assert_eq(side_tex, lead)
	var top_tex: Texture2D = roof.get_shader_parameter(&"top_texture")
	assert_eq(top_tex, lead)
	# 伊斯坦布尔全城的缺图记录在 main（ae986ead2）上就有 13 条，都来自城里树木与道具低模的 prop_* 材质
	# （PropModels_*_tree_leaf 等，v1 用例里 prop_* 本来允许缺）；本批前后逐条相同（l1-gaps-main 对 l1-gaps-b2）。
	# 这里只断言王宫段自己取的贴图不新增缺图。
	for id: Variant in geometry.art_gaps.keys():
		var key: String = str(id)
		for own: String in [":castle_", ":wall_a", ":roof_a", ":ground_square", ":ground_earth"]:
			assert_false(key.contains(own), "王宫段不新增缺图 %s" % key)
	var conifer: MeshInstance3D = (
		_root.find_children("Castle_conifer", "MeshInstance3D", true, false)[0]
	)
	var surface: ShaderMaterial = conifer.material_override
	var texture: Texture2D = surface.get_shader_parameter(&"albedo_texture")
	assert_not_null(texture, "柏树借南欧树叶贴图（leaf_from）")


## 旗面杂色（主导 12-06 按缺陷修）：旗贴图透明像素带颜色，旗面与门上布面材质要按 alpha 裁剪，不漏边。
func test_flag_cloth_cuts_transparent_edge() -> void:
	var geometry: Hd2dCityGeometry = _port(GENOA)
	if geometry == null:
		return
	for part: String in ["Castle_flag", "Castle_banner"]:
		for node: Node in _root.find_children(part, "MeshInstance3D", true, false):
			var item: MeshInstance3D = node
			var surface: StandardMaterial3D = item.material_override as StandardMaterial3D
			assert_not_null(surface, "%s 是标准材质" % part)
			if surface != null and surface.albedo_texture != null:
				assert_eq(
					surface.transparency,
					BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR,
					"%s 按 alpha 裁剪" % part
				)
