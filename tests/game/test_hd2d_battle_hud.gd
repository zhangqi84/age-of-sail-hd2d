# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# 线 5（ui-hd2d.md §6.8）：HD 皮肤下海战视图把状态整份转给线 4 的 HdBattleHud，旧面板隐藏、画面铺满整屏；
# 面板的指令走视图原来的 _selected，暂停、等待与避让区域都改看面板。classic 皮肤不挂面板。
extends HdReleaseTest


func before_each() -> void:
	screen = Vector2i(1920, 1080)
	await super.before_each()


func after_each() -> void:
	await super.after_each()


func test_battle_view_forwards_state_and_hides_old_panels() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	assert_not_null(hud, "HD 皮肤下宿主挂上海战面板")
	assert_eq(view.hud, hud)
	await view.drain_events()
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	assert_true(hud.root.visible, "视图已转发状态")
	for control: Control in [view.overlay.panel, view.overlay.status, view.panels.info]:
		assert_false(control.visible, "旧面板隐藏：" + control.name)
	assert_eq(view.board.size, Vector2(1920, 1080), "画面铺满整屏")
	var combat: CombatService = host.session.ctx.services.combat
	var battle: BattleState = combat.get_battle_state()
	assert_eq(hud.state.round, battle.shown_round())
	assert_eq(hud.state.wind_direction, posmod(battle.wind_direction, 6))
	assert_eq(hud.state.own_ships, 1)
	assert_eq(hud.state.enemy_ships, 1)
	host.on_event(_event(&"combat.log", {"type": 2, "text": CombatText.message(563)}))
	await view.drain_events()
	view.flush_hud()  # RC-446：面板帧末才更新，同帧回读先交付
	assert_false(hud.state.message.is_empty(), "最近一条战斗记录")
	assert_false(view.protected_ui_rects().is_empty(), "避让区域取面板")
	host.clear()
	await get_tree().process_frame


func test_command_menu_goes_through_hud() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var unit: BattleUnit = combat.list_visible_units()[0]
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = unit.id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), index != 1))
	var answers: Array[BattleCommand] = []
	var ask: Callable = func() -> void: answers.append(await view.request_input(spec))
	ask.call()
	await get_tree().process_frame
	assert_true(view.is_menu_waiting(), "等待改看面板")
	assert_false(view.overlay.waiting, "有面板时不开旧菜单")
	assert_eq(hud.state.menu.options.size(), CommandRules.ACTIONS.size(), "只列八项指令")
	assert_eq(hud.state.menu.options[1].text, "攻击", "RC-263：指令名改回原版的“攻击”")
	assert_eq(hud.state.menu.options[0].action, &"move")
	assert_false(hud.state.menu.options[1].enabled)
	assert_eq(hud.state.own.display_name, view._ship_name(unit.ship_uid), "我方舰栏是正在下令的船")
	view.set_input_paused(true)
	assert_true(hud.paused)
	view.set_input_paused(false)
	await BattleInput.press_action(self, hud, &"wait")
	await get_tree().process_frame
	assert_eq(answers.size(), 1)
	assert_eq(answers[0].action, &"wait")
	assert_null(hud.state.menu, "作答后收起菜单")
	host.clear()
	await get_tree().process_frame


func test_pick_uses_grid_menu_and_enemy_bar_follows_cursor() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	var enemy: BattleUnit = visible[1]
	view._selected_uid = visible[0].id()
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	pick.options = [MenuOption.make(enemy.id(), TextRef.ui("common.yes"))]
	var choices: Array[Choice] = []
	var ask: Callable = func() -> void: choices.append(await view.pick_on_map(pick))
	ask.call()
	await get_tree().process_frame
	assert_true(hud.state.menu.grid, "选格模式")
	# A2 第 2 帧：选目标时鼠标悬停也移光标（原来只有移动时才跟鼠标）。
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = view.cell_screen_position(enemy.position)
	view._unhandled_input(motion)
	assert_eq(view._cursor, enemy.position, "鼠标悬停移光标")
	view._set_cursor(enemy.position)
	view.flush_hud()
	assert_eq(hud.state.enemy.display_name, view._ship_name(enemy.ship_uid), "敌舰栏跟光标")
	await BattleInput.key(self, KEY_ENTER)
	await get_tree().process_frame
	assert_eq(choices[0].value, enemy.id())
	host.clear()
	await get_tree().process_frame


