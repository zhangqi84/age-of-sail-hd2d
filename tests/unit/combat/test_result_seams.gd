# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
# M3收尾G组：exports/combat/dos-v1/outcomes/contracts.json 生产者、经验、货池与跨服务接缝补测。
# 期望按合同文字手算（u16/s16 截断写在注释里），不由被测实现生成。
extends GutTest


class ExperienceFleet:
	extends FleetService
	var awarded: Array[Vector2i] = []
	var released: Array[int] = []

	func add_experience(
		person_id: int, _kind: StringName, amount: int, _raised: Array[int] = []
	) -> Array[TextRef]:
		awarded.append(Vector2i(person_id, amount))
		return []

	func release_battle_ship(ship_uid: int) -> bool:
		released.append(ship_uid)
		return true


func _codes() -> Array[StringName]:
	var codes: Array[StringName] = []
	for record: Dictionary in Diagnostics.history():
		var code: StringName = record.code
		codes.append(code)
	return codes


func _shown(id: int) -> Dictionary:
	return {"expect": "show_text:" + String(CombatText.message(id).id)}


func _unit(crew: int, durability: int, orders: int) -> BattleUnit:
	var unit: BattleUnit = BattleUnit.new()
	unit.crew = crew
	unit.durability = durability
	unit.orders = orders
	return unit


func _battle(player_first: bool, heads: Array[BattleUnit]) -> BattleState:
	var battle: BattleState = BattleState.new()
	for index: int in 2:
		battle.sides[index].is_player = (index == 0) == player_first
		battle.sides[index].units.append(heads[index])
	return battle


## ACC-M10-RESULT-C01
func test_producer_tests_main_flagships_in_order_and_keeps_nonzero_result() -> void:
	var alive: BattleUnit = _unit(1, 1, 0x22)
	# 玩家方旗舰不可行动写5、离脱减2为3；敌主队写4、离脱为2。
	assert_eq(ResultRules.check(_battle(true, [_unit(0, 1, 0x22), alive])), 5)
	assert_eq(ResultRules.check(_battle(true, [_unit(1, 0, 0x22), alive])), 5)
	assert_eq(ResultRules.check(_battle(true, [_unit(1, 1, 0x62), alive])), 3)
	assert_eq(ResultRules.check(_battle(true, [alive, _unit(0, 1, 0x22)])), 4)
	assert_eq(ResultRules.check(_battle(true, [alive, _unit(1, 1, 0x62)])), 2)
	# 主队0先测：玩家为防守方（主队1）且双方旗舰都倒，先得敌方结果。
	assert_eq(ResultRules.check(_battle(false, [_unit(0, 0, 0x22), _unit(0, 0, 0x22)])), 4)
	assert_eq(ResultRules.check(_battle(true, [_unit(0, 0, 0x22), _unit(0, 0, 0x22)])), 5)
	# 不要求全舰队覆没：旗舰仍可行动即继续。
	assert_eq(ResultRules.check(_battle(true, [alive, alive])), -1)
	# A075非零（单挑写入6/7）时返回原值，不再测旗舰。
	for code: int in [6, 7]:
		var battle: BattleState = _battle(true, [_unit(0, 0, 0x22), alive])
		battle.result_code = code
		assert_eq(ResultRules.check(battle), code)
	var empty: BattleState = BattleState.new()
	empty.sides[0].is_player = true
	Diagnostics.clear()
	assert_eq(ResultRules.check(empty), 8)
	assert_has(_codes(), &"combat.empty_primary")


## ACC-M10-RESULT-C09
func test_experience_uses_signed_word_basis_truncated_toward_zero_for_even_codes() -> void:
	# s16(base)/5 向0截断：FFFF→-1→0，8000→-32768→-6553，49→9。
	var cases: Dictionary = {0xffff: 0, 0x8000: -6553, 49: 9, -1: 0, 0xfff9: -1}
	for code: int in [0, 1, 4, 9]:
		for basis: int in cases:
			var session: BattleSession = CombatFixture.session([], fail_test)
			var fleet: ExperienceFleet = ExperienceFleet.new(
				session.state, session.ctx.data, session.ctx.events
			)
			session.services.fleet = fleet
			await BattleCleanupFlow.ships_and_experience(session, code, basis)
			var captain: int = session.state.inventories[0].captain_id
			if code % 2 == 0:
				var amount: int = cases[basis]
				assert_eq(
					fleet.awarded, [Vector2i(captain, amount)], "code%d basis%d" % [code, basis]
				)
			else:
				assert_eq(fleet.awarded.size(), 0)
			assert_eq(fleet.released.size(), 0)


