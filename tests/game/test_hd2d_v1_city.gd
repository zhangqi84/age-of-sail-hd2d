# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/architecture/hd2d.md §5、§7、§11.4 V1（主角 hero_sprite、NPC hd2d:npc:*、文化区、
# CityChunkBuilder、验收 5 走到每个设施门口）；docs/art/hd2d-city.md 第 1.2、4.6 节。
extends GutTest

const HD2D_PORT: PackedScene = preload("res://game/scenes/hd2d/port.tscn")


func _lisbon() -> CityMapDef:
	return _city_map("000")


func _city_map(file: String) -> CityMapDef:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var path: String = directory.path_join("maps/city/%s.json" % file)
	if directory.is_empty() or not PackFiles.exists(path):
		pending("真实城市地图须设置 NEWKOUKAI2_DATA；缺数据不计为通过")
		return null
	var parsed: Variant = JSON.parse_string(PackFiles.read_text(path))
	var row: Dictionary = parsed if parsed is Dictionary else {}
	return CityMapDef.from_dict(row)


func _view(map: CityMapDef) -> Hd2dCityView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var session: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(session.reset_title())
	var walk: CityWalkState = CityWalkRules.enter(map, 0)
	session.ctx.services.city._walk = walk
	var stage: Node3D = HD2D_PORT.instantiate()
	add_child_autofree(stage)
	var view: Hd2dCityView = stage.get_node("View")
	view.configure(session, ArtResolver.new("user://missing-data"), 0.0)
	view.enter(0, walk)
	return view


func test_resolver_returns_hero_frame_sequences_with_timing() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var walk: Dictionary = art.resolve_frames(&"original:person:0:walk:left", &"hd2d")
	var frames: Array = walk.get("textures", [])
	# 帧数与步长取自若昂的美术清单（随素材更新，不在测试里写死；行走专项重做后为 6 帧）。
	var text: String = PackFiles.read_text("res://content/art/hd2d/characters/joao/manifest.json")
	var parsed: Variant = JSON.parse_string(text)
	var manifest: Dictionary = parsed if parsed is Dictionary else {}
	var states: Dictionary = Hd2dSceneDesc.section(manifest, "states")
	var walk_spec: Dictionary = Hd2dSceneDesc.section(states, "walk")
	assert_eq(frames.size(), int(Hd2dSceneDesc.number(walk_spec, "frames_per_direction", -1.0)))
	var timing: Dictionary = Hd2dSceneDesc.section(
		Hd2dSceneDesc.section(states, "walk"), "timing_by_direction"
	)
	var expected: float = Hd2dSceneDesc.number(
		Hd2dSceneDesc.section(timing, "left"), "distance_per_cycle_px", -1.0
	)
	assert_gt(expected, 0.0, "清单写了每循环像素")
	assert_almost_eq(Hd2dSceneDesc.number(walk, "distance_per_cycle_px", 0), expected, 0.001)
	# 城市镜头 D 档（2026-10-25）：人物帧减半为 32 像素/米并加 1 像素透明边，鞋底下沿第 58 行。
	assert_eq(int(Hd2dSceneDesc.number(walk, "baseline_px", 0)), 58)
	assert_eq(int(Hd2dSceneDesc.number(walk, "pixels_per_meter", 0)), 32)
	var idle: Dictionary = art.resolve_frames(&"original:person:5:idle:down", &"hd2d")
	var idle_frames: Array = idle["textures"]
	# 帧数取自阿里的美术清单（44° 待机为多帧，随素材更新，不在测试里写死）。
	var ali_text: String = PackFiles.read_text(
		"res://content/art/hd2d/characters/ali/manifest.json"
	)
	var ali_parsed: Variant = JSON.parse_string(ali_text)
	var ali: Dictionary = ali_parsed if ali_parsed is Dictionary else {}
	var ali_idle: Dictionary = Hd2dSceneDesc.section(Hd2dSceneDesc.section(ali, "states"), "idle")
	var idle_count: int = int(Hd2dSceneDesc.number(ali_idle, "frames_per_direction", -1.0))
	assert_gt(idle_count, 0, "清单写了每方向帧数")
	assert_eq(idle_frames.size(), idle_count)
	var guard: Dictionary = art.resolve_frames(&"hd2d:npc:japan:guard:idle:down", &"hd2d")
	var guard_frames: Array = guard.get("textures", [])
	assert_eq(guard_frames.size(), 4, "NPC 帧序列（#295、#307）")
	assert_eq(int(Hd2dSceneDesc.number(guard, "baseline_px", 0)), 58, "鞋底第 57 行")
	assert_eq(int(Hd2dSceneDesc.number(guard, "pixels_per_meter", 0)), 32)
	assert_true(art.resolve_frames(&"hd2d:npc:atlantis:guard:idle:down", &"hd2d").is_empty())
	assert_null(art.resolve(&"original:person:0:walk:left", &"hd2d"), "帧序列不当单图返回")
	art.strict = true
	assert_true(art.resolve_frames(&"hd2d:npc:atlantis:guard:idle:down", &"hd2d").is_empty())
	var report: Array[Dictionary] = art.strict_report()
	assert_eq(report.size(), 1)
	var reason: StringName = report[0]["reason"]
	assert_eq(reason, &"missing")


func test_hero_uses_hero_sprite_frames_anchored_at_shoe_line() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map)
	assert_eq(
		view.stage.rig.bounds,
		Rect2(0, 0, map.width * view.cell_size, map.height * view.cell_size),
		"取景限位到整张地图（hd2d.md §6）"
	)
	assert_eq(view.hero.base_id, "original:person:0")
	assert_true(view.hero.has_art())
	assert_eq(view.hero.texture.get_size(), Vector2(66, 66))
	assert_eq(view.hero.offset, Vector2(-33, -8), "鞋底下沿第 58 行落在脚底着地点")
	assert_almost_eq(view.hero.pixel_size, 1.0 / 32.0, 0.00001, "D 档人物帧 32 像素/米，世界里仍约 2 米")
	var start: Vector2i = view.walk.position()
	assert_true(CityWalkRules.step(view.walk, 1))
	view.refresh()
	await view.play_step(start, view.walk.position(), 1)
	assert_eq(view.hero.animator.state, Hd2dSpriteAnimator.WALK)
	assert_eq(view.hero.animator.direction, &"right")
	# distance_px 是换帧的相位里程：motion_drive 的重做帧起步先落并脚帧（#1620），起点不是 0，量这一格的增量。
	var anim: Hd2dSpriteAnimator = view.hero.animator
	var lead_in: float = 0.0
	var feet: Array = view.hero.sequence(anim.WALK, &"right").get("transition_frames", [])
	if view.hero.motion_drive and not feet.is_empty():
		var first: float = feet.min()
		lead_in = first / anim.frame_count * anim.distance_per_cycle_px
	assert_almost_eq(anim.distance_px - lead_in, 64.0, 1.0, "走一格前进 64 个单位（与贴图密度无关）")
	var waiting: Callable = func() -> void: await view.request_input()
	waiting.call()
	await get_tree().process_frame
	assert_eq(view.hero.animator.state, Hd2dSpriteAnimator.IDLE, "等待输入时停步")
	view.leave()


