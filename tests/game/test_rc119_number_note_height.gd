# 验收：无（RC-119：码头补给数量窗输入超上限后多出说明行，窗口未按新内容重算高度，底部“确认/返回”被裁）
# 超限说明与手柄说明出现后，窗口要长高到装下全部内容：列表不溢出，“确认/返回”整个落在窗内。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _open(facility: StringName) -> GameUi:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	host.facility_view.open_facility(
		ArtResolver.new(), facility, 0, "威尼斯", "码头", "1522/10/30 10:00", 6966
	)
	host.input_number(TextRef.ui("number.total", [1, 56]), 0, 56)
	return host


func _assert_fits(host: GameUi, why: String) -> void:
	var panel: Rect2 = host._panel.get_global_rect().grow(0.5)
	for button: Button in host._list.find_children("*", "Button", true, false):
		if button.is_visible_in_tree():
			assert_true(panel.encloses(button.get_global_rect()), "%s：%s 被裁" % [why, button.text])
	var scroll: ScrollContainer = host._scroll
	assert_lte(host._list.get_combined_minimum_size().y, scroll.size.y + 0.5, "%s：列表溢出出滚动条" % why)


func test_over_max_note_grows_window() -> void:
	for facility: StringName in [&"supply_port", &"harbor", &"bank"]:
		var host: GameUi = _open(facility)
		await wait_process_frames(4)
		_assert_fits(host, "%s 初始" % facility)
		var edit: LineEdit = host._number.get_line_edit()
		edit.text = "999999"
		edit.text_changed.emit("999999")
		await wait_process_frames(4)
		var note: Label = host._list.find_child("OverMax", true, false) as Label
		assert_true(note != null and note.visible, "要写明已改为上限")
		_assert_fits(host, "%s 超限后" % facility)
		edit.text = "3"
		edit.text_changed.emit("3")
		await wait_process_frames(4)
		_assert_fits(host, "%s 收起说明后" % facility)


func test_pad_hint_grows_window() -> void:
	var host: GameUi = _open(&"supply_port")
	await wait_process_frames(4)
	HdNumberInput.pad_hint(host._list, "←→ ±1 · LB/RB ±10")
	await wait_process_frames(4)
	_assert_fits(host, "手柄说明出现后")
