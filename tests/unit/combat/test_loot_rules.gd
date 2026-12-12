# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
extends GutTest


## ACC-X-WIDTH-C11、ACC-M10-RESULT-C25
func test_cash_word_increment_and_unsigned_money_wrap() -> void:
	assert_eq(LootRules.gold(0), 100)
	assert_eq(LootRules.gold(65535), 0)
	assert_eq(IntOps.u32(0xffffffff + LootRules.gold(1)), 199)


## ACC-X-WIDTH-C06、ACC-X-WIDTH-C11、ACC-M10-RESULT-C26
func test_goods_split_discards_remainder_and_uses_signed_quantity() -> void:
	assert_eq(LootRules.goods_total(10, 2, 3), 6)
	assert_eq(LootRules.goods_each(7, 3), 2)
	assert_eq(LootRules.goods_total(65535, 2, 3), 0)
	assert_eq(LootRules.goods_total(65530, 2, 3), -4)


## ACC-X-WIDTH-C04、ACC-X-WIDTH-C05、ACC-X-WIDTH-C11、ACC-M10-RESULT-C27
func test_dos_low_product_precedes_supply_division() -> void:
	assert_eq(LootRules.supply(100, 30), 30)
	assert_eq(LootRules.supply(3000, 30), 244)
	assert_eq(LootRules.supply(65535, 34), 655)
	assert_eq(LootRules.supply(0, 2), 0)


## ACC-M10-RESULT-C24
func test_candidates_include_crewless_and_ignore_orders_but_use_saved_viewport() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var enemy: BattleSide = session.battle.sides[1]
	enemy.units[0].crew = 0
	enemy.units[0].orders = 0x40
	var extra: BattleUnit = BattleUnit.new()
	extra.durability = 1
	extra.position = Vector2i(0, 0)
	enemy.units.append(extra)
	assert_eq(LootRules.total_survivors(enemy), 2)
	assert_eq(LootRules.candidates(enemy, session.battle.viewport), [enemy.units[0]])
