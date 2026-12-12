# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §11.4 V1 验收 1（通行一致）；docs/art/hd2d-city.md 第 2–4 节；
# 主导 2026-10-20 V1 六项：镜头定稿、挂牌参数、海面几何、海战状态配色、海战与单挑信息栏。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")
const SIGN_KEYS: Array[String] = [
	"market",
	"pub",
	"shipyard",
	"harbor",
	"lodge",
	"palace",
	"guild",
	"bank",
	"item_shop",
	"church",
	"church_islamic",
	"church_taoist",
	"fortune"
]

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	# 界面版式按桌面窗口检查；GUT 默认窗口过窄，状态文字会逐字换行。
	get_tree().root.size = Vector2i(1280, 720)


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func _real_maps(tileset: int) -> Array[CityMapDef]:
	var result: Array[CityMapDef] = []
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var folder: String = directory.path_join("maps/city")
	if directory.is_empty() or not PackFiles.dir_exists(folder):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return result
	for file: String in PackFiles.files_at(folder):
		if not file.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(PackFiles.read_text(folder.path_join(file)))
		if parsed is Dictionary:
			var row: Dictionary = parsed
			var map: CityMapDef = CityMapDef.from_dict(row)
			if map != null and map.tileset_id == tileset:
				result.append(map)
	return result


func test_tileset_and_sign_descriptions_are_indexed_and_valid() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	assert_true(reader.listed("tileset_0.json"))
	for tileset: int in 7:
		assert_true(reader.listed("tileset_%d.json" % tileset), "图块组 %d 已有映射表" % tileset)
		var problems: Array[String] = Hd2dDescSchema.check_tileset(reader.tileset(tileset))
		assert_eq(problems, [] as Array[String], "组 %d 字段校验" % tileset)
	var table: Dictionary = reader.tileset(0)
	assert_false(table.is_empty())
	assert_eq(Hd2dDescSchema.check_tileset(table), [] as Array[String])
	var tiles: Array = table["tiles"]
	assert_eq(tiles.size(), 240)
	var signs: Dictionary = reader.city_signs()
	assert_eq(Hd2dDescSchema.check_signs(signs), [] as Array[String])
	var keys: Array = signs["keys"]
	assert_eq(keys.size(), SIGN_KEYS.size())
	var broken: Dictionary = table.duplicate(true)
	var broken_tiles: Array = broken["tiles"]
	var first: Dictionary = broken_tiles[0]
	first["category"] = "lava"
	first["part"] = "cone"
	first.erase("height")
	first["decal"] = 3
	var broken_categories: Dictionary = broken["categories"]
	var tree: Dictionary = broken_categories["tree"]
	tree["flora"] = "tree_a"
	var problems: Array[String] = Hd2dDescSchema.check_tileset(broken)
	assert_eq(problems.size(), 5, str(problems))


## 已有映射表的各组（V1 起组 0，V2-A 起组 1、2）：每张地图人物会站上的格没有盒体、道具或植被。
func test_tileset_maps_never_put_geometry_on_standable_or_door_cells() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var maps: Array[CityMapDef] = []
	for tileset: int in 7:
		if reader.listed("tileset_%d.json" % tileset):
			maps.append_array(_real_maps(tileset))
	if maps.is_empty():
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var violations: Array[String] = []
	var standable: int = 0
	var uprights: int = 0
	for map: CityMapDef in maps:
		var table: Dictionary = reader.tileset(map.tileset_id)
		assert_false(table.is_empty(), "组 %d 映射表通过字段校验" % map.tileset_id)
		var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, table, 1.0, art)
		geometry.prop_rules = reader.city_props()
		var feet_cells: Dictionary = {}
		for y: int in map.height - 1:
			for x: int in map.width - 1:
				var top_left: Vector2i = Vector2i(x, y)
				var door: bool = CityMapRules.door_at(map, top_left) >= 0
				if CityMapRules.is_blocked(map, top_left) and not door:
					continue
				standable += 1
				for feet: Vector2i in [top_left + Vector2i(0, 1), top_left + Vector2i(1, 1)]:
					feet_cells[feet] = true
					if geometry.is_solid(feet):
						violations.append("map %d box %s" % [map.id, feet])
		# 道具与植被（V1 验收 1）：节点名末两段是所在格。
		var root: Node3D = geometry.build()
		for group: String in ["Props", "Flora"]:
			if not root.has_node(group):
				continue
			for node: Node in root.get_node(group).get_children():
				var parts: PackedStringArray = String(node.name).split("_")
				var cell: Vector2i = Vector2i(int(parts[-2]), int(parts[-1]))
				uprights += 1
				if feet_cells.has(cell):
					violations.append("map %d %s %s" % [map.id, group, cell])
		root.free()
	assert_eq(maps.size(), 18 + 15 + 18 + 68 + 4 + 2 + 5, "组 0–6 全部地图（组 3 含共用地图 100 的补给港 100–129）")
	assert_gt(standable, 1000)
	assert_gt(uprights, 100, "道具与植被都有摆放")
	assert_eq(violations, [] as Array[String])


