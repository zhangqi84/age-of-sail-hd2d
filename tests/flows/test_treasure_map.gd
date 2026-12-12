# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


func context(answers: Array[Dictionary], money: int) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.party.item_ids.fill(-1)
	state.party.item_ids[0] = 89
	state.party.item_ids[1] = 80
	state.items[89].rating_or_discovery = 0
	state.items[80].rating_or_discovery = 1
	state.player.money = money
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M08-EXPLORE-C03
## ACC-M08-EXPLORE-C04
func test_cancel_and_exact_funds_both_consume_two_draws_and_preserve_bag() -> void:
	for accepted: int in [0, 1]:
		var answers: Array[Dictionary] = [
			{"expect": "confirm:ui:world.confirm", "choose": accepted}
		]
		if accepted == 1:
			answers.append({"expect": "show_text:ui:world.message"})
		var ctx: FlowContext = context(answers, 20000)
		assert_eq(TreasureMapFlow.first_map(ctx).id, 89)
		var world: WorldService = ctx.services.world
		var result: FlowResult = await TreasureMapFlow.run(ctx, world)
		assert_eq(result.kind, FlowResult.Kind.OK)
		assert_eq(ctx.state.player.money, 20000)
		assert_eq(ctx.state.party.item_ids[0], 89)
		assert_eq(ctx.rng.main.trace().size(), 2)
		assert_eq(ctx.rng.main.trace()[0].tag, &"world.map.longitude")
		assert_eq(ctx.rng.main.trace()[1].tag, &"world.map.latitude")


## ACC-M08-EXPLORE-C04
func test_paid_map_reports_coordinates_without_consuming_map() -> void:
	var answers: Array[Dictionary] = [{"expect": "confirm:ui:world.confirm", "choose": 1}]
	for index: int in 2:
		answers.append({"expect": "show_text:ui:world.message"})
	var ctx: FlowContext = context(answers, 20001)
	var world: WorldService = ctx.services.world
	var result: FlowResult = await TreasureMapFlow.run(ctx, world)
	assert_eq(result.kind, FlowResult.Kind.OK)
	assert_eq(ctx.state.player.money, 1)
	assert_eq(ctx.state.party.item_ids[0], 89)
	assert_eq(ctx.rng.main.trace().size(), 2)
	# 783 一框带四个片段：783、纬度（126/127）、经度（128/129）、784，各取单个度数。
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.remaining(), 0)
	var box: Array = ui.texts[1].args
	var message: int = box[0]
	assert_eq(message, 783)
	var pieces: Array[int] = []
	for index: int in range(1, box.size()):
		var piece: TextRef = box[index]
		assert_eq(piece.id, &"ui:world.fragment")
		var selector: int = piece.args[0]
		pieces.append(selector)
		assert_lte(piece.args.size(), 2)
	assert_eq([pieces[0], pieces[3]], [783, 784])
	assert_true(pieces[1] in [126, 127] and pieces[2] in [128, 129])