## RC-263、A2 第 2、3 帧：攻击选格只留“取消”；光标停在可选敌船上时右下换羊皮纸目标卡，
## 不相邻写“炮击”并画弹道，相邻写“接舷”、射程改淡红、出钩索标记；自己的船上不出卡。
func test_attack_pick_names_boarding_for_adjacent_enemy() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	var own: BattleUnit = visible[0]
	var enemy: BattleUnit = visible[1]
	view._selected_uid = own.id()
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	pick.options = [MenuOption.make(enemy.id(), TextRef.ui("common.yes"))]
	var choices: Array[Choice] = []
	var ask: Callable = func() -> void: choices.append(await view.pick_on_map(pick))
	ask.call()
	await get_tree().process_frame
	assert_eq(hud.state.menu.options.size(), 1, "攻击选格只留取消")
	assert_true(hud.hint_strip.visible, "底部提示条")
	var far: bool = CombatGeometry.distance(own.position, enemy.position) > 1
	view._set_cursor(enemy.position)
	view.flush_hud()
	var expected: int = Hd2dBattleTargetPick.FIRE if far else Hd2dBattleTargetPick.BOARD
	assert_eq(hud.state.pick_action, expected, "按实际距离定动作")
	assert_true(hud.target_card.visible, "可选敌船上出目标卡")
	assert_false(hud.enemy_panel.visible, "目标卡顶替敌舰栏")
	assert_eq(view.grid.mark_at(enemy.position, 2), 2, "悬停亮圈")
	var beside: Vector2i = CombatGeometry.neighbor(own.position, 2)
	for unit: BattleUnit in view.units:
		if unit.id() == enemy.id():
			unit.position = beside
	view._targets._targets = [beside]
	view._set_cursor(beside)
	view.flush_hud()
	assert_eq(hud.state.pick_action, Hd2dBattleTargetPick.BOARD, "相邻敌船是接舷")
	assert_eq(hud.target_card.action_label.text, "接舷", "只写接舷（主导 11-13）")
	assert_eq(hud.hint_strip.verb, "接舷")
	assert_gt(hud.state.pick_hook.x, -1.0, "钩索标记")
	view._set_cursor(own.position)
	view.flush_hud()
	assert_eq(hud.state.pick_action, Hd2dBattleTargetPick.NONE, "自己的船上不出卡")
	assert_false(hud.target_card.visible)
	await BattleInput.key(self, KEY_ESCAPE)
	await get_tree().process_frame
	assert_false(hud.hint_strip.visible, "选完收起提示条")
	host.clear()
	await get_tree().process_frame


## A2 第 4 帧：点到不能打的格，红叉闪一下、播拒绝短音、提示条写原因；选格不结束。
func test_attack_pick_rejects_empty_cell_with_reason() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	view._selected_uid = visible[0].id()
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	pick.options = [MenuOption.make(visible[1].id(), TextRef.ui("common.yes"))]
	var choices: Array[Choice] = []
	var ask: Callable = func() -> void: choices.append(await view.pick_on_map(pick))
	ask.call()
	await get_tree().process_frame
	var sounds: Array[StringName] = []
	hud.ui_sound.connect(func(kind: StringName) -> void: sounds.append(kind))
	var empty: Vector2i = Vector2i(-1, -1)
	for y: int in range(view._battle.viewport.position.y, view._battle.viewport.end.y):
		for x: int in range(view._battle.viewport.position.x, view._battle.viewport.end.x):
			var cell: Vector2i = Vector2i(x, y)
			var taken: bool = false
			for unit: BattleUnit in view.units:
				taken = taken or unit.position == cell
			if not taken and empty.x < 0:
				empty = cell
	assert_false(view.select_map_cell(empty))
	view.flush_hud()
	assert_eq(sounds, [&"reject"] as Array[StringName], "拒绝短音")
	assert_eq(hud.hint_strip.label.text, "这里没有敌船", "提示条写原因")
	assert_false(hud.enemy_panel.visible, "选目标阶段不回落到深底敌舰栏")
	assert_eq(view._targets.reason_key(view, visible[0].position), "own")
	assert_eq(choices.size(), 0, "选格不结束")
	await BattleInput.key(self, KEY_ESCAPE)
	await get_tree().process_frame
	host.clear()
	await get_tree().process_frame


## RC-100：光标不在可选的船上时按确认键，面板不能就此停止接键，之后“取消”仍要退出选格。
func test_pick_on_empty_cell_keeps_cancel_working() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var visible: Array[BattleUnit] = combat.list_visible_units()
	view._selected_uid = visible[0].id()
	var pick: MapPickSpec = MapPickSpec.new()
	pick.id = &"combat.attack"
	pick.options = [MenuOption.make(visible[1].id(), TextRef.ui("common.yes"))]
	var choices: Array[Choice] = []
	var ask: Callable = func() -> void: choices.append(await view.pick_on_map(pick))
	ask.call()
	await get_tree().process_frame
	view._set_cursor(visible[0].position)
	assert_eq(hud.buttons.size(), 1, "攻击选格菜单只留取消（A2 第 1 帧），确认靠点船或确认键")
	await BattleInput.key(self, KEY_ENTER)
	await get_tree().process_frame
	assert_eq(choices.size(), 0, "光标在自己船上，确认不选中")
	assert_true(hud.is_waiting(), "没选中时面板仍接键")
	await RealInput.press(self, hud.buttons[0])
	await get_tree().process_frame
	assert_eq(choices.size(), 1, "取消退出选格")
	assert_true(choices[0].cancelled)
	host.clear()
	await get_tree().process_frame


