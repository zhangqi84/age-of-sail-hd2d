# 需求：REQ-M11-APP   验收：ACC-M11-APP、ACC-M13-AUDIO
# RC-260：环境设定不再列“调低/调高”成对的菜单，改开设置面板；面板经 OptionsFlow.apply 改存档里的三项。
extends GutTest


func _context(script: Array[Dictionary]) -> FlowContext:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var input: ScriptedInteraction = ScriptedInteraction.new(script, fail_test)
	return FlowContext.new(state, null, input, EventBus.new(), Services.new())


func test_entry_opens_settings_once_and_returns_on_close() -> void:
	# 无界面驱动按“app.options 取消”作答（Interaction.open_settings 的默认），只问一次。
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var input: ScriptedInteraction = ScriptedInteraction.new(
		[{"expect": "app.options", "cancelled": true}], fail_test
	)
	var ctx: FlowContext = FlowContext.new(state, null, input, EventBus.new(), Services.new())
	var result: FlowResult = await OptionsFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(input.remaining(), 0)
	assert_true(input.menus[0].options.is_empty(), "不再列原版的成对菜单行")


func test_apply_saturates_both_gauges_and_keeps_other_fields() -> void:
	var ctx: FlowContext = _context([])
	var settings: SessionSettings = ctx.state.settings
	settings.enabled_option_0 = true
	settings.mouse_speed = 3
	settings.text_delay = 7
	OptionsFlow.apply(ctx, "scroll_range", 4)
	OptionsFlow.apply(ctx, "sea_delay", 12)
	assert_eq(settings.scroll_range, 4)
	assert_eq(settings.sea_delay, 10, "26632 饱和步进：最大 10")
	OptionsFlow.apply(ctx, "scroll_range", -3)
	assert_eq(settings.scroll_range, 0, "最小 0")
	OptionsFlow.apply(ctx, "mouse_speed", 0)
	assert_eq(settings.mouse_speed, 3, "DEC-OPTIONS-HIDDEN：滑鼠灵敏度不经面板改，存档原值保留")
	assert_true(settings.enabled_option_0, "表示效果不动")
	assert_eq(settings.text_delay, 7)


func test_music_toggle_keeps_original_guard() -> void:
	for query_present: bool in [false, true]:
		var ctx: FlowContext = _context([])
		ctx.state.settings.enabled_option_2 = true
		if query_present:
			ctx.music_can_toggle = MusicRequestState.new().can_toggle
		OptionsFlow.apply(ctx, "enabled_option_2", false)
		assert_true(ctx.state.settings.enabled_option_2, "中文265DC/265E3：不能切时保留原设置")
		assert_true(ctx.events.history().is_empty())
	var allowed: FlowContext = _context([])
	allowed.music_can_toggle = func() -> bool: return true
	allowed.state.settings.enabled_option_2 = true
	OptionsFlow.apply(allowed, "enabled_option_2", false)
	assert_false(allowed.state.settings.enabled_option_2)
	OptionsFlow.apply(allowed, "enabled_option_2", false)
	var changes: int = (
		allowed
		. events
		. history()
		. filter(func(event: GameEvent) -> bool: return event.type == &"audio.option_changed")
		. size()
	)
	assert_eq(changes, 1, "已是关时再关不重复发事件")


func test_gauges_show_original_percent_not_raw_bytes() -> void:
	# APP-11 中文26582：100*CA8/4、100*CA9/10、10*CA6。
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	for raw: int in 5:
		state.settings.mouse_speed = raw
		assert_eq(OptionsFlow.gauge(state.settings, 2), 25 * raw, "滑鼠灵敏度 100*v/4")
	state.settings.scroll_range = 10
	state.settings.sea_delay = 0
	assert_eq(OptionsFlow.gauge(state.settings, 3), 100)
	assert_eq(OptionsFlow.gauge(state.settings, 4), 0)
	state.settings.sea_delay = 200
	assert_eq(OptionsFlow.gauge(state.settings, 4), 100, "1000:92F7 夹到 0–100")
