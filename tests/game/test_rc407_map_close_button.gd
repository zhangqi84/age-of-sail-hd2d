# 验收：无（RC-407：海港地图右上角关闭钮要有悬停、按下态，点它走按钮自己的 pressed）
# 面板的 _input 打开期间吞掉全部输入，原先连指到 × 上的鼠标移动与点击也吞了：× 没有悬停、按下态，
# 点它其实是“任意点击关闭”在按下那一刻收的。现在指到 × 上的鼠标事件放给按钮；
# “任意点击关闭”和 250 毫秒防误触照旧，防误触期内点 × 不响应。
extends HdReleaseTest

var _panel: MapPanel
var _pressed: int = 0


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()
	_pressed = 0
	_panel = MapPanel.new()
	_panel.time_scale = 0.0
	_panel.art = ArtResolver.new()
	add_child_autofree(_panel)
	_panel.title = "海港地图"
	var map: CityMapDef = CityMapDef.new()
	map.width = 4
	map.height = 4
	map.tiles.assign([0, 1, 2, 3, 16, 17, 18, 19, 0, 0, 0, 0, 999, 0, 0, 0])
	map.collision_meta.assign([0, 1, 2, 3])
	var tiles: Image = Image.create_empty(256, 240, false, Image.FORMAT_RGBA8)
	_panel.open_city(map, tiles, Vector2i(2, 2), [] as Array[Dictionary])
	_panel._close_button.pressed.connect(func() -> void: _pressed += 1)
	await wait_process_frames(2)


func after_each() -> void:
	await super.after_each()


func _spot() -> Vector2:
	return _panel._close_button.get_global_rect().get_center()


func _button(down: bool, at: Vector2) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = down
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.position = at
	event.global_position = at
	get_viewport().push_input(event)
	await wait_process_frames(1)


func test_close_button_hovers_presses_and_closes_on_release() -> void:
	_panel._accept_at = 0
	var button: Button = _panel._close_button
	assert_true(button.visible, "右上角关闭钮")
	var top: Control = await RealInput.hovered(get_tree(), get_viewport(), _spot())
	assert_eq(top, button, "指针下最上面是关闭钮")
	assert_true(button.is_hovered(), "指上去有悬停态")
	assert_eq(button.get_draw_mode(), BaseButton.DRAW_HOVER, "按悬停样式画")
	await _button(true, _spot())
	assert_true(_panel.is_open(), "按下那一刻不收（不走“任意点击关闭”）")
	assert_eq(button.get_draw_mode(), BaseButton.DRAW_PRESSED, "按住有按下态")
	await _button(false, _spot())
	await wait_process_frames(1)
	assert_eq(_pressed, 1, "松开时走按钮自己的 pressed")
	assert_false(_panel.is_open(), "点关闭钮收起")


func test_close_button_hover_works_but_click_ignored_while_guarded() -> void:
	_panel._accept_at = Time.get_ticks_msec() + 600000
	var button: Button = _panel._close_button
	await RealInput.click(get_tree(), get_viewport(), _spot())
	assert_true(button.is_hovered(), "防误触期内照样有悬停态")
	assert_eq(_pressed, 0, "防误触期内点关闭钮不响应")
	assert_true(_panel.is_open(), "面板还开着")


func test_click_elsewhere_still_closes_on_press() -> void:
	var blank: Vector2 = Vector2(24, 24)
	assert_false(_panel._close_button.get_global_rect().has_point(blank))
	_panel._accept_at = Time.get_ticks_msec() + 600000
	await RealInput.click(get_tree(), get_viewport(), blank)
	assert_true(_panel.is_open(), "防误触期内任意点击不收")
	_panel._accept_at = 0
	await RealInput.move(get_tree(), get_viewport(), blank)
	assert_true(_panel.is_open(), "只移动指针不收")
	await _button(true, blank)
	assert_false(_panel.is_open(), "任意点击照旧在按下时收起")
	assert_eq(_pressed, 0, "不是关闭钮收的")


func test_keys_still_close_with_pointer_on_close_button() -> void:
	_panel._accept_at = 0
	await RealInput.move(get_tree(), get_viewport(), _spot())
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	get_viewport().push_input(key)
	await wait_process_frames(1)
	assert_false(_panel.is_open(), "指针停在关闭钮上时按键照样关")


## 关闭钮在纸边与地图之间的右侧留白里：可见细框正方、两侧留白相等、与地图顶边齐平；点击热区比框大、
## 横向铺满留白，不盖地图、不出纸框；常态没有框，悬停才出。
func test_close_button_box_centered_in_margin_with_larger_hot_area() -> void:
	for size: Vector2i in [Vector2i(1920, 1080), Vector2i(1280, 720)]:
		await use_size(size)
		_panel._apply_skin()
		_panel._layout()
		await wait_process_frames(2)
		var hot: Rect2 = _panel._close_button.get_global_rect()
		var box: Rect2 = _panel._close_box.get_global_rect()
		var map: Rect2 = _panel._map.get_global_rect()
		var frame: Rect2 = _panel._frame.get_global_rect()
		assert_false(hot.intersects(map), "%s 热区不盖地图底图" % size)
		assert_true(frame.encloses(hot), "%s 热区在纸框里" % size)
		assert_true(hot.encloses(box), "%s 热区不小于可见框" % size)
		assert_gte(hot.size.x, 32.0, "%s 热区够宽" % size)
		assert_gte(hot.size.y, 32.0, "%s 热区够高" % size)
		assert_almost_eq(hot.size.x, frame.end.x - map.end.x, 0.01, "%s 热区横向铺满留白" % size)
		assert_almost_eq(box.size.x, box.size.y, 0.01, "%s 框正方" % size)
		var left: float = box.position.x - map.end.x
		var inner: float = frame.end.x - roundf(hot.size.x * MapPanel.CLOSE_BORDER)
		var right: float = inner - box.end.x
		assert_gte(right, 2.0, "%s 框右边线不贴纸框内线" % size)
		assert_almost_eq(left, right, 1.0, "%s 两侧留白相等（左 %.1f 右 %.1f）" % [size, left, right])
		assert_almost_eq(box.position.y, map.position.y, 1.0, "%s 框顶与地图顶边齐平" % size)
		var mark: Rect2 = _panel._close_mark.get_global_rect()
		assert_almost_eq(mark.get_center().x, box.get_center().x, 1.0, "%s × 在框心（横）" % size)
		assert_almost_eq(mark.get_center().y, box.get_center().y, 1.0, "%s × 在框心（竖）" % size)
	_panel._accept_at = 0
	var normal: StyleBox = _panel._close_box.get_theme_stylebox(&"panel")
	assert_true(normal is StyleBoxEmpty, "常态只见 ×，没有框")
	await RealInput.move(
		get_tree(), get_viewport(), _panel._close_box.get_global_rect().get_center()
	)
	var hover: StyleBox = _panel._close_box.get_theme_stylebox(&"panel")
	assert_true(hover is StyleBoxTexture, "悬停出细框")
	var edge: Vector2 = _panel._close_button.get_global_rect().end - Vector2(2, 2)
	await RealInput.click(get_tree(), get_viewport(), edge)
	assert_eq(_pressed, 1, "点在框外的热区里也算点中关闭钮")
