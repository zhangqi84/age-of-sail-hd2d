# gdlint: disable=max-public-methods
# 需求：REQ-M13-INPUT   验收：ACC-M13-INPUT、ACC-X-DEVICE
# C1 第二步：删除忠实 2D 视图前，把 test_m5c_device_flows.gd 里 sea_travel、battle_and_duel 两组
# （test_touch_only_sea_travel_and_menu、test_pad_only_sea_travel_and_menu、
# test_touch_only_battle_command_and_duel_choice、test_pad_only_battle_command_and_duel_choice）
# 补到 HD 视图：海上用 Hd2dSeaView（sea.tscn），海战、单挑用 CombatViewHost 挂的 Hd2dBattleView、Hd2dDuelView
# 与 HD 面板（HdBattleHud、HdDuelHud）。每套只注入同一种设备的原生事件：触屏为
# Input.parse_input_event(InputEventScreenTouch)（保留引擎鼠标合成），手柄为 InputEventJoypadButton；
# 不调用 submit、不直接发面板信号。GUT 界面可能截获低层触点，被测 CanvasLayer 临时抬到 100。
extends GutTest

const TOP_LAYER: int = 100
const HD2D_SEA: PackedScene = preload("res://game/scenes/hd2d/sea.tscn")

var original_size: Vector2i
var _touch_panel_shown: bool = false


class SeaProbe:
	extends RefCounted
	var commands: Array[SeaCommand] = []

	func sea(view: Hd2dSeaView) -> void:
		commands.append(await view.request_input())


## 桌面版默认隐藏屏幕按键面板（travel_input.gd）；本文件测触屏按键，整份测试期间显式打开。
func before_all() -> void:
	_touch_panel_shown = TravelInput.show_touch_panel
	TravelInput.show_touch_panel = true


func after_all() -> void:
	TravelInput.show_touch_panel = _touch_panel_shown


func before_each() -> void:
	GameInputActions.register()
	original_size = get_window().size
	get_window().size = Vector2i(1280, 720)


func after_each() -> void:
	get_window().size = original_size
	await get_tree().process_frame


# ---------- 设备事件 ----------


func frames(count: int = 2) -> void:
	for index: int in count:
		await get_tree().process_frame


func touch_at(point: Vector2) -> void:
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		touch.position = point
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await frames(1)


func tap(control: Control) -> bool:
	await frames(2)
	assert_not_null(control, "触点目标必须存在")
	if control == null:
		return false
	assert_true(control.is_visible_in_tree(), "触点目标不可见：%s" % control)
	if not control.is_visible_in_tree():
		return false
	await touch_at(control.get_global_rect().get_center())
	await frames(2)
	return true


func pad(button: JoyButton) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventJoypadButton = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await frames(1)
	await frames(1)


## 只用十字键把焦点移到目标；方向取目标相对当前焦点的主方向，走不动时换另一轴。
func pad_focus(target: Control) -> bool:
	var stuck: int = 0
	for step: int in 60:
		var focus: Control = get_viewport().gui_get_focus_owner()
		if focus == target:
			return true
		if focus == null:
			return false
		var delta: Vector2 = (
			target.get_global_rect().get_center() - focus.get_global_rect().get_center()
		)
		var vertical: bool = absf(delta.y) >= absf(delta.x)
		if stuck > 0:
			vertical = not vertical
		var button: JoyButton
		if vertical:
			button = JOY_BUTTON_DPAD_UP if delta.y < 0 else JOY_BUTTON_DPAD_DOWN
		else:
			button = JOY_BUTTON_DPAD_LEFT if delta.x < 0 else JOY_BUTTON_DPAD_RIGHT
		await pad(button)
		stuck = stuck + 1 if get_viewport().gui_get_focus_owner() == focus else 0
	return get_viewport().gui_get_focus_owner() == target


