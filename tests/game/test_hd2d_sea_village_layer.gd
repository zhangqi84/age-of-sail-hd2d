# 验收：无（A2 海上村落标记接线：用户 2026-11-18 定茅草屋群，始终显示、不分已发现与未发现；美术 12 月初入库前开关默认关）。
extends GutTest

const SEA: String = "res://content/hd2d/scenes/sea.json"
## 偏到上限仍压水的村落（主导 11-21 要清单；地图逻辑水格离村落太近，只能尽量少压）。
const STUCK_IDS: Array[int] = [1, 25, 74, 94, 95, 96]


class StubArt:
	extends ArtResolver
	var asked: Array[StringName] = []

	func resolve(id: StringName, _art_set: StringName = &"classic") -> Resource:
		asked.append(id)
		return PlaceholderTexture2D.new() if String(id).begins_with("hd2d:sea:village:") else null


func _layer() -> Hd2dSeaVillageLayer:
	var desc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SEA))
	var layer: Hd2dSeaVillageLayer = Hd2dSeaVillageLayer.new()
	layer.configure(desc, 1.0)
	return layer


func _data(rows: Array[Dictionary]) -> GameData:
	var data: GameData = GameData.new()
	data._tables["discoveries"] = rows
	return data


func _chunk() -> Hd2dSeaChunk:
	var chunk: Hd2dSeaChunk = Hd2dSeaChunk.new()
	chunk.chunk = Vector2i(1, 2)
	chunk.rect = Rect2(Vector2(230, 260), Vector2(260, 155))
	chunk.core = Rect2(Vector2(240, 270), Vector2(240, 135))
	return autofree(chunk)


func test_sea_json_ships_villages_on_with_three_variants() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	assert_true(layer.enabled, "RC-332：美术终稿已入库（#1741），海上默认显示村落标记")
	assert_eq(layer.variants.size(), 3)
	assert_almost_eq(layer.width_cells, 2.2, 0.001)
	assert_true(layer.surfaces.has_all(["desert", "snow", "forest"]))


func test_build_keeps_every_site_and_skips_placeholders() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	var rows: Array[Dictionary] = [
		{
			"id": 0,
			"key": "original:discovery:0",
			"world_x": 168,
			"world_y": 270,
			"difficulty": 10,
			"category": 4
		},
		{
			"id": 7,
			"key": "original:discovery:7",
			"world_x": 300,
			"world_y": 300,
			"difficulty": 3,
			"category": 2
		},
		{
			"id": 98,
			"key": "original:discovery:98",
			"world_x": 0,
			"world_y": 0,
			"difficulty": 0,
			"category": 0
		},
	]
	layer.build(_data(rows))
	assert_eq(layer.sites.size(), 2, "原版占位 98 号（难度 0、地图左上角）不画")
	var cell: Vector2i = layer.sites[1]["cell"]
	assert_eq(cell, Vector2i(300, 300))


func test_variant_by_id_and_surface_by_biome() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	var biome: Dictionary = {"value": "arctic"}
	layer.biome_at = func(_center: Vector2) -> String:
		var value: String = biome["value"]
		return value
	var site: Dictionary = {"id": 7, "cell": Vector2i(300, 300)}
	var placement: Dictionary = layer.placement_of(site, Vector3(1, 2, 3))
	var variant: int = placement["variant"]
	var surface: String = placement["surface"]
	assert_eq(variant, 1, "7 % 3")
	assert_eq(surface, "snow")
	var local: Vector3 = placement["local"]
	assert_almost_eq(local.y, 2.01, 0.0001, "抬离地面 0.01 格")
	biome["value"] = "desert"
	assert_eq(layer.surface_of(Vector2.ZERO), "desert")
	biome["value"] = "india"
	assert_eq(layer.surface_of(Vector2.ZERO), "forest", "没列的档案按默认地貌")
	layer.biome_at = Callable()
	assert_eq(layer.surface_of(Vector2.ZERO), "forest", "没有地貌数据时按默认地貌")


func test_quad_puts_anchor_pixel_on_node_origin() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	var variant: Dictionary = {"size": [512, 497], "anchor_px": [248, 266]}
	var mesh: QuadMesh = layer.quad(variant)
	assert_almost_eq(mesh.size.x, 2.2, 0.0001, "整张图宽 2.2 格")
	var per_pixel: float = 2.2 / 512.0
	# 锚点像素在面片局部坐标：左上角 (−w/2, h/2) + (ax, −ay) × 每像素米数，再加中心偏移
	var anchor: Vector2 = (
		Vector2(-mesh.size.x / 2.0 + 248 * per_pixel, mesh.size.y / 2.0 - 266 * per_pixel)
		+ Vector2(mesh.center_offset.x, mesh.center_offset.y)
	)
	assert_almost_eq(anchor.x, 0.0, 0.0001)
	assert_almost_eq(anchor.y, 0.0, 0.0001)


