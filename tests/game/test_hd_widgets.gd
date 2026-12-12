# 验收：无（A0 界面规范共用组件，用户 2026-11-10 选 A）
# 核对各部件的切图、状态与统一的溢出规则：
# 字号下限、省略加完整提示、缩字号、表格列对齐、木钮禁用态不是黑块、选中行不用白字。
extends HdReleaseTest

var art: ArtResolver
var original_size: Vector2i


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	get_window().size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))
	art = ArtResolver.new()
	await get_tree().process_frame


func after_each() -> void:
	HdWidgets.wood_override.clear()
	# 窗口、皮肤都还原，免得同一分片后面的用例按 HD 皮肤和 1920 窗口算行高。
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await super.after_each()


## 1280×720（k=2/3）下正文不小于 16 像素；大字照给定值。
func test_font_floor_is_16_pixels_at_1280() -> void:
	var k: float = 1280.0 / 1920.0
	assert_gte(TextFit.font_size(14, k), 16)
	assert_gte(TextFit.font_size(24, k), 16)
	assert_eq(TextFit.font_size(44, k), ceili(44 * k))
	assert_eq(TextFit.width(100, 20, 200), 200.0, "不低于最小宽")
	assert_eq(TextFit.width(400, 20, 200, 300), 300.0, "不超过最大宽")


## 省略号：放不下时结尾省略，并给完整提示；放得下不给提示。
func test_ellipsis_keeps_full_text_in_tooltip() -> void:
	var label: Label = Label.new()
	label.text = "一个特别长、放不下会以省略号结尾的道具名字"
	ParchmentSkin.text(label, ParchmentSkin.INK, 28)
	label.custom_minimum_size = Vector2(120, 40)
	label.size = Vector2(120, 40)
	add_child_autofree(label)
	TextFit.apply(label, TextFit.Mode.ELLIPSIS)
	await get_tree().process_frame
	TextFit.refresh(label)
	assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
	assert_eq(label.tooltip_text, label.text, "完整提示")
	label.text = "短"
	TextFit.refresh(label)
	assert_eq(label.tooltip_text, "", "放得下不挂提示")


## 先缩字号，缩到下限还放不下才加省略号；从不“只裁不加省略号”。
func test_shrink_then_ellipsis() -> void:
	var label: Label = Label.new()
	label.text = "里斯本—造船厂"
	ParchmentSkin.text(label, ParchmentSkin.INK, 40)
	add_child_autofree(label)
	TextFit.apply(label, TextFit.Mode.SHRINK)
	label.size = Vector2(200, 50)
	await get_tree().process_frame
	var shrunk: int = label.get_theme_font_size(&"font_size")
	assert_lt(shrunk, 40, "先缩字号")
	assert_gte(shrunk, 30, "不低于 0.75")
	label.size = Vector2(40, 50)
	TextFit.refresh(label)
	assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS, "到下限再省略")
	assert_eq(label.tooltip_text, label.text)


func _fit_button(text: String, width: float) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.position = Vector2(40, 40)
	button.add_theme_font_override(&"font", UiSkinHd.font())
	button.add_theme_font_size_override(&"font_size", 28)
	add_child_autofree(button)
	TextFit.apply_button(button)
	button.size = Vector2(width, 60)
	return button


