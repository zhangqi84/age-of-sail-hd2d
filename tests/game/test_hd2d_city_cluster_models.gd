# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-320（线 1 2026-11-21 核原版，主导同意）：审计记的“中国城墙火炮”实为载货板车（图块组 4 的
# 150/151/168、159/160/169，三列两行一辆）与驮马（122–124、131–133、140–142，三列三行一块）。
# 板车原映射成平地（画面里什么都没有），马原映射成 3.2 米墙盒子（画面里一段墙）。改为平地加“整簇模型”：
# 映射表 anchor 行是一簇左上角，按 tile_props 的 cols × rows 放一件 glb；缺图时只剩平地。
extends GutTest

const CART: String = "hd2d:city:china:model:cart"
const HORSES: String = "hd2d:city:china:model:pack_horses"


func _map(map_id: int) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%03d.json" % map_id)
	if directory.is_empty() or not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _geometry(map: CityMapDef, art: ArtResolver) -> Hd2dCityGeometry:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(map.tileset_id), 1.0, art, &"china"
	)
	geometry.prop_rules = reader.city_props()
	return geometry


func _box_scene() -> PackedScene:
	var root: Node3D = Node3D.new()
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(2.0, 1.2, 1.5)
	mesh.mesh = box
	root.add_child(mesh)
	mesh.owner = root
	var scene: PackedScene = PackedScene.new()
	scene.pack(root)
	root.free()
	return scene


## 映射表：板车与马的格都是平地，各有且只有一个左上角 anchor 行，道具键对上摆法。
func test_tileset_rows_are_ground_with_one_anchor() -> void:
	var tileset: Dictionary = Hd2dSceneDesc.new().tileset(4)
	var rows: Array = tileset["tiles"]
	var groups: Dictionary = {
		"cart": [150, 151, 159, 160, 168, 169],
		"pack_horses": [122, 123, 124, 131, 132, 133, 140, 141, 142],
	}
	var props: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.new().city_props(), "tile_props")
	for key: String in groups:
		var ids: Array = groups[key]
		var anchors: int = 0
		for raw: Variant in rows:
			var row: Dictionary = raw
			var raw_id: float = row["id"]
			var id: int = int(raw_id)
			if not ids.has(id):
				continue
			assert_eq(str(row["category"]), "ground", "%d 是平地（不再是墙盒子）" % id)
			assert_eq(str(row.get("prop", "")), key, "%d 道具键" % id)
			if Hd2dSceneDesc.flag(row, "anchor", false):
				anchors += 1
		assert_eq(anchors, 1, key + " 只有左上角一格是 anchor")
		var spec: Dictionary = Hd2dSceneDesc.section(props, key)
		assert_eq(str(spec.get("mount", "")), Hd2dCityClusterModels.MOUNT, key + " 用整簇模型摆法")


## 96、97 港：板车 1、8 辆，驮马 1、2 块；有件时每簇一件、落在簇中心，缺件时一件不放。
func test_clusters_in_china_ports() -> void:
	var expected: Dictionary = {
		96: {"cart": 1, "pack_horses": 1}, 97: {"cart": 8, "pack_horses": 2}
	}
	for map_id: int in expected:
		var map: CityMapDef = _map(map_id)
		if map == null:
			pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
			return
		# 上一张图 prime 的测试件按模型 ID 作键、跨解析器共用，先清掉再验缺件。
		Hd2dCityHouseModels.forget_primed()
		var missing: ArtResolver = ArtResolver.new()
		missing.art_directory = "user://no-art-%d" % Time.get_ticks_usec()
		var bare: Hd2dCityGeometry = _geometry(map, missing)
		var found: Dictionary = Hd2dCityClusterModels.anchors(bare)
		var counts: Dictionary = {}
		for cell: Vector2i in found:
			var key: String = found[cell]
			var seen: int = counts.get(key, 0)
			counts[key] = seen + 1
			assert_eq(bare.category(cell), "ground", "地图 %d %s 是平地" % [map_id, cell])
		var want: Dictionary = expected[map_id]
		assert_eq(counts, want, "地图 %d 的簇数" % map_id)
		var holder: Node3D = Node3D.new()
		add_child_autofree(holder)
		assert_eq(Hd2dCityClusterModels.add_to(bare, holder), 0, "地图 %d 缺件时不放模型" % map_id)
		var art: ArtResolver = ArtResolver.new()
		for id: String in [CART, HORSES]:
			Hd2dCityHouseModels.prime(art, id, _box_scene())
		var geometry: Hd2dCityGeometry = _geometry(map, art)
		var placed: Node3D = Node3D.new()
		add_child_autofree(placed)
		assert_eq(Hd2dCityClusterModels.add_to(geometry, placed), found.size(), "有件时每簇一件")
		for cell: Vector2i in found:
			var key: String = found[cell]
			var node: Node3D = placed.get_node_or_null(
				"ClusterModel_%s_%d_%d" % [key, cell.x, cell.y]
			)
			assert_not_null(node, "地图 %d %s 有 %s" % [map_id, cell, key])
			if node == null:
				continue
			var spec: Dictionary = geometry.tile_prop_spec(key)
			var cols: float = Hd2dSceneDesc.number(spec, "cols", 1.0)
			var rows: float = Hd2dSceneDesc.number(spec, "rows", 1.0)
			var middle: Vector3 = Vector3(cell.x + cols * 0.5, 0.0, cell.y + rows * 0.5)
			assert_almost_eq(node.position, middle, Vector3.ONE * 0.001, "落在簇中心")


## 测试模型用完就清，不串到别的用例（模型缓存按资源路径作键，跨解析器共用）。
func after_each() -> void:
	Hd2dCityHouseModels.forget_primed()
