# 需求：REQ-M06-SERVICE   验收：ACC-M06-SERVICE、ACC-X-STAGED-CANCEL
extends GutTest

var scripted: ScriptedInteraction


func context(answers: Array[Dictionary]) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.player.money = 100
	state.rng.main.seed_state = 0
	state.rng.main.set_trace(true)
	var events: EventBus = EventBus.new()
	scripted = ScriptedInteraction.new(answers, fail_test)
	return FlowContext.new(state, data, scripted, events, Services.for_state(state, data, events))


## ACC-M06-SERVICE-C11
func test_entry_decline_consumes_portraits_without_stake_or_shuffle() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "confirm:ui:pub.blackjack.start", "choose": 0},
			{"expect": "confirm:ui:pub.dice.start", "choose": 0},
		]
	)
	await BlackjackFlow.run(ctx)
	await DiceFlow.run(ctx)
	# 中文33B09/33B44：黑杰克 R(3FFFh)→7CB9 R(7)；33E08..33E49：骰子两位对手交替各一组。
	var bounds: Array[int] = []
	for entry: RngTraceEntry in ctx.rng.main.trace():
		bounds.append(entry.bound)
	assert_eq(bounds, [16383, 7, 16383, 7, 16383, 7] as Array[int])
	assert_eq(ctx.state.player.money, 100)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C12
func test_blackjack_dos_cancel_hits_and_settlement_keeps_stake() -> void:
	# 冻结seed0洗牌首序44/23/31/17/13/43；玩家取消HIT后17，庄家两牌花牌21追加损失1注。
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:pub.blackjack.first"},
			{"expect": "input_number:ui:pub.bet", "choose": 20, "cancelled": true},
			{"expect": "input_number:ui:pub.bet", "choose": 20},
			{"expect": "show_text:ui:pub.blackjack.player"},
			{"expect": "pub.blackjack.action", "cancelled": true},
			{"expect": "show_text:ui:pub.blackjack.player"},
			{"expect": "pub.blackjack.action", "choose": 1},
			{"expect": "show_text:ui:pub.blackjack.result"},
		]
	)
	await BlackjackFlow.hand(ctx)
	assert_eq(ctx.state.player.money, 60)
	assert_eq(ctx.rng.main.trace().size(), 208)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C14
func test_dice_cancel_ends_selection_before_index_and_locks_only_pending_flags() -> void:
	var ctx: FlowContext = context([{"expect": "pub.dice.hold", "choose": 255, "cancelled": true}])
	var flags: Array[int] = [0, 1, 2, 0, 1]
	await DiceHandFlow.hold(ctx, flags)
	assert_eq(flags, [0, 2, 2, 0, 2])
	assert_eq(ctx.state.player.money, 100)
	assert_eq(ctx.rng.main.trace().size(), 0)


## ACC-M06-SERVICE-C15
func test_dice_no_hold_draws_fifteen_and_zero_conversion_does_not_resort() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "show_text:ui:pub.dice.hand"},
			{"expect": "confirm:ui:pub.dice.keep_hand", "choose": 0},
			{"expect": "pub.dice.hold", "cancelled": true},
			{"expect": "show_text:ui:pub.dice.hand"},
			{"expect": "confirm:ui:pub.dice.keep_hand", "choose": 0},
			{"expect": "pub.dice.hold", "cancelled": true},
			{"expect": "show_text:ui:pub.dice.hand"},
		]
	)
	var hand: Array[int] = await DiceHandFlow.run(ctx, 2)
	assert_eq(ctx.rng.main.trace().size(), 15)
	assert_eq(hand.size(), 5)
	for face: int in hand:
		assert_between(face, 1, 6)
	assert_eq(scripted.remaining(), 0)


## ACC-M06-SERVICE-C15
func test_npc_hold_marks_pairs_one_and_keeps_old_unmatched_flags() -> void:
	var flags: Array[int] = [2, 0, 2, 0, 1]
	DiceHandFlow.hold_npc([0, 0, 1, 2, 3], flags)
	assert_eq(flags, [1, 1, 2, 0, 1])


## ACC-M06-SERVICE-C11
## 中文 2C6B0..2C6CD：金币为 0 时先在右下画随机脸（7E15 抽 R(3FFFh)，再 7CB9 抽 R(7)），印 3F2h“没钱怎么赌。”再关窗，
## 不进赌桌菜单、不抽牌（契约 29，portrait-callsites.md 2C6B9）。
func test_zero_cash_draws_face_says_no_money_and_skips_menu() -> void:
	var ctx: FlowContext = context([{"expect": "show_text:ui:pub.message"}])
	ctx.state.player.money = 0
	var result: FlowResult = await PubGambleFlow.run(ctx, 0)
	assert_eq(result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(ctx.rng.main.trace().size(), 2, "只抽随机脸：R(3FFFh)、R(7)")
	assert_eq(scripted.menus.size(), 0)
	assert_eq(scripted.portraits.size(), 2, "画随机脸、关窗")
	assert_eq(scripted.remaining(), 0)


## A3 酒-14：离桌净输赢超过 500 且身上有钱才发短讯事件（原对白句改卡片），不再说话。
func test_exit_net_over_500_emits_notice_instead_of_text() -> void:
	var ctx: FlowContext = context([])
	ctx.state.player.money = 1700
	PubGambleFlow.exit_message(ctx, 1000)
	ctx.state.player.money = 1400
	PubGambleFlow.exit_message(ctx, 1000)
	ctx.state.player.money = 0
	PubGambleFlow.exit_message(ctx, 1000)
	var nets: Array[int] = []
	for event: GameEvent in ctx.events.history():
		if event.type == &"economy.gamble_settled":
			var net: int = event.data.get("net", 0)
			nets.append(net)
	assert_eq(nets, [700] as Array[int], "只有赢 700 那次；赢 400 不到门槛，输光不出")
	assert_eq(scripted.remaining(), 0, "不再说对白")
