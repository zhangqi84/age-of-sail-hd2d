# 验收：无（A4 结-02 结局前保存：与存读档同款面板，换标题、加一行说明，返回钮写“不保存，继续”）
# 带说明（SaveMenuSpec.note）的存档面板：说明行在列表下、按钮之上，不画页签与“确认”；
# 点“不保存，继续”、Esc、手柄取消、右键都是取消应答；1280×720 与 1920×1080 面板与说明都在画面内。
# 之后再开普通存档面板，恢复标题和返回钮，说明行收起。
extends HdReleaseTest

var original_size: Vector2i
var _answer: Choice = null
## 港内纸面存档（HdSaveLayout.paper）看 HdMenuLayout 的静态锚区与底对齐；前面用例留下的值会让
## 本面板走港内纸面版式（无页签、返回钮不同），这里清掉再还原。
var _anchor: Rect2
var _bottom_align: bool


func before_each() -> void:
	await super.before_each()
	original_size = get_window().size
	_anchor = HdMenuLayout.anchor
	_bottom_align = HdMenuLayout.bottom_align
	HdMenuLayout.anchor = Rect2()
	HdMenuLayout.bottom_align = false
	_answer = null


func after_each() -> void:
	await super.after_each()
	HdMenuLayout.anchor = _anchor
	HdMenuLayout.bottom_align = _bottom_align
	get_window().size = original_size
	UiScale.configure(1.0, 100, Vector2(original_size))


func _host() -> GameUi:
	var host: GameUi = GameUi.new()
	host.text_service = TextService.load_from("res://content/text")
	add_child_autofree(host)
	return host


func _spec(ending: bool) -> SaveMenuSpec:
	var spec: SaveMenuSpec = SaveMenuSpec.new()
	spec.id = &"app.save"
	spec.saving = true
	spec.cancellable = true
	spec.title = TextRef.ui("ending.save.title" if ending else "save.tab_save")
	if ending:
		spec.note = TextRef.ui("ending.save.note")
	for index: int in 4:
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
		spec.slots.append(SaveSlotStatus.new())
	return spec


func _open(host: GameUi, spec: SaveMenuSpec) -> void:
	_answer = null
	var waiter: Callable = func() -> void: _answer = await host.choose(spec)
	waiter.call()
	await wait_process_frames(4)


func _until_answer() -> bool:
	for frame: int in 30:
		if _answer != null:
			return true
		await get_tree().process_frame
	return _answer != null


func _node(host: GameUi, path: NodePath) -> Control:
	return host._menu_column.get_node_or_null(path) as Control


func test_ending_note_and_skip_button_fit_both_sizes() -> void:
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		get_window().size = window
		await get_tree().process_frame
		var viewport: Vector2 = get_viewport().get_visible_rect().size
		UiScale.configure(1.0, 100, viewport)
		var host: GameUi = _host()
		await _open(host, _spec(true))
		var note: Label = _node(host, ^"HdSaveNote") as Label
		assert_not_null(note, "%s 有说明行" % viewport)
		assert_true(note.is_visible_in_tree())
		assert_eq(note.text, host.label(TextRef.ui("ending.save.note")))
		assert_null(_node(host, ^"HdSaveTabs"), "只存不读：不画页签")
		assert_null(_node(host, ^"HdSaveButtons/Confirm"), "不放“确认”")
		var back: Button = host._facility_back
		assert_eq(back.text, host.label(TextRef.ui("ending.save.skip")))
		var buttons: Control = _node(host, ^"HdSaveButtons")
		assert_lt(note.get_index(), buttons.get_index(), "说明行在按钮之上")
		assert_gt(note.get_index(), host._scroll.get_index(), "说明行在列表之下")
		var screen: Rect2 = Rect2(Vector2.ZERO, viewport).grow(0.5)
		var panel: Rect2 = host._panel.get_global_rect()
		assert_true(screen.encloses(panel), "%s 面板 %s 在画面内" % [viewport, panel])
		assert_true(panel.grow(0.5).encloses(note.get_global_rect()), "说明行在面板内")
		assert_true(panel.grow(0.5).encloses(back.get_global_rect()), "按钮在面板内")
		host.queue_free()
		await get_tree().process_frame


## 四种取消都应答 cancelled：点“不保存，继续”、Esc、手柄 B、右键。
func test_skip_by_click_key_gamepad_and_right_click() -> void:
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	var host: GameUi = _host()
	for way: String in ["click", "key", "joy", "right"]:
		await _open(host, _spec(true))
		match way:
			"click":
				assert_true(await RealInput.click_control(get_tree(), host._facility_back))
			"key":
				_press(_event(&"app_cancel", "key"))
			"joy":
				_press(_event(&"app_cancel", "joy"))
			"right":
				var at: Vector2 = host._panel.get_global_rect().get_center()
				await RealInput.click(get_tree(), get_viewport(), at, MOUSE_BUTTON_RIGHT)
		assert_true(await _until_answer(), "%s 有应答" % way)
		assert_true(_answer != null and _answer.cancelled, "%s 是取消（不保存，继续）" % way)


## 普通存档面板不再重复页签和“确认”，说明行收起，返回钮仍写“返回”。
func test_plain_save_restores_title_and_back() -> void:
	get_window().size = Vector2i(1280, 720)
	await get_tree().process_frame
	UiScale.configure(1.0, 100, get_viewport().get_visible_rect().size)
	var host: GameUi = _host()
	await _open(host, _spec(true))
	host.cancel()
	await _until_answer()
	await _open(host, _spec(false))
	# RC-348：换菜单时说明行随菜单列回收（不再只是藏起来）。
	var note: Control = _node(host, ^"HdSaveNote")
	assert_true(note == null or not note.visible, "说明行收起")
	assert_eq(host._title.text, host.label(TextRef.ui("save.tab_save")))
	assert_null(_node(host, ^"HdSaveButtons/Confirm"), "直接点槽位确认")
	assert_eq(host._facility_back.text, host.label(TextRef.ui("common.back")))
	host.cancel()
	await _until_answer()


func _event(action: StringName, kind: String) -> InputEvent:
	for source: InputEvent in InputMap.action_get_events(action):
		if (
			(kind == "key" and source is InputEventKey)
			or (kind == "joy" and source is InputEventJoypadButton)
		):
			return source.duplicate()
	return null


func _press(source: InputEvent) -> void:
	assert_not_null(source, "动作表里有这类键")
	if source == null:
		return
	for pressed: bool in [true, false]:
		var event: InputEvent = source.duplicate()
		if event is InputEventKey:
			var key: InputEventKey = event
			key.pressed = pressed
		elif event is InputEventJoypadButton:
			var button: InputEventJoypadButton = event
			button.pressed = pressed
		get_viewport().push_input(event)
