# 需求：REQ-M13-INPUT 验收：ACC-M13-INPUT、ACC-M13-HELP、ACC-X-DEVICE、ACC-X-SAVE-RECOVER
# #314：通过真实文案注入和控件几何核验日期、标题与窄屏避让。
extends GutTest

var _window_size: Vector2i


class FocusArrowSpy:
	extends MenuSelectionStyle
	var submitted: Array[Rect2] = []
	var counts: Array[int] = []
	var owner_ids: Array[int] = []

	func _draw(canvas: RID, area: Rect2) -> void:
		var before: int = submitted.size()
		var owner: CanvasItem = get_current_item_drawn()
		owner_ids.append(owner.get_instance_id() if owner != null else 0)
		super._draw(canvas, area)
		counts.append(submitted.size() - before)

	func _draw_arrow(canvas: RID, area: Rect2) -> void:
		submitted.append(area)
		super._draw_arrow(canvas, area)


func before_each() -> void:
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100, Vector2(1280, 720))
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = _window_size
	UiScale.configure(1.0, 100, Vector2(_window_size))
	DisplayLayout.reset_safe_area_source()
	await get_tree().process_frame


func test_save_time_uses_injected_localized_formats_and_preserves_three_rows() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		var entries: Dictionary = text._packages[String(locale)]
		entries["ui:save.duration"] = {"text": "时{0:s}分{1:02d}", "controls": []}
		entries["ui:save.timestamp"] = {
			"text": "年{0:04d}月{1:02d}日{2:02d}时{3:02d}分{4:02d}", "controls": []
		}
		var list: SaveSlotList = SaveSlotList.new()
		add_child(list)
		list.build(SaveMenuSpec.new(), text.plain)
		var status: SaveSlotStatus = SaveSlotStatus.new()
		status.valid = true
		status.info = SaveSlotInfo.new()
		status.info.game_time_seconds = 3661
		status.info.saved_at_unix = 1700000000
		var bias: int = Time.get_time_zone_from_system().bias
		var date: Dictionary = Time.get_datetime_dict_from_unix_time(1700000000 + bias * 60)
		var option: MenuOption = MenuOption.make(
			0, TextRef.ui("save.summary", ["船长", "主角", 1517, 5, 22, "里斯本"])
		)
		var caption: String = list.row_text(option, status)
		assert_string_contains(caption, "时1分01")
		assert_string_contains(
			caption,
			"年%04d月%02d日%02d时%02d分%02d" % [date.year, date.month, date.day, date.hour, date.minute]
		)
		assert_eq(caption.split("\n").size(), 3, "日期键化保持存档三行语义")
		status.info.game_time_seconds = 70000 * 3600 + 59 * 60
		assert_string_contains(list.row_text(option, status), "时70000分59", "界面时长不受原版16位格式槽截断")
		list.free()


func test_facility_heading_accepts_current_locale_and_independent_view_uses_caption() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	var view: FacilityView = FacilityView.new()
	add_child_autofree(view)
	var art: ArtResolver = ArtResolver.new()
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		var entries: Dictionary = text._packages[String(locale)]
		entries["ui:facility.status.heading"] = {
			"text": "{1:s} ◈ {0:s} " + String(locale), "controls": []
		}
		view.open_facility(
			art,
			&"market",
			0,
			"港口",
			"设施",
			"",
			0,
			&"",
			"",
			",",
			text.plain(TextRef.ui("facility.status.heading", ["港口", "设施"]))
		)
		assert_eq(view.heading.text, "设施 ◈ 港口 " + String(locale))
	# 独立视图没有玩家文案服务时，仅使用调用方已提供的标题。
	view.open_facility(art, &"market", 0, "港口", "设施", "", 0)
	assert_eq(view.heading.text, "设施")


func _assert_arrow_ancestors(button: Button) -> void:
	assert_true(button.has_focus())
	_assert_arrow_geometry(button)
	var originals: Dictionary[StringName, StyleBox] = {}
	var spies: Dictionary[StringName, FocusArrowSpy] = {}
	# 普通按钮的非focus样式也可为MenuSelectionStyle，其生产策略会在焦点时抑制绘制。
	# 不能把纯文字列表的StyleBoxEmpty结构约定推广给普通按钮。
	for state: StringName in [&"normal", &"focus", &"hover", &"pressed", &"hover_pressed"]:
		var original: StyleBox = button.get_theme_stylebox(state)
		originals[state] = original
		if original is StyleBoxEmpty:
			continue
		assert_true(original is MenuSelectionStyle)
		if not original is MenuSelectionStyle:
			continue
		var selected: MenuSelectionStyle = original as MenuSelectionStyle
		var spy: FocusArrowSpy = FocusArrowSpy.new(selected.frame, selected.arrow)
		spy.arrow_size = selected.arrow_size
		spy.arrow_inside = selected.arrow_inside
		spy.arrow_inset = selected.arrow_inset
		spy.visual_height = selected.visual_height
		spy.suppress_when_focused = selected.suppress_when_focused
		for side: int in 4:
			spy.set_content_margin(side, selected.get_content_margin(side))
		button.add_theme_stylebox_override(state, spy)
		spies[state] = spy
	button.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_gt(spies[&"focus"].counts.size(), 0, "必须观察真实按钮绘制")
	for state: StringName in spies:
		var spy: FocusArrowSpy = spies[state]
		for count: int in spy.counts:
			assert_eq(count, 1 if state == &"focus" else 0, "每次focus提交唯一箭头")
		for owner_id: int in spy.owner_ids:
			assert_eq(owner_id, button.get_instance_id())
		for local: Rect2 in spy.submitted:
			_assert_ancestor_bounds(
				button, Rect2(button.global_position + local.position, local.size)
			)
	for state: StringName in originals:
		button.add_theme_stylebox_override(state, originals[state])


func _assert_arrow_geometry(button: Button) -> void:
	var style: MenuSelectionStyle = button.get_theme_stylebox(&"focus") as MenuSelectionStyle
	assert_not_null(style)
	if style == null:
		return
	assert_not_null(style.arrow)
	var bounds: Rect2 = button.get_global_rect()
	var left: float = (
		bounds.position.x + style.arrow_inset
		if style.arrow_inside
		else bounds.position.x - style.arrow_size.x - UiScale.px(4)
	)
	var arrow: Rect2 = Rect2(
		Vector2(left, bounds.get_center().y - style.arrow_size.y * 0.5), style.arrow_size
	)
	_assert_ancestor_bounds(button, arrow)


func _assert_ancestor_bounds(button: Button, arrow: Rect2) -> void:
	assert_true(get_viewport().get_visible_rect().encloses(arrow), "箭头在视口内")
	var ancestor: Node = button.get_parent()
	while ancestor != null:
		if ancestor is Control:
			var control: Control = ancestor as Control
			if control.clip_contents:
				assert_true(
					control.get_global_rect().grow(0.05).encloses(arrow),
					"裁切祖先%s必须完整容纳箭头" % control.name
				)
		ancestor = ancestor.get_parent()
