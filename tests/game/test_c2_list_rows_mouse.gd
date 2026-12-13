# 验收：无（C2 用例按发布配置跑：用 FrameScrollController 的列表补“真实鼠标点行”）
# HD 皮肤、1280×720 与 1920×1080：鼠标经视口点通用表格行、存读档行、海战覆盖菜单行，
# 各自回答该行的值；滚轮翻过一页后点行，回答仍是那一行（不是第一页同位置的行）。
extends HdReleaseTest

var _theme: Theme
var _text: TextService


func before_each() -> void:
	await super.before_each()
	_theme = Theme.new()
	_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	UiSkin.apply(_theme, ArtResolver.new())
	_text = TextService.load_from("res://content/text")


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host._root.theme = _theme
	host.text_service = _text
	return host


func _table() -> TableMenuSpec:
	var table: TableMenuSpec = TableMenuSpec.new()
	table.id = &"fixture.c2.table"
	table.title = TextRef.ui("common.confirm")
	table.cancellable = true
	table.columns = [TextRef.ui("common.confirm")]
	for index: int in 18:
		table.options.append(MenuOption.make(900 + index, TextRef.ui("save.slot", [index + 1])))
		table.cells.append([TextRef.ui("save.slot", [index + 1])])
	return table


func _saves() -> SaveMenuSpec:
	var saves: SaveMenuSpec = SaveMenuSpec.new()
	saves.id = &"fixture.c2.saves"
	saves.title = TextRef.ui("menu.app.load")
	saves.cancellable = true
	for index: int in 18:
		saves.options.append(MenuOption.make(700 + index, TextRef.ui("save.slot", [index + 1])))
		saves.slots.append(SaveSlotStatus.new())
	return saves


## 打开菜单，点 pick 返回的那一行，返回回答值（没回答时 -1）。
func _answer_by_click(menu: MenuSpec, pick: Callable) -> int:
	var host: GameUi = _host()
	var got: Array[int] = []
	var run: Callable = func() -> void:
		var choice: Choice = await host.choose(menu)
		got.append(-1 if choice.cancelled else choice.value)
	run.call()
	await wait_process_frames(8)
	var row: Button = await pick.call(host)
	assert_not_null(row, "%s 找到要点的行" % menu.id)
	if row == null:
		return -1
	await RealInput.move(get_tree(), get_viewport(), row.get_global_rect().get_center())
	assert_true(row.has_focus(), "%s 单纯移动就选中目标行" % menu.id)
	assert_true(got.is_empty())
	assert_true(await click_control(row), "%s 行可见" % menu.id)
	await wait_process_frames(4)
	return got[0] if not got.is_empty() else -1


func test_table_row_click_answers_that_row() -> void:
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await use_size(size)
		var third: Callable = func(host: GameUi) -> Button: return host._table_panel.buttons[2]
		assert_eq(await _answer_by_click(_table(), third), 902, "%s 点第三行" % size)


func test_table_row_after_wheel_page_answers_that_row() -> void:
	var paged: Callable = func(host: GameUi) -> Button:
		var panel: ListPanel = host._table_panel
		await RealInput.wheel(
			get_tree(), get_viewport(), panel.buttons[0].get_global_rect().get_center(), false
		)
		await wait_process_frames(4)
		for button: Button in panel.buttons:
			if panel._row_scroll.get_global_rect().grow(-2).encloses(button.get_global_rect()):
				return button
		return null
	var host_value: int = await _answer_by_click(_table(), paged)
	assert_gt(host_value, 900, "滚轮下翻后点到的是下面的行")


func test_save_row_click_answers_that_slot() -> void:
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		await use_size(size)
		var second: Callable = func(host: GameUi) -> Button: return host._slot_list.buttons[1]
		assert_eq(await _answer_by_click(_saves(), second), 701, "%s 点第二个存档位" % size)


func test_combat_overlay_row_click_selects_command() -> void:
	var overlay: CombatOverlay = CombatOverlay.new()
	add_child_autofree(overlay)
	await wait_process_frames(2)
	var seen: Array = []
	overlay.selected.connect(
		func(action: StringName, value: int) -> void: seen.append([action, value])
	)
	overlay.begin()
	for index: int in 4:
		overlay.add_button("指令 %d" % index, &"command", 10 + index)
	await wait_process_frames(4)
	var point: Vector2 = overlay.buttons[2].get_global_rect().get_center()
	await RealInput.move(get_tree(), get_viewport(), point)
	assert_true(overlay.buttons[2].has_focus())
	assert_true(seen.is_empty())
	assert_true(await click_control(overlay.buttons[2]), "指令行可见")
	assert_eq(seen, [[&"command", 12]], "点哪行回答哪行")
