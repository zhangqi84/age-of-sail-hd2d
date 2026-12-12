# 验收：ACC-M13-INPUT、ACC-X-DEVICE、ACC-X-SAVE-RECOVER
# PR306第二轮：真实宿主复合菜单的附属行，与滚动内容共享纯文字合同。
extends HdReleaseTest

var _window_size: Vector2i
var _theme: Theme
var _text: TextService


class GalleryFixture:
	extends StoryGalleryCatalog

	func groups() -> Array[Dictionary]:
		return [
			{
				"hero": "fixture",
				"name": "ui:gallery.title",
				"events":
				[
					{"event": "fixture:open", "title": "ui:gallery.title"},
					{"event": "fixture:locked", "title": "ui:gallery.title"}
				]
			}
		]


func before_each() -> void:
	await super.before_each()
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	_theme = Theme.new()
	_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(_theme, ArtResolver.new())
	_text = TextService.load_from("res://content/text")
	await wait_process_frames(2)


func after_each() -> void:
	get_window().size = _window_size
	UiScale.configure(1.0, 100)
	await wait_process_frames(2)
	await super.after_each()


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host._root.theme = _theme
	host.text_service = _text
	return host


func _table() -> TableMenuSpec:
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"fixture.review2.table"
	table.title = TextRef.ui("common.confirm")
	table.cancellable = true
	table.columns = [TextRef.ui("common.confirm")]
	for index: int in 18:
		table.options.append(MenuOption.make(900 + index, TextRef.ui("save.slot", [index + 1])))
		table.cells.append([TextRef.ui("save.slot", [index + 1])])
	return table


func _information(cancellable: bool = true) -> InfoPanelSpec:
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"fixture.review2.info"
	info.title = TextRef.ui("common.confirm")
	info.cancellable = cancellable
	for index: int in 18:
		info.fields.append({"value": TextRef.ui("save.slot", [index + 1]), "active": true})
	return info


func _back(host: GameUi) -> Button:
	if is_instance_valid(host._facility_back):
		return host._facility_back
	for child: Node in host._list.get_children():
		if child is Button:
			var button: Button = child as Button
			if button.text == host.label(TextRef.ui("common.back")):
				return button
	return null


func _assert_plain(button: Button) -> void:
	assert_not_null(button)
	if button == null:
		return
	var selected: MenuSelectionStyle = button.get_theme_stylebox("focus") as MenuSelectionStyle
	assert_not_null(selected, "焦点保留正式样式A")
	if selected == null:
		return
	assert_not_null(selected.frame)
	assert_not_null(selected.arrow)
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var plain: StyleBox = button.get_theme_stylebox(state)
		assert_true(plain is StyleBoxEmpty, String(button.get_path()) + "/" + String(state))
		for side: int in 4:
			assert_eq(plain.get_content_margin(side), selected.get_content_margin(side))
	assert_eq(button.get_theme_color("font_disabled_color"), Color("9a8a6a"))
	assert_eq(button.alignment, HORIZONTAL_ALIGNMENT_LEFT)
	var hit: Rect2 = button.get_meta(&"facility_hit_rect", button.get_global_rect())
	assert_gte(hit.size.x, 44.0 * UiScale.device_factor)
	assert_gte(hit.size.y, 44.0 * UiScale.device_factor)


func _populated_saves() -> SaveMenuSpec:
	# 只为字体/布局提供具名爵位夹具；实际存档rank来源另有from_loaded回归。
	_text._packages["zh_Hans"]["ui:fixture.review2.duke"] = {"text": "公爵", "controls": []}
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.id = &"fixture.review2.mobile_saves"
	spec.title = TextRef.ui("menu.app.load")
	spec.cancellable = true
	for index: int in 18:
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.valid = true
		status.info = SaveSlotInfo.new()
		status.info.hero_name = "若昂·莱昂·费雷罗"
		status.info.rank_label = TextRef.ui("fixture.review2.duke")
		status.info.date = GameDate.new()
		status.info.date.year = 1550
		status.info.date.month = 12
		status.info.date.day = 24
		status.info.game_time_seconds = 360000
		status.info.saved_at_unix = 1700000000
		spec.slots.append(status)
		spec.options.append(
			MenuOption.make(
				1800 + index,
				TextRef.ui(
					"save.summary",
					[
						TextRef.ui("save.slot", [index + 1]),
						status.info.hero_name,
						1550,
						12,
						24,
						"阿姆斯特丹"
					]
				)
			)
		)
	return spec


func _assert_visible_inside_ancestor_clips(control: Control, description: String) -> void:
	assert_true(control.is_visible_in_tree(), description + "处于真实可见树")
	assert_gt(control.modulate.a, 0.0, description + "本身不透明")
	var rect: Rect2 = control.get_global_rect()
	assert_gt(rect.size.x, 0.0)
	assert_gt(rect.size.y, 0.0)
	var ancestor: Node = control.get_parent()
	while ancestor != null:
		if ancestor is Control:
			var parent: Control = ancestor as Control
			assert_gt(parent.modulate.a, 0.0, description + "祖先不透明：" + String(parent.get_path()))
			if parent.clip_contents:
				assert_true(
					parent.get_global_rect().grow(0.05).encloses(rect),
					description + "完整在祖先裁切内：" + String(parent.get_path())
				)
		ancestor = ancestor.get_parent()


