# 验收：无（RC-117：威尼斯酒馆根菜单滚动后，鼠标点看得见的“饮酒叙话”进了“水手解雇”，回来后点“与航海者闲聊”却高亮上一行）
# 真实宿主、鼠标经视口真实点击。①酒馆根菜单（六项命令加“离开”）：设施版式按窗口等比缩放、界面倍率不放大设施区，
# 桌面各尺寸与倍率、高密度下六项都整行露出（RC26 第 02 批实测同此），逐行点击回答的就是那一行；
# 每次回答后重开菜单、指针不动再点另一行，回答仍是新点的行，不是上一次悬停的行。
# ②同一滚动控制器下真会滚动的设施子菜单（十二项）：滚轮或下沿铆扣翻过之后，点每条整行露出的行，回答的都是看得见的那一行。
extends HdReleaseTest

## 酒馆根菜单命令（core/app/facility_menu_flow.gd 的 COMMANDS[&"pub"]）。
const COMMANDS: Array[StringName] = [
	&"recruit_crew", &"dismiss_crew", &"treat", &"meet", &"waitress", &"gamble"
]
## 窗口、界面倍率、设备密度。
const CASES: Array = [
	[Vector2i(1280, 720), 100, 1.0],
	[Vector2i(1280, 720), 150, 1.0],
	[Vector2i(1920, 1080), 125, 1.0],
	[Vector2i(1280, 720), 150, 2.0],
]
## 子菜单行数：设施子菜单区放不下，必须滚动。
const LONG_ROWS: int = 12

var _theme: Theme
var _text: TextService


func before_each() -> void:
	await super.before_each()
	_text = TextService.load_from("res://content/text")


func _host(pixels: Vector2i, percent: int, density: float) -> GameUi:
	get_window().size = pixels
	UiScale.configure(density, percent, Vector2(pixels))
	await wait_process_frames(2)
	_theme = Theme.new()
	_theme.default_font = FontResolver.new().resolve(&"zh_Hans")
	_theme.default_font_size = UiScale.font_size(24)
	UiSkin.apply(_theme, ArtResolver.new())
	var host: GameUi = GameUi.new()
	add_child_autofree(host)
	host._root.theme = _theme
	host.text_service = _text
	host.facility_view.open_facility(ArtResolver.new(), &"pub", 0, "威尼斯", "酒馆", "", 1)
	return host


func _root_menu() -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"facility.pub")
	for index: int in COMMANDS.size():
		menu.options.append(
			MenuOption.make(index, TextRef.ui("facility.pub.%s" % COMMANDS[index]), true)
		)
	return menu


func _long_menu() -> MenuSpec:
	var menu: MenuSpec = MenuSpec.make(&"facility.pub.fixture_rc117")
	for index: int in LONG_ROWS:
		menu.options.append(MenuOption.make(index, TextRef.ui("save.slot", [index + 1]), true))
	return menu


## 打开菜单（同流程每轮重建），回答追加到 got。
func _open(host: GameUi, got: Array[int], menu: MenuSpec) -> void:
	var run: Callable = func() -> void:
		var choice: Choice = await host.choose(menu)
		got.append(-1 if choice.cancelled else choice.value)
	run.call()
	await wait_process_frames(10)


## 整行露出在可视区里的命令行（行号即回答值）。
func _shown(host: GameUi) -> Array[int]:
	var shown: Array[int] = []
	var clip: Rect2 = host._scroll.get_global_rect().grow(0.5)
	for index: int in host._buttons.size():
		var button: Button = host._buttons[index]
		if button.is_visible_in_tree() and clip.encloses(button.get_global_rect()):
			shown.append(index)
	return shown


## 翻过一页：先试滚轮，滚不动再点下沿铆扣。
func _scroll_down(host: GameUi) -> void:
	var before: int = host._scroll.scroll_vertical
	await RealInput.wheel(
		get_tree(), get_viewport(), host._scroll.get_global_rect().get_center(), false
	)
	await wait_process_frames(4)
	if host._scroll.scroll_vertical == before and host._rivet_down.is_visible_in_tree():
		await click_control(host._rivet_down)
		await wait_process_frames(4)


