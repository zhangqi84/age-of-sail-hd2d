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
	assert_eq(rows.size(), 4, "左键走、右键跑、方向键、船锚开菜单")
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
