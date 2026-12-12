# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
# #76批准6207376700：原子拒绝、双向关系、只写已批准字段。
extends GutTest


## ACC-M10-RESULT-C35
func test_relation_lookup_and_pair_write_validate_both_sides() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var world: WorldService = WorldService.new(state, data, EventBus.new())
	state.nations.clear()
	for id: int in 2:
		var row: NationState = NationState.new()
		row.id = id
		row.relations.assign([100, 100])
		state.nations.append(row)
	assert_true(world.commit_battle_relation(0, 1, 61))
	assert_eq(world.get_relation(0, 1), 61)
	assert_eq(world.get_relation(1, 0), 61)
	assert_false(world.commit_battle_relation(0, 2, 0))
	assert_false(world.commit_battle_relation(0, 1, 201))
	assert_eq(world.get_relation(0, 1), 61)


## ACC-M10-RESULT-C35
func test_fame_friendliness_and_fleet_reject_partial_writes() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var world: WorldService = WorldService.new(state, data, EventBus.new())
	var fame: HeroFame = HeroFame.new()
	fame.id = state.player.hero_id
	fame.relations.assign([100, 100])
	state.hero_fame.assign([fame])
	assert_false(world.commit_battle_fame({"piracy": 123, "rank": 256}))
	assert_eq(fame.piracy, 0)
	assert_true(world.commit_battle_fame({"piracy": 123, "rank": 0}))
	assert_true(world.commit_battle_friendliness(1, 41))
	assert_false(world.commit_battle_friendliness(9, 1))
	assert_eq(fame.relations, [100, 41])
	var owner: Fleet = state.player_fleet()
	var strength: int = owner.strength
	assert_false(world.commit_battle_fleet(owner.uid, {"strength": 0, "objective": -1}))
	assert_eq(owner.strength, strength)
	assert_true(world.commit_battle_fleet(owner.uid, {"strength": 0, "status_condition_0": false}))
	assert_eq(owner.strength, 0)
	assert_false(owner.status_condition_0)


## ACC-M10-RESULT-C35
func test_goods_word_and_home_action_have_no_partial_invalid_uid_write() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var world: WorldService = WorldService.new(state, data, EventBus.new())
	var fleet: Fleet = state.player_fleet()
	assert_true(world.commit_battle_fleet(fleet.uid, {"goods_amount": -1}))
	assert_eq(fleet.goods_amount, -1)
	assert_false(world.commit_battle_fleet(fleet.uid, {"goods_amount": 32768}))
	assert_eq(fleet.goods_amount, -1)
	fleet.home_port_id = 0
	fleet.objective = 7
	assert_true(world.send_battle_fleet_home(fleet.uid))
	assert_eq(fleet.objective, 0)
	assert_eq(fleet.objective_argument, 0)
	var before: Dictionary = state.to_dict()
	assert_false(world.send_battle_fleet_home(999999))
	assert_eq(state.to_dict(), before)


## ACC-M10-RESULT-C34
func test_goods_signed_boundaries_roundtrip_through_store() -> void:
	var data: GameData = GameData.load_from(SyntheticData.write_package())
	var state: GameState = GameState.from_dict(data.initial_state())
	var world: WorldService = WorldService.new(state, data, EventBus.new())
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	for amount: int in [-32768, -1, 0, 32767]:
		assert_true(world.commit_battle_fleet(state.player_fleet().uid, {"goods_amount": amount}))
		assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
		var loaded: SaveLoadResult = store.load("slot_01")
		assert_eq(loaded.error, OK)
		if loaded.error == OK:
			assert_eq(loaded.state.player_fleet().goods_amount, amount)
