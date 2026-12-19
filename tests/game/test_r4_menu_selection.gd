# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# #265 完整评审：全菜单采用用户审定 A，选中文字保持深墨，禁用项保持灰。
extends GutTest

var _window_size: Vector2i


func before_each() -> void:
	_window_size = get_window().size
	get_window().size = Vector2i(1280, 720)


func after_each() -> void:
	get_window().size = _window_size
	await get_tree().process_frame


class DrawSpy:
	extends MenuSelectionStyle
	var draws: int = 0
	var frame_areas: Array[Rect2] = []
	var arrow_areas: Array[Rect2] = []
	var owners: Array[CanvasItem] = []
	var state: StringName
	var batches: Array[Dictionary] = []

	func _draw(canvas: RID, area: Rect2) -> void:
		draws += 1
		owners.append(get_current_item_drawn())
		var first_frame: int = frame_areas.size()
		var first_arrow: int = arrow_areas.size()
		super._draw(canvas, area)
		# 一次真实StyleBox._draw就是一次绘制事务。headless可在同一process帧
		# 重建CanvasItem多次，process计数不是渲染提交的唯一编号。
		batches.append(
			{
				"process_frame": Engine.get_process_frames(),
				"frames": frame_areas.slice(first_frame),
				"arrows": arrow_areas.slice(first_arrow)
			}
		)

	# 记录真正提交给九宫格/箭头的矩形，仍提交原生绘制，不只检查 theme 资源。
	func _draw_frame(canvas: RID, area: Rect2) -> void:
		frame_areas.append(area)
		frame.draw(canvas, area)

	func _draw_arrow(canvas: RID, area: Rect2) -> void:
		arrow_areas.append(area)
		arrow.draw_rect(canvas, area, false)


func _observe_selection(button: Button) -> Array[DrawSpy]:
	var spies: Array[DrawSpy] = []
	for state: StringName in [&"normal", &"focus", &"hover", &"pressed", &"hover_pressed"]:
		var original: StyleBox = button.get_theme_stylebox(state)
		if original is StyleBoxEmpty:
			assert_ne(state, &"focus", "PR306纯文字非focus，只有focus绘正式A框")
			continue
		var spy: DrawSpy = DrawSpy.new()
		spy.state = state
		if original is MenuSelectionStyle:
			var selected: MenuSelectionStyle = original as MenuSelectionStyle
			spy.frame = selected.frame
			spy.arrow = selected.arrow
			spy.arrow_size = selected.arrow_size
			spy.visual_height = selected.visual_height
			spy.arrow_inside = selected.arrow_inside
			spy.arrow_inset = selected.arrow_inset
			spy.frame_inset = selected.frame_inset
			# 保留生产样式的状态策略，观测点不替代真正的绘制判断。
			spy.suppress_when_focused = selected.suppress_when_focused
		else:
			spy.frame = original as StyleBoxTexture
		assert_not_null(spy.frame, "必须观测已就绪的正式九宫格: " + String(state))
		button.add_theme_stylebox_override(state, spy)
		spies.append(spy)
	return spies


func _assert_single_selection_draw(button: Button, spies: Array[DrawSpy]) -> void:
	for spy: DrawSpy in spies:
		spy.frame_areas.clear()
		spy.arrow_areas.clear()
		spy.owners.clear()
		spy.batches.clear()
	# 手动notification没有当前CanvasItem，不能用于验证依赖owner的生产策略。
	button.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	var frames: Array[Rect2] = []
	var arrows: Array[Rect2] = []
	var focus_draws: int = 0
	for spy: DrawSpy in spies:
		for owner: CanvasItem in spy.owners:
			assert_same(owner, button, "绘制时必须处于真实Button的绘制上下文")
		frames.append_array(spy.frame_areas)
		arrows.append_array(spy.arrow_areas)
		for batch: Dictionary in spy.batches:
			var expected: int = 1 if spy.state == &"focus" else 0
			var drawn_frames: Array = batch.frames
			var drawn_arrows: Array = batch.arrows
			assert_eq(drawn_frames.size(), expected, "每次真实绘制仅focus提交一层A框")
			assert_eq(drawn_arrows.size(), expected, "每次真实绘制仅focus提交一个箭头")
			if spy.state == &"focus":
				focus_draws += 1
	assert_gt(focus_draws, 0, "必须实际观察到focus绘制，不能以未重绘通过")
	assert_eq(frames.size(), focus_draws)
	assert_eq(arrows.size(), focus_draws)
	var button_area: Rect2 = Rect2(Vector2.ZERO, button.size)
	var selected: MenuSelectionStyle = button.get_theme_stylebox(&"focus") as MenuSelectionStyle
	var visual_area: Rect2 = button_area
	if selected != null and selected.visual_height > 0.0:
		visual_area.position.y += maxf(0.0, button.size.y - selected.visual_height) * 0.5
		visual_area.size.y = minf(button.size.y, selected.visual_height)
	for frame_area: Rect2 in frames:
		assert_eq(frame_area, visual_area, "通用按钮整格，设施按#290在热区居中绘34px可视框")
	for arrow_area: Rect2 in arrows:
		assert_false(button_area.intersects(arrow_area), "箭头必须完整位于按钮框左侧")
		assert_lte(arrow_area.end.x, button_area.position.x)


