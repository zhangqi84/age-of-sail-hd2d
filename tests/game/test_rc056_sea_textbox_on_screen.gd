# 验收：无（RC-056，线 6 RC8 取证 11-12：海上点到开不进去的格子后“找不到通往目的港的航路。”在等确认，提示框却画在屏幕右外）
# 根因：港内第五键（随身物，#1254）出海时隐藏，但仍停在港内版式的右下角；GameHud.occupied_rects 合并命令列时
# 把它也并进来，命令列占用区被撑到大半个屏幕，TextBoxFit 让位后文字框左缘落在 x≈1258（1280×720）。
# 守三处：命令列只并看得见的键；left_edge 只让左侧窄栏；海上 HD 通用版式的文字框整块在画面内。
# 用户 11-12 定海上文字框不避船上移，永远在下方。
# 主导 11-12 要求 1280、1920、2560 三档都断言位置。
extends GutTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440)]

var _hud: GameHud
var _size: Vector2i


func before_each() -> void:
	_size = get_tree().root.size
	GameInputActions.ensure()


func after_each() -> void:
	if is_instance_valid(_hud):
		_hud.free()
	get_tree().root.size = _size
	UiScale.configure(1.0, 100)
	await wait_process_frames(1)


## 按 view 排版：先按港内排一次（第五键排到右下角），再出海，复现读档出海、港内版式留下的位置。
func _sea_hud(view: Vector2i) -> void:
	get_tree().root.size = view
	UiScale.configure(1.0, 100, Vector2(view))
	if is_instance_valid(_hud):
		_hud.free()
	_hud = GameHud.new()
	add_child(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.set_labels(["情报", "人事", "指令", "行动", "随身物"] as Array[String], true, "菜单（Esc）")
	_hud.set_phase(GameFlow.Phase.PORT)
	await wait_process_frames(2)
	_hud.set_phase(GameFlow.Phase.SEA)
	await wait_process_frames(2)


func test_sea_command_column_skips_hidden_port_key() -> void:
	for view: Vector2i in SIZES:
		await _sea_hud(view)
		var hidden: Array[Button] = []
		for button: Button in _hud.command_buttons:
			if not button.visible:
				hidden.append(button)
		assert_gt(hidden.size(), 0, "%s 海上有隐藏的港内命令键（夹具前提）" % view)
		for rect: Rect2 in _hud.occupied_rects():
			for button: Button in hidden:
				assert_false(
					rect.encloses(button.get_global_rect()),
					"%s 占用区 %s 不包含隐藏键 %s" % [view, rect, button.get_global_rect()]
				)
			if rect.position.x < view.x * 0.25:
				assert_lt(rect.end.x, view.x * 0.5, "%s 左侧占用区 %s 不过半屏" % [view, rect])


func test_left_edge_ignores_rects_wider_than_side_column() -> void:
	for view: Vector2i in SIZES:
		var k: float = view.x / 1280.0
		var column: Rect2 = Rect2(Vector2(10, 64) * k, Vector2(134, 240) * k)
		var wide: Rect2 = Rect2(Vector2(17, 70) * k, Vector2(1233, 536) * k)
		var screen: Vector2 = Vector2(view)
		var edge: float = TextBoxFit.left_edge(
			[column, wide] as Array[Rect2], screen, 500 * k, 700 * k
		)
		assert_lt(edge, view.x * 0.5, "%s 过半屏的占用区不是侧栏，不让位" % view)
		edge = TextBoxFit.left_edge([column] as Array[Rect2], screen, 100 * k, 200 * k)
		assert_gt(edge, column.end.x, "%s 左侧窄栏照常让开" % view)


func test_sea_text_box_stays_on_screen() -> void:
	for view: Vector2i in SIZES:
		await _sea_hud(view)
		var box: GameTextBox = GameTextBox.new()
		box.reserved_rects = _hud.occupied_rects
		add_child(box)
		await wait_process_frames(1)
		var text: FormattedText = FormattedText.new()
		text.text = "找不到通往目的港的航路。"
		box._start(text)
		await wait_process_frames(3)
		var rect: Rect2 = box._panel.get_global_rect()
		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(view))
		assert_true(screen.encloses(rect), "%s 文字框 %s 整块在画面内" % [view, rect])
		assert_gt(rect.size.x, view.x * 0.5, "%s 文字框宽度过半屏，看得清" % view)
		box.free()


## 用户 11-12 定“取消上移，永远在下面”：船在画面偏下、与框的默认区域相交时，框也不上移，
## 位置与没有船时相同（底部、左侧命令列与舰队卡右边），整块在画面内。
func test_sea_text_box_stays_at_bottom_over_ship() -> void:
	for view: Vector2i in SIZES:
		await _sea_hud(view)
		var free_rect: Rect2 = await _box_rect(Rect2())
		var ship: Rect2 = Rect2(free_rect.get_center() - Vector2(32, 32), Vector2(64, 64))
		var rect: Rect2 = await _box_rect(ship)
		assert_true(rect.intersects(ship), "%s 船在框的默认区域里（夹具前提）" % view)
		assert_eq(rect, free_rect, "%s 有船时框位置不变" % view)
		assert_gt(rect.position.y, view.y * 0.5, "%s 框在下半屏 %s" % [view, rect])
		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(view))
		assert_true(screen.encloses(rect), "%s 文字框 %s 整块在画面内" % [view, rect])
		for reserved: Rect2 in _hud.occupied_rects():
			if reserved.position.x < view.x * 0.25 and reserved.end.x <= view.x * 0.5:
				if reserved.end.y > rect.position.y and reserved.position.y < rect.end.y:
					assert_gte(rect.position.x, reserved.end.x, "%s 框在左侧栏 %s 右边" % [view, reserved])


## 海上 HD 通用版式下排一页“找不到航路”，返回框的屏幕矩形；ship 为船的保护区。
func _box_rect(ship: Rect2) -> Rect2:
	var box: GameTextBox = GameTextBox.new()
	box.reserved_rects = _hud.occupied_rects
	add_child(box)
	await wait_process_frames(1)
	box.set_avoid_rect(ship)
	var text: FormattedText = FormattedText.new()
	text.text = "找不到通往目的港的航路。"
	box._start(text)
	await wait_process_frames(3)
	var rect: Rect2 = box._panel.get_global_rect()
	box.free()
	return rect


## 盘点 11-21（海上 22）：重排时框位置还是上一轮让开后的 x（甚至更右），也按整宽框重算，
## 右沿不出屏，续页 ▼ 看得见；结果与第一次排版相同。
func test_relayout_from_shifted_position_keeps_box_on_screen() -> void:
	for view: Vector2i in SIZES:
		await _sea_hud(view)
		var box: GameTextBox = GameTextBox.new()
		box.reserved_rects = _hud.occupied_rects
		add_child(box)
		await wait_process_frames(1)
		var text: FormattedText = FormattedText.new()
		text.text = "船长，暴风雨来了。舵已经不管用了。"
		box._start(text)
		await wait_process_frames(3)
		var first: Rect2 = box._panel.get_global_rect()
		box._panel.position.x = first.position.x + 57.0
		box._layout()
		var again: Rect2 = box._panel.get_global_rect()
		var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(view))
		assert_true(screen.encloses(again), "%s 重排后文字框 %s 整块在画面内" % [view, again])
		assert_eq(again, first, "%s 重排结果与首次相同" % view)
		box.free()
