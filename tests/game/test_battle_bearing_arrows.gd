# 需求：RC-227   验收：无（用户 2026-11-05 定的现代化改动，原版没有方位箭头）
# 只有视窗外、还在战场上的敌舰才有箭头；方向相近的并成一个；箭头避开面板；不接鼠标和手柄。
extends GutTest

var _window: Vector2i


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func test_groups_merge_close_directions_across_the_wraparound() -> void:
	var anchor: Vector2 = Vector2(100, 100)
	var targets: Array[Vector2] = [
		anchor + Vector2.from_angle(PI - 0.05) * 50.0,
		anchor + Vector2.from_angle(-PI + 0.05) * 80.0,
		anchor + Vector2.from_angle(0.0) * 50.0,
	]
	var marks: Array[BattleBearingArrows.Mark] = BattleBearingArrows.groups(anchor, targets)
	assert_eq(marks.size(), 2, "正左两艘跨过 ±π 也并成一个")
	var counts: Array[int] = [marks[0].count, marks[1].count]
	counts.sort()
	assert_eq(counts, [1, 2] as Array[int])


func test_place_stops_at_the_edge_and_backs_off_panels() -> void:
	var inner: Rect2 = Rect2(50, 50, 1000, 500)
	var none: Array[Rect2] = []
	var free: Vector2 = BattleBearingArrows.place(Vector2(550, 300), 0.0, inner, none, 40.0)
	assert_almost_eq(free.x, 1050.0, 0.01, "没有面板时贴到边")
	var panel: Array[Rect2] = [Rect2(900, 0, 300, 600)]
	var held: Vector2 = BattleBearingArrows.place(Vector2(550, 300), 0.0, inner, panel, 40.0)
	assert_lt(held.x + 40.0, 900.01, "箭头整个退到面板外")


func test_only_offscreen_living_enemies_get_arrows() -> void:
	var host: CombatViewHost = _combat_host()
	host.speed = 0.0
	host.on_event(_event(&"combat.started"))
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	var combat: CombatService = host.session.ctx.services.combat
	var battle: BattleState = combat.get_battle_state()
	await view.drain_events()
	view.refresh()
	assert_eq(view.bearings.marks.size(), 0, "敌舰在视窗内没有箭头")
	var enemy: BattleUnit = _enemy(battle)
	enemy.position = battle.viewport.end + Vector2i(4, 4)
	view.refresh()
	assert_eq(view.bearings.marks.size(), 1, "敌舰到视窗外有箭头")
	assert_eq(view.bearings.marks[0].count, 1)
	var aim: Vector2 = (
		view.cell_screen_position(enemy.position)
		- view.cell_screen_position(battle.viewport.get_center())
	)
	assert_almost_eq(view.bearings.marks[0].angle, aim.angle(), 0.01, "朝向按镜头投影")
	assert_eq(view.bearings.mouse_filter, Control.MOUSE_FILTER_IGNORE, "不挡鼠标")
	assert_eq(view.bearings.focus_mode, Control.FOCUS_NONE, "不抢手柄焦点")
	var hud: HdBattleHud = host.battle_hud
	var bottom: float = hud.enemy_panel.get_global_rect().position.y
	var column: Rect2 = hud.command_panel.get_global_rect()
	column.end.y = bottom
	assert_true(column in hud.arrow_keepouts(), "指令框变高后的区域也预留")
	hud.command_panel.hide()
	assert_true(column in hud.arrow_keepouts(), "菜单收起时避让不变")
	hud.command_panel.show()
	var box: Rect2 = Rect2(view.bearings.marks[0].at, Vector2.ZERO).grow(54.0)
	for rect: Rect2 in view.hud.arrow_keepouts():
		assert_false(box.intersects(rect), "箭头不压面板")
	enemy.orders |= 0x40
	view.refresh()
	assert_eq(view.bearings.marks.size(), 0, "离脱的敌舰没有箭头")
	enemy.orders &= ~0x40
	enemy.durability = 0
	view.refresh()
	assert_eq(view.bearings.marks.size(), 0, "沉没的敌舰没有箭头")
	host.clear()
	await get_tree().process_frame


func test_frame_snapshots_offscreen_enemies() -> void:
	var host: CombatViewHost = _combat_host()
	var combat: CombatService = host.session.ctx.services.combat
	var battle: BattleState = combat.get_battle_state()
	var enemy: BattleUnit = _enemy(battle)
	enemy.position = battle.viewport.end + Vector2i(4, 4)
	var frame: BattleFrame = BattleFrame.capture(combat, _event(&"combat.log"))
	var cell: Vector2i = enemy.position
	enemy.position = battle.viewport.position
	assert_eq(frame.offscreen_enemies, [cell] as Array[Vector2i], "快照不随之后的状态变")


func _enemy(battle: BattleState) -> BattleUnit:
	for side: BattleSide in battle.sides:
		if not side.is_player and not side.units.is_empty():
			return side.units[0]
	return null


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
