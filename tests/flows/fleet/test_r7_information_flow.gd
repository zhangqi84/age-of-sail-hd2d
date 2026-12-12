# 需求：REQ-M07-SUMMARY   验收：ACC-M07-SUMMARY、ACC-X-STAGED-CANCEL、ACC-X-RNG-BOUND
extends GutTest


class ReplacingInteraction:
	extends ScriptedInteraction
	var ctx: FlowContext
	var replace_at: StringName
	var replace_kind: int

	func choose(menu: MenuSpec) -> Choice:
		var answer: Choice = await super.choose(menu)
		if menu.id == replace_at:
			if replace_kind == 0:
				ctx.state = ctx.state.duplicate_state()
			elif replace_kind == 1:
				ctx.services = Services.for_state(ctx.state, ctx.data, ctx.events)
			else:
				ctx.state.calendar = Calendar.from_dict(ctx.state.calendar.to_dict())
		return answer


## R7:M07-SUMMARY-C22：商品建议必须进入持货列表，取消不写状态。
func test_goods_advice_opens_owned_goods_and_cancel_keeps_state() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	state.inventories[0].cargo_goods_ids[0] = 0
	state.inventories[0].cargo_amounts[0] = 9
	var ui: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.information", "choose": 5},
			{"expect": "fleet.information.goods", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		],
		fail_test
	)
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events)
	)
	var before: Dictionary = state.to_dict()
	var result: FlowResult = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ui.remaining(), 0)
	assert_eq(ui.menus.size(), 3)
	assert_eq(state.to_dict(), before)


## R7:M07-SUMMARY-C28：原发现卡查阅后回列表，取消仍不改发现flags。
func test_discovery_card_returns_to_list_without_writing_state() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.world.current_port_id = -1
	state.discoveries[99].rumor = true
	state.discoveries[99].discovered = true
	var ui: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "fleet.information", "choose": 6},
			{"expect": "fleet.information.discoveries", "choose": 99},
			{"expect": "fleet.information.discovery", "choose": 0, "wait_units": 20},
			{"expect": "fleet.information.discoveries", "cancelled": true},
			{"expect": "fleet.information", "cancelled": true}
		],
		fail_test
	)
	var events: EventBus = EventBus.new()
	var story: StoryService = StoryService.new()
	story.runner.text_context.colony_names[99] = "fixture:discovery-99-name"
	story.runner.text_context.colony_descriptions[99] = "fixture:discovery-99-description"
	var ctx: FlowContext = FlowContext.new(
		state, data, ui, events, Services.for_state(state, data, events, story)
	)
	var before: Dictionary = state.to_dict()
	var result: FlowResult = await InfoMenuFlow.run(ctx)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ui.remaining(), 0)
	assert_eq(state.to_dict(), before)
	assert_eq(ui.menus.size(), 5, "发现卡必须实际打开，不能跳过卡面断言")
	if ui.menus.size() == 5:
		var discovery_id: int = ui.menus[2].get("discovery_id")
		assert_eq(discovery_id, 99)
		var card: InfoPanelSpec = ui.menus[2] as InfoPanelSpec
		assert_eq(card.title.id, &"fixture:discovery-99-name")
		assert_eq(ui.menus[1].options[0].label.id, &"fixture:discovery-99-name")
		assert_eq(card.fields.size(), 1)
		if not card.fields.is_empty():
			var value: TextRef = card.fields[0]["value"]
			assert_eq(value.id, &"fixture:discovery-99-description")


## R7:M07-SUMMARY-C29：子列表/卡面等待后替换state/services/clock，即便取消仍优先LOAD。
func test_child_wait_replacement_takes_priority_over_cancel() -> void:
	for target: String in ["fleet.information.goods", "fleet.information.discovery"]:
		for kind: int in 3:
			var data: GameData = GameData.load_from(SyntheticData.write_package())
			var state: GameState = GameState.from_dict(SyntheticData.state_dict())
			state.world.current_port_id = -1
			state.inventories[0].cargo_goods_ids[0] = 0
			state.inventories[0].cargo_amounts[0] = 9
			state.discoveries[99].rumor = true
			state.discoveries[99].discovered = true
			var answers: Array[Dictionary] = []
			if target == "fleet.information.goods":
				answers.assign(
					[
						{"expect": "fleet.information", "choose": 5},
						{"expect": target, "cancelled": true}
					]
				)
			else:
				answers.assign(
					[
						{"expect": "fleet.information", "choose": 6},
						{"expect": "fleet.information.discoveries", "choose": 99},
						{"expect": target, "cancelled": true}
					]
				)
			var ui: ReplacingInteraction = ReplacingInteraction.new(answers, fail_test)
			var events: EventBus = EventBus.new()
			var ctx: FlowContext = FlowContext.new(
				state, data, ui, events, Services.for_state(state, data, events)
			)
			ui.ctx = ctx
			ui.replace_at = StringName(target)
			ui.replace_kind = kind
			var before: Dictionary = state.to_dict()
			var result: FlowResult = await InfoMenuFlow.run(ctx)
			assert_eq(result.kind, FlowResult.Kind.LOAD_REQUESTED)
			assert_eq(ui.remaining(), 0)
			assert_eq(state.to_dict(), before)
			ui.ctx = null
