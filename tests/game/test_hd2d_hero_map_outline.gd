# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 城市主角高清八向 v2：地图外轮廓只作用于清单指定的人物，与 RCW-0281 的遮挡重绘共用公告板。
extends HdReleaseTest

const JOAO: String = "original:person:0"
const CATALINA: String = "original:person:1"


## 两套树共用合成帧，走实际 setup、换人和 gait 读取路径。
class HeroArt:
	extends ArtResolver

	var frame: ImageTexture

	func has_frames(id: StringName, _art_set: StringName = &"hd2d") -> bool:
		return String(id).ends_with(":idle:down")

	func resolve_frames(id: StringName, _art_set: StringName = &"hd2d") -> Dictionary:
		return {"textures": [frame], "gait": {"map_outline": String(id) == JOAO + ":idle:down"}}


func _frame() -> ImageTexture:
	var image: Image = Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(8, 8, 48, 48), Color.WHITE)
	return ImageTexture.create_from_image(image)


func _hero(parent: Node) -> Hd2dCharacter:
	var hero: Hd2dCharacter = Hd2dCharacter.new()
	parent.add_child(hero)
	var art: HeroArt = HeroArt.new()
	art.frame = _frame()
	hero.setup(art, JOAO, null)
	hero.dress({"unlit_mix": 1.0, "contact_shadow": {"opacity": 0.0}})
	return hero


func _assert_chain(hero: Hd2dCharacter, rim: bool, xray: bool) -> void:
	var tail: ShaderMaterial = hero.sprite_material
	assert_eq(hero.material_override, tail)
	if rim:
		tail = tail.next_pass as ShaderMaterial
		assert_not_null(tail)
		if tail == null:
			return
		assert_eq(tail.shader, Hd2dCharacter.OUTLINE_SHADER)
	if xray:
		assert_not_null(hero.xray_material)
		assert_eq(tail.next_pass, hero.xray_material)
		assert_eq(hero.xray_material.shader, Hd2dCharacter.XRAY_SHADER)
		assert_eq(hero.xray_material.render_priority, 1)
		tail = hero.xray_material
	assert_null(tail.next_pass, "链尾没有重复描边或残留剪影")


func test_city_switches_hero_after_xray() -> void:
	var view: Hd2dCityView = autofree(Hd2dCityView.new())
	var state: GameState = GameState.new()
	state.player = PlayerState.new()
	view.session = GameSession.new(null, null, null)
	view.session.ctx = FlowContext.new(state, null, null, null, null)
	view.hero = _hero(view)
	view.resolver = view.hero.resolver
	view.hero.set_xray(true)
	var xray: ShaderMaterial = view.hero.xray_material
	_assert_chain(view.hero, false, true)
	for id: int in [0, 1, 0]:
		var previous: Material = view.hero.sprite_material.next_pass
		state.player.hero_id = id
		view._setup_hero()
		if id == 1:
			assert_null(previous.next_pass, "卸下的外轮廓不再持有剪影")
		_assert_chain(view.hero, id == 0, true)
		assert_eq(view.hero.xray_material, xray, "换人保留原重绘材质")
		var first: Material = view.hero.sprite_material.next_pass
		view.hero.apply_map_outline()
		assert_eq(view.hero.sprite_material.next_pass, first, "重复应用不叠加")
		_assert_chain(view.hero, id == 0, true)


func test_outline_before_xray_and_switch_while_off() -> void:
	var parent: Node3D = add_child_autofree(Node3D.new())
	var hero: Hd2dCharacter = _hero(parent)
	_assert_chain(hero, false, false)
	hero.apply_map_outline()
	_assert_chain(hero, true, false)
	for enabled: bool in [false, true, true, false]:
		hero.set_xray(enabled)
		_assert_chain(hero, true, enabled)
	hero.setup(hero.resolver, CATALINA, null)
	hero.apply_map_outline()
	_assert_chain(hero, false, false)
	hero.set_xray(true)
	_assert_chain(hero, false, true)
	hero.set_xray(false)
	hero.setup(hero.resolver, JOAO, null)
	hero.apply_map_outline()
	_assert_chain(hero, true, false)


func _viewport() -> SubViewport:
	var viewport: SubViewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(128, 128)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child_autofree(viewport)
	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 0.5, 5.0)
	# 五米处画面高两米，精灵一像素对应屏幕一像素。
	camera.fov = rad_to_deg(2.0 * atan(0.2))
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color(0.6, 0.6, 0.6)
	viewport.add_child(camera)
	return viewport


func test_frame_pitch_and_redress_sync() -> void:
	var viewport: SubViewport = _viewport()
	var hero: Hd2dCharacter = _hero(viewport)
	hero.apply_map_outline()
	hero.set_xray(true)
	var rim: ShaderMaterial = hero.sprite_material.next_pass
	var initial: Texture2D = rim.get_shader_parameter(&"sprite_texture")
	assert_eq(initial, hero.texture)
	var aa: bool = rim.get_shader_parameter(&"pixel_aa")
	assert_true(aa)
	var next: ImageTexture = _frame()
	hero.show_texture(next)
	viewport.get_camera_3d().rotation_degrees.x = -60.0
	hero._update_height_scale()
	for material: ShaderMaterial in [hero.sprite_material, rim, hero.xray_material]:
		var frame: Texture2D = material.get_shader_parameter(&"sprite_texture")
		assert_eq(frame, next)
		var height: float = material.get_shader_parameter(&"height_scale")
		assert_almost_eq(height, 2.0, 0.001)
	hero.dress({"lean": "off", "pixel_aa": false, "pixel_snap": false})
	_assert_chain(hero, true, true)
	assert_eq(hero.sprite_material.next_pass, rim)
	aa = rim.get_shader_parameter(&"pixel_aa")
	assert_false(aa)
	for material: ShaderMaterial in [hero.sprite_material, rim, hero.xray_material]:
		var frame: Texture2D = material.get_shader_parameter(&"sprite_texture")
		assert_eq(frame, next)
		var snap: bool = material.get_shader_parameter(&"pixel_snap")
		assert_false(snap)
		var height: float = material.get_shader_parameter(&"height_scale")
		assert_almost_eq(height, 1.0, 0.001)


