# 需求：REQ-M06-SERVICE、REQ-M02-TEXT   验收：ACC-M06-SERVICE、ACC-X-CONTENT
# DEC-2026-10-21：图块组 4（中国）的教会改为道观，只换台词，功能、随机与数值不变。
extends GutTest

var ui: FacilityInteraction


func context(tileset: int) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	data.rows_for_test(&"ports")[0]["tileset_id"] = tileset
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func _ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for ref: TextRef in ui.texts:
		result.append(ref.id)
	return result


func test_taoist_prayer_and_donation_swap_lines_but_keep_rng_and_money() -> void:
	for tileset: int in [0, 4]:
		var ctx: FlowContext = context(tileset)
		ctx.services.economy.hero().nation_id = 0
		ctx.services.economy.hero().luck = 30
		ctx.state.player.money = 1000
		var rng: TestSequenceRng = TestSequenceRng.new([1, 1])
		ctx.rng.main = rng
		await ChurchPrayFlow.run(ctx, 0)
		ui.choices = [Choice.answer(100)]
		await ChurchDonateFlow.run(ctx, 0)
		assert_eq(rng.bounds, [2, 5], "随机次序不变")
		assert_eq(ctx.state.player.money, 900)
		var original: FacilityDialog = FacilityDialog.new(ctx)
		original.church_tileset = 0
		var expected: Array[StringName] = [original.church_text(92).id, original.church_text(95).id]
		if tileset == 4:
			expected.assign([&"ui:facility.taoist.pray", &"ui:facility.taoist.thanks_generous"])
		assert_eq(_ids(), expected)
		var prompt: TextRef = ui.number_prompts[0]
		assert_eq(
			prompt.id, &"ui:facility.taoist.donate" if tileset == 4 else original.church_text(93).id
		)


func test_taoist_refusal_and_farewell_follow_tileset_four_only() -> void:
	for tileset: int in [2, 4]:
		var ctx: FlowContext = context(tileset)
		# 组 2 清真寺拒绝非伊斯兰国主角，组 4 道观（沿用教会判定）拒绝伊斯兰国主角。
		ctx.services.economy.hero().nation_id = 0 if tileset == 2 else 2
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		await ChurchPrayFlow.run(ctx, 0)
		await FacilityMenuFlow._farewell(ctx, &"church", 0)
		assert_eq(rng.bounds, [])
		if tileset == 4:
			assert_eq(_ids(), [&"ui:facility.taoist.refuse", &"ui:facility.taoist.farewell"])
		else:
			assert_eq(_ids(), [FacilityText.message(802).id, FacilityText.message(808).id])


func test_taoist_name_and_speaker_keys_resolve_in_both_locales() -> void:
	# 名牌、HD 标题与店员称呼都取 icon_key（#442）：组 4 为 church_taoist。
	assert_eq(FacilityView.icon_key(&"church", 4), &"church_taoist")
	assert_eq(FacilityView.icon_key(&"church", 2), &"church_islamic")
	var service: TextService = TextService.new()
	service._load_directory("res://content/text/ui", true)
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		service.set_locale(locale)
		Diagnostics.clear()
		var refs: Array[TextRef] = [
			TextRef.ui("facility.name.church_taoist"),
			TextRef.ui("facility.speaker", [&"church_taoist"])
		]
		for code: int in FacilityText.TAOIST:
			refs.append(FacilityText.church(code, 4))
		for ref: TextRef in refs:
			var text: String = service.plain(ref)
			assert_false(text.is_empty() or text.begins_with("ui:"), String(ref.id))
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))


## 缺口 #11 还原原版：宗教不符在进门时就拒绝，不开菜单、不说告别。
func test_mismatched_religion_is_refused_at_the_door() -> void:
	for tileset: int in [2, 4]:
		var ctx: FlowContext = context(tileset)
		ctx.services.economy.hero().nation_id = 0 if tileset == 2 else 2
		var rng: TestSequenceRng = TestSequenceRng.new([])
		ctx.rng.main = rng
		var result: FlowResult = await FacilityMenuFlow.run(ctx, &"church", 0)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ui.menus.size(), 0, "不进菜单")
		assert_eq(rng.bounds, [])
		if tileset == 4:
			assert_eq(_ids(), [&"ui:facility.taoist.refuse"])
		else:
			assert_eq(_ids(), [FacilityText.message(802).id])


func test_matching_religion_still_opens_the_menu() -> void:
	var ctx: FlowContext = context(2)
	ctx.services.economy.hero().nation_id = 2
	await FacilityMenuFlow.run(ctx, &"church", 0)
	assert_eq(ui.menus.size(), 1)
	var menu: MenuSpec = ui.menus[0]
	assert_eq(menu.id, &"facility.church")
