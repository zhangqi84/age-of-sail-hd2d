# 需求：REQ-M06-SERVICE、REQ-M02-TEXT   验收：ACC-M06-SERVICE、ACC-X-CONTENT
# 酒馆赌博与请客回答按中文原版消息号绑定：结算台词与倍数分支一致，请客回答按名声分档。
extends GutTest


func _hand(values: Array) -> Array[int]:
	var cards: Array[int] = []
	cards.assign(values)
	return cards


func _check(player: Array[int], dealer: Array[int], expected: int) -> void:
	var p: int = BlackjackRules.score(player)
	var d: int = BlackjackRules.score(dealer)
	assert_eq(BlackjackRules.message(player, dealer, p, d), expected, str([player, dealer]))


func test_blackjack_outcome_message_follows_settlement_branches() -> void:
	# 牌号 0–51：点数 = 牌号 % 13 + 1；0 为 A，10 为 J。
	_check(_hand([0, 10]), _hand([5, 6]), 966)  # A+J 同花：五番二十一点
	_check(_hand([0, 9]), _hand([5, 6]), 968)  # A+10：两张都不是花牌
	_check(_hand([0, 12]), _hand([5, 6]), 967)  # A+K：二十一点
	_check(_hand([6, 19, 32]), _hand([5, 6]), 969)  # 三张 7
	_check(_hand([5, 6, 7]), _hand([5, 6]), 970)  # 同花 6、7、8
	_check(_hand([1, 2, 3, 14, 15]), _hand([5, 6]), 971)  # 五张未爆
	_check(_hand([9, 20]), _hand([5, 6]), 968)  # 普通胜
	_check(_hand([5, 6]), _hand([0, 10]), 972)
	_check(_hand([5, 6]), _hand([0, 12]), 973)
	_check(_hand([5, 6]), _hand([0, 9]), 974)
	_check(_hand([5, 6]), _hand([6, 19, 32]), 975)
	_check(_hand([5, 6]), _hand([5, 6, 7]), 976)
	_check(_hand([5, 6]), _hand([1, 2, 3, 14, 15]), 977)
	_check(_hand([9, 20]), _hand([9, 20]), 974)  # 平局按庄家胜


func test_blackjack_message_matches_win_and_loss_multipliers() -> void:
	# 同一手牌：消息号对应的倍数与 settle 的现金变化一致（下注 10、现金 1000）。
	const WIN: Dictionary = {966: 6, 967: 3, 968: 2, 969: 4, 970: 4, 971: 4}
	const LOSS: Dictionary = {972: 4, 973: 1, 974: 0, 975: 2, 976: 2, 977: 2}
	var rng: GameRng = GameRng.new()
	rng.seed_state = 7
	for index: int in 400:
		var deck: Array[int] = BlackjackRules.shuffle(rng)
		var player: Array[int] = deck.slice(0, 2 + index % 4)
		var dealer: Array[int] = deck.slice(8, 10 + (index >> 2) % 4)
		var p: int = BlackjackRules.score(player)
		var d: int = BlackjackRules.score(dealer)
		var code: int = BlackjackRules.message(player, dealer, p, d)
		var cash: int = BlackjackRules.settle(1000, 10, player, dealer, p, d)
		var expected: int = 1000 + 10 * (WIN.get(code, 0) - LOSS.get(code, 0))
		assert_eq(cash, expected, str([player, dealer, code]))


func test_treat_reply_tiers_follow_highest_fame() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	var ctx: FlowContext = FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)
	var fame: HeroFame
	for item: HeroFame in state.hero_fame:
		if item.id == state.player.hero_id:
			fame = item
	assert_not_null(fame)
	for values: Array in [[999, 0, 0], [0, 1000, 0], [0, 0, 4999], [5000, 0, 0]]:
		var trade: int = values[0]
		var piracy: int = values[1]
		var adventure: int = values[2]
		fame.trade = trade
		fame.piracy = piracy
		fame.adventure = adventure
		var args: Array = PubTreatFlow.reply_args(ctx)
		var best: int = maxi(maxi(trade, piracy), adventure)
		var code: int = args[0]
		assert_eq(code, 36 if best < 1000 else 132 if best < 5000 else 133)
		if code == 132:
			var title: TextRef = args[1]
			assert_eq(title.id, &"ui:pub.fame_title")
			assert_eq(title.args, [values.find(best)])
			assert_eq(args.size(), 4)
		elif code == 133:
			assert_eq(args.size(), 3)


func test_pub_bindings_render_in_both_locales_with_real_content() -> void:
	var directory: String = OS.get_environment("NEWKOUKAI2_DATA")
	if directory.is_empty():
		pending("本机真实内容包未配置；不能用合成原文代替实际目录")
		return
	var text: TextService = TextService.load_from(directory.path_join("text"))
	text._load_directory("res://content/text/ui", true)
	var refs: Array[TextRef] = [
		TextRef.ui("pub.blackjack.first", [12]),
		TextRef.ui("pub.blackjack.player", [[12, 13], 15]),
		TextRef.ui("pub.dice.hand", [2, [1, 2, 3, 4, 5], [0, 0, 0, 0, 0]]),
		TextRef.ui("pub.dice.hold", [1, 3]),
		TextRef.ui("pub.treat_reply", [36]),
		TextRef.ui("pub.treat_reply", [132, TextRef.ui("pub.fame_title", [2]), "若昂", "法雷尔"]),
		TextRef.ui("pub.treat_reply", [133, "若昂", "法雷尔"]),
	]
	for code: int in range(966, 978):
		refs.append(TextRef.ui("pub.blackjack.result", [[1], [2], code, 100]))
	for result: int in range(-1, 7):
		refs.append(TextRef.ui("pub.dice.result", [result, 10]))
	for locale: StringName in [&"zh_Hans", &"zh_Hant"]:
		text.set_locale(locale)
		Diagnostics.clear()
		for ref: TextRef in refs:
			var shown: String = text.plain(PresentationRefs.resolve(ref, null, null))
			assert_false(shown.is_empty() or shown.begins_with("ui:"), str(ref.id, ref.args))
		assert_true(text.plain(TextRef.ui("pub.blackjack.player", [[12, 13], 15])).contains("15"))
		var famous: String = text.plain(
			TextRef.ui("pub.treat_reply", [132, TextRef.ui("pub.fame_title", [2]), "若昂", "法雷尔"])
		)
		assert_true(famous.contains("若昂") and famous.contains("法雷尔"), famous)
		assert_eq(Diagnostics.history().size(), 0, str(Diagnostics.history()))