## 点 row 行（须整行露出），断言回答就是这一行。
func _click_row(host: GameUi, got: Array[int], row: int, tag: String) -> void:
	var shown: Array[int] = _shown(host)
	assert_has(shown, row, "%s：第 %d 行整行露出 %s" % [tag, row, shown])
	var count: int = got.size()
	assert_true(await click_control(host._buttons[row]), "%s：第 %d 行看得见" % [tag, row])
	await wait_process_frames(4)
	assert_eq(got.size(), count + 1, "%s：点第 %d 行有回答" % [tag, row])
	if got.size() > count:
		assert_eq(got[count], row, "%s：点第 %d 行回答的就是这一行 %s" % [tag, row, shown])


func _close(host: GameUi) -> void:
	host.release_for_quit()
	host.queue_free()
	await wait_process_frames(2)


func test_pub_root_rows_all_shown_and_click_answers_that_row() -> void:
	for case: Array in CASES:
		var pixels: Vector2i = case[0]
		var percent: int = case[1]
		var density: float = case[2]
		var tag: String = "%dx%d %d%% 密度 %.1f" % [pixels.x, pixels.y, percent, density]
		var host: GameUi = await _host(pixels, percent, density)
		var got: Array[int] = []
		await _open(host, got, _root_menu())
		assert_eq(_shown(host).size(), COMMANDS.size(), "%s：六项命令整行露出、不用滚动" % tag)
		# 从下往上逐行点；每次回答后重开菜单，指针停在上次点的行上不动。
		for row: int in range(COMMANDS.size() - 1, -1, -1):
			if row < COMMANDS.size() - 1:
				await _open(host, got, _root_menu())
			await _click_row(host, got, row, tag)
		await _close(host)


func test_scrolled_facility_submenu_click_answers_visible_row() -> void:
	for case: Array in CASES:
		var pixels: Vector2i = case[0]
		var percent: int = case[1]
		var density: float = case[2]
		var tag: String = "%dx%d %d%% 密度 %.1f 子菜单" % [pixels.x, pixels.y, percent, density]
		var host: GameUi = await _host(pixels, percent, density)
		var got: Array[int] = []
		await _open(host, got, _long_menu())
		assert_lt(_shown(host).size(), LONG_ROWS, "%s：十二项放不下" % tag)
		# 每轮：重开菜单、翻过一页、点露出的最后一行与第一行（滚动后才露出的行）。
		var clicked: int = 0
		for pick: int in 2:
			if clicked > 0:
				await _open(host, got, _long_menu())
			await _scroll_down(host)
			assert_gt(host._scroll.scroll_vertical, 0, "%s：列表真的滚动了" % tag)
			var shown: Array[int] = _shown(host)
			if shown.is_empty():
				continue
			var row: int = shown[-1] if pick == 0 else shown[0]
			assert_gt(row, 0, "%s：点的是滚动后才在这个位置的行" % tag)
			await _click_row(host, got, row, tag)
			clicked += 1
		assert_eq(clicked, 2, "%s：滚动后点过两次" % tag)
		await _close(host)


func test_pub_hover_moves_selection_and_keyboard_confirms_same_row() -> void:
	var host: GameUi = await _host(Vector2i(1280, 720), 100, 1.0)
	var got: Array[int] = []
	await _open(host, got, _root_menu())
	var sounds: Array[StringName] = []
	host.ui_sound.connect(func(sound: StringName) -> void: sounds.append(sound))
	for button: Button in [host._buttons[2], host._facility_back, host._buttons[4]]:
		await RealInput.move(get_tree(), get_viewport(), button.get_global_rect().get_center())
		assert_true(button.has_focus(), "选中条跟着鼠标到 " + button.text)
		assert_true(got.is_empty(), "悬停不执行命令")
	assert_eq(sounds.count(&"cursor"), 2, "两次移入命令行各响一次")
	var point: Vector2 = host._buttons[4].get_global_rect().get_center()
	var up: InputEventKey = InputEventKey.new()
	up.keycode = KEY_UP
	up.pressed = true
	get_viewport().push_input(up)
	await RealInput.move(get_tree(), get_viewport(), point + Vector2(2, 0))
	assert_true(host._buttons[3].has_focus(), "轻微抖动不抢回键盘焦点")
	await RealInput.move(get_tree(), get_viewport(), point + Vector2(12, 0))
	assert_true(host._buttons[4].has_focus(), "行内恢复移动后重新选中")
	var confirm: InputEventKey = InputEventKey.new()
	confirm.keycode = KEY_ENTER
	confirm.pressed = true
	get_viewport().push_input(confirm)
	await wait_process_frames(2)
	assert_eq(got, [4] as Array[int])
	await _close(host)