## ACC-M10-RESULT-C09
func test_inactive_player_slot_is_released_instead_of_awarded() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var fleet: ExperienceFleet = ExperienceFleet.new(
		session.state, session.ctx.data, session.ctx.events
	)
	session.services.fleet = fleet
	var row: FleetShip = session.state.player_fleet().ships[0]
	row.activity = 0
	await BattleCleanupFlow.ships_and_experience(session, 0, 50)
	assert_eq(fleet.released, [row.ship_uid])
	assert_eq(fleet.awarded.size(), 0)


## ACC-M10-RESULT-C26、ACC-M10-RESULT-C27
func test_generated_rare_goods_pool_draw_order_and_dos_supply_width() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var side: BattleSide = session.battle.sides[1]
	var enemy: Fleet = session.state.fleet(side.fleet_uid)
	enemy.goods_id = -1
	enemy.slot = 11  # 国1第2槽：商船类别。
	var unit: BattleUnit = side.units[0]
	unit.ammunition = 10
	session.state.ship(unit.ship_uid).cargo_capacity = 1000
	# R2=1生成→R10=0稀有→R7=3（原货29）→每船R5、R5、R2。
	var rng: TestSequenceRng = TestSequenceRng.new([1, 0, 3, 2, 4, 1])
	session.ctx.rng.main = rng
	var pool: ShipCargoPool = LootFlow.build_pool(session, side, [unit])
	assert_eq(rng.bounds, [2, 10, 7, 5, 5, 2])
	var goods: int = session.ctx.data.id_of(&"original:goods:29")
	# 1000/4=250，/5=50；单船份额50。
	assert_eq(enemy.goods_id, goods)
	assert_eq(enemy.goods_amount, 50)
	# free=u16(1000-10-50)=940；水u16(32*940)//100=300，粮319，材u16(3*940)//100=28。
	assert_eq(pool.find(ShipCargoAmount.new(&"water", -1, 0)).amount, 300)
	assert_eq(pool.find(ShipCargoAmount.new(&"food", -1, 0)).amount, 319)
	assert_eq(pool.find(ShipCargoAmount.new(&"materials", -1, 0)).amount, 28)
	assert_eq(pool.find(ShipCargoAmount.new(&"ammunition", -1, 0)).amount, 10)
	assert_eq(pool.find(ShipCargoAmount.new(&"goods", goods, 0)).amount, 50)


## ACC-M10-RESULT-C26
func test_generation_gate_r2_precedes_merchant_class_and_common_branch() -> void:
	for case: Array in [[11, [0, 0, 0, 0]], [15, [1, 0, 0, 0]], [11, [1, 5, 2, 0, 0, 0]]]:
		var session: BattleSession = CombatFixture.session([], fail_test)
		var side: BattleSide = session.battle.sides[1]
		var enemy: Fleet = session.state.fleet(side.fleet_uid)
		enemy.goods_id = -1
		var slot: int = case[0]
		enemy.slot = slot
		var unit: BattleUnit = side.units[0]
		unit.ammunition = 0
		session.state.ship(unit.ship_uid).cargo_capacity = 1000
		var raw: Array = case[1]
		var values: Array[int] = []
		values.assign(raw)
		var rng: TestSequenceRng = TestSequenceRng.new(values)
		session.ctx.rng.main = rng
		LootFlow.build_pool(session, side, [unit])
		if values.size() == 6:
			# 普通：R6=2→原货12，1000/5=200。
			assert_eq(rng.bounds, [2, 10, 6, 5, 5, 2])
			assert_eq(enemy.goods_id, session.ctx.data.id_of(&"original:goods:12"))
			assert_eq(enemy.goods_amount, 200)
		else:
			# R2=0，或R2=1但非商船：不抽类别、不生成货物，货池仍抽补给随机。
			assert_eq(rng.bounds, [2, 5, 5, 2])
			assert_eq(enemy.goods_amount, 0)


