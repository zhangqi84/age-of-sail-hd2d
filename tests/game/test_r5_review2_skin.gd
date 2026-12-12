# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 6254975717：设施边框从原图一次采样；城市与设施主题各自保留缓存。
extends GutTest


func after_each() -> void:
	UiScale.configure(1.0, 100)


func test_alternating_compact_and_facility_themes_reuses_both_styles() -> void:
	UiScale.configure(1.0, 100, Vector2(1366, 768))
	var base: Theme = Theme.new()
	UiSkin.apply(base, ArtResolver.new())
	var facility: Theme = UiSkin.facility_theme(base, 768.0 / 720.0)
	var compact: Theme = UiSkin.facility_theme(base, 768.0 / 720.0, true)
	for cycle: int in 3:
		assert_same(UiSkin.facility_theme(base, 768.0 / 720.0), facility)
		assert_same(UiSkin.facility_theme(base, 768.0 / 720.0, true), compact)
	assert_ne(facility, compact)
	var replacement: Theme = base.duplicate() as Theme
	assert_ne(UiSkin.facility_theme(replacement, 768.0 / 720.0), facility)
	assert_ne(UiSkin.facility_theme(replacement, 768.0 / 720.0, true), compact)


func test_font_and_scale_changes_invalidate_both_theme_variants() -> void:
	UiScale.configure(1.0, 100)
	var base: Theme = Theme.new()
	UiSkin.apply(base, ArtResolver.new())
	var facility: Theme = UiSkin.facility_theme(base, 1.0)
	var compact: Theme = UiSkin.facility_theme(base, 1.0, true)
	base.default_font = SystemFont.new()
	var next_facility: Theme = UiSkin.facility_theme(base, 1.0)
	var next_compact: Theme = UiSkin.facility_theme(base, 1.0, true)
	assert_ne(next_facility, facility)
	assert_ne(next_compact, compact)
	assert_same(next_facility.default_font, base.default_font)
	UiScale.configure(2.0, 100)
	assert_ne(UiSkin.facility_theme(base, 1.0), next_facility)
	assert_ne(UiSkin.facility_theme(base, 1.0, true), next_compact)
	assert_eq(UiSkin.facility_theme(base, 1.0).default_font_size, 24)


func test_in_place_base_theme_edit_invalidates_cached_style() -> void:
	UiScale.configure(1.0, 100)
	var base: Theme = Theme.new()
	UiSkin.apply(base, ArtResolver.new())
	var first: Theme = UiSkin.facility_theme(base, 1.0)
	base.set_color(&"font_color", &"Label", Color.RED)
	await get_tree().process_frame
	var next: Theme = UiSkin.facility_theme(base, 1.0)
	assert_ne(next, first, "同一基础主题修改后也必须失效")
	assert_eq(next.get_color(&"font_color", &"Label"), Color.RED)


func _striped_art() -> ArtResolver:
	var root: String = "user://test_r5_review2_skin"
	var shared: String = root.path_join("shared")
	DirAccess.make_dir_recursive_absolute(shared.path_join("ui"))
	var pixels: Image = Image.create(17, 19, false, Image.FORMAT_RGBA8)
	for y: int in 19:
		for x: int in 17:
			pixels.set_pixel(x, y, Color(float(x) / 16.0, float(y) / 18.0, float(x % 2)))
	assert_eq(pixels.save_png(shared.path_join("ui/frame.png")), OK)
	_write(shared.path_join("index.json"), {"assets": {"ui:test.frame": "ui/frame.png"}})
	_write(
		shared.path_join("ui/manifest.json"),
		{
			"assets":
			[
				{
					"id": "test.frame",
					"margins": [7, 7, 7, 7],
					"axis_stretch_horizontal": "tile_fit",
					"axis_stretch_vertical": "stretch"
				}
			]
		}
	)
	return ArtResolver.new("res://missing", root)


func _write(path: String, value: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(value))
	file.close()
