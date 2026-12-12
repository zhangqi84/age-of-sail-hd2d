# 验收：无（RC-058 缺陷回归，RCW-0010）
# 雇水手、补给的数量面板显示单价与随数量变化的合计；用一次即清空，不带到下一个数量面板。
extends GutTest


func _build() -> VBoxContainer:
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	var number: SpinBox = SpinBox.new()
	number.max_value = 100
	list.add_child(number)
	HdNumberInput.build(list, number, ArtResolver.new(), 1.5)
	return list


func test_total_follows_quantity_and_clears() -> void:
	HdNumberInput.total_text = func(count: int) -> String: return "合计 %d" % (41 * count)
	var list: VBoxContainer = _build()
	var total: Label = list.get_node(^"Total")
	assert_eq(total.text, "合计 0")
	var number: SpinBox = list.find_children("*", "SpinBox", true, false)[0]
	number.value = 10
	assert_eq(total.text, "合计 410", "改人数时合计跟着变")
	assert_false(HdNumberInput.total_text.is_valid(), "用一次即清空")
	var next: VBoxContainer = _build()
	assert_null(next.get_node_or_null(^"Total"), "下一个数量面板不带合计")


## RC-228：改装后一行跟着数量变，排在合计上面的同一位置，用一次即清空。
func test_result_line_follows_quantity_and_clears() -> void:
	HdNumberInput.result_text = func(count: int) -> String: return "改装后 %d 门" % (10 + count)
	var list: VBoxContainer = _build()
	var result: Label = list.get_node(^"Result")
	assert_eq(result.text, "改装后 10 门")
	var number: SpinBox = list.find_children("*", "SpinBox", true, false)[0]
	number.value = 5
	assert_eq(result.text, "改装后 15 门")
	assert_false(HdNumberInput.result_text.is_valid(), "用一次即清空")
	assert_null(_build().get_node_or_null(^"Result"), "下一个数量面板不带这一行")


## RC-074：上限为 0 时滑条空格、加减与确认不可按，写出“最多 0”及原因；用一次即清空。
func test_zero_limit_locks_controls_and_explains() -> void:
	HdNumberInput.limit_text = "最多可补 0：船舱已满。"
	var list: VBoxContainer = VBoxContainer.new()
	add_child_autofree(list)
	var number: SpinBox = SpinBox.new()
	number.max_value = 0
	list.add_child(number)
	HdNumberInput.build(list, number, ArtResolver.new(), 1.5)
	var note: Label = list.get_node_or_null(^"LimitNote") as Label
	assert_not_null(note)
	if note != null:
		assert_eq(note.text, "最多可补 0：船舱已满。")
		assert_eq(note.autowrap_mode, TextServer.AUTOWRAP_OFF, "不换行，按内容收高不多算")
	var slider: HSlider = list.find_children("*", "HSlider", true, false)[0]
	assert_false(slider.editable)
	assert_lt(slider.value, slider.max_value, "滑条不画成满格")
	for step: Node in list.get_node(^"NumberRow").find_children("*", "Button", true, false):
		assert_true((step as BaseButton).disabled, "加减不可按")
	var confirm: Button = Button.new()
	list.add_child(confirm)
	HdNumberInput.pair(list, confirm, null, 1.5)
	assert_true(confirm.disabled, "确认不可按")
	assert_eq(HdNumberInput.limit_text, "", "说明用一次即清空")
	var normal: VBoxContainer = _build()
	assert_null(normal.get_node_or_null(^"LimitNote"), "有上限时不显示")


## RC-074：加减按钮禁用时去色，最亮处与“确认”禁用文字同为禁用灰；笔画多少不影响亮度。
func test_disabled_steps_share_disabled_gray() -> void:
	var brightest: Array[Color] = []
	for width: int in [2, 6]:
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.1, 0.08, 0.04))
		image.fill_rect(Rect2i(1, 3, width, 2), Color(0.9, 0.75, 0.4))
		var gray: Texture2D = HdNumberInput.disabled_texture(ImageTexture.create_from_image(image))
		var out: Image = gray.get_image()
		var top: Color = Color.BLACK
		for y: int in out.get_height():
			for x: int in out.get_width():
				var pixel: Color = out.get_pixel(x, y)
				if pixel.get_luminance() > top.get_luminance():
					top = pixel
		assert_almost_eq(pixel_gap(top, UiSkinHd.DISABLED), 0.0, 0.01, "最亮处为禁用灰")
		brightest.append(top)
	assert_almost_eq(pixel_gap(brightest[0], brightest[1]), 0.0, 0.01, "减号、加号同样亮")


func pixel_gap(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


## RC-074：上限为 0 的数量框写着原因时按内容收高，不冒出竖滚动条。
func test_zero_limit_panel_has_no_scroll_bar() -> void:
	var art: ArtResolver = HdMenuLayout.art
	HdMenuLayout.art = ArtResolver.new()
	var window_size: Vector2i = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	await get_tree().process_frame
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host.text_service = TextService.load_from("res://content/text")
	HdNumberInput.total_text = func(count: int) -> String: return "单价 90，合计 %d" % (90 * count)
	HdNumberInput.limit_text = "最多可补 0：船舱已满。"
	host.input_number(TextRef.ui("bank.message", [105, 9]), 0, 0)
	for frame: int in 5:
		await get_tree().process_frame
	assert_not_null(host._list.get_node_or_null(^"LimitNote"))
	assert_true(is_instance_valid(host._facility_back), "数量面板带返回键")
	host._layout()
	assert_eq(host._facility_back.alignment, HORIZONTAL_ALIGNMENT_CENTER, "重新布局后返回键文字仍居中")
	assert_false(host._scroll.get_v_scroll_bar().visible, "内容没超出，不该有竖滚动条")
	assert_gte(host._scroll.size.y, host._list.get_combined_minimum_size().y, "滚动区容得下列表")
	# 卡边界：框体按缩放成小数（24.25×2）时，收高仍要比内容加框体多出取整的 1 像素以上。
	var frame: StyleBoxEmpty = StyleBoxEmpty.new()
	frame.content_margin_top = 24.25
	frame.content_margin_bottom = 24.25
	host._panel.add_theme_stylebox_override(&"panel", frame)
	var need: float = HdMenuLayout.content_height(host) + 48.5
	var fitted: float = HdMenuLayout.fit_height(host)
	assert_eq(fitted, ceilf(fitted), "取整，不留小数")
	assert_gte(fitted, need + 1.0, "内容加框体正好卡边界时也留出余量")
	HdMenuLayout.art = art
	get_window().size = window_size