## ACC-M10-RESULT-C27、ACC-M10-RESULT-C28
func test_supply_product_and_pool_accumulation_wrap_unsigned_word() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var side: BattleSide = session.battle.sides[1]
	var enemy: Fleet = session.state.fleet(side.fleet_uid)
	enemy.goods_id = 0
	enemy.goods_amount = 0
	var unit: BattleUnit = side.units[0]
	unit.ammunition = 10
	session.state.ship(unit.ship_uid).cargo_capacity = 40000
	session.ctx.rng.main = TestSequenceRng.new([4, 0, 0])
	var pool: ShipCargoPool = LootFlow.build_pool(session, side, [unit])
	# free=39990；34*39990=1359660→u16 48940→489（非完整乘积13596）。
	assert_eq(pool.find(ShipCargoAmount.new(&"water", -1, 0)).amount, 489)
	var sum: ShipCargoPool = ShipCargoPool.new()
	LootFlow.add(sum, &"water", -1, 40000)
	LootFlow.add(sum, &"water", -1, 40000)
	assert_eq(sum.find(ShipCargoAmount.new(&"water", -1, 0)).amount, 14464)


## ACC-M10-RESULT-C33
func test_cargo_cancel_prompt_uses_wrapped_nine_word_sum_and_no_resumes() -> void:
	for wrapped: bool in [true, false]:
		# RC-262：原版 219/211 改写为写明剩货去向的问句，判断条件不变。
		var prompt: String = "combat.spoils.cargo_done" if wrapped else "combat.spoils.cargo_left"
		var confirm: String = "confirm:" + String(TextRef.ui(prompt).id)
		var session: BattleSession = CombatFixture.session(
			[
				{"expect": "combat.cargo.ship", "cancelled": true},
				{"expect": confirm, "choose": 0},
				{"expect": "combat.cargo.ship", "cancelled": true},
				{"expect": confirm, "choose": 1}
			],
			fail_test
		)
		var pool: ShipCargoPool = ShipCargoPool.new()
		pool.items.append(ShipCargoAmount.new(&"water", -1, 65535))
		pool.items.append(ShipCargoAmount.new(&"food", -1, 1 if wrapped else 2))
		var before: Dictionary = session.state.to_dict()
		session.ctx.rng.main.set_trace(true)
		await BattleCargoFlow.run(session, pool)
		var ui: ScriptedInteraction = session.ctx.ui._interaction
		assert_eq(ui.remaining(), 0)
		# 是：余货只在调用方局部，丢弃不写任何状态。
		assert_eq(session.state.to_dict(), before)
		assert_eq(session.ctx.rng.main.trace().size(), 0)


## ACC-M10-RESULT-C39
func test_loot_without_economy_reports_once_and_writes_nothing() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.services.economy = null
	session.ctx.rng.main.set_trace(true)
	var before: Dictionary = session.state.to_dict()
	Diagnostics.clear()
	await LootFlow.run(session)
	await LootFlow.run(session)
	assert_eq(_codes().count(&"combat.loot_economy_unwired"), 1)
	assert_eq(session.state.to_dict(), before)
	assert_eq(session.ctx.rng.main.trace().size(), 0)


## ACC-M10-RESULT-C39
func test_loot_without_fleet_keeps_committed_gold_and_skips_pool_random() -> void:
	var session: BattleSession = CombatFixture.session([_shown(560)], fail_test)
	var enemy: Fleet = session.state.fleet(session.battle.sides[1].fleet_uid)
	enemy.item_ids.clear()
	enemy.money_hundreds = 0
	session.services.fleet = null
	var money: int = session.services.economy.get_money()
	session.ctx.rng.main.set_trace(true)
	Diagnostics.clear()
	await LootFlow.run(session)
	# u16(0+1)*100 已提交，不因后续缺服务回滚。
	assert_eq(session.services.economy.get_money(), money + 100)
	assert_has(_codes(), &"combat.loot_fleet_unwired")
	assert_eq(session.ctx.rng.main.trace().size(), 0)
	assert_eq(session.state.player_fleet().ships.size(), 1)


