# 验收：无（门槛② 鼠标通关补测：原生 C9 多行菜单点选、非 A 级事件不给跳过，鼠标与键盘跳过同结果）
# 接 #1569（test_story_mouse_click）：那边覆盖 choose 选择肢、E9 是／否、A 级跳过钮与右键跳过。
# 这里补三条：C9 多行菜单用鼠标点第 2 项（写入、事件继续、菜单收起后焦点不留在已释放的行上）；
# 非 A 级事件不显示跳过钮、右键不跳过；A 级事件鼠标点跳过与键盘 app_cancel 跳过结果一致。
extends UiWalkTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
## 原版 SNR1 的 C9 三行菜单（接受／捐款／拒绝），按换行拆成三项，值为行号。
const C9_TEXT: String = "dos-zh:SNR1.MES:byte:00002048"
## C9 之后的赋值：事件确实往下走了才会写。
const AFTER_VALUE: int = 77
const SAMPLE_ENTRY: String = "dos-zh:SNR1.DAT:event:00000032"
## 没有演出描述的入口：导演按 B 级处理，不可跳过。
const PLAIN_ENTRY: String = "test:gate_story_plain"
const T_JOAO: String = "dos-zh:SNR1.MES:byte:0000162A"
const T_MISSION: String = "dos-zh:SNR1.MES:byte:00001962"
const T_LAST: String = "dos-zh:SNR1.MES:byte:00001AB8"
## 样例事件的 C7 等待页数。
const PAGES: int = 3

var _done: bool = false
var _result: FlowResult
var _waits: int = 0


func _resize(window: Vector2i) -> void:
	get_window().size = window
	for frame: int in 6:
		await get_tree().process_frame


func _vars() -> StoryVars:
	return StoryVars.new(session.ctx.state.story, "personal")


func _run(nodes: Dictionary, entry_id: String) -> void:
	_done = false
	_result = null
	var runner: EventRunner = EventRunner.new()
	# C9 要按换行拆菜单项，需要文本服务；与正式剧情服务同用界面的那份。
	runner.text_service = main.ui.text_service
	_result = await runner.run(
		session.ctx,
		{"nodes": nodes},
		{"id": entry_id, "scope": "personal", "start": "n0", "chapter": 0, "section": 0}
	)
	_done = true


func _until_done() -> void:
	for frame: int in 120:
		if _done:
			return
		await get_tree().process_frame


func _c9_nodes() -> Dictionary:
	return {
		"n0":
		{
			"op": "native",
			"command": "c9",
			"args": {"text_id": C9_TEXT, "destination": {"kind": "variable", "name": "answer"}},
			"successors": ["n1"]
		},
		"n1":
		{
			"op": "assign",
			"target": {"kind": "variable", "name": "after"},
			"value": {"kind": "literal", "value": AFTER_VALUE},
			"successors": []
		}
	}


func test_c9_menu_click_second_line() -> void:
	if not ready_to_walk():
		return
	for window: Vector2i in SIZES:
		await _resize(window)
		var note: String = "%s C9" % window
		_vars().write("answer", 0)
		_vars().write("after", 0)
		_run(_c9_nodes(), "test:gate_story_c9")
		var ui: GameUi = main.ui
		var choice: HdChoiceView = A3Screens.of(ui).choice
		var buttons: Array[Button] = []
		for frame: int in 60:
			await get_tree().process_frame
			buttons = choice.rows() if choice.visible else ui._buttons
			if ui.active and buttons.size() >= 2:
				break
		var shown: Array[Button] = []
		for button: Button in buttons:
			if button.is_visible_in_tree():
				shown.append(button)
		assert_true(shown.size() >= 2, "%s：多行菜单至少两项，实得 %d" % [note, shown.size()])
		if shown.size() < 2:
			ui.submit(Choice.cancel())
			await _until_done()
			continue
		var target: Button = shown[1]
		assert_true(await RealInput.click_control(get_tree(), target), note)
		await _until_done()
		assert_true(_done, "%s：点后事件结束" % note)
		assert_eq(_result.kind, FlowResult.Kind.OK, note)
		var answer: int = _vars().read("answer")
		assert_eq(answer, 1, "%s：写入第 2 行（值 1）" % note)
		var after: int = _vars().read("after")
		assert_eq(after, AFTER_VALUE, "%s：选完后事件继续往下执行" % note)
		# 线 3：菜单收起不残留，焦点不停在已释放或已隐藏的行上。
		for frame: int in 3:
			await get_tree().process_frame
		assert_false(ui.active, "%s：菜单已收起" % note)
		for button: Button in shown:
			assert_false(
				is_instance_valid(button) and button.is_visible_in_tree(), "%s：旧行不再可见" % note
			)
		var focus: Control = get_viewport().gui_get_focus_owner()
		assert_true(focus == null or not shown.has(focus), "%s：焦点不停在菜单旧行上：%s" % [note, focus])


