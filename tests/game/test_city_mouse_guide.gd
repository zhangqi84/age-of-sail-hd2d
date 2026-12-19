# 需求：REQ-M13-INPUT   验收：无（用户 2026-11-24：城市左键走、右键跑，菜单走右下船锚，首次说明一次）
# 城市里命令列收起时鼠标右键不被界面消费，按下、松开都原样到视图；展开时右键收起且不漏。说明卡只出一次。
extends GutTest

var _hud: GameHud
var _probe: Probe
var _size: Vector2i


class Probe:
	extends Node
	var seen: Array[bool] = []

	func _unhandled_input(event: InputEvent) -> void:
		var click: InputEventMouseButton = event as InputEventMouseButton
		if click != null and click.button_index == MOUSE_BUTTON_RIGHT:
			seen.append(click.pressed)


class Asked:
	extends ScriptedInteraction

	func _init() -> void:
		super([], Callable())

	func choose(menu: MenuSpec) -> Choice:
		menus.append(menu)
		return Choice.answer(0)


func before_each() -> void:
	_size = get_tree().root.size
	GameInputActions.ensure()
	get_tree().root.size = Vector2i(1920, 1080)
	_probe = Probe.new()
	add_child_autofree(_probe)
	_hud = GameHud.new()
	add_child_autofree(_hud)
	_hud.set_skin(Theme.new(), ArtResolver.new())
	_hud.city_menu.busy = func() -> bool: return false
	_hud.set_phase(GameFlow.Phase.PORT)


func after_each() -> void:
	get_tree().root.size = _size