## ACC-M10-RESULT-C39
func test_pool_without_world_and_capture_or_cargo_without_fleet_are_rejected() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var side: BattleSide = session.battle.sides[1]
	session.services.world = null
	session.ctx.rng.main.set_trace(true)
	var before: Dictionary = session.state.to_dict()
	Diagnostics.clear()
	var pool: ShipCargoPool = LootFlow.build_pool(session, side, [side.units[0]])
	assert_true(pool.items.is_empty())
	session.services.fleet = null
	await CaptureFlow.run(session, [side.units[0]])
	var cargo: ShipCargoPool = ShipCargoPool.new()
	cargo.items.append(ShipCargoAmount.new(&"water", -1, 5))
	await BattleCargoFlow.run(session, cargo)
	var codes: Array[StringName] = _codes()
	assert_has(codes, &"combat.loot_world_unwired")
	assert_has(codes, &"combat.capture_fleet_unwired")
	assert_has(codes, &"combat.cargo_fleet_unwired")
	assert_eq(session.state.to_dict(), before)
	assert_eq(session.ctx.rng.main.trace().size(), 0)
	var ui: ScriptedInteraction = session.ctx.ui._interaction
	assert_eq(ui.menus.size(), 0)


## ACC-M10-RESULT-C40
func test_diplomacy_and_cleanup_without_world_skip_random_and_writes() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.person(session.state.player.hero_id).nation_id = 0
	session.services.world = null
	session.ctx.rng.main.set_trace(true)
	var before: Dictionary = session.state.to_dict()
	Diagnostics.clear()
	await DiplomacyFlow.run(session, 0)
	DiplomacyFlow.award_fame(session, 0)
	BattleCleanupFlow.recompute_and_disband(session, 6)
	var codes: Array[StringName] = _codes()
	assert_eq(codes.count(&"combat.diplomacy_service_unwired"), 1)
	assert_has(codes, &"combat.cleanup_service_unwired")
	assert_eq(session.state.to_dict(), before)
	assert_eq(session.ctx.rng.main.trace().size(), 0)
	assert_true(session.owns())


## ACC-M10-RESULT-C40
func test_outcome_without_story_finishes_settlement_and_reports_once() -> void:
	var session: BattleSession = CombatFixture.session([_shown(563)], fail_test)
	session.services.story = null
	Diagnostics.clear()
	var outcome: BattleOutcome = await OutcomeFlow.run(session, BattleOutcome.make(1))
	assert_eq(outcome.flow_result.kind, FlowResult.Kind.OK)
	assert_eq(_codes().count(&"combat.story_unwired"), 1)
	assert_eq(session.battle.log.size(), 1)


## ACC-M10-RESULT-C40
func test_ammo_writeback_without_fleet_reports_and_leaves_inventory() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.battle.sides[0].units[0].ammunition = 3
	var ammunition: int = session.state.inventories[0].ammunition
	session.services.fleet = null
	Diagnostics.clear()
	BattleCleanupFlow.ammo(session)
	assert_has(_codes(), &"combat.fleet_unwired")
	assert_eq(session.state.inventories[0].ammunition, ammunition)


## ACC-M10-RESULT-C41
func test_pre_battle_without_story_still_runs_dialogue_and_surrender_needs_services() -> void:
	var session: BattleSession = CombatFixture.session([_shown(812), _shown(814)], fail_test)
	session.services.story = null
	Diagnostics.clear()
	assert_eq(await PreBattleFlow.run(session, BattleSetup.new()), 0)
	assert_has(_codes(), &"combat.story_unwired")
	var other: BattleSession = CombatFixture.session([], fail_test)
	other.services.economy = null
	var before: Dictionary = other.state.to_dict()
	Diagnostics.clear()
	await PreBattleFlow.surrender(other, false)
	assert_has(_codes(), &"combat.surrender_service_unwired")
	assert_eq(other.result.kind, FlowResult.Kind.CANCELLED)
	assert_eq(other.state.to_dict(), before)


class HookStory:
	extends StoryService
	var reply: FlowResult = FlowResult.make()
	var draws_at_call: int = -1
	var fleet_uids: Array[int] = []
	var strengths_at_call: Array[int] = []

	func run_pre_battle_hooks(ctx: FlowContext, _battle: BattleSetup) -> FlowResult:
		draws_at_call = ctx.rng.main.trace().size()
		for uid: int in fleet_uids:
			strengths_at_call.append(ctx.state.fleet(uid).strength)
		return reply


func _reply(data: Dictionary) -> FlowResult:
	var result: FlowResult = FlowResult.make()
	result.data = data
	return result


