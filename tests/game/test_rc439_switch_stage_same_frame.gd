# 需求：REQ-M13-PRESENT   验收：无（RC-439，RC-437 同类预防：换阶段时旧舞台留在场景树里到帧末，发信号的视图当帧还能取到视口）
# 出处：RC-439（RC-437 同类排查（主导 2026-11-30 批准甲案））。舞台里的节点发信号 → 流程当帧走到换阶段 → 组合根 switch_stage
# 若当场把旧舞台移出场景树，回到发信号的函数后 get_viewport() 为空：调试版报脚本错误，发布版访问冲突。
# A1：生涯结局统计卡上用键盘确认“回到标题”（EndingView._input 先推进、后吃掉按键）。
# A2：旅行输入提交一步后吃掉按键（TravelInput._unhandled_input），这一步当帧换了阶段。
extends GutTest

var main: GameMain


func _boot() -> void:
	var packed: PackedScene = load("res://game/main.tscn")
	main = packed.instantiate() as GameMain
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


func _key(keycode: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	return event


func test_old_stage_stays_in_tree_until_frame_end_and_is_inert() -> void:
	await _boot()
	main.switch_stage(GameFlow.Phase.PORT)
	var old_stage: Node = main.stage
	var old_view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	assert_not_null(old_view)
	main.switch_stage(GameFlow.Phase.SEA)
	assert_ne(main.stage, old_stage)
	assert_eq(main.stage.name, &"Sea", "新舞台名字不受旧舞台影响")
	assert_true(old_view.is_inside_tree(), "旧舞台当帧仍在场景树里")
	assert_true(old_stage.is_queued_for_deletion(), "旧舞台已排队释放")
	assert_false(old_view._active, "旧视图已离场，不再接输入")
	assert_false(old_view.controls.is_waiting(), "旧视图的旅行输入不在等输入")
	assert_null(main.interaction.city_view)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(old_stage), "旧舞台帧末释放，不多留一帧")


func test_port_to_port_switch_keeps_new_stage_name() -> void:
	await _boot()
	main.switch_stage(GameFlow.Phase.PORT)
	main.switch_stage(GameFlow.Phase.PORT)
	assert_eq(main.stage.name, &"Port", "同名舞台连着换（港内读港内档）新舞台不被改名")
	await get_tree().process_frame


func test_a2_travel_input_step_that_switches_phase_same_frame() -> void:
	await _boot()
	main.switch_stage(GameFlow.Phase.PORT)
	var view: Hd2dCityView = main.interaction.city_view as Hd2dCityView
	var controls: TravelInput = view.controls
	controls.continuous = false
	controls.set_paused(false)
	controls.waiting = true
	var steps: Array[StringName] = []
	# 与 RC-437 相同：这一步让流程当帧走到结局阶段（剧情 F4 → GAME_OVER → GameFlow.change）。
	controls.answered.connect(
		func(action: StringName, _value: int) -> void:
			steps.append(action)
			main.switch_stage(GameFlow.Phase.ENDING),
		CONNECT_ONE_SHOT
	)
	controls._unhandled_input(_key(KEY_RIGHT))
	assert_eq(steps, [&"move"] as Array[StringName], "方向键交了一步")
	assert_true(main.stage.get_node("View") is EndingStageBase, "已换到结局舞台")
	assert_true(controls.is_inside_tree(), "提交之后吃掉按键时旅行输入仍在场景树里")
	await get_tree().process_frame


func test_a1_career_card_keyboard_confirm_returns_to_title_same_frame() -> void:
	await _boot()
	main.switch_stage(GameFlow.Phase.ENDING)
	var view: EndingView = main.stage.get_node("View") as EndingView
	assert_not_null(view)
	# 统计卡在场、正等玩家确认（生涯结局最后一段）。
	view._root.show()
	view._card = PanelContainer.new()
	view._root.add_child(view._card)
	view.playing = true
	view._waiting = true
	var advanced: Array[int] = []
	# advanced 一发，play 返回 → EndingFlow 返回 RETURN_TO_TITLE → 当帧换回标题。
	view.advanced.connect(
		func() -> void:
			advanced.append(1)
			main.switch_stage(GameFlow.Phase.TITLE),
		CONNECT_ONE_SHOT
	)
	view._input(_key(KEY_ENTER))
	assert_eq(advanced.size(), 1, "回车推进了统计卡")
	assert_eq(main.stage.name, &"Title", "已换回标题舞台")
	assert_true(view.is_inside_tree(), "推进之后吃掉按键时结局视图仍在场景树里")
	assert_false(view.playing, "旧结局视图已离场")
	await get_tree().process_frame
