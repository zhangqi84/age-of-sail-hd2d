# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：docs/art/hd2d-character-walk.md E1、E2、E6、E7（#535，2026-10-24 用户决定 D1 真投影加淡接触影、D4 维持受光）。
# 城市人物换用人物材质（投影、原色与受光混合、换帧跟着换贴图），脚下挂淡椭圆接触影；光照预设给人物调色；
# 城市场景描述的阳光阴影参数落到方向光；移轴焦带的行限在 0.2–0.8。
extends GutTest

const COMMON: String = "res://game/views/hd2d/common/"
## 人物公告板的顶点段（人物材质与被挡时的剪影共用）。
const BILLBOARD_INCLUDE: String = COMMON + "hd2d_character_billboard.gdshaderinc"


func _texture() -> Texture2D:
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)


func test_dress_uses_character_material_and_contact_shadow() -> void:
	var character: Hd2dCharacter = Hd2dCharacter.new()
	autofree(character)
	var first: Texture2D = _texture()
	character.setup(null, "", first)
	character.dress({})
	var material: ShaderMaterial = character.material_override as ShaderMaterial
	assert_not_null(material, "换用人物材质")
	assert_eq(material.shader, Hd2dCharacter.SPRITE_SHADER)
	var bound: Texture2D = material.get_shader_parameter("sprite_texture")
	assert_eq(bound, first, "材质拿到当前贴图")
	var mix: float = material.get_shader_parameter("unlit_mix")
	assert_almost_eq(mix, Hd2dCharacter.UNLIT_MIX, 0.0001)
	assert_eq(character.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "人物投影（E2）")
	assert_not_null(character.contact_shadow, "脚下接触影（E1）")
	var plane: PlaneMesh = character.contact_shadow.mesh as PlaneMesh
	assert_eq(plane.size, Hd2dCharacter.CONTACT_SIZE)
	assert_eq(
		character.contact_shadow.cast_shadow,
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"接触影本身不投影"
	)
	var second: Texture2D = _texture()
	character.show_texture(second)
	bound = material.get_shader_parameter("sprite_texture")
	assert_eq(bound, second, "换帧时材质跟着换贴图")
	character.set_sprite_tint(Color("#6a7aa2"))
	var tint: Color = material.get_shader_parameter("unlit_tint")
	assert_eq(tint, Color("#6a7aa2"))
	character.dress({"cast_shadow": false, "unlit_mix": 0.5, "contact_shadow": {"opacity": 0.0}})
	assert_eq(character.material_override, material, "重复 dress 复用材质")
	assert_eq(character.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	assert_null(character.contact_shadow, "不透明度 0 时不挂接触影")
	assert_eq(character.get_child_count(), 0)
	mix = material.get_shader_parameter("unlit_mix")
	assert_almost_eq(mix, 0.5, 0.0001)


func test_light_presets_tint_sprites_and_city_desc_validates() -> void:
	var reader: Hd2dSceneDesc = Hd2dSceneDesc.new()
	var presets: Dictionary = reader.lights()
	var night: Hd2dLightPreset = Hd2dLightPreset.from_desc(presets, &"night")
	assert_eq(night.sprite_tint, Color("#6a7aa2"), "夜晚人物原色偏蓝")
	var bare: Hd2dLightPreset = Hd2dLightPreset.from_desc({}, &"day")
	assert_eq(bare.sprite_tint, Color.WHITE, "缺项为白色")
	var city: Dictionary = reader.scene(&"city")
	assert_eq(Hd2dDescSchema.check_scene(&"city", city), [] as Array[String])
	var sprites: Dictionary = Hd2dSceneDesc.section(city, "sprites")
	assert_true(Hd2dSceneDesc.flag(sprites, "cast_shadow", false), "入库描述打开人物投影")
	var broken: Dictionary = city.duplicate(true)
	broken["sprites"] = {"unlit_mix": 2.0}
	assert_eq(Hd2dDescSchema.check_scene(&"city", broken).size(), 1, "原色份额超出 0–1 报错")


func test_stage_applies_sun_shadow_params_and_clamps_tilt_focus() -> void:
	var stage: Hd2dStage = Hd2dStage.new()
	add_child_autofree(stage)
	var defaults: float = stage.sun.shadow_bias
	stage.configure({"shadow": {"normal_bias": 1.5, "blur": 2.5}})
	assert_almost_eq(stage.sun.shadow_blur, 2.5, 0.0001)
	assert_almost_eq(stage.sun.shadow_normal_bias, 1.5, 0.0001)
	assert_almost_eq(stage.sun.shadow_bias, defaults, 0.0001, "缺项保持原值")
	stage.set_tilt_focus(0.4)
	assert_almost_eq(stage.tilt_focus(), 0.4, 0.0001)
	stage.set_tilt_focus(0.95)
	assert_almost_eq(stage.tilt_focus(), 0.8, 0.0001, "焦带行限在 0.2–0.8")


## 2026-10-25 用户批准俯角补偿 stretch：主绘制竖直按 1 / cos(俯角) 拉伸，影子按原高。
func test_stretch_scales_main_pass_by_inverse_cos_pitch() -> void:
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	camera.rotation_degrees = Vector3(-44.0, 0.0, 0.0)
	camera.make_current()
	var character: Hd2dCharacter = Hd2dCharacter.new()
	add_child_autofree(character)
	var frame: Texture2D = _texture()
	character.setup(null, "", frame)
	var plain_aabb: AABB = character.get_aabb()
	character.dress({})
	assert_true(character.lean_stretch, "缺省开 stretch")
	var expected: float = 1.0 / cos(deg_to_rad(44.0))
	var scale: float = character.sprite_material.get_shader_parameter("height_scale")
	assert_almost_eq(scale, expected, 0.001, "四边形高度 = 原高 / cos(俯角)，44° 约 1.39")
	assert_almost_eq(Hd2dCharacter.stretch_scale(camera), expected, 0.001)
	assert_eq(character.get_aabb(), plain_aabb, "节点几何仍是原高：拉伸只在着色器主绘制")
	assert_eq(character.scale, Vector3.ONE)
	camera.rotation_degrees = Vector3(-30.0, 0.0, 0.0)
	character._process(0.0)
	scale = character.sprite_material.get_shader_parameter("height_scale")
	assert_almost_eq(scale, 1.0 / cos(deg_to_rad(30.0)), 0.001, "俯角变了跟着算")
	camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	assert_almost_eq(
		Hd2dCharacter.stretch_scale(camera), 1.0 / Hd2dCharacter.MIN_COS_PITCH, 0.001, "垂直俯视封顶"
	)
	assert_almost_eq(Hd2dCharacter.stretch_scale(null), 1.0, 0.0001, "没有镜头不拉伸")
	character.dress({"lean": "off"})
	scale = character.sprite_material.get_shader_parameter("height_scale")
	assert_almost_eq(scale, 1.0, 0.0001, "off 不补偿")
	var source: String = _billboard_source()
	assert_true(
		source.contains("if (!shadow_pass) {\n\t\tup *= height_scale;"), "阴影绘制不乘 height_scale，影子按原高"
	)


func test_lean_option_validates_in_city_desc() -> void:
	var city: Dictionary = Hd2dSceneDesc.new().scene(&"city").duplicate(true)
	var sprites: Dictionary = city.get("sprites", {})
	assert_eq(Hd2dSceneDesc.text(sprites, "lean", ""), "stretch", "入库描述用 stretch")
	sprites["lean"] = "off"
	assert_eq(Hd2dDescSchema.check_scene(&"city", city), [] as Array[String])
	sprites["lean"] = "tilt"
	assert_eq(Hd2dDescSchema.check_scene(&"city", city).size(), 1, "后仰档已删除，报错")


## 2026-10-25 主导定：拉伸后站在挂牌正下方时牌板挡脸，挂牌以主角头部为圆心单独淡出（Hd2dCityView.SIGN_FADE_HEAD_M）。
func test_sign_fades_when_stretched_hero_stands_under_it() -> void:
	var stage: Hd2dStage = Hd2dStage.new()
	add_child_autofree(stage)
	stage.configure(Hd2dSceneDesc.new().scene(&"city"))
	var maker: Hd2dCitySigns = Hd2dCitySigns.new(Hd2dSceneDesc.new().city_signs(), null)
	var materials: Array[ShaderMaterial] = []
	maker.fade_materials = materials
	# 门的挂点在原点、墙面 z = 0，挂牌在挂点右侧 side_offset_m；主角两脚站在牌下、离墙半格。
	var sign: Node3D = maker.build_one(&"market", Vector3.ZERO)
	var root: Node3D = Node3D.new()
	add_child_autofree(root)
	root.add_child(sign)
	var board: Node3D = sign.get_node("Board")
	var under: Vector3 = Vector3(sign.position.x, 0.0, 0.5)
	stage.focus_on(under)
	var camera: Camera3D = stage.camera()
	var size: Vector2 = camera.get_viewport().get_visible_rect().size
	var stretch: float = Hd2dCharacter.stretch_scale(camera)
	assert_gt(stretch, 1.3, "城市镜头约 44° 俯角，拉伸约 1.39 倍")
	var head: Vector3 = under + Vector3.UP * Hd2dCityView.SIGN_FADE_HEAD_M * stretch
	assert_true(Hd2dCitySigns.covers_head(root, camera, head, under.z))
	assert_false(Hd2dCitySigns.covers_head(root, camera, head, board.global_position.z))
	var covered: float = _sign_strength(camera, board, under, stretch, size)
	assert_gt(covered, 0.0, "拉伸后站在牌下：牌板落进头部的淡出圆、且比头部近出余量，淡出")
	var aside: Vector3 = under + Vector3(-3.0, 0.0, 0.0)
	assert_eq(_sign_strength(camera, board, aside, stretch, size), 0.0, "站在门旁三米外不淡出")
	assert_false(materials.is_empty(), "挂牌材质登记到传入的列表")
	var margin: float = materials[0].get_shader_parameter("depth_margin")
	assert_almost_eq(margin, 0.08, 0.0001)
	assert_gte(Hd2dCityView.SIGN_FADE_RADIUS_METERS, 1.35)
	for material: ShaderMaterial in materials:
		var limit: float = material.get_shader_parameter("fade_max")
		assert_gte(limit, 0.8 - 0.001)


## 按 hd2d_occluder_fade.gdshader 的规则算牌板中心的淡出强度（0 为不淡出）。
func _sign_strength(
	camera: Camera3D, board: Node3D, foot: Vector3, stretch: float, size: Vector2
) -> float:
	var head: Vector3 = foot + Vector3(0, Hd2dCityView.SIGN_FADE_HEAD_M * stretch, 0)
	var focus: Array = Hd2dCityView.fade_focus(
		camera, head, Hd2dCityView.SIGN_FADE_RADIUS_METERS, size
	)
	var uv: Vector2 = focus[0]
	var radius: float = focus[1]
	var depth: float = focus[2]
	var point: Vector3 = board.global_position
	var board_depth: float = -(camera.global_transform.affine_inverse() * point).z
	if radius <= 0.0 or board_depth >= depth - Hd2dCitySigns.FADE_DEPTH_MARGIN:
		return 0.0
	var offset: Vector2 = (
		(camera.unproject_position(point) / size - uv) * Vector2(size.x / size.y, 1.0)
	)
	return 1.0 - smoothstep(0.45, 1.0, offset.length() / radius)


## 2026-10-25 主导定（描边闪动修正）：像素画抗锯齿取样与原点对齐屏幕像素缺省都开，阴影绘制不做。
func test_pixel_aa_and_snap_on_by_default() -> void:
	var character: Hd2dCharacter = Hd2dCharacter.new()
	autofree(character)
	character.setup(null, "", _texture())
	character.dress({})
	var aa: bool = character.sprite_material.get_shader_parameter("pixel_aa")
	var snap: bool = character.sprite_material.get_shader_parameter("pixel_snap")
	assert_true(aa, "缺省开像素画抗锯齿取样")
	assert_true(snap, "缺省开原点对齐屏幕像素")
	character.dress({"pixel_aa": false, "pixel_snap": false})
	aa = character.sprite_material.get_shader_parameter("pixel_aa")
	snap = character.sprite_material.get_shader_parameter("pixel_snap")
	assert_false(aa, "可由场景描述关掉（对比用）")
	assert_false(snap)
	var source: String = Hd2dCharacter.SPRITE_SHADER.code
	assert_true(source.contains("filter_linear;"), "抗锯齿取样要线性过滤，过渡宽度由 fwidth 定")
	assert_true(source.contains("fwidth(coord)"))
	# run22 实测：写 alpha to coverage 的两项会让人物半透明、透明行出现点状黑线。无头 GUT 不出图，
	# 这里只能锁住着色器写法：不启用 alpha to coverage，两条取样路径都走同一个 ALPHA 与裁切阈值。
	assert_false(source.contains("ALPHA_ANTIALIASING_EDGE"), "不用 alpha to coverage")
	assert_false(source.contains("ALPHA_TEXTURE_COORDINATE"))
	assert_true(source.contains("ALPHA = texel.a * COLOR.a;"), "关掉 pixel_aa 时 alpha 照样取贴图")
	assert_true(Hd2dCharacter.SPRITE_SHADER.code.contains(BILLBOARD_INCLUDE), "顶点段与剪影共用 include")
	source = _billboard_source()
	assert_true(source.contains("if (!shadow_pass && pixel_snap) {"), "原点对齐只在主绘制、开关打开时做")
	assert_true(source.contains("round(pixel) - pixel"), "原点投到屏幕后取整到像素")
	# run24 实测：只在对齐分支里写 POSITION 时，关掉 pixel_snap 人物与投影整个消失（写了 POSITION 引擎就不做缺省投影）。
	var always: int = source.find(
		"\tPOSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);"
	)
	var branch: int = source.find("if (!shadow_pass && pixel_snap) {")
	assert_gt(always, 0, "POSITION 在分支外无条件写")
	assert_lt(always, branch, "先写完整投影，再在对齐分支里平移")
	var city: Dictionary = Hd2dSceneDesc.new().scene(&"city").duplicate(true)
	var sprites: Dictionary = city.get("sprites", {})
	sprites["pixel_aa"] = "yes"
	city["sprites"] = sprites
	assert_eq(Hd2dDescSchema.check_scene(&"city", city).size(), 1, "pixel_aa 只收布尔")


## 人物不受移轴模糊（post.sprite_sharp，用户 2026-10-25 选定，缺省开）：每个人物的屏幕矩形与当前帧贴图一一
## 对应传给移轴着色器，着色器按贴图 alpha 只让人物本身不模糊（方框里的背景照常模糊）。
func test_sharp_sprites_reach_tilt_shader() -> void:
	var stage: Hd2dStage = Hd2dStage.new()
	add_child_autofree(stage)
	stage.configure(Hd2dSceneDesc.new().scene(&"city"))
	assert_true(stage.sprite_sharp(), "城市描述缺省开")
	var first: Texture2D = _texture()
	var second: Texture2D = _texture()
	var rects: Array[Rect2] = [Rect2(0.4, 0.3, 0.05, 0.12), Rect2(0.6, 0.5, 0.05, 0.12)]
	stage.set_sharp_sprites(rects, [first, second] as Array[Texture2D])
	var material: ShaderMaterial = stage.tilt.material as ShaderMaterial
	var count: int = material.get_shader_parameter("sharp_count")
	assert_eq(count, 2)
	var packed: PackedVector4Array = material.get_shader_parameter("sharp_rects")
	assert_true(packed[1].is_equal_approx(Vector4(0.6, 0.5, 0.65, 0.62)), "xy 左上、zw 右下")
	var bound: Array = material.get_shader_parameter("sharp_textures")
	assert_eq(bound.size(), 2, "贴图与矩形一一对应")
	var second_bound: Texture2D = bound[1]
	assert_eq(second_bound, second)
	var source: String = (material.shader as Shader).code
	assert_true(source.contains("cover(sharp_textures[I]"), "按贴图 alpha 定免模糊范围，不按方框")
	assert_false(source.contains("sharp_soft"), "不再按方框渐变")
	var many: Array[Rect2] = []
	var many_textures: Array[Texture2D] = []
	for index: int in Hd2dStage.MAX_SHARP + 4:
		many.append(Rect2(0, 0, 0.01, 0.01))
		many_textures.append(first)
	stage.set_sharp_sprites(many, many_textures)
	count = material.get_shader_parameter("sharp_count")
	assert_eq(count, Hd2dStage.MAX_SHARP, "超出着色器数组长度的截掉")
	var desc: Dictionary = Hd2dSceneDesc.new().scene(&"city").duplicate(true)
	var post: Dictionary = desc.get("post", {})
	post["sprite_sharp"] = false
	desc["post"] = post
	stage.configure(desc)
	assert_false(stage.sprite_sharp(), "可由场景描述关掉")


## 人物贴图在屏幕上的矩形：脚底（节点原点）落在矩形内基线所在的高度，拉伸时矩形变高。
func test_screen_quad_maps_canvas_to_screen() -> void:
	var camera: Camera3D = Camera3D.new()
	add_child_autofree(camera)
	camera.fov = 24.0
	camera.position = Vector3(0, 18.5 * sin(deg_to_rad(44.0)), 18.5 * cos(deg_to_rad(44.0)))
	camera.rotation_degrees = Vector3(-44.0, 0.0, 0.0)
	camera.make_current()
	var character: Hd2dCharacter = Hd2dCharacter.new()
	add_child_autofree(character)
	var image: Image = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	character.setup(null, "", ImageTexture.create_from_image(image))
	character.show_texture(character.texture, 113.0)
	var size: Vector2 = Vector2(1920, 1080)
	var plain: Rect2 = character.screen_quad(camera, size)
	assert_true(plain.has_area())
	var foot: Vector2 = camera.unproject_position(character.global_position) / size
	assert_almost_eq(foot.x, plain.get_center().x, 0.002, "脚底在画布水平中线上")
	var row: float = (foot.y - plain.position.y) / plain.size.y
	assert_almost_eq(row, 113.0 / 128.0, 0.02, "脚底在第 113 行（基线），透视误差内")
	character.dress({})
	character._process(0.0)
	var stretched: Rect2 = character.screen_quad(camera, size)
	assert_almost_eq(
		stretched.size.y / plain.size.y, character.height_scale(), 0.05, "拉伸时矩形按竖直倍数变高"
	)


func _billboard_source() -> String:
	return PackFiles.read_text(BILLBOARD_INCLUDE)
