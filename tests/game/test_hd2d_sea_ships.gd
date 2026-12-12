# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-sea.md 4.4（船只 3D 船模）、docs/architecture/hd2d.md §11.4 V4 验收 2
extends GutTest

const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")


func ships_desc() -> Dictionary:
	return Hd2dSceneDesc.section(Hd2dSceneDesc.new().scene(&"sea"), "ships")


func flag_overrides(node: Node, out: Array[Color]) -> void:
	if node is MeshInstance3D:
		var mesh_node: MeshInstance3D = node
		for index: int in mesh_node.get_surface_override_material_count():
			var material: Material = mesh_node.get_surface_override_material(index)
			if material is StandardMaterial3D and material.resource_name == "flag":
				out.append((material as StandardMaterial3D).albedo_color)
	for child: Node in node.get_children():
		flag_overrides(child, out)


func fake_look(_uid: int) -> Dictionary:
	return {"ship_type": 3, "nation": 1, "affiliation": &"nation"}


func test_all_ship_models_resolve_with_mesh_and_flag() -> void:
	var resolver: ArtResolver = ArtResolver.new()
	for type_id: int in 25:
		var scene: PackedScene = resolver.resolve_model(Hd2dSeaShip.model_id(type_id))
		assert_not_null(scene, "船型 %d 有船模" % type_id)
		if scene == null:
			continue
		var ship: Hd2dSeaShip = Hd2dSeaShip.new()
		add_child_autofree(ship)
		ship.show_type(resolver, ships_desc(), type_id, Color.RED)
		assert_not_null(ship.model, "船型 %d 换成船模" % type_id)
		var flags: Array[Color] = []
		flag_overrides(ship.model, flags)
		assert_gt(flags.size(), 0, "船型 %d 的旗帜按国别着色" % type_id)
		for color: Color in flags:
			assert_eq(color, Color.RED)
	assert_eq(resolver.strict_report().size(), 0)


func test_missing_model_keeps_placeholder() -> void:
	var resolver: ArtResolver = ArtResolver.new()
	assert_null(resolver.resolve_model(&"original:ship_type:999:model"))
	var ship: Hd2dSeaShip = Hd2dSeaShip.new()
	add_child_autofree(ship)
	ship.show_placeholder(Color.WHITE)
	ship.show_type(resolver, ships_desc(), 999, Color.WHITE)
	assert_null(ship.model)
	assert_true(ship.placeholder.visible, "没有船模时显示占位剪影")


## 船头朝 +X：航向 2（东）不转，航向 0（北）转到 −Z，航向 4（南）转到 +Z，航向 6（西）转到 −X。
func test_heading_turns_bow_from_plus_x() -> void:
	var expected: Dictionary = {
		0: Vector3(0, 0, -1), 2: Vector3(1, 0, 0), 4: Vector3(0, 0, 1), 6: Vector3(-1, 0, 0)
	}
	for heading: int in expected:
		var bow: Vector3 = Basis(Vector3.UP, Hd2dSeaShip.yaw_for(heading)) * Vector3.RIGHT
		var want: Vector3 = expected[heading]
		assert_almost_eq(bow, want, Vector3.ONE * 0.0001, "航向 %d" % heading)
	var diagonal: Vector3 = Basis(Vector3.UP, Hd2dSeaShip.yaw_for(1)) * Vector3.RIGHT
	assert_almost_eq(diagonal, Vector3(1, 0, -1).normalized(), Vector3.ONE * 0.0001, "航向 1 东北")


func test_length_from_scene_desc_with_cap() -> void:
	var ships: Dictionary = ships_desc()
	assert_almost_eq(Hd2dSeaShip.length_for(ships, 0), 1.5, 0.001, "最短的轻木帆船 10 米取下限 1.5 格")
	assert_almost_eq(Hd2dSeaShip.length_for(ships, 16), 3.5, 0.001, "最长的大型轮船 50 米取上限 3.5 格")
	assert_almost_eq(Hd2dSeaShip.length_for(ships, 9), 2.5, 0.001, "30 米按船长线性居中")
	for type_id: int in 25:
		var cells: float = Hd2dSeaShip.length_for(ships, type_id)
		assert_between(cells, 1.5, 3.5, "船型 %d 不过小也不过大" % type_id)
	var fallback: float = Hd2dSeaShip.length_for(ships, 15)
	assert_almost_eq(Hd2dSeaShip.length_for(ships, 999), fallback, 0.001, "表外船型取默认船型")
	assert_eq(
		Hd2dSeaShip.nation_flag(ships, 0, Color.BLACK), Color.from_string("#2a6f3a", Color.WHITE)
	)
	assert_eq(Hd2dSeaShip.nation_flag(ships, -1, Color.BLACK), Color.BLACK, "国别未知用默认色")
	assert_eq(Hd2dSeaShip.type_of({"ship_type": -1}, ships), 15, "没有旗舰取默认船型")
	assert_eq(Hd2dSeaShip.type_of({"ship_type": 7.0}, ships), 7)


func test_flag_by_affiliation() -> void:
	var ships: Dictionary = ships_desc()
	var pirate: Color = Hd2dSeaShip.flag_for(
		ships, {"affiliation": &"pirate", "nation": -1}, Color.BLACK
	)
	assert_eq(pirate, Color.from_string("#1c1c1c", Color.WHITE), "海盗用 pirate_flag")
	var nation: Color = Hd2dSeaShip.flag_for(
		ships, {"affiliation": &"nation", "nation": 3}, Color.BLACK
	)
	assert_eq(nation, Color.from_string("#2b4f9e", Color.WHITE))
	var beyond: Color = Hd2dSeaShip.flag_for(
		ships, {"affiliation": &"nation", "nation": 40}, Color.BLACK
	)
	assert_eq(beyond, Color.BLACK, "表外的新国家用默认色")
	assert_eq(Hd2dSeaShip.flag_for(ships, {"affiliation": &"none"}, Color.BLACK), Color.BLACK)
	assert_eq(Hd2dSeaShip.flag_for(ships, {}, Color.BLACK), Color.BLACK)


func test_sea_view_flagship_and_fleets_show_models() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.look = fake_look
	view.configure(session, ArtResolver.new(), 1000.0)
	view.enter(session.ctx.state)
	assert_not_null(view.player.model, "旗舰显示船模")
	assert_eq(view.player.ship_type, 3, "船型取外观查询")
	var bearing: int = view.player.get_meta(&"bearing")
	assert_eq(bearing, Hd2dSeaFleetLayer.bearing(view._heading))
	view.leave()
