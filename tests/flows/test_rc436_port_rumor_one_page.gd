# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE
# RC-436：酒客港口传闻 37“但是，”+经纬度+130“的{0:s}港你去过吗？”同一页显示，只等一次键。
extends GutTest

var ui: FacilityInteraction


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	ui = FacilityInteraction.new()
	return FlowContext.new(state, data, ui, events, Services.for_state(state, data, events))


func test_port_rumor_question_is_one_page() -> void:
	var ctx: FlowContext = context()
	var current: int = TaskNativeFlow.original_port(ctx, 0)
	assert_true(current >= 0)
	var identifier: int = TaskNativeFlow.original(ctx, "port", current + 1)
	assert_true(identifier >= 0)
	for location: PortLocation in ctx.state.port_locations:
		location.known = true
	var target: PortLocation = NationDomain.location(ctx.state, identifier)
	assert_not_null(target)
	target.known = false
	# R5 距离 1、R2 方向非 0：取当前港 +1 的港。
	ctx.rng.main = TestSequenceRng.new([1, 1])
	await PubTreatRumorFlow.port_rumor(FacilityDialog.new(ctx), 0)
	# 第 1 页问句、第 2 页特产（131）或无特产（742），不再有单独的 130 页。
	assert_eq(ui.texts.size(), 2)
	var page: TextRef = ui.texts[0]
	assert_eq(page.id, &"ui:item.concat")
	var lead: TextRef = page.args[0]
	assert_eq(lead.id, PubText.message(37).id)
	var rest: TextRef = page.args[1]
	assert_eq(rest.id, &"ui:item.concat")
	var reading: TextRef = rest.args[0]
	assert_eq(reading.id, ItemUseFlow.port_reading(ctx, identifier).id)
	var question: TextRef = rest.args[1]
	assert_eq(question.id, PubText.message(130).id)
	for shown: TextRef in ui.texts:
		assert_ne(shown.id, PubText.message(130).id)