func test_native_button_draw_reaches_selection_renderer() -> void:
	var button: Button = Button.new()
	button.text = "选中"
	button.size = Vector2(300, 80)
	var style: DrawSpy = DrawSpy.new(UiSkin.box(ArtResolver.new(), &"hd2d.select.bar"))
	button.add_theme_stylebox_override("normal", style)
	add_child_autofree(button)
	await get_tree().process_frame
	# 走引擎Button通知→StyleBox.draw虚派发；不直接调用脚本_draw伪造绘制通过。
	button.notification(CanvasItem.NOTIFICATION_DRAW)
	assert_gt(style.draws, 0, "必须进入自定义绘制，不能被StyleBoxFlat原生draw绕过")


func _ask(host: GameUi, menu: MenuSpec) -> void:
	await host.choose(menu)


func _assert_button(button: Button) -> void:
	assert_true(button.get_theme_stylebox("focus") is MenuSelectionStyle)
	assert_eq(button.get_theme_color("font_focus_color"), Color("3b2416"))


func _assert_plain_row(button: Button) -> void:
	var selected: MenuSelectionStyle = button.get_theme_stylebox("focus") as MenuSelectionStyle
	assert_not_null(selected)
	if selected == null:
		return
	assert_not_null(selected.frame, "焦点保留正式A框")
	assert_not_null(selected.arrow, "焦点保留正式左箭头")
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		var plain: StyleBox = button.get_theme_stylebox(state)
		assert_true(plain is StyleBoxEmpty, "整行非focus纯文字：" + String(state))
		for side: int in 4:
			assert_eq(plain.get_content_margin(side), selected.get_content_margin(side))
	assert_eq(button.get_theme_color("font_disabled_color"), Color("9a8a6a"))
	# RC-026：HD 下悬停、按下框是空的，字色跟焦点走：有焦点（画选中条）用焦点色，否则标题金。
	var ink: Color = button.get_theme_color("font_color")
	if button.has_focus():
		ink = button.get_theme_color("font_focus_color")
	elif ink.a > 0.0:
		ink = UiSkinHd.TITLE
	for state: StringName in [
		&"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color"
	]:
		assert_eq(button.get_theme_color(state), ink, "悬停、按下字色跟焦点：" + state)
	var hit: Rect2 = button.get_meta("facility_hit_rect", button.get_global_rect())
	assert_gte(hit.size.x, 44.0 * UiScale.device_factor)
	assert_gte(hit.size.y, 44.0 * UiScale.device_factor)


func _arrow_bounds(button: Button) -> Rect2:
	# 独立按审定几何给出期望区域，实际绘制矩形由前面的原生绘制回归单独核验。
	return Rect2(
		button.global_position + Vector2(-UiScale.px(20), (button.size.y - UiScale.px(16)) * 0.5),
		UiScale.size(16, 16)
	)


func _assert_table_mechanisms(panel: ListPanel, host: GameUi) -> void:
	assert_same(panel._previous, panel._frame_scroll.up)
	assert_same(panel._next, panel._frame_scroll.down)
	var safe: Rect2 = DisplayLayout.safe_rect(host.get_viewport().get_visible_rect().size)
	for hint: FacilityScrollHint in [panel._frame_scroll.up, panel._frame_scroll.down]:
		assert_true(hint.is_visible_in_tree())
		assert_eq(hint.focus_mode, Control.FOCUS_NONE, "边框机关不绘制整行焦点箭头")
		assert_true(hint.get_theme_stylebox(&"focus") is StyleBoxEmpty)
		for picture: TextureRect in [hint._slot, hint._clasp]:
			assert_not_null(picture.texture, "检查实际机关贴图，不能用虚构的选中箭头区域")
			var rect: Rect2 = picture.get_global_rect()
			assert_true(host._panel.get_global_rect().grow(0.05).encloses(rect))
			assert_true(safe.grow(0.05).encloses(rect), "机关贴图完整在安全区内")
			for text_area: Control in [host._title, panel._header, panel._detail]:
				assert_false(rect.intersects(text_area.get_global_rect()), "机关不能遮挡标题、表头或详情")