## ACC-M10-RESULT-C18
func test_pre_battle_routes_cancel_load_skip_and_public_match() -> void:
	# 取消（normal_return=false）置8不进对话；非OK（读档）置8并带回结果。
	var replies: Array[FlowResult] = [
		_reply({"normal_return": false}), FlowResult.make(FlowResult.Kind.LOAD_REQUESTED)
	]
	for reply: FlowResult in replies:
		var session: BattleSession = CombatFixture.session([], fail_test)
		var story: HookStory = HookStory.new()
		story.reply = reply
		session.services.story = story
		session.ctx.rng.main.set_trace(true)
		assert_eq(await PreBattleFlow.run(session, BattleSetup.new()), 8)
		assert_eq(session.result.kind, reply.kind)
		assert_eq(session.ctx.rng.main.trace().size(), 0)
	# V63任一路径置skip_dialogue：绕过遭遇对话，直接开战。
	var skipped: BattleSession = CombatFixture.session([], fail_test)
	var bypass: HookStory = HookStory.new()
	bypass.reply = _reply({"skip_dialogue": true})
	skipped.services.story = bypass
	assert_eq(await PreBattleFlow.run(skipped, BattleSetup.new()), 0)
	# 公共A1匹配时海盗开场改用810，否则811；不抽随机。
	for matched: bool in [true, false]:
		var session: BattleSession = CombatFixture.session(
			[_shown(810 if matched else 811), _shown(813)], fail_test
		)
		session.state.person(1).nation_id = 6
		var story: HookStory = HookStory.new()
		story.reply = _reply({"public_matched": matched})
		session.services.story = story
		session.ctx.rng.main.set_trace(true)
		assert_eq(await PreBattleFlow.run(session, BattleSetup.new()), 0)
		assert_eq(session.ctx.rng.main.trace().size(), 0)


func _second_ship(session: BattleSession, captain_id: int) -> int:
	var state: GameState = session.state
	var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
	ship.uid = state.alloc_uid()
	ship.slot = 36
	state.ships.append(ship)
	var row: FleetShip = FleetShip.from_dict(state.player_fleet().ships[0].to_dict())
	row.uid = state.alloc_uid()
	row.ship_uid = ship.uid
	row.slot = 1
	state.player_fleet().ships.append(row)
	var cargo: ShipInventory = ShipInventory.from_dict(state.inventories[0].to_dict())
	cargo.ship_uid = ship.uid
	cargo.captain_id = captain_id
	state.inventories.append(cargo)
	var unit: BattleUnit = BattleUnit.new()
	unit.side = 0
	unit.ship_uid = ship.uid
	unit.fleet_ship_uid = row.uid
	unit.captain_id = captain_id
	unit.position = Vector2i(20, 26)
	unit.crew = 1
	unit.durability = 1
	session.battle.sides[0].units.append(unit)
	return ship.uid


## ACC-M10-RESULT-C23
func test_low_loyalty_departure_text_release_and_single_port_draw() -> void:
	for before_battle: bool in [true, false]:
		# 战前 787+treat(1)+guard(2)=790；战后结果3/9用791。
		var text: int = 790 if before_battle else 791
		var session: BattleSession = CombatFixture.session([_shown(text)], fail_test)
		var sailor: Person = session.state.person(2)
		sailor.loyalty = 39
		sailor.treat_bonus = true
		sailor.guard_roll_variant = true
		sailor.post = Person.Post.CAPTAIN
		var uid: int = _second_ship(session, sailor.id)
		# 主角船长即使忠诚低也不离队。
		session.state.person(session.state.player.hero_id).loyalty = 0
		var rng: TestSequenceRng = TestSequenceRng.new([10])
		session.ctx.rng.main = rng
		await BattleReleaseFlow.low_loyalty(session, before_battle)
		# R54+3：10→原港13。
		assert_eq(rng.bounds, [54])
		assert_eq(sailor.post, Person.Post.UNEMPLOYED)
		assert_eq(sailor.fleet_uid, -1)
		assert_eq(sailor.port_id, session.ctx.data.id_of(&"original:port:13"))
		assert_eq(session.battle.sides[0].units.size(), 1)
		assert_not_null(session.state.ship(uid))
		var ui: ScriptedInteraction = session.ctx.ui._interaction
		assert_eq(ui.remaining(), 0)


