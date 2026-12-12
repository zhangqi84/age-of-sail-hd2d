# 需求：REQ-M07-SHIPS   验收：ACC-M07-SHIPS
# 期望按 exports/people-fleet/dos-v1/effective-contracts.json 的 MOD07:B01..B07 合同手算。
extends GutTest


func _setup() -> Array:
	# 改写合成船型表并重算清单SHA；不改GameData私有表。
	var directory: String = SyntheticData.write_package()
	var path: String = directory.path_join("tables/ship_types.json")
	var document: Dictionary = GameData._read_object(path)
	var entries: Array = document["entries"]
	var row: Dictionary = entries[0]
	row.merge(
		{
			"capacity": 300,
			"template_crew_capacity": 60,
			"cannon_slots": 20,
			"template_material": 2,
			"base_durability": 40,
			"base_rudder": 30,
			"base_sails": 35
		},
		true
	)
	_write(path, document)
	var manifest_path: String = directory.path_join("manifest.json")
	var manifest: Dictionary = GameData._read_object(manifest_path)
	var files: Array = manifest["files"]
	for file: Dictionary in files:
		if file["path"] == "tables/ship_types.json":
			file["sha256"] = PackFiles.sha256(path)
	_write(manifest_path, manifest)
	var data: GameData = GameData.load_from(directory)
	var state: GameState = GameState.from_dict(data.initial_state())
	assert_eq(data.ship_type(0).capacity, 300)
	return [state, data]


func _write(path: String, document: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(document))
	file.close()


func _add_instance(state: GameState, slot: int) -> void:
	var ship: Ship = Ship.from_dict(state.ships[0].to_dict())
	ship.uid = state.alloc_uid()
	ship.slot = slot
	state.ships.append(ship)


## ACC-M07-SHIPS-C03
func test_allocation_takes_first_free_instance_and_template_capacities() -> void:
	var setup: Array = _setup()
	var state: GameState = setup[0]
	var data: GameData = setup[1]
	for slot: int in [1, 2, 5]:
		_add_instance(state, slot)
	var uid: int = ShipRules.acquire(state, data, 0)
	var ship: Ship = state.ship(uid)
	assert_eq(ship.slot, 3, "扫描0..39取第一个空实例")
	assert_eq(ship.type_id, 0)
	assert_eq(ship.material, 2)
	assert_eq(ship.crew_capacity, 60)
	assert_eq(ship.cannon_capacity, 20)
	assert_eq(ship.cargo_capacity, 220, "300-60-20")
	var desc: FleetShip = ShipRules.descriptor(state, uid)
	assert_eq(desc.raw_ship_index, 3)
	assert_eq(desc.slot, 1, "当前第一个非1/2槽")
	assert_eq(desc.activity, 1)
	assert_eq(desc.crew, 0, "普通新增不附船员")
	assert_eq([desc.durability, desc.max_durability, desc.rudder, desc.sails], [40, 40, 30, 35])
	var cargo: ShipInventory = ShipRules.inventory(state, uid)
	assert_eq(cargo.captain_id, -1, "新造不提前分船长")
	assert_eq(cargo.cargo_goods_ids, [-1, -1, -1, -1, -1])


## ACC-M07-SHIPS-C04
func test_full_forty_instances_reject_without_overwriting_instance_zero() -> void:
	var setup: Array = _setup()
	var state: GameState = setup[0]
	var data: GameData = setup[1]
	for slot: int in range(1, ShipRules.INSTANCE_CAPACITY):
		_add_instance(state, slot)
	var first: Dictionary = state.ships[0].to_dict()
	var next_uid: int = state.meta.next_uid
	assert_eq(ShipRules.acquire(state, data, 0), -1)
	assert_eq(state.ships[0].to_dict(), first, "DEC-DEFECTS：不复现覆盖实例0")
	assert_eq(state.ships.size(), ShipRules.INSTANCE_CAPACITY)
	assert_eq(state.meta.next_uid, next_uid, "拒绝不消耗身份")


## ACC-M07-SHIPS-C15
func test_compaction_current_holes_include_building_reserve_keeps_building() -> void:
	var setup: Array = _setup()
	var state: GameState = setup[0]
	var data: GameData = setup[1]
	var current_build: int = ShipRules.acquire_at(state, data, 0, 0, true)
	ShipRules.descriptor(state, current_build).activity = 2
	var current_active: int = ShipRules.acquire_at(state, data, 0, 1)
	var reserve_hole: int = ShipRules.acquire_at(state, data, 0, 10)
	ShipRules.descriptor(state, reserve_hole).activity = 0
	var reserve_build: int = ShipRules.acquire_at(state, data, 0, 11)
	ShipRules.descriptor(state, reserve_build).activity = 2
	var reserve_active: int = ShipRules.acquire_at(state, data, 0, 12)
	ShipSlotRules.compact(state)
	# 当前槽：建造中2也是孔，活动船前移成对交换。
	assert_eq(ShipRules.descriptor(state, current_active).slot, 0)
	assert_eq(ShipRules.descriptor(state, current_build).slot, 1)
	# 储备槽：建造中2不动，活动船越过它填入非1/2孔。
	assert_eq(ShipRules.descriptor(state, reserve_active).slot, 0)
	assert_eq(ShipRules.inventory(state, reserve_active).slot, 10)
	assert_eq(ShipRules.descriptor(state, reserve_build).slot, 1)
	assert_eq(ShipRules.descriptor(state, reserve_hole).slot, 2)
	assert_eq(ShipRules.inventory(state, reserve_hole).slot, 12)
	for uid: int in [current_build, current_active, reserve_hole, reserve_build, reserve_active]:
		assert_not_null(state.ship(uid), "整理不复制/释放实例")