func test_attach_chunk_only_when_enabled_and_inside_core() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	layer.sites = [
		{"id": 4, "cell": Vector2i(300, 300)},
		{"id": 5, "cell": Vector2i(100, 300)},
	]
	var chunk: Hd2dSeaChunk = _chunk()
	layer.attach_chunk(chunk)
	assert_eq(chunk.get_child_count(), 0, "开关关着不挂")
	layer.enabled = true
	layer.attach_chunk(chunk)
	assert_eq(chunk.get_child_count(), 0, "图取不到时不挂")
	layer.maker = func(placement: Dictionary) -> Node3D:
		var node: Node3D = Node3D.new()
		var at: Vector3 = placement["local"]
		node.position = at
		return node
	layer.attach_chunk(chunk)
	assert_eq(chunk.get_child_count(), 1, "只挂核心范围内的地点")
	var node: Node3D = chunk.get_child(0) as Node3D
	assert_eq(String(node.name), "Village_4")
	# 2×2 中心 (301, 301) 相对区块原点 (230, 260)
	assert_almost_eq(node.position.x, 71.0, 0.0001)
	assert_almost_eq(node.position.z, 41.0, 0.0001)


func test_default_sprite_stacks_ground_then_house_and_follows_night() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	var art: StubArt = StubArt.new()
	layer.resolver = art
	var placement: Dictionary = layer.placement_of(
		{"id": 2, "cell": Vector2i(300, 300)}, Vector3.ZERO
	)
	var node: Node3D = autofree(layer.make_sprite(placement))
	assert_not_null(node)
	assert_eq(node.get_child_count(), 2)
	var ground: ShaderMaterial = (
		(node.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	)
	var house: ShaderMaterial = (
		(node.get_child(1) as MeshInstance3D).material_override as ShaderMaterial
	)
	var is_ground: bool = ground.get_shader_parameter("is_ground")
	assert_true(is_ground)
	assert_gt(house.render_priority, ground.render_priority, "屋子画在地基上")
	assert_true(art.asked.has(&"hd2d:sea:village:c:house"), "2 % 3 取第三种构图")
	layer.set_night_amount(0.6)
	var ground_night: float = ground.get_shader_parameter("night")
	var house_night: float = house.get_shader_parameter("night")
	assert_almost_eq(ground_night, 0.6, 0.0001)
	assert_almost_eq(house_night, 0.6, 0.0001)


func test_house_layer_uses_its_own_night_multiply() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	layer.resolver = StubArt.new()
	var placement: Dictionary = layer.placement_of(
		{"id": 2, "cell": Vector2i(300, 300)}, Vector3.ZERO
	)
	var node: Node3D = autofree(layer.make_sprite(placement))
	var ground: ShaderMaterial = (
		(node.get_child(0) as MeshInstance3D).material_override as ShaderMaterial
	)
	var house: ShaderMaterial = (
		(node.get_child(1) as MeshInstance3D).material_override as ShaderMaterial
	)
	var look: Dictionary = layer.surfaces[layer.surface_of(Vector2(301, 301))]
	var ground_values: Array = look["night_multiply"]
	var house_values: Array = look["house_night_multiply"]
	var ground_multiply: Vector3 = ground.get_shader_parameter("night_multiply")
	var house_multiply: Vector3 = house.get_shader_parameter("night_multiply")
	var ground_red: float = ground_values[0]
	var house_red: float = house_values[0]
	assert_almost_eq(ground_multiply.x, ground_red, 0.0001, "地基层用地貌的 night_multiply")
	assert_almost_eq(house_multiply.x, house_red, 0.0001, "屋子层用 house_night_multiply")
	# 没有 house_night_multiply 时屋子退回 night_multiply
	var plain: Hd2dSeaVillageLayer = _layer()
	plain.resolver = StubArt.new()
	for key: String in plain.surfaces:
		var section: Dictionary = plain.surfaces[key]
		section.erase("house_night_multiply")
	var bare: Node3D = autofree(plain.make_sprite(placement))
	var bare_house: ShaderMaterial = (
		(bare.get_child(1) as MeshInstance3D).material_override as ShaderMaterial
	)
	var fallback: Vector3 = bare_house.get_shader_parameter("night_multiply")
	assert_almost_eq(fallback.x, ground_red, 0.0001)


func test_corner_heights_follow_height_map() -> void:
	var chunk: Hd2dSeaChunk = _chunk()
	chunk.rect = Rect2(Vector2(0, 0), Vector2(2, 1))
	# 每格 2 个格点间距：图 5×3；角 (1, 0) 对应像素 (2, 0)
	var img: Image = Image.create(5, 3, false, Image.FORMAT_RG8)
	img.fill(Color(0, 0, 0))
	img.set_pixel(2, 0, Color(1, 1, 0))
	chunk._sample_corners(img, Vector2(-1.0, 3.0))
	assert_almost_eq(chunk.corner_height(Vector2(1, 0)), 3.0 * Hd2dSeaChunk.HSCALE, 0.001)
	assert_almost_eq(chunk.corner_height(Vector2(0, 0)), -1.0 * Hd2dSeaChunk.HSCALE, 0.001)
	assert_almost_eq(
		chunk.corner_height(Vector2(0.5, 0)), 1.0 * Hd2dSeaChunk.HSCALE, 0.001, "格角之间双线性插值"
	)


func test_exposure_gain_cancels_night_exposure() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	layer.resolver = StubArt.new()
	var house: ShaderMaterial = layer.material(0, "forest", false)
	var start: float = house.get_shader_parameter("exposure_gain")
	assert_almost_eq(start, 1.0, 0.0001, "白天按参考曝光，不补偿")
	layer.set_exposure(1.45)
	var gain: float = house.get_shader_parameter("exposure_gain")
	assert_almost_eq(gain, 0.9 / 1.45, 0.0001, "夜间曝光升高时同比压暗")


func test_shift_moves_houses_off_water_toward_land() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	# 20×20 全是陆地（0x40），只有第 0–8 行是海（0x10）：村落 2×2 中心 (10, 10)，屋群往北伸进海里
	var tiles: PackedByteArray = PackedByteArray()
	for y: int in 20:
		for x: int in 20:
			tiles.append(0x10 if y <= 8 else 0x40)
	var map: WorldMapDef = WorldMapDef.new(20, 20, tiles)
	var footprint: Array[Vector2] = layer.footprint_of(0)
	assert_gt(Hd2dSeaVillageLayer.wet_points(map, Vector2(10, 10), footprint), 0, "原位压水")
	var shifted: Vector3 = layer.shift_of(map, 0, Vector2(10, 10))
	assert_eq(int(shifted.z), 0, "偏移后不压水")
	assert_gt(shifted.y, 0.0, "朝南（陆地一侧）偏")
	assert_true(Vector2(shifted.x, shifted.y).length() <= 0.75 + 0.001, "不超过上限")
	var dry: Vector3 = layer.shift_of(map, 0, Vector2(10, 15))
	assert_eq(dry, Vector3.ZERO, "不压水的村落不动")


func test_every_real_village_stays_off_water_or_is_listed() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置")
		return
	var data: GameData = GameData.load_from(directory)
	var layer: Hd2dSeaVillageLayer = _layer()
	layer.build(data)
	assert_eq(layer.sites.size(), 98)
	var stuck: Array[int] = []
	for site: Dictionary in layer.sites:
		var wet: int = site["wet"]
		var shift: Vector2 = site["shift"]
		assert_true(shift.length() <= 0.75 + 0.001, "偏移不超过 0.75 格")
		if wet > 0:
			var id: int = site["id"]
			stuck.append(id)
	assert_eq(stuck, STUCK_IDS, "偏到上限仍压水的只有清单里这几处")


func _sea_camera(size: Vector2i) -> Camera3D:
	var viewport: SubViewport = SubViewport.new()
	viewport.size = size
	add_child_autofree(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.fov = 14.0
	viewport.add_child(camera)
	# 海上镜头：俯角 55°、朝北，距焦点约 138 米（sea.json camera）
	var pitch: float = deg_to_rad(55.0)
	camera.look_at_from_position(
		Vector3(0, sin(pitch), cos(pitch)) * 138.4 + Vector3(20, 0, 30),
		Vector3(20, 0, 30),
		Vector3.UP
	)
	camera.current = true
	return camera


## 面片按镜头朝向立在 anchor 时四角的投影外接框（与着色器 hd2d_sea_village.gdshader 的公告板同一算法，独立再算一遍）。
func _projected(camera: Camera3D, anchor: Vector3, mesh: QuadMesh) -> Rect2:
	var holder: MeshInstance3D = MeshInstance3D.new()
	holder.mesh = mesh
	camera.get_parent().add_child(holder)
	holder.global_transform = Transform3D(camera.global_transform.basis, anchor)
	var box: AABB = holder.get_aabb()
	var rect: Rect2 = Rect2(
		camera.unproject_position(holder.global_transform * box.position), Vector2.ZERO
	)
	for corner: int in 8:
		rect = rect.expand(
			camera.unproject_position(holder.global_transform * box.get_endpoint(corner))
		)
	holder.free()
	return rect


func test_glow_rect_matches_billboard_projection() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	var mesh: QuadMesh = layer.quad(layer.variants[0])
	var anchor: Vector3 = Vector3(21.5, 0.4, 28.0)
	var sizes: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720)]
	var widths: Array[float] = []
	for size: Vector2i in sizes:
		var camera: Camera3D = _sea_camera(size)
		var rect: Rect2 = Hd2dSeaVillageGlow.screen_rect(camera, anchor, mesh)
		var expected: Rect2 = _projected(camera, anchor, mesh)
		assert_almost_eq(rect.position, expected.position, Vector2(0.5, 0.5), "%s 左上角对齐" % size)
		assert_almost_eq(rect.size, expected.size, Vector2(0.5, 0.5), "%s 尺寸一致" % size)
		# 镜头平移（跟船）后矩形跟着走，仍与面片投影一致
		camera.global_position += Vector3(3.0, 0.0, -2.0)
		var moved: Rect2 = Hd2dSeaVillageGlow.screen_rect(camera, anchor, mesh)
		var again: Rect2 = _projected(camera, anchor, mesh)
		assert_almost_eq(moved.position, again.position, Vector2(0.5, 0.5), "%s 镜头移动后不漂移" % size)
		widths.append(rect.size.x)
	assert_almost_eq(widths[1] / widths[0], 1280.0 / 1920.0, 0.002, "换档后按窗口比例缩放")