func test_npcs_request_region_ids_and_use_region_sprites() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map)
	assert_eq(view.region, &"south_europe")
	var walker: CityActor = CityActor.new()
	walker.slot = 1
	assert_eq(view.actor_id_prefix(walker), "hd2d:npc:south_europe:walker_b")
	var guard: CityActor = CityActor.new()
	guard.slot = 6
	guard.type = 2
	assert_eq(view.actor_id_prefix(guard), "hd2d:npc:south_europe:guard")
	view.walk.actors = [walker]
	walker.position = view.walk.position() + Vector2i(2, 0)
	view.refresh()
	assert_eq(view.actors.get_child_count(), 1)
	var sprite: Hd2dCharacter = view.actors.get_child(0)
	assert_true(sprite.has_art(), "南欧 NPC 用正式精灵，不再是剪影")
	assert_eq(sprite.texture.get_size(), Vector2(66, 66))
	assert_eq(sprite.offset, Vector2(-33, -8), "鞋底第 57 行落在脚底着地点")
	assert_almost_eq(sprite.pixel_size, 1.0 / 32.0, 0.00001)
	view.refresh()
	assert_eq(view.actors.get_child(0), sprite, "人物节点按槽号复用")
	view.leave()


func test_culture_regions_cover_every_port_with_known_regions() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var desc: Dictionary = reader.read("culture_regions.json")
	assert_eq(Hd2dDescSchema.check_regions(desc), [] as Array[String])
	var ports: Dictionary = desc["ports"]
	assert_eq(ports.size(), 130)
	var counts: Dictionary = {}
	for key: String in ports:
		var region: String = ports[key]
		if int(key.get_slice(":", 2)) < 100:
			var seen: int = counts.get(region, 0)
			counts[region] = seen + 1
	assert_eq(
		counts,
		{
			"south_europe": 18,
			"north_europe": 15,
			"islamic": 18,
			"americas": 15,
			"africa": 15,
			"southeast_asia": 8,
			"china": 4,
			"japan": 2,
			"india": 5
		},
		"与 hd2d-city.md 第 1.2 节的普通港分布一致"
	)
	var sources: Dictionary = desc["sources"]
	var provisional: Array = desc["provisional"]
	assert_eq(sources.size(), 130)
	assert_eq(provisional.size(), 0, "补给港已按地理逐港指定（用户 2026-10-20 方案 B）")
	for id: int in range(100, 130):
		var basis: String = sources["original:port:%d" % id]
		assert_eq(basis, "geography", "补给港 %d" % id)
	assert_eq(reader.culture_region("original:port:101"), &"north_europe", "纳尔维克")
	assert_eq(reader.culture_region("original:port:106"), &"china", "旅顺")
	assert_eq(reader.culture_region("original:port:110"), &"japan", "北海道")
	assert_eq(reader.culture_region("original:port:117"), &"north_europe", "诺姆高纬度")
	assert_eq(reader.culture_region("original:port:122"), &"americas", "圣巴巴拉")
	var lisbon: String = sources["original:port:0"]
	var colonial: String = sources["original:port:42"]
	assert_eq(lisbon, "tileset")
	assert_eq(colonial, "tileset_split")
	assert_eq(reader.culture_region("original:port:84"), &"southeast_asia")
	assert_eq(reader.culture_region("original:port:999", &"japan"), &"japan")


func test_geometry_is_chunked_for_culling() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, Hd2dSceneDesc.new().tileset(0))
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var chunks: int = 0
	for child: Node in root.get_children():
		if child.name.begins_with("Chunk_"):
			chunks += 1
			for boxes: Node in child.get_children():
				var node: MultiMeshInstance3D = boxes
				var bounds: AABB = node.get_aabb()
				assert_lte(bounds.size.x, Hd2dCityGeometry.CHUNK_CELLS + 0.01)
				assert_lte(bounds.size.z, Hd2dCityGeometry.CHUNK_CELLS + 0.01)
	assert_gt(chunks, 20)
	assert_lte(chunks, 36)


## V1 验收 5：从进港站位出发，按触屏点选同一条寻路（TravelInput）逐步走，能走到每个有效设施门位；
## 键盘与手柄给出的是同一组方向，经同一个 CityWalkRules.step。
func test_every_lisbon_facility_door_is_reachable_from_the_harbor() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map)
	var city: CityService = view.session.ctx.services.city
	var reached: Array[int] = []
	for door: Dictionary in map.doors:
		var door_x: int = door["x"]
		var door_y: int = door["y"]
		var target: Vector2i = Vector2i(door_x, door_y)
		var building: int = door["building_id"]
		if not Hd2dCitySigns.is_valid_door(map, target, building):
			continue
		var walk: CityWalkState = CityWalkRules.enter(map, 0)
		city._walk = walk
		var controls: TravelInput = view.controls
		assert_true(
			controls.set_destination(walk.position(), target, city.is_walkable),
			"建筑 %d 有路可走" % building
		)
		for guard: int in 400:
			if walk.position() == target:
				break
			var direction: int = controls.next_direction(walk.position())
			if direction < 0:
				break
			CityWalkRules.step(walk, direction)
		controls.stop_path()
		if walk.position() == target:
			reached.append(building)
	assert_eq(reached, [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10])
	view.leave()


