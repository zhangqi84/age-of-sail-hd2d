# 需求：REQ-M09-TASKS   验收：ACC-M09-TASKS（RC-116 现代化改动 DEC-MODERNIZE）
# 商会“工作介绍”同名委托按出现顺序加（一）（二），只出现一次的照原版；不算港名、不跑任务脚本。
extends GutTest


func _context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events, StoryService.new())
	)


## RC-116 现代化改动（DEC-MODERNIZE，用户 11-01 定）：同名委托按出现顺序加（一）（二），只出现一次的不加。
func test_same_kind_offers_get_order_index_and_single_kind_stays_plain() -> void:
	var ctx: FlowContext = _context()
	var values: Array[int] = ctx.state.story.public_values
	values[0] = 4
	values[1] = 0
	values[2] = 4
	var offers: Array[TaskOffer] = TaskRules.offers(ctx.state, 7)
	var indexes: Array[int] = []
	for offer: TaskOffer in offers:
		indexes.append(offer.duplicate_index)
	assert_eq(indexes, [1, 0, 2] as Array[int])
	var first: TextRef = TaskEntryFlow.offer_label(offers[0])
	assert_eq(first.id, &"ui:story.task_offer_index")
	var kind: TextRef = first.args[0]
	var order: TextRef = first.args[1]
	assert_eq(kind.args, [5])
	assert_eq(order.id, &"ui:common.cn_number.1")
	var second: TextRef = TaskEntryFlow.offer_label(offers[2])
	var second_order: TextRef = second.args[1]
	assert_eq(second_order.id, &"ui:common.cn_number.2")
	var single: TextRef = TaskEntryFlow.offer_label(offers[1])
	assert_eq(single.id, &"ui:story.task_offer")
	assert_eq(single.args, [1])
