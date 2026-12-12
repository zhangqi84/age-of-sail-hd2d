# 需求：单挑甲板读招（用户 2026-11-09 定 v3）   验收：无（规格 docs/design/duel-deck.md §8 的表驱动模拟）
# 玩家模型 × 等级档、主角、名器、BOSS 出表，gut.p 打印整张表供规格引用；断言只守方向（读得越准赢得越多）。
extends GutTest

const GAMES: int = 300
## 主角表每格局数：主角与基线只差几个点，300 局的误差（约 ±3 点）盖不住。
const HERO_GAMES: int = 800
const SEED: int = 0x5eed

var catalog: DeckDuelCatalog


func before_all() -> void:
	catalog = DeckDuelCatalog.load_default()


func _pair(player: Callable, enemy: Callable) -> Callable:
	return func() -> Array: return [player.call(), enemy.call()]


func _tier(tier: StringName, hero: StringName = &"", gear: StringName = &"") -> Callable:
	return func() -> DeckDuelSide: return DeckDuelSim.side(catalog, tier, hero, gear)


func _cell(label: String, make: Callable, skill: int, games: int = GAMES) -> Array[int]:
	var data: Array[int] = DeckDuelSim.rate(make, skill, games, SEED)
	gut.p(DeckDuelSim.line("%s %s" % [label, DeckDuelSim.SKILL_NAMES[skill]], data))
	return data


func _name(tier: StringName) -> String:
	return DeckDuelSim.TIER_NAMES[tier]


func test_player_models_on_even_footing() -> void:
	var even: Callable = _pair(_tier(&"middle"), _tier(&"middle"))
	var wins: Array[int] = []
	for skill: int in DeckDuelSim.SKILL_NAMES.size():
		var data: Array[int] = _cell("对等 中等", even, skill)
		wins.append(data[0])
	assert_lt(wins[DeckDuelSim.RANDOM], wins[DeckDuelSim.EXPECT], "乱出不如算期望")
	assert_lt(wins[DeckDuelSim.READ_30], wins[DeckDuelSim.READ_70], "读得越准赢得越多")


func test_standoff_rule_effect_on_ties() -> void:
	var even: Callable = _pair(_tier(&"middle"), _tier(&"middle"))
	var saved: Dictionary = catalog.params.duplicate()
	catalog.params["standoff_after"] = 0
	var off: Array[int] = _cell("不加对峙 对等 中等", even, DeckDuelSim.EXPECT)
	catalog.params.merge({"standoff_after": 2, "standoff_trigger": 0, "standoff_close": 0}, true)
	var literal: Array[int] = _cell("对峙按原稿（只走步→回拉 5） 对等 中等", even, DeckDuelSim.EXPECT)
	catalog.params = saved
	var on: Array[int] = _cell("对峙（没推到→逼回贴身） 对等 中等", even, DeckDuelSim.EXPECT)
	gut.p("对峙规则：平局 不加 %d%% · 原稿 %d%% · 逼回贴身 %d%%" % [off[2], literal[2], on[2]])
	assert_lt(on[2], off[2], "逼回贴身让平局变少")


func test_tier_ladder() -> void:
	for tier: StringName in [&"novice", &"middle", &"strong", &"top"]:
		_cell("对等 %s" % _name(tier), _pair(_tier(tier), _tier(tier)), DeckDuelSim.READ_50)
	for index: int in DeckDuelSim.LADDER.size() - 1:
		var weak: StringName = DeckDuelSim.LADDER[index]
		var strong: StringName = DeckDuelSim.LADDER[index + 1]
		var label: String = "差一档 %s 打 %s" % [_name(weak), _name(strong)]
		_cell(label, _pair(_tier(weak), _tier(strong)), DeckDuelSim.READ_50)
		_cell(label, _pair(_tier(weak), _tier(strong)), DeckDuelSim.EXPECT)
	for index: int in DeckDuelSim.LADDER.size() - 2:
		var weak: StringName = DeckDuelSim.LADDER[index]
		var strong: StringName = DeckDuelSim.LADDER[index + 2]
		var label: String = "差两档 %s 打 %s" % [_name(weak), _name(strong)]
		_cell(label, _pair(_tier(weak), _tier(strong)), DeckDuelSim.READ_50)
	pass_test("表已打印")


## 主角表用“读准三成”玩家：读准五成的基线已近八成，主角之间拉不开。对照同档、同打法、不带主角的基线。
func test_heroes_by_unlock_level() -> void:
	var levels: Dictionary = {&"middle": 10, &"strong": 20, &"top": 30}
	for tier: StringName in levels:
		var label: String = "基线 %s 不带主角打同档" % _name(tier)
		_cell(label, _pair(_tier(tier), _tier(tier)), DeckDuelSim.READ_30, HERO_GAMES)
	for hero: Variant in catalog.heroes:
		var key: StringName = StringName(str(hero))
		for tier: StringName in levels:
			var level: int = levels[tier]
			var make: Callable = _pair(_hero(tier, key, level), _tier(tier))
			var line: String = "%s %d 级（%s）打同档" % [key, level, _name(tier)]
			_cell(line, make, DeckDuelSim.READ_30, HERO_GAMES)
	pass_test("表已打印")


func test_named_gear() -> void:
	for item: Variant in catalog.gear:
		var key: StringName = StringName(str(item))
		var make: Callable = _pair(_tier(&"middle", &"", key), _tier(&"middle"))
		_cell("中等带 %s 打同档" % catalog.gear_row(key).get("name", key), make, DeckDuelSim.READ_50)
	pass_test("表已打印")


func test_bosses() -> void:
	for tier: StringName in [&"middle", &"strong", &"top"]:
		_cell(
			"%s 打刺客" % _name(tier),
			_pair(_tier(tier), _boss(80, 16, 30, 30, &"original:person:60")),
			DeckDuelSim.READ_50
		)
		_cell(
			"%s 打海盗首领" % _name(tier),
			_pair(_tier(tier), _boss(85, 22, 40, 55, &"pirate_leader")),
			DeckDuelSim.READ_50
		)
	pass_test("表已打印")


func _hero(tier: StringName, key: StringName, level: int) -> Callable:
	return func() -> DeckDuelSide:
		var made: DeckDuelSide = DeckDuelSim.side(catalog, tier)
		made.unlock_level = level
		made.set_hero(key)
		return made


func _boss(sword: int, level: int, weapon: int, armor: int, key: StringName) -> Callable:
	return func() -> DeckDuelSide:
		var made: DeckDuelSide = DeckDuelSide.make(catalog, sword, level, weapon, armor)
		made.apply_boss(key)
		return made