## C1 南欧美术接入（hd2d-city.md 第 3、4.1、4.2、4.4 节）：映射表的键按港口文化区解析成
## 材质、贴花、植被；严格模式下城市构件不缺图。
func test_lisbon_geometry_uses_south_europe_materials_decals_and_flora() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.strict = true
	var table: Dictionary = Hd2dSceneDesc.new().tileset(0)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, table, 1.0, art, &"south_europe")
	var sign_maker: Hd2dCitySigns = Hd2dCitySigns.new(Hd2dSceneDesc.new().city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, sign_maker)
	geometry.prop_rules = Hd2dCityBoxProps.rules()
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var ground: MeshInstance3D = root.get_node("Ground")
	var ground_material: ShaderMaterial = ground.material_override
	var paved: bool = ground_material.get_shader_parameter(&"use_materials")
	assert_true(paved, "地面铺材质")
	var surfaces: Texture2DArray = ground_material.get_shader_parameter(&"materials")
	assert_gte(surfaces.get_layers(), 4, "土、石路、草、岸至少四种地面材质")
	var decals: Dictionary = {}
	var textured_boxes: int = 0
	for chunk: Node in root.get_children():
		if not chunk.name.begins_with("Chunk_"):
			continue
		for node: Node in chunk.find_children("*", "MultiMeshInstance3D", false, false):
			var batch: MultiMeshInstance3D = node
			var material: ShaderMaterial = batch.material_override as ShaderMaterial
			if node.name.begins_with("Decals_"):
				decals[node.name] = true
				var cut: bool = material.get_shader_parameter(&"use_mesh_uv")
				assert_true(cut)
				assert_true(geometry.fade_materials.has(material), "贴花随墙面一起半透明")
			elif material != null:
				var textured: bool = material.get_shader_parameter(&"use_texture")
				textured_boxes += 1 if textured else 0
	assert_gt(textured_boxes, 0, "盒体贴墙面、屋顶材质")
	assert_true(decals.has("Decals_window_small"), "窗贴花")
	assert_true(decals.has("Decals_arch"), "拱贴花")
	assert_true(decals.has("Decals_door_gate"), "设施门")
	assert_true(decals.has("Decals_door_house"), "学者家门")
	assert_eq(geometry.door_face(Vector2i(41, 59)), Vector2i(41, 59), "市场门贴在门位一行的南面")
	assert_true(geometry.is_door_leaf(Vector2i(42, 59)))
	assert_false(geometry.is_door_leaf(Vector2i(40, 59)))
	assert_eq(geometry._facade_decal(Vector2i(41, 57)), "", "门上方的窗不贴（门贴花盖住）")
	# 南欧植被格改栽低模树（docs/art/prop-models.md 第 5 节），不再立公告板；树的材质随道具一起半透明。
	assert_false(root.has_node("Flora"), "南欧不再立植被公告板")
	assert_gt(geometry.tree_spots.size(), 0, "树格栽了低模树")
	for y: int in map.height:
		for x: int in map.width:
			var cell: Vector2i = Vector2i(x, y)
			if geometry.category(cell) == "tree":
				assert_false(geometry.is_solid(cell), "植被格不再立绿盒 %s" % cell)
	# 映射表图块道具（#361）：钟楼十字是立在盒体顶上的低模（用户 2026-10-20 定改 3D），船台整片替换 3×3 船体盒。
	var tile_props: Node3D = root.get_node("TileProps")
	assert_false(tile_props.has_node("TileProp_cross_13_53"), "钟楼十字不再是公告板")
	var tower_key: String = geometry.tile_models.placed.get(Vector2i(13, 53), "")
	assert_eq(tower_key, "cross", "里斯本钟楼十字")
	var iron: MeshInstance3D = root.get_node("TileModels/TileModels_sign_iron")
	var iron_box: AABB = iron.mesh.get_aabb()
	var tower_top: float = geometry.height(Vector2i(13, 53))
	assert_almost_eq(iron_box.end.y, tower_top + 2.0, 0.01, "铁十字顶离盒顶 2 米")
	assert_gt(iron_box.position.y, tower_top, "铁件在盒顶上方")
	var cross_material: ShaderMaterial = iron.material_override
	var iron_texture: Texture2D = cross_material.get_shader_parameter(&"albedo_texture")
	assert_not_null(iron_texture, "铁件用 sign_iron 平铺材质")
	assert_eq(iron.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "十字投影")
	var slipway: MeshInstance3D = tile_props.get_node("TileProp_slipway_83_67")
	assert_almost_eq(slipway.position, Vector3(84.5, 0.14, 70.0), Vector3.ONE * 0.001, "南沿中点在滑道上")
	assert_almost_eq(slipway.rotation_degrees.x, -44.0, 0.01)
	assert_true(geometry.fade_materials.has(slipway.material_override), "船台随主角半透明")
	assert_true(geometry.fade_materials.has(cross_material), "十字随主角半透明")
	for y: int in range(67, 70):
		for x: int in range(83, 86):
			assert_false(geometry.is_solid(Vector2i(x, y)), "船台格不立盒体 %d,%d" % [x, y])
			assert_eq(geometry.art_key(Vector2i(x, y), "material"), "ground_dirt")
	var props: Node3D = root.get_node("Props")
	var prop_keys: Dictionary = {}
	for prop: Node in props.get_children():
		prop_keys[String(prop.name).get_slice("_", 1)] = true
	assert_gt(props.get_child_count(), 10, "码头、岸边、草地与路面摆道具")
	assert_true(prop_keys.has("bollard"), "码头系缆桩")
	assert_true(prop_keys.has("local"), "南欧地域道具")
	var missing: Array[String] = []
	for entry: Dictionary in art.strict_report():
		var id: StringName = entry["id"]
		missing.append(String(id))
	# 按区缺图记在 art_gaps（RC-131）；道具低模材质 prop_* 本来允许缺（用底色），不算。
	for id: StringName in geometry.art_gaps:
		if not String(id).contains(":mat:prop_"):
			missing.append(String(id))
	assert_eq(missing, [] as Array[String], "南欧城市构件全部入库")


