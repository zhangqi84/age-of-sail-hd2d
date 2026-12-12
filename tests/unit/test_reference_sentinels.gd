# 验收：ACC-M11-PERSIST、ACC-X-SAVE-RECOVER、ACC-M08-NPC（#251 原版字节255表示无）
extends GutTest


func test_fleet_admiral_original_none_byte_can_save_and_load() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	assert_eq(store.save("slot_02", SaveData.capture(state, 1)), OK)
	var baseline: SaveLoadResult = store.load("slot_02")
	assert_eq(baseline.error, OK)
	if baseline.error == OK:
		assert_eq(baseline.state.fleets[0].admiral_id, state.fleets[0].admiral_id)
	# #251 主导裁定；SNR2:2C51 解散余部时保留原始255，不改写为-1。
	state.fleets[0].admiral_id = 255
	var error: Error = store.save("slot_01", SaveData.capture(state, 1))
	assert_eq(error, OK)
	if error != OK:
		return
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error == OK:
		assert_eq(loaded.state.fleets[0].admiral_id, 255)


func test_ship_type_original_none_byte_can_save_and_load() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	assert_eq(store.save("slot_02", SaveData.capture(state, 1)), OK)
	var baseline: SaveLoadResult = store.load("slot_02")
	assert_eq(baseline.error, OK)
	if baseline.error == OK:
		assert_eq(baseline.state.ships[0].type_id, state.ships[0].type_id)
	# #251 主导裁定；SNR3:43A 弃船写入255，后续存档仍应可读。
	state.ships[0].type_id = 255
	assert_eq(store.save("slot_01", SaveData.capture(state, 1)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error == OK:
		assert_eq(loaded.state.ships[0].type_id, 255)


func test_empty_original_ship_instance_can_be_reused() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.ships[0].type_id = 255
	assert_eq(ShipRules.free_instance(state), 0)
	ShipRules.retire_reused_instance(state, 0)
	assert_true(state.ships.is_empty())


func test_missing_admiral_reference_remains_rejected() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.fleets[0].admiral_id = 124
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new())
	assert_eq(store.save("slot_01", SaveData.capture(state, 1)), ERR_INVALID_DATA)


func context(answers: Array[Dictionary] = []) -> FlowContext:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var events: EventBus = EventBus.new()
	return FlowContext.new(
		state,
		data,
		ScriptedInteraction.new(answers, fail_test),
		events,
		Services.for_state(state, data, events)
	)


func test_empty_type_rejects_shipyard_operations_without_payment_or_random() -> void:
	var ctx: FlowContext = context(
		[
			{"expect": "shipyard.repair.ship", "choose": 2000},
			{"expect": "shipyard.repair.ship", "cancelled": true}
		]
	)
	ctx.state.ships[0].type_id = 255
	var before: Dictionary = ctx.state.to_dict()
	assert_eq(ShipyardUi.credit_for(ctx, 2000, 0), 0)
	assert_false(await ShipyardCapacityFlow.configure(ctx, 2000, true))
	assert_false(ctx.services.fleet.remodel_capacity(2000, 0, 0))
	assert_false(ctx.services.fleet.repair_full(2000))
	await ShipyardRepairFlow.run(ctx, 0)
	assert_eq(ctx.state.to_dict(), before)
	var scripted: ScriptedInteraction = ctx.ui._interaction as ScriptedInteraction
	assert_eq(scripted.remaining(), 0)


func test_empty_type_cannot_be_captured_or_consume_identity() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	state.ships[0].type_id = 255
	state.persons[1].post = Person.Post.UNASSIGNED
	var before: Dictionary = state.to_dict()
	assert_eq(BattleFleetCommit.capture(state, 2000, 1, 1, {"crew": 10}, {"water": 10}), -1)
	assert_eq(state.to_dict(), before)


func test_empty_admiral_cannot_be_nearby_support() -> void:
	var state: GameState = GameState.from_dict(SyntheticData.state_dict())
	var fleet: Fleet = Fleet.from_dict(state.fleets[0].to_dict())
	fleet.uid = state.alloc_uid()
	fleet.slot = 65
	fleet.status_condition_0 = true
	fleet.admiral_id = 255
	state.fleets.append(fleet)
	assert_true(SupportRules.nearby(state, Vector2i(fleet.world_x, fleet.world_y)).is_empty())


## ACC-M08-NPC-C04
func test_empty_target_admiral_does_not_change_dispatcher_before_class_guard() -> void:
	for empty_admiral: int in [-1, StateReferences.NONE_BYTE]:
		for class_allowed: bool in [false, true]:
			var ctx: FlowContext = context()
			var dispatcher: Fleet = Fleet.from_dict(ctx.state.player_fleet().to_dict())
			dispatcher.uid = ctx.state.alloc_uid()
			dispatcher.slot = 5
			dispatcher.status_condition_4 = false
			dispatcher.status_condition_6 = class_allowed
			dispatcher.objective = 7
			dispatcher.objective_argument = 92
			dispatcher.home_port_id = 17
			dispatcher.port_wait_days = 3
			ctx.state.fleets.append(dispatcher)
			var blocker: Fleet = Fleet.from_dict(dispatcher.to_dict())
			blocker.uid = ctx.state.alloc_uid()
			blocker.slot = 6
			ctx.state.fleets.append(blocker)
			var target: Fleet = Fleet.from_dict(dispatcher.to_dict())
			target.uid = ctx.state.alloc_uid()
			target.slot = 1
			target.admiral_id = empty_admiral
			ctx.state.fleets.append(target)
			assert_eq(NpcMissionRules.class_allowed(ctx.state, dispatcher), class_allowed)
			var before: Dictionary = ctx.state.to_dict()
			var rng: TestSequenceRng = TestSequenceRng.new([0])
			assert_false(NpcMissionRules.assign(ctx.state, ctx.data, dispatcher, 8, rng))
			assert_eq(ctx.state.to_dict(), before, "-1与255均在class guard写任务之前跳过")
			assert_eq(rng.bounds, [4], "目标选择的原随机仍消费一次，不因空提督重抽")


func test_modern_uid_255_remains_a_real_identity() -> void:
	# UID在全部集合中唯一，分两份有效状态证明255仍能作为船与舰队身份。
	for fleet_identity: bool in [true, false]:
		var ctx: FlowContext = context()
		if fleet_identity:
			ctx.state.fleets[0].uid = 255
			ctx.state.persons[0].fleet_uid = 255
		else:
			ctx.state.ships[0].uid = 255
			ctx.state.fleets[0].ships[0].ship_uid = 255
			ctx.state.inventories[0].ship_uid = 255
		var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), ctx.data)
		assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 1)), OK)
		var loaded: SaveLoadResult = store.load("slot_01")
		assert_eq(loaded.error, OK)
		if loaded.error == OK:
			if fleet_identity:
				assert_not_null(loaded.state.fleet(255))
			else:
				assert_not_null(loaded.state.ship(255))


func test_unproven_reference_255_remains_rejected() -> void:
	var ctx: FlowContext = context()
	ctx.state.world.current_port_id = 255
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(ctx.state, 1)), ERR_INVALID_DATA)
