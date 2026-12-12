# 需求：REQ-M13-PRESENT   验收：ACC-M13-PRESENT
# ART-12 契约 29 第二批：公共对话入口按消息号画参谋，交易所、赌场、天气按总表画说话人，印完即收起。
# 依据 docs/research/portrait-callsites.md 第六节；记录格式 [kind, id, slot, 调用时 texts.size()]。
extends GutTest

const LOWER: DialogPortrait.Slot = DialogPortrait.Slot.LOWER_RIGHT
const MATE: DialogPortrait.Kind = DialogPortrait.Kind.ADVISOR_MATE_FIRST
const ACCOUNTANT: DialogPortrait.Kind = DialogPortrait.Kind.ADVISOR_ACCOUNTANT_FIRST
const NONE: DialogPortrait.Kind = DialogPortrait.Kind.NONE

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


func test_world_dialog_landing_messages_are_spoken_by_mate_first_advisor() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:world.message"},
			{"expect": "confirm:ui:world.confirm", "choose": 1},
			{"expect": "show_text:ui:world.message"},
		]
	)
	var dialog: WorldDialog = WorldDialog.new(ctx, ctx.services.world as WorldService)
	var advisor: int = DialogPortrait.advisor(ctx.state, MATE)
	assert_true(await dialog.show(418))
	assert_true(await dialog.confirm(417))
	assert_true(await dialog.show(477), "收藏家等其他消息不画参谋")
	assert_eq(
		scripted.portraits,
		[
			[MATE, advisor, LOWER, 0],
			[NONE, -1, LOWER, 1],
			[MATE, advisor, LOWER, 1],
			[NONE, -1, LOWER, 1],
		],
		"确认题不计入 texts"
	)


func test_shipyard_and_harbor_pick_advisor_order_by_message() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "confirm:ui:shipyard.confirm", "choose": 1},
			{"expect": "show_text:ui:shipyard.message"},
			{"expect": "show_text:ui:harbor.message"},
		]
	)
	await ShipyardUi.message(ctx, 207)
	assert_true(await ShipyardUi.confirm(ctx, 209))
	await ShipyardUi.message(ctx, 204)
	assert_true(await HarborDialog.new(ctx).show(279))
	assert_eq(
		scripted.portraits,
		[
			[ACCOUNTANT, DialogPortrait.advisor(ctx.state, ACCOUNTANT), LOWER, 0],
			[NONE, -1, LOWER, 1],
			[MATE, DialogPortrait.advisor(ctx.state, MATE), LOWER, 1],
			[NONE, -1, LOWER, 1],
			[MATE, DialogPortrait.advisor(ctx.state, MATE), LOWER, 2],
			[NONE, -1, LOWER, 3],
		],
		"金币不够由会计说，旗舰确认与只剩旗舰由副官说，其余船坞提示不画"
	)


func test_market_sell_with_empty_hold_is_spoken_by_accountant() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:market.no_goods"}])
	for inventory: ShipInventory in ctx.state.inventories:
		inventory.cargo_goods_ids.assign([-1, -1, -1, -1, -1])
		inventory.cargo_amounts.assign([0, 0, 0, 0, 0])
	assert_true(ctx.services.economy.list_cargo().is_empty())
	await SellFlow.run(ctx, 0)
	assert_eq(
		scripted.portraits,
		[
			[ACCOUNTANT, DialogPortrait.advisor(ctx.state, ACCOUNTANT), LOWER, 0],
			[NONE, -1, LOWER, 1],
		]
	)


func test_gamble_without_money_draws_random_face_then_says_no_money() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:pub.message"}])
	ctx.state.player.money = 0
	var rng: TestSequenceRng = TestSequenceRng.new([7, 3])
	ctx.rng.main = rng
	assert_eq((await PubGambleFlow.run(ctx, 0)).kind, FlowResult.Kind.CANCELLED)
	assert_eq(rng.bounds, [0x3FFF, 7] as Array[int], "2C6B9 先抽随机脸：R(3FFFh)、7CB9 的 R(7)")
	assert_eq(
		scripted.portraits,
		[
			[DialogPortrait.Kind.RANDOM, 7 | 0xC000 | (3 << 16), LOWER, 0],
			[NONE, -1, LOWER, 1],
		]
	)


func test_weather_warning_is_spoken_by_officer_and_other_notices_by_advisor() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:world.weather_warning"},
			{"expect": "show_text:ui:world.weather_end"},
		]
	)
	var world: WorldService = ctx.services.world as WorldService
	var officer: int = ctx.state.player.hero_id
	await WorldWeatherFlow.say(ctx, world, "world.weather_warning", 340, [officer])
	await WorldWeatherFlow.say(ctx, world, "world.weather_end", 364)
	assert_eq(
		scripted.portraits,
		[
			[DialogPortrait.Kind.PERSON, officer, LOWER, 0],
			[NONE, -1, LOWER, 1],
			[MATE, DialogPortrait.advisor(ctx.state, MATE), LOWER, 1],
			[NONE, -1, LOWER, 2],
		]
	)
