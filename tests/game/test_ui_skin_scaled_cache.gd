# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# M7-6（#567 后续）：UiSkin 的缩放贴图缓存以源贴图实例号为键。换会话会新建 ArtResolver，同一张图每次是新实例；
# 源贴图释放后要清掉对应项，否则长跑每局多存一份（两小时长跑无头每圈 +2 个对象：Image 与 ImageTexture）。
extends GutTest


func source_texture() -> ImageTexture:
	var image: Image = Image.create(16, 16, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)


func test_scaled_cache_drops_entries_of_freed_sources() -> void:
	var first: ImageTexture = source_texture()
	var scaled: Texture2D = UiSkin._scaled_texture(first, 0.5)
	assert_eq(scaled.get_width(), 8, "按比例缩小")
	assert_eq(UiSkin._scaled_texture(first, 0.5), scaled, "同一源同一比例走缓存")
	var size: int = UiSkin.scaled_cache_size()
	for round: int in 5:
		first = source_texture()
		assert_not_null(UiSkin._scaled_texture(first, 0.5))
	assert_eq(UiSkin.scaled_cache_size(), size, "旧源释放后缓存项被清掉，项数不随轮数增长")
