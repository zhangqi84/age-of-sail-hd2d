# MOD06 pub.gamble：双肖像→确认；每局R2→下注协商→扣款→按先手掷骰→结算→额外R2。
# 保留选择FF只结束选择，不退注；仅局前确认和结算后的重玩确认可退出引擎。
class_name DiceFlow
extends RefCounted


static func run(ctx: FlowContext) -> void:
	var economy: EconomyService = ctx.services.economy
	if IntOps.s32(economy.get_money()) < 10:
		return
	var before: int = IntOps.s32(economy.get_money())
	var portraits: Array[int] = []
	for index: int in 2:
		# 中文33E08..33E49：两位对手各 R(3FFFh)→7CB9 的 R(7)，交替抽。
		portraits.append(DialogPortrait.random_face(ctx.rng.main, &"pub.dice.portrait"))
	var start: Choice = await PubGambleFlow.ask(ctx, TextRef.ui("pub.dice.start", portraits))
	if start.value != 1:
		return
	var order: int = 0
	while true:
		order = await round_play(ctx, order)
		ctx.rng.main.roll(2, &"pub.dice.round_speaker")
		if IntOps.s32(economy.get_money()) < 10:
			break
		var replay: Choice = await PubGambleFlow.ask(ctx, TextRef.ui("pub.dice.again"))
		if replay.value != 1:
			break
	PubGambleFlow.exit_message(ctx, before)


static func round_play(ctx: FlowContext, order: int) -> int:
	var economy: EconomyService = ctx.services.economy
	var speaker: int = ctx.rng.main.roll(2, &"pub.dice.speaker")
	await ctx.ui.show_text(TextRef.ui("pub.dice.bet_prompt", [speaker]))
	var maximum: int = mini(500, IntOps.s32(economy.get_money()))
	var stake: int = await PubGambleFlow.bet(ctx, maximum)
	var proposed: int = DiceRules.proposal(stake, ctx.rng.main)
	var accept: bool = false
	if proposed != stake:
		var answer: Choice = await PubGambleFlow.ask(ctx, TextRef.ui("pub.dice.raise", [proposed]))
		accept = answer.value == 1
	stake = DiceRules.negotiate(stake, proposed, accept, maximum, ctx.rng.main)
	economy.add_money(-stake, &"pub.dice.stake")
	var hands: Dictionary[int, Array] = {}
	for offset: int in 3:
		var role: int = (order + offset) % 3
		hands[role] = await DiceHandFlow.run(ctx, role, stake)
	var player: Array[int] = []
	var first: Array[int] = []
	var second: Array[int] = []
	player.assign(hands[2])
	first.assign(hands[0])
	second.assign(hands[1])
	var result: int = DiceCompare.compare(player, first, second)
	var settlement: Dictionary = DiceRules.settle(
		IntOps.s32(economy.get_money()), stake, result, order
	)
	var cash: int = settlement["cash"]
	economy.add_money(cash - IntOps.s32(economy.get_money()), &"pub.dice.settlement")
	await ctx.ui.show_text(TextRef.ui("pub.dice.result", [result, stake]))
	return settlement["order"]
