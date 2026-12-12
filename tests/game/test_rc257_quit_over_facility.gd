# 验收：无（RC-257：设施里弹出退出问句时，店员对白框、像章、名牌都消失，只剩一行淡字浮在画面上）
# 问句盖在设施上时，底下的设施画面保持原样；答“否”关掉后照常。
# RC-338（RC13 RCW-0193）：齿轮→返回标题画面时，问句下的问候正文要跟着对白框，框不画时字也不留在场景上。
extends UiWalkTest


func test_quit_prompt_keeps_facility_dialogue() -> void:
	if not ready_to_walk():
		return
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"harbor", port)
	task.call()
	for frame: int in 900:
		await get_tree().process_frame
		if main.text_box.active and not main.text_box.lingering:
			main.text_box.tick(10.0)
			main.text_box.advance()
			continue
		if main.ui.active and main.ui.is_menu_ready() and main.ui.menu_id == &"facility.harbor":
			break
	assert_eq(main.ui.menu_id, &"facility.harbor", "进到码头菜单")
	for frame: int in 10:
		await get_tree().process_frame
	var before: Array = _state()
	main.presentation.leave_game.ask_quit()
	for frame: int in 10:
		await get_tree().process_frame
	var prompt: Array = _state()
	await RealInput.press(self, main.presentation.quit_prompt.no_button())
	for frame: int in 10:
		await get_tree().process_frame
	var after: Array = _state()
	print("RC257 before=%s prompt=%s after=%s" % [before, prompt, after])
	var framed: bool = before[0]
	assert_true(framed, "问句前对白框在")
	assert_eq(prompt, before, "问句开着时对白框、像章、名牌、文字都保持原样")
	assert_eq(after, before, "答否后照旧")
	main.ui.submit(Choice.cancel())
	for frame: int in 30:
		await get_tree().process_frame


## RC-338：先开设置面板（齿轮），再点“返回标题画面”：问句开着时正文框与设施对白框同显同隐；答“否”后还原。
func test_gear_return_title_text_follows_frame() -> void:
	if not ready_to_walk():
		return
	await _to_harbor()
	var coordinator: GameUiCoordinator = main.presentation
	var view: FacilityView = main.ui.facility_view
	var panel_before: bool = main.text_box._panel.visible
	coordinator._open_preferences()
	for frame: int in 10:
		await get_tree().process_frame
	coordinator.leave_game.ask_title()
	for frame: int in 10:
		await get_tree().process_frame
	assert_true(coordinator.quit_prompt.visible, "返回标题问句开着")
	assert_true(view.dialogue.visible or not main.text_box._panel.visible, "对白框不画时正文框也收起，问候不浮在场景上")
	await RealInput.press(self, coordinator.quit_prompt.no_button())
	for frame: int in 10:
		await get_tree().process_frame
	assert_eq(main.text_box._panel.visible, panel_before, "答否后正文框还原")
	main.ui.submit(Choice.cancel())
	for frame: int in 30:
		await get_tree().process_frame


func _to_harbor() -> void:
	var port: int = data.id_of(&"original:port:0")
	session.ctx.state.world.current_port_id = port
	var task: Callable = func() -> void: await FacilityMenuFlow.run(session.ctx, &"harbor", port)
	task.call()
	for frame: int in 900:
		await get_tree().process_frame
		if main.text_box.active and not main.text_box.lingering:
			main.text_box.tick(10.0)
			main.text_box.advance()
			continue
		if main.ui.active and main.ui.is_menu_ready() and main.ui.menu_id == &"facility.harbor":
			break
	assert_eq(main.ui.menu_id, &"facility.harbor", "进到码头菜单")
	for frame: int in 10:
		await get_tree().process_frame


func _state() -> Array:
	var view: FacilityView = main.ui.facility_view
	return [
		view.dialogue.visible,
		view.medallion.visible,
		view.nameplate.visible,
		view.nameplate.text,
		main.text_box.rendered,
	]