## ACC-M07-SHIPS-C13
func test_delivery_transfer_takes_minimum_crew_and_guns_and_copies_cargo_when_it_fits() -> void:
	var setup: Array = _setup()
	var state: GameState = setup[0]
	var data: GameData = setup[1]
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	var old: FleetShip = service.descriptor(2000)
	old.crew = 90
	old.cannons = 25
	old.cannon_type = 3
	var old_cargo: ShipInventory = ShipRules.inventory(state, 2000)
	old_cargo.water = 55
	old_cargo.food = 30
	old_cargo.materials = 4
	old_cargo.cargo_goods_ids.assign([7, -1, -1, -1, -1])
	old_cargo.cargo_amounts.assign([12, 0, 0, 0, 0])
	var uid: int = service.acquire_ship(0, &"test")
	var target: ShipInventory = ShipRules.inventory(state, uid)
	target.captain_id = 0
	target.crew_health = 77
	var pool: ShipCargoPool = service.transfer_for_delivery(2000, uid)
	var next: FleetShip = service.descriptor(uid)
	assert_eq(next.crew, 60, "min(90, 新船铺位60)")
	assert_eq(next.cannons, 20, "min(25, 新炮位20)")
	assert_eq(next.cannon_type, 3)
	assert_eq(pool.items.size(), 0, "旧载重<=新货舱直接搬")
	assert_eq([target.water, target.food, target.materials], [55, 30, 4])
	assert_eq(target.cargo_goods_ids[0], 7)
	assert_eq(target.cargo_amounts[0], 12)
	assert_eq(target.crew_health, 77, "比例/船长/健康保留目标值")
	assert_eq(target.captain_id, 0)
	# 旧炮数0：低位炮型不复制。
	old.cannons = 0
	service.transfer_for_delivery(2000, uid)
	assert_eq(next.cannons, 0)
	assert_eq(next.cannon_type, 0)
	# 装不下时转为货池（水粮/10），不直接覆盖。
	state.ship(uid).cargo_capacity = 1
	pool = service.transfer_for_delivery(2000, uid)
	assert_gt(pool.items.size(), 0)


## ACC-M07-SHIPS-C19、ACC-M07-SHIPS-C21
func test_lifecycle_consumes_no_random_and_survives_store_roundtrip() -> void:
	var setup: Array = _setup()
	var state: GameState = setup[0]
	var data: GameData = setup[1]
	var service: FleetService = FleetService.new(state, data, EventBus.new())
	state.rng.main.set_trace(true)
	state.rng.ext.set_trace(true)
	var first: int = service.acquire_ship(0, &"test")
	var reserve: int = service.acquire_ship_at(0, 15)
	var released: int = service.acquire_ship(0, &"test")
	assert_true(service.rename_ship(first, "甲乙"))
	state.ship(first).cannon_capacity = 20
	assert_true(service.set_cannon(first, 2, 5))
	assert_true(service.swap_slots(1, 12))
	service.compact_slots()
	assert_true(service.release_ship(released))
	assert_eq(state.rng.main.trace().size(), 0)
	assert_eq(state.rng.ext.trace().size(), 0)
	var store: SaveStore = SaveStore.new(MemorySaveBackend.new(), data)
	assert_eq(store.save("slot_01", SaveData.capture(state, 0)), OK)
	var loaded: SaveLoadResult = store.load("slot_01")
	assert_eq(loaded.error, OK)
	if loaded.error != OK:
		return
	var expected: Dictionary = state.to_dict()
	var actual: Dictionary = loaded.state.to_dict()
	expected.erase("meta")
	actual.erase("meta")
	assert_eq(actual, expected)
	# 读档后继续：uid、槽位与新分配身份延续，旧uid不复用。
	assert_eq(
		ShipRules.descriptor(loaded.state, first).slot, ShipRules.descriptor(state, first).slot
	)
	assert_not_null(ShipRules.descriptor(loaded.state, reserve))
	assert_null(loaded.state.ship(released))
	var after: int = ShipRules.acquire(loaded.state, data, 0)
	assert_gt(after, released)
