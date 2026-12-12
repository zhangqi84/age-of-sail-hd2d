# 需求：DEC-DUEL-CARDS docs/design/duel-cards.md §11   验收：无（重做稿规格待用户确认，尚未编验收族）
# 主角专属卡与特殊 BOSS 的模拟（定稿基准）：主角 10 / 20 / 30 级带专属卡打同档普通对手；BOSS 打没有名器的玩家。
extends GutTest

const LEVELS: Array[Array] = [[10, &"middle"], [20, &"strong"], [30, &"top"]]


func before_all() -> void:
	DuelClashBench.recommended()


func after_all() -> void:
	DuelClashBench.reset()


func hero(name: StringName, level: int, tier: StringName) -> Callable:
	return func() -> DuelClashSim.Fighter:
		var side: DuelClashSim.Fighter = DuelClashBench.make(tier)
		side.deck.append_array(DuelClashSim.hero_cards(name, level))
		if DuelClashSim.HERO_PASSIVES.has(name):
			var traits: Dictionary = DuelClashSim.HERO_PASSIVES[name]
			for field: String in traits:
				side.fx[field] = traits[field]
		return side


func plain(tier: StringName) -> Callable:
	return func() -> DuelClashSim.Fighter: return DuelClashBench.make(tier)


func show(label: String, a: Callable, b: Callable, policy: StringName, skill: int) -> Array[int]:
	var data: Array[int] = DuelClashBench.cell(a, b, policy, skill, 0x5eed)
	gut.p(DuelClashBench.line(label, data))
	return data


func test_heroes_vs_plain() -> void:
	for row: Array in LEVELS:
		var level: int = row[0]
		var tier: StringName = row[1]
		show("主角 %d级 对照（无专属卡）AI" % level, plain(tier), plain(tier), DuelClashSim.AI, 100)
		show("主角 %d级 对照（无专属卡）七成" % level, plain(tier), plain(tier), DuelClashSim.BEST, 70)
		for name: StringName in DuelClashSim.HEROES:
			show(
				"主角 %d级 %s AI" % [level, name],
				hero(name, level, tier),
				plain(tier),
				DuelClashSim.AI,
				100
			)
			show(
				"主角 %d级 %s 满分" % [level, name],
				hero(name, level, tier),
				plain(tier),
				DuelClashSim.BEST,
				100
			)
			show(
				"主角 %d级 %s 七成" % [level, name],
				hero(name, level, tier),
				plain(tier),
				DuelClashSim.BEST,
				70
			)
	assert_true(true)


## 30 级主角对 30 级主角（都带专属卡，双方按 AI 打）：看各主角特色之间有没有一边倒。
func test_heroes_vs_heroes() -> void:
	var names: Array = DuelClashSim.HEROES.keys()
	for a: int in names.size():
		for b: int in range(a + 1, names.size()):
			var left: StringName = names[a]
			var right: StringName = names[b]
			show(
				"主角对主角 %s 对 %s" % [left, right],
				hero(left, 30, &"top"),
				hero(right, 30, &"top"),
				DuelClashSim.AI,
				100
			)
	assert_true(true)


func pirate_lord() -> DuelClashSim.Fighter:
	var gear: Array[StringName] = [&"original:item:77"]
	var extras: Array[StringName] = [&"r_plunder"]
	return DuelClashSim.fighter(
		85, 22, 2, 30, 40, &"aggressive", gear, &"blade_storm", extras, &"pirate_lord"
	)


## 刺客不配名器（用户定 Q16 B），普通武器按 16 级取 20。
func assassin() -> DuelClashSim.Fighter:
	var extras: Array[StringName] = [&"x_venom", &"x_shadow"]
	return DuelClashSim.fighter(80, 16, 2, 20, 20, &"aggressive", [], &"", extras, &"assassin")


func matthew() -> DuelClashSim.Fighter:
	var extras: Array[StringName] = [&"m_brawl"]
	return DuelClashSim.fighter(70, 10, 2, 20, 20, &"balanced", [], &"", extras, &"matthew")


## 奥托开局：剑术 86、战斗等级 12，已解锁 10 级专属卡；装备按普通中等算。
func otto_opening() -> DuelClashSim.Fighter:
	var extras: Array[StringName] = DuelClashSim.hero_cards(&"otto", 12)
	return DuelClashSim.fighter(86, 12, 1, 20, 20, &"balanced", [], &"", extras)


func test_bosses_vs_unequipped_players() -> void:
	for tier: StringName in [&"middle", &"upper", &"strong", &"top"]:
		for skill: int in [100, 70]:
			show(
				"BOSS 刺客 对 %s 技%d" % [tier, skill], plain(tier), assassin, DuelClashSim.BEST, skill
			)
			show(
				"BOSS 海盗首领 对 %s 技%d" % [tier, skill],
				plain(tier),
				pirate_lord,
				DuelClashSim.BEST,
				skill
			)
	for skill: int in [100, 70]:
		show("BOSS 马修 对 奥托开局 技%d" % skill, otto_opening, matthew, DuelClashSim.BEST, skill)
	assert_true(true)