## ACC-M10-RESULT-C23
func test_loyalty_forty_stays_and_pre_battle_gap_gate_is_inclusive() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	session.state.person(2).loyalty = 40
	_second_ship(session, 2)
	session.ctx.rng.main.set_trace(true)
	await BattleReleaseFlow.low_loyalty(session, true)
	assert_eq(session.ctx.rng.main.trace().size(), 0)
	assert_eq(session.battle.sides[0].units.size(), 2)
	# 战前门：玩家实力+20 ≤ 敌方才扫低忠诚；差20触发，差19不触发。
	for gap: int in [19, 20]:
		var answers: Array[Dictionary] = [_shown(812), _shown(814)]
		if gap == 20:
			answers.append(_shown(790))
		var weak: BattleSession = CombatFixture.session(answers, fail_test)
		weak.services.story = null
		var sailor: Person = weak.state.person(2)
		sailor.loyalty = 0
		sailor.treat_bonus = true
		sailor.guard_roll_variant = true
		_second_ship(weak, 2)
		weak.strengths = Vector2i(100, 100 + gap)
		assert_eq(await PreBattleFlow.run(weak, BattleSetup.new()), 0)
		var ui: ScriptedInteraction = weak.ctx.ui._interaction
		assert_eq(ui.remaining(), 0)
		assert_eq(weak.battle.sides[0].units.size(), 1 if gap == 20 else 2)


## ACC-M10-INIT-C24
func test_strength_commit_and_initial_random_precede_a1_hook() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var setup: BattleSetup = BattleSetup.new()
	setup.attacker_fleet_uid = session.battle.sides[0].fleet_uid
	setup.defender_fleet_uid = session.battle.sides[1].fleet_uid
	setup.terrain_samples.resize(36)
	var player: Fleet = session.state.player_fleet()
	var enemy: Fleet = session.state.fleet(setup.defender_fleet_uid)
	for fleet: Fleet in [player, enemy]:
		fleet.world_x = 100
		fleet.world_y = 100
		fleet.strength = 12345
	var story: HookStory = HookStory.new()
	story.reply = _reply({"normal_return": false})
	story.fleet_uids.assign([player.uid, enemy.uid])
	session.services.story = story
	# 期望在开战前取值：结果8后续解散会再改写敌方实力。
	var expected: Array[int] = [PreBattleRules.strength(player), PreBattleRules.strength(enemy)]
	session.ctx.rng.main.set_trace(true)
	var service: CombatService = session.services.combat as CombatService
	var result: BattleOutcome = await service.run_battle(session.ctx, setup)
	assert_eq(result.result_code, 8)
	# A1调用时双方实力已按舰队重算写入，风强/风向等初始化随机已全部消费。
	assert_eq(story.strengths_at_call, expected)
	assert_ne(story.strengths_at_call[0], 12345)
	var tags: Array[StringName] = []
	for entry: RngTraceEntry in session.ctx.rng.main.trace().slice(0, story.draws_at_call):
		tags.append(entry.tag)
	assert_has(tags, &"combat.wind_strength")
	assert_has(tags, &"combat.wind_direction")


## ACC-M10-COMMAND-C40
func test_offscreen_boarding_disables_escort_and_reports_name_without_dialogue() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var uid: int = _second_ship(session, 2)
	session.state.ship(uid).custom_name = "白帆号"
	var target: BattleUnit = session.battle.sides[0].units[1]
	var attacker: BattleUnit = session.battle.sides[1].units[0]
	target.position = Vector2i(4, 4)
	attacker.position = Vector2i(5, 4)
	target.durability = 100
	target.max_durability = 100
	session.battle.map.tiles[AiScores.index(target.position)] = 0x25
	assert_false(session.battle.viewport.has_point(target.position))
	assert_false(session.battle.viewport.has_point(attacker.position))
	session.ctx.rng.main.set_trace(true)
	assert_true(await AttackFlow.run(session, attacker, target))
	assert_eq(session.ctx.rng.main.trace().size(), 4, "只抽双方接舷伤亡")
	var desc: FleetShip = ShipRules.descriptor(session.state, uid)
	assert_eq(desc.crew, 0)
	assert_eq(desc.durability, 100)
	assert_eq(desc.activity, 1)
	assert_false(target.can_act())
	assert_eq(session.battle.map.tiles[AiScores.index(target.position)], 0x85)
	var reports: Array[TextRef] = []
	for event: GameEvent in session.ctx.events.history():
		if event.type == &"combat.log":
			reports.append(event.data["text"])
		assert_ne(event.type, &"audio.sfx")
	assert_eq(reports.size(), 1)
	if reports.size() == 1:
		assert_eq(reports, session.battle.log)
		var text: TextService = TextService.load_from("res://content/text")
		assert_eq(text.plain(reports[0]), "白帆号遭敌接舷，水手全失，已无法航行。")