func _right(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_RIGHT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		get_viewport().push_input(event)


func test_right_click_reaches_city_when_menu_closed() -> void:
	_right(Vector2(700, 500))
	assert_false(_hud.city_menu.open, "右键不唤出命令列")
	assert_eq(_probe.seen, [true, false] as Array[bool], "按下、松开都到视图")


func test_right_click_only_closes_when_menu_open() -> void:
	_hud.set_menu_open(true)
	_right(Vector2(700, 500))
	assert_false(_hud.city_menu.open, "展开时右键收起")
	assert_does_not_have(_probe.seen, true, "收起那一下的按下不漏到城市")


func test_guide_card_shown_once() -> void:
	var asked: Asked = Asked.new()
	assert_true(await CityGuide.present(asked, false, &"mouse"))
	assert_eq(asked.menus.size(), 1)
	var card: InfoCardSpec = asked.menus[0] as InfoCardSpec
	assert_not_null(card, "用现有信息卡")
	assert_eq(card.placement, InfoCardSpec.PLACE_CENTER)
	var rows: Array = card.sections[0]["rows"]
	assert_eq(rows.size(), 6, "左键走、右键跑、方向键、地图快捷键、舰队快捷键、船锚开菜单")
	assert_false(await CityGuide.present(asked, true, &"mouse"), "看过不再出")
	assert_eq(asked.menus.size(), 1)


func test_guide_text_follows_device() -> void:
	var first: Dictionary[StringName, String] = {
		&"mouse": "city_guide.walk",
		&"keyboard": "city_guide.walk",
		&"controller": "city_guide.pad_stick",
		&"touch": "city_guide.touch_walk",
	}
	for device: StringName in first:
		var rows: Array = CityGuide.card(device).sections[0]["rows"]
		var head: TextRef = rows[0]
		assert_eq(head.id, TextRef.ui(first[device]).id, str(device))


func test_walk_flow_explains_before_first_input() -> void:
	var order: Array[String] = []
	var ctx: FlowContext = FlowContext.new(
		GameState.from_dict(SyntheticData.state_dict()),
		GameData.load_from(CityFixture.package()),
		Asked.new(),
		EventBus.new(),
		Services.new()
	)
	var other: GameState = GameState.from_dict(SyntheticData.state_dict())
	ctx.city_guide = func() -> void:
		order.append("guide")
		ctx.state = other
	var exit: CityExit = await CityWalkFlow.new().run(ctx, null)
	assert_eq(order, ["guide"] as Array[String], "先说明再等输入")
	assert_eq(exit.flow_result.kind, FlowResult.Kind.LOAD_REQUESTED, "说明期间换了局就展开旧流程")


## GameMain 接线：绑定后第一次进城说明一次并存盘，之后改别的设置也不会写回没看过。
func test_game_main_wires_guide_and_keeps_flag() -> void:
	var main: GameMain = await _boot()
	assert_false(main.session.city_guide.is_valid(), "脚本启动不自动绑定")
	CityGuide.attach(main, false)
	assert_true(main.session.city_guide.is_valid(), "正常启动绑定")
	main.preferences["city_guide_seen"] = false
	var asked: Asked = Asked.new()
	main.session.interaction = asked
	assert_true(main.session.adopt(GameState.from_dict(SyntheticData.state_dict())))
	assert_true(main.session.ctx.city_guide.is_valid(), "采用状态时交给流程")
	await main.session.ctx.city_guide.call()
	await main.session.ctx.city_guide.call()
	assert_eq(asked.menus.size(), 1, "只说明一次")
	assert_true(_saved(main, "city_guide_seen"), "存盘")
	var next: Dictionary = main.presentation.preferences.duplicate(true)
	next["text_speed"] = 2
	main.presentation._save_preferences(next)
	assert_true(_saved(main, "city_guide_seen"), "改别的设置不写回没看过")
	var now: bool = main.preferences["city_guide_seen"]
	assert_true(now)


## 单挑引导、结局的标记同一条路径（修前同样会被设置面板的旧副本写回）。
func test_other_seen_flags_survive_settings_change() -> void:
	var main: GameMain = await _boot()
	main._remember_duel_tutorial()
	main._remember_ending("main_0")
	var next: Dictionary = main.presentation.preferences.duplicate(true)
	next["text_speed"] = 4
	main.presentation._save_preferences(next)
	assert_true(_saved(main, "duel_tutorial_seen"))
	assert_true(main.ending_seen("main_0"))


## 玩家反馈 #3b / RCW-0266 / RCW-0267：首次城市操作说明卡透出地图与舰队快捷键，并随改键动态更新。
func test_guide_surfaces_harbor_map_shortcut_and_follows_rebind() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	GameInputBindings.reset()
	var rows: Array = CityGuide.card(&"mouse").sections[0]["rows"]
	var map_line: TextRef = rows[3]
	var fleet_line: TextRef = rows[4]
	assert_eq(text.plain(map_line), "M 键：打开／关闭海港与航海地图")
	assert_eq(text.plain(fleet_line), "F 键：打开舰队菜单")
	assert_eq(text.plain(TextRef.ui("bindings.app_harbor_map")), "海港／航海地图")
	assert_has(HdBindingPage.GROUPS[1][1], &"app_harbor_map", "海港／航海地图快捷键挂在移动设置组")
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_H
	key.physical_keycode = KEY_H
	key.pressed = true
	var rebound: Dictionary = GameInputBindings.rebind({}, &"app_harbor_map", "keyboard", key)
	var ok: bool = rebound["ok"]
	assert_true(ok, "允许改绑到空闲字母键")
	GameInputBindings.apply(rebound["keymaps"])
	var fkey: InputEventKey = InputEventKey.new()
	fkey.keycode = KEY_G
	fkey.physical_keycode = KEY_G
	fkey.pressed = true
	var rebound_f: Dictionary = GameInputBindings.rebind(
		rebound["keymaps"], &"app_fleet", "keyboard", fkey
	)
	var ok_f: bool = rebound_f["ok"]
	assert_true(ok_f, "允许改绑舰队快捷键到空闲字母键")
	GameInputBindings.apply(rebound_f["keymaps"])
	rows = CityGuide.card(&"mouse").sections[0]["rows"]
	map_line = rows[3]
	fleet_line = rows[4]
	assert_eq(text.plain(map_line), "H 键：打开／关闭海港与航海地图", "首次弹窗地图文案动态读取当前绑定键")
	assert_eq(text.plain(fleet_line), "G 键：打开舰队菜单", "首次弹窗舰队文案动态读取当前绑定键")
	GameInputBindings.reset()


## 玩家反馈 #3b / RCW-0266：港内按 M 开关海港地图；海上按 M 开关航海图（含推进排队与选格屏蔽）。
func test_harbor_map_hotkey_triggers_in_port_and_ignores_sea_or_blocked() -> void:
	GameInputBindings.reset()
	var port_input: TravelInput = TravelInput.new()
	port_input.sea = false
	port_input.continuous = true
	add_child_autofree(port_input)
	var received: Array[Array] = []
	port_input.answered.connect(
		func(action: StringName, value: int) -> void: received.append([action, value])
	)
	var press_m: Callable = func() -> void:
		var ev: InputEventKey = InputEventKey.new()
		ev.keycode = KEY_M
		ev.physical_keycode = KEY_M
		ev.pressed = true
		get_viewport().push_input(ev)
	# 菜单／主栏占用时阻断。
	port_input.waiting = true
	port_input.move_blocked = func() -> bool: return true
	press_m.call()
	await wait_process_frames(1)
	assert_true(received.is_empty(), "菜单占用时按 M 不触发海港地图")
	# 城内自由行走时按 M 直达 harbor_map。
	port_input.move_blocked = func() -> bool: return false
	press_m.call()
	await wait_process_frames(1)
	assert_eq(received.size(), 1)
	if not received.is_empty():
		var pair: Array = received[0]
		assert_eq(pair, [&"side_menu", TravelInput.SIDEBAR.find(&"harbor_map")])
	port_input.queue_free()
	await wait_process_frames(1)
	# 海上等待中与推进中按 M 均映射为 chart；选格模式屏蔽，停船优先不被覆盖。
	var sea_input: TravelInput = TravelInput.new()
	sea_input.sea = true
	add_child_autofree(sea_input)
	var sea_received: Array[Array] = []
	sea_input.answered.connect(
		func(action: StringName, value: int) -> void: sea_received.append([action, value])
	)
	sea_input.waiting = true
	press_m.call()
	await wait_process_frames(1)
	assert_eq(sea_received, [[&"chart", 0]], "海上等待态按 M 直达航海图")
	sea_received.clear()
	sea_input.waiting = false
	press_m.call()
	await wait_process_frames(1)
	sea_input.waiting = true
	await wait_process_frames(2)
	assert_eq(sea_received, [[&"chart", 0]], "海上推进中按 M 排队补发航海图")
	sea_received.clear()
	sea_input.set_map_mode(true)
	press_m.call()
	await wait_process_frames(1)
	assert_true(sea_received.is_empty(), "海上选格模式下按 M 不误开航海图")
	sea_input.set_map_mode(false)
	sea_input.steering.enabled = true
	sea_input.waiting = false
	sea_input.action_pressed(&"stop")
	press_m.call()
	sea_input.waiting = true
	await wait_process_frames(2)
	assert_eq(sea_received, [[&"stop", 0]], "自由转舵排队停船时按 M 不覆盖停船")
	sea_input.queue_free()
	await wait_process_frames(1)
	# 打开的 MapPanel 在防误触期后按 M 关闭。
	var panel: MapPanel = MapPanel.new()
	add_child_autofree(panel)
	panel._show()
	panel._accept_at = 0
	assert_true(panel.visible)
	press_m.call()
	await wait_process_frames(2)
	assert_false(panel._open, "海港地图打开时再按 M 关闭")
	panel.queue_free()
	await wait_process_frames(1)
	# 打开的 SeaChartView 全图按 M 关闭（走 _go_back -> host.cancel）。
	var ui: GameUi = GameUi.new()
	add_child_autofree(ui)
	ui.text_service = TextService.load_from("res://content/text")
	var chart_spec: SeaChartSpec = SeaChartSpec.new()
	chart_spec.id = SeaChartSpec.SELECT
	chart_spec.title = TextRef.ui("common.back")
	chart_spec.cell = Vector2i(10, 10)
	chart_spec.fleet_position = Vector2i(10 * SeaChartRules.CELL, 10 * SeaChartRules.CELL)
	chart_spec.charted.resize(SeaChartRules.ROWS * SeaChartRules.STRIDE)
	chart_spec.charted.fill(true)
	var tiles: PackedByteArray = PackedByteArray()
	tiles.resize(2160 * 1080)
	chart_spec.map = WorldMapDef.new(2160, 1080, tiles)
	var chart_done: Array[bool] = [false]
	var chart_cancelled: Array[bool] = [false]
	var open_chart: Callable = func() -> void:
		var answer: Choice = await ui.choose(chart_spec)
		chart_done[0] = true
		chart_cancelled[0] = answer.cancelled
	open_chart.call()
	await wait_process_frames(2)
	assert_true(ui.sea_chart.visible, "航海图全图已打开")
	press_m.call()
	await wait_process_frames(2)
	assert_true(chart_done[0] and chart_cancelled[0], "航海图打开时再按 M 关闭")
	if ui.active:
		ui.release_for_quit()
	ui.queue_free()
	await wait_process_frames(1)
	# 海上命令列展开时按 M 收列并发出 chart 请求；若海图钮禁用则忽略不崩。
	var hud: GameHud = GameHud.new()
	add_child_autofree(hud)
	hud.set_phase(GameFlow.Phase.SEA)
	var hud_req: Array[StringName] = []
	hud.sidebar_requested.connect(func(act: StringName) -> void: hud_req.append(act))
	hud.fleet_bar.chart_button.disabled = false
	hud.set_sea_open(true)
	press_m.call()
	await wait_process_frames(1)
	assert_false(hud.sea_menu.open, "命令列按 M 收起")
	assert_eq(hud_req, [&"chart"] as Array[StringName], "命令列按 M 发出 chart 请求")
	hud_req.clear()
	hud.fleet_bar.chart_button.disabled = true
	hud.set_sea_open(true)
	press_m.call()
	await wait_process_frames(1)
	assert_true(hud_req.is_empty(), "无测绘格时命令列按 M 不发 chart")


func _saved(main: GameMain, key: String) -> bool:
	var value: bool = main.settings.load_settings()[key]
	return value


func _boot() -> GameMain:
	var packed: PackedScene = load("res://game/main.tscn")
	var main: GameMain = packed.instantiate() as GameMain
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	return main
