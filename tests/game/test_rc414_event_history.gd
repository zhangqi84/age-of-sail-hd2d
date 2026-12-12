# 需求：REQ-M13-PRESENT   验收：无（RC-414 长时间运行对象数线性增长）
# EventBus 默认把每个事件留在历史里，生产会话从不清，游戏时间每走一步就永久多几个 GameEvent。
# 生产装配（GameMain 启动建会话）关掉历史；测试自建的总线默认照旧留历史。
extends GutTest

var main: GameMain
var result: FlowResult


func test_production_session_keeps_no_event_history() -> void:
	main = (load("res://game/main.tscn") as PackedScene).instantiate() as GameMain
	main.injected_data = GameData.load_from(SyntheticData.write_package())
	main.injected_interaction = ScriptedInteraction.new(
		[
			{"expect": "app.title", "choose": 3},
			{"expect": "confirm:ui:title.quit_confirm", "choose": 1}
		],
		fail_test
	)
	main.flow_finished.connect(func(value: FlowResult) -> void: result = value)
	add_child_autofree(main)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_not_null(main.session, "按生产路径建好了会话")
	if main.session == null:
		return
	var events: EventBus = main.session.ctx.events
	var before: int = Performance.get_monitor(Performance.OBJECT_COUNT)
	for index: int in 1000:
		events.emit(&"rc414.probe", {"index": index})
	var grown: int = Performance.get_monitor(Performance.OBJECT_COUNT) - before
	assert_eq(events.history().size(), 0, "生产总线不留历史")
	assert_lt(grown, 50, "发 1000 个事件对象数不涨（实际 +%d）" % grown)


func test_bus_keeps_history_by_default_for_tests() -> void:
	var events: EventBus = EventBus.new()
	events.emit(&"rc414.probe")
	assert_eq(events.history().size(), 1, "默认留历史，依赖它的测试不受影响")
	var quiet: EventBus = EventBus.new(false)
	var heard: Array[StringName] = []
	quiet.emitted.connect(func(event: GameEvent) -> void: heard.append(event.type))
	quiet.emit(&"rc414.probe")
	assert_eq(quiet.history().size(), 0)
	assert_eq(heard, [&"rc414.probe"] as Array[StringName], "关历史不影响订阅者")
