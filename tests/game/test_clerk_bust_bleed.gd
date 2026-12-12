# 验收：无（11-21 店员立绘下沿普查：对白框下沿到屏幕底边那条缝里不露截断线，用户硬规矩“立绘下沿必须遮住”）
# 所有设施店员（不只王宫、居民专用图）都按 BUST_BLEED 把下沿压出屏幕底边；美术图底部透明行不得超过它。
extends GutTest


func test_generic_clerk_bottom_bleeds_past_screen() -> void:
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var art: ArtResolver = ArtResolver.new()
	for facility: StringName in [&"church", &"item_shop", &"market", &"palace"]:
		view.open_facility(art, facility, 0, "里斯本", "设施", "", 0, &"lisbon")
		await wait_process_frames(2)
		var bottom: float = view.get_viewport_rect().size.y
		var lowest: float = bottom - view.clerk.size.y * (1.0 - FacilityView.BUST_BLEED)
		assert_gte(view.clerk.position.y, lowest - 0.5, "%s：下沿压出屏幕底边" % facility)


func test_every_clerk_bust_fits_within_bleed() -> void:
	var text: String = FileAccess.get_file_as_string("res://content/art/shared/index.json")
	var parsed: Variant = JSON.parse_string(text)
	assert_true(parsed is Dictionary, "美术索引可读")
	if not parsed is Dictionary:
		return
	var index: Dictionary = parsed
	var assets: Dictionary = index.get("assets", {})
	var checked: int = 0
	for key: Variant in assets.keys():
		var name: String = str(key)
		if not name.begins_with("modern:clerk:") or name.ends_with(":face"):
			continue
		var path: String = "res://content/art/shared/" + str(assets[key])
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		var image: Image = Image.new()
		if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
			continue
		var limit: int = floori(FacilityView.BUST_BLEED * image.get_height())
		var blank: int = 0
		while blank < image.get_height() and _row_blank(image, image.get_height() - 1 - blank):
			blank += 1
		assert_lt(blank, limit, "%s：底部透明 %d 行，压出量只有 %d 行" % [name, blank, limit])
		checked += 1
	assert_gt(checked, 0, "至少核了一张店员图")


func _row_blank(image: Image, y: int) -> bool:
	for x: int in image.get_width():
		if image.get_pixel(x, y).a > 16.0 / 255.0:
			return false
	return true