## 没有美术的文化区（C5 后九区都已交付，这里用一个不存在的区键）退回按类别着色。
func test_region_without_art_falls_back_to_category_colors() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	art.strict = true
	var table: Dictionary = Hd2dSceneDesc.new().tileset(0)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, table, 1.0, art, &"no_art_region")
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var ground: MeshInstance3D = root.get_node("Ground")
	var ground_material: ShaderMaterial = ground.material_override
	var paved: bool = ground_material.get_shader_parameter(&"use_materials")
	assert_false(paved, "缺图时地面用占位色")
	assert_false(root.has_node("Flora"))
	assert_eq(art.strict_report(), [] as Array[Dictionary], "城市按区缺图不记严格缺图")
	var ids: Dictionary = geometry.art_gaps
	assert_true(ids.has(&"hd2d:city:no_art_region:mat:wall_a"), "缺失清单列出该区材质")
	assert_true(ids.has(&"hd2d:city:no_art_region:decal:window_small"))
	assert_true(ids.has(&"hd2d:city:no_art_region:flora:tree_a"))
	assert_false(root.has_node("TileProps"), "未给道具规则时不摆图块道具")
	# 本区没登记低模时十字沿用南欧的部件表，材质回退南欧同名材质；船台摆法写了 region_fallback: false
	# （各区船台尺寸不同），不回退，保留盒体。
	geometry = Hd2dCityGeometry.new(map, table, 1.0, art, &"no_art_region")
	geometry.prop_rules = Hd2dSceneDesc.new().city_props()
	assert_true(geometry.is_solid(Vector2i(84, 68)), "本区缺船台图时不回退南欧版，保留船体盒")
	root = geometry.build()
	add_child_autofree(root)
	var fallback_key: String = geometry.tile_models.placed.get(Vector2i(13, 53), "")
	assert_eq(fallback_key, "cross", "本区沿用南欧十字")
	var fallback_base: MeshInstance3D = root.get_node("TileModels/TileModels_grave_cross")
	var fallback_material: ShaderMaterial = fallback_base.material_override
	var fallback_texture: Texture2D = fallback_material.get_shader_parameter(&"albedo_texture")
	assert_eq(
		fallback_texture,
		art.resolve(&"hd2d:city:south_europe:mat:grave_cross", &"hd2d") as Texture2D,
		"石座材质回退南欧版"
	)
	# 本区与南欧都没有图的道具键：保留盒体，也不摆道具。
	var renamed: Dictionary = table.duplicate(true)
	for row: Dictionary in renamed["tiles"]:
		if row.get("prop", "") == "slipway":
			row["prop"] = "boat_shed"
	var rules: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	rules["tile_props"]["boat_shed"] = {"mount": "footprint", "tilt_degrees": 44.0}
	geometry = Hd2dCityGeometry.new(map, renamed, 1.0, art, &"no_art_region")
	geometry.prop_rules = rules
	assert_true(geometry.is_solid(Vector2i(84, 68)), "两处都缺图时保留船体盒")
	root = geometry.build()
	add_child_autofree(root)
	assert_false(root.has_node("TileProps/TileProp_boat_shed_83_67"))


## hd2d-city.md 第 4.7 节：1024×32 展开的 LUT 转成 32³ 的 3D 贴图，挂到环境的色彩校正上。
func test_light_presets_apply_lut_from_art() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var strip: Texture2D = art.resolve(&"hd2d:light:night", &"hd2d") as Texture2D
	var lut: Texture3D = Hd2dStage.lut_texture(strip)
	assert_not_null(lut)
	assert_eq([lut.get_width(), lut.get_height(), lut.get_depth()], [32, 32, 32])
	var layers: Array[Image] = Hd2dStage.lut_slices(strip)
	assert_eq(layers.size(), 32)
	var expected: Color = strip.get_image().get_pixel(7 * 32 + 3, 5)
	assert_eq(layers[7].get_pixel(3, 5).to_rgba32(), expected.to_rgba32(), "第 b 层取第 b 片")
	assert_null(Hd2dStage.lut_texture(Hd2dPlaceholder.figure(Color.WHITE)), "尺寸不符时不用")
	var stage: Hd2dStage = Hd2dStage.new()
	add_child_autofree(stage)
	assert_false(stage.environment.adjustment_enabled, "没有美术来源时不调色")
	stage.art = art
	var presets: Dictionary = Hd2dSceneDesc.new().lights()
	stage.apply_light(Hd2dLightPreset.from_desc(presets, &"night"))
	assert_true(stage.environment.adjustment_enabled)
	assert_not_null(stage.environment.adjustment_color_correction)
	var night: Texture = stage.environment.adjustment_color_correction
	stage.apply_light(Hd2dLightPreset.from_desc(presets, &"day"))
	assert_ne(stage.environment.adjustment_color_correction, night, "换预设换 LUT")
	stage.apply_light(Hd2dLightPreset.from_desc(presets, &"night"))
	assert_eq(stage.environment.adjustment_color_correction, night, "同一 LUT 只转换一次")


## door_at 门的贴花键按共用地图的门数据推导：有挂牌的设施门用 door_gate，其余用 door_house，无效门跳过。
func test_door_decals_follow_map_doors_only() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var sign_maker: Hd2dCitySigns = Hd2dCitySigns.new(Hd2dSceneDesc.new().city_signs(), art)
	var decals: Dictionary = Hd2dCityView.door_decals(map, sign_maker)
	assert_eq(decals.size(), 11, "建筑 0–10；建筑 11 的 255,255 跳过")
	var market: String = decals.get(Vector2i(41, 59), "")
	var scholar: String = decals.get(Vector2i(69, 49), "")
	assert_eq(market, "door_gate", "市场")
	assert_eq(scholar, "door_house", "学者家（建筑 7，无挂牌）")
	assert_false(decals.has(Vector2i(255, 255)))


## 原版画了门、但不在 door_at 里的门也贴 door_house（用户 2026-10-20 提出）：门扇由映射表 door_leaf 标出，
## 位置与原版门扇逐格对应；已有 door_at 门的立面不重复贴。
func test_drawn_doors_get_house_decals_matching_original_leaves() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var table: Dictionary = Hd2dSceneDesc.new().tileset(0)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, table, 1.0, art, &"south_europe")
	var sign_maker: Hd2dCitySigns = Hd2dCitySigns.new(Hd2dSceneDesc.new().city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, sign_maker)
	var drawn: Array[Vector2i] = geometry.drawn_doors()
	assert_eq(drawn.size(), 23, "左右门扇相邻的列，每列取最下一行")
	assert_true(drawn.has(Vector2i(9, 3)), "北墙民居门（上半 41/42 在第 2 行，下半 22/23 在第 3 行）")
	assert_eq(geometry.door_face(Vector2i(9, 3)), Vector2i(9, 2), "下半可走，贴在上半那一行的南面")
	assert_eq(geometry.door_face(Vector2i(36, 60)), Vector2i(36, 60), "两行都是上半门扇时贴最下一行")
	assert_eq(
		geometry.door_face(Vector2i(41, 60)),
		geometry.door_face(Vector2i(41, 59)),
		"市场门：原版门扇与 door_at 推出同一立面"
	)
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var counts: Dictionary = {}
	for chunk: Node in root.get_children():
		for child: Node in chunk.get_children():
			if child is MultiMeshInstance3D and String(child.name).begins_with("Decals_door"):
				var multi: MultiMeshInstance3D = child
				var before: int = counts.get(String(child.name), 0)
				counts[String(child.name)] = before + multi.multimesh.instance_count
	var gates: int = counts.get("Decals_door_gate", 0)
	var houses: int = counts.get("Decals_door_house", 0)
	assert_eq(gates, 10, "设施门不变")
	assert_eq(houses, 14, "学者家 1 扇 + 原版画的门 13 扇（北墙 12、36,60）")


