# 验收：无（开局引导，用户 10-26 选定；RC1 已知问题 3）
# 设施命令灰掉时，菜单项带上“原因 / 下一步”说明；说明只读镜像 command_enabled，不改可用性与回答。
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ui: FacilityInteraction = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func test_no_active_ship_explains_reason_and_next_step() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = ctx.state.player_fleet()
	for ship: FleetShip in fleet.ships:
		ship.activity = 0
	var reason: Array[TextRef] = FacilityLockReason.of(ctx, &"market", &"buy", 0)
	assert_eq(reason.size(), 2)
	assert_eq(reason[0].id, &"ui:facility.locked.no_ship")
	assert_eq(reason[1].id, &"ui:facility.locked.no_ship_next")
	var pairs: Array[String] = ["pub/recruit_crew", "harbor/sail", "harbor/supply"]
	for pair: String in pairs:
		var parts: PackedStringArray = pair.split("/")
		var other: Array[TextRef] = FacilityLockReason.of(
			ctx, StringName(parts[0]), StringName(parts[1]), 0
		)
		assert_eq(other[0].id, &"ui:facility.locked.no_ship", "%s 也是没船" % pair)
	assert_true(FacilityLockReason.of(ctx, &"market", &"rate", 0).is_empty(), "可用的命令没有说明")


func test_menu_options_carry_hint_only_when_disabled() -> void:
	var ctx: FlowContext = context()
	for ship: FleetShip in ctx.state.player_fleet().ships:
		ship.activity = 0
	var ui: FacilityInteraction = FacilityInteraction.new()
	ui.choices = [Choice.cancel()]
	ctx.ui = UiPort.new(ui, ctx.rng)
	await FacilityMenuFlow.run(ctx, &"market", 0)
	var menu: MenuSpec = ui.menus[0]
	for option: MenuOption in menu.options:
		assert_eq(option.enabled, option.hint.is_empty(), "灰项才有说明：%s" % option.label.id)
	assert_eq(menu.options[0].hint[0].id, &"ui:facility.locked.no_ship")


func test_every_reason_key_has_text_in_both_locales() -> void:
	var keys: Array[String] = ["no_ship", "unavailable", "title"]
	for key: String in FacilityLockReason.KEYS.values():
		keys.append(key)
	for key: String in FacilityLockReason.WITH_NEXT:
		keys.append(key + "_next")
	for locale: String in ["zh_Hans", "zh_Hant"]:
		var text: TextService = TextService.load_from("res://content/text")
		text.set_locale(StringName(locale))
		for key: String in keys:
			var shown: String = text.plain(TextRef.ui("facility.locked.%s" % key, ["出航"]))
			assert_false(shown.begins_with("ui:"), "%s 有文案：%s" % [locale, key])
