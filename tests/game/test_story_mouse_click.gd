# 验收：无（门槛② 鼠标通关缺口：剧情选择肢、剧情确认卡“是／否”、剧情跳过用真实鼠标点击，1280 与 1920 两档）
# 真实 main（HD 皮肤、真实内容）里跑合成剧情事件：鼠标左键经视口 push_input 走整棵界面树的拾取，
# 先断言指针停在目标按钮的中心与四角时悬停的就是它（命中区不被别的控件盖住），再点击并核对作答结果。
# 剧情“跳过”钮只在 A 级可跳过事件显示，点下直接跳过（没有确认卡；只有结局跳过才有询问）；右键与它同效。
extends UiWalkTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
## 选择肢文本借用现成界面文案（只要可显示，不关心字面）。
const OPTION_TEXTS: Array[String] = ["ui:common.yes", "ui:common.no", "ui:common.confirm"]
const OPTION_BASE: int = 40
## E9 写的旗标（同 test_story_vm_ops：13 落在第二字节）。
const FLAG: int = 13
const SAMPLE_ENTRY: String = "dos-zh:SNR1.DAT:event:00000032"
const T_JOAO: String = "dos-zh:SNR1.MES:byte:0000162A"
const T_MISSION: String = "dos-zh:SNR1.MES:byte:00001962"
const T_LAST: String = "dos-zh:SNR1.MES:byte:00001AB8"
## 角上往里收的像素：只核按钮自身矩形，不碰相邻控件的边。
const INSET: float = 3.0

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
	_result = await EventRunner.new().run(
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


## 等界面出现 count 个可见按钮（选择肢或确认卡）。
func _buttons(count: int) -> Array[Button]:
	var ui: GameUi = main.ui
	var choice: HdChoiceView = A3Screens.of(ui).choice
	var buttons: Array[Button] = []
	for frame: int in 60:
		await get_tree().process_frame
		if ui.confirm_card.visible:
			buttons = [ui.confirm_card._yes, ui.confirm_card._no]
		else:
			buttons = choice.rows() if choice.visible else ui._buttons
		if ui.active and buttons.size() == count:
			break
	var shown: Array[Button] = []
	for button: Button in buttons:
		if button.is_visible_in_tree():
			shown.append(button)
	return shown


## 指针停在按钮中心和四角（往里收 INSET）时，悬停的都是这个按钮或它的子节点。
func _assert_hit(target: Control, note: String) -> void:
	var rect: Rect2 = target.get_global_rect()
	var screen: Rect2 = get_viewport().get_visible_rect()
	assert_true(screen.encloses(rect), "%s 整块在屏内：%s" % [note, rect])
	var points: Array[Vector2] = [
		rect.get_center(),
		rect.position + Vector2(INSET, INSET),
		Vector2(rect.end.x - INSET, rect.position.y + INSET),
		Vector2(rect.position.x + INSET, rect.end.y - INSET),
		rect.end - Vector2(INSET, INSET),
	]
	for at: Vector2 in points:
		var hit: Control = await RealInput.hovered(get_tree(), get_viewport(), at)
		var ok: bool = hit == target or (hit != null and target.is_ancestor_of(hit))
		assert_true(ok, "%s 在 %s 悬停到 %s" % [note, at, hit])


func _choice_nodes() -> Dictionary:
	var options: Array = []
	for index: int in OPTION_TEXTS.size():
		options.append({"text_id": OPTION_TEXTS[index], "value": OPTION_BASE + index})
	return {
		"n0":
		{
			"op": "choose",
			"options": options,
			"target": {"kind": "variable", "name": "answer"},
			"successors": []
		}
	}


func test_story_choices_click_each_option() -> void:
	if not ready_to_walk():
		return
	for window: Vector2i in SIZES:
		await _resize(window)
		for index: int in OPTION_TEXTS.size():
			var note: String = "%s 第 %d 项" % [window, index + 1]
			_vars().write("answer", 0)
			_run(_choice_nodes(), "test:story_mouse_choice")
			var shown: Array[Button] = await _buttons(OPTION_TEXTS.size())
			assert_eq(shown.size(), OPTION_TEXTS.size(), "%s：选择肢全部显示" % note)
			if shown.size() != OPTION_TEXTS.size():
				main.ui.submit(Choice.cancel())
				await _until_done()
				continue
			var target: Button = shown[index]
			await _assert_hit(target, note)
			assert_true(await RealInput.click_control(get_tree(), target), note)
			await _until_done()
			assert_true(_done, "%s：点后事件结束" % note)
			assert_eq(_result.kind, FlowResult.Kind.OK, note)
			var answer: int = _vars().read("answer")
			assert_eq(answer, OPTION_BASE + index, "%s：写入点中的那一项" % note)


func test_story_confirm_card_yes_and_no() -> void:
	if not ready_to_walk():
		return
	var nodes: Dictionary = {
		"n0": {"op": "native", "command": "e9", "args": {"flag": FLAG}, "successors": []}
	}
	for window: Vector2i in SIZES:
		await _resize(window)
		for accept: bool in [true, false]:
			var note: String = "%s %s" % [window, "是" if accept else "否"]
			_vars().set_flag("flag_%d" % FLAG, false)
			_run(nodes, "test:story_mouse_confirm")
			var shown: Array[Button] = await _buttons(2)
			assert_eq(shown.size(), 2, "%s：确认卡两钮" % note)
			if shown.size() != 2:
				main.ui.submit(Choice.cancel())
				await _until_done()
				continue
			# 问句卡和通用确认均先建“是”（值 1）再建“否”（值 0）。
			var target: Button = shown[0] if accept else shown[1]
			assert_eq(
				target.text, main.ui.label(TextRef.ui("common.yes" if accept else "common.no"))
			)
			await _assert_hit(target, note)
			assert_true(await RealInput.click_control(get_tree(), target), note)
			await _until_done()
			assert_true(_done, "%s：点后事件结束" % note)
			assert_eq(_vars().flag("flag_%d" % FLAG), accept, "%s：旗标按点中的钮写" % note)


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


## 跑 A 级样例事件，第一次等确认时用 skip 跳过；跳过后其余 C7 不再等待。
func _skip_run(window: Vector2i, skip: Callable) -> void:
	var overlay: StoryOverlay = main.story.presenter as StoryOverlay
	_waits = 0
	_run(_sample_nodes(), SAMPLE_ENTRY)
	for frame: int in 200:
		if _done:
			break
		await get_tree().process_frame
		if overlay._waiting and main.text_box.active:
			main.text_box.tick(0.0)
			_waits += 1
			if _waits == 1:
				await skip.call(overlay)
			else:
				main.text_box.advance()
				await get_tree().process_frame
	assert_true(_done, "%s：事件结束" % window)
	assert_eq(_waits, 1, "%s：跳过后其余页不再等待" % window)
	assert_true(main.story.timeline.has("skip"), "%s：导演记下跳过" % window)


func test_story_skip_button_click() -> void:
	if not ready_to_walk():
		return
	main.text_box.speed = 0
	var click: Callable = func(overlay: StoryOverlay) -> void:
		var button: Button = overlay._skip
		assert_true(button.is_visible_in_tree(), "A 级可跳过事件显示跳过钮")
		assert_eq(button.text, main.ui.label(TextRef.ui("story.skip")))
		await _assert_hit(button, "跳过钮 %s" % get_window().size)
		assert_true(await RealInput.click_control(get_tree(), button))
	for window: Vector2i in SIZES:
		await _resize(window)
		await _skip_run(window, click)


func test_story_right_click_skips() -> void:
	if not ready_to_walk():
		return
	main.text_box.speed = 0
	var right: Callable = func(overlay: StoryOverlay) -> void:
		var at: Vector2 = get_viewport().get_visible_rect().get_center()
		await RealInput.click(get_tree(), get_viewport(), at, MOUSE_BUTTON_RIGHT)
		assert_true(main.story.skipping or _done, "右键跳过")
		assert_false(overlay._waiting, "右键后不再停在本页")
	for window: Vector2i in SIZES:
		await _resize(window)
		await _skip_run(window, right)