## 组 3（主导 2026-10-20 定）：成片丛林按 city_props 的 flora 稀疏取样；船台按簇切成 3 列一块，5 行以上用
## slipway_long、4 行以下用 slipway，按行数选图并按实际行数拉伸（#382 新大陆船台：slipway 3 行、
## slipway_long 6 行）；各区船台尺寸不同，缺图时不回退南欧版，保留盒体（日本区见上一项）。
func test_group3_jungle_is_thinned_and_slipways_pick_art_by_rows() -> void:
	var jungle: CityMapDef = _city_map("100")
	var harbor: CityMapDef = _city_map("042")
	if jungle == null or harbor == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var table: Dictionary = Hd2dSceneDesc.new().tileset(3)
	var rules: Dictionary = Hd2dSceneDesc.new().city_props().duplicate(true)
	# 用南欧植被图出公告板（新大陆植被属 C4），只比数量；南欧已改栽低模树，这里去掉树种表仍按公告板抽稀。
	rules.erase("trees")
	var dense: Hd2dCityGeometry = Hd2dCityGeometry.new(jungle, table, 1.0, art, &"south_europe")
	var dense_root: Node3D = dense.build()
	add_child_autofree(dense_root)
	var thinned: Hd2dCityGeometry = Hd2dCityGeometry.new(jungle, table, 1.0, art, &"south_europe")
	thinned.prop_rules = rules
	var thinned_root: Node3D = thinned.build()
	add_child_autofree(thinned_root)
	var before: int = dense_root.get_node("Flora").get_child_count()
	var after: int = thinned_root.get_node("Flora").get_child_count()
	assert_lt(after, before * 2 / 3, "地图 100 的丛林墙抽稀（%d → %d）" % [before, after])
	assert_gt(after, 30, "丛林仍成片")
	var spec: Dictionary = thinned.tile_prop_spec("slipway_long")
	assert_eq(Hd2dSceneDesc.text(spec, "mount", ""), "footprint")
	var yard: Hd2dCityGeometry = Hd2dCityGeometry.new(harbor, table, 1.0, art, &"americas")
	yard.prop_rules = rules
	assert_eq(yard.tile_prop(Vector2i(33, 63)), "slipway", "映射表只标船台，长短按簇的行数在视图里定")
	var clusters: Dictionary = yard._footprint_clusters()
	var entry: Dictionary = clusters.get(Vector2i(33, 63), {})
	var chosen: String = entry.get("key", "")
	assert_eq(chosen, "slipway_long", "3×6 加船尾的一簇用长船台")
	var long_texture: Texture2D = yard.tile_prop_texture("slipway_long")
	assert_not_null(long_texture, "新大陆长船台图（#382）")
	var own: Texture2D = yard.art_texture("prop", "slipway_long")
	assert_eq(long_texture, own, "用新大陆本区的长船台图 hd2d:city:americas:prop:slipway_long")
	assert_not_null(yard.tile_prop_texture("slipway"), "新大陆 3 行船台图（#382）")
	assert_false(yard.is_solid(Vector2i(33, 63)), "有图时整簇换成公告板，不立盒体")
	var first: Vector2i = entry["low"]
	var last: Vector2i = entry["high"]
	var yard_root: Node3D = yard.build()
	add_child_autofree(yard_root)
	var board: MeshInstance3D = yard_root.get_node(
		"TileProps/TileProp_slipway_long_%d_%d" % [first.x, first.y]
	)
	var quad: QuadMesh = board.mesh
	var drawn: float = long_texture.get_height() / Hd2dCityGeometry.PIXELS_PER_METER
	var stretch: float = (last.y - first.y + 1) / 6.0
	assert_almost_eq(quad.size.y, drawn * stretch, 0.001, "贴图按簇的实际行数与 6 行之比拉伸")
	# 全组 3 统计：并排的簇按 3 列切开后，每块不超过 3 列；5 行以上用长船台。
	var shorts: int = 0
	var longs: int = 0
	for file: String in [
		"042",
		"043",
		"044",
		"045",
		"046",
		"047",
		"048",
		"049",
		"050",
		"051",
		"052",
		"053",
		"054",
		"055",
		"056",
		"057",
		"058",
		"059",
		"060",
		"061",
		"062",
		"063",
		"064",
		"065",
		"066",
		"067",
		"068",
		"069",
		"070",
		"071",
		"084",
		"086",
		"087",
		"088",
		"089",
		"090",
		"091",
		"093",
		"100"
	]:
		var each: Hd2dCityGeometry = Hd2dCityGeometry.new(_city_map(file), table, 1.0, art)
		each.prop_rules = rules
		var blocks: Dictionary = {}
		var found: Dictionary = each._footprint_clusters()
		for cell: Vector2i in found:
			var block: Dictionary = found[cell]
			var low: Vector2i = block["low"]
			var high: Vector2i = block["high"]
			assert_lte(high.x - low.x + 1, 3, "地图 %s 的船台块不超过 3 列" % file)
			var rows: int = high.y - low.y + 1
			var key: String = block["key"]
			assert_eq(key == "slipway_long", rows >= 5, "地图 %s 行数 %d 选 %s" % [file, rows, key])
			blocks[low] = key
		for low: Vector2i in blocks:
			var key: String = blocks[low]
			if key == "slipway_long":
				longs += 1
			else:
				shorts += 1
	gut.p("组 3 船台块：slipway %d，slipway_long %d" % [shorts, longs])
	assert_gt(longs, 0)
	assert_gt(shorts, 0)


## 立面贴花：有对应图块的键按映射表 decal 字段贴（45/46 二层窗、216/231 遮阳篷），
## 原版没有图块的 ornament、balcony 按 city_props.json 的 decal_scatter 稀疏散布；烟囱见下一项。
func test_facade_decals_follow_table_and_scatter_rules() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var table: Dictionary = Hd2dSceneDesc.new().tileset(0)
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(map, table, 1.0, art, &"south_europe")
	var sign_maker: Hd2dCitySigns = Hd2dCitySigns.new(Hd2dSceneDesc.new().city_signs(), art)
	geometry.door_decals = Hd2dCityView.door_decals(map, sign_maker)
	geometry.prop_rules = Hd2dCityBoxProps.rules()
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var counts: Dictionary = {}
	for chunk: Node in root.get_children():
		for child: Node in chunk.get_children():
			if child is MultiMeshInstance3D and String(child.name).begins_with("Decals_"):
				var multi: MultiMeshInstance3D = child
				var before: int = counts.get(String(child.name), 0)
				counts[String(child.name)] = before + multi.multimesh.instance_count
	# RC-457：王宫整体搭后，二层窗（王宫拱窗图块）与散布装饰（落在没归户的盒体上）在里斯本已无落点，不再验。
	for key: String in ["awning", "balcony"]:
		var placed: int = counts.get("Decals_" + key, 0)
		assert_gt(placed, 0, "里斯本有 %s 贴花" % key)
	assert_false(counts.has("Decals_window_upper"), "王宫拱窗图块已由王宫段接管")
	assert_true(root.has_node("Chimneys"), "屋顶上有烟囱低模")
	var reasons: Array[String] = Hd2dDescSchema.check_props(Hd2dSceneDesc.new().city_props())
	assert_eq(reasons, [] as Array[String], "decal_scatter 通过字段校验")
	# 没有散布规则时只按映射表贴：不出装饰、阳台与烟囱。
	geometry = Hd2dCityGeometry.new(map, table, 1.0, art, &"south_europe")
	geometry.door_decals = Hd2dCityView.door_decals(map, sign_maker)
	root = geometry.build()
	add_child_autofree(root)
	assert_false(root.has_node("Chimneys"), "没有烟囱规则时不建 Chimneys")
	for chunk: Node in root.get_children():
		assert_false(chunk.has_node("Decals_ornament"))


