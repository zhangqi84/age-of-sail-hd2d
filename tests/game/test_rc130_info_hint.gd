# 验收：无（RC-130：海上船舶情报说明栏底部“方向键选择 · Enter确认 · Esc返回”被“返回”按钮压住、只露上半截）
# 表格窗的高度预算要算上滚动区外的菜单列成员（移出的标题、页脚“返回”）：
# 列表（表格＋说明行）不能比滚动区高，否则说明行被裁掉。
extends GutTest

var original_size: Vector2i


func before_each() -> void:
	original_size = get_window().size


func after_each() -> void:
	get_window().size = original_size
	UiScale.configure(1.0, 100)
	await get_tree().process_frame


func _info(rows: int) -> InfoPanelSpec:
	var info: InfoPanelSpec = InfoPanelSpec.new()
	info.id = &"test.ship_info"
	info.title = TextRef.ui("common.confirm")
	info.cancellable = true
	for index: int in rows:
		info.fields.append({"label": TextRef.ui("common.yes"), "value": TextRef.ui("common.no")})
	return info


func test_lifted_title_is_budgeted_so_hint_is_not_clipped() -> void:
	for size: Vector2i in [Vector2i(1282, 686), Vector2i(1920, 1080)]:
		for rows: int in [5, 12]:
			get_window().size = size
			UiScale.configure(1.0, 100, Vector2(size))
			var host: GameUi = GameUi.new()
			add_child_autofree(host)
			host.text_service = TextService.load_from("res://content/text")
			var key: InputEventKey = InputEventKey.new()
			key.keycode = KEY_DOWN
			key.pressed = true
			host._track_device(key)
			host.choose(_info(rows))
			await wait_process_frames(4)
			# 海上的情报窗标题提到滚动区外（同设施标题），表格要给它让出高度。
			UiSkinHd.lift_title(host._title, host._menu_column)
			host._title.show()
			host._layout()
			await wait_process_frames(4)
			var why: String = "%s %d 行" % [size, rows]
			assert_true(host._hint.is_visible_in_tree(), "%s：键盘说明行显示" % why)
			assert_lte(
				host._list.get_combined_minimum_size().y,
				host._scroll.size.y + 0.5,
				"%s：列表比滚动区高，说明行被裁" % why
			)
			var panel: Rect2 = host._panel.get_global_rect().grow(0.5)
			assert_true(panel.encloses(host._hint.get_global_rect()), "%s：说明行在框内" % why)
			host.queue_free()
			await get_tree().process_frame
