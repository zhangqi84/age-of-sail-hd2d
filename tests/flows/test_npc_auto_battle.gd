# 需求：REQ-M08-NPC   验收：ACC-M08-NPC
extends GutTest


## ACC-M08-NPC-C22
func test_chinese_loot_oracle_unsigned_room_and_negative_cargo() -> void:
	var oracle: Dictionary = JSON.parse_string(
		PackFiles.read_text("res://tests/oracles/world/npc_business_vectors.json")
	)
	for row: Dictionary in oracle.loot:
		var a: Fleet = Fleet.new()
		var b: Fleet = Fleet.new()
		a.goods_amount = row.before[0]
		b.goods_amount = row.before[1]
		a.money_hundreds = row.before[2]
		b.money_hundreds = row.before[3]
		NpcAutoBattle.loot(a, b)
		var expected: Array[int] = []
		var raw_expected: Array = row.after
		expected.assign(raw_expected)
		assert_eq([a.goods_amount, b.goods_amount, a.money_hundreds, b.money_hundreds], expected)


## ACC-M08-NPC-C20
## ACC-M08-NPC-C21
## ACC-M08-NPC-C22
## ACC-M08-NPC-C23
func test_descending_slots_repeated_loot_and_non_generic_retirement_rng() -> void:
	var ctx: FlowContext = context()
	var a: Fleet = npc(ctx, 1, 6, 10)
	var b: Fleet = npc(ctx, 11, 7, 1)
	a.strength = 30
	b.strength = 0
	b.goods_amount = 100
	b.money_hundreds = 100
	var last: FleetShip = FleetShip.from_dict(b.ships[0].to_dict())
	last.uid = ctx.state.alloc_uid()
	last.slot = 9
	last.durability = 2
	b.ships.append(last)
	ctx.state.person(7).portrait_selector = 0
	var world: WorldService = ctx.services.world
	world.last_dispatch_nation = 6
	var rng: TestSequenceRng = TestSequenceRng.new([1, 41])
	NpcAutoBattle.run(ctx, world, a, b, false, rng)
	assert_eq([b.ships[0].activity, last.activity], [0, 0])
	assert_eq([b.goods_amount, b.money_hundreds], [64, 64])
	assert_eq([a.goods_amount, a.money_hundreds], [36, 36])
	assert_eq(ctx.state.person(7).port_id, 41)
	assert_true(ctx.state.person(7).fleet_interaction_eligible)
	assert_eq(rng.bounds, [10, 42], "海盗a6、退场b25不取外交随机")
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


func context() -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	state.calendar.tick = 18
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new([], fail_test),
		events,
		Services.for_state(state, data, events)
	)


func npc(ctx: FlowContext, slot: int, person_id: int, durability: int) -> Fleet:
	var fleet: Fleet = Fleet.from_dict(ctx.state.player_fleet().to_dict())
	fleet.uid = ctx.state.alloc_uid()
	fleet.slot = slot
	fleet.admiral_id = person_id
	fleet.status_condition_0 = true
	fleet.status_condition_4 = false
	fleet.status_condition_6 = false
	fleet.objective = 7
	fleet.home_port_id = 0
	fleet.goods_amount = 0
	fleet.ships[0].uid = ctx.state.alloc_uid()
	fleet.ships[0].durability = durability
	fleet.ships[0].crew = 30
	ctx.state.fleets.append(fleet)
	var person: Person = ctx.state.person(person_id)
	person.fleet_link = Person.FleetLink.FLEET
	person.raw_fleet_index = slot
	person.fleet_uid = fleet.uid
	person.fleet_interaction_eligible = true
	person.portrait_selector = 0xc000
	return fleet


## ACC-M08-NPC-C20
## ACC-M08-NPC-C21
## ACC-M08-NPC-C22
## ACC-M08-NPC-C23
func test_entry_budget_counterattack_survives_retirement_and_alias_uses_cached_country() -> void:
	var ctx: FlowContext = context()
	var a: Fleet = npc(ctx, 1, 6, 10)
	var b: Fleet = npc(ctx, 11, 7, 2)
	a.strength = 20
	b.strength = 30
	a.money_hundreds = 59999
	a.goods_amount = 999
	b.money_hundreds = 100
	b.goods_amount = 100
	b.goods_id = 12
	var world: WorldService = ctx.services.world
	world.last_dispatch_nation = 5
	BattleWorldCommit.nation(ctx.state, 6).merchant_port_id = 10
	var rng: TestSequenceRng = TestSequenceRng.new([1])
	NpcAutoBattle.run(ctx, world, a, b, false, rng)
	assert_eq(a.ships[0].durability, 7, "反击用入口30/10，不重读已沉没目标强度")
	assert_eq([b.ships[0].activity, b.ships[0].durability, b.ships[0].crew], [0, 2, 30])
	assert_eq([b.admiral_id, ctx.state.person(7).raw_fleet_index], [-1, 255])
	assert_eq(a.objective, 0, "目标退场后即使原mode7也回港")
	assert_eq(
		[a.goods_amount, a.money_hundreds, b.goods_amount, b.money_hundreds], [1000, 60000, 80, 80]
	)
	assert_eq(a.goods_id, 12)
	assert_eq(BattleWorldCommit.nation(ctx.state, 6).merchant_port_id, 7)
	assert_eq(rng.bounds, [2], "通用人像短路R10；a5到b25别名仍一次R2")
	assert_not_null(GameState.from_dict(ctx.state.to_dict()))


