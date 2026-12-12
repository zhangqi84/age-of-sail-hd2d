# 需求：REQ-M08-NATION   验收：ACC-M08-NATION
extends GutTest


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	for slot: int in range(40, 65):
		var template: Ship = Ship.from_dict(state.ships[0].to_dict())
		template.uid = state.alloc_uid()
		template.slot = slot
		template.type_id = slot - 40
		state.ships.append(template)
	for slot: int in [1, 2, 5, 7, 8, 11, 17]:
		var fleet: Fleet = Fleet.from_dict(state.fleets[0].to_dict())
		fleet.uid = state.alloc_uid()
		fleet.slot = slot
		fleet.status_condition_0 = false
		fleet.ships.clear()
		state.fleets.append(fleet)
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


## ACC-M08-NATION-C28
## ACC-M08-NATION-C42
func test_tables_match_locked_chinese_oracle() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/nation_vectors.json")
	)
	for family: int in 3:
		var expected: Array[int] = []
		var raw: Array = oracle.refill_tables[family]
		expected.assign(raw)
		assert_eq(NationRebuild.TABLES[family], expected)
	for row: Dictionary in oracle.upgrade_vectors:
		var kind: int = row.kind
		var rank: int = row.rank
		var slot: int = row.slot
		assert_eq(NationRivals.template_slot(kind, rank), slot)


## ACC-M08-NATION-C28
## ACC-M08-NATION-C29
func test_merchant_budget_is_per_nation_p0_and_active_only_visits_first_slot() -> void:
	var ctx: FlowContext = context()
	BattleWorldCommit.nation(ctx.state, 0).guild_profit = 0
	BattleWorldCommit.nation(ctx.state, 1).guild_profit = 30000
	var first: Fleet = NationDomain.fleet_at(ctx.state, 1)
	first.status_condition_0 = true
	assert_true(ctx.services.fleet.fill_world_ship(first.uid, 0, 40, 4))
	var rng: TestSequenceRng = TestSequenceRng.new([])
	NationRebuild.run(ctx, 0, rng)
	assert_eq(first.ships.size(), 1)
	assert_eq(NationDomain.fleet_at(ctx.state, 2).ships.size(), 5)
	assert_eq(NationDomain.fleet_at(ctx.state, 11).ships.size(), 5, "国家1也读P0，并重新获得5预算")
	assert_eq(rng.bounds.size(), 20)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C29
func test_voyager_decrements_per_fleet_and_convoy_uses_hex30_base() -> void:
	var ctx: FlowContext = context()
	BattleWorldCommit.nation(ctx.state, 0).guild_profit = IntOps.u16(-225)
	var rng: TestSequenceRng = TestSequenceRng.new([])
	NationRebuild.run(ctx, 2, rng)
	assert_eq(NationDomain.fleet_at(ctx.state, 7).ships.size(), 10)
	assert_eq(NationDomain.fleet_at(ctx.state, 8).ships.size(), 0)
	assert_eq(NationDomain.fleet_at(ctx.state, 17).ships.size(), 10)
	assert_eq(rng.bounds.size(), 40)
	NationRebuild.run(ctx, 1, rng)
	var convoy: Fleet = NationDomain.fleet_at(ctx.state, 5)
	assert_eq(convoy.ships.size(), 2)
	assert_eq(convoy.ships[0].raw_ship_index, 59, "4779C低nibble B + 30h")
	assert_eq(convoy.ships[0].cannon_type, 1)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C32
## ACC-M08-NATION-C34
func test_relaunch_first_flagship_gate_reuse_and_no_fallback() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = NationDomain.fleet_at(ctx.state, 1)
	ctx.state.fleets = [ctx.state.player_fleet(), fleet]
	var rng: TestSequenceRng = TestSequenceRng.new([])
	NationRelaunch.run(ctx, rng)
	assert_eq(rng.bounds, [2], "旗舰缺失也消费门槛R2")
	assert_false(fleet.status_condition_0)

	assert_true(ctx.services.fleet.fill_world_ship(fleet.uid, 0, 40, 1))
	var person: Person = ctx.state.person(6)
	person.fleet_link = Person.FleetLink.NONE
	person.fleet_uid = -1
	person.fleet_interaction_eligible = true
	person.nation_id = 0
	person.national_command_modifier = false
	BattleWorldCommit.nation(ctx.state, 0).guild_profit = 100
	BattleWorldCommit.nation(ctx.state, 0).capital_port_id = 0
	rng = TestSequenceRng.new([1, 0, 2, 9])
	NationRelaunch.run(ctx, rng)
	assert_eq(rng.bounds, [2, 2, 3, 10])
	assert_eq([fleet.money_hundreds, fleet.port_wait_days, fleet.admiral_id], [13, 14, 6])
	assert_eq(person.fleet_uid, fleet.uid)
	assert_eq(person.post, Person.Post.ADMIRAL)
	assert_eq(fleet.ships.size(), 1)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))
	fleet.status_condition_0 = false
	for other: Person in ctx.state.persons:
		other.fleet_interaction_eligible = true
	rng = TestSequenceRng.new([0, 1])
	NationRelaunch.run(ctx, rng)
	assert_eq(rng.bounds, [2, 2], "new无空位不得退回reuse或消费treasury随机")
	assert_false(fleet.status_condition_0)


## ACC-M08-NATION-C41
## ACC-M08-NATION-C42
func test_rival_strength_gate_and_first_inactive_slot() -> void:
	var ctx: FlowContext = context()
	var fleet: Fleet = NationDomain.fleet_at(ctx.state, 1)
	var person: Person = ctx.state.person(1)
	for other: Person in ctx.state.persons:
		if other.id == ctx.state.player.hero_id:
			continue
		other.fleet_link = Person.FleetLink.NONE
		other.fleet_uid = -1
	person.fleet_link = Person.FleetLink.FLEET
	person.fleet_uid = fleet.uid
	ctx.state.player_fleet().ships[0].durability = 0
	assert_true(ctx.services.fleet.fill_world_ship(fleet.uid, 0, 40, 1))
	var rng: TestSequenceRng = TestSequenceRng.new([0])
	NationRivals.ships(ctx, rng)
	assert_eq(rng.bounds, [3])
	assert_eq(fleet.ships.size(), 1)
	rng = TestSequenceRng.new([1, 2])
	NationRivals.ships(ctx, rng)
	assert_eq(rng.bounds, [3, 3])
	assert_eq(fleet.ships.size(), 2)
	assert_eq(fleet.ships[1].raw_ship_index, 61)
	assert_eq(fleet.ships[1].cannon_type, 3)
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NATION-C40
func test_rival_roles_cover_original_groups_and_reject_extensions() -> void:
	var person: Person = Person.new()
	person.post = Person.Post.ADMIRAL
	person.fleet_interaction_eligible = true
	person.rival_gift_eligible = true
	var fleet: Fleet = Fleet.new()
	for group: int in 7:
		for position: int in 10:
			fleet.slot = group * 10 + position
			assert_true(NationRivals.eligible(person, fleet, 1))
			assert_eq(NationRivals.eligible(person, fleet, 6), group == 6 or position >= 5)
			assert_eq(NationRivals.kind_for(6, fleet), 2 if position >= 7 else 1)
	for slot: int in [-1, 70, 80]:
		fleet.slot = slot
		assert_false(NationRivals.eligible(person, fleet, 1))
		assert_false(NationRivals.eligible(person, fleet, 6))
