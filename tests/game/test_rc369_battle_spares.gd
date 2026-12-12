# 需求：REQ-M13-INPUT   验收：无（RC-369 海战开场提速：进海时预载 battle.tscn、预建海战面板；画面与操作不变）
# 主导 12-09：预建的面板在海上等待期间不处理输入、不收信号、不占焦点、不发声；开战时直接接上视图，
# _ready 不二次执行（不进出树），主题、层号与现场新建时一致，排在视图之后；离开海上释放；连续进出海战三次不泄漏节点。
# 进海那一帧本就最长（切舞台），预建不叠进去：从下一帧起分两帧做，先载场景、再建面板。
extends GutTest

var _window: Vector2i
var _ui: GameUi


func before_each() -> void:
	_window = get_tree().root.size
	get_tree().root.size = Vector2i(1920, 1080)
	UiScale.configure(1.0, 100, Vector2(1920, 1080))


func after_each() -> void:
	get_tree().root.size = _window
	UiScale.configure(1.0, 100)


func test_sea_entry_prepares_over_two_later_frames() -> void:
	var host: CombatViewHost = _host()
	host.on_event(_phase(GameFlow.Phase.SEA))
	assert_null(host._battle_scene, "换阶段那一帧不载场景")
	assert_null(host._spare_battle_hud, "换阶段那一帧不建面板")
	await get_tree().process_frame
	assert_not_null(host._battle_scene, "下一帧载场景")
	assert_null(host._spare_battle_hud, "同一帧不建面板")
	await get_tree().process_frame
	assert_true(is_instance_valid(host._spare_battle_hud), "再下一帧建面板")
	host.on_event(_phase(GameFlow.Phase.PORT))
	host.on_event(_phase(GameFlow.Phase.SEA))
	host.on_event(_phase(GameFlow.Phase.PORT))
	await _frames(3)
	assert_null(host._battle_scene, "进海随即离开：两步都不做")
	assert_null(host._spare_battle_hud)


func test_spare_hud_ignores_input_at_sea() -> void:
	var host: CombatViewHost = _host()
	await _enter_sea(host)
	var spare: HdBattleHud = host._spare_battle_hud
	assert_true(is_instance_valid(spare), "进海后预建了海战面板")
	assert_not_null(host._battle_scene, "进海后预载了海战场景")
	assert_true(spare.is_inside_tree(), "面板已加进树、setup 过")
	assert_eq(spare.process_mode, Node.PROCESS_MODE_DISABLED, "等待期间停处理")
	assert_false(spare.visible, "等待期间整层不显示")
	assert_false(spare.root.visible)
	var heard: Array[String] = []
	spare.ui_sound.connect(func(kind: StringName) -> void: heard.append("音 %s" % kind))
	spare.command.connect(func(action: StringName, _v: int) -> void: heard.append("令 %s" % action))
	var center: Vector2 = Vector2(960, 540)
	for button: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		await _click(center, button)
	for code: Key in [KEY_ESCAPE, KEY_ENTER, KEY_UP, KEY_DOWN, KEY_SPACE]:
		await _key(code)
	assert_eq(heard, [] as Array[String], "海上的点击、按键都不让预建面板发声或发指令")
	var focus: Control = get_viewport().gui_get_focus_owner()
	assert_false(focus != null and spare.is_ancestor_of(focus), "预建面板不占焦点")
	assert_false(spare.visible, "按过键也仍不显示")
	host.clear()


func test_battle_adopts_spare_without_reentering_tree() -> void:
	var host: CombatViewHost = _host()
	await _enter_sea(host)
	var spare: HdBattleHud = host._spare_battle_hud
	var entered: Array[int] = [0]
	spare.tree_entered.connect(func() -> void: entered[0] += 1)
	_start_battle(host)
	assert_eq(host.battle_hud, spare, "开战直接用预建的面板")
	assert_eq(entered[0], 0, "不进出树，_ready 不会再跑一次")
	assert_null(host._spare_battle_hud, "交出后不再留着")
	assert_eq(spare.process_mode, Node.PROCESS_MODE_INHERIT, "接上后恢复处理")
	assert_true(spare.visible)
	assert_eq(spare.layer, 5, "层号与现场新建时一致")
	assert_eq(spare.root.theme, _ui.get_ui_theme(), "主题与界面同一份")
	assert_eq(spare.labeler, _ui.label, "文案格式化同一份")
	assert_gt(spare.get_index(), host.battle.get_index(), "排在视图之后，同层号时画在视图上面")
	var view: Hd2dBattleView = host.battle as Hd2dBattleView
	assert_eq(view.hud, spare, "视图接上了这块面板")
	await view.drain_events()
	await get_tree().process_frame
	assert_true(spare.root.visible, "首次推送后照常显示")
	host.clear()


func test_three_battles_do_not_leak_nodes() -> void:
	var host: CombatViewHost = _host()
	await _enter_sea(host)
	await _frames(3)
	var children: int = host.get_child_count()
	var nodes: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var seen: Array[int] = []
	for round: int in 3:
		var spare: HdBattleHud = host._spare_battle_hud
		assert_true(is_instance_valid(spare), "第 %d 场开战前有预建面板" % (round + 1))
		seen.append(spare.get_instance_id())
		_start_battle(host)
		assert_eq(host.battle_hud, spare)
		await (host.battle as Hd2dBattleView).drain_events()
		var ended: GameEvent = GameEvent.new()
		ended.type = &"combat.ended"
		host.on_event(ended)
		await _frames(8)
		assert_false(host.in_combat(), "第 %d 场退场完毕" % (round + 1))
	assert_eq(seen.size(), 3)
	assert_ne(seen[0], seen[1], "每场用一块新面板")
	assert_ne(seen[1], seen[2])
	await _frames(3)
	assert_eq(host.get_child_count(), children, "三场后宿主下的子节点数回到开战前")
	var after: float = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	assert_eq(after, nodes, "三场后节点总数回到开战前")
	host.on_event(_phase(GameFlow.Phase.PORT))
	await _frames(2)
	assert_null(host._spare_battle_hud, "离开海上释放预建面板")
	assert_null(host._battle_scene, "离开海上释放预载场景")
	assert_eq(host.get_child_count(), children - 1, "只少了那块预建面板")


func _host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var session: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	session.ctx = battle_session.ctx
	_ui = GameUi.new()
	add_child_autofree(_ui)
	_ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(session, GameInteraction.new(_ui, text), _ui, null)
	host.speed = 0.0
	return host


func _enter_sea(host: CombatViewHost) -> void:
	host.on_event(_phase(GameFlow.Phase.SEA))
	await _frames(3)


func _phase(phase: int) -> GameEvent:
	var event: GameEvent = GameEvent.new()
	event.type = &"app.phase_changed"
	event.data = {"phase": phase}
	return event


func _start_battle(host: CombatViewHost) -> void:
	var event: GameEvent = GameEvent.new()
	event.type = &"combat.started"
	host.on_event(event)


func _frames(count: int) -> void:
	for _i: int in count:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		get_viewport().push_input(event)
		await get_tree().process_frame


func _click(point: Vector2, button: MouseButton) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	get_viewport().push_input(motion)
	await get_tree().process_frame
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		var mask: MouseButtonMask = (
			MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
		)
		event.button_mask = mask if pressed else 0
		event.position = point
		event.global_position = point
		get_viewport().push_input(event)
		await get_tree().process_frame