func pad_press(target: Control) -> bool:
	var reached: bool = await pad_focus(target)
	assert_true(reached, "手柄焦点到不了：%s" % target)
	if not reached:
		return false
	await pad(JOY_BUTTON_A)
	return true


## 同一种设备“选中”一个按钮：触屏点它，手柄移焦点后按 A。
func choose(device: StringName, target: Control) -> bool:
	if device == &"touch":
		return await tap(target)
	return await pad_press(target)


func poll_until(condition: Callable, limit: int = 240) -> bool:
	for frame: int in limit:
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


# ---------- 海上：移动、功能菜单、肩键侧栏 ----------


func sea_view() -> Hd2dSeaView:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var owner: GameSession = GameSession.new(
		data, ScriptedInteraction.new([], fail_test), EventBus.new()
	)
	assert_true(owner.reset_title())
	var player: Fleet = owner.ctx.state.player_fleet()
	player.world_x = 14
	player.world_y = 12
	var world: WorldService = owner.ctx.services.world
	world.sea_origin = Vector2i(3, 2)
	var stage: Node3D = HD2D_SEA.instantiate()
	add_child_autofree(stage)
	var view: Hd2dSeaView = stage.get_node("View")
	view.configure(owner, null, 1000.0)
	view.enter(owner.ctx.state)
	# 只看设备输入：关掉无输入步（否则没按键时也会交空命令）。
	view.idle_steps = false
	view.controls._buttons.layer = TOP_LAYER
	return view


func sea_travel(device: StringName) -> void:
	var view: Hd2dSeaView = sea_view()
	await frames(2)
	var probe: SeaProbe = SeaProbe.new()
	probe.sea(view)
	await frames(2)
	# 向东一步。
	if device == &"touch":
		await tap(view.controls.find_child("direction_2", true, false) as Control)
	else:
		await pad(JOY_BUTTON_DPAD_RIGHT)
	assert_eq(probe.commands.size(), 1, "%s 海上移动" % device)
	if probe.commands.size() == 1:
		assert_eq(probe.commands[0].action, &"move")
		assert_eq(probe.commands[0].value, 2)
	# 打开功能菜单：触屏☰，手柄 Start。
	probe.sea(view)
	await frames(2)
	if device == &"touch":
		await tap(view.controls.find_child("menu", true, false) as Control)
	else:
		await pad(JOY_BUTTON_START)
	assert_eq(probe.commands.size(), 2, "%s 海上打开功能菜单" % device)
	if probe.commands.size() == 2:
		assert_eq(probe.commands[1].action, &"menu")
	# APP-1：手柄肩键打开海上侧栏人事（MENU27）与指令（MENU28，含主动战斗）。
	if device == &"pad":
		for row: Array in [
			[JOY_BUTTON_LEFT_SHOULDER, &"organization"], [JOY_BUTTON_RIGHT_SHOULDER, &"command"]
		]:
			probe.sea(view)
			await frames(2)
			var before: int = probe.commands.size()
			var button: JoyButton = row[0]
			var action: StringName = row[1]
			await pad(button)
			assert_eq(probe.commands.size(), before + 1, "手柄打开 %s" % action)
			if probe.commands.size() == before + 1:
				assert_eq(probe.commands[before].action, action)
	view.leave()
	await frames(1)


func test_touch_only_hd_sea_travel_and_menu() -> void:
	await sea_travel(&"touch")


func test_pad_only_hd_sea_travel_and_menu() -> void:
	await sea_travel(&"pad")


# ---------- 海战指令与单挑选择 ----------


func combat_host() -> CombatViewHost:
	var battle_session: BattleSession = CombatFixture.session([], fail_test)
	(battle_session.services.combat as CombatService)._battle = battle_session.battle
	var owner: GameSession = GameSession.new(
		battle_session.ctx.data, ScriptedInteraction.new([], fail_test), battle_session.ctx.events
	)
	owner.ctx = battle_session.ctx
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var text: GameTextBox = GameTextBox.new()
	add_child_autofree(text)
	var host: CombatViewHost = CombatViewHost.new()
	host.views = ViewSet.new(true)
	add_child_autofree(host)
	host.configure(owner, GameInteraction.new(ui, text), ui, null)
	host.speed = 0.0
	return host


