# 验收：无（A3 ⑧ 造船厂船图用墨线稿，用户 11-16 选 C；线稿未入库时退回彩图）
extends GutTest


func after_each() -> void:
	ShipArt.overrides.clear()


func test_lineart_preferred() -> void:
	var image: Image = Image.create(16, 9, false, Image.FORMAT_RGBA8)
	var lineart: ImageTexture = ImageTexture.create_from_image(image)
	ShipArt.overrides[0] = lineart
	var picture: Texture2D = ShipArt.picture(ArtResolver.new(), 0)
	assert_eq(picture, lineart, "有线稿先用线稿")
	assert_true(ShipArt.is_lineart(picture))
	var rect: TextureRect = autofree(TextureRect.new())
	rect.texture = picture
	ShipArt.fit(rect, Vector2(100, 50))
	assert_eq(rect.custom_minimum_size, Vector2(100, 50) * ShipArt.LINEART_SCALE)
	assert_eq(rect.self_modulate, ShipArt.LINEART_INK)


func test_falls_back_to_colour_card() -> void:
	var picture: Texture2D = ShipArt.picture(ArtResolver.new(), 99999)
	assert_false(ShipArt.is_lineart(picture), "没有线稿时不是线稿")
	var rect: TextureRect = autofree(TextureRect.new())
	rect.texture = picture
	ShipArt.fit(rect, Vector2(100, 50))
	assert_eq(rect.custom_minimum_size, Vector2(100, 50), "彩图保持原尺寸")
