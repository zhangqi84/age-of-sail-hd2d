# 验收：无（RC-247 RCW-0013：码头鼠标点“补给”却走了高亮的“出航”）
extends UiWalkTest


func _click(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	Input.parse_input_event(motion)
	await wait_process_frames(3)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		event.position = point
		event.global_position = point
		Input.parse_input_event(event)
		await wait_process_frames(3)


func _row(text: String) -> Button:
	for button: Button in main.ui._buttons:
		if button.text.contains(text):
			return button
	return null


## 文字框在场就用鼠标点掉，直到菜单就绪。
func _clear_text() -> void:
	for step: int in 12:
		await wait_process_frames(10)
		if not main.text_box.active or main.text_box.lingering:
			if main.ui.active:
				return
			continue
		main.text_box.tick(10.0)
		await _click(main.text_box.panel_rect().get_center())


func test_harbor_mouse_row_after_refusal() -> void:
	if not ready_to_walk():
		return
	var lisbon: int = data.id_of(&"original:port:0")
	var city: CityService = session.ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(lisbon), lisbon)
	CityActorFlow.initialize(session.ctx, city._walk)
	session.ctx.state.world.current_port_id = lisbon
	session.phase = GameFlow.Phase.PORT
	main.switch_stage(GameFlow.Phase.PORT)
	await wait_process_frames(6)
	var type_id: int = 0
	session.ctx.services.fleet.acquire_ship(type_id, &"test")
	var done: Array[bool] = [false]
	var task: Callable = func() -> void:
		await FacilityMenuFlow.run(session.ctx, &"harbor", lisbon)
		done[0] = true
	task.call()
	await _clear_text()
	var sail: Button = main.ui._buttons[0]
	await _click(sail.get_global_rect().get_center())
	await wait_process_frames(8)
	# A3 码-03：不能出航时出检查卡（“是”禁用），鼠标点“否”收起。
	if main.ui.confirm_card.visible and is_instance_valid(main.ui.confirm_card._no):
		await _click(main.ui.confirm_card._no.get_global_rect().get_center())
	await _clear_text()
	var supply: Button = _row("补给")
	assert_not_null(supply)
	if supply == null:
		return
	await _click(supply.get_global_rect().get_center())
	await wait_process_frames(12)
	assert_eq(main.ui.menu_id, &"harbor.supply", "鼠标点补给进的是补给页，不是高亮的出航")
	# 子页：先点淡水、取消数量框回到补给页，再点食物，回答的必须是食物那格（RC-247 第二个现象）。
	var answers: Array[int] = []
	main.ui.answered.connect(func(choice: Choice) -> void: answers.append(choice.value))
	# A3 码-04：补给页是补给表一屏，第一船淡水、食物两格。
	var table: SupplyTableView = A3Screens.of(main.ui).supply_table
	assert_true(table.visible and table.cells().size() > 1, "补给表有淡水、食物两格")
	if not table.visible or table.cells().size() < 2:
		return
	await _click(table.cells()[0].get_global_rect().get_center())
	await wait_process_frames(8)
	main.ui.cancel()
	await wait_process_frames(12)
	var food: Button = table.cells()[1]
	await _click(food.get_global_rect().get_center())
	await wait_process_frames(8)
	print("NK2_RC247 answers=%s" % [answers])
	assert_gt(answers.size(), 1, "两次点击都作答")
	if answers.size() > 1:
		assert_ne(answers[-1], answers[0], "点食物不能再打开上次的淡水")
	for step: int in 8:
		if done[0]:
			break
		if main.text_box.active:
			main.text_box.advance()
		main.ui.cancel()
		await wait_process_frames(8)


## RC-247 第三个现象：海上航海菜单（MENU29）默认高亮“委任”，鼠标点“停船”行要切锚位，不能走委任。
func test_sea_menu_mouse_row_toggles_anchor() -> void:
	if not ready_to_walk():
		return
	var state: GameState = session.ctx.state
	var type_id: int = 0
	session.ctx.services.fleet.acquire_ship(type_id, &"test")
	state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	main.switch_stage(GameFlow.Phase.SEA)
	await wait_process_frames(6)
	var before: bool = state.voyage.anchored
	var voyage: VoyageService = session.ctx.services.voyage
	var done: Array[FlowResult] = []
	var task: Callable = func() -> void: done.append(await SeaMenuFlow.run(session.ctx, voyage))
	task.call()
	await _clear_text()
	assert_eq(main.ui.menu_id, &"sea.46" if before else &"sea.29")
	var anchor: Button = main.ui._buttons[1]
	assert_true(anchor.is_visible_in_tree(), "停船行在屏上")
	await _click(anchor.get_global_rect().get_center())
	await wait_process_frames(12)
	assert_eq(done.size(), 1, "点停船后菜单收起")
	assert_ne(state.voyage.anchored, before, "鼠标点停船切了锚位，没有走高亮的委任")
	assert_false(state.voyage.auto_navigation, "没有进委任")