## RC-102：原地转向两项不再都写“请选择移动方向?”，按船头标左转、右转。
func test_turn_menu_labels_left_and_right() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var hud: HdBattleHud = host.battle_hud
	var combat: CombatService = host.session.ctx.services.combat
	var unit: BattleUnit = combat.list_visible_units()[0]
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.turn"
	spec.unit_uid = unit.id()
	spec.options = [
		MenuOption.make((unit.direction + 5) % 6, CombatText.message(769)),
		MenuOption.make((unit.direction + 1) % 6, CombatText.message(769))
	]
	var answers: Array[BattleCommand] = []
	var ask: Callable = func() -> void: answers.append(await view.request_input(spec))
	ask.call()
	await get_tree().process_frame
	var left: String = Hd2dBattleView.DIRECTION_LABELS[(unit.direction + 5) % 6]
	var right: String = Hd2dBattleView.DIRECTION_LABELS[(unit.direction + 1) % 6]
	assert_eq(hud.state.menu.options[0].text, "左转 " + left)
	assert_eq(hud.state.menu.options[1].text, "右转 " + right)
	await BattleInput.key(self, KEY_ESCAPE)
	await get_tree().process_frame
	host.clear()
	await get_tree().process_frame


## 10-26 统一：偏好齿轮各画面同在安全区右上角；海战顶栏右端让出这一格，指令框也不压它。
func test_battle_top_bar_leaves_corner_for_gear() -> void:
	var host: CombatViewHost = _combat_host()
	host.on_event(_event(&"combat.started"))
	await get_tree().process_frame
	var safe: Rect2 = DisplayLayout.safe_rect(get_viewport().get_visible_rect().size)
	var side: float = UiScale.target(PreferenceGear.GEAR.x)
	var gear: Rect2 = Rect2(
		Vector2(safe.end.x - side - UiScale.px(16), safe.position.y + UiScale.px(8)),
		Vector2(side, side)
	)
	assert_false(host.battle_hud.top_bar.get_global_rect().intersects(gear), "顶栏让出齿轮位")
	assert_false(host.battle_hud.command_panel.get_global_rect().intersects(gear), "不压指令框")
	host.clear()
	await get_tree().process_frame


func test_wind_vane_sits_above_own_bar_and_points_with_wind() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	await view.drain_events()
	var vane: BattleWindVane = view.wind_vane
	var own: Rect2 = host.battle_hud.own_panel.get_global_rect()
	var rect: Rect2 = vane.get_global_rect()
	assert_almost_eq(rect.end.y, own.position.y - BattleWindVane.GAP, 0.5, "在我方舰栏上方")
	assert_eq(rect.position.x, own.position.x, "与舰栏左缘对齐")
	for hud_rect: Rect2 in host.battle_hud.rects():
		assert_false(rect.intersects(hud_rect), "不压面板")
	var battle: BattleState = (host.session.ctx.services.combat as CombatService).get_battle_state()
	assert_eq(vane.direction, posmod(battle.wind_direction, 6))
	# 镜头不转向（yaw 0）：规则“上”在画面朝上，“下”朝下，右上偏右。焦点相对视窗中心有 framing 偏移，
	# 透视下偏离画面中轴的方向会斜几度（实测约 3°），容差取 0.1 弧度。
	var camera: Camera3D = view.board.stage.camera()
	var center: Vector3 = view.projection.center(battle.viewport.get_center())
	assert_almost_eq(BattleWindVane.screen_angle(0, camera, center), 0.0, 0.1)
	assert_almost_eq(absf(BattleWindVane.screen_angle(3, camera, center)), PI, 0.1)
	var north_east: float = BattleWindVane.screen_angle(1, camera, center)
	assert_true(north_east > 0.0 and north_east < PI / 2.0, "右上")
	assert_almost_eq(
		vane.needle.rotation, BattleWindVane.screen_angle(vane.direction, camera, center), 0.001
	)
	assert_almost_eq(
		BattleWindVane.screen_angle(2, null, Vector3.ZERO), atan2(1.0, -0.5), 0.0001, "无镜头按俯视"
	)
	host.clear()
	await get_tree().process_frame


func _combat_host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(ui, text), ui, null)
	return host


func _event(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message