## 项 3：里斯本下半屏是港内海面；按映射表画成水面而不是灰盒，只有港内船只的船体与帆立起来。
func test_lisbon_harbor_water_is_ground_plane_not_boxes() -> void:
	var maps: Array[CityMapDef] = _real_maps(0)
	if maps.is_empty():
		return
	var lisbon: CityMapDef = null
	for map: CityMapDef in maps:
		if map.map_id == 0:
			lisbon = map
	assert_not_null(lisbon)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(lisbon, Hd2dSceneDesc.new().tileset(0))
	var water: int = 0
	var solid_in_sea: Dictionary = {}
	for y: int in range(80, lisbon.height):
		for x: int in lisbon.width:
			var cell: Vector2i = Vector2i(x, y)
			if geometry.category(cell) == "water":
				water += 1
				assert_false(geometry.is_solid(cell))
			elif geometry.is_solid(cell):
				solid_in_sea[geometry.category(cell)] = true
	assert_gt(water, 80 * 16 * 0.9)
	for key: String in solid_in_sea:
		assert_has(["hull", "sail"], key, "海面上只立船体与帆")


func test_lisbon_signs_follow_doors_and_manifest_parameters() -> void:
	var maps: Array[CityMapDef] = _real_maps(0)
	if maps.is_empty():
		return
	var lisbon: CityMapDef = null
	for map: CityMapDef in maps:
		if map.map_id == 0:
			lisbon = map
	var desc: Dictionary = Hd2dSceneDesc.new().city_signs()
	var builder: Hd2dCitySigns = Hd2dCitySigns.new(desc, ArtResolver.new("user://missing-data"))
	var root: Node3D = builder.build(lisbon)
	add_child_autofree(root)
	var expected: Array[int] = []
	for door: Dictionary in lisbon.doors:
		var building: int = door["building_id"]
		var door_x: int = door["x"]
		var door_y: int = door["y"]
		var at: Vector2i = Vector2i(door_x, door_y)
		if (
			Hd2dCitySigns.is_valid_door(lisbon, at, building)
			and FacilityMenuFlow.BUILDINGS[building] != &"scholar"
		):
			expected.append(building)
	assert_eq(expected, [0, 1, 2, 3, 4, 5, 6, 8, 9, 10] as Array[int], "无效门 255,255 与建筑 7 不挂")
	assert_eq(root.get_child_count(), expected.size())
	var hang: Dictionary = desc["hang"]
	var board: Dictionary = hang["board"]
	var side_offset: float = hang["side_offset_m"]
	var center_height: float = board["center_height_m"]
	var out_from_wall: float = board["out_from_wall_m"]
	for sign: Node3D in root.get_children():
		var building: int = sign.get_meta(&"building_id")
		assert_has(expected, building)
		var door: Dictionary = {}
		for row: Dictionary in lisbon.doors:
			if row["building_id"] == building:
				door = row
		var x: int = door["x"]
		var y: int = door["y"]
		var anchor: Vector3 = builder.anchor(Vector2i(x, y))
		assert_almost_eq(sign.position.x - anchor.x, side_offset, 0.0001)
		var holder: Node3D = sign.get_node("Board")
		assert_almost_eq(holder.position.y, center_height, 0.0001)
		assert_almost_eq(holder.position.z, out_from_wall, 0.0001)
		# 3D 低模（docs/art/sign-models.md）：有厚度的木板，1.2×0.9（用户 2026-10-20 定放大），板顶 2.80，正反两面贴 64×48 牌面图。
		var edge: MeshInstance3D = holder.get_node("Edge")
		var slab: BoxMesh = edge.mesh
		assert_eq(slab.size, Vector3(1.2, 0.9, 0.05), "牌板 1.2×0.9×0.05")
		assert_almost_eq(holder.position.y + slab.size.y * 0.5, 2.8, 0.001, "板顶 2.80")
		assert_gte(side_offset - slab.size.x * 0.5, 0.999, "牌板内沿离门中心至少 1 米，不压门扇")
		var bar_mesh: BoxMesh = (sign.get_node("Crossbar") as MeshInstance3D).mesh
		assert_almost_eq(bar_mesh.size.x, slab.size.x, 0.001, "横条与牌板同宽")
		assert_eq(edge.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "牌板投影")
		var front: MeshInstance3D = holder.get_node("Front")
		var back: MeshInstance3D = holder.get_node("Back")
		var face_material: ShaderMaterial = front.material_override
		var image: Texture2D = face_material.get_shader_parameter(&"albedo_texture")
		assert_eq(image.get_size(), Vector2(64, 48), "3D 牌面图 64×48")
		assert_eq(back.material_override, face_material, "反面用同一张图")
		assert_almost_eq(back.rotation.y, PI, 0.0001, "反面绕竖轴转 180°，不是镜像")
		assert_gt(front.position.z, slab.size.z * 0.5, "正面贴在板前")
		for part: String in ["Arm", "Brace", "Crossbar", "Chain0", "Chain1", "Ring0", "Ring1"]:
			assert_true(sign.has_node(part), "铁件 %s" % part)
		var iron: ShaderMaterial = (sign.get_node("Arm") as MeshInstance3D).material_override
		var iron_image: Texture2D = iron.get_shader_parameter(&"albedo_texture")
		assert_not_null(iron_image, "铁件用 sign_iron 平铺材质")
		var wood: ShaderMaterial = edge.material_override
		assert_true(builder.fade_materials.has(wood), "牌板随主角半透明")
		assert_true(builder.fade_materials.has(face_material))
		assert_true(builder.fade_materials.has(iron))
	assert_eq(builder.key_for(10, 2), &"church_islamic")
	assert_eq(builder.key_for(7, 0), &"", "建筑 7 没有挂牌")