func _manifest(slug: String) -> Dictionary:
	var file: String = ART_ROOT.path_join("hd2d/characters/%s/manifest.json" % slug)
	return JSON.parse_string(FileAccess.get_file_as_string(file))


func test_hero_manifests_and_runtime_index() -> void:
	var movement: Dictionary = _manifest("joao").get("hd_movement", {})
	var v2: bool = movement.get("idle_version", 0) == 2
	var art: ArtResolver = ArtResolver.new()
	var hero: Hd2dCharacter = add_child_autofree(Hd2dCharacter.new())
	hero.dress({})
	for slug: String in ["joao", "catalina", "otto", "ernst", "pietro", "ali"]:
		var manifest: Dictionary = _manifest(slug)
		var expected: bool = v2 and slug == "joao"
		var gait: Dictionary = manifest.get("gait", {})
		assert_eq(Hd2dSceneDesc.flag(gait, "map_outline", false), expected, slug)
		if v2:
			var hd: Dictionary = manifest.get("hd_movement", {})
			assert_eq(Hd2dSceneDesc.number(hd, "idle_version", 0), 2.0, slug)
			var canvas: Array = manifest.get("canvas", [])
			assert_eq(canvas, [198.0, 198.0], slug)
			assert_eq(Hd2dSceneDesc.number(manifest, "frame_count", 0), 136.0, slug)
		var prefix: String = manifest["entity_key"]
		hero.setup(art, prefix, null)
		hero.apply_map_outline()
		_assert_chain(hero, expected, false)


func _ten_layers(parent: Node3D) -> ShaderMaterial:
	var wall: ShaderMaterial = ShaderMaterial.new()
	wall.shader = Hd2dCityGeometry.FADE_SHADER
	wall.set_shader_parameter(&"albedo", Color.BLACK)
	var cache: Dictionary = {}
	for i: int in 10:
		var pane: MeshInstance3D = MeshInstance3D.new()
		pane.mesh = QuadMesh.new()
		pane.position = Vector3(0.0, 0.5, 1.5 + i * 0.1)
		pane.material_override = wall
		parent.add_child(pane)
		Hd2dCityGhost.attach(pane, wall, cache)
	var ghost: ShaderMaterial = cache[wall]
	for material: ShaderMaterial in [wall, ghost]:
		material.set_shader_parameter(&"focus_radius", 0.45)
		material.set_shader_parameter(&"focus_depth", 5.0)
	return ghost


func _capture(viewport: SubViewport) -> Image:
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()


func test_outline_and_redraw_above_ten_ghost_layers() -> void:
	var viewport: SubViewport = _viewport()
	var hero: Hd2dCharacter = _hero(viewport)
	hero.set_xray(true)
	hero.apply_map_outline()
	var rim: ShaderMaterial = hero.sprite_material.next_pass
	var layers: Node3D = Node3D.new()
	viewport.add_child(layers)
	var ghost: ShaderMaterial = _ten_layers(layers)
	var xray: ShaderMaterial = hero.xray_material
	assert_gt(xray.render_priority, ghost.render_priority)
	assert_gt(xray.render_priority, rim.render_priority)
	for covered: bool in [true, false]:
		Hd2dCityOccluders.outline(hero, covered)
		var active: bool = xray.get_shader_parameter(&"outline")
		assert_eq(active, covered)
		_assert_chain(hero, true, true)
	# 与 RCW-0281 一样，使用 -gconfig= 保留引擎初始化时的 GPU 缓存目录。
	if RenderingServer.get_rendering_device() == null or not OS.get_cmdline_args().has("-gconfig="):
		return
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	layers.visible = false
	var clear: Image = await _capture(viewport)
	var open: float = clear.get_pixel(64, 64).get_luminance()
	# 白色方块覆盖第 40–87 列；紧邻主体的外侧像素有深色轮廓。
	assert_lt(
		clear.get_pixel(39, 64).get_luminance(), clear.get_pixel(37, 64).get_luminance() - 0.1
	)
	layers.visible = true
	var buried: float = (await _capture(viewport)).get_pixel(64, 64).get_luminance()
	Hd2dCityOccluders.outline(hero, true)
	var redraw: Image = await _capture(viewport)
	var visible: float = redraw.get_pixel(64, 64).get_luminance()
	gut.p("带外轮廓主角中心亮度：空地 %.3f，十层幽灵 %.3f，重绘 %.3f" % [open, buried, visible])
	assert_lt(buried, open * 0.65)
	assert_gt(visible, buried + 0.25)
	assert_gt(visible, open * 0.8)
	# 关闭地图外轮廓作对照，主体和 1.4 像素描边带以外的亮度均不变。
	hero.setup(hero.resolver, CATALINA, null)
	hero.apply_map_outline()
	var plain: Image = await _capture(viewport)
	assert_almost_eq(plain.get_pixel(64, 64).get_luminance(), visible, 0.01)
	for x: int in [37, 40, 87, 90]:
		assert_almost_eq(
			plain.get_pixel(x, 64).get_luminance(), redraw.get_pixel(x, 64).get_luminance(), 0.01
		)