## 烟囱低模（主导 2026-10-20，docs/art/chimney-models.md）：建筑几何的一部分，身为 0.6 米见方的长方体，露出屋面
## 0.8 米、插进屋顶 0.3 米；帽形按区（hip、pots、dome、lip、gable），总高见规格；材质用本区 chimney、
## chimney_cap 平铺，缺图时墙色加深（不是洋红占位色）；受投影、随主角半透明；只放在南邻是同高屋顶的格。
func test_chimneys_are_low_poly_parts_of_roofs() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var rules: Dictionary = Hd2dCityBoxProps.rules()
	var spec: Dictionary = Hd2dSceneDesc.section(rules, "chimneys")
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, art, &"south_europe"
	)
	geometry.prop_rules = rules
	var root: Node3D = geometry.build()
	add_child_autofree(root)
	var cells: Array[Vector2i] = Hd2dCityChimneys.new(geometry, spec).cells()
	assert_gt(cells.size(), 4, "里斯本屋顶上有烟囱")
	assert_false(cells.has(Vector2i(13, 53)), "钟楼 (13,53) 上不放烟囱")
	for cell: Vector2i in cells:
		var south: Vector2i = cell + Vector2i(0, 1)
		assert_true(geometry.is_solid(south), "不在檐口那一行 %s" % cell)
		assert_almost_eq(geometry.height(south), geometry.height(cell), 0.001, "南邻同高 %s" % cell)
		assert_gt(cell.x * cell.y, 0, "不在地图外沿")
		assert_eq(geometry.tile_prop(cell), "", "不与钟楼十字等图块道具叠放 %s" % cell)
	for part: String in ["body", "cap", "flue"]:
		var node: MeshInstance3D = root.get_node("Chimneys/Chimneys_%s" % part)
		assert_eq(node.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "%s 投影" % part)
		var material: ShaderMaterial = node.material_override
		assert_true(geometry.fade_materials.has(material), "%s 随主角半透明" % part)
	var body: MeshInstance3D = root.get_node("Chimneys/Chimneys_body")
	var body_material: ShaderMaterial = body.material_override
	var own: Texture2D = geometry.art_texture("mat", "chimney")
	assert_not_null(own, "南欧烟囱身材质（#385）")
	var used: Texture2D = body_material.get_shader_parameter(&"albedo_texture")
	assert_eq(used, own, "身用本区 chimney 材质")
	var first: Vector2i = cells[0]
	var roof: float = geometry.height(first)
	var lowest: float = _top_of(body.mesh, first, true)
	assert_almost_eq(lowest, roof - 0.3, 0.001, "身插进屋顶 0.3 米，不留缝")
	# 各区帽形的露出总高（docs/art/chimney-models.md）。
	var totals: Dictionary = {
		&"south_europe": 1.26,
		&"americas": 1.26,
		&"north_europe": 1.22,
		&"islamic": 1.24,
		&"africa": 0.88,
		&"southeast_asia": 1.22,
	}
	for region: StringName in totals:
		var each: Hd2dCityGeometry = Hd2dCityGeometry.new(map, reader.tileset(0), 1.0, art, region)
		each.prop_rules = rules
		var built: Node3D = each.build()
		add_child_autofree(built)
		var top: float = 0.0
		for part: String in ["body", "cap"]:
			var mesh: Mesh = (built.get_node("Chimneys/Chimneys_%s" % part) as MeshInstance3D).mesh
			top = maxf(top, _top_of(mesh, first, false))
		var expected: float = totals[region]
		assert_almost_eq(top - roof, expected, 0.002, "%s 烟囱露出屋面 %.2f 米" % [region, expected])
	var japan: Hd2dCityGeometry = Hd2dCityGeometry.new(map, reader.tileset(0), 1.0, art, &"japan")
	japan.prop_rules = rules
	var japan_root: Node3D = japan.build()
	add_child_autofree(japan_root)
	assert_false(japan_root.has_node("Chimneys"), "没有登记帽形的区不放烟囱")
	var bare: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, null, &"south_europe"
	)
	bare.prop_rules = rules
	var bare_root: Node3D = bare.build()
	add_child_autofree(bare_root)
	var plain: ShaderMaterial = (
		(bare_root.get_node("Chimneys/Chimneys_body") as MeshInstance3D).material_override
	)
	var tint: Color = plain.get_shader_parameter(&"albedo")
	var wall: Color = bare.colors.get("wall", Color.BLACK)
	assert_eq(tint, wall * Hd2dCityChimneys.FALLBACK_TINT, "缺材质时墙色加深")
	assert_ne(tint, Hd2dCityGeometry.UNKNOWN_COLOR, "不是洋红占位色")
	var reasons: Array[String] = Hd2dDescSchema.check_props(rules)
	assert_eq(reasons, [] as Array[String], "chimneys 通过字段校验")


## 网格在某格水平范围内（格心 ±0.5 米）顶点的最低（lowest 为真）或最高 y。
func _top_of(mesh: Mesh, cell: Vector2i, lowest: bool) -> float:
	var arrays: Array = mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var found: float = INF if lowest else -INF
	for point: Vector3 in points:
		if absf(point.x - cell.x - 0.5) > 0.5 or absf(point.z - cell.y - 0.5) > 0.5:
			continue
		found = minf(found, point.y) if lowest else maxf(found, point.y)
	return found