func _assert_arrow_gutter(button: Button, boundary: Control) -> void:
	var arrow: Rect2 = _arrow_bounds(button)
	assert_true(boundary.get_global_rect().grow(0.05).encloses(arrow), "框外箭头必须位于真实可视区内")
	var ancestor: Node = button
	while ancestor is Control:
		var control: Control = ancestor as Control
		if control.clip_contents:
			assert_true(
				control.get_global_rect().grow(0.05).encloses(arrow),
				"框外箭头不能被自身或任一祖先裁掉: " + control.get_class()
			)
		ancestor = ancestor.get_parent()


func test_scroll_skin_parts_are_replaceable_and_default_keeps_current_visual() -> void:
	var theme: Theme = Theme.new()
	var track: StyleBoxFlat = StyleBoxFlat.new()
	var grabber: StyleBoxFlat = StyleBoxFlat.new()
	theme.set_stylebox("scroll", "VScrollBar", track)
	UiSkin.apply_scroll_parts(theme)
	assert_same(theme.get_stylebox("scroll", "VScrollBar"), track)
	assert_false(theme.has_stylebox("grabber", "VScrollBar"))
	var up: GradientTexture2D = GradientTexture2D.new()
	var down: GradientTexture2D = GradientTexture2D.new()
	UiSkin.apply_scroll_parts(theme, track, grabber, up, down)
	var root: Control = Control.new()
	root.theme = theme
	add_child_autofree(root)
	var bar: VScrollBar = VScrollBar.new()
	root.add_child(bar)
	assert_same(bar.get_theme_stylebox("grabber"), grabber)
	assert_same(bar.get_theme_icon("decrement"), up)
	assert_same(bar.get_theme_icon("increment"), down)


func _luminance(color: Color) -> float:
	var linear: Color = color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b


## RC-026（线 4 评审）：灰项取得焦点、被鼠标悬停时，Godot 仍按 DRAW_DISABLED 绘制，字色只取 font_disabled_color，
## 所以灰项不需要另外覆盖悬停、焦点色；设施里灰项的禁用色为 HD 禁用灰。
func test_disabled_row_draws_disabled_when_focused_or_hovered() -> void:
	var button: Button = Button.new()
	button.text = "投资"
	button.disabled = true
	button.focus_mode = Control.FOCUS_ALL
	button.size = Vector2(200, 48)
	add_child_autofree(button)
	button.add_theme_color_override(&"font_disabled_color", UiSkin.disabled_ink())
	button.grab_focus()
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = button.get_global_rect().get_center()
	motion.global_position = motion.position
	button.get_viewport().push_input(motion, true)
	await get_tree().process_frame
	assert_true(button.has_focus(), "灰项取得焦点")
	assert_eq(button.get_draw_mode(), BaseButton.DRAW_DISABLED, "焦点、悬停下仍按禁用态绘制")
	assert_eq(button.get_theme_color(&"font_disabled_color"), UiSkinHd.DISABLED)


## 反馈第 2 批（#3a）：程序绘制的点选三角升级为实心高亮立体棱面，对比度显著且经原生 Button 重绘无误。
func test_beveled_triangle_draws_cleanly_via_native_button_and_sea_views() -> void:
	var button: Button = Button.new()
	button.text = "停泊"
	button.size = Vector2(220, 56)
	var style: MenuSelectionStyle = MenuSelectionStyle.new()
	style.triangle_fill = Color("ffdf5d")
	style.triangle_edge = Color("6e3f12")
	style.arrow_size = Vector2(18, 24)
	style.arrow_inside = true
	style.arrow_inset = 10.0
	button.add_theme_stylebox_override(&"normal", style)
	button.add_theme_stylebox_override(&"focus", style)
	add_child_autofree(button)
	button.grab_focus()
	button.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(button.has_focus(), "原生按钮带立体高亮三角正常完成重绘")
	assert_gt(
		_luminance(SeaEncounterView.CARET_FILL),
		_luminance(SeaEncounterView.CARET_EDGE) * 4.0,
		"海上遭遇立体三角高对比度"
	)
	assert_gte(SeaLandingView.CARET_SIZE.x, 18.0, "登陆选单立体三角尺寸醒目")
	assert_gte(SeaWaterTable.CARET_SIZE.x, 16.0, "淡水表立体三角尺寸醒目")
