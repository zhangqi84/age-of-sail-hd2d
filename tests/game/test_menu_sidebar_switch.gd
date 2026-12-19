# 验收：无（RC38 真实组合根。主命令点击先退掉旧子菜单，再分派一次新命令。）
extends UiWalkTest


func _click(row: Button) -> void:
	for down: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.position = row.get_global_rect().get_center()
		event.global_position = event.position
		get_viewport().push_input(event, true)
	await wait_process_frames(4)


func test_port_and_sea_sidebar_switch_to_organization() -> void:
	if not ready_to_walk():
		return
	var port: int = data.id_of(&"original:port:0")
	var ctx: FlowContext = session.ctx
	var city: CityService = ctx.services.city
	city._walk = CityWalkRules.enter(data.city_map(port), port)
	CityActorFlow.initialize(ctx, city._walk)
	var hud: GameHud = main.presentation.hud
	var actions: Array[StringName] = []
	var open: Callable = func(action: StringName) -> void:
		actions.append(action)
		if action == &"organization":
			await OrganizationMenuFlow.run(
				ctx, &"sea.menu27" if hud.is_sea() else &"city.sidebar.menu27"
			)
		elif action == &"fleet":
			await FleetMenuFlow.run(ctx, &"sea.fleet" if hud.is_sea() else &"city.sidebar.fleet")
	hud.sidebar_requested.connect(open)
	for sea: bool in [false, true]:
		ctx.state.world.current_port_id = -1 if sea else port
		session.phase = GameFlow.Phase.SEA if sea else GameFlow.Phase.PORT
		main.switch_stage(session.phase)
		await wait_process_frames(8)
		if sea:
			hud.set_sea_open(true)
		else:
			hud.set_menu_open(true)
			# 港内主命令栏有 0.15 秒自底展开补间，快机器无头需等展开到位后再点按钮。
			var unfold_budget: GameTimeBudget = GameTimeBudget.new(2.0)
			while (
				hud.city_menu._unfold != null
				and hud.city_menu._unfold.is_running()
				and unfold_budget.left()
			):
				await wait_process_frames(1)
				unfold_budget.spend(hud)
		await wait_process_frames(12)
		InfoMenuFlow.run(ctx)
		await wait_process_frames(8)
		assert_eq(main.ui.menu_id, &"fleet.information")
		actions.clear()
		assert_true(hud.command_buttons[1].is_visible_in_tree())
		await _click(hud.command_buttons[1])
		assert_eq(actions, [&"organization"] as Array[StringName])
		assert_eq(main.ui.menu_id, &"sea.menu27" if sea else &"city.sidebar.menu27")
		actions.clear()
		assert_true(hud.command_buttons[2].is_visible_in_tree())
		await _click(hud.command_buttons[2])
		assert_eq(actions, [&"fleet"] as Array[StringName])
		assert_eq(main.ui.menu_id, &"sea.fleet" if sea else &"city.sidebar.fleet")
		main.ui.cancel()
		await wait_process_frames(6)
	hud.sidebar_requested.disconnect(open)


func test_auto_port_to_anchor_uses_sea_flow_without_setting_destination() -> void:
	if not ready_to_walk():
		return
	var ctx: FlowContext = session.ctx
	ctx.state.world.current_port_id = -1
	session.phase = GameFlow.Phase.SEA
	ctx.state.party.person_ids[0] = ctx.state.player.hero_id
	var mate: Person = ctx.state.person(ctx.state.player.hero_id)
	mate.post = Person.Post.FIRST_MATE
	mate.skills = ["survey"]
	NationDomain.location(ctx.state, data.id_of(&"original:port:0")).known = true
	main.switch_stage(session.phase)
	await wait_process_frames(8)
	main.presentation.hud.set_sea_open(true)
	await wait_process_frames(12)
	var fleet: Fleet = ctx.state.player_fleet()
	var target: Vector2i = Vector2i(fleet.target_x, fleet.target_y)
	var tick: int = ctx.state.calendar.tick
	var anchored: bool = ctx.state.voyage.anchored
	SeaMenuFlow.run(ctx, ctx.services.voyage)
	await wait_process_frames(5)
	await _click(main.ui._buttons[0])
	assert_eq(main.ui.menu_id, &"voyage.auto_port")
	var ghost: HdMenuSnapshot = HdNumberGhost.port_ghost(main.ui) as HdMenuSnapshot
	assert_not_null(ghost)
	if ghost == null:
		return
	for row: Button in ghost.rows:
		if ghost.rows[row] == 1:
			await _click(row)
			break
	assert_false(main.ui.active)
	assert_eq(ctx.state.voyage.anchored, not anchored)
	assert_eq(ctx.state.calendar.tick, tick)
	assert_eq(Vector2i(fleet.target_x, fleet.target_y), target)
	assert_false(ctx.state.voyage.auto_navigation)
