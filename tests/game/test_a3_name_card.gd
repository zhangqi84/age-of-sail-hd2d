# 验收：无（A3 T7 名称输入卡，定稿帧 11_T7_名称输入卡小样，用户 2026-11-12）
# HD 皮肤下名称输入换成居中羊皮纸卡：问句标题居中、细框输入行、右下字数随输入更新、三个按钮横排居中；
# 作答语义不变（确定提交、返回取消）。
extends HdReleaseTest

var host: GameUi
var art: ArtResolver
var window_size: Vector2i


func before_each() -> void:
	await super.before_each()
	GameInputActions.register()
	window_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	host = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")


func after_each() -> void:
	if host.active:
		host.release_for_quit()
	HdMenuLayout.art = art
	get_window().size = window_size
	await get_tree().process_frame
	await super.after_each()


func test_name_card_layout_and_count() -> void:
	var answer: Array = []
	var ask: Callable = func() -> void:
		answer.append(await host.input_name(TextRef.ui("harbor.name"), 8))
	ask.call()
	await wait_process_frames(3)
	assert_true(host._panel.get_theme_stylebox(&"panel") is StyleBoxTexture, "羊皮纸卡")
	var k: float = UiScale.factor / 1.5
	var safe: Rect2 = DisplayLayout.safe_rect(host.get_viewport().get_visible_rect().size)
	var card: Rect2 = host._panel.get_global_rect()
	assert_almost_eq(card.size.x, minf(HdNameCard.WIDTH * k, safe.size.x), 1.0, "宽 720")
	assert_almost_eq(card.get_center().x, safe.get_center().x, 1.0, "居中")
	assert_eq(host._title.horizontal_alignment, HORIZONTAL_ALIGNMENT_CENTER, "问句居中")
	var count: Label = host._list.get_node_or_null(^"NameCount") as Label
	assert_not_null(count, "字数")
	host._edit.text = "白鸥号"
	host._edit.text_changed.emit(host._edit.text)
	if count != null:
		assert_eq(count.text, host.label(TextRef.ui("name.count", [3, 8])))
	var row: HBoxContainer = host._list.get_node_or_null(^"NameButtons") as HBoxContainer
	assert_not_null(row, "按钮横排")
	# 定稿帧 11：没有常设说明行；非确定钮是纸上细框钮、墨色字。
	assert_false(host._name_status.visible, "常设输入说明不显示")
	host._name_status.text = "缺字提示"
	host._edit.text_changed.emit(host._edit.text)
	assert_true(host._name_status.visible, "有提示时露出说明行")
	if row != null:
		assert_eq(row.get_child_count(), 3)
		assert_eq(row.alignment, BoxContainer.ALIGNMENT_CENTER)
		var back: Button = row.get_child(2) as Button
		assert_eq(back.get_theme_color(&"font_color"), ParchmentSkin.INK, "细框钮墨色字")
		await RealInput.press(self, row.get_child(0) as Button)
	await wait_process_frames(2)
	assert_eq(answer.size(), 1, "确定照常提交")
	if answer.size() == 1:
		var choice: Choice = answer[0]
		assert_eq(choice.text, "白鸥号")