## 地域道具 local_1–4 按 city_props 的 local_props 分区摆放：都在路边的不可走格上，street 2 格内有建筑，
## plaza 1 格内没有盒体；
## 组 3 图块 88 的墓地十字按 tile_props 的 ground 立在地面上，为低模。
func test_region_props_follow_placements_and_grave_cross_stands_on_ground() -> void:
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var rules: Dictionary = reader.city_props()
	var cases: Array = [
		["034", 1, &"north_europe"],
		["002", 2, &"islamic"],
		["048", 3, &"americas"],
		["069", 3, &"africa"],
		["087", 3, &"southeast_asia"],
	]
	var local: Dictionary = Hd2dSceneDesc.section(rules, "local_props")
	var regions: Dictionary = Hd2dSceneDesc.section(local, "regions")
	for item: Array in cases:
		var file: String = item[0]
		var tileset: int = item[1]
		var region: StringName = item[2]
		var map: CityMapDef = _city_map(file)
		if map == null:
			return
		var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
			map, reader.tileset(tileset), 1.0, art, region
		)
		geometry.prop_rules = rules
		var root: Node3D = geometry.build()
		add_child_autofree(root)
		var assigned: Dictionary = Hd2dSceneDesc.section(regions, String(region))
		var kinds: Dictionary = {}
		var found: int = 0
		for prop: Node in root.get_node("Props").get_children():
			var parts: PackedStringArray = String(prop.name).split("_")
			if parts.size() < 5 or parts[1] != "local":
				continue
			found += 1
			var key: String = "local_" + parts[2]
			var cell: Vector2i = Vector2i(parts[3].to_int(), parts[4].to_int())
			var kind: String = assigned.get(key, "")
			kinds[key] = true
			var beside: bool = false
			for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				beside = beside or geometry.stands_on(cell + step)
			assert_true(beside, "%s %s 在路边 %s" % [region, key, cell])
			assert_false(geometry.stands_on(cell), "道具不放在可走格")
			var wall_near: int = 0
			var wall_adjacent: int = 0
			for dy: int in range(-2, 3):
				for dx: int in range(-2, 3):
					if geometry.is_solid(cell + Vector2i(dx, dy)):
						wall_near += 1
						if absi(dx) <= 1 and absi(dy) <= 1:
							wall_adjacent += 1
			assert_gt(cell.x * cell.y, 0, "不放在地图边缘一圈 %s" % cell)
			assert_lt(cell.x, map.width - 1)
			assert_lt(cell.y, map.height - 1)
			for step: int in range(1, 3):
				assert_false(geometry.is_solid(cell + Vector2i(0, step)), "南边不被房子挡住 %s" % cell)
			if kind == "street":
				assert_gt(wall_near, 0, "%s %s 靠着建筑 %s" % [region, key, cell])
			elif kind == "quay":
				assert_eq(geometry.category(cell), "shore", "%s %s 在岸边 %s" % [region, key, cell])
			else:
				assert_eq(kind, "plaza")
				assert_eq(wall_adjacent, 0, "%s %s 在开阔处 %s" % [region, key, cell])
		gut.p("%s（地图 %s）：地域道具 %d 件，%d 种" % [region, file, found, kinds.size()])
		assert_gte(kinds.size(), 2, "%s 至少两种地域道具" % region)
	var grave: CityMapDef = _city_map("048")
	if grave == null:
		return
	var yard: Hd2dCityGeometry = Hd2dCityGeometry.new(
		grave, reader.tileset(3), 1.0, art, &"americas"
	)
	yard.prop_rules = rules
	var yard_root: Node3D = yard.build()
	add_child_autofree(yard_root)
	var crosses: int = 0
	for cell: Vector2i in yard.tile_models.placed:
		if yard.tile_models.placed[cell] == "grave_cross":
			crosses += 1
			assert_false(yard.is_solid(cell), "墓地十字格不立盒体 %s" % cell)
	assert_eq(crosses, 8, "港 48 墓地的 8 个十字")
	if yard_root.has_node("TileProps"):
		for node: Node in yard_root.get_node("TileProps").get_children():
			assert_false(String(node.name).begins_with("TileProp_grave_cross_"), "不再立公告板十字")
	var mound: MeshInstance3D = yard_root.get_node("TileModels/TileModels_grave_ground")
	assert_almost_eq(mound.mesh.get_aabb().position.y, 0.0, 0.001, "土堆立在地面上")


## 门旁挂牌挂在挂牌那一列建筑的实际前沿：组 3 高脚屋的墙比门面往南凸出两行，挂点随之外移，不嵌进墙里；
## 里斯本门面与墙齐平，挂点仍是两脚格南沿。
func test_sign_hangs_on_actual_wall_front_beside_door() -> void:
	var lisbon: CityMapDef = _lisbon()
	if lisbon == null:
		return
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	var parsed: Variant = JSON.parse_string(
		PackFiles.read_text(directory.path_join("maps/city/057.json"))
	)
	var row: Dictionary = parsed if parsed is Dictionary else {}
	var stilt: CityMapDef = CityMapDef.from_dict(row)
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var lisbon_geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		lisbon, reader.tileset(0), 1.0, art
	)
	assert_almost_eq(lisbon_geometry.sign_wall_front(Vector2i(41, 59)), 61.0, 0.001, "里斯本港务所")
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(stilt, reader.tileset(3), 1.0, art)
	assert_almost_eq(geometry.sign_wall_front(Vector2i(39, 60)), 63.0, 0.001, "港 57 建筑 1")
	var signs: Hd2dCitySigns = Hd2dCitySigns.new(reader.city_signs(), art)
	signs.wall_front = geometry.sign_wall_front
	var root: Node3D = signs.build(stilt)
	add_child_autofree(root)
	var sign: Node3D = root.get_node("Sign_1_%s" % signs.key_for(1, stilt.tileset_id))
	assert_almost_eq(sign.position.z, 63.0, 0.001, "挂牌挂在凸出墙的南面")
	assert_false(geometry.is_solid(Vector2i(41, 63)), "挂牌前方不是墙")


## V1 验收 3：点选 NPC、门、道具所在格都返回该逻辑格（拾取打在地面上，与公告板无关）。
func test_pick_cell_returns_npc_door_and_prop_cells() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map)
	await get_tree().process_frame
	var hero: Vector2i = view.walk.position()
	var walker: CityActor = CityActor.new()
	walker.slot = 0
	walker.position = hero + Vector2i(2, 0)
	view.walk.actors = [walker]
	view.refresh()
	var targets: Array[Vector2i] = [hero, walker.position]
	var camera: Camera3D = view.stage.camera()
	var props: Node = view.stage.world.get_node("Geometry/CityGeometry/Props")
	for prop: Node in props.get_children():
		var parts: PackedStringArray = String(prop.name).split("_")
		var cell: Vector2i = Vector2i(int(parts[-2]), int(parts[-1]))
		if Hd2dPicker.on_screen(camera, Hd2dPicker.square_center(cell, view.cell_size)):
			targets.append(cell)
	assert_gt(targets.size(), 2, "进港站位附近有道具")
	for cell: Vector2i in targets:
		assert_true(Hd2dPicker.on_screen(camera, Hd2dPicker.square_center(cell, view.cell_size)))
		assert_eq(view.pick_cell(view.cell_screen_position(cell)), cell, "格 %s" % cell)
	view.leave()


