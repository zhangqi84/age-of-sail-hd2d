# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
# 中文15338..15549：先货池随机，再俘获配额/取消；每步写回不回滚。
extends GutTest


## ACC-M10-RESULT-C25、ACC-M10-RESULT-C29、ACC-M10-RESULT-C33
func test_full_capture_quota_still_consumes_pool_random_and_keeps_gold() -> void:
	var scripted: ScriptedInteraction = ScriptedInteraction.new(
		[
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00003EA7"},
			{"expect": "combat.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:combat.spoils.cargo_left", "choose": 1}
		],
		fail_test
	)
	var session: BattleSession = CombatFixture.session([], fail_test, scripted)
	var enemy: Fleet = session.state.fleet(session.battle.sides[1].fleet_uid)
	enemy.goods_id = 0
	enemy.goods_amount = 100
	enemy.item_ids.clear()
	enemy.money_hundreds = 2
	session.state.party.person_ids.assign([0])
	var before: int = session.services.economy.get_money()
	session.ctx.rng.main.set_trace(true)
	await LootFlow.run(session)
	var cargo_title: TextRef = scripted.menus[0].title
	assert_not_null(cargo_title, "RC-262：选装货的船菜单有标题")
	if cargo_title != null:
		assert_eq(String(cargo_title.id), "ui:battle.hud.spoils.cargo_ship")
	assert_eq(session.services.economy.get_money(), before + 300)
	assert_eq(session.state.player_fleet().ships.size(), 1)
	var bounds: Array[int] = []
	for entry: RngTraceEntry in session.ctx.rng.main.trace():
		bounds.append(entry.bound)
	assert_eq(bounds, [5, 5, 2])
	assert_eq(enemy.goods_amount, 100)


## ACC-X-STAGED-CANCEL-C21、ACC-M10-RESULT-C32
func test_capture_cancel_does_not_undo_earlier_pool_random() -> void:
	var session: BattleSession = CombatFixture.session(
		[
			{"expect": "show_text:dos-zh:MESSAGE.DAT:byte:00003EA7"},
			{"expect": "pick_on_map:combat.capture", "cancelled": true},
			{"expect": "confirm:ui:combat.spoils.capture_done", "choose": 1},
			{"expect": "combat.cargo.ship", "cancelled": true},
			{"expect": "confirm:ui:combat.spoils.cargo_left", "choose": 1}
		],
		fail_test
	)
	var enemy: Fleet = session.state.fleet(session.battle.sides[1].fleet_uid)
	enemy.goods_id = 0
	enemy.goods_amount = 100
	enemy.item_ids.clear()
	session.state.person(2).post = Person.Post.UNASSIGNED
	session.state.party.person_ids.assign([0, 2])
	var expected: GameRng = GameRng.create_main(session.ctx.rng.main.seed_state)
	expected.roll(5, &"test")
	expected.roll(5, &"test")
	expected.roll(2, &"test")
	await LootFlow.run(session)
	assert_true(session.battle.spoils, "RC-262：进入俘船、分货即标为分配阶段")
	assert_eq(session.ctx.rng.main.seed_state, expected.seed_state)
	assert_eq(session.state.player_fleet().ships.size(), 1)


## ACC-M10-RESULT-C24
func test_goods_total_counts_all_survivors_but_only_visible_candidates() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var side: BattleSide = session.battle.sides[1]
	var enemy: Fleet = session.state.fleet(side.fleet_uid)
	enemy.goods_id = 0
	enemy.goods_amount = 101
	var invisible: BattleUnit = BattleUnit.new()
	invisible.position = Vector2i(0, 0)
	invisible.durability = 1
	side.units.append(invisible)
	var candidates: Array[BattleUnit] = LootRules.candidates(side, session.battle.viewport)
	assert_eq(candidates.size(), 1)
	var pool: ShipCargoPool = LootFlow.build_pool(session, side, candidates)
	assert_eq(enemy.goods_amount, 50)
	assert_eq(pool.find(ShipCargoAmount.new(&"goods", 0, 0)).amount, 50)


## ACC-M10-RESULT-C16
func test_code_six_disbands_only_admiral_preserving_entities_and_one_r42() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var side: BattleSide = session.battle.sides[1]
	var enemy: Fleet = session.state.fleet(side.fleet_uid)
	var admiral: Person = session.state.person(side.admiral_id)
	var other: Person = session.state.person(2)
	other.fleet_link = Person.FleetLink.FLEET
	other.fleet_uid = enemy.uid
	other.post = Person.Post.CAPTAIN
	var untouched: Dictionary = other.to_dict()
	var ship: Ship = session.state.ship(side.units[0].ship_uid)
	session.ctx.rng.main.seed_state = 0
	session.ctx.rng.main.set_trace(true)
	BattleCleanupFlow.recompute_and_disband(session, 6)
	assert_eq(enemy.admiral_id, -1)
	assert_eq(enemy.strength, 0)
	assert_false(enemy.status_condition_0)
	assert_eq(admiral.fleet_link, Person.FleetLink.NONE)
	assert_eq(admiral.post, Person.Post.UNEMPLOYED)
	assert_eq(other.to_dict(), untouched)
	assert_same(session.state.ship(ship.uid), ship)
	assert_same(session.state.person(admiral.id), admiral)
	assert_eq(session.ctx.rng.main.trace().size(), 1)
	assert_eq(session.ctx.rng.main.trace()[0].bound, 42)


## ACC-M10-RESULT-C25
func test_classic_prize_combines_gold_and_item_only_after_successful_transfer() -> void:
	var text: TextService = TextService.load_from("res://content/text")
	text.add_pack_texts({"zh_Hans": {"fixture:brooch": "白银胸花"}})
	for item: int in [68, -1, 99999]:
		var expected: String = "ui:combat.loot.reward" if item == 68 else CombatText.IDS[560]
		var ui: ScriptedInteraction = ScriptedInteraction.new(
			[{"expect": "show_text:" + expected}], fail_test
		)
		var session: BattleSession = CombatFixture.session([], fail_test, ui)
		var side: BattleSide = DiplomacyFlow.opponent(session)
		side.units[0].durability = 0
		var fleet: Fleet = session.state.fleet(side.fleet_uid)
		fleet.money_hundreds = 2
		fleet.item_ids.assign([item])
		session.state.party.item_ids.assign([-1])
		session.ctx.data.rows_for_test(&"items")[68]["name_text_id"] = "fixture:brooch"
		await LootFlow.run(session)
		assert_eq(ui.texts.size(), 1)
		assert_eq(session.state.party.item_ids[0], 68 if item == 68 else -1)
		if ui.texts.size() == 1:
			var ref: TextRef = ui.texts[0]
			var money: int = ref.args[0]
			assert_eq(money, 300)
			if item == 68:
				assert_eq(text.plain(ref), "缴获金币 300 枚和白银胸花。")
				assert_false(text.plain(ref).contains("68"))
			else:
				assert_eq(ref.args.size(), 1, "没有入袋的道具不播报")