func test_glow_shares_port_glow_and_is_dark_by_day() -> void:
	var camera: Camera3D = _sea_camera(Vector2i(1920, 1080))
	var port_glow: Hd2dSeaPortGlow = Hd2dSeaPortGlow.new()
	camera.get_parent().add_child(port_glow)
	var layer: Hd2dSeaVillageLayer = _layer()
	layer.enabled = true
	layer.resolver = StubArt.new()
	layer.attach_glow(port_glow)
	assert_eq(layer.glow.get_parent(), port_glow, "挂在港口光晕下，共用 CanvasLayer 与昼夜强度")
	assert_true(layer.glow.use_parent_material, "共用港口光晕的加色材质")
	assert_eq(layer.glow.color, layer.light_color, "柔光颜色取 sea.json（比港口淡，暖而不橙）")
	var village: Node3D = Node3D.new()
	village.set_meta(&"variant", 0)
	camera.get_parent().add_child(village)
	village.global_position = Vector3(20, 0.3, 30)
	layer._nodes.append(village)
	layer.update_glow(camera)
	assert_eq(layer.glow.items.size(), 0, "白天不画")
	layer.set_night_amount(1.0)
	layer.update_glow(camera)
	assert_eq(layer.glow.items.size(), 1, "夜里画屏幕内的村落")
	village.global_position = Vector3(400, 0.3, 30)
	layer.update_glow(camera)
	assert_eq(layer.glow.items.size(), 0, "屏幕外的不画")


func test_village_light_matches_port_falloff_and_covers_village() -> void:
	var layer: Hd2dSeaVillageLayer = _layer()
	var glow: Hd2dSeaVillageGlow = Hd2dSeaVillageGlow.new()
	glow.radius_cells = layer.light_radius_cells
	glow.inner_cells = layer.light_inner_cells
	glow.rebuild()
	var gradient: Gradient = glow.falloff.gradient
	var plateau: float = layer.light_inner_cells / layer.light_radius_cells
	assert_almost_eq(gradient.sample(0.0).a, 1.0, 0.01, "中心最亮")
	assert_gt(gradient.sample(plateau * 0.9).a, 0.88, "平台内近乎均匀（同港口光晕）")
	assert_almost_eq(gradient.sample(1.0).a, 0.0, 0.01, "边缘为 0")
	assert_gte(layer.light_radius_cells * 2.0, layer.width_cells, "柔光直径盖住整簇屋子")
	glow.free()