func _sample_nodes() -> Dictionary:
	var steps: Array = [
		["c0", {"presentation": 2}],
		["cc", {"value": 0}],
		["c8", {"text_id": T_JOAO}],
		["c7", {}],
		["c0", {"presentation": 1}],
		["c8", {"text_id": T_MISSION}],
		["c7", {}],
		["c8", {"text_id": T_LAST}],
		["c7", {}],
	]
	var nodes: Dictionary = {}
	for index: int in steps.size():
		var step: Array = steps[index]
		var successors: Array = [] if index + 1 == steps.size() else ["n%d" % (index + 1)]
		nodes["n%d" % index] = {
			"op": "native", "command": step[0], "args": step[1], "successors": successors
		}
	return nodes


## 跑样例事件；第一次等确认时调 first，其余页正常点过。返回导演时间线。
func _drive(window: Vector2i, entry_id: String, first: Callable) -> Array:
	var overlay: StoryOverlay = main.story.presenter as StoryOverlay
	_waits = 0
	_run(_sample_nodes(), entry_id)
	for frame: int in 300:
		if _done:
			break
		await get_tree().process_frame
		if overlay._waiting and main.text_box.active:
			main.text_box.tick(0.0)
			_waits += 1
			if _waits == 1:
				await first.call(overlay)
			if overlay._waiting and main.text_box.active:
				main.text_box.advance()
				await get_tree().process_frame
	assert_true(_done, "%s %s：事件结束" % [window, entry_id])
	return main.story.timeline.duplicate()


func test_plain_event_has_no_skip() -> void:
	if not ready_to_walk():
		return
	main.text_box.speed = 0
	var right: Callable = func(overlay: StoryOverlay) -> void:
		assert_false(overlay._skip.is_visible_in_tree(), "非 A 级事件不显示跳过钮")
		var at: Vector2 = get_viewport().get_visible_rect().get_center()
		await RealInput.click(get_tree(), get_viewport(), at, MOUSE_BUTTON_RIGHT)
		await get_tree().process_frame
		assert_false(main.story.skipping, "非 A 级右键不跳过")
		assert_true(overlay._waiting, "非 A 级右键后仍停在本页")
	for window: Vector2i in SIZES:
		await _resize(window)
		var timeline: Array = await _drive(window, PLAIN_ENTRY, right)
		assert_eq(_waits, PAGES, "%s：每页都照常等待确认" % window)
		assert_false(timeline.has("skip"), "%s：导演没有记跳过" % window)


func _press_escape() -> void:
	for pressed: bool in [true, false]:
		var key: InputEventKey = InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.physical_keycode = KEY_ESCAPE
		key.pressed = pressed
		get_viewport().push_input(key)
		await get_tree().process_frame


## 线 3：鼠标点跳过钮与键盘 app_cancel 跳过走同一路径，结束时时间线、结果与变量一致。
func test_mouse_and_keyboard_skip_match() -> void:
	if not ready_to_walk():
		return
	main.text_box.speed = 0
	var click: Callable = func(overlay: StoryOverlay) -> void:
		assert_true(await RealInput.click_control(get_tree(), overlay._skip), "点跳过钮")
	var escape: Callable = func(_overlay: StoryOverlay) -> void: await _press_escape()
	for window: Vector2i in SIZES:
		await _resize(window)
		var by_mouse: Array = await _drive(window, SAMPLE_ENTRY, click)
		var mouse_waits: int = _waits
		var mouse_kind: int = _result.kind if _result != null else -1
		var mouse_values: Array[int] = session.ctx.state.story.personal_values.duplicate()
		var by_key: Array = await _drive(window, SAMPLE_ENTRY, escape)
		assert_true(by_mouse.has("skip"), "%s：鼠标跳过记入时间线" % window)
		assert_eq(by_key, by_mouse, "%s：键盘与鼠标跳过的时间线一致" % window)
		assert_eq(_waits, mouse_waits, "%s：等待页数一致" % window)
		assert_eq(_waits, 1, "%s：跳过后其余页不再等待" % window)
		assert_eq(_result.kind if _result != null else -1, mouse_kind, "%s：结果一致" % window)
		assert_eq(session.ctx.state.story.personal_values, mouse_values, "%s：事件变量一致" % window)
