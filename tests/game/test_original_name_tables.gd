# 需求：REQ-M13-NAME   验收：ACC-M13-NAME、ACC-X-NAME-ZH
extends GutTest
# 合成夹具仅模拟最终导出的结构，不含原版数据。


func after_each() -> void:
	UiScale.configure(1.0, 100)


func fixture() -> Dictionary:
	var mapped: Dictionary = {"unicode": "海", "selectable": true, "font_key": "fake:1"}
	var unmapped: Dictionary = {"unicode": null, "selectable": false, "font_key": "fake:2"}
	return {
		"schema": 1,
		"tables":
		[
			{
				"selector": 10,
				"pages": [[mapped, unmapped], [mapped], [mapped]],
				"page_transitions":
				[{"next": 2, "previous": 0}, {"next": 1, "previous": 2}, {"next": 1, "previous": 0}]
			},
			{"selector": 11, "pages": [[mapped]], "page_transitions": [{"next": 0, "previous": 0}]}
		],
		"common_alternative":
		{
			"pages": [[{"unicode": "風", "selectable": true}]],
			"page_transitions": [{"next": 0, "previous": 0}]
		}
	}


func test_real_pages_follow_exported_transition_graph() -> void:
	var model: NameSelector = NameSelector.new(6, fixture())
	model.activate(91)
	assert_eq(model.page, 2)
	model.activate(91)
	assert_eq(model.page, 1)
	model.activate(90)
	assert_eq(model.page, 2)


func test_only_verified_unicode_can_be_written() -> void:
	var model: NameSelector = NameSelector.new(6, fixture())
	model.activate(31)
	assert_eq(model.text, "")
	model.activate(30)
	assert_eq(model.text, "海")


func test_category_selection_exits_common_alternative() -> void:
	var model: NameSelector = NameSelector.new(6, fixture())
	model.activate(1)
	model.activate(30)
	assert_eq(model.text, "風")
	model.activate(11)
	assert_false(model.alternative)
	assert_eq(model.page, 0)


func test_common_range_control_does_not_toggle_back_to_category() -> void:
	var model: NameSelector = NameSelector.new(6, fixture())
	model.activate(1)
	model.activate(1)
	assert_true(model.alternative)


func test_real_entry_disables_unmapped_candidate_and_marks_real_table() -> void:
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, fixture(), func(key: String) -> String: return key)
	var mapped: Button = entry._buttons[30]
	var unmapped: Button = entry._buttons[31]
	assert_false(mapped.disabled)
	assert_true(unmapped.disabled)
	assert_true(unmapped.tooltip_text.begins_with("name.unmapped"))
	var notice: Label = entry.get_child(1)
	assert_eq(notice.text, "name.original_notice")


func test_content_loader_atlas_preview_and_invalid_transition_rejection() -> void:
	var root: String = "user://m4c-name-atlas-test"
	DirAccess.make_dir_recursive_absolute(root.path_join("font/original"))
	var image: Image = Image.create(32, 14, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	assert_eq(image.save_png(root.path_join("font/original/fake.png")), OK)
	var names: Dictionary = fixture()
	_write_json(root.path_join("font/original/name_selectors.json"), names)
	_write_json(
		root.path_join("font/original/index.json"),
		{
			"verified": true,
			"glyphs":
			{"fake:2": {"file": "font/original/fake.png", "position": [16, 0], "size": [16, 14]}}
		}
	)
	var source: OriginalNameTables = OriginalNameTables.new()
	assert_true(source.load_content(root))
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, source.tables, func(key: String) -> String: return key, "", source)
	var button: Button = entry._buttons[31]
	assert_true(button.disabled)
	assert_not_null(button.icon)
	assert_eq(button.icon.get_size(), Vector2(16, 14))
	assert_eq(button.text, "")
	assert_eq(button.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	entry.activate(31)
	assert_eq(entry.model.text, "")
	names.tables[0].page_transitions[0].next = 9
	_write_json(root.path_join("font/original/name_selectors.json"), names)
	assert_false(source.load_content(root))
	assert_true(source.tables.is_empty())


func _write_json(path: String, value: Dictionary) -> void:
	var output: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	output.store_string(JSON.stringify(value))
	output.close()


func test_release_name_entry_uses_modern_font_without_reading_atlas() -> void:
	var source: OriginalNameTables = OriginalNameTables.new()
	source.use_modern_glyphs = true
	# 图集路径故意不存在；即使存在 glyph 元数据，发布模式也不得读取它。
	source.glyphs = {"fake:2": {"file": "font/original/absent.png"}}
	var entry: NameEntry = NameEntry.new()
	add_child_autofree(entry)
	entry.build(6, fixture(), func(key: String) -> String: return key, "", source)
	var unmapped: Button = entry._buttons[31]
	var mapped: Button = entry._buttons[30]
	assert_null(unmapped.icon)
	assert_true(unmapped.disabled)
	assert_false(mapped.disabled)
	entry.activate(30)
	assert_eq(entry.model.text, "海")
	assert_null(source.glyph_texture("fake:2"))
