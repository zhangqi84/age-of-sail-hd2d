# 需求：REQ-M10-RESULT   验收：ACC-M10-RESULT
extends GutTest


## ACC-M07-SHIPS-C14、ACC-M07-SHIPS-C20、ACC-M10-RESULT-C36
func test_release_preserves_entities_names_and_navigation_byte() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var row: FleetShip = session.state.player_fleet().ships[0]
	var ship: Ship = session.state.ship(row.ship_uid)
	var cargo: ShipInventory = ShipRules.inventory(session.state, ship.uid)
	ship.custom_name = "留下名字"
	cargo.sailing_crew_percent = 37
	cargo.secondary_crew_percent = 25
	cargo.captain_id = 2
	session.state.person(2).post = Person.Post.CAPTAIN
	var counts: Array[int] = [session.state.ships.size(), session.state.inventories.size()]
	assert_true(session.services.fleet.release_battle_ship(ship.uid))
	assert_eq([session.state.ships.size(), session.state.inventories.size()], counts)
	assert_eq(ship.custom_name, "留下名字")
	assert_eq(ship.type_id, -1)
	assert_eq(ship.cargo_capacity, 0)
	assert_eq(row.activity, 0)
	assert_eq(row.durability, 255)
	assert_eq(row.cannons, 255)
	assert_eq(cargo.secondary_crew_percent, 50)
	assert_eq(cargo.sailing_crew_percent, 37)
	assert_eq(cargo.captain_id, -1)
	assert_eq(session.state.person(2).post, Person.Post.UNASSIGNED)
	var before: Dictionary = session.state.to_dict()
	assert_false(session.services.fleet.release_battle_ship(999999))
	assert_eq(session.state.to_dict(), before)


## ACC-M10-RESULT-C35
func test_goods_commit_rejects_entire_invalid_record() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var uid: int = session.state.player_fleet().ships[0].ship_uid
	var before: Dictionary = session.state.to_dict()
	assert_false(
		session.services.fleet.commit_battle_goods(uid, [0, 1, -1, -1, -1], [4, 65536, 0, 0, 0])
	)
	assert_eq(session.state.to_dict(), before)
	assert_true(
		session.services.fleet.commit_battle_goods(uid, [0, 1, -1, -1, -1], [4, 65535, 0, 0, 0])
	)
	assert_eq(ShipRules.inventory(session.state, uid).cargo_amounts, [4, 65535, 0, 0, 0])


## ACC-M07-SHIPS-C05、ACC-M10-RESULT-C36
func test_release_then_purchase_retires_old_identity_and_store_roundtrips() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var state: GameState = session.state
	var old_uid: int = state.player_fleet().ships[0].ship_uid
	var type_id: int = state.ship(old_uid).type_id
	var old_desc: FleetShip = FleetShip.from_dict(state.player_fleet().ships[0].to_dict())
	old_desc.uid = state.alloc_uid()
	old_desc.slot = 0
	old_desc.activity = 0
	state.reserve_ships.append(old_desc)
	var fields: StoryProjection = StoryProjection.new(
		session.ctx, StoryVars.new(state.story, "public")
	)
	var captured: Dictionary = fields.bind({"kind": "ship", "_id": 0}, {})
	var captured_entity: Dictionary = captured["entity"]
	var captured_uid: int = captured_entity["id"]
	assert_eq(captured_uid, old_uid)
	assert_true(session.services.fleet.release_battle_ship(old_uid))
	assert_not_null(state.ship(old_uid))
	var uid: int = session.services.fleet.acquire_ship(type_id, &"purchase")
	assert_gt(uid, old_uid)
	assert_null(state.ship(old_uid))
	assert_eq(state.ship(uid).slot, 0)
	assert_eq(old_desc.ship_uid, -1)
	assert_eq(old_desc.ship_link, "dangling")
	assert_eq(old_desc.raw_ship_index, 0)
	# 已捕获剧情引用保存UID；新bind才从当前槽取得新身份。
	assert_eq(captured_uid, old_uid)
	var rebound: Dictionary = fields.bind({"kind": "ship", "_id": 0}, {})
	var rebound_entity: Dictionary = rebound["entity"]
	var rebound_uid: int = rebound_entity["id"]
	assert_eq(rebound_uid, uid)
	fields.field(captured, "Ship.custom_name")
	assert_false(fields.valid)
	var reserve_fields: StoryProjection = StoryProjection.new(
		session.ctx, StoryVars.new(state.story, "public")
	)
	assert_eq(reserve_fields.bind({"kind": "fleet_ship", "_id": 10}, {}), {})
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), session.ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error == OK:
		# SaveStore按已安装包归一化meta；业务状态逐字段保持一致。
		var expected: Dictionary = state.to_dict()
		var actual: Dictionary = loaded.state.to_dict()
		expected.erase("meta")
		actual.erase("meta")
		assert_eq(actual, expected)
		assert_null(loaded.state.ship(old_uid))


## ACC-M10-RESULT-C08
func test_cleanup_ammunition_converts_signed_word_before_writeback() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var unit: BattleUnit = session.battle.sides[0].units[0]
	unit.ammunition = 65535
	BattleCleanupFlow.ammo(session)
	assert_eq(ShipRules.inventory(session.state, unit.ship_uid).ammunition, -1)
	assert_not_null(GameState.from_dict(session.state.to_dict()))


## ACC-M10-RESULT-C34
func test_loot_signed_goods_writeback_survives_store_roundtrip() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var side: BattleSide = session.battle.sides[1]
	var enemy: Fleet = session.state.fleet(side.fleet_uid)
	enemy.goods_id = 0
	enemy.goods_amount = -1
	var pool: ShipCargoPool = LootFlow.build_pool(session, side, [side.units[0]])
	assert_false(pool.items.is_empty())
	assert_eq(enemy.goods_amount, -1)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), session.ctx.data)
	assert_eq(store.save("slot_01", SaveData.capture(session.state, 0)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error == OK:
		assert_eq(loaded.state.fleet(enemy.uid).goods_amount, -1)


## ACC-M07-SHIPS-C05、ACC-M07-SHIPS-C12、ACC-M10-RESULT-C36
func test_release_then_script_reserve_uses_same_instance_reclamation() -> void:
	var session: BattleSession = CombatFixture.session([], fail_test)
	var state: GameState = session.state
	var old_uid: int = state.player_fleet().ships[0].ship_uid
	var type_id: int = state.ship(old_uid).type_id
	assert_true(session.services.fleet.release_battle_ship(old_uid))
	var uid: int = ScriptFleetRules.reserve(state, session.ctx.data, type_id)
	assert_gt(uid, old_uid)
	assert_null(state.ship(old_uid))
	assert_eq(state.ship(uid).slot, 0)
	assert_eq(ShipRules.descriptor(state, uid).activity, 2)
	assert_not_null(GameState.from_dict(state.to_dict()))