func event_of(kind: StringName, data: Dictionary = {}) -> GameEvent:
	var message: GameEvent = GameEvent.new()
	message.type = kind
	message.data = data
	return message


func battle_and_duel(device: StringName) -> void:
	var host: CombatViewHost = combat_host()
	host.on_event(event_of(&"combat.started"))
	var battle: Hd2dBattleView = host.battle as Hd2dBattleView
	var battle_hud: HdBattleHud = host.battle_hud
	assert_not_null(battle_hud, "HD 皮肤下海战挂上面板")
	if battle == null or battle_hud == null:
		host.clear()
		return
	battle_hud.layer = TOP_LAYER
	await battle.drain_events()
	var combat: CombatService = host.session.ctx.services.combat
	var spec: BattleInputSpec = BattleInputSpec.new()
	spec.id = &"combat.command"
	spec.unit_uid = combat.list_visible_units()[0].id()
	for index: int in CommandRules.ACTIONS.size():
		spec.options.append(MenuOption.make(index, TextRef.ui("common.yes"), index != 1))
	var commands: Array[BattleCommand] = []
	var ask: Callable = func() -> void: commands.append(await battle.request_input(spec))
	ask.call()
	await frames(2)
	assert_true(battle.is_menu_waiting())
	assert_true(battle_hud.buttons.size() > 2, "指令按钮")
	if battle_hud.buttons.size() <= 2:
		host.clear()
		return
	assert_true(battle_hud.buttons[1].disabled, "第 2 个指令禁用")
	# 第 3 个指令（第 2 个禁用，手柄须跳过）。
	await choose(device, battle_hud.buttons[2])
	assert_true(await poll_until(func() -> bool: return commands.size() == 1))
	assert_eq(commands.size(), 1, "%s 海战指令" % device)
	if commands.size() == 1:
		assert_eq(commands[0].action, CommandRules.ACTIONS[2])
	host.on_event(
		event_of(
			&"combat.duel_started",
			{"player_id": 0, "opponent_id": 1, "naval": true, "mode": 1, "player_side": 0}
		)
	)
	var duel: Hd2dDuelView = host.duel as Hd2dDuelView
	var duel_hud: HdDuelHud = host.duel_hud
	assert_not_null(duel_hud, "HD 皮肤下单挑挂上面板")
	if duel == null or duel_hud == null:
		host.clear()
		return
	duel_hud.layer = TOP_LAYER
	await duel.drain_events()
	var choices: DuelInputSpec = DuelInputSpec.new()
	choices.id = &"duel.attack"
	for index: int in 3:
		choices.options.append(MenuOption.make(index, TextRef.ui("common.yes")))
	var answers: Array[DuelCommand] = []
	var pick: Callable = func() -> void: answers.append(await duel.request_input(choices))
	pick.call()
	await frames(2)
	assert_true(duel.is_menu_waiting())
	assert_eq(duel_hud.buttons.size(), 3, "单挑攻击三项")
	if duel_hud.buttons.size() != 3:
		host.clear()
		return
	await choose(device, duel_hud.buttons[1])
	assert_true(await poll_until(func() -> bool: return answers.size() == 1))
	assert_eq(answers.size(), 1, "%s 单挑选择" % device)
	if answers.size() == 1:
		assert_eq(answers[0].action, &"choice")
		assert_eq(answers[0].value, 1)
	host.clear()
	await frames(1)


func test_touch_only_hd_battle_command_and_duel_choice() -> void:
	await battle_and_duel(&"touch")


func test_pad_only_hd_battle_command_and_duel_choice() -> void:
	await battle_and_duel(&"pad")
