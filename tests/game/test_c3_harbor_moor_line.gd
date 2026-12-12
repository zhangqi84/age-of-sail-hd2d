# 验收：无（C3 实测：港务所“停泊”留在对白框里的两行说明，界面倍率 150% 时第二行“总共可以保管5条船。”看不到）
# 真实 main、港务所流程走到“停泊”菜单：1280×720 与 1920×1080 × 100/125/150%，对白框里留下的台词每一行都整行显示。
extends UiWalkTest

const SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
const PERCENTS: Array[int] = [100, 125, 150]


func test_moor_line_shows_every_line() -> void:
	if not ready_to_walk():
		return
	for window: Vector2i in SIZES:
		for percent: int in PERCENTS:
			await _check(window, percent)


func _check(window: Vector2i, percent: int) -> void:
	var tag: String = "%dx%d %d%%" % [window.x, window.y, percent]
	get_window().size = window
	await _settle()
	var coordinator: GameUiCoordinator = main.presentation
	var store: AppSettings = AppSettings.new(MemorySaveBackend.new())
	store.save_settings(coordinator.preferences)
	coordinator.settings = store
	var values: Dictionary = coordinator.preferences.duplicate(true)
	values["ui_scale_percent"] = percent
	coordinator._save_preferences(values)
	await _settle()
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var ctx: FlowContext = session.ctx
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await FacilityMenuFlow.run(ctx, &"harbor", port)
		done[0] = true
	task.call()
	assert_true(await _wait_menu(&"facility.harbor"), "%s：进港务所" % tag)
	main.ui.submit(Choice.answer(FacilityMenuFlow.COMMANDS[&"harbor"].find(&"moor")))
	var reached: bool = await _wait_menu(&"harbor.moor")
	assert_true(reached, "%s：进停泊菜单" % tag)
	if reached:
		await _settle()
		var view: FacilityView = main.ui.facility_view
		var line: Label = view.line
		var shown: int = line.get_visible_line_count()
		var total: int = line.get_line_count()
		var box: Rect2 = Rect2(view.dialogue.position, view.dialogue.size)
		gut.p("C3_MOOR %s shown=%d/%d grown=%.1f box=%s" % [tag, shown, total, view._grown, box])
		var placed: Rect2 = Rect2(line.position, line.size)
		assert_true(box.grow(0.5).encloses(placed), "%s：台词在对白框里 %s" % [tag, placed])
		assert_true(get_viewport().get_visible_rect().encloses(box), "%s：对白框在窗口内" % tag)
		if percent == 100:
			assert_eq(view._grown, 0.0, "%s：放得下时对白框不变" % tag)
		_check_hints(view, tag)
		# 改前 125%／150% 有时整句被 RC-134 的“放不下就不留”清掉；两行说明要一直在。
		assert_true(line.visible and line.text.contains("\n"), "%s：停泊说明两行都留着" % tag)
		assert_eq(shown, total, "%s：留下的台词每行都显示（%s）" % [tag, line.text])
	# 收起：停泊菜单、港务所根菜单各返回一次，告别台词翻过去，流程走完再换下一档。
	for frame: int in 600:
		if done[0]:
			break
		if main.ui.active:
			main.ui.submit(Choice.cancel())
		elif main.text_box.active:
			main.text_box.advance()
		await get_tree().process_frame
	assert_true(done[0], "%s：退出港务所" % tag)


func _wait_menu(menu_id: StringName) -> bool:
	for frame: int in 600:
		await get_tree().process_frame
		if main.text_box.active and not main.text_box.lingering:
			main.text_box.advance()
			continue
		if main.ui.active and main.ui.menu_id == menu_id:
			return true
	return false


func _settle() -> void:
	for frame: int in 8:
		await get_tree().process_frame


## 按键提示条与对白框各部件（框、名牌、像章）两两不相交（主导 12-07：150% 时提示条下沿压到像章顶部）。
func _check_hints(view: FacilityView, tag: String) -> void:
	var hints: HdKeyHints = view.key_hints
	if not hints.is_visible_in_tree():
		return
	var strip: Rect2 = hints.get_global_rect()
	var parts: Dictionary = {
		"对白框": view.dialogue.get_global_rect(), "名牌": view.nameplate.get_global_rect()
	}
	if view.medallion.is_visible_in_tree():
		parts["像章"] = view.medallion.get_global_rect()
	gut.p("C3_HINTS %s strip=%s parts=%s" % [tag, strip, parts])
	for part: String in parts:
		var rect: Rect2 = parts[part]
		assert_false(strip.intersects(rect), "%s：提示条不压%s %s %s" % [tag, part, strip, rect])