## ACC-M08-NPC-C20
func test_reverse_damage_has_no_loot_and_zero_budget_zero_durability_sinks() -> void:
	var ctx: FlowContext = context()
	var a: Fleet = npc(ctx, 1, 6, 0)
	var b: Fleet = npc(ctx, 11, 7, 10)
	a.goods_amount = 100
	a.money_hundreds = 100
	b.goods_amount = 0
	b.money_hundreds = 0
	var world: WorldService = ctx.services.world
	world.last_dispatch_nation = -1
	var rng: TestSequenceRng = TestSequenceRng.new([])
	NpcAutoBattle.run(ctx, world, a, b, false, rng)
	assert_eq(a.ships[0].activity, 0)
	assert_eq(
		[a.goods_amount, a.money_hundreds, b.goods_amount, b.money_hundreds], [100, 100, 0, 0]
	)
	assert_eq(rng.bounds.size(), 0, "未知外交上下文不冒取R2")


## ACC-M08-NPC-C18
func test_remote_escape_and_story_gate_preserve_order_and_no_presentation() -> void:
	var ctx: FlowContext = context()
	var a: Fleet = npc(ctx, 1, 6, 10)
	var b: Fleet = npc(ctx, 11, 7, 10)
	var world: WorldService = ctx.services.world
	ctx.state.person(7).seamanship = 100
	var rng: TestSequenceRng = TestSequenceRng.new([99])
	NpcAutoBattle.run(ctx, world, a, b, true, rng)
	assert_eq(a.objective, 7)
	assert_eq(rng.bounds, [150])
	a.objective = 5
	b.status_condition_6 = true
	rng = TestSequenceRng.new([])
	NpcAutoBattle.run(ctx, world, a, b, false, rng)
	assert_eq(a.objective, 0, "先home才检查故事目标门")
	assert_eq(rng.bounds.size(), 0)
	assert_eq(b.ships[0].durability, 10)


## ACC-M08-NPC-C28
func test_extension_encounter_uses_ext_stream_without_touching_main() -> void:
	var ctx: FlowContext = context()
	var a: Fleet = npc(ctx, 70, 6, 10)
	var b: Fleet = npc(ctx, 11, 7, 10)
	ctx.state.person(7).seamanship = 0
	ctx.rng.main.set_trace(true)
	ctx.rng.ext.set_trace(true)
	var seed: int = ctx.rng.main.seed_state
	var world: WorldService = ctx.services.world
	world.last_dispatch_nation = 1
	await EncounterFlow.run(ctx, world, a, b, true)
	assert_eq(ctx.rng.main.seed_state, seed)
	assert_eq(ctx.rng.main.trace().size(), 0)
	assert_eq(ctx.rng.ext.trace().size(), 2)
	if ctx.rng.ext.trace().size() == 2:
		assert_eq(ctx.rng.ext.trace()[0].bound, 150)
		assert_eq(ctx.rng.ext.trace()[-1].bound, 2)


func test_retired_b25_unmapped_port_alias_diagnoses_without_inventing_port() -> void:
	var ctx: FlowContext = context()
	var sailor: Person = ctx.state.person(7)
	sailor.fleet_link = Person.FleetLink.NONE
	sailor.fleet_uid = -1
	var world: WorldService = ctx.services.world
	world.last_dispatch_nation = 5
	var next: NationState = BattleWorldCommit.nation(ctx.state, 6)
	next.merchant_port_id = -1
	var rng: TestSequenceRng = TestSequenceRng.new([1])
	Diagnostics.clear()
	NpcAutoBattle.diplomacy(ctx, world, sailor, rng)
	assert_eq(next.merchant_port_id, -1)
	assert_eq(rng.bounds, [2])
	var warned: bool = false
	for row: Dictionary in Diagnostics.history():
		warned = warned or row.code == &"world.npc_diplomacy_port_alias_unmapped"
	assert_true(warned)


## ACC-M08-NPC-C16
## ACC-M08-NPC-C28
func test_daily_npc_dispatch_passes_extension_stream_through_encounter() -> void:
	var ctx: FlowContext = context()
	var a: Fleet = npc(ctx, 70, 6, 10)
	var b: Fleet = npc(ctx, 11, 7, 10)
	a.world_x = 1000
	a.world_y = 500
	b.world_x = 1000
	b.world_y = 500
	a.objective_argument = b.admiral_id
	ctx.state.player_fleet().world_x = 30
	ctx.state.player_fleet().world_y = 30
	ctx.state.world.current_port_id = -1
	ctx.state.person(7).seamanship = 0
	ctx.rng.main.set_trace(true)
	ctx.rng.ext.set_trace(true)
	var seed: int = ctx.rng.main.seed_state
	var world: WorldService = ctx.services.world
	world.last_dispatch_nation = 1
	var result: FlowResult = await NpcFlow.daily(ctx, world, a)
	var dispatched: bool = result.data.get("npc_auto_battle", false)
	assert_true(dispatched)
	assert_eq(ctx.rng.main.seed_state, seed)
	assert_eq(ctx.rng.main.trace().size(), 0)
	var tags: Array[StringName] = []
	for entry: RngTraceEntry in ctx.rng.ext.trace():
		tags.append(entry.tag)
	assert_eq(tags, [&"world.npc.pursuit_refresh", &"world.npc.escape", &"world.npc.diplomacy"])
