# 验收：无（A2 海上定稿帧 14、17、20：登陆、离开、赠礼、掠夺的确认改带纯问句卡；只换表现，作答不变）
extends GutTest


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.inventories[0].food = 40
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func landing(ctx: FlowContext) -> LandingFlow:
	var world: WorldService = ctx.services.world
	return LandingFlow.new(ctx, world, 0, 1)


func cards(ctx: FlowContext) -> Array[ConfirmCardSpec]:
	return (ctx.ui._interaction as ScriptedInteraction).confirm_cards


func advisor(ctx: FlowContext) -> Person:
	return ctx.state.person(
		DialogPortrait.advisor(ctx.state, DialogPortrait.Kind.ADVISOR_MATE_FIRST)
	)


func message_of(card: ConfirmCardSpec) -> int:
	var message: int = card.ask.args[0]
	return message


## 帧 15→16：登陆确认是带参谋头像的纯问句卡，默认选“是”；答“否”不登陆。
func test_landing_confirm_is_an_advisor_question_card() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:world.confirm", "choose": 0}])
	await landing(ctx).run()
	var card: ConfirmCardSpec = cards(ctx)[0]
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(card.ask.id, &"ui:sea.land.ask", "合成数据的登陆点是村落：卡上是一句问句")
	assert_eq(card.badge_person, advisor(ctx), "卡左是参谋")
	assert_false(card.default_no)
	assert_eq(ctx.state.voyage.current_landing_site_id, -1, "答否不登陆")


## 帧 17：赠礼卡左放食物图标、不放人物；卡上是一句带消耗的问句。
func test_gift_card_carries_the_food_icon() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:world.gift_confirm", "choose": 1},
			{"expect": "show_text:ui:world.message"}
		]
	)
	await landing(ctx).gift()
	var card: ConfirmCardSpec = cards(ctx)[0]
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(card.ask.id, &"ui:sea.gift.ask", "一句带消耗的问句")
	assert_eq(card.ask.args, [2])
	assert_eq(card.badge, LandingFlow.GIFT_BADGE)
	assert_null(card.badge_person)
	assert_false(card.default_no)
	assert_eq(ctx.state.inventories[0].food, 20, "作答照旧生效")


## 掠夺有损失：卡上默认选“否”；答“否”什么都不发生。
func test_plunder_card_defaults_to_no() -> void:
	var ctx: FlowContext = context([{"expect": "confirm:ui:world.confirm", "choose": 0}])
	await landing(ctx).plunder()
	var card: ConfirmCardSpec = cards(ctx)[0]
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(message_of(card), 436)
	assert_true(card.default_no)
	assert_eq(card.badge_person, advisor(ctx))
	assert_eq(ctx.state.inventories[0].food, 40)


## 帧 20：村落菜单“出航”的确认同样是参谋问句卡；答“是”离开。
func test_leaving_land_asks_with_a_question_card() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "world.village", "choose": 3},
			{"expect": "confirm:ui:world.confirm", "choose": 1}
		]
	)
	await landing(ctx).menu(true)
	var card: ConfirmCardSpec = cards(ctx)[0]
	assert_eq(card.layout, ConfirmCardSpec.LAYOUT_QUESTION)
	assert_eq(card.ask.id, &"ui:sea.depart.ask")
	assert_false(card.default_no)
	assert_false(ctx.state.voyage.anchored)