## 按钮：放不下省略并给完整提示，放得下、改短、变宽都不留提示。
func test_button_ellipsis_and_tooltip_follow_text_and_size() -> void:
	var long: String = "一个特别长、放不下会以省略号结尾的按钮"
	var button: Button = _fit_button(long, 160)
	assert_eq(button.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
	assert_eq(button.size.x, 160.0, "能压窄，不被全文撑开")
	assert_eq(button.tooltip_text, long, "尺寸变窄自动挂完整提示")
	button.size.x = 1200
	assert_eq(button.tooltip_text, "", "变宽放得下就撤掉")
	button.size.x = 160
	button.text = "短"
	TextFit.refresh_button(button)
	assert_eq(button.tooltip_text, "", "改短就撤掉")


## 图标占掉的宽度要算进去：同样的宽度，加图标后放不下。
func test_button_overflow_counts_icon_and_padding() -> void:
	var button: Button = _fit_button("里斯本", 400)
	var font: Font = button.get_theme_font(&"font")
	var text: float = font.get_string_size("里斯本", HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	var padding: float = button.get_theme_stylebox(&"normal").get_minimum_size().x
	button.size.x = ceilf(text + padding)
	assert_false(TextFit.button_overflows(button), "正好放下")
	button.icon = ImageTexture.create_from_image(Image.create(20, 20, false, Image.FORMAT_RGBA8))
	button.size.x = ceilf(text + padding)
	assert_true(TextFit.button_overflows(button), "加图标后放不下")


## 别处挂的提示（禁用原因等）不覆盖；鼠标过滤不变，点击照旧。
func test_button_keeps_foreign_tooltip_and_click() -> void:
	var button: Button = _fit_button("一个特别长、放不下会以省略号结尾的按钮", 160)
	button.tooltip_text = "现金不足"
	button.size.x = 150
	assert_eq(button.tooltip_text, "现金不足", "别处设的提示不动")
	assert_eq(button.mouse_filter, Control.MOUSE_FILTER_STOP)
	var hits: Array[int] = []
	button.pressed.connect(func() -> void: hits.append(1))
	await get_tree().process_frame
	assert_true(await RealInput.click_control(get_tree(), button))
	assert_eq(hits.size(), 1, "真实点击仍有效")


## 面板三档都有羊皮纸底；大、中同一张图，中档按 0.75 缩。木框面板接了重画。
func test_panel_sizes_and_frame() -> void:
	for size: StringName in HdWidgets.PANEL_SIZES:
		var style: StyleBoxTexture = HdWidgets.panel_style(art, size, 1.0)
		assert_not_null(style.texture, "面板 %s 有底图" % size)
	var large: StyleBoxTexture = HdWidgets.panel_style(art, &"l", 1.0)
	var middle: StyleBoxTexture = HdWidgets.panel_style(art, &"m", 1.0)
	assert_lt(middle.texture_margin_left, large.texture_margin_left, "中档边距按 0.75 缩")
	var framed: PanelContainer = HdWidgets.panel(art, &"l", 1.0, true)
	add_child_autofree(framed)
	assert_gt(framed.draw.get_connections().size(), 0, "木框与雕花角跟着重画")


## 木钮禁用态：去饱和木纹，平均亮度和常态相近（#1185），不是黑块。
func test_secondary_disabled_is_not_a_black_block() -> void:
	var button: Button = HdWidgets.button(_holder(), art, "取消", &"secondary", 1.0, Vector2(150, 62))
	var normal: float = _brightness(button.get_theme_stylebox(&"normal"))
	var disabled: float = _brightness(button.get_theme_stylebox(&"disabled"))
	assert_gt(normal, 0.0)
	assert_gt(disabled, normal * 0.7, "禁用态亮度不低于常态的七成")


## 文字钮：纸上用深墨字加细线框（不用浅色字），禁用降为淡墨。
func test_quiet_button_uses_dark_ink() -> void:
	var button: Button = HdWidgets.button(_holder(), art, "说明", &"quiet", 1.0, Vector2(110, 62))
	assert_eq(button.get_theme_color(&"font_color"), ParchmentSkin.INK, "深墨字")
	assert_eq(button.get_theme_color(&"font_disabled_color"), ParchmentSkin.OFF, "禁用淡墨")
	var idle: StyleBox = button.get_theme_stylebox(&"normal")
	var hover: StyleBox = button.get_theme_stylebox(&"hover")
	assert_true(idle is StyleBoxFlat and hover is StyleBoxFlat, "细线框")
	if idle is StyleBoxFlat and hover is StyleBoxFlat:
		assert_gt((idle as StyleBoxFlat).border_width_left, 0)
		assert_gt((hover as StyleBoxFlat).bg_color.a, (idle as StyleBoxFlat).bg_color.a, "悬停深一档")


## 夹具切换“提亮木钮”：替换纹理只换次按钮，主按钮不动。
func test_wood_override_only_touches_secondary() -> void:
	var image: Image = Image.create(236, 107, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.6, 0.4, 0.25))
	HdWidgets.wood_override["normal"] = ImageTexture.create_from_image(image)
	var wood: Button = HdWidgets.button(_holder(), art, "取消", &"secondary", 1.0, Vector2(150, 62))
	var gold: Button = HdWidgets.button(_holder(), art, "确定", &"primary", 1.0, Vector2(150, 62))
	assert_almost_eq(_brightness(wood.get_theme_stylebox(&"normal")), 0.4167, 0.05, "换成样张")
	assert_gt(_brightness(gold.get_theme_stylebox(&"normal")), 0.0, "主按钮照旧")


## 列表行：选中用 list.row.selected；文字始终深墨色（选中态禁止白字），禁用降为淡墨。
func test_list_row_states_keep_dark_ink() -> void:
	var row: HdListRow = HdListRow.make(art, "刺剑", 1.0, "2,400")
	add_child_autofree(row)
	row.selected = true
	var style: StyleBox = row.get_theme_stylebox(&"normal")
	assert_true(style is StyleBoxTexture, "选中行有金底切图")
	var label: Label = row.find_children("*", "Label", true, false)[0] as Label
	assert_eq(label.get_theme_color(&"font_color"), ParchmentSkin.INK, "选中仍是深墨")
	row.disabled = true
	await get_tree().process_frame
	assert_eq(label.get_theme_color(&"font_color"), ParchmentSkin.OFF, "禁用降为淡墨")


## 表格：各行同一列的左边界一致（含表头）；增减标记与差值同色。
func test_table_columns_align_and_marks_tint() -> void:
	var headers: PackedStringArray = ["炮型", "射程", "", "", "威力", "", ""]
	var rows: Array[PackedStringArray] = [
		PackedStringArray(["加农炮", "3", "▲", "1", "20", "▲", "6"]),
		PackedStringArray(["轻曲射炮", "5", "▲", "3", "4", "▼", "10"]),
		PackedStringArray(["轻加农炮", "2", "", "", "14", "", ""]),
	]
	var holder: Control = Control.new()
	holder.size = Vector2(900, 400)
	add_child_autofree(holder)
	var table: HdTable = HdTable.make(art, headers, rows, 1.0)
	table.size = Vector2(900, 0)
	holder.add_child(table)
	await get_tree().process_frame
	await get_tree().process_frame
	var lines: Array[Node] = table.find_children("Cells", "HBoxContainer", true, false)
	assert_eq(lines.size(), 4, "表头加三行")
	for column: int in range(2, 9):
		var first: float = (lines[0].get_child(column) as Control).global_position.x
		for line: Node in lines:
			var x: float = (line.get_child(column) as Control).global_position.x
			assert_almost_eq(x, first, 0.5, "第 %d 格上下对齐" % column)
	var down_mark: Label = lines[2].get_child(6) as Label
	var down_value: Label = lines[2].get_child(7) as Label
	assert_eq(down_mark.get_theme_color(&"font_color"), HdTable.DOWN)
	assert_eq(down_value.get_theme_color(&"font_color"), HdTable.DOWN, "差值跟标记同色")


## 数量调节：夹在上下限之间，到头那颗钮禁用；滑条与数字同步。
func test_stepper_clamps_and_disables_at_limits() -> void:
	var stepper: HdStepper = HdStepper.make(art, 1.0, 0, 3, 2)
	add_child_autofree(stepper)
	var seen: Array[int] = []
	stepper.changed.connect(func(value: int) -> void: seen.append(value))
	await RealInput.press(self, stepper.plus)
	assert_eq(stepper.value, 3)
	assert_true(stepper.plus.disabled, "到上限＋钮禁用")
	await RealInput.click(get_tree(), get_viewport(), stepper.plus.get_global_rect().get_center())
	assert_eq(stepper.value, 3, "不越上限")
	stepper.slider.value = 0
	assert_eq(stepper.value, 0, "滑条拖动同步数字")
	assert_true(stepper.minus.disabled)
	assert_eq(seen, [3, 0] as Array[int], "只在数值变化时发信号")


## 页签：点和左右键都能切，选中用 tab.selected，两张同高。
func test_tabs_switch_by_click_and_keys() -> void:
	var tabs: HdTabs = HdTabs.make(art, ["买入", "卖出", "存货"], 1.0)
	add_child_autofree(tabs)
	var seen: Array[int] = []
	tabs.changed.connect(func(index: int) -> void: seen.append(index))
	await RealInput.press(self, tabs.tabs[2])
	var right: InputEventAction = InputEventAction.new()
	right.action = &"ui_left"
	right.pressed = true
	tabs._gui_input(right)
	assert_eq(seen, [2, 1] as Array[int])
	var chosen: StyleBox = tabs.tabs[1].get_theme_stylebox(&"normal")
	var idle: StyleBox = tabs.tabs[0].get_theme_stylebox(&"normal")
	assert_true(chosen is StyleBoxTexture and idle is StyleBoxTexture)
	if chosen is StyleBoxTexture and idle is StyleBoxTexture:
		var a: Texture2D = (chosen as StyleBoxTexture).texture
		var b: Texture2D = (idle as StyleBoxTexture).texture
		assert_eq(a.get_height(), b.get_height(), "选中与未选同高，切换不跳")


## 确认卡：列出条目，“是”“否”同大。（系统确认框由 GameUi／QuitPrompt 自建，见 test_system_frames。）
func test_confirm_card() -> void:
	var parts: Array = HdConfirm.card(art, "不再俘获？", ["轻木帆船", "西班牙大帆船"], "是", "否", 1.0)
	var card: PanelContainer = parts[0]
	add_child_autofree(card)
	var yes: Button = parts[1]
	var no: Button = parts[2]
	assert_eq(yes.custom_minimum_size, no.custom_minimum_size, "是、否同大")
	var items: Node = card.find_child("HdConfirmItems", true, false)
	assert_not_null(items)
	if items != null:
		assert_eq(items.get_child_count(), 2)


## 提示标签三款都有底；紫色效果切图未入库时用小纸条压紫。
func test_tags_have_backgrounds() -> void:
	for kind: StringName in HdWidgets.TAG_KINDS:
		var tag: PanelContainer = HdWidgets.tag(_holder(), art, "标签", kind, 1.0)
		assert_true(tag.get_theme_stylebox(&"panel") is StyleBoxTexture, "%s 有底" % kind)


## 部件要挂在 Control 下；每次给一个随用例释放的空容器。
func _holder() -> Control:
	var holder: Control = Control.new()
	add_child_autofree(holder)
	return holder


func _brightness(style: StyleBox) -> float:
	if not style is StyleBoxTexture:
		return 0.0
	var texture: Texture2D = (style as StyleBoxTexture).texture
	if texture == null:
		return 0.0
	var image: Image = texture.get_image()
	if image == null or image.is_empty():
		return 0.0
	if image.is_compressed():
		image.decompress()
	var total: float = 0.0
	var count: int = 0
	var w: int = image.get_width()
	var h: int = image.get_height()
	for y: int in range(h / 4, h * 3 / 4, maxi(1, h / 16)):
		for x: int in range(w / 4, w * 3 / 4, maxi(1, w / 16)):
			var pixel: Color = image.get_pixel(x, y)
			if pixel.a > 0.5:
				total += (pixel.r + pixel.g + pixel.b) / 3.0
				count += 1
	return total / count if count > 0 else 0.0