## 项 1：#338 定稿游玩镜头——俯角 44°、视野角 24°，主角居中，16:9 下主角所在行横向 14 格。
## 城市镜头 D 档（用户 2026-10-25 选定，hd2d.md §5）：27 米时 16:9 横向约 2 × 27 × tan 12° × 16/9 ≈ 20.4 格。
func test_city_play_camera_shows_about_twenty_cells_across_at_hero_row() -> void:
	var desc: Dictionary = Hd2dSceneDesc.new().scene(&"city")
	var camera_desc: Dictionary = desc["camera"]
	var pitch: float = camera_desc["pitch_degrees"]
	var fov: float = camera_desc["fov_degrees"]
	assert_eq(pitch, 44.0)
	assert_eq(fov, 24.0)
	var stage: Hd2dStage = Hd2dStage.new()
	var holder: SubViewport = SubViewport.new()
	holder.size = Vector2i(1920, 1080)
	add_child_autofree(holder)
	holder.add_child(stage)
	stage.configure(desc)
	var hero: Vector3 = Vector3(40.0, 0.0, 60.5)
	stage.focus_on(hero)
	var camera: Camera3D = stage.camera()
	var middle: Vector2 = Vector2(holder.size) * 0.5
	var centre: Vector3 = _ground(camera, middle)
	assert_almost_eq(centre.x, hero.x, 0.05, "主角居中（横）")
	assert_almost_eq(centre.z, hero.z, 0.05, "主角居中（纵）")
	var left: Vector3 = _ground(camera, Vector2(0, middle.y))
	var right: Vector3 = _ground(camera, Vector2(holder.size.x, middle.y))
	assert_almost_eq(right.x - left.x, 2.0 * 27.0 * tan(deg_to_rad(12.0)) * 16.0 / 9.0, 0.25)