func _check_real_composite_layout(kind: String, pixels: Vector2i, density: float) -> void:
	get_window().size = pixels
	UiScale.configure(density, 100, Vector2(pixels))
	await wait_process_frames(2)
	_theme = Theme.new()
	_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	_theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(_theme, ArtResolver.new())
	var host: GameUi = _host()
	var spec: MenuSpec
	if kind == "saves":
		spec = _populated_saves()
	else:
		spec = _table()
	if kind == "facility_table":
		host.facility_view.open_facility(ArtResolver.new(), &"market", 0, "港口", "交易所", "", 1)
		spec.id = &"facility.market.fixture"
	host.choose(spec)
	await wait_process_frames(12)
	assert_eq(
		host._scroll.vertical_scroll_mode,
		ScrollContainer.SCROLL_MODE_SHOW_NEVER,
		"复合宿主保留滚动但不显示原生滑轨占正文宽度"
	)
	var back: Button = host._facility_back if kind == "facility_table" else _back(host)
	assert_not_null(back)
	if back != null:
		assert_true(
			host._panel.get_global_rect().grow(0.05).encloses(back.get_global_rect()), "真实宿主完整容纳返回"
		)
		assert_gte(back.size.y, 44.0 * density, "原生返回实际高度须达到44pt")
		_assert_visible_inside_ancestor_clips(back, kind + "返回")
	var controller: FrameScrollController = (
		host._slot_list._frame_scroll if kind == "saves" else host._table_panel._frame_scroll
	)
	_assert_visible_inside_ancestor_clips(controller.frame, kind + "内层边框")
	var complete: Control
	var clip: Rect2 = controller.scroll.get_global_rect().grow(0.05)
	for row: Control in controller.rows():
		if row.modulate.a > 0 and clip.encloses(row.get_global_rect()):
			complete = row
			break
	assert_not_null(complete, "真实列表至少露出一条完整正文")
	if complete != null:
		_assert_visible_inside_ancestor_clips(complete, kind + "完整正文行")
	if kind == "saves" and density == 3.0:
		for index: int in [11, 17]:
			await _check_visible_long_save_lines(host._slot_list, index)
		var answers: Array[Choice] = []
		host.answered.connect(func(choice: Choice) -> void: answers.append(choice))
		await RealInput.press(self, host._slot_list._all_buttons[17])
		assert_eq(answers.size(), 1)
		assert_eq(answers[0].value, 1817, "长摘要与滑轨调整保留原选择值")
	host.release_for_quit()
	host.queue_free()
	await wait_process_frames(2)


func _check_visible_long_save_lines(list: SaveSlotList, index: int) -> void:
	var target: Button = list._all_buttons[index]
	target.grab_focus()
	await wait_process_frames(8)
	var clip: Rect2 = list._row_scroll.get_global_rect().grow(0.05)
	assert_true(clip.encloses(target.get_global_rect()), "实际聚焦12号以上槽位应完整滚入")
	_assert_visible_inside_ancestor_clips(target, "长名存档槽位")
	assert_string_contains(target.text, "存档 %d" % (index + 1))
	var visible: int = 0
	for row: Button in list._all_buttons:
		if row.modulate.a <= 0 or not clip.encloses(row.get_global_rect()):
			continue
		visible += 1
		var lines: PackedStringArray = row.text.split("\n")
		assert_eq(lines.size(), 3, "实际可见槽位须保留三条语义行")
		assert_string_contains(lines[0], "若昂·莱昂·费雷罗")
		assert_string_contains(lines[0], "公爵")
		assert_string_contains(lines[1], "1550/12/24")
		assert_string_contains(lines[1], "阿姆斯特丹")
		assert_string_contains(lines[2], "100:00")
		assert_true(
			RegEx.create_from_string("2023/\\d{2}/\\d{2} \\d{2}:\\d{2}").search(lines[2]) != null,
			"保存日期与时间须完整保留在同一行"
		)
		var font: Font = row.get_theme_font("font")
		var size: int = row.get_theme_font_size("font_size")
		assert_gte(size, 36, "12pt物理字号下限不能降低")
		assert_eq(row.autowrap_mode, TextServer.AUTOWRAP_OFF)
		var inner: Vector2 = row.size - row.get_theme_stylebox("normal").get_minimum_size()
		for line: String in lines:
			var width: float = font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			assert_lte(width, inner.x + 0.05, "实际三行正文不能靠clip_text遮掉")
		assert_lte(font.get_height(size) * 3, inner.y + 0.05)
	assert_gt(visible, 0)


func test_mobile_real_composite_hosts_show_back_and_whole_inner_rows_without_clipping() -> void:
	# C1 第二步：存档列表改由 HdSaveRow 单行分列，像素皮肤的三行槽位不再适用（见 test_hd_save_row）。
	for kind: String in ["table", "facility_table"]:
		await _check_real_composite_layout(kind, Vector2i(2532, 1170), 3.0)


func test_desktop_real_facility_table_shows_back_and_inner_rows_without_blank_panel() -> void:
	await _check_real_composite_layout("facility_table", Vector2i(1280, 720), 1.0)
