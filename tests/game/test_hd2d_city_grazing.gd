# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# 出处：RC-285（11-12 主导转达）：房屋墙面贴图按最近邻采样，墙侧着朝镜头时压成竖条纹；墙面材质按斜视程度往
# 贴图平均色过渡（Hd2dCityGrazing、hd2d_occluder_fade.gdshaderinc 的 grazing_flat）。
# RCW-0163（RC8 实机）：远看、斜看仍有点阵条纹，墙面、屋面另取带 mipmap 的同一张图（use_tiled_mip）。
extends GutTest


func _texture(colors: Array[Color]) -> ImageTexture:
	var image: Image = Image.create(2, 2, false, Image.FORMAT_RGBA8)
	for index: int in 4:
		image.set_pixel(index % 2, index / 2, colors[index])
	return ImageTexture.create_from_image(image)


## 平均色只算不透明像素；全透明或没有贴图时不设。
func test_mean_color_skips_transparent_pixels() -> void:
	var texture: ImageTexture = _texture(
		[Color.RED, Color.RED, Color.BLUE, Color(0, 0, 0, 0)] as Array[Color]
	)
	var mean: Variant = Hd2dCityGrazing.mean_color(texture)
	assert_true(mean is Color, "取到平均色")
	if mean is Color:
		var color: Color = mean
		assert_gt(color.r, color.b, "红多蓝少（透明像素不算）")
		assert_almost_eq(color.a, 1.0, 0.001)
	var empty: ImageTexture = _texture(
		[Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0)] as Array[Color]
	)
	assert_false(Hd2dCityGrazing.mean_color(empty) is Color, "全透明不设")
	assert_false(Hd2dCityGrazing.mean_color(null) is Color)


## apply 给材质设平均色与阈值；着色器里有这两个参数（墙面、幽灵层共用）。
func test_apply_sets_shader_parameters() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	Hd2dCityGrazing.apply(
		material, _texture([Color.GREEN, Color.GREEN, Color.GREEN, Color.GREEN] as Array[Color])
	)
	var flat: float = material.get_shader_parameter(&"grazing_flat")
	assert_almost_eq(flat, Hd2dCityGrazing.FLAT_BELOW, 0.0001)
	var mean: Color = material.get_shader_parameter(&"albedo_mean")
	assert_true(mean.is_equal_approx(Color.GREEN), "平均色为贴图色")
	var names: Array[String] = []
	for uniform: Dictionary in Hd2dCityGhost.SHADER.get_shader_uniform_list():
		names.append(str(uniform["name"]))
	assert_has(names, "grazing_flat", "幽灵层着色器也有，透明混合时照样过渡")


## 带 mipmap 的副本：第 0 级像素与原图一样，多出各级缩小图；同一张图只做一次；取不到像素时为 null。
func test_mipmapped_copy_keeps_pixels_and_is_shared() -> void:
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y: int in 8:
		for x: int in 8:
			image.set_pixel(x, y, Color.WHITE if (x + y) % 2 == 0 else Color.BLACK)
	var texture: ImageTexture = ImageTexture.create_from_image(image)
	var copy: Texture2D = Hd2dCityGrazing.mipmapped(texture)
	assert_not_null(copy, "取到副本")
	if copy == null:
		return
	var copied: Image = copy.get_image()
	assert_true(copied.has_mipmaps(), "副本带 mipmap")
	assert_eq(copied.get_width(), 8)
	for y: int in 8:
		for x: int in 8:
			assert_true(copied.get_pixel(x, y).is_equal_approx(image.get_pixel(x, y)), "第 0 级像素不变")
	assert_same(Hd2dCityGrazing.mipmapped(texture), copy, "同一张图共用一份副本")
	assert_null(Hd2dCityGrazing.mipmapped(null))


## apply_mipmaps 给材质设 tiled_texture 与开关；着色器与幽灵层都有这两个参数（幽灵层逐个复制参数）。
func test_apply_mipmaps_sets_shader_parameters() -> void:
	var material: ShaderMaterial = ShaderMaterial.new()
	material.shader = Hd2dCityGeometry.FADE_SHADER
	Hd2dCityGrazing.apply_mipmaps(
		material, _texture([Color.GREEN, Color.GREEN, Color.GREEN, Color.GREEN] as Array[Color])
	)
	var flag: bool = material.get_shader_parameter(&"use_tiled_mip")
	assert_true(flag, "开关打开")
	var tiled: Texture2D = material.get_shader_parameter(&"tiled_texture")
	assert_not_null(tiled, "设了带 mipmap 的图")
	var names: Array[String] = []
	for uniform: Dictionary in Hd2dCityGhost.SHADER.get_shader_uniform_list():
		names.append(str(uniform["name"]))
	assert_has(names, "tiled_texture", "幽灵层着色器也有")
	assert_has(names, "use_tiled_mip")
