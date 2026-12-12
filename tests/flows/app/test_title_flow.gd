# 需求：REQ-M11-APP   验收：ACC-M11-APP
extends GutTest


func test_title_cancel_settings_and_quit_denial_return_to_same_menu() -> void:
	var input: ScriptedInteraction = (
		ScriptedInteraction
		. new(
			[
				{"expect": "app.title", "cancelled": true},
				{"expect": "app.title", "choose": 2},
				{"expect": "app.options", "cancelled": true},
				{"expect": "app.title", "choose": 3},
				{"expect": "confirm:ui:title.quit_confirm", "choose": 0},
				{"expect": "app.title", "choose": 1},
			],
			fail_test
		)
	)
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	assert_true(session.reset_title())
	var result: FlowResult = await TitleFlow.run(session)
	var phase: String = result.data.get("phase", "")
	assert_eq(phase, "new_game")
	var opened: Array = input.menus.map(func(menu: MenuSpec) -> StringName: return menu.id)
	assert_true(opened.has(&"app.options"), "RC-260：标题画面的环境设定打开设置面板（无界面驱动按 app.options 作答）")
	assert_false(input.menus[0].cancellable)
	assert_eq(input.remaining(), 0)


func test_mobile_omits_only_slot_three() -> void:
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "app.title", "choose": 1}], fail_test
	)
	var session: GameSession = GameSession.new(
		GameData.load_from(SyntheticData.write_package()), input, EventBus.new()
	)
	session.supports_quit = false
	assert_true(session.reset_title())
	await TitleFlow.run(session)
	assert_eq(input.menus[0].options.size(), 3)
	assert_eq(input.menus[0].options[2].value, 2)
