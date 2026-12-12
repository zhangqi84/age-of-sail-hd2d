# 需求：REQ-M08-EXPLORE   验收：ACC-M08-EXPLORE
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	for site: DiscoveryState in state.discoveries:
		site.discovered = false
	state.discoveries[0].excluded = false
	state.discoveries[0].discovered = true
	state.discoveries[0].reported = false
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func dialog(ctx: FlowContext) -> WorldDialog:
	var world: WorldService = ctx.services.world
	return WorldDialog.new(ctx, world)


func show_answer() -> Dictionary:
	return {"expect": "show_text:ui:world.message"}


## ACC-M08-EXPLORE-C28
func test_collector_reward_and_report_bit_commit_without_rng() -> void:
	var ctx: FlowContext = context(
		[show_answer(), {"expect": "world.discovery.report", "choose": 0}, show_answer()]
	)
	ctx.data.rows_for_test(&"discoveries")[0]["difficulty"] = 100
	ctx.state.player.money = 599999999
	ctx.state.hero_fame[0].adventure = 49999
	await CollectorFlow.report(dialog(ctx), ctx.state.notables[0])
	assert_eq(ctx.state.player.money, 600000000)
	assert_eq(ctx.state.hero_fame[0].adventure, 50000)
	assert_true(ctx.state.discoveries[0].reported)
	assert_eq(ctx.rng.main.trace().size(), 0)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_eq(ui.texts.size(), 2)
	var message: int = ui.texts[1].args[0]
	assert_eq(message, 490)


## ACC-M08-EXPLORE-C28
func test_collector_cancel_keeps_money_fame_and_discovery() -> void:
	var ctx: FlowContext = context(
		[show_answer(), {"expect": "world.discovery.report", "cancelled": true}]
	)
	var before: Dictionary = ctx.state.to_dict()
	await CollectorFlow.report(dialog(ctx), ctx.state.notables[0])
	assert_eq(ctx.state.to_dict(), before)


## ACC-M08-EXPLORE-C33
## ACC-M08-EXPLORE-C34
func test_chart_completion_keeps_total_and_padding_and_pays_pending_once() -> void:
	var ctx: FlowContext = context([show_answer(), show_answer()])
	ctx.state.world.total_charted = 3300
	ctx.state.world.unreported_charted = 3
	ctx.state.world.charted_cells.fill(false)
	await CartographerFlow.report(dialog(ctx), ctx.state.notables[0])
	assert_eq(ctx.state.world.total_charted, 3300)
	assert_eq(ctx.state.world.unreported_charted, 0)
	assert_eq(ctx.state.world.charted_cells.count(true), 4050)
	assert_eq(ctx.state.player.money, 10300)
	assert_eq(ctx.state.hero_fame[0].adventure, 15)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C31
func test_cartographer_report_is_disabled_for_visit_even_when_empty() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "world.cartographer", "choose": 2},
			show_answer(),
			{"expect": "world.cartographer", "cancelled": true}
		]
	)
	ctx.state.notables[0].contract_condition_4 = true
	ctx.state.world.unreported_charted = 0
	var world: WorldService = ctx.services.world
	var result: FlowResult = await CartographerFlow.run(ctx, world, ctx.state.notables[0])
	assert_eq(result.kind, FlowResult.Kind.OK)
	var ui: ScriptedInteraction = ctx.ui._interaction
	assert_true(ui.menus[0].options[2].enabled)
	assert_false(ui.menus[1].options[2].enabled)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M08-EXPLORE-C30
func test_rumor_first_original_candidate_false_branch_preserves_south_bug() -> void:
	# 中文328B0：有目标直接显示492，没有英文版的前置句。
	var ctx: FlowContext = context([show_answer()])
	ctx.state.person(0).luck = 0
	ctx.rng.main.seed_state = 25
	ctx.state.discoveries[0].rumor = false
	await CollectorFlow.rumor(dialog(ctx))
	assert_eq(ctx.rng.main.trace().size(), 3)
	assert_eq(ctx.rng.main.trace()[0].tag, &"world.rumor.truth")
	assert_eq(ctx.rng.main.trace()[1].tag, &"world.rumor.longitude")
	assert_eq(ctx.rng.main.trace()[2].tag, &"world.rumor.latitude")
	assert_false(ctx.state.discoveries[0].rumor)
	var ui: ScriptedInteraction = ctx.ui._interaction
	# 492 参数：经度方位串、经度、纬度方位串、纬度；纬度方位保留原版错误半球。
	var latitude_side: TextRef = ui.texts[0].args[3]
	var message: int = ui.texts[0].args[0]
	assert_eq(message, 492)
	assert_eq(latitude_side.args, ["south"])


## ACC-M08-EXPLORE-C31
func test_cartographer_contract_requires_skill_and_confirm_before_switching() -> void:
	var no_skill: FlowContext = context([show_answer(), show_answer()])
	no_skill.state.person(0).skills.clear()
	var before: Dictionary = no_skill.state.to_dict()
	await CartographerFlow.contract(dialog(no_skill), no_skill.state.notables[0])
	assert_eq(no_skill.state.to_dict(), before)
	for accepted: bool in [false, true]:
		var ctx: FlowContext = context(
			[
				show_answer(),
				{"expect": "confirm:ui:world.confirm", "choose": 1 if accepted else 0},
				show_answer()
			]
		)
		ctx.state.person(0).skills.assign(["cartography"])
		ctx.state.notables[0].category = 1
		ctx.state.notables[0].contract_condition_4 = false
		ctx.state.notables[1].category = 1
		ctx.state.notables[1].contract_condition_4 = true
		ctx.state.world.unreported_charted = 21
		await CartographerFlow.contract(dialog(ctx), ctx.state.notables[0])
		assert_eq(ctx.state.notables[0].contract_condition_4, accepted)
		assert_eq(ctx.state.notables[1].contract_condition_4, not accepted)
		assert_eq(ctx.state.world.unreported_charted, 0 if accepted else 21)
		assert_eq(ctx.rng.main.trace().size(), 0)
