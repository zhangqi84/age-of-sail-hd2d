# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-city-palace-castle.md（RC-457，用户 2026-12-05 选 B）。伦敦、阿姆斯特丹王宫按原版城堡搭
# （Hd2dCityCastle）：王宫与前庭城墙不再分户成民居、不立留存盒体；几何只落在原版实心格上，碰撞与门位不动。
extends GutTest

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


## 城堡段里方块占的格。
func _block_cells(castle: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var blocks: Array = castle.get("blocks", [])
	for item: Variant in blocks:
		var block: Dictionary = item if item is Dictionary else {}
		var rect: Rect2i = Hd2dCityCastle._rect(block, "rect")
		for z: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				cells.append(Vector2i(x, z))
	return cells


func test_castle_replaces_palace_houses() -> void:
	for map_id: int in [29, 33]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		assert_false(castle.is_empty(), "港 %d 有城堡段" % map_id)
		for house: Hd2dCityHouses.House in geometry.houses.houses:
			assert_ne(house.kind, &"palace", "港 %d 不再有宫殿长房" % map_id)
		assert_gt(geometry.houses.castle.size(), 1000, "港 %d 城堡占格" % map_id)
		for cell: Variant in geometry.houses.castle.keys():
			var at: Vector2i = cell
			assert_true(geometry.houses.covers(at), "城堡格算已接管")
			assert_false(geometry.houses._covered.has(at), "城堡格不归任何户")
		for part: String in ["Castle_stone", "Castle_cap", "Castle_flag", "Castle_fire"]:
			assert_eq(
				_root.find_children(part, "MeshInstance3D", true, false).size(),
				1,
				"港 %d 有 %s" % [map_id, part]
			)


## 方块几何只压在原版实心格上（走得到的格上没有墙）；门位与门洞那一列仍走得通。
func test_blocks_stay_on_solid_cells() -> void:
	for map_id: int in [29, 33]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		for cell: Vector2i in _block_cells(castle):
			assert_true(geometry.is_solid(cell), "港 %d 方块格 %s 是原版实心格" % [map_id, cell])
	var london: Hd2dCityGeometry = _port(29)
	for z: int in [16, 17, 18, 19]:
		assert_false(london.is_solid(Vector2i(33, z)), "伦敦门洞 (33,%d) 仍走得通" % z)
		assert_false(london.houses.castle.has(Vector2i(33, z)), "门洞格不归城堡")


## 伦敦王宫大道两侧原来剩的一格宽白墙方柱（x=30、x=36）归城堡，不再立盒体。
func test_forecourt_strips_belong_to_castle() -> void:
	var geometry: Hd2dCityGeometry = _port(29)
	if geometry == null:
		return
	for z: int in range(23, 30):
		assert_true(geometry.houses.castle.has(Vector2i(30, z)), "(30,%d) 归城堡" % z)
		assert_true(geometry.houses.castle.has(Vector2i(36, z)), "(36,%d) 归城堡" % z)
	for node: Node in _root.find_children("Boxes_*", "MultiMeshInstance3D", true, false):
		var boxes: MultiMeshInstance3D = node
		for index: int in boxes.multimesh.instance_count:
			var place: Vector3 = boxes.multimesh.get_instance_transform(index).origin
			var cell: Vector2i = Vector2i(floori(place.x), floori(place.z))
			assert_false(geometry.houses.castle.has(cell), "城堡格 %s 不立盒体" % cell)


## 城堡石墙参加遮挡半透明；旗用本国国旗。
func test_materials_and_flags() -> void:
	var geometry: Hd2dCityGeometry = _port(29)
	if geometry == null:
		return
	var stone: MeshInstance3D = (
		_root.find_children("Castle_stone", "MeshInstance3D", true, false)[0]
	)
	var surface: ShaderMaterial = stone.material_override as ShaderMaterial
	assert_true(geometry.fade_materials.has(surface), "石墙在淡出材质表里")
	var cloth: MeshInstance3D = _root.find_children("Castle_flag", "MeshInstance3D", true, false)[0]
	var flag: StandardMaterial3D = cloth.material_override as StandardMaterial3D
	assert_not_null(flag.albedo_texture, "伦敦旗面有国旗贴图")


## 其他北欧港没有城堡段，照旧分户。
func test_other_ports_unchanged() -> void:
	var geometry: Hd2dCityGeometry = _port(27)
	if geometry == null:
		return
	assert_true(Hd2dCityCastle.rules(geometry.houses.spec).is_empty())
	assert_eq(geometry.houses.castle.size(), 0)
	assert_eq(_root.find_children("Castle_*", "MeshInstance3D", true, false).size(), 0)


## 城堡各块包成户参加遮挡判定（同民居 RC-073）：挡住主角的那块整块半透明。
func test_castle_parts_join_occluders() -> void:
	var geometry: Hd2dCityGeometry = _port(29)
	if geometry == null:
		return
	assert_gt(geometry.houses.castle_parts.size(), 0, "城堡各块参加遮挡判定")
	assert_eq(
		geometry.houses.occluder_houses().size(),
		geometry.houses.houses.size() + geometry.houses.castle_parts.size()
	)


## 主导 2026-12-05 实拍意见：石墙按 shade 压暗（不再打成纯白）；雉堞按效果图比例收小、立在矮护墙上；
## 门洞浅（门贴图的拱券不被门楣挡掉）；高度只有标准档、不立西侧补墙。
func test_stone_shade_merlons_and_gate() -> void:
	var geometry: Hd2dCityGeometry = _port(29)
	if geometry == null:
		return
	var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
	for part: String in ["Castle_stone", "Castle_cap", "Castle_round"]:
		var node: MeshInstance3D = _root.find_children(part, "MeshInstance3D", true, false)[0]
		var surface: ShaderMaterial = node.material_override as ShaderMaterial
		var albedo: Color = surface.get_shader_parameter(&"albedo")
		assert_lt(albedo.r, 0.9, "%s 压暗" % part)
		assert_true(geometry.fade_materials.has(surface), "%s 参加淡出" % part)
	assert_lt(Hd2dCityCastle.MERLON.x, 0.61, "雉堞宽约 0.6 米")
	assert_lt(Hd2dCityCastle.MERLON.y, 0.81, "雉堞高约 0.8 米")
	var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
	assert_lt(Hd2dSceneDesc.number(gate, "deep", 2.0), 0.5, "门洞浅")
	assert_false(castle.has("rise"), "不再有加高档")
	assert_false(castle.has("optional_blocks"), "不立西侧补墙")
	# 门楼正面挂国旗长幡与徽章；不铺草坪圈；前庭厚墙已改成护城河（第四版）。
	assert_eq(_root.find_children("Castle_banner", "MeshInstance3D", true, false).size(), 1)
	assert_eq(_root.find_children("Castle_lawn", "MeshInstance3D", true, false).size(), 0)
	assert_false(castle.has("forecourt"), "不再有前庭厚墙")


## 设计依据（docs/art/hd2d-city-palace-castle.md 第 6 节）：伦敦主楼是白塔（白一档、四角小塔穹顶），大厅有砖烟囱；
## 阿姆斯特丹参照 Muiderslot（红砖、圆塔圆锥顶、阶梯山墙），没有白塔。（炮已删；门有门贴图后不再画木门，不再查 Castle_wood。）
func test_design_basis_parts() -> void:
	var london: Hd2dCityGeometry = _port(29)
	if london == null:
		return
	for part: String in ["Castle_white", "Castle_slate", "Castle_chimney"]:
		assert_eq(
			_root.find_children(part, "MeshInstance3D", true, false).size(), 1, "伦敦有 %s" % part
		)
	var dome: MeshInstance3D = _root.find_child("Castle_slate", true, false)
	var lead: ShaderMaterial = dome.material_override
	var textured: bool = lead.get_shader_parameter(&"use_texture")
	assert_false(textured, "伦敦白塔显式 none，保留纯色")
	var tint: Color = lead.get_shader_parameter(&"albedo")
	assert_eq(tint, Color("5c626b"))
	var amsterdam: Hd2dCityGeometry = _port(33)
	assert_eq(_root.find_children("Castle_white", "MeshInstance3D", true, false).size(), 0)
	assert_eq(_root.find_children("Castle_slate", "MeshInstance3D", true, false).size(), 1, "圆锥顶")
	var castle: Dictionary = Hd2dCityCastle.rules(amsterdam.houses.spec)
	var cone: MeshInstance3D = _root.find_child("Castle_slate", true, false)
	var tile: ShaderMaterial = cone.material_override
	var slate_tex: Texture2D = tile.get_shader_parameter(&"albedo_texture")
	assert_eq(slate_tex, amsterdam.art_texture("mat", "roof_slope_b"), "阿姆斯特丹未指定借图，仍取本区石板")
	assert_eq(Hd2dSceneDesc.text(castle, "wall_mat", ""), "wall_b", "红砖")
	for item: Variant in castle.get("towers", []):
		var tower: Dictionary = item
		assert_gt(Hd2dSceneDesc.number(tower, "cone", 0.0), 0.0, "圆塔都有圆锥顶")


## 主导 r7：门楼是独立体块（比两侧幕墙前凸、带大拱龛与放大的纹章板）；城堡石材平铺改密；圆塔顶不用三角扇面的圆盖（Castle_disc 同心圆铺面）。
func test_r7_palace_details() -> void:
	var geometry: Hd2dCityGeometry = _port(29)
	if geometry == null:
		return
	var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
	var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
	var gate_front: int = Hd2dCityCastle._rect(gate, "rect").end.y
	for item: Variant in castle.get("blocks", []):
		var block: Dictionary = item
		var rect: Rect2i = Hd2dCityCastle._rect(block, "rect")
		if rect.position.y > 10 and rect.end.y <= gate_front and rect.size.y == 4:
			assert_lt(rect.end.y, gate_front, "幕墙前沿退在门楼之后")
	assert_true(Hd2dSceneDesc.flag(gate, "niche", false), "门洞外大拱龛")
	assert_eq(_list_size(gate, "crest_size"), 2)
	assert_eq(_root.find_children("Castle_disc", "MeshInstance3D", true, false).size(), 1)
	var stone: MeshInstance3D = (
		_root.find_children("Castle_stone", "MeshInstance3D", true, false)[0]
	)
	var surface: ShaderMaterial = stone.material_override as ShaderMaterial
	var tile: float = surface.get_shader_parameter(&"tile_meters")
	assert_almost_eq(tile, 1.4, 0.001, "平铺改密")


## 第四版设计依据（主导 2026-12-05，对照 Byward 门楼、Bodiam、穆登城堡照片）：塔细而高（直径约 5 米、
## 8～8.5 米，明显高过幕墙）；门两侧两座细塔紧贴门洞，净距约门宽（3～3.5 米），整座门楼不宽于 14 米；
## 幕墙 2～2.5 米厚、5～6 米高（高厚比至少 2.5）；没有圆棱堡与炮。
func test_fourth_basis_proportions() -> void:
	for map_id: int in [29, 33]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		var curtain_top: float = 0.0
		for item: Variant in castle.get("blocks", []):
			var block: Dictionary = item
			if (
				not block.has("merlons")
				or block.has("roof")
				or Hd2dSceneDesc.flag(block, "white", false)
			):
				continue
			var rect: Rect2i = Hd2dCityCastle._rect(block, "rect")
			if maxi(rect.size.x, rect.size.y) < 5:
				continue  # 墙上方形小塔（主导 r11：打断长墙），不算幕墙
			var thick: int = mini(rect.size.x, rect.size.y)
			var tall: float = Hd2dSceneDesc.number(block, "height", 0.0)
			assert_between(thick, 2, 3, "港 %d 幕墙 %s 厚 2～2.5 米" % [map_id, rect])
			assert_gte(tall / thick, 2.5, "港 %d 幕墙 %s 高厚比" % [map_id, rect])
			curtain_top = maxf(curtain_top, tall)
		var gate_towers: Array[Vector2] = []
		for item: Variant in castle.get("towers", []):
			var tower: Dictionary = item
			var radius: float = Hd2dSceneDesc.number(tower, "radius", 0.0)
			assert_between(radius * 2.0, 3.8, 5.2, "港 %d 塔径 4～5 米" % map_id)
			assert_gt(Hd2dSceneDesc.number(tower, "height", 0.0), curtain_top + 1.5, "塔高过幕墙")
			if tower.has("torch"):
				var spot: Array = tower["at"]
				gate_towers.append(Vector2(Hd2dCityCastle._real(spot[0]), radius))
		assert_eq(gate_towers.size(), 2, "港 %d 门两侧两座细塔" % map_id)
		var gap: float = (
			absf(gate_towers[1].x - gate_towers[0].x) - gate_towers[0].y - gate_towers[1].y
		)
		assert_between(gap, 3.0, 3.6, "港 %d 门塔净距约门宽" % map_id)
		var width: float = gap + 4.0 * gate_towers[0].y
		assert_lte(width, 14.0, "港 %d 门楼不宽于 14 米" % map_id)
		assert_false(castle.has("forecourt"), "港 %d 没有圆棱堡与炮" % map_id)


## 前庭厚墙改护城河：水格都在城堡占格（原版实心格）里；河面是单独的静水网格（主导 r11），大道（堤道）不是水、仍走得通；
## 北岸不立墙，石堤道两侧矮护栏约 1 米，桥头有柱有旗。
func test_moat_replaces_forecourt() -> void:
	for map_id: int in [29, 33]:
		var geometry: Hd2dCityGeometry = _port(map_id)
		if geometry == null:
			return
		var moat: Dictionary = geometry.houses.moat
		assert_gt(moat.size(), 300, "港 %d 有两段护城河" % map_id)
		var water: PackedByteArray = Hd2dCityHarbor.water_cells(geometry)
		for cell: Variant in moat.keys():
			var at: Vector2i = cell
			assert_true(geometry.houses.castle.has(at), "港 %d 水格 %s 在城堡占格里" % [map_id, at])
			assert_true(geometry.is_solid(at), "水格碰撞照原版（实心）")
			assert_eq(water[at.y * geometry.map.width + at.x], 0, "静水单独一张网格，不并进港内海水")
		var castle: Dictionary = Hd2dCityCastle.rules(geometry.houses.spec)
		var gate: Dictionary = Hd2dSceneDesc.section(castle, "gate")
		var opening: Array = gate["open"]
		var road: int = floori(
			(Hd2dCityCastle._real(opening[0]) + Hd2dCityCastle._real(opening[1])) * 0.5
		)
		for z: int in range(22, 30):
			assert_false(moat.has(Vector2i(road, z)), "港 %d 大道 (%d,%d) 不是水" % [map_id, road, z])
			assert_false(geometry.is_solid(Vector2i(road, z)), "大道走得通")
		assert_eq(_root.find_children("Castle_moat", "MeshInstance3D", true, false).size(), 1)
		var bridges: Array = castle.get("bridges", [])
		assert_eq(bridges.size(), 1, "港 %d 一座石堤道" % map_id)
		var bridge: Dictionary = bridges[0]
		assert_eq(_list_size(bridge, "rails"), 2, "两侧护栏")
		assert_almost_eq(Hd2dCityCastleMoat.RAIL.x, 1.0, 0.11, "护栏约 1 米")
		for item: Variant in castle.get("blocks", []):
			var block: Dictionary = item
			var rect: Rect2i = Hd2dCityCastle._rect(block, "rect")
			assert_lt(rect.position.y, 22, "港 %d 河面上不立墙 %s" % [map_id, rect])


func _list_size(source: Dictionary, key: String) -> int:
	var raw: Variant = source.get(key, [])
	if raw is Array:
		var items: Array = raw
		return items.size()
	return 0
