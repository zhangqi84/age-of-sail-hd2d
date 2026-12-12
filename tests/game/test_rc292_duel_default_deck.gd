# 需求：单挑甲板读招 duel-deck.md（用户 11-09 定）   验收：无（RC-290、RC-292 回归）
# 出处：RC8 实机正式单挑仍是暗牌彩绘牌面（RC-292），新档首场剧情单挑没有新手引导（RC-290）：
# 组合根只在命令行 --duel=deck 时才切甲板读招。改为默认甲板读招，旧规则只留命令行开关。
# 11-19（主导）：暗牌交锋界面退役，--duel=cards 按未知值处理，落到甲板读招；--duel=classic 保留。
extends GutTest


func test_main_defaults_to_deck_duel() -> void:
	Diagnostics.clear()
	assert_eq(GameMain._duel_rules(PackedStringArray()), CombatService.DUEL_DECK, "发布包默认甲板读招")
	assert_eq(GameMain._duel_rules(PackedStringArray(["--duel=deck"])), CombatService.DUEL_DECK)
	assert_eq(
		GameMain._duel_rules(PackedStringArray(["--duel=cards"])),
		CombatService.DUEL_DECK,
		"暗牌交锋已退役：按未知值落到甲板读招"
	)
	var warned: Array[StringName] = []
	for entry: Dictionary in Diagnostics.history():
		var code: Variant = entry.get("code")
		if code is StringName:
			warned.append(code)
	assert_eq(warned, [&"app.duel_rules_unknown"] as Array[StringName], "只有 --duel=cards 打警告")
	assert_eq(
		GameMain._duel_rules(PackedStringArray(["--duel=classic"])), CombatService.DUEL_CLASSIC
	)


## RC-475：自建会话与战斗服务的默认值也是甲板读招，与组合根一致（之前默认暗牌，P0 走查与场景一直在打退役路径）。
func test_session_and_service_default_to_deck() -> void:
	assert_eq(GameSession.new(null, null, EventBus.new()).duel_rules, CombatService.DUEL_DECK)
	assert_eq(CombatService.new().duel_rules, CombatService.DUEL_DECK)


## 主导 11-19：暗牌交锋界面退役后，HD 下暗牌请求改摊成底部指令按钮只是过渡件，玩家走不到——
## 正式启动路径（GameMain 按命令行定单挑规则）无论带什么 --duel 参数都不会选到暗牌规则，
## DuelClashFlow 不会被调起，这组按钮也就不会出现。
func test_formal_startup_never_reaches_clash_rules() -> void:
	var variants: Array[PackedStringArray] = [
		PackedStringArray(),
		PackedStringArray(["--duel=cards"]),
		PackedStringArray(["--duel=CARDS"]),
		PackedStringArray(["--duel=", "--duel=cards"]),
		PackedStringArray(["--duel=deck", "--duel=cards"]),
		PackedStringArray(["--ui-skin=hd", "--duel=whatever"]),
	]
	for args: PackedStringArray in variants:
		assert_ne(GameMain._duel_rules(args), CombatService.DUEL_CARDS, "启动参数 %s 不进暗牌规则" % [args])