## 组 1 图块 53（主导 2026-10-20）：贴着教堂屋顶时是钟楼尖顶（5.5 米盒体加十字）；四邻都不是立体盒体时按映射表的
## isolated 换成墓地十字（地图 034：1 座钟楼、6 个墓地十字；地面类别、grave_cross 立在地面上，为低模）。
## 规则写在映射表里，不按地图号判断。
func test_tile53_alone_on_street_is_grave_cross_not_bell_tower() -> void:
	var yard: CityMapDef = _city_map("034")
	var church: CityMapDef = _city_map("027")
	if yard == null or church == null:
		return
	var art: ArtResolver = ArtResolver.new("user://missing-data")
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var rules: Dictionary = reader.city_props()
	var north: Hd2dCityGeometry = Hd2dCityGeometry.new(
		yard, reader.tileset(1), 1.0, art, &"north_europe"
	)
	north.prop_rules = rules
	var crosses: Array[Vector2i] = []
	for y: int in yard.height:
		for x: int in yard.width:
			if north.tile_at(Vector2i(x, y)) == 53:
				crosses.append(Vector2i(x, y))
	assert_eq(crosses.size(), 7, "地图 034 共 7 处图块 53")
	# (33,67) 南邻是教堂屋顶，仍是钟楼；其余 6 处孤立在墓地街面上。
	crosses.erase(Vector2i(33, 67))
	assert_eq(north.category(Vector2i(33, 67)), "roof", "贴着教堂屋顶的 53 仍是钟楼")
	# 十字是低模（用户 2026-10-20 定改 3D，docs/art/grave-cross-models.md），格上不立盒体；各区总高 1.2 米。
	assert_true(north.tile_models.has_model("grave_cross"), "北欧登记了墓地十字低模")
	for cell: Vector2i in crosses:
		assert_eq(north.category(cell), "ground", "孤立的 53 按地面处理 %s" % cell)
		assert_eq(north.tile_prop(cell), "grave_cross")
		assert_false(north.is_solid(cell), "不立盒体，不是 5.5 米钟楼 %s" % cell)
	for region: StringName in [
		&"north_europe", &"south_europe", &"americas", &"africa", &"southeast_asia"
	]:
		var yard_geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
			yard, reader.tileset(1), 1.0, art, region
		)
		yard_geometry.prop_rules = rules
		var root: Node3D = yard_geometry.build()
		add_child_autofree(root)
		var placed: Dictionary = yard_geometry.tile_models.placed
		for cell: Vector2i in crosses:
			var placed_key: String = placed.get(cell, "")
			assert_eq(placed_key, "grave_cross", "%s 立低模十字 %s" % [region, cell])
		var stone: MeshInstance3D = root.get_node("TileModels/TileModels_grave_cross")
		var ground: MeshInstance3D = root.get_node("TileModels/TileModels_grave_ground")
		for cell: Vector2i in crosses:
			assert_almost_eq(
				_top_of(stone.mesh, cell, false), 1.2, 0.001, "%s 十字总高 1.2 %s" % [region, cell]
			)
		assert_almost_eq(ground.mesh.get_aabb().position.y, 0.0, 0.001, "%s 地面块贴地" % region)
		assert_eq(stone.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		var material: ShaderMaterial = stone.material_override
		assert_true(yard_geometry.fade_materials.has(material), "%s 十字随主角半透明" % region)
		var texture: Texture2D = material.get_shader_parameter(&"albedo_texture")
		assert_eq(
			texture,
			art.resolve(StringName("hd2d:city:%s:mat:grave_cross" % region), &"hd2d") as Texture2D,
			"%s 用本区石材（新大陆、非洲、南洋是木头）" % region
		)
	var tower: Hd2dCityGeometry = Hd2dCityGeometry.new(
		church, reader.tileset(1), 1.0, art, &"north_europe"
	)
	tower.prop_rules = rules
	var towers: int = 0
	for y: int in church.height:
		for x: int in church.width:
			var cell: Vector2i = Vector2i(x, y)
			if tower.tile_at(cell) == 53:
				towers += 1
				assert_eq(tower.category(cell), "roof", "贴着屋顶的 53 仍是钟楼 %s" % cell)
				assert_almost_eq(tower.height(cell), 4.4, 0.001, "屋顶类盒体 4.4 米（9.40）")
				assert_eq(tower.tile_prop(cell), "cross")
	assert_eq(towers, 1, "地图 027 的钟楼")
	var reasons: Array[String] = Hd2dDescSchema.check_tileset(reader.tileset(1))
	assert_eq(reasons, [] as Array[String], "isolated 通过字段校验")
	assert_eq(Hd2dDescSchema.check_props(rules), [] as Array[String], "tile_models 通过字段校验")
	var broken: Dictionary = rules.duplicate(true)
	broken["tile_models"]["grave_cross"]["regions"]["africa"] = "atlantis"
	assert_has(
		Hd2dDescSchema.check_props(broken),
		"tile_models.grave_cross.regions.africa: unknown region atlantis"
	)


## 低模表只弱引用几何：几何搭完、节点释放、丢掉引用后要能释放（曾互相持有，每建一次城市几何
## 就漏一整套材质与贴图，GUT 退出时报 RID 泄漏、退出码为 1）。
func test_geometry_is_released_after_build() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var geometry: Hd2dCityGeometry = Hd2dCityGeometry.new(
		map, reader.tileset(0), 1.0, ArtResolver.new("user://missing-data"), &"south_europe"
	)
	geometry.prop_rules = reader.city_props()
	assert_not_null(geometry.tile_models, "用到低模表，曾经的引用环由此而来")
	var root: Node3D = geometry.build()
	assert_gt(geometry.fade_materials.size(), 0)
	var material: WeakRef = weakref(geometry.fade_materials[0])
	var tracked: WeakRef = weakref(geometry)
	root.free()
	geometry = null
	assert_true(tracked.get_ref() == null, "几何已释放")
	assert_true(material.get_ref() == null, "淡出材质随几何释放")


func test_city_view_releases_geometry_when_freed() -> void:
	var map: CityMapDef = _lisbon()
	if map == null:
		return
	var view: Hd2dCityView = _view(map)
	var tracked: WeakRef = weakref(view.geometry)
	var stage: Node = view.get_parent()
	stage.get_parent().remove_child(stage)
	stage.free()
	view = null
	assert_true(tracked.get_ref() == null, "视图释放后城市几何不残留")
