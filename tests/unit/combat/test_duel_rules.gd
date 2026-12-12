# 需求：REQ-M10-DUEL   验收：ACC-M10-DUEL
# #82 中文1751F..17690；期望由独立Python转录生成，非运行时快照。
extends GutTest


## ACC-M10-DUEL-C11
func test_dos_low_word_damage_and_random_order() -> void:
	var fixture: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/combat/duel_vectors.json")
	)
	for row: Dictionary in fixture.cases:
		var attacker: DuelFighter = DuelFighter.new()
		attacker.swordplay = row.sword
		attacker.battle_level = row.level
		attacker.weapon = row.weapon
		attacker.family = row.family
		var defender: DuelFighter = DuelFighter.new()
		defender.armor = row.armor
		defender.battle_level = row.defender_level
		var a: int = row.action
		var d: int = row.defense_action
		var pa: int = row.previous
		var pd: int = row.defense_previous
		var seed: int = row.seed
		var amount: int = row.damage
		var finish: int = row.seed_after
		var rng: GameRng = GameRng.create_main(seed)
		rng.set_trace(true)
		assert_eq(DuelRules.damage(attacker, defender, a, d, pa, pd, rng), amount)
		assert_eq(rng.seed_state, finish)
		var trace: Array[RngTraceEntry] = rng.trace()
		assert_eq(trace[-1].tag, &"duel.negation")
		if attacker.battle_level >> 1 > 0:
			assert_eq(trace[0].tag, &"duel.bonus")


## ACC-M10-DUEL-C07
func test_midpoint_timeout_is_not_naval_victory() -> void:
	for balance: int in [0, 70, 100, 130, 200]:
		assert_eq(
			DuelRules.result(balance, 1, 0), 6 if balance == 200 else (7 if balance == 0 else 0)
		)
		assert_eq(
			DuelRules.result(balance, 0, 0), 6 if balance == 0 else (7 if balance == 200 else 0)
		)
		assert_eq(DuelRules.result(balance, 1, 0xc0), 0)


## ACC-M10-DUEL-C03
func test_enemy_gate_failed_first_roll_does_not_consume_crew_roll() -> void:
	var enemy: Person = Person.new()
	var hero: Person = Person.new()
	hero.swordplay = 100
	var rng: GameRng = GameRng.create_main(42)
	rng.set_trace(true)
	assert_false(DuelRules.enemy_gate(enemy, hero, 100, rng))
	assert_eq(rng.trace().size(), 1)
	assert_eq(rng.trace()[0].bound, 15)


## ACC-M10-DUEL-C13、ACC-M10-DUEL-C21
func test_equipment_and_menu_tables_match_chinese_source() -> void:
	var fixture: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/combat/duel_vectors.json")
	)
	var raw_npc_weapons: Array = fixture.npc_weapons
	var raw_npc_armors: Array = fixture.npc_armors
	var raw_attack_text_offsets: Array = fixture.attack_text_offsets
	var raw_defense_text_offsets: Array = fixture.defense_text_offsets
	var weapons: Array[int] = []
	var armors: Array[int] = []
	var attacks: Array[int] = []
	var defenses: Array[int] = []
	weapons.assign(raw_npc_weapons)
	armors.assign(raw_npc_armors)
	attacks.assign(raw_attack_text_offsets)
	defenses.assign(raw_defense_text_offsets)
	assert_eq(DuelEquipment.WEAPONS, weapons)
	assert_eq(DuelEquipment.ARMORS, armors)
	assert_eq(DuelFlow.ATTACK_TEXT, attacks)
	assert_eq(DuelFlow.DEFENSE_TEXT, defenses)
