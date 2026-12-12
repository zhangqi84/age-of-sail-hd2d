# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-DEVICE
extends HdReleaseTest


func _label(ref: TextRef) -> String:
	return String(ref.id)


## 临时美术根：只登记 discovery:7 一张图，缺图、有图两种情况都不依赖仓库里实际交付了哪些发现物（#526 起 0–99 全有图）。
func _fixture_art() -> ArtResolver:
	var root: String = "user://test_r7_discovery_window"
	DirAccess.make_dir_recursive_absolute(root.path_join("shared/discoveries"))
	var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
	assert_eq(image.save_png(root.path_join("shared/discoveries/7.png")), OK)
	var file: FileAccess = FileAccess.open(root.path_join("shared/index.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"assets": {"discovery:7": "discoveries/7.png"}}))
	file.close()
	return ArtResolver.new("res://data", root)


func _discovery_panel(discovery_id: int) -> InfoWindow:
	# 单独的视口，GUT 自己的面板挡不到点击。
	var canvas: SubViewport = SubViewport.new()
	canvas.size = Vector2i(1280, 720)
	add_child_autofree(canvas)
	var panel: InfoWindow = InfoWindow.new()
	canvas.add_child(panel)
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"fleet.information.discovery"
	spec.discovery_id = discovery_id
	spec.fields.append({"key": &"description", "value": TextRef.of(&"fixture:description")})
	panel.build_info(spec, _label)
	panel.fit_area(Vector2(480, 360))
	return panel


## R7:M07-SUMMARY-C33：真说明可阅读，未核KAO色表必须显示明确提示，不能表现成空白原卡。
func test_discovery_window_exposes_description_and_image_boundary() -> void:
	var previous: ArtResolver = InfoWindow.art
	InfoWindow.art = _fixture_art()
	# 8 号在临时索引里没有图，走缺图提示。
	var panel: InfoWindow = _discovery_panel(8)
	await wait_process_frames(2)
	InfoWindow.art = previous
	assert_null(panel.picture, "缺图时不放图片")
	# 说明不再占一行被截断，只剩图像边界提示行；详情区直接显示说明全文。
	assert_eq(panel.buttons.size(), 1)
	assert_eq(panel.selected_text.text, "fixture:description")
	if panel.buttons.size() == 1:
		var cells: HBoxContainer = panel.buttons[0].get_child(0) as HBoxContainer
		assert_eq((cells.get_child(0) as Label).text, "ui:world.discovery_image_unbound")
		panel.buttons[0].focus_entered.emit()
		await RealInput.press(self, panel.buttons[0])
		assert_eq(panel.selected_text.text, "fixture:description")
	assert_eq(panel.selected_text.autowrap_mode, TextServer.AUTOWRAP_WORD_SMART)


## UI-16：登记了方图的发现物显示图片，不再出“图像未绑定”提示；说明仍在详情区。
func test_discovery_window_shows_picture_without_unbound_notice() -> void:
	var previous: ArtResolver = InfoWindow.art
	InfoWindow.art = _fixture_art()
	var panel: InfoWindow = _discovery_panel(7)
	await wait_process_frames(2)
	InfoWindow.art = previous
	assert_not_null(panel.picture)
	if panel.picture != null:
		assert_not_null(panel.picture.texture)
	for button: Button in panel.buttons:
		var cells: HBoxContainer = button.get_child(0) as HBoxContainer
		assert_ne((cells.get_child(0) as Label).text, "ui:world.discovery_image_unbound")
	assert_eq(panel.buttons.size(), 0, "说明移进详情区后没有其他行")
	assert_eq(panel.selected_text.text, "fixture:description")
	# RC-275：表格摘空后详情区仍要显示，否则说明有字却看不见（ListPanel 只给多列表留详情区）。
	assert_true(panel.selected_text.is_visible_in_tree(), "说明框可见")


## R7:M07-SUMMARY-C34：普通情报仍用已有行，不附发现卡的资源边界提示。
func test_other_information_does_not_gain_discovery_notice() -> void:
	var panel: InfoWindow = InfoWindow.new()
	add_child_autofree(panel)
	var spec: InfoPanelSpec = InfoPanelSpec.new()
	spec.id = &"fleet.information.person"
	spec.fields.append({"value": TextRef.of(&"fixture:ability")})
	panel.build_info(spec, _label)
	assert_eq(panel.buttons.size(), 1)