func _ground(camera: Camera3D, screen: Vector2) -> Vector3:
	var origin: Vector3 = camera.project_ray_origin(screen)
	var normal: Vector3 = camera.project_ray_normal(screen)
	return origin + normal * (-origin.y / normal.y)


func test_city_view_uses_tileset_geometry_and_signs_for_lisbon() -> void:
	var maps: Array[CityMapDef] = _real_maps(0)
	if maps.is_empty():
		return
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkState.new()
	for map: CityMapDef in maps:
		if map.map_id == 0:
			walk.map = map
	walk.port_id = 0
	walk.camera = Vector2i(30, 50)
	walk.relative = Vector2i(10, 10)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-data"), 0.0)
	view.enter(0, walk)
	assert_true(view.geometry.has_table())
	assert_gt(view.signs.get_child_count(), 0)
	view.leave()


func test_duel_right_column_lists_fighters_and_exchanges() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var view: Hd2dDuelView = host.duel as Hd2dDuelView
	await view.drain_events()
	assert_false(view.overlay.panel.visible)
	assert_true(view.panels.info_text.text.begins_with("▶ "))
	for exchange: int in 2:
		host.on_event(
			_event(
				&"combat.duel_round",
				{"exchange": exchange, "balance": 110, "actor": 0, "actions": [1, 2], "damage": 4}
			)
		)
	await view.drain_events()
	assert_eq(view.panels.log_lines().size(), 2)
	assert_false(view.panels.info.get_global_rect().intersects(view.balance.get_global_rect()))
	host.clear()
	await get_tree().process_frame


func _combat_host(art: ArtResolver = null) -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, art)
	return host


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


## hd2d-city.md 第 4.7 节：海战、单挑也挂光照 LUT（经舞台解析 hd2d:light:*）。
func test_battle_and_duel_stages_apply_light_lut() -> void:
	var host: CombatViewHost = _combat_host(ArtResolver.new("user://missing-data"))
	host.on_event(_event(&"combat.started"))
	var battle: Hd2dBattleView = host.battle as Hd2dBattleView
	await get_tree().process_frame
	assert_true(battle.board.stage.environment.adjustment_enabled, "海战调色")
	assert_not_null(battle.board.stage.environment.adjustment_color_correction)
	host.clear()
	await get_tree().process_frame
	host.on_event(
		_event(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var duel: Hd2dDuelView = host.duel as Hd2dDuelView
	await get_tree().process_frame
	assert_true(duel.board.stage.environment.adjustment_enabled, "单挑调色")
	host.clear()
	await get_tree().process_frame


## V2 验收 1：全部城市地图（含还没有映射表、按占位回退的组）都能建出几何，不报错。
func test_every_city_map_builds_geometry() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var folder: String = directory.path_join("maps/city")
	if directory.is_empty() or not PackFiles.dir_exists(folder):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var built: int = 0
	for tileset: int in 7:
		var table: Dictionary = reader.tileset(tileset)
		for map: CityMapDef in _real_maps(tileset):
			var root: Node3D = Hd2dCityGeometry.new(map, table).build()
			assert_true(root.has_node("Ground"), "地图 %d" % map.id)
			root.free()
			built += 1
	assert_eq(built, PackFiles.files_at(folder).size(), "每个地图文件都建过")
