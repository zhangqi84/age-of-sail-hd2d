# MOD06 pub.gamble：肖像R16383在确认前；洗208R52→首牌→下注扣款→手牌→结算。
# DOS只有选择1停牌，取消FF继续HIT；所有重玩/退出均保留已结算现金及随机。
class_name BlackjackFlow
extends RefCounted


static func run(ctx: FlowContext) -> void:
	var economy: EconomyService = ctx.services.economy
	if IntOps.s32(economy.get_money()) < 10:
		return
	var before: int = IntOps.s32(economy.get_money())
	# 中文33B09..33B44：R(3FFFh)存BD76，随即经7CB9画出时再抽R(7)选零件组。
	var portrait: int = DialogPortrait.random_face(ctx.rng.main, &"pub.blackjack.portrait")
	var start: Choice = await PubGambleFlow.ask(ctx, TextRef.ui("pub.blackjack.start", [portrait]))
	if start.value != 1:
		return
	while true:
		await hand(ctx)
		if IntOps.s32(economy.get_money()) < 10:
			break
		var replay: Choice = await PubGambleFlow.ask(ctx, TextRef.ui("pub.blackjack.again"))
		if replay.value != 1:
			break
	PubGambleFlow.exit_message(ctx, before)


static func hand(ctx: FlowContext) -> void:
	var economy: EconomyService = ctx.services.economy
	var deck: Array[int] = BlackjackRules.shuffle(ctx.rng.main)
	await ctx.ui.show_text(TextRef.ui("pub.blackjack.first", [deck[0]]))
	var stake: int = await PubGambleFlow.bet(ctx, mini(500, IntOps.s32(economy.get_money())))
	economy.add_money(-stake, &"pub.blackjack.stake")
	var player: Array[int] = [deck[0], deck[2]]
	var dealer: Array[int] = [deck[1]]
	var cursor: int = 3
	var options: Array[MenuOption] = [
		MenuOption.make(0, TextRef.ui("pub.hit")), MenuOption.make(1, TextRef.ui("pub.stand"))
	]
	while BlackjackRules.total(player) < 21 and player.size() < 7:
		# 中文 339A9：“合计 {点数}”（978）；首参手牌供赌桌画牌，文本只用点数。
		await ctx.ui.show_text(
			TextRef.ui(
				"pub.blackjack.player", [player.duplicate(), BlackjackRules.total(player), stake]
			)
		)
		var choice: Choice = await ctx.ui.choose(MenuSpec.make(&"pub.blackjack.action", options))
		if not choice.cancelled and choice.value == 1:
			break
		player.append(deck[cursor])
		cursor += 1
	# 爆牌仍按原流程让庄家抽后序牌，不优化跳过。
	while BlackjackRules.total(dealer) < 17 and dealer.size() < 6:
		dealer.append(deck[cursor])
		cursor += 1
	var player_score: int = BlackjackRules.score(player)
	var dealer_score: int = BlackjackRules.score(dealer)
	var result: int = BlackjackRules.settle(
		IntOps.s32(economy.get_money()), stake, player, dealer, player_score, dealer_score
	)
	economy.add_money(result - IntOps.s32(economy.get_money()), &"pub.blackjack.settlement")
	var message: int = BlackjackRules.message(player, dealer, player_score, dealer_score)
	# A3 酒-14：末参本局赌注只供赌桌读数牌，文本不用（drop_args 后多出的参数不排版）。
	await ctx.ui.show_text(
		TextRef.ui("pub.blackjack.result", [player, dealer, message, result, stake])
	)
