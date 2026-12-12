# 需求：REQ-M10-INIT   验收：ACC-M10-INIT
# 中文14Cxx..14EF9的交互路线；合成夹具不是原程序完整回放。
extends GutTest


func shown(id: int) -> Dictionary:
	return {"expect": "show_text:" + String(CombatText.message(id).id)}


func defender(answers: Array[Dictionary]) -> BattleSession:
	var session: BattleSession = CombatFixture.session(answers, fail_test)
	var first: BattleSide = session.battle.sides[0]
	var second: BattleSide = session.battle.sides[1]
	session.battle.sides[0] = second
	session.battle.sides[1] = first
	second.index = 0
	first.index = 1
	session.strengths = Vector2i(20, 20)
	return session


## ACC-M10-RESULT-C19
func test_nonmerchant_attacker_dialogue_has_no_random() -> void:
	var session: BattleSession = CombatFixture.session([shown(812), shown(814)], fail_test)
	var before: int = session.ctx.rng.main.seed_state
	assert_eq(await PreBattleFlow.dialogue(session, false), 0)
	assert_eq(session.ctx.rng.main.seed_state, before)


## ACC-M10-RESULT-C19
func test_merchant_strict_strength_and_rejected_offer_returns_to_battle() -> void:
	var session: BattleSession = CombatFixture.session([shown(812), shown(816)], fail_test)
	session.state.fleet(session.battle.sides[1].fleet_uid).slot = 11
	session.strengths = Vector2i(30, 20)
	assert_eq(await PreBattleFlow.dialogue(session, false), 0)
	for accepted: int in [0, 1]:
		session = CombatFixture.session(
			[
				shown(812),
				{"expect": "confirm:" + String(CombatText.message(815).id), "choose": accepted}
			],
			fail_test
		)
		session.state.fleet(session.battle.sides[1].fleet_uid).slot = 11
		session.strengths = Vector2i(31, 20)
		assert_eq(await PreBattleFlow.dialogue(session, false), 2 if accepted == 1 else 0)


## ACC-M10-RESULT-C20
func test_defender_cancel_defaults_to_fight_without_rng() -> void:
	var session: BattleSession = defender(
		[shown(819), {"expect": "combat.encounter", "cancelled": true}]
	)
	var before: Dictionary = session.state.to_dict()
	assert_eq(await PreBattleFlow.dialogue(session, false), 0)
	assert_eq(session.state.to_dict(), before)


## ACC-M10-RESULT-C21
func test_flee_uses_one_r150_and_strict_comparison() -> void:
	for success: bool in [false, true]:
		var session: BattleSession = defender(
			[
				shown(819),
				{"expect": "combat.encounter", "choose": 1},
				shown(822 if success else 824)
			]
		)
		var hero: Person = session.state.person(session.state.player.hero_id)
		hero.luck = 150 if success else 0
		hero.nav_level = 0
		var expected: GameRng = GameRng.create_main(session.ctx.rng.main.seed_state)
		expected.roll(150, &"test")
		assert_eq(await PreBattleFlow.dialogue(session, false), 3 if success else 0)
		assert_eq(session.ctx.rng.main.seed_state, expected.seed_state)


## ACC-M10-RESULT-C22
func test_surrender_money_and_signed_goods_boundaries() -> void:
	assert_eq(PreBattleRules.surrender_money(0, true), 1000)
	assert_eq(PreBattleRules.surrender_money(999, true), 1999)
	assert_eq(PreBattleRules.surrender_money(1000, true), 1000)
	assert_eq(PreBattleRules.surrender_money(9999, true), 9999)
	assert_eq(PreBattleRules.surrender_money(10000, true), 5000)
	assert_eq(PreBattleRules.surrender_money(0x80000001, false), 0)
	assert_eq(PreBattleRules.surrender_goods(32768, false), 43691)
	assert_eq(PreBattleRules.surrender_goods(65535, false), 0)
	assert_eq(PreBattleRules.surrender_goods(123, true), 0)


## ACC-M10-RESULT-C22
func test_surrender_commits_goods_and_money_with_no_random() -> void:
	var session: BattleSession = defender(
		[
			shown(819),
			{"expect": "combat.encounter", "choose": 2},
			# RC-334：原版 825 写反了比例，换成修正句。
			{"expect": "show_text:ui:combat.surrender.national_terms"},
		]
	)
	var cargo: ShipInventory = session.state.inventories[0]
	cargo.cargo_goods_ids[0] = 0
	cargo.cargo_amounts[0] = 101
	session.services.economy.add_money(3000 - session.services.economy.get_money(), &"test")
	var seed: int = session.ctx.rng.main.seed_state
	assert_eq(await PreBattleFlow.dialogue(session, false), 9)
	assert_eq(session.services.economy.get_money(), 2000)
	assert_eq(cargo.cargo_amounts[0], 67)
	assert_eq(session.ctx.rng.main.seed_state, seed)


## ACC-M10-RESULT-C19
func test_intro_resolves_nested_names_and_uses_players_country_for_819() -> void:
	# 自造模板和姓名，仅验证真实TextService参数解析，不提交原版文案。
	var directory: String = "user://combat_text_test"
	DirAccess.make_dir_recursive_absolute(directory)
	var entries: Dictionary = {}
	var values: Dictionary = {
		"test:hero": "甲姓",
		"test:first": "乙名",
		"test:last": "乙姓",
		String(CombatText.message(810).id): "{0:s}-{1:s}",
		String(CombatText.message(811).id): "{0:s}/{1:s}",
		String(CombatText.message(813).id): "回应",
		String(CombatText.message(818).id): "{0:s}:{1:s}",
		String(CombatText.message(819).id): "{0:s}",
		"dos-zh:MAIN.EXE:byte:0003D58D": "甲国",
		"dos-zh:MAIN.EXE:byte:0003D594": "乙国"
	}
	for id: String in values:
		entries[id] = {"text": values[id], "controls": []}
	var file: FileAccess = FileAccess.open(directory.path_join("zh_hans.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"locale": "zh_Hans", "entries": entries}))
	file.close()
	var text: TextService = TextService.load_from(directory)
	var hero: Person = Person.new()
	hero.last_name_text_id = "test:hero"
	hero.nation_id = 0
	var enemy: Person = Person.new()
	enemy.nation_id = 1
	assert_eq(text.plain(CombatText.defender_intro(818, hero, enemy)), "甲姓:乙国")
	assert_eq(text.plain(CombatText.defender_intro(819, hero, enemy)), "甲国")
	for matched: bool in [false, true]:
		var id: int = 810 if matched else 811
		var session: BattleSession = CombatFixture.session([], fail_test)
		var person: Person = session.state.person(session.battle.sides[1].admiral_id)
		person.nation_id = 6
		person.first_name_text_id = "test:first"
		person.last_name_text_id = "test:last"
		var interaction: ScriptedInteraction = ScriptedInteraction.new(
			[shown(id), shown(813)], fail_test
		)
		var ctx: FlowContext = FlowContext.new(
			session.state, session.ctx.data, interaction, session.ctx.events, session.services
		)
		assert_eq(await PreBattleFlow.dialogue(BattleSession.new(ctx, session.battle), matched), 0)
		assert_eq(text.plain(interaction.texts[0]), "乙名-乙姓" if matched else "乙名/乙姓")
	var unmapped: String = CombatText.nation(7)
	assert_eq(unmapped, "")
